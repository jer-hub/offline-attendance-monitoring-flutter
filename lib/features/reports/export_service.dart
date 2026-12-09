import 'dart:io';

import 'package:classmark/core/models/domain.dart';
import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

class ExportService {
  String _encode(List<List<dynamic>> rows) {
    final text = const CsvEncoder().convert(rows);
    return text.replaceAll('\r\n', '\n');
  }

  List<Student> _sortedStudents(
      List<Student> students, List<AttendanceEntry> entries) {
    final ids = entries.map((e) => e.studentId).toSet();
    final included = students.where((s) => ids.contains(s.id)).toList()
      ..sort((a, b) =>
          a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
    return included;
  }

  String buildSessionCsv({
    required AttendanceSession session,
    required List<Student> students,
    required List<AttendanceEntry> entries,
  }) {
    final byId = {for (final s in students) s.id: s};
    final byStudent = {for (final e in entries) e.studentId: e};
    final rows = <List<dynamic>>[
      [
        'date',
        'session_title',
        'student_name',
        'school_id',
        'status',
        'method',
        'marked_at',
        'note',
      ],
    ];
    for (final student in _sortedStudents(students, entries)) {
      final entry = byStudent[student.id]!;
      rows.add([
        DateFormat('yyyy-MM-dd').format(session.date),
        session.title,
        student.fullName,
        student.schoolId,
        entry.status.name,
        entry.method.name,
        entry.markedAt.toIso8601String(),
        entry.note ?? '',
      ]);
    }
    assert(byId.isNotEmpty || entries.isEmpty);
    return _encode(rows);
  }

  String buildMonthlyCsv(List<StudentMonthlySummary> rows) {
    return _encode([
      [
        'school_id',
        'student_name',
        'sessions_held',
        'present',
        'late',
        'half_day',
        'leave',
        'absent',
        'attendance_percent',
      ],
      for (final r in rows)
        [
          r.student.schoolId,
          r.student.fullName,
          r.sessionsHeld,
          r.present,
          r.late,
          r.halfDay,
          r.leave,
          r.absent,
          r.attendancePercent.toStringAsFixed(1),
        ],
    ]);
  }

  Future<Directory> _exportsDir() async {
    final temp = await getTemporaryDirectory();
    final dir = Directory(p.join(temp.path, 'exports'));
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> writeTextFile(String filename, String content) async {
    final dir = await _exportsDir();
    final file = File(p.join(dir.path, filename));
    await file.writeAsString(content);
    return file;
  }

  Future<File> exportSessionCsvFile({
    required AttendanceSession session,
    required List<Student> students,
    required List<AttendanceEntry> entries,
  }) {
    final stamp = DateFormat('yyyyMMdd').format(session.date);
    return writeTextFile(
      'register-$stamp.csv',
      buildSessionCsv(
        session: session,
        students: students,
        entries: entries,
      ),
    );
  }

  Future<File> exportSessionPdf({
    required AttendanceSession session,
    required List<Student> students,
    required List<AttendanceEntry> entries,
  }) async {
    final byStudent = {for (final e in entries) e.studentId: e};
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(session.title,
                  style: pw.TextStyle(
                      fontSize: 18, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 4),
              pw.Text(DateFormat('EEE d MMM yyyy').format(session.date)),
              pw.SizedBox(height: 12),
              pw.TableHelper.fromTextArray(
                headers: ['Name', 'ID', 'Status', 'Time'],
                data: [
                  for (final s in _sortedStudents(students, entries))
                    [
                      s.fullName,
                      s.schoolId,
                      byStudent[s.id]!.status.name,
                      DateFormat('HH:mm')
                          .format(byStudent[s.id]!.markedAt),
                    ],
                ],
              ),
            ],
          );
        },
      ),
    );
    final bytes = await doc.save();
    final dir = await _exportsDir();
    final stamp = DateFormat('yyyyMMdd').format(session.date);
    final file = File(p.join(dir.path, 'register-$stamp.pdf'));
    await file.writeAsBytes(bytes);
    return file;
  }

  Future<void> shareFile(File file, {String? text}) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: text),
    );
  }
}
