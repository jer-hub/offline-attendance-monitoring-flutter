# ClassMark — Offline Teacher Attendance

An Android-first Flutter app for taking class or school-activity attendance
**fully offline**. The teacher imports a class roster once (manually or by
CSV), then marks students present in seconds by scanning the school ID they
already carry (QR/barcode), with a photo-grid tap or search fallback when a
card is forgotten. Records, reports, exports, and backups all stay on the
device until the teacher chooses to share a file.

Design spec: [`docs/superpowers/specs/2026-12-10-teacher-attendance-design.md`](docs/superpowers/specs/2026-12-10-teacher-attendance-design.md) ·
Implementation plan: [`docs/superpowers/plans/2026-12-10-teacher-attendance.md`](docs/superpowers/plans/2026-12-10-teacher-attendance.md) ·
Device checklist: [`docs/verification/mvp-checklist.md`](docs/verification/mvp-checklist.md)

## Features (MVP)

- Classes and student rosters (manual entry with optional photo, or CSV
  import with `name,school_id` columns), students archived, not deleted.
- Attendance sessions: a class-day register per class per day, plus named
  activity sessions (e.g. Sports Day) with optional start time / late
  threshold.
- Quick marking: scan/tap school ID continuously (duplicate scans are
  recognised, unknown IDs prompt a manual search), or tap **Present** on a
  student's card, or open the status sheet for Late / Absent / Half-day /
  Leave. Manual marks are recorded as such.
- Closing a session locks it and records everyone unmarked as Absent;
  reopening is explicit.
- Reports: live session counts and a monthly per-student summary with
  attendance % (Present + Late + ½·Half-day, over sessions held).
- Export: session register and monthly summary as CSV, register as PDF,
  shared through the Android share sheet.
- Backup: the whole database (classes, students, sessions, entries,
  settings) as one JSON file; restore validates the file completely before
  replacing anything, and always asks for confirmation.
- Settings: school name and optional school-ID prefix to strip when
  matching scans (e.g. codes encoded as `ID-0042`).

## Prerequisites

- Flutter (stable; developed against 3.47.x / Dart 3.13). Run
  `flutter doctor` and fix any flagged items.
- For Android builds: the Android SDK (install via Android Studio, which
  also provides a JDK — point `JAVA_HOME` at Android Studio's bundled JBR
  if `java` is not on your PATH), and the SDK packages for the target
  platform (the template uses compileSdk 36):
  `sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"`

## Develop

```bash
flutter pub get
dart run build_runner build   # regenerate Drift database code after schema edits
flutter run                   # run on a connected device/emulator
flutter test                  # full test suite
flutter analyze
flutter build apk --release   # release APK: build/app/outputs/flutter-apk/app-release.apk
```

## Using the app

1. **Classes** → **+** to create a class. Open it to add students one by one
   or use the import button (CSV with header `name,school_id`; a sample is
   in `test/fixtures/sample_roster.csv`).
2. On the students screen, tap the calendar icon for **Attendance sessions**:
   open **Today's class register**, or create a named **activity** session.
3. Mark students by scanning their school ID (camera icon on the marking
   screen), tapping **Present**, or tapping a card to pick another status.
   Use the search box for forgotten cards.
4. **Export** (share icon) sends the register CSV. In **Reports** (from the
   sessions screen) you get the monthly summary and CSV/PDF exports.
5. **Settings** (gear icon on the Classes screen) holds the school name, the
   ID-prefix option, and backup export/restore.

### Backup & restore

- Export creates `classmark-backup.json` via the share sheet — send it to
  yourself (email/cloud/USB) as the off-device copy.
- Restore checks the file's version and every row before writing, then
  replaces **all** data on the device in one transaction after you confirm.
- Student photos are referenced by on-device file paths. On a different
  device the paths usually won't exist and the app falls back to initials;
  re-attach photos there if needed.

## Good to know before first real use

- Confirm what your school ID encodes (see
  `docs/superpowers/plans/2026-12-10-teacher-attendance-id-check.md`). The
  app expects a QR/barcode carrying the student ID number, with an optional
  settings prefix stripped. NFC-only IDs would need the capture source
  swapped (the matching service is source-agnostic) — see the spec.
- Run through `docs/verification/mvp-checklist.md` on a real Android phone
  in airplane mode, including the printed-test-code scan check and the
  30-students-in-under-60-seconds timing target.

## Known MVP limits

- Single device is the source of truth: no accounts, cloud sync, or
  multi-device merge (planned as a later version).
- One class list per student and school IDs unique app-wide; multi-year
  enrolment is not modelled yet.
- Android-first: iOS builds are not a release gate for the MVP.
- No face recognition; the optional scan-time photo is a display/proof aid
  attached to roster entries, not biometric identification.
