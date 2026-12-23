-- The window with the preset buttons.
local _, ns = ...

local WIDTH, HEIGHT = 320, 290
local PADDING = 16
local BUTTON_WIDTH = (WIDTH - 2 * PADDING - 8) / 2
local EXPLANATION = "Balanced keeps the world looking good and lowers it in raids. Max FPS lowers nearly everything. "
    .. "Both only change graphics, display and frame rate settings."

local Window = {}
ns.GraphicsWindow = Window

function Window:AddText(font, y, text)
    local line = self.frame:CreateFontString(nil, "OVERLAY", font)
    line:SetPoint("TOPLEFT", PADDING, -y)
    line:SetWidth(WIDTH - 2 * PADDING)
    line:SetJustifyH("LEFT")
    line:SetText(text or "")
    return line
end

function Window:AddButton(text, x, y, width, onClick)
    local button = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", x, -y)
    button:SetSize(width, 26)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

-- actions: Apply(preset), Revert()
function Window:Create(db, actions)
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsGraphicsWindow",
        title = "Graphics",
        width = WIDTH,
        height = HEIGHT,
        db = db,
    })
    self.status = self:AddText("GameFontNormal", 34)
    self.balanced = self:AddButton("Balanced", PADDING, 54, BUTTON_WIDTH, function() actions.Apply("balanced") end)
    self.maxfps = self:AddButton("Max FPS", PADDING + BUTTON_WIDTH + 8, 54, BUTTON_WIDTH,
        function() actions.Apply("maxfps") end)
    self.revert = self:AddButton("Revert to my settings", PADDING, 84, WIDTH - 2 * PADDING, actions.Revert)
    self:AddText("GameFontHighlightSmall", 120, EXPLANATION)
    self.message = self:AddText("GameFontHighlightSmall", 172)
end

function Window:Update(status, canRevert, message)
    self.status:SetText("Preset: " .. status)
    self.revert:SetEnabled(canRevert)
    self.message:SetText(message or "")
end
