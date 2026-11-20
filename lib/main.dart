import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app/lumen_app.dart';
import 'data/providers.dart';
import 'features/settings/providers/backup_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ProviderContainer? bootstrapContainer;
  try {
    await initializeDateFormatting();
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [preferencesProvider.overrideWithValue(preferences)],
    );
    bootstrapContainer = container;
    await container.read(backupServiceProvider).recoverPendingDataChange();
    runApp(
      UncontrolledProviderScope(container: container, child: const LumenApp()),
    );
    bootstrapContainer = null;
  } on Object catch (error) {
    bootstrapContainer?.dispose();
    debugPrint('App bootstrap: $error');
    runApp(const LumenStartupFailure());
  }
}
