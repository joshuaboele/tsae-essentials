-- The window with the on/off switch.
local _, ns = ...

local WIDTH, HEIGHT = 340, 132
local PADDING = 16

local Window = {}
ns.ChatLinksWindow = Window

-- onChange(enabled) is called when the player flips the switch.
function Window:Create(db, onChange)
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsChatLinksWindow",
        title = "Chat Links",
        width = WIDTH,
        height = HEIGHT,
        db = db,
    })
    local check = CreateFrame("CheckButton", nil, self.frame, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", PADDING - 4, -36)
    check:SetScript("OnClick", function()
        onChange(check:GetChecked())
    end)
    self.check = check
    local label = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    label:SetText("Make web links in chat clickable")

    local hint = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", PADDING, -68)
    hint:SetWidth(WIDTH - 2 * PADDING)
    hint:SetJustifyH("LEFT")
    hint:SetText("Click a link to copy it. Links sent while you're in a dungeon, raid or PvP match can stay plain, because the game hides that chat from addons.")
end

function Window:Update(enabled)
    self.check:SetChecked(enabled)
end
