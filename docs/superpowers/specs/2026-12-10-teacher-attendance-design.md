# Teacher Attendance (Offline) — Design

## Intent

A teacher taking attendance for a class or a school activity currently loses
minutes to paper roll call, loses the record, or needs internet that the
school may not have. This app lets one teacher mark a whole class present in
under a minute, fully offline, by scanning the school ID students already
carry, and produces a trustworthy register they can export later.

Working name: **ClassMark**. This is Idea #1 from the brainstorming session,
refined by the follow-up discussion: quick check-in for a school activity,
based on the student's existing school ID.

## Goals

- Import a class roster once (manual entry + CSV) with student name,
  school ID number, and optional photo.
- Run an attendance session for a class day or a named school activity.
- Mark students present primarily by scanning/tapping the school ID
  (~1 second per student); fall back to tapping a photo/initials grid or
  searching by name/ID for a forgotten card.
- Record Present / Late / Absent / Half-day / Leave per student per session,
  with late classification from a per-session late threshold.
- Show live session counts (e.g. Present 24/30) and a monthly per-student
  summary with attendance %.
- Export the session register and monthly summary as CSV and PDF, and back
  up / restore the whole database as one JSON file. Sharing happens through
  the OS share sheet when connectivity returns.
- Everything works in airplane mode. No account, no server, no network calls
  in the MVP.

## Non-goals and anti-goals

- No cloud sync, accounts, or multi-device merge (possible V2).
- No face recognition; photos are display aids and optional scan proof only.
- No NFC reader hardware in the MVP (see Assumption below).
- No payroll/hours calculation — that was Idea #2, a separate app.
- Anti-goal: an attendance record that can be silently altered after the
  session is closed. Closing a session locks it; reopening is explicit.
- Anti-goal: a forgotten/lost ID being a dead end. Manual fallback is a
  first-class path, not an error state.

## Constraints and assumptions (builder defaults, chosen on opt-out)

- **Platform:** Android-first Flutter app. iOS build is not a release gate
  for the MVP.
- **Storage:** Local SQLite only (Drift). One device is the source of truth.
- **Assumption to verify in Task 1:** the school ID carries a scannable
  QR/barcode encoding the student ID number. The scan service accepts a raw
  string, trims/uppercases it, and optionally strips one configured prefix,
  so a prefix-encoded ID still matches. If a sample ID turns out to be
  NFC-only, Task 7 swaps the camera source for `nfc_manager` behind the same
  `handleScan` interface; nothing else in the plan changes. If the ID has
  neither, manual ID-number entry (same matching service) is the fallback.
- **Student ID uniqueness:** `schoolId` is unique across the whole app in
  the MVP (one class list per student). Multi-year re-enrolment is V2.
- **One entry per student per session**, enforced by a database unique
  constraint on `(sessionId, studentId)`.
- **Monthly % rule:** denominator = sessions held for the class in that
  month; numerator = Present + Late + 0.5 × Half-day. Leave and Absent
  count 0. Unmarked students in a closed session become Absent.
- **Success looks like:** 30 students checked in by ID scan in under
  60 seconds on a mid-range Android phone; all core flows pass with airplane
  mode on; exported CSV opens cleanly in Excel/Sheets.

## Approaches considered

1. **Flutter + Drift/SQLite (chosen).** One codebase, strong offline story,
   mature camera-scan and PDF/export packages, unit-testable repositories
   against an in-memory database. Android-first now, iOS later at low cost.
2. **Native Android (Kotlin + Room).** Best NFC/camera control, but a second
   codebase if iOS is ever wanted, and slower to build against the unknown
   ID format. Rejected for the MVP.
3. **Offline PWA (web app).** No install, but browser storage limits,
   unreliable camera scanning, and no NFC access make it fragile for a
   gate-side check-in tool. Rejected.

## Core flows

- **Setup:** create class → add students manually or import CSV
  (`name,school_id` required headers) → up to one row-level error list.
- **Class day:** "Today" for a class get-or-creates today's session →
  scan IDs / tap roster → close session (unmarked → Absent) → reopen if
  needed → export.
- **Activity:** create a named session for a class → same marking paths →
  close → export. A student arriving straight to the activity is marked
  present in that session, independent of the class-day session.
- **Scan:** raw value → normalize → look up student by school ID →
  Marked (Present, or Late if past threshold) / Already marked (show time,
  change nothing) / Unknown (show raw value, offer manual search).
- **Reports/backup:** monthly summary per student; CSV/PDF export of a
  session or month; full JSON backup export; restore validates the whole
  file before touching existing data.

## Data model

- `classes`: id, name, schoolYear?, createdAt
- `students`: id, classId (FK), fullName, schoolId (unique), photoPath?,
  isActive (archive instead of delete), createdAt
- `attendance_sessions`: id, classId (FK), kind (classDay | activity),
  title, date (day only), startTimeMinutes?, lateAfterMinutes?, isClosed,
  createdAt
- `attendance_entries`: id, sessionId (FK), studentId (FK), status
  (present | late | absent | halfDay | leave), method
  (scanId | manual | systemClose), markedAt, rawScanValue?, note? —
  unique `(sessionId, studentId)`
- `app_settings`: key/value for school name and ID prefix to strip

## What's left to the builder

Exact widget layout, copy wording, colour/spacing, and package versions
(recorded in `pubspec.lock` at scaffold time) — anything that does not
change the interfaces or rules above.
