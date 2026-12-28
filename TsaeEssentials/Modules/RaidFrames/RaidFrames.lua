-- Gives Blizzard's party and raid frames their own place and size per group size, and
-- switches by itself. Example players show how each one will look.
local _, ns = ...

local Profiles, Placement = ns.RaidFramesProfiles, ns.RaidFramesPlacement
local Preview, Window = ns.RaidFramesPreview, ns.RaidFramesWindow
local EditMode = ns.modules.EditMode

local RaidFrames = ns:NewModule("RaidFrames", {
    command = "raid",
    title = "Raid frames",
    description = "Place and size per group size",
    -- profiles: by key, { x, y, size }. Empty at first, so nothing moves until you place one.
    defaults = { enabled = true, profiles = {} },
})

function RaidFrames:OnInitialize()
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "ApplySoon")
    self:RegisterEvent("GROUP_ROSTER_UPDATE", "ApplySoon")
    self:RegisterEvent("PLAYER_REGEN_ENABLED", "OnCombatEnd")
    -- The game puts the frames back in their edit mode place at these moments.
    self:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED", "ApplySoon")
    self:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", "ApplySoon")
    EventRegistry:RegisterCallback("EditMode.Enter", self.OnEditModeEnter, self)
    EventRegistry:RegisterCallback("EditMode.Exit", self.ApplySoon, self)
end

-- On the next frame, so the game has finished its own work for the same event.
function RaidFrames:ApplySoon()
    if self.isScheduled then
        return
    end
    self.isScheduled = true
    C_Timer.After(0, function()
        self.isScheduled = false
        self:Apply()
        self:UpdateWindow()
    end)
end

function RaidFrames:Apply()
    if EditModeManagerFrame:IsEditModeActive() or not EditModeManagerFrame:IsInitialized() then
        return -- both end with an event that brings us back here
    end
    self.isWaiting = InCombatLockdown()
    if self.isWaiting then
        return
    end
    for _, profile in ipairs({ Profiles.byKey.party5, Profiles:PickRaid() }) do
        local saved = self.db.enabled and Profiles:GetSaved(self.db.profiles, profile) or nil
        Placement:Set(Placement:GetFrame(profile), saved)
    end
end

function RaidFrames:OnCombatEnd()
    if EditModeManagerFrame:IsEditModeActive() then
        self:GiveBack() -- it was opened in combat
    elseif self.isWaiting then
        self:Apply()
        self:UpdateWindow()
    end
end

-- Edit mode has to show and save its own place, not ours. Saving writes the place
-- where the frames are at that moment into the layout.
function RaidFrames:GiveBack()
    Placement:Set(PartyFrame, nil)
    Placement:Set(CompactRaidFrameContainer, nil)
end

function RaidFrames:OnEditModeEnter()
    if not InCombatLockdown() then
        self:GiveBack()
    elseif next(Placement.placed) then
        ns:Print("don't save edit mode until combat ends, or your party and raid frames can lose their edit mode place.")
    end
    -- The game closes our windows in the same frame as it opens edit mode.
    if self.closedAt == GetTime() then
        Window.frame:Show()
    end
    self:UpdateWindow()
end

function RaidFrames:OnCommand()
    if Window:IsShown() then
        Window.frame:Hide()
        return
    end
    if not Window.frame then
        Preview:Create({
            OnMoved = function(x, y) self:Save(x, y, self:GetSize()) end,
            OnMouseDown = function() EditMode:SelectOwn(Preview.frame) end,
            GetName = function() return (Profiles:GetName(self.picked):gsub("^%l", string.upper)) end,
            GetUndo = function()
                local key = self.picked.key
                local old = self.db.profiles[key] -- nil when it had no place of its own
                return function()
                    self.db.profiles[key] = old
                    self:OnChanged()
                end
            end,
        })
        EditMode:AddFrame(Preview.frame)
        Window:Create(self.db, {
            SetEnabled = function(enabled)
                self.db.enabled = enabled
                self:OnChanged()
            end,
            Pick = function(profile)
                self.picked = profile
                EditMode:ForgetOwn(Preview.frame)
                self:UpdateWindow()
            end,
            SetSize = function(size)
                -- The example can be pushed back onto the screen, so keep a place we know.
                local saved = Profiles:GetSaved(self.db.profiles, self.picked)
                local x, y = Preview:GetPosition()
                self:Save(saved and saved.x or x, saved and saved.y or y, size)
            end,
            Reset = function()
                self.db.profiles[self.picked.key] = nil
                self:OnChanged()
            end,
            -- Both also run when the whole interface hides and returns, with Alt+Z or a movie.
            OnShow = function()
                self:UpdateWindow()
                EditMode:OpenAlone(Preview.frame)
            end,
            OnHide = function()
                self.closedAt = GetTime()
                Preview:Hide()
                EditMode:ForgetOwn(Preview.frame)
                EditMode:CloseAlone()
            end,
        })
    end
    self.picked = Profiles:GetCurrent() or self.picked or Profiles.byKey.raid10
    Window.frame:Show()
end

-- After edit mode closes, the grid and snapping stay for a window that is still open.
function RaidFrames:OnAlignClosed()
    if Window:IsShown() then
        EditMode:OpenAlone(Preview.frame)
    end
end

-- Of the picked profile, in percent.
function RaidFrames:GetSize()
    local saved = Profiles:GetSaved(self.db.profiles, self.picked)
    if saved then
        return saved.size
    end
    local scale = Placement:GetGamePlace(Placement:GetFrame(self.picked))
    return math.floor(scale * 100 + 0.5)
end

function RaidFrames:Save(x, y, size)
    self.db.profiles[self.picked.key] = { x = x, y = y, size = size }
    self:OnChanged()
end

function RaidFrames:OnChanged()
    self:Apply()
    self:UpdateWindow()
end

function RaidFrames:GetText()
    local picked, current = self.picked, Profiles:GetCurrent()
    local isEditMode = EditModeManagerFrame:IsEditModeActive()
    local lines = { isEditMode and "Drag the example players. They snap like your other frames, and their place is saved right away."
        or "Drag the example players to where you want your frames. They snap to the grid and to the frames you see. Hold Shift to place them freely." }
    if self.db.profiles[picked.key] then
        table.insert(lines, ("The %s has its own place and size."):format(Profiles:GetName(picked)))
    elseif Profiles:GetSaved(self.db.profiles, picked) then
        table.insert(lines, ("The %s is the same as the %s until you change it here."):format(
            Profiles:GetName(picked), Profiles:GetName(Profiles.byKey[picked.copyOf])))
    else
        table.insert(lines, ("The %s still has its place and size from edit mode."):format(Profiles:GetName(picked)))
    end
    if picked.isParty and not EditModeManagerFrame:UseRaidStylePartyFrames() then
        table.insert(lines, ("Turn on \"%s\" for the party frames in edit mode to make your party look like this."):format(
            HUD_EDIT_MODE_SETTING_UNIT_FRAME_RAID_STYLE_PARTY_FRAMES))
    end
    if isEditMode then
        table.insert(lines, "Your real frames move there when you close edit mode. Close this window to move the ones edit mode shows.")
    elseif self.isWaiting then
        table.insert(lines, "|cffff6060Your frames change after combat.|r")
    elseif current then
        table.insert(lines, ("You are in a %s now."):format(Profiles:GetName(current)))
    end
    return table.concat(lines, "\n\n")
end

function RaidFrames:UpdateWindow()
    if not Window:IsShown() then
        return
    end
    Preview:Show(self.picked, Profiles:GetSaved(self.db.profiles, self.picked))
    Window:Update({
        enabled = self.db.enabled,
        picked = self.picked,
        size = self:GetSize(),
        text = self:GetText(),
        canReset = self.db.profiles[self.picked.key] ~= nil,
    })
end
