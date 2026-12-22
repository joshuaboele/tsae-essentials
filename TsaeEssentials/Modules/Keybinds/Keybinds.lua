-- /tes keys: lists good keys that aren't used. It never changes a binding.
local _, ns = ...

local REFRESH_DELAY = 0.2 -- one refresh for a burst of events

local Keybinds = ns:NewModule("Keybinds", {
    command = "keys",
    description = "List good keybinds you aren't using",
    defaults = { collapsed = { remaining = true, used = true } },
})

function Keybinds:OnInitialize()
    self:RegisterEvent("UPDATE_BINDINGS", "QueueRefresh")
    self:RegisterEvent("UPDATE_MACROS", "QueueRefresh")
    self:RegisterEvent("ACTIONBAR_SLOT_CHANGED", "QueueRefresh")
    self:RegisterEvent("PLAYER_REGEN_ENABLED", "QueueRefresh")
    self:RegisterEvent("PET_BAR_UPDATE", "QueueRefresh")
    self:RegisterEvent("UPDATE_SHAPESHIFT_FORMS", "QueueRefresh")
    self:RegisterEvent("ITEM_DATA_LOAD_RESULT", "OnItemLoaded")
end

-- Item names that weren't known yet have arrived.
function Keybinds:OnItemLoaded(_, itemID, success)
    if success and ns.KeybindAbilities:IsRequestedItem(itemID) then
        self:QueueRefresh()
    end
end

function Keybinds:OnCommand()
    local window = ns.KeybindWindow
    if window:IsShown() then
        window.frame:Hide()
        return
    end
    -- Forever limits what addons can read in combat, so only scan outside it.
    if InCombatLockdown() then
        ns:Print("the keybind list opens once you're out of combat.")
        return
    end
    if not window.frame then
        window:Create(self.db)
    end
    window:SetResult(ns.ScanKeybinds())
    window.frame:Show()
end

function Keybinds:QueueRefresh()
    if self.refreshQueued or not ns.KeybindWindow:IsShown() then
        return
    end
    self.refreshQueued = true
    C_Timer.After(REFRESH_DELAY, function()
        self.refreshQueued = false
        -- Leaving combat queues another refresh.
        if ns.KeybindWindow:IsShown() and not InCombatLockdown() then
            ns.KeybindWindow:SetResult(ns.ScanKeybinds())
        end
    end)
end
