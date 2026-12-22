-- The window with the X and Y fields and the align buttons.
local _, ns = ...

local WIDTH, HEIGHT = 300, 250
local PADDING = 16
local BUTTON_WIDTH = (WIDTH - 2 * PADDING - 8) / 2

local Panel = {}
ns.EditModePanel = Panel

function Panel:AddText(font, y)
    local text = self.frame:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", PADDING, y)
    text:SetWidth(WIDTH - 2 * PADDING)
    text:SetJustifyH("LEFT")
    return text
end

function Panel:AddField(name, x, onEnter)
    local label = self.frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", x, -78)
    label:SetText(name)

    local field = CreateFrame("EditBox", nil, self.frame, "InputBoxTemplate")
    field:SetSize(80, 20)
    field:SetPoint("LEFT", label, "LEFT", 22, 0)
    field:SetAutoFocus(false)
    field:SetScript("OnEnterPressed", function()
        onEnter()
        field:ClearFocus()
    end)
    field:SetScript("OnEscapePressed", field.ClearFocus)
    return field
end

function Panel:AddButton(text, column, y, onClick)
    local button = CreateFrame("Button", nil, self.frame, "UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT", PADDING + column * (BUTTON_WIDTH + 8), y)
    button:SetSize(BUTTON_WIDTH, 24)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

-- actions: Apply(x, y), Mirror(), MatchX(), MatchY(), Undo(), SetLabelsShown(shown)
function Panel:Create(db, actions)
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsEditModePanel",
        title = "Align frames",
        width = WIDTH,
        height = HEIGHT,
        x = -480,
        db = db,
        keepOnEscape = true, -- Escape belongs to edit mode here
    })
    self.selected = self:AddText("GameFontNormalLarge", -32)
    self.reference = self:AddText("GameFontHighlightSmall", -54)

    local function Apply()
        actions.Apply(tonumber(self.x:GetText()), tonumber(self.y:GetText()))
    end
    self.x = self:AddField("X", PADDING, Apply)
    self.y = self:AddField("Y", PADDING + 126, Apply)

    self.mirror = self:AddButton("Mirror", 0, -106, actions.Mirror)
    self.undo = self:AddButton("Undo", 1, -106, actions.Undo)
    self.matchX = self:AddButton("Same X", 0, -134, actions.MatchX)
    self.matchY = self:AddButton("Same Y", 1, -134, actions.MatchY)

    local check = CreateFrame("CheckButton", nil, self.frame, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", PADDING - 4, -162)
    check:SetChecked(db.showLabels)
    check:SetScript("OnClick", function()
        actions.SetLabelsShown(check:GetChecked())
    end)
    local checkText = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    checkText:SetPoint("LEFT", check, "RIGHT", 2, 0)
    checkText:SetText("Show X and Y on every frame")

    self.message = self:AddText("GameFontHighlightSmall", -192)
end

local function UpdateField(field, value, enabled)
    if not field:HasFocus() then -- don't overwrite what the player is typing
        field:SetText(value and ns.FormatCoordinate(value) or "")
    end
    field:SetEnabled(enabled)
end

-- state: selected, reference (names), x, y, canMove, canUndo, message
function Panel:Update(state)
    self.selected:SetText(state.selected or "No frame selected")
    if state.reference then
        self.reference:SetText("Align to: " .. state.reference)
    else
        self.reference:SetText("Click the frame to align to, then the one to move.")
    end
    UpdateField(self.x, state.x, state.canMove)
    UpdateField(self.y, state.y, state.canMove)

    local canAlign = state.canMove and state.reference ~= nil
    self.mirror:SetEnabled(canAlign)
    self.matchX:SetEnabled(canAlign)
    self.matchY:SetEnabled(canAlign)
    self.undo:SetEnabled(state.canUndo)
    self.message:SetText(state.message or "")
end

function Panel:ClearFocus()
    self.x:ClearFocus()
    self.y:ClearFocus()
end
