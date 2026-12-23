-- Colors the health bars of players by class, on Blizzard's own unit frames.
local _, ns = ...

local INTERVAL = 0.1 -- seconds between checks. The game has no event for every change of a target's target

local HealthBars = { colored = {} } -- [health bar] = true
ns.InterfaceHealthBars = HealthBars

local function GetClassColor(unit)
    if not unit or not UnitIsPlayer(unit) then
        return nil -- creatures keep the game's green
    end
    local _, class = UnitClass(unit)
    if issecretvalue(class) or not class then
        return nil
    end
    return RAID_CLASS_COLORS[class]
end

-- Blizzard never colors these bars itself, so white is their normal color. Only call
-- functions of the bar here. Setting fields on it can break the game's own code.
function HealthBars:SetColor(bar, color)
    if color then
        bar:SetStatusBarDesaturated(true) -- the green has to go first
        bar:SetStatusBarColor(color.r, color.g, color.b)
        self.colored[bar] = true
    elseif self.colored[bar] then
        bar:SetStatusBarDesaturated(false)
        bar:SetStatusBarColor(1, 1, 1)
        self.colored[bar] = nil
    end
end

function HealthBars:Update()
    for _, frame in ipairs({ PlayerFrame, TargetFrame, TargetFrame.totFrame, FocusFrame, FocusFrame.totFrame }) do
        -- In a vehicle the player's frame shows the vehicle, so ask the frame for its unit.
        self:SetColor(frame.healthbar, self.enabled and GetClassColor(frame.unit) or nil)
    end
end

function HealthBars:SetEnabled(enabled)
    self.enabled = enabled or false
    if enabled and not self.timer then
        local elapsed = 0
        self.timer = CreateFrame("Frame")
        self.timer:SetScript("OnUpdate", function(_, seconds)
            elapsed = elapsed + seconds
            if elapsed >= INTERVAL then
                elapsed = 0
                self:Update()
            end
        end)
    end
    if self.timer then
        self.timer:SetShown(self.enabled)
        self:Update()
    end
end
