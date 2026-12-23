# Select Field Redesign (Option A) — Short Design

## Intent

The app's three dropdowns still look stock and inconsistent with the
redesigned app: Attendance class picker (`marking_screens.dart:159`),
Reports class picker (`report_screens.dart:192`), and Reports session
picker (`report_screens.dart:322`) use the default underline style,
small tap targets, and plain menus, while every text field is filled
with rounded corners. This change restyles the selects (Approach A:
restyled dropdown) without changing their behaviour: same values, same
`onChanged` handlers, same stream caching.

## Defaults (chosen by the builder)

- **Shared widget** `AppSelectField<T>` in `lib/core/widgets.dart`:
  - `DropdownButtonFormField` with `InputDecoration` filled from the
    theme (12dp radius — already inherited), `prefixIcon` per call site
    (class: `Icons.school_outlined`; session: `Icons.event_outlined`),
    label text unchanged ("Class" / "Session").
  - Menu: rounded (12dp, matches cards), `menuMaxHeight` 320,
    items as 48dp `DropdownMenuItem`s with a check icon on the selected
    row and the item label ellipsised.
  - `isExpanded: true` so long session titles truncate instead of
    overflowing; `icon: Icons.expand_more`.
  - API: `value`, `items` (list of `(value, label)` records or a small
    `SelectOption<T>` class), `onChanged`, `label`, `prefixIcon`.
    Implementer picks the record form (shortest): 
    `List<({T value, String label})>`.
- **Theme token:** add `dropdownMenuTheme` to `lib/core/theme.dart`
  (menu color `surfaceContainerLow`, 12dp rounded shape, text style
  bodyMedium) so any future dropdown inherits it; the widget's explicit
  decoration wins locally.
- **Call sites:** all three pickers switch to `AppSelectField<String>`
  with identical labels and handlers; session labels keep
  `'$title — $date'` formatting.

## Goals / non-goals

Goals: one consistent select look; ≥48dp targets; readable menus in
light/dark; no behaviour change. Non-goals: no bottom-sheet picker, no
searchable combobox, no new dependencies, no handler/stream changes.

## Approaches considered

1. **Restyled dropdown (chosen by user).** Same interaction, filled
   field + rounded menu + icons. Lowest risk.
2. Bottom-sheet picker — nicer on phones, more code, changes interaction.
3. Segmented/chip selector — only suits ≤4–5 options; classes/sessions
   can exceed that. Rejected.

## Constraints

- Existing tests are the contract: Reports test taps the "Register" tab
  (not the dropdown), shell test taps destinations by label — neither
  pins dropdown internals, so all 51 tests must still pass.
- Keep the initState-cached-stream pattern; pickers keep their current
  `initialValue`/`selectedId` derivation logic.
- Branch `feature/select-redesign` off `main`.

## What's left to the builder

Menu item padding, check-icon size, and whether the theme token or the
widget carries the radius — as long as the look and 48dp target hold.
