-- Every tuning number in one place. Balance changes happen here, not in game code.
local ADDON, ns = ...

ns.Config = {
    -- Damage
    baseClickDamage = 1,        -- click damage before Gear and Buffs

    -- Bosses: maxHP = bossBaseHp * (1 + kills) ^ bossHpExponent
    bossBaseHp = 60,
    bossHpExponent = 1.5,
    killBonusFraction = 0.25,   -- gold bonus on a kill, as a fraction of the boss's max HP
    respawnSeconds = 1.2,       -- death pause before the next boss appears

    -- Offline progress
    offlineCapSeconds = 8 * 3600,
    maxKillsPerAdvance = 100000, -- safety cap for one Game.Advance call

    -- Rallying Cry: a pop-up icon on the boss stage; clicking it multiplies gold income.
    rallyMinInterval = 30,       -- seconds (window open) between appearances: random in [min, max]
    rallyMaxInterval = 90,
    rallyIconSeconds = 5,        -- how long the icon stays up
    rallyDuration = 10,          -- how long the gold bonus lasts
    rallyGoldMultiplier = 2,
    rallyIcon = 134153,          -- Rallying Cry of the Dragonslayer

    -- Display
    defaultFacing = 20,          -- boss model rotation in degrees, unless a boss sets its own
    raiderFloaterInterval = 1.0, -- Raider damage is grouped into one floating number this often
}
