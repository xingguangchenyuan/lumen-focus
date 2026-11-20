package app.lumenfocus.timer_guard;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;

/** Process-local FIFO lease registry; independent of Android and Flutter. */
public final class LeaseRegistry {
    public static final class Owner {
        private final LeaseRegistry registry;
        private volatile boolean closed;
        private Owner(LeaseRegistry registry) { this.registry = registry; }
        public boolean isClosed() { return closed; }
    }

    public static final class OwnerClosedException extends IllegalStateException {
        OwnerClosedException() { super("Timer guard engine is detached."); }
    }

    private static final class Lease {
        final Owner owner;
        final String token = UUID.randomUUID().toString();
        Lease(Owner owner) { this.owner = owner; }
    }

    private static final class Waiter {
        final Owner owner;
        final CompletableFuture<String> result = new CompletableFuture<>();
        Waiter(Owner owner) { this.owner = owner; }
    }

    private final ArrayDeque<Waiter> waiters = new ArrayDeque<>();
    private Lease active;

    public Owner createOwner() { return new Owner(this); }

    /** Never blocks its caller. Queued requests keep FIFO arrival order. */
    public CompletableFuture<String> acquire(Owner owner) {
        final Waiter waiter = new Waiter(owner);
        final List<Runnable> completions = new ArrayList<>();
        synchronized (this) {
            if (owner.registry != this || owner.closed) {
                completions.add(() -> waiter.result.completeExceptionally(new OwnerClosedException()));
            } else {
                waiters.addLast(waiter);
                grantNext(completions);
            }
        }
        completeOutsideMonitor(completions);
        return waiter.result;
    }

    /** Wrong-owner, stale and duplicate releases cannot release another lease. */
    public boolean release(Owner owner, String token) {
        final List<Runnable> completions = new ArrayList<>();
        synchronized (this) {
            if (owner.registry != this || active == null || active.owner != owner
                    || token == null || !active.token.equals(token)) return false;
            active = null;
            grantNext(completions);
        }
        completeOutsideMonitor(completions);
        return true;
    }

    public synchronized boolean isCurrent(Owner owner, String token) {
        return owner.registry == this && !owner.closed && active != null
            && active.owner == owner && active.token.equals(token);
    }

    /** Immediately reject/remove pending requests; keep an active lease until
     * the adapter's main-looper barrier has drained already-issued commands. */
    public void beginDetach(Owner owner) {
        final List<Runnable> completions = new ArrayList<>();
        synchronized (this) {
            if (owner.registry != this) return;
            owner.closed = true;
            waiters.removeIf(waiter -> {
                if (waiter.owner != owner) return false;
                completions.add(() -> waiter.result.completeExceptionally(new OwnerClosedException()));
                return true;
            });
        }
        completeOutsideMonitor(completions);
    }

    /** Idempotent final detach, including an isolate that never ran finally. */
    public void closeOwner(Owner owner) {
        beginDetach(owner);
        final List<Runnable> completions = new ArrayList<>();
        synchronized (this) {
            if (owner.registry != this) return;
            if (active != null && active.owner == owner) active = null;
            grantNext(completions);
        }
        completeOutsideMonitor(completions);
    }

    private void grantNext(List<Runnable> completions) {
        while (active == null && !waiters.isEmpty()) {
            final Waiter waiter = waiters.removeFirst();
            if (waiter.owner.closed || waiter.result.isCancelled()) {
                completions.add(() -> waiter.result.completeExceptionally(new OwnerClosedException()));
                continue;
            }
            final Lease lease = new Lease(waiter.owner);
            active = lease;
            completions.add(() -> {
                if (!waiter.result.complete(lease.token)) release(lease.owner, lease.token);
            });
        }
    }

    private static void completeOutsideMonitor(List<Runnable> completions) {
        for (Runnable completion : completions) completion.run();
    }
}
