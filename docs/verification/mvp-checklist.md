# ClassMark MVP Verification Checklist

## Automated verification (run 2026-12-10, development machine)

- [x] `flutter test` — all 35 tests pass (database constraints, roster and
      settings repositories, CSV import, session service/statistics,
      marking widget, scan matching incl. duplicate/unknown/late/closed,
      CSV builders, backup round-trip and corrupt-file rejection, smoke).
- [x] `flutter analyze` — no issues.
- [x] Spec success criterion "every core flow works without network in the
      app logic": the app makes no network calls (local Drift/SQLite only);
      proven at the service layer by the tests above, still to be confirmed
      end-to-end on a device in airplane mode (section below).

## Release build

- [x] `flutter build apk --release` produces
      `build/app/outputs/flutter-apk/app-release.apk`.
      Built 2026-12-10 (75 MB, exit 0) after installing the Android SDK
      (platform-tools, platforms;android-36, build-tools;36.0.0) into the
      standard location `%LOCALAPPDATA%\Android\Sdk` with Android Studio's
      bundled JDK. Installing it on a phone and repeating the scan steps
      below from the release build is still pending (no device in the
      build environment).

## Airplane-mode device checklist (needs a real Android phone)

Do every step with airplane mode **ON** (Wi-Fi off). Record pass/fail and
elapsed time per step.

- [ ] Install the release APK; app opens to Classes with no network.
- [ ] Create class `6B`; import `test/fixtures/sample_roster.csv` →
      3 students imported, 1 duplicate reported.
- [ ] Add one student manually with a photo; photo shows in the list.
- [ ] Open Today's class register; scan a printed valid ID code →
      student marked Present, counter increments.
- [ ] Scan the same code again → "Already marked", still one entry.
- [ ] Scan an unknown code → red Unknown banner; **Find manually** opens
      the marking screen with the search pre-filled.
- [ ] Type a school ID in the manual-entry field on the scan screen →
      same result as scanning.
- [ ] Mark one card-less student manually via search + **Present**.
- [ ] Close the session → unmarked students become Absent; controls lock;
      reopening unlocks them.
- [ ] Export the register CSV and PDF and share each once (share sheet
      works offline; delivery can wait for connectivity).
- [ ] Create a backup (Settings → Export backup) and keep the file.
- [ ] Clear app data (or use a second device): restore the backup →
      class/student/session/entry counts match the originals.
- [ ] Timing: check in a full class of 30 students by scanning IDs.
      Target from the spec: **under 60 seconds**. Record the actual time: ___

## Pre-classroom confirmations (from the ID-format check)

- [ ] Scan one real school ID with a barcode app and confirm what it
      encodes (expected: the student ID number, optionally with a prefix
      to enter in Settings → "School ID prefix to strip").
- [ ] If the real ID is NFC-only or printed-text-only, revisit the capture
      source decision in
      `docs/superpowers/plans/2026-12-10-teacher-attendance-id-check.md`
      before relying on scanning.
