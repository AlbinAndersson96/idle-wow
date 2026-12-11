-- IdleWoW Probe: verifies the drawing, input, timing and persistence features
-- an idle/clicker game addon needs. Open with /iwp. See README.md for the checklist.

local ADDON = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local PREFIX = "|cffffd100IdleWoW Probe:|r "

local OFFLINE_CAP_SECONDS = 8 * 3600
local PASSIVE_GOLD_PER_SECOND = 1

local db -- IdleWoWProbeDB, ready after ADDON_LOADED
local lastClickAt -- GetTime() of the last clicker click (used by the AFK probe)

local function say(msg, ...)
    print(PREFIX .. msg:format(...))
end

local function shortNumber(n)
    if n >= 1e9 then return ("%.2fB"):format(n / 1e9) end
    if n >= 1e6 then return ("%.2fM"):format(n / 1e6) end
    if n >= 1e4 then return ("%.1fK"):format(n / 1e3) end
    return ("%d"):format(n)
end

---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------
local win = CreateFrame("Frame", "IdleWoWProbeFrame", UIParent, "BasicFrameTemplateWithInset")
win:SetSize(620, 430)
win:SetPoint("CENTER")
win:SetFrameStrata("HIGH")
win:SetMovable(true)
win:SetClampedToScreen(true)
win:EnableMouse(true)
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", win.StartMoving)
win:SetScript("OnDragStop", win.StopMovingOrSizing)
win:Hide()
tinsert(UISpecialFrames, win:GetName()) -- Escape closes the window

local title = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
title:SetPoint("TOP", 0, -5)
title:SetText("IdleWoW Probe")

---------------------------------------------------------------------------
-- Clicker (left side): click target, squash feedback, pooled floating text
---------------------------------------------------------------------------
local goldText = win:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
goldText:SetPoint("TOPLEFT", 30, -45)

local rateText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
rateText:SetPoint("TOPLEFT", goldText, "BOTTOMLEFT", 0, -4)

local clicker = CreateFrame("Button", nil, win)
clicker:SetSize(150, 150)
clicker:SetPoint("TOPLEFT", 50, -110)

local clickGlow = clicker:CreateTexture(nil, "BACKGROUND")
clickGlow:SetTexture(MEDIA .. "glow")
clickGlow:SetBlendMode("ADD")
clickGlow:SetVertexColor(1, 0.8, 0.2, 0.8)
clickGlow:SetPoint("CENTER")
clickGlow:SetSize(240, 240)

local clickIcon = clicker:CreateTexture(nil, "ARTWORK")
clickIcon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
clickIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93) -- trim the icon border
clickIcon:SetPoint("CENTER")

local squash = 0 -- 0..1, decays every frame; drives the icon's press animation

local floaters, freeFloaters = {}, {}

local function spawnFloater(text, x, y)
    local fs = tremove(freeFloaters) or clicker:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    fs:SetText(text)
    fs.x, fs.y, fs.age = x, y, 0
    fs:SetAlpha(1)
    fs:SetPoint("CENTER", clicker, "CENTER", x, y)
    fs:Show()
    floaters[#floaters + 1] = fs
end

local function updateFloaters(dt)
    for i = #floaters, 1, -1 do
        local fs = floaters[i]
        fs.age = fs.age + dt
        if fs.age >= 1 then
            fs:Hide()
            floaters[i] = floaters[#floaters]
            floaters[#floaters] = nil
            freeFloaters[#freeFloaters + 1] = fs
        else
            fs.y = fs.y + 60 * dt
            fs:SetAlpha(1 - fs.age)
            fs:SetPoint("CENTER", clicker, "CENTER", fs.x, fs.y)
        end
    end
end

clicker:SetScript("OnMouseDown", function() squash = 1 end)
clicker:SetScript("OnClick", function(self)
    db.gold = db.gold + 1
    db.clicks = db.clicks + 1
    lastClickAt = GetTime()

    -- Spawn the floater where the cursor actually is (tests coordinate conversion).
    local cx, cy = GetCursorPosition()
    local scale = self:GetEffectiveScale()
    local bx, by = self:GetCenter()
    spawnFloater("+1", cx / scale - bx, cy / scale - by)
end)

---------------------------------------------------------------------------
-- Render test viewport (right side), clipped
---------------------------------------------------------------------------
local VIEW_W, VIEW_H = 330, 220
local view = CreateFrame("Frame", nil, win)
view:SetSize(VIEW_W, VIEW_H)
view:SetPoint("TOPRIGHT", -20, -40)
view:SetClipsChildren(true)

-- Scrolling, wrapping tile background (texcoord scrolling with REPEAT wrap mode).
local TILE = 64
local tileBg = view:CreateTexture(nil, "BACKGROUND")
tileBg:SetTexture(MEDIA .. "tile", "REPEAT", "REPEAT")
tileBg:SetAllPoints()
local tileScroll = 0

-- Sprite-sheet animation: 4 frames of 64x64 inside a 256x64 sheet.
local ember = view:CreateTexture(nil, "ARTWORK")
ember:SetTexture(MEDIA .. "ember_sheet")
ember:SetSize(64, 64)
local emberFrame, emberTimer = 0, 0

-- Orbiting, self-rotating icons around the center of the viewport.
local ORBIT_ICONS = {
    "Interface\\Icons\\INV_Sword_04",
    "Interface\\Icons\\INV_Shield_06",
    "Interface\\Icons\\Spell_Fire_FlameBolt",
    "Interface\\Icons\\Spell_Frost_FrostBolt02",
    "Interface\\Icons\\INV_Potion_51",
    "Interface\\Icons\\INV_Misc_Gem_Ruby_01",
}
local orbiters = {}
for i, path in ipairs(ORBIT_ICONS) do
    local t = view:CreateTexture(nil, "ARTWORK")
    t:SetTexture(path)
    t:SetSize(28, 28)
    orbiters[i] = t
end

-- A line between the ember and the first orbiter.
local tether = view:CreateLine(nil, "OVERLAY")
tether:SetThickness(2)
tether:SetColorTexture(0.4, 0.8, 1, 0.9)

-- A box that slides past the viewport edges to check clipping.
local slider = view:CreateTexture(nil, "OVERLAY")
slider:SetColorTexture(0.2, 1, 0.3, 0.8)
slider:SetSize(50, 20)

-- Progress bar built from two color textures.
local barBg = win:CreateTexture(nil, "ARTWORK")
barBg:SetColorTexture(0, 0, 0, 0.6)
barBg:SetSize(VIEW_W, 14)
barBg:SetPoint("TOPLEFT", view, "BOTTOMLEFT", 0, -8)
local barFill = win:CreateTexture(nil, "OVERLAY")
barFill:SetPoint("TOPLEFT", barBg, "TOPLEFT")
barFill:SetHeight(14)
local barLabel = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
barLabel:SetPoint("CENTER", barBg)

---------------------------------------------------------------------------
-- Stress test: N bouncing textures inside the viewport
---------------------------------------------------------------------------
local stress = {} -- active entries {tex, x, y, vx, vy}
local stressPool = {}

local function setStressCount(n)
    while #stress > n do
        local e = tremove(stress)
        e.tex:Hide()
        stressPool[#stressPool + 1] = e
    end
    while #stress < n do
        local e = tremove(stressPool)
        if not e then
            e = { tex = view:CreateTexture(nil, "BORDER") }
            e.tex:SetSize(6, 6)
        end
        e.tex:SetColorTexture(math.random(), math.random(), math.random(), 1)
        e.x, e.y = math.random(0, VIEW_W), math.random(0, VIEW_H)
        e.vx, e.vy = math.random(-120, 120), math.random(-120, 120)
        e.tex:Show()
        stress[#stress + 1] = e
    end
end

local function updateStress(dt)
    for i = 1, #stress do
        local e = stress[i]
        local x, y = e.x + e.vx * dt, e.y + e.vy * dt
        if x < 0 or x > VIEW_W then e.vx = -e.vx; x = e.x end
        if y < 0 or y > VIEW_H then e.vy = -e.vy; y = e.y end
        e.x, e.y = x, y
        e.tex:SetPoint("CENTER", view, "BOTTOMLEFT", x, y)
    end
end

---------------------------------------------------------------------------
-- Bottom controls and stats
---------------------------------------------------------------------------
local STRESS_STEPS = { 0, 200, 1000, 3000 }
local stressStep = 1

local stressBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
stressBtn:SetSize(150, 24)
stressBtn:SetPoint("BOTTOMRIGHT", -20, 40)
local function refreshStressButton()
    stressBtn:SetText(("Stress: %d sprites"):format(STRESS_STEPS[stressStep]))
end
stressBtn:SetScript("OnClick", function()
    stressStep = stressStep % #STRESS_STEPS + 1
    setStressCount(STRESS_STEPS[stressStep])
    refreshStressButton()
end)
refreshStressButton()

local infoBtn = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
infoBtn:SetSize(120, 24)
infoBtn:SetPoint("RIGHT", stressBtn, "LEFT", -8, 0)
infoBtn:SetText("Print API info")

local statsText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
statsText:SetPoint("BOTTOMLEFT", 20, 15)
statsText:SetJustifyH("LEFT")

local statsTimer, lastUpdateMs = 0, 0

---------------------------------------------------------------------------
-- Render loop (only runs while the window is shown)
---------------------------------------------------------------------------
local elapsedTotal = 0

win:SetScript("OnUpdate", function(_, dt)
    local t0 = debugprofilestop()
    elapsedTotal = elapsedTotal + dt
    local T = elapsedTotal

    -- Clicker: squash on press, gentle idle pulse, rotating glow.
    squash = math.max(0, squash - dt * 6)
    local size = 110 * (1 - 0.12 * squash) + 4 * math.sin(T * 2)
    clickIcon:SetSize(size, size)
    clickGlow:SetRotation(T * 0.5)
    updateFloaters(dt)

    -- Background scroll.
    tileScroll = (tileScroll + dt * 0.25) % 1
    local u, v = VIEW_W / TILE, VIEW_H / TILE
    tileBg:SetTexCoord(tileScroll, tileScroll + u, 0, v)

    -- Sprite sheet animation at 8 fps, moving on a figure-eight.
    emberTimer = emberTimer + dt
    if emberTimer >= 0.125 then
        emberTimer = emberTimer - 0.125
        emberFrame = (emberFrame + 1) % 4
    end
    ember:SetTexCoord(emberFrame / 4, (emberFrame + 1) / 4, 0, 1)
    local ex, ey = math.sin(T) * 120, math.sin(T * 2) * 60
    ember:SetPoint("CENTER", view, "CENTER", ex, ey)

    -- Orbiters.
    local ox, oy
    for i, tex in ipairs(orbiters) do
        local a = T * 1.2 + (i - 1) * (2 * math.pi / #orbiters)
        local x, y = math.cos(a) * 80, math.sin(a) * 80
        tex:SetPoint("CENTER", view, "CENTER", x, y)
        tex:SetRotation(-T * 2)
        if i == 1 then ox, oy = x, y end
    end
    tether:SetStartPoint("CENTER", view, ex, ey)
    tether:SetEndPoint("CENTER", view, ox, oy)

    -- Slider crosses past both edges so you can see it get clipped.
    slider:SetPoint("CENTER", view, "BOTTOM", math.sin(T * 0.7) * (VIEW_W / 2 + 40), 20)

    -- Progress bar loops every 4 seconds and shifts red -> green.
    local pct = (T % 4) / 4
    barFill:SetWidth(math.max(1, VIEW_W * pct))
    barFill:SetColorTexture(1 - pct, pct, 0.1, 0.9)
    barLabel:SetText(("%d%%"):format(pct * 100))

    updateStress(dt)

    -- Stats (refreshed 4x per second so the text is readable).
    lastUpdateMs = debugprofilestop() - t0
    statsTimer = statsTimer + dt
    if statsTimer >= 0.25 then
        statsTimer = 0
        local objects = 3 + #orbiters + 2 + #stress + #floaters
        statsText:SetText(("FPS: %.0f   |   animated objects: %d   |   OnUpdate: %.2f ms"):format(
            GetFramerate(), objects, lastUpdateMs))
    end
end)

---------------------------------------------------------------------------
-- Economy: runs even while the window is hidden
---------------------------------------------------------------------------
local economy = CreateFrame("Frame")
local goldFraction = 0
economy:SetScript("OnUpdate", function(_, dt)
    if not db then return end
    goldFraction = goldFraction + PASSIVE_GOLD_PER_SECOND * dt
    if goldFraction >= 1 then
        local whole = math.floor(goldFraction)
        db.gold = db.gold + whole
        goldFraction = goldFraction - whole
    end
    if win:IsShown() then
        goldText:SetText(shortNumber(db.gold) .. " gold")
        rateText:SetText(("%d gold/sec passive  |  %d total clicks"):format(PASSIVE_GOLD_PER_SECOND, db.clicks))
    end
end)

---------------------------------------------------------------------------
-- Diagnostics
---------------------------------------------------------------------------
local function printInfo()
    local version, build, date, toc = GetBuildInfo()
    say("client %s (build %s, %s), interface %s", version, build, date, tostring(toc))

    local probeFrame = CreateFrame("Frame")
    local probeTex = probeFrame:CreateTexture()
    local checks = {
        { "Frame:CreateLine", probeFrame.CreateLine },
        { "Frame:SetClipsChildren", probeFrame.SetClipsChildren },
        { "Texture:SetRotation", probeTex.SetRotation },
        { "Texture:SetBlendMode", probeTex.SetBlendMode },
        { "C_Timer.NewTicker", C_Timer and C_Timer.NewTicker },
        { "GetServerTime", GetServerTime },
        { "C_AddOns.GetAddOnMetadata", C_AddOns and C_AddOns.GetAddOnMetadata },
        { "PlaySound", PlaySound },
    }
    for _, c in ipairs(checks) do
        say("  %s: %s", c[1], c[2] and "|cff00ff00yes|r" or "|cffff4040MISSING|r")
    end
    say("saved data: %s gold, %d clicks, %d sessions", shortNumber(db.gold), db.clicks, db.sessions)
end
infoBtn:SetScript("OnClick", printInfo)

---------------------------------------------------------------------------
-- Events: load/save + offline progress + AFK probe
---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_FLAGS_CHANGED")

local wasAFK = false

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        IdleWoWProbeDB = IdleWoWProbeDB or {}
        db = IdleWoWProbeDB
        db.gold = db.gold or 0
        db.clicks = db.clicks or 0
        db.sessions = (db.sessions or 0) + 1

        if db.lastSeen then
            local away = math.max(0, time() - db.lastSeen)
            local credited = math.min(away, OFFLINE_CAP_SECONDS)
            local earned = math.floor(credited * PASSIVE_GOLD_PER_SECOND)
            db.gold = db.gold + earned
            say("away %dm %ds -> earned %s gold offline (cap %dh). /iwp to open.",
                away / 60, away % 60, shortNumber(earned), OFFLINE_CAP_SECONDS / 3600)
        else
            say("first run. Type /iwp to open the test window.")
        end
        events:UnregisterEvent("ADDON_LOADED")

    elseif event == "PLAYER_LOGOUT" then
        db.lastSeen = time()

    elseif event == "PLAYER_FLAGS_CHANGED" and arg1 == "player" then
        local afk = UnitIsAFK("player") and true or false
        if afk ~= wasAFK then
            wasAFK = afk
            local sinceClick = lastClickAt and ("%.0fs ago"):format(GetTime() - lastClickAt) or "none this session"
            say("AFK flag is now %s (last clicker click: %s)", afk and "ON" or "OFF", sinceClick)
        end
    end
end)

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------
SLASH_IDLEWOWPROBE1 = "/iwp"
SlashCmdList.IDLEWOWPROBE = function(msg)
    local cmd, arg = strsplit(" ", strtrim(msg or ""):lower(), 2)
    if cmd == "info" then
        printInfo()
    elseif cmd == "models" then
        IdleWoWProbe_ToggleModels()
    elseif cmd == "stress" and tonumber(arg) then
        setStressCount(math.max(0, math.floor(tonumber(arg))))
        win:Show()
        say("stress sprites: %d", #stress)
    elseif cmd == "reset" then
        db.gold, db.clicks, db.sessions, db.lastSeen = 0, 0, 1, nil
        say("saved data reset.")
    else
        win:SetShown(not win:IsShown())
    end
end
