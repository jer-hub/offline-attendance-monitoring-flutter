import 'package:classmark/core/main_shell.dart';
import 'package:classmark/core/theme.dart';
import 'package:classmark/features/attendance/marking_screens.dart';
import 'package:classmark/features/reports/report_screens.dart';
import 'package:classmark/features/roster/roster_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ClassMarkApp extends ConsumerWidget {
  const ClassMarkApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'ClassMark',
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: ThemeMode.system,
      home: const MainShell(),
      onGenerateRoute: (settings) {
        if (settings.name == '/settings') {
          return MaterialPageRoute(
            settings: settings,
            builder: (_) => const SettingsScreen(),
          );
        }
        if (settings.name == '/reports') {
          return MaterialPageRoute(
            settings: settings,
            builder: (_) => ReportsScreen(
              initialClassId: settings.arguments as String?,
            ),
          );
        }
        if (settings.name == '/sessions') {
          return MaterialPageRoute(
            settings: settings,
            builder: (_) => SessionsScreen(
              initialClassId: settings.arguments as String?,
            ),
          );
        }
        if (settings.name == '/students') {
          final args = settings.arguments as (String, String);
          return MaterialPageRoute(
            settings: settings,
            builder: (_) =>
                StudentsScreen(classId: args.$1, className: args.$2),
          );
        }
        return null;
      },
    );
  }
}
