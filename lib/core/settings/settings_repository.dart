import 'package:classmark/core/database/app_database.dart';

class SettingsRepository {
  final AppDatabase _db;

  SettingsRepository(this._db);

  Future<String> _get(String key) async {
    final row = await (_db.select(_db.appSettings)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value ?? '';
  }

  Future<void> _set(String key, String value) async {
    await _db.into(_db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: key, value: value.trim()),
        );
  }

  Future<String> schoolName() => _get('school_name');
  Future<void> setSchoolName(String value) => _set('school_name', value);

  Future<String> idPrefixToStrip() => _get('id_prefix_to_strip');
  Future<void> setIdPrefixToStrip(String value) =>
      _set('id_prefix_to_strip', value);
}
