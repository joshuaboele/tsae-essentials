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
    sounds = {}, -- by spell ID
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
        for _, layer in ipairs(proc.layers) do
            for _, side in ipairs(layer.sides) do
                self:AddSlot(proc, layer, side)
            end
        end
    end
end

function Alerts:AddSlot(proc, layer, side)
    local spellIDs = {}
    for _, spellID in ipairs(proc.spellIDs) do
        spellIDs[spellID] = true
    end
    local name = proc.key .. side .. (layer.stacks or "")
    self.container:AddAuraSlot(name, "HELPFUL", {
        candidateFilters = { includeSpellIDs = spellIDs },
        initializeFrame = function(frame) -- the only moment we may change it
            frame:EnableMouse(false)
            local parent = frame
            if layer.stacks then
                -- We can't count stacks in combat. The game hides this bar below the
                -- minimum, and the art with it. The bar itself has nothing to draw.
                parent = CreateFrame("StatusBar", nil, frame)
                parent:SetAllPoints(frame)
            end
            frame:AddAuraShownAnimation(Art:Fill(frame, layer, side, parent))
            if layer.stacks then
                frame:SetApplicationBar(parent, { minApplications = layer.stacks, maxApplications = layer.stacks })
            end
        end,
    })
    table.insert(self.slots[proc.key], name)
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
        local same = false
        if not issecretvalue(spellID) then
            same = tContains(proc.spellIDs, spellID)
        elseif not issecretvalue(texture) then -- the next best thing, though two procs may share art
            for _, layer in ipairs(proc.layers) do
                same = same or texture == layer.texture
            end
        end
        if same then
            self.sentByGame[proc.key] = true
            found = true
        end
    end
    return found
end

-- Returns false when the sound has to wait: the game may refuse new ones in combat.
function Alerts:SetSound(proc, enabled)
    local done = true
    for _, spellID in ipairs(proc.spellIDs) do
        local id = self.sounds[spellID]
        if enabled and not id then
            if InCombatLockdown() then
                return false
            end
            id = C_UnitAuras.AddAuraSound(Enum.UnitAuraSoundTrigger.Added, {
                unitToken = "player",
                spellID = spellID,
                soundFileID = self.SOUND,
            })
            self.sounds[spellID] = id
            done = done and id ~= nil
        elseif not enabled and id then
            C_UnitAuras.RemoveAuraSound(id)
            self.sounds[spellID] = nil
        end
    end
    return done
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
        done = self:SetSound(proc, enabled and settings.sound and not proc.silent) and done
    end
    return done
end
