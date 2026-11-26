package app.lumenfocus.lumen_focus.recurring;

import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.util.Log;
import java.io.File;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.Locale;
import org.json.JSONObject;

/**
 * Read-only authority check at delivery time. A Dart DB commit and native channel
 * sync cannot share a transaction: this closes the gap when a deletion/completion
 * commits and the Flutter process dies before sending its new desired rule set.
 */
final class RecurringReminderDatabaseGuard {
    static final String DATABASE_NAME = "lumen_focus.sqlite";
    // One statement observes one SQLite snapshot, including enabled, deletion
    // exceptions and completion. Do not split it into independent racing reads.
    static final String DELIVERY_QUERY =
            "SELECT s.template_json FROM recurring_series_entries AS s "
            + "WHERE s.series_id = ? AND s.enabled = 1 "
            + "AND NOT EXISTS (SELECT 1 FROM recurrence_exceptions AS e "
            + "WHERE e.series_id = s.series_id AND e.occurrence_key = ?) "
            + "AND NOT EXISTS (SELECT 1 FROM tasks AS t "
            + "WHERE t.series_id = s.series_id AND t.occurrence_key = ? "
            + "AND t.is_completed = 1) LIMIT 1";
    private static final String TAG = "LumenRecurring";

    private RecurringReminderDatabaseGuard() { }

    static boolean allows(Context context, RecurringReminderCore.Rule rule,
                          RecurringReminderCore.Event event) {
        // connection_native.dart uses getApplicationSupportDirectory(), which
        // path_provider_android 2.3.1 maps to Context.filesDir (not databases/).
        File file = new File(context.getFilesDir(), DATABASE_NAME);
        if (!file.isFile()) {
            Log.w(TAG, "Skipping recurring notification: authoritative database is missing");
            return false;
        }
        try (SQLiteDatabase database = SQLiteDatabase.openDatabase(file.getAbsolutePath(), null,
                     SQLiteDatabase.OPEN_READONLY);
             Cursor cursor = database.rawQuery(DELIVERY_QUERY,
                     new String[] {rule.seriesId, event.occurrenceKey, event.occurrenceKey})) {
            if (!cursor.moveToFirst()) {
                Log.i(TAG, "Skipping recurring notification: series disabled, removed, excluded or completed");
                return false;
            }
            JSONObject template = new JSONObject(cursor.getString(0));
            if (!template.getString("recurrence").trim().toLowerCase(Locale.ROOT).equals(rule.recurrence)
                    || !template.getString("title").equals(rule.title)
                    || template.optBoolean("isCompleted", false)) {
                Log.i(TAG, "Skipping recurring notification: durable template has changed");
                return false;
            }
            // Dates in FocusTask.toJson() are UTC ISO strings. A changed reminder
            // time/date must not emit a stale alarm while full native sync is pending.
            ZonedDateTime reminder = Instant.parse(template.getString("reminderAt"))
                    .atZone(ZoneId.systemDefault());
            LocalDate definitionDate;
            String occurrenceKey = template.optString("occurrenceKey", null);
            if (occurrenceKey != null && !occurrenceKey.isEmpty()) {
                definitionDate = LocalDate.parse(occurrenceKey);
            } else {
                String definitionInstant = template.optString("dueAt", null);
                if (definitionInstant == null || definitionInstant.isEmpty()) {
                    definitionInstant = template.optString("reminderAt", null);
                }
                if (definitionInstant == null || definitionInstant.isEmpty()) {
                    definitionInstant = template.getString("createdAt");
                }
                definitionDate = Instant.parse(definitionInstant)
                        .atZone(ZoneId.systemDefault()).toLocalDate();
            }
            LocalDate reminderDate = reminder.toLocalDate();
            LocalDate effectiveStart = definitionDate.isAfter(reminderDate)
                    ? definitionDate : reminderDate;
            if (!effectiveStart.equals(rule.startDate)) {
                Log.i(TAG, "Skipping recurring notification: series start date has changed");
                return false;
            }
            if (reminder.getHour() != rule.hour || reminder.getMinute() != rule.minute) {
                Log.i(TAG, "Skipping recurring notification: reminder time has changed");
                return false;
            }
            return true;
        } catch (Exception error) {
            // Failure is closed for this occurrence only. The core has already armed
            // its durable successor, so a missing DB/lock/migration does not break the chain.
            Log.e(TAG, "Skipping recurring notification: cannot verify authoritative database", error);
            return false;
        }
    }
}
