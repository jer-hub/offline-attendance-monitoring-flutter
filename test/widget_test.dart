import 'package:classmark/app.dart';
import 'package:classmark/core/database/app_database.dart';
import 'package:classmark/core/providers.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('home screen shows Classes', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const ClassMarkApp(),
      ),
    );
    await tester.pump();

    expect(find.text('Classes'), findsWidgets);

    // Dispose the tree so Drift query-stream cleanup timers can fire
    // before the pending-timer invariant check.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
