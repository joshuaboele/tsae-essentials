-- The window behind /tes: one button for every module that has a command.
local _, ns = ...

local WIDTH = 280
local PADDING = 16
local TOP = 40 -- room for the title bar
local BUTTON_HEIGHT = 28
local BUTTON_GAP = 10
local DESCRIPTION_HEIGHT = 20
local DEFAULT_X = -380 -- left of the center, so module windows open beside it

local MainWindow = { buttons = {}, bottom = TOP }
ns.MainWindow = MainWindow

function MainWindow:AddButton(module)
    -- The second template lets the game itself run the macro, so nothing it opens
    -- counts as opened by an addon. It does nothing in combat.
    local template = module.macro and "UIPanelButtonTemplate, InsecureActionButtonTemplate" or "UIPanelButtonTemplate"
    local button = CreateFrame("Button", nil, self.frame, template)
    button:SetPoint("TOPLEFT", PADDING, -self.bottom)
    button:SetSize(WIDTH - 2 * PADDING, BUTTON_HEIGHT)
    button:SetText(module.title or module.name)
    if module.macro then
        button:SetAttribute("type", "macro")
        button:SetAttribute("macrotext", module.macro)
        button:SetAttribute("useOnKeyDown", false) -- run on release, whatever the player's setting
        button:SetScript("PreClick", function() -- OnClick belongs to the template
            module:OnMacroButton()
        end)
    else
        button:SetScript("OnClick", function()
            module:OnCommand("")
        end)
    end

    self.bottom = self.bottom + BUTTON_HEIGHT + BUTTON_GAP

    if module.description then
        local description = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        description:SetPoint("TOP", button, "BOTTOM", 0, -4)
        description:SetWidth(WIDTH - 2 * PADDING)
        description:SetWordWrap(false)
        description:SetText(module.description)
        self.bottom = self.bottom + DESCRIPTION_HEIGHT
    end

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
    self.frame:SetHeight(self.bottom + 4)
end

function MainWindow:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function MainWindow:Hide()
    if self.frame then
        self.frame:Hide()
    end
end

function MainWindow:Toggle()
    if self:IsShown() then
        self:Hide()
        return
    end
    if not self.frame then
        self:Create()
    end
    self.frame:Show()
end
