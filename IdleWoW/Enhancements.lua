-- Enhancement definitions: data only. One-time, expensive purchases attached to a parent
-- upgrade. Hidden until the player owns `requires` of the parent. Add one by adding an entry;
-- any number may share a parent.
--
-- effects (added up over all bought Enhancements):
--   critChance = c                 +c click crit chance (total capped at 1)
--   critDamage = m                 +m crit damage multiplier (crits need a total > 0)
--   parentEffectMult = { key = m } multiplies the parent's per-copy effect `key` by m
--   parentEffectAdd  = { key = a } adds a to the parent's per-copy effect `key`
-- per-copy value = (base + sum of adds) * product of mults
local ADDON, ns = ...

ns.Enhancements = {
    {
        id = "crusader",
        parent = "gear",
        name = "Crusader Enchant",
        icon = "Interface\\Icons\\Spell_Holy_CrusaderStrike",
        requires = 10,
        cost = 2500,
        description = "10% chance to crit for 10x damage",
        effects = { critChance = 0.10, critDamage = 10 },
    },
    {
        id = "raidleader",
        parent = "raider",
        name = "Raid Leader",
        icon = "Interface\\Icons\\Ability_Warrior_BattleShout",
        requires = 10,
        cost = 5000,
        description = "Raiders deal double damage",
        effects = { parentEffectMult = { raiderDps = 2 } },
    },
    {
        id = "greaterblessings",
        parent = "buff",
        name = "Greater Blessings",
        icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofWisdom",
        requires = 5,
        cost = 25000,
        description = "Each Buff gives x1.15 instead of x1.10",
        effects = { parentEffectAdd = { allDamageMult = 0.05 } },
    },
}
