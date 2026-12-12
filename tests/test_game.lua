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

-- Combat ---------------------------------------------------------------------

local first = function() return 1 end

test("click_damages_and_pays", function()
    local s = H.newState(ns)
    local d, k = G.Click(s)
    eq(d, 1); eq(k, false); eq(s.gold, 1); eq(s.boss.hp, 59)
end)

test("click_kill_pays_bonus_and_starts_respawn", function()
    local s = H.newState(ns); s.boss.hp = 1
    local d, k = G.Click(s)
    eq(d, 1); eq(k, true); eq(s.gold, 16); eq(s.kills, 1); near(s.respawn, 1.2); eq(s.boss.hp, 0)
end)

test("click_during_respawn_does_nothing", function()
    local s = H.newState(ns, { respawn = 0.5, gold = 7 }); s.boss.hp = 0
    local d, k = G.Click(s)
    eq(d, 0); eq(k, false); eq(s.gold, 7)
end)

test("respawn_spawns_different_boss_with_scaled_hp", function()
    local s = H.newState(ns, { respawn = 1.2, kills = 1 }); s.boss.hp = 0
    local r = G.Advance(s, 1.2, first)
    eq(r.spawned, true); eq(s.boss.index, 2); near(s.boss.maxHp, 169.7056274847714)
    near(s.boss.hp, s.boss.maxHp); eq(s.respawn, 0)
end)

test("spawn_never_repeats_current_boss", function()
    local s = H.newState(ns); s.boss.index = 5
    local last = function(n) return n end
    G.SpawnBoss(s, first); eq(s.boss.index, 1)
    s.boss.index = 1; G.SpawnBoss(s, first); eq(s.boss.index, 2)
    s.boss.index = #ns.Bosses; G.SpawnBoss(s, last); eq(s.boss.index, #ns.Bosses - 1)
end)

test("overkill_earns_nothing_extra", function()
    local s = H.newState(ns, { owned = { gear = 99 } }); s.boss.hp = 5
    local d = G.Click(s)
    eq(d, 5); eq(s.gold, 5 + 15)
end)

test("advance_handles_large_dt_with_multiple_kills", function()
    local s = H.newState(ns, { owned = { raider = 100 } })
    local r = G.Advance(s, 10, first)
    eq(r.kills, 3); eq(s.kills, 3)
    near(s.gold, 775.3686932117924, 1e-6); near(r.gold, 775.3686932117924, 1e-6)
    near(s.boss.hp, 381.4747728471692, 1e-6)
end)

test("advance_small_steps_match_one_big_step", function()
    local a = H.newState(ns, { owned = { raider = 100 } })
    local b = H.newState(ns, { owned = { raider = 100 } })
    G.Advance(a, 10, first)
    for _ = 1, 600 do G.Advance(b, 10 / 600, first) end
    eq(b.kills, a.kills); near(b.gold, a.gold, 1e-6)
end)

test("advance_without_raiders_only_runs_respawn", function()
    local s = H.newState(ns)
    local r = G.Advance(s, 5, first)
    eq(r.dealt, 0); eq(s.gold, 0); eq(r.spawned, false)
end)

test("advance_ignore_respawn_spawns_instantly", function()
    local s = H.newState(ns, { owned = { raider = 60 } })
    local r = G.Advance(s, 1, first, true)
    eq(r.kills, 1); eq(s.respawn, 0); eq(r.spawned, true); near(s.boss.maxHp, 169.7056274847714)
end)

test("advance_counts_kill_from_float_slack", function()
    local s = H.newState(ns, { owned = { raider = 1 } }); s.boss.hp = 1
    local r = G.Advance(s, 1 - 1e-10, first)
    eq(s.kills, 1); eq(r.kills, 1)
end)

-- XP: lifetime gold, never spent ------------------------------------------------

test("click_earns_xp_like_gold", function()
    local s = H.newState(ns); s.boss.hp = 1
    G.Click(s)
    eq(s.xp, 16); eq(s.xp, s.gold)
end)

test("advance_earns_xp_like_gold", function()
    local s = H.newState(ns, { owned = { raider = 100 } })
    G.Advance(s, 10, first)
    near(s.xp, 775.3686932117924, 1e-6)
end)

test("buying_does_not_spend_xp", function()
    local s = H.newState(ns, { gold = 20, xp = 20 })
    G.Buy(s, "gear")
    near(s.gold, 5); eq(s.xp, 20)
end)

test("total_spent_sums_all_purchases", function()
    local s = H.newState(ns, { owned = { gear = 2, buff = 1 } })
    near(G.TotalSpent(s), 15 + 17.25 + 500)
end)

-- Enhancements: boosted effect values ------------------------------------------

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

-- Enhancements: visibility, buying, crits -----------------------------------------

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

test("click_during_respawn_returns_no_crit", function()
    local s = H.newState(ns, { respawn = 0.5, enhancements = { crusader = true } }); s.boss.hp = 0
    local d, k, c = G.Click(s, never); eq(d, 0); eq(k, false); eq(c, false)
end)

test("raiders_never_crit", function()
    local s = H.newState(ns, { owned = { raider = 10 }, enhancements = { crusader = true } })
    s.boss.hp, s.boss.maxHp = 1000, 1000
    local r = G.Advance(s, 1, function() return 1 end); eq(r.dealt, 10)
end)

-- Hidden upgrades and "New!" ------------------------------------------------------

test("upgrade_visibility_threshold", function()
    local s = H.newState(ns, { owned = { gear = 9 } })
    eq(G.IsUpgradeVisible(s, "gear"), true); eq(G.IsUpgradeVisible(s, "raider"), false)
    s.owned.gear = 10
    eq(G.IsUpgradeVisible(s, "raider"), true); eq(G.IsUpgradeVisible(s, "buff"), false)
    s.owned.raider = 10
    eq(G.IsUpgradeVisible(s, "buff"), true)
    eq(G.IsUpgradeVisible(s, "nope"), false)
end)

test("owned_upgrade_always_visible", function()
    local s = H.newState(ns, { owned = { gear = 0, buff = 1 } })
    eq(G.IsUpgradeVisible(s, "buff"), true)
end)

test("buy_hidden_upgrade_refused", function()
    local s = H.newState(ns, { owned = { gear = 9 }, gold = 1000 })
    eq(G.CanAfford(s, "raider"), false); eq(G.Buy(s, "raider"), false); eq(s.gold, 1000)
end)

test("upgrade_new_until_seen", function()
    local s = H.newState(ns, { owned = { gear = 10 } })
    eq(G.IsUpgradeNew(s, "gear"), false); eq(G.IsUpgradeNew(s, "raider"), true); eq(G.IsUpgradeNew(s, "buff"), false)
    G.MarkSeen(s, "raider")
    eq(G.IsUpgradeNew(s, "raider"), false)
end)

-- Rallying Cry ----------------------------------------------------------------------

test("rally_doubles_click_gold_and_xp_not_damage", function()
    local s = H.newState(ns); G.ActivateRally(s)
    eq(G.GoldMultiplier(s), 2)
    local d = G.Click(s)
    eq(d, 1); eq(s.boss.hp, 59); eq(s.gold, 2); eq(s.xp, 2)
end)

test("rally_doubles_kill_bonus", function()
    local s = H.newState(ns); s.boss.hp = 1; G.ActivateRally(s)
    G.Click(s)
    eq(s.gold, (1 + 15) * 2)
end)

test("rally_doubles_raider_gold", function()
    local s = H.newState(ns, { owned = { raider = 10 } }); s.boss.hp, s.boss.maxHp = 1000, 1000
    G.ActivateRally(s)
    G.Advance(s, 1, first)
    eq(s.gold, 20); eq(s.boss.hp, 990)
end)

test("rally_expires", function()
    local s = H.newState(ns); G.ActivateRally(s)
    G.TickRally(s, 9.5); eq(G.GoldMultiplier(s), 2)
    G.TickRally(s, 0.6); eq(G.GoldMultiplier(s), 1); eq(s.rally, nil)
    G.TickRally(s, 1) -- no error when inactive
end)

test("rally_refresh_does_not_stack", function()
    local s = H.newState(ns); G.ActivateRally(s); G.TickRally(s, 4)
    G.ActivateRally(s)
    eq(s.rally, 10); eq(G.GoldMultiplier(s), 2)
end)

-- Leveling Up ------------------------------------------------------------------------

test("config_level_up_values", function()
    eq(ns.Config.levelUpXp, 10e6); eq(ns.Config.levelUpStep, 0.01)
end)

test("level_up_gain_boundaries", function()
    local function at(xp) return H.newState(ns, { xp = xp }) end
    eq(G.CanLevelUp(at(10e6 - 1)), false); eq(G.LevelUpGain(at(10e6 - 1)), 0)
    eq(G.CanLevelUp(at(10e6)), true); near(G.LevelUpGain(at(10e6)), 0.01)
    near(G.LevelUpGain(at(19.99e6)), 0.01); near(G.LevelUpGain(at(47e6)), 0.04)
    eq(G.NextLevelUpXp(at(47e6)), 50e6); eq(G.NextLevelUpXp(at(3e6)), 10e6)
    eq(G.NextLevelUpXp(at(10e6)), 20e6)
end)

test("level_bonus_multiplies_gold_and_xp_not_damage", function()
    local s = H.newState(ns, { levelBonus = 0.07 })
    local d = G.Click(s, first); eq(d, 1); near(s.gold, 1.07); near(s.xp, 1.07)
end)

test("level_bonus_applies_to_raiders_and_offline", function()
    local s = H.newState(ns, { owned = { raider = 1 }, levelBonus = 0.5 })
    local r = G.Advance(s, 1, first, true); truthy(r.dealt > 0); near(r.gold, r.dealt * 1.5)
end)

test("level_bonus_stacks_with_rally", function()
    local s = H.newState(ns, { levelBonus = 0.07 }); G.ActivateRally(s)
    near(G.GoldMultiplier(s), 2 * 1.07)
    eq(G.LevelBonus(H.newState(ns)), 0)
end)

-- More upgrades -------------------------------------------------------------------

test("tier_upgrades_stack_with_base_ones", function()
    local s = H.newState(ns, { owned = { gear = 1, tierset = 1, raider = 1, raidgroup = 1, worldbuff = 1 } })
    near(G.ClickDamage(s), (1 + 1 + 25) * 1.25); near(G.RaiderDps(s), 41 * 1.25)
end)

test("squire_dps_scales_with_click_damage", function()
    local s = H.newState(ns, { owned = { squire = 4, gear = 2, buff = 1 } })
    near(G.SquireDps(s), 2 * 3 * 1.1) -- 4 * 0.5 clicks/s * click damage
end)

test("squire_dps_averages_crits", function()
    local s = H.newState(ns, { owned = { squire = 2 }, enhancements = { crusader = true } })
    near(G.SquireDps(s), 1 * 1 * (1 + 0.10 * 9))
end)

test("squire_without_crit_damage_uses_factor_one", function()
    local saved = ns.Enhancements[1].effects.critDamage
    ns.Enhancements[1].effects.critDamage = nil -- chance > 0, damage 0
    local s = H.newState(ns, { owned = { squire = 2 }, enhancements = { crusader = true } })
    local ok, v = pcall(G.SquireDps, s)
    ns.Enhancements[1].effects.critDamage = saved
    truthy(ok, tostring(v)); near(v, 1)
end)

test("squire_ignores_gold_multiplier", function()
    local s = H.newState(ns, { owned = { squire = 2 }, rally = 5, levelBonus = 0.5 })
    near(G.SquireDps(s), 1)
end)

test("advance_with_only_squires_kills", function()
    local s = H.newState(ns, { owned = { squire = 200 } }) -- 100 dps
    local r = G.Advance(s, 10, first)
    truthy(r.kills > 0, "squires kill"); near(r.squireDealt, r.dealt)
    local o = H.newState(ns, { owned = { squire = 200 } })
    truthy(G.Advance(o, 10, first, true).kills > 0, "offline too")
end)

test("advance_splits_squire_share", function()
    local s = H.newState(ns, { owned = { raider = 3, squire = 2 } }) -- 3 + 1 dps
    s.boss.hp, s.boss.maxHp = 1e9, 1e9
    local r = G.Advance(s, 2, first)
    near(r.dealt, 8); near(r.squireDealt, 2)
end)

test("advance_without_damage_has_zero_squire_share", function()
    local r = G.Advance(H.newState(ns), 5, first)
    eq(r.squireDealt, 0)
end)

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

test("passive_dps_is_raiders_plus_squires", function()
    near(G.PassiveDps(H.newState(ns, { owned = { raider = 3, squire = 2 } })), 4)
end)

test("squire_only_advance_has_no_raider_leftover", function()
    -- fractional rates where dealt * a / a ~= dealt in floating point
    for _, o in ipairs({ { squire = 26, gear = 25 }, { squire = 792, gear = 25 }, { squire = 288, gear = 3 } }) do
        o.buff = 1
        local s = H.newState(ns, { owned = o })
        for _ = 1, 600 do
            local r = G.Advance(s, 1 / 60, first)
            eq(r.dealt - r.squireDealt, 0)
        end
    end
end)
