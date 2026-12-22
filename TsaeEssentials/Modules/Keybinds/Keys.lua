-- The keys worth knowing about, best first. Edit the lists to taste.
local _, ns = ...

local GOOD_KEYS = {
    "Q", "E", "R", "F", "G", "T", "Z", "X", "C", "V", "B",
    "1", "2", "3", "4", "5", "6",
    "F1", "F2", "F3", "F4",
    "BUTTON4", "BUTTON5", "BUTTON3", "MOUSEWHEELUP", "MOUSEWHEELDOWN",
}

-- Hard to reach: listed under "Remaining keybinds", and only without a modifier.
local REMAINING_KEYS = { "7", "8", "9", "0", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12" }

-- Good keys that are too awkward to suggest together with a modifier.
local NO_MODIFIER = { F1 = true, F2 = true, F3 = true, F4 = true }

-- Alt-F4 closes the game on Windows.
local EXCLUDED = { ["ALT-F4"] = true }

local GROUPS = {
    { name = "No modifier" },
    { name = "Shift", modifier = "SHIFT" },
    { name = "Ctrl", modifier = "CTRL" },
    { name = "Alt", modifier = "ALT" },
}

local KEY_NAMES = {
    BUTTON3 = "Middle Mouse",
    BUTTON4 = "Mouse 4",
    BUTTON5 = "Mouse 5",
    MOUSEWHEELUP = "Wheel Up",
    MOUSEWHEELDOWN = "Wheel Down",
}

--[[
Each candidate has:
  key, base, modifier   "SHIFT-F", "F", "SHIFT"
  text                  written out in full: "Shift-F"
  group                 heading it goes under
  remaining             belongs under "Remaining keybinds"
  hidden                never suggested, but still checked for abilities and blocked macros
]]
local candidates = {}

local function AddKeys(group, keys, isRemaining)
    for _, base in ipairs(keys) do
        local modifier = group.modifier
        local key = modifier and (modifier .. "-" .. base) or base
        if not EXCLUDED[key] then
            local baseText = KEY_NAMES[base] or base
            table.insert(candidates, {
                key = key,
                base = base,
                modifier = modifier,
                text = modifier and (group.name .. "-" .. baseText) or baseText,
                group = group.name,
                remaining = isRemaining and not modifier,
                hidden = modifier ~= nil and (isRemaining or NO_MODIFIER[base] or false),
            })
        end
    end
end

for _, group in ipairs(GROUPS) do
    AddKeys(group, GOOD_KEYS, false)
    AddKeys(group, REMAINING_KEYS, true)
end

ns.KeybindCandidates = candidates
