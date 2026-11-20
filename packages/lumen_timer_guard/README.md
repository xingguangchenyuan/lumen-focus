# Lumen timer guard

A Java-only Flutter plugin for one process-local Android lease shared by the UI and foreground-task Flutter engines. It is a FIFO `LeaseRegistry`, not a Dart singleton or an OS file lock. It adds no Android permission and no Kotlin Gradle Plugin.

```dart
import 'package:lumen_timer_guard/lumen_timer_guard.dart';

await TimerServiceGuard.run(() async {
  // Reload persisted state after acquiring the lease.
  // Compare the expected session/generation, then perform the full native
  // read / start / update / stop and persisted-snapshot transaction here.
});
```

`AtomicTimerGuard.run<T>` is the injection boundary; tests can pass a fake to `TimerServiceGuard.run(action, guard: fake)`. Nested guard calls in the same asynchronous zone throw instead of waiting: the protocol is non-reentrant. The default implementation directly calls the callback outside Android. On supported Android, a missing native plugin, failed acquisition or invalid token never falls back to unguarded work.

## Native ownership

The adapter has one static registry per Android process. Each plugin attachment receives a distinct owner. Every lease is a fresh random token bound to that owner; stale, wrong-owner and duplicate release calls cannot unlock a later lease. Acquisition is submitted to a single asynchronous executor and completes via the main Handler, without waiting on the Android platform thread. Pending owners are served FIFO.

Engine detach first closes the owner and cancels its queued acquisitions. Active release is posted behind a main-looper barrier to let already-enqueued local platform calls run before another engine enters. This barrier is **not** an ActivityManager/service-callback flush or an OS restart guarantee. The final detach release handles a destroyed isolate that never executes Dart `finally`.

There is intentionally no lease TTL: expiring a live lease could overlap a still-running native mutation. An acquire/release transport failure is a guard/liveness failure, not evidence that an end notification was delivered. If an engine remains alive after a failed release method, waiters may remain blocked until that owner detaches. Callers should fail closed for foreground mutations while retaining their independent scheduled end notification. Fresh snapshot and session/generation validation remain required inside every critical section.

## Foreground-task integration evidence

In pinned `flutter_foreground_task` 11.0.3, `ForegroundTask.kt` constructs `FlutterEngine(context)`. The installed Flutter engine bytecode defaults that constructor's automatic-registration flag to true and calls `GeneratedPluginRegister.registerGeneratedPlugins` when the loader enables it. A root `flutter pub get` includes this path dependency in the generated Android plugin metadata.

The pinned foreground service sets `isRunningService=true` before `createForegroundTask()` and sets it false in `stopForegroundService()` without waiting for the Dart `onDestroy` result. Its method handler acknowledges start/update/stop after issuing the manager call; the Dart wrapper then polls the native running flag. This avoids making a main-engine held lease depend on the worker acquiring that lease in `onStart`/`onDestroy`. Real engine registration, lock-screen and OS lifecycle behavior still require Android device validation.

## Android timer display

The foreground-task engine publishes the timer snapshot to the `lumen_focus/timer_display` channel under the same lease. The process-local controller owns at most one visible overlay, checks the optional draw-over-other-apps permission, and removes its window when the owning engine detaches. The app declares the overlay permission; the package itself does not request it. The fixed top capsule and draggable window are two layouts of the same view, not system Live Updates.

## Checks

```powershell
pwsh -NoProfile -File packages/lumen_timer_guard/test/run_registry_checks.ps1
flutter test test/platform/timer_guard_test.dart --no-pub --concurrency=1
```

The plain-JDK suite checks FIFO, wrong/stale/double release, deferred detach, pending cancellation, 200 close/acquire races and 600 competing transactions. It does not load Android or Flutter, create a key store, or mutate the user's environment.
