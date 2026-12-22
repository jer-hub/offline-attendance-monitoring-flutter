# ClassMark UI/UX Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Redesign ClassMark's UI/UX — Material 3 light/dark theme with status colours, a bottom-navigation shell for Classes/Attendance/Reports/Settings, compact marking rows with a progress header, tabbed Reports, and sectioned Settings — with zero changes to repositories, scan matching, export, or backup logic, and all 44 existing tests still green.

**Architecture:** A new `MainShell` (NavigationBar + IndexedStack) hosts the existing screen widgets unchanged in their data flow; a shared `lib/core/theme.dart` + `lib/core/widgets.dart` supply theme tokens, status colours, and common widgets (StatusChip, EmptyState, SectionCard, StudentAvatar). Screens are restyled in place, keeping every label/behavior the tests pin.

**Tech Stack:** Flutter/Dart (existing), Material 3, Riverpod (existing providers), intl (existing). No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-22-ui-redesign-design.md`

## Global Constraints

- No changes to repositories, services, DB schema, or `pubspec` dependencies — widgets/routes/theme only.
- Test-pinned labels survive verbatim: `Present` (marking quick button), `Classes`, student names/class name, `Icons.upload_file`, `Import failed`, `Find manually`, session titles. All 44 tests pass; only `test/widget_test.dart` may change (it pumps the old non-shell home and is updated in Task 2 to pump through the new providers/shell).
- Keep the initState-cached-stream pattern in every rebuilt screen (creating Drift watch streams in `build` rebuild-loops forever).
- Widget tests dispose the tree and pump briefly before ending (Drift zero-duration cleanup timer), per the Task 4 pattern.
- Branch `feature/ui-redesign` off `main`; each task ends green (its tests + analyze) and committed.

## Review Focus

- **Marking a student still writes `present`/`manual` after the row restyle:** expected — tapping the compact row's `Present` button marks exactly as before. Tested in Task 4 (existing widget test, unchanged assertions).
- **Shell tab switching keeps each tab's screen state:** expected — IndexedStack preserves scroll/selection across tabs; no stream resubscription loops. Tested in Task 2 (shell smoke test pumps all four tabs).
- **Dark theme readability of status chips:** expected — chips use theme-derived colours readable on both schemes. Checked by Task 1 widget test pumping StatusChip in light and dark themes.
- **Reports tab switch with a class selected:** expected — monthly and register views both render for the same class without streambreaks. Tested in Task 5.
- **Scan screen on desktop (no camera):** expected — error placeholder + manual entry still work; banner cards restyled without behavior change. Verified in Task 6 by analyze + existing scan tests (no camera in CI).

---

### Task 1: Theme tokens and shared widgets

**Files:**
- Create: `lib/core/theme.dart`, `lib/core/widgets.dart`
- Test: `test/core/theme_widgets_test.dart`

**Interfaces:**
- Produces in `theme.dart`:
  - `ThemeData buildLightTheme()` and `ThemeData buildDarkTheme()` — `colorSchemeSeed: Colors.indigo`, `useMaterial3: true`, `CardThemeData` radius 12 with `surfaceContainerLow` color + outline variant border, `InputDecorationTheme` filled with `surfaceContainerHighest`, `ChipThemeData` compact padding, `scaffoldBackgroundColor: surface`.
  - `Color statusColor(BuildContext context, AttendanceStatus? status)` — present→`colorScheme.primary` blended green (`Colors.green`), late→`Colors.amber.shade800`, absent→`colorScheme.error`, halfDay→`Colors.blueGrey`, leave→`Colors.purple`; null status → `colorScheme.outlineVariant`.
- Produces in `widgets.dart`:
  - `class StatusChip extends StatelessWidget { final AttendanceStatus? status; const StatusChip({super.key, required this.status}); }` — label from `statusLabel`-equivalent mapping (present "Present", late "Late", absent "Absent", halfDay "Half day", leave "Leave", null "Not marked"), `Chip` with `statusColor` background at 18% opacity and darker foreground; `labelStyle` small.
  - `class EmptyState extends StatelessWidget { final IconData icon; final String title; final String? message; final VoidCallback? onAction; final String? actionLabel; }` — centered icon in a tonal circle, title, optional message, optional filled button.
  - `class SectionCard extends StatelessWidget { final String title; final Widget child; }` — `Card` + padded column with title text.
  - `class StudentAvatar extends StatelessWidget { final Student student; }` — moved from `roster_screens.dart` (photo file if exists else initials via `studentInitials`, which also moves here; `roster_screens.dart` re-exports both from `widgets.dart` so existing imports keep working).

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('StatusChip shows label in light and dark theme', (tester) async {
  for (final brightness in [Brightness.light, Brightness.dark]) {
    await tester.pumpWidget(MaterialApp(
      theme: brightness == Brightness.light ? buildLightTheme() : buildDarkTheme(),
      home: const Scaffold(body: StatusChip(status: AttendanceStatus.present)),
    ));
    await tester.pump();
    expect(find.text('Present'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }
});
testWidgets('StatusChip null shows Not marked', (tester) async { /* similar */ });
test('statusColor differs per status', () { /* via a pushed context or a test widget capturing Theme */ });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/theme_widgets_test.dart`
Expected: FAIL (`theme.dart`/`widgets.dart` missing)

- [ ] **Step 3: Implement `theme.dart` and `widgets.dart`**

Per Interfaces. `statusLabel` stays in `marking_screens.dart` (single source; `widgets.dart` defines its own tiny label map to avoid a feature→core import cycle — actually import direction is feature→core is wrong, so widgets.dart owns the label map and `marking_screens.dart` imports it, re-exporting `statusLabel` for compatibility).

- [ ] **Step 4: Run test to verify it passes, then analyze**

Run: `flutter test test/core/theme_widgets_test.dart && flutter analyze`
Expected: PASS, no issues

- [ ] **Step 5: Commit**

```bash
git add lib/core/theme.dart lib/core/widgets.dart test/core/theme_widgets_test.dart
git commit -m "feat: app theme tokens and shared widgets"
```

### Task 2: MainShell with bottom navigation and app wiring

**Files:**
- Create: `lib/core/main_shell.dart`
- Modify: `lib/app.dart` (theme wiring, home = shell, keep routes), `test/widget_test.dart` (pump shell with in-memory DB override)
- Test: `test/core/main_shell_test.dart`

**Interfaces:**
- Consumes: `ClassesScreen`, `SessionsScreen`, `ReportsScreen`, `SettingsScreen` (existing widgets, unchanged signatures).
- Produces `MainShell extends ConsumerStatefulWidget` — `Scaffold` with `NavigationBar` (destinations: Classes `Icons.school_outlined`/`Icons.school`, Attendance `Icons.fact_check_outlined`/`fact_check`, Reports `Icons.assessment_outlined`/`assessment`, Settings `Icons.settings_outlined`/`settings`), body `IndexedStack(index: _index, children: [ClassesScreen(), SessionsScreen(), ReportsScreen(), SettingsScreen()])`, `onDestinationSelected` setState. No `AppBar` duplication: each tab screen keeps its own.
- `lib/app.dart`: `MaterialApp(theme: buildLightTheme(), darkTheme: buildDarkTheme(), themeMode: ThemeMode.system, home: const MainShell(), onGenerateRoute: <unchanged>)`.

- [ ] **Step 1: Write the failing shell test**

```dart
testWidgets('shell shows four destinations and switches tabs', (tester) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  await tester.pumpWidget(ProviderScope(
    overrides: [appDatabaseProvider.overrideWithValue(db)],
    child: const MainShell(),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  expect(find.text('Classes'), findsWidgets);
  await tester.tap(find.text('Settings'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  expect(find.text('Settings'), findsWidgets);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 10));
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/main_shell_test.dart`
Expected: FAIL (`MainShell` undefined)

- [ ] **Step 3: Implement `MainShell` and rewire `app.dart`**

Per Interfaces. Update `test/widget_test.dart` to pump `ProviderScope(overrides: [appDatabaseProvider...], child: const ClassMarkApp())` and dispose the tree (existing dispose pattern), still expecting `Classes`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/core/main_shell_test.dart test/widget_test.dart && flutter analyze`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/core/main_shell.dart lib/app.dart test/core/main_shell_test.dart test/widget_test.dart
git commit -m "feat: bottom navigation shell and app theme wiring"
```

### Task 3: Classes and Students screens restyle

**Files:**
- Modify: `lib/features/roster/roster_screens.dart` (ClassesScreen, StudentsScreen, StudentFormScreen layout; StudentAvatar/studentInitials re-exported from core widgets)
- Test: existing `test/features/roster/roster_screens_test.dart` (must pass unchanged), `test/features/roster/roster_repository_test.dart`, `test/features/roster/import_service_test.dart`

**Interfaces:**
- Consumes: `StatusChip`, `EmptyState`, `SectionCard`, `StudentAvatar` from Task 1 (via `roster_screens.dart` re-export of `studentInitials`/`StudentAvatar` for `scan_screen.dart` compatibility).
- ClassesScreen: header text "Your classes" + subtitle count; each class a `Card`/`ListTile` with name, year subtitle, students count subtitle (per-class `watchStudents(id).first` via a small cached-future map in State, or `StreamBuilder` — builder must cache streams per row in State fields keyed by class id to avoid resubscribe loops); delete moved into `PopupMenuButton` ("Delete class"); tap navigates to `/students` as today; empty uses `EmptyState` with "Create class" action calling the existing dialog; FAB kept.
- StudentsScreen: app bar title + archived toggle + sessions + `Icons.upload_file` (unchanged); search `TextField` (filled) above the list filtering by name/ID in-memory; rows: avatar, name, ID, archived tag (`Chip` "Archived" grey) when `!isActive`, trailing archive/unarchive icons as today; empty uses `EmptyState`.
- StudentFormScreen: fields in `SectionCard`s ("Details"), photo picker as a tonal button row; save button full-width filled. Labels unchanged.

- [ ] **Step 1: Run the roster tests to confirm current green baseline**

Run: `flutter test test/features/roster`
Expected: PASS (baseline before restyle)

- [ ] **Step 2: Restyle the three screens**

Per Interfaces, behavior and labels otherwise unchanged. Move `StudentAvatar`/`studentInitials` implementations to `lib/core/widgets.dart`; in `roster_screens.dart` add `export 'package:classmark/core/widgets.dart' show StudentAvatar, studentInitials;` and remove local definitions.

- [ ] **Step 3: Run roster tests and analyze**

Run: `flutter test test/features/roster && flutter analyze`
Expected: PASS

- [ ] **Step 4: Commit**

```bash
git add lib/features/roster/roster_screens.dart lib/core/widgets.dart
git commit -m "feat: restyle classes and students screens"
```

### Task 4: Attendance sessions and marking restyle

**Files:**
- Modify: `lib/features/attendance/marking_screens.dart` (SessionsScreen hero + rows; MarkingScreen progress header + compact rows; status sheet colours)
- Test: existing `test/features/attendance/marking_screens_test.dart` + `attendance_repository_test.dart` + `scan_matching_service_test.dart` (unchanged, must pass)

**Interfaces:**
- Consumes: `StatusChip`, `EmptyState`, `statusColor` (Task 1), `statusLabel` (re-exported via marking_screens per Task 1 note).
- SessionsScreen: "Today's register" hero `Card` (filled button full-width, date subtext), "New activity" outlined button; session rows: leading tonal icon tile, title/date, trailing `Chip` Open (primary tonal) / Closed (grey). Reports app-bar icon removed.
- MarkingScreen header: progress block — `Text('$marked of $total marked')`, `LinearProgressIndicator(value: total == 0 ? 0 : marked/total)`, counts line `'$p Present · $l Late · $a Absent'`; search field filled with search icon; rows are compact `ListTile`s (avatar, name, ID subtitle, `StatusChip`, trailing `FilledButton.tonal` labelled exactly `Present`, min height 48); tap opens the status sheet (buttons coloured via `statusColor` foregrounds); closed banner becomes a tonal `Card` row with lock icon. Export/scan/close actions unchanged.

- [ ] **Step 1: Run attendance tests for a green baseline**

Run: `flutter test test/features/attendance`
Expected: PASS

- [ ] **Step 2: Restyle SessionsScreen and MarkingScreen**

Per Interfaces. Keep the two nested StreamBuilders, `_mark`, close/reopen dialog copy, and the `Present` label.

- [ ] **Step 3: Run attendance tests and analyze**

Run: `flutter test test/features/attendance && flutter analyze`
Expected: PASS

- [ ] **Step 4: Commit**

```bash
git add lib/features/attendance/marking_screens.dart
git commit -m "feat: restyle attendance sessions and marking screens"
```

### Task 5: Reports tabs and Settings sections restyle

**Files:**
- Modify: `lib/features/reports/report_screens.dart` (ReportsScreen → TabBar Monthly/Register; SettingsScreen → SectionCards)
- Test: existing `test/features/reports/report_screens_test.dart`, `export_service_test.dart`, `backup_service_test.dart` (unchanged, must pass)

**Interfaces:**
- Consumes: `StatusChip`, `SectionCard`, `EmptyState` (Task 1), existing export/backup providers.
- ReportsScreen: keep class picker + cached streams/futures exactly; wrap monthly/register bodies in a `TabBar` (`Tab(text: 'Monthly')`, `Tab(text: 'Register')`) under the picker inside a `DefaultTabController(length: 2)`; monthly rows get a trailing `%` chip (primary tonal); register rows use `StatusChip` instead of raw enum text (label now humanised — deliberate improvement, no test pins the raw name); export buttons unchanged.
- SettingsScreen: "School" `SectionCard` (name, prefix, Save), "Backup & restore" `SectionCard` (existing explanatory text + Export/Restore buttons); behaviours/dialogs unchanged.

- [ ] **Step 1: Run reports tests for a green baseline**

Run: `flutter test test/features/reports`
Expected: PASS

- [ ] **Step 2: Restyle ReportsScreen and SettingsScreen**

Per Interfaces. Preserve the `_ensureMonthly`/`_ensureSessions`/`_ensureRegisterStreams` caching and highlighted register stream behavior from the fix pass (nested StreamBuilders).

- [ ] **Step 3: Run reports tests and analyze**

Run: `flutter test test/features/reports && flutter analyze`
Expected: PASS

- [ ] **Step 4: Commit**

```bash
git add lib/features/reports/report_screens.dart
git commit -m "feat: tabbed reports and sectioned settings"
```

### Task 6: Scan screen polish, full verification, rebuilds

**Files:**
- Modify: `lib/features/attendance/scan_screen.dart` (banner cards, counter chip, manual row)
- Test: full suite `flutter test`, `flutter analyze`, Windows + APK builds

**Interfaces:**
- Consumes: scan matching service outcomes unchanged; `StudentAvatar` now from core widgets (re-export keeps import working — update the import to `core/widgets.dart` directly).
- Banner: rounded `Card` spec — marked: green check icon + avatar + name + "Present/Late HH:mm"; already: amber tonal card; unknown: error-tonal card with "Find manually"; error: error card; idle hint card. Counter becomes a chip row "Present X/Y". Manual entry row: filled field + `Mark` button (label unchanged). Pause/resume app-bar action unchanged.

- [ ] **Step 1: Restyle `_banner`, counter, and manual-entry row**

Per Interfaces; `_handleRaw`, `_onDetect`, suppression, and pause logic untouched.

- [ ] **Step 2: Full verification**

Run: `flutter test && flutter analyze`
Expected: all tests PASS (44 + new theme/shell tests), zero issues

- [ ] **Step 3: Rebuild desktop and APK**

Run: `flutter build windows --release` then `flutter build apk --release` (with `JAVA_HOME` set to Android Studio JBR if needed)
Expected: both succeed; `build/app/outputs/flutter-apk/app-release.apk` refreshed

- [ ] **Step 4: Commit**

```bash
git add lib/features/attendance/scan_screen.dart
git commit -m "feat: polish scan screen banners and counter"
```

---

## Self-review notes (writer)

- Spec coverage: navigation shell (T2), theme/status colours (T1), shared widgets (T1), Classes/Students (T3), Sessions hero (T4), marking progress/rows (T4), Reports tabs (T5), Settings sections (T5), Scan banners (T6). No gaps.
- Type consistency: `StatusChip(status:)`, `buildLightTheme()/buildDarkTheme()`, `statusColor(context, status)` used identically in T3–T6. `statusLabel` ownership: defined in `widgets.dart`, re-exported by `marking_screens.dart`.
- Proportion: plan ≈ spec length; code steps name signatures/behaviors, bodies left to the implementer.
