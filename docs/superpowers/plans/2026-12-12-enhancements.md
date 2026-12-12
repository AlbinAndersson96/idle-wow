# Enhancements Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add Enhancements: one-time, expensive purchases attached to a parent upgrade. They unlock at a count of the parent and change how it works. Three ship: crit chance for Gear, double Raider damage, and stronger Buffs.

**Architecture:**
- **Data:** a new data file `Enhancements.lua`.
- **Rules:** `Game.lua` learns per-copy effect values boosted by Enhancements, plus click crits, visibility and buying.
- **Saving:** `Save.lua` repairs `state.enhancements`.
- **Window:** `UI.lua` adds expandable rows (mockup A), and `Core.lua` routes the new buy action and crit flag.

**Tech Stack:** Lua 5.1 WoW addon (Interface 16001). Tests run with `luajit tests/run.lua` from the repo root.

**Spec:** `docs/superpowers/specs/2026-12-12-enhancements-design.md`. The base game spec is `docs/superpowers/specs/2026-12-11-idlewow-design.md`.

## Global Constraints

- No WoW API in `Enhancements.lua`, `Game.lua` or `Save.lua`. Never touch `probe/`. No install scripts.
- **Content values, verbatim from the spec:**
  - `crusader`: parent gear, requires 10, cost 2500, `{ critChance = 0.10, critDamage = 10 }`
  - `raidleader`: parent raider, requires 10, cost 5000, `{ parentEffectMult = { raiderDps = 2 } }`
  - `greaterblessings`: parent buff, requires 5, cost 25000, `{ parentEffectAdd = { allDamageMult = 0.05 } }`
- **Per-copy effect value** = `(base + Σ add) × Π mult`, over the bought Enhancements whose `parent` is that upgrade.
- **Crits:** only clicks crit. Raider damage and offline credit never roll. The crit chance is capped at 1.
- `state.enhancements = { [id] = true }`. Unknown ids are kept but ignored. Buying never changes XP.
- Locked Enhancements are never shown. Rows start collapsed, and the expanded state is not saved.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **An existing save with no `enhancements` field** loads and plays normally. (Task 3: `load_adds_missing_enhancements`)
2. **Trying to buy an Enhancement that is hidden, already bought or unaffordable** is refused with no change to the state. (Task 2: `buy_enhancement_refusals`)
3. **Several crit Enhancements whose chances add up past 100%** must cap at 1, never above. (Task 1: `crit_chance_caps_at_one`)
4. **An Enhancement in the data with a parent id that doesn't exist** (a typo) is ignored without errors. (Task 1: `enhancement_with_unknown_parent_ignored`)
5. **An expanded list taller than the visible area** must grow the scroll content so everything stays reachable. (Task 4: `expand_grows_scroll_content`)

---

### Task 1: Enhancement data and boosted effect values

**Files:**
- Create `IdleWoW/Enhancements.lua`.
- Modify `IdleWoW/IdleWoW.toc` to add it after `Upgrades.lua`.
- Modify `IdleWoW/Game.lua`: `sumEffect` and `Multiplier`, plus new functions.
- Modify `tests/helpers.lua`: add `"Enhancements"` to `H.PURE` after `"Upgrades"`, and `enhancements = {}` to `newState`.
- Test `tests/test_data.lua` and `tests/test_game.lua`.

**Interfaces:**
- **Produces:**
  - `ns.Enhancements`: an ordered array of `{ id, parent, name, icon, requires, cost, description, effects }`, holding the 3 entries from Global Constraints. Icons are full `Interface\\Icons\\...` paths.
  - `Game.EnhancementById(id) -> def|nil`.
  - `Game.HasEnhancement(state, id) -> boolean`: true only if `state.enhancements[id] == true`.
  - `Game.EffectValue(state, upgrade, key) -> number`: the per-copy value per the formula in Global Constraints. It returns nil if the upgrade has no base `key`.
  - `sumEffect` and `Multiplier` use `EffectValue` for every key, so `ClickDamage`, `RaiderDps` and `Multiplier` include Enhancements.
  - `Game.CritChance(state) -> number`: `min(1, Σ critChance)` over bought Enhancements.
  - `Game.CritDamage(state) -> number`: `Σ critDamage` over bought Enhancements, 0 if none.

- [ ] **Step 1: Write the failing tests**

`test_data.lua`:
```lua
test("enhancements_valid", function()
    eq(#ns.Enhancements, 3)
    local seen = {}
    for _, e in ipairs(ns.Enhancements) do
        truthy(type(e.id) == "string" and not seen[e.id], "unique id"); seen[e.id] = true
        truthy(e.name and e.icon and e.description and e.parent, e.id .. " text")
        truthy(e.requires > 0 and e.cost > 0 and type(e.effects) == "table", e.id .. " numbers")
    end
    eq(ns.Enhancements[1].id, "crusader"); eq(ns.Enhancements[1].requires, 10); eq(ns.Enhancements[1].cost, 2500)
    eq(ns.Enhancements[2].id, "raidleader"); eq(ns.Enhancements[2].cost, 5000)
    eq(ns.Enhancements[3].id, "greaterblessings"); eq(ns.Enhancements[3].requires, 5); eq(ns.Enhancements[3].cost, 25000)
end)
```

`test_game.lua`:
```lua
test("raid_leader_doubles_raider_dps", function()
    local s = H.newState(ns, { owned = { raider = 3 }, enhancements = { raidleader = true } })
    eq(G.RaiderDps(s), 6)
end)
test("greater_blessings_makes_buffs_1_15", function()
    local s = H.newState(ns, { owned = { buff = 2 }, enhancements = { greaterblessings = true } })
    near(G.Multiplier(s), 1.3225)
end)
test("unbought_or_unknown_enhancements_do_nothing", function()
    local s = H.newState(ns, { owned = { raider = 3 }, enhancements = { raidleader = false, nope = true } })
    eq(G.RaiderDps(s), 3)
end)
test("crit_totals", function()
    local s = H.newState(ns); eq(G.CritChance(s), 0); eq(G.CritDamage(s), 0)
    s.enhancements.crusader = true; near(G.CritChance(s), 0.10); eq(G.CritDamage(s), 10)
end)
test("crit_chance_caps_at_one", function()
    local extra = { id = "t1", parent = "gear", requires = 1, cost = 1, name = "t", icon = "t", description = "t",
                    effects = { critChance = 0.95 } }
    table.insert(ns.Enhancements, extra)
    local s = H.newState(ns, { enhancements = { crusader = true, t1 = true } })
    local ok, c = pcall(G.CritChance, s)
    table.remove(ns.Enhancements)
    truthy(ok, tostring(c)); eq(c, 1)
end)
test("enhancement_with_unknown_parent_ignored", function()
    table.insert(ns.Enhancements, { id = "t2", parent = "nope", requires = 1, cost = 1, name = "t", icon = "t",
        description = "t", effects = { parentEffectMult = { clickFlat = 100 } } })
    local s = H.newState(ns, { owned = { gear = 1 }, enhancements = { t2 = true } })
    local ok, d = pcall(G.ClickDamage, s)
    table.remove(ns.Enhancements)
    truthy(ok, tostring(d)); eq(d, 2)
end)
```

- [ ] **Step 2: Run** `luajit tests/run.lua`. Expected: these tests fail because `ns.Enhancements`, `G.CritChance` and the other new functions are missing.
- [ ] **Step 3: Implement `Enhancements.lua` and the Game functions above.** Do the TOC and helpers changes too.
- [ ] **Step 4: Run.** Expected: everything passes, including all existing tests.
- [ ] **Step 5: Commit** with `feat: enhancement data and boosted effect values`.

---

### Task 2: Visibility, buying, crit clicks

**Files:** Modify `IdleWoW/Game.lua` and `tests/test_game.lua`.

**Interfaces:**
- **Consumes:** everything from Task 1.
- **Produces:**
  - `Game.IsEnhancementVisible(state, id) -> boolean`: `owned[parent] >= requires` and not bought. False for unknown ids.
  - `Game.VisibleEnhancements(state, parentId) -> array of defs`, in data order.
  - `Game.BuyEnhancement(state, id) -> boolean`: requires visible and `gold >= cost`. Deducts `cost` and sets `state.enhancements[id] = true`. XP is unchanged.
  - `Game.Click(state, roll) -> dealt, killed, crit`:
    - `roll()` returns a number in [0,1) and defaults to `math.random`.
    - Only call `roll` when `CritChance > 0`. On `roll() < CritChance`, the amount is `ClickDamage × CritDamage`, and `crit = true`.
    - During respawn it returns `0, false, false`.
  - `Game.Advance` is unchanged and never crits.

- [ ] **Step 1: Write the failing tests**

```lua
local function never() error("roll must not be called") end
test("enhancement_visible_at_requirement", function()
    local s = H.newState(ns, { owned = { gear = 9 } })
    eq(G.IsEnhancementVisible(s, "crusader"), false)
    s.owned.gear = 10
    eq(G.IsEnhancementVisible(s, "crusader"), true); eq(#G.VisibleEnhancements(s, "gear"), 1)
    eq(#G.VisibleEnhancements(s, "raider"), 0)
end)
test("buy_enhancement", function()
    local s = H.newState(ns, { owned = { gear = 10 }, gold = 3000, xp = 3000 })
    eq(G.BuyEnhancement(s, "crusader"), true)
    eq(s.gold, 500); eq(s.xp, 3000); eq(s.enhancements.crusader, true)
    eq(G.IsEnhancementVisible(s, "crusader"), false)
end)
test("buy_enhancement_refusals", function()
    local hidden = H.newState(ns, { owned = { gear = 9 }, gold = 9999 })
    eq(G.BuyEnhancement(hidden, "crusader"), false); eq(hidden.gold, 9999)
    local poor = H.newState(ns, { owned = { gear = 10 }, gold = 2499 })
    eq(G.BuyEnhancement(poor, "crusader"), false); eq(poor.gold, 2499)
    local twice = H.newState(ns, { owned = { gear = 10 }, gold = 9999, enhancements = { crusader = true } })
    eq(G.BuyEnhancement(twice, "crusader"), false); eq(twice.gold, 9999)
    eq(G.BuyEnhancement(twice, "nope"), false)
end)
test("click_without_crit_never_rolls", function()
    local s = H.newState(ns)
    local d, k, c = G.Click(s, never); eq(d, 1); eq(c, false)
end)
test("click_crit", function()
    local s = H.newState(ns, { owned = { gear = 10 }, enhancements = { crusader = true } })
    s.boss.hp, s.boss.maxHp = 1000, 1000
    local d, k, c = G.Click(s, function() return 0.05 end); eq(d, 110); eq(c, true)
    d, k, c = G.Click(s, function() return 0.5 end); eq(d, 11); eq(c, false)
end)
test("raiders_never_crit", function()
    local s = H.newState(ns, { owned = { raider = 10 }, enhancements = { crusader = true } })
    s.boss.hp, s.boss.maxHp = 1000, 1000
    local r = G.Advance(s, 1, function() return 1 end); eq(r.dealt, 10)
end)
```

- [ ] **Step 2: Run.** Expected: the new tests fail.
- [ ] **Step 3: Implement the functions above** in `Game.lua`.
- [ ] **Step 4: Run.** Expected: everything passes.
- [ ] **Step 5: Commit** with `feat: enhancement unlocks, buying and click crits`.

---

### Task 3: Save repair

**Files:** Modify `IdleWoW/Save.lua` and `tests/test_save.lua`.

**Interfaces:**
- `Save.Load` ensures `db.enhancements` is a table and drops entries whose value isn't `true`. Unknown ids are kept.
- `Save.VERSION` stays 1, because the change only adds a field.

- [ ] **Step 1: Write the failing tests**

```lua
test("load_adds_missing_enhancements", function()
    local s = S.Load({ gold = 5, owned = { gear = 10 } }, first)
    eq(type(s.enhancements), "table"); eq(next(s.enhancements), nil)
end)
test("load_repairs_enhancements", function()
    eq(type(S.Load({ enhancements = "yes" }, first).enhancements), "table")
    local s = S.Load({ enhancements = { crusader = true, raidleader = 1, future = true } }, first)
    eq(s.enhancements.crusader, true); eq(s.enhancements.raidleader, nil); eq(s.enhancements.future, true)
end)
```

- [ ] **Step 2: Run.** Expected: both tests fail.
- [ ] **Step 3: Implement** in `Save.Load`.
- [ ] **Step 4: Run.** Expected: everything passes.
- [ ] **Step 5: Commit** with `feat: save repair for enhancements`.

---

### Task 4: Expandable rows, buying in the window, crit floaters

**Files:**
- Modify `IdleWoW/UI.lua`, `IdleWoW/Core.lua`, `tests/wow_stub.lua` and `tests/test_smoke.lua`.

**Interfaces:**
- **Consumes:** `Game.VisibleEnhancements`, `Game.BuyEnhancement`, `Game.HasEnhancement`, `Game.EffectValue`, and `Game.Click(state)` returning a third value `crit`. Task 2 defines all of them.
- **Produces:**
  - `handlers.onBuyEnhancement(id)`: Core calls `Game.BuyEnhancement` and then `UI.Refresh()` on success.
  - `UI.ShowHit(amount, killed, crit)`: on a crit, the floater text is `Format.Short(amount) .. "!"`, orange `(1, 0.5, 0.1)` and the large font.
  - **Frame fields, for tests and Refresh:**
    - Each upgrade row Button has `row.upgrade`.
    - Each expand Button has `toggle.toggleFor = upgradeId`.
    - Each Enhancement sub-row Button has `sub.enhancement = def`.
    - The scroll child is `UI._content`.
  - **Expand state:** `expanded[upgradeId] = true|nil`, in UI-local memory only.

- **Behaviour (spec "Screen"):**
  - **Expand button and badge:** a toggle (▸ / ▾, 18×18) sits at the right of the row, left of the owned count. It and a purple count badge are shown only while `#VisibleEnhancements > 0`.
  - **Sub-rows:** sub-row Buttons are created per Enhancement once, at Create, and shown or hidden in Refresh. They sit indented 16 px with a purple left border. Click buys; dim to 0.5 alpha with a red cost when unaffordable; tooltip on hover.
  - **Reflow:** Refresh re-anchors rows and visible sub-rows top to bottom, and sets `UI._content` height to the total.
  - **Owned markers:** one 12×12 purple square per bought Enhancement, on the parent row, placed so it doesn't overlap the name, owned count or cost. Hovering a square shows the name.
  - **Collapsing:** when nothing is visible, the row collapses (`expanded[id] = nil`).
  - **Tooltip:** the parent row's tooltip adds a "Per copy: <value>" line when `EffectValue` differs from the base.

- [ ] **Step 1: Update the stub and smoke tests**
  - **Stub:** record `SetHeight` and `SetSize` heights as `_height`.
  - **Existing smoke test:** in `ui_builds_and_updates`, select rows with `b.upgrade` instead of "has OnClick". The new buttons would otherwise be counted as rows.
  - **New tests**, using the existing `setupCore`:

```lua
local function findAll(pred) local out = {}
    for _, w in ipairs(Stub.allWidgets) do if pred(w) then out[#out + 1] = w end end
    return out end

test("enhancement_toggle_hidden_until_unlocked", function()
    setupCore({ owned = { gear = 9 } }); SlashCmdList.IDLEWOW("")
    local t = findAll(function(w) return w.toggleFor == "gear" end)[1]
    truthy(t and not t:IsShown(), "no toggle below 10 Gear")
end)
test("expand_and_buy_enhancement", function()
    setupCore({ owned = { gear = 10 }, gold = 3000 }); SlashCmdList.IDLEWOW("")
    local t = findAll(function(w) return w.toggleFor == "gear" end)[1]
    truthy(t:IsShown(), "toggle shown at 10 Gear")
    local sub = findAll(function(w) return w.enhancement and w.enhancement.id == "crusader" end)[1]
    eq(sub:IsShown(), false)
    Stub.fire(t, "OnClick", "LeftButton")
    eq(sub:IsShown(), true)
    Stub.fire(sub, "OnClick", "LeftButton")
    eq(IdleWoWDB.enhancements.crusader, true); eq(IdleWoWDB.gold, 500)
    eq(sub:IsShown(), false); eq(t:IsShown(), false)
end)
test("expand_grows_scroll_content", function()
    local ns = setupCore({ owned = { gear = 10 } }); SlashCmdList.IDLEWOW("")
    local before = ns.UI._content._height
    Stub.fire(findAll(function(w) return w.toggleFor == "gear" end)[1], "OnClick", "LeftButton")
    truthy(ns.UI._content._height > before, "content grew")
end)
test("crit_floater", function()
    local ns = setupCore({}); SlashCmdList.IDLEWOW("")
    ns.UI.ShowHit(110, false, true)
    eq(#findAll(function(w) return w._text == "110!" end), 1)
end)
```

- [ ] **Step 2: Run.** Expected: the new tests fail.
- [ ] **Step 3: Implement in `UI.lua` and `Core.lua`.** In Core's `onBossClick`, pass `crit` to `UI.ShowHit`.
- [ ] **Step 4: Run** `luajit tests/run.lua`, plus `luajit -bl` on every `IdleWoW/*.lua`. Expected: everything passes with no syntax errors.
- [ ] **Step 5: Commit** with `feat: expandable enhancement rows and crit floaters`.
- [ ] **Step 6: In-game check by the owner.** Copy `IdleWoW/` over and run `/reload`. Then check:
  - At 10 Gear, the ▸ button and badge appear.
  - Expanding shows Crusader Enchant, and buying it shows a purple square.
  - Clicks sometimes show orange "N!" crits.
  - No Lua errors.
