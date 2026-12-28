-- The window where you pick a group size and set its size on screen.
local _, ns = ...

local Profiles, Sizes = ns.RaidFramesProfiles, ns.RaidFramesSizes

local WIDTH, HEIGHT = 400, 430
local PADDING = 16
local BUTTONS_X, BUTTON_WIDTH, BUTTON_GAP = 110, 48, 6
local ROW_HEIGHT = 30
local TOP = 40
local SLIDER_X, SLIDER_WIDTH = 70, 250
local MIN_SIZE, MAX_SIZE = 50, 200

-- What the sliders change. unit is shown behind the value.
local SLIDERS = {
    { key = "width", label = "Width", min = Sizes.MIN_WIDTH, max = Sizes.MAX_WIDTH, step = Sizes.STEP, unit = "" },
    { key = "height", label = "Height", min = Sizes.MIN_HEIGHT, max = Sizes.MAX_HEIGHT, step = Sizes.STEP, unit = "" },
    { key = "size", label = "Zoom", min = MIN_SIZE, max = MAX_SIZE, step = 1, unit = "%" },
}

local Window = { buttons = {}, sliders = {}, values = {} } -- buttons by key of the profile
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

function Window:AddSlider(info, y, onChange)
    AddText(self.frame, PADDING, y + 4, info.label)
    local slider = CreateFrame("Slider", nil, self.frame, "MinimalSliderTemplate")
    slider:SetSize(SLIDER_WIDTH, 19)
    slider:SetPoint("TOPLEFT", SLIDER_X, -y)
    slider:SetMinMaxValues(info.min, info.max)
    slider:SetValueStep(info.step)
    slider:SetScript("OnValueChanged", function(_, value, byPlayer)
        if byPlayer then
            onChange(info.key, info.min + math.floor((value - info.min) / info.step + 0.5) * info.step)
        end
    end)
    local text = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", slider, "RIGHT", 8, 0)
    self.sliders[info.key], self.values[info.key] = slider, text
end

-- actions: SetEnabled(enabled), Pick(profile), Change(key, value) with a key of SLIDERS, Reset(), OnShow(), OnHide()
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
    for index, info in ipairs(SLIDERS) do
        self:AddSlider(info, TOP + (2 + index) * ROW_HEIGHT + 4, actions.Change)
    end

    self.text = AddText(self.frame, PADDING, TOP + (3 + #SLIDERS) * ROW_HEIGHT + 8, "")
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

-- state: enabled, picked (a profile), width, height, size, canResize (width and height),
-- text, canReset
function Window:Update(state)
    self.check:SetChecked(state.enabled)
    for key, button in pairs(self.buttons) do
        if key == state.picked.key then
            button:LockHighlight()
        else
            button:UnlockHighlight()
        end
    end
    for _, info in ipairs(SLIDERS) do
        self.sliders[info.key]:SetValue(state[info.key])
        self.sliders[info.key]:SetEnabled(info.key == "size" or state.canResize)
        self.values[info.key]:SetText(state[info.key] .. info.unit)
    end
    self.text:SetText(state.text)
    self.reset:SetEnabled(state.canReset)
end
