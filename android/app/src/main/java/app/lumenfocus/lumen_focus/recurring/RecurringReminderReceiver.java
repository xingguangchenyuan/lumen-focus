package app.lumenfocus.lumen_focus.recurring;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

/** Never starts Flutter: Android can resume the durable chain in a brand-new process. */
public final class RecurringReminderReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context, Intent intent) {
        if (intent == null) return;
        PendingResult pending = goAsync();
        Context application = context.getApplicationContext();
        RecurringReminderScheduler.execute(() -> {
            try {
                new RecurringReminderScheduler(application).receive(intent);
            } catch (Exception error) {
                Log.e("LumenRecurring", "Cannot resume recurring reminders", error);
            } finally {
                pending.finish();
            }
        });
    }
}
