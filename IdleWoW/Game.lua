-- Game rules. Pure Lua, no WoW API: everything takes the state table and returns values.
-- State shape: see docs/superpowers/plans/2026-12-12-idlewow.md ("State shape").
local ADDON, ns = ...

local Game = {}
ns.Game = Game

local function owned(state, id)
    return state.owned[id] or 0
end

-- Enhancements -----------------------------------------------------------------

local function enhancements()
    return ns.Enhancements or {}
end

function Game.EnhancementById(id)
    for _, e in ipairs(enhancements()) do
        if e.id == id then return e end
    end
end

function Game.HasEnhancement(state, id)
    return state.enhancements ~= nil and state.enhancements[id] == true
end

-- An upgrade's per-copy value for effect `key`, boosted by bought Enhancements on it:
-- (base + sum of parentEffectAdd) * product of parentEffectMult. nil if it has no such effect.
function Game.EffectValue(state, upgrade, key)
    local base = upgrade.effects[key]
    if base == nil then return nil end
    local add, mult = 0, 1
    for _, e in ipairs(enhancements()) do
        if e.parent == upgrade.id and Game.HasEnhancement(state, e.id) then
            local a, m = e.effects.parentEffectAdd, e.effects.parentEffectMult
            if a and a[key] then add = add + a[key] end
            if m and m[key] then mult = mult * m[key] end
        end
    end
    return (base + add) * mult
end

local function sumBoughtEffect(state, key)
    local total = 0
    for _, e in ipairs(enhancements()) do
        if Game.HasEnhancement(state, e.id) and e.effects[key] then total = total + e.effects[key] end
    end
    return total
end

-- Unlocked (owns enough of the parent) and not bought yet. Locked ones are never shown.
function Game.IsEnhancementVisible(state, id)
    local e = Game.EnhancementById(id)
    if not e or Game.HasEnhancement(state, id) then return false end
    return (state.owned[e.parent] or 0) >= e.requires
end

function Game.VisibleEnhancements(state, parentId)
    local out = {}
    for _, e in ipairs(enhancements()) do
        if e.parent == parentId and Game.IsEnhancementVisible(state, e.id) then out[#out + 1] = e end
    end
    return out
end

-- One-time purchase. Spends gold only; XP is lifetime earnings and never changes here.
function Game.BuyEnhancement(state, id)
    local e = Game.EnhancementById(id)
    if not e or not Game.IsEnhancementVisible(state, id) or state.gold < e.cost then return false end
    state.gold = state.gold - e.cost
    state.enhancements[id] = true
    return true
end

function Game.CritChance(state)
    return math.min(1, sumBoughtEffect(state, "critChance"))
end

function Game.CritDamage(state)
    return sumBoughtEffect(state, "critDamage")
end

-- Upgrade effects ----------------------------------------------------------------

-- Sum of an additive effect over everything owned. Unknown ids in state.owned are ignored
-- because we only walk the known upgrade list.
local function sumEffect(state, key)
    local total = 0
    for _, u in ipairs(ns.Upgrades) do
        local per = Game.EffectValue(state, u, key)
        if per then total = total + per * owned(state, u.id) end
    end
    return total
end

function Game.Multiplier(state)
    local m = 1
    for _, u in ipairs(ns.Upgrades) do
        local per = Game.EffectValue(state, u, "allDamageMult")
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

-- Squires swing for click damage on their own: clicks per second times the average click,
-- crits folded in. Click damage already carries the all-damage multiplier.
function Game.SquireDps(state)
    local clicks = sumEffect(state, "squireClicks")
    if clicks <= 0 then return 0 end
    local critFactor = 1
    local chance, critDamage = Game.CritChance(state), Game.CritDamage(state)
    if chance > 0 and critDamage > 0 then critFactor = 1 + chance * (critDamage - 1) end
    return clicks * Game.ClickDamage(state) * critFactor
end

-- Damage per second that needs no clicking: Raiders plus Squires.
function Game.PassiveDps(state)
    return Game.RaiderDps(state) + Game.SquireDps(state)
end

-- Gold bonus on a kill, as a fraction of the boss's max HP: the base plus Loot Council.
function Game.KillBonusFraction(state)
    return ns.Config.killBonusFraction + sumEffect(state, "killBonus")
end

function Game.BossMaxHp(kills)
    return ns.Config.bossBaseHp * (1 + kills) ^ ns.Config.bossHpExponent
end

function Game.UpgradeById(id)
    for _, u in ipairs(ns.Upgrades) do
        if u.id == id then return u end
    end
end

-- Hidden until its unlock condition is met; always visible once owned (so old saves never
-- hide what the player has). Owned counts never drop, so it never disappears again.
function Game.IsUpgradeVisible(state, id)
    local u = Game.UpgradeById(id)
    if not u then return false end
    if owned(state, id) > 0 or not u.unlock then return true end
    return owned(state, u.unlock.id) >= u.unlock.count
end

-- Visible but not yet hovered or bought: shows the "New!" marker.
function Game.IsUpgradeNew(state, id)
    return Game.IsUpgradeVisible(state, id) and not (state.seen and state.seen[id])
end

function Game.MarkSeen(state, id)
    state.seen = state.seen or {}
    state.seen[id] = true
end

function Game.UpgradeCost(state, id)
    local u = Game.UpgradeById(id)
    if not u then return math.huge end
    return u.baseCost * u.growth ^ owned(state, id)
end

function Game.CanAfford(state, id)
    return Game.IsUpgradeVisible(state, id) and state.gold >= Game.UpgradeCost(state, id)
end

-- Gold ever paid for upgrades: the sum of baseCost * growth^n for n = 0 .. owned-1.
function Game.TotalSpent(state)
    local total = 0
    for _, u in ipairs(ns.Upgrades) do
        local n = owned(state, u.id)
        if n > 0 then total = total + u.baseCost * (u.growth ^ n - 1) / (u.growth - 1) end
    end
    return total
end

function Game.Buy(state, id)
    if not Game.CanAfford(state, id) then return false end
    state.gold = state.gold - Game.UpgradeCost(state, id)
    state.owned[id] = owned(state, id) + 1
    return true
end

-- Combat ---------------------------------------------------------------------

local EPSILON = 1e-9 -- floating-point slack for "HP reached zero" / "timer ran out"

-- Picks a random boss other than the current one and gives it full HP for the kill count.
-- rng(n) returns an integer in 1..n (defaults to math.random).
function Game.SpawnBoss(state, rng)
    rng = rng or math.random
    local count = #ns.Bosses
    local current = state.boss and state.boss.index or 0
    local index
    if count <= 1 then
        index = 1
    elseif current >= 1 and current <= count then
        index = rng(count - 1)
        if index >= current then index = index + 1 end
    else
        index = rng(count)
    end
    local maxHp = Game.BossMaxHp(state.kills)
    state.boss = { index = index, hp = maxHp, maxHp = maxHp }
    state.respawn = 0
end

-- Leveling Up -------------------------------------------------------------------

-- The permanent gold and XP bonus from all Level Ups so far (0.07 = +7%).
function Game.LevelBonus(state)
    return state.levelBonus or 0
end

function Game.CanLevelUp(state)
    return state.xp >= ns.Config.levelUpXp
end

-- What Leveling Up now would add: levelUpStep per full levelUpXp XP (no partial credit).
function Game.LevelUpGain(state)
    return math.floor(state.xp / ns.Config.levelUpXp) * ns.Config.levelUpStep
end

-- The XP at which the gain next goes up by one step.
function Game.NextLevelUpXp(state)
    local step = ns.Config.levelUpXp
    return (math.floor(state.xp / step) + 1) * step
end

-- Gold and XP income multiplier: the Level Up bonus, times Rallying Cry while state.rally
-- (seconds left) is running. Damage is never multiplied.
function Game.GoldMultiplier(state)
    local rally = (state.rally and state.rally > 0) and ns.Config.rallyGoldMultiplier or 1
    return (1 + Game.LevelBonus(state)) * rally
end

-- Rallying Cry: starts the bonus, or restarts it at full length if it's already running
-- (no stacking).
function Game.ActivateRally(state)
    state.rally = ns.Config.rallyDuration
end

function Game.TickRally(state, dt)
    if not state.rally then return end
    state.rally = state.rally - dt
    if state.rally <= 0 then state.rally = nil end
end

-- Everything earned goes to both gold (spendable) and XP (lifetime total, never spent).
local function earn(state, amount)
    amount = amount * Game.GoldMultiplier(state)
    state.gold = state.gold + amount
    state.xp = state.xp + amount
end

-- The one place damage is applied. Returns dealt, killed.
local function dealDamage(state, amount)
    local boss = state.boss
    local dealt = math.min(amount, boss.hp)
    earn(state, dealt)
    boss.hp = boss.hp - dealt
    if boss.hp > EPSILON then return dealt, false end

    boss.hp = 0
    earn(state, Game.KillBonusFraction(state) * boss.maxHp)
    state.kills = state.kills + 1
    state.respawn = ns.Config.respawnSeconds
    return dealt, true
end

local function bossAlive(state)
    return state.respawn <= 0 and state.boss.hp > 0
end

-- A click. Does nothing while the boss is dying (respawn pause). Returns dealt, killed, crit.
-- roll() returns a number in [0, 1) and is only consulted when a crit is possible.
function Game.Click(state, roll)
    if not bossAlive(state) then return 0, false, false end
    local amount, crit = Game.ClickDamage(state), false
    local chance, critDamage = Game.CritChance(state), Game.CritDamage(state)
    if chance > 0 and critDamage > 0 then
        roll = roll or math.random
        if roll() < chance then
            amount, crit = amount * critDamage, true
        end
    end
    local dealt, killed = dealDamage(state, amount)
    return dealt, killed, crit
end

-- Runs `seconds` of game time: Raider damage, kills and respawn pauses, any number of
-- them, so a long frame gap or offline time behaves the same as many small steps.
-- ignoreRespawn = true spawns the next boss instantly (used for offline credit).
-- Damage per second is Raiders plus Squires.
-- Returns { dealt, squireDealt, kills, gold, spawned }; squireDealt is the Squire part of dealt.
function Game.Advance(state, seconds, rng, ignoreRespawn)
    local result = { dealt = 0, squireDealt = 0, kills = 0, gold = 0, spawned = false }
    local goldBefore = state.gold
    local raiderDps, squireDps = Game.RaiderDps(state), Game.SquireDps(state)
    local dps = raiderDps + squireDps
    local remaining = seconds

    while remaining > 0 do
        if state.respawn > 0 or state.boss.hp <= 0 then
            if ignoreRespawn or state.respawn <= 0 then
                state.respawn = 0
            else
                local step = math.min(state.respawn, remaining)
                state.respawn = state.respawn - step
                remaining = remaining - step
            end
            if state.respawn <= EPSILON then
                Game.SpawnBoss(state, rng)
                result.spawned = true
            end
        elseif dps <= 0 then
            break
        else
            local timeToKill = state.boss.hp / dps
            if timeToKill <= remaining then
                local dealt = dealDamage(state, state.boss.hp)
                result.dealt = result.dealt + dealt
                result.kills = result.kills + 1
                remaining = remaining - timeToKill
                if ignoreRespawn then
                    Game.SpawnBoss(state, rng)
                    result.spawned = true
                end
                if result.kills >= ns.Config.maxKillsPerAdvance then break end
            else
                local dealt, killed = dealDamage(state, dps * remaining)
                result.dealt = result.dealt + dealt
                if killed then
                    result.kills = result.kills + 1
                    if ignoreRespawn then
                        Game.SpawnBoss(state, rng)
                        result.spawned = true
                    end
                end
                remaining = 0
            end
        end
    end

    result.gold = state.gold - goldBefore
    -- Exact when only one source deals damage, so no float leftover is shown as the other's.
    if raiderDps <= 0 then
        result.squireDealt = result.dealt
    elseif squireDps > 0 then
        result.squireDealt = result.dealt * squireDps / dps
    end
    return result
end
