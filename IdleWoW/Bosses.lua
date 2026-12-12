-- Boss definitions: data only. Add a boss by adding an entry.
--   name         shown under the HP bar
--   npc          creature ID, loaded with PlayerModel:SetCreature
--   noDeathAnim  true if the model has no death animation (it fades out instead)
--   zoom         optional camera distance (default 1): above 1 pulls back for huge models,
--                below 1 moves closer for models that look small
--   lift         optional vertical position (default 0): positive raises the model
--   facing       optional starting rotation in degrees (default Config.defaultFacing = 20;
--                0 faces the camera, positive and negative values turn opposite ways)
-- Find good values in game with: /iw tune zoom|lift|facing <number>
-- All of these were verified to load on WoW Forever with the IdleWoW_Probe test addon.
-- Removed: Hakkar (14834), whose model shows up broken in the game window.
local ADDON, ns = ...

ns.Bosses = {
    { name = "Lucifron", npc = 12118 },
    { name = "Magmadar", npc = 11982 },
    { name = "Garr", npc = 12057 },
    { name = "Baron Geddon", npc = 12056 },
    { name = "Golemagg the Incinerator", npc = 11988 },
    { name = "Majordomo Executus", npc = 12018 },
    { name = "Ragnaros", npc = 11502, zoom = 1.01 },
    { name = "Onyxia", npc = 10184 },
    { name = "Razorgore the Untamed", npc = 12435 },
    { name = "Vaelastrasz the Corrupt", npc = 13020 },
    { name = "Chromaggus", npc = 14020 },
    { name = "Nefarian", npc = 11583, zoom = 0.7, lift = 3, facing = 0 },
    { name = "Princess Huhuran", npc = 15509 },
    { name = "C'Thun", npc = 15727, noDeathAnim = true, zoom = 2.2 },
    { name = "Patchwerk", npc = 16028 },
    { name = "Loatheb", npc = 16011 },
    { name = "Kel'Thuzad", npc = 15990 },
}
