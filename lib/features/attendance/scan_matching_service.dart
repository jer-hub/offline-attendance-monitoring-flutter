// ignore_for_file: prefer_initializing_formals
import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/settings/settings_repository.dart';
import 'package:classmark/features/attendance/attendance_repository.dart';
import 'package:classmark/features/roster/roster_repository.dart';

sealed class ScanOutcome {
  const ScanOutcome();
}

class MarkedOutcome extends ScanOutcome {
  final Student student;
  final AttendanceEntry entry;
  const MarkedOutcome(this.student, this.entry);
}

class AlreadyMarkedOutcome extends ScanOutcome {
  final Student student;
  final AttendanceEntry entry;
  const AlreadyMarkedOutcome(this.student, this.entry);
}

class UnknownOutcome extends ScanOutcome {
  final String rawValue;
  const UnknownOutcome(this.rawValue);
}

class ScanMatchingService {
  final RosterRepository _roster;
  final AttendanceRepository _attendance;
  final SettingsRepository _settings;
  final DateTime Function() _now;

  ScanMatchingService({
    required RosterRepository roster,
    required AttendanceRepository attendance,
    required SettingsRepository settings,
    DateTime Function()? now,
  })  : _roster = roster,
        _attendance = attendance,
        _settings = settings,
        _now = now ?? DateTime.now;

  /// Trims and uppercases [raw], then removes [stripPrefix] once if the
  /// value starts with it. School IDs are stored uppercase (see
  /// RosterRepository), so lookups are exact matches after normalization.
  String normalizeId(String raw, {String stripPrefix = ''}) {
    var value = raw.trim().toUpperCase();
    final prefix = stripPrefix.trim().toUpperCase();
    if (prefix.isNotEmpty && value.startsWith(prefix)) {
      value = value.substring(prefix.length);
    }
    return value;
  }

  Future<ScanOutcome> handleScan({
    required String sessionId,
    required String rawValue,
  }) async {
    final prefix = await _settings.idPrefixToStrip();
    final normalized = normalizeId(rawValue, stripPrefix: prefix);
    if (normalized.isEmpty) return UnknownOutcome(rawValue);

    final student = await _roster.findActiveBySchoolId(normalized);
    if (student == null) return UnknownOutcome(rawValue);

    final session = await _attendance.sessionById(sessionId);
    if (session == null) {
      throw ArgumentError.value(
          sessionId, 'sessionId', 'Session not found');
    }
    // A student scanned into another class's register is treated like an
    // unknown ID at this gate: no entry, no crash (the service contract
    // promises an outcome for every scan).
    if (student.classId != session.classId) {
      return UnknownOutcome(rawValue);
    }

    final existing = await _attendance.entryFor(
      sessionId: sessionId,
      studentId: student.id,
    );
    if (existing != null) return AlreadyMarkedOutcome(student, existing);
    if (session.isClosed) {
      throw SessionClosedException(sessionId);
    }

    final now = _now();
    var status = AttendanceStatus.present;
    final start = session.startTimeMinutes;
    final lateAfter = session.lateAfterMinutes;
    if (start != null && lateAfter != null) {
      final nowMinutes = now.hour * 60 + now.minute;
      if (nowMinutes > start + lateAfter) {
        status = AttendanceStatus.late;
      }
    }

    final entry = await _attendance.mark(
      sessionId: sessionId,
      studentId: student.id,
      status: status,
      method: MarkMethod.scanId,
      rawScanValue: rawValue,
    );
    return MarkedOutcome(student, entry);
  }
}
