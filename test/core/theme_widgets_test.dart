import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/theme.dart';
import 'package:classmark/core/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('StatusChip shows label in light and dark theme',
      (tester) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: brightness == Brightness.light
              ? buildLightTheme()
              : buildDarkTheme(),
          home: const Scaffold(
            body: StatusChip(status: AttendanceStatus.present),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Present'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    }
  });

  testWidgets('StatusChip null shows Not marked', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: const Scaffold(body: StatusChip(status: null)),
      ),
    );
    await tester.pump();
    expect(find.text('Not marked'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('statusColor differs per status', (tester) async {
    final colors = <AttendanceStatus?, Color>{};
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Builder(
          builder: (context) {
            for (final s in AttendanceStatus.values) {
              colors[s] = statusColor(context, s);
            }
            colors[null] = statusColor(context, null);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pump();
    final unique = colors.values.toSet();
    expect(unique.length, colors.length);
    expect(colors[AttendanceStatus.present], isNot(colors[null]));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('EmptyState shows title and action', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: Scaffold(
          body: EmptyState(
            icon: Icons.school_outlined,
            title: 'No classes yet',
            message: 'Create your first class to get started.',
            actionLabel: 'Create class',
            onAction: () => tapped = true,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('No classes yet'), findsOneWidget);
    await tester.tap(find.text('Create class'));
    await tester.pump();
    expect(tapped, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('SectionCard shows title and child', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(),
        home: const Scaffold(
          body: SectionCard(title: 'School', child: Text('Body text')),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('School'), findsOneWidget);
    expect(find.text('Body text'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
