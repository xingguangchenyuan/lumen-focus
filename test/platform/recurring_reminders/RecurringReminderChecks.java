package app.lumenfocus.lumen_focus.recurring;

import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** Compiles the actual production core, without Android, Gradle, Flutter or a test library. */
public final class RecurringReminderChecks {
    private static final ZoneId ZONE = ZoneId.of("Asia/Shanghai");
    private static int assertions;

    public static void main(String[] args) throws Exception {
        if (args.length < 2) throw new IllegalArgumentException("mode and storage directory required");
        File root = new File(args[1]);
        if (!root.isDirectory() && !root.mkdirs()) throw new IOException("Cannot create test directory");
        switch (args[0]) {
            case "unit": unit(root); break;
            case "seed": seed(root); break;
            case "trigger": trigger(root, args[2], args.length > 3); break;
            case "crash-receive": crashReceive(root); break;
            case "repair": repair(root); break;
            case "crash-delete": crashDelete(root); break;
            case "verify-delete": verifyDelete(root); break;
            default: throw new IllegalArgumentException("Unknown test mode");
        }
        System.out.println("PASS " + args[0] + " (" + assertions + " assertions, PID "
                + ProcessHandle.current().pid() + ")");
    }

    private static RecurringReminderCore.Rule rule(String id, String recurrence, String start,
                                                   String... excluded) {
        return new RecurringReminderCore.Rule(id, recurrence, start, 9, 30,
                Arrays.asList(excluded), "专注：" + id, "Time to focus 🌱");
    }

    private static long at(String day, int hour, int minute, ZoneId zone) {
        return LocalDate.parse(day).atTime(hour, minute).atZone(zone).toInstant().toEpochMilli();
    }

    private static long morning(String day) { return at(day, 8, 0, ZONE); }

    private static final class Fixture {
        final File file;
        final RecurringReminderCore.FileStore store;
        final Boundary platform;
        final RecurringReminderCore core;
        Fixture(File root, String name) throws IOException {
            File directory = new File(root, name);
            if (!directory.isDirectory() && !directory.mkdirs()) throw new IOException("Cannot create fixture");
            file = new File(directory, "rules.bin");
            store = new RecurringReminderCore.FileStore(file);
            platform = new Boundary(directory);
            core = new RecurringReminderCore(store, platform);
        }
        RecurringReminderCore.State state() throws IOException {
            try (RecurringReminderCore.FileStore.Lease ignored = store.lock()) { return store.read(); }
        }
        RecurringReminderCore.Event event(String id) throws IOException { return state().entries.get(id).event; }
    }

    /** A recording OS boundary, not a second recurrence implementation. */
    private static class Boundary implements RecurringReminderCore.Platform {
        final File directory;
        final List<String> sequence = new ArrayList<>();
        final List<RecurringReminderCore.Event> notifications = new ArrayList<>();
        final Map<String, RecurringReminderCore.Event> alarms = new HashMap<>();
        boolean failNotify;
        boolean failSchedule;
        boolean failCancel;
        boolean failRecovery;
        Boundary(File directory) { this.directory = directory; }
        @Override public void ensureRecovery() throws Exception {
            if (failRecovery) throw new IOException("injected recovery IPC failure");
            sequence.add("recovery");
            writeText(new File(directory, "recovery-armed"), "durable OS repair alarm");
        }
        @Override public void cancelRecovery() throws Exception {
            sequence.add("cancelRecovery");
            Files.deleteIfExists(new File(directory, "recovery-armed").toPath());
        }
        @Override public void schedule(RecurringReminderCore.Event event) throws Exception {
            sequence.add("schedule:" + event.occurrenceKey);
            if (failSchedule) throw new IOException("injected alarm IPC failure");
            alarms.put(event.seriesId, event);
            writeEvent(new File(directory, "os-alarm.bin"), event);
        }
        @Override public void cancel(int id, String seriesId) throws Exception {
            sequence.add("cancel:" + seriesId);
            if (failCancel) throw new IOException("injected cancel IPC failure");
            alarms.remove(seriesId);
            File alarmFile = new File(directory, "os-alarm.bin");
            if (alarmFile.exists() && readEvent(alarmFile).seriesId.equals(seriesId)) {
                Files.delete(alarmFile.toPath());
            }
        }
        @Override public void cancelNotification(int id) { sequence.add("cancelNotification"); }
        @Override public void notify(RecurringReminderCore.Rule rule, RecurringReminderCore.Event event)
                throws Exception {
            sequence.add("notify:" + event.occurrenceKey);
            notifications.add(event);
            appendText(new File(directory, "notification-attempts.txt"), event.occurrenceKey + "\n");
            if (failNotify) throw new SecurityException("POST_NOTIFICATIONS denied / notification service failed");
        }
        @Override public void reportFailure(String operation, Exception error) {
            sequence.add("failure:" + operation);
        }
    }

    private static void unit(File root) throws Exception {
        equal(LocalDateTime.parse("2026-11-25T09:30:00").atZone(ZONE),
                RecurringReminderDateTime.parse("2026-11-25T09:30:00", ZONE),
                "local civil template time parsed in system zone");
        equal(Instant.parse("2026-11-25T01:30:00Z").atZone(ZONE),
                RecurringReminderDateTime.parse("2026-11-25T01:30:00Z", ZONE),
                "legacy UTC template time remains supported");
        calendarRules();
        Fixture empty = new Fixture(root, "empty");
        empty.core.sync(List.of(), true, morning("2026-11-25"), ZONE);
        check(!empty.platform.sequence.contains("recovery"), "initial empty sync never arms recovery");
        check(empty.platform.sequence.contains("cancelRecovery"), "empty state removes any old recovery");
        empty.platform.sequence.clear();
        empty.core.reconcile(morning("2026-11-25"), ZONE, false);
        check(!empty.platform.sequence.contains("recovery"), "empty boot/repair never arms recovery");
        check(!new File(empty.file.getParentFile(), "recovery-armed").exists(), "no periodic wakeup for empty desired set");
        Fixture daily = new Fixture(root, "daily");
        RecurringReminderCore.Rule first = rule("daily", "daily", "2026-11-25");
        daily.core.sync(List.of(first), true, morning("2026-11-25"), ZONE);
        RecurringReminderCore.Event event = daily.event("daily");
        equal("2026-11-25", event.occurrenceKey, "first occurrence");
        check(!daily.core.receive(event, event.atMillis - 1, ZONE), "early alarm rejected");
        RecurringReminderCore.Event forged = new RecurringReminderCore.Event(event.id,
                event.seriesId, "forged", event.occurrenceKey, event.atMillis);
        check(!daily.core.receive(forged, event.atMillis, ZONE), "forged token rejected");
        daily.platform.sequence.clear();
        daily.platform.failNotify = true;
        check(daily.core.receive(event, event.atMillis, ZONE), "denied notification still consumes alarm");
        RecurringReminderCore.Event second = daily.event("daily");
        equal("2026-11-26", second.occurrenceKey, "denied notification advances durable chain");
        check(daily.platform.sequence.indexOf("schedule:2026-11-26")
                < daily.platform.sequence.indexOf("notify:2026-11-25"), "successor scheduled before notification");
        check(!daily.core.receive(event, event.atMillis, ZONE), "duplicate old delivery rejected");
        check(daily.core.receive(second, second.atMillis, ZONE), "second denied notification also advances");
        equal("2026-11-27", daily.event("daily").occurrenceKey, "chain continues through repeated failures");
        equal(2, daily.platform.notifications.size(), "two delivery attempts");
        check(daily.platform.sequence.contains("failure:notify"), "notification failure isolated");

        Fixture replacement = new Fixture(root, "replacement");
        replacement.core.sync(List.of(first), true, morning("2026-11-25"), ZONE);
        RecurringReminderCore.Event old = replacement.event("daily");
        replacement.core.sync(List.of(rule("daily", "daily", "2026-11-25", "2026-11-25")),
                true, morning("2026-11-25"), ZONE);
        equal(old.id, replacement.event("daily").id, "ID stable across replacement");
        equal("2026-11-26", replacement.event("daily").occurrenceKey, "excluded date skipped");
        check(!replacement.core.receive(old, old.atMillis, ZONE), "old updated event rejected");
        replacement.core.sync(List.of(first), false, morning("2026-11-25"), ZONE);
        check(replacement.event("daily") == null, "disable removes active event");
        check(!replacement.core.receive(old, old.atMillis, ZONE), "disabled event rejected");
        replacement.core.sync(List.of(first), true, morning("2026-11-25"), ZONE);
        check(replacement.event("daily") != null, "enable restores chain");
        equal("专注：daily", replacement.state().entries.get("daily").rule.title, "Unicode persisted");
        equal("Time to focus 🌱", replacement.state().entries.get("daily").rule.body, "supplementary Unicode persisted");

        Fixture deleted = new Fixture(root, "deleted");
        deleted.core.sync(List.of(first), true, morning("2026-11-25"), ZONE);
        RecurringReminderCore.Event deletedAlarm = deleted.event("daily");
        deleted.platform.failCancel = true;
        deleted.core.sync(Collections.emptyList(), true, morning("2026-11-25"), ZONE);
        equal(0, deleted.state().entries.size(), "delete durably removes rule before cancel IPC");
        equal(1, deleted.state().retired.size(), "failed cancellation durably queued");
        check(new File(deleted.file.getParentFile(), "recovery-armed").isFile(), "failed cancellation retains recovery");
        check(!deleted.core.receive(deletedAlarm, deletedAlarm.atMillis, ZONE), "queued deleted event rejected");
        deleted.platform.failCancel = false;
        deleted.core.reconcile(morning("2026-11-26"), ZONE, false);
        equal(0, deleted.state().retired.size(), "repair retries cancellation");
        check(!new File(deleted.file.getParentFile(), "recovery-armed").exists(), "completed cancellation removes recovery");
        check(!new File(deleted.file.getParentFile(), "os-alarm.bin").exists(), "old OS alarm cancelled");

        Fixture collisions = new Fixture(root, "ids");
        equal("Aa".hashCode(), "BB".hashCode(), "fixture really collides");
        collisions.core.sync(List.of(rule("Aa", "daily", "2026-01-01"), rule("BB", "daily", "2026-01-01")),
                true, morning("2026-11-25"), ZONE);
        int idA = collisions.event("Aa").id;
        int idB = collisions.event("BB").id;
        check(idA != idB, "hash collision resolved");
        check(idA > RecurringReminderCore.ID_MIN && idA <= RecurringReminderCore.ID_MAX, "ID A within reserved range");
        check(idB > RecurringReminderCore.ID_MIN && idB <= RecurringReminderCore.ID_MAX, "ID B within reserved range");
        collisions.core.sync(List.of(rule("BB", "daily", "2026-01-01"), rule("Aa", "daily", "2026-01-01"),
                rule("new", "weekdays", "2026-01-01")), true, morning("2026-11-25"), ZONE);
        equal(idA, collisions.event("Aa").id, "adding series retains existing ID");
        equal(idB, collisions.event("BB").id, "reordering retains collision ID");
        RecurringReminderCore.Event retained = collisions.event("Aa");
        try {
            collisions.core.sync(List.of(first, first), true, morning("2026-11-25"), ZONE);
            throw new AssertionError("Duplicate replacement must fail");
        } catch (IllegalArgumentException expected) { assertions++; }
        check(retained.sameAs(collisions.event("Aa")), "invalid replacement leaves old state intact");

        Fixture scheduling = new Fixture(root, "schedule-failure");
        scheduling.core.sync(List.of(first), true, morning("2026-11-25"), ZONE);
        RecurringReminderCore.Event due = scheduling.event("daily");
        scheduling.platform.failSchedule = true;
        check(scheduling.core.receive(due, due.atMillis, ZONE), "schedule IPC failure does not block transition");
        RecurringReminderCore.Event durableNext = scheduling.event("daily");
        equal("2026-11-26", durableNext.occurrenceKey, "failed OS registration still has durable successor");
        scheduling.platform.failSchedule = false;
        scheduling.core.reconcile(morning("2026-11-28"), ZONE, false);
        check(durableNext.sameAs(scheduling.event("daily")), "boot/repair retains overdue committed occurrence");
        check(scheduling.core.receive(durableNext, morning("2026-11-28"), ZONE), "late repair delivery accepted");
        equal("2026-11-28", scheduling.event("daily").occurrenceKey, "next alarm follows current clock without backlog burst");

        Fixture clocks = new Fixture(root, "clocks");
        clocks.core.sync(List.of(first), true, morning("2026-11-25"), ZONE);
        RecurringReminderCore.Event shanghai = clocks.event("daily");
        ZoneId la = ZoneId.of("America/Los_Angeles");
        clocks.core.reconcile(morning("2026-11-25"), la, true);
        RecurringReminderCore.Event losAngeles = clocks.event("daily");
        check(!shanghai.sameAs(losAngeles), "zone change produces fresh token and instant");
        equal(at(losAngeles.occurrenceKey, 9, 30, la), losAngeles.atMillis, "current system civil time used");
        check(!clocks.core.receive(shanghai, shanghai.atMillis, la), "old-zone alarm rejected");
        clocks.core.receive(losAngeles, losAngeles.atMillis, la);
        clocks.core.reconcile(morning("2026-11-25"), la, true);
        equal("2026-11-26", clocks.event("daily").occurrenceKey, "clock rollback does not repeat consumed day");
        clocks.core.sync(List.of(first), false, morning("2026-11-25"), la);
        clocks.core.sync(List.of(first), true, morning("2026-11-25"), la);
        equal("2026-11-26", clocks.event("daily").occurrenceKey, "disable/enable preserves consumed day");

        Fixture recoveryFailure = new Fixture(root, "recovery-failure");
        recoveryFailure.core.sync(List.of(first), true, morning("2026-11-25"), ZONE);
        RecurringReminderCore.Event beforeFailure = recoveryFailure.event("daily");
        recoveryFailure.platform.failRecovery = true;
        try {
            recoveryFailure.core.sync(Collections.emptyList(), true, morning("2026-11-25"), ZONE);
            throw new AssertionError("Recovery registration must precede commit");
        } catch (IOException expected) { assertions++; }
        check(beforeFailure.sameAs(recoveryFailure.event("daily")), "repair registration failure leaves previous transaction intact");
        atomicSnapshots(root, first);
    }

    private static void calendarRules() {
        long reference = morning("2026-11-25"); // Wednesday.
        equal("2026-11-25", rule("r", "daily", "2020-01-01").nextAfter(1, reference, ZONE).occurrenceKey, "daily");
        equal("2026-11-30", rule("r", "weekdays", "2020-01-01")
                .nextAfter(1, morning("2026-11-28"), ZONE).occurrenceKey, "weekend skipped");
        equal("2026-11-27", rule("r", "weekly:1,5", "2020-01-01")
                .nextAfter(1, reference, ZONE).occurrenceKey, "weekly ISO weekdays");
        equal("2026-11-27", rule("r", "1,5", "2020-01-01")
                .nextAfter(1, reference, ZONE).occurrenceKey, "legacy weekday fallback");
        equal("2026-12-31", rule("r", "custom:31", "2020-01-01")
                .nextAfter(1, reference, ZONE).occurrenceKey, "monthly missing date skipped");
        equal("2028-02-29", rule("r", "custom:29", "2028-02-01")
                .nextAfter(1, morning("2028-02-28"), ZONE).occurrenceKey, "leap day");
        equal("2044-11-25", rule("r", "daily", "2044-11-25")
                .nextAfter(1, reference, ZONE).occurrenceKey, "start date can be decades ahead");
        List<String> excluded = new ArrayList<>();
        LocalDate start = LocalDate.of(2026, 11, 25);
        for (int index = 0; index < 800; index++) excluded.add(start.plusDays(index).toString());
        RecurringReminderCore.Rule longExclusion = new RecurringReminderCore.Rule("long", "daily",
                start.toString(), 9, 30, excluded, "Long exclusion", "");
        equal(start.plusDays(800).toString(), longExclusion.nextAfter(1, reference, ZONE).occurrenceKey,
                "exclusions beyond finite 370-day window do not end rule");
        ZoneId newYork = ZoneId.of("America/New_York");
        RecurringReminderCore.Rule gap = new RecurringReminderCore.Rule("gap", "daily", "2027-03-14",
                2, 30, List.of(), "", "");
        equal(Instant.parse("2027-03-14T07:30:00Z").toEpochMilli(), gap.nextAfter(1,
                Instant.parse("2027-03-14T00:00:00Z").toEpochMilli(), newYork).atMillis, "DST gap normalized by system zone");
        RecurringReminderCore.Rule fold = new RecurringReminderCore.Rule("fold", "daily", "2027-11-07",
                1, 30, List.of(), "", "");
        RecurringReminderCore.Event firstFold = fold.nextAfter(1,
                Instant.parse("2027-11-07T00:00:00Z").toEpochMilli(), newYork);
        equal(Instant.parse("2027-11-07T05:30:00Z").toEpochMilli(), firstFold.atMillis, "DST fold chooses earlier offset");
        equal("2027-11-08", fold.nextAfter(1, firstFold.atMillis, newYork).occurrenceKey, "DST fold emits one civil occurrence");
        try { rule("bad", "weekly:bad", "2026-11-25"); throw new AssertionError("Invalid recurrence accepted"); }
        catch (IllegalArgumentException expected) { assertions++; }
    }

    private static void atomicSnapshots(File root, RecurringReminderCore.Rule rule) throws Exception {
        Fixture snapshot = new Fixture(root, "snapshot");
        snapshot.core.sync(List.of(rule), true, morning("2026-11-25"), ZONE);
        RecurringReminderCore.Event committed = snapshot.event("daily");
        File backup = new File(snapshot.file.getPath() + ".bak");
        File pending = new File(snapshot.file.getPath() + ".new");
        Files.move(snapshot.file.toPath(), backup.toPath());
        writeText(pending, "partial uncommitted write");
        check(committed.sameAs(snapshot.event("daily")), "recover old commit when rename interrupted");
        File oldCopy = new File(snapshot.file.getParentFile(), "old-copy.bin");
        Files.copy(snapshot.file.toPath(), oldCopy.toPath());
        snapshot.core.sync(Collections.emptyList(), true, morning("2026-11-25"), ZONE);
        Files.copy(oldCopy.toPath(), backup.toPath(), StandardCopyOption.REPLACE_EXISTING);
        equal(0, snapshot.state().entries.size(), "committed deletion wins over leftover backup");
        writeText(snapshot.file, "corrupt committed state");
        try { snapshot.state(); throw new AssertionError("Corrupt snapshot accepted"); }
        catch (IOException expected) { assertions++; }
        // No fallback to the valid old backup: that would resurrect a deleted task.
        check(backup.isFile(), "corruption did not consume or replay older backup");
    }

    private static void seed(File root) throws Exception {
        Fixture fixture = new Fixture(root, "continuation");
        // Only this JVM has the original sync input. Subsequent JVMs receive only a
        // recorded OS event and load the actual production FileStore from disk.
        fixture.core.sync(List.of(rule("persistent", "daily", "2026-01-01")), true,
                morning("2044-02-28"), ZONE);
        equal("2044-02-28", fixture.event("persistent").occurrenceKey, "decades later seed");
        check(new File(fixture.file.getParentFile(), "recovery-armed").isFile(), "repair alarm registered before commit");
    }

    private static void trigger(File root, String expectedKey, boolean failNotify) throws Exception {
        Fixture fixture = new Fixture(root, "continuation");
        RecurringReminderCore.Event input = readEvent(new File(fixture.file.getParentFile(), "os-alarm.bin"));
        equal(expectedKey, input.occurrenceKey, "new JVM receives expected OS alarm");
        check(input.sameAs(fixture.event("persistent")), "OS event matches newly loaded production disk state");
        fixture.platform.failNotify = failNotify;
        check(fixture.core.receive(input, input.atMillis, ZONE), "new process resumes production receiver transition");
        RecurringReminderCore.Event next = readEvent(new File(fixture.file.getParentFile(), "os-alarm.bin"));
        equal(LocalDate.parse(expectedKey).plusDays(1).toString(), next.occurrenceKey, "new JVM schedules next civil day");
        check(!next.token.equals(input.token), "successor has fresh persisted event token");
        check(next.sameAs(fixture.event("persistent")), "successor persisted before process exit");
        check(!fixture.core.receive(input, input.atMillis, ZONE), "same-process duplicate rejected");
        equal(1, fixture.platform.notifications.size(), "notification attempted once");
        if (failNotify) check(fixture.platform.sequence.contains("failure:notify"), "permission/service failure handled");
    }

    private static void crashReceive(File root) throws Exception {
        Fixture fixture = new Fixture(root, "continuation");
        RecurringReminderCore.Event input = readEvent(new File(fixture.file.getParentFile(), "os-alarm.bin"));
        Boundary dying = new Boundary(fixture.file.getParentFile()) {
            @Override public void schedule(RecurringReminderCore.Event event) {
                // Actual OS-level process termination at the storage / AlarmManager gap.
                Runtime.getRuntime().halt(72);
            }
        };
        new RecurringReminderCore(fixture.store, dying).receive(input, input.atMillis, ZONE);
        throw new AssertionError("Crash injection did not run");
    }

    private static void repair(File root) throws Exception {
        Fixture fixture = new Fixture(root, "continuation");
        RecurringReminderCore.Event staleOs = readEvent(new File(fixture.file.getParentFile(), "os-alarm.bin"));
        RecurringReminderCore.Event committed = fixture.event("persistent");
        check(!staleOs.sameAs(committed), "crash really left OS alarm and committed successor out of sync");
        check(new File(fixture.file.getParentFile(), "recovery-armed").isFile(), "independent repair registration predates crash");
        check(!fixture.core.receive(staleOs, staleOs.atMillis, ZONE), "pre-crash broadcast cannot duplicate delivery");
        fixture.core.reconcile(staleOs.atMillis, ZONE, false);
        check(committed.sameAs(readEvent(new File(fixture.file.getParentFile(), "os-alarm.bin"))),
                "fresh JVM repair re-registers committed successor");
        equal(0, fixture.platform.notifications.size(), "repair never notifies stale event");
    }

    private static void crashDelete(File root) throws Exception {
        Fixture fixture = new Fixture(root, "continuation");
        Boundary dying = new Boundary(fixture.file.getParentFile()) {
            @Override public void cancel(int id, String seriesId) { Runtime.getRuntime().halt(73); }
        };
        new RecurringReminderCore(fixture.store, dying).sync(Collections.emptyList(), true,
                morning("2044-02-28"), ZONE);
        throw new AssertionError("Delete crash injection did not run");
    }

    private static void verifyDelete(File root) throws Exception {
        Fixture fixture = new Fixture(root, "continuation");
        RecurringReminderCore.Event stale = readEvent(new File(fixture.file.getParentFile(), "os-alarm.bin"));
        equal(0, fixture.state().entries.size(), "deletion committed before process halt");
        equal(1, fixture.state().retired.size(), "cancellation tombstone survived process halt");
        check(!fixture.core.receive(stale, stale.atMillis, ZONE), "deleted queued alarm rejected in brand-new JVM");
        fixture.core.reconcile(stale.atMillis, ZONE, false);
        equal(0, fixture.state().retired.size(), "fresh JVM retires old pending event");
        check(!new File(fixture.file.getParentFile(), "os-alarm.bin").exists(), "stale OS alarm removed");
        equal(0, fixture.platform.notifications.size(), "deleted task never notified");
    }

    private static void writeEvent(File file, RecurringReminderCore.Event event) throws IOException {
        try (FileOutputStream stream = new FileOutputStream(file); DataOutputStream out = new DataOutputStream(stream)) {
            out.writeInt(event.id);
            out.writeUTF(event.seriesId);
            out.writeUTF(event.token);
            out.writeUTF(event.occurrenceKey);
            out.writeLong(event.atMillis);
            out.flush();
            stream.getFD().sync();
        }
    }
    private static RecurringReminderCore.Event readEvent(File file) throws IOException {
        try (DataInputStream input = new DataInputStream(new FileInputStream(file))) {
            return new RecurringReminderCore.Event(input.readInt(), input.readUTF(), input.readUTF(), input.readUTF(), input.readLong());
        }
    }
    private static void writeText(File file, String value) throws IOException {
        try (FileOutputStream stream = new FileOutputStream(file)) {
            stream.write(value.getBytes(StandardCharsets.UTF_8));
            stream.getFD().sync();
        }
    }
    private static void appendText(File file, String value) throws IOException {
        try (FileOutputStream stream = new FileOutputStream(file, true)) {
            stream.write(value.getBytes(StandardCharsets.UTF_8));
            stream.getFD().sync();
        }
    }
    private static void check(boolean value, String message) {
        assertions++;
        if (!value) throw new AssertionError(message);
    }
    private static void equal(Object expected, Object actual, String message) {
        assertions++;
        if (!expected.equals(actual)) throw new AssertionError(message + ": expected " + expected + ", actual " + actual);
    }
}
