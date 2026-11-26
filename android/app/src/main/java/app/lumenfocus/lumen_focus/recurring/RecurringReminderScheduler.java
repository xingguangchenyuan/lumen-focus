package app.lumenfocus.lumen_focus.recurring;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.SystemClock;
import android.util.Log;
import app.lumenfocus.lumen_focus.MainActivity;
import app.lumenfocus.lumen_focus.R;
import java.io.File;
import java.time.ZoneId;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONObject;

/** Android boundary only. The core owns all durable rules and transition decisions. */
final class RecurringReminderScheduler implements RecurringReminderCore.Platform {
    static final String ACTION_FIRE = "app.lumenfocus.recurring.FIRE";
    static final String ACTION_RECOVER = "app.lumenfocus.recurring.RECOVER";
    static final String EXTRA_ID = "recurringId";
    static final String EXTRA_SERIES = "seriesId";
    static final String EXTRA_TOKEN = "recurringToken";
    static final String EXTRA_OCCURRENCE = "occurrenceKey";
    static final String EXTRA_AT = "recurringAtMillis";
    private static final String TAG = "LumenRecurring";
    private static final String CHANNEL_ID = "lumen_plans";
    private static final long REPAIR_INTERVAL = 6 * 60 * 60 * 1000L;
    private static final ExecutorService EXECUTOR = Executors.newSingleThreadExecutor();
    private final Context context;
    private final AlarmManager alarms;
    private final NotificationManager notifications;
    private final RecurringReminderCore core;

    RecurringReminderScheduler(Context context) {
        this.context = context.getApplicationContext();
        this.alarms = (AlarmManager) this.context.getSystemService(Context.ALARM_SERVICE);
        this.notifications = (NotificationManager) this.context.getSystemService(Context.NOTIFICATION_SERVICE);
        this.core = new RecurringReminderCore(new RecurringReminderCore.FileStore(
                new File(this.context.getNoBackupFilesDir(), "recurring-reminders.bin")), this);
    }

    static void execute(Runnable work) {
        EXECUTOR.execute(work);
    }

    void sync(List<RecurringReminderCore.Rule> rules, boolean enabled) throws Exception {
        core.sync(rules, enabled, System.currentTimeMillis(), ZoneId.systemDefault());
    }

    void receive(Intent intent) throws Exception {
        String action = intent.getAction();
        if (ACTION_FIRE.equals(action)) {
            String series = intent.getStringExtra(EXTRA_SERIES);
            String token = intent.getStringExtra(EXTRA_TOKEN);
            String occurrence = intent.getStringExtra(EXTRA_OCCURRENCE);
            if (series == null || token == null || occurrence == null) return;
            RecurringReminderCore.Event event = new RecurringReminderCore.Event(
                    intent.getIntExtra(EXTRA_ID, 0), series, token, occurrence,
                    intent.getLongExtra(EXTRA_AT, Long.MIN_VALUE));
            if (!core.receive(event, System.currentTimeMillis(), ZoneId.systemDefault())) {
                // Stale queued events never notify. Replaying the durable desired set also
                // recovers a possible time-zone change that raced its system broadcast.
                core.reconcile(System.currentTimeMillis(), ZoneId.systemDefault(), false);
            }
        } else {
            boolean clockChanged = Intent.ACTION_TIME_CHANGED.equals(action)
                    || Intent.ACTION_TIMEZONE_CHANGED.equals(action);
            core.reconcile(System.currentTimeMillis(), ZoneId.systemDefault(), clockChanged);
        }
    }

    @Override public void ensureRecovery() {
        Intent intent = new Intent(context, RecurringReminderReceiver.class).setAction(ACTION_RECOVER);
        PendingIntent recovery = PendingIntent.getBroadcast(context, RecurringReminderCore.RECOVERY_ID,
                intent, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        // This system-owned repeating alarm survives application process death. It is a
        // transaction-repair safety net, not a finite horizon of materialized occurrences.
        // It needs neither POST_NOTIFICATIONS nor SCHEDULE_EXACT_ALARM permission.
        alarms.setInexactRepeating(AlarmManager.ELAPSED_REALTIME_WAKEUP,
                SystemClock.elapsedRealtime() + REPAIR_INTERVAL, REPAIR_INTERVAL, recovery);
    }

    @Override public void cancelRecovery() {
        Intent intent = new Intent(context, RecurringReminderReceiver.class).setAction(ACTION_RECOVER);
        PendingIntent recovery = PendingIntent.getBroadcast(context, RecurringReminderCore.RECOVERY_ID,
                intent, PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
        if (recovery != null) {
            alarms.cancel(recovery);
            recovery.cancel();
        }
    }

    private Intent eventIntent(int id, String seriesId) {
        return new Intent(context, RecurringReminderReceiver.class)
                .setAction(ACTION_FIRE)
                .setData(new Uri.Builder().scheme("lumen-recurring").authority(context.getPackageName())
                        .appendPath(seriesId).build())
                .putExtra(EXTRA_ID, id);
    }

    @Override public void schedule(RecurringReminderCore.Event event) {
        Intent intent = eventIntent(event.id, event.seriesId)
                .putExtra(EXTRA_SERIES, event.seriesId)
                .putExtra(EXTRA_TOKEN, event.token)
                .putExtra(EXTRA_OCCURRENCE, event.occurrenceKey)
                .putExtra(EXTRA_AT, event.atMillis);
        PendingIntent pending = PendingIntent.getBroadcast(context, event.id, intent,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        long triggerAt = Math.max(event.atMillis, System.currentTimeMillis() + 100L);
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
            try {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending);
                return;
            } catch (SecurityException error) {
                // The grant can change between canScheduleExactAlarms() and this IPC.
                Log.w(TAG, "Exact alarm grant changed; using an inexact alarm", error);
            }
        }
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending);
    }

    @Override public void cancel(int id, String seriesId) {
        PendingIntent pending = PendingIntent.getBroadcast(context, id, eventIntent(id, seriesId),
                PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
        if (pending != null) {
            alarms.cancel(pending);
            pending.cancel();
        }
    }

    @Override public void cancelNotification(int id) {
        notifications.cancel(id);
        // Cancel the old tap as well, so a removed series has no live PendingIntent.
        PendingIntent tap = PendingIntent.getActivity(context, id, tapIntent(),
                PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
        if (tap != null) tap.cancel();
    }

    private Intent tapIntent() {
        return new Intent(context, MainActivity.class)
                .setAction("SELECT_NOTIFICATION")
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
    }

    @Override public void notify(RecurringReminderCore.Rule rule, RecurringReminderCore.Event event)
            throws Exception {
        if (!RecurringReminderDatabaseGuard.allows(context, rule, event)) return;
        // These are the exact action/extra keys used by flutter_local_notifications 22.3.3:
        // createNotification(), extractNotificationResponseMap(), getNotificationAppLaunchDetails()
        // and onNewIntent(). FlutterActivity dispatches the warm intent to that plugin.
        JSONObject payload = new JSONObject()
                .put("kind", "showFocus")
                .put("seriesId", rule.seriesId)
                .put("occurrenceKey", event.occurrenceKey);
        Intent tap = tapIntent().putExtra("notificationId", event.id)
                .putExtra("payload", payload.toString());
        PendingIntent content = PendingIntent.getActivity(context, event.id, tap,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        Notification.Builder builder;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel channel = new NotificationChannel(CHANNEL_ID,
                    context.getString(R.string.recurring_reminder_channel_name),
                    NotificationManager.IMPORTANCE_HIGH);
            channel.setDescription(context.getString(R.string.recurring_reminder_channel_description));
            notifications.createNotificationChannel(channel);
            builder = new Notification.Builder(context, CHANNEL_ID);
        } else {
            builder = new Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH);
        }
        Notification notification = builder.setSmallIcon(R.drawable.ic_stat_lumen)
                .setContentTitle(rule.title).setContentText(rule.body)
                .setStyle(new Notification.BigTextStyle().bigText(rule.body))
                .setContentIntent(content).setAutoCancel(true)
                .setCategory(Notification.CATEGORY_REMINDER)
                .setDefaults(Notification.DEFAULT_ALL).setShowWhen(true)
                .setWhen(event.atMillis).build();
        // A disabled channel / denied notification permission can suppress or throw here.
        // The core already durably advanced and armed the successor before this method.
        notifications.notify(event.id, notification);
    }

    @Override public void reportFailure(String operation, Exception error) {
        Log.e(TAG, "Recurring reminder " + operation + " failed; durable state will be retried", error);
    }
}
