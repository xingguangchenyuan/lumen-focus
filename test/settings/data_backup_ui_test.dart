import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen_focus/features/settings/providers/backup_service.dart';
import 'package:lumen_focus/features/settings/view/data_backup_sheet.dart';

import 'settings_ui_test.dart' show smallViewport, testApp, testContainer;

class RecordingBackupService extends BackupService {
  RecordingBackupService(super.ref);
  int clears = 0;
  @override
  Future<void> clear() async {
    clears++;
  }
}

void main() {
  testWidgets('clear data requires the exact confirmation phrase', (
    tester,
  ) async {
    smallViewport(tester);
    final parent = await testContainer();
    addTearDown(parent.dispose);
    late RecordingBackupService service;
    final container = ProviderContainer(
      parent: parent,
      overrides: [
        backupServiceProvider.overrideWith(
          (ref) => service = RecordingBackupService(ref),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(testApp(container, const DataBackupSheet()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Clear data'));
    await tester.tap(find.text('Clear data'));
    await tester.pumpAndSettle();
    final clearButton = find.widgetWithText(
      FilledButton,
      'Permanently clear data',
    );
    expect(tester.widget<FilledButton>(clearButton).onPressed, isNull);
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'CLEAR');
    await tester.pump();
    expect(tester.widget<FilledButton>(clearButton).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'CLEAR DATA');
    await tester.pump();
    expect(tester.widget<FilledButton>(clearButton).onPressed, isNotNull);
    await tester.ensureVisible(clearButton);
    await tester.tap(clearButton);
    await tester.pumpAndSettle();
    expect(service.clears, 1);
    expect(
      find.text('Data on this device has been cleared and settings reset.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelled typed clearance keeps data untouched', (tester) async {
    smallViewport(tester);
    final parent = await testContainer();
    addTearDown(parent.dispose);
    late RecordingBackupService service;
    final container = ProviderContainer(
      parent: parent,
      overrides: [
        backupServiceProvider.overrideWith(
          (ref) => service = RecordingBackupService(ref),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(backupServiceProvider);
    await tester.pumpWidget(testApp(container, const DataBackupSheet()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Clear data'));
    await tester.tap(find.text('Clear data'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Keep my data'));
    await tester.tap(find.text('Keep my data'));
    await tester.pumpAndSettle();
    expect(service.clears, 0);
    expect(find.text('Export JSON backup'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
