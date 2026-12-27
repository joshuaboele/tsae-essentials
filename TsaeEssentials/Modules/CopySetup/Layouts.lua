-- Reads the edit mode layout you use, and adds one from another character. It never
-- changes or removes a layout that is already there.
local _, ns = ...

local EPSILON = 0.01
local FALLBACK_NAME = "Copied layout"

local Layouts = {}
ns.CopySetupLayouts = Layouts

-- The game leaves its own presets out of the list, but does count them in the
-- numbers it gives layouts. Edit mode puts them in front too.
local function GetAll()
    local info = C_EditMode.GetLayouts()
    local layouts = EditModePresetLayoutManager:GetCopyOfPresetLayouts()
    tAppendAll(layouts, info.layouts)
    info.layouts = layouts
    return info
end

-- The layout in use, in a form we can save. Of a preset only its number, because
-- every character has those.
function Layouts:Read()
    local info = GetAll()
    local layout = info.layouts[info.activeLayout]
    if not layout then
        return nil
    end
    if layout.layoutType == Enum.EditModeLayoutType.Preset then
        return { preset = info.activeLayout, layoutName = layout.layoutName }
    end
    return layout
end

local function IsSame(a, b)
    if type(a) == "number" and type(b) == "number" then
        return math.abs(a - b) < EPSILON
    elseif type(a) ~= "table" or type(b) ~= "table" then
        return a == b
    end
    for key, value in pairs(a) do
        if not IsSame(value, b[key]) then
            return false
        end
    end
    for key in pairs(b) do
        if a[key] == nil then
            return false
        end
    end
    return true
end

-- The game wants every name to be different.
local function FindFreeName(layouts, wanted)
    local taken = {}
    for _, layout in ipairs(layouts) do
        taken[layout.layoutName] = true
    end
    for _, base in ipairs({ wanted, FALLBACK_NAME }) do
        for number = 1, #layouts + 1 do
            local name = number == 1 and base or base .. " " .. number
            -- A number can make a long name too long.
            if not taken[name] and C_EditMode.IsValidLayoutName(name) then
                return name
            end
        end
    end
end

-- What Apply would do with a saved layout: { index, name, isNew }, or nil and why not.
function Layouts:Plan(saved)
    local layouts = GetAll().layouts
    if saved.preset then
        local preset = layouts[saved.preset]
        return { index = saved.preset, name = preset.layoutName, isNew = false }
    end

    local count = 0
    for index, layout in ipairs(layouts) do
        if layout.layoutType == Enum.EditModeLayoutType.Character then
            count = count + 1
            if IsSame(layout.systems, saved.systems) then
                return { index = index, name = layout.layoutName, isNew = false }
            end
        end
    end

    local limit = Constants.EditModeConsts.EditModeMaxLayoutsPerType
    if count >= limit then
        return nil, ("This character already has %d edit mode layouts of its own, the most the game allows. Delete one in edit mode first."):format(limit)
    end
    local name = FindFreeName(layouts, saved.layoutName)
    if not name then
        return nil, "The game accepts no name for the new edit mode layout."
    end
    return { index = #layouts + 1, name = name, isNew = true } -- a character's own layouts come last
end

-- Does what edit mode does for a new layout. The game's frames only follow properly
-- after a reload.
function Layouts:Apply(saved, plan)
    if not plan.isNew then
        C_EditMode.SetActiveLayout(plan.index)
        return
    end
    local info = GetAll()
    local layout = CopyTable(saved)
    layout.layoutName = plan.name
    layout.layoutType = Enum.EditModeLayoutType.Character
    table.insert(info.layouts, plan.index, layout)
    C_EditMode.SaveLayouts(info)
    C_EditMode.OnLayoutAdded(plan.index, true, false) -- switch to it, not imported from text
end
