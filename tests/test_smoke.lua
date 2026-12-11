-- Smoke tests: load the WoW-facing files against a stubbed API and drive them, to catch
-- runtime errors (typos, nil calls) before the code reaches the game.
local H = dofile("tests/helpers.lua")
local Stub = dofile("tests/wow_stub.lua")

local function loadWithUI()
    Stub.install()
    local files = {}
    for _, f in ipairs(H.PURE) do files[#files + 1] = f end
    files[#files + 1] = "UI"
    return H.loadAddon(files)
end

test("ui_builds_and_updates", function()
    local ns = loadWithUI()
    truthy(ns.UI, "ns.UI exists")
    local state = H.newState(ns, { owned = { gear = 1 }, gold = 100 })
    local calls = { click = 0, buy = {} }
    ns.UI.Create(state, {
        onBossClick = function() calls.click = calls.click + 1 end,
        onBuy = function(id) calls.buy[#calls.buy + 1] = id end,
    })

    ns.UI.Toggle()
    truthy(ns.UI.IsShown(), "window shown after toggle")
    ns.UI.Refresh()
    ns.UI.ShowHit(5, false)
    ns.UI.ShowHit(5, true)
    ns.UI.AddRaiderDamage(3)
    ns.UI.ShowSpawn()
    ns.UI.ShowAway({ seconds = 60, kills = 1, gold = 10 })
    for _ = 1, 120 do ns.UI.Update(1 / 60) end

    local model = Stub.framesOfKind("PlayerModel")[1]
    truthy(model, "a PlayerModel was created")
    Stub.fire(model, "OnMouseDown", "LeftButton")
    eq(calls.click, 1)

    local rows = {}
    for _, b in ipairs(Stub.framesOfKind("Button")) do
        if b._scripts.OnClick then rows[#rows + 1] = b end
    end
    eq(#rows, #ns.Upgrades, "one clickable row per upgrade")
    Stub.fire(rows[1], "OnClick", "LeftButton")
    eq(calls.buy[1], "gear")

    ns.UI.Toggle()
    eq(ns.UI.IsShown(), false)
end)

test("core_full_session", function()
    Stub.install()
    Stub.now = 3600
    IdleWoWDB = { lastSeen = 0, owned = { raider = 5 } }
    local files = {}
    for _, f in ipairs(H.PURE) do files[#files + 1] = f end
    files[#files + 1] = "UI"
    files[#files + 1] = "Core"
    H.loadAddon(files)

    local core
    for _, f in ipairs(Stub.frames) do
        if f._scripts.OnEvent then core = f end
    end
    truthy(core, "Core registered an event frame")
    Stub.fire(core, "OnUpdate", 1 / 60) -- before load: must not error
    Stub.fire(core, "OnEvent", "ADDON_LOADED", "SomeOtherAddon")
    Stub.fire(core, "OnEvent", "ADDON_LOADED", "IdleWoW")
    eq(IdleWoWDB.version, 1)
    truthy(IdleWoWDB.away, "offline report stored")
    eq(IdleWoWDB.away.seconds, 3600)

    SlashCmdList.IDLEWOW("")
    truthy(IdleWoWFrame:IsShown(), "slash command opened the window")
    local model = Stub.framesOfKind("PlayerModel")[1]
    for _ = 1, 3 do Stub.fire(model, "OnMouseDown", "LeftButton") end
    for _ = 1, 600 do Stub.fire(core, "OnUpdate", 1 / 60) end
    truthy(IdleWoWDB.gold > 0, "gold earned")
    truthy(IdleWoWDB.kills >= 1, "kills happened")

    IdleWoW_OnAddonCompartmentClick()
    eq(IdleWoWFrame:IsShown(), false)

    Stub.fire(core, "OnEvent", "PLAYER_LOGOUT")
    eq(IdleWoWDB.lastSeen, 3600)
end)
