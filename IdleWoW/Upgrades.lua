-- Upgrade definitions: data only. Add an upgrade by adding an entry.
--
-- effects (per copy owned):
--   clickFlat     = n   adds n click damage
--   raiderDps     = n   adds n Raider damage per second
--   allDamageMult = m   multiplies all damage by m (compounds per copy)
--   squireClicks  = n   n automatic clicks per second: damage per second of n * click damage,
--                       crits averaged in (Game.SquireDps)
--   killBonus     = f   adds f to the kill bonus (a fraction of the boss's max HP, paid as gold)
-- currentStat (optional) shows a live value after the name and in the tooltip:
--   "multiplier"   the current all-damage multiplier, e.g. "Buff (now x1.33)"
--   "clickDamage"  the current damage per click, e.g. "Gear (now 24)"
--   "raiderDps"    the current Raider damage per second, e.g. "Raider (now 36/s)"
--   "squireDps"    the current Squire damage per second, e.g. "Squire (now 12/s)"
--   "killBonus"    the current total kill bonus, e.g. "Loot Council (now 40%)"
-- unlock (optional) = { id = "<upgrade id>", count = N }: hidden until you own N of that
--   upgrade (or own one of this upgrade). Without it the upgrade is always visible.
-- cost = baseCost * growth ^ owned
local ADDON, ns = ...

ns.Upgrades = {
    {
        id = "gear",
        name = "Gear",
        icon = "Interface\\Icons\\INV_Sword_04",
        baseCost = 15,
        growth = 1.15,
        effects = { clickFlat = 1 },
        description = "+1 click damage",
        currentStat = "clickDamage",
    },
    {
        id = "raider",
        name = "Raider",
        unlock = { id = "gear", count = 10 },
        icon = "Interface\\Icons\\INV_Misc_GroupNeedMore",
        baseCost = 50,
        growth = 1.15,
        effects = { raiderDps = 1 },
        description = "+1 damage per second",
        currentStat = "raiderDps",
    },
    {
        id = "buff",
        name = "Buff",
        unlock = { id = "raider", count = 10 },
        icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings",
        baseCost = 500,
        growth = 1.5,
        effects = { allDamageMult = 1.10 },
        description = "x1.10 all damage",
        currentStat = "multiplier",
    },
    {
        id = "squire",
        name = "Squire",
        unlock = { id = "gear", count = 25 },
        icon = "Interface\\Icons\\Ability_Parry",
        baseCost = 1000,
        growth = 1.15,
        effects = { squireClicks = 0.5 },
        description = "+0.5 automatic clicks per second",
        currentStat = "squireDps",
    },
    {
        id = "lootcouncil",
        name = "Loot Council",
        unlock = { id = "raider", count = 25 },
        icon = "Interface\\Icons\\INV_Misc_Coin_02",
        baseCost = 5000,
        growth = 1.2,
        effects = { killBonus = 0.05 },
        description = "+5% boss HP as kill gold",
        currentStat = "killBonus",
    },
    {
        id = "tierset",
        name = "Tier Set",
        unlock = { id = "buff", count = 10 },
        icon = "Interface\\Icons\\INV_Chest_Plate06",
        baseCost = 20000,
        growth = 1.15,
        effects = { clickFlat = 25 },
        description = "+25 click damage",
        currentStat = "clickDamage",
    },
    {
        id = "raidgroup",
        name = "Raid Group",
        unlock = { id = "tierset", count = 10 },
        icon = "Interface\\Icons\\INV_Misc_GroupLooking",
        baseCost = 100000,
        growth = 1.15,
        effects = { raiderDps = 40 },
        description = "+40 damage per second",
        currentStat = "raiderDps",
    },
    {
        id = "worldbuff",
        name = "World Buff",
        unlock = { id = "raidgroup", count = 10 },
        icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
        baseCost = 1000000,
        growth = 1.5,
        effects = { allDamageMult = 1.25 },
        description = "x1.25 all damage",
        currentStat = "multiplier",
    },
    {
        id = "legendary",
        name = "Legendary",
        unlock = { id = "worldbuff", count = 5 },
        icon = "Interface\\Icons\\INV_Sword_39",
        baseCost = 5000000,
        growth = 1.15,
        effects = { clickFlat = 500 },
        description = "+500 click damage",
        currentStat = "clickDamage",
    },
    {
        id = "guild",
        name = "Guild",
        unlock = { id = "legendary", count = 10 },
        icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01",
        baseCost = 25000000,
        growth = 1.15,
        effects = { raiderDps = 1000 },
        description = "+1000 damage per second",
        currentStat = "raiderDps",
    },
}
