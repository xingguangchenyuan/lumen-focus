package app.lumenfocus.timer_guard;

import java.util.HashMap;
import java.util.Map;

public final class TimerDisplaySnapshotTest {
    public static void main(String[] args) {
        var data = new HashMap<String, Object>();
        data.put("sessionId", "focus-1");
        data.put("revision", 3);
        data.put("sourceRevision", 8);
        data.put("active", true);
        data.put("allowPause", true);
        data.put("deadline", 8_250L);
        data.put("endAt", 8_250L);
        data.put("remainingMs", 25_000);
        data.put("displayMode", "off");
        check(TimerDisplaySnapshot.from(data) == null, "off does not render a window");
        data.put("displayMode", "floating");
        var running = TimerDisplaySnapshot.from(data);
        check(running != null && !running.capsule, "floating snapshot is accepted");
        check(running.remainingAt(7_000) == 1_250, "running snapshot uses its deadline, not the cached remainder");
        check("00:02".equals(TimerDisplaySnapshot.clock(running.remainingAt(7_000))), "seconds round up");
        check("00:01".equals(TimerDisplaySnapshot.clock(running.remainingAt(8_249))), "last millisecond stays visible");
        check(running.remainingAt(8_250) == 0, "countdown expires at the deadline");
        var command = running.command("pause", 8_249, false);
        check(Map.of("action", "pause", "sessionId", "focus-1", "revision", 3L,
                "sourceRevision", 8L, "deadline", 8_250L, "openApp", false).equals(command),
                "pause includes the session and control identity");
        check(running.command("pause", 8_250, false) == null, "expired pause is ignored");
        check(running.command("resume", 8_000, false) == null, "running cannot resume");
        data.put("allowPause", false);
        check(TimerDisplaySnapshot.from(data).control() == null, "strict focus has no pause action");

        data.put("displayMode", "capsule");
        data.put("phase", "shortBreak");
        data.put("paused", true);
        data.remove("endAt");
        var paused = TimerDisplaySnapshot.from(data);
        check(paused != null && paused.capsule, "capsule snapshot is accepted");
        check(paused.remainingAt(100_000) == 25_000 && paused.remainingAt(200_000) == 25_000,
                "paused timer keeps its remaining time");
        check("Paused".equals(paused.statusLabel()) && "Short break".equals(paused.phaseLabel()),
                "paused and phase labels remain distinct");
        check(Boolean.TRUE.equals(paused.command("resume", 200_000, true).get("openApp")), "cold resume has an app fallback");
        data.put("active", false);
        check(TimerDisplaySnapshot.from(data) == null, "inactive timer removes the window");
        System.out.println("Timer display snapshot checks passed.");
    }

    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }
}
