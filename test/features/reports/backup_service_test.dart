import 'package:classmark/core/database/app_database.dart'
    hide AttendanceEntry, AttendanceSession, Student;
import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/settings/settings_repository.dart';
import 'package:classmark/features/attendance/attendance_repository.dart';
import 'package:classmark/features/reports/backup_service.dart';
import 'package:classmark/features/roster/roster_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase dbA;
  late AppDatabase dbB;

  setUp(() {
    dbA = AppDatabase(NativeDatabase.memory());
    dbB = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await dbA.close();
    await dbB.close();
  });

  Future<void> seedA() async {
    final roster = RosterRepository(dbA);
    final attendance = AttendanceRepository(dbA);
    final settings = SettingsRepository(dbA);
    final c = await roster.createClass(name: '6B', schoolYear: '2026/27');
    final s1 = await roster.addStudent(
        classId: c.id, fullName: 'Ama Serwaa', schoolId: 'S1');
    await roster.addStudent(
        classId: c.id, fullName: 'Kofi Mensah', schoolId: 'S2');
    final session = await attendance.getOrCreateClassDay(
        classId: c.id, date: DateTime(2026, 12, 10));
    await attendance.mark(
      sessionId: session.id,
      studentId: s1.id,
      status: AttendanceStatus.present,
      method: MarkMethod.scanId,
      rawScanValue: 'S1',
    );
    await settings.setSchoolName('Ridge School');
  }

  test('backup round-trip restores into an empty database', () async {
    await seedA();
    final backupA = BackupService(dbA);
    final backupB = BackupService(dbB);

    final json = await backupA.exportBackupJson();
    await backupB.restoreBackupJson(json, confirmedOverwrite: true);

    final rosterB = RosterRepository(dbB);
    final classes = await rosterB.watchClasses().first;
    expect(classes.length, 1);
    expect(classes.single.name, '6B');
    final students = await rosterB.watchStudents(classes.single.id).first;
    expect(students.length, 2);
    expect(await SettingsRepository(dbB).schoolName(), 'Ridge School');

    final attendanceB = AttendanceRepository(dbB);
    final sessions = await attendanceB.watchSessions(classes.single.id).first;
    expect(sessions.length, 1);
    final entries = await attendanceB.watchEntries(sessions.single.id).first;
    expect(entries.single.status, AttendanceStatus.present);
    expect(entries.single.rawScanValue, 'S1');
  });

  test('corrupt backup throws and leaves database unchanged', () async {
    await seedA();
    final backupB = BackupService(dbB);
    // Seed B with one student so "unchanged" is observable.
    final rosterB = RosterRepository(dbB);
    final c = await rosterB.createClass(name: 'KeepMe');
    await rosterB.addStudent(
        classId: c.id, fullName: 'Existing', schoolId: 'X1');

    expect(
      () => backupB.restoreBackupJson('{bad json',
          confirmedOverwrite: true),
      throwsA(isA<BackupFormatException>()),
    );
    final students = await rosterB.watchStudents(c.id).first;
    expect(students.length, 1);
    expect(students.single.fullName, 'Existing');
  });

  test('wrong version throws BackupFormatException', () async {
    final backupB = BackupService(dbB);
    expect(
      () => backupB.restoreBackupJson(
          '{"version":2,"classes":[],"students":[],"sessions":[],"entries":[],"settings":{}}',
          confirmedOverwrite: true),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('backup with dangling class reference is rejected, DB unchanged',
      () async {
    final rosterB = RosterRepository(dbB);
    final c = await rosterB.createClass(name: 'KeepMe');
    await rosterB.addStudent(
        classId: c.id, fullName: 'Existing', schoolId: 'X1');
    const bad = '{"version":1,'
        '"classes":[{"id":"c1","name":"6B","school_year":null,"created_at":"2026-12-01T08:00:00.000"}],'
        '"students":[{"id":"s1","class_id":"ghost","full_name":"Ama","school_id":"S1","photo_path":null,"is_active":true,"created_at":"2026-12-01T08:00:00.000"}],'
        '"sessions":[],"entries":[],"settings":{}}';
    expect(
      () => BackupService(dbB)
          .restoreBackupJson(bad, confirmedOverwrite: true),
      throwsA(isA<BackupFormatException>()),
    );
    final students = await rosterB.watchStudents(c.id).first;
    expect(students.single.fullName, 'Existing');
  });

  test('backup with duplicate school_id is rejected', () async {
    const bad = '{"version":1,'
        '"classes":[{"id":"c1","name":"6B","school_year":null,"created_at":"2026-12-01T08:00:00.000"}],'
        '"students":['
        '{"id":"s1","class_id":"c1","full_name":"Ama","school_id":"S1","photo_path":null,"is_active":true,"created_at":"2026-12-01T08:00:00.000"},'
        '{"id":"s2","class_id":"c1","full_name":"Kofi","school_id":"s1","photo_path":null,"is_active":true,"created_at":"2026-12-01T08:00:00.000"}],'
        '"sessions":[],"entries":[],"settings":{}}';
    expect(
      () => BackupService(dbB)
          .restoreBackupJson(bad, confirmedOverwrite: true),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('restore normalizes school IDs to uppercase', () async {
    const good = '{"version":1,'
        '"classes":[{"id":"c1","name":"6B","school_year":null,"created_at":"2026-12-01T08:00:00.000"}],'
        '"students":[{"id":"s1","class_id":"c1","full_name":"Ama","school_id":"s1","photo_path":null,"is_active":true,"created_at":"2026-12-01T08:00:00.000"}],'
        '"sessions":[],"entries":[],"settings":{}}';
    await BackupService(dbB)
        .restoreBackupJson(good, confirmedOverwrite: true);
    final found = await RosterRepository(dbB).findActiveBySchoolId('S1');
    expect(found, isNotNull);
    expect(found!.schoolId, 'S1');
  });

  test('restore without confirmation throws ArgumentError', () async {
    final backupB = BackupService(dbB);
    expect(
      () => backupB.restoreBackupJson('{}', confirmedOverwrite: false),
      throwsArgumentError,
    );
  });
}
