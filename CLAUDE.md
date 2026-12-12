# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

IdleWoW is a boss-fighting clicker game played in an addon window, for **World of Warcraft Forever**
only (TOC `## Interface: 16001`). Lua 5.1, no libraries. The addon is installed by copying
`IdleWoW/` into the client's `Interface/AddOns/` by hand — there is no build or install script.

## Commands

```bash
luajit tests/run.lua    # run every tests/test_*.lua from the repo root; exits 1 on any failure
```

There is no lint step and no per-test filter: the runner always runs all `tests/test_*.lua` files in
sorted order. It defines `test`, `eq`, `near` and `truthy` as globals, so a test file can't be run on
its own with plain `luajit`.

## Architecture

**Load order and namespace.** `IdleWoW/IdleWoW.toc` lists the files in load order. Each file starts with
`local ADDON, ns = ...` and hangs its module on the shared `ns` table (`ns.Config`, `ns.Game`,
`ns.Save`, ...). Order matters: data files first, then `Format`, `Game`, `Save`, then `UI`, then `Core`.

**Pure rules vs. WoW-facing code.**
- Pure (no WoW API, unit-tested directly):
  - Data: `Config.lua` (every tuning number), `Upgrades.lua`, `Enhancements.lua`, `Bosses.lua`.
  - Logic: `Game.lua` (rules: damage, costs, combat, `Advance`), `Save.lua` (load/repair, reset,
    level up, offline credit), `Format.lua` (number display).
- WoW-facing:
  - `UI.lua` draws the window and reports clicks through a `handlers` table. It only reads state, apart
    from clearing `state.away`.
  - `Core.lua` wires everything together: `ADDON_LOADED`, the per-frame `OnUpdate` loop (the game runs
    even while the window is hidden), the handlers, `StaticPopupDialogs` confirmations, and the
    `/iw` / `/idlewow` slash commands.

**The saved table is the live state.** `IdleWoWDB` (the SavedVariable) *is* the game state passed
everywhere. `Save.Load` repairs it in place: invalid fields go back to defaults, unknown upgrade ids are
kept. `Save.Reset` and `Save.LevelUp` wipe it in place, so live references stay valid. Any new saved
field needs validation in `Save.Load`, and a decision on whether Reset or Level Up keep it.

**Money flow.** All income goes through `earn()` in `Game.lua`. It adds the same amount to `gold`
(spendable) and `xp` (lifetime total, never spent), scaled by `Game.GoldMultiplier`
(Level Up bonus × Rallying Cry). Damage is never scaled by that multiplier. `Game.Advance` simulates any
length of time in one call (many kills, respawn pauses), and offline credit uses it too
(`ignoreRespawn = true`, capped at `offlineCapSeconds`).

**Data-driven content.**
- New upgrades and Enhancements are added as data entries. Supported effect keys are documented at the
  top of `Upgrades.lua` and `Enhancements.lua`; a new effect type needs code in `Game.lua`.
- Bosses are `{ name, npc = <creature ID> }` plus optional framing (`zoom`, `lift`, `facing`).
  `/iw tune zoom|lift|facing <n>` adjusts framing live and prints values to paste into `Bosses.lua`.

## Tests

- `tests/helpers.lua`: `H.loadAddon(files)` loads addon files into a fresh `ns` the way the client
  does. `H.newState(ns, overrides)` builds a state table.
- Pure modules are tested in `test_game.lua`, `test_save.lua`, `test_format.lua` and `test_data.lua`.
- `test_smoke.lua` loads `UI` and `Core` against `tests/wow_stub.lua`, a fake WoW API that records
  widget state such as `_text`, `_shown` and `Stub.popups`, then drives them through `setupCore`,
  `Stub.fire` and `SlashCmdList`.
  - Widgets that tests need to find are tagged with fields like `isResetButton`, `isLevelUpButton` or
    `isRallyIcon`.
  - When the UI uses a new WoW API function, add it to the stub.

## Other folders

- `probe/` is a separate throwaway test addon (`/iwp`) for checking what the Forever client supports.
  It shares nothing with `IdleWoW`.
- `docs/superpowers/specs/` and `docs/superpowers/plans/` hold the design and plan for each feature.
  `docs/design/` has HTML layout mockups.
- `.superpowers/` is git-ignored scratch space.
