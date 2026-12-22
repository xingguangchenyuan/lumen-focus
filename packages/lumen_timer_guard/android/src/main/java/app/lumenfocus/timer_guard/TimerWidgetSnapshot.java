package app.lumenfocus.timer_guard;

import java.util.Locale;
import java.util.Map;

/** Small validated view of the app-private snapshot rendered by the home widget. */
final class TimerWidgetSnapshot {
    final boolean active;
    final boolean paused;
    final boolean chinese;
    final String sessionId;
    final String taskTitle;
    final String phase;
    final long revision;
    final long sourceRevision;
    final long endAt;
    final long remainingMs;

    private TimerWidgetSnapshot(Map<?, ?> data) {
        active = Boolean.TRUE.equals(data.get("active"));
        paused = Boolean.TRUE.equals(data.get("paused"));
        chinese = Boolean.TRUE.equals(data.get("chinese"));
        sessionId = data.get("sessionId") instanceof String value ? value : null;
        taskTitle = data.get("taskTitle") instanceof String value ? value.trim() : null;
        phase = data.get("phase") instanceof String value ? value : "focus";
        revision = number(data.get("revision"), 0L);
        sourceRevision = number(data.get("sourceRevision"), 0L);
        endAt = number(data.get("endAt"), 0L);
        remainingMs = number(data.get("remainingMs"), 0L);
    }

    static TimerWidgetSnapshot from(Object raw) {
        if (!(raw instanceof Map<?, ?> data)) return null;
        if (Boolean.TRUE.equals(data.get("active"))) {
            if (!(data.get("sessionId") instanceof String id) || id.isEmpty()) return null;
            if (!Boolean.TRUE.equals(data.get("paused")) && number(data.get("endAt"), 0L) <= 0L) return null;
        }
        return new TimerWidgetSnapshot(data);
    }

    long remainingAt(long now) {
        if (!active) return 0L;
        long value = paused ? remainingMs : endAt - now;
        return Math.max(0L, Math.min(43_200_000L, value));
    }

    boolean isVisible(long now) {
        return active && (paused || remainingAt(now) > 0L);
    }

    static String clock(long milliseconds) {
        long seconds = Math.max(0L, (milliseconds + 999L) / 1000L);
        long hours = seconds / 3600L;
        long minutes = (seconds / 60L) % 60L;
        long remainder = seconds % 60L;
        return hours > 0L
                ? String.format(Locale.ROOT, "%d:%02d:%02d", hours, minutes, remainder)
                : String.format(Locale.ROOT, "%02d:%02d", seconds / 60L, remainder);
    }

    private static long number(Object value, long fallback) {
        return value instanceof Number ? ((Number) value).longValue() : fallback;
    }
}
