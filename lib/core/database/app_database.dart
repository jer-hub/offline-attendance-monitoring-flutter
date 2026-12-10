import 'package:classmark/core/models/domain.dart';
import 'package:drift/drift.dart';

part 'app_database.g.dart';

@TableIndex(name: 'idx_students_class_id', columns: {#classId})
class Students extends Table {
  TextColumn get id => text()();
  TextColumn get classId => text().references(Classes, #id)();
  TextColumn get fullName => text()();
  TextColumn get schoolId => text().unique()();
  TextColumn get photoPath => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class Classes extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get schoolYear => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@TableIndex(name: 'idx_sessions_class_id', columns: {#classId})
class AttendanceSessions extends Table {
  TextColumn get id => text()();
  TextColumn get classId => text().references(Classes, #id)();
  TextColumn get kind => textEnum<AttendanceKind>()();
  TextColumn get title => text()();
  DateTimeColumn get date => dateTime()();
  IntColumn get startTimeMinutes => integer().nullable()();
  IntColumn get lateAfterMinutes => integer().nullable()();
  BoolColumn get isClosed => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>>? get uniqueKeys => [
        {classId, date, kind},
      ];
}

@TableIndex(name: 'idx_entries_session_id', columns: {#sessionId})
@TableIndex(name: 'idx_entries_student_id', columns: {#studentId})
class AttendanceEntries extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId => text().references(AttendanceSessions, #id)();
  TextColumn get studentId => text().references(Students, #id)();
  TextColumn get status => textEnum<AttendanceStatus>()();
  TextColumn get method => textEnum<MarkMethod>()();
  DateTimeColumn get markedAt => dateTime()();
  TextColumn get rawScanValue => text().nullable()();
  TextColumn get note => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>>? get uniqueKeys => [
        {sessionId, studentId},
      ];
}

class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(
  tables: [Classes, Students, AttendanceSessions, AttendanceEntries, AppSettings],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement('PRAGMA foreign_keys = ON');
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await customStatement(
              'CREATE UNIQUE INDEX IF NOT EXISTS idx_sessions_class_date_kind '
              'ON attendance_sessions (class_id, date, kind)',
            );
          }
          await customStatement('PRAGMA foreign_keys = ON');
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
