import 'package:classmark/core/database/app_database.dart';
import 'package:classmark/core/settings/settings_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SettingsRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = SettingsRepository(db);
  });

  tearDown(() async => db.close());

  test('defaults are empty strings', () async {
    expect(await repo.schoolName(), '');
    expect(await repo.idPrefixToStrip(), '');
  });

  test('set then get round-trips both values', () async {
    await repo.setSchoolName('  Ridge School ');
    await repo.setIdPrefixToStrip('ID-');
    expect(await repo.schoolName(), 'Ridge School');
    expect(await repo.idPrefixToStrip(), 'ID-');
  });
}
