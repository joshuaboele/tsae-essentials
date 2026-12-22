-- Decides, for every candidate key, whether it is free and what uses it if not.
local _, ns = ...

local BUTTONS_PER_BAR = 12
local FIRST_CHARACTER_MACRO = (MAX_ACCOUNT_MACROS or 120) + 1

-- First action slot of each bar, by binding name.
local BAR_BINDINGS = {
    MULTIACTIONBAR1BUTTON = { label = 2, firstSlots = { 61 } },
    MULTIACTIONBAR2BUTTON = { label = 3, firstSlots = { 49 } },
    MULTIACTIONBAR3BUTTON = { label = 4, firstSlots = { 25 } },
    MULTIACTIONBAR4BUTTON = { label = 5, firstSlots = { 37 } },
    MULTIACTIONBAR5BUTTON = { label = 6, firstSlots = { 145 } },
    MULTIACTIONBAR6BUTTON = { label = 7, firstSlots = { 157 } },
    MULTIACTIONBAR7BUTTON = { label = 8, firstSlots = { 169 } },
    -- Bar 1 swaps with its second page and with stances, forms and stealth.
    ACTIONBUTTON = { label = 1, firstSlots = { 1, 13, 73, 85, 97, 109 } },
}

-- Other binds that belong to abilities, so they aren't up for replacement.
local ABILITY_BINDINGS = {
    "^SHAPESHIFTBUTTON%d", "^BONUSACTIONBUTTON%d", "^EXTRAACTIONBUTTON%d",
    "^SPELL ", "^ITEM ", "^MACRO ", "^CLICK ",
}

local MODIFIER_NAMES = { SHIFT = "Shift", CTRL = "Ctrl", ALT = "Alt" }

local function ReadMacros()
    local macros = {} -- [name] = list of bodies, because names can repeat
    local function Read(first, count)
        for index = first, first + count - 1 do
            local name, _, body = GetMacroInfo(index)
            if name then
                macros[name] = macros[name] or {}
                table.insert(macros[name], body or "")
            end
        end
    end
    local accountCount, characterCount = GetNumMacros()
    Read(1, accountCount)
    Read(FIRST_CHARACTER_MACRO, characterCount)
    return macros
end

local function GetActionModifier(action)
    return GetModifiedClick and GetModifiedClick(action)
end

-- What sits behind a binding: { label, macros = {names}, isEmpty }, or nil if it isn't an ability.
local function DescribeAbilityBinding(command)
    local prefix, button = command:match("^(.-BUTTON)(%d+)$")
    local bar = prefix and BAR_BINDINGS[prefix]
    button = tonumber(button)

    if bar and button <= BUTTONS_PER_BAR then
        local info = { label = ("Action Bar %d, button %d"):format(bar.label, button), macros = {}, isEmpty = true }
        for _, firstSlot in ipairs(bar.firstSlots) do
            local slot = firstSlot + button - 1
            if C_ActionBar.HasAction(slot) then
                info.isEmpty = false
                -- The id from GetActionInfo can be the spell rather than the macro, so go by name.
                if GetActionInfo(slot) == "macro" then
                    table.insert(info.macros, C_ActionBar.GetActionText(slot) or "")
                end
            end
        end
        return info
    end

    for _, pattern in ipairs(ABILITY_BINDINGS) do
        if command:find(pattern) then
            local macroName = command:match("^MACRO (.+)$")
            return { label = GetBindingText(command, "BINDING_NAME_"), macros = { macroName } }
        end
    end
end

-- { SHIFT = "macro name" } for the macros on one unmodified key.
local function GetClaimedModifiers(info, macros, unreadable)
    local claimed = {}
    for _, name in ipairs(info and info.macros or {}) do
        if not macros[name] then
            unreadable[name] = true
        end
        for _, body in ipairs(macros[name] or {}) do
            for modifier in pairs(ns.GetMacroModifiers(body, GetActionModifier)) do
                claimed[modifier] = claimed[modifier] or name
            end
        end
    end
    return claimed
end

--[[
Returns these lists, each in order of how good the key is, plus the number of
macros whose text could not be found:
  blocked   a separate bind stops the modifier part of a macro from working
  free      nothing uses the key
  replace   a game or addon function uses it, not an ability
  used      an ability uses it, directly or through a modifier in a macro
]]
function ns.ScanKeybinds()
    local macros = ReadMacros()
    local result = { blocked = {}, free = {}, replace = {}, used = {}, unreadableMacros = 0 }
    local unreadable, claimedByBase = {}, {}

    for _, candidate in ipairs(ns.KeybindCandidates) do
        local base = candidate.base
        if not claimedByBase[base] then
            local info = DescribeAbilityBinding(GetBindingAction(base, true) or "")
            claimedByBase[base] = GetClaimedModifiers(info, macros, unreadable)
        end

        local command = GetBindingAction(candidate.key, true) or ""
        local macroName = candidate.modifier and claimedByBase[base][candidate.modifier]
        local entry = {
            key = candidate.key,
            text = GetBindingText(candidate.key, "KEY_"),
            tier = candidate.tier,
            tierName = candidate.tierName,
        }

        if command == "" then
            if macroName then
                entry.detail = ("%s part of your macro \"%s\""):format(MODIFIER_NAMES[candidate.modifier], macroName)
                table.insert(result.used, entry)
            else
                table.insert(result.free, entry)
            end
        else
            -- A bind on the full combination wins, so the macro never sees the modifier.
            if macroName and command ~= GetBindingAction(base, true) then
                table.insert(result.blocked, {
                    text = entry.text,
                    key = entry.key,
                    detail = ("Stops the %s part of macro \"%s\""):format(MODIFIER_NAMES[candidate.modifier], macroName),
                })
            end
            local info = DescribeAbilityBinding(command)
            if info then
                entry.detail = info.label
                entry.isEmpty = info.isEmpty
                table.insert(result.used, entry)
            else
                entry.detail = GetBindingText(command, "BINDING_NAME_")
                table.insert(result.replace, entry)
            end
        end
    end

    for _ in pairs(unreadable) do
        result.unreadableMacros = result.unreadableMacros + 1
    end
    return result
end
