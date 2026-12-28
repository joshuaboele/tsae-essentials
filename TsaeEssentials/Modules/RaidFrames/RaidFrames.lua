-- Gives Blizzard's party and raid frames their own place and size per group size, and
-- switches by itself. Example players show how each one will look.
local _, ns = ...

local Profiles, Placement = ns.RaidFramesProfiles, ns.RaidFramesPlacement
local Preview, Window, Sizes = ns.RaidFramesPreview, ns.RaidFramesWindow, ns.RaidFramesSizes
local EditMode = ns.modules.EditMode

local SAVE_DELAY = 1 -- seconds after the last change, so a slider doesn't save the layout at every step
local CHECK_DELAY = 0.5 -- seconds the game gets to load a saved layout

local RaidFrames = ns:NewModule("RaidFrames", {
    command = "raid",
    title = "Raid frames",
    description = "Place and size per group size",
    -- profiles: by key, { x, y, size } and maybe { width, height } of one player. Empty at
    -- first, so nothing changes until you do. layoutSizes: see Sizes.lua.
    defaults = { enabled = true, profiles = {}, layoutSizes = {} },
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

-- The profile for the party and the one for the raid, with their saved values.
function RaidFrames:GetWanted()
    local wanted = {}
    for _, profile in ipairs({ Profiles.byKey.party5, Profiles:PickRaid() }) do
        local saved = self.db.enabled and Profiles:GetSaved(self.db.profiles, profile) or nil
        table.insert(wanted, { profile = profile, isParty = profile.isParty, saved = saved })
    end
    return wanted
end

function RaidFrames:Apply()
    if self:ApplyPlaces() then
        self:ApplySizes()
    end
end

-- Returns whether the frames can be changed now.
function RaidFrames:ApplyPlaces()
    if EditModeManagerFrame:IsEditModeActive() or not EditModeManagerFrame:IsInitialized() then
        return -- both end with an event that brings us back here
    end
    self.isWaiting = InCombatLockdown()
    if self.isWaiting then
        return
    end
    for _, want in ipairs(self:GetWanted()) do
        Placement:Set(Placement:GetFrame(want.profile), want.saved)
    end
    return true
end

function RaidFrames:ApplySizes()
    if Sizes:Write(self.db.layoutSizes, self:GetWanted()) then
        self.isUnchecked = true
    end
    if self.isUnchecked and not self.needsReload and not self.isChecking then
        self.isChecking = true
        C_Timer.After(CHECK_DELAY, function() self:CheckSizes(false) end)
    end
end

-- The game may not load a saved layout by itself. Then ask it once, and otherwise a
-- /reload does it.
function RaidFrames:CheckSizes(hasAsked)
    self.isChecking = false
    if EditModeManagerFrame:IsEditModeActive() or InCombatLockdown() then
        self.isWaiting = InCombatLockdown()
        return -- comes back when that ends
    end
    local isShown = Sizes:IsShown()
    if not isShown and not hasAsked then
        self.isChecking = true
        Sizes:Reload()
        C_Timer.After(CHECK_DELAY, function() self:CheckSizes(true) end)
        return
    end
    self.isUnchecked = false
    -- When the game loads it as part of our code, it can block or break its own frames.
    local isMarked = not issecurevariable(EditModeManagerFrame, "layoutInfo")
    if not isShown or isMarked then
        self.needsReload = true
        ns:Print("type /reload before you fight, to finish the new width and height of your raid frames.")
    end
    self:UpdateWindow()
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
            OnMoved = function(x, y) self:Save({ x = x, y = y }) end,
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
            Change = function(key, value)
                self:Save({ [key] = value })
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

-- Of one player: { width, height }.
function RaidFrames:GetPlayerSize()
    return Sizes:Get(self.db.layoutSizes, Profiles:GetSaved(self.db.profiles, self.picked), self.picked.isParty)
end

-- changes: any of x, y, size, width and height. The rest stays as it is.
function RaidFrames:Save(changes)
    local new = CopyTable(Profiles:GetSaved(self.db.profiles, self.picked) or {})
    if not new.x then
        -- Only then, because the example can be pushed back onto the screen.
        new.x, new.y = Preview:GetPosition()
        new.size = self:GetSize()
    end
    if changes.width or changes.height then
        local current = self:GetPlayerSize()
        new.width, new.height = current.width, current.height
    end
    for key, value in pairs(changes) do
        new[key] = value
    end
    self.db.profiles[self.picked.key] = new
    self:OnChanged()
end

function RaidFrames:OnChanged()
    self:ApplyPlaces()
    self:UpdateWindow()

    self.lastChange = (self.lastChange or 0) + 1
    local change = self.lastChange
    C_Timer.After(SAVE_DELAY, function()
        if change == self.lastChange then
            self:Apply()
            self:UpdateWindow()
        end
    end)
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
    if not Sizes:CanChange() then
        table.insert(lines, "For width and height, first make your own layout in edit mode. Blizzard's can't be changed.")
    end
    if self.needsReload then
        table.insert(lines, "|cffff6060Type /reload to finish the new width and height.|r")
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
    local playerSize = self:GetPlayerSize()
    Preview:Show(self.picked, Profiles:GetSaved(self.db.profiles, self.picked), playerSize)
    Window:Update({
        enabled = self.db.enabled,
        picked = self.picked,
        size = self:GetSize(),
        width = playerSize.width,
        height = playerSize.height,
        canResize = Sizes:CanChange(),
        text = self:GetText(),
        canReset = self.db.profiles[self.picked.key] ~= nil,
    })
end
