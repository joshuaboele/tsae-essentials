-- Retail's art beside your character when you get a proc.
local _, ns = ...

local Alerts, Art, Window = ns.ProcAlerts, ns.ProcArt, ns.ProcsWindow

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
        })
    end
    Window:Update(self.db)
    Window.frame:SetShown(not Window.frame:IsShown())
    self:OnTalents()
end

function Procs:Set(settings, key, value)
    settings[key] = value
    self:Apply()
    Window:Update(self.db)
end

-- The other character can be of another class, so keep what you ticked for this one.
function Procs:OnCopySetup(new, old)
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
