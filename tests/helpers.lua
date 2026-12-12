-- Shared test helpers: load addon files into a namespace outside WoW, build states.
local H = {}

H.PURE = { "Config", "Upgrades", "Enhancements", "Bosses", "Format", "Game", "Save" }

-- Loads IdleWoW/<name>.lua for each name into one fresh namespace, the way the WoW
-- client does (`...` = addonName, ns). Files that don't exist yet are skipped.
function H.loadAddon(files)
    local ns = {}
    for _, name in ipairs(files) do
        local path = "IdleWoW/" .. name .. ".lua"
        local f = io.open(path, "r")
        if f then
            f:close()
            assert(loadfile(path))("IdleWoW", ns)
        end
    end
    return ns
end

-- A fresh state matching the saved-data shape, with `overrides` shallow-merged in.
function H.newState(ns, overrides)
    local hp = ns.Config.bossBaseHp
    local s = {
        version = 1,
        gold = 0,
        xp = 0,
        kills = 0,
        owned = {},
        enhancements = {},
        seen = { gear = true },
        boss = { index = 1, hp = hp, maxHp = hp },
        respawn = 0,
    }
    for k, v in pairs(overrides or {}) do s[k] = v end
    return s
end

return H
