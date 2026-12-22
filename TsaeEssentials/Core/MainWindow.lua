-- The window behind /tes: one button for every module that has a command.
local _, ns = ...

local WIDTH = 280
local PADDING = 16
local TOP = 40 -- room for the title bar
local BUTTON_HEIGHT = 28
local ROW_HEIGHT = 58
local DEFAULT_X = -380 -- left of the center, so module windows open beside it

local MainWindow = { buttons = {} }
ns.MainWindow = MainWindow

function MainWindow:AddButton(module)
    local offset = TOP + #self.buttons * ROW_HEIGHT

    local button = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", PADDING, -offset)
    button:SetSize(WIDTH - 2 * PADDING, BUTTON_HEIGHT)
    button:SetText(module.title or module.name)
    button:SetScript("OnClick", function()
        module:OnCommand("")
    end)

    local description = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    description:SetPoint("TOP", button, "BOTTOM", 0, -4)
    description:SetWidth(WIDTH - 2 * PADDING)
    description:SetWordWrap(false)
    description:SetText(module.description or "")

    table.insert(self.buttons, button)
end

function MainWindow:Create()
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsMainWindow",
        title = "Tsae Essentials",
        width = WIDTH,
        height = TOP, -- grows with the buttons below
        x = DEFAULT_X,
        db = TsaeEssentialsDB.mainWindow,
    })
    for _, module in ipairs(ns.moduleOrder) do
        if module.command and module.OnCommand then
            self:AddButton(module)
        end
    end
    self.frame:SetHeight(TOP + #self.buttons * ROW_HEIGHT + 4)
end

function MainWindow:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function MainWindow:Toggle()
    if self:IsShown() then
        self.frame:Hide()
        return
    end
    if not self.frame then
        self:Create()
    end
    self.frame:Show()
end
