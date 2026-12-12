-- Upgrade definitions: data only. Add an upgrade by adding an entry.
--
-- effects (per copy owned):
--   clickFlat     = n   adds n click damage
--   raiderDps     = n   adds n Raider damage per second
--   allDamageMult = m   multiplies all damage by m (compounds per copy)
-- currentStat (optional) shows a live value after the name and in the tooltip:
--   "multiplier"   the current all-damage multiplier, e.g. "Buff (now x1.33)"
--   "clickDamage"  the current damage per click, e.g. "Gear (now 24)"
--   "raiderDps"    the current Raider damage per second, e.g. "Raider (now 36/s)"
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
}
