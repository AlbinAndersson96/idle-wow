# Hidden upgrades and "New!": Implementation Plan

> Executed natively (superpowers:executing-plans), TDD. Spec: `docs/superpowers/specs/2026-12-12-upgrade-unlocks-design.md`

## Task 1: rules, data, save (pure Lua)

**Data (`Upgrades.lua`):**
- `raider.unlock = { id = "gear", count = 10 }`
- `buff.unlock = { id = "raider", count = 10 }`

**`Game.lua`:**
- `Game.IsUpgradeVisible(state, id) -> bool`
- `Game.IsUpgradeNew(state, id) -> bool`: visible and `not state.seen[id]`
- `Game.MarkSeen(state, id)`
- `Game.CanAfford` and `Game.Buy` return false for hidden upgrades.

**`Save.lua`:**
- If `seen` is missing or not a table, rebuild it from the currently visible upgrades.
- Drop any value that isn't `true`.

**Tests:**
- `test_data`: `upgrade_unlock_rules`
- `test_game`:
  - `upgrade_visibility_threshold` (9 → hidden, 10 → visible)
  - `owned_upgrade_always_visible`
  - `buy_hidden_upgrade_refused`
  - `upgrade_new_until_seen`
- `test_save`:
  - `load_fresh_marks_gear_seen`
  - `load_migrates_seen_from_visible`
  - `load_repairs_seen`

## Task 2: window and Core

**UI:**
- `layoutList` hides rows for hidden upgrades and leaves no gap for them.
- `Refresh` writes the name as `|cff33ff33New!|r ` followed by the usual name text while
  `IsUpgradeNew` is true.
- The row's `OnEnter` and a successful buy call `handlers.onSeen(id)`.

**Core:**
- `onSeen(id)` calls `Game.MarkSeen`, then `UI.Refresh`.
- `onBuy` also marks the upgrade seen.

**Smoke tests:**
- `hidden_upgrade_row_not_shown`
- `new_marker_until_hovered`
- `hidden_rows_take_no_space`
