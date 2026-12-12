-- The game window (layout A): boss stage on the left, scrolling upgrade list on the right.
-- Reads the state for display and reports clicks through handlers; it never changes game
-- rules itself (except clearing state.away once that message has been seen through a kill).
local ADDON, ns = ...

local UI = {}
ns.UI = UI

local Format = ns.Format

local WIN_W, WIN_H = 700, 370 -- bottom = HP bar (356 px down) + 14 px margin
local LEFT_X, TOP_Y = 14, -62
local STAGE_W, STAGE_H = 340, 250
local ROW_H, ROW_GAP = 46, 4

local ANIM_STAND, ANIM_DEATH, ANIM_DEAD, ANIM_HIT = 0, 1, 6, 9
local HIT_ANIM_SECONDS = 0.4
local SHAKE_SECONDS, SHAKE_PIXELS = 0.12, 2
local FLOATER_SECONDS, FLOATER_RISE = 1.0, 60
local MODEL_CHECK_SECONDS = 1.0
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_Head_Dragon_01"

local state, handlers
local win, holder, overlay, model, fallbackIcon
local goldText, rateText, xpText, levelText, nameText, hpFill, hpText, awayText
local rallyIcon, rallyGlow, rallyText
local levelUpButton
local xpLinePlaced -- whether the XP line is currently anchored above the level line
local rows = {}

-- Rallying Cry pop-up: seconds until the next one (nil = not scheduled yet), seconds the
-- current one has left (0 = not showing), and a clock for its glow pulse.
local rallyCountdown, rallyLeft, rallyClock = nil, 0, 0
local RALLY_SIZE, RALLY_FADE_IN, RALLY_FADE_OUT = 48, 0.3, 1.0

-- Timers driven by UI.Update
local shakeLeft, hitAnimLeft, fadeLeft, modelCheckLeft = 0, 0, 0, 0
local raiderPending, squirePending, raiderTimer = 0, 0, 0

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function currentBoss()
    return ns.Bosses[state.boss.index] or ns.Bosses[1]
end

-- Live values an upgrade can show next to its description (Upgrades.lua: currentStat).
local function multiplierText(m)
    if m < 1000 then return ("x%.2f"):format(m) end
    return "x" .. Format.Short(m)
end

-- Small values keep one decimal (3.6); large ones use the usual short format.
local function amountText(n)
    if n < 100 then return (("%.1f"):format(n):gsub("%.0$", "")) end
    return Format.Short(n)
end

local CURRENT_STATS = {
    multiplier = function() return multiplierText(ns.Game.Multiplier(state)) end,
    clickDamage = function() return amountText(ns.Game.ClickDamage(state)) end,
    raiderDps = function() return amountText(ns.Game.RaiderDps(state)) .. "/s" end,
    squireDps = function() return amountText(ns.Game.SquireDps(state)) .. "/s" end,
    killBonus = function() return ("%d%%"):format(math.floor(ns.Game.KillBonusFraction(state) * 100 + 0.5)) end,
}

local function currentStatText(upgrade)
    local fn = upgrade.currentStat and CURRENT_STATS[upgrade.currentStat]
    return fn and fn() or nil
end

local function durationText(seconds)
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    if h > 0 then return ("%dh %02dm"):format(h, m) end
    return ("%dm"):format(m)
end

local function placeHolder(dx, dy)
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", win, "TOPLEFT", LEFT_X + dx, TOP_Y + dy)
end

---------------------------------------------------------------------------
-- Floating numbers (pooled)
---------------------------------------------------------------------------
local floaters, freeFloaters = {}, {}

-- color (optional, {r, g, b}) replaces the grey of a small floater.
local function spawnFloater(text, x, y, big, crit, color)
    local fs = tremove(freeFloaters)
    if not fs then fs = overlay:CreateFontString(nil, "OVERLAY") end
    fs:SetFontObject(big and "GameFontNormalHuge" or "GameFontHighlight")
    if crit then
        fs:SetTextColor(1, 0.5, 0.1)
    elseif big then
        fs:SetTextColor(1, 0.82, 0)
    elseif color then
        fs:SetTextColor(color[1], color[2], color[3])
    else
        fs:SetTextColor(0.85, 0.85, 0.85)
    end
    fs:SetText(text)
    if crit then -- crits are 40% bigger than normal hits
        local path, size, flags = GameFontNormalHuge:GetFont()
        fs:SetFont(path, size * 1.4, flags)
    end
    fs.x, fs.y, fs.age, fs.baseAlpha = x, y, 0, big and 1 or 0.7
    fs:SetAlpha(fs.baseAlpha)
    fs:ClearAllPoints()
    fs:SetPoint("CENTER", overlay, "CENTER", x, y)
    fs:Show()
    floaters[#floaters + 1] = fs
end

local function updateFloaters(dt)
    for i = #floaters, 1, -1 do
        local fs = floaters[i]
        fs.age = fs.age + dt
        if fs.age >= FLOATER_SECONDS then
            fs:Hide()
            floaters[i] = floaters[#floaters]
            floaters[#floaters] = nil
            freeFloaters[#freeFloaters + 1] = fs
        else
            fs.y = fs.y + FLOATER_RISE * dt
            fs:SetAlpha(fs.baseAlpha * (1 - fs.age / FLOATER_SECONDS))
            fs:ClearAllPoints()
            fs:SetPoint("CENTER", overlay, "CENTER", fs.x, fs.y)
        end
    end
end

---------------------------------------------------------------------------
-- Boss model
---------------------------------------------------------------------------
local tuned -- live overrides from /iw tune: { index, zoom?, lift?, facing? }, current boss only

-- zoom (camera distance), lift (vertical position), facing (degrees; 0 = toward the camera)
local function framing()
    local boss = currentBoss()
    local zoom, lift, facing = boss.zoom or 1, boss.lift or 0, boss.facing or ns.Config.defaultFacing
    if tuned and tuned.index == state.boss.index then
        zoom, lift, facing = tuned.zoom or zoom, tuned.lift or lift, tuned.facing or facing
    end
    return zoom, lift, facing
end

local function applyFraming()
    local zoom, lift, facing = framing()
    model:SetCamDistanceScale(zoom)
    model:SetPosition(0, 0, lift)
    model:SetFacing(math.rad(facing))
end
local function loadModel()
    local boss = currentBoss()
    fallbackIcon:Hide()
    model:SetAlpha(1)
    model:ClearModel()
    model:SetCreature(boss.npc)
    applyFraming()
    model:SetAnimation(state.respawn > 0 and ANIM_DEAD or ANIM_STAND)
    nameText:SetText(boss.name)
    hitAnimLeft, fadeLeft = 0, 0
    modelCheckLeft = MODEL_CHECK_SECONDS
end

local function checkModelLoaded()
    local fileID = model:GetModelFileID()
    if not fileID or fileID == 0 then
        fallbackIcon:Show()
    end
end

---------------------------------------------------------------------------
-- Building the window
---------------------------------------------------------------------------
local function savePosition()
    local point, _, relativePoint, x, y = win:GetPoint()
    state.window = { point, relativePoint, x, y }
end

local function createWindow()
    win = CreateFrame("Frame", "IdleWoWFrame", UIParent, "BasicFrameTemplateWithInset")
    win:SetSize(WIN_W, WIN_H)
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)
    local w = state.window
    if type(w) == "table" and w[1] then
        win:SetPoint(w[1], UIParent, w[2], w[3], w[4])
    else
        win:SetPoint("CENTER")
    end
    win:Hide()
    tinsert(UISpecialFrames, "IdleWoWFrame")

    local title = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("IdleWoW")

    -- Reset progress (asks for confirmation first; see Core).
    local reset = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    reset.isResetButton = true
    reset:SetSize(56, 18)
    reset:SetPoint("TOPRIGHT", win, "TOPRIGHT", -28, -3)
    reset:SetText("Reset")
    reset:SetScript("OnClick", function() handlers.onResetRequest() end)

    -- Level Up (prestige): shown once XP reaches the threshold; asks first (see Core).
    levelUpButton = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    levelUpButton.isLevelUpButton = true
    levelUpButton:SetSize(110, 18)
    levelUpButton:SetPoint("RIGHT", reset, "LEFT", -4, 0)
    levelUpButton:SetScript("OnClick", function() handlers.onLevelUpRequest() end)
    levelUpButton:SetScript("OnEnter", function(self)
        local Game, c = ns.Game, ns.Config
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Level Up", 1, 1, 1)
        GameTooltip:AddLine(("Permanent +%s gold and XP."):format(Format.Percent(Game.LevelUpGain(state))),
            1, 0.82, 0, true)
        GameTooltip:AddLine("Resets gold, XP, upgrades, Enhancements and kills.", 1, 0.3, 0.3, true)
        GameTooltip:AddLine(("Next +%s at %s XP."):format(Format.Percent(c.levelUpStep),
            Format.Short(Game.NextLevelUpXp(state))), 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    levelUpButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    levelUpButton:Hide()
end

local function createLeftColumn()
    goldText = win:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    goldText:SetPoint("TOPLEFT", LEFT_X, -32)
    rateText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rateText:SetPoint("BOTTOMLEFT", goldText, "BOTTOMRIGHT", 8, 2)

    -- XP line, right-aligned just above the stage. Once the player has a level, the level
    -- line takes that spot and the XP line moves up above it (see placeXpLines).
    levelText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    levelText.isLevelText = true
    levelText:SetPoint("BOTTOMRIGHT", win, "TOPLEFT", LEFT_X + STAGE_W, TOP_Y + 4)
    levelText:SetTextColor(0.6, 0.8, 1)
    levelText:Hide()

    xpText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    xpText:SetTextColor(0.6, 0.8, 1)
    xpLinePlaced = nil

    holder = CreateFrame("Frame", nil, win)
    holder:SetSize(STAGE_W, STAGE_H)
    holder:SetClipsChildren(true)
    placeHolder(0, 0)

    local bg = holder:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.10, 0.05, 0.03, 1)

    model = CreateFrame("PlayerModel", nil, holder)
    model:SetAllPoints()
    model:EnableMouse(true)
    model:SetScript("OnMouseDown", function()
        handlers.onBossClick()
    end)
    -- Creature data can arrive from the server after the 1 s check: drop the fallback and
    -- re-apply camera, facing and pose, which a late load resets.
    model:SetScript("OnModelLoaded", function(self)
        fallbackIcon:Hide()
        modelCheckLeft = 0
        applyFraming()
        self:SetAnimation(state.respawn > 0 and ANIM_DEAD or ANIM_STAND)
    end)

    overlay = CreateFrame("Frame", nil, holder)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(model:GetFrameLevel() + 5)

    fallbackIcon = overlay:CreateTexture(nil, "ARTWORK")
    fallbackIcon:SetTexture(FALLBACK_ICON)
    fallbackIcon:SetSize(96, 96)
    fallbackIcon:SetPoint("CENTER")
    fallbackIcon:Hide()
    UI._fallbackIcon = fallbackIcon -- exposed for tests

    -- Rallying Cry: clickable icon with a pulsing gold glow, above the boss.
    rallyIcon = CreateFrame("Button", nil, overlay)
    rallyIcon.isRallyIcon = true
    rallyIcon:SetSize(RALLY_SIZE, RALLY_SIZE)
    rallyIcon:SetFrameLevel(overlay:GetFrameLevel() + 2)
    rallyGlow = rallyIcon:CreateTexture(nil, "BACKGROUND")
    rallyGlow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    rallyGlow:SetBlendMode("ADD")
    rallyGlow:SetVertexColor(1, 0.8, 0.2)
    rallyGlow:SetSize(RALLY_SIZE * 2, RALLY_SIZE * 2)
    rallyGlow:SetPoint("CENTER")
    local rallyTex = rallyIcon:CreateTexture(nil, "ARTWORK")
    rallyTex:SetTexture(ns.Config.rallyIcon)
    rallyTex:SetAllPoints()
    rallyIcon:SetScript("OnClick", function()
        rallyLeft = 0
        rallyIcon:Hide()
        rallyCountdown = nil
        handlers.onRallyClick()
    end)
    rallyIcon:Hide()

    rallyText = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    rallyText:SetPoint("BOTTOM", 0, 8)
    rallyText:SetTextColor(1, 0.82, 0)
    rallyText:Hide()

    awayText = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    awayText:SetPoint("TOP", 0, -6)
    awayText:SetWidth(STAGE_W - 20)
    awayText:SetTextColor(0.5, 1, 0.5)
    awayText:Hide()

    nameText = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    nameText:SetPoint("TOP", holder, "BOTTOM", 0, -6)

    local hpBg = win:CreateTexture(nil, "ARTWORK")
    hpBg:SetColorTexture(0.25, 0.04, 0.03, 1)
    hpBg:SetSize(STAGE_W, 16)
    hpBg:SetPoint("TOPLEFT", win, "TOPLEFT", LEFT_X, TOP_Y - STAGE_H - 28)
    hpFill = win:CreateTexture(nil, "OVERLAY")
    hpFill:SetColorTexture(0.8, 0.13, 0.1, 1)
    hpFill:SetPoint("TOPLEFT", hpBg)
    hpFill:SetHeight(16)
    hpText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hpText:SetPoint("CENTER", hpBg)
    hpText:SetDrawLayer("OVERLAY", 7)
end

local SUB_H, SUB_INDENT = 36, 16
local ENH_COLOR = { 0.78, 0.49, 1 } -- purple, used for everything Enhancement-related
local PLUS_TEXTURE = "Interface\\Buttons\\UI-PlusButton-Up"
local MINUS_TEXTURE = "Interface\\Buttons\\UI-MinusButton-Up"

local content            -- scroll child holding rows and sub-rows
local subRows = {}       -- one Button per Enhancement, in data order
local expanded = {}      -- [upgradeId] = true while that row is expanded (not saved)

-- Text for an upgrade's per-copy effect, used when an Enhancement has changed it.
local PER_COPY_TEXT = {
    clickFlat = function(v) return ("+%s click damage"):format(amountText(v)) end,
    raiderDps = function(v) return ("+%s damage per second"):format(amountText(v)) end,
    allDamageMult = function(v) return ("x%.2f all damage"):format(v) end,
}

local function showTooltip(row)
    local u = row.upgrade
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(u.name, 1, 1, 1)
    GameTooltip:AddLine(u.description, 1, 0.82, 0, true)
    for key, base in pairs(u.effects) do
        local value = ns.Game.EffectValue(state, u, key)
        if value ~= base and PER_COPY_TEXT[key] then
            GameTooltip:AddLine("Per copy: " .. PER_COPY_TEXT[key](value), ENH_COLOR[1], ENH_COLOR[2], ENH_COLOR[3])
        end
    end
    GameTooltip:AddLine(("Owned: %d"):format(state.owned[u.id] or 0), 0.8, 0.8, 0.8)
    local current = currentStatText(u)
    if current then GameTooltip:AddLine("Current: " .. current, 0.8, 0.8, 0.8) end
    GameTooltip:AddLine(("Cost: %s gold"):format(Format.Short(math.ceil(ns.Game.UpgradeCost(state, u.id)))),
        0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local function showEnhancementTooltip(owner, e, bought)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(e.name, ENH_COLOR[1], ENH_COLOR[2], ENH_COLOR[3])
    GameTooltip:AddLine(e.description, 1, 0.82, 0, true)
    if bought then
        GameTooltip:AddLine("Owned", 0.5, 1, 0.5)
    else
        GameTooltip:AddLine(("Cost: %s gold (one-time)"):format(Format.Short(e.cost)), 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

local function hideTooltip() GameTooltip:Hide() end

local function createRow(parent, upgrade, width)
    local row = CreateFrame("Button", nil, parent)
    row.upgrade = upgrade
    row:SetSize(width, ROW_H)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.4)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.82, 0, 0.12)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(upgrade.icon)
    icon:SetSize(36, 36)
    icon:SetPoint("LEFT", 5, 0)
    row.icon = icon

    row.owned = row:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    row.owned:SetPoint("RIGHT", -8, 0)

    -- Expand button (+/-) at a fixed spot (room for a 4-digit owned count to its right), with
    -- a purple count of visible Enhancements. Name and description stop before it.
    row.toggle = CreateFrame("Button", nil, row)
    row.toggle.toggleFor = upgrade.id
    row.toggle:SetSize(18, 18)
    row.toggle:SetPoint("RIGHT", row, "RIGHT", -44, 0)

    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row.toggle, "LEFT", -4, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.name:SetText(upgrade.name)

    row.desc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.desc:SetPoint("LEFT", icon, "RIGHT", 8, -1)
    row.desc:SetPoint("RIGHT", row.toggle, "LEFT", -4, 0)
    row.desc:SetJustifyH("LEFT")
    row.desc:SetWordWrap(false)
    row.desc:SetText(upgrade.description)

    row.cost = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.cost:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 0)

    row.toggle:SetNormalTexture(PLUS_TEXTURE)
    row.toggle:SetScript("OnClick", function()
        expanded[upgrade.id] = (not expanded[upgrade.id]) or nil
        UI.Refresh()
    end)
    row.badge = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.badge:SetPoint("BOTTOM", row.toggle, "TOP", 0, 0)
    row.badge:SetTextColor(ENH_COLOR[1], ENH_COLOR[2], ENH_COLOR[3])

    -- One small purple square per bought Enhancement, bottom right; hover for its name.
    row.pips = {}
    for _, e in ipairs(ns.Enhancements or {}) do
        if e.parent == upgrade.id then
            local pip = CreateFrame("Frame", nil, row)
            pip.enhancementPip = e
            pip:SetSize(10, 10)
            local tex = pip:CreateTexture(nil, "OVERLAY")
            tex:SetAllPoints()
            tex:SetColorTexture(ENH_COLOR[1], ENH_COLOR[2], ENH_COLOR[3], 1)
            pip:EnableMouse(true)
            pip:SetScript("OnEnter", function(self) showEnhancementTooltip(self, e, true) end)
            pip:SetScript("OnLeave", hideTooltip)
            pip:Hide()
            row.pips[#row.pips + 1] = pip
        end
    end

    row:SetScript("OnClick", function() handlers.onBuy(upgrade.id) end)
    row:SetScript("OnEnter", function(self)
        showTooltip(self)
        if ns.Game.IsUpgradeNew(state, upgrade.id) then handlers.onSeen(upgrade.id) end
    end)
    row:SetScript("OnLeave", hideTooltip)
    return row
end

local function createSubRow(parent, e, width)
    local sub = CreateFrame("Button", nil, parent)
    sub.enhancement = e
    sub:SetSize(width - SUB_INDENT, SUB_H)

    local bg = sub:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.11, 0.06, 0.17, 0.9)
    local border = sub:CreateTexture(nil, "BORDER")
    border:SetPoint("TOPLEFT"); border:SetPoint("BOTTOMLEFT")
    border:SetWidth(2)
    border:SetColorTexture(ENH_COLOR[1], ENH_COLOR[2], ENH_COLOR[3], 1)
    local hl = sub:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(ENH_COLOR[1], ENH_COLOR[2], ENH_COLOR[3], 0.15)

    local icon = sub:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(e.icon)
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", 6, 0)

    local name = sub:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, 0)
    name:SetTextColor(ENH_COLOR[1], ENH_COLOR[2], ENH_COLOR[3])
    name:SetText(e.name)

    local desc = sub:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    desc:SetPoint("LEFT", icon, "RIGHT", 6, -1)
    desc:SetText(e.description)

    sub.cost = sub:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub.cost:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 6, 0)
    sub.cost:SetText(Format.Short(e.cost) .. " gold")

    sub:SetScript("OnClick", function() handlers.onBuyEnhancement(e.id) end)
    sub:SetScript("OnEnter", function(self) showEnhancementTooltip(self, e, false) end)
    sub:SetScript("OnLeave", hideTooltip)
    sub:Hide()
    return sub
end

-- Places rows top to bottom, with the visible Enhancements of expanded rows under their
-- parent, and sizes the scroll content to fit.
local function layoutList()
    local Game = ns.Game
    local y = 0
    for _, row in ipairs(rows) do
        local id = row.upgrade.id
        local rowVisible = Game.IsUpgradeVisible(state, id)
        row:SetShown(rowVisible)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        if rowVisible then y = y + ROW_H + ROW_GAP end

        local visibleCount = #Game.VisibleEnhancements(state, id)
        if visibleCount == 0 then expanded[id] = nil end
        row.toggle:SetShown(visibleCount > 0)
        row.toggle:SetNormalTexture(expanded[id] and MINUS_TEXTURE or PLUS_TEXTURE)
        row.badge:SetShown(visibleCount > 0)
        row.badge:SetText(visibleCount)

        local shownPips = 0
        for _, pip in ipairs(row.pips) do
            local bought = Game.HasEnhancement(state, pip.enhancementPip.id)
            pip:SetShown(bought)
            if bought then
                pip:ClearAllPoints()
                pip:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4 - shownPips * 12, 3)
                shownPips = shownPips + 1
            end
        end

        for _, sub in ipairs(subRows) do
            local e = sub.enhancement
            if e.parent == id then
                local show = expanded[id] and Game.IsEnhancementVisible(state, e.id)
                sub:SetShown(show and true or false)
                if show then
                    sub:ClearAllPoints()
                    sub:SetPoint("TOPLEFT", content, "TOPLEFT", SUB_INDENT, -y)
                    y = y + SUB_H + ROW_GAP
                    local affordable = state.gold >= e.cost
                    sub:SetAlpha(affordable and 1 or 0.5)
                    if affordable then sub.cost:SetTextColor(1, 0.82, 0) else sub.cost:SetTextColor(1, 0.25, 0.25) end
                end
            end
        end
    end
    content:SetHeight(math.max(1, y))
end

local function createRightColumn()
    local x = LEFT_X + STAGE_W + 14
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", x, -34)
    title:SetText("Upgrades")

    local scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", x, TOP_Y)
    scroll:SetPoint("BOTTOMRIGHT", -32, 14)
    local width = WIN_W - x - 32

    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, #ns.Upgrades * (ROW_H + ROW_GAP))
    scroll:SetScrollChild(content)
    UI._content = content -- exposed for tests

    for i, upgrade in ipairs(ns.Upgrades) do
        rows[i] = createRow(content, upgrade, width)
    end
    for i, e in ipairs(ns.Enhancements or {}) do
        subRows[i] = createSubRow(content, e, width)
    end
    layoutList()
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
function UI.Create(gameState, gameHandlers)
    state, handlers = gameState, gameHandlers
    createWindow()
    createLeftColumn()
    createRightColumn()
    win:SetScript("OnShow", function()
        raiderPending, squirePending, raiderTimer = 0, 0, 0
        loadModel()
        UI.Refresh()
    end)
end

function UI.Toggle()
    win:SetShown(not win:IsShown())
end

function UI.IsShown()
    return win ~= nil and win:IsShown()
end

-- "3.20M / 10.00M XP" before the first Level Up is possible; otherwise "47.10M XP".
local function xpLineText()
    if (state.level or 0) == 0 and not ns.Game.CanLevelUp(state) then
        return ("%s / %s XP"):format(Format.Short(state.xp), Format.Short(ns.Config.levelUpXp))
    end
    return Format.Short(state.xp) .. " XP"
end

-- "Level 2 (+7%)" on its own line under the XP line (so neither runs into the gold text);
-- hidden at level 0. Re-anchors the XP line only when that changes.
local function placeXpLines()
    local level = state.level or 0
    local hasLevel = level > 0
    if hasLevel then
        levelText:SetText(("Level %d (+%s)"):format(level, Format.Percent(ns.Game.LevelBonus(state))))
    end
    if xpLinePlaced == hasLevel then return end
    xpLinePlaced = hasLevel
    levelText:SetShown(hasLevel)
    xpText:ClearAllPoints()
    if hasLevel then
        xpText:SetPoint("BOTTOMRIGHT", levelText, "TOPRIGHT", 0, 2)
    else
        xpText:SetPoint("BOTTOMRIGHT", win, "TOPLEFT", LEFT_X + STAGE_W, TOP_Y + 4)
    end
end

function UI.Refresh()
    local Game = ns.Game
    goldText:SetText(Format.Short(state.gold) .. " gold")
    rateText:SetText(("+%s/sec"):format(Format.Short(Game.PassiveDps(state) * Game.GoldMultiplier(state))))
    if state.rally then
        rallyText:SetText(("Rallying Cry: x%g gold (%ds)"):format(ns.Config.rallyGoldMultiplier, math.ceil(state.rally)))
        rallyText:Show()
    else
        rallyText:Hide()
    end
    xpText:SetText(xpLineText())
    placeXpLines()
    if Game.CanLevelUp(state) then
        levelUpButton:SetText("Level Up +" .. Format.Percent(Game.LevelUpGain(state)))
        levelUpButton:Show()
    else
        levelUpButton:Hide()
    end

    local boss = state.boss
    local pct = boss.maxHp > 0 and boss.hp / boss.maxHp or 0
    hpFill:SetWidth(math.max(1, STAGE_W * pct))
    hpFill:SetShown(boss.hp > 0)
    hpText:SetText(("%s / %s"):format(Format.Short(math.ceil(boss.hp)), Format.Short(math.ceil(boss.maxHp))))


    for _, row in ipairs(rows) do
        local id = row.upgrade.id
        local affordable = Game.CanAfford(state, id)
        row.owned:SetText(state.owned[id] or 0)
        local current = currentStatText(row.upgrade)
        local text = row.upgrade.name
        if current then text = ("%s  |cffffffff(now %s)|r"):format(text, current) end
        if Game.IsUpgradeNew(state, id) then text = "|cff33ff33New!|r " .. text end
        row.name:SetText(text)
        row.cost:SetText(Format.Short(math.ceil(Game.UpgradeCost(state, id))) .. " gold")
        if affordable then row.cost:SetTextColor(1, 0.82, 0) else row.cost:SetTextColor(1, 0.25, 0.25) end
        -- Dim only the row's own parts, so Enhancement markers stay bright.
        local alpha = affordable and 1 or 0.5
        for _, region in ipairs({ row.icon, row.name, row.desc, row.cost, row.owned }) do
            region:SetAlpha(alpha)
        end
        -- A freshly revealed upgrade is usually unaffordable; keep its "New!" name bright.
        if Game.IsUpgradeNew(state, id) then row.name:SetAlpha(1) end
    end
    layoutList()
end

-- A click landed: floater at the cursor, shake, hit or death animation.
function UI.ShowHit(amount, killed, crit)
    if not UI.IsShown() then return end
    local cx, cy = GetCursorPosition()
    local scale = overlay:GetEffectiveScale()
    local ox, oy = overlay:GetCenter()
    local text = Format.Short(amount) .. (crit and "!" or "")
    spawnFloater(text, cx / scale - ox, cy / scale - oy, true, crit)
    shakeLeft = SHAKE_SECONDS

    if killed then
        UI.ShowDeath()
    else
        model:SetAnimation(ANIM_HIT)
        hitAnimLeft = HIT_ANIM_SECONDS
    end
end

-- The boss died (by click or Raiders): death animation, or a fade for models without one.
function UI.ShowDeath()
    if not UI.IsShown() then return end
    hitAnimLeft = 0
    if currentBoss().noDeathAnim then
        fadeLeft = ns.Config.respawnSeconds
    else
        model:SetAnimation(ANIM_DEATH)
    end
end

-- Raider damage arrives every frame; it's shown as one small floater per interval.
function UI.AddRaiderDamage(amount)
    raiderPending = raiderPending + amount
end

-- Squire damage works the same way, in its own color.
function UI.AddSquireDamage(amount)
    squirePending = squirePending + amount
end

-- A new boss appeared.
function UI.ShowSpawn()
    if UI.IsShown() then
        -- The away message has been visible in the window; the next boss retires it.
        if state.away then
            state.away = nil
            awayText:Hide()
        end
        loadModel()
        UI.Refresh()
    end
end

-- /iw tune: adjust the current boss's zoom, lift or facing live. Returns name, zoom, lift, facing so the
-- values can be copied into Bosses.lua. Not saved; the next boss uses its own values.
function UI.Tune(field, value)
    if not (tuned and tuned.index == state.boss.index) then
        tuned = { index = state.boss.index }
    end
    tuned[field] = value
    applyFraming()
    return currentBoss().name, framing()
end

-- After a progress reset: collapse everything, drop the away message, show the new boss.
function UI.AfterReset()
    for id in pairs(expanded) do expanded[id] = nil end
    awayText:Hide()
    if UI.IsShown() then loadModel() end
    UI.Refresh()
end

function UI.ShowAway(report)
    awayText:SetText(("While you were away (%s): %s kills, %s gold"):format(
        durationText(report.seconds), Format.Short(report.kills), Format.Short(report.gold)))
    awayText:Show()
end

local function updateRally(dt)
    local c = ns.Config
    if rallyLeft > 0 then
        rallyLeft = rallyLeft - dt
        if rallyLeft <= 0 then
            rallyLeft = 0
            rallyIcon:Hide()
            rallyCountdown = nil
            return
        end
        local shown = c.rallyIconSeconds - rallyLeft
        rallyIcon:SetAlpha(math.min(1, shown / RALLY_FADE_IN, rallyLeft / RALLY_FADE_OUT))
        rallyClock = rallyClock + dt
        rallyGlow:SetAlpha(0.55 + 0.45 * math.sin(rallyClock * 6))
        return
    end
    if not rallyCountdown then
        rallyCountdown = c.rallyMinInterval + math.random() * (c.rallyMaxInterval - c.rallyMinInterval)
    end
    rallyCountdown = rallyCountdown - dt
    if rallyCountdown <= 0 then
        local margin = RALLY_SIZE
        rallyIcon:ClearAllPoints()
        rallyIcon:SetPoint("CENTER", overlay, "BOTTOMLEFT",
            margin + math.random() * (STAGE_W - 2 * margin), margin + math.random() * (STAGE_H - 2 * margin))
        rallyLeft, rallyClock = c.rallyIconSeconds, 0
        rallyIcon:SetAlpha(0)
        rallyIcon:Show()
    end
end

function UI.Update(dt)
    updateFloaters(dt)
    updateRally(dt)

    if shakeLeft > 0 then
        shakeLeft = shakeLeft - dt
        if shakeLeft > 0 then
            placeHolder(math.random(-SHAKE_PIXELS, SHAKE_PIXELS), math.random(-SHAKE_PIXELS, SHAKE_PIXELS))
        else
            placeHolder(0, 0)
        end
    end

    if hitAnimLeft > 0 then
        hitAnimLeft = hitAnimLeft - dt
        if hitAnimLeft <= 0 and state.respawn <= 0 then model:SetAnimation(ANIM_STAND) end
    end

    if fadeLeft > 0 then
        fadeLeft = fadeLeft - dt
        model:SetAlpha(math.max(0, fadeLeft / ns.Config.respawnSeconds))
    end

    if modelCheckLeft > 0 then
        modelCheckLeft = modelCheckLeft - dt
        if modelCheckLeft <= 0 then checkModelLoaded() end
    end

    raiderTimer = raiderTimer + dt
    if raiderTimer >= ns.Config.raiderFloaterInterval then
        raiderTimer = 0
        if raiderPending > 0 then
            spawnFloater(Format.Short(raiderPending), math.random(-90, 90), math.random(30, 80), false)
            raiderPending = 0
        end
        if squirePending > 0 then
            spawnFloater(Format.Short(squirePending), math.random(-90, 90), math.random(30, 80), false, false,
                ns.Config.squireFloaterColor)
            squirePending = 0
        end
    end
end
