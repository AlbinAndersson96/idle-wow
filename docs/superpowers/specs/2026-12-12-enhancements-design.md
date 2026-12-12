# Enhancements: design

**Date:** 2026-12-12
**Status:** approved 2026-12-12
**Builds on:** `docs/superpowers/specs/2026-12-11-idlewow-design.md` (the IdleWoW game, as shipped on `master`)

## Intent

**Enhancements** are upgrades for the upgrades. Each one is a **one-time, very impactful,
equally expensive** purchase attached to one regular upgrade (Gear, Raider or Buff). It changes
how that upgrade works, for example by giving clicks a chance to critically hit. They give the
player big goals to save up for, between the routine stacking purchases.

## Goals

- Enhancements are attached to a parent upgrade. **Any number per parent** must be supported,
  even though v1 has one each.
- An Enhancement **stays hidden until it unlocks.** It unlocks when the player owns a set number
  of its parent.
- It's bought once, at a fixed price. Once bought it is permanent and saved.
- New Enhancements are **data only**, as long as they reuse the existing effect kinds.

## Non-goals

- Anything to do with XP. The owner plans prestige or levels later, and XP is not involved here.
- New regular upgrades.
- Showing locked Enhancements before they unlock. This is an explicit owner decision: they stay
  hidden.
- Selling or refunding Enhancements.

## Anti-goals

- Cluttering the upgrade list, or changing the window size.
- Breaking existing saves. Old saves start with no Enhancements bought.
- Any crit or random roll in offline or Raider calculations. Only clicks can crit, so offline
  credit stays deterministic.

## Approaches considered

1. **A separate `IdleWoW/Enhancements.lua` data file (chosen by the owner).** Each entry names its
   `parent`. This matches the existing one-file-per-kind-of-data structure.
2. **Nested inside each upgrade in `Upgrades.lua`.** Rejected because it mixes two kinds of
   purchase in one file, and an Enhancement affecting more than one upgrade would be awkward later.
3. **A general "modifier" system.** Rejected because it's far more machinery than needed, and
   harder to test.

## v1 content (owner approved)

| id | Name | Parent | Unlocks at | Cost | Effect |
|---|---|---|---|---|---|
| `crusader` | Crusader Enchant | gear | 10 Gear | 2,500 | Clicks have a 10% chance to crit for 10× damage |
| `raidleader` | Raid Leader | raider | 10 Raiders | 5,000 | Raiders deal double damage |
| `greaterblessings` | Greater Blessings | buff | 5 Buffs | 25,000 | Each Buff gives ×1.15 instead of ×1.10 |

The icons are the builder's call, using existing `Interface\Icons\` textures.

## Data shape (decided)

```lua
-- IdleWoW/Enhancements.lua
{ id = "crusader", parent = "gear", name = "Crusader Enchant", icon = "Interface\\Icons\\...",
  requires = 10, cost = 2500, description = "10% chance to crit for 10x damage",
  effects = { critChance = 0.10, critDamage = 10 } }
```

**Effect kinds**, which add up across all bought Enhancements:

| Key | Meaning |
|---|---|
| `critChance = c` | Adds `c` to the click crit chance, capped at 1. |
| `critDamage = m` | Adds `m` to the crit damage multiplier. A crit deals `clickDamage × total critDamage`. With no `critDamage` from any Enhancement, crits can't happen. |
| `parentEffectMult = { key = m }` | Multiplies the parent upgrade's per-copy effect `key` by `m`. Raid Leader: `{ raiderDps = 2 }`. |
| `parentEffectAdd = { key = a }` | Adds `a` to the parent's per-copy effect `key`. Greater Blessings: `{ allDamageMult = 0.05 }`, turning 1.10 into 1.15. |

- **Parent effect values:** the per-copy value of a parent effect is
  `(base + Σ add) × Π mult`, over the bought Enhancements whose parent is that upgrade. The
  existing `ClickDamage`, `RaiderDps` and `Multiplier` use these values.
- **Upgrade row text:** Gear's "(now X)", Raider's "(now X/s)" and Buff's "(now xN)" pick this up
  automatically.
- **Description lines:** the text under the name stays the static data string, e.g. "+1 click
  damage". This is my call. The tooltip shows the effective per-copy value when it differs.

## Rules (decided)

- **Visible:** an Enhancement is visible when `owned[parent] >= requires` and it isn't bought yet.
- **Buying** works when it's visible and `gold >= cost`. It deducts the cost and marks the
  Enhancement bought. Buying never changes XP.
- **Crit on click:** if the total `critChance > 0`, a click rolls `roll() < critChance`. On a crit,
  the damage is `ClickDamage × total critDamage`. Overkill still earns nothing, as before.
  - `Game.Click` returns `dealt, killed, crit`.
  - The roll function is injectable for tests and defaults to `math.random()`.
- **Raider damage and offline credit never crit.**
- **Saved data:** `state.enhancements = { [id] = true }`.
  - `Save.Load` makes it a table and drops any value that isn't `true`.
  - Unknown ids are kept but ignored, the same policy as `owned`.

## Screen (owner chose mockup A)

The chosen mockup is `docs/design/enhancements-mockups.html`, option A.

- **Expand button:** a parent row shows a small **▸** button only while it has at least one
  visible Enhancement. A purple **badge** shows how many are visible: unlocked and not yet bought, affordable or not.
  The greyed "future one" row in the mockup does not apply, because locked Enhancements stay hidden.
- **Expanding:** clicking ▸ expands the row, and the button turns to ▾. Its visible Enhancements
  are listed directly under the row, indented, with a purple left border. The rows below move
  down, and the list scrolls as it already does.
  - Each sub-row shows the icon, the name in purple, the description and the cost.
  - Unaffordable sub-rows are dimmed, with the cost in red.
  - Clicking a sub-row buys it. Hovering shows a tooltip.
- **After buying:** a bought Enhancement leaves the expanded list. Its parent row shows a small
  **purple square** for each bought Enhancement, and hovering a square shows its name.
  - Exact placement is the builder's call, as long as it doesn't overlap the name, owned count
    or cost.
  - When no visible Enhancements remain, the ▸ button and the badge disappear, and the row
    collapses.
- **Expanded state is not saved.** Rows start collapsed after a `/reload`. This is my call.
- **Crit hits:** the floating number is bigger and orange, so crits stand out. Exact styling is
  the builder's call.

## Constraints

Everything from the base design still applies: Interface 16001, no install scripts, no WoW API in
`Game`/`Save`, all tuning in data files or `Config.lua`, tests via `luajit tests/run.lua`, and
total separation from `probe/`.

## Left to the builder

- Icons, and the exact styling and placement of the badge, the squares and the crit floater.
- How rows reflow when expanding, e.g. re-anchoring rows on each Refresh.
- The tooltip wording.
