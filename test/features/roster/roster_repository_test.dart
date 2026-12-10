import 'package:classmark/core/database/app_database.dart';
import 'package:classmark/features/roster/roster_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late RosterRepository repo;
  late String classId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = RosterRepository(db);
    final c = await repo.createClass(name: '6B');
    classId = c.id;
  });

  tearDown(() async => db.close());

  test('addStudent rejects duplicate schoolId', () async {
    await repo.addStudent(classId: classId, fullName: 'Ama', schoolId: 'S1');
    expect(
      () => repo.addStudent(
          classId: classId, fullName: 'Kofi', schoolId: ' S1 '),
      throwsA(isA<DuplicateSchoolIdException>()),
    );
  });

  test('findActiveBySchoolId returns null for archived student', () async {
    final s = await repo.addStudent(
        classId: classId, fullName: 'Ama', schoolId: 'S1');
    expect(await repo.findActiveBySchoolId('S1'), isNotNull);
    await repo.archiveStudent(s.id);
    expect(await repo.findActiveBySchoolId('S1'), isNull);
  });

  test('deleteClass refuses a class with students', () async {
    await repo.addStudent(classId: classId, fullName: 'Ama', schoolId: 'S1');
    expect(() => repo.deleteClass(classId), throwsStateError);
  });

  test('watchStudents excludes archived by default and sorts by name',
      () async {
    await repo.addStudent(classId: classId, fullName: 'Yaw', schoolId: 'S2');
    await repo.addStudent(classId: classId, fullName: 'Ama', schoolId: 'S1');
    final students = await repo.watchStudents(classId).first;
    expect(students.map((s) => s.fullName).toList(), ['Ama', 'Yaw']);
  });

  test('setStudentActive reactivates an archived student', () async {
    final s = await repo.addStudent(
        classId: classId, fullName: 'Ama', schoolId: 'S1');
    await repo.archiveStudent(s.id);
    expect(await repo.watchStudents(classId).first, isEmpty);
    await repo.setStudentActive(s.id, true);
    final students = await repo.watchStudents(classId).first;
    expect(students.single.id, s.id);
  });

  test('createClass rejects empty name', () async {
    expect(() => repo.createClass(name: '  '), throwsArgumentError);
  });
}
