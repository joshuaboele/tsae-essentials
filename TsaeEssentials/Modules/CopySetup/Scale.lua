-- Gives this character the interface scale of the one it was copied from. Positions in
-- an edit mode layout only fit the scale they were made in. The game's own option stops
-- at 0.65, so like other addons we set the scale ourselves, at every login.
local _, ns = ...

local TOLERANCE = 0.005
local RETRY_DELAY, CHECK_DELAY = 3, 8 -- seconds, other addons set theirs in the first ones

local Scale = {}
ns.CopySetupScale = Scale

local function IsSame(a, b)
    return math.abs(a - b) < TOLERANCE
end

-- What this character should get from another one, or nil when it has that already.
function Scale:GetNew(source)
    if source.scale and not IsSame(source.scale, UIParent:GetScale()) then
        return source.scale
    end
end

local function Set()
    local wanted = ns.character.copiedScale
    if wanted and not IsSame(wanted, UIParent:GetScale()) and not InCombatLockdown() then
        UIParent:SetScale(wanted)
    end
end

-- Call this at login and after loading screens.
function Scale:Keep()
    Set()
    if self.isChecking or not ns.character.copiedScale then
        return
    end
    self.isChecking = true
    C_Timer.After(RETRY_DELAY, Set)
    C_Timer.After(CHECK_DELAY, function()
        self.isChecking = false
        self:Check()
    end)
end

function Scale:OnCombatEnd()
    local wanted = ns.character.copiedScale
    if wanted and not IsSame(wanted, UIParent:GetScale()) then
        self:Keep()
    end
end

-- When another addon keeps setting its own scale, we stop instead of fighting it.
function Scale:Check()
    local wanted, scale = ns.character.copiedScale, UIParent:GetScale()
    if not wanted or IsSame(wanted, scale) or InCombatLockdown() then
        return
    end
    ns.character.copiedScale = nil
    ns:Print(("something else, probably another addon, sets the interface scale to %.2f here, so the copied scale of %.2f isn't used. Bars can be in other places than on your other character."):format(scale, wanted))
end

-- The game changed the scale, for example with another resolution. Wait a moment, so
-- we first hear about it when it was the player's own choice.
function Scale:OnGameChange()
    if not self.isChecking then
        C_Timer.After(0, function() self:Keep() end)
    end
end

-- The player picked a scale in the game's options. At login the game can report these too.
function Scale:OnSetting(name)
    name = tostring(name):lower()
    if (name == "uiscale" or name == "useuiscale") and ns.character.copiedScale and not self.isChecking then
        ns.character.copiedScale = nil
        ns:Print("you picked an interface scale yourself, so the copied one isn't used anymore.")
    end
end
