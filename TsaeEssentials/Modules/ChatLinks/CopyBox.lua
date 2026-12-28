-- The box with a clicked link, ready to copy. Addons can't open a browser.
local _, ns = ...

local WIDTH, HEIGHT = 400, 100
local PADDING = 16

local CopyBox = {}
ns.ChatLinksCopyBox = CopyBox

function CopyBox:Create(db)
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsCopyLinkWindow",
        title = "Copy link",
        width = WIDTH,
        height = HEIGHT,
        db = db,
    })
    local hint = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOP", 0, -36)
    hint:SetText("Press Ctrl+C, then paste it in your browser. Escape closes this.")

    local field = CreateFrame("EditBox", nil, self.frame, "InputBoxTemplate")
    field:SetSize(WIDTH - 2 * PADDING - 6, 20)
    field:SetPoint("TOP", 3, -60)
    field:SetAutoFocus(false)
    local function Close()
        self.frame:Hide()
    end
    field:SetScript("OnEscapePressed", Close)
    field:SetScript("OnEnterPressed", Close)
    field:SetScript("OnTextChanged", function(_, byPlayer)
        if byPlayer then -- typing would replace the selected link
            self:Fill()
        end
    end)
    field:SetScript("OnMouseUp", function() -- a click drops the selection
        field:HighlightText()
    end)
    self.field = field
end

-- The field keeps the keyboard while it's open, so the player couldn't move or cast.
function CopyBox:Close()
    if self.frame then
        self.frame:Hide()
    end
end

function CopyBox:Fill()
    self.field:SetText(self.url)
    self.field:SetCursorPosition(0)
    self.field:HighlightText()
end

function CopyBox:Open(url, db)
    if not self.frame then
        self:Create(db)
    end
    self.url = url
    self.frame:Show()
    self.frame:Raise()
    self:Fill()
    self.field:SetFocus()
end
