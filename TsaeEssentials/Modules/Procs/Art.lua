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
    LEFT = { point = "RIGHT", anchorPoint = "LEFT", width = SHORT_SIDE, height = LONG_SIDE, x = -1, y = 0 },
    RIGHT = { point = "LEFT", anchorPoint = "RIGHT", width = SHORT_SIDE, height = LONG_SIDE, mirrored = true, x = 1, y = 0 },
    TOP = { point = "BOTTOM", anchorPoint = "TOP", width = LONG_SIDE, height = SHORT_SIDE, x = 0, y = 1 },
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

-- Fills a frame with one layer of a proc. The art itself goes in parent, the frame or
-- something in it. Returns the animation to play when it appears.
function Art:Fill(frame, layer, side, parent)
    local place, scale = SIDES[side], layer.scale or 1
    local outwards = (layer.offset or 0) * SHORT_SIDE * scale
    frame:SetSize(place.width * scale, place.height * scale)
    frame:ClearAllPoints()
    frame:SetPoint(place.point, self:GetAnchor(), place.anchorPoint, outwards * place.x, outwards * place.y)
    -- Higher stacks on top.
    frame:SetFrameLevel(self:GetAnchor():GetFrameLevel() + 2 * (layer.stacks or 1))

    local texture = parent:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints(frame)
    texture:SetTexture(layer.texture)
    if layer.color then
        texture:SetVertexColor(unpack(layer.color))
    end
    if layer.turned and side == "LEFT" then
        texture:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1) -- a quarter turn to the left
    elseif layer.turned then
        texture:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0) -- and to the right
    elseif place.mirrored then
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
    if not layer.still then
        pulse:Play()
    end

    local fadeIn = texture:CreateAnimationGroup()
    local fade = fadeIn:CreateAnimation("Alpha")
    fade:SetFromAlpha(0)
    fade:SetToAlpha(1)
    fade:SetDuration(0.2)
    return fadeIn
end

-- A frame with all the art of a proc, hidden at first. Appear() shows it with its fades.
function Art:CreatePreview(proc)
    local preview = CreateFrame("Frame", nil, self:GetAnchor())
    preview:Hide()
    local fades = {}
    for _, layer in ipairs(proc.layers) do
        for _, side in ipairs(layer.sides) do
            local frame = CreateFrame("Frame", nil, preview)
            table.insert(fades, self:Fill(frame, layer, side, frame))
        end
    end
    function preview:Appear()
        self:Show()
        for _, fade in ipairs(fades) do
            fade:Play()
        end
    end
    return preview
end
