-- Wiring: saved data, offline credit, the always-running game loop, slash command.
local ADDON, ns = ...

local Game, Save, UI, Format = ns.Game, ns.Save, ns.UI, ns.Format

local PREFIX = "|cffffd100IdleWoW:|r "
local REFRESH_INTERVAL = 0.1 -- window text refreshes at most 10 times per second

local state -- IdleWoWDB once loaded
local refreshTimer = 0

local function toggleWindow()
    if state then UI.Toggle() end
end

local handlers = {
    onBossClick = function()
        local dealt, killed = Game.Click(state)
        if dealt > 0 then
            UI.ShowHit(dealt, killed)
            UI.Refresh()
        end
    end,
    onBuy = function(id)
        if Game.Buy(state, id) then UI.Refresh() end
    end,
}

local function reportAway(report)
    local h = math.floor(report.seconds / 3600)
    local m = math.floor((report.seconds % 3600) / 60)
    print(PREFIX .. ("While you were away (%dh %dm): %s kills, %s gold."):format(
        h, m, Format.Short(report.kills), Format.Short(report.gold)))
end

local core = CreateFrame("Frame")
core:RegisterEvent("ADDON_LOADED")
core:RegisterEvent("PLAYER_LOGOUT")

core:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        self:UnregisterEvent("ADDON_LOADED")
        IdleWoWDB = Save.Load(IdleWoWDB)
        state = IdleWoWDB
        local report = Save.OfflineCredit(state, time())
        UI.Create(state, handlers)
        if report then
            reportAway(report)
            UI.ShowAway(report)
        end
    elseif event == "PLAYER_LOGOUT" and state then
        state.lastSeen = time()
    end
end)

-- The game runs every frame whether or not the window is open; drawing only when open.
core:SetScript("OnUpdate", function(_, dt)
    if not state then return end
    local r = Game.Advance(state, dt)
    UI.AddRaiderDamage(r.dealt)
    if r.kills > 0 and state.respawn > 0 then UI.ShowDeath() end
    if r.spawned then UI.ShowSpawn() end

    if UI.IsShown() then
        UI.Update(dt)
        refreshTimer = refreshTimer + dt
        if refreshTimer >= REFRESH_INTERVAL then
            refreshTimer = 0
            UI.Refresh()
        end
    end
end)

SLASH_IDLEWOW1 = "/idlewow"
SLASH_IDLEWOW2 = "/iw"
SlashCmdList.IDLEWOW = toggleWindow

function IdleWoW_OnAddonCompartmentClick()
    toggleWindow()
end
