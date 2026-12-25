-- Gives this character the interface scale of the one it was copied from. Positions in
-- an edit mode layout only fit the scale they were made in. The game's own option stops
-- at 0.65, so like other addons we set the scale ourselves, at every login.
local _, ns = ...

local TOLERANCE = 0.005
local CHECK_DELAYS = { 3, 5, 5 } -- seconds after login, one after the other
local SETTINGS = { "useUiScale", "uiScale" } -- the game's own options

local Scale = {}
ns.CopySetupScale = Scale

local function IsSame(a, b)
    return math.abs(a - b) < TOLERANCE
end

local function IsRight()
    local wanted = ns.character.copiedScale
    return not wanted or IsSame(wanted, UIParent:GetScale())
end

-- What this character should get from another one, or nil when it has that already.
function Scale:GetNew(source)
    if source.scale and not IsSame(source.scale, UIParent:GetScale()) then
        return source.scale
    end
end

function Scale:Set()
    self.isWaiting = not IsRight() and InCombatLockdown()
    if not IsRight() and not self.isWaiting then
        UIParent:SetScale(ns.character.copiedScale)
    end
end

local function ReadSettings()
    local values = {}
    for index, name in ipairs(SETTINGS) do
        values[index] = tostring(C_CVar.GetCVar(name))
    end
    return table.concat(values, " ")
end

function Scale:OnLogin()
    self.settings = ReadSettings()
    self:Set()
end

-- The first time, the game and other addons can still set theirs for a while.
function Scale:OnEnteringWorld()
    if not self.isLoggedIn then
        self.isLoggedIn = true
        self:Set()
        self:CheckLater(1)
    else
        self:Check()
    end
end

function Scale:CheckLater(try)
    self.isStarting = CHECK_DELAYS[try] ~= nil
    if self.isStarting and ns.character.copiedScale then
        C_Timer.After(CHECK_DELAYS[try], function()
            if CHECK_DELAYS[try + 1] then
                self:Set()
            end
            self:CheckLater(try + 1)
            self:Check()
        end)
    end
end

-- Call this now and then. A scale that isn't ours, without the game having changed it,
-- comes from another addon. Then we stop instead of fighting it.
function Scale:Check()
    if IsRight() or InCombatLockdown() then
        return
    elseif self.isStarting or self.isWaiting then
        self:Set()
        return
    end
    local wanted = ns.character.copiedScale
    ns.character.copiedScale = nil
    ns:Print(("something else, probably another addon, sets the interface scale to %.2f here, so the copied scale of %.2f isn't used. Bars can be in other places than on your other character."):format(UIParent:GetScale(), wanted))
end

-- The game changed the scale, for example with another resolution. Wait a moment, so
-- we first hear about it when it was the player's own choice.
function Scale:OnGameChange()
    self.isWaiting = true
    C_Timer.After(0, function() self:Set() end)
end

-- Did the player pick another scale in the game's options?
function Scale:OnSetting()
    local settings = ReadSettings()
    if not self.settings or settings == self.settings then
        return
    end
    self.settings = settings
    if ns.character.copiedScale then
        ns.character.copiedScale = nil
        ns:Print("you picked an interface scale yourself, so the copied one isn't used anymore.")
    end
end
