# Teacher Attendance (Offline) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build ClassMark, an Android-first offline attendance app where a teacher imports a class roster once, then marks a class day or school activity in under a minute by scanning student school IDs (with photo-grid/search fallback), and exports registers and backups from local storage only.

**Architecture:** A single Flutter app with all state in a local Drift/SQLite database. Feature repositories own the data and rules (roster, sessions, settings); a single scan-matching service turns any raw school-ID value (camera scan or manual entry) into a marked entry; screens are thin Riverpod consumers of repository streams. No network calls anywhere in the MVP.

**Tech Stack:** Flutter/Dart (current stable at scaffold time, recorded in `pubspec.lock`), Drift + `drift_flutter` + `sqlite3_flutter_libs`, `flutter_riverpod`, `mobile_scanner` (fallback source: `nfc_manager`), `csv`, `pdf`, `share_plus`, `path_provider`, `file_picker`, `image_picker`, `uuid`, `intl`; dev: `build_runner`, `drift_dev`, `flutter_lints`.

**Spec:** `docs/superpowers/specs/2026-12-10-teacher-attendance-design.md`

## Global Constraints

- Fully offline: no network calls, accounts, or server dependencies in the MVP; every core flow must pass in airplane mode.
- Android-first: the release gate is a release Android APK. iOS build config is best-effort only.
- `schoolId` is unique across the whole app in the MVP; one entry per student per session, enforced by a database unique constraint on `(sessionId, studentId)`.
- Status values are exactly: `present`, `late`, `absent`, `halfDay`, `leave`. Method values are exactly: `scanId`, `manual`, `systemClose`.
- Monthly attendance %: denominator = sessions held for the class that month; numerator = Present + Late + 0.5 × Half-day. Leave and Absent count 0.
- Closing a session fills every unmarked active student with `absent`/`systemClose` and locks the session; reopening is explicit and keeps existing entries.
- Unknown, duplicate, or malformed ID scans must never create a wrong entry and never crash the flow; manual fallback by photo-grid tap or name/ID search is always available.
- Backup restore must validate the entire file before writing anything, and must require explicit overwrite confirmation.

## Review Focus

- **Unknown or prefix-encoded school ID scan:** expected — red "unknown ID" state showing the raw value, no entry created, one tap to manual search. Tested in Task 7.
- **Duplicate scan of the same ID in one session:** expected — "already present at HH:mm", no second entry. Tested in Task 7.
- **Forgotten or lost school ID:** expected — teacher finds the student by search/photo and taps Present in seconds; entry records method `manual`. Tested in Task 6.
- **Scan after the late threshold, or marking in a closed session:** expected — scan records `late`; session service rejects marks on closed sessions until reopened. Tested in Tasks 5 and 7.
- **Corrupt backup file or restore over existing data:** expected — `BackupFormatException` with the database unchanged; restore over data only after confirmation. Tested in Task 8.

## File Structure

- `lib/main.dart` — app entry, `ProviderScope`, database provider wiring.
- `lib/app.dart` — `MaterialApp`, theme, route table.
- `lib/core/models/domain.dart` — enums and plain domain models + summaries (no Drift types leak past repositories).
- `lib/core/database/app_database.dart` — Drift tables, schema, generated part.
- `lib/core/database/connection.dart` — opens the on-device database file.
- `lib/core/settings/settings_repository.dart` — school name, ID prefix to strip.
- `lib/features/roster/roster_repository.dart` — classes/students CRUD, archive, lookup by school ID.
- `lib/features/roster/import_service.dart` — CSV roster import + `ImportReport`.
- `lib/features/roster/roster_screens.dart` — class list, student list, add/edit student, CSV import dialog.
- `lib/features/attendance/attendance_repository.dart` — sessions, entries, close/reopen, summaries.
- `lib/features/attendance/marking_screens.dart` — session list/create, roster marking grid/list with search.
- `lib/features/attendance/scan_matching_service.dart` — ID normalization + `ScanOutcome` sealed results.
- `lib/features/attendance/scan_screen.dart` — continuous camera scan UI + manual ID entry.
- `lib/features/reports/export_service.dart` — pure CSV builders + CSV/PDF file export + sharing.
- `lib/features/reports/backup_service.dart` — JSON backup export/restore.
- `lib/features/reports/report_screens.dart` — session register, monthly summary, settings + backup screens.
- `test/` — mirrors the feature folders; `test/fixtures/sample_roster.csv` is the shared import fixture.

---

### Task 1: Scaffold, tooling, and school-ID format check

**Files:**
- Create: Flutter project skeleton via `flutter create --project-name classmark .` (fills `lib/main.dart`, `pubspec.yaml`, `android/`, `test/widget_test.dart`)
- Create: `.gitignore` entries confirmation (Flutter default), `README.md` (run instructions stub)
- Create: `docs/superpowers/plans/2026-12-10-teacher-attendance-id-check.md` (recorded ID-format findings)
- Modify: `pubspec.yaml` (add the Tech Stack dependencies above)

**Interfaces:**
- Produces: a runnable empty app; `main()` runs `ProviderScope(child: ClassMarkApp())` with `ClassMarkApp` defined in `lib/app.dart` showing a placeholder home screen listing "Classes".

- [ ] **Step 1: Verify the toolchain and record the school ID format**

Run: `flutter doctor -v`
Expected: Flutter + Android toolchain show no blocking errors.

Get one real (or test) school ID. Scan its code with any free barcode app (or tap it if it has a chip). Write the observed encoding — e.g. `QR/barcode encodes "2023-0142"`, `NFC-only`, or `printed text only` — into `docs/superpowers/plans/2026-12-10-teacher-attendance-id-check.md`. This decides whether Task 7 uses `mobile_scanner` (default), `nfc_manager` (NFC-only), or adds manual entry as the primary source. Everything else is unaffected.

- [ ] **Step 2: Scaffold and initialize git**

```bash
flutter create --project-name classmark .
git init
git add -A && git commit -m "chore: scaffold flutter app"
```

- [ ] **Step 3: Write the failing smoke test**

Replace `test/widget_test.dart` with a test pumping `ClassMarkApp` and expecting the text `Classes`.

- [ ] **Step 4: Run test to verify it fails**

Run: `flutter test test/widget_test.dart`
Expected: FAIL (placeholder home screen does not show `Classes` yet, or app widget missing)

- [ ] **Step 5: Implement the app shell**

In `lib/main.dart` + `lib/app.dart`: `ClassMarkApp` is a `ConsumerWidget` returning a `MaterialApp` with an `AppBar`-titled home screen showing `Classes`. Add all Tech Stack dependencies to `pubspec.yaml` and run `flutter pub get`.

- [ ] **Step 6: Run tests and analysis**

Run: `flutter test && flutter analyze`
Expected: PASS, no analyzer issues

- [ ] **Step 7: Commit**

```bash
git add -A && git commit -m "feat: app shell with placeholder home"
```

### Task 2: Database schema and domain models

**Files:**
- Create: `lib/core/models/domain.dart`
- Create: `lib/core/database/app_database.dart`, `lib/core/database/connection.dart`
- Test: `test/core/app_database_test.dart`

**Interfaces:**
- Produces in `domain.dart`: enums `AttendanceStatus { present, late, absent, halfDay, leave }`, `AttendanceKind { classDay, activity }`, `MarkMethod { scanId, manual, systemClose }`; classes `SchoolClass(id, name, schoolYear, createdAt)`, `Student(id, classId, fullName, schoolId, photoPath, isActive, createdAt)`, `AttendanceSession(id, classId, kind, title, date, startTimeMinutes, lateAfterMinutes, isClosed, createdAt)`, `AttendanceEntry(id, sessionId, studentId, status, method, markedAt, rawScanValue, note)`, `SessionSummary(totalStudents, present, late, absent, halfDay, leave, unmarked)`, `StudentMonthlySummary(student, sessionsHeld, present, late, absent, halfDay, leave, attendancePercent)`. All `id` fields are `String` (UUID); `date` is a day-only `DateTime`.
- Produces in `app_database.dart`: `AppDatabase` (Drift) with tables `classes`, `students`, `attendance_sessions`, `attendance_entries`, `app_settings` (key/value text pairs) matching the spec data model, enum columns stored as text, `attendance_entries` unique on `(sessionId, studentId)`, `students.schoolId` unique, FK indexes on `students.classId`, `attendance_sessions.classId`, `attendance_entries.sessionId` and `.studentId`.
- Produces in `connection.dart`: `AppDatabase openOnDeviceDatabase()` using `driftDatabase(name: 'classmark')`.

- [ ] **Step 1: Write the failing schema tests**

```dart
test('duplicate schoolId is rejected', () async {
  // insert student with schoolId 'S1', insert another with 'S1'
  // expect throwsA(isA<SqliteException>()) on the second insert
});
test('duplicate entry for same student+session is rejected', () async {
  // insert one entry, insert second with same (sessionId, studentId)
  // expect throwsA(isA<SqliteException>())
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/app_database_test.dart`
Expected: FAIL (tables/`AppDatabase` do not exist yet)

- [ ] **Step 3: Implement `domain.dart`, tables, and connection**

Define the models exactly as in Interfaces. In `app_database.dart` declare the five Drift tables with the unique/index rules above; generate code with `dart run build_runner build`. Constructor for tests uses `NativeDatabase.memory()`.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/core/app_database_test.dart && flutter analyze`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/core test/core pubspec.lock && git commit -m "feat: sqlite schema and domain models"
```

### Task 3: Roster repository (classes and students)

**Files:**
- Create: `lib/features/roster/roster_repository.dart`
- Create: `lib/core/settings/settings_repository.dart`
- Test: `test/features/roster/roster_repository_test.dart`, `test/core/settings_repository_test.dart`

**Interfaces:**
- Consumes: `AppDatabase`, domain models from Task 2.
- Produces `RosterRepository(AppDatabase db)`:
  - `Stream<List<SchoolClass>> watchClasses()`
  - `Future<SchoolClass> createClass({required String name, String? schoolYear})` — trims; empty name throws `ArgumentError`.
  - `Future<void> deleteClass(String classId)` — throws `StateError` if any students or sessions exist for the class.
  - `Stream<List<Student>> watchStudents(String classId, {bool includeArchived = false})` — active only by default, ordered by `fullName`.
  - `Future<Student> addStudent({required String classId, required String fullName, required String schoolId, String? photoPath})` — trims both; empty name/ID throws `ArgumentError`; duplicate `schoolId` throws `DuplicateSchoolIdException(schoolId)`.
  - `Future<void> updateStudent(Student student)` — same validation; changing to an existing `schoolId` throws `DuplicateSchoolIdException`.
  - `Future<void> archiveStudent(String studentId)` — sets `isActive = false`; attendance history is untouched.
  - `Future<Student?> findActiveBySchoolId(String normalizedSchoolId)` — exact match on active students, null when unknown.
- Produces `DuplicateSchoolIdException` (carries `schoolId`) in the same file.
- Produces `SettingsRepository(AppDatabase db)` in `settings_repository.dart` over the `app_settings` key/value table from Task 2:
  - `Future<String> schoolName()` / `Future<void> setSchoolName(String value)` (default `''`)
  - `Future<String> idPrefixToStrip()` / `Future<void> setIdPrefixToStrip(String value)` (default `''`)

- [ ] **Step 1: Write the failing repository tests**

```dart
test('addStudent rejects duplicate schoolId', () async {
  await repo.addStudent(classId: c.id, fullName: 'Ama', schoolId: 'S1');
  expect(
    () => repo.addStudent(classId: c.id, fullName: 'Kofi', schoolId: ' S1 '),
    throwsA(isA<DuplicateSchoolIdException>()),
  );
});
test('findActiveBySchoolId returns null for archived student', () async { /* ... */ });
test('deleteClass refuses a class with students', () async { /* ... */ });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/roster/roster_repository_test.dart`
Expected: FAIL (`RosterRepository` undefined)

- [ ] **Step 3: Implement both repositories**

Drift queries per Interfaces; validation throws exactly the named exceptions. No UI in this task.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/roster test/core/settings_repository_test.dart && flutter analyze`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/features/roster lib/core/settings test && git commit -m "feat: roster and settings repositories"
```

### Task 4: Roster management UI and CSV import

**Files:**
- Create: `lib/features/roster/import_service.dart`, `lib/features/roster/roster_screens.dart`
- Create: `test/fixtures/sample_roster.csv`
- Test: `test/features/roster/import_service_test.dart`, `test/features/roster/roster_screens_test.dart`

**Interfaces:**
- Consumes: `RosterRepository` (Task 3), domain models (Task 2).
- Produces `ImportService(RosterRepository roster)`:
  - `Future<ImportReport> importStudentsCsv({required String classId, required String csvText})`
  - `ImportReport { int imported; int skippedDuplicates; List<ImportRowError> errors; }`, `ImportRowError { int rowNumber; String message; }` (row numbers count the header as row 1).
  - Rules: header (lower-cased, trimmed) must contain `name` and `school_id`, otherwise return a report with one error on row 1 and import nothing. Data rows: trim values; empty name or school ID → row error; duplicate school ID (in file or already in DB) → `skippedDuplicates + 1` and a row error. Valid rows are imported even if other rows fail. Unknown extra columns are ignored.
- Produces screens in `roster_screens.dart`: `ClassesScreen` (list + create-class dialog), `StudentsScreen(classId)` (list with avatar/initials, archive action, add/edit form with name, school ID, optional photo via `image_picker` copied into the app documents `students/` folder, CSV import button using `file_picker` showing an `ImportReport` dialog).
- Produces fixture `test/fixtures/sample_roster.csv` with header `name,school_id` plus 3 valid rows and 1 duplicate row.

- [ ] **Step 1: Write the failing import tests**

```dart
test('imports valid rows and reports duplicates and bad rows', () async {
  final report = await service.importStudentsCsv(classId: c.id, csvText: fixture);
  expect(report.imported, 3);
  expect(report.skippedDuplicates, 1);
  expect(report.errors, isNotEmpty);
});
test('missing school_id header imports nothing', () async { /* csvText without header */ });
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/roster/import_service_test.dart`
Expected: FAIL (`ImportService` undefined)

- [ ] **Step 3: Implement `ImportService`**

Parse with the `csv` package's `CsvToListConverter`; apply the Interfaces rules; insert valid rows via `RosterRepository.addStudent` inside row-level try/catch so one bad row never aborts the file.

- [ ] **Step 4: Run import tests, then implement the screens**

Run: `flutter test test/features/roster/import_service_test.dart`
Expected: PASS

Then build `roster_screens.dart` per Interfaces and wire routes in `lib/app.dart` (`/` → Classes, `/students` with classId argument). Widget test: pump `StudentsScreen` with an in-memory database seeded with the fixture class; expect the 3 imported names after running import in the test harness, or, simpler, seed students directly and expect their names rendered.

- [ ] **Step 5: Run all tests**

Run: `flutter test test/features/roster && flutter analyze`
Expected: PASS

- [ ] **Step 6: Commit**

```bash
git add lib/features/roster lib/app.dart test && git commit -m "feat: roster management and csv import"
```

### Task 5: Attendance session service and statistics

**Files:**
- Create: `lib/features/attendance/attendance_repository.dart`
- Test: `test/features/attendance/attendance_repository_test.dart`

**Interfaces:**
- Consumes: `AppDatabase`, `RosterRepository` semantics (student belongs to session's class), domain models.
- Produces `AttendanceRepository(AppDatabase db)`:
  - `Future<AttendanceSession> getOrCreateClassDay({required String classId, required DateTime date})` — day-normalizes `date`; returns the existing open session for that class/date/kind `classDay` or creates one titled with the formatted date.
  - `Future<AttendanceSession> createSession({required String classId, required AttendanceKind kind, required String title, required DateTime date, int? startTimeMinutes, int? lateAfterMinutes})` — activity title trimmed, empty throws `ArgumentError`.
  - `Future<AttendanceEntry> mark({required String sessionId, required String studentId, required AttendanceStatus status, required MarkMethod method, String? rawScanValue, String? note})` — upserts on `(sessionId, studentId)`; throws `SessionClosedException(sessionId)` when the session is closed; throws `ArgumentError` when the student is not an active member of the session's class.
  - `Future<void> closeSession(String sessionId)` — in one transaction inserts `absent`/`systemClose` entries (markedAt = now) for every active class student without an entry, then sets `isClosed = true`.
  - `Future<void> reopenSession(String sessionId)` — sets `isClosed = false`; existing entries (including system-filled absences) remain editable.
  - `Stream<List<AttendanceEntry>> watchEntries(String sessionId)`
  - `Future<SessionSummary> summary(String sessionId)` — counts per status over entries plus `unmarked = active students in class − entries count`.
  - `Future<List<StudentMonthlySummary>> monthlySummary({required String classId, required int year, required int month})` — one row per student who was active during the month (MVP: all current class students, archived included if they have any entry that month); `attendancePercent` per the Global Constraints formula, 0 when `sessionsHeld` is 0.
- Produces `SessionClosedException` (carries `sessionId`) in the same file.

- [ ] **Step 1: Write the failing service tests**

```dart
test('closeSession fills unmarked students as absent/systemClose', () async {
  // session with 3 students, 1 marked present
  await repo.closeSession(session.id);
  final entries = await repo.watchEntries(session.id).first;
  expect(entries.where((e) => e.status == AttendanceStatus.absent).length, 2);
  expect(entries.every((e) => e.method != MarkMethod.systemClose || e.status == AttendanceStatus.absent), isTrue);
});
test('mark on closed session throws SessionClosedException', () async { /* ... */ });
test('monthly percent = (present+late+0.5*halfDay)/sessionsHeld', () async {
  // 4 sessions: present, late, halfDay, absent -> (1+1+0.5)/4 = 62.5
  expect(summary.attendancePercent, 62.5);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/attendance/attendance_repository_test.dart`
Expected: FAIL (`AttendanceRepository` undefined)

- [ ] **Step 3: Implement `AttendanceRepository`**

Per Interfaces; `closeSession` is a single Drift transaction; `mark` uses insert-or-replace on the unique `(sessionId, studentId)` constraint and re-reads the row to return it.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/attendance && flutter analyze`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/features/attendance/attendance_repository.dart test/features/attendance && git commit -m "feat: attendance sessions, marking rules, statistics"
```

### Task 6: Session list and roster marking UI

**Files:**
- Create: `lib/features/attendance/marking_screens.dart`
- Modify: `lib/app.dart` (routes)
- Test: `test/features/attendance/marking_screens_test.dart`

**Interfaces:**
- Consumes: `AttendanceRepository` (Task 5), `RosterRepository` (Task 3).
- Produces `SessionsScreen` (pick class → "Today's class register" button calling `getOrCreateClassDay`, plus "New activity" dialog collecting title, optional start time and late-after-minutes) and `MarkingScreen(sessionId)`:
  - Header streams `SessionSummary`: `Present P · Late L · Absent A · Unmarked U` plus total active students; a Close/Reopen button calling `closeSession`/`reopenSession` with a confirmation dialog for Close.
  - Body: search field filtering by name or school ID; list/grid of active students with avatar (photo or initials), name, school ID, current status chip (or "Not marked").
  - Tap target on each card: a "Present" quick button (min 48dp) calling `mark(..., present, manual)`; tapping the card opens a bottom sheet with all five status buttons calling `mark` with `manual`. All controls disabled with a locked banner when `isClosed`.

- [ ] **Step 1: Write the failing widget test**

```dart
testWidgets('tapping Present quick button marks student manually', (tester) async {
  // seed in-memory DB: 1 class, 2 students, 1 open session; pump MarkingScreen
  await tester.tap(find.text('Present').first);
  await tester.pumpAndSettle();
  final entries = await repo.watchEntries(session.id).first;
  expect(entries.single.status, AttendanceStatus.present);
  expect(entries.single.method, MarkMethod.manual);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/attendance/marking_screens_test.dart`
Expected: FAIL (`MarkingScreen` undefined)

- [ ] **Step 3: Implement `SessionsScreen` and `MarkingScreen`**

Per Interfaces; watch repository streams with Riverpod `StreamProvider`s keyed by session/class id; optimistic-free (state changes only from stream emissions).

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/attendance/marking_screens_test.dart && flutter analyze`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add lib/features/attendance/marking_screens.dart lib/app.dart test/features/attendance && git commit -m "feat: session list and roster marking screens"
```

### Task 7: School-ID scan matching service and scan screen

**Files:**
- Create: `lib/features/attendance/scan_matching_service.dart`, `lib/features/attendance/scan_screen.dart`
- Modify: `lib/app.dart` (route), `android/app/src/main/AndroidManifest.xml` (camera permission + `mobile_scanner` activity config if the plugin requires it)
- Test: `test/features/attendance/scan_matching_service_test.dart`

**Interfaces:**
- Consumes: `RosterRepository.findActiveBySchoolId`, `AttendanceRepository.mark/summary` (Tasks 3, 5), `SettingsRepository.idPrefixToStrip` (Task 3).
- Produces `ScanMatchingService({required RosterRepository roster, required AttendanceRepository attendance, required SettingsRepository settings, DateTime Function()? now})`:
  - `String normalizeId(String raw)` — trim, uppercase, then remove the configured settings prefix once if the value starts with it; exported for tests.
  - `Future<ScanOutcome> handleScan({required String sessionId, required String rawValue})` — normalizes, looks up the student, and returns exactly one of:
    - `MarkedOutcome(Student student, AttendanceEntry entry)` — new entry written with method `scanId`, `rawScanValue` = original raw string; status `late` when the session has `startTimeMinutes` + `lateAfterMinutes` and the injected clock is past that threshold, else `present`.
    - `AlreadyMarkedOutcome(Student student, AttendanceEntry entry)` — an entry already exists for this session; writes nothing.
    - `UnknownOutcome(String rawValue)` — no active student matches; writes nothing.
  - Closed-session scans return `AlreadyMarkedOutcome` only when an entry exists, otherwise throw `SessionClosedException` (the screen shows "session closed — reopen to mark").
- Produces `ScanScreen(sessionId)`: continuous `mobile_scanner` preview (or `nfc_manager` reader per Task 1 findings) with a `_handling` flag and 2-second same-value suppression; result banner states (green Marked with student photo/name + time, amber Already marked at HH:mm, red Unknown raw value with a "Find manually" button navigating to `MarkingScreen` with the search field pre-filled); a manual ID text field feeding the same `handleScan`; a session counter ("Present 18/30") from `SessionSummary`; pause/resume scan button.

- [ ] **Step 1: Write the failing service tests**

```dart
test('handleScan marks present and strips configured prefix', () async {
  // settings prefix 'ID-'; scan ' id-s1 ' -> MarkedOutcome, entry.rawScanValue == ' id-s1 '
});
test('second scan of same ID returns AlreadyMarkedOutcome, one entry total', () async { /* ... */ });
test('unknown ID writes nothing', () async { /* expect UnknownOutcome and 0 entries */ });
test('scan after late threshold records late', () async {
  // session start 480 (08:00), lateAfter 15; injected now 08:20 -> status late
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/attendance/scan_matching_service_test.dart`
Expected: FAIL (`ScanMatchingService` undefined)

- [ ] **Step 3: Implement `ScanMatchingService`**

Per Interfaces; determine "already marked" by checking for an existing entry via the attendance repository before calling `mark`; late decision uses only the session fields and injected clock — no other inputs.

- [ ] **Step 4: Run service tests, then implement `ScanScreen`**

Run: `flutter test test/features/attendance/scan_matching_service_test.dart`
Expected: PASS

Then build `ScanScreen` per Interfaces. Manual verification on a real Android device with three printed test codes (valid ID, prefix-encoded ID if applicable, unknown ID): scan each twice and confirm Marked → Already marked, Unknown state, and counter increments. Record results in `docs/superpowers/plans/2026-12-10-teacher-attendance-id-check.md`.

- [ ] **Step 5: Run all tests**

Run: `flutter test test/features/attendance && flutter analyze`
Expected: PASS

- [ ] **Step 6: Commit**

```bash
git add lib/features/attendance android test && git commit -m "feat: school id scan matching and scan screen"
```

### Task 8: Reports, export, backup/restore, and settings screens

**Files:**
- Create: `lib/features/reports/export_service.dart`, `lib/features/reports/backup_service.dart`, `lib/features/reports/report_screens.dart`
- Modify: `lib/app.dart` (routes), `lib/features/attendance/marking_screens.dart` (Export button on the marking screen)
- Test: `test/features/reports/export_service_test.dart`, `test/features/reports/backup_service_test.dart`

**Interfaces:**
- Consumes: `AttendanceRepository.summary/monthlySummary` (Task 5), all repositories for backup content.
- Produces `ExportService` with pure builders and file methods:
  - `String buildSessionCsv({required AttendanceSession session, required List<Student> students, required List<AttendanceEntry> entries})` — header exactly `date,session_title,student_name,school_id,status,method,marked_at,note`; one row per entry ordered by student name; `marked_at` ISO-8601; built with `ListToCsvConverter`.
  - `String buildMonthlyCsv(List<StudentMonthlySummary> rows)` — header exactly `school_id,student_name,sessions_held,present,late,half_day,leave,absent,attendance_percent`.
  - `Future<File> exportSessionPdf({required AttendanceSession session, required List<Student> students, required List<AttendanceEntry> entries})` — A4 table (Name, ID, Status, Time) via the `pdf` package, written under `path_provider` temporary `exports/` dir.
  - `Future<void> shareFile(File file, {String? text})` — `share_plus` `Share.shareXFiles`.
- Produces `BackupService(AppDatabase db)`:
  - `Future<String> exportBackupJson()` — JSON object `{ "version": 1, "classes": [...], "students": [...], "sessions": [...], "entries": [...], "settings": {...} }` with plain maps of every column.
  - `Future<void> restoreBackupJson(String jsonText, {required bool confirmedOverwrite})` — `confirmedOverwrite == false` throws `ArgumentError`; unparsable text, wrong `version`, or missing collections throw `BackupFormatException` **before any write**; valid files replace all five collections in one transaction.
- Produces screens: `ReportsScreen` (class + month picker → monthly rows with %; session picker → register rows; CSV/PDF export+share buttons per view) and `SettingsScreen` (school name field, ID-prefix field → `SettingsRepository`; Backup export button; Restore button using `file_picker`, confirmation dialog, then `restoreBackupJson(confirmedOverwrite: true)`; errors shown as a dialog with the exception message).

- [ ] **Step 1: Write the failing export and backup tests**

```dart
test('session csv header and row shape are stable', () async {
  final csv = service.buildSessionCsv(/* 1 present entry */);
  expect(csv.split('\n').first, 'date,session_title,student_name,school_id,status,method,marked_at,note');
  expect(csv, contains('Ama Serwaa'));
});
test('backup round-trip restores into an empty database', () async {
  final json = await backupA.exportBackupJson();
  await backupB.restoreBackupJson(json, confirmedOverwrite: true);
  // counts of classes/students/sessions/entries in B equal A
});
test('corrupt backup throws and leaves database unchanged', () async {
  expect(() => backupB.restoreBackupJson('{bad json', confirmedOverwrite: true),
      throwsA(isA<BackupFormatException>()));
  expect(await countStudents(dbB), 1); // pre-seeded row intact
});
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/features/reports`
Expected: FAIL (`ExportService`/`BackupService` undefined)

- [ ] **Step 3: Implement the pure builders and backup format**

CSV builders and JSON export/restore per Interfaces. Restore = fully parse and validate into row objects first, then one transaction clearing and reinserting all collections.

- [ ] **Step 4: Run tests, then implement file export/PDF and screens**

Run: `flutter test test/features/reports`
Expected: PASS

Then add `exportSessionPdf`/`shareFile`, `ReportsScreen`, `SettingsScreen`, routes, and an Export button on `MarkingScreen` that shares the session CSV.

- [ ] **Step 5: Run all tests**

Run: `flutter test && flutter analyze`
Expected: PASS

- [ ] **Step 6: Commit**

```bash
git add lib/features/reports lib/app.dart lib/features/attendance/marking_screens.dart test/features/reports && git commit -m "feat: reports, csv/pdf export, backup and restore"
```

### Task 9: Airplane-mode verification, release build, and README

**Files:**
- Create: `docs/verification/mvp-checklist.md`, `README.md` (final)
- Test: none new — full suite + device checklist

**Interfaces:**
- Consumes: everything. Produces: a release APK and a signed-off checklist against the spec success criteria.

- [ ] **Step 1: Full automated verification**

Run: `flutter test && flutter analyze`
Expected: all tests PASS, zero analyzer issues

- [ ] **Step 2: Airplane-mode device checklist**

On a real Android device with airplane mode ON, complete `docs/verification/mvp-checklist.md`: create class → import `test/fixtures/sample_roster.csv` → add one student manually with photo → run class-day session → scan 3 printed ID codes (valid, duplicate, unknown) → mark one student manually (forgotten-card path) → close session → verify unmarked became Absent → export CSV and PDF and share → create backup → wipe/reinstall or second device → restore backup → verify counts match. Record per-step pass/fail and elapsed time; time the 3-scan sequence and extrapolate the 30-student check (< 60 s target from the spec).

- [ ] **Step 3: Build the release APK**

Run: `flutter build apk --release`
Expected: `build/app/outputs/flutter-apk/app-release.apk` exists; install it on the test device and repeat the checklist's scan step from the release build.

- [ ] **Step 4: Finalize README**

`README.md`: what the app is (link the spec), prerequisites, `flutter pub get`, codegen (`dart run build_runner build`), run/test/build commands, backup/restore instructions, and the known MVP limits (single device, unique school IDs, Android-first).

- [ ] **Step 5: Commit**

```bash
git add README.md docs/verification && git commit -m "docs: verification checklist and readme"
```
