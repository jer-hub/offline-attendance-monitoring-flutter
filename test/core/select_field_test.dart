import 'package:classmark/core/theme.dart';
import 'package:classmark/core/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AppSelectField shows value and reports change',
      (tester) async {
    String? chosen;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          body: AppSelectField<String>(
            value: 'a',
            label: 'Class',
            prefixIcon: Icons.school_outlined,
            options: const [
              (value: 'a', label: 'Alpha'),
              (value: 'b', label: 'Beta'),
            ],
            onChanged: (v) => chosen = v,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Alpha'), findsOneWidget);
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    expect(chosen, 'b');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('AppSelectField truncates long labels at narrow width',
      (tester) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(),
        home: const Scaffold(
          body: AppSelectField<String>(
            value: 'long',
            label: 'Session',
            options: [
              (
                value: 'long',
                label: 'A very long activity session title that keeps going',
              ),
            ],
            onChanged: null,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
