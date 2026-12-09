# School ID format check (Task 1)

Status: **no sample school ID available in this execution session.**

Decision (ledger ruling, pre-flight): assume the school ID carries a
QR/barcode encoding the student ID number. Task 7 therefore builds:

- camera scan via `mobile_scanner` as the primary source,
- manual ID-number entry feeding the same `handleScan` service,
- normalization (trim + uppercase + optional configured prefix strip) so a
  prefix-encoded ID still matches.

To confirm before real classroom use: scan one real ID with any barcode
app and note the raw value. If it is NFC-only, swap the capture source to
`nfc_manager` behind `handleScan` (service and tests unchanged). If it is
printed text only, manual entry becomes the primary source.

## Device verification (Task 7) — pending

The scan-matching logic (marked / already-marked / unknown / late /
closed-session) is covered by `test/features/attendance/scan_matching_service_test.dart`.
The live camera path still needs one real-device pass: build the APK
(Android SDK not installed in the execution environment), print three
test codes (valid ID, `ID-`-prefixed ID, unknown ID), scan each twice,
and confirm Marked → Already marked, the Unknown banner, manual entry,
and the Present counter. Do this before classroom use.
