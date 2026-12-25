-- Example players in the place and size of the real frames. You drag them to move those.
-- They are plain frames of our own, so they also work alone and in combat. In edit mode
-- they snap and align like the game's frames, see EditMode:AddFrame.
local _, ns = ...

local Placement = ns.RaidFramesPlacement

local GROUP_SIZE = 5
local MIN_WIDTH, MIN_HEIGHT = 72, 36 -- of one player, the same as the game's
local TITLE_HEIGHT = 14 -- above each group
local PARTY_PADDING = 2 -- left of the party
local BORDER_WIDTH, BORDER_HEIGHT = 8, 2 -- extra room when the game's border is on

local Preview = { players = {}, titles = {} }
ns.RaidFramesPreview = Preview

-- actions: OnMoved(x, y) when the player has moved the example, OnMouseDown(), GetName(),
-- GetUndo()
function Preview:Create(actions)
    local frame = CreateFrame("Frame", nil, UIParent)
    self.frame = frame
    frame:Hide()
    frame:SetFrameStrata("HIGH") -- the same as the raid frames
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function()
        frame.isDragging = true
        frame:StartMoving()
    end)
    frame:SetScript("OnDragStop", function()
        if frame.isDragging then
            self:StopDragging()
            actions.OnMoved(self:GetPosition())
        end
    end)
    frame:SetScript("OnMouseDown", actions.OnMouseDown)

    local highlight = CreateFrame("Frame", nil, frame)
    highlight:SetAllPoints()
    highlight:SetFrameLevel(frame:GetFrameLevel() + 10) -- above the players
    highlight:Hide()
    local color = highlight:CreateTexture(nil, "OVERLAY")
    color:SetAllPoints()
    color:SetColorTexture(1, 0.82, 0, 0.25)

    frame.isOurs, frame.Selection = true, frame
    frame.GetSystemName, frame.GetUndo = actions.GetName, actions.GetUndo
    function frame.MoveTo(_, moveX, moveY)
        local x, y = self:GetPosition()
        actions.OnMoved(x + moveX, y + moveY)
    end
    -- The real frames aren't where edit mode shows them when this place is in use, and
    -- what is anchored to them moves along.
    function frame.IsFrameAnchoredToMe(_, other)
        for _, real in ipairs({ PartyFrame, CompactRaidFrameContainer }) do
            if other == real or real:IsFrameAnchoredToMe(other) then
                return true
            end
        end
        return false
    end
    function frame.SetSelected(_, selected)
        highlight:SetShown(selected)
    end
end

function Preview:StopDragging()
    self.frame.isDragging = false
    self.frame:StopMovingOrSizing()
end

function Preview:GetPlayer(index)
    local player = self.players[index]
    if not player then
        player = CreateFrame("Frame", nil, self.frame)
        local background = player:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        background:SetColorTexture(0, 0, 0)
        local health = player:CreateTexture(nil, "ARTWORK")
        health:SetPoint("TOPLEFT", 1, -1)
        health:SetPoint("BOTTOMRIGHT", -1, 1)
        health:SetTexture("Interface\\RaidFrame\\Raid-Bar-Hp-Fill")
        health:SetVertexColor(0, 0.6, 0)
        local name = player:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        name:SetPoint("TOPLEFT", 3, -3)
        name:SetText("Player " .. index)
        self.players[index] = player
    end
    return player
end

function Preview:GetTitle(index)
    local title = self.titles[index]
    if not title then
        title = self.frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetHeight(TITLE_HEIGHT)
        self.titles[index] = title
    end
    return title
end

-- How the edit mode layout arranges these frames.
local function ReadLayout(isParty)
    local manager, systems = EditModeManagerFrame, Enum.EditModeUnitFrameSystemIndices
    local system = isParty and systems.Party or systems.Raid
    local layout = {
        width = manager:GetRaidFrameWidth(system, MIN_WIDTH),
        height = manager:GetRaidFrameHeight(system, MIN_HEIGHT),
        hasGroups = isParty or manager:ShouldRaidFrameShowSeparateGroups(),
        hasBorder = manager:ShouldRaidFrameDisplayBorder(system),
        perLine = GROUP_SIZE,
    }
    if layout.hasGroups then
        layout.isHorizontal = manager:ShouldRaidFrameUseHorizontalRaidGroups(system)
    else
        local settings = Enum.EditModeUnitFrameSetting
        layout.isHorizontal = CompactRaidFrameContainer:DoesSettingValueEqual(
            settings.RaidGroupDisplayType, Enum.RaidGroupDisplayType.CombineGroupsHorizontal)
        layout.perLine = math.max(1, CompactRaidFrameContainer:GetSettingValue(settings.RowSize))
    end
    return layout
end

-- Players fill one line after the other: a row, or a column. Every group is its own line.
function Preview:Arrange(profile)
    local layout = ReadLayout(profile.isParty)
    local width, height, perLine = layout.width, layout.height, layout.perLine
    local left, top = profile.isParty and PARTY_PADDING or 0, layout.hasGroups and TITLE_HEIGHT or 0
    local lineWidth, lineHeight = width, height + top
    if layout.hasGroups and layout.hasBorder and not layout.isHorizontal then
        lineWidth, left = width + BORDER_WIDTH, left + BORDER_WIDTH / 2
    end

    for index = 1, profile.size do
        local line, place = math.floor((index - 1) / perLine), (index - 1) % perLine
        local x, y
        if layout.isHorizontal then
            x, y = left + place * width, top + line * lineHeight
        else
            x, y = left + line * lineWidth, top + place * height
        end
        local player = self:GetPlayer(index)
        player:SetSize(width, height)
        player:ClearAllPoints()
        player:SetPoint("TOPLEFT", x, -y)
        player:Show()
        if layout.hasGroups and place == 0 then
            local title = self:GetTitle(line + 1)
            title:SetText(profile.isParty and PARTY or GROUP_NUMBER:format(line + 1))
            title:ClearAllPoints()
            title:SetPoint(layout.isHorizontal and "BOTTOMLEFT" or "BOTTOM", player, layout.isHorizontal and "TOPLEFT" or "TOP")
            title:Show()
        end
    end
    local lines = math.ceil(profile.size / perLine)
    for index = profile.size + 1, #self.players do
        self.players[index]:Hide()
    end
    for index = layout.hasGroups and lines + 1 or 1, #self.titles do
        self.titles[index]:Hide()
    end

    local longest = math.min(profile.size, perLine)
    if layout.isHorizontal then
        self.frame:SetSize(left + longest * width, lines * lineHeight)
    else
        local bottom = layout.hasGroups and layout.hasBorder and BORDER_HEIGHT or 0
        self.frame:SetSize((profile.isParty and PARTY_PADDING or 0) + lines * lineWidth, top + longest * height + bottom)
    end
end

-- From the top left of the screen, in screen units.
function Preview:GetPosition()
    local scale = self.frame:GetScale()
    local x = self.frame:GetLeft() * scale - UIParent:GetLeft()
    local y = self.frame:GetTop() * scale - UIParent:GetTop()
    return x, y
end

-- saved: { x, y, size }, or nil for the place in the edit mode layout.
function Preview:Show(profile, saved)
    if self.frame.isDragging then
        return -- someone joined or left the group in the meantime
    end
    local frame = self.frame
    self:Arrange(profile)
    frame:ClearAllPoints()
    if saved then
        local scale = saved.size / 100
        frame:SetScale(scale)
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", saved.x / scale, saved.y / scale)
    else
        local scale, anchor = Placement:GetGamePlace(Placement:GetFrame(profile))
        frame:SetScale(scale)
        frame:SetPoint(anchor.point, anchor.relativeTo, anchor.relativePoint, anchor.offsetX / scale, anchor.offsetY / scale)
    end
    frame:Show()
end

function Preview:Hide()
    if self.frame then
        self:StopDragging()
        self.frame:Hide()
    end
end
