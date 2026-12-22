-- A grid counted from the center of the screen, like X and Y. The center lines
-- stand out, and so does every fifth line.
local _, ns = ...

local MAJOR_EVERY = 5
local MIN_SPACING, MAX_SPACING = 5, 200

local Grid = { lines = {} }
ns.EditModeGrid = Grid

function ns.CreateScreenLine(parent, layer)
    return parent:CreateTexture(nil, layer)
end

-- A line across the whole screen, at a distance from its center.
function ns.PlaceScreenLine(line, isVertical, offset, pixels)
    line:ClearAllPoints()
    if isVertical then
        line:SetPoint("CENTER", UIParent, "CENTER", offset, 0)
        line:SetHeight(UIParent:GetHeight())
        PixelUtil.SetWidth(line, pixels, pixels)
    else
        line:SetPoint("CENTER", UIParent, "CENTER", 0, offset)
        line:SetWidth(UIParent:GetWidth())
        PixelUtil.SetHeight(line, pixels, pixels)
    end
end

function Grid:ClampSpacing(spacing)
    return math.min(math.max(math.floor(spacing + 0.5), MIN_SPACING), MAX_SPACING)
end

function Grid:AddLine(isVertical, index, spacing)
    self.lineCount = self.lineCount + 1
    local line = self.lines[self.lineCount]
    if not line then
        line = ns.CreateScreenLine(self.frame, "BACKGROUND")
        self.lines[self.lineCount] = line
    end
    ns.PlaceScreenLine(line, isVertical, index * spacing, index == 0 and 2 or 1)
    if index == 0 then
        line:SetColorTexture(1, 0.25, 0.25, 0.9)
    elseif index % MAJOR_EVERY == 0 then
        line:SetColorTexture(1, 1, 1, 0.45)
    else
        line:SetColorTexture(1, 1, 1, 0.15)
    end
    line:Show()
end

function Grid:Draw(spacing, width, height)
    self.lineCount = 0
    for _, axis in ipairs({ { true, width }, { false, height } }) do
        local isVertical, size = axis[1], axis[2]
        local last = math.floor(size / 2 / spacing)
        for index = -last, last do
            self:AddLine(isVertical, index, spacing)
        end
    end
    for index = self.lineCount + 1, #self.lines do
        self.lines[index]:Hide()
    end
end

-- Called often, so it only draws again when something changed.
function Grid:Show(spacing)
    if not self.frame then
        self.frame = CreateFrame("Frame", nil, UIParent)
        self.frame:SetAllPoints()
        self.frame:SetFrameStrata("BACKGROUND")
    end
    local key = ("%s %s %s"):format(spacing, UIParent:GetWidth(), UIParent:GetHeight())
    if key ~= self.drawn then
        self.drawn = key
        self:Draw(spacing, UIParent:GetWidth(), UIParent:GetHeight())
    end
    self.frame:Show()
end

function Grid:Hide()
    if self.frame then
        self.frame:Hide()
    end
end
