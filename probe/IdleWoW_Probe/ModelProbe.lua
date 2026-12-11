-- IdleWoW Probe: 3D model check. Can an addon window show Classic raid bosses as
-- real 3D models, play their animations, and react to clicks? Open with /iwp models.
-- "Test all" cycles every boss and saves results to IdleWoWProbeDB.models (written on /reload).

local PREFIX = "|cffffd100IdleWoW Probe:|r "
local function say(msg, ...) print(PREFIX .. msg:format(...)) end

-- npc = creature ID (well established). display = creature display ID, only where we have
-- one to test the SetDisplayInfo path as well.
local BOSSES = {
    { name = "Lucifron", npc = 12118 },
    { name = "Magmadar", npc = 11982 },
    { name = "Garr", npc = 12057 },
    { name = "Baron Geddon", npc = 12056 },
    { name = "Golemagg the Incinerator", npc = 11988 },
    { name = "Majordomo Executus", npc = 12018 },
    { name = "Ragnaros", npc = 11502, display = 11121 },
    { name = "Onyxia", npc = 10184, display = 8570 },
    { name = "Razorgore the Untamed", npc = 12435 },
    { name = "Vaelastrasz the Corrupt", npc = 13020 },
    { name = "Chromaggus", npc = 14020 },
    { name = "Nefarian", npc = 11583 },
    { name = "Hakkar", npc = 14834 },
    { name = "Princess Huhuran", npc = 15509 },
    { name = "C'Thun", npc = 15727 },
    { name = "Patchwerk", npc = 16028 },
    { name = "Loatheb", npc = 16011 },
    { name = "Kel'Thuzad", npc = 15990 },
}

-- Standard animation IDs from the client's animation table.
local ANIMS = {
    { label = "Stand", id = 0 },
    { label = "Hit", id = 9 },     -- CombatWound
    { label = "Attack", id = 16 }, -- AttackUnarmed
    { label = "Spell", id = 2 },
    { label = "Death", id = 1 },
}

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local mv = CreateFrame("Frame", "IdleWoWProbeModels", UIParent, "BasicFrameTemplateWithInset")
mv:SetSize(460, 560)
mv:SetPoint("CENTER", 250, 0)
mv:SetFrameStrata("HIGH")
mv:SetMovable(true)
mv:SetClampedToScreen(true)
mv:EnableMouse(true)
mv:RegisterForDrag("LeftButton")
mv:SetScript("OnDragStart", mv.StartMoving)
mv:SetScript("OnDragStop", mv.StopMovingOrSizing)
mv:Hide()
tinsert(UISpecialFrames, mv:GetName())

local title = mv:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
title:SetPoint("TOP", 0, -5)
title:SetText("IdleWoW Probe - 3D models")

local nameText = mv:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
nameText:SetPoint("TOP", 0, -34)

local statusText = mv:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
statusText:SetPoint("TOP", nameText, "BOTTOM", 0, -4)

-- The holder gets shaken on hit; the model fills it.
local holder = CreateFrame("Frame", nil, mv)
holder:SetSize(420, 340)
holder:SetPoint("TOP", 0, -72)
holder:SetClipsChildren(true)

local stageBg = holder:CreateTexture(nil, "BACKGROUND")
stageBg:SetAllPoints()
stageBg:SetColorTexture(0.08, 0.04, 0.03, 1)

local model = CreateFrame("PlayerModel", nil, holder)
model:SetAllPoints()

local hpBg = mv:CreateTexture(nil, "ARTWORK")
hpBg:SetColorTexture(0, 0, 0, 0.7)
hpBg:SetSize(420, 18)
hpBg:SetPoint("TOP", holder, "BOTTOM", 0, -6)
local hpFill = mv:CreateTexture(nil, "OVERLAY")
hpFill:SetColorTexture(0.8, 0.1, 0.1, 1)
hpFill:SetPoint("TOPLEFT", hpBg)
hpFill:SetHeight(18)
local hpText = mv:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
hpText:SetPoint("CENTER", hpBg)

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local index, useDisplay = 1, false
local facing, camScale = 0, 1
local hp, HP_MAX = 100, 100
local shakeTime = 0
local animReturnTimer

local function results()
    IdleWoWProbeDB.models = IdleWoWProbeDB.models or {}
    return IdleWoWProbeDB.models
end

local function availableAnims()
    local have = {}
    if model.HasAnimation then
        for _, a in ipairs(ANIMS) do
            if model:HasAnimation(a.id) then have[#have + 1] = a.label end
        end
    end
    return have
end

local function refreshStatus()
    local fileID = model.GetModelFileID and model:GetModelFileID()
    local boss = BOSSES[index]
    local mode = useDisplay and ("display " .. tostring(boss.display)) or ("npc " .. boss.npc)
    if fileID and fileID ~= 0 then
        local anims = availableAnims()
        statusText:SetText(("%s  |  |cff00ff00model loaded|r (file %d)  |  anims: %s"):format(
            mode, fileID, model.HasAnimation and table.concat(anims, ", ") or "HasAnimation missing"))
    else
        statusText:SetText(("%s  |  |cffff4040no model (yet)|r"):format(mode))
    end
    return fileID
end

local function recordResult()
    local boss = BOSSES[index]
    local fileID = model.GetModelFileID and model:GetModelFileID()
    local r = results()[boss.name] or {}
    local key = useDisplay and "byDisplay" or "byNpc"
    r[key] = (fileID and fileID ~= 0) and fileID or false
    if r[key] then r.anims = table.concat(availableAnims(), ",") end
    results()[boss.name] = r
    return r[key]
end

local function loadBoss()
    local boss = BOSSES[index]
    if useDisplay and not boss.display then useDisplay = false end
    nameText:SetText(("%d/%d  %s"):format(index, #BOSSES, boss.name))
    model:ClearModel()
    if useDisplay then
        model:SetDisplayInfo(boss.display)
    else
        model:SetCreature(boss.npc)
    end
    model:SetFacing(facing)
    model:SetCamDistanceScale(camScale)
    model:SetAnimation(0)
    hp = HP_MAX
    refreshStatus()
    -- Creature data may arrive from the server a moment later; check again.
    C_Timer.After(0.5, function() if mv:IsShown() then refreshStatus() end end)
end

model:SetScript("OnModelLoaded", function()
    refreshStatus()
end)

local function playAnim(id, holdFor)
    model:SetAnimation(id)
    if animReturnTimer then animReturnTimer:Cancel() end
    animReturnTimer = C_Timer.NewTimer(holdFor or 0.6, function()
        model:SetAnimation(hp > 0 and 0 or 6) -- back to Stand, or lie Dead
    end)
end

---------------------------------------------------------------------------
-- Mouse: click = hit, drag = rotate, wheel = zoom
---------------------------------------------------------------------------
local dragging, dragStartX, dragMoved, facingAtDrag
model:EnableMouse(true)
model:EnableMouseWheel(true)

model:SetScript("OnMouseDown", function()
    dragging, dragMoved = true, false
    dragStartX = GetCursorPosition()
    facingAtDrag = facing
end)

model:SetScript("OnMouseUp", function()
    dragging = false
    if dragMoved then return end
    -- A click without dragging counts as a hit on the boss.
    if hp <= 0 then
        index = index % #BOSSES + 1
        loadBoss()
        return
    end
    hp = math.max(0, hp - 10)
    shakeTime = 0.15
    if hp == 0 then
        playAnim(1, 1.5)
    else
        playAnim(9, 0.4)
    end
end)

model:SetScript("OnMouseWheel", function(_, delta)
    camScale = math.min(3, math.max(0.4, camScale - delta * 0.1))
    model:SetCamDistanceScale(camScale)
end)

mv:SetScript("OnUpdate", function(_, dt)
    if dragging then
        local x = GetCursorPosition()
        if math.abs(x - dragStartX) > 4 then dragMoved = true end
        if dragMoved then
            facing = facingAtDrag + (x - dragStartX) * 0.01
            model:SetFacing(facing)
        end
    end

    if shakeTime > 0 then
        shakeTime = shakeTime - dt
        local s = shakeTime > 0 and 4 or 0
        holder:SetPoint("TOP", math.random(-s, s), -72 + math.random(-s, s))
    end

    hpFill:SetWidth(math.max(1, 420 * hp / HP_MAX))
    hpText:SetText(hp > 0 and ("%d / %d"):format(hp, HP_MAX) or "Defeated - click for next boss")
end)

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
local function button(text, w, ...)
    local b = CreateFrame("Button", nil, mv, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetPoint(...)
    b:SetText(text)
    return b
end

local prevBtn = button("< Prev", 70, "TOPLEFT", hpBg, "BOTTOMLEFT", 0, -8)
prevBtn:SetScript("OnClick", function() index = (index - 2) % #BOSSES + 1; loadBoss() end)
local nextBtn = button("Next >", 70, "LEFT", prevBtn, "RIGHT", 4, 0)
nextBtn:SetScript("OnClick", function() index = index % #BOSSES + 1; loadBoss() end)

local modeBtn = button("Load by: NPC ID", 140, "LEFT", nextBtn, "RIGHT", 4, 0)
modeBtn:SetScript("OnClick", function()
    if not BOSSES[index].display then
        say("%s has no display ID to test; try Ragnaros or Onyxia.", BOSSES[index].name)
        return
    end
    useDisplay = not useDisplay
    modeBtn:SetText(useDisplay and "Load by: Display ID" or "Load by: NPC ID")
    loadBoss()
end)

local testAllBtn = button("Test all", 120, "LEFT", modeBtn, "RIGHT", 4, 0)

local prevAnim
for i, a in ipairs(ANIMS) do
    local b = button(a.label, 80, "TOPLEFT", prevAnim or prevBtn, prevAnim and "TOPRIGHT" or "BOTTOMLEFT",
        prevAnim and 4 or 0, prevAnim and 0 or -6)
    b:SetScript("OnClick", function() playAnim(a.id, a.id == 0 and 0.1 or 2) end)
    prevAnim = b
end

-- Test all: visit every boss (and every display ID), record what loaded, print a summary.
testAllBtn:SetScript("OnClick", function()
    local queue = {}
    for i, boss in ipairs(BOSSES) do
        queue[#queue + 1] = { i = i, display = false }
        if boss.display then queue[#queue + 1] = { i = i, display = true } end
    end
    local step, loaded = 0, 0
    local function nextStep()
        if step > 0 and recordResult() then loaded = loaded + 1 end
        step = step + 1
        local q = queue[step]
        if not q then
            useDisplay = false
            modeBtn:SetText("Load by: NPC ID")
            say("model test done: %d/%d loaded. /reload to save results.", loaded, #queue)
            return
        end
        index, useDisplay = q.i, q.display
        loadBoss()
        C_Timer.After(1.5, nextStep)
    end
    say("testing %d models, ~%ds...", #queue, #queue * 1.5)
    nextStep()
end)

local help = mv:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
help:SetPoint("BOTTOM", 0, 12)
help:SetText("Click boss = hit  |  drag = rotate  |  mouse wheel = zoom")

mv:SetScript("OnShow", loadBoss)

function IdleWoWProbe_ToggleModels()
    mv:SetShown(not mv:IsShown())
end
