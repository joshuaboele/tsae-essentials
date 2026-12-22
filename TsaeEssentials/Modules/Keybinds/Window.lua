-- The window that shows the scan result.
local _, ns = ...

local WIDTH, HEIGHT = 460, 560
local CONTENT_WIDTH = WIDTH - 50
local DETAIL_OFFSET = 130
local ICON_SIZE = 16

local SECTIONS = {
    { id = "blocked", title = "|cffff9933Binds that block your macros|r", hideWhenEmpty = true, ungrouped = true },
    { id = "free", title = "Free" },
    { id = "empty", title = "On an empty button", hideWhenEmpty = true },
    { id = "replace", title = "Used by something you may not need" },
    { id = "remaining", title = "Remaining keybinds", ungrouped = true },
    { id = "used", title = "Used by your abilities" },
}

local Window = {}
ns.KeybindWindow = Window

-- Lines are reused between refreshes, so old text never stays behind new text.
function Window:AcquireLine()
    self.lineCount = self.lineCount + 1
    local line = self.lines[self.lineCount]
    if not line then
        line = CreateFrame("Button", nil, self.content)
        line.left = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        line.left:SetPoint("LEFT")
        line.left:SetJustifyH("LEFT")
        line.left:SetWordWrap(false)
        line.icon = line:CreateTexture(nil, "ARTWORK")
        line.icon:SetSize(ICON_SIZE, ICON_SIZE)
        line.icon:SetPoint("LEFT", DETAIL_OFFSET, 0)
        line.right = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        line.right:SetPoint("LEFT", DETAIL_OFFSET + ICON_SIZE + 4, 0)
        line.right:SetPoint("RIGHT")
        line.right:SetJustifyH("LEFT")
        line.right:SetWordWrap(false)
        self.lines[self.lineCount] = line
    end
    return line
end

function Window:AddLine(options)
    local line = self:AcquireLine()
    local height = options.height or 18
    self.offset = self.offset + (options.spaceAbove or 0)

    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", options.indent or 0, -self.offset)
    line:SetSize(CONTENT_WIDTH - (options.indent or 0), height)
    line.left:SetFontObject(options.font or "GameFontHighlight")
    line.left:SetText(options.left or "")
    line.right:SetText(options.right or "")
    line.icon:SetTexture(options.icon)
    line.icon:SetShown(options.icon ~= nil)
    line:EnableMouse(options.onClick ~= nil)
    line:SetScript("OnClick", options.onClick)
    line:Show()

    self.offset = self.offset + height
end

function Window:AddSection(section, entries)
    local collapsed = self.db.collapsed
    self:AddLine({
        left = ("%s %s (%d)"):format(collapsed[section.id] and "+" or "-", section.title, #entries),
        font = "GameFontNormalLarge",
        height = 24,
        spaceAbove = 6,
        onClick = function()
            collapsed[section.id] = not collapsed[section.id]
            self:Render()
        end,
    })
    if collapsed[section.id] then
        return
    end

    local group
    for _, entry in ipairs(entries) do
        if not section.ungrouped and entry.group ~= group then
            group = entry.group
            self:AddLine({ left = group, font = "GameFontNormal", indent = 10, spaceAbove = 4 })
        end
        self:AddLine({ left = entry.text, right = entry.detail, icon = entry.icon, indent = 20 })
    end
end

function Window:Render()
    self.lineCount, self.offset = 0, 0

    for _, section in ipairs(SECTIONS) do
        local entries = self.result[section.id]
        if #entries > 0 or not section.hideWhenEmpty then
            self:AddSection(section, entries)
        end
    end
    if self.result.unreadableMacros > 0 then
        self:AddLine({
            left = ("|cffff9933Couldn't read %d macro(s), so their modifiers aren't counted.|r"):format(self.result.unreadableMacros),
            font = "GameFontHighlightSmall",
            spaceAbove = 8,
        })
    end

    for index = self.lineCount + 1, #self.lines do
        self.lines[index]:Hide()
    end
    self.content:SetHeight(self.offset + 10)
end

function Window:SavePosition()
    local point, _, relativePoint, x, y = self.frame:GetPoint(1)
    self.db.position = { point = point, relativePoint = relativePoint, x = x, y = y }
end

function Window:Create(db)
    self.db, self.lines = db, {}

    local frame = CreateFrame("Frame", "TsaeEssentialsKeybindWindow", UIParent, "BasicFrameTemplateWithInset")
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        self:SavePosition()
    end)

    local position = db.position
    if position then
        frame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
    else
        frame:SetPoint("CENTER")
    end

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Keybinds")

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -32)
    scroll:SetPoint("BOTTOMRIGHT", -32, 12)

    self.content = CreateFrame("Frame", nil, scroll)
    self.content:SetSize(CONTENT_WIDTH, 1)
    scroll:SetScrollChild(self.content)

    table.insert(UISpecialFrames, frame:GetName()) -- closes with Escape
    self.frame = frame
end

function Window:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function Window:SetResult(result)
    self.result = result
    self:Render()
end
