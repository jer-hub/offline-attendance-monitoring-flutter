import 'dart:convert';

import 'package:classmark/core/database/app_database.dart' as d;
import 'package:classmark/core/models/domain.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;

class BackupFormatException implements Exception {
  final String message;
  const BackupFormatException(this.message);

  @override
  String toString() => 'Invalid backup: $message';
}

class BackupService {
  final d.AppDatabase _db;

  BackupService(this._db);

  Future<String> exportBackupJson() async {
    final classes = await _db.select(_db.classes).get();
    final students = await _db.select(_db.students).get();
    final sessions = await _db.select(_db.attendanceSessions).get();
    final entries = await _db.select(_db.attendanceEntries).get();
    final settingsRows = await _db.select(_db.appSettings).get();

    return jsonEncode({
      'version': 1,
      'classes': [
        for (final r in classes)
          {
            'id': r.id,
            'name': r.name,
            'school_year': r.schoolYear,
            'created_at': r.createdAt.toIso8601String(),
          },
      ],
      'students': [
        for (final r in students)
          {
            'id': r.id,
            'class_id': r.classId,
            'full_name': r.fullName,
            'school_id': r.schoolId,
            'photo_path': r.photoPath,
            'is_active': r.isActive,
            'created_at': r.createdAt.toIso8601String(),
          },
      ],
      'sessions': [
        for (final r in sessions)
          {
            'id': r.id,
            'class_id': r.classId,
            'kind': r.kind.name,
            'title': r.title,
            'date': r.date.toIso8601String(),
            'start_time_minutes': r.startTimeMinutes,
            'late_after_minutes': r.lateAfterMinutes,
            'is_closed': r.isClosed,
            'created_at': r.createdAt.toIso8601String(),
          },
      ],
      'entries': [
        for (final r in entries)
          {
            'id': r.id,
            'session_id': r.sessionId,
            'student_id': r.studentId,
            'status': r.status.name,
            'method': r.method.name,
            'marked_at': r.markedAt.toIso8601String(),
            'raw_scan_value': r.rawScanValue,
            'note': r.note,
          },
      ],
      'settings': {for (final r in settingsRows) r.key: r.value},
    });
  }

  Future<void> restoreBackupJson(
    String jsonText, {
    required bool confirmedOverwrite,
  }) async {
    if (!confirmedOverwrite) {
      throw ArgumentError('Restore requires confirmedOverwrite: true');
    }
    // Parse AND validate everything before touching the database, so a
    // bad file can never leave a half-restored database behind.
    final parsed = _parse(jsonText);

    try {
      await _db.transaction(() async {
      await _db.delete(_db.attendanceEntries).go();
      await _db.delete(_db.attendanceSessions).go();
      await _db.delete(_db.students).go();
      await _db.delete(_db.classes).go();
      await _db.delete(_db.appSettings).go();
      for (final row in parsed.classes) {
        await _db.into(_db.classes).insert(row);
      }
      for (final row in parsed.students) {
        await _db.into(_db.students).insert(row);
      }
      for (final row in parsed.sessions) {
        await _db.into(_db.attendanceSessions).insert(row);
      }
      for (final row in parsed.entries) {
        await _db.into(_db.attendanceEntries).insert(row);
      }
        for (final row in parsed.settings) {
          await _db.into(_db.appSettings).insert(row);
        }
      });
    } on SqliteException catch (e) {
      // Validation should catch these first; anything reaching here is
      // still reported as a backup problem, never a raw DB error.
      throw BackupFormatException('database constraint failed: ${e.message}');
    }
  }

  _ParsedBackup _parse(String jsonText) {
    final Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException catch (e) {
      throw BackupFormatException('not valid JSON (${e.message})');
    }
    if (decoded is! Map) {
      throw const BackupFormatException('top level must be an object');
    }
    final Map<dynamic, dynamic> root = decoded;
    if (root['version'] != 1) {
      throw BackupFormatException(
          'unsupported version: ${root['version']}');
    }
    List<dynamic> collection(String key) {
      final value = root[key];
      if (value is! List) {
        throw BackupFormatException('missing or invalid "$key" list');
      }
      return value;
    }

    final settingsRaw = root['settings'];
    if (settingsRaw is! Map) {
      throw const BackupFormatException('missing or invalid "settings"');
    }

    try {
      List<Map<String, dynamic>> maps(String key) => [
            for (final (i, item) in collection(key).indexed)
              _asMap(item, '$key[$i]'),
          ];
      final classMaps = maps('classes');
      final studentMaps = maps('students');
      final sessionMaps = maps('sessions');
      final entryMaps = maps('entries');

      Set<String> uniqueIds(
          List<Map<String, dynamic>> rows, String coll) {
        final ids = <String>{};
        for (final row in rows) {
          final id = _reqString(row, 'id');
          if (!ids.add(id)) {
            throw BackupFormatException('duplicate id "$id" in $coll');
          }
        }
        return ids;
      }

      final classIds = uniqueIds(classMaps, 'classes');
      final studentIds = uniqueIds(studentMaps, 'students');
      final sessionIds = uniqueIds(sessionMaps, 'sessions');
      uniqueIds(entryMaps, 'entries');

      final schoolIds = <String>{};
      for (final row in studentMaps) {
        final sid = _reqString(row, 'school_id').trim().toUpperCase();
        if (!schoolIds.add(sid)) {
          throw BackupFormatException('duplicate school_id "$sid"');
        }
      }
      for (final row in studentMaps) {
        if (!classIds.contains(_reqString(row, 'class_id'))) {
          throw BackupFormatException(
              'student ${_reqString(row, 'id')} references unknown class');
        }
      }
      for (final row in sessionMaps) {
        if (!classIds.contains(_reqString(row, 'class_id'))) {
          throw BackupFormatException(
              'session ${_reqString(row, 'id')} references unknown class');
        }
      }
      for (final row in entryMaps) {
        if (!sessionIds.contains(_reqString(row, 'session_id')) ||
            !studentIds.contains(_reqString(row, 'student_id'))) {
          throw BackupFormatException(
              'entry ${_reqString(row, 'id')} references unknown session or student');
        }
      }

      return _ParsedBackup(
        classes: [for (final m in classMaps) _parseClass(m)],
        students: [for (final m in studentMaps) _parseStudent(m)],
        sessions: [for (final m in sessionMaps) _parseSession(m)],
        entries: [for (final m in entryMaps) _parseEntry(m)],
        settings: [
          for (final e in settingsRaw.entries)
            d.AppSettingsCompanion.insert(
              key: e.key.toString(),
              value: e.value.toString(),
            ),
        ],
      );
    } on BackupFormatException {
      rethrow;
    } on FormatException catch (e) {
      throw BackupFormatException(e.message);
    }
  }

  Map<String, dynamic> _asMap(Object? value, String where) {
    if (value is! Map) {
      throw BackupFormatException('$where must be an object');
    }
    return value.map((k, v) => MapEntry(k.toString(), v));
  }

  String _reqString(Map<String, dynamic> m, String key) {
    final v = m[key];
    if (v is! String || v.isEmpty) {
      throw BackupFormatException('field "$key" must be a non-empty string');
    }
    return v;
  }

  String? _optString(Map<String, dynamic> m, String key) {
    final v = m[key];
    if (v == null) return null;
    if (v is! String) {
      throw BackupFormatException('field "$key" must be a string or null');
    }
    return v;
  }

  int? _optInt(Map<String, dynamic> m, String key) {
    final v = m[key];
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    throw BackupFormatException('field "$key" must be a number or null');
  }

  bool _reqBool(Map<String, dynamic> m, String key) {
    final v = m[key];
    if (v is! bool) {
      throw BackupFormatException('field "$key" must be true or false');
    }
    return v;
  }

  DateTime _reqDate(Map<String, dynamic> m, String key) {
    final v = _reqString(m, key);
    final parsed = DateTime.tryParse(v);
    if (parsed == null) {
      throw BackupFormatException('field "$key" is not a valid date: $v');
    }
    return parsed;
  }

  T _reqEnum<T extends Enum>(List<T> values, Map<String, dynamic> m,
      String key) {
    final v = _reqString(m, key);
    for (final value in values) {
      if (value.name == v) return value;
    }
    throw BackupFormatException('field "$key" has unknown value: $v');
  }

  DateTime _dayOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  d.ClassesCompanion _parseClass(Map<String, dynamic> m) {
    return d.ClassesCompanion.insert(
      id: _reqString(m, 'id'),
      name: _reqString(m, 'name'),
      schoolYear: Value(_optString(m, 'school_year')),
      createdAt: _reqDate(m, 'created_at'),
    );
  }

  d.StudentsCompanion _parseStudent(Map<String, dynamic> m) {
    return d.StudentsCompanion.insert(
      id: _reqString(m, 'id'),
      classId: _reqString(m, 'class_id'),
      fullName: _reqString(m, 'full_name'),
      schoolId: _reqString(m, 'school_id').trim().toUpperCase(),
      photoPath: Value(_optString(m, 'photo_path')),
      isActive: Value(_reqBool(m, 'is_active')),
      createdAt: _reqDate(m, 'created_at'),
    );
  }

  d.AttendanceSessionsCompanion _parseSession(Map<String, dynamic> m) {
    return d.AttendanceSessionsCompanion.insert(
      id: _reqString(m, 'id'),
      classId: _reqString(m, 'class_id'),
      kind: _reqEnum(AttendanceKind.values, m, 'kind'),
      title: _reqString(m, 'title'),
      date: _dayOnly(_reqDate(m, 'date')),
      startTimeMinutes: Value(_optInt(m, 'start_time_minutes')),
      lateAfterMinutes: Value(_optInt(m, 'late_after_minutes')),
      isClosed: Value(_reqBool(m, 'is_closed')),
      createdAt: _reqDate(m, 'created_at'),
    );
  }

  d.AttendanceEntriesCompanion _parseEntry(Map<String, dynamic> m) {
    return d.AttendanceEntriesCompanion.insert(
      id: _reqString(m, 'id'),
      sessionId: _reqString(m, 'session_id'),
      studentId: _reqString(m, 'student_id'),
      status: _reqEnum(AttendanceStatus.values, m, 'status'),
      method: _reqEnum(MarkMethod.values, m, 'method'),
      markedAt: _reqDate(m, 'marked_at'),
      rawScanValue: Value(_optString(m, 'raw_scan_value')),
      note: Value(_optString(m, 'note')),
    );
  }
}

class _ParsedBackup {
  final List<d.ClassesCompanion> classes;
  final List<d.StudentsCompanion> students;
  final List<d.AttendanceSessionsCompanion> sessions;
  final List<d.AttendanceEntriesCompanion> entries;
  final List<d.AppSettingsCompanion> settings;

  const _ParsedBackup({
    required this.classes,
    required this.students,
    required this.sessions,
    required this.entries,
    required this.settings,
  });
}
