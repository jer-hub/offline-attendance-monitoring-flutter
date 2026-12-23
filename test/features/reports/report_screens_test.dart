import 'package:classmark/core/database/app_database.dart'
    hide AttendanceEntry, AttendanceSession, Student;
import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/providers.dart';
import 'package:classmark/features/attendance/attendance_repository.dart';
import 'package:classmark/features/reports/report_screens.dart';
import 'package:classmark/features/roster/roster_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('register includes archived student with past entry',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final roster = RosterRepository(db);
    final attendance = AttendanceRepository(db);
    final schoolClass = await roster.createClass(name: '6B');
    final student = await roster.addStudent(
        classId: schoolClass.id, fullName: 'Ama Serwaa', schoolId: 'S1');
    final session = await attendance.getOrCreateClassDay(
        classId: schoolClass.id, date: DateTime(2026, 12, 10));
    await attendance.mark(
      sessionId: session.id,
      studentId: student.id,
      status: AttendanceStatus.present,
      method: MarkMethod.manual,
    );
    await attendance.closeSession(session.id);
    await roster.archiveStudent(student.id);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: ReportsScreen(initialClassId: schoolClass.id),
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // Switch to the Register tab (the redesign split reports into tabs).
    await tester.tap(find.text('Register'));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // The archived student's school ID appears as the register-row
    // subtitle only when past entries are included in the register.
    expect(find.text('S1'), findsWidgets);

    // Back to Monthly: the class picker and monthly view still render.
    await tester.tap(find.text('Monthly'));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Share monthly CSV'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
