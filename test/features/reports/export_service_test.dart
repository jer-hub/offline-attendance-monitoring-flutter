import 'package:classmark/core/models/domain.dart';
import 'package:classmark/features/reports/export_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final service = ExportService();
  final session = AttendanceSession(
    id: 'sess1',
    classId: 'c1',
    kind: AttendanceKind.classDay,
    title: 'Today',
    date: DateTime(2026, 12, 10),
    createdAt: DateTime(2026, 12, 10, 8),
  );
  final ama = Student(
    id: 's1',
    classId: 'c1',
    fullName: 'Ama Serwaa',
    schoolId: 'S1',
    createdAt: DateTime(2026, 12, 1),
  );
  final kofi = Student(
    id: 's2',
    classId: 'c1',
    fullName: 'Kofi Mensah',
    schoolId: 'S2',
    createdAt: DateTime(2026, 12, 1),
  );

  test('session csv header and row shape are stable', () {
    final csv = service.buildSessionCsv(
      session: session,
      students: [kofi, ama],
      entries: [
        AttendanceEntry(
          id: 'e2',
          sessionId: 'sess1',
          studentId: 's2',
          status: AttendanceStatus.absent,
          method: MarkMethod.systemClose,
          markedAt: DateTime(2026, 12, 10, 9),
        ),
        AttendanceEntry(
          id: 'e1',
          sessionId: 'sess1',
          studentId: 's1',
          status: AttendanceStatus.present,
          method: MarkMethod.scanId,
          markedAt: DateTime(2026, 12, 10, 8, 5),
          rawScanValue: 'S1',
        ),
      ],
    );
    final lines = csv.split('\n');
    expect(
      lines.first,
      'date,session_title,student_name,school_id,status,method,marked_at,note',
    );
    expect(lines[1], contains('Ama Serwaa'));
    expect(lines[1], contains('present'));
    expect(lines[2], contains('Kofi Mensah'));
  });

  test('monthly csv header is stable', () {
    final csv = service.buildMonthlyCsv([
      StudentMonthlySummary(
        student: ama,
        sessionsHeld: 4,
        present: 1,
        late: 1,
        absent: 1,
        halfDay: 1,
        leave: 0,
        attendancePercent: 62.5,
      ),
    ]);
    final lines = csv.split('\n');
    expect(
      lines.first,
      'school_id,student_name,sessions_held,present,late,half_day,leave,absent,attendance_percent',
    );
    expect(lines[1], contains('62.5'));
  });
}
