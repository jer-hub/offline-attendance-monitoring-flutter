import 'package:classmark/core/database/app_database.dart' as d;
import 'package:classmark/core/models/domain.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

class SessionClosedException implements Exception {
  final String sessionId;
  const SessionClosedException(this.sessionId);

  @override
  String toString() => 'Session is closed: $sessionId';
}

class AttendanceRepository {
  final d.AppDatabase _db;
  final Uuid _uuid;
  final DateTime Function() _now;

  AttendanceRepository(d.AppDatabase db, {Uuid? uuid, DateTime Function()? now})
      : _db = db,
        _uuid = uuid ?? const Uuid(),
        _now = now ?? DateTime.now;

  static DateTime dayOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  Student _toStudent(d.Student r) => Student(
        id: r.id,
        classId: r.classId,
        fullName: r.fullName,
        schoolId: r.schoolId,
        photoPath: r.photoPath,
        isActive: r.isActive,
        createdAt: r.createdAt,
      );

  AttendanceSession _toSession(d.AttendanceSession r) => AttendanceSession(
        id: r.id,
        classId: r.classId,
        kind: r.kind,
        title: r.title,
        date: r.date,
        startTimeMinutes: r.startTimeMinutes,
        lateAfterMinutes: r.lateAfterMinutes,
        isClosed: r.isClosed,
        createdAt: r.createdAt,
      );

  AttendanceEntry _toEntry(d.AttendanceEntry r) => AttendanceEntry(
        id: r.id,
        sessionId: r.sessionId,
        studentId: r.studentId,
        status: r.status,
        method: r.method,
        markedAt: r.markedAt,
        rawScanValue: r.rawScanValue,
        note: r.note,
      );

  Future<d.AttendanceSession> _sessionRow(String sessionId) async {
    final row = await (_db.select(_db.attendanceSessions)
          ..where((t) => t.id.equals(sessionId)))
        .getSingleOrNull();
    if (row == null) {
      throw ArgumentError.value(sessionId, 'sessionId', 'Session not found');
    }
    return row;
  }

  Future<AttendanceSession> getOrCreateClassDay({
    required String classId,
    required DateTime date,
  }) async {
    final day = dayOnly(date);
    // Enum columns compare as SQL strings in Drift queries, so the
    // classDay filter is applied in Dart.
    final sameDay = await (_db.select(_db.attendanceSessions)
          ..where((t) => t.classId.equals(classId) & t.date.equals(day)))
        .get();
    final existing = sameDay
        .where((s) => s.kind == AttendanceKind.classDay)
        .firstOrNull;
    if (existing != null) return _toSession(existing);
    try {
      return await createSession(
        classId: classId,
        kind: AttendanceKind.classDay,
        title: DateFormat('EEE d MMM yyyy').format(day),
        date: day,
      );
    } on SqliteException {
      // Lost a race with another getOrCreateClassDay call; the unique
      // (classId, date, kind) index rejected our insert, so return the
      // winner instead of creating a duplicate register.
      final raced = await (_db.select(_db.attendanceSessions)
            ..where((t) => t.classId.equals(classId) & t.date.equals(day)))
          .get();
      final winner =
          raced.where((s) => s.kind == AttendanceKind.classDay).firstOrNull;
      if (winner != null) return _toSession(winner);
      rethrow;
    }
  }

  Future<AttendanceSession> createSession({
    required String classId,
    required AttendanceKind kind,
    required String title,
    required DateTime date,
    int? startTimeMinutes,
    int? lateAfterMinutes,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Title must not be empty');
    }
    final id = _uuid.v4();
    await _db.into(_db.attendanceSessions).insert(
          d.AttendanceSessionsCompanion.insert(
            id: id,
            classId: classId,
            kind: kind,
            title: trimmed,
            date: dayOnly(date),
            startTimeMinutes: Value(startTimeMinutes),
            lateAfterMinutes: Value(lateAfterMinutes),
            createdAt: _now(),
          ),
        );
    return _toSession(await _sessionRow(id));
  }

  Future<AttendanceEntry> mark({
    required String sessionId,
    required String studentId,
    required AttendanceStatus status,
    required MarkMethod method,
    String? rawScanValue,
    String? note,
  }) async {
    final session = await _sessionRow(sessionId);
    if (session.isClosed) {
      throw SessionClosedException(sessionId);
    }
    final student = await (_db.select(_db.students)
          ..where((t) => t.id.equals(studentId)))
        .getSingleOrNull();
    if (student == null ||
        student.classId != session.classId ||
        !student.isActive) {
      throw ArgumentError.value(
          studentId, 'studentId', 'Student is not an active member of this class');
    }

    final existing = await (_db.select(_db.attendanceEntries)
          ..where((t) =>
              t.sessionId.equals(sessionId) & t.studentId.equals(studentId)))
        .getSingleOrNull();
    final now = _now();
    if (existing != null) {
      await (_db.update(_db.attendanceEntries)
            ..where((t) => t.id.equals(existing.id)))
          .write(
        d.AttendanceEntriesCompanion(
          status: Value(status),
          method: Value(method),
          markedAt: Value(now),
          rawScanValue: Value(rawScanValue),
          note: Value(note),
        ),
      );
      final updated = await (_db.select(_db.attendanceEntries)
            ..where((t) => t.id.equals(existing.id)))
          .getSingle();
      return _toEntry(updated);
    }
    final id = _uuid.v4();
    await _db.into(_db.attendanceEntries).insert(
          d.AttendanceEntriesCompanion.insert(
            id: id,
            sessionId: sessionId,
            studentId: studentId,
            status: status,
            method: method,
            markedAt: now,
            rawScanValue: Value(rawScanValue),
            note: Value(note),
          ),
        );
    final inserted = await (_db.select(_db.attendanceEntries)
          ..where((t) => t.id.equals(id)))
        .getSingle();
    return _toEntry(inserted);
  }

  Future<void> closeSession(String sessionId) async {
    await _db.transaction(() async {
      final session = await _sessionRow(sessionId);
      if (session.isClosed) return;
      final students = await (_db.select(_db.students)
            ..where((t) =>
                t.classId.equals(session.classId) & t.isActive.equals(true)))
          .get();
      final entries = await (_db.select(_db.attendanceEntries)
            ..where((t) => t.sessionId.equals(sessionId)))
          .get();
      final markedIds = entries.map((e) => e.studentId).toSet();
      final now = _now();
      for (final s in students) {
        if (markedIds.contains(s.id)) continue;
        await _db.into(_db.attendanceEntries).insert(
              d.AttendanceEntriesCompanion.insert(
                id: _uuid.v4(),
                sessionId: sessionId,
                studentId: s.id,
                status: AttendanceStatus.absent,
                method: MarkMethod.systemClose,
                markedAt: now,
              ),
            );
      }
      await (_db.update(_db.attendanceSessions)
            ..where((t) => t.id.equals(sessionId)))
          .write(const d.AttendanceSessionsCompanion(isClosed: Value(true)));
    });
  }

  Future<void> reopenSession(String sessionId) async {
    await _sessionRow(sessionId);
    await (_db.update(_db.attendanceSessions)
          ..where((t) => t.id.equals(sessionId)))
        .write(const d.AttendanceSessionsCompanion(isClosed: Value(false)));
  }

  Stream<List<AttendanceSession>> watchSessions(String classId) {
    return (_db.select(_db.attendanceSessions)
          ..where((t) => t.classId.equals(classId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.date),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .watch()
        .map((rows) => rows.map(_toSession).toList());
  }

  Future<AttendanceSession?> sessionById(String sessionId) async {
    final row = await (_db.select(_db.attendanceSessions)
          ..where((t) => t.id.equals(sessionId)))
        .getSingleOrNull();
    return row == null ? null : _toSession(row);
  }

  Future<AttendanceEntry?> entryFor({
    required String sessionId,
    required String studentId,
  }) async {
    final row = await (_db.select(_db.attendanceEntries)
          ..where((t) =>
              t.sessionId.equals(sessionId) & t.studentId.equals(studentId)))
        .getSingleOrNull();
    return row == null ? null : _toEntry(row);
  }

  Stream<List<AttendanceEntry>> watchEntries(String sessionId) {
    return (_db.select(_db.attendanceEntries)
          ..where((t) => t.sessionId.equals(sessionId)))
        .watch()
        .map((rows) => rows.map(_toEntry).toList());
  }

  Future<SessionSummary> summary(String sessionId) async {
    final session = await _sessionRow(sessionId);
    final activeCount = await (_db.select(_db.students)
          ..where((t) =>
              t.classId.equals(session.classId) & t.isActive.equals(true)))
        .get()
        .then((rows) => rows.length);
    final entries = await (_db.select(_db.attendanceEntries)
          ..where((t) => t.sessionId.equals(sessionId)))
        .get();
    int count(AttendanceStatus s) =>
        entries.where((e) => e.status == s).length;
    final unmarked = activeCount - entries.length;
    return SessionSummary(
      totalStudents: activeCount,
      present: count(AttendanceStatus.present),
      late: count(AttendanceStatus.late),
      absent: count(AttendanceStatus.absent),
      halfDay: count(AttendanceStatus.halfDay),
      leave: count(AttendanceStatus.leave),
      unmarked: unmarked < 0 ? 0 : unmarked,
    );
  }

  Future<List<StudentMonthlySummary>> monthlySummary({
    required String classId,
    required int year,
    required int month,
  }) async {
    final start = DateTime(year, month, 1);
    final end = DateTime(year, month + 1, 1);
    // Only closed sessions count as "held": an open register (e.g. today,
    // still being marked) must not depress this month's percentage.
    final sessions = await (_db.select(_db.attendanceSessions)
          ..where((t) =>
              t.classId.equals(classId) &
              t.isClosed.equals(true) &
              t.date.isBiggerOrEqualValue(start) &
              t.date.isSmallerThanValue(end)))
        .get();
    final sessionIds = sessions.map((s) => s.id).toSet();

    final students = await (_db.select(_db.students)
          ..where((t) => t.classId.equals(classId))
          ..orderBy([(t) => OrderingTerm.asc(t.fullName)]))
        .get();

    final entries = sessions.isEmpty
        ? const <d.AttendanceEntry>[]
        : await (_db.select(_db.attendanceEntries)
              ..where((t) => t.sessionId.isIn(sessionIds)))
            .get();

    final byStudent = <String, List<d.AttendanceEntry>>{};
    for (final e in entries) {
      byStudent.putIfAbsent(e.studentId, () => []).add(e);
    }

    final result = <StudentMonthlySummary>[];
    for (final row in students) {
      final own = byStudent[row.id] ?? const <d.AttendanceEntry>[];
      if (!row.isActive && own.isEmpty) continue;
      int count(AttendanceStatus s) =>
          own.where((e) => e.status == s).length;
      final present = count(AttendanceStatus.present);
      final late = count(AttendanceStatus.late);
      final halfDay = count(AttendanceStatus.halfDay);
      final percent = sessions.isEmpty
          ? 0.0
          : (present + late + 0.5 * halfDay) / sessions.length * 100;
      result.add(
        StudentMonthlySummary(
          student: _toStudent(row),
          sessionsHeld: sessions.length,
          present: present,
          late: late,
          absent: count(AttendanceStatus.absent),
          halfDay: halfDay,
          leave: count(AttendanceStatus.leave),
          attendancePercent: percent,
        ),
      );
    }
    return result;
  }
}
