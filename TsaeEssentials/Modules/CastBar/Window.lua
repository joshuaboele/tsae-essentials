-- The window with a preview, the size sliders and the options.
local _, ns = ...

local Style = ns.CastBarStyle

local PADDING = 16
local WIDTH = 432
local PREVIEW_CENTER = 64 -- below the top
local TOP = 96
local ROW_HEIGHT = 28
local HINT_HEIGHT = 48
local SLIDER_X, SLIDER_WIDTH = 60, 270

-- The widest bar still fits in the preview.
local SLIDERS = {
    { key = "width", text = "Width", min = 120, max = 390 },
    { key = "height", text = "Height", min = 12, max = 40 },
}

local Window = { checks = {}, sliders = {} } -- by key of the setting
ns.CastBarWindow = Window

function Window:AddText(x, y, text)
    local line = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    return line
end

function Window:AddCheck(key, text, y, onChange)
    local check = CreateFrame("CheckButton", nil, self.frame, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", PADDING - 4, -y)
    check:SetScript("OnClick", function()
        onChange(key, check:GetChecked())
    end)
    local label = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    label:SetText(text)
    self.checks[key] = check
end

function Window:AddSlider(options, y, onChange)
    self:AddText(PADDING, y + 4, options.text)
    local slider = CreateFrame("Slider", nil, self.frame, "MinimalSliderTemplate")
    slider:SetSize(SLIDER_WIDTH, 19)
    slider:SetPoint("TOPLEFT", SLIDER_X, -y)
    slider:SetMinMaxValues(options.min, options.max)
    slider:SetValueStep(1)
    slider:SetScript("OnValueChanged", function(_, value, byPlayer)
        if byPlayer then
            onChange(options.key, math.floor(value + 0.5))
        end
    end)
    local value = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("LEFT", slider, "RIGHT", 8, 0)
    self.sliders[options.key] = { slider = slider, value = value }
end

function Window:CreatePreview()
    local bar = CreateFrame("StatusBar", nil, self.frame)
    local parts = {
        bar = bar,
        icon = bar:CreateTexture(nil, "ARTWORK"),
        name = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"),
        time = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"),
    }
    parts.border = Style:CreateBackdrop(bar)
    parts.icon:SetTexture("Interface\\Icons\\Spell_Nature_ResistNature")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0.4)
    self.preview = parts
end

-- onChange(key, value) is called when the player changes a setting.
function Window:Create(db, onChange)
    local bottom = TOP + 4 * ROW_HEIGHT + 8
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsCastBarWindow",
        title = "Cast bar",
        width = WIDTH,
        height = bottom + HINT_HEIGHT,
        db = db,
    })
    self:CreatePreview()
    self:AddCheck("enabled", "Use this look for my cast bar", TOP, onChange)
    self:AddCheck("classColor", "Class color", TOP + ROW_HEIGHT, onChange)
    for index, options in ipairs(SLIDERS) do
        self:AddSlider(options, TOP + (index + 1) * ROW_HEIGHT, onChange)
    end
    self:AddText(PADDING, bottom,
        "Set the size first, then move the bar in edit mode.\nThe bar turns red when a cast is interrupted or fails."):SetWidth(WIDTH - 2 * PADDING)
end

function Window:Update(settings)
    for key, check in pairs(self.checks) do
        check:SetChecked(settings[key])
    end
    for key, row in pairs(self.sliders) do
        row.slider:SetValue(settings[key])
        row.value:SetText(settings[key])
    end

    local preview = self.preview
    Style:Layout(preview, settings)
    Style:SetFill(preview.bar, settings)
    preview.name:SetText("Regrowth")
    preview.time:SetText("1.1")
    preview.bar:ClearAllPoints()
    preview.bar:SetPoint("CENTER", self.frame, "TOP", Style:GetIconSpace(preview.bar, settings) / 2, -PREVIEW_CENTER)
end
