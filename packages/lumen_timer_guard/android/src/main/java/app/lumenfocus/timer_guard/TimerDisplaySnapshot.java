package app.lumenfocus.timer_guard;

import java.util.HashMap;
import java.util.Locale;
import java.util.Map;

/** Read-only copy of a durable foreground timer snapshot. */
final class TimerDisplaySnapshot {
    private final String sessionId;
    private final long revision;
    private final Long generation;
    private final Long deadline;
    private final long endAt;
    private final long remainingMs;
    final boolean paused;
    final boolean allowPause;
    final boolean chinese;
    final String phase;
    final boolean capsule;

    private TimerDisplaySnapshot(Map<?, ?> data, String id, long revision, boolean capsule) {
        sessionId = id;
        this.revision = revision;
        generation = number(data.get("sourceRevision"));
        deadline = number(data.get("deadline"));
        Long end = number(data.get("endAt"));
        Long remaining = number(data.get("remainingMs"));
        endAt = end == null ? 0L : end;
        remainingMs = remaining == null ? 0L : remaining;
        paused = Boolean.TRUE.equals(data.get("paused"));
        allowPause = Boolean.TRUE.equals(data.get("allowPause"));
        chinese = Boolean.TRUE.equals(data.get("chinese"));
        phase = data.get("phase") instanceof String value ? value : "focus";
        this.capsule = capsule;
    }

    static TimerDisplaySnapshot from(Object raw) {
        if (!(raw instanceof Map<?, ?> data) || !Boolean.TRUE.equals(data.get("active"))) return null;
        if (!(data.get("sessionId") instanceof String id) || id.isEmpty()) return null;
        Long revision = number(data.get("revision"));
        if (revision == null) return null;
        Object mode = data.get("displayMode");
        if (!"floating".equals(mode) && !"capsule".equals(mode)) return null;
        return new TimerDisplaySnapshot(data, id, revision, "capsule".equals(mode));
    }

    private static Long number(Object raw) {
        return raw instanceof Integer || raw instanceof Long ? ((Number) raw).longValue() : null;
    }

    long remainingAt(long now) {
        return Math.max(0, Math.min(10_800_000, paused ? remainingMs : endAt - now));
    }

    static String clock(long remaining) {
        long seconds = (remaining + 999) / 1000;
        return String.format(Locale.ROOT, "%02d:%02d", seconds / 60, seconds % 60);
    }

    String phaseLabel() {
        return switch (phase) {
            case "shortBreak" -> chinese ? "\u77ed\u4f11\u606f" : "Short break";
            case "longBreak" -> chinese ? "\u957f\u4f11\u606f" : "Long break";
            default -> chinese ? "\u4e13\u6ce8" : "Focus";
        };
    }

    String statusLabel() {
        return paused ? (chinese ? "\u5df2\u6682\u505c" : "Paused") : phaseLabel();
    }

    String control() {
        if (generation == null || deadline == null) return null;
        return paused ? "resume" : allowPause ? "pause" : null;
    }

    // The Flutter timer still validates the complete identity in its own queue.
    Map<String, Object> command(String action, long now, boolean openApp) {
        if (action == null || !action.equals(control()) || remainingAt(now) == 0) return null;
        Map<String, Object> data = new HashMap<>();
        data.put("action", action);
        data.put("sessionId", sessionId);
        data.put("revision", revision);
        data.put("sourceRevision", generation);
        data.put("deadline", deadline);
        data.put("openApp", openApp);
        return data;
    }
}
