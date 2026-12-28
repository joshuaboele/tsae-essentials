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
local game = { bindings = {}, actions = {}, macros = {}, inCombat = false, timers = {}, longTimers = {}, printed = {}, items = {}, itemRequests = {} }

local Widget = {}
Widget.__index = function(_, key)
    return Widget[key] or (key:match("^%u") and function() end or nil)
end
local function newWidget(name)
    return setmetatable({ scripts = {}, shown = true, name = name }, Widget)
end
function Widget:SetScript(script, handler) self.scripts[script] = handler end
function Widget:Show()
    local wasShown = self.shown
    self.shown = true
    if not wasShown and self.scripts and self.scripts.OnShow then self.scripts.OnShow(self) end
end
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
C_Timer = { After = function(seconds, callback)
    table.insert(game.timers, callback)
    if seconds > 0 then table.insert(game.longTimers, callback) end
end }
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
    RegisterCallback = function(_, event, callback, owner)
        eventCallbacks[event] = eventCallbacks[event] or {}
        table.insert(eventCallbacks[event], { callback, owner })
    end,
}
local function trigger(event, ...)
    for _, entry in ipairs(eventCallbacks[event]) do entry[1](entry[2], ...) end
end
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
function Widget:GetFrameLevel() return 1 end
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
    if type(object) == "string" then object, method, hook = _G, object, method end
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
function tContains(list, item)
    for _, value in ipairs(list) do if value == item then return true end end
    return false
end
function issecretvalue(value) return value == "SECRET" end
RAID_CLASS_COLORS = { MAGE = { r = 0.2, g = 0.8, b = 0.9 }, DRUID = { r = 1, g = 0.5, b = 0 } }
PartyFrame = newWidget()
PartyFrame.PartyMemberFramePool = newPool()

-- Copy Setup stand-in: the game keeps the layouts, without its three presets ------
Enum = { EditModeLayoutType = { Preset = 0, Account = 1, Character = 2, Override = 3 } }
Constants = { EditModeConsts = { EditModeMaxLayoutsPerType = 5 } }
function CopyTable(source)
    local copy = {}
    for key, value in pairs(source) do copy[key] = type(value) == "table" and CopyTable(value) or value end
    return copy
end
function tAppendAll(list, added)
    for _, item in ipairs(added) do table.insert(list, item) end
end
game.player, game.time, game.layouts, game.activeLayout = "Main", 100, {}, 1
NameUtil = { GetUnmodifiedUnitFullName = function() return game.player end }
game.scale = 1
function UIParent:GetScale() return game.scale end
function UIParent:SetScale(scale) if not game.scaleLocked then game.scale = scale end end
function GetRealmName() return "Realm" end
function time() return game.time end
function ReloadUI() game.reloads = (game.reloads or 0) + 1 end
EditModePresetLayoutManager = {}
function EditModePresetLayoutManager:GetCopyOfPresetLayouts()
    local presets = {}
    for _, name in ipairs({ "Modern", "Classic", "Gamepad" }) do
        table.insert(presets, { layoutName = name, layoutType = 0, systems = {} })
    end
    return presets
end
C_EditMode = {
    GetLayouts = function() return { layouts = CopyTable(game.layouts), activeLayout = game.activeLayout } end,
    IsValidLayoutName = function(name) return #name <= 16 end,
    SaveLayouts = function(info)
        if game.refuseLayouts then error("refused") end
        game.layouts = {}
        for _, layout in ipairs(info.layouts) do
            if layout.layoutType ~= 0 then table.insert(game.layouts, CopyTable(layout)) end
        end
    end,
    OnLayoutAdded = function(index, activate) if activate then game.activeLayout = index end end,
    SetActiveLayout = function(index) game.activeLayout = index end,
}
game.bars = { false, false, false, false, false, false, false }
function GetActionBarToggles() return unpack(game.bars, 1, 7) end
local function setBars(...) game.bars = { ... } end
SetActionBarToggles = setBars
function EditModeManagerFrame:IsInitialized() return true end

-- Chat stand-in: every window draws its messages again when it is marked dirty --------
do
    local function newChatWindow(name, ...)
        local chat = newWidget(name)
        chat.visibleLines, chat.messages, chat.callbacks = {}, { ... }, {}
        for index in ipairs(chat.messages) do chat.visibleLines[index] = newWidget() end
        chat.visibleLines[#chat.messages + 1] = newWidget() -- an empty line has no text
        function chat:AddOnDisplayRefreshedCallback(callback) table.insert(self.callbacks, callback) end
        function chat:MarkDisplayDirty()
            for index, message in ipairs(self.messages) do self.visibleLines[index]:SetText(message) end
            for _, callback in ipairs(self.callbacks) do callback(self) end
        end
        _G[name] = chat
        table.insert(CHAT_FRAMES, name)
        return chat
    end
    CHAT_FRAMES = {}
    newChatWindow("ChatFrame1", "see https://a.com", "hello", "SECRET")
    newChatWindow("ChatFrame2", "https://log.com")
    function IsCombatLog(frame) return frame == ChatFrame2 end
    function FCF_OpenTemporaryWindow() newChatWindow("ChatFrame11", "www.whisper.com") end
end
function GetTime() return game.now or 0 end
-- Raid frames stand-in -----------------------------------------------------------
Enum.EditModeUnitFrameSetting = { FrameSize = "size", RaidGroupDisplayType = "display", RowSize = "row", FrameWidth = "width", FrameHeight = "height" }
Enum.EditModeUnitFrameSystemIndices = { Party = "party", Raid = "raid" }
Enum.RaidGroupDisplayType = { CombineGroupsHorizontal = 3 }
Enum.GameRule = { ForcedPartyFrameScale = 1 }
C_GameRules = {
    IsGameRuleActive = function() return game.forcedScale ~= nil end,
    GetGameRuleAsFloat = function() return game.forcedScale end,
}
PARTY, GROUP_NUMBER, HUD_EDIT_MODE_SETTING_UNIT_FRAME_RAID_STYLE_PARTY_FRAMES = "Party", "Group %d", "Raid-Style Party Frames"
game.instance, game.raidLayout = { type = "none", max = 0, id = 0 }, { groups = true }
function GetInstanceInfo()
    return "Name", game.instance.type, 0, "", game.instance.max, 0, false, game.instance.id, 0
end
function IsInRaid() return game.raid or false end
function IsInGroup() return game.raid or (game.members or 0) > 0 end
function GetNumGroupMembers() return game.members or 0 end
game.shownSize = { party = { 100, 40 }, raid = { 100, 40 } }
function EditModeManagerFrame:GetRaidFrameWidth(system) return game.shownSize[system][1] end
function EditModeManagerFrame:GetRaidFrameHeight(system) return game.shownSize[system][2] end
function EditModeManagerFrame:ShouldRaidFrameShowSeparateGroups() return game.raidLayout.groups end
function EditModeManagerFrame:ShouldRaidFrameUseHorizontalRaidGroups() return game.raidLayout.horizontal or false end
function EditModeManagerFrame:ShouldRaidFrameDisplayBorder() return game.raidLayout.border or false end
function EditModeManagerFrame:UseRaidStylePartyFrames() return game.raidStyle or false end
local function makeRaidSystem(frame, scale, anchor)
    frame.systemInfo, frame.settings = { anchorInfo = anchor }, { size = scale * 100, row = 4, display = 3 }
    function frame:HasSetting(setting) return self.settings[setting] ~= nil end
    function frame:GetSettingValue(setting) return self.settings[setting] end
    function frame:DoesSettingValueEqual(setting, value) return self.settings[setting] == value end
    local function protected() assert(not game.inCombat, "blocked in combat") end
    function frame:SetScaleBase(value) protected() self.scale = value end
    function frame:ClearAllPointsBase() protected() self.point = nil end
    function frame:SetPointBase(...) protected() self.point = { ... } end
    function frame:SetPoint() error("edit mode's own version must not be used") end
    frame.ClearAllPoints, frame.SetScale = frame.SetPoint, frame.SetPoint
    -- What the game does when it applies a layout.
    function frame:ApplySystemAnchor()
        local info = self.systemInfo.anchorInfo
        self.point = { info.point, info.relativeTo, info.relativePoint, info.offsetX / self.scale, info.offsetY / self.scale }
    end
    frame.scale = scale
    frame:ApplySystemAnchor()
end
makeRaidSystem(PartyFrame, 1.5, { point = "TOPLEFT", relativeTo = "CompactRaidFrameManager", relativePoint = "TOPRIGHT", offsetX = 0, offsetY = -7 })
CompactRaidFrameContainer = newWidget()
makeRaidSystem(CompactRaidFrameContainer, 1, { point = "TOPLEFT", relativeTo = "CompactRaidFrameManager", relativePoint = "TOPRIGHT", offsetX = 0, offsetY = -5 })

-- Load in .toc order --------------------------------------------------------
local ns = {}
classes.player = "WARLOCK" -- for the Procs module, which reads it once
for line in io.lines(ADDON .. "/" .. ADDON .. ".toc") do
    local file = line:match("^([^#%s].-)%s*$")
    if file then
        assert(loadfile(ADDON .. "/" .. file))(ADDON, ns)
    end
end
classes.player = "MAGE"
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
check("collapsed state is saved", ns.character.modules.Keybinds.collapsed.free, true)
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
check("it is saved", ns.character.modules.Interface.enabled.darkCast, true)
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
ns.character.modules.CleanUI = old
interface:KeepOldSettings()
check("settings from before the rename are kept", interface.db, old)
check("and saved under the new name", ns.character.modules.Interface, old)
check("the old name is gone", ns.character.modules.CleanUI, nil)
interface:KeepOldSettings()
check("later logins leave them alone", interface.db, old)
interface.db, ns.character.modules.Interface = current, current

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
game.dragFrame = drag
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
check("the spacing has a minimum", ns.character.modules.EditMode.spacing, 5)
panel.spacing.text = "x"
panel.spacing.scripts.OnEnterPressed(panel.spacing)
check("text keeps the spacing", ns.character.modules.EditMode.spacing, 5)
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
-- Graphics ---------------------------------------------------------------------------
local graphics, graphicsWindow, ORIGINAL = ns.modules.Graphics, ns.GraphicsWindow, "7"
local cvars, refuse, perCharacter, unsupported, calls, guid = {}, {}, {}, {}, {}, "Player-A"
for _, setting in ipairs(ns.GraphicsSettings) do cvars[setting.name:lower()] = ORIGINAL end
for _, group in ipairs(ns.QoLToggleGroups) do
    for _, toggle in ipairs(group) do
        cvars[toggle.setting:lower()] = ORIGINAL
        for _, setting in ipairs(toggle.extraSettings or {}) do cvars[setting:lower()] = ORIGINAL end
    end
end
cvars.worldtextminsize = "0" -- a slider, where anything above 0 is on
cvars.msaaquality, cvars.gxapi, cvars.maxfpsloading = "4,0", "auto", nil
C_CVar = {
    GetCVar = function(name) return cvars[name:lower()] end,
    GetCVarDefault = function(name) return name == "cameraFov" and "90" or "0" end,
    GetCVarInfo = function(name) return cvars[name:lower()], "0", false, perCharacter[name] or false end,
    SetCVar = function(name, value) -- a refused change returns nothing, without an error
        check(name .. " is set to text", type(value), "string")
        if refuse[name] then return end
        cvars[name:lower()] = value
        return true
    end,
}
local lighting = true
C_VideoOptions = {
    IsSecondaryLightingSupported = function() return lighting end,
    IsPBRWaterSupported = function() return true end,
    IsSpellVisualDensitySystemSupported = function() return true end,
    IsOutlineModeSupported = function() return true end,
}
function IsGraphicsSettingValueSupported(name) return unsupported[name] end
function IsGraphicsCVarValueSupported(name) return unsupported[name] end
function GetGraphicsAPIs() return "D3D11", "D3D12", "auto" end
function RestartGx() error("a crash here would lose the unsaved values") end
function UpdateWindow() table.insert(calls, "window") end
function UnitGUID() return guid end
local function snapshot()
    local list = {}
    for name, value in pairs(cvars) do table.insert(list, name .. "=" .. value) end
    table.sort(list)
    return table.concat(list, " ")
end
local function click(name) calls = {} graphicsWindow[name].scripts.OnClick() end
local start = snapshot()

fire("PLAYER_LOGIN")
SlashCmdList.TSAEESSENTIALS("graphics")
check("the graphics window opens", graphicsWindow.frame:IsShown(), true)
check("opening it changes nothing", snapshot(), start)
check("there is nothing to revert yet", graphicsWindow.revert.enabled, false)
game.printed, game.inCombat = {}, true
click("balanced")
check("no preset in combat", snapshot(), start)
game.inCombat = false

click("balanced")
check("a preset sets its value", cvars.graphicsshadowquality, "3")
check("particles sit one lower with secondary lighting", cvars.graphicsparticledensity, "3")
check("a preset leaves other settings alone", cvars.cameradistancemaxzoomfactor, ORIGINAL)
check("the window refreshes once", table.concat(calls, " "), "window")
check("it asks for a game restart", graphicsWindow.message.text:find("Restart the game") ~= nil, true)
check("a missing setting is named in chat", game.printed[1]:find("maxFPSLoading") ~= nil, true)
check("the window shows the preset", graphicsWindow.status.text, "Preset: Balanced")
cvars.gamma = "1.5"
SlashCmdList.TSAEESSENTIALS("graphics")
SlashCmdList.TSAEESSENTIALS("graphics")
check("the status counts what differs", graphicsWindow.status.text, "Preset: Balanced, except 1 setting")
cvars.gamma = "1.1"
click("balanced")
check("applying it again refreshes nothing", #calls, 0)
click("maxfps")
check("the other preset takes over", cvars.graphicsshadowquality, "0")
check("shared values don't refresh the window again", #calls, 0)
click("revert")
check("revert goes back to before the first preset", snapshot(), start)
check("reverting refreshes the window too", table.concat(calls, " "), "window")
check("nothing left to revert", graphicsWindow.revert.enabled, false)

-- Changes by hand
click("balanced")
cvars.gamma = "1.4"
click("revert")
check("a value changed by hand is kept", cvars.gamma, "1.4")
click("balanced")
cvars.gamma = "1.6"
click("maxfps")
check("a new preset still sets it", cvars.gamma, "1.1")
click("revert")
check("and revert goes back to the value set by hand", cvars.gamma, "1.6")
cvars.gamma = ORIGINAL
check("everything else is back", snapshot(), start)

-- Refused and unsupported settings
refuse.graphicsSSAO, unsupported.LowLatencyMode, game.printed = true, 20, {}
click("balanced")
check("a refused setting is reported", game.printed[1]:find("Refused by the game: graphicsSSAO") ~= nil, true)
check("an unsupported one is left alone", cvars.lowlatencymode, ORIGINAL)
refuse = { graphicsShadowQuality = true }
click("revert")
check("a refused revert says so", graphicsWindow.message.text:find("Not everything") ~= nil, true)
check("and can be tried again", graphicsWindow.revert.enabled, true)
refuse, unsupported = {}, {}
click("revert")
check("the second try puts it back", snapshot(), start)

-- The ranges in the list
for _, setting in ipairs(ns.GraphicsSettings) do
    for _, preset in ipairs({ "balanced", "maxfps" }) do
        local value = setting[preset]
        if setting.min and setting.name ~= "maxFPS" then -- 300 is meant to be above the menu's range
            check(setting.name .. " is in its range", value >= setting.min and value <= setting.max, true)
        end
    end
end
check("the lowest particle density stays valid", ns.GetGraphicsPresetValue({ name = "graphicsParticleDensity", balanced = 0 }, "balanced"), 0)

-- Settings the game keeps per character
perCharacter.graphicsSSAO = true
click("balanced")
guid, cvars.graphicsssao = "Player-B", "0"
fire("PLAYER_LOGIN")
click("revert")
check("another character's setting is left alone", cvars.graphicsssao, "0")
check("shared settings are reverted from any character", cvars.graphicsshadowquality, ORIGINAL)
guid, cvars.graphicsssao = "Player-A", "3"
fire("PLAYER_LOGIN")
click("revert")
check("the first character still gets its own back", cvars.graphicsssao, ORIGINAL)
lighting = false
click("maxfps")
check("particles without secondary lighting", cvars.graphicsparticledensity, "3")
click("revert")
check("all back at the end", snapshot(), start)
perCharacter = {}

-- QoL
local qolWindow = ns.QoLWindow
SlashCmdList.TSAEESSENTIALS("qol")
check("the QoL window opens", qolWindow.frame:IsShown(), true)
check("opening QoL changes nothing", snapshot(), start)
function Widget:GetChecked() return self.checked end
function Widget:SetChecked(checked) self.checked = checked end
local function rowOf(setting)
    for _, row in ipairs(qolWindow.rows) do
        if row.toggle.setting == setting then return row end
    end
end
local function toggleCheck(checkbox)
    checkbox.checked = not checkbox.checked
    checkbox.scripts.OnClick()
end
local zoom, network, fov = rowOf("cameraDistanceMaxZoomFactor"), rowOf("disableServerNagle"), rowOf("cameraFov")
ns.modules.QoL:Update()
check("toggles start off", zoom.check.checked or qolWindow.all.checked, false)
toggleCheck(zoom.check)
check("a toggle sets its value", cvars.cameradistancemaxzoomfactor, "2")
check("and shows as on", zoom.check.checked, true)
check("it reminds about saving", qolWindow.message.text:find("/reload") ~= nil, true)
click("balanced")
click("revert")
check("reverting graphics leaves QoL on", cvars.cameradistancemaxzoomfactor, "2")
toggleCheck(zoom.check)
check("off puts back the player's own value", snapshot(), start)

-- Already on before the window was used
cvars.disableservernagle, cvars.camerafov = "1", "90"
local own = snapshot()
toggleCheck(qolWindow.all)
check("all on", qolWindow.all.checked and zoom.check.checked and cvars.ffxdeath == "0", true)
toggleCheck(qolWindow.all)
check("all off puts back every own value", snapshot(), own)
check("and says what stays on", qolWindow.message.text:find("2 stay on") ~= nil, true)
toggleCheck(network.check)
check("one toggle can turn off the player's own value", cvars.disableservernagle, "0")
toggleCheck(qolWindow.all)
toggleCheck(qolWindow.all)
check("all off ends at the player's own values", snapshot(), own)
toggleCheck(fov.check)
check("a value that is also the default stays", cvars.camerafov .. tostring(fov.check.checked), "90true")
check("and it says why", qolWindow.message.text:find("stays as it is") ~= nil, true)
toggleCheck(zoom.check)
cvars.cameradistancemaxzoomfactor = "1.5"
ns.modules.QoL:Update()
check("a change in the game's menu shows", zoom.check.checked, false)
toggleCheck(zoom.check)
toggleCheck(zoom.check)
check("and becomes the value to go back to", cvars.cameradistancemaxzoomfactor, "1.5")

refuse.cameraDistanceMaxZoomFactor = true
toggleCheck(zoom.check)
check("a refused toggle stays off", zoom.check.checked, false)
check("a refused toggle is reported", qolWindow.message.text:find("refused") ~= nil, true)
refuse, game.inCombat = {}, true
toggleCheck(zoom.check)
toggleCheck(qolWindow.all)
check("no toggles in combat", cvars.cameradistancemaxzoomfactor, "1.5")
game.inCombat = false
cvars.ffxglow = nil
ns.modules.QoL:Update()
check("a missing setting can't be clicked", rowOf("ffxGlow").check.enabled, false)
cvars.ffxglow = ORIGINAL

-- Values saved by 0.6.0, where the presets changed everything
cvars.cameradistancemaxzoomfactor, cvars.graphicsshadowquality = "2", "3"
perCharacter.UnitNameFriendlyPlayerName, cvars.unitnamefriendlyplayername = true, "1"
TsaeEssentialsDB.backup = nil
TsaeEssentialsDB.modules.Graphics.account = {
    cameraDistanceMaxZoomFactor = { original = "1.9", applied = "2" },
    graphicsShadowQuality = { original = "5", applied = "3" },
}
TsaeEssentialsDB.modules.Graphics.characters = {
    ["Player-A"] = { UnitNameFriendlyPlayerName = { original = "0", applied = "1" } },
}
ns.modules.QoL:Update()
check("what 0.6.0 changed shows as on", zoom.check.checked, true)
click("revert")
check("graphics revert to the value from before 0.6.0", cvars.graphicsshadowquality, "5")
check("and leave QoL alone", cvars.cameradistancemaxzoomfactor, "2")
toggleCheck(zoom.check)
check("QoL goes back to it too", cvars.cameradistancemaxzoomfactor, "1.9")
toggleCheck(rowOf("UnitNameFriendlyPlayerName").check)
check("also per character", cvars.unitnamefriendlyplayername, "0")
check("the old copy is gone", TsaeEssentialsDB.modules.Graphics.account, nil)

-- Toggles that were removed
local saved = TsaeEssentialsDB.backup.account
cvars.ffxnether, cvars.ffxvenari, cvars.ffxlingeringvenari = "0", "0", "1"
saved.ffxNether = { original = "1", applied = "0" }
saved.ffxVenari = { original = "1", applied = "0" }
saved.ffxLingeringVenari = { original = "0.5", applied = "0" } -- changed by hand since
refuse.ffxVenari = true
fire("PLAYER_LOGIN")
check("a removed toggle puts back the old value", cvars.ffxnether, "1")
check("and forgets it", saved.ffxNether, nil)
check("a value set by hand is kept", cvars.ffxlingeringvenari, "1")
check("a refused one stays saved", saved.ffxVenari.original, "1")
refuse = {}
fire("PLAYER_LOGIN")
check("and is put back at the next login", cvars.ffxvenari, "1")
cvars.ffxnether, cvars.ffxvenari, cvars.ffxlingeringvenari = nil, nil, nil
fire("PLAYER_LOGIN")
check("missing settings are skipped", saved.ffxVenari, nil)
check("their toggles are gone", rowOf("ffxNether") or rowOf("ffxVenari") or rowOf("ffxLingeringVenari"), nil)
check("18 toggles are left", #qolWindow.rows, 18)

-- Friendly nameplates
local NAME, BAR = "nameplateuseclasscolorforfriendlyplayerunitnames", "nameplateshowfriendlyclasscolor"
local PLATES, ONLY = "nameplateshowfriendlyplayers", "nameplateshowonlynameforfriendlyplayerunits"
local colors, only = rowOf("nameplateUseClassColorForFriendlyPlayerUnitNames"), rowOf("nameplateShowOnlyNameForFriendlyPlayerUnits")
local plates = rowOf("nameplateShowFriendlyPlayers")
local plainGetCVarBool = GetCVarBool
function GetCVarBool(name) return C_CVar.GetCVar(name) == "1" end
local function setPlates(values) -- name color, bar color, nameplates, only names
    cvars[NAME], cvars[BAR], cvars[PLATES], cvars[ONLY] = values:match("(.)(.)(.)(.)")
    ns.modules.QoL:Update()
end
local function now() return cvars[NAME] .. cvars[BAR] .. cvars[PLATES] .. cvars[ONLY] end
local function shown()
    return (colors.check.checked and "C" or "-") .. (plates.check.checked and "P" or "-") .. (only.check.checked and "O" or "-")
end
local function said(text) return qolWindow.message.text:find(text) ~= nil end
ns.modules.QoL:SetAll(false)
cvars.nameplateshowall = "0"
setPlates("0000")
toggleCheck(colors.check)
check("class colors do names and bars, and turn on nameplates", now() .. shown(), "1110CP-")
check("and it says so", said("is on now too"), true)
toggleCheck(only.check)
check("only names hides the bars", now() .. shown(), "1111CPO")
check("it says when nameplates only show in combat", said("only show in combat"), true)
toggleCheck(colors.check)
check("colors off leaves the names", now() .. shown(), "0011-PO")
check("and drops the hint", said("only show in combat"), false)
toggleCheck(only.check)
toggleCheck(plates.check)
check("all off one by one", now() .. shown(), "0000---")
toggleCheck(colors.check)
toggleCheck(only.check)
ns.modules.QoL:SetAll(false)
check("all off puts everything back", now() .. shown(), "0000---")
cvars.nameplateshowall = "1"
setPlates("0010")
toggleCheck(colors.check)
check("nothing to say when all is visible", qolWindow.message.text:find("nameplates") or qolWindow.message.text:find("too"), nil)
ns.modules.QoL:SetAll(false)
check("nameplates you already had stay on", now(), "0010")

-- The game refuses a part
setPlates("0000")
refuse.nameplateShowFriendlyClassColor = true
toggleCheck(colors.check)
check("a refused part undoes the other", now() .. shown(), "0000---")
check("and is reported", said("refused"), true)
refuse = { nameplateShowFriendlyPlayers = true }
toggleCheck(colors.check)
check("refused nameplates are reported", now() .. tostring(said("To see it")), "1100true")
refuse = { nameplateShowFriendlyClassColor = true }
toggleCheck(colors.check)
check("a part that can't go back is reported", now() .. tostring(said("refused")), "0100true")
refuse = {}
ns.modules.QoL:SetAll(false)
check("and goes back with all off", now(), "0000")

-- One of them changed in the game's own menu since
toggleCheck(colors.check)
setPlates("1010")
check("half on shows as off", shown(), "-P-")
ns.modules.QoL:SetAll(false)
check("all off puts back the rest", now(), "0000")

-- All were the player's own
TsaeEssentialsDB.backup.account = {}
setPlates("1111")
toggleCheck(colors.check)
check("then off drops both colors", now() .. shown(), "0011-PO")
toggleCheck(colors.check)
ns.modules.QoL:SetAll(false)
check("all off leaves the player's own", now() .. tostring(said("already had them")), "1111true")

-- Coming from 0.9.3
local qolDb = ns.character.modules.QoL
local function upgrade(values, ...)
    setPlates(values)
    TsaeEssentialsDB.backup.account, qolDb.mergedClassColorsFor = {}, {}
    for _, name in ipairs({ ... }) do
        TsaeEssentialsDB.backup.account[name] = { original = "0", applied = "1" }
    end
    fire("PLAYER_LOGIN")
    ns.modules.QoL:Update()
end
local NAMES_093 = { "nameplateUseClassColorForFriendlyPlayerUnitNames", "nameplateShowFriendlyPlayers",
    "nameplateShowOnlyNameForFriendlyPlayerUnits" }
upgrade("1011", unpack(NAMES_093))
check("0.9.3's colored names show as on", now() .. shown(), "1111CPO")
ns.modules.QoL:SetAll(false)
check("and all off goes back to before it", now(), "0000")
upgrade("1011", unpack(NAMES_093))
setPlates("1011")
fire("PLAYER_LOGIN")
check("that happens only once", now(), "1011")
guid = "Player-B"
fire("PLAYER_LOGIN")
check("but for each character", now(), "1111")
guid = "Player-A"
game.inCombat = true
upgrade("1011", unpack(NAMES_093))
check("not in combat", now(), "1011")
game.inCombat = false
fire("PLAYER_LOGIN")
check("but at the next login", now(), "1111")
upgrade("1010", NAMES_093[1])
check("visible bars don't change color by themselves", now(), "1010")
toggleCheck(colors.check)
check("one click completes it", now(), "1110")
ns.modules.QoL:SetAll(false)
check("and all off undoes what was changed here", now(), "0010")
upgrade("1011")
check("the player's own colors aren't touched", now(), "1011")
upgrade("0100", "nameplateShowFriendlyClassColor")
ns.modules.QoL:SetAll(false)
check("the old bar color can still be undone", now(), "0000")
cvars[ONLY] = nil
upgrade("1011", unpack(NAMES_093))
cvars[ONLY] = nil
ns.modules.QoL:Update()
check("a missing setting makes its toggle unavailable", only.check.enabled, false)
setPlates("0000")
TsaeEssentialsDB.backup.account = {}

-- The slider
local size = rowOf("WorldTextMinSize")
local function drag(value) size.slider.scripts.OnValueChanged(size.slider, value, true) end
check("the size starts off", tostring(size.check.checked) .. size.value.text, "false0")
toggleCheck(size.check)
check("the checkbox uses the starting value", cvars.worldtextminsize .. size.value.text, "88")
drag(20.7)
check("the slider sets a whole step", cvars.worldtextminsize .. size.value.text, "2020")
toggleCheck(size.check)
check("off puts back the old size", cvars.worldtextminsize .. tostring(size.check.checked), "0false")
toggleCheck(size.check)
check("on again uses the size you picked", cvars.worldtextminsize, "20")
drag(0)
check("the slider at 0 is off", tostring(size.check.checked) .. tostring(size.value.text), "false0")
drag(12)
check("moving it turns it on", tostring(size.check.checked), "true")
size.slider.scripts.OnValueChanged(size.slider, 40, false)
check("only the player's moves count", cvars.worldtextminsize, "12")
game.inCombat = true
drag(30)
check("not in combat", cvars.worldtextminsize .. tostring(said("combat")), "12true")
game.inCombat = false
refuse.WorldTextMinSize = true
drag(30)
check("a refused size is reported", cvars.worldtextminsize .. tostring(said("refused")), "12true")
refuse = {}
ns.modules.QoL:SetAll(false)
check("all off resets the size", cvars.worldtextminsize, "0")
cvars.worldtextminsize = "7"
ns.modules.QoL:Update()
drag(30)
ns.modules.QoL:SetAll(false)
check("all off goes back to your own size", cvars.worldtextminsize .. tostring(size.check.checked), "7true")
toggleCheck(size.check)
check("and off turns that off", cvars.worldtextminsize, "0")
check("and says what your own size was", said("own value was 7"), true)
cvars.worldtextminsize = "8"
TsaeEssentialsDB.backup.account = { WorldTextMinSize = { original = "0", applied = "8" } }
ns.modules.QoL:Update()
check("0.9.3's size shows on the slider", tostring(size.check.checked) .. size.value.text, "true8")
ns.modules.QoL:SetAll(false)
check("and goes back", cvars.worldtextminsize, "0")
GetCVarBool = plainGetCVarBool
SlashCmdList.TSAEESSENTIALS("tweaks")
check("/tes tweaks closes the window", qolWindow.frame:IsShown(), false)
SlashCmdList.TSAEESSENTIALS("graphics")
check("/tes graphics closes the window", graphicsWindow.frame:IsShown(), false)
game.printed = {}

-- Cast bar -------------------------------------------------------------------------
-- A stand-in for the game's cast bar. It keeps its state apart, so a field that the
-- addon sets on the bar itself shows up.
local state = {}
local Region = {}
Region.__index = Region
local function newRegion(parent)
    local region = setmetatable({}, Region)
    state[region] = { parent = parent, shown = true, points = {}, width = 0, height = 0, justify = "CENTER" }
    return region
end
for _, name in ipairs({ "Texture", "Text", "Width", "Height", "FontObject", "Font", "Value", "StatusBarTexture" }) do
    Region["Set" .. name] = function(self, value) state[self][name] = value end
    Region["Get" .. name] = function(self) return state[self][name] end
end
for _, name in ipairs({ "SetTextColor", "SetTexCoord", "SetColorTexture", "SetAllPoints", "SetAlpha", "SetAtlas" }) do
    Region[name] = function() end
end
function Region:Show() state[self].shown = true end
function Region:Hide() state[self].shown = false end
function Region:SetShown(shown) state[self].shown = not not shown end
function Region:IsShown() return state[self].shown end
Region.IsVisible = Region.IsShown
function Region:Play() state[self].playing = true end
function Region:Stop() state[self].playing = false end
function Region:IsPlaying() return state[self].playing or false end
function Region:SetSize(width, height) self:SetWidth(width) self:SetHeight(height) end
function Region:SetJustifyH(justify) state[self].justify = justify end
function Region:GetJustifyH() return state[self].justify end
function Region:ClearAllPoints() state[self].points = {} end
function Region:SetPoint(...) table.insert(state[self].points, { ... }) end
function Region:GetNumPoints() return #state[self].points end
function Region:GetPoint(index) return unpack(state[self].points[index]) end
function Region:SetStatusBarColor(r, g, b) state[self].color = r .. " " .. g .. " " .. b end
function Region:SetMinMaxValues(low, high) state[self].range = { low, high } end
function Region:GetMinMaxValues() return unpack(state[self].range) end
function Region:GetEffectiveScale() return 1 end
function Region:GetAlpha() return 1 end
function Region:IsProtected() return game.castBarProtected or false end
function Region:CreateTexture() return newRegion(self) end

GameFontHighlight = { GetFont = function() return "font" end }
CAST_BAR_CAST_TIME, FAILED, INTERRUPTED = "%.1f sec", "Failed", "Interrupted"
PixelUtil.GetNearestPixelSize = function(size) return size end

local castBar = newRegion()
local GameCastBar = {}
function GameCastBar:UpdateBarFillTexture() self:SetStatusBarTexture("game") self:SetStatusBarColor(1, 1, 1) end
function GameCastBar:UpdateIconShown() self.Icon:SetShown(self.look == "UNITFRAME") end
function GameCastBar:UpdateCastTimeTextShown()
    self.CastTimeText:SetShown(self.showCastTimeSetting and (self.casting or self.channeling or self.isInEditMode))
end
function GameCastBar:UpdateCastTimeText()
    local seconds = self.isInEditMode and 10 or 0
    if self.casting then seconds = self.maxValue - self:GetValue() elseif self.channeling then seconds = self:GetValue() end
    self.CastTimeText:SetText(CAST_BAR_CAST_TIME:format(seconds))
end
function GameCastBar:ShowSpark() self.Spark:Show() self.StandardGlow:Show() end
function GameCastBar:PlayFadeAnim() self.FadeOutAnim:Play() end
function GameCastBar:PlayFinishAnim() self.StandardFinish:Play() end
function GameCastBar:PlayInterruptAnims() self.HoldFadeOutAnim:Play() self.InterruptShakeAnim:Play() self.InterruptSparkAnim:Play() end
function GameCastBar:AnchorSelectionFrame() end
function GameCastBar:UpdateClampOffsets() end
function GameCastBar:UpdateSystemSettingBarSize() end
function GameCastBar:SetLook(look)
    self.look = look
    self:SetSize(look == "CLASSIC" and 208 or 150, look == "CLASSIC" and 11 or 10)
    self.Text:ClearAllPoints()
    self.Text:SetSize(185, 16)
    self.Text:SetPoint("TOP", 0, look == "CLASSIC" and -10 or 3)
    self.Text:SetFontObject(look)
    self.TextBorder:SetShown(look == "CLASSIC")
    self:UpdateIconShown()
end
function GameCastBar:StartCast(name, icon, seconds, isChannel)
    self:UpdateBarFillTexture(false)
    self:ShowSpark()
    self.maxValue = seconds
    self:SetMinMaxValues(0, seconds)
    self:SetValue(isChannel and seconds or 0)
    self:UpdateCastTimeText()
    self.Text:SetText(name)
    self.Icon:SetTexture(icon)
    self.casting, self.channeling = not isChannel or nil, isChannel
    self:UpdateIconShown()
    self:UpdateCastTimeTextShown()
    self:Show()
end
function GameCastBar:Progress(value) self:SetValue(value) self:UpdateCastTimeText() end
function GameCastBar:Finish()
    self:UpdateBarFillTexture(true)
    self.Spark:Hide()
    self.Flash:Show()
    self:PlayFadeAnim()
    self:PlayFinishAnim()
    self.casting, self.channeling = nil, nil
end
function GameCastBar:Fail()
    self:UpdateBarFillTexture(true)
    self:ShowSpark()
    self.Text:SetText(INTERRUPTED)
    self.casting, self.channeling = nil, nil
    self:PlayInterruptAnims()
end
for name, method in pairs(GameCastBar) do castBar[name] = method end
for _, name in ipairs({
    "Border", "TextBorder", "Background", "Icon", "Text", "CastTimeText", "Flash", "Spark", "StandardGlow", "ChannelShadow",
    "FadeOutAnim", "HoldFadeOutAnim", "StandardFinish", "CraftingFinish", "ChannelFinish",
    "InterruptGlowAnim", "InterruptShakeAnim", "InterruptSparkAnim", "Selection",
}) do castBar[name] = newRegion(castBar) end
castBar.Icon:SetSize(16, 16)
castBar.Icon:SetPoint("RIGHT", castBar, "LEFT", -5, 0)
castBar.CastTimeText:SetPoint("LEFT", castBar, "RIGHT", 10, 0)
castBar.CastTimeText:SetFontObject("large")
castBar.editModeSelectionTopOffset, castBar.editModeSelectionBottomOffset = 0, -12
castBar:SetMinMaxValues(0, 1)
castBar:SetLook("CLASSIC")
PlayerCastingBarFrame = castBar

local PURPLE, RED, CLASS = "0.416 0.459 0.831", "0.8 0.15 0.15", "0.2 0.8 0.9"
local function describe(region) -- size, anchors and font
    local parts = { state[region].Width or 0, state[region].Height or 0, tostring(state[region].FontObject), state[region].justify }
    for _, point in ipairs(state[region].points) do
        for index = 1, 5 do table.insert(parts, type(point[index]) == "table" and "bar" or tostring(point[index])) end
    end
    return table.concat(parts, " ")
end
local function look() -- everything that has to come back
    local parts = { castBar:GetWidth(), castBar:GetHeight(), castBar:GetStatusBarTexture() or "", state[castBar].color or "" }
    for _, name in ipairs({ "Text", "CastTimeText", "Icon", "Selection" }) do table.insert(parts, describe(castBar[name])) end
    for _, name in ipairs({ "Border", "TextBorder", "Background", "Icon", "CastTimeText" }) do
        table.insert(parts, name .. tostring(castBar[name]:IsShown()))
    end
    return table.concat(parts, "\n")
end
local function gameSelection(left) -- what the game does in edit mode
    castBar.Selection:ClearAllPoints()
    castBar.Selection:SetPoint("TOPLEFT", castBar, "TOPLEFT", left, 0)
    castBar.Selection:SetPoint("BOTTOMRIGHT", castBar, "BOTTOMRIGHT", 0, -12)
end
local function fields()
    local names = {}
    for name, value in pairs(castBar) do
        if type(value) ~= "function" then table.insert(names, name .. "=" .. tostring(value)) end
    end
    table.sort(names)
    return table.concat(names, " ")
end

gameSelection(0)
castBar:UpdateBarFillTexture(false)
castBar:UpdateCastTimeTextShown()
local original, unhooked = look(), castBar.SetLook
fire("PLAYER_ENTERING_WORLD")
check("the cast bar is left alone at first", look(), original)
check("and not hooked either", castBar.SetLook, unhooked)

SlashCmdList.TSAEESSENTIALS("cast")
local castWindow, castModule = ns.CastBarWindow, ns.modules.CastBar
check("/tes cast opens the window", castWindow.frame:IsShown(), true)
check("the preview shows the color", castWindow.preview.bar.color, PURPLE)
local function set(key, value)
    local box = castWindow.checks[key]
    function box:GetChecked() return value end
    box.scripts.OnClick()
end
local function slide(key, value)
    local slider = castWindow.sliders[key].slider
    slider.scripts.OnValueChanged(slider, value, true)
end

local before = fields()
set("enabled", true)
check("turning it on sets no fields on the game's bar", fields(), before)
check("the bar and icon together have the full width", castBar:GetWidth() + 1 + castBar.Icon:GetWidth(), 260)
check("the bar has the chosen height", castBar:GetHeight(), 18)
check("the game's borders are gone", tostring(castBar.Border:IsShown()) .. tostring(castBar.TextBorder:IsShown()), "falsefalse")
check("the box in edit mode includes the icon", select(4, castBar.Selection:GetPoint(1)), -19)
check("and has no room below", select(5, castBar.Selection:GetPoint(2)), 0)
check("edit mode shows a stand-in icon before the first cast", castBar.Icon:GetTexture(), 134400)

castBar:StartCast("Regrowth", "leaf", 2)
check("a cast keeps our color", state[castBar].color, PURPLE)
check("and our flat texture", castBar:GetStatusBarTexture(), "Interface\\Buttons\\WHITE8X8")
check("it shows the icon", tostring(castBar.Icon:IsShown()) .. castBar.Icon:GetTexture(), "trueleaf")
check("it shows the time, also with the game's option off", castBar.CastTimeText:IsShown(), true)
check("it has no spark", tostring(castBar.Spark:IsShown()) .. tostring(castBar.StandardGlow:IsShown()), "falsefalse")
castBar:Progress(0.9)
check("the time is only a number", castBar.CastTimeText:GetText(), "1.1")
castBar:Finish()
check("the end has no flash", castBar.Flash:IsShown(), false)
check("nor other effects", castBar.StandardFinish:IsPlaying(), false)
check("but still fades out", castBar.FadeOutAnim:IsPlaying(), true)

castBar:StartCast("Blizzard", "ice", 8, true)
castBar:Progress(5.5)
check("a channeled spell counts down", castBar.CastTimeText:GetText(), "5.5")
castBar:StartCast("Regrowth", "leaf", 2)
castBar:Progress(0.5)
castBar:Fail()
check("an interrupted cast is red", state[castBar].color, RED)
check("and full", castBar:GetValue(), 2)
check("without a time", castBar.CastTimeText:GetText(), "")
check("and doesn't shake", castBar.InterruptShakeAnim:IsPlaying(), false)
check("it stays for a moment", castBar.HoldFadeOutAnim:IsPlaying(), true)
castBar:StartCast("Regrowth", "leaf", 2)
check("the next cast has the normal color again", state[castBar].color, PURPLE)
castBar:SetValue("SECRET")
local plainUpdate = ns.CastBarBar.UpdateTime
castBar.CastTimeText:SetText("game's text")
plainUpdate(ns.CastBarBar)
check("a hidden time keeps the game's text", castBar.CastTimeText:GetText(), "game's text")
castBar:SetValue(0)

set("classColor", true)
check("class color applies during a cast", state[castBar].color, CLASS)
castBar:StartCast("Regrowth", "leaf", 2)
check("and stays on the next one", state[castBar].color, CLASS)
check("the preview has it too", castWindow.preview.bar.color, CLASS)
set("classColor", false)
slide("width", 300.4)
slide("height", 24)
check("the sliders set the size", castBar:GetWidth() + 1 + castBar.Icon:GetWidth() .. " " .. castBar:GetHeight(), "300 24")
check("the window shows the number", castWindow.sliders.width.value.text, 300)

castBar:SetLook("CLASSIC")
check("our size survives when the game sets its own", castBar:GetHeight(), 24)
fire("PLAYER_ENTERING_WORLD")
castBar:Finish()
castBar:UpdateCastTimeTextShown()
set("enabled", false)
gameSelection(0)
check("off brings back the game's look", look(), original)
castBar:StartCast("Regrowth", "leaf", 2)
check("also for the next cast", castBar:GetStatusBarTexture() .. tostring(castBar.Spark:IsShown()), "gametrue")
castBar:Finish()

-- Locked to the player frame while our look is on.
set("enabled", true)
castBar.attachedToPlayerFrame = true
castBar:SetLook("UNITFRAME")
check("locked to the player frame it keeps our size", castBar:GetHeight(), 24)
set("enabled", false)
check("off then gives the game's small size", castBar:GetWidth() .. " " .. castBar:GetHeight(), "150 10")
check("with its icon and without the name's border", tostring(castBar.Icon:IsShown()) .. tostring(castBar.TextBorder:IsShown()), "truefalse")
check("and the name where the game had it", castBar.Text:GetFontObject() .. select(3, castBar.Text:GetPoint(1)), "UNITFRAME3")
check("and the game's box", select(4, castBar.Selection:GetPoint(1)) .. " " .. select(5, castBar.Selection:GetPoint(2)), "-20 -12")
castBar.attachedToPlayerFrame = false
castBar:SetLook("CLASSIC")

-- When a protected frame is attached to the bar, its size can't change in combat.
game.inCombat, game.castBarProtected, game.printed = true, true, {}
set("enabled", true)
check("in combat a protected bar waits", castBar:GetHeight(), 11)
check("and the chat says so", game.printed[1]:find("after combat") ~= nil, true)
game.inCombat = false
fire("PLAYER_REGEN_ENABLED")
check("after combat it changes", castBar:GetHeight(), 24)
game.castBarProtected = false
set("enabled", false)
castModule.db.width, castModule.db.height = 260, 18
SlashCmdList.TSAEESSENTIALS("cast")
check("/tes cast closes the window", castWindow.frame:IsShown(), false)
game.printed = {}

-- Procs ------------------------------------------------------------------------------
-- A stand-in for the game's aura container, as strict as Blizzard's: slot names are
-- unique, enabled is a boolean, and a slot's frame can't be touched once it is made.
local slotFrames, slotStates, slotSpells, sounds, soundRefused = {}, {}, {}, {}, false
local plainCreateFrame = CreateFrame
function Widget:GetFrameLevel() return 1 end
function Widget:HookScript(script, handler) self.scripts[script] = handler end
local function newAnimated(sealed)
    local frame = newWidget()
    local function guard(name, store)
        frame[name] = function(self, ...)
            if self.sealed then error("touched a sealed frame: " .. name) end
            if store then self[store] = { ... } end
        end
    end
    guard("SetSize", "size") guard("SetPoint", "point") guard("ClearAllPoints") guard("EnableMouse", "mouse")
    guard("AddAuraShownAnimation", "shownAnimation") guard("SetFrameLevel", "level")
    function frame:SetApplicationBar(bar, options)
        if self.sealed then error("touched a sealed frame: SetApplicationBar") end
        assert(bar.kind == "StatusBar" and bar.parent == self, "the bar must be a StatusBar in the frame")
        self.bar, self.minStacks = bar, options.minApplications
        self.art = bar.art
    end
    function frame:CreateTexture()
        local texture = newWidget()
        function texture:SetTexCoord(left) self.mirrored = left == 1 end
        function texture:CreateAnimationGroup()
            return { SetLooping = function() end, Play = function(group) group.plays = (group.plays or 0) + 1 end,
                CreateAnimation = function() return newWidget() end }
        end
        self.art = texture
        return texture
    end
    return frame
end
function CreateFrame(kind, name, parent, template)
    if kind ~= "AuraContainer" then
        local frame = newAnimated()
        frame.name, frame.kind, frame.parent = name, kind, parent
        table.insert(frames, frame)
        return frame
    end
    check("the container uses Blizzard's template", template, "CustomAuraContainerTemplate")
    return {
        SetAllPoints = function() end,
        SetUnit = function(_, unit) check("it watches the player", unit, "player") end,
        AddAuraSlot = function(_, slot, filter, options)
            assert(slotFrames[slot] == nil and filter == "HELPFUL")
            local frame = newAnimated()
            options.initializeFrame(frame)
            frame.sealed = true
            slotFrames[slot], slotStates[slot], slotSpells[slot] = frame, true, options.candidateFilters.includeSpellIDs
        end,
        SetAuraSlotEnabled = function(_, slot, enabled)
            assert(type(enabled) == "boolean" and slotFrames[slot])
            slotStates[slot] = enabled
        end,
    }
end
Enum = Enum or {}
Enum.UnitAuraSoundTrigger = { Added = 0 }
C_UnitAuras = {
    AddAuraSound = function(_, sound)
        if soundRefused then return nil end
        table.insert(sounds, sound)
        sound.on = true
        return #sounds
    end,
    RemoveAuraSound = function(id) sounds[id].on = false end,
}
local played = 0
function PlaySoundFile() played = played + 1 return true end
local gameAlerts, plainGetCVar = { displaySpellActivationOverlays = "1", spellActivationOverlayOpacity = "0.65" }, C_CVar.GetCVar
function C_CVar.GetCVar(name) return gameAlerts[name] or plainGetCVar(name) end
function C_CVar.GetCVarBool(name) return C_CVar.GetCVar(name) == "1" end
local function soundsOn()
    local spellIDs = {}
    for _, sound in ipairs(sounds) do if sound.on then table.insert(spellIDs, sound.spellID) end end
    table.sort(spellIDs)
    return table.concat(spellIDs, " ")
end
local function slotsOn()
    return tostring(slotStates.shadowTranceLEFT) .. " " .. tostring(slotStates.shadowTranceRIGHT) .. " " .. tostring(slotStates.decimationTOP)
end

-- Talents as the game gives them: a tree of nodes with entries, for each spec.
local talentSpec, learnedTalents = 1, { { Nightfall = true }, { Decimation = true } }
local talentNames = { "Nightfall", "Decimation" }
C_SpecializationInfo = {
    GetActiveSpecGroup = function() return talentSpec end,
    GetCombatConfigIDForSpecGroup = function(group) return 100 + group end,
}
C_Traits = {
    GetConfigInfo = function() return { treeIDs = { 7 } } end,
    GetTreeNodes = function() return { 1, 2, 3 } end,
    GetNodeInfo = function(configID, nodeID)
        if nodeID == 3 then return nil end
        local learned = learnedTalents[configID - 100][talentNames[nodeID]]
        return { entryIDs = { nodeID }, entryIDsWithCommittedRanks = learned and { nodeID } or {} }
    end,
    GetEntryInfo = function(_, entryID) return { definitionID = entryID } end,
    GetDefinitionInfo = function(definitionID) return { spellID = 9000 + definitionID } end,
}
local plainGetSpellName = C_Spell.GetSpellName
function C_Spell.GetSpellName(id) return talentNames[id - 9000] or plainGetSpellName(id) end

local procs, procWindow = ns.modules.Procs, ns.ProcsWindow
fire("PLAYER_LOGIN")
check("procs are off at first", next(slotFrames), nil)
SlashCmdList.TSAEESSENTIALS("procs")
check("/tes procs opens the window", procWindow.frame:IsShown(), true)
local function procTexts()
    return procWindow.labels.shadowTrance.text .. ", " .. procWindow.labels.decimation.text
end
check("the window says which talent is missing", procTexts(), "Shadow Trance, Decimation - needs Decimation")
talentSpec = 2
fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
check("it follows a spec switch", procTexts(), "Shadow Trance - needs Nightfall, Decimation")
learnedTalents[2].Nightfall = true
fire("TRAIT_CONFIG_UPDATED", 102)
check("and a new talent", procTexts(), "Shadow Trance, Decimation")
talentNames = { "Einbruch der Nacht", "Dezimierung" }
learnedTalents[2] = {}
fire("PLAYER_TALENT_UPDATE")
check("in another language it says nothing", procTexts(), "Shadow Trance, Decimation")
local function tick(key, value)
    local box = procWindow.checks[key]
    function box:GetChecked() return value end
    box.scripts.OnClick()
end
tick("enabled", true)
check("turning it on makes all slots", slotsOn(), "true true true")
check("for the right buffs", next(slotSpells.shadowTranceLEFT) .. " " .. next(slotSpells.shadowTranceRIGHT) .. " " .. next(slotSpells.decimationTOP), "17941 17941 440873")
check("the art takes no clicks", slotFrames.shadowTranceLEFT.mouse[1], false)
check("left is the plain art", slotFrames.shadowTranceLEFT.art.texture .. tostring(slotFrames.shadowTranceLEFT.art.mirrored), "449492nil")
check("right is mirrored", slotFrames.shadowTranceRIGHT.art.mirrored, true)
check("left sits left of the anchor", slotFrames.shadowTranceLEFT.point[1] .. slotFrames.shadowTranceLEFT.point[3], "RIGHTLEFT")
check("it fades in", slotFrames.shadowTranceLEFT.shownAnimation[1] ~= nil, true)
check("the game plays the sounds", soundsOn(), "17941 440873")

-- Size, opacity and distance never touch the slots, so they also work in combat.
local anchor = ns.ProcArt:GetAnchor()
function anchor:SetScale(scale) self.scale = scale end
function anchor:SetSize(width) self.size = { width } end
local function slideProc(key, value)
    local slider = procWindow.sliders[key].slider
    slider.scripts.OnValueChanged(slider, value, true)
end
slideProc("size", 200) slideProc("opacity", 50) slideProc("distance", 150)
check("the sliders change the anchor", anchor.scale .. " " .. anchor.alpha .. " " .. anchor.size[1], "2 0.5 150")
check("the window shows the values", procWindow.sliders.size.value.text .. " " .. procWindow.sliders.distance.value.text, "200% 150")

tick("decimation", false)
check("one proc off", slotsOn() .. " " .. soundsOn(), "true true false 17941")
tick("sound", false)
check("sound off", soundsOn(), "")
game.inCombat = true
local asked = #sounds
tick("sound", true)
fire("CVAR_UPDATE", "anything", "1")
check("in combat we don't ask for a sound", #sounds, asked)
game.inCombat = false
fire("PLAYER_REGEN_ENABLED")
check("after combat we do", soundsOn(), "17941")
tick("sound", false)
soundRefused = true
tick("sound", true)
soundRefused = false
fire("PLAYER_REGEN_ENABLED")
check("a refused sound comes after combat", soundsOn(), "17941")
tick("decimation", true)

-- No double art.
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 5, 6)
check("another alert of the game changes nothing", slotsOn(), "true true true")
fire("SPELL_ACTIVATION_OVERLAY_SHOW", "SECRET", "SECRET")
check("nor does one we can't read", slotsOn(), "true true true")
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 17941, 449492)
check("when the game shows a proc, ours goes away with its sound", slotsOn() .. " " .. soundsOn(), "false false true 440873")
gameAlerts.spellActivationOverlayOpacity = "0"
fire("CVAR_UPDATE", "spellActivationOverlayOpacity", "0")
check("with the game's alerts turned off, ours is back", slotsOn() .. " " .. soundsOn(), "true true true 17941 440873")
gameAlerts.spellActivationOverlayOpacity = "1"
fire("CVAR_UPDATE", "spellActivationOverlayOpacity", "1")
check("and away again", slotsOn(), "false false true")
ns.ProcAlerts.sentByGame = {}
fire("CVAR_UPDATE", "anything", "1")
fire("SPELL_ACTIVATION_OVERLAY_SHOW", 999, 449492)
check("the same art for another spell doesn't count", slotsOn(), "true true true")
fire("SPELL_ACTIVATION_OVERLAY_SHOW", "SECRET", 449492)
check("unless the spell is secret", slotsOn(), "false false true")

-- Preview
function previewed(key) return procWindow.previews[key] ~= nil and procWindow.previews[key]:IsShown() end
tick("decimation", false)
procWindow.previewButton.scripts.OnClick()
check("the preview shows ticked procs only", tostring(previewed("shadowTrance")) .. tostring(previewed("decimation")), "truefalse")
check("with its sound", played, 1)
check("the button stops it", procWindow.previewButton.text, "Stop preview")
tick("decimation", true)
check("a proc ticked meanwhile joins in", previewed("decimation"), true)
procWindow.frame.scripts.OnHide()
check("closing the window ends the preview", tostring(previewed("shadowTrance")) .. tostring(previewed("decimation")), "falsefalse")

ns.ProcAlerts.sentByGame = {}
tick("enabled", false)
check("off means off", slotsOn() .. " " .. soundsOn(), "false false false ")
SlashCmdList.TSAEESSENTIALS("procs")
check("/tes procs closes the window", procWindow.frame:IsShown(), false)

-- Your own procs
do
local plainWidgetCreate, dropdowns, requested = CreateFrame, {}, {}
function CreateFrame(kind, ...)
    local frame = plainWidgetCreate(kind, ...)
    if kind == "DropdownButton" then
        table.insert(dropdowns, frame)
        function frame:SetupMenu(generator)
            self.generate = generator
        end
        function frame:GenerateMenu() self.updated = true end
        function frame:Pick(text)
            self.generate(self, { SetScrollMode = function() end, CreateRadio = function(_, label, isSelected, setSelected, data)
                if label == text then
                    setSelected(data)
                    check("the menu marks what you picked: " .. text, isSelected(data), true)
                end
            end })
        end
    elseif kind == "EditBox" then
        function frame:GetText() return self.text or "" end
        function frame:SetText(text) self.text = text self.scripts.OnTextChanged(self) end
    end
    return frame
end
local ownNames = { [111] = "Lucky", [222] = "Brave" }
local exists = { [111] = true, [222] = true, [333] = true, [444] = true, [17941] = true }
local oldExist, oldTexture, oldName, oldRequest = C_Spell.DoesSpellExist, C_Spell.GetSpellTexture, C_Spell.GetSpellName, C_Spell.RequestLoadSpellData
function C_Spell.DoesSpellExist(id) return exists[id] or false end
function C_Spell.GetSpellTexture(id) return id + 1000 end
function C_Spell.GetSpellName(id) return ownNames[id] end
function C_Spell.RequestLoadSpellData(id) table.insert(requested, id) end
SlashCmdList.TSAEESSENTIALS("procs")
tick("enabled", true)
procWindow.ownButton.scripts.OnClick()
local ownWindow = ns.OwnProcsWindow
local ownSettings = procs.db
ownWindow.frame.scripts.OnShow()
local function typed(id) ownWindow.field:SetText(id) return ownWindow.name.text .. " " .. tostring(ownWindow.save.enabled) end
check("no warning while procs are on", ownWindow.offText:IsShown(), false)
tick("enabled", false)
check("a warning while they are off", ownWindow.offText:IsShown(), true)
tick("enabled", true)
check("the own window opens", ownWindow.frame:IsShown(), true)
check("an empty field can't be added", typed(""), " false")
check("an unknown ID", typed("999"), "No spell has this ID false")
check("one of the class", typed("17941"), "Already in your class list false")
check("a name that isn't there yet", typed("333"), "Looking it up... false")
fire("SPELL_DATA_LOAD_RESULT", 5, true)
check("another spell's answer changes nothing", ownWindow.name.text, "Looking it up...")
ownNames[333] = "Late"
fire("SPELL_DATA_LOAD_RESULT", 333, true)
check("the name arrives", ownWindow.name.text .. tostring(ownWindow.save.enabled), "Latetrue")
typed("444")
fire("SPELL_DATA_LOAD_RESULT", 444, false)
check("no name at all", ownWindow.name.text, "This spell has no name")
function C_Spell.RequestLoadSpellData(id)
    ownNames[id] = "Quick"
    fire("SPELL_DATA_LOAD_RESULT", id, true)
end
exists[555] = true
check("an answer right away", typed("555"), "Quick true")
check("each is asked for once", table.concat(requested, " "), "333 444")
check("a good one", typed("111"), "Lucky true")
check("with its icon", ownWindow.icon.texture, 1111)
dropdowns[1]:Pick("Purple star")
dropdowns[2]:Pick("Above")
local shownArt = 0
for _, art in pairs(ownWindow.arts) do if art:IsShown() then shownArt = shownArt + 1 end end
check("only the picked art shows", shownArt .. tostring(ownWindow.arts["449492TOP"]:IsShown()), "1true")
game.inCombat = true
ownWindow.save.scripts.OnClick()
check("not in combat", #ownSettings.own .. ownWindow.field.text, "0111")
game.inCombat = false
ownWindow.save.scripts.OnClick()
check("added and ticked", #ownSettings.own .. tostring(ownSettings.procs.own111), "1true")
check("the field is empty again", ownWindow.field.text, "")
check("it has a slot", tostring(slotStates.own111TOP) .. next(slotSpells.own111TOP), "true111")
check("and a sound", soundsOn():find("111", 1, true) ~= nil, true)
check("it is in the list", ownWindow.rows[1].label.text, "Lucky (111)")
ownWindow.rows[1].edit.scripts.OnClick()
check("Edit loads it", ownWindow.field.text .. ownWindow.save.text .. ownWindow.place, "111SaveTOP")
dropdowns[2]:Pick("Left and right")
check("nothing changes before Save", slotStates.own111TOP, true)
ownWindow.save.scripts.OnClick()
check("Save changes the one you have", #ownSettings.own .. ownSettings.own[1].place, "1SIDES")
check("the old art is off, the new on", tostring(slotStates.own111TOP) .. tostring(slotStates.own111LEFTv2) .. tostring(slotStates.own111RIGHTv2), "falsetruetrue")
ownWindow.rows[1].check.GetChecked = function() return false end
ownWindow.rows[1].check.scripts.OnClick()
check("unticked", tostring(slotStates.own111LEFTv2) .. tostring(soundsOn():find("111", 1, true)), "falsenil")
ownSettings.procs.own111 = true
procs:Refresh()
procWindow.previewButton.scripts.OnClick()
check("the preview has it too", procWindow.previews.own111:IsShown(), true)
ownWindow.rows[1].remove.scripts.OnClick()
check("removed", #ownSettings.own .. tostring(ownSettings.procs.own111) .. tostring(slotStates.own111LEFTv2) .. tostring(soundsOn():find("111", 1, true)), "0nilfalsenil")
check("also from the list and the preview", tostring(ownWindow.rows[1]:IsShown()) .. tostring(procWindow.previews.own111:IsShown()), "falsefalse")
typed("111")
ownWindow.save.scripts.OnClick()
check("it can come back", tostring(slotStates.own111LEFTv2) .. tostring(soundsOn():find("111", 1, true) ~= nil), "truetrue")
for id = 1001, 1011 do exists[id], ownNames[id] = true, "Many" typed(tostring(id)) ownWindow.save.scripts.OnClick() end
check("twelve at most", #ownSettings.own .. typed("222"), "1212 is the most you can have false")
check("but you can still change one", typed("111"), "Lucky true")
for _ = 1, 12 do procs:RemoveOwn(ownSettings.own[1].spellID) end
check("all removed", #ownSettings.own .. " " .. slotsOn(), "0 true true true")
procWindow.frame.scripts.OnHide()
check("the own window closes along", ownWindow.frame:IsShown(), false)
ownWindow.frame.scripts.OnHide()
check("and takes its art away", ownWindow.arts["449492SIDES"]:IsShown(), false)
for _, art in ipairs(ns.OwnProcs.ART) do
    for _, place in ipairs(ns.OwnProcs.PLACES) do
        local layer = ns.OwnProcs:MakeProc({ spellID = 1, texture = art.texture, place = place.key }).layers[1]
        check(art.text .. " " .. place.text .. " is turned only where it must be", layer.turned, (art.tall == true) == (place.sides[1] == "TOP"))
    end
end
tick("enabled", false)
SlashCmdList.TSAEESSENTIALS("procs")
CreateFrame = plainWidgetCreate
C_Spell.DoesSpellExist, C_Spell.GetSpellTexture, C_Spell.GetSpellName, C_Spell.RequestLoadSpellData = oldExist, oldTexture, oldName, oldRequest
end

-- Every class: load the module again as that class, and turn it on.
local function count(list)
    local total = 0
    for _ in pairs(list) do total = total + 1 end
    return total
end
local procKeys, playerClass = {}, classes.player
for class in pairs(ns.ProcLists) do
    classes.player, slotFrames, slotStates, slotSpells, sounds = class, {}, {}, {}, {}
    local own = { NewModule = function(_, _, module) return module end, CreateWindow = ns.CreateWindow }
    for _, file in ipairs({ "List", "Art", "Talents", "Own", "Alerts", "Window", "OwnWindow", "Procs" }) do
        assert(loadfile(ADDON .. "/Modules/Procs/" .. file .. ".lua"))(ADDON, own)
    end
    local expected, audible = 0, 0
    local ticked = {}
    for _, proc in ipairs(own.ProcList) do
        check("a proc's key is used once: " .. proc.key, procKeys[proc.key], nil)
        procKeys[proc.key], ticked[proc.key] = true, true
        for _, layer in ipairs(proc.layers) do expected = expected + #layer.sides end
        if not proc.silent then audible = audible + #proc.spellIDs end
    end
    local settings = { enabled = true, sound = true, procs = ticked, own = {}, size = 100, opacity = 100, distance = 100 }
    check(class .. " has procs", #own.ProcList > 0, true)
    own.ProcAlerts:Update(settings)
    check(class .. " gets all its art", count(slotFrames), expected)
    check(class .. " gets its sounds", #sounds, audible)
    own.ProcsWindow:Create(settings, {})
    own.ProcsWindow:UpdateTalents()
    own.ProcsWindow.settings, settings.sound = settings, false
    own.ProcsWindow:SetPreview(true)
    check(class .. " has a preview of each proc", count(own.ProcsWindow.previews), #own.ProcList)
    if class == "SHAMAN" then
        check("the first stack has no minimum", slotFrames.maelstromWeaponTOP.minStacks, nil)
        check("the fifth does", slotFrames.maelstromWeaponTOP5.minStacks .. " " .. slotFrames.maelstromWeaponTOP5.art.texture, "5 450927")
        check("higher stacks lie on top", slotFrames.maelstromWeaponTOP5.level[1] > slotFrames.maelstromWeaponTOP4.level[1], true)
    elseif class == "MAGE" then
        check("one Fingers of Frost is left only", tostring(slotFrames.fingersOfFrostLEFT.minStacks) .. slotFrames.fingersOfFrostRIGHT2.minStacks, "nil2")
        check("Clearcasting sits outside", slotFrames.mageClearcastingLEFT.point[4] .. " " .. slotFrames.mageClearcastingRIGHT.point[4], "-102 102")
    elseif class == "PALADIN" then
        check("both possible buffs count", count(slotSpells.infusionOfLightLEFT), 2)
    end
end
check("all nine classes are there", count(ns.ProcLists), 9)
classes.player = playerClass
for _ in pairs(ns.ProcLists) do table.remove(UISpecialFrames) end -- the windows made just now
CreateFrame, C_CVar.GetCVar = plainCreateFrame, plainGetCVar
C_Spell.GetSpellName = plainGetSpellName
game.printed = {}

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
check("only modules with a command get a button", #main.buttons, 11)
check("a button without a title uses the module's name", main.buttons[1].text, "Keybinds")
check("a button shows the module's title", main.buttons[11].text, "Other module")

main.buttons[1].scripts.OnClick()
check("the Keybinds button opens the list", window:IsShown(), true)
check("the main window stays open", main:IsShown(), true)
main.buttons[1].scripts.OnClick()
check("the Keybinds button closes the list again", window:IsShown(), false)
main.buttons[11].scripts.OnClick()

check("a new module's button runs it", opened, "")
local editButton = main.buttons[2]
check("the edit mode button has its new name", editButton.text, "Enhanced edit mode")
check("QoL has its new name", main.buttons[4].text, "Game Tweaks")
check("only a description takes extra room", main.bottom, 40 + 11 * 38 + 9 * 20)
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
check("the main window's position is saved", ns.character.mainWindow.position.x, 5)
check("the list's position is separate", ns.character.modules.Keybinds.position, nil)
window.frame.scripts.OnDragStop()
check("the list's position is still saved", ns.character.modules.Keybinds.position.x, 5)
check("Escape closes the windows", table.concat(UISpecialFrames, " "), "TsaeEssentialsKeybindWindow TsaeEssentialsInterfaceWindow TsaeEssentialsGraphicsWindow TsaeEssentialsQoLWindow TsaeEssentialsCastBarWindow TsaeEssentialsProcsWindow TsaeEssentialsOwnProcsWindow TsaeEssentialsMainWindow")

SlashCmdList.TSAEESSENTIALS("")
check("/tes closes the main window again", main:IsShown(), false)
game.printed = {}
SlashCmdList.TSAEESSENTIALS("help")
check("help lists the command", game.printed[3], "  /tes keys - Find unused keybinds")

-- Chat Links --------------------------------------------------------------------
do
    local chatLinks, links = ns.modules.ChatLinks, ns.ChatLinks
    local LINK = "|cff4fc3f7|Haddon:TsaeEssentials:url:%s|h%s|h|r"
    local function link(url) return LINK:format(url, url) end
    for _, case in ipairs({ -- text, the same text with links or nil when nothing changes
        { "see https://a.com/b?c=1&d=50%25#e now", "see " .. link("https://a.com/b?c=1&d=50%25#e") .. " now" },
        { "HTTP://A.com", link("HTTP://A.com") },
        { "www.wowhead.com", link("www.wowhead.com") },
        { "discord.gg/abc and discord.com/invite/abc", link("discord.gg/abc") .. " and " .. link("discord.com/invite/abc") },
        { "(see https://a.com/b).", "(see " .. link("https://a.com/b") .. ")." },
        { "[https://a.com/b_(c)], ok", "[" .. link("https://a.com/b_(c)") .. "], ok" },
        { "https://www.a.com/www.b.com", link("https://www.a.com/www.b.com") },
        { "|Hplayer:www.a.com|h[www.a.com]|h: www.b.com", "|Hplayer:www.a.com|h[www.a.com]|h: " .. link("www.b.com") },
        { "|cffff0000www.a.com|r", "|cffff0000" .. link("www.a.com") .. "|r" },
        { "|TInterface\\www.a.com:0|t www.a.com|", "|TInterface\\www.a.com:0|t " .. link("www.a.com") .. "|" },
        { link("https://a.com"), nil },
        { "www. is short, http:// too, awww.cute.com, discord is fun", nil },
        { "https://)", nil },
        { "|Hitem:1|h[Sword]|h", nil },
        { "", nil },
    }) do
        check("links in: " .. case[1], links:Add(case[1]), case[2])
    end

    fire("PLAYER_ENTERING_WORLD")
    fire("PLAYER_ENTERING_WORLD")
    check("a chat window is hooked once", #ChatFrame1.callbacks, 1)
    check("messages already in chat get links", ChatFrame1.visibleLines[1].text, "see " .. link("https://a.com"))
    check("other messages stay", ChatFrame1.visibleLines[2].text, "hello")
    check("hidden chat is left alone", ChatFrame1.visibleLines[3].text, "SECRET")
    check("the game's own messages are not changed", ChatFrame1.messages[1], "see https://a.com")
    check("the combat log is skipped", #ChatFrame2.callbacks, 0)
    FCF_OpenTemporaryWindow()
    check("a new whisper window gets links", ChatFrame11.visibleLines[1].text, link("www.whisper.com"))

    local copyBox = ns.ChatLinksCopyBox
    fire("PLAYER_REGEN_DISABLED")
    check("combat without a box does nothing", copyBox.frame, nil)
    trigger("SetItemRef", "addon:OtherAddon:url:https://b.com", "", "LeftButton")
    check("another addon's link does nothing", copyBox.frame, nil)
    trigger("SetItemRef", "addon:TsaeEssentials:url:https://a.com:80/b", "", "LeftButton")
    check("a click opens the box with the link", tostring(copyBox.frame:IsShown()) .. copyBox.field.text, "truehttps://a.com:80/b")
    copyBox.field.text = "x"
    copyBox.field.scripts.OnTextChanged(copyBox.field, true)
    check("typing doesn't replace the link", copyBox.field.text, "https://a.com:80/b")
    copyBox.field.scripts.OnEscapePressed(copyBox.field)
    check("Escape closes the box", copyBox.frame:IsShown(), false)
    trigger("SetItemRef", "addon:TsaeEssentials:url:https://a.com", "", "LeftButton")
    fire("PLAYER_REGEN_DISABLED")
    check("combat closes the box, so the keys work", copyBox.frame:IsShown(), false)

    SlashCmdList.TSAEESSENTIALS("links")
    check("/tes links opens its window", ns.ChatLinksWindow.frame:IsShown(), true)
    chatLinks:Set(false)
    check("off: links are plain again", ChatFrame1.visibleLines[1].text, "see https://a.com")
    chatLinks:Set(true)
    check("on: they are back", ChatFrame1.visibleLines[1].text, "see " .. link("https://a.com"))
    SlashCmdList.TSAEESSENTIALS("links")
    check("and closes it", ns.ChatLinksWindow.frame:IsShown(), false)
end

-- Raid frames --------------------------------------------------------------------
do
    local raid, preview, raidWindow = ns.modules.RaidFrames, ns.RaidFramesPreview, ns.RaidFramesWindow
    local party, container = PartyFrame, CompactRaidFrameContainer
    game.timers, raid.isScheduled = {}, false -- from the tests above
    local function runTimers()
        local timers = game.timers
        game.timers = {}
        for _, callback in ipairs(timers) do callback() end
    end
    local function send(event) fire(event) runTimers() end
    local function place(frame) -- scale and anchor
        local point, relativeTo, relativePoint, x, y = unpack(frame.point)
        local name = type(relativeTo) == "table" and relativeTo:GetName() or relativeTo
        return ("%g %s %s %s %g %g"):format(frame.scale, point, name, relativePoint, x, y)
    end
    local GAME_PARTY, GAME_RAID = place(party), place(container)
    local function picks(instanceType, max, id, members)
        game.instance, game.members = { type = instanceType, max = max, id = id }, members
        return ns.RaidFramesProfiles:PickRaid().key
    end

    check("a 10-player raid", picks("raid", 10, 1, 40), "raid10")
    check("a 20-player raid", picks("raid", 20, 1, 7), "raid20")
    check("a 40-player raid", picks("raid", 40, 249, 40), "raid40")
    check("a raid of an unknown size rounds up", picks("raid", 25, 1, 7), "raid40")
    check("a raid the game gives no size goes by the group", picks("raid", 0, 1, 14), "raid15")
    check("Alterac Valley", picks("pvp", 40, 30, 40), "bg40")
    check("Alterac Valley counted for both sides", picks("pvp", 80, 30, 40), "bg40")
    check("Warsong Gulch without a size", picks("pvp", 0, 489, 3), "bg10")
    check("Arathi Basin", picks("pvp", 15, 529, 9), "bg15")
    check("Darkspear Islands counted for both sides", picks("pvp", 30, 2997, 30), "bg15")
    check("a new battleground goes by its size", picks("pvp", 15, 9999, 3), "bg15")
    check("and without one by the group", picks("pvp", 0, 9999, 12), "bg15")
    check("open world, 10", picks("none", 0, 0, 10), "raid10")
    check("open world, 12 rounds up", picks("none", 0, 0, 12), "raid15")
    check("open world, 16", picks("none", 0, 0, 16), "raid20")
    check("open world, 21", picks("none", 0, 0, 21), "raid40")

    game.raid = true
    send("PLAYER_ENTERING_WORLD")
    check("nothing moves until you place a profile", place(party) .. place(container), GAME_PARTY .. GAME_RAID)

    raid.db.profiles = {
        party5 = { x = 30, y = -60, size = 120 },
        raid10 = { x = 100, y = -200, size = 200 },
        raid40 = { x = 10, y = -20, size = 80 },
    }
    picks("raid", 10, 1, 10)
    fire("PLAYER_ENTERING_WORLD")
    fire("GROUP_ROSTER_UPDATE")
    check("events together apply once", #game.timers, 1)
    runTimers()
    check("offsets count in screen units", place(container), "2 TOPLEFT UIParent TOPLEFT 50 -100")
    check("the party has its own", place(party), "1.2 TOPLEFT UIParent TOPLEFT 25 -50")
    picks("pvp", 40, 30, 40)
    send("PLAYER_ENTERING_WORLD")
    check("a battleground starts with the raid's profile", place(container), "0.8 TOPLEFT UIParent TOPLEFT 12.5 -25")
    raid.db.profiles.bg40 = { x = 7, y = -7, size = 100 }
    send("GROUP_ROSTER_UPDATE")
    check("until it has its own", place(container), "1 TOPLEFT UIParent TOPLEFT 7 -7")
    picks("raid", 40, 249, 40)
    send("PLAYER_ENTERING_WORLD")
    check("which leaves the raid's alone", place(container), "0.8 TOPLEFT UIParent TOPLEFT 12.5 -25")
    picks("raid", 20, 1, 20)
    send("PLAYER_ENTERING_WORLD")
    check("a size you never placed uses edit mode", place(container), GAME_RAID)

    picks("none", 0, 0, 10)
    game.inCombat = true
    send("GROUP_ROSTER_UPDATE")
    check("nothing moves in combat", place(container), GAME_RAID)
    game.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    check("it switches after combat", place(container), "2 TOPLEFT UIParent TOPLEFT 50 -100")

    container:ApplySystemAnchor()
    send("EDIT_MODE_LAYOUTS_UPDATED")
    check("it comes back after a layout change", place(container), "2 TOPLEFT UIParent TOPLEFT 50 -100")
    game.editMode = true
    raid:OnEditModeEnter()
    check("edit mode gets its own place back", place(party) .. place(container), GAME_PARTY .. GAME_RAID)
    send("EDIT_MODE_LAYOUTS_UPDATED")
    check("and keeps it while open", place(container), GAME_RAID)
    game.editMode = false
    raid:ApplySoon()
    runTimers()
    check("ours returns when it closes", place(container), "2 TOPLEFT UIParent TOPLEFT 50 -100")
    game.printed, game.inCombat, game.editMode = {}, true, true
    raid:OnEditModeEnter()
    check("opened in combat, edit mode can't get its place yet", place(container), "2 TOPLEFT UIParent TOPLEFT 50 -100")
    check("so it warns not to save", game.printed[1]:find("don't save") ~= nil, true)
    game.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    check("it gets it when combat ends", place(party) .. place(container), GAME_PARTY .. GAME_RAID)
    game.editMode = false
    raid:ApplySoon()
    runTimers()
    check("and ours returns after that too", place(container), "2 TOPLEFT UIParent TOPLEFT 50 -100")
    game.forcedScale = 0.9
    raid.db.profiles.party5 = nil
    raid:Apply()
    check("a party size the game forces stays forced", party.scale, 0.9)
    game.forcedScale = nil

    -- The window and the example players.
    raid.db.profiles = {}
    raid:Apply()
    raid:OnCommand()
    local example = preview.frame
    local lastSize
    function example:SetScale(scale) self.scale = scale end
    function example:GetScale() return self.scale end
    function example:SetPoint(...) self.point = { ... } end
    function example:SetSize(width, height) lastSize = width .. " " .. height end
    function example:GetLeft() return self.left end
    function example:GetTop() return self.top end
    local function shown(list)
        local count = 0
        for _, widget in ipairs(list) do if widget.shown then count = count + 1 end end
        return count
    end
    local function clickProfile(key) raidWindow.buttons[key].scripts.OnClick() end
    check("it opens on the group you're in", raid.picked.key, "raid10")
    clickProfile("raid40")
    check("40 example players", shown(preview.players), 40)
    check("in 8 groups", shown(preview.titles), 8)
    check("as columns", lastSize, "800 214")
    check("in the place from edit mode", example.point[2], "CompactRaidFrameManager")
    check("and says so", raidWindow.text.text:find("from edit mode") ~= nil, true)
    check("nothing to reset", raidWindow.reset.enabled, false)
    game.raidLayout = { groups = true, horizontal = true }
    clickProfile("raid15")
    check("groups as rows", lastSize, "500 162")
    check("the rest is hidden", shown(preview.players) .. " " .. shown(preview.titles), "15 3")
    game.raidLayout = { groups = false }
    clickProfile("raid10")
    check("without groups, rows of 4", lastSize, "400 120")
    check("have no titles", shown(preview.titles), 0)
    game.raidLayout = { groups = true, border = true }
    clickProfile("raid10")
    check("with the game's border", lastSize, "216 216")
    game.raidLayout = { groups = true }
    clickProfile("party5")
    check("a party of 5", shown(preview.players) .. " " .. preview.titles[1].text, "5 Party")
    check("says how to get raid-style frames", raidWindow.text.text:find("Raid-Style", 1, true) ~= nil, true)
    check("with the size from edit mode", raidWindow.values.size.text, "150%")

    clickProfile("raid10")
    example.left, example.top = 120, 700
    example.scripts.OnDragStart()
    send("GROUP_ROSTER_UPDATE")
    example.scripts.OnDragStop()
    check("dragging moves the real frames along", place(container), "1 TOPLEFT UIParent TOPLEFT 120 -100")
    example.left = 300 -- pushed back onto the screen
    raidWindow.sliders.size.scripts.OnValueChanged(raidWindow.sliders.size, 125, true)
    check("a new size keeps the top left corner", place(container), "1.25 TOPLEFT UIParent TOPLEFT 96 -80")
    raidWindow.sliders.size.scripts.OnValueChanged(raidWindow.sliders.size, 60, false)
    check("only the player's own slides count", raid.db.profiles.raid10.size, 125)
    clickProfile("bg10")
    check("the battleground shows the raid's size", raidWindow.values.size.text, "125%")
    check("and tells you", raidWindow.text.text:find("same as the raid of 10", 1, true) ~= nil, true)
    example.scale, example.left, example.top = 1.25, 40, 600
    raidWindow.sliders.size.scripts.OnValueChanged(raidWindow.sliders.size, 90, true)
    check("a change there makes its own", raid.db.profiles.bg10.x .. " " .. raid.db.profiles.bg10.y .. " " .. raid.db.profiles.bg10.size, "120 -100 90")
    check("the raid's stays", raid.db.profiles.raid10.size, 125)
    raidWindow.reset.scripts.OnClick()
    check("reset goes back to the raid's", raid.db.profiles.bg10, nil)
    raidWindow.check:SetChecked(false)
    raidWindow.check.scripts.OnClick()
    check("off gives the frames back", place(container), GAME_RAID)
    raidWindow.check:SetChecked(true)
    game.inCombat = true
    raidWindow.check.scripts.OnClick()
    check("in combat it says when", raidWindow.text.text:find("after combat") ~= nil, true)
    game.inCombat = false
    fire("PLAYER_REGEN_ENABLED")
    check("then it does it", container.scale, 1.25)
    check("and the message goes", raidWindow.text.text:find("after combat"), nil)
    raid:OnCommand()
    check("the button closes it again", raidWindow:IsShown(), false)
    raidWindow.frame.scripts.OnHide()
    check("with the example", example:IsShown(), false)

    -- Width and height per profile. The game keeps one of each per layout.
    do
        local oldLayouts, oldActive, oldSet = game.layouts, game.activeLayout, C_EditMode.SetActiveLayout
        local oldSave, saves, asked = C_EditMode.SaveLayouts, 0, 0
        Enum.EditModeSystem = Enum.EditModeSystem or {}
        Enum.EditModeSystem.UnitFrame = Enum.EditModeSystem.UnitFrame or 3
        local function settings(width, height)
            return { { setting = "row", value = 4 }, { setting = "width", value = width - 72 }, { setting = "height", value = height - 36 } }
        end
        game.layouts = { { layoutName = "Mine", layoutType = 2, systems = {
            { system = Enum.EditModeSystem.UnitFrame, systemIndex = "party", settings = settings(100, 40) },
            { system = Enum.EditModeSystem.UnitFrame, systemIndex = "raid", settings = settings(100, 40) },
        } } }
        game.activeLayout = 4
        local function inLayout(index)
            local list = game.layouts[1].systems[index].settings
            return (list[2].value + 72) .. "x" .. (list[3].value + 36)
        end
        local function load()
            for index, system in ipairs({ "party", "raid" }) do
                local list = game.layouts[1].systems[index].settings
                game.shownSize[system] = { list[2].value + 72, list[3].value + 36 }
            end
        end
        C_EditMode.SaveLayouts = function(info)
            assert(not game.inCombat and not game.editMode, "never in combat or edit mode")
            saves = saves + 1
            oldSave(info)
        end
        C_EditMode.SetActiveLayout = function(index)
            assert(not game.inCombat and not game.editMode, "never in combat or edit mode")
            asked = asked + 1
            oldSet(index)
            if not game.savesOnly then
                load()
                container:ApplySystemAnchor() -- the game puts the frames back in their place
                fire("EDIT_MODE_LAYOUTS_UPDATED")
            end
        end
        local function settle()
            for _ = 1, 4 do runTimers() end
            game.now = GetTime() + 10
        end
        local function slide(key, value) raidWindow.sliders[key].scripts.OnValueChanged(raidWindow.sliders[key], value, true) end

        raid.db.profiles = {}
        raid:OnCommand()
        settle()
        saves = 0
        clickProfile("raid10")
        check("starts with the layout's width", raidWindow.values.width.text, "100")
        check("and height", raidWindow.values.height.text, "40")
        slide("width", 119.2)
        slide("width", 120)
        slide("height", 60)
        check("steps of 2", raid.db.profiles.raid10.width .. " " .. raid.db.profiles.raid10.height, "120 60")
        check("the example follows right away", lastSize, "240 314")
        check("nothing is saved during the slide", saves, 0)
        settle()
        check("one save after it", saves, 1)
        check("the raid gets it", inLayout(2), "120x60")
        check("the party keeps its own", inLayout(1), "100x40")
        check("the other settings stay", game.layouts[1].systems[2].settings[1].value, 4)
        check("the game loads it once", asked, 1)
        check("the frames are back in our place right after", container.point[2], UIParent)
        check("no reload needed then", raid.needsReload, nil)
        clickProfile("raid20")
        check("a size without its own shows yours", raidWindow.values.width.text .. " " .. raidWindow.values.height.text, "100 40")
        send("GROUP_ROSTER_UPDATE")
        settle()
        check("nothing new, nothing saved", saves, 1)
        picks("raid", 20, 1, 20)
        send("PLAYER_ENTERING_WORLD")
        settle()
        check("a raid of 20 gets your own back", inLayout(2), "100x40")
        picks("raid", 10, 1, 10)
        game.inCombat = true
        send("PLAYER_ENTERING_WORLD")
        settle()
        check("not in combat", inLayout(2), "100x40")
        game.inCombat = false
        send("PLAYER_REGEN_ENABLED")
        settle()
        check("but right after", inLayout(2), "120x60")
        -- You change it in edit mode yourself: that is your own size from then on.
        game.layouts[1].systems[2].settings = settings(90, 50)
        load()
        clickProfile("raid20")
        check("a change in edit mode becomes yours", raidWindow.values.width.text, "90")
        send("GROUP_ROSTER_UPDATE")
        settle()
        check("the profile still wins", inLayout(2), "120x60")
        raidWindow.check:SetChecked(false)
        raidWindow.check.scripts.OnClick()
        settle()
        check("off gives your own back", inLayout(2), "90x50")
        raidWindow.check:SetChecked(true)
        local askedBefore = asked
        game.savesOnly = true -- a game that needs a /reload
        game.printed = {}
        raidWindow.check.scripts.OnClick()
        settle()
        check("it doesn't keep asking the game", asked, askedBefore + 1)
        check("says when it needs a reload", raid.needsReload, true)
        check("in the window too", raidWindow.text.text:find("/reload") ~= nil, true)
        load()
        send("EDIT_MODE_LAYOUTS_UPDATED")
        check("until the game has loaded it", raid.needsReload, nil)
        game.savesOnly = false
        clickProfile("raid10")
        raidWindow.reset.scripts.OnClick()
        settle()
        check("reset gives your own back too", inLayout(2), "90x50")
        function game.checkRefusedAndMerged() -- a game that refuses the save
        local refused = C_EditMode.SaveLayouts
        C_EditMode.SaveLayouts = function() saves = saves + 1 end
        saves = 0
        slide("width", 130)
        for _ = 1, 20 do runTimers() end
        check("a refused save isn't repeated", saves, 1)
        C_EditMode.SaveLayouts, game.now = refused, GetTime() + 10
        raidWindow.reset.scripts.OnClick()
        settle()

        local merged = ns.RaidFramesSizes:Merge({ ["raid A"] = 1, ["raid B"] = 2 }, { ["raid A"] = 3 })
        check("Copy Setup keeps what the character remembers", merged["raid A"], 3)
        check("next to what comes along", merged["raid B"] + merged["copied raid A"], 3)
        end
        game.checkRefusedAndMerged()

        -- Your own size survives changes to the layout itself.
        slide("width", 120) slide("height", 60)
        settle()
        game.layouts[1].systems[2].settings = settings(120, 44)
        clickProfile("raid20")
        check("changing only the height keeps your own width", raidWindow.values.width.text .. " " .. raidWindow.values.height.text, "90 44")
        send("GROUP_ROSTER_UPDATE")
        settle()
        check("the profile is back", inLayout(2), "120x60")
        game.layouts[1].layoutName = "Renamed"
        clickProfile("raid20")
        check("so does a new name", raidWindow.values.width.text .. " " .. raidWindow.values.height.text, "90 44")
        picks("raid", 20, 1, 20)
        send("GROUP_ROSTER_UPDATE")
        settle()
        check("which gets your own back", inLayout(2), "90x44")
        picks("raid", 10, 1, 10)
        game.layouts[1].layoutType, game.layouts[1].layoutName = 1, "Shared"
        send("GROUP_ROSTER_UPDATE")
        settle()
        raid.db.layoutSizes, raid.db.profiles = {}, {} -- another character
        clickProfile("raid10")
        check("another character knows your own size of a shared layout", raidWindow.values.width.text .. " " .. raidWindow.values.height.text, "90 44")
        send("GROUP_ROSTER_UPDATE")
        settle()
        check("and gets it", inLayout(2), "90x44")
        TsaeEssentialsDB.layoutSizes = {}
        game.activeLayout = 1
        clickProfile("raid10")
        check("a preset can't be changed", raidWindow.sliders.width.enabled, false)
        check("but the zoom can", raidWindow.sliders.size.enabled, true)
        check("and says why", raidWindow.text.text:find("make your own layout") ~= nil, true)
        raidWindow.frame:Hide()
        raidWindow.frame.scripts.OnHide()
        game.layouts, game.activeLayout = oldLayouts, oldActive
        C_EditMode.SetActiveLayout, C_EditMode.SaveLayouts = oldSet, oldSave
        game.shownSize = { party = { 100, 40 }, raid = { 100, 40 } }
        raid.db.profiles, raid.db.layoutSizes = {}, {}
        raid.closedAt = nil
        game.timers = {}
    end

    -- Inside edit mode: a raid of 10 is 200 by 214, at the size of the slider.
    local module = ns.modules.EditMode
    function EditModeManagerFrame:ClearSelectedSystem()
        assert(not game.inCombat, "not in combat")
        for _, frame in ipairs(self.registeredSystemFrames) do frame.isSelected = false end
    end
    function example:SetSize(width, height) self.width, self.height = width, height end
    function example:GetEffectiveScale() return self.scale end
    function example:IsVisible() return self.shown end
    function example:GetLeft() return self.point[4] end
    function example:GetTop() return SCREEN_HEIGHT / self.scale + self.point[5] end
    function example:GetRect() return self:GetLeft(), self:GetTop() - self.height, self.width, self.height end
    raid.db.profiles = { raid10 = { x = 100, y = -100, size = 50 }, raid20 = { x = 300, y = -300, size = 100 } }

    -- Without edit mode: the raid frames window brings the align tools along.
    local grid = ns.EditModeGrid
    module.db.grid, module.db.snap = true, true
    EditModeManagerFrame.gridShownBefore = EditModeManagerFrame.Grid.shown
    EditModeManagerFrame.Grid.shown = true -- left on in edit mode, but not on screen now
    raid:OnCommand()
    clickProfile("raid10")
    game.tick()
    check("the raid frames open the align window", panel.frame:IsShown(), true)
    check("with our grid, also if the game's is on in edit mode", grid.frame:IsShown(), true)
    check("and the example selected", panel.selected.text, "Raid of 10")
    check("the button to place raid frames has no use there", panel.raidFrames.enabled, false)
    panel.x.text, panel.y.text = "20", "30"
    panel.x.scripts.OnEnterPressed(panel.x)
    near("typed X without edit mode", (position:Get(example)), 20)
    example.scripts.OnDragStart()
    example.point = { "TOPLEFT", UIParent, "TOPLEFT", 3 / example.scale, -300 / example.scale }
    ns.modules.EditMode.dragWatcher.scripts.OnUpdate()
    example.scripts.OnDragStop()
    ns.modules.EditMode.dragWatcher.scripts.OnUpdate()
    near("it snaps without edit mode", raid.db.profiles.raid10.x, 0)
    panel.frame:Hide()
    game.tick()
    check("closing the align window hides the grid", grid.frame:IsShown(), false)
    check("the raid frames window stays", raidWindow:IsShown(), true)
    raidWindow.frame:Hide()
    raidWindow.frame.scripts.OnHide()
    raid:OnCommand()
    check("opening it again brings the grid back", grid.frame:IsShown(), true)
    raidWindow.frame:Hide()
    raidWindow.frame.scripts.OnHide()
    check("closing it takes the grid and align window along", grid.frame:IsShown() or panel.frame:IsShown(), false)
    check("nothing keeps running", module.ticker, nil)

    -- Alt+Z hides the whole interface and brings it back, without closing windows.
    raid:OnCommand()
    raidWindow.frame.scripts.OnHide()
    check("a hidden interface takes the grid along", grid.frame:IsShown(), false)
    raidWindow.frame.scripts.OnShow()
    check("and brings it back", grid.frame:IsShown() and panel.frame:IsShown() and example:IsShown(), true)
    raidWindow.frame:Hide()
    raidWindow.frame.scripts.OnHide()

    -- The game closes our windows when edit mode opens.
    raid:OnCommand()
    raidWindow.frame:Hide()
    raidWindow.frame.scripts.OnHide()
    enterEditMode()
    raid:OnEditModeEnter()
    check("edit mode leaves the raid frames window open", raidWindow:IsShown(), true)
    check("with the align tools of edit mode", module.isAlone, false)
    game.editMode = false
    trigger("EditMode.Exit")
    runTimers()
    check("closing edit mode keeps the grid for it", module.isAlone and grid.frame:IsShown(), true)
    raidWindow.frame:Hide()
    raidWindow.frame.scripts.OnHide()
    raid.closedAt = nil
    EditModeManagerFrame.Grid.shown = EditModeManagerFrame.gridShownBefore
    raid.db.profiles = { raid10 = { x = 100, y = -100, size = 50 }, raid20 = { x = 300, y = -300, size = 100 } }
    enterEditMode()
    setOption("grid", false)
    panel.raidFrames.scripts.OnClick()
    check("the align window opens the raid frames", raidWindow:IsShown() and example:IsShown(), true)
    clickProfile("raid10")
    game.tick()
    check("the example shows its X and Y", ns.EditModeLabels.byFrame[example].text.text, "-350, 246.5")
    selectFrame(playerFrame)
    example.scripts.OnMouseDown()
    game.tick()
    check("the game lets go of its frame, so arrow keys don't move it", playerFrame.isSelected, false)
    check("a click selects it", panel.selected.text, "Raid of 10")
    check("the frame before is the one to align to", panel.reference.text, "Align to: Player Frame")
    local layoutX = playerFrame.entry.anchorInfo.offsetX
    panel.matchX.scripts.OnClick()
    near("same X", (position:Get(example)), (position:Get(playerFrame)))
    near("is saved right away", raid.db.profiles.raid10.x, 500 + position:Get(playerFrame) - 50)
    check("without anything for edit mode to save", module.unsaved, false)
    check("the layout stays as it is", playerFrame.entry.anchorInfo.offsetX, layoutX)
    check("the real frames wait until edit mode closes", place(container), GAME_RAID)
    panel.undo.scripts.OnClick()
    near("undo", raid.db.profiles.raid10.x, 100)
    clickProfile("bg10")
    panel.matchX.scripts.OnClick()
    check("aligning a battleground gives it its own place", raid.db.profiles.bg10 ~= nil, true)
    panel.undo.scripts.OnClick()
    check("undo makes it follow the raid again", raid.db.profiles.bg10, nil)
    clickProfile("raid10")
    game.tick()
    panel.x.text, panel.y.text = "12.5", "30"
    panel.x.scripts.OnEnterPressed(panel.x)
    near("typed X", (position:Get(example)), 12.5)
    near("typed Y", select(2, position:Get(example)), 30)

    -- The target frame's box is 200 wide, the example 100.
    position:Set(targetFrame, 200, 150)
    position.moved = {}
    local function dragExample(x, y) -- to its top left corner
        example.scripts.OnMouseDown()
        example.scripts.OnDragStart()
        example.point = { "TOPLEFT", UIParent, "TOPLEFT", x / example.scale, y / example.scale }
        watcher()
        local guide = snapping.vertical.shown
        example.scripts.OnDragStop()
        watcher()
        return guide
    end
    check("a guide shows during the drag", dragExample(604, -500), true)
    near("it snaps to another frame, exactly", raid.db.profiles.raid10.x, 600)
    check("the guide goes", snapping.vertical.shown, false)
    local realRight = 500 + 57
    container.width, container.height = 114, 80
    dragExample(realRight + 3, -500)
    near("not to the real raid frames", raid.db.profiles.raid10.x, realRight + 3)
    EditModeManagerFrame:SelectSystem(playerFrame)
    selectFrame(playerFrame)
    check("clicking the game's selected frame again takes over", panel.selected.text, "Player Frame")
    x = game.dragFrame(playerFrame, realRight + 3 - 500 + 4 + 80, 150)
    near("the game's frames snap to the example", x, realRight + 3 - 500 + 80)

    example.scripts.OnMouseDown()
    game.tick()
    panel.y.text = "0"
    panel.y.scripts.OnEnterPressed(panel.y)
    clickProfile("raid20")
    game.tick()
    check("undo doesn't move another size", panel.undo.enabled, false)
    check("the new size takes over the selection", panel.selected.text, "Raid of 20")
    raidWindow.frame:Hide()
    raidWindow.frame.scripts.OnHide()
    game.tick()
    check("closing the window lets go of it", panel.selected.text, "No frame selected")
    raid:OnCommand()
    game.tick()
    local old = raid.db.profiles[raid.picked.key]
    example.scripts.OnMouseDown()
    example.scripts.OnDragStart()
    watcher()
    raidWindow.frame:Hide()
    raidWindow.frame.scripts.OnHide()
    watcher()
    check("closing it during a drag saves nothing", raid.db.profiles[raid.picked.key], old)
    game.inCombat = true
    raid:OnCommand()
    example.scripts.OnMouseDown()
    game.inCombat = false
    raid:OnCommand()
    raidWindow.frame.scripts.OnHide()
    game.tick()
    check("and hides its X and Y", ns.EditModeLabels.byFrame[example]:IsShown(), false)
    game.editMode = false
    trigger("EditMode.Exit")
    runTimers()
    check("the real frames move when edit mode closes", container.scale, 0.5)
    example.scripts.OnMouseDown()
    check("outside edit mode a click selects nothing", module.own, nil)
    raid.db.profiles = {}
    raid:Apply()
    game.raid, game.members, game.instance = nil, nil, { type = "none", max = 0, id = 0 }
    game.printed, game.timers = {}, {}
end

-- Copy Setup --------------------------------------------------------------------
-- Every login loads the addon again, like the game does.
local function login(player, class, layouts, activeLayout)
    game.player, game.time, classes.player = player, game.time + 1, class
    game.layouts, game.activeLayout = layouts or game.layouts, activeLayout or game.activeLayout
    frames, game.printed, guid = {}, {}, "Player-" .. player
    SetActionBarToggles = setBars -- without the hook of the character before
    local own = {}
    for line in io.lines(ADDON .. "/" .. ADDON .. ".toc") do
        local file = line:match("^([^#%s].-)%s*$")
        if file then assert(loadfile(ADDON .. "/" .. file))(ADDON, own) end
    end
    fire("ADDON_LOADED", ADDON)
    fire("PLAYER_LOGIN")
    fire("EDIT_MODE_LAYOUTS_UPDATED")
    fire("PLAYER_ENTERING_WORLD")
    return own
end
local function logout() fire("PLAYER_LOGOUT") end
local function layout(name, kind, x)
    return { layoutName = name, layoutType = kind, systems = { { system = 1, anchorInfo = { point = "TOP", offsetX = x }, settings = {} } } }
end
local function openCopy(own)
    own.modules.CopySetup:OnCommand("")
    return own.CopySetupWindow
end
local function names()
    local list = {}
    for _, item in ipairs(game.layouts) do table.insert(list, item.layoutName) end
    return table.concat(list, " ")
end
local function saidInChat(text)
    for _, line in ipairs(game.printed) do if line:find(text, 1, true) then return true end end
    return false
end

-- Options from 0.12.0, when all characters shared them.
TsaeEssentialsDB = { version = 1, mainWindow = { position = { point = "TOP", relativePoint = "TOP", x = 1, y = 2 } }, modules = {
    CastBar = { enabled = true, width = 300 },
    Interface = { enabled = { bags = true } },
    Procs = { enabled = true, procs = { ["Shadow Trance"] = false } },
    Graphics = { preset = "maxfps" },
} }
perCharacter.UnitNameFriendlyPlayerName, cvars.unitnamefriendlyplayername = true, "1"
local ownLayouts = { layout("Shared", 1, 5), layout("Raid", 2, 40.123456) }
local own = login("Main", "WARLOCK", ownLayouts, 5)
check("an existing character keeps its options", own.modules.CastBar.db.width, 300)
check("and its window's place", own.character.mainWindow.position.x, 1)
check("Graphics stays shared", own.modules.Graphics.db, TsaeEssentialsDB.modules.Graphics)
check("the character has no copy of it", own.character.modules.Graphics, nil)
check("with one character there is nothing to copy", openCopy(own).button.enabled, false)
check("and it says how to start", own.CopySetupWindow.text.text:find("Log in once") ~= nil, true)
own.modules.CastBar.db.width = 350
own.modules.RaidFrames.db.profiles.raid40 = { x = 1, y = -2, size = 90 }
own.modules.Procs.db.own = { { spellID = 8, name = "Theirs", texture = 449492, place = "TOP" }, { spellID = 12536, name = "In the mage list", texture = 449492, place = "TOP" } }
SetActionBarToggles(true, true, false, false, false, false, true)
logout()

cvars.unitnamefriendlyplayername = "0"
game.bars = { false, true, true, false, false, false, false }
own = login("Alt", "MAGE", { layout("Shared", 1, 5) }, 1)
check("another existing character has the old options too", own.modules.CastBar.db.width, 300)
own.modules.CastBar.db.width = 200
check("a change stays with one character", TsaeEssentialsDB.characters["Main-Realm"].modules.CastBar.width, 350)
own.modules.Procs.db.procs.mageOnly = false
own.modules.Procs.db.own = { { spellID = 7, name = "Mine", texture = 449492, place = "TOP" } }
own.modules.Interface.db.enabled.minimap = true
local copy = openCopy(own)
check("the only other character is picked", own.modules.CopySetup.picked.fullName, "Main")
check("the window names the new layout", copy.text.text:find('adds the layout "Raid"', 1, true) ~= nil, true)
game.inCombat = true
copy.button.scripts.OnClick()
check("not in combat", game.reloads, nil)
check("and it says so", copy.text.text:find("in combat") ~= nil, true)
game.inCombat, game.editMode = false, true
copy.button.scripts.OnClick()
check("not with edit mode open", game.reloads, nil)
game.editMode, game.refuseLayouts = false, true
pcall(copy.button.scripts.OnClick)
check("a refused layout copies nothing", own.character.modules.CastBar.width, 200)
check("no action bars either", game.bars[1], false)
check("and doesn't reload", game.reloads, nil)
game.refuseLayouts = false
copy.button.scripts.OnClick()
fire("EDIT_MODE_LAYOUTS_UPDATED")
check("it reloads once", game.reloads, 1)
check("the layout is added after the others", names(), "Shared Raid")
check("it belongs to this character", game.layouts[2].layoutType, 2)
local bars = {}
for index = 1, 7 do bars[index] = tostring(game.bars[index]) end
check("the same action bars are on", table.concat(bars, " "), "true true false false false false true")
check("the other character's list stays", TsaeEssentialsDB.characters["Main-Realm"].bars[3], false)
check("the game tweak came along", cvars.unitnamefriendlyplayername, "1")
check("with the character's own value kept to go back to",
    TsaeEssentialsDB.backup.characters["Player-Alt"].UnitNameFriendlyPlayerName.original, "0")
logout()
own = login("Alt", "MAGE")
check("bars that are there give no message", saidInChat("came in late"), false)
check("chat confirms it", saidInChat('setup of Main, with the edit mode layout "Raid"'), true)
check("the options came along", own.modules.CastBar.db.width, 350)
check("with the raid frame profiles", own.modules.RaidFrames.db.profiles.raid40.size, 90)
check("what is off on the other character is off here", own.modules.Interface.db.enabled.minimap, nil)
check("your class's own procs stay as they were", own.modules.Procs.db.procs.mageOnly, false)
check("the other character is untouched", TsaeEssentialsDB.characters["Main-Realm"].modules.Procs.procs.mageOnly, nil)
check("own procs of both characters are there", #own.modules.Procs.db.own .. own.modules.Procs.db.own[1].name .. own.modules.Procs.db.own[2].name, "2TheirsMine")
own.modules.CastBar.db.width = 222
check("and stays independent", TsaeEssentialsDB.characters["Main-Realm"].modules.CastBar.width, 350)
logout()
own = login("Alt", "MAGE")
check("it says it only once", #game.printed, 0)

copy = openCopy(own)
check("the same layout isn't added twice", copy.text.text:find("already has") ~= nil, true)
game.activeLayout = 1
copy.button.scripts.OnClick()
check("it switches to the one that is there", names() .. " " .. game.activeLayout, "Shared Raid 5")

-- A taken name, a full list, an account-wide layout and a preset.
TsaeEssentialsDB.characters["Alt-Realm"].copied = nil
local full = {}
for index = 1, 5 do full[index] = layout("Own " .. index, 2, 1000 + index) end
own = login("Alt", "MAGE", full, 4)
copy = openCopy(own)
check("a full list can't take one more", copy.button.enabled, false)
check("and it says what to do", copy.text.text:find("Delete one") ~= nil, true)
copy.button.scripts.OnClick()
check("nothing is overwritten", names() .. " " .. game.reloads, "Own 1 Own 2 Own 3 Own 4 Own 5 2")
own = login("Alt", "MAGE", { layout("Raid", 1, 1), layout("Raid 2", 2, 2) }, 1)
openCopy(own).button.scripts.OnClick()
check("a taken name gets a number", names(), "Raid Raid 2 Raid 3")
TsaeEssentialsDB.characters["Alt-Realm"].copied = nil
TsaeEssentialsDB.characters["Main-Realm"].layout = layout("Sixteen letters!", 1, 3)
own = login("Alt", "MAGE", { layout("Sixteen letters!", 1, 3) }, 4)
openCopy(own).button.scripts.OnClick()
check("a name too long for a number gets another", names(), "Sixteen letters! Copied layout")
check("a copy of a shared layout is the character's own", game.layouts[2].layoutType, 2)
game.activeLayout = 1
own = login("Alt", "MAGE")
check("chat says when the game didn't switch", saidInChat("didn't switch"), true)
login("Main", "WARLOCK", {}, 2)
logout()
own = login("Alt", "MAGE", {}, 1)
openCopy(own).button.scripts.OnClick()
check("a preset is only switched to", names() .. game.activeLayout, "2")

-- The server can still send the old action bars after the reload.
local MAIN_BARS, OLD_BARS = { true, false, false, false, false, false, false }, { false, false, false, false, false, false, false }
TsaeEssentialsDB.characters["Main-Realm"].bars = MAIN_BARS
TsaeEssentialsDB.characters["Main-Realm"].modules.Procs.procs = nil
own.modules.Keybinds.OnCopySetup = function() error("broken module") end
local reloads = game.reloads
own.CopySetupWindow.button.scripts.OnClick()
check("a broken module doesn't stop the copy", game.reloads, reloads + 1)
check("and its options are copied as they are", own.character.modules.Keybinds ~= nil, true)
game.bars, game.longTimers = OLD_BARS, {}
own = login("Alt", "MAGE")
check("old bars aren't saved right after the copy", own.character.bars[1], true)
fire("PLAYER_ENTERING_WORLD")
check("it waits once", #game.longTimers, 1)
game.longTimers[1]()
check("then it saves what is there", own.character.bars[1], false)
check("and tells you about the reload", saidInChat("came in late"), true)
game.activeLayout = 2
fire("PLAYER_SPECIALIZATION_CHANGED")
check("another spec's layout is saved", own.character.layout.layoutName, "Classic")

-- Two characters with one first name, and another interface scale.
TsaeEssentialsDB.characters["Guap-"] = { name = "Guap", realm = "", modules = {}, layout = layout("Old", 2, 1) }
game.scale = 0.533
own = login("Guap Holder", "MAGE", {}, 1)
check("data of the first test version is dropped", TsaeEssentialsDB.characters["Guap-"], nil)
own.modules.CastBar.db.width = 123
logout()
game.scale = 0.64
own = login("Guap Stacker", "MAGE", {}, 1)
check("one first name, own options", own.modules.CastBar.db.width ~= 123, true)
own.modules.CopySetup.picked = TsaeEssentialsDB.characters["Guap Holder-Realm"]
copy = openCopy(own)
check("the window tells the scale changes", copy.text.text:find("changes from 0.64 to 0.53, as on Guap Holder", 1, true) ~= nil, true)
game.scale = 0.533
own.modules.CopySetup:Update()
check("the same scale isn't mentioned", copy.text.text:find("Interface scale"), nil)
game.scale = 0.64
copy.button.scripts.OnClick()

local function runTimers() -- those that are waiting now
    local due = game.timers
    game.timers = {}
    for _, callback in ipairs(due) do callback() end
end
cvars.useuiscale, cvars.uiscale, game.timers = "1", "1", {}
own = login("Guap Stacker", "MAGE")
check("the copied scale is set at login", game.scale, 0.533)
game.scale = 0.64 -- the game sets its own a moment later
runTimers()
check("and set again", game.scale, 0.533)
check("without a message", saidInChat("another addon"), false)
game.scale = 0.7 -- one more late change
runTimers()
check("one late change is put right", game.scale, 0.533)
runTimers()
check("the checks stop", #game.timers, 0)
game.scale = 0.7
fire("UI_SCALE_CHANGED")
runTimers()
check("it survives the game changing the scale", game.scale, 0.533)
game.inCombat, game.scale = true, 0.7
fire("DISPLAY_SIZE_CHANGED")
runTimers()
check("nothing changes in combat", game.scale, 0.7)
game.inCombat = false
fire("PLAYER_REGEN_ENABLED")
check("it follows after combat", game.scale, 0.533)

local function pickScale(value) -- in the game's options
    cvars.uiscale, game.scale = tostring(value), value
    fire("UI_SCALE_CHANGED")
    fire("CVAR_UPDATE", "uiScale", tostring(value))
end
own = login("Guap Stacker", "MAGE")
fire("CVAR_UPDATE", "uiScale", "1")
check("the game reporting its setting isn't a choice", own.character.copiedScale, 0.533)
pickScale(0.8)
runTimers()
runTimers()
check("your own choice wins, also right after login", game.scale, 0.8)
check("and chat says so", saidInChat("yourself"), true)
check("it doesn't blame an addon", saidInChat("another addon"), false)

own.character.copiedScale, game.timers = 0.533, {}
own = login("Guap Stacker", "MAGE")
game.scaleLocked, game.scale = true, 0.9 -- another addon sets it back every time
runTimers()
runTimers()
check("it isn't given up at once", own.character.copiedScale, 0.533)
runTimers()
check("another addon's scale is left alone", tostring(own.character.copiedScale) .. game.scale, "nil0.9")
check("and chat says so too", saidInChat("scale to 0.90 here"), true)
game.scaleLocked = false

own.character.copiedScale, game.timers = 0.533, {}
own = login("Guap Stacker", "MAGE")
runTimers() runTimers() runTimers()
game.scale = 0.6 -- another addon's own slider, which the game doesn't report
fire("PLAYER_ENTERING_WORLD")
check("a scale picked in another addon stays", tostring(own.character.copiedScale) .. game.scale, "nil0.6")
check("with a message", saidInChat("scale to 0.60 here"), true)

own.character.copiedScale, game.inCombat = 0.533, true
own = login("Guap Stacker", "MAGE")
runTimers() runTimers() runTimers()
check("a login in combat keeps the copied scale for later", own.character.copiedScale .. " " .. game.scale, "0.533 0.6")
game.inCombat = false
fire("PLAYER_REGEN_ENABLED")
check("and sets it after combat", game.scale, 0.533)

-- A fresh install starts with the defaults.
TsaeEssentialsDB = nil
own = login("Main", "MAGE", {}, 1)
check("a fresh install has the defaults", own.modules.CastBar.db.width, 260)
logout()
own = login("Third", "MAGE", {}, 1)
check("only the shared options are stored for all", next(TsaeEssentialsDB.modules) .. tostring(next(TsaeEssentialsDB.modules, "Graphics")), "Graphicsnil")
print = realPrint

print(("%d checks, %d failed"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
