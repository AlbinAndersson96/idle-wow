local H = dofile("tests/helpers.lua")
local ns = H.loadAddon(H.PURE)
local G = ns.Game or {}

-- Stats and buying -----------------------------------------------------------

test("fresh_stats", function()
    local s = H.newState(ns)
    eq(G.ClickDamage(s), 1); eq(G.RaiderDps(s), 0); eq(G.Multiplier(s), 1)
end)

test("gear_and_buff_compound", function()
    local s = H.newState(ns, { owned = { gear = 2, buff = 2 } })
    near(G.ClickDamage(s), 3 * 1.21)
end)

test("raider_dps", function()
    local s = H.newState(ns, { owned = { raider = 3, buff = 1 } })
    near(G.RaiderDps(s), 3.3)
end)

test("unknown_owned_ids_ignored", function()
    local s = H.newState(ns, { owned = { gear = 1, removed_thing = 99 } })
    eq(G.ClickDamage(s), 2)
end)

test("boss_hp_curve", function()
    eq(G.BossMaxHp(0), 60); near(G.BossMaxHp(1), 169.7056274847714); eq(G.BossMaxHp(3), 480)
end)

test("costs", function()
    local s = H.newState(ns, { owned = { gear = 2, buff = 1 } })
    near(G.UpgradeCost(s, "gear"), 19.8375); eq(G.UpgradeCost(s, "buff"), 750)
end)

test("cost_large_owned_is_finite", function()
    local s = H.newState(ns, { owned = { gear = 2000 } })
    local c = G.UpgradeCost(s, "gear") -- 15 * 1.15^2000 ≈ 2.6e122
    truthy(type(c) == "number" and c > 0 and c < math.huge)
end)

test("upgrade_by_id", function()
    eq(G.UpgradeById("raider").name, "Raider"); eq(G.UpgradeById("nope"), nil)
end)

test("can_afford", function()
    local s = H.newState(ns, { gold = 15 })
    eq(G.CanAfford(s, "gear"), true); eq(G.CanAfford(s, "raider"), false); eq(G.CanAfford(s, "nope"), false)
end)

test("buy_success", function()
    local s = H.newState(ns, { gold = 20 })
    eq(G.Buy(s, "gear"), true); near(s.gold, 5); eq(s.owned.gear, 1)
end)

test("buy_fails_without_gold_or_unknown", function()
    local s = H.newState(ns, { gold = 10 })
    eq(G.Buy(s, "gear"), false); eq(s.gold, 10); eq(s.owned.gear, nil); eq(G.Buy(s, "nope"), false)
end)
