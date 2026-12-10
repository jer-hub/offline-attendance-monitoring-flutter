import 'package:classmark/core/database/app_database.dart';
import 'package:classmark/core/models/domain.dart';
import 'package:classmark/features/attendance/attendance_repository.dart';
import 'package:classmark/features/roster/roster_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late RosterRepository roster;
  late AttendanceRepository repo;
  late String classId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    roster = RosterRepository(db);
    repo = AttendanceRepository(db);
    classId = (await roster.createClass(name: '6B')).id;
  });

  tearDown(() async => db.close());

  Future<String> addStudent(String name, String id) async {
    final s = await roster.addStudent(
        classId: classId, fullName: name, schoolId: id);
    return s.id;
  }

  test('closeSession fills unmarked students as absent/systemClose',
      () async {
    final s1 = await addStudent('Ama', 'S1');
    await addStudent('Kofi', 'S2');
    await addStudent('Yaw', 'S3');
    final session =
        await repo.getOrCreateClassDay(classId: classId, date: DateTime(2026, 12, 10));
    await repo.mark(
      sessionId: session.id,
      studentId: s1,
      status: AttendanceStatus.present,
      method: MarkMethod.manual,
    );

    await repo.closeSession(session.id);

    final entries = await repo.watchEntries(session.id).first;
    expect(entries.where((e) => e.status == AttendanceStatus.absent).length, 2);
    expect(
      entries.every((e) =>
          e.method != MarkMethod.systemClose ||
          e.status == AttendanceStatus.absent),
      isTrue,
    );
    final summary = await repo.summary(session.id);
    expect(summary.unmarked, 0);
    expect(summary.absent, 2);
    expect(summary.present, 1);
  });

  test('mark on closed session throws SessionClosedException', () async {
    final s1 = await addStudent('Ama', 'S1');
    final session =
        await repo.getOrCreateClassDay(classId: classId, date: DateTime(2026, 12, 10));
    await repo.closeSession(session.id);
    expect(
      () => repo.mark(
        sessionId: session.id,
        studentId: s1,
        status: AttendanceStatus.present,
        method: MarkMethod.manual,
      ),
      throwsA(isA<SessionClosedException>()),
    );
  });

  test('reopenSession allows marking again', () async {
    final s1 = await addStudent('Ama', 'S1');
    final session =
        await repo.getOrCreateClassDay(classId: classId, date: DateTime(2026, 12, 10));
    await repo.closeSession(session.id);
    await repo.reopenSession(session.id);
    final entry = await repo.mark(
      sessionId: session.id,
      studentId: s1,
      status: AttendanceStatus.late,
      method: MarkMethod.manual,
    );
    expect(entry.status, AttendanceStatus.late);
  });

  test('monthly percent = (present+late+0.5*halfDay)/sessionsHeld',
      () async {
    final s1 = await addStudent('Ama', 'S1');
    final statuses = [
      AttendanceStatus.present,
      AttendanceStatus.late,
      AttendanceStatus.halfDay,
      AttendanceStatus.absent,
    ];
    for (var i = 0; i < statuses.length; i++) {
      final session = await repo.createSession(
        classId: classId,
        kind: AttendanceKind.classDay,
        title: 'Day ${i + 1}',
        date: DateTime(2026, 12, i + 1),
      );
      await repo.mark(
        sessionId: session.id,
        studentId: s1,
        status: statuses[i],
        method: MarkMethod.manual,
      );
      await repo.closeSession(session.id);
    }
    final monthly =
        await repo.monthlySummary(classId: classId, year: 2026, month: 12);
    final summary = monthly.singleWhere((m) => m.student.id == s1);
    expect(summary.sessionsHeld, 4);
    expect(summary.attendancePercent, closeTo(62.5, 0.001));
  });

  test('getOrCreateClassDay is idempotent and day-normalized', () async {
    final a = await repo.getOrCreateClassDay(
        classId: classId, date: DateTime(2026, 12, 10, 15, 30));
    final b = await repo.getOrCreateClassDay(
        classId: classId, date: DateTime(2026, 12, 10, 8, 0));
    expect(a.id, b.id);
  });

  test('mark upserts instead of duplicating', () async {
    final s1 = await addStudent('Ama', 'S1');
    final session =
        await repo.getOrCreateClassDay(classId: classId, date: DateTime(2026, 12, 10));
    await repo.mark(
        sessionId: session.id,
        studentId: s1,
        status: AttendanceStatus.absent,
        method: MarkMethod.manual);
    await repo.mark(
        sessionId: session.id,
        studentId: s1,
        status: AttendanceStatus.present,
        method: MarkMethod.scanId);
    final entries = await repo.watchEntries(session.id).first;
    expect(entries.length, 1);
    expect(entries.single.status, AttendanceStatus.present);
  });

  test('mark rejects student from another class', () async {
    final otherClass = await roster.createClass(name: '6C');
    final outsider = await roster.addStudent(
        classId: otherClass.id, fullName: 'Outsider', schoolId: 'X1');
    final session =
        await repo.getOrCreateClassDay(classId: classId, date: DateTime(2026, 12, 10));
    expect(
      () => repo.mark(
        sessionId: session.id,
        studentId: outsider.id,
        status: AttendanceStatus.present,
        method: MarkMethod.manual,
      ),
      throwsArgumentError,
    );
  });

  test('monthlySummary counts only closed sessions', () async {
    final s1 = await addStudent('Ama', 'S1');
    final closed = await repo.createSession(
      classId: classId,
      kind: AttendanceKind.classDay,
      title: 'Closed day',
      date: DateTime(2026, 12, 1),
    );
    await repo.mark(
        sessionId: closed.id,
        studentId: s1,
        status: AttendanceStatus.present,
        method: MarkMethod.manual);
    await repo.closeSession(closed.id);
    final open = await repo.createSession(
      classId: classId,
      kind: AttendanceKind.classDay,
      title: 'Open day',
      date: DateTime(2026, 12, 2),
    );
    await repo.mark(
        sessionId: open.id,
        studentId: s1,
        status: AttendanceStatus.absent,
        method: MarkMethod.manual);
    final monthly =
        await repo.monthlySummary(classId: classId, year: 2026, month: 12);
    final summary = monthly.singleWhere((m) => m.student.id == s1);
    expect(summary.sessionsHeld, 1);
    expect(summary.attendancePercent, 100.0);
  });

  test('watchSessions lists class sessions newest first', () async {
    await repo.createSession(
      classId: classId,
      kind: AttendanceKind.activity,
      title: 'Sports Day',
      date: DateTime(2026, 12, 9),
    );
    final today =
        await repo.getOrCreateClassDay(classId: classId, date: DateTime(2026, 12, 10));
    final sessions = await repo.watchSessions(classId).first;
    expect(sessions.first.id, today.id);
    expect(sessions.length, 2);
    expect((await repo.sessionById(today.id))?.title, today.title);
    expect(await repo.sessionById('missing'), isNull);
  });
}
