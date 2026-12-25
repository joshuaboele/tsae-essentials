-- The window with a checkbox per proc, the sliders and the preview button.
local _, ns = ...

local Art, Talents = ns.ProcArt, ns.ProcTalents

local PADDING = 16
local WIDTH = 380
local TOP = 36
local ROW_HEIGHT = 28
local INDENT = 16
local HINT_HEIGHT = 84
local SLIDER_X, SLIDER_WIDTH = 84, 220
local DEFAULT_X = -380 -- left of the center, so it doesn't cover the art

local SLIDERS = {
    { key = "size", text = "Size", min = 50, max = 200, step = 5, unit = "%" },
    { key = "opacity", text = "Opacity", min = 10, max = 100, step = 5, unit = "%" },
    { key = "distance", text = "Distance", min = 40, max = 400, step = 5, unit = "" },
}

local Window = { checks = {}, labels = {}, sliders = {}, previews = {} } -- by key of the setting or proc
ns.ProcsWindow = Window

function Window:AddText(x, y, text)
    local line = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    return line
end

function Window:AddCheck(key, text, x, y, onClick)
    local check = CreateFrame("CheckButton", nil, self.frame, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", x - 4, -y)
    check:SetScript("OnClick", function()
        onClick(key, check:GetChecked())
    end)
    local label = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    label:SetText(text)
    self.checks[key], self.labels[key] = check, label
end

function Window:AddSlider(options, y, onChange)
    self:AddText(PADDING, y + 4, options.text)
    local slider = CreateFrame("Slider", nil, self.frame, "MinimalSliderTemplate")
    slider:SetSize(SLIDER_WIDTH, 19)
    slider:SetPoint("TOPLEFT", SLIDER_X, -y)
    slider:SetMinMaxValues(options.min, options.max)
    slider:SetValueStep(options.step)
    slider:SetObeyStepOnDrag(true)
    slider:SetScript("OnValueChanged", function(_, value, byPlayer)
        if byPlayer then
            onChange(options.key, math.floor(value + 0.5))
        end
    end)
    local value = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("LEFT", slider, "RIGHT", 8, 0)
    self.sliders[options.key] = { slider = slider, value = value, unit = options.unit }
end

-- actions: Set(key, value), SetProc(key, enabled), PlaySound()
function Window:Create(db, actions)
    self.actions = actions
    local rows = #ns.ProcList + 2 + #SLIDERS
    local bottom = TOP + rows * ROW_HEIGHT + 4
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsProcsWindow",
        title = "Procs",
        width = WIDTH,
        height = bottom + 28 + 12 + HINT_HEIGHT,
        x = DEFAULT_X,
        db = db,
    })

    local y = TOP
    local function NextRow()
        y = y + ROW_HEIGHT
        return y - ROW_HEIGHT
    end
    self:AddCheck("enabled", "Show art beside my character for procs", PADDING, NextRow(), actions.Set)
    for _, proc in ipairs(ns.ProcList) do
        self:AddCheck(proc.key, proc.text, PADDING + INDENT, NextRow(), actions.SetProc)
    end
    self:AddCheck("sound", "Play a sound", PADDING, NextRow(), actions.Set)
    for _, options in ipairs(SLIDERS) do
        self:AddSlider(options, NextRow(), actions.Set)
    end

    self.previewButton = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
    self.previewButton:SetPoint("TOPLEFT", PADDING, -bottom)
    self.previewButton:SetSize(WIDTH - 2 * PADDING, 28)
    self.previewButton:SetScript("OnClick", function()
        self:SetPreview(not self.isPreviewing)
    end)
    self.frame:HookScript("OnHide", function()
        self:SetPreview(false)
    end)
    self:AddText(PADDING, bottom + 40,
        "These are the procs of your class. A gray one needs a talent you don't have. (?) means it still has to be checked in game.\n\nThe preview shows the procs you ticked, until you close this window. Where the game shows a proc itself, ours stays off."):SetWidth(WIDTH - 2 * PADDING)
end

function Window:CreatePreviews()
    for _, proc in ipairs(ns.ProcList) do
        local frame = CreateFrame("Frame", nil, Art:GetAnchor())
        frame:Hide()
        frame.fades = {}
        for _, layer in ipairs(proc.layers) do
            for _, side in ipairs(layer.sides) do
                local art = CreateFrame("Frame", nil, frame)
                table.insert(frame.fades, Art:Fill(art, layer, side, art))
            end
        end
        self.previews[proc.key] = frame
    end
end

function Window:SetPreview(enabled)
    if enabled and not next(self.previews) then
        self:CreatePreviews()
    end
    if enabled and self.settings.sound then
        self.actions.PlaySound()
    end
    self.isPreviewing = enabled
    self:Update(self.settings)
end

function Window:UpdatePreviews()
    for key, frame in pairs(self.previews) do
        local shown = self.isPreviewing and self.settings.procs[key] or false
        if shown and not frame:IsShown() then
            for _, fade in ipairs(frame.fades) do
                fade:Play()
            end
        end
        frame:SetShown(shown)
    end
end

-- Call this when your talents may have changed.
function Window:UpdateTalents()
    Talents:Read()
    for _, proc in ipairs(ns.ProcList) do
        local text = proc.text .. (proc.unsure and " (?)" or "")
        local isMissing = Talents:IsMissing(proc)
        if isMissing then
            text = text .. " - needs " .. proc.talent
        end
        local label = self.labels[proc.key]
        label:SetText(text)
        label:SetFontObject(isMissing and "GameFontDisableSmall" or "GameFontHighlightSmall")
    end
end

function Window:Update(settings)
    self.settings = settings
    self.checks.enabled:SetChecked(settings.enabled)
    self.checks.sound:SetChecked(settings.sound)
    for _, proc in ipairs(ns.ProcList) do
        self.checks[proc.key]:SetChecked(settings.procs[proc.key])
    end
    for key, row in pairs(self.sliders) do
        row.slider:SetValue(settings[key])
        row.value:SetText(settings[key] .. row.unit)
    end
    self.previewButton:SetText(self.isPreviewing and "Stop preview" or "Preview")
    self:UpdatePreviews()
end
