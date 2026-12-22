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
local game = { bindings = {}, actions = {}, macros = {}, inCombat = false, timers = {}, printed = {} }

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
-- Like the real client, returns the spell's id for a macro, not the macro's.
function GetActionInfo(slot) return game.actions[slot].macro and "macro" or "spell", 133, "spell" end
function GetNumMacros() return game.accountMacros or 0, game.characterMacros or 0 end
function GetMacroInfo(index)
    local macro = game.macros[index]
    if macro then return macro[1], 1, macro[2] end
end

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

-- Scanner -----------------------------------------------------------------------
local function find(result, key)
    local group, found
    for _, name in ipairs({ "free", "replace", "used" }) do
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
check("Ctrl-F1 stays free", (find(result, "CTRL-F1")), "free")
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
check("empty button is marked", select(2, find(ns.ScanKeybinds(), "B")).isEmpty, true)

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
check("collapsing hides lines", visibleLines() < before, true)
check("collapsed state is saved", TsaeEssentialsDB.modules.Keybinds.collapsed.free, true)
SlashCmdList.TSAEESSENTIALS("")
check("/tes alone toggles the list", window:IsShown(), false)
game.printed = {}
SlashCmdList.TSAEESSENTIALS("help")
check("help lists the command", game.printed[2], "  /tes keys - list good keybinds you aren't using")
print = realPrint

print(("%d checks, %d failed"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
