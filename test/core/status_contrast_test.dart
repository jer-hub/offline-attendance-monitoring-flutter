import 'dart:math' as math;

import 'package:classmark/core/models/domain.dart';
import 'package:classmark/core/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

int _red(Color c) => (c.toARGB32() >> 16) & 0xFF;
int _green(Color c) => (c.toARGB32() >> 8) & 0xFF;
int _blue(Color c) => c.toARGB32() & 0xFF;

double _relativeLuminance(Color c) {
  double lin(int v) {
    final s = v / 255.0;
    return s <= 0.03928 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * lin(_red(c)) + 0.7152 * lin(_green(c)) + 0.0722 * lin(_blue(c));
}

double _contrast(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final hi = l1 > l2 ? l1 : l2;
  final lo = l1 > l2 ? l2 : l1;
  return (hi + 0.05) / (lo + 0.05);
}

Color _blend(Color fg, Color bg, double alpha) {
  int mix(int a, int b) => (a * alpha + b * (1 - alpha)).round();
  return Color.fromARGB(
    255,
    mix(_red(fg), _red(bg)),
    mix(_green(fg), _green(bg)),
    mix(_blue(fg), _blue(bg)),
  );
}

void main() {
  testWidgets('status chip text meets 4.5:1 contrast in light and dark',
      (tester) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      late Map<AttendanceStatus?, Color> colors;
      late ColorScheme scheme;
      await tester.pumpWidget(
        MaterialApp(
          theme: brightness == Brightness.light
              ? buildLightTheme()
              : buildDarkTheme(),
          home: Builder(
            builder: (context) {
              scheme = Theme.of(context).colorScheme;
              colors = {
                for (final s in AttendanceStatus.values)
                  s: statusColor(context, s),
                null: statusColor(context, null),
              };
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pump();
      final surface = scheme.surface;
      for (final entry in colors.entries) {
        final fg = entry.value;
        final bg = _blend(fg, surface, 0.18);
        final ratio = _contrast(fg, bg);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason:
              '${brightness.name} ${entry.key} chip contrast $ratio < 4.5',
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    }
  });
}
