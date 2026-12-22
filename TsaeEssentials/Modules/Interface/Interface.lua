-- Hides what you rarely need until you point at it, and darkens Blizzard's borders.
local _, ns = ...

local Fader, Darkener, Window = ns.InterfaceFader, ns.InterfaceDarkener, ns.InterfaceWindow

local Interface = ns:NewModule("Interface", {
    command = "interface",
    title = "Interface",
    description = "Hide parts until mouseover, dark borders",
    defaults = { enabled = {} }, -- by key of the parts, plus barsInCombat, all off at first
})

function Interface:OnInitialize()
    self:KeepOldSettings()
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "Apply")

    -- The game makes party frames and divider lines when it needs them.
    PartyFrame:HookScript("OnShow", function() self:ApplyDark() end)
    for _, bar in ipairs({ MainActionBar, BagsBar }) do
        hooksecurefunc(bar, "UpdateDividers", function() self:ApplyDark() end)
    end
end

-- This module was called CleanUI until 0.8.2.
function Interface:KeepOldSettings()
    local modules = TsaeEssentialsDB.modules
    if modules.CleanUI then
        self.db, modules.Interface, modules.CleanUI = modules.CleanUI, modules.CleanUI, nil
    end
end

function Interface:Apply()
    Fader.barsInCombat = self.db.enabled.barsInCombat
    for _, parts in ipairs({ ns.InterfaceBars, ns.InterfaceHidden }) do
        for _, part in ipairs(parts) do
            Fader:SetEnabled(part, self.db.enabled[part.key])
        end
    end
    self:ApplyDark()
end

function Interface:ApplyDark()
    for _, part in ipairs(ns.InterfaceDark) do
        Darkener:SetEnabled(part, self.db.enabled[part.key])
    end
end

function Interface:OnCommand()
    if not Window.frame then
        Window:Create(self.db, {
            Set = function(key, enabled) self:Set(key, enabled) end,
            SetAll = function(parts, enabled) self:SetAll(parts, enabled) end,
        })
    end
    Window.frame:SetShown(not Window.frame:IsShown())
    self:UpdateWindow()
end

function Interface:Set(key, enabled)
    self.db.enabled[key] = enabled or nil
    self:Apply()
    self:UpdateWindow()
end

-- parts is one section: ns.InterfaceBars, ns.InterfaceHidden or ns.InterfaceDark.
function Interface:SetAll(parts, enabled)
    for _, part in ipairs(parts) do
        self.db.enabled[part.key] = enabled or nil
    end
    self:Apply()
    self:UpdateWindow()
end

function Interface:UpdateWindow()
    Window:Update(self.db.enabled)
end
