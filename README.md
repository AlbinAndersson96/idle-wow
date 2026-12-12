# IdleWoW

A boss-fighting clicker game for **World of Warcraft Forever**, played in an addon window
while you idle. Click a Classic raid boss to damage it and earn gold. Spend the gold on Gear
(click damage), Raiders (damage per second) and Buffs (multiply all damage). Raiders keep
fighting while you're logged out, for up to 8 hours.

Once you've earned 10M XP you can **Level Up** (the button by Reset, or `/iw levelup`): it
wipes your progress for a permanent +1% to all gold and XP gains per 10M XP you had.

## Install

Copy the `IdleWoW/` folder into `World of Warcraft/_forever_/Interface/AddOns/`, then restart
the client. In game, type `/idlewow` (or `/iw`), or use the minimap addon menu.

## Develop

Run the tests from the repo root:

```bash
luajit tests/run.lua
```

The rules (`Game.lua`, `Save.lua`, `Format.lua`) never touch the WoW API, so they're tested
directly. `UI.lua` and `Core.lua` are smoke-tested against a stubbed API (`tests/wow_stub.lua`).

### Adding content

- **An upgrade:** add an entry to `IdleWoW/Upgrades.lua`. Use the existing effect types
  `clickFlat`, `raiderDps`, `allDamageMult`, `squireClicks` or `killBonus`. A new effect type needs a small addition in
  `Game.lua`.
- **A boss:** add `{ name = "...", npc = <creature ID> }` to `IdleWoW/Bosses.lua`. Use
  `probe/` to check that the model loads first.
- **Balance:** every tuning number is in `IdleWoW/Config.lua`.

## Layout

| Path | What it is |
|---|---|
| `IdleWoW/` | the addon |
| `tests/` | tests, run with `luajit tests/run.lua` |
| `probe/` | a separate test addon for checking what the Forever client supports |
| `docs/` | the design, the plan and the layout mockups |
