import 'package:classmark/core/database/app_database.dart';
import 'package:classmark/core/models/domain.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  final now = DateTime(2026, 12, 10, 8, 0);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db
        .into(db.classes)
        .insert(ClassesCompanion.insert(id: 'c1', name: '6B', createdAt: now));
    await db.into(db.students).insert(
          StudentsCompanion.insert(
            id: 's1',
            classId: 'c1',
            fullName: 'Ama Serwaa',
            schoolId: 'S1',
            createdAt: now,
          ),
        );
  });

  tearDown(() async => db.close());

  test('duplicate schoolId is rejected', () async {
    expect(
      () => db.into(db.students).insert(
            StudentsCompanion.insert(
              id: 's2',
              classId: 'c1',
              fullName: 'Kofi Mensah',
              schoolId: 'S1',
              createdAt: now,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test('duplicate entry for same student+session is rejected', () async {
    await db.into(db.attendanceSessions).insert(
          AttendanceSessionsCompanion.insert(
            id: 'sess1',
            classId: 'c1',
            kind: AttendanceKind.classDay,
            title: 'Today',
            date: DateTime(2026, 12, 10),
            createdAt: now,
          ),
        );
    AttendanceEntriesCompanion entry(String id) =>
        AttendanceEntriesCompanion.insert(
          id: id,
          sessionId: 'sess1',
          studentId: 's1',
          status: AttendanceStatus.present,
          method: MarkMethod.scanId,
          markedAt: now,
        );
    await db.into(db.attendanceEntries).insert(entry('e1'));

    expect(
      () => db.into(db.attendanceEntries).insert(entry('e2')),
      throwsA(isA<SqliteException>()),
    );
  });

  test('duplicate session for same class+date+kind is rejected', () async {
    AttendanceSessionsCompanion session(String id) =>
        AttendanceSessionsCompanion.insert(
          id: id,
          classId: 'c1',
          kind: AttendanceKind.classDay,
          title: 'Today',
          date: DateTime(2026, 12, 10),
          createdAt: now,
        );
    await db.into(db.attendanceSessions).insert(session('sess1'));
    expect(
      () => db.into(db.attendanceSessions).insert(session('sess2')),
      throwsA(isA<SqliteException>()),
    );
  });
}
