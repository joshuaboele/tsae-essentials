local _, ns = ...

local Backup, Window = ns.Backup, ns.QoLWindow

local QoL = ns:NewModule("QoL", {
    command = "tweaks",
    oldCommand = "qol",
    title = "Game Tweaks",
    description = "Nameplates, camera, combat text and more",
    defaults = { chosen = {}, mergedClassColorsFor = {} },
})

local function EverySetting(toggle, test)
    if not test(toggle.setting) then
        return false
    end
    for _, setting in ipairs(toggle.extraSettings or {}) do
        if not test(setting) then
            return false
        end
    end
    return true
end

local function IsAvailable(toggle)
    return EverySetting(toggle, function(setting) return Backup:Exists(setting) end)
end

local function HasBackup(toggle)
    return not EverySetting(toggle, function(setting) return not Backup:Has(setting) end)
end

local function IsSettingOn(toggle, setting)
    if toggle.slider then
        return (tonumber(C_CVar.GetCVar(setting)) or 0) > toggle.slider.min
    end
    return Backup:IsSetTo(setting, toggle.onValue)
end

local function IsOn(toggle)
    return EverySetting(toggle, function(setting) return IsSettingOn(toggle, setting) end)
end

local function ForEachToggle(callback)
    for _, group in ipairs(ns.QoLToggleGroups) do
        for _, toggle in ipairs(group) do
            if IsAvailable(toggle) then
                callback(toggle)
            end
        end
    end
end

local function FindToggle(setting)
    local found
    ForEachToggle(function(toggle)
        if toggle.setting == setting then
            found = toggle
        end
    end)
    return found
end

local function TurnOn(toggle)
    local value = toggle.slider and QoL.db.chosen[toggle.setting] or toggle.onValue
    local changed = {}
    local done = EverySetting(toggle, function(setting)
        if IsSettingOn(toggle, setting) then
            return true
        end
        table.insert(changed, setting)
        return Backup:Set(setting, value)
    end)
    if not done then
        for _, setting in ipairs(changed) do
            Backup:Restore(setting)
        end
    end
    return done
end

local function TurnOff(toggle)
    local failed = false
    EverySetting(toggle, function(setting)
        if IsSettingOn(toggle, setting) and Backup:Restore(setting) == "failed" then
            failed = true
        end
        return true
    end)
    return not failed and not IsOn(toggle)
end

function QoL:OnInitialize()
    self:RegisterEvent("PLAYER_LOGIN", "OnLogin")
    self:RegisterEvent("PLAYER_LOGOUT", "SaveValues")
end

local function ForEachCharacterSetting(callback)
    ForEachToggle(function(toggle)
        EverySetting(toggle, function(setting)
            if Backup:IsPerCharacter(setting) then
                callback(setting, toggle)
            end
            return true
        end)
    end)
end

-- For Copy Setup: other characters can't read the settings the game keeps per character.
function QoL:SaveValues()
    self.db.values = {}
    ForEachCharacterSetting(function(setting)
        self.db.values[setting] = C_CVar.GetCVar(setting)
    end)
end

function QoL:OnCopySetup(new, old)
    new.mergedClassColorsFor = old.mergedClassColorsFor
    local refused = {}
    ForEachCharacterSetting(function(setting, toggle)
        local value = new.values and new.values[setting]
        if value and not Backup:IsSetTo(setting, value) and not Backup:Set(setting, value)
            and not tContains(refused, toggle.label) then
            table.insert(refused, toggle.label)
        end
    end)
    return refused
end

function QoL:OnLogin()
    self:RestoreRemovedSettings()
    self:MergeClassColors()
end

function QoL:MergeClassColors()
    local character = UnitGUID("player")
    if self.db.mergedClassColorsFor[character] or InCombatLockdown() then
        return
    end
    self.db.mergedClassColorsFor[character] = true
    local name, bar = "nameplateUseClassColorForFriendlyPlayerUnitNames", "nameplateShowFriendlyClassColor"
    if Backup:Has(name) and Backup:IsSetTo(name, 1) and Backup:Exists(bar) and not Backup:IsSetTo(bar, 1)
        and Backup:IsSetTo("nameplateShowOnlyNameForFriendlyPlayerUnits", 1) then
        Backup:Set(bar, 1)
    end
end

function QoL:RestoreRemovedSettings()
    for _, setting in ipairs(ns.QoLRemovedSettings) do
        Backup:Restore(setting)
    end
end

function QoL:OnCommand()
    if not Window.frame then
        Window:Create(self.db, {
            Set = function(toggle, enabled) self:Set(toggle, enabled) end,
            SetAll = function(enabled) self:SetAll(enabled) end,
            SetValue = function(toggle, value) self:SetValue(toggle, value) end,
        })
    elseif Window.frame:IsShown() then
        Window.frame:Hide()
        return
    end
    self:Update()
    Window.frame:Show()
end

function QoL:Update(message)
    local allOn, hasBackup = true, false
    ForEachToggle(function(toggle)
        allOn = allOn and IsOn(toggle)
        hasBackup = hasBackup or HasBackup(toggle)
    end)
    local lines = { message }
    if Backup.isUnsaved and hasBackup then
        table.insert(lines, Backup.SAVE_HINT)
    end
    Window:Update(IsOn, IsAvailable, allOn, table.concat(lines, "\n"))
end

function QoL:Set(toggle, enabled)
    if InCombatLockdown() then
        self:Update("Settings can't be changed in combat.")
        return
    end
    local done, message
    if enabled then
        done = TurnOn(toggle)
        message = done and self:TurnOnRequired(toggle)
    else
        done = TurnOff(toggle)
        if not done and not HasBackup(toggle) then
            local ownValue = tonumber(C_CVar.GetCVar(toggle.setting))
            EverySetting(toggle, function(setting)
                Backup:Set(setting, toggle.offValue or C_CVar.GetCVarDefault(setting))
                return true
            end)
            done = not IsOn(toggle)
            message = toggle.slider and ("Your own value was %g. Move the slider there to get it back."):format(ownValue)
        end
    end
    if not done then
        self:Update(("\"%s\" stays as it is. The game refused, or it is the game's default."):format(toggle.label))
    else
        self:Update(message or nil)
    end
end

function QoL:TurnOnRequired(toggle)
    local required = toggle.requires and FindToggle(toggle.requires)
    if required and not IsOn(required) then
        if not TurnOn(required) then
            return ("To see it, turn on \"%s\" too. The game refused that just now."):format(required.label)
        end
        return ("\"%s\" is on now too, because this needs it."):format(required.label)
    end
    return toggle.getHint and toggle.getHint()
end

function QoL:SetValue(toggle, value)
    if InCombatLockdown() then
        self:Update("Settings can't be changed in combat.")
        return
    end
    if Backup:IsSetTo(toggle.setting, value) then
        return
    end
    local done = Backup:Set(toggle.setting, value)
    if done and value > toggle.slider.min then
        self.db.chosen[toggle.setting] = value
    end
    self:Update(not done and ("The game refused to change \"%s\"."):format(toggle.label) or nil)
end

function QoL:SetAll(enabled)
    if InCombatLockdown() then
        self:Update("Settings can't be changed in combat.")
        return
    end
    local refused, alreadyOn = {}, 0
    ForEachToggle(function(toggle)
        local done
        if enabled then
            done = TurnOn(toggle)
        else
            done = TurnOff(toggle)
            if not done and not HasBackup(toggle) then
                alreadyOn = alreadyOn + 1
                done = true
            end
        end
        if not done then
            table.insert(refused, toggle.label)
        end
    end)
    local lines = {}
    if alreadyOn > 0 then
        table.insert(lines, ("%d stay on, because you already had them that way."):format(alreadyOn))
    end
    if #refused > 0 then
        table.insert(lines, "The game refused: " .. table.concat(refused, ", ") .. ".")
    end
    self:Update(table.concat(lines, "\n"))
end
