local H = dofile("tests/helpers.lua")
local ns = H.loadAddon(H.PURE)

local function upgradeById(id)
    for _, u in ipairs(ns.Upgrades) do if u.id == id then return u end end
end

test("upgrades_have_required_fields_and_unique_ids", function()
    local seen = {}
    for _, u in ipairs(ns.Upgrades) do
        truthy(type(u.id) == "string" and not seen[u.id], "unique id " .. tostring(u.id))
        seen[u.id] = true
        truthy(u.name and u.icon and u.description, u.id .. " text fields")
        truthy(u.baseCost > 0 and u.growth > 1 and type(u.effects) == "table", u.id .. " numbers")
    end
    eq(#ns.Upgrades, 10)
end)

test("spec_upgrade_values", function()
    eq(ns.Upgrades[1].id, "gear");   eq(ns.Upgrades[1].baseCost, 15); eq(ns.Upgrades[1].effects.clickFlat, 1)
    eq(ns.Upgrades[2].id, "raider"); eq(ns.Upgrades[2].baseCost, 50); eq(ns.Upgrades[2].effects.raiderDps, 1)
    eq(ns.Upgrades[3].id, "buff");   eq(ns.Upgrades[3].growth, 1.5);  eq(ns.Upgrades[3].effects.allDamageMult, 1.10)
    eq(ns.Upgrades[1].growth, 1.15); eq(ns.Upgrades[2].growth, 1.15); eq(ns.Upgrades[3].baseCost, 500)
end)

test("bosses_valid", function()
    eq(#ns.Bosses, 17)
    local seen = {}
    for _, b in ipairs(ns.Bosses) do
        truthy(type(b.name) == "string" and type(b.npc) == "number", tostring(b.name))
        truthy(not seen[b.npc], "unique npc " .. tostring(b.npc))
        seen[b.npc] = true
    end
end)

test("config_spec_values", function()
    local c = ns.Config
    eq(c.baseClickDamage, 1); eq(c.killBonusFraction, 0.25); eq(c.bossBaseHp, 60); eq(c.bossHpExponent, 1.5)
    eq(c.respawnSeconds, 1.2); eq(c.offlineCapSeconds, 8 * 3600); eq(c.maxKillsPerAdvance, 100000)
    eq(c.raiderFloaterInterval, 1.0)
    eq(c.squireFloaterColor[1], 0.4); eq(c.squireFloaterColor[2], 0.75); eq(c.squireFloaterColor[3], 1)
    eq(c.defaultFacing, 20)
end)

local function bossNamed(name)
    for _, b in ipairs(ns.Bosses) do if b.name == name then return b end end
end

test("boss_zoom_values_valid", function()
    for _, b in ipairs(ns.Bosses) do
        truthy(b.zoom == nil or (type(b.zoom) == "number" and b.zoom > 0), b.name .. " zoom")
    end
end)

test("oversized_and_undersized_models_are_reframed", function()
    -- C'Thun filled the stage (camera must pull back); Nefarian looked tiny.
    truthy((bossNamed("C'Thun").zoom or 1) > 1, "C'Thun zoomed out")
    truthy((bossNamed("Nefarian").zoom or 1) < 1, "Nefarian zoomed in")
end)

test("boss_lift_values_valid", function()
    for _, b in ipairs(ns.Bosses) do
        truthy(b.lift == nil or (type(b.lift) == "number" and b.lift == b.lift), b.name .. " lift")
    end
    truthy((bossNamed("Nefarian").lift or 0) > 0, "Nefarian raised")
end)

test("boss_facing_values_valid", function()
    for _, b in ipairs(ns.Bosses) do
        truthy(b.facing == nil or (type(b.facing) == "number" and b.facing == b.facing), b.name .. " facing")
    end
end)

test("hakkar_removed_broken_model", function()
    eq(bossNamed("Hakkar"), nil)
end)

test("buff_declares_current_multiplier_stat", function()
    eq(ns.Upgrades[3].currentStat, "multiplier")
end)

test("gear_declares_click_damage_stat", function()
    eq(ns.Upgrades[1].currentStat, "clickDamage")
end)

test("raider_declares_dps_stat", function()
    eq(ns.Upgrades[2].currentStat, "raiderDps")
end)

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

test("upgrade_unlock_rules", function()
    eq(ns.Upgrades[1].unlock, nil)
    eq(ns.Upgrades[2].unlock.id, "gear"); eq(ns.Upgrades[2].unlock.count, 10)
    eq(ns.Upgrades[3].unlock.id, "raider"); eq(ns.Upgrades[3].unlock.count, 10)
end)

test("upgrade_unlocks_reference_real_upgrades", function()
    local ids = {}
    for _, u in ipairs(ns.Upgrades) do ids[u.id] = true end
    for _, u in ipairs(ns.Upgrades) do
        if u.unlock then
            truthy(ids[u.unlock.id] and u.unlock.id ~= u.id, u.id .. " unlock.id must be another upgrade")
            truthy(type(u.unlock.count) == "number" and u.unlock.count >= 1, u.id .. " unlock.count >= 1")
        end
    end
    -- the check itself must catch a typo
    local bad = { id = "x", unlock = { id = "geer", count = 10 } }
    truthy(not ids[bad.unlock.id], "typo detected")
end)

test("config_rally_values", function()
    local c = ns.Config
    eq(c.rallyMinInterval, 30); eq(c.rallyMaxInterval, 90); eq(c.rallyIconSeconds, 5)
    eq(c.rallyDuration, 10); eq(c.rallyGoldMultiplier, 2); eq(c.rallyIcon, 134153)
end)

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

test("squire_values", function()
    local u = upgradeById("squire")
    truthy(u and ns.Upgrades[4] == u, "squire is 4th")
    eq(u.effects.squireClicks, 0.5); eq(u.unlock.id, "gear"); eq(u.unlock.count, 25)
    eq(u.baseCost, 1000); eq(u.growth, 1.15); eq(u.currentStat, "squireDps")
end)

test("loot_council_values", function()
    local u = upgradeById("lootcouncil")
    truthy(u and ns.Upgrades[5] == u, "lootcouncil is 5th")
    eq(u.effects.killBonus, 0.05); eq(u.unlock.id, "raider"); eq(u.unlock.count, 25)
    eq(u.baseCost, 5000); eq(u.growth, 1.2); eq(u.currentStat, "killBonus")
end)

test("upgrade_display_order", function()
    local ids = {}
    for _, u in ipairs(ns.Upgrades) do ids[#ids + 1] = u.id end
    eq(table.concat(ids, ","),
        "gear,raider,buff,squire,lootcouncil,tierset,raidgroup,worldbuff,legendary,guild")
end)
