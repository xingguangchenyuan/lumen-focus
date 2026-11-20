import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lumen_focus/app/recovery_guard.dart';
import 'package:lumen_focus/l10n/generated/app_localizations.dart';

void main() {
  testWidgets(
    'recovery overlay blocks edits and accessibility until recovery succeeds',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final semantics = tester.ensureSemantics();
      try {
        var blocked = true;
        var writes = 0;
        var retries = 0;
        final release = Completer<void>();
        late StateSetter rebuild;
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.3)),
              child: child!,
            ),
            home: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return RecoveryOverlay(
                  blocked: blocked,
                  onRetry: () async {
                    retries++;
                    await release.future;
                    rebuild(() => blocked = false);
                  },
                  child: Scaffold(
                    body: Center(
                      child: FilledButton(
                        onPressed: () => writes++,
                        child: const Text('Write protected data'),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Restore your data first'), findsOneWidget);
        expect(find.bySemanticsLabel('Write protected data'), findsNothing);
        await tester.tapAt(tester.getCenter(find.text('Write protected data')));
        await tester.pump();
        expect(writes, 0);
        await tester.tap(find.text('Retry recovery'));
        await tester.pump();
        expect(retries, 1);
        expect(writes, 0);
        release.complete();
        await tester.pumpAndSettle();
        expect(find.text('Restore your data first'), findsNothing);
        await tester.tap(find.text('Write protected data'));
        expect(writes, 1);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets('failed recovery remains blocked and offers another attempt', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: RecoveryOverlay(
          blocked: true,
          onRetry: () async => throw StateError('injected recovery failure'),
          child: const Material(child: Text('Protected content')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry recovery'));
    await tester.pumpAndSettle();
    expect(find.text('Restore your data first'), findsOneWidget);
    expect(find.textContaining('Recovery could not finish.'), findsOneWidget);
    expect(find.text('Retry recovery'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
