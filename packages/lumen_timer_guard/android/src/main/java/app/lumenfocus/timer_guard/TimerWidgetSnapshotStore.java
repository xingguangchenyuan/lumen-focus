package app.lumenfocus.timer_guard;

import android.appwidget.AppWidgetManager;
import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.content.SharedPreferences;
import java.util.HashMap;
import java.util.Map;

/** Owns the widget's app-private durable copy; it never reads foreground-task preferences. */
final class TimerWidgetSnapshotStore {
    private static final String PREFERENCES = "lumen_timer_widget_snapshot_v1";
    private static final String ACTIVE = "active";
    private static final String PAUSED = "paused";
    private static final String CHINESE = "chinese";
    private static final String SESSION_ID = "sessionId";
    private static final String TASK_TITLE = "taskTitle";
    private static final String PHASE = "phase";
    private static final String REVISION = "revision";
    private static final String SOURCE_REVISION = "sourceRevision";
    private static final String END_AT = "endAt";
    private static final String REMAINING_MS = "remainingMs";
    private static final String HAS_SNAPSHOT = "hasSnapshot";

    private TimerWidgetSnapshotStore() {}

    static void publish(Context context, Object raw) {
        TimerWidgetSnapshot snapshot = TimerWidgetSnapshot.from(raw);
        if (snapshot == null) throw new IllegalArgumentException("Invalid timer widget snapshot");
        SharedPreferences preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE);
        SharedPreferences.Editor edit = preferences.edit()
                .putBoolean(HAS_SNAPSHOT, true)
                .putBoolean(ACTIVE, snapshot.active)
                .putBoolean(PAUSED, snapshot.paused)
                .putBoolean(CHINESE, snapshot.chinese)
                .putString(PHASE, snapshot.phase)
                .putLong(REVISION, snapshot.revision)
                .putLong(SOURCE_REVISION, snapshot.sourceRevision)
                .putLong(END_AT, snapshot.endAt)
                .putLong(REMAINING_MS, snapshot.remainingMs);
        if (snapshot.sessionId == null) edit.remove(SESSION_ID);
        else edit.putString(SESSION_ID, snapshot.sessionId);
        if (snapshot.taskTitle == null) edit.remove(TASK_TITLE);
        else edit.putString(TASK_TITLE, snapshot.taskTitle);
        if (!edit.commit()) throw new IllegalStateException("Timer widget snapshot could not be saved");
        updateWidgets(context, snapshot);
        scheduleExpiry(context, snapshot);
    }

    static TimerWidgetSnapshot read(Context context) {
        SharedPreferences preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE);
        if (!preferences.getBoolean(HAS_SNAPSHOT, false)) return null;
        Map<String, Object> values = new HashMap<>();
        values.put("active", preferences.getBoolean(ACTIVE, false));
        values.put("paused", preferences.getBoolean(PAUSED, false));
        values.put("chinese", preferences.getBoolean(CHINESE, false));
        values.put("sessionId", preferences.getString(SESSION_ID, null));
        values.put("taskTitle", preferences.getString(TASK_TITLE, null));
        values.put("phase", preferences.getString(PHASE, "focus"));
        values.put("revision", preferences.getLong(REVISION, 0L));
        values.put("sourceRevision", preferences.getLong(SOURCE_REVISION, 0L));
        values.put("endAt", preferences.getLong(END_AT, 0L));
        values.put("remainingMs", preferences.getLong(REMAINING_MS, 0L));
        return TimerWidgetSnapshot.from(values);
    }

    private static void updateWidgets(Context context, TimerWidgetSnapshot snapshot) {
        AppWidgetManager manager = AppWidgetManager.getInstance(context);
        int[] ids = manager.getAppWidgetIds(new ComponentName(context, LumenTimerWidgetProvider.class));
        if (ids.length > 0) LumenTimerWidgetProvider.update(context, manager, ids, snapshot);
    }

    // Chronometer does not stop at zero on every launcher. Switch to the idle
    // face when the deadline arrives, even if Flutter is no longer running.
    static void scheduleExpiry(Context context, TimerWidgetSnapshot snapshot) {
        AlarmManager alarms = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        if (alarms == null) return;
        AppWidgetManager manager = AppWidgetManager.getInstance(context);
        if (manager.getAppWidgetIds(new ComponentName(context, LumenTimerWidgetProvider.class)).length == 0) return;
        Intent intent = new Intent(context, LumenTimerWidgetProvider.class)
                .setAction(LumenTimerWidgetProvider.EXPIRE_ACTION);
        PendingIntent pending = PendingIntent.getBroadcast(context, 0, intent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        alarms.cancel(pending);
        if (!snapshot.active || snapshot.paused || snapshot.endAt <= System.currentTimeMillis()) return;
        try {
            if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, snapshot.endAt, pending);
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, snapshot.endAt, pending);
            }
        } catch (SecurityException denied) {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, snapshot.endAt, pending);
        }
    }
}
