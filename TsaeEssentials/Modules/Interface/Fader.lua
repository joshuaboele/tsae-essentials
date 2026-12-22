-- Hides parts of the interface until the mouse is over them. It only changes how
-- see-through they are, which the game allows in combat too. Their keybinds keep working.
local _, ns = ...

local FADE_IN, FADE_OUT = 0.15, 0.3 -- seconds

local Fader = { groups = {}, barsInCombat = false }
ns.InterfaceFader = Fader

local function FindAll(paths)
    local found = {}
    for _, path in ipairs(paths or {}) do
        table.insert(found, ns.FindInterfacePart(path))
    end
    return found
end

local function AnyMouseOver(frames)
    for _, frame in ipairs(frames) do
        if frame:IsMouseOver() then
            return true
        end
    end
    return false
end

local function AnyMenuOpen(buttons)
    for _, button in ipairs(buttons) do
        if button:IsMenuOpen() then
            return true
        end
    end
    return false
end

local function SetAlpha(group, alpha)
    group.alpha = alpha
    for _, frame in ipairs(group.frames) do
        frame:SetAlpha(alpha)
    end
end

-- Both modes need every part in view.
local function IsArranging()
    return EditModeManagerFrame:IsEditModeActive() or KeybindFrames_InQuickKeybindMode()
end

local function ShouldShow(group)
    local part = group.part
    return AnyMouseOver(group.frames) or AnyMouseOver(group.hover) or AnyMenuOpen(group.menus)
        or part.isBar and Fader.barsInCombat and InCombatLockdown()
        or part.whileDragging and GetCursorInfo() ~= nil
        or part.isNeeded and part.isNeeded()
end

function Fader:Update(elapsed)
    local arranging = IsArranging()
    for _, group in pairs(self.groups) do
        if arranging or ShouldShow(group) then
            if group.alpha < 1 then
                SetAlpha(group, math.min(1, group.alpha + elapsed / FADE_IN))
            end
        elseif group.alpha > 0 then
            SetAlpha(group, math.max(0, group.alpha - elapsed / FADE_OUT))
        end
    end
end

-- part is an entry of ns.InterfaceBars or ns.InterfaceHidden.
function Fader:SetEnabled(part, enabled)
    local group = self.groups[part.key]
    if enabled and not group then
        self.groups[part.key] = {
            part = part,
            alpha = 1,
            frames = FindAll(part.frames),
            hover = FindAll(part.hover),
            menus = FindAll(part.menus),
        }
    elseif group and not enabled then
        SetAlpha(group, 1)
        self.groups[part.key] = nil
    end

    if not self.watcher then
        self.watcher = CreateFrame("Frame")
        self.watcher:SetScript("OnUpdate", function(_, elapsed) self:Update(elapsed) end)
    end
    self.watcher:SetShown(next(self.groups) ~= nil) -- costs nothing when all are off
end
