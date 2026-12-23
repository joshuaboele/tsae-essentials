-- The window with three sections: a checkbox per part and one for the whole section.
local _, ns = ...

local PADDING = 16
local COLUMN_WIDTH = 170
local WIDTH = 2 * PADDING + 3 * COLUMN_WIDTH
local TOP = 36
local ROW_HEIGHT, TITLE_HEIGHT = 24, 20
local INDENT = 12 -- of the parts, below "All on or off"
local HINT_HEIGHT = 44

local Window = { checks = {}, sections = {} } -- checks by key of the setting
ns.InterfaceWindow = Window

function Window:AddText(font, x, y, text)
    local line = self.frame:CreateFontString(nil, "OVERLAY", font)
    line:SetPoint("TOPLEFT", x, -y)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    return line
end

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
    return check
end

function Window:AddSetting(key, text, x, row, actions)
    self.checks[key] = self:AddCheck(text, x, TOP + TITLE_HEIGHT + row * ROW_HEIGHT, function(enabled)
        actions.Set(key, enabled)
    end)
end

function Window:AddSection(title, parts, x, actions)
    self:AddText("GameFontNormal", x, TOP, title)
    local all = self:AddCheck("All on or off", x, TOP + TITLE_HEIGHT, function(enabled)
        actions.SetAll(parts, enabled)
    end)
    table.insert(self.sections, { parts = parts, all = all })

    for index, part in ipairs(parts) do
        self:AddSetting(part.key, part.text, x + INDENT, index, actions)
    end
end

-- actions: Set(key, enabled), SetAll(parts, enabled)
function Window:Create(db, actions)
    local rows = math.max(#ns.InterfaceBars + 1, #ns.InterfaceHidden, #ns.InterfaceDark + 3)
    local bottom = TOP + TITLE_HEIGHT + (rows + 1) * ROW_HEIGHT + 8
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsInterfaceWindow",
        title = "Interface",
        width = WIDTH,
        height = bottom + HINT_HEIGHT,
        db = db,
    })
    self:AddSection("Hide action bars", ns.InterfaceBars, PADDING, actions)
    self:AddSetting("barsInCombat", "Show bars in combat", PADDING, #ns.InterfaceBars + 1, actions)
    self:AddSection("Hide other parts", ns.InterfaceHidden, PADDING + COLUMN_WIDTH, actions)

    local x, row = PADDING + 2 * COLUMN_WIDTH, #ns.InterfaceDark + 1
    self:AddSection("Dark borders", ns.InterfaceDark, x, actions)
    self:AddSetting("extraDark", "Extra dark", x, row, actions)
    self:AddText("GameFontNormal", x, TOP + TITLE_HEIGHT + (row + 1) * ROW_HEIGHT + 8, "Unit frames")
    self:AddSetting("classColors", "Class-colored health bars", x, row + 2, actions)

    local hint = self:AddText("GameFontHighlightSmall", PADDING, bottom,
        "Hidden parts come back while you point at them. To remove the main bar's artwork, open edit mode, click Action Bar 1 and tick Hide Bar Art.")
    hint:SetWidth(WIDTH - 2 * PADDING)
end

local function IsAnyOn(parts, enabled)
    for _, part in ipairs(parts) do
        if enabled[part.key] then
            return true
        end
    end
    return false
end

local function IsAllOn(parts, enabled)
    for _, part in ipairs(parts) do
        if not enabled[part.key] then
            return false
        end
    end
    return true
end

-- enabled is a table of settings by key.
function Window:Update(enabled)
    for _, section in ipairs(self.sections) do
        section.all:SetChecked(IsAllOn(section.parts, enabled))
    end
    for key, check in pairs(self.checks) do
        check:SetChecked(enabled[key] or false)
    end
    self.checks.extraDark:SetEnabled(IsAnyOn(ns.InterfaceDark, enabled)) -- it needs dark borders
end
