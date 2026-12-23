--[[
Shows the art while you have the buff, and plays the sound.

In combat the game keeps buffs secret from addons. So we never look at them: we give
the game a frame for each buff, and the game shows and hides it. Blizzard's code for
this is in Blizzard_AuraContainer. The idea comes from the addon SpellActivationOverlay
by ennvina (MIT).
]]
local _, ns = ...

local Art = ns.ProcArt

local Alerts = {
    SOUND = 568263, -- the game's own sound/spells/alert_wl_shadowtrance.ogg
    slots = {}, -- names of the frames, by key of the proc
    enabled = {}, -- by key of the proc
    sounds = {}, -- by key of the proc
    sentByGame = {}, -- procs that the game shows itself, by key
}
ns.ProcAlerts = Alerts

function Alerts:Create()
    local anchor = Art:GetAnchor()
    self.container = CreateFrame("AuraContainer", nil, anchor, "CustomAuraContainerTemplate")
    self.container:SetAllPoints(anchor)
    self.container:SetUnit("player")

    for _, proc in ipairs(ns.ProcList) do
        self.slots[proc.key], self.enabled[proc.key] = {}, true -- the game starts them enabled
        for _, side in ipairs(proc.sides) do
            local name = proc.key .. side
            self.container:AddAuraSlot(name, "HELPFUL", {
                candidateFilters = { includeSpellIDs = { [proc.spellID] = true } },
                initializeFrame = function(frame) -- the only moment we may change it
                    frame:EnableMouse(false)
                    frame:AddAuraShownAnimation(Art:Fill(frame, proc, side))
                end,
            })
            table.insert(self.slots[proc.key], name)
        end
    end
end

-- The game has the same alerts as Retail. Where it shows one, ours would be double.
function Alerts:IsShownByGame(proc)
    return self.sentByGame[proc.key] == true
        and C_CVar.GetCVarBool("displaySpellActivationOverlays")
        and (tonumber(C_CVar.GetCVar("spellActivationOverlayOpacity")) or 0) > 0
end

-- The game is about to show art of its own. Returns true if we have the same proc.
function Alerts:OnGameAlert(spellID, texture)
    local found = false
    for _, proc in ipairs(ns.ProcList) do
        if (not issecretvalue(spellID) and spellID == proc.spellID)
            or (not issecretvalue(texture) and texture == proc.texture) then
            self.sentByGame[proc.key] = true
            found = true
        end
    end
    return found
end

-- Returns false when the sound has to wait: the game may refuse new ones in combat.
function Alerts:SetSound(proc, enabled)
    local id = self.sounds[proc.key]
    if enabled and not id then
        if InCombatLockdown() then
            return false
        end
        id = C_UnitAuras.AddAuraSound(Enum.UnitAuraSoundTrigger.Added, {
            unitToken = "player",
            spellID = proc.spellID,
            soundFileID = self.SOUND,
        })
        self.sounds[proc.key] = id
        return id ~= nil
    elseif not enabled and id then
        C_UnitAuras.RemoveAuraSound(id)
        self.sounds[proc.key] = nil
    end
    return true
end

-- Returns false when a sound has to be tried again after combat.
function Alerts:Update(settings)
    if not self.container then
        if not settings.enabled then
            return true
        end
        self:Create()
    end
    local done = true
    for _, proc in ipairs(ns.ProcList) do
        local enabled = settings.enabled and settings.procs[proc.key] and not self:IsShownByGame(proc)
        if self.enabled[proc.key] ~= enabled then
            self.enabled[proc.key] = enabled
            for _, name in ipairs(self.slots[proc.key]) do
                self.container:SetAuraSlotEnabled(name, enabled)
            end
        end
        done = self:SetSound(proc, enabled and settings.sound) and done
    end
    return done
end
