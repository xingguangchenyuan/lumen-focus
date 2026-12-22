package app.lumenfocus.timer_guard;

import android.app.PendingIntent;
import android.app.AlarmManager;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.os.SystemClock;
import android.widget.RemoteViews;

/** Home-screen timer surface. The system can create it without starting Flutter. */
public final class LumenTimerWidgetProvider extends AppWidgetProvider {
    private static final String WIDGET_ACTION = "app.lumenfocus.timer_widget.OPEN_FOCUS";
    static final String EXPIRE_ACTION = "app.lumenfocus.timer_widget.EXPIRE";

    @Override public void onReceive(Context context, Intent intent) {
        super.onReceive(context, intent);
        if (EXPIRE_ACTION.equals(intent.getAction())) {
            AppWidgetManager manager = AppWidgetManager.getInstance(context);
            int[] ids = manager.getAppWidgetIds(
                    new ComponentName(context, LumenTimerWidgetProvider.class));
            if (ids.length > 0) update(context, manager, ids, TimerWidgetSnapshotStore.read(context));
        }
    }

    @Override public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {
        TimerWidgetSnapshot snapshot = TimerWidgetSnapshotStore.read(context);
        update(context, manager, ids, snapshot);
        if (snapshot != null) TimerWidgetSnapshotStore.scheduleExpiry(context, snapshot);
    }

    @Override public void onDisabled(Context context) {
        AlarmManager alarms = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        if (alarms != null) {
            Intent intent = new Intent(context, LumenTimerWidgetProvider.class).setAction(EXPIRE_ACTION);
            PendingIntent pending = PendingIntent.getBroadcast(context, 0, intent,
                    PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
            if (pending != null) alarms.cancel(pending);
        }
    }

    static void update(Context context, AppWidgetManager manager, int[] ids, TimerWidgetSnapshot snapshot) {
        RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.lumen_timer_widget);
        views.setOnClickPendingIntent(R.id.widget_root, focusPendingIntent(context));
        long now = System.currentTimeMillis();
        boolean running = snapshot != null && snapshot.isVisible(now) && !snapshot.paused;
        boolean paused = snapshot != null && snapshot.isVisible(now) && snapshot.paused;
        boolean active = running || paused;
        boolean chinese = snapshot != null && snapshot.chinese;
        String taskTitle = active ? snapshot.taskTitle : null;
        views.setTextViewText(R.id.widget_task,
                taskTitle == null || taskTitle.isEmpty()
                        ? (chinese ? "轻轻开始，慢慢进入状态" : "A moment to settle in")
                        : taskTitle);

        if (!active) {
            views.setTextViewText(R.id.widget_phase, chinese ? "LUMEN · 计时" : "LUMEN · TIMER");
            views.setTextViewText(R.id.widget_timer_static, "--:--");
            views.setViewVisibility(R.id.widget_timer_static, android.view.View.VISIBLE);
            views.setViewVisibility(R.id.widget_timer, android.view.View.GONE);
            views.setTextViewText(R.id.widget_status, chinese ? "准备开始专注" : "Ready to focus");
            views.setInt(R.id.widget_status, "setTextColor", context.getColor(R.color.widget_muted));
        } else {
            String phase = phase(snapshot, chinese);
            long remaining = snapshot.remainingAt(now);
            views.setTextViewText(R.id.widget_phase, phase);
            views.setTextViewText(R.id.widget_status,
                    paused ? (chinese ? "已暂停 · 点击打开计时" : "Paused · Tap to open")
                            : (chinese ? "专注进行中 · 点击打开计时" : "In session · Tap to open"));
            views.setInt(R.id.widget_status, "setTextColor", context.getColor(R.color.widget_muted));
            views.setInt(R.id.widget_timer_static, "setTextColor", timerColor(context, snapshot, paused));
            views.setInt(R.id.widget_timer, "setTextColor", timerColor(context, snapshot, false));
            if (running) {
                views.setViewVisibility(R.id.widget_timer_static, android.view.View.GONE);
                views.setViewVisibility(R.id.widget_timer, android.view.View.VISIBLE);
                long base = SystemClock.elapsedRealtime() + remaining;
                views.setChronometer(R.id.widget_timer, base, "%s", true);
                if (Build.VERSION.SDK_INT >= 24) views.setChronometerCountDown(R.id.widget_timer, true);
            } else {
                views.setViewVisibility(R.id.widget_timer, android.view.View.GONE);
                views.setTextViewText(R.id.widget_timer_static, TimerWidgetSnapshot.clock(remaining));
                views.setViewVisibility(R.id.widget_timer_static, android.view.View.VISIBLE);
            }
        }
        manager.updateAppWidget(ids, views);
    }

    private static PendingIntent focusPendingIntent(Context context) {
        Intent intent = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
        if (intent == null) intent = new Intent();
        intent.setComponent(new ComponentName(context.getPackageName(), context.getPackageName() + ".MainActivity"));
        intent.setAction(WIDGET_ACTION);
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        intent.putExtra(LumenTimerGuardPlugin.EXTRA_SHOW_FOCUS, true);
        return PendingIntent.getActivity(context, 0, intent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    private static String phase(TimerWidgetSnapshot snapshot, boolean chinese) {
        return switch (snapshot.phase) {
            case "shortBreak" -> chinese ? "短休息" : "Short break";
            case "longBreak" -> chinese ? "长休息" : "Long break";
            default -> chinese ? "专注" : "Focus";
        };
    }

    private static int timerColor(Context context, TimerWidgetSnapshot snapshot, boolean paused) {
        if (paused) return context.getColor(R.color.widget_paused);
        return "focus".equals(snapshot.phase)
                ? context.getColor(R.color.widget_focus)
                : context.getColor(R.color.widget_rest);
    }
}
