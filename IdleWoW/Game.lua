-- Game rules. Pure Lua, no WoW API: everything takes the state table and returns values.
-- State shape: see docs/superpowers/plans/2026-12-12-idlewow.md ("State shape").
local ADDON, ns = ...

local Game = {}
ns.Game = Game

local function owned(state, id)
    return state.owned[id] or 0
end

-- Sum of an additive effect over everything owned. Unknown ids in state.owned are ignored
-- because we only walk the known upgrade list.
local function sumEffect(state, key)
    local total = 0
    for _, u in ipairs(ns.Upgrades) do
        local per = u.effects[key]
        if per then total = total + per * owned(state, u.id) end
    end
    return total
end

function Game.Multiplier(state)
    local m = 1
    for _, u in ipairs(ns.Upgrades) do
        local per = u.effects.allDamageMult
        if per then m = m * per ^ owned(state, u.id) end
    end
    return m
end

function Game.ClickDamage(state)
    return (ns.Config.baseClickDamage + sumEffect(state, "clickFlat")) * Game.Multiplier(state)
end

function Game.RaiderDps(state)
    return sumEffect(state, "raiderDps") * Game.Multiplier(state)
end

function Game.BossMaxHp(kills)
    return ns.Config.bossBaseHp * (1 + kills) ^ ns.Config.bossHpExponent
end

function Game.UpgradeById(id)
    for _, u in ipairs(ns.Upgrades) do
        if u.id == id then return u end
    end
end

function Game.UpgradeCost(state, id)
    local u = Game.UpgradeById(id)
    if not u then return math.huge end
    return u.baseCost * u.growth ^ owned(state, id)
end

function Game.CanAfford(state, id)
    return Game.UpgradeById(id) ~= nil and state.gold >= Game.UpgradeCost(state, id)
end

function Game.Buy(state, id)
    if not Game.CanAfford(state, id) then return false end
    state.gold = state.gold - Game.UpgradeCost(state, id)
    state.owned[id] = owned(state, id) + 1
    return true
end
