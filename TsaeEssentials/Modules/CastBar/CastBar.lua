-- A flat cast bar with the spell's icon, name and time in it, for the player.
local _, ns = ...

local Bar, Window = ns.CastBarBar, ns.CastBarWindow

local CastBar = ns:NewModule("CastBar", {
    command = "cast",
    title = "Cast bar",
    description = "Flat cast bar with icon and time",
    defaults = { enabled = false, classColor = false, width = 260, height = 18 },
})

function CastBar:OnInitialize()
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "Apply")
    self:RegisterEvent("UI_SCALE_CHANGED", "Apply")
    self:RegisterEvent("DISPLAY_SIZE_CHANGED", "Apply")
    self:RegisterEvent("PLAYER_REGEN_ENABLED", "OnCombatEnd")
end

function CastBar:Apply()
    self.isWaiting = not Bar:Update(self.db)
end

function CastBar:OnCombatEnd()
    if self.isWaiting then
        self:Apply()
    end
end

function CastBar:OnCommand()
    if not Window.frame then
        Window:Create(self.db, function(key, value) self:Set(key, value) end)
    end
    Window.frame:SetShown(not Window.frame:IsShown())
    Window:Update(self.db)
end

function CastBar:Set(key, value)
    self.db[key] = value
    self:Apply()
    if self.isWaiting then
        ns:Print("your cast bar changes after combat.")
    end
    Window:Update(self.db)
end
