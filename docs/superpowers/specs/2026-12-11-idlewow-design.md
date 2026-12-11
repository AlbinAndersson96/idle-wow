# IdleWoW: design

**Date:** 2026-12-11
**Status:** awaiting approval (builder check done)

## Intent

IdleWoW is a boss-fighting clicker game in the style of Cookie Clicker, set in the Warcraft
world. It runs in a window inside a **World of Warcraft Forever** addon. The owner plays it during
dead time in WoW, such as waiting in town, in queues or while AFK. So it has to be satisfying to
click in short bursts, keep progressing on its own, and never get in the way of playing WoW.

The upgrade set isn't settled yet, so **adding upgrades later must be easy**. That requirement
drives most of the structure below.

## Goals

- A boss with an HP bar that you click to damage. Damage earns gold. A kill pays a bonus and
  brings in a new boss.
- Three upgrades to start with (Gear, Raider, Buff), each bought over and over at a rising price.
- Progress continues while you're logged out, and you're paid for it at your next login.
- Bosses appear as real **3D models of Classic raid bosses**, with hit and death animations.
- Adding a new upgrade or boss is a data change, not a code change.

## Non-goals (v1)

The following are left out of v1:

- Prestige or resets, achievements, statistics screens.
- More than one kind of Raider, bulk buying (×10 / max), a settings panel, sound, localization.
- A fixed raid order or tiers of bosses (see "Bosses").
- Interacting with the rest of the game, for example rewards based on your real character.

## Anti-goals: failure even if it "works"

- **Hurting normal play.** That means Lua errors, taint of Blizzard's secure UI, problems during
  combat, or a noticeable frame-rate hit. The budget is well under 1 ms per frame while the window
  is open and roughly zero while it's closed.
- **Losing the player's progress.**
- **Upgrades that are hard to add**, for example one that means editing UI code in several places.
- **Any link to the test addon.** It must stay a separate tool (see "Constraints").

## Constraints

- **Client:** WoW Forever runs the modern client (`Wow.exe`), and its TOC Interface is **16001**.
  The live install is at `D:\Battlenet\World of Warcraft\_forever_`. The owner copies the addon in
  by hand, so **the repo has no install or deploy scripts**.
- **Tested in game** with the `IdleWoW_Probe` test addon:
  - **Drawing:** textures, sprite-sheet texcoords, rotation, additive blending, lines,
    `SetClipsChildren`, pooled FontStrings and `GetCursorPosition` conversion all work.
  - **Performance:** 3000 moving textures cost about 1.1–1.9 ms per frame.
  - **3D models:** `PlayerModel:SetCreature(npcID)` loaded all 18 Classic raid bosses tested.
    17 have animations Stand (0), CombatWound (9), AttackUnarmed (16) and Death (1).
    **C'Thun (15727) has Stand only.**
  - **Saving:** SavedVariables and offline credit based on `time()` work.
- **When saves happen:** SavedVariables are written only on logout or `/reload`. A client crash
  loses the current session's progress. This is accepted for v1.
- **Keep the test addon separate.** `probe/IdleWoW_Probe` shares no files, global names, slash
  commands or SavedVariables with `IdleWoW`. Deleting either must not affect the other.
- **Libraries:** none. Plain Lua 5.1 and the WoW API.

## Approaches considered

1. **Plain Lua, with game logic kept separate from the UI (chosen).** A few files, each with one
   job. The rules module never touches the WoW API, so it can be tested outside the game with the
   machine's `luajit`.
2. **Ace3-based.** It offers saving, slash commands and config panels. Rejected because it bundles
   a dependency, and its widget toolkit suits options menus, not a game screen. The window would be
   hand-built anyway.
3. **A single file, like the test addon.** Fastest to a first version. Rejected because it tangles
   upgrades, bosses and display code together, which works against "easy to extend", and it's hard
   to test.

The owner chose approach 1.

## Game rules (decided)

The numbers are starting values. They all live in `Config.lua` and will be tuned through play.

**Damage and gold**
- **Click damage** = `(1 + Gear count) × buffMultiplier`.
- **Raider damage per second** = `Raider count × 1 × buffMultiplier`.
- **buffMultiplier** = `1.10 ^ Buff count`. Each Buff multiplies all damage by 1.10, so Buffs
  stack multiplicatively.
- **All damage earns gold** at 1 gold per point of damage, whether from clicks or Raiders.
  *Builder's call:* only damage up to the boss's remaining HP counts, so overkill earns nothing.
- **Kill bonus:** 25% of the boss's max HP, paid in gold.

**Upgrades** are bought one at a time. Cost = `baseCost × growth ^ owned`.

| Upgrade | Effect per purchase | Base cost | Growth |
|---|---|---|---|
| Gear | +1 click damage | 15 | 1.15 |
| Raider | +1 Raider damage per second | 50 | 1.15 |
| Buff | ×1.10 to click and Raider damage (stacking) | 500 | 1.50 |

**Bosses**
- Each new boss is a random Classic raid boss. Repeats are allowed, but never the same boss twice
  in a row, which is my call.
- Which boss shows up is cosmetic only. Its strength depends only on the total kill count:
  `maxHP = baseHP × (1 + kills) ^ hpExponent`, with starting values `baseHP = 60` and
  `hpExponent = 1.5`.
- **Pacing, the owner's choice:** a gentle slowdown. HP grows polynomially, not exponentially,
  so player damage keeps up and the game never hits a hard wall.
  - A simulation (greedy buyer, 3 clicks/s) gives kill times of about 30 s after 15 min, 50 s
    after 1 h, 1.4 min after 4 h and 2 min after 8 h.
  - An exponential HP curve (`×1.06` per kill) was rejected. It walled within the first hour
    (2.6 min kills after 1 h, 22 min after 8 h).
  - Holding kill time constant by scaling HP to the player's damage was also rejected, because
    upgrades would never visibly speed up kills.
  - Content added later (more upgrades, possibly prestige) is what pushes the slowdown back.
- **On a kill:** the death animation plays for about 1.2 s and clicks are ignored. Then the next
  boss appears at full HP. Raider damage also pauses during this time, which costs roughly 5% of
  throughput; that's accepted.

**Offline progress**
- At logout, save `lastSeen = time()`. At the next login, credit `min(now − lastSeen, 8 h)`
  seconds of Raider damage.
- Credit works out the kills the Raiders would have made, with HP growing per kill. Each kill pays
  damage gold plus the kill bonus, and the kill count goes up the same way.
- The respawn pause is ignored offline.
- The result appears as a short "While you were away: N kills, X gold" message, shown in chat and
  in the window the next time it's opened.
- If the computer's clock goes backwards, `now < lastSeen`, credit nothing.
- *Builder's call:* how the offline credit is computed (a loop with a safety cap, or a closed-form
  formula), as long as it stays fast for 8 hours of credit.

## Extensibility (decided shape)

**Upgrades.** Each upgrade is one entry in a list in `Upgrades.lua`:

```lua
{ id = "gear", name = "Gear", icon = "Interface\\Icons\\INV_Sword_04",
  baseCost = 15, growth = 1.15,
  effects = { clickFlat = 1 },          -- Buff: effects = { allDamageMult = 1.10 }
  description = "+1 click damage" }
```

- The rules module adds up the `effects` of everything the player owns, weighted by how many of
  each they have. The v1 effect types are `clickFlat` (adds), `raiderDps` (adds) and `allDamageMult`
  (multiplies per copy owned, compounding).
- A new upgrade that uses existing effect types is only a new entry. The UI list is built from
  this table and the list scrolls.
- A new effect type, such as `killBonusPct` or `critChance`, needs one small addition in the rules
  module, and after that it's data only.
- Saved data stores how many of each upgrade the player owns, keyed by `id`. Adding upgrades never
  breaks an existing save, and ids that are unknown or removed are ignored.

**Bosses.** Each boss is an entry in `Bosses.lua`: `{ name = "Onyxia", npc = 10184 }`, with
optional `noDeathAnim = true`.
- Start with the 18 bosses verified in game.
- Add more Classic raid bosses where the builder can confirm their creature IDs. If a boss's model
  doesn't load, the stage shows a fallback icon and the game carries on.

## Screen: layout A (decided)

The chosen mockup is in `docs/design/layout-mockups.html`, option A. The window is about 620×420,
can be dragged, remembers its position, and closes with Escape.

```
+------------------------------------------------------------+
| IdleWoW                                                 [x]|
| 12,480 gold  +38/sec          | Upgrades                   |
| +---------------------------+ | [icon] Gear         18     |
| |                           | |        +1 click dmg  214g  |
| |     3D boss model         | | [icon] Raider       30     |
| |   (click = hit)  -24      | |        +1 dmg/sec    780g  |
| |                           | | [icon] Buff          6     |
| +---------------------------+ |        x1.10 dmg  16,875g   |
|           Onyxia              | (list scrolls)             |
| [#########-------] 1860/3000  |                            |
| Click 24   Raiders 36/s   Kills 47                         |
+------------------------------------------------------------+
```

**Feel when clicking:**
- The boss plays its hit animation and the stage shakes briefly.
- A floating damage number rises from the cursor and fades out.
- Raider damage shows as smaller floating numbers, grouped about once per second.
- On death, the death animation plays. C'Thun, and any boss flagged `noDeathAnim`, fades out
  instead.

**Upgrade rows** show the icon, name, number owned, effect and cost. Unaffordable rows are dimmed,
with the cost in red. Clicking a row buys one. Hovering shows a GameTooltip with the details,
which is my call.

**Gold numbers** are shortened with K / M / B / T and beyond.

**Opening the window:** with `/idlewow`, and through the Addon Compartment (minimap addon menu)
if the client has one. Both are my calls.

## Code structure (decided shape)

```
IdleWoW/                      the addon: copy this folder into Interface/AddOns
  IdleWoW.toc                 Interface 16001, SavedVariables: IdleWoWDB
  Config.lua                  every tuning number
  Upgrades.lua                upgrade definitions (data only)
  Bosses.lua                  boss list (data only)
  Game.lua                    rules: damage, gold, buying, kills, offline credit. No WoW API.
  Save.lua                    load/migrate/save IdleWoWDB, version field
  UI.lua                      window, stage, model, upgrade list, floating text
  Core.lua                    events, slash command, main loop tying it together
tests/                        luajit tests for Game.lua and Save.lua, run outside WoW
probe/                        the separate test addon and its tools (see probe/README.md)
docs/
```

- The files share state through the addon namespace (`local ADDON, ns = ...`). The only global is
  `IdleWoWDB`, plus the slash command entries.
- `Game.lua` takes time as an argument, because offline credit and ticks get `now`/`dt` passed in.
  That keeps it deterministic and testable.
- **Saved data is per account** (`SavedVariables`), so the same game continues on any character.
  This is my call. The data has a `version` number so it can be migrated later.
- The game advances in an `OnUpdate` on a frame that's always shown, so it progresses with the
  window closed. All drawing work happens only while the window is open.

## Left to the builder

- Exact sizes, fonts, colors and art styling, within layout A.
- Model camera framing per boss. Large models such as Onyxia or C'Thun may need per-boss zoom
  values in `Bosses.lua`.
- Pooling of floating text, number formatting details and tooltip text.
- How offline credit is computed (see above).
- The test runner and how tests are laid out.
