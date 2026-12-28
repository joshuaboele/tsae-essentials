-- The window where you pick a group size and set its size on screen.
local _, ns = ...

local Profiles = ns.RaidFramesProfiles

local WIDTH, HEIGHT = 400, 350
local PADDING = 16
local BUTTONS_X, BUTTON_WIDTH, BUTTON_GAP = 110, 48, 6
local ROW_HEIGHT = 30
local TOP = 40
local SLIDER_X, SLIDER_WIDTH = 60, 260
local MIN_SIZE, MAX_SIZE = 50, 200

local Window = { buttons = {} } -- by key of the profile
ns.RaidFramesWindow = Window

local function AddText(frame, x, y, text)
    local line = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    return line
end

function Window:AddProfiles(label, isBattleground, y, onPick)
    AddText(self.frame, PADDING, y + 6, label)
    local x = BUTTONS_X
    for _, profile in ipairs(Profiles.list) do
        if (profile.isBattleground or false) == isBattleground then
            local button = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
            button:SetPoint("TOPLEFT", x, -y)
            button:SetSize(BUTTON_WIDTH, 24)
            button:SetText(profile.size)
            button:SetScript("OnClick", function() onPick(profile) end)
            self.buttons[profile.key] = button
            x = x + BUTTON_WIDTH + BUTTON_GAP
        end
    end
end

function Window:AddSlider(y, onChange)
    AddText(self.frame, PADDING, y + 4, "Size")
    self.slider = CreateFrame("Slider", nil, self.frame, "MinimalSliderTemplate")
    self.slider:SetSize(SLIDER_WIDTH, 19)
    self.slider:SetPoint("TOPLEFT", SLIDER_X, -y)
    self.slider:SetMinMaxValues(MIN_SIZE, MAX_SIZE)
    self.slider:SetValueStep(1)
    self.slider:SetScript("OnValueChanged", function(_, value, byPlayer)
        if byPlayer then
            onChange(math.floor(value + 0.5))
        end
    end)
    self.value = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.value:SetPoint("LEFT", self.slider, "RIGHT", 8, 0)
end

-- actions: SetEnabled(enabled), Pick(profile), SetSize(size), Reset(), OnShow(), OnHide()
function Window:Create(db, actions)
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsRaidFramesWindow",
        title = "Raid frames",
        width = WIDTH,
        height = HEIGHT,
        db = db,
    })
    self.frame:SetFrameStrata("DIALOG") -- above the example players
    self.frame:SetScript("OnShow", actions.OnShow)
    self.frame:SetScript("OnHide", actions.OnHide)

    self.check = CreateFrame("CheckButton", nil, self.frame, "UICheckButtonTemplate")
    self.check:SetSize(24, 24)
    self.check:SetPoint("TOPLEFT", PADDING - 4, -TOP + 4)
    self.check:SetScript("OnClick", function() actions.SetEnabled(self.check:GetChecked()) end)
    local label = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", self.check, "RIGHT", 2, 0)
    label:SetText("Switch place and size by group size")

    self:AddProfiles("Party and raid", false, TOP + ROW_HEIGHT, actions.Pick)
    self:AddProfiles("Battleground", true, TOP + 2 * ROW_HEIGHT, actions.Pick)
    self:AddSlider(TOP + 3 * ROW_HEIGHT + 4, actions.SetSize)

    self.text = AddText(self.frame, PADDING, TOP + 4 * ROW_HEIGHT + 8, "")
    self.text:SetWidth(WIDTH - 2 * PADDING)
    self.text:SetSpacing(2)

    self.reset = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
    self.reset:SetPoint("BOTTOM", 0, PADDING)
    self.reset:SetSize(WIDTH - 2 * PADDING, 24)
    self.reset:SetText("Reset this one")
    self.reset:SetScript("OnClick", actions.Reset)
end

function Window:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

-- state: enabled, picked (a profile), size, text, canReset
function Window:Update(state)
    self.check:SetChecked(state.enabled)
    for key, button in pairs(self.buttons) do
        if key == state.picked.key then
            button:LockHighlight()
        else
            button:UnlockHighlight()
        end
    end
    self.slider:SetValue(state.size)
    self.value:SetText(state.size .. "%")
    self.text:SetText(state.text)
    self.reset:SetEnabled(state.canReset)
end
