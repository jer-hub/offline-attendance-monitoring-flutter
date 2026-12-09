import 'package:classmark/core/database/app_database.dart'
    hide AttendanceEntry, AttendanceSession, Student;
import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/providers.dart';
import 'package:classmark/features/attendance/attendance_repository.dart';
import 'package:classmark/features/attendance/marking_screens.dart';
import 'package:classmark/features/roster/roster_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('tapping Present quick button marks student manually',
      (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final roster = RosterRepository(db);
    final repo = AttendanceRepository(db);
    final schoolClass = await roster.createClass(name: '6B');
    await roster.addStudent(
        classId: schoolClass.id, fullName: 'Ama Serwaa', schoolId: 'S1');
    await roster.addStudent(
        classId: schoolClass.id, fullName: 'Kofi Mensah', schoolId: 'S2');
    final session = await repo.getOrCreateClassDay(
        classId: schoolClass.id, date: DateTime(2026, 12, 10));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(home: MarkingScreen(sessionId: session.id)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Ama Serwaa'), findsOneWidget);

    await tester.tap(find.text('Present').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));

    late List<AttendanceEntry> entries;
    await tester.runAsync(() async {
      entries = await repo.watchEntries(session.id).first;
    });
    expect(entries.single.status, AttendanceStatus.present);
    expect(entries.single.method, MarkMethod.manual);
  });
}
