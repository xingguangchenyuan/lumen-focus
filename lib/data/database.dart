import 'package:drift/drift.dart';

part 'database.g.dart';

@DataClassName('TaskRow')
class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get note => text()();
  TextColumn get projectId => text().nullable()();
  TextColumn get parentId => text().nullable()();
  TextColumn get priority => text()();
  IntColumn get estimatedPomodoros => integer()();
  IntColumn get completedPomodoros => integer()();
  DateTimeColumn get dueAt => dateTime().nullable()();
  DateTimeColumn get reminderAt => dateTime().nullable()();
  TextColumn get recurrence => text()();
  IntColumn get sortOrder => integer()();
  BoolColumn get isCompleted => boolean()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get seriesId => text().nullable()();
  TextColumn get occurrenceKey => text().nullable()();
  TextColumn get generatedFromTaskId => text().nullable()();
  TextColumn get generatedFingerprint => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ProjectRow')
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get color => integer()();
  TextColumn get icon => text()();
  IntColumn get sortOrder => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SessionRow')
class Sessions extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text().nullable()();
  TextColumn get taskTitle => text().nullable()();
  TextColumn get projectId => text().nullable()();
  TextColumn get phase => text()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime()();
  IntColumn get plannedSeconds => integer()();
  IntColumn get actualSeconds => integer()();
  BoolColumn get completed => boolean()();
  TextColumn get note => text()();
  IntColumn get rating => integer().nullable()();
  TextColumn get intervalsJson => text().nullable()();
  IntColumn get startedAtMicros => integer().nullable()();
  IntColumn get endedAtMicros => integer().nullable()();

  // Historical records remain intact when a task or project is removed.
  BoolColumn get countedForTask =>
      boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('GoalRow')
class Goals extends Table {
  TextColumn get id => text()();
  TextColumn get kind => text()();
  IntColumn get target => integer()();
  TextColumn get projectId => text().nullable()();
  BoolColumn get enabled => boolean()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ScheduleRow')
class Schedules extends Table {
  TextColumn get id => text()();
  IntColumn get hour => integer()();
  IntColumn get minute => integer()();
  TextColumn get weekdays => text()();
  TextColumn get taskId => text().nullable()();
  BoolColumn get enabled => boolean()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PresetRow')
class Presets extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get focusMinutes => integer()();
  IntColumn get shortBreakMinutes => integer()();
  IntColumn get longBreakMinutes => integer()();
  IntColumn get longBreakEvery => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('RecurringSeriesRow')
class RecurringSeriesEntries extends Table {
  TextColumn get seriesId => text()();
  TextColumn get templateJson => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {seriesId};
}

@DataClassName('RecurrenceExceptionRow')
class RecurrenceExceptions extends Table {
  TextColumn get seriesId => text()();
  TextColumn get occurrenceKey => text()();
  TextColumn get templateJson => text().nullable()();

  @override
  Set<Column> get primaryKey => {seriesId, occurrenceKey};
}

@DriftDatabase(
  tables: [
    Tasks,
    Projects,
    Sessions,
    Goals,
    Schedules,
    Presets,
    RecurringSeriesEntries,
    RecurrenceExceptions,
  ],
)
class FocusDatabase extends _$FocusDatabase {
  FocusDatabase(super.executor);

  @override
  int get schemaVersion => 3;

  Future<void> _createOccurrenceIndex() => customStatement(
    'CREATE UNIQUE INDEX IF NOT EXISTS tasks_series_occurrence '
    'ON tasks (series_id, occurrence_key) '
    'WHERE series_id IS NOT NULL AND occurrence_key IS NOT NULL',
  );

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      await _createOccurrenceIndex();
    },
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        // Unknown v1 provenance and pause positions stay null. Never infer,
        // merge, or delete old task instances from titles or wall-clock spans.
        await migrator.addColumn(tasks, tasks.seriesId);
        await migrator.addColumn(tasks, tasks.occurrenceKey);
        await migrator.addColumn(tasks, tasks.generatedFromTaskId);
        await migrator.addColumn(tasks, tasks.generatedFingerprint);
        await migrator.addColumn(sessions, sessions.intervalsJson);
        await migrator.addColumn(sessions, sessions.startedAtMicros);
        await migrator.addColumn(sessions, sessions.endedAtMicros);
        await _createOccurrenceIndex();
      }
      if (from < 3) {
        await migrator.createTable(recurringSeriesEntries);
        await migrator.createTable(recurrenceExceptions);
      }
    },
  );
}
