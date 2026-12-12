# More Upgrades Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add five higher-tier Upgrades plus Squire (steady click-scaled damage) and Loot Council (bigger kill bonus).

**Architecture:** Tier Upgrades are data entries using existing effect keys. Squire adds an
effect key `squireClicks` whose damage rate joins Raider DPS inside `Game.Advance`; the
Advance result reports the Squire share so the UI can show it as its own colored floater.
Loot Council adds an effect key `killBonus` read through a new `Game.KillBonusFraction`.

**Tech Stack:** Lua 5.1 (WoW Forever addon), tests run with `luajit tests/run.lua`.

**Spec:** `docs/superpowers/specs/2026-12-12-more-upgrades-design.md`

## Global Constraints

- Upgrade display order (data order in `IdleWoW/Upgrades.lua`): gear, raider, buff, squire,
  lootcouncil, tierset, raidgroup, worldbuff, legendary, guild. Existing indexes 1–3 must not move.
- Values (id: effect, unlock, baseCost, growth, currentStat):
  - squire: `squireClicks = 0.5`, gear 25, 1000, 1.15, `squireDps`
  - lootcouncil: `killBonus = 0.05`, raider 25, 5000, 1.2, `killBonus`
  - tierset: `clickFlat = 25`, buff 10, 20000, 1.15, `clickDamage`
  - raidgroup: `raiderDps = 40`, tierset 10, 100000, 1.15, `raiderDps`
  - worldbuff: `allDamageMult = 1.25`, raidgroup 10, 1000000, 1.5, `multiplier`
  - legendary: `clickFlat = 500`, worldbuff 5, 5000000, 1.15, `clickDamage`
  - guild: `raiderDps = 1000`, legendary 10, 25000000, 1.15, `raiderDps`
- Damage is never scaled by `Game.GoldMultiplier`; all gold goes through `earn()`.
- No new saved fields; no Save.lua changes.
- Squire floater color: `{ 0.4, 0.75, 1 }`, stored in `Config.squireFloaterColor`.
- New effect keys are documented in the header comment of `IdleWoW/Upgrades.lua` and listed in
  `README.md` ("Adding content").

## Review Focus

1. Owning Squires but no Raiders: `Advance` must still kill bosses (today it `break`s when the rate is 0) — live and offline.
2. Owning nothing that deals passive damage: `squireDealt` must be 0, never NaN from 0/0.
3. Rallying Cry or Level Up bonus active: Squire damage and click damage unchanged; Loot Council kill gold is multiplied.
4. Raider floater stays grey and keeps its own amount when Squire damage arrives in the same frame.
5. Crit Enhancement not bought: Squire uses a crit factor of exactly 1 (no `0 * (0 - 1)` surprises with critDamage 0 and chance > 0).

---

### Task 1: Higher-tier Upgrades (data only)

**Files:**
- Modify: `IdleWoW/Upgrades.lua` (append five entries after `buff`)
- Test: `tests/test_data.lua`

**Interfaces:**
- Produces: upgrade ids `tierset`, `raidgroup`, `worldbuff`, `legendary`, `guild`.

- [ ] **Step 1: Write the failing tests** in `tests/test_data.lua`

Add a local `upgradeById(id)` helper. Change `eq(#ns.Upgrades, 3)` to `eq(#ns.Upgrades, 8)`
(Task 2 and 3 each bump it by one). Add:

```lua
test("tier_upgrade_values", function()
    local function check(id, key, val, unlockId, count, cost, growth, stat)
        local u = upgradeById(id)
        truthy(u, id .. " exists")
        eq(u.effects[key], val); eq(u.unlock.id, unlockId); eq(u.unlock.count, count)
        eq(u.baseCost, cost); eq(u.growth, growth); eq(u.currentStat, stat)
    end
    check("tierset",   "clickFlat",     25,   "buff",      10, 20000,    1.15, "clickDamage")
    check("raidgroup", "raiderDps",     40,   "tierset",   10, 100000,   1.15, "raiderDps")
    check("worldbuff", "allDamageMult", 1.25, "raidgroup", 10, 1000000,  1.5,  "multiplier")
    check("legendary", "clickFlat",     500,  "worldbuff", 5,  5000000,  1.15, "clickDamage")
    check("guild",     "raiderDps",     1000, "legendary", 10, 25000000, 1.15, "raiderDps")
end)
```

And in `tests/test_game.lua`:

```lua
test("tier_upgrades_stack_with_base_ones", function()
    local s = H.newState(ns, { owned = { gear = 1, tierset = 1, raider = 1, raidgroup = 1, worldbuff = 1 } })
    near(G.ClickDamage(s), (1 + 1 + 25) * 1.25); near(G.RaiderDps(s), 41 * 1.25)
end)
```

- [ ] **Step 2: Run** `luajit tests/run.lua` — expected FAIL on `tier_upgrade_values` and the count.
- [ ] **Step 3: Add the five entries** with names Tier Set, Raid Group, World Buff, Legendary, Guild;
  descriptions "+25 click damage", "+40 damage per second", "x1.25 all damage", "+500 click damage",
  "+1000 damage per second"; icons `INV_Chest_Plate06`, `INV_Misc_GroupLooking`,
  `INV_Misc_Head_Dragon_01`, `INV_Sword_39`, `INV_Shirt_GuildTabard_01` (all under `Interface\\Icons\\`).
- [ ] **Step 4: Run** `luajit tests/run.lua` — expected all PASS.
- [ ] **Step 5: Commit** `feat: five higher-tier upgrades`

### Task 2: Squire rules (pure)

**Files:**
- Modify: `IdleWoW/Upgrades.lua` (insert `squire` at index 4; document `squireClicks` and `squireDps` in the header), `IdleWoW/Game.lua`, `IdleWoW/Config.lua` (add `squireFloaterColor` under Display), `README.md`
- Test: `tests/test_game.lua`, `tests/test_data.lua`

**Interfaces:**
- Consumes: `Game.ClickDamage`, `Game.CritChance`, `Game.CritDamage`.
- Produces: `Game.SquireDps(state) -> number`; `Game.Advance` result gains `squireDealt` (number, part of `dealt`).

- [ ] **Step 1: Write the failing tests**

`test_data.lua`: count becomes 9; `upgradeById("squire")` has `effects.squireClicks == 0.5`,
unlock gear 25, baseCost 1000, growth 1.15, currentStat `"squireDps"`, and is `ns.Upgrades[4]`.
`config_spec_values` adds `eq(c.squireFloaterColor[1], 0.4); eq(c.squireFloaterColor[2], 0.75); eq(c.squireFloaterColor[3], 1)`.

`test_game.lua`:

```lua
test("squire_dps_scales_with_click_damage", function()
    local s = H.newState(ns, { owned = { squire = 4, gear = 2, buff = 1 } })
    near(G.SquireDps(s), 2 * 3 * 1.1)                 -- 4 * 0.5 clicks/s * click damage
end)

test("squire_dps_averages_crits", function()
    local s = H.newState(ns, { owned = { squire = 2 }, enhancements = { crusader = true } })
    near(G.SquireDps(s), 1 * 1 * (1 + 0.10 * 9))
end)

test("squire_without_crit_damage_uses_factor_one", function()
    local saved = ns.Enhancements[1].effects.critDamage
    ns.Enhancements[1].effects.critDamage = nil       -- chance > 0, damage 0
    local s = H.newState(ns, { owned = { squire = 2 }, enhancements = { crusader = true } })
    near(G.SquireDps(s), 1)
    ns.Enhancements[1].effects.critDamage = saved
end)

test("squire_ignores_gold_multiplier", function()
    local s = H.newState(ns, { owned = { squire = 2 }, rally = 5, levelBonus = 0.5 })
    near(G.SquireDps(s), 1)
end)

test("advance_with_only_squires_kills", function()
    local s = H.newState(ns, { owned = { squire = 200 } })   -- 100 dps
    local r = G.Advance(s, 10, first)
    truthy(r.kills > 0, "squires kill"); near(r.squireDealt, r.dealt)
    local o = H.newState(ns, { owned = { squire = 200 } })
    truthy(G.Advance(o, 10, first, true).kills > 0, "offline too")
end)

test("advance_splits_squire_share", function()
    local s = H.newState(ns, { owned = { raider = 3, squire = 2 } })  -- 3 + 1 dps
    s.boss.hp, s.boss.maxHp = 1e9, 1e9
    local r = G.Advance(s, 2, first)
    near(r.dealt, 8); near(r.squireDealt, 2)
end)

test("advance_without_damage_has_zero_squire_share", function()
    local r = G.Advance(H.newState(ns), 5, first)
    eq(r.squireDealt, 0)
end)
```

Check how `H.newState` names the Level Up field before writing `squire_ignores_gold_multiplier`
(read `Game.LevelBonus`) and use that field name.

- [ ] **Step 2: Run** `luajit tests/run.lua` — expected FAIL (`SquireDps` nil, no `squire`).
- [ ] **Step 3: Implement**
  - `Game.SquireDps(state)`: `sumEffect(state, "squireClicks") * Game.ClickDamage(state) * critFactor`, `critFactor = 1 + chance * (critDamage - 1)` only when both > 0, else 1.
  - `Game.Advance`: rate = `RaiderDps + SquireDps`; `squireShare = rate > 0 and squire / rate or 0`; set `result.squireDealt = result.dealt * squireShare` before returning. Keep the existing `rate <= 0` break.
  - Insert the `squire` entry (name "Squire", description "+0.5 automatic clicks per second", icon `Interface\\Icons\\Ability_Parry`).
  - Add `squireClicks` to the README effect-type list.
- [ ] **Step 4: Run** `luajit tests/run.lua` — expected all PASS.
- [ ] **Step 5: Commit** `feat: Squire deals click damage per second`

### Task 3: Loot Council rules (pure)

**Files:**
- Modify: `IdleWoW/Upgrades.lua` (insert `lootcouncil` at index 5; document `killBonus` and the `killBonus` currentStat), `IdleWoW/Game.lua`, `README.md`
- Test: `tests/test_game.lua`, `tests/test_data.lua`

**Interfaces:**
- Produces: `Game.KillBonusFraction(state) -> number` (`Config.killBonusFraction + sumEffect("killBonus")`).

- [ ] **Step 1: Write the failing tests**

`test_data.lua`: count becomes 10; `lootcouncil` is `ns.Upgrades[5]`, `effects.killBonus == 0.05`,
unlock raider 25, baseCost 5000, growth 1.2, currentStat `"killBonus"`. Add a check that the full
id order equals the Global Constraints order.

`test_game.lua`:

```lua
test("kill_bonus_fraction", function()
    eq(G.KillBonusFraction(H.newState(ns)), 0.25)
    near(G.KillBonusFraction(H.newState(ns, { owned = { lootcouncil = 3 } })), 0.40)
end)

test("loot_council_raises_kill_gold_not_damage", function()
    local a = H.newState(ns); local b = H.newState(ns, { owned = { lootcouncil = 2 } })
    a.boss.hp, b.boss.hp = 1, 1
    G.Click(a, first); G.Click(b, first)
    near(b.gold - a.gold, 0.10 * 60); eq(G.ClickDamage(b), 1)
end)

test("loot_council_bonus_scales_with_rally", function()
    local s = H.newState(ns, { owned = { lootcouncil = 1 }, rally = 5 }); s.boss.hp = 1
    G.Click(s, first)
    near(s.gold, (1 + 0.30 * 60) * ns.Config.rallyGoldMultiplier)
end)
```

- [ ] **Step 2: Run** `luajit tests/run.lua` — expected FAIL.
- [ ] **Step 3: Implement** `Game.KillBonusFraction` and use it in `dealDamage` in place of `ns.Config.killBonusFraction`. Insert the entry (name "Loot Council", description "+5% boss HP as kill gold", icon `Interface\\Icons\\INV_Misc_Coin_02`). Add `killBonus` to the README list.
- [ ] **Step 4: Run** `luajit tests/run.lua` — expected all PASS.
- [ ] **Step 5: Commit** `feat: Loot Council raises the kill bonus`

### Task 4: Squire floater and new row stats (UI/Core)

**Files:**
- Modify: `IdleWoW/UI.lua` (`CURRENT_STATS`, `spawnFloater`, per-frame floater timer, new `UI.AddSquireDamage`), `IdleWoW/Core.lua` (OnUpdate), `tests/wow_stub.lua` (record `SetTextColor` as `self._color = { r, g, b }`)
- Test: `tests/test_smoke.lua`

**Interfaces:**
- Consumes: `Game.SquireDps`, `Game.KillBonusFraction`, `Advance` result `squireDealt`, `Config.squireFloaterColor`.
- Produces: `UI.AddSquireDamage(amount)`.

- [ ] **Step 1: Write the failing tests** in `tests/test_smoke.lua`

```lua
test("squire_floater_is_blue_and_separate", function()
    local ns = setupCore({}); SlashCmdList.IDLEWOW("")
    ns.UI.AddRaiderDamage(7); ns.UI.AddSquireDamage(5)
    for _ = 1, 70 do ns.UI.Update(1 / 60) end
    local sq = findAll(function(w) return w._text == "5" end)[1]
    local rd = findAll(function(w) return w._text == "7" end)[1]
    truthy(sq and rd, "two floaters")
    eq(sq._color[1], 0.4); eq(sq._color[2], 0.75); eq(sq._color[3], 1)
    eq(rd._color[1], 0.85)
end)

test("core_routes_squire_damage", function()
    -- owned squires only, one OnUpdate tick of 1.1 s: a floater with the squire color appears
end)

test("squire_row_shows_dps", function()  -- squire = 4, gear = 2 → "now 6/s"
end)

test("loot_council_row_shows_percent", function()  -- lootcouncil = 3 → "now 40%"
end)
```

Fill in the last three following the existing `raider_row_shows_current_dps` pattern and how
other tests drive Core's OnUpdate.

- [ ] **Step 2: Run** `luajit tests/run.lua` — expected FAIL.
- [ ] **Step 3: Implement**
  - `CURRENT_STATS.squireDps` = `amountText(Game.SquireDps(state)) .. "/s"`; `CURRENT_STATS.killBonus` = rounded percent of `Game.KillBonusFraction(state)` plus `"%"`.
  - `spawnFloater` gains an optional 6th param `color` (`{r, g, b}`) that replaces the grey for small floaters.
  - `squirePending` accumulates like `raiderPending`, flushed on the same `raiderFloaterInterval` timer, spawned with `Config.squireFloaterColor`.
  - Core OnUpdate: `UI.AddRaiderDamage(r.dealt - r.squireDealt)` and `UI.AddSquireDamage(r.squireDealt)`.
- [ ] **Step 4: Run** `luajit tests/run.lua` — expected all PASS.
- [ ] **Step 5: Commit** `feat: Squire floater and row stats for new upgrades`
