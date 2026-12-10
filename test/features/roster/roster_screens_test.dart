import 'package:classmark/core/database/app_database.dart';
import 'package:classmark/core/providers.dart';
import 'package:classmark/features/roster/roster_repository.dart';
import 'package:classmark/features/roster/roster_screens.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('StudentsScreen lists seeded students',
      (WidgetTester tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = RosterRepository(db);
    final schoolClass = await repo.createClass(name: '6B');
    await repo.addStudent(
        classId: schoolClass.id, fullName: 'Ama Serwaa', schoolId: 'S1');
    await repo.addStudent(
        classId: schoolClass.id, fullName: 'Kofi Mensah', schoolId: 'S2');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: StudentsScreen(
            classId: schoolClass.id,
            className: schoolClass.name,
          ),
        ),
      ),
    );
    // No pumpAndSettle: Drift's stream-query store schedules a
    // zero-duration cleanup timer on cancel, which keeps fake-async
    // pumping forever. Pump manually, assert, then dispose the tree so
    // the cleanup timer can fire before the pending-timer check.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Ama Serwaa'), findsOneWidget);
    expect(find.text('Kofi Mensah'), findsOneWidget);
    expect(find.text('6B'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('import failure shows user-facing error', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = RosterRepository(db);
    final schoolClass = await repo.createClass(name: '6B');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: StudentsScreen(
            classId: schoolClass.id,
            className: schoolClass.name,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byIcon(Icons.upload_file));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('Import failed'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
