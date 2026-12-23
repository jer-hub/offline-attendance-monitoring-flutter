# Select Field Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the app's three stock dropdowns with one shared, restyled `AppSelectField` (filled field, leading icon, rounded menu, 48dp rows with selected checkmark) plus a `dropdownMenuTheme` token — behaviour, labels, handlers, and stream caching unchanged.

**Architecture:** `AppSelectField<T>` in `lib/core/widgets.dart` wraps `DropdownButtonFormField<T>` with theme-inherited decoration; the three call sites (Attendance class, Reports class, Reports session) pass `List<({T value, String label})>` options and keep their existing `onChanged` logic verbatim.

**Tech Stack:** Flutter/Dart (existing), Material 3. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-23-select-field-design.md`

## Global Constraints

- No behaviour changes: same labels ("Class", "Session"), same values, same `onChanged` handlers, same `_selectedClassId`/`_selectedSessionId` derivation and stream caching.
- All 51 existing tests pass unmodified; the new widget test is additive.
- Menu rows ≥48dp; field/menu radius 12dp; selected row shows a check icon.
- Branch `feature/select-redesign` off `main`; each task ends green (its tests + analyze) and committed. Execution method (already supplied by the user in the previous run): **Native** — implement in-session.

## Review Focus

- **Selecting a different class still swaps the sessions stream:** expected — Attendance picker `onChanged` sets `_selectedClassId` and recreates `_sessionsStream`. Covered by Task 2's widget test (tap menu item, expect handler value).
- **Long session titles truncate instead of overflowing:** expected — `isExpanded: true` + ellipsis. Verified in Task 1 test with a long label at a narrow surface.
- **Menu readable in dark theme:** expected — menu color from `dropdownMenuTheme` (`surfaceContainerLow`). Verified in Task 1 test by pumping dark theme.
- **Selected value always present in items:** expected — call sites derive `selectedId` from the live list before building options, so `initialValue` is always a member. Preserved by keeping derivation code untouched in Task 2.

---

### Task 1: AppSelectField widget + dropdownMenuTheme token

**Files:**
- Modify: `lib/core/widgets.dart` (add `AppSelectField`)
- Modify: `lib/core/theme.dart` (add `dropdownMenuTheme`)
- Test: `test/core/select_field_test.dart`

**Interfaces:**
- Produces `class AppSelectField<T> extends StatelessWidget`:
  - `const AppSelectField({super.key, required this.value, required this.options, required this.onChanged, this.label, this.prefixIcon})`
  - `final T value; final List<({T value, String label})> options; final ValueChanged<T?> onChanged; final String? label; final IconData? prefixIcon;`
  - Builds `DropdownButtonFormField<T>(initialValue: value, isExpanded: true, icon: const Icon(Icons.expand_more), menuMaxHeight: 320, decoration: InputDecoration(labelText: label, prefixIcon: prefixIcon == null ? null : Icon(prefixIcon)), items: [for each option: DropdownMenuItem(value: o.value, child: Row(children: [if (o.value == value) const Icon(Icons.check, size: 20) else const SizedBox(width: 20), const SizedBox(width: 8), Expanded(child: Text(o.label, overflow: TextOverflow.ellipsis))]))], onChanged: onChanged)`.
- Produces in `theme.dart` `_buildTheme`: `dropdownMenuTheme: DropdownMenuThemeData(menuStyle: MenuStyle(shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerLow), elevation: WidgetStatePropertyAll(2)))`.

- [ ] **Step 1: Write the failing test**

```dart
testWidgets('AppSelectField shows value and reports change', (tester) async {
  String? chosen;
  await tester.pumpWidget(MaterialApp(
    theme: buildLightTheme(),
    home: Scaffold(body: AppSelectField<String>(
      value: 'a',
      label: 'Class',
      prefixIcon: Icons.school_outlined,
      options: [(value: 'a', label: 'Alpha'), (value: 'b', label: 'Beta')],
      onChanged: (v) => chosen = v,
    )),
  ));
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
testWidgets('AppSelectField truncates long labels at narrow width', (tester) async {
  tester.view.physicalSize = const Size(320, 600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(/* dark theme, long label option */);
  await tester.pump();
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 10));
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/select_field_test.dart`
Expected: FAIL (`AppSelectField` undefined)

- [ ] **Step 3: Implement `AppSelectField` and the theme token**

Per Interfaces.

- [ ] **Step 4: Run test to verify it passes, then analyze**

Run: `flutter test test/core/select_field_test.dart && flutter analyze`
Expected: PASS, no issues

- [ ] **Step 5: Commit**

```bash
git add lib/core/widgets.dart lib/core/theme.dart test/core/select_field_test.dart
git commit -m "feat: shared restyled select field widget"
```

### Task 2: Swap the three pickers to AppSelectField + rebuilds

**Files:**
- Modify: `lib/features/attendance/marking_screens.dart:159-173` (class picker)
- Modify: `lib/features/reports/report_screens.dart:192-208` (class picker), `lib/features/reports/report_screens.dart:322-343` (session picker)
- Test: full suite `flutter test`, `flutter analyze`, Windows + APK builds

**Interfaces:**
- Consumes: `AppSelectField<String>` from Task 1; existing `_selectedClassId`/`_selectedSessionId` derivation and `onChanged` bodies unchanged.
- Class pickers: `AppSelectField<String>(value: selectedId, label: 'Class', prefixIcon: Icons.school_outlined, options: [for (final c in classes) (value: c.id, label: c.name)], onChanged: <existing body>)`.
- Session picker: `AppSelectField<String>(value: selected.id, label: 'Session', prefixIcon: Icons.event_outlined, options: [for (final s in sessions) (value: s.id, label: '${s.title} — ${DateFormat('d MMM yyyy').format(s.date)}')], onChanged: <existing body>)`.

- [ ] **Step 1: Swap all three call sites**

Per Interfaces; handlers and surrounding derivation/stream code untouched.

- [ ] **Step 2: Full verification**

Run: `flutter test && flutter analyze`
Expected: all tests PASS (51 existing + new select tests), zero issues

- [ ] **Step 3: Rebuild desktop and APK**

Run: `flutter build windows --release` then `flutter build apk --release` (set `JAVA_HOME` to Android Studio's JBR if Gradle needs it)
Expected: both succeed

- [ ] **Step 4: Commit**

```bash
git add lib/features/attendance/marking_screens.dart lib/features/reports/report_screens.dart
git commit -m "feat: use restyled select fields for class and session pickers"
```

---
