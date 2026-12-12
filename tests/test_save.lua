local H = dofile("tests/helpers.lua")
local ns = H.loadAddon(H.PURE)
local S = ns.Save or {}
local first = function() return 1 end

test("load_nil_gives_fresh_state", function()
    local s = S.Load(nil, first)
    eq(s.version, 1); eq(s.gold, 0); eq(s.kills, 0); eq(s.boss.maxHp, 60); eq(s.boss.hp, 60)
    eq(s.respawn, 0); eq(type(s.owned), "table")
end)

test("load_repairs_bad_data", function()
    local s = S.Load({
        gold = 0 / 0, kills = -3,
        owned = { gear = 2, buff = "x", raider = 1.5, future = 4 },
        boss = { index = 999, hp = 5, maxHp = 5 },
    }, first)
    eq(s.gold, 0); eq(s.kills, 0)
    eq(s.owned.gear, 2); eq(s.owned.buff, nil); eq(s.owned.raider, nil); eq(s.owned.future, 4)
    truthy(s.boss.index >= 1 and s.boss.index <= #ns.Bosses); eq(s.boss.maxHp, 60)
end)

test("load_repairs_wrong_types", function()
    local s = S.Load({ gold = "lots", owned = "none", boss = "dragon", respawn = -1 }, first)
    eq(s.gold, 0); eq(type(s.owned), "table"); eq(s.boss.maxHp, 60); eq(s.respawn, 0)
    local t = S.Load("garbage", first); eq(t.gold, 0)
end)

test("load_keeps_good_data", function()
    local db = { version = 1, gold = 123, kills = 4, owned = { raider = 2 },
                 boss = { index = 3, hp = 10, maxHp = 600 }, respawn = 0 }
    local s = S.Load(db, first)
    truthy(s == db); eq(s.gold, 123); eq(s.boss.hp, 10); eq(s.boss.index, 3); eq(s.owned.raider, 2)
end)

test("offline_credit_one_hour", function()
    local s = H.newState(ns, { owned = { raider = 10 }, lastSeen = 1000 })
    local r = S.OfflineCredit(s, 1000 + 3600, first)
    eq(r.seconds, 3600); eq(r.kills, 18)
    near(r.gold, 44828.02276405416, 1e-4); near(s.boss.hp, 4281.235851853038, 1e-4)
    truthy(s.away == r)
end)

test("offline_capped_at_8h", function()
    local s = H.newState(ns, { owned = { raider = 1 }, lastSeen = 0 })
    eq(S.OfflineCredit(s, 10 * 3600, first).seconds, 8 * 3600)
end)

test("offline_finishes_pending_respawn_first", function()
    local s = H.newState(ns, { owned = { raider = 1 }, lastSeen = 0, respawn = 0.8, kills = 1 })
    s.boss.hp = 0
    S.OfflineCredit(s, 10, first)
    eq(s.respawn, 0); near(s.boss.maxHp, 169.7056274847714); near(s.boss.hp, s.boss.maxHp - 10)
end)

test("offline_no_credit_cases", function()
    local s = H.newState(ns, { owned = { raider = 5 }, gold = 9 })
    eq(S.OfflineCredit(s, 5000, first), nil)                     -- no lastSeen
    s.lastSeen = 6000
    eq(S.OfflineCredit(s, 5000, first), nil)                     -- clock went backwards
    local z = H.newState(ns, { lastSeen = 0 })
    eq(S.OfflineCredit(z, 5000, first), nil)                     -- no raiders
    eq(s.gold, 9); eq(s.away, nil)
end)

test("load_clamps_respawn", function()
    local s = S.Load({ respawn = 1e9, boss = { index = 1, hp = 0, maxHp = 60 } }, first)
    truthy(s.respawn <= ns.Config.respawnSeconds, "respawn clamped")
end)

test("load_repairs_bad_window", function()
    eq(S.Load({ window = { "FOO" } }, first).window, nil)
    eq(S.Load({ window = { "CENTER", "CENTER", "x", 0 } }, first).window, nil)
    eq(S.Load({ window = "left" }, first).window, nil)
    local w = S.Load({ window = { "TOPLEFT", "BOTTOMLEFT", 10, -20 } }, first).window
    eq(w[1], "TOPLEFT"); eq(w[4], -20)
end)

test("load_fresh_xp_zero", function()
    eq(S.Load(nil, first).xp, 0)
end)

test("load_migrates_xp_from_gold_and_spending", function()
    local s = S.Load({ gold = 100, owned = { gear = 2 } }, first)
    near(s.xp, 100 + 15 + 17.25)
end)

test("load_keeps_valid_xp", function()
    eq(S.Load({ gold = 5, xp = 9999 }, first).xp, 9999)
end)

test("offline_credit_adds_xp", function()
    local s = H.newState(ns, { owned = { raider = 10 }, lastSeen = 1000 })
    S.OfflineCredit(s, 1000 + 3600, first)
    near(s.xp, 44828.02276405416, 1e-4)
end)

test("load_adds_missing_enhancements", function()
    local s = S.Load({ gold = 5, owned = { gear = 10 } }, first)
    eq(type(s.enhancements), "table"); eq(next(s.enhancements), nil)
end)

test("load_repairs_enhancements", function()
    eq(type(S.Load({ enhancements = "yes" }, first).enhancements), "table")
    local s = S.Load({ enhancements = { crusader = true, raidleader = 1, future = true } }, first)
    eq(s.enhancements.crusader, true); eq(s.enhancements.raidleader, nil); eq(s.enhancements.future, true)
end)

test("load_fresh_marks_gear_seen", function()
    local s = S.Load(nil, first)
    eq(s.seen.gear, true); eq(s.seen.raider, nil)
end)

test("load_migrates_seen_from_visible", function()
    local s = S.Load({ owned = { gear = 12, raider = 3 } }, first)
    eq(s.seen.gear, true); eq(s.seen.raider, true); eq(s.seen.buff, nil)
end)

test("load_repairs_seen", function()
    local s = S.Load({ seen = { gear = true, raider = "yes" } }, first)
    eq(s.seen.gear, true); eq(s.seen.raider, nil)
    eq(S.Load({ seen = 5 }, first).seen.gear, true)
end)

test("reset_wipes_progress_in_place_keeps_window", function()
    local db = { gold = 999, xp = 5000, kills = 40, owned = { gear = 20, raider = 12 },
                 enhancements = { crusader = true }, seen = { gear = true, raider = true },
                 lastSeen = 123, away = { seconds = 1, kills = 0, gold = 0 },
                 window = { "CENTER", "CENTER", 10, 20 } }
    local s = S.Reset(db, first)
    truthy(s == db, "same table (live state reference stays valid)")
    eq(s.gold, 0); eq(s.xp, 0); eq(s.kills, 0); eq(next(s.owned), nil); eq(next(s.enhancements), nil)
    eq(s.seen.gear, true); eq(s.seen.raider, nil); eq(s.lastSeen, nil); eq(s.away, nil)
    eq(s.boss.maxHp, 60); eq(s.window[3], 10)
end)

test("load_clears_rally", function()
    eq(S.Load({ rally = 7 }, first).rally, nil)
end)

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

test("offline_credit_with_only_squires", function()
    local s = H.newState(ns, { owned = { squire = 50, gear = 25 }, lastSeen = 1000 })
    local r = S.OfflineCredit(s, 5000, first)
    truthy(r and r.kills > 0, "squire-only player gets offline kills")
end)
