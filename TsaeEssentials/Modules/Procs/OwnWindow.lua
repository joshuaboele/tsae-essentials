-- The window where you add, change and remove your own procs. The art you pick shows
-- beside your character while the window is open.
local _, ns = ...

local Art, Own = ns.ProcArt, ns.OwnProcs

local WIDTH = 380
local PADDING = 16
local FIELD_X, FIELD_WIDTH = 76, 220
local INTRO_Y, ID_Y, ART_Y, PLACE_Y, SAVE_Y, OFF_Y, LIST_Y = 36, 90, 122, 154, 190, 220, 238
local ROW_HEIGHT = 28
local DEFAULT_X = 500 -- right of the center, so it doesn't cover the art

local Window = { rows = {}, arts = {}, texture = Own.ART[1].texture, place = Own.PLACES[1].key }
ns.OwnProcsWindow = Window

local function AddText(frame, x, y, text)
    local line = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", x, -y)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    return line
end

local function AddButton(frame, width, text, onClick)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

-- A list to pick one from. field is "texture" or "place", valueKey its name in the list.
function Window:AddDropdown(label, y, list, field, valueKey)
    AddText(self.frame, PADDING, y + 6, label)
    local dropdown = CreateFrame("DropdownButton", nil, self.frame, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("TOPLEFT", FIELD_X, -y)
    dropdown:SetWidth(FIELD_WIDTH)
    dropdown:SetupMenu(function(_, root)
        root:SetScrollMode(400)
        for _, item in ipairs(list) do
            root:CreateRadio(item.text,
                function(value) return self[field] == value end,
                function(value)
                    self[field] = value
                    self:Update()
                end,
                item[valueKey])
        end
    end)
    return dropdown
end

-- actions: Save(spellID, name, texture, place), Remove(spellID), SetProc(key, enabled)
function Window:Create(settings, actions)
    self.settings, self.actions = settings, actions
    settings.ownWindow = settings.ownWindow or {}
    self.frame = ns:CreateWindow({
        name = "TsaeEssentialsOwnProcsWindow",
        title = "Your own procs",
        width = WIDTH,
        height = LIST_Y, -- grows with the list
        x = DEFAULT_X,
        db = settings.ownWindow,
    })
    AddText(self.frame, PADDING, INTRO_Y,
        "Type the spell ID of a buff you get. It has to be the buff itself, not the talent that gives it. On Wowhead, it's the number in the link."):SetWidth(WIDTH - 2 * PADDING)

    AddText(self.frame, PADDING, ID_Y + 5, "Spell ID")
    self.field = CreateFrame("EditBox", nil, self.frame, "InputBoxTemplate")
    self.field:SetSize(70, 20)
    self.field:SetPoint("TOPLEFT", FIELD_X + 6, -ID_Y)
    self.field:SetAutoFocus(false)
    self.field:SetNumeric(true)
    self.field:SetMaxLetters(8)
    self.field:SetScript("OnTextChanged", function() self:Update() end)
    self.field:SetScript("OnEnterPressed", self.field.ClearFocus)
    self.field:SetScript("OnEscapePressed", self.field.ClearFocus)
    self.icon = self.frame:CreateTexture(nil, "ARTWORK")
    self.icon:SetSize(20, 20)
    self.icon:SetPoint("LEFT", self.field, "RIGHT", 8, 0)
    self.name = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.name:SetPoint("LEFT", self.icon, "RIGHT", 6, 0)
    self.name:SetPoint("RIGHT", self.frame, "RIGHT", -PADDING, 0)
    self.name:SetJustifyH("LEFT")
    self.name:SetWordWrap(false)

    self.artDropdown = self:AddDropdown("Art", ART_Y, Own.ART, "texture", "texture")
    self.placeDropdown = self:AddDropdown("Position", PLACE_Y, Own.PLACES, "place", "key")

    self.save = AddButton(self.frame, WIDTH - 2 * PADDING, "Add", function() self:OnSave() end)
    self.save:SetPoint("TOPLEFT", PADDING, -SAVE_Y)

    self.offText = AddText(self.frame, PADDING, OFF_Y, "Procs are turned off. Turn them on in the Procs window.")

    self.frame:HookScript("OnShow", function() self:Update() end)
    self.frame:HookScript("OnHide", function() self:ShowArt(nil) end)
end

function Window:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function Window:GetSpellID()
    return tonumber(self.field:GetText())
end

function Window:OnSave()
    local spellID = self:GetSpellID()
    local name = Own:Lookup(spellID)
    if name and self.actions.Save(spellID, name, self.texture, self.place) then
        self.field:SetText("")
        self.field:ClearFocus()
    end
    self:Update()
end

function Window:Edit(entry)
    self.texture, self.place = entry.texture, entry.place
    self.field:SetText(tostring(entry.spellID))
    self.artDropdown:GenerateMenu()
    self.placeDropdown:GenerateMenu()
    self:Update()
end

-- Shows the art of the choices in the window, or nothing if look is nil.
function Window:ShowArt(look)
    if self.look == look then
        return
    end
    self.look = look
    for _, art in pairs(self.arts) do
        art:Hide()
    end
    if look then
        if not self.arts[look] then
            self.arts[look] = Art:CreatePreview(Own:MakeProc({ spellID = 0, texture = self.texture, place = self.place }))
        end
        self.arts[look]:Appear()
    end
end

function Window:GetRow(index)
    local row = self.rows[index]
    if not row then
        row = CreateFrame("Frame", nil, self.frame)
        row:SetSize(WIDTH - 2 * PADDING, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", PADDING, -(LIST_Y + (index - 1) * ROW_HEIGHT))
        row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.check:SetSize(24, 24)
        row.check:SetPoint("LEFT", -4, 0)
        row.check:SetScript("OnClick", function()
            self.actions.SetProc(Own:GetKey(row.entry.spellID), row.check:GetChecked())
        end)
        row.remove = AddButton(row, 64, "Remove", function() self.actions.Remove(row.entry.spellID) end)
        row.remove:SetPoint("RIGHT")
        row.edit = AddButton(row, 44, "Edit", function() self:Edit(row.entry) end)
        row.edit:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)
        row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", row.check, "RIGHT", 2, 0)
        row.label:SetPoint("RIGHT", row.edit, "LEFT", -6, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        self.rows[index] = row
    end
    return row
end

function Window:Update()
    if not self:IsShown() then
        return
    end
    self.offText:SetShown(not self.settings.enabled)
    local entries = self.settings.own
    for index, entry in ipairs(entries) do
        local row = self:GetRow(index)
        row.entry = entry
        row.label:SetText(entry.name .. " (" .. entry.spellID .. ")")
        row.check:SetChecked(self.settings.procs[Own:GetKey(entry.spellID)])
        row:Show()
    end
    for index = #entries + 1, #self.rows do
        self.rows[index]:Hide()
    end
    self.frame:SetHeight(LIST_Y + #entries * ROW_HEIGHT + 12)

    local spellID = self:GetSpellID()
    local name, icon = Own:Lookup(spellID)
    local isKnown = spellID ~= nil and Own:Find(entries, spellID) ~= nil
    local isFull = not isKnown and #entries >= Own.MAX
    self.icon:SetTexture(name and icon or nil)
    if name then
        self.name:SetText(isFull and (Own.MAX .. " is the most you can have") or name)
    else
        self.name:SetText(icon) -- why there is no name
    end
    self.save:SetText(isKnown and "Save" or "Add")
    self.save:SetEnabled(name ~= nil and not isFull)
    self:ShowArt(self.texture .. self.place)
end
