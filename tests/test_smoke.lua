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
        if b.upgrade then rows[#rows + 1] = b end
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

local function setupCore(db)
    Stub.install()
    Stub.now = 1000
    IdleWoWDB = db
    local files = {}
    for _, f in ipairs(H.PURE) do files[#files + 1] = f end
    files[#files + 1] = "UI"
    files[#files + 1] = "Core"
    local ns = H.loadAddon(files)
    local core
    for _, f in ipairs(Stub.frames) do if f._scripts.OnEvent then core = f end end
    Stub.fire(core, "OnEvent", "ADDON_LOADED", "IdleWoW")
    return ns, core, Stub.framesOfKind("PlayerModel")[1]
end

test("raider_kill_plays_death_animation", function()
    local ns, core, model = setupCore({ owned = { raider = 1000 } })
    SlashCmdList.IDLEWOW("")
    local died = false
    for _ = 1, 30 do
        Stub.fire(core, "OnUpdate", 1 / 60)
        if model._anim == 1 then died = true end
    end
    truthy(IdleWoWDB.kills >= 1, "raiders killed a boss")
    truthy(died, "death animation played for a Raider kill")
end)

test("away_message_survives_until_window_opened", function()
    local ns, core = setupCore({ lastSeen = 990, owned = { raider = 1000 } }) -- 10 s offline
    truthy(IdleWoWDB.away, "away report stored")
    for _ = 1, 300 do Stub.fire(core, "OnUpdate", 1 / 60) end   -- kills+spawns while closed
    truthy(IdleWoWDB.away, "away report kept while window never opened")
    SlashCmdList.IDLEWOW("")
    for _ = 1, 300 do Stub.fire(core, "OnUpdate", 1 / 60) end   -- next spawn while open
    eq(IdleWoWDB.away, nil)
end)

test("fallback_icon_hidden_when_model_loads_late", function()
    local ns, core, model = setupCore({})
    Stub.modelFileID = 0
    SlashCmdList.IDLEWOW("")
    for _ = 1, 90 do Stub.fire(core, "OnUpdate", 1 / 60) end
    local function find(w) return w._texture == "Interface\\Icons\\INV_Misc_Head_Dragon_01" end
    local icon = ns.UI._fallbackIcon
    truthy(icon and find(icon), "fallback icon exposed for tests")
    truthy(icon:IsShown(), "fallback shown while model missing")
    Stub.modelFileID = 123
    Stub.fire(model, "OnModelLoaded")
    eq(icon:IsShown(), false)
end)

test("no_click_or_raider_stats_under_hp_bar", function()
    local ns, core = setupCore({ owned = { gear = 1, raider = 1 } })
    SlashCmdList.IDLEWOW("")
    for _ = 1, 12 do Stub.fire(core, "OnUpdate", 1 / 60) end
    for _, f in ipairs(Stub.allWidgets) do
        if type(f._text) == "string" then
            truthy(not f._text:find("^Click ") and not f._text:find("Raiders %S+/s"), "stats text: " .. f._text)
        end
    end
end)

local function bossIndex(ns, name)
    for i, b in ipairs(ns.Bosses) do if b.name == name then return i end end
end

test("boss_lift_applied_and_reset", function()
    local ns, core, model = setupCore({})
    IdleWoWDB.boss.index = bossIndex(ns, "Nefarian")
    SlashCmdList.IDLEWOW("")
    truthy(model._pos and model._pos[3] > 0, "Nefarian raised")
    eq(model._zoom, 0.7)
    IdleWoWDB.boss.index = bossIndex(ns, "Garr") -- a boss with default framing
    ns.UI.ShowSpawn()
    eq(model._pos[3], 0); eq(model._zoom, 1)
end)

test("tune_command_adjusts_current_boss_live", function()
    local ns, core, model = setupCore({})
    IdleWoWDB.boss.index = bossIndex(ns, "Onyxia")
    SlashCmdList.IDLEWOW("")
    SlashCmdList.IDLEWOW("tune lift 1.25")
    eq(model._pos[3], 1.25)
    SlashCmdList.IDLEWOW("tune zoom 0.8")
    eq(model._zoom, 0.8)
    local last = Stub.printed[#Stub.printed] or ""
    truthy(last:find("Onyxia") and last:find("zoom = 0.8") and last:find("lift = 1.25"), "prints values: " .. last)
    truthy(IdleWoWFrame:IsShown(), "tune does not toggle the window")
end)

test("tune_without_values_prints_usage", function()
    setupCore({})
    SlashCmdList.IDLEWOW("tune")
    eq(IdleWoWFrame:IsShown(), false)
    truthy((Stub.printed[#Stub.printed] or ""):find("usage"), "usage printed")
end)

test("boss_facing_applied_in_degrees_and_reset", function()
    local ns, core, model = setupCore({})
    local i = bossIndex(ns, "Onyxia")
    ns.Bosses[i].facing = 90
    IdleWoWDB.boss.index = i
    SlashCmdList.IDLEWOW("")
    near(model._facing, math.pi / 2)
    IdleWoWDB.boss.index = bossIndex(ns, "Garr") -- a boss with default framing
    ns.UI.ShowSpawn()
    near(model._facing, math.rad(20)) -- Config.defaultFacing
end)

test("tune_facing", function()
    local ns, core, model = setupCore({})
    IdleWoWDB.boss.index = bossIndex(ns, "Onyxia")
    SlashCmdList.IDLEWOW("")
    SlashCmdList.IDLEWOW("tune facing -45")
    near(model._facing, -math.pi / 4)
    truthy((Stub.printed[#Stub.printed] or ""):find("facing = %-45"), "prints facing")
end)

test("buff_row_shows_current_multiplier", function()
    local ns = setupCore({ owned = { buff = 2 } })
    SlashCmdList.IDLEWOW("")
    local found = false
    for _, w in ipairs(Stub.allWidgets) do
        if type(w._text) == "string" and w._text:find("now x1%.21") then found = true end
    end
    truthy(found, "Buff row shows 'now x1.21'")
end)

test("gear_row_shows_current_click_damage", function()
    setupCore({ owned = { gear = 2, buff = 2 } }) -- (1 + 2) * 1.21 = 3.63
    SlashCmdList.IDLEWOW("")
    local found = false
    for _, w in ipairs(Stub.allWidgets) do
        if type(w._text) == "string" and w._text:find("^Gear.*now 3%.6") then found = true end
    end
    truthy(found, "Gear row shows 'now 3.6'")
end)

test("raider_row_shows_current_dps", function()
    setupCore({ owned = { raider = 3, buff = 1 } }) -- 3 * 1.1 = 3.3
    SlashCmdList.IDLEWOW("")
    local found = false
    for _, w in ipairs(Stub.allWidgets) do
        if type(w._text) == "string" and w._text:find("^Raider.*now 3%.3/s") then found = true end
    end
    truthy(found, "Raider row shows 'now 3.3/s'")
end)

test("xp_shown_in_window", function()
    setupCore({ gold = 10, xp = 12480, owned = {} })
    SlashCmdList.IDLEWOW("")
    local found = false
    for _, w in ipairs(Stub.allWidgets) do
        if w._text == "12,480 / 10.00M XP" then found = true end
    end
    truthy(found, "window shows '12,480 / 10.00M XP'")
end)

test("no_kills_text_under_hp_bar", function()
    setupCore({ kills = 5 })
    SlashCmdList.IDLEWOW("")
    for _, w in ipairs(Stub.allWidgets) do
        if type(w._text) == "string" then truthy(not w._text:find("^Kills"), "found: " .. w._text) end
    end
end)

-- Enhancements in the window ----------------------------------------------------

local function findAll(pred)
    local out = {}
    for _, w in ipairs(Stub.allWidgets) do if pred(w) then out[#out + 1] = w end end
    return out
end

test("enhancement_toggle_hidden_until_unlocked", function()
    setupCore({ owned = { gear = 9 } }); SlashCmdList.IDLEWOW("")
    local t = findAll(function(w) return w.toggleFor == "gear" end)[1]
    truthy(t and not t:IsShown(), "no toggle below 10 Gear")
end)

test("expand_and_buy_enhancement", function()
    setupCore({ owned = { gear = 10 }, gold = 3000 }); SlashCmdList.IDLEWOW("")
    local t = findAll(function(w) return w.toggleFor == "gear" end)[1]
    truthy(t:IsShown(), "toggle shown at 10 Gear")
    local sub = findAll(function(w) return w.enhancement and w.enhancement.id == "crusader" end)[1]
    eq(sub:IsShown(), false)
    Stub.fire(t, "OnClick", "LeftButton")
    eq(sub:IsShown(), true)
    Stub.fire(sub, "OnClick", "LeftButton")
    eq(IdleWoWDB.enhancements.crusader, true); eq(IdleWoWDB.gold, 500)
    eq(sub:IsShown(), false); eq(t:IsShown(), false)
end)

test("expand_grows_scroll_content", function()
    local ns = setupCore({ owned = { gear = 10 } }); SlashCmdList.IDLEWOW("")
    local before = ns.UI._content._height
    Stub.fire(findAll(function(w) return w.toggleFor == "gear" end)[1], "OnClick", "LeftButton")
    truthy(ns.UI._content._height > before, "content grew")
end)

test("crit_floater", function()
    local ns = setupCore({}); SlashCmdList.IDLEWOW("")
    ns.UI.ShowHit(110, false, true)
    eq(#findAll(function(w) return w._text == "110!" end), 1)
end)

local function anchoredTo(w, target)
    for _, p in ipairs(w._points or {}) do if p[2] == target then return true end end
    return false
end

test("toggle_has_fixed_spot_and_text_stops_before_it", function()
    setupCore({ owned = { raider = 10 } }); SlashCmdList.IDLEWOW("")
    local t = findAll(function(w) return w.toggleFor == "raider" end)[1]
    local row = t._parent
    truthy(anchoredTo(t, row), "toggle anchored to the row itself, not the owned count")
    truthy(anchoredTo(row.name, t), "name is bounded by the toggle")
    truthy(anchoredTo(row.desc, t), "description is bounded by the toggle")
end)

test("unaffordable_row_keeps_enhancement_markers_bright", function()
    setupCore({ owned = { gear = 10 }, gold = 0 }); SlashCmdList.IDLEWOW("")
    local t = findAll(function(w) return w.toggleFor == "gear" end)[1]
    local row = t._parent
    eq(row.icon._alpha, 0.5)
    truthy(row._alpha ~= 0.5, "whole row not dimmed")
    truthy(t._alpha ~= 0.5 and row.badge._alpha ~= 0.5, "toggle and badge stay bright")
end)

test("crit_floater_is_bigger", function()
    local ns = setupCore({}); SlashCmdList.IDLEWOW("")
    ns.UI.ShowHit(110, false, true)
    ns.UI.ShowHit(5, false, false)
    local crit = findAll(function(w) return w._text == "110!" end)[1]
    local normal = findAll(function(w) return w._text == "5" end)[1]
    truthy(crit._fontSize and crit._fontSize > 20, "crit uses a bigger font size")
    eq(normal._fontSize, nil)
end)

-- Hidden upgrades and "New!" in the window ------------------------------------------

local function rowFor(id)
    return findAll(function(w) return w.upgrade and w.upgrade.id == id end)[1]
end

test("hidden_upgrade_row_not_shown", function()
    setupCore({ owned = { gear = 9 } }); SlashCmdList.IDLEWOW("")
    eq(rowFor("gear"):IsShown(), true); eq(rowFor("raider"):IsShown(), false); eq(rowFor("buff"):IsShown(), false)
end)

test("new_marker_until_hovered", function()
    local ns = setupCore({ owned = { gear = 9 } }); SlashCmdList.IDLEWOW("")
    IdleWoWDB.owned.gear = 10
    ns.UI.Refresh()
    local raider = rowFor("raider")
    eq(raider:IsShown(), true)
    truthy(raider.name._text:find("New!"), "New! shown: " .. tostring(raider.name._text))
    Stub.fire(raider, "OnEnter")
    eq(IdleWoWDB.seen.raider, true)
    truthy(not raider.name._text:find("New!"), "New! cleared after hover")
end)

test("buying_clears_new_marker", function()
    local ns = setupCore({ owned = { gear = 10 }, gold = 1000, seen = { gear = true } }); SlashCmdList.IDLEWOW("")
    Stub.fire(rowFor("raider"), "OnClick", "LeftButton")
    eq(IdleWoWDB.owned.raider, 1); eq(IdleWoWDB.seen.raider, true)
end)

test("hidden_rows_take_no_space", function()
    local ns = setupCore({ owned = { gear = 1 } }); SlashCmdList.IDLEWOW("")
    local one = ns.UI._content._height
    IdleWoWDB.owned.gear = 10; ns.UI.Refresh()
    truthy(ns.UI._content._height > one, "list grew when Raider appeared")
end)

test("new_marker_not_dimmed_on_unaffordable_row", function()
    local ns = setupCore({ owned = { gear = 10 }, gold = 0, seen = { gear = true } }); SlashCmdList.IDLEWOW("")
    local raider = rowFor("raider")
    truthy(raider.name._text:find("New!"), "raider is new")
    truthy(raider.name._alpha ~= 0.5, "name with New! stays bright")
    eq(raider.icon._alpha, 0.5)
end)

test("reset_button_confirms_then_wipes", function()
    local ns = setupCore({ owned = { gear = 20, raider = 5 }, gold = 999, xp = 999 }); SlashCmdList.IDLEWOW("")
    local db = IdleWoWDB
    local btn = findAll(function(w) return w.isResetButton end)[1]
    truthy(btn, "reset button exists")
    Stub.fire(btn, "OnClick", "LeftButton")
    eq(Stub.popups[#Stub.popups], "IDLEWOW_RESET"); eq(IdleWoWDB.gold, 999) -- nothing yet
    StaticPopupDialogs.IDLEWOW_RESET.OnAccept()
    truthy(IdleWoWDB == db, "same table")
    eq(IdleWoWDB.gold, 0); eq(next(IdleWoWDB.owned), nil)
    eq(rowFor("raider"):IsShown(), false)
end)

test("slash_reset_asks_for_confirmation", function()
    setupCore({ gold = 50 })
    SlashCmdList.IDLEWOW("reset")
    eq(Stub.popups[#Stub.popups], "IDLEWOW_RESET"); eq(IdleWoWDB.gold, 50)
end)

-- Rallying Cry in the window -----------------------------------------------------------

local function rallySetup()
    local ns, core = setupCore({ owned = { gear = 1 } })
    ns.Config.rallyMinInterval, ns.Config.rallyMaxInterval = 0.01, 0.01
    SlashCmdList.IDLEWOW("")
    for _ = 1, 3 do Stub.fire(core, "OnUpdate", 1 / 60) end
    local icon = findAll(function(w) return w.isRallyIcon end)[1]
    return ns, core, icon
end

test("rally_icon_appears_with_right_texture", function()
    local ns, core, icon = rallySetup()
    truthy(icon, "rally icon exists")
    eq(icon:IsShown(), true)
    eq(#findAll(function(w) return w._texture == 134153 end) >= 1, true)
end)

test("rally_icon_click_activates_without_hitting_boss", function()
    local ns, core, icon = rallySetup()
    local hp = IdleWoWDB.boss.hp
    Stub.fire(icon, "OnClick", "LeftButton")
    eq(IdleWoWDB.rally, 10); eq(IdleWoWDB.boss.hp, hp); eq(icon:IsShown(), false)
end)

test("rally_icon_vanishes_after_lifetime", function()
    local ns, core, icon = rallySetup()
    ns.Config.rallyMinInterval, ns.Config.rallyMaxInterval = 1000, 1000
    for _ = 1, 5 * 60 + 5 do Stub.fire(core, "OnUpdate", 1 / 60) end
    eq(icon:IsShown(), false); eq(IdleWoWDB.rally, nil)
end)

test("rally_text_shown_while_active", function()
    local ns, core, icon = rallySetup()
    Stub.fire(icon, "OnClick", "LeftButton")
    for _ = 1, 12 do Stub.fire(core, "OnUpdate", 1 / 60) end
    eq(#findAll(function(w) return type(w._text) == "string" and w._text:find("Rallying Cry") and w:IsShown() end), 1)
    for _ = 1, 11 * 60 do Stub.fire(core, "OnUpdate", 1 / 60) end
    eq(IdleWoWDB.rally, nil)
    eq(#findAll(function(w) return type(w._text) == "string" and w._text:find("Rallying Cry") and w:IsShown() end), 0)
end)

test("rally_text_handles_fractional_multiplier", function()
    local ns, core, icon = rallySetup()
    ns.Config.rallyGoldMultiplier = 1.5
    Stub.fire(icon, "OnClick", "LeftButton")
    eq(#findAll(function(w) return type(w._text) == "string" and w._text:find("x1%.5 gold") end), 1)
end)

-- Leveling Up in the window ------------------------------------------------------------

local function levelUpButton() return findAll(function(w) return w.isLevelUpButton end)[1] end

local function hasText(text)
    for _, w in ipairs(Stub.allWidgets) do
        if w._text == text and w._shown then return true end
    end
    return false
end

test("level_up_button_hidden_below_threshold", function()
    setupCore({ xp = 3.2e6 }); SlashCmdList.IDLEWOW("")
    truthy(levelUpButton(), "button exists"); eq(levelUpButton():IsShown(), false)
    truthy(hasText("3.20M / 10.00M XP"), "XP line shows progress toward 10M")
    local levelLine = findAll(function(w) return w.isLevelText end)[1]
    truthy(levelLine, "level line exists"); eq(levelLine:IsShown(), false)
end)

test("level_up_button_confirms_then_levels", function()
    setupCore({ xp = 47e6, gold = 999, owned = { gear = 5 } }); SlashCmdList.IDLEWOW("")
    local btn = levelUpButton(); eq(btn:IsShown(), true); eq(btn._text, "Level Up +4%")
    truthy(hasText("47.00M XP"), "XP line without a level")
    Stub.fire(btn, "OnEnter")
    Stub.fire(btn, "OnLeave")
    Stub.fire(btn, "OnClick", "LeftButton")
    eq(Stub.popups[#Stub.popups], "IDLEWOW_LEVELUP"); eq(IdleWoWDB.gold, 999)
    StaticPopupDialogs.IDLEWOW_LEVELUP.OnAccept()
    eq(IdleWoWDB.level, 1); eq(IdleWoWDB.gold, 0); eq(next(IdleWoWDB.owned), nil)
    eq(btn:IsShown(), false)
    truthy(hasText("0 XP"), "XP line on its own")
    truthy(hasText("Level 1 (+4%)"), "level line under the XP line")
    truthy(Stub.printed[#Stub.printed]:find("Level 1!"), "prints the new level")
end)

test("level_up_popup_accept_when_unavailable", function()
    setupCore({ xp = 5e6, gold = 50 })
    StaticPopupDialogs.IDLEWOW_LEVELUP.OnAccept()
    eq(IdleWoWDB.gold, 50); eq(IdleWoWDB.level, 0)
end)

test("slash_levelup", function()
    setupCore({ xp = 5e6 })
    SlashCmdList.IDLEWOW("levelup"); eq(#Stub.popups, 0)
    truthy(Stub.printed[#Stub.printed]:find("10.00M XP"), "explains when it unlocks")
    setupCore({ xp = 12e6 })
    SlashCmdList.IDLEWOW("levelup"); eq(Stub.popups[#Stub.popups], "IDLEWOW_LEVELUP")
end)

test("reset_popup_mentions_levels", function()
    setupCore({})
    truthy(StaticPopupDialogs.IDLEWOW_RESET.text:find("levels"), "reset text warns about levels")
end)

-- More upgrades -------------------------------------------------------------------

local function textMatching(pattern)
    for _, w in ipairs(Stub.allWidgets) do
        if type(w._text) == "string" and w._text:find(pattern) then return w end
    end
end

test("squire_floater_is_blue_and_separate", function()
    local ns = setupCore({}); SlashCmdList.IDLEWOW("")
    ns.UI.AddRaiderDamage(7); ns.UI.AddSquireDamage(5)
    for _ = 1, 70 do ns.UI.Update(1 / 60) end
    local sq = findAll(function(w) return w._text == "5" end)[1]
    local rd = findAll(function(w) return w._text == "7" end)[1]
    truthy(sq and rd, "two floaters")
    eq(sq._color[1], 0.4); eq(sq._color[2], 0.75); eq(sq._color[3], 1)
    eq(rd._color[1], 0.85)
end)

test("core_routes_squire_damage", function()
    local ns, core = setupCore({ owned = { squire = 2 } }) -- 1 dps, all of it Squire
    SlashCmdList.IDLEWOW("")
    for _ = 1, 70 do Stub.fire(core, "OnUpdate", 1 / 60) end
    local blue = findAll(function(w) return w._shown and w._color and w._color[1] == 0.4 end)
    local grey = findAll(function(w) return w._shown and w._color and w._color[1] == 0.85 end)
    eq(#blue, 1); eq(#grey, 0)
end)

test("squire_row_shows_dps", function()
    setupCore({ owned = { squire = 4, gear = 2 } }) -- 2 clicks/s * 3 = 6
    SlashCmdList.IDLEWOW("")
    truthy(textMatching("^Squire.*now 6/s"), "Squire row shows 'now 6/s'")
end)

test("loot_council_row_shows_percent", function()
    setupCore({ owned = { lootcouncil = 3 } })
    SlashCmdList.IDLEWOW("")
    truthy(textMatching("^Loot Council.*now 40%%"), "Loot Council row shows 'now 40%'")
end)

test("gold_rate_counts_squires", function()
    setupCore({ owned = { squire = 4, gear = 2 } }) -- 6 dps, all Squire
    SlashCmdList.IDLEWOW("")
    truthy(textMatching("^%+6/sec"), "rate shows +6/sec")
end)
