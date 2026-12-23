--[[
Gives the game's own cast bar our look, and gives it back.

The game sets parts of its look again on every cast, so we hook those functions and
put ours back right after. Only call functions of the bar here. Setting fields on it,
or calling its SetLook, marks the game's data as changed by an addon.
Blizzard's code is in Blizzard_UIPanels_Game: Shared/CastingBarFrame.lua and
Mainline/CastingBarFrame.xml.
]]
local _, ns = ...

local Style = ns.CastBarStyle

local FINISH_EFFECTS = { "StandardFinish", "CraftingFinish", "ChannelFinish" }
local INTERRUPT_EFFECTS = { "InterruptGlowAnim", "InterruptShakeAnim", "InterruptSparkAnim" }
local SPARK_EFFECTS = { "Spark", "StandardGlow", "ChannelShadow" }
local UNKNOWN_ICON = 134400 -- question mark

local Bar = { styled = false }
ns.CastBarBar = Bar

local function ForEachPart(bar, names, method)
    for _, name in ipairs(names) do
        if bar[name] then
            bar[name][method](bar[name])
        end
    end
end

local function SavePoints(region)
    local points = {}
    for index = 1, region:GetNumPoints() do
        points[index] = { region:GetPoint(index) }
    end
    return points
end

local function RestorePoints(region, points)
    region:ClearAllPoints()
    for _, point in ipairs(points) do
        region:SetPoint(unpack(point, 1, 5))
    end
end

-- The parts that the game sets itself in SetLook, for example when the bar is locked
-- to the player frame in edit mode.
function Bar:SaveLook()
    local bar = self.parts.bar
    self.look = {
        width = bar:GetWidth(), height = bar:GetHeight(),
        nameWidth = bar.Text:GetWidth(), nameHeight = bar.Text:GetHeight(),
        namePoints = SavePoints(bar.Text), nameFont = bar.Text:GetFontObject(),
        textBorder = bar.TextBorder:IsShown(),
    }
end

-- The parts that the game sets only once.
function Bar:SaveFixedParts()
    local bar = self.parts.bar
    self.fixed = {
        iconSize = bar.Icon:GetWidth(), iconPoints = SavePoints(bar.Icon),
        timePoints = SavePoints(bar.CastTimeText), timeFont = bar.CastTimeText:GetFontObject(),
        justify = bar.Text:GetJustifyH(),
    }
end

-- The highlighted box in edit mode. The game's own has room for the name below the bar.
function Bar:UpdateSelection()
    local bar, left, top, bottom = self.parts.bar, nil, 0, 0
    if self.styled then
        left = -Style:GetIconSpace(bar, self.settings)
    else -- the same as the game's AnchorSelectionFrame
        left = bar.attachedToPlayerFrame and -20 or 0
        top, bottom = bar.editModeSelectionTopOffset or 0, bar.editModeSelectionBottomOffset or 0
    end
    bar.Selection:ClearAllPoints()
    bar.Selection:SetPoint("TOPLEFT", bar, "TOPLEFT", left, top)
    bar.Selection:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, bottom)
    bar:UpdateClampOffsets()
end

function Bar:HideBlizzardParts()
    local bar = self.parts.bar
    bar.Border:Hide()
    bar.Background:Hide()
    bar.TextBorder:Hide()
    bar.Flash:Hide()
    ForEachPart(bar, SPARK_EFFECTS, "Hide")
end

function Bar:ShowIcon()
    local icon = self.parts.icon
    local texture = icon:GetTexture()
    if not issecretvalue(texture) and not texture then -- in edit mode, before the first cast
        icon:SetTexture(UNKNOWN_ICON)
    end
    icon:Show()
end

-- Only the number, without the game's text around it.
function Bar:UpdateTime()
    local bar, time = self.parts.bar, self.parts.time
    if not (bar.casting or bar.channeling) then
        if not bar.isInEditMode then
            time:SetText("")
        end
        return
    end
    local value, _, maximum = bar:GetValue(), bar:GetMinMaxValues()
    if issecretvalue(value) or issecretvalue(maximum) then
        return -- keep the game's text
    end
    time:SetText(("%.1f"):format(math.max(0, bar.casting and maximum - value or value)))
end

function Bar:Interrupt()
    local bar = self.parts.bar
    ForEachPart(bar, INTERRUPT_EFFECTS, "Stop")
    Style:SetFill(bar, self.settings, true)
    local _, maximum = bar:GetMinMaxValues()
    bar:SetValue(maximum) -- the effects we stopped would have done this
    self:UpdateTime()
end

function Bar:Create()
    local bar = PlayerCastingBarFrame
    self.parts = { bar = bar, icon = bar.Icon, name = bar.Text, time = bar.CastTimeText }
    self.parts.border, self.parts.background = Style:CreateBackdrop(bar)

    local function Hook(method, callback)
        hooksecurefunc(bar, method, function()
            if self.styled then
                callback()
            end
        end)
    end
    Hook("UpdateBarFillTexture", function() Style:SetFill(bar, self.settings) end)
    Hook("UpdateIconShown", function() self:ShowIcon() end)
    Hook("UpdateCastTimeText", function() self:UpdateTime() end)
    Hook("UpdateCastTimeTextShown", function() bar.CastTimeText:Show() end)
    Hook("ShowSpark", function() ForEachPart(bar, SPARK_EFFECTS, "Hide") end)
    Hook("PlayFadeAnim", function() bar.Flash:Hide() end)
    Hook("PlayFinishAnim", function() ForEachPart(bar, FINISH_EFFECTS, "Stop") end)
    Hook("PlayInterruptAnims", function() self:Interrupt() end)
    Hook("AnchorSelectionFrame", function() self:UpdateSelection() end)
    Hook("UpdateSystemSettingBarSize", function() self:Update(self.settings) end) -- the scale changed
    Hook("SetLook", function()
        self:SaveLook()
        self:Update(self.settings)
    end)
end

function Bar:Apply()
    if not self.styled then
        self:SaveLook()
        self:SaveFixedParts()
        self.styled = true
    end
    Style:Layout(self.parts, self.settings)
    Style:SetFill(self.parts.bar, self.settings)
    self.parts.border:Show()
    self.parts.background:Show()
    self.parts.time:Show()
    self:HideBlizzardParts()
    self:ShowIcon()
    self:UpdateTime()
    self:UpdateSelection()
end

function Bar:Restore()
    self.styled = false
    local bar, look, fixed = self.parts.bar, self.look, self.fixed
    self.parts.border:Hide()
    self.parts.background:Hide()
    bar.Border:Show()
    bar.Background:Show()
    bar.TextBorder:SetShown(look.textBorder)

    bar:SetSize(look.width, look.height)
    bar.Text:SetFontObject(look.nameFont)
    bar.Text:SetJustifyH(fixed.justify)
    bar.Text:SetSize(look.nameWidth, look.nameHeight)
    RestorePoints(bar.Text, look.namePoints)
    bar.CastTimeText:SetFontObject(fixed.timeFont)
    RestorePoints(bar.CastTimeText, fixed.timePoints)
    bar.Icon:SetSize(fixed.iconSize, fixed.iconSize)
    bar.Icon:SetTexCoord(0, 1, 0, 1)
    RestorePoints(bar.Icon, fixed.iconPoints)

    -- These only show and color parts, by the game's own rules.
    bar:UpdateIconShown()
    if not issecretvalue(bar.barType) and not issecretvalue(bar:GetValue()) then -- otherwise the next cast does it
        bar:UpdateCastTimeText()
        bar:UpdateCastTimeTextShown()
        bar:UpdateBarFillTexture(false)
    end
    self:UpdateSelection()
end

-- settings: enabled, width, height, classColor. Returns false when the game doesn't
-- allow it yet: frames that something protected is attached to can't change in combat.
function Bar:Update(settings)
    self.settings = settings
    if not settings.enabled and not self.styled then
        return true
    end
    if not self.parts then
        self:Create()
    end
    if InCombatLockdown() and self.parts.bar:IsProtected() then
        return false
    end
    if settings.enabled then
        self:Apply()
    else
        self:Restore()
    end
    return true
end
