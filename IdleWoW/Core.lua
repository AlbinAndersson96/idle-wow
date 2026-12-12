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
        local dealt, killed, crit = Game.Click(state)
        if dealt > 0 then
            UI.ShowHit(dealt, killed, crit)
            UI.Refresh()
        end
    end,
    onBuy = function(id)
        if Game.Buy(state, id) then
            Game.MarkSeen(state, id)
            UI.Refresh()
        end
    end,
    onRallyClick = function()
        Game.ActivateRally(state)
        UI.Refresh()
    end,
    onResetRequest = function()
        StaticPopup_Show("IDLEWOW_RESET")
    end,
    onLevelUpRequest = function()
        if Game.CanLevelUp(state) then
            StaticPopup_Show("IDLEWOW_LEVELUP", Format.Percent(Game.LevelUpGain(state)))
        end
    end,
    onSeen = function(id)
        Game.MarkSeen(state, id)
        UI.Refresh()
    end,
    onBuyEnhancement = function(id)
        if Game.BuyEnhancement(state, id) then UI.Refresh() end
    end,
}

local function reportAway(report)
    local h = math.floor(report.seconds / 3600)
    local m = math.floor((report.seconds % 3600) / 60)
    print(PREFIX .. ("While you were away (%dh %dm): %s kills, %s gold."):format(
        h, m, Format.Short(report.kills), Format.Short(report.gold)))
end

StaticPopupDialogs["IDLEWOW_RESET"] = {
    text = "Reset all IdleWoW progress?\nGold, XP, upgrades, Enhancements and levels will be lost.",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        if not state then return end
        Save.Reset(state)
        UI.AfterReset()
        print(PREFIX .. "progress reset.")
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["IDLEWOW_LEVELUP"] = {
    text = "Level Up for a permanent +%s gold and XP?\nGold, XP, upgrades, Enhancements and kills will be reset.",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        if not state then return end
        local gain = Save.LevelUp(state)
        if not gain then return end -- no longer available (e.g. reset while the popup was open)
        UI.AfterReset()
        print(PREFIX .. ("Level %d! Gold and XP gains are now +%s."):format(
            state.level, Format.Percent(Game.LevelBonus(state))))
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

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
    Game.TickRally(state, dt)
    UI.AddRaiderDamage(r.dealt - r.squireDealt)
    UI.AddSquireDamage(r.squireDealt)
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
SlashCmdList.IDLEWOW = function(msg)
    msg = (msg or ""):lower()
    if msg:match("^%s*reset%s*$") then
        StaticPopup_Show("IDLEWOW_RESET")
        return
    end
    if msg:match("^%s*levelup%s*$") then
        if not state then return end
        if Game.CanLevelUp(state) then
            handlers.onLevelUpRequest()
        else
            print(PREFIX .. ("Leveling Up unlocks at %s XP."):format(Format.Short(ns.Config.levelUpXp)))
        end
        return
    end
    if msg:match("^%s*tune") then
        local field, value = msg:match("^%s*tune%s+(%S+)%s+(%S+)")
        value = tonumber(value)
        if state and (field == "zoom" or field == "lift" or field == "facing") and value then
            local name, zoom, lift, facing = UI.Tune(field, value)
            print(PREFIX .. ("%s: zoom = %g, lift = %g, facing = %g  (copy into Bosses.lua)"):format(
                name, zoom, lift, facing))
        else
            print(PREFIX .. "usage: /iw tune zoom|lift|facing <number>")
        end
        return
    end
    toggleWindow()
end

function IdleWoW_OnAddonCompartmentClick()
    toggleWindow()
end
