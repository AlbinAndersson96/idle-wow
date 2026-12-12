# Leveling Up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Once lifetime XP reaches 10M, the player can Level Up. Leveling Up wipes progress for a
permanent +1% gold and XP bonus per full 10M XP.

**Architecture:**
- The rules live in pure Lua:
  - `Config` holds the numbers.
  - `Format.Percent` formats the bonus.
  - `Game` handles the gain and the multiplier.
  - `Save.LevelUp` is a Reset that keeps the level and bonus.
- `UI` shows the XP and level line and the Level Up button.
- `Core` wires the button and `/iw levelup` to a Yes/No popup, like Reset.

**Tech Stack:** Lua 5.1 (WoW Forever, Interface 16001), tests with `luajit tests/run.lua`.

**Spec:** `docs/superpowers/specs/2026-12-12-leveling-up-design.md`

## Global Constraints

- Threshold `levelUpXp = 10e6` and step `levelUpStep = 0.01` live in `IdleWoW/Config.lua`. No
  other file hard-codes them.
- The gain is `floor(xp / levelUpXp) * levelUpStep`, with no partial credit. Gains from each Level
  Up add together.
- The bonus multiplies gold and XP gains (`earn`), and never damage.
- Leveling Up wipes everything Reset wipes and keeps `window`, `level` and `levelBonus`.
- Reset wipes `level` and `levelBonus` too.
- Numbers go through `Format.Short`, so the spec's `3.2M / 10M XP` displays as
  `3.20M / 10.00M XP`. That's the established number style.

## Review Focus

1. **Boundary XP:** exactly 10M gives +1%, 19.99M gives +1% and 9.99M can't Level Up. Owned by
   Task 1 (`level_up_gain_boundaries`).
2. **Stale confirmation:** the popup is open, then XP drops below 10M (for example, Reset runs
   through `/iw reset`), then Yes is clicked. Nothing should happen. Owned by Task 1
   (`level_up_refused_below_threshold`) and Task 2 (`level_up_popup_accept_when_unavailable`).
3. **Old or corrupted saves:** a missing, string, negative or NaN `level` or `levelBonus` loads as
   0. Owned by Task 1 (`load_repairs_level_fields`).
4. **Float drift in display:** seven +1% gains (0.07000000000000001) show as `7%`. Owned by Task 1
   (`percent_format`).
5. **Rallying Cry with a bonus:** the multipliers combine (x2 x 1.07), and Leveling Up ends an
   active Rallying Cry. Owned by Task 1 (`level_bonus_stacks_with_rally`,
   `level_up_keeps_bonus_wipes_rest`).

---

### Task 1: Rules (Config, Format, Game, Save)

**Files:**
- Modify: `IdleWoW/Config.lua`: add a "Leveling Up" block with `levelUpXp = 10e6` and
  `levelUpStep = 0.01`.
- Modify: `IdleWoW/Format.lua`: add `Format.Percent`.
- Modify: `IdleWoW/Game.lua:194-208`: Rallying Cry section; add the Leveling Up functions.
- Modify: `IdleWoW/Save.lua`: `Load` repairs the new fields; add `Save.LevelUp` after `Save.Reset`.
- Test: `tests/test_format.lua`, `tests/test_game.lua`, `tests/test_save.lua`.

**Interfaces:**
- Produces:
  - `Format.Percent(fraction: number) -> string`: `0.07 -> "7%"`, `0.015 -> "1.5%"`, `0 -> "0%"`.
    Rounds to 2 decimals of a percent, then formats with `%g`.
  - `Game.CanLevelUp(state) -> boolean`: `state.xp >= Config.levelUpXp`.
  - `Game.LevelUpGain(state) -> number`: `math.floor(state.xp / levelUpXp) * levelUpStep`, which
    is 0 below the threshold.
  - `Game.NextLevelUpXp(state) -> number`: the next multiple of `levelUpXp` above `state.xp`,
    meaning where the next +1% comes.
  - `Game.LevelBonus(state) -> number`: `state.levelBonus or 0`.
  - `Game.GoldMultiplier(state)`: now `(1 + LevelBonus) * (rally multiplier or 1)`. `earn` and
    the UI rate text already use it.
  - `Save.LevelUp(db, rng) -> gain: number | nil`: returns nil and changes nothing if
    `not Game.CanLevelUp(db)`. Otherwise it computes the gain, runs `Save.Reset(db, rng)` and
    sets `db.level = old level + 1` and `db.levelBonus = old bonus + gain`.
  - Saved fields: `level` (whole number, 0 or more) and `levelBonus` (number, 0 or more).

- [ ] **Step 1: Write the failing tests**

`tests/test_format.lua`:
```lua
test("percent_format", function()
    eq(F.Percent(0.07), "7%"); eq(F.Percent(0.015), "1.5%"); eq(F.Percent(0), "0%")
    local s = 0; for _ = 1, 7 do s = s + 0.01 end
    eq(F.Percent(s), "7%")
end)
```

`tests/test_game.lua` (`H.newState` has no level fields, which also covers "missing means 0"):
```lua
test("config_level_up_values", function()
    eq(ns.Config.levelUpXp, 10e6); eq(ns.Config.levelUpStep, 0.01)
end)
test("level_up_gain_boundaries", function()
    local function at(xp) return H.newState(ns, { xp = xp }) end
    eq(G.CanLevelUp(at(10e6 - 1)), false); eq(G.LevelUpGain(at(10e6 - 1)), 0)
    eq(G.CanLevelUp(at(10e6)), true); near(G.LevelUpGain(at(10e6)), 0.01)
    near(G.LevelUpGain(at(19.99e6)), 0.01); near(G.LevelUpGain(at(47e6)), 0.04)
    eq(G.NextLevelUpXp(at(47e6)), 50e6); eq(G.NextLevelUpXp(at(3e6)), 10e6); eq(G.NextLevelUpXp(at(10e6)), 20e6)
end)
test("level_bonus_multiplies_gold_and_xp_not_damage", function()
    local s = H.newState(ns, { levelBonus = 0.07 })
    local d = G.Click(s, first); eq(d, 1); near(s.gold, 1.07); near(s.xp, 1.07)
end)
test("level_bonus_applies_to_raiders_and_offline", function()
    local s = H.newState(ns, { owned = { raider = 1 }, levelBonus = 0.5 })
    local r = G.Advance(s, 1, first, true); near(r.gold, r.dealt * 1.5)
end)
test("level_bonus_stacks_with_rally", function()
    local s = H.newState(ns, { levelBonus = 0.07 }); G.ActivateRally(s)
    near(G.GoldMultiplier(s), 2 * 1.07)
end)
```

`tests/test_save.lua`:
```lua
test("load_repairs_level_fields", function()
    local s = S.Load({}, first); eq(s.level, 0); eq(s.levelBonus, 0)
    s = S.Load({ level = "3", levelBonus = -1 }, first); eq(s.level, 0); eq(s.levelBonus, 0)
    s = S.Load({ level = 2.5, levelBonus = 0/0 }, first); eq(s.level, 0); eq(s.levelBonus, 0)
    s = S.Load({ level = 2, levelBonus = 0.07 }, first); eq(s.level, 2); eq(s.levelBonus, 0.07)
end)
test("level_up_keeps_bonus_wipes_rest", function()
    local db = { gold = 5, xp = 47e6, kills = 40, owned = { gear = 20 }, enhancements = { crusader = true },
                 level = 1, levelBonus = 0.03, rally = 4, away = { seconds = 1, kills = 0, gold = 0 },
                 window = { "CENTER", "CENTER", 10, 20 } }
    local gain = S.LevelUp(db, first)
    near(gain, 0.04); eq(db.level, 2); near(db.levelBonus, 0.07)
    eq(db.gold, 0); eq(db.xp, 0); eq(db.kills, 0); eq(next(db.owned), nil); eq(next(db.enhancements), nil)
    eq(db.rally, nil); eq(db.away, nil); eq(db.window[3], 10); eq(db.boss.maxHp, 60)
end)
test("level_up_refused_below_threshold", function()
    local db = S.Load({ gold = 5, xp = 9e6, level = 1, levelBonus = 0.01 }, first)
    eq(S.LevelUp(db, first), nil); eq(db.gold, 5); eq(db.xp, 9e6); eq(db.level, 1)
end)
test("reset_wipes_levels", function()
    local s = S.Reset({ level = 3, levelBonus = 0.1 }, first); eq(s.level, 0); eq(s.levelBonus, 0)
end)
```
Use the local names each test file already uses (`F`, `G`, `S`, `ns`, `first`, `H`). Adapt them
if a file names them differently.

- [ ] **Step 2: Run the tests and confirm they fail**

Run: `luajit tests/run.lua`
Expected: the new tests FAIL (`Percent`/`CanLevelUp`/`LevelUp` is nil, `level` is nil). All
existing tests still pass.

- [ ] **Step 3: Implement the Interfaces above**

In `Save.Load`, validate `level` with `isCount` and `levelBonus` with `isAmount`. Anything that
fails is set to 0. `Save.Reset` needs no change, because it clears the table and calls `Load`.

- [ ] **Step 4: Run the tests and confirm they pass**

Run: `luajit tests/run.lua`
Expected: `N passed, 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add IdleWoW/Config.lua IdleWoW/Format.lua IdleWoW/Game.lua IdleWoW/Save.lua tests/
git commit -m "feat: Leveling Up rules: permanent gold/XP bonus per 10M XP"
```

### Task 2: Window, popup and slash command

**Files:**
- Modify: `IdleWoW/UI.lua`:
  - Header (`:202-208`): add the Level Up button next to Reset.
  - `UI.Refresh` (`:584`): the XP line and the button's text and visibility.
- Modify: `IdleWoW/Core.lua`:
  - Handlers: `onLevelUpRequest`.
  - Add the `IDLEWOW_LEVELUP` dialog.
  - Reset dialog text.
  - Slash `levelup`.
- Modify: `README.md`: one line under the intro about Leveling Up and `/iw levelup`.
- Test: `tests/test_smoke.lua`.

**Interfaces:**
- Consumes (Task 1): `Game.CanLevelUp`, `Game.LevelUpGain`, `Game.NextLevelUpXp`,
  `Game.LevelBonus`, `Save.LevelUp`, `Format.Percent`, `Config.levelUpXp`.
- Produces:
  - `handlers.onLevelUpRequest()`.
  - Button field `isLevelUpButton = true`, for tests.
  - Dialog `StaticPopupDialogs.IDLEWOW_LEVELUP`.

**Behavior:**
- **XP line (`xpText`):**
  - `level == 0` and below the threshold: `Format.Short(xp) .. " / " ..
    Format.Short(levelUpXp) .. " XP"`.
  - Otherwise: `Format.Short(xp) .. " XP"`. When `level > 0`, it also gets
    `(" · Level %d (+%s)"):format(level, Format.Percent(bonus))`.
- **Level Up button:**
  - A `UIPanelButtonTemplate`, 110×18, anchored with `RIGHT` to the Reset button's `LEFT` at -4.
  - Shown only while `Game.CanLevelUp(state)`.
  - Text: `"Level Up +" .. Format.Percent(Game.LevelUpGain(state))`.
- **Tooltip (`OnEnter`):** a `GameTooltip` (owner the button, `ANCHOR_BOTTOM`) with these lines:
  - `Level Up`
  - `Permanent +X% gold and XP.`
  - `Resets gold, XP, upgrades, Enhancements and kills.`
  - `Next +1% at <Format.Short(NextLevelUpXp)> XP.`, where `+1%` is
    `Format.Percent(Config.levelUpStep)`.

  `OnLeave` hides it.
- **`onLevelUpRequest`:** if `Game.CanLevelUp(state)`, call
  `StaticPopup_Show("IDLEWOW_LEVELUP", Format.Percent(Game.LevelUpGain(state)))`.
- **`IDLEWOW_LEVELUP` dialog:**
  - Text: `"Level Up for a permanent +%s gold and XP?\nGold, XP, upgrades, Enhancements and kills will be reset."`
  - Buttons YES/NO, the same flags as Reset.
  - `OnAccept`: `local gain = Save.LevelUp(state)`. If gain is set, call `UI.AfterReset()` and
    print `"Level N! Gold and XP gains are now +X%."` If it's nil, do nothing.
- **Reset dialog text:** `"Reset all IdleWoW progress?\nGold, XP, upgrades, Enhancements and levels will be lost."`
- **`/iw levelup`:** calls `onLevelUpRequest` when available. Otherwise it prints
  `"Leveling Up unlocks at <Format.Short(levelUpXp)> XP."`

- [ ] **Step 1: Write the failing smoke tests** (use the existing `setupCore`, `findAll`, `Stub`
  helpers in `tests/test_smoke.lua`)

```lua
local function levelUpButton() return findAll(function(w) return w.isLevelUpButton end)[1] end

test("level_up_button_hidden_below_threshold", function()
    setupCore({ xp = 3.2e6 }); SlashCmdList.IDLEWOW("")
    truthy(levelUpButton(), "button exists"); eq(levelUpButton():IsShown(), false)
    -- the XP line shows progress toward 10M
end)
test("level_up_button_confirms_then_levels", function()
    setupCore({ xp = 47e6, gold = 999, owned = { gear = 5 } }); SlashCmdList.IDLEWOW("")
    local btn = levelUpButton(); eq(btn:IsShown(), true); eq(btn._text, "Level Up +4%")
    Stub.fire(btn, "OnClick", "LeftButton")
    eq(Stub.popups[#Stub.popups], "IDLEWOW_LEVELUP"); eq(IdleWoWDB.gold, 999)
    StaticPopupDialogs.IDLEWOW_LEVELUP.OnAccept()
    eq(IdleWoWDB.level, 1); eq(IdleWoWDB.gold, 0); eq(btn:IsShown(), false)
end)
test("level_up_popup_accept_when_unavailable", function()
    setupCore({ xp = 5e6, gold = 50 })
    StaticPopupDialogs.IDLEWOW_LEVELUP.OnAccept()
    eq(IdleWoWDB.gold, 50); eq(IdleWoWDB.level, 0)
end)
test("slash_levelup", function()
    setupCore({ xp = 5e6 }); local n = #Stub.popups
    SlashCmdList.IDLEWOW("levelup"); eq(#Stub.popups, n) -- not available: no popup
    setupCore({ xp = 12e6 })
    SlashCmdList.IDLEWOW("levelup"); eq(Stub.popups[#Stub.popups], "IDLEWOW_LEVELUP")
end)
```
Also assert the XP line text in `level_up_button_hidden_below_threshold` (`"3.20M / 10.00M XP"`)
and after leveling up (`"0 XP · Level 1 (+4%)"`). Find the xpText font string the way the
existing smoke tests find text, or expose `UI._xpText` for tests the way `UI._content` is exposed.

- [ ] **Step 2: Run the tests and confirm they fail**

Run: `luajit tests/run.lua`
Expected: the new smoke tests FAIL (no `isLevelUpButton`, no `IDLEWOW_LEVELUP`).

- [ ] **Step 3: Implement the Behavior above in `UI.lua` and `Core.lua`, then add the README line**

- [ ] **Step 4: Run the tests and confirm they pass**

Run: `luajit tests/run.lua`
Expected: `N passed, 0 failed`.

- [ ] **Step 5: Commit**

```bash
git add IdleWoW/UI.lua IdleWoW/Core.lua README.md tests/test_smoke.lua
git commit -m "feat: Level Up button, confirmation and /iw levelup"
```
