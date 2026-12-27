-- Retail's art beside your character when you get a proc.
local _, ns = ...

local Alerts, Art, Window = ns.ProcAlerts, ns.ProcArt, ns.ProcsWindow
local Own, OwnWindow = ns.OwnProcs, ns.OwnProcsWindow

local ticked = {} -- every proc of your class is on at first
for _, proc in ipairs(ns.ProcList) do
    ticked[proc.key] = true
end

local Procs = ns:NewModule("Procs", {
    command = "procs",
    title = "Procs",
    description = "Retail's art when you get a proc",
    defaults = {
        enabled = false,
        procs = ticked,
        own = {}, -- each with spellID, name, texture and place
        sound = true,
        size = 100, opacity = 100, distance = 100,
    },
})

function Procs:OnInitialize()
    self:RegisterEvent("PLAYER_LOGIN", "Apply")
    self:RegisterEvent("PLAYER_REGEN_ENABLED", "OnCombatEnd")
    self:RegisterEvent("SPELL_ACTIVATION_OVERLAY_SHOW", "OnGameAlert")
    self:RegisterEvent("CVAR_UPDATE", "Apply") -- the player may turn the game's own alerts on or off
    self:RegisterEvent("PLAYER_TALENT_UPDATE", "OnTalents")
    self:RegisterEvent("TRAIT_CONFIG_UPDATED", "OnTalents")
    self:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", "OnTalents")
    self:RegisterEvent("SPELL_DATA_LOAD_RESULT", "OnSpellData")
end

function Procs:Apply()
    Art:Layout(self.db)
    self.isWaiting = not Alerts:Update(self.db)
end

function Procs:OnCombatEnd()
    if self.isWaiting then
        self:Apply()
    end
end

function Procs:OnTalents()
    if Window.frame and Window.frame:IsShown() then
        Window:UpdateTalents()
    end
end

function Procs:OnGameAlert(_, spellID, texture)
    if Alerts:OnGameAlert(spellID, texture) then
        self:Apply()
    end
end

function Procs:OnCommand()
    if not Window.frame then
        Window:Create(self.db, {
            Set = function(key, value) self:Set(self.db, key, value) end,
            SetProc = function(key, enabled) self:Set(self.db.procs, key, enabled) end,
            PlaySound = function() self:PlaySound() end,
            ToggleOwn = function() self:ToggleOwn() end,
            OnHide = function()
                if OwnWindow.frame then
                    OwnWindow.frame:Hide()
                end
            end,
        })
    end
    Window:Update(self.db)
    Window.frame:SetShown(not Window.frame:IsShown())
    self:OnTalents()
end

function Procs:Set(settings, key, value)
    settings[key] = value
    self:Refresh()
end

function Procs:Refresh()
    self:Apply()
    Window:Update(self.db)
    OwnWindow:Update()
end

function Procs:ToggleOwn()
    if not OwnWindow.frame then
        OwnWindow:Create(self.db, {
            Save = function(...) return self:SaveOwn(...) end,
            Remove = function(spellID) self:RemoveOwn(spellID) end,
            SetProc = function(key, enabled) self:Set(self.db.procs, key, enabled) end,
        })
    end
    OwnWindow.frame:SetShown(not OwnWindow.frame:IsShown())
end

function Procs:OnSpellData(_, spellID)
    if Own:OnSpellData(spellID) then
        OwnWindow:Update()
    end
end

-- Adds a proc, or changes the one you have for this spell. Returns false in combat, when
-- the game may refuse the new frames.
function Procs:SaveOwn(spellID, name, texture, place)
    if InCombatLockdown() then
        ns:Print("procs can't be added or changed in combat.")
        return false
    end
    local entry = Own:Find(self.db.own, spellID)
    if not entry then
        entry = { spellID = spellID }
        table.insert(self.db.own, entry)
        self.db.procs[Own:GetKey(spellID)] = true
    end
    entry.name, entry.texture, entry.place = name, texture, place
    self:Refresh()
    return true
end

function Procs:RemoveOwn(spellID)
    for index, entry in ipairs(self.db.own) do
        if entry.spellID == spellID then
            table.remove(self.db.own, index)
            self.db.procs[Own:GetKey(spellID)] = nil
            break
        end
    end
    self:Refresh()
end

-- The other character can be of another class, so keep what you ticked and added for
-- this one.
function Procs:OnCopySetup(new, old)
    new.own = new.own or {}
    for _, entry in ipairs(old.own) do
        if not Own:Find(new.own, entry.spellID) then
            table.insert(new.own, entry)
        end
    end
    for index = #new.own, 1, -1 do
        if Own:IsInClassList(new.own[index].spellID) then -- no need to add it for this class
            table.remove(new.own, index)
        end
    end
    new.procs = new.procs or {}
    for key, enabled in pairs(old.procs) do
        if new.procs[key] == nil then
            new.procs[key] = enabled
        end
    end
end

function Procs:PlaySound()
    if not PlaySoundFile(Alerts.SOUND) then
        ns:Print("the game didn't play the proc sound. Check that its sound is on.")
    end
end
