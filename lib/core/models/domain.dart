enum AttendanceStatus { present, late, absent, halfDay, leave }

enum AttendanceKind { classDay, activity }

enum MarkMethod { scanId, manual, systemClose }

class SchoolClass {
  final String id;
  final String name;
  final String? schoolYear;
  final DateTime createdAt;

  const SchoolClass({
    required this.id,
    required this.name,
    this.schoolYear,
    required this.createdAt,
  });
}

class Student {
  final String id;
  final String classId;
  final String fullName;
  final String schoolId;
  final String? photoPath;
  final bool isActive;
  final DateTime createdAt;

  const Student({
    required this.id,
    required this.classId,
    required this.fullName,
    required this.schoolId,
    this.photoPath,
    this.isActive = true,
    required this.createdAt,
  });
}

class AttendanceSession {
  final String id;
  final String classId;
  final AttendanceKind kind;
  final String title;
  final DateTime date;
  final int? startTimeMinutes;
  final int? lateAfterMinutes;
  final bool isClosed;
  final DateTime createdAt;

  const AttendanceSession({
    required this.id,
    required this.classId,
    required this.kind,
    required this.title,
    required this.date,
    this.startTimeMinutes,
    this.lateAfterMinutes,
    this.isClosed = false,
    required this.createdAt,
  });
}

class AttendanceEntry {
  final String id;
  final String sessionId;
  final String studentId;
  final AttendanceStatus status;
  final MarkMethod method;
  final DateTime markedAt;
  final String? rawScanValue;
  final String? note;

  const AttendanceEntry({
    required this.id,
    required this.sessionId,
    required this.studentId,
    required this.status,
    required this.method,
    required this.markedAt,
    this.rawScanValue,
    this.note,
  });
}

class SessionSummary {
  final int totalStudents;
  final int present;
  final int late;
  final int absent;
  final int halfDay;
  final int leave;
  final int unmarked;

  const SessionSummary({
    required this.totalStudents,
    required this.present,
    required this.late,
    required this.absent,
    required this.halfDay,
    required this.leave,
    required this.unmarked,
  });

  int get marked => totalStudents - unmarked;
}

class StudentMonthlySummary {
  final Student student;
  final int sessionsHeld;
  final int present;
  final int late;
  final int absent;
  final int halfDay;
  final int leave;
  final double attendancePercent;

  const StudentMonthlySummary({
    required this.student,
    required this.sessionsHeld,
    required this.present,
    required this.late,
    required this.absent,
    required this.halfDay,
    required this.leave,
    required this.attendancePercent,
  });
}
