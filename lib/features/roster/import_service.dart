import 'package:classmark/features/roster/roster_repository.dart';
import 'package:csv/csv.dart';

class ImportRowError {
  final int rowNumber;
  final String message;

  const ImportRowError({required this.rowNumber, required this.message});
}

class ImportReport {
  final int imported;
  final int skippedDuplicates;
  final List<ImportRowError> errors;

  const ImportReport({
    required this.imported,
    required this.skippedDuplicates,
    required this.errors,
  });
}

class ImportService {
  final RosterRepository _roster;

  ImportService(this._roster);

  Future<ImportReport> importStudentsCsv({
    required String classId,
    required String csvText,
  }) async {
    final rows = const CsvDecoder().convert(csvText);
    if (rows.isEmpty) {
      return const ImportReport(
        imported: 0,
        skippedDuplicates: 0,
        errors: [
          ImportRowError(
            rowNumber: 1,
            message: 'File is empty; expected header name,school_id',
          ),
        ],
      );
    }

    final header = rows.first
        .map((c) => c.toString().trim().toLowerCase())
        .toList();
    final nameIdx = header.indexOf('name');
    final idIdx = header.indexOf('school_id');
    if (nameIdx < 0 || idIdx < 0) {
      return const ImportReport(
        imported: 0,
        skippedDuplicates: 0,
        errors: [
          ImportRowError(
            rowNumber: 1,
            message: 'Header must contain name and school_id',
          ),
        ],
      );
    }

    var imported = 0;
    var skippedDuplicates = 0;
    final errors = <ImportRowError>[];

    String cell(List<dynamic> row, int idx) =>
        idx < row.length ? row[idx].toString().trim() : '';

    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      final rowNumber = i + 1;
      if (row.every((c) => c.toString().trim().isEmpty)) continue;

      final name = cell(row, nameIdx);
      final schoolId = cell(row, idIdx);
      if (name.isEmpty) {
        errors.add(ImportRowError(
            rowNumber: rowNumber, message: 'Name is empty'));
        continue;
      }
      if (schoolId.isEmpty) {
        errors.add(ImportRowError(
            rowNumber: rowNumber, message: 'School ID is empty'));
        continue;
      }
      try {
        await _roster.addStudent(
          classId: classId,
          fullName: name,
          schoolId: schoolId,
        );
        imported++;
      } on DuplicateSchoolIdException {
        skippedDuplicates++;
        errors.add(ImportRowError(
          rowNumber: rowNumber,
          message: 'Duplicate school ID: $schoolId',
        ));
      }
    }

    return ImportReport(
      imported: imported,
      skippedDuplicates: skippedDuplicates,
      errors: errors,
    );
  }
}
