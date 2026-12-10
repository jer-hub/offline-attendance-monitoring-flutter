import 'package:classmark/core/database/app_database.dart'
    hide AttendanceEntry, AttendanceSession, Student;
import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/settings/settings_repository.dart';
import 'package:classmark/features/attendance/attendance_repository.dart';
import 'package:classmark/features/attendance/scan_matching_service.dart';
import 'package:classmark/features/roster/roster_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late RosterRepository roster;
  late AttendanceRepository attendance;
  late SettingsRepository settings;
  late ScanMatchingService service;
  late String classId;
  late String sessionId;
  var clock = DateTime(2026, 12, 10, 8, 5);

  setUp(() async {
    clock = DateTime(2026, 12, 10, 8, 5);
    db = AppDatabase(NativeDatabase.memory());
    roster = RosterRepository(db);
    attendance = AttendanceRepository(db, now: () => clock);
    settings = SettingsRepository(db);
    service = ScanMatchingService(
      roster: roster,
      attendance: attendance,
      settings: settings,
      now: () => clock,
    );
    classId = (await roster.createClass(name: '6B')).id;
    await roster.addStudent(
        classId: classId, fullName: 'Ama Serwaa', schoolId: 'S1');
    final session = await attendance.createSession(
      classId: classId,
      kind: AttendanceKind.classDay,
      title: 'Today',
      date: DateTime(2026, 12, 10),
      startTimeMinutes: 480,
      lateAfterMinutes: 15,
    );
    sessionId = session.id;
  });

  tearDown(() async => db.close());

  test('handleScan marks present and strips configured prefix', () async {
    await settings.setIdPrefixToStrip('ID-');
    final outcome = await service.handleScan(
        sessionId: sessionId, rawValue: ' id-s1 ');
    expect(outcome, isA<MarkedOutcome>());
    final marked = outcome as MarkedOutcome;
    expect(marked.student.schoolId, 'S1');
    expect(marked.entry.status, AttendanceStatus.present);
    expect(marked.entry.method, MarkMethod.scanId);
    expect(marked.entry.rawScanValue, ' id-s1 ');
  });

  test('second scan returns AlreadyMarkedOutcome, one entry total',
      () async {
    await service.handleScan(sessionId: sessionId, rawValue: 'S1');
    final second =
        await service.handleScan(sessionId: sessionId, rawValue: 'S1');
    expect(second, isA<AlreadyMarkedOutcome>());
    final entries = await attendance.watchEntries(sessionId).first;
    expect(entries.length, 1);
  });

  test('unknown ID writes nothing', () async {
    final outcome =
        await service.handleScan(sessionId: sessionId, rawValue: 'NOPE');
    expect(outcome, isA<UnknownOutcome>());
    expect((outcome as UnknownOutcome).rawValue, 'NOPE');
    expect(await attendance.watchEntries(sessionId).first, isEmpty);
  });

  test('scan after late threshold records late', () async {
    clock = DateTime(2026, 12, 10, 8, 20);
    final outcome =
        await service.handleScan(sessionId: sessionId, rawValue: 'S1');
    expect((outcome as MarkedOutcome).entry.status, AttendanceStatus.late);
  });

  test('scan in closed session for unmarked student throws', () async {
    await attendance.closeSession(sessionId);
    await roster.addStudent(
        classId: classId, fullName: 'Late Joiner', schoolId: 'S9');
    expect(
      () => service.handleScan(sessionId: sessionId, rawValue: 'S9'),
      throwsA(isA<SessionClosedException>()),
    );
  });

  test('scan of student from another class is Unknown, writes nothing',
      () async {
    final otherClass = await roster.createClass(name: '6C');
    await roster.addStudent(
        classId: otherClass.id, fullName: 'Outsider', schoolId: 'X1');
    final outcome =
        await service.handleScan(sessionId: sessionId, rawValue: 'X1');
    expect(outcome, isA<UnknownOutcome>());
    expect(await attendance.watchEntries(sessionId).first, isEmpty);
  });

  test('normalizeId trims, uppercases, strips prefix once', () {
    expect(service.normalizeId(' id-s1 ', stripPrefix: 'ID-'), 'S1');
    expect(service.normalizeId('s1'), 'S1');
  });
}
