--[[
Puts Blizzard's party and raid frames in a place and size of ours, and gives them back.

These frames belong to edit mode, which replaces SetScale, SetPoint and ClearAllPoints
with its own versions. Only use the plain ones (ending in Base) here, and never write
fields on the frames: that marks them as changed by an addon, and the game then blocks
them in combat. For the same reason nothing here runs in combat.
Blizzard's code is in Blizzard_EditMode/Shared/EditModeSystemTemplates.lua.
]]
local _, ns = ...

local Placement = { placed = {} } -- [frame] = true while it has our place
ns.RaidFramesPlacement = Placement

function Placement:GetFrame(profile)
    return profile.isParty and PartyFrame or CompactRaidFrameContainer
end

-- The scale and anchor from the edit mode layout. Offsets count in screen units.
function Placement:GetGamePlace(frame)
    local setting, scale = Enum.EditModeUnitFrameSetting.FrameSize, 1
    if frame == PartyFrame and C_GameRules.IsGameRuleActive(Enum.GameRule.ForcedPartyFrameScale) then
        scale = C_GameRules.GetGameRuleAsFloat(Enum.GameRule.ForcedPartyFrameScale, 2)
    elseif frame:HasSetting(setting) then
        scale = frame:GetSettingValue(setting) / 100
    end
    return scale, frame.systemInfo.anchorInfo
end

local function Place(frame, scale, point, relativeTo, relativePoint, x, y)
    frame:SetScaleBase(scale)
    frame:ClearAllPointsBase()
    frame:SetPointBase(point, relativeTo, relativePoint, x / scale, y / scale)
end

-- saved: { x, y, size }, from the top left of the screen to that of the frame.
-- Without it the frame goes back to its place in the edit mode layout.
function Placement:Set(frame, saved)
    if saved then
        Place(frame, saved.size / 100, "TOPLEFT", UIParent, "TOPLEFT", saved.x, saved.y)
        self.placed[frame] = true
    elseif self.placed[frame] then
        local scale, anchor = self:GetGamePlace(frame)
        Place(frame, scale, anchor.point, anchor.relativeTo, anchor.relativePoint, anchor.offsetX, anchor.offsetY)
        self.placed[frame] = nil
    end
end
