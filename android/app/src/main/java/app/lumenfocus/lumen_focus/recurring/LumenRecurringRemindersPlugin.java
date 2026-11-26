package app.lumenfocus.lumen_focus.recurring;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/** Full desired-set sync; the Dart wire contract stays intentionally small. */
public final class LumenRecurringRemindersPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private MethodChannel channel;
    private Context context;
    private final Handler main = new Handler(Looper.getMainLooper());

    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "app.lumenfocus/recurring_reminders");
        channel.setMethodCallHandler(this);
    }

    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        channel = null;
        context = null;
    }

    @Override public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        if (!"sync".equals(call.method)) {
            result.notImplemented();
            return;
        }
        Context application = context;
        RecurringReminderScheduler.execute(() -> {
            try {
                Map<?, ?> args = map(call.arguments, "arguments");
                Object enabled = args.get("enabled");
                if (!(enabled instanceof Boolean)) throw new IllegalArgumentException("enabled must be boolean");
                Object rules = args.get("rules");
                if (!(rules instanceof List<?>)) throw new IllegalArgumentException("rules must be a list");
                List<RecurringReminderCore.Rule> parsed = new ArrayList<>();
                for (Object value : (List<?>) rules) parsed.add(parseRule(map(value, "rule")));
                new RecurringReminderScheduler(application).sync(parsed, (Boolean) enabled);
                main.post(() -> result.success(null));
            } catch (Exception error) {
                main.post(() -> result.error("recurring_reminder_sync_failed", error.getMessage(), null));
            }
        });
    }

    private static RecurringReminderCore.Rule parseRule(Map<?, ?> rule) {
        Object dates = rule.get("excludedDates");
        if (!(dates instanceof List<?>)) throw new IllegalArgumentException("excludedDates must be a list");
        List<String> excluded = new ArrayList<>();
        for (Object date : (List<?>) dates) {
            if (!(date instanceof String)) throw new IllegalArgumentException("Excluded date must be a string");
            excluded.add((String) date);
        }
        return new RecurringReminderCore.Rule(string(rule, "seriesId"), string(rule, "recurrence"),
                string(rule, "startDate"), integer(rule, "hour"), integer(rule, "minute"), excluded,
                string(rule, "title"), string(rule, "body"));
    }

    private static Map<?, ?> map(Object value, String name) {
        if (!(value instanceof Map<?, ?>)) throw new IllegalArgumentException(name + " must be a map");
        return (Map<?, ?>) value;
    }

    private static String string(Map<?, ?> values, String name) {
        Object value = values.get(name);
        if (!(value instanceof String)) throw new IllegalArgumentException(name + " must be a string");
        return (String) value;
    }

    private static int integer(Map<?, ?> values, String name) {
        Object value = values.get(name);
        if (!(value instanceof Integer)) throw new IllegalArgumentException(name + " must be an integer");
        return (Integer) value;
    }
}
