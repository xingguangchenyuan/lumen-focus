package app.lumenfocus.lumen_focus.recurring;

import java.io.BufferedInputStream;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.EOFException;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.RandomAccessFile;
import java.nio.channels.FileLock;
import java.nio.charset.StandardCharsets;
import java.time.DayOfWeek;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.zip.CRC32;

/**
 * Production recurrence engine. This class deliberately has no Android/Flutter dependency:
 * receivers and the channel use the same disk state and transitions as the JVM checks.
 */
public final class RecurringReminderCore {
    public static final int ID_MIN = 0x4c560000;
    public static final int ID_MAX = 0x4c57ffff;
    // The first ID belongs to the independent, repeating repair alarm.
    public static final int RECOVERY_ID = ID_MIN;
    private static final int CAPACITY = ID_MAX - ID_MIN;
    private static final Object PROCESS_LOCK = new Object();

    public interface Platform {
        // Must be armed BEFORE committing a new desired state. This closes the crash gap
        // between our durable commit and AlarmManager's separate, non-transactional IPC.
        void ensureRecovery() throws Exception;
        void cancelRecovery() throws Exception;
        void schedule(Event event) throws Exception;
        void cancel(int id, String seriesId) throws Exception;
        void cancelNotification(int id) throws Exception;
        void notify(Rule rule, Event event) throws Exception;
        void reportFailure(String operation, Exception error);
    }

    public static final class Rule {
        public final String seriesId;
        public final String recurrence;
        public final LocalDate startDate;
        public final int hour;
        public final int minute;
        public final Set<LocalDate> excludedDates;
        public final String title;
        public final String body;
        private final Set<Integer> selectedDays;
        private final int recurrenceKind;

        public Rule(String seriesId, String recurrence, String startDate, int hour, int minute,
                    Collection<String> excludedDates, String title, String body) {
            this.seriesId = Objects.requireNonNull(seriesId, "seriesId");
            if (seriesId.isEmpty()) throw new IllegalArgumentException("Empty seriesId");
            this.recurrence = Objects.requireNonNull(recurrence, "recurrence")
                    .trim().toLowerCase(Locale.ROOT);
            this.startDate = civilDate(startDate);
            LocalTime.of(hour, minute); // Validate without silently normalizing invalid fields.
            this.hour = hour;
            this.minute = minute;
            this.title = Objects.requireNonNull(title, "title");
            this.body = Objects.requireNonNull(body, "body");
            Set<LocalDate> exclusions = new HashSet<>();
            for (String day : Objects.requireNonNull(excludedDates, "excludedDates")) {
                exclusions.add(civilDate(day));
            }
            this.excludedDates = Collections.unmodifiableSet(exclusions);
            this.selectedDays = new HashSet<>();
            if (this.recurrence.equals("daily")) {
                recurrenceKind = 0;
            } else if (this.recurrence.equals("weekdays")) {
                recurrenceKind = 1;
            } else {
                recurrenceKind = this.recurrence.startsWith("custom:") ? 3 : 2;
                String numbers = this.recurrence;
                if (numbers.startsWith("weekly:") || numbers.startsWith("custom:")) {
                    numbers = numbers.substring(numbers.indexOf(':') + 1);
                }
                int max = recurrenceKind == 3 ? 31 : 7;
                // Dart ignores malformed/out-of-range individual tokens. Match that grammar,
                // but reject an entirely empty rule instead of scanning the calendar forever.
                for (String token : numbers.split(",")) {
                    try {
                        int day = Integer.parseInt(token.trim());
                        if (day >= 1 && day <= max) selectedDays.add(day);
                    } catch (NumberFormatException ignored) { }
                }
                if (selectedDays.isEmpty()) {
                    throw new IllegalArgumentException("Unsupported recurrence: " + recurrence);
                }
            }
        }

        public boolean occursOn(LocalDate date) {
            if (date.isBefore(startDate) || excludedDates.contains(date)) return false;
            switch (recurrenceKind) {
                case 0: return true;
                case 1: return date.getDayOfWeek().getValue() <= DayOfWeek.FRIDAY.getValue();
                case 2: return selectedDays.contains(date.getDayOfWeek().getValue());
                default: return selectedDays.contains(date.getDayOfMonth());
            }
        }

        /** No finite scheduling window. Exclusions may move the result arbitrarily far out. */
        public Event nextAfter(int id, long afterMillis, ZoneId zone) {
            LocalDate date = Instant.ofEpochMilli(afterMillis).atZone(zone).toLocalDate();
            if (date.isBefore(startDate)) date = startDate;
            for (;;) {
                if (occursOn(date)) {
                    // atZone moves a DST gap forward by the gap and chooses the
                    // earlier offset in a fold. One civil date therefore emits at most once.
                    long at = date.atTime(hour, minute).atZone(zone).toInstant().toEpochMilli();
                    if (at > afterMillis) {
                        return new Event(id, seriesId, UUID.randomUUID().toString(),
                                date.toString(), at);
                    }
                }
                date = date.plusDays(1);
            }
        }

        public boolean sameAs(Rule other) {
            return seriesId.equals(other.seriesId) && recurrence.equals(other.recurrence)
                    && startDate.equals(other.startDate) && hour == other.hour
                    && minute == other.minute && excludedDates.equals(other.excludedDates)
                    && title.equals(other.title) && body.equals(other.body);
        }
    }

    public static LocalDate civilDate(String value) {
        if (value == null || !value.matches("\\d{4}-\\d{2}-\\d{2}")) {
            throw new IllegalArgumentException("Expected YYYY-MM-DD");
        }
        return LocalDate.parse(value);
    }

    public static final class Event {
        public final int id;
        public final String seriesId;
        public final String token;
        public final String occurrenceKey;
        public final long atMillis;

        public Event(int id, String seriesId, String token, String occurrenceKey, long atMillis) {
            this.id = id;
            this.seriesId = Objects.requireNonNull(seriesId);
            this.token = Objects.requireNonNull(token);
            this.occurrenceKey = Objects.requireNonNull(occurrenceKey);
            this.atMillis = atMillis;
        }

        public boolean sameAs(Event other) {
            return other != null && id == other.id && atMillis == other.atMillis
                    && seriesId.equals(other.seriesId) && token.equals(other.token)
                    && occurrenceKey.equals(other.occurrenceKey);
        }
    }

    public static final class Entry {
        public final Rule rule;
        public final int id;
        public final Event event;
        // Kept across full sync, disables, time changes and process restarts so a clock
        // rollback / DST fold cannot re-emit an occurrence already consumed.
        public final String lastOccurrence;

        Entry(Rule rule, int id, Event event, String lastOccurrence) {
            this.rule = rule;
            this.id = id;
            this.event = event;
            this.lastOccurrence = lastOccurrence;
        }
    }

    public static final class Retirement {
        public final int id;
        public final String seriesId;

        Retirement(int id, String seriesId) {
            this.id = id;
            this.seriesId = seriesId;
        }
    }

    public static final class State {
        public final boolean enabled;
        public final Map<String, Entry> entries;
        public final List<Retirement> retired;

        State(boolean enabled, Map<String, Entry> entries, List<Retirement> retired) {
            this.enabled = enabled;
            this.entries = Collections.unmodifiableMap(new LinkedHashMap<>(entries));
            this.retired = Collections.unmodifiableList(new ArrayList<>(retired));
        }

        static State empty() {
            return new State(false, Collections.emptyMap(), Collections.emptyList());
        }
    }

    private final FileStore store;
    private final Platform platform;

    public RecurringReminderCore(FileStore store, Platform platform) {
        this.store = Objects.requireNonNull(store);
        this.platform = Objects.requireNonNull(platform);
    }

    public void sync(List<Rule> rules, boolean enabled, long now, ZoneId zone) throws IOException {
        synchronized (PROCESS_LOCK) {
            try (FileStore.Lease ignored = store.lock()) {
                State old = store.read();
                // Validate the complete replacement before taking any effect.
                Set<String> desired = new HashSet<>();
                if (rules.size() > CAPACITY) throw new IllegalArgumentException("Too many series");
                for (Rule rule : rules) {
                    if (!desired.add(rule.seriesId)) {
                        throw new IllegalArgumentException("Duplicate seriesId");
                    }
                }
                List<Retirement> retired = new ArrayList<>(old.retired);
                for (Entry entry : old.entries.values()) {
                    if (!desired.contains(entry.rule.seriesId)) addRetirement(retired, entry);
                }
                Set<Integer> occupied = new HashSet<>();
                for (Retirement item : retired) occupied.add(item.id);
                for (Entry entry : old.entries.values()) {
                    if (desired.contains(entry.rule.seriesId)) occupied.add(entry.id);
                }
                List<Rule> sorted = new ArrayList<>(rules);
                sorted.sort(Comparator.comparing(rule -> rule.seriesId));
                Map<String, Entry> entries = new LinkedHashMap<>();
                for (Rule rule : sorted) {
                    Entry before = old.entries.get(rule.seriesId);
                    int id = before == null ? allocateId(rule.seriesId, occupied) : before.id;
                    String last = before == null ? null : before.lastOccurrence;
                    Event next;
                    if (!enabled) {
                        next = null;
                    } else if (old.enabled && before != null && rule.sameAs(before.rule)
                            && validEvent(before, zone)) {
                        next = before.event; // A repeated sync must not erase a due event.
                    } else {
                        next = nextEvent(rule, id, last, now, zone);
                    }
                    if (before != null && (before.event != next || !rule.sameAs(before.rule))) {
                        addRetirement(retired, before);
                    }
                    entries.put(rule.seriesId, new Entry(rule, id, next, last));
                }
                State replacement = new State(enabled, entries, retired);
                if (needsRecovery(replacement)) ensureRecovery();
                // The authoritative desired state changes first. Any queued old broadcast
                // is rejected even if death occurs before cancelling its PendingIntent.
                store.write(replacement);
                apply(replacement);
            }
        }
    }

    /** Called for a real alarm, after a fresh disk load in whichever process Android starts. */
    public boolean receive(Event candidate, long now, ZoneId zone) throws IOException {
        synchronized (PROCESS_LOCK) {
            try (FileStore.Lease ignored = store.lock()) {
                State state = store.read();
                Entry entry = state.entries.get(candidate.seriesId);
                if (!state.enabled || entry == null || !candidate.sameAs(entry.event)
                        || !validEvent(entry, zone) || candidate.atMillis > now) {
                    return false;
                }
                ensureRecovery();
                Event next = nextEvent(entry.rule, entry.id, candidate.occurrenceKey,
                        Math.max(now, candidate.atMillis), zone);
                Map<String, Entry> entries = new LinkedHashMap<>(state.entries);
                entries.put(candidate.seriesId,
                        new Entry(entry.rule, entry.id, next, candidate.occurrenceKey));
                State advanced = new State(state.enabled, entries, state.retired);
                store.write(advanced);
                // Register the successor before asking the notification service anything.
                // apply isolates every platform failure; the repair alarm retries its work.
                apply(advanced);
                try {
                    platform.notify(entry.rule, candidate);
                } catch (Exception error) {
                    platform.reportFailure("notify", error);
                }
                return true;
            }
        }
    }

    /** Rebuild alarms after boot, replacement, time/zone changes, grant changes or repair ticks. */
    public void reconcile(long now, ZoneId zone, boolean clockChanged) throws IOException {
        synchronized (PROCESS_LOCK) {
            try (FileStore.Lease ignored = store.lock()) {
                State old = store.read();
                Map<String, Entry> entries = new LinkedHashMap<>();
                List<Retirement> retired = new ArrayList<>(old.retired);
                for (Entry entry : old.entries.values()) {
                    Event event = entry.event;
                    if (!old.enabled) {
                        if (event != null) addRetirement(retired, entry);
                        event = null;
                    } else if (clockChanged || !validEvent(entry, zone)) {
                        addRetirement(retired, entry);
                        event = nextEvent(entry.rule, entry.id, entry.lastOccurrence, now, zone);
                    }
                    // Ordinary repair/boot retains overdue events and arms them immediately;
                    // a crash after commit must not silently skip its pending occurrence.
                    entries.put(entry.rule.seriesId,
                            new Entry(entry.rule, entry.id, event, entry.lastOccurrence));
                }
                State repaired = new State(old.enabled, entries, retired);
                if (needsRecovery(repaired)) ensureRecovery();
                store.write(repaired);
                apply(repaired);
            }
        }
    }

    private void ensureRecovery() throws IOException {
        try {
            platform.ensureRecovery();
        } catch (Exception error) {
            throw new IOException("Cannot arm recurring reminder recovery", error);
        }
    }

    private void apply(State state) throws IOException {
        List<Retirement> remaining = new ArrayList<>();
        for (Retirement item : state.retired) {
            try {
                platform.cancel(item.id, item.seriesId);
                platform.cancelNotification(item.id);
            } catch (Exception error) {
                remaining.add(item);
                platform.reportFailure("cancel", error);
            }
        }
        for (Entry entry : state.entries.values()) {
            if (!state.enabled || entry.event == null) continue;
            try {
                platform.schedule(entry.event);
            } catch (Exception error) {
                platform.reportFailure("schedule", error);
            }
        }
        if (remaining.size() != state.retired.size()) {
            store.write(new State(state.enabled, state.entries, remaining));
        }
        if (state.entries.isEmpty() && remaining.isEmpty()) {
            // This is the final side effect, after the empty desired snapshot and all
            // cancellations are durable. Death before it only leaves a harmless repair
            // tick; death after it cannot strand an outstanding alarm cancellation.
            try {
                platform.cancelRecovery();
            } catch (Exception error) {
                platform.reportFailure("cancelRecovery", error);
            }
        }
    }

    private static boolean needsRecovery(State state) {
        return !state.entries.isEmpty() || !state.retired.isEmpty();
    }

    private static boolean validEvent(Entry entry, ZoneId zone) {
        Event event = entry.event;
        if (event == null || event.id != entry.id || !event.seriesId.equals(entry.rule.seriesId)) {
            return false;
        }
        LocalDate date;
        try {
            date = civilDate(event.occurrenceKey);
        } catch (IllegalArgumentException error) {
            return false;
        }
        return entry.rule.occursOn(date)
                && (entry.lastOccurrence == null || event.occurrenceKey.compareTo(entry.lastOccurrence) > 0)
                && event.atMillis == date.atTime(entry.rule.hour, entry.rule.minute).atZone(zone)
                        .toInstant().toEpochMilli();
    }

    private static Event nextEvent(Rule rule, int id, String last, long now, ZoneId zone) {
        long after = now;
        if (last != null) {
            long consumed = civilDate(last).atTime(rule.hour, rule.minute).atZone(zone)
                    .toInstant().toEpochMilli();
            after = Math.max(after, consumed);
        }
        return rule.nextAfter(id, after, zone);
    }

    private static void addRetirement(List<Retirement> retired, Entry entry) {
        for (Retirement item : retired) {
            if (item.id == entry.id && item.seriesId.equals(entry.rule.seriesId)) return;
        }
        retired.add(new Retirement(entry.id, entry.rule.seriesId));
    }

    private static int allocateId(String seriesId, Set<Integer> occupied) {
        int offset = (seriesId.hashCode() & 0x7fffffff) % CAPACITY;
        for (int count = 0; count < CAPACITY; count++) {
            int candidate = ID_MIN + 1 + (offset + count) % CAPACITY;
            if (occupied.add(candidate)) return candidate;
        }
        throw new IllegalArgumentException("Recurring reminder ID range is full");
    }

    /**
     * A checksummed, fsynced snapshot with recoverable rename commit. The same implementation
     * is used on Android and in the fresh-JVM tests; SharedPreferences.apply is not involved.
     * A leftover .new is uncommitted, .bak is authoritative only while the main file is absent.
     */
    public static final class FileStore {
        private static final int MAGIC = 0x4c525231;
        private static final int VERSION = 1;
        private static final int MAX_BYTES = 64 * 1024 * 1024;
        private static final int MAX_STRING_BYTES = 1024 * 1024;
        private final File file;
        private final File backup;
        private final File pending;
        private final File lockFile;

        public FileStore(File file) {
            this.file = file;
            this.backup = new File(file.getPath() + ".bak");
            this.pending = new File(file.getPath() + ".new");
            this.lockFile = new File(file.getPath() + ".lock");
        }

        public Lease lock() throws IOException {
            File parent = file.getAbsoluteFile().getParentFile();
            if (!parent.isDirectory() && !parent.mkdirs()) {
                throw new IOException("Cannot create reminder storage directory");
            }
            RandomAccessFile handle = new RandomAccessFile(lockFile, "rw");
            try {
                return new Lease(handle, handle.getChannel().lock());
            } catch (IOException | RuntimeException error) {
                handle.close();
                throw error;
            }
        }

        public static final class Lease implements AutoCloseable {
            private final RandomAccessFile handle;
            private final FileLock lock;
            Lease(RandomAccessFile handle, FileLock lock) {
                this.handle = handle;
                this.lock = lock;
            }
            @Override public void close() throws IOException {
                try { lock.release(); } finally { handle.close(); }
            }
        }

        public State read() throws IOException {
            if (!file.exists()) {
                if (backup.exists()) {
                    if (!backup.renameTo(file)) throw new IOException("Cannot restore reminder snapshot");
                } else {
                    return State.empty();
                }
            }
            // Never fall back to an older backup when a committed main file exists: doing
            // so could resurrect a rule the user has just deleted. Corruption fails closed.
            if (file.length() > MAX_BYTES) throw new IOException("Reminder snapshot too large");
            try (DataInputStream input = new DataInputStream(new BufferedInputStream(new FileInputStream(file)))) {
                if (input.readInt() != MAGIC || input.readInt() != VERSION) {
                    throw new IOException("Unsupported reminder snapshot");
                }
                int size = input.readInt();
                if (size < 0 || size > MAX_BYTES) throw new IOException("Invalid reminder snapshot size");
                long checksum = input.readLong();
                byte[] payload = new byte[size];
                input.readFully(payload);
                if (input.read() != -1) throw new IOException("Trailing reminder snapshot data");
                CRC32 crc = new CRC32();
                crc.update(payload);
                if (crc.getValue() != checksum) throw new IOException("Corrupt reminder snapshot");
                return decode(payload);
            } catch (IllegalArgumentException error) {
                throw new IOException("Invalid reminder snapshot", error);
            }
        }

        public void write(State state) throws IOException {
            byte[] payload = encode(state);
            if (payload.length > MAX_BYTES) throw new IOException("Reminder snapshot too large");
            // Recover an interrupted old-file rename before attempting another commit.
            if (!file.exists() && backup.exists() && !backup.renameTo(file)) {
                throw new IOException("Cannot recover reminder snapshot before commit");
            }
            try (FileOutputStream stream = new FileOutputStream(pending);
                 DataOutputStream output = new DataOutputStream(stream)) {
                CRC32 crc = new CRC32();
                crc.update(payload);
                output.writeInt(MAGIC);
                output.writeInt(VERSION);
                output.writeInt(payload.length);
                output.writeLong(crc.getValue());
                output.write(payload);
                output.flush();
                stream.getFD().sync();
            }
            if (backup.exists() && !backup.delete()) throw new IOException("Cannot retire reminder backup");
            if (file.exists() && !file.renameTo(backup)) throw new IOException("Cannot prepare reminder commit");
            if (!pending.renameTo(file)) {
                if (backup.exists() && !backup.renameTo(file)) {
                    throw new IOException("Cannot commit or recover reminder snapshot");
                }
                throw new IOException("Cannot commit reminder snapshot");
            }
            // A leftover backup is safe: readers prefer the committed main file. Do not
            // report a failed transaction merely because optional backup cleanup failed.
            if (backup.exists()) backup.delete();
        }

        private static byte[] encode(State state) throws IOException {
            ByteArrayOutputStream bytes = new ByteArrayOutputStream();
            try (DataOutputStream out = new DataOutputStream(bytes)) {
                out.writeBoolean(state.enabled);
                out.writeInt(state.entries.size());
                for (Entry entry : state.entries.values()) {
                    Rule rule = entry.rule;
                    writeString(out, rule.seriesId);
                    writeString(out, rule.recurrence);
                    writeString(out, rule.startDate.toString());
                    out.writeInt(rule.hour);
                    out.writeInt(rule.minute);
                    List<LocalDate> excluded = new ArrayList<>(rule.excludedDates);
                    Collections.sort(excluded);
                    out.writeInt(excluded.size());
                    for (LocalDate day : excluded) writeString(out, day.toString());
                    writeString(out, rule.title);
                    writeString(out, rule.body);
                    out.writeInt(entry.id);
                    writeNullable(out, entry.lastOccurrence);
                    out.writeBoolean(entry.event != null);
                    if (entry.event != null) {
                        writeString(out, entry.event.token);
                        writeString(out, entry.event.occurrenceKey);
                        out.writeLong(entry.event.atMillis);
                    }
                }
                out.writeInt(state.retired.size());
                for (Retirement item : state.retired) {
                    out.writeInt(item.id);
                    writeString(out, item.seriesId);
                }
            }
            return bytes.toByteArray();
        }

        private static State decode(byte[] bytes) throws IOException {
            try (DataInputStream input = new DataInputStream(new ByteArrayInputStream(bytes))) {
                boolean enabled = input.readBoolean();
                int count = readCount(input, CAPACITY);
                Map<String, Entry> entries = new LinkedHashMap<>();
                Set<Integer> ids = new HashSet<>();
                for (int index = 0; index < count; index++) {
                    String series = readString(input);
                    String recurrence = readString(input);
                    String start = readString(input);
                    int hour = input.readInt();
                    int minute = input.readInt();
                    int excludedCount = readCount(input, MAX_BYTES / 10);
                    List<String> excluded = new ArrayList<>();
                    for (int day = 0; day < excludedCount; day++) excluded.add(readString(input));
                    Rule rule = new Rule(series, recurrence, start, hour, minute, excluded,
                            readString(input), readString(input));
                    int id = input.readInt();
                    if (id <= ID_MIN || id > ID_MAX || !ids.add(id)) throw new IOException("Invalid reminder ID");
                    String last = readNullable(input);
                    if (last != null) civilDate(last);
                    Event event = null;
                    if (input.readBoolean()) {
                        event = new Event(id, series, readString(input), readString(input), input.readLong());
                        civilDate(event.occurrenceKey);
                        if (!enabled) throw new IOException("Disabled reminder has an event");
                    }
                    if (entries.put(series, new Entry(rule, id, event, last)) != null) {
                        throw new IOException("Duplicate reminder series");
                    }
                }
                int retiredCount = readCount(input, CAPACITY);
                List<Retirement> retired = new ArrayList<>();
                for (int index = 0; index < retiredCount; index++) {
                    int id = input.readInt();
                    if (id <= ID_MIN || id > ID_MAX) throw new IOException("Invalid retired ID");
                    retired.add(new Retirement(id, readString(input)));
                }
                if (input.read() != -1) throw new IOException("Trailing reminder state");
                return new State(enabled, entries, retired);
            } catch (EOFException error) {
                throw new IOException("Truncated reminder snapshot", error);
            }
        }

        private static int readCount(DataInputStream input, int max) throws IOException {
            int count = input.readInt();
            if (count < 0 || count > max) throw new IOException("Invalid reminder collection size");
            return count;
        }

        private static void writeNullable(DataOutputStream out, String value) throws IOException {
            out.writeBoolean(value != null);
            if (value != null) writeString(out, value);
        }

        private static String readNullable(DataInputStream input) throws IOException {
            return input.readBoolean() ? readString(input) : null;
        }

        private static void writeString(DataOutputStream out, String value) throws IOException {
            byte[] bytes = value.getBytes(StandardCharsets.UTF_8);
            if (bytes.length > MAX_STRING_BYTES) throw new IOException("Reminder field too large");
            out.writeInt(bytes.length);
            out.write(bytes);
        }

        private static String readString(DataInputStream input) throws IOException {
            int size = readCount(input, MAX_STRING_BYTES);
            byte[] bytes = new byte[size];
            input.readFully(bytes);
            return new String(bytes, StandardCharsets.UTF_8);
        }
    }
}
