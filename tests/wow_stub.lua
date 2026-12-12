-- A stand-in for the WoW API, just enough to load and drive the UI/Core files outside the
-- game. Widgets accept any method call; a few return values the addon depends on.
local Stub = { frames = {}, allWidgets = {}, now = 0, cursor = { 0, 0 }, modelFileID = 1 }

local function widget(kind, name, parent)
    local w = { _kind = kind, _name = name, _parent = parent, _scripts = {}, _shown = true }
    Stub.allWidgets[#Stub.allWidgets + 1] = w
    local methods = {
        GetName = function(self) return self._name end,
        GetParent = function(self) return self._parent end,
        GetObjectType = function(self) return self._kind end,
        GetCenter = function() return 0, 0 end,
        GetEffectiveScale = function() return 1 end,
        GetWidth = function() return 100 end,
        GetHeight = function() return 100 end,
        GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end,
        GetModelFileID = function() return Stub.modelFileID end,
        SetAnimation = function(self, id) self._anim = id end,
        SetTexture = function(self, path) self._texture = path end,
        SetText = function(self, text) self._text = text end,
        SetTextColor = function(self, r, g, b) self._color = { r, g, b } end,
        SetPosition = function(self, x, y, z) self._pos = { x, y, z } end,
        SetCamDistanceScale = function(self, v) self._zoom = v end,
        SetFacing = function(self, v) self._facing = v end,
        SetHeight = function(self, h) self._height = h end,
        SetPoint = function(self, point, rel, ...)
            self._points = self._points or {}
            self._points[#self._points + 1] = { point, rel, ... }
        end,
        ClearAllPoints = function(self) self._points = {} end,
        SetAlpha = function(self, a) self._alpha = a end,
        SetScale = function(self, s) self._scale = s end,
        SetFont = function(self, path, size) self._fontSize = size end,
        SetFontObject = function(self, f) self._fontSize = nil end,
        GetFont = function() return "Fonts\\FRIZQT__.TTF", 20, "" end,
        SetSize = function(self, w, h) self._width, self._height = w, h end,
        HasAnimation = function() return true end,
        GetAlpha = function() return 1 end,
        GetFrameLevel = function() return 1 end,
        IsShown = function(self) return self._shown end,
        IsVisible = function(self) return self._shown end,
        Show = function(self)
            self._shown = true
            if self._scripts.OnShow then self._scripts.OnShow(self) end
        end,
        Hide = function(self)
            self._shown = false
            if self._scripts.OnHide then self._scripts.OnHide(self) end
        end,
        SetShown = function(self, v) if v then self:Show() else self:Hide() end end,
        SetScript = function(self, script, fn) self._scripts[script] = fn end,
        GetScript = function(self, script) return self._scripts[script] end,
        HookScript = function(self, script, fn) self._scripts[script] = fn end,
        CreateFontString = function(self) return widget("FontString", nil, self) end,
        CreateTexture = function(self) return widget("Texture", nil, self) end,
        CreateLine = function(self) return widget("Line", nil, self) end,
        CreateAnimationGroup = function(self) return widget("AnimationGroup", nil, self) end,
    }
    return setmetatable(w, {
        __index = function(_, key)
            if methods[key] then return methods[key] end
            -- WoW methods are Capitalized; anything else (records like _pos, fields the addon
            -- sets like .upgrade) reads as nil when unset.
            if type(key) ~= "string" or not key:match("^%u") then return nil end
            return function() end
        end,
    })
end
Stub.widget = widget

function Stub.fire(frame, script, ...)
    local fn = frame._scripts[script]
    assert(fn, "no " .. script .. " script on " .. tostring(frame._kind))
    return fn(frame, ...)
end

-- All frames created with a given type, in creation order.
function Stub.framesOfKind(kind)
    local out = {}
    for _, f in ipairs(Stub.frames) do
        if f._kind == kind then out[#out + 1] = f end
    end
    return out
end

function Stub.install()
    Stub.frames = {}
    Stub.allWidgets = {}
    Stub.modelFileID = 1
    _G.CreateFrame = function(kind, name, parent)
        local f = widget(kind, name, parent)
        Stub.frames[#Stub.frames + 1] = f
        if name then _G[name] = f end
        return f
    end
    _G.UIParent = widget("Frame", "UIParent")
    _G.GameTooltip = widget("GameTooltip", "GameTooltip")
    _G.GameFontNormalHuge = widget("Font", "GameFontNormalHuge")
    _G.StaticPopupDialogs = {}
    Stub.popups = {}
    _G.StaticPopup_Show = function(name) Stub.popups[#Stub.popups + 1] = name end
    _G.YES, _G.NO = "Yes", "No"
    _G.UISpecialFrames = {}
    _G.SlashCmdList = {}
    _G.GetCursorPosition = function() return Stub.cursor[1], Stub.cursor[2] end
    _G.GetTime = function() return Stub.now end
    _G.time = function() return Stub.now end
    _G.C_Timer = {
        After = function(_, fn) fn() end,
        NewTimer = function(_, fn) fn(); return { Cancel = function() end } end,
    }
    _G.tinsert, _G.tremove, _G.wipe = table.insert, table.remove, function(t)
        for k in pairs(t) do t[k] = nil end
        return t
    end
    Stub.printed = {}
    _G.print = function(s) Stub.printed[#Stub.printed + 1] = s end
    _G.RED_FONT_COLOR = { r = 1, g = 0.1, b = 0.1 }
    _G.NORMAL_FONT_COLOR = { r = 1, g = 0.82, b = 0 }
end

return Stub
