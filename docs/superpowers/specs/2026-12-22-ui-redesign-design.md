# ClassMark UI/UX Redesign — Short Design

## Intent

The MVP works but reads like a stock template: stock indigo Material 3,
Classes as the only home, Reports/Settings buried behind icons, heavy
marking cards, plain-text counts. This redesign makes the four daily jobs
— classes, attendance, reports, settings/backup — reachable in one tap,
makes marking scannable at a glance, and gives the app a coherent
light/dark identity. No data, schema, or service changes: repositories,
scan matching, export, and backup logic are untouched; this is widgets
and routes only.

## Defaults (chosen by the builder on "dive in with sensible defaults")

- **Navigation:** `MainShell` with a Material 3 `NavigationBar`
  (Classes, Attendance, Reports, Settings), `IndexedStack` so each tab
  keeps its scroll/state. Pushed detail screens (Students, Marking, Scan,
  Student form) keep their own `Scaffold`+`AppBar` with back buttons.
  Existing named routes `/students`, `/sessions`, `/reports`, `/settings`
  keep working (deep-link compatibility); the shell reuses the same
  screen widgets, so Tests' pumped widgets still resolve.
- **Theme:** one `lib/core/theme.dart` — Material 3 light + dark
  (`themeMode: ThemeMode.system`), indigo seed retained, `CardTheme`
  (12dp radius, subtle outline), filled `TextField`s (surface-container
  fill), compact `Chip`/`ListTile`, rounded dialogs/sheets. Status colour
  helper `statusColor(context, status)`: present=green, late=amber,
  absent=red, halfDay=blue-grey, leave=purple; unmarked=neutral outline.
- **Shared widgets** (`lib/core/widgets.dart`): `StatusChip` (label +
  colour from a status or null→"Not marked"), `EmptyState` (icon, title,
  optional action), `SectionCard` (titled card section), `countText`
  helper kept in marking screen. `StudentAvatar` moves here from roster
  screens (re-exported so existing imports keep working).
- **Classes:** greeting-style header ("Your classes" + count), class rows
  as cards with a students-count subtitle streamed per class, delete in a
  trailing overflow menu, empty state with a "Create class" button.
  FAB kept (`Icons.add`).
- **Students:** search field filters by name/school ID; rows show
  `StatusChip`-style archived tag when in archived view; CSV import stays
  behind the existing `Icons.upload_file` button (test-pinned); sessions
  action kept.
- **Attendance (SessionsScreen):** promoted "Today's register" hero card
  (filled button + date), "New activity" outlined button, session rows
  with leading icon tile + `Closed`/`Open` chip. Reports icon button in
  the app bar removed (now a tab) — no test pins it.
- **Marking:** sticky progress header — `LinearProgressIndicator` +
  counts text ("23 of 30 marked · 20 Present · 2 Late · 1 Absent") —
  replacing the plain counts line; compact `ListTile` rows (avatar, name,
  ID, status chip, trailing Present `FilledButton.tonal` ≥48dp keeping
  the exact label `Present`); filled search field; closed banner kept.
  Status sheet restyled with coloured status buttons.
- **Scan:** banner becomes a rounded card stack over the flow: success
  green check + avatar/name/time, already-marked amber, unknown red with
  "Find manually" (pre-fill now uses the normalized ID when available),
  plus pause/resume and manual-entry row restyled as filled field.
- **Reports:** `TabBar` with "Monthly" and "Register" tabs sharing the
  class picker; monthly rows show a % badge chip; register rows use
  `StatusChip`. All existing labels/buttons kept.
- **Settings:** sectioned cards — "School" (name, ID prefix, save),
  "Backup & restore" (export/restore with the existing copy), kept
  behaviour identical.

## Goals / non-goals

Goals: one-tap access to the four jobs; marking readable in a glance;
consistent light/dark theme; empty/loading/error states everywhere;
existing widget tests still pass unchanged (labels they pin are kept).
Non-goals: no new features, animations beyond M3 defaults, custom fonts,
or dependency changes; no schema/service edits; no deferred-minor fixes
from the final review (those stay deferred).

## Approaches considered

1. **Shell + theme + widget polish (chosen).** Reuses every screen widget
   and stream; lowest risk, test-compatible, biggest perceived jump.
2. **Full navigation rewrite (GoRouter etc.).** Cleaner routing but a new
   dependency and route-test churn for no user-visible gain. Rejected.
3. **Cosmetic-only theme pass.** Cheaper, but leaves buried navigation and
   heavy marking cards — the actual complaints. Rejected.

## Constraints

- Existing tests are the contract: labels `Present`, `Classes`, student
  names/class name, `Icons.upload_file`, and the `Import failed` text
  must survive; all 44 tests pass unmodified except where a test itself
  pumps the old home (smoke test updated to pump the shell).
- Keep the initState-cached-stream pattern (Task 4 ruling) in every
  rebuilt screen.
- Branch `feature/ui-redesign` off `main`; merge back after green tests.

## What's left to the builder

Exact paddings/radii within the tokens above, icon choices within the
noted sets, and copy micro-edits that don't remove pinned labels.
