package app.lumenfocus.timer_guard;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

/** Plain-JDK tests: no Android, Flutter engine, key store or external package. */
public final class LeaseRegistryTest {
    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }
    private static String await(CompletableFuture<String> future) throws Exception {
        return future.get(3, TimeUnit.SECONDS);
    }
    private static void expectClosed(CompletableFuture<String> future) throws Exception {
        try { await(future); throw new AssertionError("Detached owner acquired a lease"); }
        catch (ExecutionException expected) {
            check(expected.getCause() instanceof LeaseRegistry.OwnerClosedException, "Wrong close failure");
        }
    }

    private static void fifoAndStaleRelease() throws Exception {
        LeaseRegistry registry = new LeaseRegistry();
        LeaseRegistry.Owner first = registry.createOwner(), second = registry.createOwner(), third = registry.createOwner();
        String one = await(registry.acquire(first));
        CompletableFuture<String> twoFuture = registry.acquire(second), threeFuture = registry.acquire(third);
        check(!twoFuture.isDone() && !threeFuture.isDone(), "Acquisition must wait without blocking caller");
        check(!registry.release(second, one), "Wrong owner released a lease");
        check(!registry.release(first, "wrong-token"), "Wrong token released a lease");
        check(registry.release(first, one), "Initial release failed");
        String two = await(twoFuture);
        check(!threeFuture.isDone(), "FIFO second lease was skipped");
        check(!registry.release(first, one), "Double release inflated permit");
        check(!threeFuture.isDone(), "Stale release unlocked another owner");
        check(registry.release(second, two), "Second release failed");
        String three = await(threeFuture);
        check(registry.isCurrent(third, three), "Third lease was not current");
        registry.closeOwner(first);
        check(registry.isCurrent(third, three), "Late detach released new owner");
        check(registry.release(third, three), "Third release failed");
    }

    private static void detachAndBarrier() throws Exception {
        LeaseRegistry registry = new LeaseRegistry();
        LeaseRegistry.Owner active = registry.createOwner(), pending = registry.createOwner(), next = registry.createOwner();
        String old = await(registry.acquire(active));
        CompletableFuture<String> cancelled = registry.acquire(pending), nextFuture = registry.acquire(next);
        registry.beginDetach(pending);
        expectClosed(cancelled);
        registry.beginDetach(active);
        check(!nextFuture.isDone(), "Detach released before the main-looper barrier");
        expectClosed(registry.acquire(active));
        registry.closeOwner(active);
        String current = await(nextFuture);
        check(!registry.release(active, old), "Detached stale token released next engine");
        registry.closeOwner(active);
        registry.closeOwner(pending);
        check(registry.isCurrent(next, current), "Repeated detach released unrelated active owner");
        registry.release(next, current);
    }

    private static void cancelledWaiterDoesNotOccupy() throws Exception {
        LeaseRegistry registry = new LeaseRegistry();
        LeaseRegistry.Owner first = registry.createOwner(), cancelledOwner = registry.createOwner(), next = registry.createOwner();
        String initial = await(registry.acquire(first));
        CompletableFuture<String> cancelled = registry.acquire(cancelledOwner);
        check(cancelled.cancel(false), "Could not cancel queued waiter");
        registry.release(first, initial);
        String nextToken = await(registry.acquire(next));
        registry.closeOwner(cancelledOwner);
        check(registry.isCurrent(next, nextToken), "Cancelled waiter leaked a permit");
        registry.release(next, nextToken);
    }

    private static void closeAcquireRace() throws Exception {
        ExecutorService workers = Executors.newFixedThreadPool(2);
        try {
            for (int iteration = 0; iteration < 200; iteration++) {
                LeaseRegistry registry = new LeaseRegistry();
                LeaseRegistry.Owner old = registry.createOwner(), next = registry.createOwner();
                Future<CompletableFuture<String>> acquisition = workers.submit(() -> registry.acquire(old));
                Future<?> close = workers.submit(() -> registry.closeOwner(old));
                CompletableFuture<String> oldFuture = acquisition.get(3, TimeUnit.SECONDS);
                close.get(3, TimeUnit.SECONDS);
                try {
                    String oldToken = await(oldFuture);
                    check(!registry.isCurrent(old, oldToken), "Closed engine retained a lease");
                } catch (ExecutionException expected) {
                    check(expected.getCause() instanceof LeaseRegistry.OwnerClosedException, "Unexpected race result");
                }
                String token = await(registry.acquire(next));
                check(registry.isCurrent(next, token), "Detach/acquire race permanently occupied the registry");
                registry.release(next, token);
            }
        } finally { workers.shutdownNow(); }
    }

    private static void concurrentTransactionsNeverOverlap() throws Exception {
        LeaseRegistry registry = new LeaseRegistry();
        ExecutorService workers = Executors.newFixedThreadPool(12);
        CountDownLatch start = new CountDownLatch(1);
        AtomicInteger inside = new AtomicInteger(), maximum = new AtomicInteger(), completed = new AtomicInteger();
        List<Future<?>> futures = new ArrayList<>();
        try {
            for (int worker = 0; worker < 12; worker++) {
                futures.add(workers.submit(() -> {
                    LeaseRegistry.Owner owner = registry.createOwner();
                    try {
                        start.await();
                        for (int iteration = 0; iteration < 50; iteration++) {
                            String token = await(registry.acquire(owner));
                            try {
                                int simultaneous = inside.incrementAndGet();
                                maximum.accumulateAndGet(simultaneous, Math::max);
                                check(simultaneous == 1, "Cross-engine critical sections overlapped");
                                Thread.yield();
                                completed.incrementAndGet();
                            } finally {
                                inside.decrementAndGet();
                                check(registry.release(owner, token), "Valid owner could not release");
                            }
                        }
                    } catch (Exception error) { throw new AssertionError("Concurrent registry test failed", error); }
                    finally { registry.closeOwner(owner); }
                }));
            }
            start.countDown();
            for (Future<?> future : futures) future.get(15, TimeUnit.SECONDS);
            check(maximum.get() == 1 && inside.get() == 0 && completed.get() == 600, "Concurrent transaction count mismatch");
        } finally { workers.shutdownNow(); }
    }

    public static void main(String[] args) throws Exception {
        fifoAndStaleRelease();
        detachAndBarrier();
        cancelledWaiterDoesNotOccupy();
        closeAcquireRace();
        concurrentTransactionsNeverOverlap();
        System.out.println("LeaseRegistry checks passed: FIFO, stale/duplicate release, detach barrier, pending cancellation, 200 close/acquire races, 600 concurrent transactions.");
    }
}
