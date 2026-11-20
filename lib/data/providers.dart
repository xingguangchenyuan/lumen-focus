import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connection.dart';
import 'database.dart';
import 'models.dart';
import 'repository.dart';

final preferencesProvider = Provider<SharedPreferences>(
  (ref) => throw StateError('Preferences have not been initialized'),
);

final databaseProvider = Provider<FocusDatabase>((ref) {
  final db = FocusDatabase(openDatabaseConnection());
  ref.onDispose(db.close);
  return db;
});

final repositoryProvider = Provider<FocusRepository>(
  (ref) => FocusRepository(ref.watch(databaseProvider)),
);
final tasksProvider = StreamProvider<List<FocusTask>>(
  (ref) => ref.watch(repositoryProvider).watchTasks(),
);
final projectsProvider = StreamProvider<List<FocusProject>>(
  (ref) => ref.watch(repositoryProvider).watchProjects(),
);
final sessionsProvider = StreamProvider<List<FocusSession>>(
  (ref) => ref.watch(repositoryProvider).watchSessions(),
);
final goalsProvider = StreamProvider<List<FocusGoal>>(
  (ref) => ref.watch(repositoryProvider).watchGoals(),
);
final schedulesProvider = StreamProvider<List<FocusSchedule>>(
  (ref) => ref.watch(repositoryProvider).watchSchedules(),
);
final presetsProvider = StreamProvider<List<TimerPreset>>(
  (ref) => ref.watch(repositoryProvider).watchPresets(),
);
