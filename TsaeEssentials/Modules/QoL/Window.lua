-- The window with a checkbox per setting and one for all of them.
local _, ns = ...

local PADDING = 16
local COLUMN_WIDTH = 230
local WIDTH = 2 * PADDING + 2 * COLUMN_WIDTH
local TOP = 66 -- below the checkbox for all
local ROW_HEIGHT, SLIDER_HEIGHT, TITLE_HEIGHT, GROUP_GAP = 24, 24, 20, 8
local MESSAGE_HEIGHT = 56

local Window = { rows = {} }
ns.QoLWindow = Window

function Window:AddText(font, x, y, text)
    local line = self.frame:CreateFontString(nil, "OVERLAY", font)
    line:SetPoint("TOPLEFT", x, -y)
    line:SetJustifyH("LEFT")
    line:SetText(text or "")
    return line
end

-- Returns the checkbox and its text.
function Window:AddCheck(text, x, y, onClick)
    local check = CreateFrame("CheckButton", nil, self.frame, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", x - 4, -y)
    check:SetScript("OnClick", function()
        onClick(check:GetChecked())
    end)
    local label = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    label:SetText(text)
    return check, label
end

-- Returns the slider and the text with its value.
function Window:AddSlider(options, x, y, onChange)
    local slider = CreateFrame("Slider", nil, self.frame, "MinimalSliderTemplate")
    slider:SetSize(150, 19)
    slider:SetPoint("TOPLEFT", x + 22, -y)
    slider:SetMinMaxValues(options.min, options.max)
    slider:SetValueStep(options.step)
    slider:SetScript("OnValueChanged", function(_, value, byPlayer)
        if byPlayer then
            onChange(options.min + math.floor((value - options.min) / options.step + 0.5) * options.step)
        end
    end)
    local label = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", slider, "RIGHT", 8, 0)
    return slider, label
end

local function HeightOf(toggle)
    return ROW_HEIGHT + (toggle.slider and SLIDER_HEIGHT or 0)
end

-- actions: Set(toggle, enabled), SetAll(enabled), SetValue(toggle, value) for sliders
function Window:Create(db, actions)
    local bottoms = { TOP, TOP } -- of each column
    for _, group in ipairs(ns.QoLToggleGroups) do
        local height = TITLE_HEIGHT + GROUP_GAP
        for _, toggle in ipairs(group) do
            height = height + HeightOf(toggle)
        end
        bottoms[group.column] = bottoms[group.column] + height
    end
    local bottom = math.max(bottoms[1], bottoms[2])
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsQoLWindow",
        title = "Game Tweaks",
        width = WIDTH,
        height = bottom + MESSAGE_HEIGHT,
        db = db,
    })
    self.all = self:AddCheck("All on or off", PADDING, 32, actions.SetAll)

    local offsets = { TOP, TOP }
    for _, group in ipairs(ns.QoLToggleGroups) do
        local column = group.column
        local x, y = PADDING + (column - 1) * COLUMN_WIDTH, offsets[column]
        self:AddText("GameFontNormal", x, y, group.title)
        y = y + TITLE_HEIGHT
        for _, toggle in ipairs(group) do
            local check, label = self:AddCheck(toggle.label, x, y, function(enabled)
                actions.Set(toggle, enabled)
            end)
            local row = { toggle = toggle, check = check, label = label }
            if toggle.slider then
                row.slider, row.value = self:AddSlider(toggle.slider, x, y + ROW_HEIGHT, function(value)
                    actions.SetValue(toggle, value)
                end)
            end
            table.insert(self.rows, row)
            y = y + HeightOf(toggle)
        end
        offsets[column] = y + GROUP_GAP
    end

    self.message = self:AddText("GameFontHighlightSmall", PADDING, bottom)
    self.message:SetWidth(WIDTH - 2 * PADDING)
end

-- isOn and isAvailable are functions of a toggle.
function Window:Update(isOn, isAvailable, allOn, message)
    self.all:SetChecked(allOn)
    for _, row in ipairs(self.rows) do
        local available = isAvailable(row.toggle)
        row.check:SetChecked(isOn(row.toggle))
        row.check:SetEnabled(available)
        if row.slider then
            local value = tonumber(C_CVar.GetCVar(row.toggle.setting)) or row.toggle.slider.min
            row.slider:SetValue(value)
            row.slider:SetEnabled(available)
            row.value:SetText(available and ("%g"):format(value) or "")
        end
        row.label:SetText(available and row.toggle.label or ("|cff808080%s (n/a)|r"):format(row.toggle.label))
    end
    self.message:SetText(message or "")
end
