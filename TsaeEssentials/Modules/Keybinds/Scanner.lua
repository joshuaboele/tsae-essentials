-- Decides, for every candidate key, whether it is free and what uses it if not.
local _, ns = ...

local MODIFIER_NAMES = { SHIFT = "Shift", CTRL = "Ctrl", ALT = "Alt" }

--[[
Returns these lists of { key, text, group, detail, icon }, best key first:
  blocked    a separate bind stops the modifier part of a macro from working
  free       nothing uses the key
  empty      bound to an action, pet or stance button with nothing on it
  replace    a game or addon function uses it, not an ability
  remaining  the three above, for keys that are hard to reach
  used       an ability uses it, directly or through a modifier in a macro
It also has unreadableMacros, the number of macros whose text could not be found.
]]
function ns.ScanKeybinds()
    local abilities = ns.KeybindAbilities
    abilities:ReadMacros()

    local result = { blocked = {}, free = {}, empty = {}, replace = {}, remaining = {}, used = {}, unreadableMacros = 0 }
    local unreadable = {}
    local claimedByBase = {} -- [base key] = { SHIFT = "macro name" }

    local function GetClaimed(base)
        if not claimedByBase[base] then
            local info = abilities:DescribeBinding(GetBindingAction(base, true) or "")
            local macroNames = info and info.macros or {}
            claimedByBase[base] = abilities:GetClaimedModifiers(macroNames)
            for _, name in ipairs(macroNames) do
                if not abilities.macros[name] and not unreadable[name] then
                    unreadable[name] = true
                    result.unreadableMacros = result.unreadableMacros + 1
                end
            end
        end
        return claimedByBase[base]
    end

    for _, candidate in ipairs(ns.KeybindCandidates) do
        local command = GetBindingAction(candidate.key, true) or ""
        local macroName = candidate.modifier and GetClaimed(candidate.base)[candidate.modifier]

        local function Add(list, detail, icon)
            table.insert(list, {
                key = candidate.key,
                text = candidate.text,
                group = candidate.group,
                detail = detail,
                icon = icon,
            })
        end
        local function Suggest(list, detail)
            if candidate.remaining then
                Add(result.remaining, detail or "Free")
            elseif not candidate.hidden then
                Add(list, detail)
            end
        end

        -- A bind on the full combination wins, so the macro never sees the modifier.
        if macroName and command ~= "" and command ~= GetBindingAction(candidate.base, true) then
            Add(result.blocked, ("Stops the %s part of macro \"%s\""):format(MODIFIER_NAMES[candidate.modifier], macroName))
        end

        local info = abilities:DescribeBinding(command)
        if command == "" and macroName then
            Add(result.used, abilities:DescribeMacro(macroName, candidate.modifier))
        elseif command == "" then
            Suggest(result.free)
        elseif not info then
            Suggest(result.replace, GetBindingText(command, "BINDING_NAME_"))
        elseif info.isEmpty then
            Suggest(result.empty, info.label)
        else
            Add(result.used, info.label, info.icon)
        end
    end
    return result
end
