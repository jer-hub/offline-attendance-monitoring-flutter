import 'package:classmark/core/database/connection.dart';
import 'package:classmark/core/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

void main() {
  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(openOnDeviceDatabase()),
      ],
      child: const ClassMarkApp(),
    ),
  );
}
