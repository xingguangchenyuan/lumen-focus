package app.lumenfocus.timer_guard;

import android.app.Activity;
import android.app.Application;
import android.app.AppOpsManager;
import android.app.KeyguardManager;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.PowerManager;
import android.provider.Settings;
import android.util.Log;
import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.Set;

/** Process-local window owned by the current foreground-service engine. Main looper only. */
final class TimerDisplayController implements Application.ActivityLifecycleCallbacks {
    private static final String TAG = "LumenTimerDisplay";
    private static TimerDisplayController instance;

    static TimerDisplayController get(Context context) {
        if (instance == null) instance = new TimerDisplayController((Application) context.getApplicationContext());
        return instance;
    }

    private final Application app;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Set<Activity> created = Collections.newSetFromMap(new IdentityHashMap<>());
    private final Set<Activity> started = Collections.newSetFromMap(new IdentityHashMap<>());
    private Activity resumed;
    private boolean openingSettings;
    private TimerOverlay window;
    private TimerDisplaySnapshot snapshot;
    private LumenTimerGuardPlugin owner;

    private TimerDisplayController(Application app) {
        this.app = app;
        app.registerActivityLifecycleCallbacks(this);
        BroadcastReceiver screen = new BroadcastReceiver() {
            @Override public void onReceive(Context context, Intent intent) {
                if (Intent.ACTION_SCREEN_OFF.equals(intent.getAction())) {
                    if (window != null) window.hide();
                } else {
                    refresh();
                }
            }
        };
        IntentFilter filter = new IntentFilter(Intent.ACTION_SCREEN_OFF);
        filter.addAction(Intent.ACTION_SCREEN_ON);
        filter.addAction(Intent.ACTION_USER_PRESENT);
        filter.addAction(Intent.ACTION_CONFIGURATION_CHANGED);
        if (Build.VERSION.SDK_INT >= 33) {
            app.registerReceiver(screen, filter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            app.registerReceiver(screen, filter);
        }
        AppOpsManager appOps = app.getSystemService(AppOpsManager.class);
        if (appOps != null) {
            try {
                appOps.startWatchingMode(AppOpsManager.OPSTR_SYSTEM_ALERT_WINDOW, app.getPackageName(),
                        (op, pkg) -> main.post(this::refresh));
            } catch (RuntimeException error) {
                Log.w(TAG, "Could not observe overlay permission changes", error);
            }
        }
    }

    boolean canDrawOverlays() {
        return Settings.canDrawOverlays(app);
    }

    void openOverlaySettings() {
        Activity current = resumed;
        if (current == null) throw new IllegalStateException("Open overlay settings from the visible app");
        openingSettings = true;
        refresh();
        try {
            try {
                current.startActivity(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        Uri.fromParts("package", app.getPackageName(), null)));
            } catch (android.content.ActivityNotFoundException ignored) {
                current.startActivity(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION));
            }
        } catch (RuntimeException error) {
            openingSettings = false;
            refresh();
            throw error;
        }
    }

    void sync(LumenTimerGuardPlugin caller, Object data) {
        snapshot = TimerDisplaySnapshot.from(data);
        owner = snapshot == null ? null : caller;
        refresh();
    }

    void detach(LumenTimerGuardPlugin caller) {
        if (owner == caller) sync(caller, null);
    }

    private void refresh() {
        PowerManager power = app.getSystemService(PowerManager.class);
        KeyguardManager keyguard = app.getSystemService(KeyguardManager.class);
        if (snapshot == null || !started.isEmpty() || openingSettings
                || snapshot.remainingAt(System.currentTimeMillis()) == 0
                || (power != null && !power.isInteractive())
                || (keyguard != null && keyguard.isKeyguardLocked()) || !canDrawOverlays()) {
            if (window != null) window.hide();
            return;
        }
        if (window == null) window = new TimerOverlay(app, this::openFocusFromOverlay, this::control);
        window.show(snapshot);
    }

    private void control(TimerDisplaySnapshot rendered, String action) {
        if (rendered == snapshot && owner != null && canDrawOverlays()) {
            var command = rendered.command(action, System.currentTimeMillis(), created.isEmpty());
            if (command != null) owner.sendDisplayControl(command);
        }
    }

    private void openFocusFromOverlay() {
        if (canDrawOverlays()) openFocus();
    }

    // Notification returns also use this entry and do not require overlay
    // permission. Reuse MainActivity instead of starting another FlutterEngine.
    void openFocus() {
        Intent intent = app.getPackageManager().getLaunchIntentForPackage(app.getPackageName());
        if (intent == null) return;
        intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        intent.putExtra(LumenTimerGuardPlugin.EXTRA_SHOW_FOCUS, true);
        try {
            app.startActivity(intent);
        } catch (RuntimeException error) {
            Log.w(TAG, "Could not open the focus view", error);
        }
    }

    @Override public void onActivityCreated(Activity activity, Bundle state) {
        created.add(activity);
    }
    @Override public void onActivityStarted(Activity activity) {
        // Flutter may register the plugin during the Activity's creation.
        created.add(activity);
        started.add(activity);
        refresh();
    }
    @Override public void onActivityResumed(Activity activity) {
        resumed = activity;
        openingSettings = false;
        refresh();
    }
    @Override public void onActivityPaused(Activity activity) {
        if (resumed == activity) resumed = null;
    }
    @Override public void onActivityStopped(Activity activity) {
        started.remove(activity);
        refresh();
    }
    @Override public void onActivitySaveInstanceState(Activity activity, Bundle state) {}
    @Override public void onActivityDestroyed(Activity activity) {
        created.remove(activity);
        started.remove(activity);
        if (resumed == activity) resumed = null;
        if (started.isEmpty() && !openingSettings) refresh();
    }
}
