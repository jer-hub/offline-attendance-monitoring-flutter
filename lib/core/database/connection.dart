import 'package:classmark/core/database/app_database.dart';
import 'package:drift_flutter/drift_flutter.dart';

AppDatabase openOnDeviceDatabase() {
  return AppDatabase(driftDatabase(name: 'classmark'));
}
