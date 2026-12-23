-- Runs the addon against a small stand-in for the game. From the repository root:
--   lua5.1 tests/run.lua
local ADDON = "TsaeEssentials"
local failures, checks = 0, 0

local function check(name, actual, expected)
    checks = checks + 1
    if actual ~= expected then
        failures = failures + 1
        io.stderr:write(("FAIL %s: expected %s, got %s\n"):format(name, tostring(expected), tostring(actual)))
    end
end

-- Game stand-in ------------------------------------------------------------
local game = { bindings = {}, actions = {}, macros = {}, inCombat = false, timers = {}, printed = {}, items = {}, itemRequests = {} }

local Widget = {}
Widget.__index = function(_, key)
    return Widget[key] or (key:match("^%u") and function() end or nil)
end
local function newWidget(name)
    return setmetatable({ scripts = {}, shown = true, name = name }, Widget)
end
function Widget:SetScript(script, handler) self.scripts[script] = handler end
function Widget:Show() self.shown = true end
function Widget:Hide() self.shown = false end
function Widget:IsShown() return self.shown end
function Widget:GetName() return self.name end
function Widget:SetText(text) self.text = text end
function Widget:CreateFontString() return newWidget() end
function Widget:CreateTexture() return newWidget() end
function Widget:SetTexture(texture) self.texture = texture end
function Widget:SetShown(shown) self.shown = shown end
function Widget:GetPoint() return "CENTER", nil, "CENTER", 5, 6 end

local frames = {}
function CreateFrame(_, name)
    local frame = newWidget(name)
    table.insert(frames, frame)
    return frame
end
local realPrint = print
-- The game's xpcall passes extra arguments on. Plain Lua 5.1's does not.
local plainXpcall = xpcall
function xpcall(func, handler, ...)
    local arguments, count = { ... }, select("#", ...)
    return plainXpcall(function() return func(unpack(arguments, 1, count)) end, handler)
end
function geterrorhandler() return function(message) error(message, 0) end end
SlashCmdList, UISpecialFrames, UIParent = {}, {}, newWidget()
C_Timer = { After = function(_, callback) table.insert(game.timers, callback) end }
function InCombatLockdown() return game.inCombat end
function GetBindingAction(key) return game.bindings[key] or "" end
function GetBindingText(text) return text end
function GetModifiedClick(action) return action == "SELFCAST" and "ALT" or nil end
C_ActionBar = {
    HasAction = function(slot) return game.actions[slot] ~= nil end,
    GetActionText = function(slot) return game.actions[slot].macro end,
}
function C_ActionBar.GetActionTexture(slot) return "slot" .. slot end
-- Like the real client, returns the spell's id for a macro, not the macro's.
function GetActionInfo(slot)
    local action = game.actions[slot]
    if action.macro then return "macro", 133, "spell" end
    return action.type or "spell", action.id or 133
end
local spells = { [133] = "Fireball", ["fel domination"] = "Fel Domination", ["summon felhunter"] = "Summon Felhunter" }
C_Spell = {
    GetSpellName = function(id) return spells[id] end,
    GetSpellInfo = function(name)
        local spell = spells[name:lower()]
        return spell and { name = spell, iconID = "icon:" .. spell }
    end,
}
C_Item = {
    GetItemNameByID = function(id) return game.items[id] end,
    GetItemIconByID = function(id) return type(id) == "number" and "item" .. id or nil end,
    RequestLoadItemDataByID = function(id) table.insert(game.itemRequests, id) end,
}
function GetInventoryItemID(_, slot) return slot == 13 and 501 or nil end
function GetPetActionInfo(index)
    if index == 1 then return "PET_ACTION_ATTACK", "PET_ATTACK_TEXTURE", true end
    if index == 4 then return "Devour Magic", 99, false end
end
function PetHasActionBar() return not game.noPet end
function GetNumShapeshiftForms() return 1 end
function GetShapeshiftFormInfo(index)
    if index == 1 then return "stance1", true, true, 133 end
end
PET_ACTION_ATTACK, PET_ATTACK_TEXTURE = "Attack", 77
function GetNumMacros() return game.accountMacros or 0, game.characterMacros or 0 end
function GetMacroInfo(index)
    local macro = game.macros[index]
    if macro then return macro[1], 1, macro[2] end
end

-- Edit mode stand-in: frames have one anchor to a screen of 1000 by 800 --------
local SCREEN_WIDTH, SCREEN_HEIGHT = 1000, 800
function UIParent:GetEffectiveScale() return 1 end
function UIParent:GetName() return "UIParent" end
function UIParent:GetCenter() return SCREEN_WIDTH / 2, SCREEN_HEIGHT / 2 end
function UIParent:GetWidth() return SCREEN_WIDTH end
function UIParent:GetHeight() return SCREEN_HEIGHT end
function UIParent:GetLeft() return 0 end
function UIParent:GetRight() return SCREEN_WIDTH end
function UIParent:GetTop() return SCREEN_HEIGHT end
function wipe(target) for key in pairs(target) do target[key] = nil end return target end
function issecretvalue() return false end
function issecurevariable(_, field) return field ~= game.markedField end
function C_Timer.NewTicker(_, callback)
    game.tick = callback
    return { Cancel = function() game.tick = nil end }
end
local eventCallbacks = {}
EventRegistry = {
    RegisterCallback = function(_, event, callback, owner) eventCallbacks[event] = { callback, owner } end,
}
local function trigger(event) eventCallbacks[event][1](eventCallbacks[event][2]) end
EditModeUtil = {
    IsBottomAnchoredActionBar = function(_, frame) return frame.isBar or false end,
    IsRightAnchoredActionBar = function() return false end,
}

-- Fractions of the width and height, from the bottom left.
local POINTS = { TOPLEFT = { 0, 1 }, TOPRIGHT = { 1, 1 }, BOTTOM = { 0.5, 0 }, BOTTOMLEFT = { 0, 0 }, BOTTOMRIGHT = { 1, 0 } }
local INSET = 20 -- the highlighted box is smaller than the frame

local function newSystemFrame(options)
    local frame = newWidget(options.name)
    frame.system, frame.scale, frame.width, frame.height = options.name, options.scale or 1, options.width, options.height
    frame.isManagedFrame, frame.isBar, frame.alwaysUseTopRightAnchor = options.managed, options.bar, options.topRight
    frame.entry = {
        system = options.name,
        anchorInfo = options.anchor,
        isInDefaultPosition = options.default or false,
    }
    function frame:GetScale() return self.scale end
    function frame:GetEffectiveScale() return self.scale end
    function frame:GetSystemName() return options.name end
    function frame:IsInDefaultPosition() return self.entry.isInDefaultPosition end
    function frame:ClearAllPointsBase() self.point = nil end
    function frame:SetPointBase(...) self.point = { ... } end
    function frame:SetPoint() error("edit mode's own SetPoint must not be used") end
    frame.ClearAllPoints = frame.SetPoint
    function frame:IsFrameAnchoredToMe(other) return other.anchoredTo == self end
    function frame:GetPoint(index)
        if index == 1 then return unpack(self.point) end
    end
    function frame:GetRect()
        local point, _, relativePoint, x, y = unpack(self.point)
        local left = POINTS[relativePoint][1] * SCREEN_WIDTH / self.scale + x - POINTS[point][1] * self.width
        local bottom = POINTS[relativePoint][2] * SCREEN_HEIGHT / self.scale + y - POINTS[point][2] * self.height
        return left, bottom, self.width, self.height
    end
    -- What the game does when it applies a layout.
    function frame:ApplySystemAnchor()
        local anchor = self.entry.anchorInfo
        self.point = { anchor.point, UIParent, anchor.relativePoint, anchor.offsetX / self.scale, anchor.offsetY / self.scale }
    end
    frame.Selection = newWidget()
    function frame.Selection:GetEffectiveScale() return frame.scale end
    function frame.Selection:IsVisible() return true end
    function frame.Selection:GetRect()
        local left, bottom, width, height = frame:GetRect()
        return left + INSET, bottom + INSET, width - 2 * INSET, height - INSET
    end
    frame:ApplySystemAnchor()
    return frame
end

local playerFrame = newSystemFrame({ name = "Player Frame", width = 200, height = 100, default = true,
    anchor = { point = "BOTTOMRIGHT", relativeTo = "UIParent", relativePoint = "BOTTOM", offsetX = -103, offsetY = 250 } })
local targetFrame = newSystemFrame({ name = "Target Frame", width = 200, height = 100, scale = 1.25, default = true,
    anchor = { point = "BOTTOMLEFT", relativeTo = "UIParent", relativePoint = "BOTTOM", offsetX = 40, offsetY = 300 } })
local buffFrame = newSystemFrame({ name = "Buff Frame", width = 150, height = 60, scale = 0.8, topRight = true,
    anchor = { point = "TOPRIGHT", relativeTo = "UIParent", relativePoint = "TOPRIGHT", offsetX = -10, offsetY = -10 } })
local actionBar = newSystemFrame({ name = "Action Bar 1", width = 300, height = 60, bar = true, default = true,
    anchor = { point = "BOTTOM", relativeTo = "UIParent", relativePoint = "BOTTOM", offsetX = 0, offsetY = 5 } })
local petFrame = newSystemFrame({ name = "Pet Frame", width = 100, height = 60, managed = true, default = true,
    anchor = { point = "BOTTOM", relativeTo = "UIParent", relativePoint = "BOTTOM", offsetX = 0, offsetY = 200 } })

function Widget:SetAttribute(name, value)
    self.attributes = self.attributes or {}
    self.attributes[name] = value
end
function Widget:HookScript(script, handler) self.scripts[script] = handler end
function Widget:SetEnabled(enabled) self.enabled = enabled end
function Widget:GetText() return self.text end
function Widget:HasFocus() return false end
function Widget:GetStringWidth() return 40 end
function Widget:GetStringHeight() return 10 end
EditModeManagerFrame = newWidget("EditModeManagerFrame")
EditModeManagerFrame.registeredSystemFrames = { playerFrame, targetFrame, buffFrame, actionBar, petFrame }
EditModeManagerFrame.SaveChangesButton = newWidget()
EditModeManagerFrame.LayoutDropdown = newWidget()
EditModeManagerFrame.layoutInfo = { activeLayout = 3 }
EditModeManagerFrame.RevertAllChangesButton = newWidget()
EditModeManagerFrame.Grid = newWidget()
EditModeManagerFrame.Grid:Hide()
function EditModeManagerFrame:IsSnapEnabled() return game.gameSnaps or false end
function IsShiftKeyDown() return game.shift or false end
PixelUtil = { SetWidth = function(line, width) line.width = width end, SetHeight = function(line, height) line.height = height end }
function EditModeManagerFrame:IsEditModeActive() return game.editMode or false end
function EditModeManagerFrame:GetActiveLayoutSystemInfo(system)
    for _, frame in ipairs(self.registeredSystemFrames) do
        if frame.system == system then return frame.entry end
    end
end
EditModeUnsavedChangesDialog = { SaveAndProceedButton = newWidget() }

-- Interface stand-in: a few of the parts it changes ----------------------------
function Widget:SetAlpha(alpha) self.alpha = alpha end
function Widget:IsMouseOver() return self.mouseOver or false end
function Widget:IsMenuOpen() return self.menuOpen or false end
function Widget:SetChecked(checked) self.checked = checked end
function Widget:GetChecked() return self.checked end
function Widget:SetDesaturated(desaturated) self.desaturated = desaturated end
function Widget:SetVertexColor(red) self.brightness = red end
function Widget:GetRegions() return unpack(self.regions) end
local function newPool(...)
    local active = {}
    for _, widget in ipairs({ ... }) do active[widget] = true end
    return { active = active, EnumerateActive = function() return pairs(active) end }
end
function KeybindFrames_InQuickKeybindMode() return game.keybindMode or false end
function GetCursorInfo() return game.cursor end
function hooksecurefunc(object, method, hook)
    local original = object[method]
    object[method] = function(...) original(...) hook(...) end
end
BagsBar, PetActionBar, ChatFrame1 = newWidget(), newWidget(), newWidget()
BagsBar.BorderArt = newWidget()
MicroMenuContainer, MicroMenu = newWidget(), newWidget()
MicroMenu.BorderArt = newWidget()
local talentsButton = newWidget()
talentsButton.FlashBorder = newWidget()
talentsButton.FlashBorder:Hide()
function talentsButton.FlashBorder:IsVisible() return self:IsShown() and talentsButton:IsShown() end
function MicroMenu:GetChildren() return {}, talentsButton end
BagsBar.UpdateDividers = function() end
ChatFrameMenuButton, QuickJoinToastButton = newWidget(), newWidget()
QuickJoinToastButton.displayedToast = nil
MinimapCluster, GameTimeFrame = newWidget(), newWidget()
MinimapCluster.Tracking = newWidget()
MinimapCluster.Tracking.Button = newWidget()
MinimapCluster.ZoneTextButton = { StateTexture = newWidget() }
MinimapCluster.DielFrame = newWidget()
MinimapCluster.DielFrame.Background = newWidget()
MinimapCluster.DielFrame.regions = { MinimapCluster.DielFrame.Background, newWidget() }
MainActionBar = newWidget()
MainActionBar.BorderArt, MainActionBar.EndCaps = newWidget(), { LeftEndCap = { Texture = newWidget() } }
MainActionBar.actionButtons = { { NormalTexture = newWidget(), icon = newWidget() } }
MainActionBar.HorizontalDividersPool, MainActionBar.VerticalDividersPool = newPool(), newPool()
MainActionBar.UpdateDividers = function() end
for _, name in ipairs({ "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight", "MultiBar5", "MultiBar6", "MultiBar7" }) do
    _G[name] = newWidget()
end
for _, bar in ipairs({ MainActionBar, MultiBarBottomLeft, MultiBarBottomRight, MultiBarLeft, MultiBarRight, MultiBar5, MultiBar6, MultiBar7 }) do
    bar.GetShowAllButtons = function(self) return self.showAll or false end
end
SpellFlyout = newWidget()
SpellFlyout:Hide()
C_ActionBar = C_ActionBar or {}
C_ActionBar.HasVehicleActionBar = function() return game.vehicle or false end
C_ActionBar.HasOverrideActionBar = function() return false end
C_ActionBar.HasTempShapeshiftActionBar = function() return game.tempForm or false end
MainMenuBarVehicleLeaveButton = newWidget()
MainMenuBarVehicleLeaveButton:Hide()
BagsBar.HorizontalDividersPool, BagsBar.VerticalDividersPool = newPool(), newPool()
TargetFrame = { TargetFrameContainer = { FrameTexture = newWidget() }, unit = "target", healthbar = newWidget() }
TargetFrame.totFrame = { unit = "targettarget", healthbar = newWidget() }
FocusFrame = { unit = "focus", healthbar = newWidget(), totFrame = { unit = "focustarget", healthbar = newWidget() } }
PlayerFrame = { unit = "player", healthbar = newWidget() }
function Widget:SetStatusBarColor(r, g, b) self.color = r .. " " .. g .. " " .. b end
function Widget:SetStatusBarDesaturated(gray) self.gray = gray end
local classes = { player = "MAGE" } -- of the units that are players
function UnitIsPlayer(unit) return classes[unit] ~= nil end
function UnitClass(unit) return classes[unit], classes[unit] end
function issecretvalue(value) return value == "SECRET" end
RAID_CLASS_COLORS = { MAGE = { r = 0.2, g = 0.8, b = 0.9 }, DRUID = { r = 1, g = 0.5, b = 0 } }
PartyFrame = newWidget()
PartyFrame.PartyMemberFramePool = newPool()

-- Load in .toc order --------------------------------------------------------
local ns = {}
for line in io.lines(ADDON .. "/" .. ADDON .. ".toc") do
    local file = line:match("^([^#%s].-)%s*$")
    if file then
        assert(loadfile(ADDON .. "/" .. file))(ADDON, ns)
    end
end
local function fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end

-- Core -----------------------------------------------------------------------
TsaeEssentialsDB = { modules = { Keybinds = { collapsed = { used = false } } } }
fire("ADDON_LOADED", "SomeOtherAddon")
check("other addons don't initialize us", ns.modules.Keybinds.db, nil)
fire("ADDON_LOADED", ADDON)
check("saved settings survive defaults", ns.modules.Keybinds.db.collapsed.used, false)
check("version is filled in", TsaeEssentialsDB.version, 1)

-- Macro modifiers -------------------------------------------------------------
local function modifiers(body)
    local used, list = ns.GetMacroModifiers(body, GetModifiedClick), {}
    for _, name in ipairs({ "SHIFT", "CTRL", "ALT" }) do
        if used[name] then table.insert(list, name) end
    end
    return table.concat(list, " ")
end
for _, case in ipairs({
    { "/cast Fireball", "" },
    { "#showtooltip\n/cast [mod:shift] Frostbolt; Fireball", "SHIFT" },
    { "#showtooltip Summon Felhunter\n/cast [mod:shift] Fel Domination\n/cast Summon Felhunter\n", "SHIFT" },
    { "/cast [modifier:shift] A; B", "SHIFT" },
    { "/cast [mod:shift/ctrl] A; B", "SHIFT CTRL" },
    { "/cast [mod:lshift] A; B", "SHIFT" },
    { "/cast [mod:ctrlalt] A; B", "" },
    { "/cast [mod] A; B", "SHIFT CTRL ALT" },
    { "/cast [nomod] A; B", "SHIFT CTRL ALT" },
    { "/cast [nomod] A", "" },
    { "/cast [nomod] A;", "" },
    { "/cast [nomod:shift] A; B", "SHIFT" },
    { "/cast [mod:shift,@focus] A; A", "SHIFT" },
    { "/cast [mod:shift,@focus][] A", "SHIFT" },
    { "/cast [harm,mod:alt] A; [help] B; C", "ALT" },
    { "/cast [harm] A; [combat] B; C", "" },
    { "/cast [mod:shift] A\n/cast [mod:ctrl] B\n/cast C", "SHIFT CTRL" },
    { "/stopmacro [mod:shift]\n/cast A", "" },
    { "/stopmacro [nomod:shift]\n/cast A", "SHIFT" },
    { "/cast [MOD:SHIFT] A; B", "SHIFT" },
    { "/cast [ mod:shift ] A; B", "SHIFT" },
    { "/cast [mod:selfcast,@player][] A", "ALT" },
    { "/targetenemy [mod:shift]", "SHIFT" },
    { "/castsequence reset=10/shift A, B", "SHIFT" },
    { "/run if IsShiftKeyDown() then print(1); end", "SHIFT" },
    { "/say mod:shift is nice", "" },
    { "", "" },
}) do
    check("macro: " .. case[1]:gsub("\n", " | "), modifiers(case[1]), case[2])
end

-- What a macro casts -----------------------------------------------------------
for _, case in ipairs({
    { "/cast [mod:shift] Fel Domination\n/cast Summon Felhunter", nil, "Summon Felhunter" },
    { "/cast [mod:shift] Fel Domination\n/cast Summon Felhunter", "SHIFT", "Fel Domination" },
    { "/cast [mod:shift] A; B", nil, "B" },
    { "/cast [mod:shift] A; B", "SHIFT", "A" },
    { "/cast [@mouseover,help][] Heal", nil, "Heal" },
    { "/startattack\n/cast Smite", nil, "Smite" },
    { "/cast [harm] Smite; Heal", nil, nil },
    { "/use 13\n/cast Smite", nil, nil },
    { "/castsequence A, B", nil, nil },
    { "/targetenemy [mod:shift]", "SHIFT", nil },
}) do
    check(("casts (%s): %s"):format(case[2] or "plain", (case[1]:gsub("\n", " | "))), ns.GetMacroAction(case[1], case[2]), case[3])
end

-- Scanner -----------------------------------------------------------------------
local function find(result, key)
    local group, found
    for _, name in ipairs({ "free", "empty", "replace", "remaining", "used" }) do
        for _, entry in ipairs(result[name]) do
            if entry.key == key then
                check(key .. " is listed once", found, nil)
                group, found = name, entry
            end
        end
    end
    return group, found
end

game.bindings = {
    F1 = "ACTIONBUTTON1", F2 = "ACTIONBUTTON2", F3 = "MULTIACTIONBAR1BUTTON3", F5 = "MACRO Direct",
    ["1"] = "ACTIONBUTTON4", ["SHIFT-1"] = "ACTIONPAGE1", V = "NAMEPLATES", ["CTRL-1"] = "BONUSACTIONBUTTON1",
    G = "ACTIONBUTTON6",
}
game.actions = {
    [1] = { macro = "Shifty" }, [63] = { macro = "Twin" }, [4] = { macro = "Shifty" }, [74] = { macro = "Stance" },
    [2] = {}, [6] = { macro = "Gone" },
}
game.accountMacros, game.characterMacros = 2, 3
game.macros = {
    { "Shifty", "/cast [mod:shift] A; B" }, { "Twin", "/cast [mod:shift] A; B" },
    [121] = { "Twin", "/cast [mod:ctrl] A; B" }, [122] = { "Stance", "/cast [mod:alt] A; B" },
    [123] = { "Direct", "/cast [mod:ctrl] A; B" },
}
local result = ns.ScanKeybinds()
check("unbound key is free", (find(result, "Q")), "free")
check("unbound modifier combo is free", (find(result, "SHIFT-Q")), "free")
check("Shift in a macro claims Shift-F1", (find(result, "SHIFT-F1")), "used")
check("same-named macros: first", (find(result, "SHIFT-F3")), "used")
check("same-named macros: second", (find(result, "CTRL-F3")), "used")
check("macro on a stance bar", (find(result, "ALT-F2")), "used")
check("macro bound directly", (find(result, "CTRL-F5")), "used")
check("game function can be replaced", (find(result, "V")), "replace")
check("pet button is an ability", (find(result, "CTRL-1")), "used")
check("page switch can be replaced", (find(result, "SHIFT-1")), "replace")
check("one macro is blocked", #result.blocked, 1)
check("the blocking key is named", result.blocked[1].key, "SHIFT-1")
check("the blocked macro is named", result.blocked[1].detail, 'Stops the Shift part of macro "Shifty"')
game.bindings["SHIFT-1"] = "MULTIACTIONBAR1BUTTON9"
check("a bind to another ability also blocks", #ns.ScanKeybinds().blocked, 1)
game.bindings["SHIFT-1"] = "ACTIONBUTTON4"
check("the same bind with Shift doesn't block", #ns.ScanKeybinds().blocked, 0)
game.bindings["SHIFT-1"] = "ACTIONPAGE1"
check("Alt-F4 is never suggested", (find(result, "ALT-F4")), nil)
check("missing macro is reported", result.unreadableMacros, 1)
game.bindings.B = "ACTIONBUTTON9"
check("empty button has its own list", (find(ns.ScanKeybinds(), "B")), "empty")

-- Layout
game.bindings["ALT-F"] = "MULTIACTIONBAR1BUTTON5"
result = ns.ScanKeybinds()
check("modifiers are written out", select(2, find(result, "ALT-BUTTON4")).text, "Alt-Mouse 4")
check("mouse buttons go under their modifier", select(2, find(result, "ALT-BUTTON4")).group, "Alt")
check("7 is a remaining key", (find(result, "7")), "remaining")
check("a free remaining key says so", select(2, find(result, "7")).detail, "Free")
check("F5 and on are remaining keys", (find(result, "F6")), "remaining")
check("F4 is a good key", (find(result, "F4")), "free")
check("Shift-7 isn't suggested", (find(result, "SHIFT-7")), nil)
check("Shift-F4 isn't suggested", (find(result, "SHIFT-F4")), nil)
check("Ctrl-F1 isn't suggested", (find(result, "CTRL-F1")), nil)
game.bindings["SHIFT-F1"] = "NAMEPLATES"
result = ns.ScanKeybinds()
check("a hidden key can still block a macro", result.blocked[1].key .. result.blocked[2].key, "SHIFT-1SHIFT-F1")
game.bindings["SHIFT-F1"] = nil

-- Names and icons
game.bindings = {
    F1 = "ACTIONBUTTON1", F2 = "ACTIONBUTTON2", F3 = "ACTIONBUTTON3", F4 = "ACTIONBUTTON4", Q = "ACTIONBUTTON5",
    ["CTRL-1"] = "BONUSACTIONBUTTON1", ["CTRL-2"] = "BONUSACTIONBUTTON4", ["CTRL-3"] = "BONUSACTIONBUTTON9",
    E = "SPELL Fel Domination", R = "ACTIONBUTTON6",
}
game.actions = {
    [1] = { macro = "fh" }, [2] = {}, [3] = { type = "item", id = 500 }, [4] = { macro = "trinket" },
    [5] = {}, [77] = { macro = "fh" }, [17] = { macro = "trinket" }, [18] = {},
}
game.accountMacros, game.characterMacros = 2, 0
game.macros = {
    { "fh", "#showtooltip Summon Felhunter\n/cast [mod:shift] Fel Domination\n/cast Summon Felhunter\n" },
    { "trinket", "/use 13" },
}
game.items[501] = "Lucky Charm"
result = ns.ScanKeybinds()
local function shows(key, detail, icon)
    local _, entry = find(result, key)
    check(key .. " name", entry.detail, detail)
    check(key .. " icon", entry.icon, icon)
end
shows("F1", "Summon Felhunter (fh)", "icon:Summon Felhunter")
shows("SHIFT-F1", "Fel Domination (fh)", "icon:Fel Domination")
shows("F2", "Fireball", "slot2")
shows("F3", "Item 500", "slot3")
shows("F4", "Lucky Charm (trinket)", "item501")
shows("Q", "Fireball / Summon Felhunter (fh)", "slot5")
shows("R", "Fireball (page 2)", "slot18")
shows("E", "Fel Domination", "icon:Fel Domination")
shows("CTRL-1", "Attack (pet)", 77)
shows("CTRL-2", "Devour Magic (pet)", 99)
shows("CTRL-3", "Empty pet button 9", nil)
check("an empty pet button is as good as free", (find(result, "CTRL-3")), "empty")
game.bindings["CTRL-4"], game.bindings["CTRL-5"] = "SHAPESHIFTBUTTON1", "SHAPESHIFTBUTTON2"
result = ns.ScanKeybinds()
shows("CTRL-4", "Fireball", "stance1")
check("a stance is an ability", (find(result, "CTRL-4")), "used")
check("an empty stance button is as good as free", (find(result, "CTRL-5")), "empty")
local realPetInfo = GetPetActionInfo
game.noPet, GetPetActionInfo = true, function() end
result = ns.ScanKeybinds()
shows("CTRL-1", "Pet button 1 (no pet out)", nil)
check("without a pet its keys are suggested", (find(result, "CTRL-1")), "empty")
game.noPet, GetPetActionInfo = nil, realPetInfo
game.bindings["CTRL-4"], game.bindings["CTRL-5"] = nil, nil
ns.ScanKeybinds()
check("an unknown item is requested once", table.concat(game.itemRequests, ","), "500")
game.bindings["1"], game.bindings["SHIFT-1"] = "ACTIONBUTTON1", "ACTIONPAGE1"

-- Window -------------------------------------------------------------------------
print = function(message) table.insert(game.printed, message) end
local window = ns.KeybindWindow
game.inCombat = true
SlashCmdList.TSAEESSENTIALS("keys")
check("stays closed in combat", window:IsShown(), false)
game.inCombat = false
SlashCmdList.TSAEESSENTIALS("  KEYS ")
check("opens", window:IsShown(), true)

local function visibleLines()
    local count = 0
    for _, line in ipairs(window.lines) do
        if line.shown then count = count + 1 end
    end
    return count
end
local _, firstFree = next(window.result.free)
check("window has a scan result", firstFree ~= nil, true)
fire("ITEM_DATA_LOAD_RESULT", 999, true)
check("other addons' items don't refresh", #game.timers, 0)
local before, created = visibleLines(), #window.lines
fire("UPDATE_BINDINGS")
fire("ACTIONBAR_SLOT_CHANGED", 1)
check("a burst of events queues one refresh", #game.timers, 1)
game.timers[1]()
check("refresh reuses its lines", #window.lines, created)
check("refresh shows the same lines", visibleLines(), before)
check("the warning is the first section", window.lines[1].left.text:find("block your macros") ~= nil, true)
for _, line in ipairs(window.lines) do
    if line.shown and (line.left.text or ""):find("^%- Free") then
        line.scripts.OnClick()
        break
    end
end
fire("ITEM_DATA_LOAD_RESULT", 500, true)
check("an arrived item name refreshes", #game.timers, 2)
check("collapsing hides lines", visibleLines() < before, true)
check("collapsed state is saved", TsaeEssentialsDB.modules.Keybinds.collapsed.free, true)
SlashCmdList.TSAEESSENTIALS("keys")
check("/tes keys toggles the list", window:IsShown(), false)

-- Interface ------------------------------------------------------------------------
local interface, interfaceWindow, fader = ns.modules.Interface, ns.InterfaceWindow, ns.InterfaceFader
local function pass(seconds) fader.watcher.scripts.OnUpdate(fader.watcher, seconds) end
local function toggle(key, enabled)
    interfaceWindow.checks[key].checked = enabled
    interfaceWindow.checks[key].scripts.OnClick()
end
fire("PLAYER_ENTERING_WORLD")
check("nothing is hidden at first", BagsBar.alpha, nil)
check("nothing is dark at first", MainActionBar.BorderArt.brightness, nil)
check("nothing is watched while all is off", fader.watcher:IsShown(), false)
for _, parts in ipairs({ ns.InterfaceBars, ns.InterfaceHidden, ns.InterfaceDark }) do
    for _, part in ipairs(parts) do check("off by default: " .. part.key, interface.db.enabled[part.key], nil) end
end
SlashCmdList.TSAEESSENTIALS("interface")
check("/tes interface opens the window", interfaceWindow.frame:IsShown(), true)

toggle("bags", true)
pass(0.15)
check("bags fade out", BagsBar.alpha, 0.5)
pass(1)
check("until they are gone", BagsBar.alpha, 0)
check("other parts stay", PetActionBar.alpha, nil)
BagsBar.mouseOver = true
pass(1)
check("the mouse brings them back", BagsBar.alpha, 1)
BagsBar.mouseOver = false
pass(1)
for _, case in ipairs({ { "editMode", true }, { "keybindMode", true }, { "cursor", "item" } }) do
    game[case[1]] = case[2]
    pass(1)
    check("bags show with " .. case[1], BagsBar.alpha, 1)
    game[case[1]] = nil
    pass(1)
    check("and hide after " .. case[1], BagsBar.alpha, 0)
end
toggle("bags", false)
check("turning it off shows them", BagsBar.alpha, 1)
check("and stops watching", fader.watcher:IsShown(), false)

toggle("bar1", true)
toggle("bar4", true)
toggle("pet", true)
pass(1)
check("chosen bars hide", MainActionBar.alpha .. MultiBarRight.alpha .. PetActionBar.alpha, "000")
check("other bars stay", MultiBarLeft.alpha, nil)
MultiBarRight.mouseOver = true
pass(1)
check("the mouse shows only that bar", MultiBarRight.alpha .. MainActionBar.alpha, "10")
MultiBarRight.mouseOver = false
game.inCombat = true
pass(1)
check("bars stay hidden in combat", MultiBarRight.alpha .. MainActionBar.alpha .. PetActionBar.alpha, "000")
toggle("bags", true)
toggle("barsInCombat", true)
pass(1)
check("unless you want them", MultiBarRight.alpha .. MainActionBar.alpha .. PetActionBar.alpha, "111")
check("which is only for bars", BagsBar.alpha, 0)
game.inCombat = false
pass(1)
check("they hide after combat", MultiBarRight.alpha .. MainActionBar.alpha, "00")
toggle("bags", false)
MultiBarRight.showAll = true
pass(1)
check("dragging a spell shows the bar", MultiBarRight.alpha, 1)
MultiBarRight.showAll = false
SpellFlyout.flyoutButton = { bar = MultiBarRight }
SpellFlyout:Show()
pass(1)
check("an open flyout keeps its own bar", MultiBarRight.alpha .. MainActionBar.alpha, "10")
SpellFlyout:Hide()
game.vehicle = true
pass(1)
check("a vehicle shows bar 1", MainActionBar.alpha .. MultiBarRight.alpha, "10")
game.vehicle = false
pass(1)
game.tempForm = true
pass(1)
check("so does a temporary form", MainActionBar.alpha .. MultiBarRight.alpha, "10")
game.tempForm = false
pass(1)
MainMenuBarVehicleLeaveButton:Show()
pass(1)
check("so does the button to land early", MainActionBar.alpha .. MultiBarRight.alpha, "10")
MainMenuBarVehicleLeaveButton:Hide()
pass(1)
check("bar 1 hides again", MainActionBar.alpha, 0)
MultiBarBottomLeft.showAll = true -- the spellbook marks bars 2 to 8 only
pass(1)
check("the spellbook shows bar 1 too", MainActionBar.alpha, 1)
MultiBarBottomLeft.showAll = false
local barsAll = interfaceWindow.sections[1].all
barsAll.checked = true
barsAll.scripts.OnClick()
check("all bars at once", tostring(interface.db.enabled.bar8) .. tostring(interface.db.enabled.stance), "truetrue")
check("only bars", interface.db.enabled.bags, nil)
barsAll.checked = false
barsAll.scripts.OnClick()
check("all bars off shows them", MainActionBar.alpha .. MultiBarRight.alpha .. MultiBar7.alpha, "111")
check("showing in combat isn't part of all", interface.db.enabled.barsInCombat, true)
toggle("barsInCombat", false)

toggle("menu", true)
pass(1)
check("the menu hides", MicroMenuContainer.alpha, 0)
talentsButton.FlashBorder:Show()
pass(1)
check("a pulsing button shows the menu", MicroMenuContainer.alpha, 1)
talentsButton:Hide()
pass(1)
check("a button that isn't in the menu doesn't", MicroMenuContainer.alpha, 0)
talentsButton:Show()
talentsButton.FlashBorder:Hide()

toggle("chat", true)
toggle("minimap", true)
pass(1)
check("chat buttons hide", ChatFrameMenuButton.alpha, 0)
check("minimap buttons hide", MinimapCluster.Tracking.alpha .. GameTimeFrame.alpha, "00")
ChatFrame1.mouseOver, MinimapCluster.Tracking.Button.menuOpen = true, true
pass(1)
check("pointing at the chat shows them", ChatFrameMenuButton.alpha, 1)
check("an open menu keeps its button", MinimapCluster.Tracking.alpha, 1)
ChatFrame1.mouseOver, MinimapCluster.Tracking.Button.menuOpen = false, false
QuickJoinToastButton.displayedToast = {}
pass(1)
check("a group to join shows the chat buttons", QuickJoinToastButton.alpha, 1)
check("a closed menu doesn't", MinimapCluster.Tracking.alpha, 0)
QuickJoinToastButton.displayedToast = nil

toggle("darkBars", true)
local mainButton = MainActionBar.actionButtons[1]
check("borders go dark", mainButton.NormalTexture.brightness, ns.InterfaceBrightness)
check("without their gold", mainButton.NormalTexture.desaturated, true)
check("gryphons too", MainActionBar.EndCaps.LeftEndCap.Texture.brightness, ns.InterfaceBrightness)
check("the menu's border too", MicroMenu.BorderArt.brightness, ns.InterfaceBrightness)
check("icons keep their color", mainButton.icon.brightness, nil)
check("other frames too", TargetFrame.TargetFrameContainer.FrameTexture.brightness, nil)
local divider = newWidget()
divider.regions = { newWidget() }
MainActionBar.HorizontalDividersPool.active[divider] = true
MainActionBar.UpdateDividers()
check("new divider lines go dark", divider.regions[1].brightness, ns.InterfaceBrightness)
toggle("darkUnits", true)
local member = { Texture = newWidget() }
PartyFrame.PartyMemberFramePool.active[member] = true
PartyFrame.scripts.OnShow()
check("new party frames go dark", member.Texture.brightness, ns.InterfaceBrightness)
toggle("darkBars", false)
check("turning it off restores the borders", mainButton.NormalTexture.brightness, 1)
check("and their gold", mainButton.NormalTexture.desaturated, false)

local hideAll, darkAll = interfaceWindow.sections[2].all, interfaceWindow.sections[3].all
local function clickAll(all, enabled)
    all.checked = enabled
    all.scripts.OnClick()
end
toggle("darkUnits", false)
toggle("menu", false)
check("not everything is on", hideAll.checked or darkAll.checked, false)
clickAll(hideAll, true)
for _, part in ipairs(ns.InterfaceHidden) do check("all on: " .. part.key, interface.db.enabled[part.key], true) end
check("the other section stays off", interface.db.enabled.darkUnits, nil)
check("each section shows its own state", tostring(hideAll.checked) .. tostring(darkAll.checked), "truefalse")
toggle("bags", false)
check("one off unticks its section", hideAll.checked, false)
toggle("bags", true)
check("the last one on ticks it", hideAll.checked, true)
clickAll(darkAll, true)
check("the checkboxes follow", interfaceWindow.checks.chat.checked, true)
check("the day and night ring goes dark", MinimapCluster.DielFrame.regions[2].brightness, ns.InterfaceBrightness)
check("but not the symbol in it", MinimapCluster.DielFrame.Background.brightness, nil)
check("it is saved", TsaeEssentialsDB.modules.Interface.enabled.darkCast, true)
clickAll(hideAll, false)
check("one section off leaves the other", tostring(interface.db.enabled.bags) .. tostring(interface.db.enabled.darkCast), "niltrue")
clickAll(darkAll, false)
check("all off", next(interface.db.enabled), nil)
check("off restores everything", TargetFrame.TargetFrameContainer.FrameTexture.brightness .. PetActionBar.alpha, "11")

-- Extra dark
local extraDark = interfaceWindow.checks.extraDark
check("extra dark needs dark borders", extraDark.enabled, false)
toggle("darkUnits", true)
check("and can be used with them", extraDark.enabled, true)
toggle("extraDark", true)
local border = TargetFrame.TargetFrameContainer.FrameTexture
check("extra dark darkens borders that are dark already", border.brightness, ns.InterfaceExtraDarkBrightness)
toggle("darkBars", true)
check("and new ones", MainActionBar.BorderArt.brightness, ns.InterfaceExtraDarkBrightness)
toggle("extraDark", false)
check("without it they are normal dark again", border.brightness, ns.InterfaceBrightness)
toggle("extraDark", true)
toggle("darkUnits", false)
toggle("darkBars", false)
check("without dark borders nothing stays dark", border.brightness .. MainActionBar.BorderArt.brightness, "11")
toggle("extraDark", false)

-- Class-colored health bars
local playerBar, targetBar, totBar = PlayerFrame.healthbar, TargetFrame.healthbar, TargetFrame.totFrame.healthbar
fire("PLAYER_TARGET_CHANGED")
check("health bars start untouched", playerBar.color, nil)
toggle("classColors", true)
check("your own bar gets your class color", playerBar.color .. tostring(playerBar.gray), "0.2 0.8 0.9true")
check("without a target nothing else changes", targetBar.color, nil)
classes.target = "DRUID"
fire("PLAYER_TARGET_CHANGED")
check("a target that is a player too", targetBar.color, "1 0.5 0")
classes.target = nil
fire("PLAYER_TARGET_CHANGED")
check("a creature is green again", targetBar.color .. tostring(targetBar.gray), "1 1 1false")
classes.target = "SECRET"
fire("PLAYER_TARGET_CHANGED")
check("a hidden class stays green", targetBar.color, "1 1 1")
classes.target = nil
classes.targettarget = "MAGE"
local timer = ns.InterfaceHealthBars.timer
timer.scripts.OnUpdate(timer, 0.05)
check("not at every frame", totBar.color, nil)
timer.scripts.OnUpdate(timer, 0.06)
check("a target's target follows shortly after", totBar.color, "0.2 0.8 0.9")
PlayerFrame.unit = "vehicle"
timer.scripts.OnUpdate(timer, 0.2)
check("in a vehicle your frame isn't colored", playerBar.color, "1 1 1")
PlayerFrame.unit = "player"
timer.scripts.OnUpdate(timer, 0.2)
toggle("classColors", false)
check("off puts all bars back", playerBar.color .. totBar.color .. tostring(playerBar.gray), "1 1 11 1 1false")
check("and stops checking", timer:IsShown(), false)
SlashCmdList.TSAEESSENTIALS("interface")
check("/tes interface closes the window", interfaceWindow.frame:IsShown(), false)

local current, old = interface.db, { enabled = { bags = true } }
TsaeEssentialsDB.modules.CleanUI = old
interface:KeepOldSettings()
check("settings from before the rename are kept", interface.db, old)
check("and saved under the new name", TsaeEssentialsDB.modules.Interface, old)
check("the old name is gone", TsaeEssentialsDB.modules.CleanUI, nil)
interface:KeepOldSettings()
check("later logins leave them alone", interface.db, old)
interface.db, TsaeEssentialsDB.modules.Interface = current, current

-- Edit mode ---------------------------------------------------------------------
for _, case in ipairs({ { 0, "0" }, { -0.04, "0" }, { 200, "200" }, { -12.34, "-12.3" }, { 7.96, "8" } }) do
    check("coordinate " .. case[1], ns.FormatCoordinate(case[1]), case[2])
end
game.printed = {}
SlashCmdList.TSAEESSENTIALS("edit")
check("/tes edit explains itself outside edit mode", game.printed[1]:find("/editmode") ~= nil, true)
check("the align window isn't made yet", ns.EditModePanel.frame, nil)

local position, panel = ns.EditModePosition, ns.EditModePanel
local function near(name, actual, expected)
    check(name, math.abs(actual - expected) < 0.001 and expected or actual, expected)
end
local function selectFrame(frame)
    for _, other in ipairs(EditModeManagerFrame.registeredSystemFrames) do other.isSelected = other == frame end
    game.tick()
end
local function enterEditMode()
    game.editMode = true
    trigger("EditMode.Enter")
end
local function exitEditMode(beforeNextFrame)
    game.editMode, game.printed = false, {}
    for _, frame in ipairs(EditModeManagerFrame.registeredSystemFrames) do frame.isSelected = false end
    trigger("EditMode.Exit")
    EditModeManagerFrame.scripts.OnHide()
    if beforeNextFrame then beforeNextFrame() end
    table.remove(game.timers)()
end
local saveButton = EditModeManagerFrame.SaveChangesButton

enterEditMode()
check("the align window opens with edit mode", panel.frame:IsShown(), true)
check("Escape doesn't close it", table.concat(UISpecialFrames, " "):find("EditMode"), nil)
local playerX, playerY = position:Get(playerFrame)
near("X is measured from the center of the screen", playerX, -203)
near("Y is measured from the center of the box", playerY, 250 + 60 - 400)
check("frames show their X and Y", ns.EditModeLabels.byFrame[playerFrame].text.text, "-203, -90")
selectFrame(playerFrame)
check("the fields show the selected frame", panel.x.text, "-203")
check("one frame isn't enough to mirror", panel.mirror.enabled, false)
selectFrame(targetFrame)
check("the frame selected before is the one to align to", panel.reference.text, "Align to: Player Frame")
check("nothing to save yet", saveButton.enabled, nil)
local beforeX, beforeY = position:Get(targetFrame)

panel.mirror.scripts.OnClick()
local x, y = position:Get(targetFrame)
near("mirror flips X, also at another scale", x, 203)
near("mirror copies Y", y, playerY)
check("the save button turns on", saveButton.enabled, true)
check("the layout is untouched before saving", targetFrame.entry.anchorInfo.point, "BOTTOMLEFT")
check("the default position flag too", targetFrame.entry.isInDefaultPosition, true)

panel.undo.scripts.OnClick()
x, y = position:Get(targetFrame)
near("undo restores X", x, beforeX)
near("undo restores Y", y, beforeY)
check("nothing left to undo", panel.undo.enabled, false)
panel.matchX.scripts.OnClick()
x, y = position:Get(targetFrame)
near("same X copies X", x, playerX)
near("same X keeps Y", y, beforeY)
panel.matchY.scripts.OnClick()
x, y = position:Get(targetFrame)
near("same Y copies Y", y, playerY)
near("same Y keeps X", x, playerX)
panel.x.text, panel.y.text = "150", "-60"
panel.x.scripts.OnEnterPressed(panel.x)
x, y = position:Get(targetFrame)
near("typed X", x, 150)
near("typed Y", y, -60)
panel.x.text = "abc"
panel.x.scripts.OnEnterPressed(panel.x)
near("text that isn't a number keeps X", (position:Get(targetFrame)), 150)
panel.x.text = "9999"
panel.x.scripts.OnEnterPressed(panel.x)
near("a frame stays on the screen", (position:Get(targetFrame)), (1000 - 160 * 1.25) / 2)
panel.mirror.scripts.OnClick()

saveButton.scripts.OnMouseDown()
check("saving writes the new anchor", targetFrame.entry.anchorInfo.point, "TOPLEFT")
check("saving clears the default position flag", targetFrame.entry.isInDefaultPosition, false)
game.tick()
check("it counts as unsaved until the game has saved", ns.modules.EditMode.unsaved, true)
trigger("EditMode.SavedLayouts")
game.tick()
check("saved", ns.modules.EditMode.unsaved, false)
targetFrame:ApplySystemAnchor()
x, y = position:Get(targetFrame)
near("the saved layout gives the same X", x, 203)
near("the saved layout gives the same Y", y, playerY)
check("frames that weren't moved keep their anchor", playerFrame.entry.anchorInfo.point, "BOTTOMRIGHT")

selectFrame(buffFrame)
panel.x.text, panel.y.text = "100", "50"
panel.x.scripts.OnEnterPressed(panel.x)
x, y = position:Get(buffFrame)
near("a frame anchored to the right: X", x, 100)
near("a frame anchored to the right: Y", y, 50)
check("it keeps its right anchor", buffFrame.point[1], "TOPRIGHT")
buffFrame:ApplySystemAnchor()
game.tick()
check("reverting in edit mode leaves nothing unsaved", ns.modules.EditMode.unsaved, false)

for _, frame in ipairs({ actionBar, petFrame }) do
    selectFrame(frame)
    check(frame.name .. " in its default spot can't be moved", panel.mirror.enabled, false)
    check(frame.name .. " says why", panel.message.text:find("Drag it once") ~= nil, true)
end
actionBar.entry.isInDefaultPosition = false
selectFrame(actionBar)
check("a dragged action bar can be moved", panel.mirror.enabled, true)
game.inCombat = true
game.tick()
local before = position:Get(actionBar)
panel.mirror.scripts.OnClick()
check("nothing moves in combat", position:Get(actionBar), before)
game.inCombat = false
exitEditMode()
check("a clean exit prints nothing", #game.printed, 0)
check("the align window closes with edit mode", panel.frame:IsShown(), false)
check("updates stop", game.tick, nil)

enterEditMode()
selectFrame(playerFrame)
check("a new session starts without a frame to align to", panel.mirror.enabled, false)
panel.x.text, panel.y.text = "0", "0"
panel.x.scripts.OnEnterPressed(panel.x)
exitEditMode()
check("closing without saving is reported", game.printed[1]:find("without saving") ~= nil, true)
enterEditMode()
saveButton.scripts.OnMouseDown()
playerFrame:ApplySystemAnchor()
selectFrame(playerFrame)
panel.x.text, panel.y.text = "10", "0"
panel.x.scripts.OnEnterPressed(panel.x)
saveButton.scripts.OnMouseDown()
trigger("EditMode.SavedLayouts")
game.markedField = "systemInfo"
exitEditMode()
check("a leftover mark asks for a reload", game.printed[1]:find("/reload") ~= nil, true)
game.printed = {}

-- Snapping and grid ----------------------------------------------------------------
local snapping, grid, watcher = ns.EditModeSnapping, ns.EditModeGrid, nil
game.markedField = nil
enterEditMode()
watcher = ns.modules.EditMode.dragWatcher.scripts.OnUpdate
-- Drags a frame to x, y the way the game does, and drops it.
local function drag(frame, dragX, dragY)
    selectFrame(frame)
    frame.isDragging = true
    position:Set(frame, dragX, dragY)
    position.moved[frame] = nil
    watcher()
    local guideX, guideY = snapping.vertical.shown, snapping.horizontal.shown
    frame.isDragging = false
    watcher()
    local droppedX, droppedY = position:Get(frame)
    return droppedX, droppedY, guideX, guideY
end
local function setOption(setting, value) ns.modules.EditMode:SetOption(setting, value) end
setOption("grid", false)
position:Set(playerFrame, -203, -90)
position:Set(buffFrame, 380, 300)
position:Set(actionBar, 60, -350)
position:Set(petFrame, -400, 200)
position.moved = {}

local guideX, guideY
selectFrame(playerFrame)
x, y, guideX, guideY = drag(targetFrame, 208, -95)
near("dropping near the mirrored spot snaps X", x, 203)
near("and the same height snaps Y", y, -90)
check("both guides showed", guideX and guideY, true)
check("the guides are gone after the drop", snapping.vertical.shown or snapping.horizontal.shown, false)
x, y, guideX, guideY = drag(targetFrame, 130, 100)
near("far from everything nothing snaps: X", x, 130)
near("far from everything nothing snaps: Y", y, 100)
check("and no guide shows", guideX or guideY, false)
x = drag(targetFrame, 5, 100)
near("the center of the screen attracts", x, 0)
game.tick()
check("a snapped frame can be saved", ns.modules.EditMode.unsaved, true)
-- The player frame's box is 160 wide and runs from -283 to -123, the target's is 200 wide.
x = drag(targetFrame, -28, 100)
near("a left side snaps to a right side", x, -23)
game.shift = true
x = drag(targetFrame, 5, 100)
near("Shift places it freely", x, 5)
game.shift, game.gameSnaps = false, true
x = drag(targetFrame, 5, 100)
near("the game's own snapping goes first", x, 5)
game.tick()
check("the window says so", panel.snapText.text:find("turn off") ~= nil, true)
game.gameSnaps = false
playerFrame.anchoredTo = targetFrame
x = drag(targetFrame, -28, 100)
near("a frame that moves along doesn't attract", x, -28)
playerFrame.anchoredTo = nil
game.inCombat = true
local free = position:Get(targetFrame)
targetFrame.isDragging = true
watcher()
targetFrame.isDragging = false
watcher()
near("no snapping in combat", (position:Get(targetFrame)), free)
game.inCombat = false

setOption("grid", true)
check("the grid shows", grid.frame:IsShown(), true)
check("the grid covers the screen of 1000 by 800", grid.lineCount, 51 + 41)
x, y = drag(targetFrame, 144, 97)
near("the grid attracts X", x, 140)
near("the grid attracts Y", y, 100)
panel.spacing.text = "50"
panel.spacing.scripts.OnEnterPressed(panel.spacing)
check("a wider grid has fewer lines", grid.lineCount, 21 + 17)
check("the old lines are hidden", grid.lines[60].shown, false)
panel.spacing.text = "0"
panel.spacing.scripts.OnEnterPressed(panel.spacing)
check("the spacing has a minimum", TsaeEssentialsDB.modules.EditMode.spacing, 5)
panel.spacing.text = "x"
panel.spacing.scripts.OnEnterPressed(panel.spacing)
check("text keeps the spacing", TsaeEssentialsDB.modules.EditMode.spacing, 5)
EditModeManagerFrame.Grid:Show()
game.tick()
check("our grid makes way for the game's", grid.frame:IsShown(), false)
EditModeManagerFrame.Grid:Hide()
game.tick()
check("and comes back", grid.frame:IsShown(), true)
exitEditMode()
check("the grid closes with edit mode", grid.frame:IsShown(), false)
check("the drag watcher stops", ns.modules.EditMode.dragWatcher:IsShown(), false)

-- Save and exit: the game can close edit mode before it tells us about the save.
local function saveAndExit(told)
    enterEditMode()
    selectFrame(targetFrame)
    panel.x.text, panel.y.text = told and "33" or "44", "55"
    panel.x.scripts.OnEnterPressed(panel.x)
    EditModeUnsavedChangesDialog.SaveAndProceedButton.scripts.OnMouseDown()
    exitEditMode(told and function() trigger("EditMode.SavedLayouts") end)
end
saveAndExit(true)
check("Save and exit doesn't claim the moves are lost", #game.printed, 0)
saveAndExit(false)
check("closing without a save still does", game.printed[1]:find("without saving") ~= nil, true)
enterEditMode()
exitEditMode(enterEditMode)
check("opening it again at once keeps the new session", panel.frame:IsShown(), true)
exitEditMode()

-- Resets, layout switches and Quick Keybind Mode ---------------------------------
local module = ns.modules.EditMode
local function moveTo(frame, toX, toY)
    selectFrame(frame)
    panel.x.text, panel.y.text = tostring(toX), tostring(toY)
    panel.x.scripts.OnEnterPressed(panel.x)
end
enterEditMode()
actionBar.entry.isInDefaultPosition = false -- the game notes this when the bar is dragged
moveTo(actionBar, 100, 100)
check("a moved bar is unsaved", module.unsaved, true)
-- Reset: the game marks it default and stacks it on another bar, which is not the
-- anchor in the layout.
actionBar.entry.isInDefaultPosition = true
actionBar.point = { "BOTTOMLEFT", petFrame, "BOTTOMLEFT", 30, 70 }
game.tick()
check("after a reset the bar isn't ours to save", module.unsaved, false)
saveButton.scripts.OnMouseDown()
check("saving leaves it to the game", actionBar.entry.isInDefaultPosition, true)
actionBar:ApplySystemAnchor()

moveTo(playerFrame, 50, 60)
saveButton.scripts.OnMouseDown()
playerFrame.entry.isInDefaultPosition = true
game.tick()
check("a reset after pressing Save without saving counts too", module.unsaved, false)
playerFrame.entry.isInDefaultPosition = false
trigger("EditMode.SavedLayouts")

moveTo(playerFrame, 70, 60)
trigger("EditMode.SavedLayouts")
game.tick()
check("renaming a layout doesn't count as saving our moves", module.unsaved, true)
game.printed = {}
EditModeManagerFrame.LayoutDropdown.scripts.OnMouseDown()
check("opening the layout menu warns", game.printed[1]:find("Save first") ~= nil, true)
game.printed = {}
playerFrame:ApplySystemAnchor()
EditModeManagerFrame.layoutInfo.activeLayout = 4
game.tick()
check("losing moves in a switch is reported", game.printed[1]:find("lost") ~= nil, true)
check("only once", (game.tick() or #game.printed), 1)
check("undo doesn't reach into another layout", panel.undo.enabled, false)
game.printed = {}
EditModeManagerFrame.LayoutDropdown.scripts.OnMouseDown()
check("nothing to warn about anymore", #game.printed, 0)

moveTo(playerFrame, 90, 60)
saveButton.scripts.OnMouseDown()
trigger("EditMode.SavedLayouts")
EditModeManagerFrame.layoutInfo.activeLayout = 5
game.tick()
check("save and switch loses nothing", #game.printed, 0)

moveTo(playerFrame, 95, 60)
EditModeManagerFrame.scripts.OnHide()
check("Quick Keybind Mode hides the align window", panel.frame:IsShown(), false)
check("and the grid", grid.frame:IsShown(), false)
check("and stops updates", game.tick, nil)
EditModeManagerFrame.scripts.OnShow()
check("the align window comes back", panel.frame:IsShown(), true)
check("the grid too", grid.frame:IsShown(), true)
check("with the move still unsaved", module.unsaved, true)
panel.frame:Hide()
EditModeManagerFrame.scripts.OnHide()
EditModeManagerFrame.scripts.OnShow()
check("a window you closed stays closed", panel.frame:IsShown(), false)
playerFrame:ApplySystemAnchor()
game.tick()
exitEditMode()
EditModeManagerFrame.scripts.OnShow()
check("nothing comes back after a real close", panel.frame:IsShown(), false)

-- Main window ----------------------------------------------------------------------
local opened
ns:NewModule("Other", { command = "other", title = "Other module", OnCommand = function(_, rest) opened = rest end })
ns:NewModule("Background", {})
local main = ns.MainWindow
game.inCombat = true
SlashCmdList.TSAEESSENTIALS("")
check("/tes opens the main window, also in combat", main:IsShown(), true)
check("/tes leaves the list closed", window:IsShown(), false)
game.inCombat = false
check("only modules with a command get a button", #main.buttons, 4)
check("a button without a title uses the module's name", main.buttons[1].text, "Keybinds")
check("a button shows the module's title", main.buttons[4].text, "Other module")
main.buttons[1].scripts.OnClick()
check("the Keybinds button opens the list", window:IsShown(), true)
check("the main window stays open", main:IsShown(), true)
main.buttons[1].scripts.OnClick()
check("the Keybinds button closes the list again", window:IsShown(), false)
main.buttons[4].scripts.OnClick()
check("a new module's button runs it", opened, "")
local editButton = main.buttons[2]
check("the edit mode button has its new name", editButton.text, "Enhanced edit mode")
check("only a description takes extra room", main.bottom, 40 + 4 * 38 + 2 * 20)
check("the Edit mode button runs /editmode", editButton.attributes.type .. " " .. editButton.attributes.macrotext, "macro /editmode")
check("the game's own click handler stays in place", editButton.scripts.OnClick, nil)
game.printed, game.inCombat = {}, true
editButton.scripts.PreClick()
check("in combat it says why nothing opens", game.printed[1]:find("combat") ~= nil, true)
game.printed, game.inCombat = {}, false
editButton.scripts.PreClick()
check("out of combat it says nothing", #game.printed, 0)
enterEditMode()
check("the main window makes room for edit mode", main:IsShown(), false)
editButton.scripts.PreClick()
check("with edit mode open the button hides the align window", panel.frame:IsShown(), false)
editButton.scripts.PreClick()
check("and shows it again", panel.frame:IsShown(), true)
game.markedField = "layoutInfo"
exitEditMode()
check("if opening it left a mark, it asks for a reload", game.printed[1]:find("/reload") ~= nil, true)
game.markedField = nil
main:Toggle()
main.frame.scripts.OnDragStop()
check("the main window's position is saved", TsaeEssentialsDB.mainWindow.position.x, 5)
check("the list's position is separate", TsaeEssentialsDB.modules.Keybinds.position, nil)
window.frame.scripts.OnDragStop()
check("the list's position is still saved", TsaeEssentialsDB.modules.Keybinds.position.x, 5)
check("Escape closes the windows", table.concat(UISpecialFrames, " "), "TsaeEssentialsKeybindWindow TsaeEssentialsInterfaceWindow TsaeEssentialsMainWindow")
SlashCmdList.TSAEESSENTIALS("")
check("/tes closes the main window again", main:IsShown(), false)
game.printed = {}
SlashCmdList.TSAEESSENTIALS("help")
check("help lists the command", game.printed[3], "  /tes keys - Find unused keybinds")
print = realPrint

print(("%d checks, %d failed"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
