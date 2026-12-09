import 'dart:io';

import 'package:classmark/core/database/app_database.dart';
import 'package:classmark/features/roster/import_service.dart';
import 'package:classmark/features/roster/roster_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late RosterRepository roster;
  late ImportService service;
  late String classId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    roster = RosterRepository(db);
    service = ImportService(roster);
    classId = (await roster.createClass(name: '6B')).id;
  });

  tearDown(() async => db.close());

  test('imports valid rows and reports duplicates and bad rows', () async {
    final fixture = await File('test/fixtures/sample_roster.csv').readAsString();
    final report =
        await service.importStudentsCsv(classId: classId, csvText: fixture);
    expect(report.imported, 3);
    expect(report.skippedDuplicates, 1);
    expect(report.errors, isNotEmpty);
    expect(report.errors.single.rowNumber, 5);
  });

  test('missing school_id header imports nothing', () async {
    final report = await service.importStudentsCsv(
      classId: classId,
      csvText: 'name,code\nAma,S1\n',
    );
    expect(report.imported, 0);
    expect(report.errors.single.rowNumber, 1);
    expect(await roster.watchStudents(classId).first, isEmpty);
  });

  test('empty name row is a row error, valid rows still import', () async {
    final report = await service.importStudentsCsv(
      classId: classId,
      csvText: 'name,school_id\n,S9\nEsi,S10\n',
    );
    expect(report.imported, 1);
    expect(report.errors.single.rowNumber, 2);
  });
}
