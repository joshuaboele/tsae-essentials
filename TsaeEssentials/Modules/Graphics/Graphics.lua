-- Graphics settings with one click, and a way back.
local _, ns = ...

local Backup, Window = ns.Backup, ns.GraphicsWindow
local TITLES = { balanced = "Balanced", maxfps = "Max FPS" }
local NOT_IN_COMBAT = "Settings can't be changed in combat."
local RESTART = "Restart the game to finish. Exiting normally also keeps your old settings safe."

local Graphics = ns:NewModule("Graphics", {
    command = "graphics",
    title = "Graphics",
    description = "Set all graphics with one click",
    isShared = true, -- they fit your PC, not a character
    needsRestart = false,
})

function Graphics:OnCommand()
    if not Window.frame then
        Window:Create(self.db, {
            Apply = function(preset) self:Apply(preset) end,
            Revert = function() self:Revert() end,
        })
    elseif Window.frame:IsShown() then
        Window.frame:Hide()
        return
    end
    self:Update()
    Window.frame:Show()
end

local function IsAvailable(name, value)
    return Backup:Exists(name) and ns.IsGraphicsValueSupported(name, value)
end

-- Compares with the settings as they are now, because they can differ per
-- character and the player can change them by hand.
function Graphics:GetStatus()
    local preset = self.db.preset
    if not preset then
        return "none"
    end
    local different = 0
    for _, setting in ipairs(ns.GraphicsSettings) do
        local name, value = setting.name, ns.GetGraphicsPresetValue(setting, preset)
        if IsAvailable(name, value) and not Backup:IsSetTo(name, value) then
            different = different + 1
        end
    end
    if different > 0 then
        return ("%s, except %d %s"):format(TITLES[preset], different, different == 1 and "setting" or "settings")
    end
    return TITLES[preset]
end

function Graphics:Update(message)
    local canRevert = false
    for _, setting in ipairs(ns.GraphicsSettings) do
        canRevert = canRevert or Backup:Has(setting.name)
    end
    local lines = { message }
    if self.needsRestart then
        table.insert(lines, RESTART)
    elseif Backup.isUnsaved and canRevert then
        table.insert(lines, Backup.SAVE_HINT)
    end
    Window:Update(self:GetStatus(), canRevert, table.concat(lines, "\n"))
end

function Graphics:FollowUp(changed)
    local needs = {}
    for _, name in ipairs(changed) do
        needs[ns.GraphicsFollowUp[name] or "nothing"] = true
    end
    if needs.window then
        UpdateWindow()
    end
    self.needsRestart = self.needsRestart or needs.game or false
end

-- The window has room for a count, the names go to chat.
local function Report(text, names)
    if #names == 0 then
        return ""
    end
    ns:Print(("%s: %s"):format(text, table.concat(names, ", ")))
    return ("\n%s: %d, listed in chat."):format(text, #names)
end

function Graphics:Apply(preset)
    if InCombatLockdown() then
        self:Update(NOT_IN_COMBAT)
        return
    end
    local changed, refused, unavailable = {}, {}, {}
    for _, setting in ipairs(ns.GraphicsSettings) do
        local name, value = setting.name, ns.GetGraphicsPresetValue(setting, preset)
        if not IsAvailable(name, value) then
            table.insert(unavailable, name)
        elseif not Backup:IsSetTo(name, value) then
            table.insert(Backup:Set(name, value) and changed or refused, name)
        end
    end
    self.db.preset = preset
    self:FollowUp(changed)
    self:Update(TITLES[preset] .. " applied."
        .. Report("Refused by the game", refused)
        .. Report("Not available on this PC", unavailable))
end

function Graphics:Revert()
    if InCombatLockdown() then
        self:Update(NOT_IN_COMBAT)
        return
    end
    local result = { restored = {}, kept = {}, failed = {} }
    for _, setting in ipairs(ns.GraphicsSettings) do
        local outcome = Backup:Restore(setting.name)
        if outcome then
            table.insert(result[outcome], setting.name)
        end
    end
    if #result.failed == 0 then
        self.db.preset = nil
    end
    self:FollowUp(result.restored)
    self:Update((#result.failed == 0 and "Your own settings are back." or "Not everything could be put back.")
        .. Report("Kept, you changed them yourself", result.kept)
        .. Report("Refused by the game, try again", result.failed))
end
