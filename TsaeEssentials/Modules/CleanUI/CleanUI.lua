-- Hides what you rarely need until you point at it, and darkens Blizzard's borders.
local _, ns = ...

local Fader, Darkener, Window = ns.CleanUIFader, ns.CleanUIDarkener, ns.CleanUIWindow

local CleanUI = ns:NewModule("CleanUI", {
    command = "clean",
    title = "Clean UI",
    description = "Hide parts until mouseover, dark borders",
    defaults = { enabled = {} }, -- by key of the parts, all off at first
})

function CleanUI:OnInitialize()
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "Apply")

    -- The game makes party frames and divider lines when it needs them.
    PartyFrame:HookScript("OnShow", function() self:ApplyDark() end)
    for _, bar in ipairs({ MainActionBar, BagsBar }) do
        hooksecurefunc(bar, "UpdateDividers", function() self:ApplyDark() end)
    end
end

function CleanUI:Apply()
    for _, part in ipairs(ns.CleanUIHidden) do
        Fader:SetEnabled(part, self.db.enabled[part.key])
    end
    self:ApplyDark()
end

function CleanUI:ApplyDark()
    for _, part in ipairs(ns.CleanUIDark) do
        Darkener:SetEnabled(part, self.db.enabled[part.key])
    end
end

function CleanUI:OnCommand()
    if not Window.frame then
        Window:Create(self.db, {
            Set = function(key, enabled) self:Set(key, enabled) end,
            SetAll = function(enabled) self:SetAll(enabled) end,
        })
    end
    Window.frame:SetShown(not Window.frame:IsShown())
    self:UpdateWindow()
end

function CleanUI:Set(key, enabled)
    self.db.enabled[key] = enabled or nil
    self:Apply()
    self:UpdateWindow()
end

function CleanUI:SetAll(enabled)
    for _, parts in ipairs({ ns.CleanUIHidden, ns.CleanUIDark }) do
        for _, part in ipairs(parts) do
            self.db.enabled[part.key] = enabled or nil
        end
    end
    self:Apply()
    self:UpdateWindow()
end

function CleanUI:IsAllOn()
    for _, parts in ipairs({ ns.CleanUIHidden, ns.CleanUIDark }) do
        for _, part in ipairs(parts) do
            if not self.db.enabled[part.key] then
                return false
            end
        end
    end
    return true
end

function CleanUI:UpdateWindow()
    Window:Update(self.db.enabled, self:IsAllOn())
end
