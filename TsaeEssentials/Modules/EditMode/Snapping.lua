--[[
Snaps a dragged frame to other frames, the screen and our grid, with a guide
line showing what it snaps to.

It only runs when the game's own snapping is off. The game's version also ties
the two frames together, so moving one later moves the other. Ours only places.
]]
local _, ns = ...

local RANGE = 8 -- same as the game

local Snapping = {}
ns.EditModeSnapping = Snapping

-- Lines on one axis. "center" lines attract the middle of the dragged frame and
-- "edge" lines its sides.
local function AddBox(lines, center, size)
    table.insert(lines, { at = center, kind = "center" })
    table.insert(lines, { at = center - size / 2, kind = "edge" })
    table.insert(lines, { at = center + size / 2, kind = "edge" })
end

-- How far to move so the closest line is hit, and where that line is.
local function FindClosest(lines, center, size)
    local best, bestAt
    for _, line in ipairs(lines) do
        local points = line.kind == "center" and { center } or { center - size / 2, center + size / 2 }
        for _, point in ipairs(points) do
            local distance = line.at - point
            if math.abs(distance) <= RANGE and (not best or math.abs(distance) < math.abs(best)) then
                best, bestAt = distance, line.at
            end
        end
    end
    return best, bestAt
end

-- The same for the grid, whose lines attract both the middle and the sides.
local function FindClosestGridLine(spacing, center, size)
    local best, bestAt
    for _, point in ipairs({ center, center - size / 2, center + size / 2 }) do
        local at = math.floor(point / spacing + 0.5) * spacing
        local distance = at - point
        if math.abs(distance) <= RANGE and (not best or math.abs(distance) < math.abs(best)) then
            best, bestAt = distance, at
        end
    end
    return best, bestAt
end

-- The game's boxes only show in edit mode. Outside it, what you see counts.
local function IsThere(frame)
    if EditModeManagerFrame:IsEditModeActive() then
        return frame.Selection:IsVisible()
    end
    return frame:IsVisible()
end

local function FindOnAxis(lines, gridSpacing, center, size)
    local distance, at = FindClosest(lines, center, size)
    if not distance and gridSpacing then -- frames and the screen go before the grid
        distance, at = FindClosestGridLine(gridSpacing, center, size)
    end
    return distance, at
end

--[[
Where the frame should snap to. Returns x, y and the positions of the guide
lines, which are nil for an axis that doesn't snap.
  reference     the frame to align to, its mirrored spot attracts too
  gridSpacing   nil when our grid is off
]]
function Snapping:Find(frame, systemFrames, reference, gridSpacing)
    local x, y, width, height = ns.EditModePosition:Get(frame)
    if not x then
        return nil
    end

    local vertical, horizontal = {}, {}
    AddBox(vertical, 0, UIParent:GetWidth())
    AddBox(horizontal, 0, UIParent:GetHeight())
    for _, other in ipairs(systemFrames) do
        if other ~= frame and IsThere(other) then
            local otherX, otherY, otherWidth, otherHeight = ns.EditModePosition:Get(other)
            -- A frame that is anchored to the dragged one moves along with it.
            if otherX and not frame:IsFrameAnchoredToMe(other) then
                AddBox(vertical, otherX, otherWidth)
                AddBox(horizontal, otherY, otherHeight)
                if other == reference then
                    table.insert(vertical, { at = -otherX, kind = "center" })
                end
            end
        end
    end

    local moveX, guideX = FindOnAxis(vertical, gridSpacing, x, width)
    local moveY, guideY = FindOnAxis(horizontal, gridSpacing, y, height)
    return x + (moveX or 0), y + (moveY or 0), guideX, guideY
end

function Snapping:ShowGuides(x, y)
    if not self.vertical then
        self.holder = CreateFrame("Frame", nil, UIParent)
        self.holder:SetAllPoints()
        self.holder:SetFrameStrata("HIGH")
        self.vertical = ns.CreateScreenLine(self.holder, "OVERLAY")
        self.horizontal = ns.CreateScreenLine(self.holder, "OVERLAY")
    end
    self.vertical:SetShown(x ~= nil)
    if x then
        ns.PlaceScreenLine(self.vertical, true, x, 2)
        self.vertical:SetColorTexture(1, 0.82, 0, 1)
    end
    self.horizontal:SetShown(y ~= nil)
    if y then
        ns.PlaceScreenLine(self.horizontal, false, y, 2)
        self.horizontal:SetColorTexture(1, 0.82, 0, 1)
    end
end

function Snapping:HideGuides()
    if self.vertical then
        self.vertical:Hide()
        self.horizontal:Hide()
    end
end
