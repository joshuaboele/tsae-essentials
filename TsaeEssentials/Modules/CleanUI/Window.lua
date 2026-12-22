-- The window with a checkbox per part and one for all of them.
local _, ns = ...

local PADDING = 16
local COLUMN_WIDTH = 190
local WIDTH = 2 * PADDING + 2 * COLUMN_WIDTH
local TOP = 66 -- below the checkbox for all
local ROW_HEIGHT, TITLE_HEIGHT = 24, 20
local HINT_HEIGHT = 56

local Window = { checks = {} }
ns.CleanUIWindow = Window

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

function Window:AddColumn(title, parts, x, set)
    self:AddText("GameFontNormal", x, TOP, title)
    for index, part in ipairs(parts) do
        local y = TOP + TITLE_HEIGHT + (index - 1) * ROW_HEIGHT
        self.checks[part.key] = self:AddCheck(part.text, x, y, function(enabled)
            set(part.key, enabled)
        end)
    end
end

-- actions: Set(key, enabled), SetAll(enabled)
function Window:Create(db, actions)
    local rows = math.max(#ns.CleanUIHidden, #ns.CleanUIDark)
    local bottom = TOP + TITLE_HEIGHT + rows * ROW_HEIGHT + 8
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsCleanUIWindow",
        title = "Clean UI",
        width = WIDTH,
        height = bottom + HINT_HEIGHT,
        db = db,
    })
    self.all = self:AddCheck("All on or off", PADDING, 32, actions.SetAll)
    self:AddColumn("Hide until mouseover", ns.CleanUIHidden, PADDING, actions.Set)
    self:AddColumn("Dark borders", ns.CleanUIDark, PADDING + COLUMN_WIDTH, actions.Set)

    local hint = self:AddText("GameFontHighlightSmall", PADDING, bottom,
        "To remove the main bar's artwork, open edit mode, click Action Bar 1 and tick Hide Bar Art.")
    hint:SetWidth(WIDTH - 2 * PADDING)
end

-- enabled is a table of settings by key.
function Window:Update(enabled, allOn)
    self.all:SetChecked(allOn)
    for key, check in pairs(self.checks) do
        check:SetChecked(enabled[key] or false)
    end
end
