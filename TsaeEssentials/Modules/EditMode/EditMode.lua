-- Adds X and Y values, mirroring and matching to the game's edit mode.
local _, ns = ...

local UPDATE_INTERVAL = 0.1

local Position, Panel, Labels = ns.EditModePosition, ns.EditModePanel, ns.EditModeLabels

local EditMode = ns:NewModule("EditMode", {
    command = "edit",
    title = "Edit mode",
    description = "Mirror and align frames in edit mode",
    defaults = { showLabels = true },
    undo = {},
})

-- One decimal, without a trailing ".0" or a "-0".
function ns.FormatCoordinate(value)
    local rounded = math.floor(value * 10 + 0.5) / 10
    if rounded == 0 then
        rounded = 0
    end
    return (("%.1f"):format(rounded):gsub("%.0$", ""))
end

function EditMode:OnInitialize()
    EventRegistry:RegisterCallback("EditMode.Enter", self.OnEnter, self)
    EventRegistry:RegisterCallback("EditMode.Exit", self.OnExit, self)
    EventRegistry:RegisterCallback("EditMode.SavedLayouts", self.OnSaved, self)

    -- Both buttons save on release, so on press is the last moment to write.
    local function WriteToLayout()
        Position:WriteToLayout()
    end
    EditModeManagerFrame.SaveChangesButton:HookScript("OnMouseDown", WriteToLayout)
    EditModeUnsavedChangesDialog.SaveAndProceedButton:HookScript("OnMouseDown", WriteToLayout)
end

function EditMode:OnCommand()
    -- Opening edit mode from an addon would mark all its frames as addon-changed.
    if not EditModeManagerFrame:IsEditModeActive() then
        ns:Print("open edit mode first, from the game menu or with /editmode. The align window opens with it.")
        return
    end
    Panel.frame:SetShown(not Panel.frame:IsShown())
end

function EditMode:OnEnter()
    if not Panel.frame then
        Panel:Create(self.db, {
            Apply = function(x, y) self:Move(x, y) end,
            Mirror = function() self:Align(function(x, y) return -x, y end) end,
            MatchX = function() self:Align(function(x) return x, nil end) end,
            MatchY = function() self:Align(function(_, y) return nil, y end) end,
            Undo = function() self:Undo() end,
            SetLabelsShown = function(shown) self:SetLabelsShown(shown) end,
        })
    end
    self.selected, self.previous, self.reference = nil, nil, nil
    self.unsaved = false
    wipe(self.undo)
    Position:Reset()

    Panel.frame:Show()
    self.ticker = self.ticker or C_Timer.NewTicker(UPDATE_INTERVAL, function() self:Update() end)
    self:Update()
end

function EditMode:OnExit()
    if self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    end
    if Panel.frame then
        Panel:ClearFocus()
        Panel.frame:Hide()
    end
    Labels:Hide()

    if self.unsaved then
        ns:Print("edit mode closed without saving, so the frames you aligned are back where they were.")
    end
    self.unsaved = false
    if Position:NeedsReload() then
        ns:Print("type /reload before you fight, so the game doesn't block any actions.")
    end
    Position:Reset()
end

function EditMode:OnSaved()
    Position:OnSaved()
    self.unsaved = false
end

function EditMode:SetLabelsShown(shown)
    self.db.showLabels = shown
    self:Update()
end

-- The frame selected before the current one is the one to align to.
function EditMode:UpdateSelection()
    local selected
    for _, frame in ipairs(EditModeManagerFrame.registeredSystemFrames) do
        if frame.isSelected then
            selected = frame
            break
        end
    end
    if selected ~= self.selected then
        Panel:ClearFocus()
    end
    if selected and selected ~= self.previous then
        self.reference = self.previous
        self.previous = selected
    end
    self.selected = selected
end

function EditMode:Update()
    self:UpdateSelection()

    self.unsaved = Position:HasUnsaved()
    if self.unsaved then
        -- Edit mode doesn't know about our moves, so it leaves these disabled.
        EditModeManagerFrame.SaveChangesButton:SetEnabled(true)
        EditModeManagerFrame.RevertAllChangesButton:SetEnabled(true)
    end

    if self.db.showLabels then
        Labels:Update(EditModeManagerFrame.registeredSystemFrames)
    else
        Labels:Hide()
    end

    local state = { canUndo = #self.undo > 0 and not InCombatLockdown() }
    if self.unsaved then
        state.message = "|cffffd100Not saved yet.|r Click Save in the edit mode window before you close it."
    end
    if self.reference then
        state.reference = self.reference:GetSystemName()
    end
    local selected = self.selected
    if selected then
        local problem = Position:GetProblem(selected)
        state.selected = selected:GetSystemName()
        state.x, state.y = Position:Get(selected)
        state.canMove = problem == nil
        state.message = problem or state.message
    end
    state.canMove = state.canMove or false
    Panel:Update(state)
end

-- A missing x or y keeps the current one.
function EditMode:Move(x, y)
    local frame = self.selected
    if not frame or Position:GetProblem(frame) then
        return
    end
    local oldX, oldY = Position:Get(frame)
    table.insert(self.undo, { frame = frame, x = oldX, y = oldY })
    Position:Set(frame, x or oldX, y or oldY)
    self:Update()
end

function EditMode:Align(getTarget)
    if not self.reference then
        return
    end
    local x, y = Position:Get(self.reference)
    if x then
        self:Move(getTarget(x, y))
    end
end

function EditMode:Undo()
    local step = self.undo[#self.undo]
    if not step or Position:GetProblem(step.frame) then
        return
    end
    table.remove(self.undo)
    Position:Set(step.frame, step.x, step.y)
    self:Update()
end
