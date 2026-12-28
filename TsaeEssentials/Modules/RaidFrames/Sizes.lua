--[[
The width and height of one player in the raid frames.

The game has one width and height for all raids and one for the party, in the edit mode
layout. It sizes every frame by those itself, also when someone joins in combat. So the
right ones have to be in the layout before a fight. This file writes them there, and
remembers what you had, for the group sizes without their own.
Blizzard's code is in Blizzard_EditMode/Shared/EditModeManager.lua.
]]
local _, ns = ...

local Sizes = {
    MIN_WIDTH = 72, MAX_WIDTH = 144, -- the same limits as edit mode
    MIN_HEIGHT = 36, MAX_HEIGHT = 72,
    STEP = 2,
}
ns.RaidFramesSizes = Sizes

local function GetSystemIndex(isParty)
    local systems = Enum.EditModeUnitFrameSystemIndices
    return isParty and systems.Party or systems.Raid
end

-- The layout counts from the smallest size.
local function GetFields()
    local settings = Enum.EditModeUnitFrameSetting
    return { [settings.FrameWidth] = { "width", Sizes.MIN_WIDTH }, [settings.FrameHeight] = { "height", Sizes.MIN_HEIGHT } }
end

-- The layout in use, or nil for one that can't be changed.
local function GetLayout(info)
    local layout, types = info.layouts[info.activeLayout], Enum.EditModeLayoutType
    if layout and (layout.layoutType == types.Account or layout.layoutType == types.Character) then
        return layout
    end
end

local function GetSettings(layout, isParty)
    for _, system in ipairs(layout.systems) do
        if system.system == Enum.EditModeSystem.UnitFrame and system.systemIndex == GetSystemIndex(isParty) then
            return system.settings
        end
    end
end

local function ReadSettings(settings)
    local size, fields = {}, GetFields()
    for _, entry in ipairs(settings) do
        local field = fields[entry.setting]
        if field then
            size[field[1]] = entry.value + field[2]
        end
    end
    return size.width and size.height and size or nil
end

local function WriteSettings(settings, size)
    local fields = GetFields()
    for _, entry in ipairs(settings) do
        local field = fields[entry.setting]
        if field then
            entry.value = size[field[1]] - field[2]
        end
    end
end

local function IsSame(a, b)
    return a.width == b.width and a.height == b.height
end

local function GetKey(layout, isParty)
    return ("%d %s %s"):format(layout.layoutType, isParty and "party" or "raid", layout.layoutName)
end

-- What you had before we changed it. When the layout no longer holds what we wrote, you
-- changed it in edit mode, and that is what counts from then on.
local function GetOriginal(remembered, layout, isParty, current)
    local entry = remembered[GetKey(layout, isParty)]
    return entry and IsSame(entry.applied, current) and entry.original or current
end

-- What the game uses at this moment.
function Sizes:GetShown(isParty)
    local index = GetSystemIndex(isParty)
    return {
        width = EditModeManagerFrame:GetRaidFrameWidth(index, self.MIN_WIDTH),
        height = EditModeManagerFrame:GetRaidFrameHeight(index, self.MIN_HEIGHT),
    }
end

-- The size for a profile: its own, or the one from your layout.
-- remembered: our saved table, by layout. saved: a profile's saved values, or nil.
function Sizes:Get(remembered, saved, isParty)
    if saved and saved.width then
        return { width = saved.width, height = saved.height }
    end
    local layout = GetLayout(ns.GetEditModeLayouts())
    local settings = layout and GetSettings(layout, isParty)
    local current = settings and ReadSettings(settings)
    return current and GetOriginal(remembered, layout, isParty, current) or self:GetShown(isParty)
end

function Sizes:CanChange()
    return GetLayout(ns.GetEditModeLayouts()) ~= nil
end

-- Puts sizes in the layout, and saves it only when something changed.
-- wanted: { { isParty, saved } }, saved without a width gives you back your own.
-- Returns whether it saved.
function Sizes:Write(remembered, wanted)
    local info = ns.GetEditModeLayouts()
    local layout = GetLayout(info)
    if not layout then
        return false
    end
    local changes = {}
    for _, want in ipairs(wanted) do
        local settings = GetSettings(layout, want.isParty)
        local current = settings and ReadSettings(settings)
        if current then
            local original = GetOriginal(remembered, layout, want.isParty, current)
            local size = want.saved and want.saved.width and want.saved or original
            if not IsSame(size, current) then
                WriteSettings(settings, size)
                table.insert(changes, {
                    key = GetKey(layout, want.isParty),
                    entry = not IsSame(size, original)
                        and { original = original, applied = { width = size.width, height = size.height } } or nil,
                })
            end
        end
    end
    if #changes > 0 then
        C_EditMode.SaveLayouts(info)
        for _, change in ipairs(changes) do
            remembered[change.key] = change.entry
        end
    end
    return #changes > 0
end

-- Whether the game already uses what the layout says.
function Sizes:IsShown()
    local layout = GetLayout(ns.GetEditModeLayouts())
    for _, isParty in ipairs(layout and { true, false } or {}) do
        local settings = GetSettings(layout, isParty)
        local size = settings and ReadSettings(settings)
        if size and not IsSame(size, self:GetShown(isParty)) then
            return false
        end
    end
    return true
end

-- Asks the game to load the layout again.
function Sizes:Reload()
    C_EditMode.SetActiveLayout(C_EditMode.GetLayouts().activeLayout)
end
