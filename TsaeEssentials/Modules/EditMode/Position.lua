--[[
Reads and moves the frames of the game's edit mode.

X and Y are the distance from the center of the screen to the center of the
frame's highlighted box. X 0 is centered, and the mirror of X 200 is X -200.

Edit mode and the unit frames share data. When an addon writes to that data the
game marks it, and can later block actions in combat. So this file:
  - moves frames with the game's plain functions, not edit mode's own versions
  - writes positions into the layout only at the moment the player saves
Frames of our own (see EditMode:AddFrame) keep their place themselves: they are
marked with isOurs, are moved with MoveTo and never go into the layout.
Blizzard's code is in Blizzard_EditMode/Shared: EditModeSystemTemplates.lua and
EditModeManager.lua.
]]
local _, ns = ...

local EPSILON = 0.1 -- same tolerance as edit mode

local Position = {
    -- [frame] = { anchor = where we put it, entry = the layout entry once written there }
    moved = {},
    touched = {}, -- frames whose layout entry we wrote since edit mode opened
}
ns.EditModePosition = Position

local function ScaleToScreen(region)
    return region:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

-- Left, bottom, width and height in screen units, or nil when the game doesn't tell.
local function GetScreenRect(region)
    local left, bottom, width, height = region:GetRect()
    if issecretvalue(left) or not left then
        return nil
    end
    local scale = ScaleToScreen(region)
    return left * scale, bottom * scale, width * scale, height * scale
end

local function GetLayoutEntry(frame)
    return EditModeManagerFrame:GetActiveLayoutSystemInfo(frame.system, frame.systemIndex)
end

function Position:Get(frame)
    local left, bottom, width, height = GetScreenRect(frame.Selection)
    if not left then
        return nil
    end
    local centerX, centerY = UIParent:GetCenter()
    return left + width / 2 - centerX, bottom + height / 2 - centerY, width, height
end

-- Why a frame can't be moved right now, or nil when it can.
function Position:GetProblem(frame)
    if frame.isOurs then
        return nil
    end
    if InCombatLockdown() then
        return "Frames can't be moved in combat."
    end
    if frame == PlayerCastingBarFrame and frame.attachedToPlayerFrame then
        return "Unlock the cast bar from the player frame first."
    end
    if frame:IsInDefaultPosition() and (frame.isManagedFrame
        or EditModeUtil:IsBottomAnchoredActionBar(frame)
        or EditModeUtil:IsRightAnchoredActionBar(frame)) then
        return "The game still places this frame itself. Drag it once first."
    end
    if not self:Get(frame) or not GetLayoutEntry(frame) then
        return "This frame has no position to change."
    end
end

local function Clamp(value, limit)
    limit = math.max(limit, 0)
    return math.min(math.max(value, -limit), limit)
end

-- Puts the center of the frame's box at x, y, but never off the screen.
function Position:Set(frame, x, y)
    local currentX, currentY, width, height = self:Get(frame)
    x = Clamp(x, (UIParent:GetWidth() - width) / 2)
    y = Clamp(y, (UIParent:GetHeight() - height) / 2)
    if frame.isOurs then
        frame:MoveTo(x - currentX, y - currentY)
        return
    end

    -- Edit mode anchors a moved frame to a top corner, so do the same.
    local left, bottom, frameWidth, frameHeight = GetScreenRect(frame)
    local point = "TOPLEFT"
    local offsetX = left - UIParent:GetLeft()
    if frame.alwaysUseTopRightAnchor then
        point = "TOPRIGHT"
        offsetX = left + frameWidth - UIParent:GetRight()
    end
    local offsetY = bottom + frameHeight - UIParent:GetTop()

    local scale = ScaleToScreen(frame)
    frame:ClearAllPointsBase()
    frame:SetPointBase(point, UIParent, point, (offsetX + x - currentX) / scale, (offsetY + y - currentY) / scale)
    self.moved[frame] = { anchor = self:ReadAnchor(frame) }
end

-- The frame's real anchor in the form the layout stores it.
function Position:ReadAnchor(frame)
    local point, relativeTo, relativePoint, offsetX, offsetY = frame:GetPoint(1)
    local name = relativeTo and relativeTo:GetName()
    if not name then
        return nil
    end
    local scale = frame:GetScale()
    return {
        point = point,
        relativeTo = name,
        relativePoint = relativePoint,
        offsetX = offsetX * scale,
        offsetY = offsetY * scale,
    }
end

local function IsSameAnchor(a, b)
    return a.point == b.point and a.relativeTo == b.relativeTo and a.relativePoint == b.relativePoint
        and math.abs(a.offsetX - b.offsetX) < EPSILON and math.abs(a.offsetY - b.offsetY) < EPSILON
end

-- Only a frame that is still where we put it can be unsaved. Once the game has
-- placed it again, by a drag, a revert, a reset or another layout, the game keeps
-- track of it. Writing it then could pin a bar the game wants to place itself.
local function IsUnsaved(frame, move)
    local entry = GetLayoutEntry(frame)
    local anchor = entry and Position:ReadAnchor(frame)
    if not anchor or not IsSameAnchor(anchor, move.anchor) then
        return false
    end
    local isWritten = move.entry == entry and not entry.isInDefaultPosition
    return isWritten or not IsSameAnchor(anchor, entry.anchorInfo)
end

function Position:HasUnsaved()
    for frame, move in pairs(self.moved) do
        if IsUnsaved(frame, move) then
            return true
        end
    end
    return false
end

-- Copies moved frames into the layout, right before the game saves it.
function Position:WriteToLayout()
    for frame, move in pairs(self.moved) do
        if IsUnsaved(frame, move) then
            local entry = GetLayoutEntry(frame)
            for key, value in pairs(self:ReadAnchor(frame)) do
                entry.anchorInfo[key] = value
            end
            entry.anchorInfo2 = nil
            entry.isInDefaultPosition = false
            move.entry = entry
            self.touched[frame] = true
        end
    end
end

-- The game also saves when a layout is renamed, copied or deleted. Moves that
-- weren't written yet are still unsaved then. Returns whether ours were saved.
function Position:OnSaved()
    local savedAny = false
    for frame, move in pairs(self.moved) do
        if move.entry then
            self.moved[frame] = nil
            savedAny = true
        end
    end
    return savedAny
end

function Position:ForgetMoves()
    wipe(self.moved)
end

-- Data on these frames that the game rebuilds when edit mode closes. If our mark
-- is still on it, a reload is the safe way to clear it.
local CHECKED_FIELDS = { "systemInfo", "savedSystemInfo", "settingMap", "snappedToFrame", "isSelected" }

function Position:NeedsReload(openedByUs)
    if (openedByUs or next(self.touched)) and not issecurevariable(EditModeManagerFrame, "layoutInfo") then
        return true
    end
    for frame in pairs(self.touched) do
        for _, field in ipairs(CHECKED_FIELDS) do
            if not issecurevariable(frame, field) then
                return true
            end
        end
    end
    return false
end

function Position:Reset()
    wipe(self.moved)
    wipe(self.touched)
end
