import 'package:classmark/core/database/app_database.dart' as d;
import 'package:classmark/core/models/domain.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;
import 'package:uuid/uuid.dart';

class DuplicateSchoolIdException implements Exception {
  final String schoolId;
  const DuplicateSchoolIdException(this.schoolId);

  @override
  String toString() => 'Duplicate school ID: $schoolId';
}

class RosterRepository {
  final d.AppDatabase _db;
  final Uuid _uuid;

  RosterRepository(this._db, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  SchoolClass _toClass(d.ClassesData r) => SchoolClass(
        id: r.id,
        name: r.name,
        schoolYear: r.schoolYear,
        createdAt: r.createdAt,
      );

  Student _toStudent(d.Student r) => Student(
        id: r.id,
        classId: r.classId,
        fullName: r.fullName,
        schoolId: r.schoolId,
        photoPath: r.photoPath,
        isActive: r.isActive,
        createdAt: r.createdAt,
      );

  Stream<List<SchoolClass>> watchClasses() {
    return _db.select(_db.classes).watch().map(
          (rows) => rows.map(_toClass).toList(),
        );
  }

  Future<SchoolClass> createClass({
    required String name,
    String? schoolYear,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Class name must not be empty');
    }
    final classId = _uuid.v4();
    final row = d.ClassesCompanion.insert(
      id: classId,
      name: trimmed,
      schoolYear: Value(
        (schoolYear == null || schoolYear.trim().isEmpty)
            ? null
            : schoolYear.trim(),
      ),
      createdAt: DateTime.now(),
    );
    await _db.into(_db.classes).insert(row);
    final inserted = await (_db.select(_db.classes)
          ..where((t) => t.id.equals(classId)))
        .getSingle();
    return _toClass(inserted);
  }

  Future<void> deleteClass(String classId) async {
    final studentCount = await (_db.select(_db.students)
          ..where((t) => t.classId.equals(classId)))
        .get()
        .then((rows) => rows.length);
    final sessionCount = await (_db.select(_db.attendanceSessions)
          ..where((t) => t.classId.equals(classId)))
        .get()
        .then((rows) => rows.length);
    if (studentCount > 0 || sessionCount > 0) {
      throw StateError('Class still has students or sessions');
    }
    await (_db.delete(_db.classes)..where((t) => t.id.equals(classId))).go();
  }

  Stream<List<Student>> watchStudents(
    String classId, {
    bool includeArchived = false,
  }) {
    final query = _db.select(_db.students)
      ..where((t) => t.classId.equals(classId))
      ..orderBy([(t) => OrderingTerm.asc(t.fullName)]);
    if (!includeArchived) {
      query.where((t) => t.isActive.equals(true));
    }
    return query.watch().map((rows) => rows.map(_toStudent).toList());
  }

  Future<Student> addStudent({
    required String classId,
    required String fullName,
    required String schoolId,
    String? photoPath,
  }) async {
    final name = fullName.trim();
    // School IDs are stored canonical-uppercase so scanned values
    // (normalized the same way) match exactly.
    final idValue = schoolId.trim().toUpperCase();
    if (name.isEmpty) {
      throw ArgumentError.value(fullName, 'fullName', 'Name must not be empty');
    }
    if (idValue.isEmpty) {
      throw ArgumentError.value(schoolId, 'schoolId', 'School ID must not be empty');
    }
    if (await _studentWithSchoolId(idValue) != null) {
      throw DuplicateSchoolIdException(idValue);
    }
    final studentId = _uuid.v4();
    try {
      await _db.into(_db.students).insert(
            d.StudentsCompanion.insert(
              id: studentId,
              classId: classId,
              fullName: name,
              schoolId: idValue,
              photoPath: Value(photoPath),
              createdAt: DateTime.now(),
            ),
          );
    } on SqliteException {
      throw DuplicateSchoolIdException(idValue);
    }
    return _toStudent(await _rowById(studentId));
  }

  Future<void> updateStudent(Student student) async {
    final name = student.fullName.trim();
    final idValue = student.schoolId.trim().toUpperCase();
    if (name.isEmpty) {
      throw ArgumentError.value(student.fullName, 'fullName', 'Name must not be empty');
    }
    if (idValue.isEmpty) {
      throw ArgumentError.value(student.schoolId, 'schoolId', 'School ID must not be empty');
    }
    final clash = await _studentWithSchoolId(idValue);
    if (clash != null && clash.id != student.id) {
      throw DuplicateSchoolIdException(idValue);
    }
    try {
      await (_db.update(_db.students)..where((t) => t.id.equals(student.id)))
          .write(
        d.StudentsCompanion(
          fullName: Value(name),
          schoolId: Value(idValue),
          photoPath: Value(student.photoPath),
        ),
      );
    } on SqliteException {
      throw DuplicateSchoolIdException(idValue);
    }
  }

  Future<void> archiveStudent(String studentId) async {
    await (_db.update(_db.students)..where((t) => t.id.equals(studentId)))
        .write(const d.StudentsCompanion(isActive: Value(false)));
  }

  Future<void> setStudentActive(String studentId, bool active) async {
    await (_db.update(_db.students)..where((t) => t.id.equals(studentId)))
        .write(d.StudentsCompanion(isActive: Value(active)));
  }

  Future<Student?> findActiveBySchoolId(String normalizedSchoolId) async {
    final row = await (_db.select(_db.students)
          ..where((t) =>
              t.schoolId.equals(normalizedSchoolId) & t.isActive.equals(true)))
        .getSingleOrNull();
    return row == null ? null : _toStudent(row);
  }

  Future<d.Student?> _studentWithSchoolId(String schoolId) {
    return (_db.select(_db.students)..where((t) => t.schoolId.equals(schoolId)))
        .getSingleOrNull();
  }

  Future<d.Student> _rowById(String id) {
    return (_db.select(_db.students)..where((t) => t.id.equals(id))).getSingle();
  }
}
