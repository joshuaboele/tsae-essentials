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
local RETRY_DELAY = 2 -- seconds before the same sizes are saved again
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

-- What we remember of a layout: { isParty, original, applied }. original is what you had,
-- applied what we last saw or wrote. All characters share the account's layouts.
local function GetStore(own, layout)
    return layout.layoutType == Enum.EditModeLayoutType.Account and TsaeEssentialsDB.layoutSizes or own
end

local function GetKey(layout, isParty)
    return ("%s %s"):format(isParty and "party" or "raid", layout.layoutName)
end

-- A layout we don't know yet can be a renamed or copied one, that still has our size.
-- The smallest size says nothing, because that is what new layouts start with.
local function FindEntry(own, layout, isParty, current)
    local entry = GetStore(own, layout)[GetKey(layout, isParty)]
    if entry then
        return entry
    end
    if current.width == Sizes.MIN_WIDTH and current.height == Sizes.MIN_HEIGHT then
        return nil
    end
    for _, store in ipairs({ own, TsaeEssentialsDB.layoutSizes }) do
        for _, other in pairs(store) do
            if other.isParty == isParty and IsSame(other.applied, current) then
                return other
            end
        end
    end
end

-- What you had before we changed it. A value that is no longer what we wrote, you changed
-- in edit mode, and that is what counts from then on.
local function GetOriginal(own, layout, isParty, current)
    local entry = FindEntry(own, layout, isParty, current)
    if not entry then
        return current
    end
    local original = {}
    for field, value in pairs(current) do
        original[field] = value == entry.applied[field] and entry.original[field] or value
    end
    return original
end

-- For Copy Setup: what this character remembers of its own layouts stays, next to what
-- came with the copied one.
function Sizes:Merge(new, old)
    local merged = CopyTable(old)
    for key, entry in pairs(new) do
        merged[merged[key] and "copied " .. key or key] = entry
    end
    return merged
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
-- own: this character's saved table. saved: a profile's saved values, or nil.
function Sizes:Get(own, saved, isParty)
    isParty = isParty or false
    if saved and saved.width then
        return { width = saved.width, height = saved.height }
    end
    local layout = GetLayout(ns.GetEditModeLayouts())
    local settings = layout and GetSettings(layout, isParty)
    local current = settings and ReadSettings(settings)
    return current and GetOriginal(own, layout, isParty, current) or self:GetShown(isParty)
end

function Sizes:CanChange()
    return GetLayout(ns.GetEditModeLayouts()) ~= nil
end

-- Puts sizes in the layout, and saves it only when something changed.
-- own: this character's saved table. wanted: { { isParty, saved } }, saved without a width
-- gives you back your own. Returns whether it saved.
function Sizes:Write(own, wanted)
    local info = ns.GetEditModeLayouts()
    local layout = GetLayout(info)
    if not layout then
        return false
    end
    local entries, isChanged, target = {}, false, layout.layoutName
    for _, want in ipairs(wanted) do
        local isParty = want.isParty or false
        local settings = GetSettings(layout, isParty)
        local current = settings and ReadSettings(settings)
        if current then
            local original = GetOriginal(own, layout, isParty, current)
            local size = want.saved and want.saved.width and want.saved or original
            if not IsSame(size, current) then
                WriteSettings(settings, size)
                isChanged = true
            end
            target = ("%s %d %d"):format(target, size.width, size.height)
            entries[GetKey(layout, isParty)] = {
                isParty = isParty,
                original = original,
                applied = { width = size.width, height = size.height },
            }
        end
    end
    if isChanged then
        -- If the game refuses it, loading the layout would bring us back here every frame.
        if target == self.lastTarget and GetTime() - self.lastSave < RETRY_DELAY then
            return false
        end
        self.lastTarget, self.lastSave = target, GetTime()
        C_EditMode.SaveLayouts(info)
    end
    for key, entry in pairs(entries) do
        GetStore(own, layout)[key] = entry
    end
    return isChanged
end

-- Whether the game already uses what the layout says, and loaded that by itself.
function Sizes:IsLoaded()
    local layout = GetLayout(ns.GetEditModeLayouts())
    for _, isParty in ipairs(layout and { true, false } or {}) do
        local settings = GetSettings(layout, isParty)
        local size = settings and ReadSettings(settings)
        if size and not IsSame(size, self:GetShown(isParty)) then
            return false
        end
    end
    return (issecurevariable(EditModeManagerFrame, "layoutInfo"))
end

-- Makes the game load the layout we saved, because it doesn't do that by itself. It does so
-- right away and in its own name (tested in game 2026-12-28 with 1.60.1), so its frames don't
-- count as changed by an addon. IsLoaded checks that again.
function Sizes:Load()
    C_EditMode.SetActiveLayout(C_EditMode.GetLayouts().activeLayout)
end
