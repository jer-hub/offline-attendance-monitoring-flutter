import 'package:classmark/core/theme.dart';
import 'package:classmark/core/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(ThemeData theme, {String value = 'b'}) {
    return MaterialApp(
      theme: theme,
      home: Scaffold(
        body: AppSelectField<String>(
          value: value,
          label: 'Class',
          prefixIcon: Icons.school_outlined,
          options: const [
            (value: 'a', label: 'Alpha'),
            (value: 'b', label: 'Beta'),
          ],
          onChanged: (_) {},
        ),
      ),
    );
  }

  testWidgets('open menu uses rounded surfaceContainerLow popup',
      (tester) async {
    await tester.pumpWidget(host(buildDarkTheme()));
    await tester.pump();
    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();

    final menuFinder = find.byType(DropdownButtonHideUnderline);
    expect(tester.takeException(), isNull);
    expect(menuFinder, findsWidgets);

    // The popup surface is painted by the framework's private
    // _DropdownMenuPainter; assert its public fields via dynamic.
    Object? borderPainter;
    for (final e in find.byType(CustomPaint).evaluate()) {
      final painter = (e.widget as CustomPaint).painter;
      if (painter.runtimeType.toString() == '_DropdownMenuPainter') {
        borderPainter = painter;
      }
    }
    expect(borderPainter, isNotNull,
        reason: 'open menu should paint its shaped surface');
    final dyn = borderPainter! as dynamic;
    expect(dyn.elevation, 2);
    expect(dyn.color, buildDarkTheme().colorScheme.surfaceContainerLow);
    expect(dyn.borderRadius, BorderRadius.circular(12));
    expect(find.byType(ClipRRect), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('closed field has no check icon; menu shows one on selected',
      (tester) async {
    await tester.pumpWidget(host(buildLightTheme()));
    await tester.pump();
    expect(find.byIcon(Icons.check), findsNothing);

    await tester.tap(find.text('Beta'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsOneWidget);

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('parent-driven rebuild updates displayed value',
      (tester) async {
    await tester.pumpWidget(host(buildLightTheme(), value: 'a'));
    await tester.pump();
    expect(find.text('Alpha'), findsOneWidget);
    await tester.pumpWidget(host(buildLightTheme(), value: 'b'));
    await tester.pump();
    expect(find.text('Beta'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
