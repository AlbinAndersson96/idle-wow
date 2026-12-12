# Rallying Cry: Implementation Plan

> Executed natively, TDD. Spec: `docs/superpowers/specs/2026-12-12-rallying-cry-design.md`

## Task 1: rules (pure Lua)

**Config:**
- `rallyMinInterval = 30`, `rallyMaxInterval = 90`
- `rallyIconSeconds = 5`, `rallyDuration = 10`
- `rallyGoldMultiplier = 2`, `rallyIcon = 134153`

**`Game.lua`:**
- `Game.GoldMultiplier(state) -> number`: 2 while `state.rally > 0`, otherwise 1.
- `Game.ActivateRally(state)`: sets `state.rally = Config.rallyDuration`.
- `Game.TickRally(state, dt)`: counts down and sets the field to nil at 0.
- `earn` multiplies by `GoldMultiplier`.

**`Save.Load`:** clears `rally`.

**Tests:**
- `rally_doubles_click_gold_and_xp_not_damage`
- `rally_doubles_kill_bonus`
- `rally_doubles_raider_gold`
- `rally_expires`
- `rally_refresh_does_not_stack`
- `load_clears_rally`
- `config_rally_values`

## Task 2: window and Core

**UI:**
- A rally icon Button (`isRallyIcon`) on the stage overlay.
- Spawn countdown in `UI.Update`, random within the min and max interval.
- Random position, lifetime, fade and glow pulse.
- Click calls `handlers.onRallyClick` and hides the icon.
- A `rallyText` line, and the rate text includes the multiplier.

**Core:**
- `onRallyClick` calls `Game.ActivateRally`, then `UI.Refresh`.
- `OnUpdate` calls `Game.TickRally`.

**Smoke tests:**
- `rally_icon_appears_with_right_texture`
- `rally_icon_click_activates_without_hitting_boss`
- `rally_icon_vanishes_after_lifetime`
- `rally_text_shown_while_active`
