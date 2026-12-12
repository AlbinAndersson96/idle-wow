# Hidden upgrades and "New!": short design

**Date:** 2026-12-12
**Status:** approved 2026-12-12 (owner: "Go ahead", plus the request for a "New!" indicator)

## Intent

Upgrades stay hidden until the player meets a condition, the same way Enhancements do. When an
upgrade appears, a "New!" marker draws attention to it.

## Decided

- **Owner:** the starting condition is owning 10 of the upgrade before it. Raider appears at
  10 Gear, Buff at 10 Raiders, and Gear is always visible.
- **Approach (owner approved):** an explicit `unlock = { id = "<upgrade id>", count = N }` field
  on each upgrade in `Upgrades.lua`. An upgrade without `unlock` is always visible.
  - Rejected: an implicit "the one before it in the list" rule, which would break if upgrades
    were reordered.
- **Visibility rule:** an upgrade is visible if `owned[unlock.id] >= unlock.count`, or the player
  already owns at least one of it (my call, so existing saves never hide upgrades they own).
  Owned counts never drop, so an upgrade never disappears again.
- **Hidden upgrades:**
  - They take no space in the list.
  - `Game.Buy` refuses them.
  - Their Enhancements are never shown either, because those need the upgrade to be owned.
- **"New!" (owner requested; the details are my calls):**
  - A green "New!" appears in front of the name of a visible upgrade the player hasn't seen yet.
  - It clears when the player hovers or buys that upgrade.
  - What has been seen is saved as `state.seen = { [id] = true }`.
  - On load, a save with no `seen` field marks every currently visible upgrade as seen. For a new
    game that is Gear, so nothing is "New!" at the start, and existing players see no marker on
    what they already have.
  - Enhancements are out of scope; they already have their purple count.

## Non-goals

- Conditions other than owning a count of another upgrade. They can be added later as new
  `unlock` kinds.
- Sounds or animations when an upgrade appears.
