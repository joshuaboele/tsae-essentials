--[[
Where the art goes and how it moves. Used for the real procs and for the preview.

All art sits in one plain frame of ours, the anchor. Size, opacity and distance only
change that frame. The frames that show a real proc can't be touched while the game
keeps buffs secret, so nothing here changes them once they are made.
]]
local _, ns = ...

-- The same sizes as Retail, in Blizzard_FrameXML/SpellActivationOverlay.lua.
local LONG_SIDE, SHORT_SIDE = 205, 102

local SIDES = {
    LEFT = { point = "RIGHT", anchorPoint = "LEFT", width = SHORT_SIDE, height = LONG_SIDE },
    RIGHT = { point = "LEFT", anchorPoint = "RIGHT", width = SHORT_SIDE, height = LONG_SIDE, mirrored = true },
    TOP = { point = "BOTTOM", anchorPoint = "TOP", width = LONG_SIDE, height = SHORT_SIDE },
}

local Art = {}
ns.ProcArt = Art

function Art:GetAnchor()
    if not self.anchor then
        self.anchor = CreateFrame("Frame", nil, UIParent)
        self.anchor:SetPoint("CENTER")
    end
    return self.anchor
end

-- settings: size and opacity in percent, distance from the center of the screen.
function Art:Layout(settings)
    local anchor, scale = self:GetAnchor(), settings.size / 100
    anchor:SetScale(scale)
    anchor:SetAlpha(settings.opacity / 100)
    -- The scale must not change the distance.
    anchor:SetSize(2 * settings.distance / scale, 2 * settings.distance / scale)
end

-- Fills a frame with the art. Returns the animation to play when it appears.
function Art:Fill(frame, proc, side)
    local place, scale = SIDES[side], proc.scale or 1
    frame:SetSize(place.width * scale, place.height * scale)
    frame:ClearAllPoints()
    frame:SetPoint(place.point, self:GetAnchor(), place.anchorPoint)

    local texture = frame:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints()
    texture:SetTexture(proc.texture)
    if place.mirrored then
        texture:SetTexCoord(1, 0, 0, 1)
    end

    local pulse = texture:CreateAnimationGroup()
    pulse:SetLooping("REPEAT")
    for order, change in ipairs({ 1.08, 1 / 1.08 }) do
        local step = pulse:CreateAnimation("Scale")
        step:SetOrder(order)
        step:SetScale(change, change)
        step:SetDuration(0.5)
        step:SetSmoothing("IN_OUT")
    end
    pulse:Play()

    local fadeIn = texture:CreateAnimationGroup()
    local fade = fadeIn:CreateAnimation("Alpha")
    fade:SetFromAlpha(0)
    fade:SetToAlpha(1)
    fade:SetDuration(0.2)
    return fadeIn
end
