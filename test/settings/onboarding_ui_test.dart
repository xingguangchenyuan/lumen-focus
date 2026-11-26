import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/core/reminders.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/features/onboarding/view/onboarding_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_ui_test.dart' show smallViewport, testApp;

class RecordingReminders extends ReminderService {
  int requests = 0;
  @override
  Future<ReminderPermissions> permissions() async =>
      const ReminderPermissions(notifications: false);
  @override
  Future<ReminderPermissions> requestPermissions() async {
    requests++;
    return const ReminderPermissions(notifications: false);
  }
}

class GoalRepository extends FocusRepository {
  GoalRepository() : super(FocusDatabase(NativeDatabase.memory()));
  final savedGoals = <FocusGoal>[];
  @override
  Future<void> saveGoal(FocusGoal goal) async {
    savedGoals.removeWhere((value) => value.id == goal.id);
    savedGoals.add(goal);
  }
}

void main() {
  Future<(ProviderContainer, RecordingReminders, GoalRepository)>
  setup() async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final reminders = RecordingReminders();
    final repository = GoalRepository();
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        remindersProvider.overrideWithValue(reminders),
        repositoryProvider.overrideWithValue(repository),
        goalsProvider.overrideWith((ref) => Stream.value(<FocusGoal>[])),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await repository.database.close();
    });
    return (container, reminders, repository);
  }

  testWidgets(
    'a second tap during the step animation cannot skip the wallpaper step',
    (tester) async {
      smallViewport(tester);
      final (container, _, _) = await setup();
      await tester.pumpWidget(testApp(container, const OnboardingPage()));
      await tester.pumpAndSettle();
      expect(find.text('Time to focus.\nSpace to breathe.'), findsOneWidget);

      // Two taps inside one animation window, exactly as a fast double tap.
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.text('Continue'), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('Find your focus view'), findsOneWidget);
      expect(find.text('Start with a small goal'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the system back gesture returns to the previous step before leaving',
    (tester) async {
      smallViewport(tester);
      final (container, _, _) = await setup();
      await tester.pumpWidget(testApp(container, const OnboardingPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Find your focus view'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Time to focus.\nSpace to breathe.'), findsOneWidget);
      expect(container.read(settingsProvider).onboarded, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'finishing onboarding stores the top capsule as the chosen background display',
    (tester) async {
      smallViewport(tester);
      final (container, _, repository) = await setup();
      await tester.pumpWidget(testApp(container, const OnboardingPage()));
      await tester.pumpAndSettle();
      for (var step = 0; step < 3; step++) {
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
      }
      final settings = container.read(settingsProvider);
      expect(settings.onboarded, isTrue);
      expect(settings.androidTimerDisplay, AndroidTimerDisplayMode.capsule);
      expect(settings.androidTimerDisplayChosen, isTrue);
      expect(repository.savedGoals, isEmpty);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'each onboarding step can be skipped without notification prompts or a goal',
    (tester) async {
      smallViewport(tester);
      final (container, reminders, repository) = await setup();
      await tester.pumpWidget(testApp(container, const OnboardingPage()));
      await tester.pumpAndSettle();
      expect(find.text('Time to focus.\nSpace to breathe.'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Find your focus view'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Start with a small goal'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).onboarded, isTrue);
      expect(repository.savedGoals, isEmpty);
      expect(reminders.requests, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'notification rationale precedes the system request and denial does not block start',
    (tester) async {
      smallViewport(tester);
      final (container, reminders, repository) = await setup();
      await tester.pumpWidget(testApp(container, const OnboardingPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Learn about notifications'));
      await tester.tap(find.text('Learn about notifications'));
      await tester.pumpAndSettle();
      expect(find.text('A reminder at the right time'), findsOneWidget);
      expect(reminders.requests, 0);
      await tester.ensureVisible(
        find.text('Continue to notification permission'),
      );
      await tester.tap(find.text('Continue to notification permission'));
      await tester.pumpAndSettle();
      expect(reminders.requests, 1);
      await tester.tap(find.text('Start focusing'));
      await tester.pumpAndSettle();
      expect(repository.savedGoals.single.target, 8);
      expect(container.read(settingsProvider).onboarded, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
