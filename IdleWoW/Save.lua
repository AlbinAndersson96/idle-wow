-- Saved data: load/repair and offline credit. Pure Lua, no WoW API.
local ADDON, ns = ...

local Save = {}
ns.Save = Save

Save.VERSION = 1

local function isAmount(v) -- finite number >= 0
    return type(v) == "number" and v == v and v >= 0 and v < math.huge
end

local function isCount(v) -- whole number >= 0
    return isAmount(v) and math.floor(v) == v
end

local ANCHORS = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
    BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function windowValid(w)
    return type(w) == "table" and ANCHORS[w[1]] and ANCHORS[w[2]]
        and type(w[3]) == "number" and w[3] == w[3] and math.abs(w[3]) < 1e5
        and type(w[4]) == "number" and w[4] == w[4] and math.abs(w[4]) < 1e5
end

local function bossValid(boss)
    return type(boss) == "table"
        and isCount(boss.index) and boss.index >= 1 and boss.index <= #ns.Bosses
        and isAmount(boss.maxHp) and boss.maxHp > 0
        and isAmount(boss.hp) and boss.hp <= boss.maxHp
end

-- Returns `db` repaired in place (or a fresh table if db isn't a table). Anything missing
-- or invalid is reset to a safe default; unknown upgrade ids are kept for forward compat.
function Save.Load(db, rng)
    if type(db) ~= "table" then db = {} end
    db.version = Save.VERSION
    db.rally = nil -- the Rallying Cry bonus never survives a reload or logout
    if not isAmount(db.gold) then db.gold = 0 end
    if not isCount(db.kills) then db.kills = 0 end
    if not isAmount(db.respawn) then db.respawn = 0 end
    db.respawn = math.min(db.respawn, ns.Config.respawnSeconds)
    if not windowValid(db.window) then db.window = nil end

    if type(db.owned) ~= "table" then db.owned = {} end
    for id, count in pairs(db.owned) do
        if not isCount(count) then db.owned[id] = nil end
    end

    -- Bought Enhancements: { [id] = true }. Unknown ids are kept (and ignored by the game).
    if type(db.enhancements) ~= "table" then db.enhancements = {} end
    for id, bought in pairs(db.enhancements) do
        if bought ~= true then db.enhancements[id] = nil end
    end

    -- Upgrades the player has noticed ("New!" cleared). Saves from before this existed (and
    -- new games) count everything currently visible as seen.
    if type(db.seen) ~= "table" then
        db.seen = {}
        for _, u in ipairs(ns.Upgrades) do
            if ns.Game.IsUpgradeVisible(db, u.id) then db.seen[u.id] = true end
        end
    end
    for id, v in pairs(db.seen) do
        if v ~= true then db.seen[id] = nil end
    end

    -- XP is lifetime gold. Saves from before XP existed get gold + everything spent.
    if not isAmount(db.xp) then
        local migrated = db.gold + ns.Game.TotalSpent(db)
        db.xp = isAmount(migrated) and migrated or db.gold
    end

    -- Leveling Up: times leveled up and the total permanent bonus (0.07 = +7%).
    if not isCount(db.level) then db.level = 0 end
    if not isAmount(db.levelBonus) then db.levelBonus = 0 end

    if not bossValid(db.boss) then
        db.boss = nil
        ns.Game.SpawnBoss(db, rng)
    end
    return db
end

-- Wipes all progress in place (the table stays the same, so live references remain valid)
-- and keeps only the window position. Returns the fresh state.
function Save.Reset(db, rng)
    local window = db.window
    for k in pairs(db) do db[k] = nil end
    db.window = window
    return Save.Load(db, rng)
end

-- Leveling Up: a Reset that keeps (and raises) the level and its bonus. Returns the bonus
-- gained, or nil (changing nothing) if Leveling Up isn't available yet.
function Save.LevelUp(db, rng)
    if not ns.Game.CanLevelUp(db) then return nil end
    local gain = ns.Game.LevelUpGain(db)
    local level, bonus = db.level or 0, ns.Game.LevelBonus(db)
    Save.Reset(db, rng)
    db.level = level + 1
    db.levelBonus = bonus + gain
    return gain
end

-- Credits Raider and Squire progress for the time since the last logout (capped). Returns the report
-- { seconds, kills, gold } and stores it in state.away, or nil if there's nothing to credit.
function Save.OfflineCredit(state, now, rng)
    if not isAmount(state.lastSeen) or not isAmount(now) or now <= state.lastSeen then return nil end
    if ns.Game.PassiveDps(state) <= 0 then return nil end

    local seconds = math.min(now - state.lastSeen, ns.Config.offlineCapSeconds)
    local r = ns.Game.Advance(state, seconds, rng, true)
    local report = { seconds = seconds, kills = r.kills, gold = r.gold }
    state.away = report
    return report
end
