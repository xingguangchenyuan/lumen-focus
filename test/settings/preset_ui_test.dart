import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen_focus/app/settings.dart';
import 'package:lumen_focus/data/database.dart';
import 'package:lumen_focus/data/models.dart';
import 'package:lumen_focus/data/providers.dart';
import 'package:lumen_focus/data/repository.dart';
import 'package:lumen_focus/features/settings/view/timer_settings_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_ui_test.dart' show smallViewport, testApp;

class PresetRepository extends FocusRepository {
  PresetRepository() : super(FocusDatabase(NativeDatabase.memory()));
  final presets = <TimerPreset>[];
  final _changes = StreamController<List<TimerPreset>>.broadcast(sync: true);
  @override
  Stream<List<TimerPreset>> watchPresets() async* {
    yield List.of(presets);
    yield* _changes.stream;
  }

  @override
  Future<void> savePreset(TimerPreset preset) async {
    presets.removeWhere((value) => value.id == preset.id);
    presets.add(preset);
    _changes.add(List.of(presets));
  }

  @override
  Future<void> deletePreset(String id) async {
    presets.removeWhere((value) => value.id == id);
    _changes.add(List.of(presets));
  }

  Future<void> close() async {
    await _changes.close();
    await database.close();
  }
}

void main() {
  testWidgets(
    'custom preset can be saved, applied, deleted and restored with Undo',
    (tester) async {
      smallViewport(tester);
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final repository = PresetRepository();
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(preferences),
          repositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await repository.close();
      });
      await tester.pumpWidget(testApp(container, const TimerSettingsSheet()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('50 / 10'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save as a custom preset'));
      await tester.tap(find.text('Save as a custom preset'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Deep reading');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save preset'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save preset'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Save preset'));
      await tester.pumpAndSettle();
      expect(repository.presets.single.name, 'Deep reading');
      expect(repository.presets.single.focusMinutes, 50);
      await tester.ensureVisible(find.text('25 / 5'));
      await tester.tap(find.text('25 / 5'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(InputChip));
      await tester.tap(find.byType(InputChip));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).focusMinutes, 50);
      await tester.tap(find.byTooltip('Delete preset'));
      await tester.pumpAndSettle();
      expect(repository.presets, isEmpty);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(repository.presets.single.name, 'Deep reading');
      expect(tester.takeException(), isNull);
    },
  );
}
