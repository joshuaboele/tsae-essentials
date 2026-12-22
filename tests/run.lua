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
PET_ACTION_ATTACK, PET_ATTACK_TEXTURE = "Attack", 77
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
shows("CTRL-3", "Pet button 9", nil)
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
check("only modules with a command get a button", #main.buttons, 2)
check("a button without a title uses the module's name", main.buttons[1].text, "Keybinds")
check("a button shows the module's title", main.buttons[2].text, "Other module")
main.buttons[1].scripts.OnClick()
check("the Keybinds button opens the list", window:IsShown(), true)
check("the main window stays open", main:IsShown(), true)
main.buttons[1].scripts.OnClick()
check("the Keybinds button closes the list again", window:IsShown(), false)
main.buttons[2].scripts.OnClick()
check("a new module's button runs it", opened, "")
main.frame.scripts.OnDragStop()
check("the main window's position is saved", TsaeEssentialsDB.mainWindow.position.x, 5)
check("the list's position is separate", TsaeEssentialsDB.modules.Keybinds.position, nil)
window.frame.scripts.OnDragStop()
check("the list's position is still saved", TsaeEssentialsDB.modules.Keybinds.position.x, 5)
check("Escape closes both windows", table.concat(UISpecialFrames, " "), "TsaeEssentialsKeybindWindow TsaeEssentialsMainWindow")
SlashCmdList.TSAEESSENTIALS("")
check("/tes closes the main window again", main:IsShown(), false)
game.printed = {}
SlashCmdList.TSAEESSENTIALS("help")
check("help lists the command", game.printed[3], "  /tes keys - List good keybinds you aren't using")
print = realPrint

print(("%d checks, %d failed"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
