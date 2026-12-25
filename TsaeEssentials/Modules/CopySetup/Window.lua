-- The window where you pick a character and read what the copy will do.
local _, ns = ...

local WIDTH, HEIGHT = 380, 300
local PADDING = 16
local TOP = 40
local TEXT_TOP = 78
local MAX_MENU_HEIGHT = 300

local Window = {}
ns.CopySetupWindow = Window

-- actions: GetCharacters(), GetText(character), IsPicked(character), Pick(character), Copy()
function Window:Create(db, actions)
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsCopySetupWindow",
        title = "Copy Setup",
        width = WIDTH,
        height = HEIGHT,
        db = db,
    })

    local label = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("TOPLEFT", PADDING, -TOP - 6)
    label:SetText("Copy from")

    self.dropdown = CreateFrame("DropdownButton", nil, self.frame, "WowStyle1DropdownTemplate")
    self.dropdown:SetPoint("TOPRIGHT", -PADDING, -TOP)
    self.dropdown:SetWidth(250)
    self.dropdown:SetDefaultText("Pick a character")
    self.dropdown:SetupMenu(function(_, root)
        root:SetScrollMode(MAX_MENU_HEIGHT)
        for _, character in ipairs(actions.GetCharacters()) do
            root:CreateRadio(actions.GetText(character), actions.IsPicked, actions.Pick, character)
        end
    end)

    self.text = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.text:SetPoint("TOPLEFT", PADDING, -TEXT_TOP)
    self.text:SetWidth(WIDTH - 2 * PADDING)
    self.text:SetJustifyH("LEFT")
    self.text:SetSpacing(2)

    self.button = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
    self.button:SetPoint("BOTTOM", 0, PADDING)
    self.button:SetSize(WIDTH - 2 * PADDING, 28)
    self.button:SetText("Copy and reload")
    self.button:SetScript("OnClick", actions.Copy)
end

-- Reads the characters again, and which one is picked.
function Window:UpdateMenu()
    self.dropdown:GenerateMenu()
end

function Window:Update(text, canCopy)
    self.text:SetText(text)
    self.button:SetEnabled(canCopy)
end
