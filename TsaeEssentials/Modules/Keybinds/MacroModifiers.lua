--[[
Works out which modifier keys a macro reacts to, and what it casts with each.

For each modifier it lists what the macro could do with that key held, and
compares that with what it could do with nothing held. A modifier is in use when
holding it leads to something the plain key press can't do. This handles
[mod:shift], [mod:shift/ctrl], [mod], [nomod] and /stopmacro without a special
case for each.

Conditions that depend on the situation ([harm], [combat], ...) count as "maybe",
so both the option and whatever follows it are possible.
]]
local _, ns = ...

local NO, MAYBE, YES = 0, 1, 2
local MODIFIERS = { "SHIFT", "CTRL", "ALT" }

local EMPTY_TEXT_DOES_NOTHING = { ["/cast"] = true, ["/use"] = true, ["/castsequence"] = true, ["/castrandom"] = true, ["/userandom"] = true }

-- What Lua in a /run line calls to look at a modifier.
local LUA_CHECKS = {
    SHIFT = { "IsShiftKeyDown", "IsLeftShiftKeyDown", "IsRightShiftKeyDown", "IsModifierKeyDown" },
    CTRL = { "IsControlKeyDown", "IsLeftControlKeyDown", "IsRightControlKeyDown", "IsModifierKeyDown" },
    ALT = { "IsAltKeyDown", "IsLeftAltKeyDown", "IsRightAltKeyDown", "IsModifierKeyDown" },
}

local function Trim(text)
    return text:match("^%s*(.-)%s*$")
end

-- "shift", "lctrl", "ctrlalt" -> set of modifiers. nil if it isn't made of modifier keys.
local function ParseModifierKeys(text)
    local keys, rest = {}, text
    while rest ~= "" do
        local matched
        for _, modifier in ipairs(MODIFIERS) do
            local remaining = rest:match("^[lr]?" .. modifier:lower() .. "%-?(.*)$")
            if remaining then
                keys[modifier], rest, matched = true, remaining, true
                break
            end
        end
        if not matched then
            return nil
        end
    end
    return keys
end

-- Is this one alternative of [mod:a/b/c] true while `held` (a modifier or nil) is down?
local function EvaluateModifier(argument, held, getActionModifier)
    local keys = ParseModifierKeys(argument)
    if not keys then
        -- [mod:selfcast] and friends name a setting that holds a modifier.
        local setting = getActionModifier and getActionModifier(argument:upper())
        if not setting then
            return held and MAYBE or NO
        elseif setting == "NONE" then
            return NO
        end
        keys = ParseModifierKeys(setting:lower())
        if not keys then
            return held and MAYBE or NO
        end
    end
    for modifier in pairs(keys) do
        if modifier ~= held then
            return NO
        end
    end
    return YES
end

local function EvaluateCondition(condition, held, getActionModifier)
    local name, arguments = condition:match("^([^:]*):?(.*)$")
    name = Trim(name)
    local negated = false
    if name == "nomod" or name == "nomodifier" then
        negated, name = true, name:sub(3)
    end
    if name ~= "mod" and name ~= "modifier" then
        return MAYBE
    end

    local result = NO
    if Trim(arguments) == "" then
        result = held and YES or NO
    else
        for argument in arguments:gmatch("[^/]+") do
            result = math.max(result, EvaluateModifier(Trim(argument), held, getActionModifier))
        end
    end
    return negated and (YES - result) or result
end

-- One [..] group. Returns NO/MAYBE/YES and the unit it targets, if any.
local function EvaluateGroup(group, held, getActionModifier)
    local result, target = YES, ""
    for condition in group:lower():gmatch("[^,]+") do
        condition = Trim(condition)
        local unit = condition:match("^@%s*(.*)$") or condition:match("^target%s*=%s*(.*)$")
        if unit then
            target = unit
        elseif condition ~= "" then
            result = math.min(result, EvaluateCondition(condition, held, getActionModifier))
        end
    end
    return result, target
end

-- "[a][b] text" -> { "a", "b" }, "text"
local function SplitOption(option)
    local groups, rest = {}, Trim(option)
    while true do
        local group, remaining = rest:match("^%[([^%]]*)%]%s*(.*)$")
        if not group then
            return groups, rest
        end
        table.insert(groups, group)
        rest = remaining
    end
end

-- Calls onOutcome(target, text) for everything the arguments could select.
-- Returns YES if one option is certain to be selected, MAYBE if one could be, else NO.
local function EvaluateArguments(arguments, held, getActionModifier, onOutcome)
    local best = NO
    local isList = arguments:find(";", 1, true)
    for option in (arguments .. ";"):gmatch("([^;]*);") do
        local groups, text = SplitOption(option)
        if #groups == 0 then
            if text ~= "" or not isList then
                onOutcome("", text)
                return YES
            end
        end
        for _, group in ipairs(groups) do
            local result, target = EvaluateGroup(group, held, getActionModifier)
            if result ~= NO then
                onOutcome(target, text)
                best = math.max(best, result)
            end
            if result == YES then
                return YES
            end
        end
    end
    return best
end

local function LuaChecksModifier(line, held)
    for _, functionName in ipairs(LUA_CHECKS[held] or {}) do
        if line:find(functionName, 1, true) then
            return true
        end
    end
    return false
end

-- Everything the macro could do while `held` is down: { [unique id] = { command, text } }.
local function GetOutcomes(body, held, getActionModifier)
    local outcomes = {}
    for line in body:gmatch("[^\r\n]+") do
        local command, arguments = Trim(line):match("^(/%S+)%s*(.*)$")
        command = command and command:lower()

        if command == "/stopmacro" then
            local stops = EvaluateArguments(arguments, held, getActionModifier, function() end)
            if stops == YES then
                break
            end
        elseif command == "/run" or command == "/script" then
            outcomes[line .. (LuaChecksModifier(line, held) and held or "")] = { command = command }
        elseif command then
            EvaluateArguments(arguments, held, getActionModifier, function(target, text)
                if text == "" and EMPTY_TEXT_DOES_NOTHING[command] then
                    return
                end
                local suffix = ""
                if command == "/castsequence" and held then
                    -- "reset=10/shift" restarts the sequence when Shift is held.
                    local reset = text:lower():match("^reset=(%S+)") or ""
                    suffix = reset:find(held:lower(), 1, true) and held or ""
                end
                outcomes[table.concat({ command, target, text:lower(), suffix }, "\0")] = { command = command, text = text }
            end)
        end
    end
    return outcomes
end

-- Returns a set such as { SHIFT = true }. getActionModifier(name) is optional and
-- returns the modifier behind a setting such as "SELFCAST".
function ns.GetMacroModifiers(body, getActionModifier)
    local plain = GetOutcomes(body, nil, getActionModifier)
    local used = {}
    for _, modifier in ipairs(MODIFIERS) do
        for outcome in pairs(GetOutcomes(body, modifier, getActionModifier)) do
            if not plain[outcome] then
                used[modifier] = true
                break
            end
        end
    end
    return used
end

--[[
The spell or item a macro uses with `held` (a modifier or nil) down, as written in
the macro. With a modifier, only counts what the plain key press doesn't do.
Returns nil when there is more than one possibility, or none, instead of guessing.
]]
function ns.GetMacroAction(body, held, getActionModifier)
    local plain = held and GetOutcomes(body, nil, getActionModifier) or {}
    local action
    for id, outcome in pairs(GetOutcomes(body, held, getActionModifier)) do
        if not plain[id] then
            if outcome.command == "/cast" or outcome.command == "/use" then
                if action and action:lower() ~= outcome.text:lower() then
                    return nil
                end
                action = outcome.text
            elseif EMPTY_TEXT_DOES_NOTHING[outcome.command] then
                return nil -- sequences and random casts change from press to press
            end
        end
    end
    return action
end
