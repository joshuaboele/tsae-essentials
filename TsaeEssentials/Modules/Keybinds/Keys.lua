-- The keys worth suggesting, best first. Reorder or edit the tiers to taste.
local _, ns = ...

local LETTERS = { "Q", "E", "R", "F", "G", "T", "Z", "X", "C", "V", "B" }
local LOW_NUMBERS = { "1", "2", "3", "4", "5", "6" }
local HIGH_NUMBERS = { "7", "8", "9", "0" }
local FUNCTION_KEYS = { "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12" }
local MOUSE = { "BUTTON4", "BUTTON5", "BUTTON3", "MOUSEWHEELUP", "MOUSEWHEELDOWN" }

local PLAIN = { false }
local MODIFIED = { "SHIFT", "CTRL", "ALT" }
local PLAIN_AND_MODIFIED = { false, "SHIFT", "CTRL", "ALT" }

local TIERS = {
    { name = "Letters", keys = LETTERS, modifiers = PLAIN },
    { name = "Letters with a modifier", keys = LETTERS, modifiers = MODIFIED },
    { name = "Numbers 1-6", keys = LOW_NUMBERS, modifiers = PLAIN },
    { name = "Function keys", keys = FUNCTION_KEYS, modifiers = PLAIN },
    { name = "Numbers 7-0", keys = HIGH_NUMBERS, modifiers = PLAIN },
    { name = "Numbers 1-6 with a modifier", keys = LOW_NUMBERS, modifiers = MODIFIED },
    { name = "Numbers 7-0 with a modifier", keys = HIGH_NUMBERS, modifiers = MODIFIED },
    { name = "Mouse", keys = MOUSE, modifiers = PLAIN_AND_MODIFIED },
    { name = "Function keys with a modifier", keys = FUNCTION_KEYS, modifiers = MODIFIED },
}

-- Alt-F4 closes the game on Windows.
local NEVER_SUGGEST = { ["ALT-F4"] = true }

local candidates = {}
for tierIndex, tier in ipairs(TIERS) do
    for _, modifier in ipairs(tier.modifiers) do
        for _, base in ipairs(tier.keys) do
            local key = modifier and (modifier .. "-" .. base) or base
            if not NEVER_SUGGEST[key] then
                table.insert(candidates, {
                    key = key,
                    base = base,
                    modifier = modifier or nil,
                    tier = tierIndex,
                    tierName = tier.name,
                })
            end
        end
    end
end

ns.KeybindCandidates = candidates
