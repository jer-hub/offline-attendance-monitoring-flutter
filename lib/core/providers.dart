import 'package:classmark/core/database/app_database.dart';
import 'package:classmark/core/settings/settings_repository.dart';
import 'package:classmark/features/attendance/attendance_repository.dart';
import 'package:classmark/features/roster/import_service.dart';
import 'package:classmark/features/attendance/scan_matching_service.dart';
import 'package:classmark/features/reports/backup_service.dart';
import 'package:classmark/features/reports/export_service.dart';
import 'package:classmark/features/roster/roster_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Overridden in `main()` with the on-device database; tests override with
/// an in-memory database.
final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('appDatabaseProvider must be overridden'),
);

final rosterRepositoryProvider = Provider<RosterRepository>(
  (ref) => RosterRepository(ref.watch(appDatabaseProvider)),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(appDatabaseProvider)),
);

final importServiceProvider = Provider<ImportService>(
  (ref) => ImportService(ref.watch(rosterRepositoryProvider)),
);

final attendanceRepositoryProvider = Provider<AttendanceRepository>(
  (ref) => AttendanceRepository(ref.watch(appDatabaseProvider)),
);

final scanMatchingServiceProvider = Provider<ScanMatchingService>(
  (ref) => ScanMatchingService(
    roster: ref.watch(rosterRepositoryProvider),
    attendance: ref.watch(attendanceRepositoryProvider),
    settings: ref.watch(settingsRepositoryProvider),
  ),
);

final exportServiceProvider = Provider<ExportService>(
  (ref) => ExportService(),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(ref.watch(appDatabaseProvider)),
);
