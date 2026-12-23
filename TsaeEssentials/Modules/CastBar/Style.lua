-- How the cast bar looks. Used for the game's bar and for the preview in our window.
local _, ns = ...

local BORDER_COLOR = { 0.03, 0.03, 0.03 }
local BACKGROUND_COLOR = { 0.12, 0.12, 0.12 }
local FILL_COLOR = { 0.416, 0.459, 0.831 } -- blue-purple
local INTERRUPTED_COLOR = { 0.8, 0.15, 0.15 }

local FLAT_TEXTURE = "Interface\\Buttons\\WHITE8X8"
local FONT_SIZE = 0.65 -- of the bar's height
local ICON_CROP = 0.07 -- cuts off the edge that is drawn on every icon
local TEXT_PADDING = 4

local Style = {}
ns.CastBarStyle = Style

function Style:CreateBackdrop(bar)
    local border = bar:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetColorTexture(unpack(BORDER_COLOR))
    local background = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
    background:SetColorTexture(unpack(BACKGROUND_COLOR))
    background:SetAllPoints(bar)
    return border, background
end

-- The icon sits left of the bar that fills up, so it never covers the start of a cast.
-- Returns how far it sticks out.
function Style:GetIconSpace(bar, settings)
    return settings.height + self:GetPixel(bar)
end

-- One pixel of the screen, so the border is equally thin at every size.
function Style:GetPixel(bar)
    return PixelUtil.GetNearestPixelSize(1, bar:GetEffectiveScale(), 1)
end

-- parts: bar, icon, name and time, and border from CreateBackdrop.
-- settings.width is the full width, with the icon.
function Style:Layout(parts, settings)
    local bar, icon, name, time = parts.bar, parts.icon, parts.name, parts.time
    local height, pixel = settings.height, self:GetPixel(bar)
    local iconSpace = self:GetIconSpace(bar, settings)
    bar:SetSize(settings.width - iconSpace, height)

    parts.border:ClearAllPoints()
    parts.border:SetPoint("TOPLEFT", bar, "TOPLEFT", -iconSpace - pixel, pixel)
    parts.border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", pixel, -pixel)

    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", bar, "LEFT", -pixel, 0)
    icon:SetSize(height, height)
    icon:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)

    local font, fontSize = GameFontHighlight:GetFont(), math.floor(height * FONT_SIZE + 0.5)
    for _, text in ipairs({ name, time }) do
        text:SetFont(font, fontSize, "OUTLINE")
        text:SetTextColor(1, 1, 1)
        text:ClearAllPoints()
    end
    time:SetPoint("RIGHT", bar, "RIGHT", -TEXT_PADDING, 0)
    name:SetPoint("LEFT", bar, "LEFT", TEXT_PADDING, 0)
    name:SetPoint("RIGHT", bar, "RIGHT", -TEXT_PADDING - 2.5 * fontSize, 0) -- room for the time
    name:SetHeight(fontSize + 2) -- one line, longer names end in dots
    name:SetJustifyH("LEFT")
end

function Style:SetFill(bar, settings, interrupted)
    bar:SetStatusBarTexture(FLAT_TEXTURE)
    if interrupted then
        bar:SetStatusBarColor(unpack(INTERRUPTED_COLOR))
        return
    end
    local _, class = UnitClass("player")
    local color = settings.classColor and RAID_CLASS_COLORS[class]
    if color then
        bar:SetStatusBarColor(color.r, color.g, color.b)
    else
        bar:SetStatusBarColor(unpack(FILL_COLOR))
    end
end
