import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/features/timer/providers/timer_provider.dart';
import 'package:lumen_focus/features/timer/view/focus_page.dart';
import 'package:lumen_focus/features/timer/widgets/hold_to_abandon.dart';
import 'package:lumen_focus/features/timer/widgets/timer_dial.dart';

import 'timer_provider_test.dart'
    show MemoryJournal, MemorySessions, RecordingEffects;

void main() {
  Widget host(
    Widget child, {
    Size size = const Size(360, 780),
    TextScaler textScaler = const TextScaler.linear(1.3),
  }) => MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: MediaQuery(
      data: MediaQueryData(size: size, textScaler: textScaler),
      child: Scaffold(body: Center(child: child)),
    ),
  );

  testWidgets(
    'dial swipes change phase and handle drag changes duration by minutes',
    (tester) async {
      final phases = <TimerPhase>[];
      final minutes = <int>[];
      final now = DateTime.utc(2026);
      await tester.pumpWidget(
        host(
          SizedBox.square(
            dimension: 300,
            child: TimerDial(
              state: const TimerState(),
              now: () => now,
              onExpired: () {},
              onPhaseChanged: phases.add,
              onMinutesChanged: minutes.add,
              vibration: false,
            ),
          ),
        ),
      );
      final dial = find.byKey(const Key('timer-dial'));
      await tester.drag(dial, const Offset(-90, 0));
      await tester.pump();
      expect(phases, [TimerPhase.shortBreak]);
      final topLeft = tester.getTopLeft(dial);
      final gesture = await tester.startGesture(
        topLeft + const Offset(150, 24),
      );
      for (var step = 1; step <= 8; step++) {
        final angle = -math.pi / 2 + step * math.pi / 32;
        await gesture.moveTo(
          topLeft +
              Offset(150 + math.cos(angle) * 126, 150 + math.sin(angle) * 126),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump();
      expect(minutes.single, greaterThan(25));
      expect(minutes.single, lessThanOrEqualTo(33));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'dial title and phase stay inside the glass face on a small screen',
    (tester) async {
      final now = DateTime.utc(2026);
      const dialSize = 200.0;
      await tester.pumpWidget(
        host(
          SizedBox.square(
            dimension: dialSize,
            child: TimerDial(
              state: const TimerState(),
              now: () => now,
              onExpired: () {},
              onPhaseChanged: (_) {},
              onMinutesChanged: (_) {},
              focusTitle: 'Narrow focus title',
              vibration: false,
            ),
          ),
          size: const Size(320, 640),
          textScaler: const TextScaler.linear(1.6),
        ),
      );

      final dialRect = tester.getRect(find.byKey(const Key('timer-dial')));
      final centerBounds = tester.getRect(
        find.byKey(const ValueKey('timer-dial-center-content')),
      );
      final titleRect = tester.getRect(find.text('Narrow focus title'));
      final phaseRect = tester.getRect(find.text('Focus'));
      final glassFace = dialRect.deflate(dialSize * 0.20);

      expect(centerBounds.width, dialSize * .52);
      expect(centerBounds.height, dialSize * .52);
      for (final textRect in [titleRect, phaseRect]) {
        expect(textRect.left, greaterThanOrEqualTo(glassFace.left));
        expect(textRect.right, lessThanOrEqualTo(glassFace.right));
        expect(textRect.top, greaterThanOrEqualTo(glassFace.top));
        expect(textRect.bottom, lessThanOrEqualTo(glassFace.bottom));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a short abandon press is ignored and a one-second hold confirms once',
    (tester) async {
      var confirmations = 0;
      await tester.pumpWidget(
        host(
          HoldToAbandon(onConfirmed: () => confirmations++, vibration: false),
        ),
      );
      final button = find.byKey(const Key('abandon-button'));
      final short = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 500));
      await short.up();
      await tester.pump();
      expect(confirmations, 0);
      final hold = await tester.startGesture(tester.getCenter(button));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1001));
      expect(confirmations, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(confirmations, 1);
      await hold.up();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('running dial emits expiration once even across extra frames', (
    tester,
  ) async {
    var now = DateTime.utc(2026);
    var expirations = 0;
    await tester.pumpWidget(
      host(
        SizedBox.square(
          dimension: 300,
          child: TimerDial(
            state: TimerState(
              status: TimerStatus.running,
              sessionId: 'one',
              startedAt: now,
              endAt: now.add(const Duration(seconds: 1)),
            ),
            now: () => now,
            onExpired: () => expirations++,
            onPhaseChanged: (_) {},
            onMinutesChanged: (_) {},
            vibration: false,
          ),
        ),
      ),
    );
    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(expirations, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  Future<ProviderContainer> focusHarness(
    WidgetTester tester, {
    Size size = const Size(360, 780),
    TextScaler textScaler = const TextScaler.linear(1.3),
    TimerConfiguration? configuration,
    MemorySessions? sessions,
    List<FocusTask> tasks = const [],
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        timerJournalProvider.overrideWithValue(MemoryJournal()),
        timerSessionWriterProvider.overrideWithValue(
          sessions ?? MemorySessions(),
        ),
        timerClockProvider.overrideWithValue(tester.binding.clock.now),
        calendarClockProvider.overrideWithValue(tester.binding.clock.now),
        if (configuration != null)
          timerConfigurationProvider.overrideWithValue(configuration),
        timerEffectsProvider.overrideWithValue(RecordingEffects()),
        timerUiEffectsEnabledProvider.overrideWithValue(false),
        tasksProvider.overrideWith((ref) => Stream.value(tasks)),
        sessionsProvider.overrideWith((ref) => Stream.value(<FocusSession>[])),
        goalsProvider.overrideWith((ref) => Stream.value(<FocusGoal>[])),
      ],
    );
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      container.dispose();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: host(const FocusPage(), size: size, textScaler: textScaler),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    return container;
  }

  Future<void> tapAction(WidgetTester tester, String key, String label) async {
    final button = find.byKey(Key(key));
    expect(
      find.descendant(of: button, matching: find.text(label)),
      findsOneWidget,
    );
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  Future<void> finishMinute(WidgetTester tester) async {
    await tester.pump(const Duration(minutes: 1));
    // The completion listener opens the sheet in a post-frame callback.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets(
    'focus controls start, pause and resume the same session at 360px / 1.3x',
    (tester) async {
      final container = await focusHarness(tester);
      await tapAction(tester, 'timer-main-button', 'Start focus');
      final started = container.read(timerProvider);
      expect(started.status, TimerStatus.running);
      expect(find.text('Next · Short break 5 min'), findsOneWidget);
      await tapAction(tester, 'timer-main-button', 'Pause focus');
      final paused = container.read(timerProvider);
      expect(paused.status, TimerStatus.paused);
      expect(find.textContaining('Ends at '), findsNothing);
      await tester.pump(const Duration(seconds: 10));
      final resumedAt = tester.binding.clock.now();
      await tapAction(tester, 'timer-main-button', 'Resume focus');
      final resumed = container.read(timerProvider);
      expect(resumed.status, TimerStatus.running);
      expect(resumed.sessionId, started.sessionId);
      expect(resumed.endAt, resumedAt.add(paused.pausedRemaining));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('strict focus keeps the pause restriction visible', (
    tester,
  ) async {
    final container = await focusHarness(
      tester,
      configuration: const TimerConfiguration(strictMode: true),
    );
    await tapAction(tester, 'timer-main-button', 'Start focus');

    final main = find.byKey(const Key('timer-main-button'));
    expect(find.text('Strict mode · Pause disabled'), findsOneWidget);
    expect(tester.widget<FilledButton>(main).onPressed, isNull);
    expect(container.read(timerProvider).status, TimerStatus.running);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'linked task and skip-break action remain reachable on a short large-text screen',
    (tester) async {
      final task = FocusTask(
        id: 'review',
        title: 'Review the next interaction draft',
        createdAt: DateTime(2026),
        estimatedPomodoros: 3,
        completedPomodoros: 1,
      );
      final container = await focusHarness(
        tester,
        size: const Size(320, 640),
        textScaler: const TextScaler.linear(1.6),
        tasks: [task],
      );
      final timer = container.read(timerProvider.notifier);
      await tester.runAsync(() => timer.selectTask(task.id));
      await tester.pump();
      expect(find.text(task.title), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);

      await tester.runAsync(() => timer.setPhase(TimerPhase.shortBreak));
      await tester.pump();
      await tapAction(tester, 'timer-main-button', 'Start short break');

      final skip = find.byKey(const Key('timer-skip-button'));
      expect(skip, findsOneWidget);
      await tester.ensureVisible(skip);
      await tester.pump();
      expect(skip.hitTestable(), findsOneWidget);
      expect(find.text('Skip break'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('quick note saves to the active session without pausing it', (
    tester,
  ) async {
    final container = await focusHarness(tester);
    final main = find.byKey(const Key('timer-main-button'));
    await tester.ensureVisible(main);
    await tester.tap(main);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    final before = container.read(timerProvider);
    final noteButton = find.byKey(const Key('focus-quick-note-button'));
    expect(tester.widget<IconButton>(noteButton).onPressed, isNotNull);
    await tester.tap(noteButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final field = find.byKey(const Key('focus-quick-note-field'));
    expect(field, findsOneWidget);
    await tester.enterText(field, 'Check the source before sharing.');
    await tester.pump();
    await tester.tap(find.byKey(const Key('focus-quick-note-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    final after = container.read(timerProvider);
    expect(after.status, TimerStatus.running);
    expect(after.endAt, before.endAt);
    expect(after.note, 'Check the source before sharing.');
    expect(find.byKey(const Key('focus-quick-note-field')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'break tabs show the selected rhythm and skip returns to idle focus',
    (tester) async {
      final sessions = MemorySessions();
      final container = await focusHarness(tester, sessions: sessions);
      final shortBreak = find.byKey(const ValueKey('phase-shortBreak'));
      final longBreak = find.byKey(const ValueKey('phase-longBreak'));

      await tester.ensureVisible(shortBreak);
      expect(container.read(timerProvider).status, TimerStatus.idle);
      expect(tester.widget<TextButton>(shortBreak).onPressed, isNotNull);
      await tester.tap(shortBreak);
      await tester.pumpAndSettle();
      expect(container.read(timerProvider).phase, TimerPhase.shortBreak);
      expect(container.read(timerProvider).plannedSeconds, 5 * 60);
      expect(find.text('Start short break'), findsOneWidget);

      await tester.tap(longBreak);
      await tester.pumpAndSettle();
      expect(container.read(timerProvider).phase, TimerPhase.longBreak);
      expect(container.read(timerProvider).plannedSeconds, 15 * 60);
      await tapAction(tester, 'timer-main-button', 'Start long break');
      expect(find.text('Pause break'), findsOneWidget);
      expect(find.byKey(const Key('abandon-button')), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      await tapAction(tester, 'timer-skip-button', 'Skip break');
      expect(container.read(timerProvider).phase, TimerPhase.focus);
      expect(container.read(timerProvider).status, TimerStatus.idle);
      expect(sessions.sessions.values.single.phase, TimerPhase.longBreak);
      expect(sessions.sessions.values.single.completed, isFalse);
      expect(sessions.countedPomodoros, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('completed focus offers and starts the scheduled long break', (
    tester,
  ) async {
    final sessions = MemorySessions();
    final container = await focusHarness(
      tester,
      sessions: sessions,
      configuration: const TimerConfiguration(
        focusMinutes: 1,
        longBreakEvery: 1,
      ),
    );
    await tapAction(tester, 'timer-main-button', 'Start focus');
    expect(find.text('Next · Long break 15 min'), findsOneWidget);
    await finishMinute(tester);
    expect(container.read(timerProvider).status, TimerStatus.finished);
    expect(find.text('Focus again · 1 min'), findsOneWidget);
    await tapAction(tester, 'start-break-button', 'Start long break · 15 min');
    final timer = container.read(timerProvider);
    expect(timer.phase, TimerPhase.longBreak);
    expect(timer.status, TimerStatus.running);
    expect(timer.plannedSeconds, 15 * 60);
    expect(sessions.calls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final returnToFocus in [false, true]) {
    final label = returnToFocus ? 'Return to focus' : 'Return to break';
    testWidgets(
      '$label saves only the original review and keeps the automatic timer',
      (tester) async {
        final sessions = MemorySessions();
        final container = await focusHarness(
          tester,
          sessions: sessions,
          configuration: const TimerConfiguration(
            focusMinutes: 1,
            shortBreakMinutes: 1,
            autoStartBreak: true,
            autoStartFocus: true,
          ),
        );
        await tapAction(tester, 'timer-main-button', 'Start focus');
        final focusId = container.read(timerProvider).sessionId!;
        expect(find.text('Auto-start · Short break 1 min'), findsOneWidget);
        await finishMinute(tester);
        expect(find.text('Return to break'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'First focus');
        if (returnToFocus) {
          await finishMinute(tester);
          expect(find.byKey(const Key('start-break-button')), findsNothing);
        }
        final before = container.read(timerProvider);
        expect(
          before.phase,
          returnToFocus ? TimerPhase.focus : TimerPhase.shortBreak,
        );
        expect(before.sessionId, isNot(focusId));
        await tapAction(
          tester,
          returnToFocus ? 'start-another-button' : 'start-break-button',
          label,
        );
        final after = container.read(timerProvider);
        expect(after.status, TimerStatus.running);
        expect(after.sessionId, before.sessionId);
        expect(after.endAt, before.endAt);
        expect(after.settlementPending, isFalse);
        expect(find.text('Focus complete'), findsNothing);
        expect(sessions.calls, returnToFocus ? 2 : 1);
        expect(sessions.sessions, hasLength(sessions.calls));
        expect(sessions.sessions[focusId]!.note, 'First focus');
        expect(sessions.countedPomodoros, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('immersion keeps only clock and task then double tap exits', (
    tester,
  ) async {
    final container = await focusHarness(tester);
    await tester.tap(find.byKey(const Key('immersion-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(container.read(timerProvider).immersive, isTrue);
    expect(find.byKey(const Key('immersive-clock')), findsOneWidget);
    expect(find.byKey(const Key('timer-main-button')), findsNothing);
    expect(tester.takeException(), isNull);
    final dialCenter = tester.getCenter(find.byKey(const Key('timer-dial')));
    await tester.tapAt(dialCenter);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(dialCenter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(container.read(timerProvider).immersive, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('landscape watch face fits its compact height at 1.3 scale', (
    tester,
  ) async {
    await focusHarness(tester, size: const Size(1024, 600));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('timer-main-button')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
