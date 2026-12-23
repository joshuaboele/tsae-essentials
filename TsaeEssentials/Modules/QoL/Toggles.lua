local _, ns = ...

local FRIENDLY_NAMEPLATES = "nameplateShowFriendlyPlayers"

local function GetAlwaysShowHint()
    if not GetCVarBool("nameplateShowAll") then
        return "If nameplates only show in combat, turn on always showing them in the game's options."
    end
end

ns.QoLToggleGroups = {
    {
        title = "Nameplates and names", column = 1,
        {
            label = "Nameplates of friendly players",
            setting = FRIENDLY_NAMEPLATES,
            onValue = 1, offValue = 0,
            getHint = GetAlwaysShowHint,
        },
        {
            label = "Class colors on friendly players", -- the game can't color names without nameplates
            setting = "nameplateUseClassColorForFriendlyPlayerUnitNames",
            extraSettings = { "nameplateShowFriendlyClassColor" }, -- the health bars
            onValue = 1, offValue = 0,
            requires = FRIENDLY_NAMEPLATES,
            getHint = GetAlwaysShowHint,
        },
        {
            label = "Only names, no health bars",
            setting = "nameplateShowOnlyNameForFriendlyPlayerUnits",
            onValue = 1, offValue = 0,
            requires = FRIENDLY_NAMEPLATES,
            getHint = GetAlwaysShowHint,
        },
        { label = "Show friendly player names", setting = "UnitNameFriendlyPlayerName", onValue = 1, offValue = 0 },
        {
            label = "Minimum size of distant names",
            setting = "WorldTextMinSize",
            onValue = 8, offValue = 0,
            slider = { min = 0, max = 64, step = 2 }, -- same as the game's own slider
        },
    },
    {
        title = "Camera", column = 1,
        { label = "Zoom out further", setting = "cameraDistanceMaxZoomFactor", onValue = 2 }, -- the menu's maximum
        { label = "Wide field of view", setting = "cameraFov", onValue = 90 },
    },
    {
        title = "Combat text", column = 1,
        { label = "Hide names of healers", setting = "floatingCombatTextFriendlyHealers_v2", onValue = 0, offValue = 1 },
        { label = "Hide absorbs on me", setting = "floatingCombatTextCombatHealingAbsorbSelf_v2", onValue = 0, offValue = 1 },
        { label = "Hide absorbs on my target", setting = "floatingCombatTextCombatHealingAbsorbTarget_v2", onValue = 0, offValue = 1 },
    },
    {
        title = "Screen effects", column = 2,
        { label = "No camera shake", setting = "ShakeStrengthCamera", onValue = 0, offValue = 1 },
        { label = "No interface shake", setting = "ShakeStrengthUI", onValue = 0, offValue = 1 },
        { label = "Softer full screen effects", setting = "overrideScreenFlash", onValue = 1, offValue = 0 },
        { label = "No gray screen when dead", setting = "ffxDeath", onValue = 0, offValue = 1 },
        { label = "No screen glow", setting = "ffxGlow", onValue = 0, offValue = 1 },
    },
    {
        title = "Other", column = 2,
        { label = "Keep new spells off action bars", setting = "AutoPushSpellToActionBar", onValue = 0, offValue = 1 },
        { label = "Detailed combat log file", setting = "advancedCombatLogging", onValue = 1, offValue = 0 },
        { label = "Optimize network for speed", setting = "disableServerNagle", onValue = 1, offValue = 0 },
    },
}

-- Toggles we had until 0.8.1. Nothing in Forever uses these effects.
-- What they changed is put back at login.
ns.QoLRemovedSettings = { "ffxNether", "ffxVenari", "ffxLingeringVenari" }
