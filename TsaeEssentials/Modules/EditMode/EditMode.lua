-- Adds X and Y values, mirroring, matching, snapping and a grid to the game's edit mode.
local _, ns = ...

local UPDATE_INTERVAL = 0.1

local Position, Panel, Labels = ns.EditModePosition, ns.EditModePanel, ns.EditModeLabels
local Snapping, Grid = ns.EditModeSnapping, ns.EditModeGrid

local EditMode = ns:NewModule("EditMode", {
    command = "edit",
    macro = "/editmode",
    title = "Enhanced edit mode",
    defaults = { showLabels = true, snap = true, grid = true, spacing = 20 },
    undo = {},
    ownFrames = {},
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

    -- A click on one of the game's frames, also on the one it already had selected.
    hooksecurefunc(EditModeManagerFrame, "SelectSystem", function() self:SelectOwn(nil) end)

    -- Both buttons save on release, so on press is the last moment to write.
    local function WriteToLayout()
        Position:WriteToLayout()
    end
    EditModeManagerFrame.SaveChangesButton:HookScript("OnMouseDown", WriteToLayout)
    EditModeUnsavedChangesDialog.SaveAndProceedButton:HookScript("OnMouseDown", WriteToLayout)

    -- The game only warns about its own unsaved changes when you switch layouts.
    EditModeManagerFrame.LayoutDropdown:HookScript("OnMouseDown", function()
        if Position:HasUnsaved() then
            ns:Print("you have unsaved moves. Click Save first, or they are lost when you switch or add a layout.")
        end
    end)

    -- Quick Keybind Mode and some settings windows hide edit mode for a moment,
    -- without the Exit event.
    EditModeManagerFrame:HookScript("OnHide", function() self:OnHidden() end)
    EditModeManagerFrame:HookScript("OnShow", function() self:OnShownAgain() end)
end

--[[
Lets a frame of our own take part in snapping, X and Y, and aligning. It never goes in
the game's list of frames. It needs, next to the usual functions of a frame:
  isOurs                      true
  Selection                   the part that counts, can be the frame itself
  isDragging                  true during a drag
  GetSystemName()
  MoveTo(x, y)                moves it by this much, in screen units, and saves that
  IsFrameAnchoredToMe(other)  true for frames it shouldn't snap to
  SetSelected(selected)       shows whether it is selected
  GetUndo()                   returns a function that puts the current place back
]]
function EditMode:AddFrame(frame)
    table.insert(self.ownFrames, frame)
end

-- The game's frames and ours. Always a new list, the game's own stays untouched.
function EditMode:GetFrames()
    local frames = {}
    for _, list in ipairs({ EditModeManagerFrame.registeredSystemFrames, self.ownFrames }) do
        for _, frame in ipairs(list) do
            table.insert(frames, frame)
        end
    end
    return frames
end

-- Call this when the player clicks one of our own frames, or with nil to let go of it.
-- The game's selected frame is let go too, because the arrow keys would still move it.
-- In combat that can't be done safely, but the game doesn't move frames then either.
function EditMode:SelectOwn(frame)
    local isEditMode = EditModeManagerFrame:IsEditModeActive()
    if frame and not isEditMode and not self.isAlone then
        return
    end
    if frame and frame ~= self.own and isEditMode then
        self:UpdateSelection() -- the frame we let go of is the one to align to
        if not InCombatLockdown() then
            EditModeManagerFrame:ClearSelectedSystem()
        end
    end
    self.own = frame
    for _, own in ipairs(self.ownFrames) do
        own:SetSelected(own == frame and isEditMode) -- alone there is nothing else to select
    end
end

-- When one of our own frames starts to stand for something else, or goes away.
function EditMode:ForgetOwn(frame)
    for index = #self.undo, 1, -1 do
        if self.undo[index].frame == frame then
            table.remove(self.undo, index)
        end
    end
    if not frame:IsShown() then
        if self.dragging == frame then
            self.dragging = nil
            Snapping:HideGuides()
        end
        if self.own == frame then
            self:SelectOwn(nil)
        end
        if self.reference == frame then
            self.reference = nil
        end
        if self.previous == frame then
            self.previous = nil
        end
    end
end

function EditMode:OnCommand()
    -- Opening edit mode from here would mark all its frames as addon-changed.
    -- Only a click on a button can do it safely.
    if not EditModeManagerFrame:IsEditModeActive() then
        ns:Print("use the Enhanced edit mode button in /tes, or type /editmode.")
        return
    end
    Panel.frame:SetShown(not Panel.frame:IsShown())
end

-- The button in the main window, just before it runs /editmode.
function EditMode:OnMacroButton()
    if EditModeManagerFrame:IsEditModeActive() then
        self:OnCommand() -- already open, so /editmode does nothing
    elseif InCombatLockdown() then
        ns:Print("the button can't open edit mode in combat.")
    else
        self.openedByButton = true
    end
end

-- Opens the align tools for one of our own frames, without the game's edit mode.
function EditMode:OpenAlone(frame)
    if EditModeManagerFrame:IsEditModeActive() then
        return -- they are already there
    end
    self.isAlone = true
    self:Open()
    self:SelectOwn(frame)
    self:Update()
end

function EditMode:CloseAlone()
    if self.isAlone then
        self:Stop()
        self:SelectOwn(nil)
        self.isAlone = false
    end
end

function EditMode:OnEnter()
    self.isAlone = false
    self:Open()
end

function EditMode:Open()
    ns.MainWindow:Hide() -- the align window opens in about the same place
    if not Panel.frame then
        Panel:Create(self.db, {
            Apply = function(x, y) self:Move(x, y) end,
            Mirror = function() self:Align(function(x, y) return -x, y end) end,
            MatchX = function() self:Align(function(x) return x, nil end) end,
            MatchY = function() self:Align(function(_, y) return nil, y end) end,
            Undo = function() self:Undo() end,
            SetOption = function(setting, value) self:SetOption(setting, value) end,
            SetSpacing = function(spacing) self:SetSpacing(spacing) end,
            OpenRaidFrames = function() ns.modules.RaidFrames:OnCommand("") end,
        })
        -- Follows a drag every frame, and only runs while the tools are open.
        self.dragWatcher = CreateFrame("Frame", nil, UIParent)
        self.dragWatcher:SetScript("OnUpdate", function() self:FollowDrag() end)
    end
    self:SelectOwn(nil)
    self.selected, self.previous, self.reference = nil, nil, nil
    self.unsaved = false
    self.closing = false
    self.hidden = nil
    self.layout = EditModeManagerFrame.layoutInfo.activeLayout
    wipe(self.undo)
    Position:Reset()

    Panel.frame:Show()
    self:Start()
end

function EditMode:Start()
    self.dragWatcher:Show()
    self.ticker = self.ticker or C_Timer.NewTicker(UPDATE_INTERVAL, function() self:Update() end)
    self:Update()
end

function EditMode:Stop()
    if self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    end
    if Panel.frame then
        Panel:ClearFocus()
        Panel.frame:Hide()
        self.dragWatcher:Hide()
    end
    self.dragging = nil
    Snapping:HideGuides()
    Grid:Hide()
    Labels:Hide()
end

-- Also runs when edit mode really closes. It isn't active anymore then.
function EditMode:OnHidden()
    if EditModeManagerFrame:IsEditModeActive() and Panel.frame and not self.hidden then
        self.hidden = { panelShown = Panel.frame:IsShown() }
        self:Stop()
    end
end

function EditMode:OnShownAgain()
    local hidden = self.hidden
    if hidden then
        self.hidden = nil
        Panel.frame:SetShown(hidden.panelShown)
        self:Start()
    end
end

function EditMode:OnExit()
    self:Stop()
    self:SelectOwn(nil)
    self.hidden = nil

    -- "Save and exit" can close edit mode just before we hear about the save, so
    -- wait a frame before telling the player anything.
    self.closing = true
    C_Timer.After(0, function()
        if self.closing then -- not opened again in the meantime
            self:FinishExit()
        end
    end)
end

function EditMode:FinishExit()
    self.closing = false

    if self.unsaved then
        ns:Print("edit mode closed without saving, so the frames you aligned are back where they were.")
    end
    self.unsaved = false
    if Position:NeedsReload(self.openedByButton) then
        ns:Print("type /reload before you fight, so the game doesn't block any actions.")
    end
    self.openedByButton = false
    Position:Reset()
    ns.modules.RaidFrames:OnAlignClosed()
end

function EditMode:OnSaved()
    if Position:OnSaved() then
        self.unsaved = false
    end
end

-- Positions from one layout mean nothing in another.
function EditMode:CheckLayout()
    local layout = EditModeManagerFrame.layoutInfo.activeLayout
    if layout == self.layout then
        return
    end
    self.layout = layout
    if self.unsaved then
        ns:Print("the layout changed before you saved, so your last moves in the old one are lost.")
    end
    wipe(self.undo)
    Position:ForgetMoves()
end

function EditMode:SetOption(setting, value)
    self.db[setting] = value
    self:Update()
end

function EditMode:SetSpacing(spacing)
    if spacing then
        self.db.spacing = Grid:ClampSpacing(spacing)
    end
    self:Update()
end

-- The game's own snapping and grid only count while its edit mode is open.
local function IsGameSnapping()
    return EditModeManagerFrame:IsEditModeActive() and EditModeManagerFrame:IsSnapEnabled()
end

local function IsGameGridShown()
    return EditModeManagerFrame:IsEditModeActive() and EditModeManagerFrame.Grid:IsShown()
end

function EditMode:IsGridShown()
    return self.db.grid and not IsGameGridShown()
end

-- Shift turns snapping off for as long as it is held.
function EditMode:FindSnap(frame)
    if not self.db.snap or IsGameSnapping() or IsShiftKeyDown() then
        return nil
    end
    return Snapping:Find(frame, self:GetFrames(), self.reference,
        self:IsGridShown() and self.db.spacing or nil)
end

-- Shows the guides during a drag. When it ends, the game has placed the frame
-- and noted its position, and then we move it the last bit.
function EditMode:FollowDrag()
    self:UpdateSelection()
    local frame = self.selected
    if frame and frame.isDragging then
        self.dragging = frame
        local _, _, guideX, guideY = self:FindSnap(frame)
        Snapping:ShowGuides(guideX, guideY)
        return
    end

    local dropped = self.dragging
    if not dropped then
        return
    end
    self.dragging = nil
    Snapping:HideGuides()
    local x, y, guideX, guideY = self:FindSnap(dropped)
    if (guideX or guideY) and not Position:GetProblem(dropped) then
        Position:Set(dropped, x, y)
    end
    self:Update()
end

-- The frame selected before the current one is the one to align to.
function EditMode:UpdateSelection()
    local selected = self.own
    for _, frame in ipairs(EditModeManagerFrame.registeredSystemFrames) do
        if not selected and frame.isSelected then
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
    if self.isAlone and not Panel.frame:IsShown() then
        self:CloseAlone() -- the player closed the align window
        return
    end
    self:UpdateSelection()
    self:CheckLayout()

    self.unsaved = Position:HasUnsaved()
    if self.unsaved then
        -- Edit mode doesn't know about our moves, so it leaves these disabled.
        EditModeManagerFrame.SaveChangesButton:SetEnabled(true)
        EditModeManagerFrame.RevertAllChangesButton:SetEnabled(true)
    end

    if self.db.showLabels then
        Labels:Update(self:GetFrames())
    else
        Labels:Hide()
    end

    if self:IsGridShown() then
        Grid:Show(self.db.spacing)
    else
        Grid:Hide()
    end

    local state = { canUndo = #self.undo > 0 and not InCombatLockdown() }
    state.isAlone = self.isAlone
    state.gameSnaps = IsGameSnapping()
    state.gameGrid = IsGameGridShown()
    if self.unsaved then
        state.message = "|cffffd100Not saved yet.|r Click Save in the edit mode window before you close it or switch layouts."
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
            or (selected == self.own and "This place is saved right away.") or nil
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
    table.insert(self.undo, { frame = frame, x = oldX, y = oldY, restore = frame.isOurs and frame:GetUndo() })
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
    if step.restore then
        step.restore()
    else
        Position:Set(step.frame, step.x, step.y)
    end
    self:Update()
end
