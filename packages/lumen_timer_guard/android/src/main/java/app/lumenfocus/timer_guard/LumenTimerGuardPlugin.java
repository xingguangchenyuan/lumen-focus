package app.lumenfocus.timer_guard;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Small Java-only adapter shared by the UI and foreground-task engines. */
public final class LumenTimerGuardPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    public static final String EXTRA_SHOW_FOCUS = "app.lumenfocus.timer.SHOW_FOCUS";
    private static final LeaseRegistry REGISTRY = new LeaseRegistry();
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static final ExecutorService ACQUIRES = Executors.newSingleThreadExecutor(runnable -> {
        Thread worker = new Thread(runnable, "lumen-timer-guard");
        worker.setDaemon(true);
        return worker;
    });

    private MethodChannel channel;
    private MethodChannel displayChannel;
    private Context app;
    private TimerDisplayController display;
    private volatile LeaseRegistry.Owner owner;

    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        owner = REGISTRY.createOwner();
        app = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "lumen_focus/timer_guard");
        channel.setMethodCallHandler(this);
        displayChannel = new MethodChannel(binding.getBinaryMessenger(), "lumen_focus/timer_display");
        displayChannel.setMethodCallHandler(this::onDisplayCall);
        // Register before the Activity starts, even if the user opens the
        // display settings for the first time while a timer is already running.
        try { display = TimerDisplayController.get(app); }
        catch (RuntimeException error) { Log.w("LumenTimerDisplay", "Overlay unavailable", error); }
    }

    private void onDisplayCall(MethodCall call, MethodChannel.Result result) {
        if (app == null) {
            result.error("engine_detached", "Timer display engine is detached.", null);
            return;
        }
        // The home widget is independent of the optional floating display.
        if ("syncWidget".equals(call.method)) {
            try {
                TimerWidgetSnapshotStore.publish(app, call.arguments);
                result.success(null);
            } catch (RuntimeException error) {
                result.error("widget_unavailable", error.getMessage(), null);
            }
            return;
        }
        if (display == null) {
            result.error("overlay_unavailable", "Timer overlay is unavailable.", null);
            return;
        }
        try {
            switch (call.method) {
                case "canDrawOverlays":
                    result.success(display.canDrawOverlays());
                    break;
                case "openOverlaySettings":
                    display.openOverlaySettings();
                    result.success(null);
                    break;
                case "openFocus":
                    display.openFocus();
                    result.success(null);
                    break;
                case "sync":
                    display.sync(this, call.arguments);
                    result.success(null);
                    break;
                default:
                    result.notImplemented();
            }
        } catch (RuntimeException error) {
            result.error("overlay_unavailable", error.getMessage(), null);
        }
    }

    void sendDisplayControl(Map<String, Object> command) {
        if (displayChannel != null) displayChannel.invokeMethod("control", command);
    }

    @Override public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        final LeaseRegistry.Owner requestOwner = owner;
        if (requestOwner == null || requestOwner.isClosed()) {
            result.error("engine_detached", "Timer guard engine is detached.", null);
            return;
        }
        if ("acquire".equals(call.method)) {
            // No Semaphore.acquire()/Future.get() can block the platform thread.
            // The one executor preserves request arrival order across engines.
            ACQUIRES.execute(() -> REGISTRY.acquire(requestOwner).whenComplete((token, error) ->
                MAIN.post(() -> {
                    if (error != null || owner != requestOwner || requestOwner.isClosed()
                            || !REGISTRY.isCurrent(requestOwner, token)) {
                        if (token != null) REGISTRY.release(requestOwner, token);
                        replyError(result, "engine_detached", "Timer guard acquire was cancelled by engine detach.");
                    } else {
                        try { result.success(token); }
                        catch (RuntimeException ignored) { REGISTRY.release(requestOwner, token); }
                    }
                })
            ));
        } else if ("release".equals(call.method)) {
            final Object supplied = call.arguments instanceof Map
                ? ((Map<?, ?>) call.arguments).get("token") : null;
            if (!(supplied instanceof String)) {
                result.error("invalid_token", "A lease token is required.", null);
                return;
            }
            result.success(REGISTRY.release(requestOwner, (String) supplied));
        } else {
            result.notImplemented();
        }
    }

    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        final LeaseRegistry.Owner detached = owner;
        owner = null;
        if (channel != null) channel.setMethodCallHandler(null);
        if (displayChannel != null) displayChannel.setMethodCallHandler(null);
        if (display != null) display.detach(this);
        displayChannel = null;
        display = null;
        app = null;
        channel = null;
        if (detached == null) return;
        REGISTRY.beginDetach(detached);
        // Platform channels and engine detach are delivered on the main looper.
        // Drain already-enqueued native commands before releasing the old lease;
        // queued acquires from this engine were already rejected above. Commands
        // from the destroyed messenger cannot start new guarded work afterwards.
        MAIN.post(() -> REGISTRY.closeOwner(detached));
    }

    private static void replyError(MethodChannel.Result result, String code, String message) {
        try { result.error(code, message, null); }
        catch (RuntimeException ignored) { /* Messenger may already be destroyed. */ }
    }
}
