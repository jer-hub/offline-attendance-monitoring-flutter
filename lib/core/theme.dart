import 'package:classmark/core/models/domain.dart';
import 'package:flutter/material.dart';

ThemeData _buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: Colors.indigo,
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: scheme.surface,
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    ),
    chipTheme: ChipThemeData(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerLow),
        elevation: const WidgetStatePropertyAll(2),
      ),
    ),
  );
}

ThemeData buildLightTheme() => _buildTheme(Brightness.light);
ThemeData buildDarkTheme() => _buildTheme(Brightness.dark);

/// Single source for per-status colours, shared by chips, sheets, and
/// banners so every screen reads the same way in light and dark themes.
///
/// Colours are brightness-aware so status text keeps ≥4.5:1 contrast on
/// its 18%-tint chip background in both schemes (pinned by
/// test/core/status_contrast_test.dart). The null (unmarked) foreground
/// is `onSurfaceVariant` — never the near-invisible `outlineVariant`.
Color statusColor(BuildContext context, AttendanceStatus? status) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final dark = theme.brightness == Brightness.dark;
  return switch (status) {
    AttendanceStatus.present =>
      dark ? Colors.green.shade200 : Colors.green.shade900,
    AttendanceStatus.late =>
      dark ? Colors.amber.shade200 : Colors.brown.shade700,
    AttendanceStatus.absent => scheme.error,
    AttendanceStatus.halfDay =>
      dark ? Colors.blueGrey.shade100 : Colors.blueGrey.shade900,
    AttendanceStatus.leave =>
      dark ? Colors.purple.shade200 : Colors.purple.shade900,
    null => scheme.onSurfaceVariant,
  };
}
