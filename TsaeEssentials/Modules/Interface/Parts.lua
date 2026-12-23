-- The parts of Blizzard's interface that this module changes, one toggle each.
local _, ns = ...

-- How bright the dark borders are, from 0 (black) to 1 (Blizzard's own).
ns.InterfaceBrightness = 0.35
ns.InterfaceExtraDarkBrightness = 0.1

-- Bar 1 holds the button to leave a vehicle or flight, and gets other abilities in
-- vehicles and some temporary forms. The spellbook only tells the other bars to show.
local function IsMainBarNeeded()
    return MainMenuBarVehicleLeaveButton:IsShown()
        or C_ActionBar.HasVehicleActionBar() or C_ActionBar.HasOverrideActionBar()
        or C_ActionBar.HasTempShapeshiftActionBar()
        or MultiBarBottomLeft:GetShowAllButtons()
end

-- An action bar, numbered as in edit mode.
local function ActionBar(number, name)
    return {
        key = "bar" .. number, text = "Action bar " .. number, frames = { name }, isBar = true,
        isNeeded = function()
            local bar = _G[name]
            local flyout = SpellFlyout and SpellFlyout:IsShown() and SpellFlyout.flyoutButton
            return bar:GetShowAllButtons() -- dragging a spell, or the spellbook is open
                or flyout and flyout.bar == bar -- choosing a spell from one of its buttons
                or number == 1 and IsMainBarNeeded()
        end,
    }
end

--[[
Hidden until the mouse is over them. Frames are written as in the game, for
example "MinimapCluster.Tracking". Ones that don't exist are skipped.
  frames         what to hide
  hover          other frames that also bring them back
  menus          dropdown buttons that keep them visible while their menu is open
  isBar          true for bars that "Show bars in combat" brings back
  whileDragging  true to show them while something is on the cursor
  isNeeded       returns true while they have something to tell the player
]]
ns.InterfaceBars = {
    ActionBar(1, "MainActionBar"),
    ActionBar(2, "MultiBarBottomLeft"),
    ActionBar(3, "MultiBarBottomRight"),
    ActionBar(4, "MultiBarRight"),
    ActionBar(5, "MultiBarLeft"),
    ActionBar(6, "MultiBar5"),
    ActionBar(7, "MultiBar6"),
    ActionBar(8, "MultiBar7"),
    { key = "stance", text = "Stance bar", frames = { "StanceBar" }, isBar = true },
    { key = "pet", text = "Pet bar", frames = { "PetActionBar" }, isBar = true, whileDragging = true },
}

ns.InterfaceHidden = {
    { key = "bags", text = "Bags", frames = { "BagsBar" }, whileDragging = true },
    {
        key = "menu", text = "Menu", frames = { "MicroMenuContainer" },
        isNeeded = function() -- a pulsing button, such as talents after leveling up
            for _, button in ipairs({ MicroMenu:GetChildren() }) do
                if button.FlashBorder and button.FlashBorder:IsVisible() then
                    return true
                end
            end
        end,
    },
    {
        key = "chat", text = "Chat buttons",
        frames = {
            "ChatFrameMenuButton", "ChatFrameChannelButton", "ChatFrameToggleVoiceDeafenButton",
            "ChatFrameToggleVoiceMuteButton", "QuickJoinToastButton", "TextToSpeechButtonFrame",
        },
        hover = { "ChatFrame1", "ChatFrame1ButtonFrame" },
        menus = { "ChatFrameMenuButton" },
        isNeeded = function() -- a group you can join, or a new voice channel
            local join, channels = QuickJoinToastButton, ChatFrameChannelButton
            return join and join.displayedToast ~= nil
                or channels and channels.Flash and channels.Flash:IsShown()
        end,
    },
    {
        key = "minimap", text = "Minimap buttons",
        frames = { "MinimapCluster.Tracking", "GameTimeFrame", "AddonCompartmentFrame" }, -- mail stays visible
        hover = { "MinimapCluster" },
        menus = { "MinimapCluster.Tracking.Button", "AddonCompartmentFrame" },
        isNeeded = function() -- a calendar invite
            return GameTimeCalendarInvitesTexture and GameTimeCalendarInvitesTexture:IsShown()
        end,
    },
}

-- Bars whose buttons go dark.
local ACTION_BARS = {
    "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight",
    "MultiBar5", "MultiBar6", "MultiBar7", "StanceBar", "PetActionBar", "PossessActionBar",
}

local function AddActionBars(add)
    for _, name in ipairs(ACTION_BARS) do
        local bar = _G[name]
        for _, button in pairs(bar and bar.actionButtons or {}) do
            add(button.NormalTexture)
            add(button.SlotArt)
            add(button.SlotBackground)
        end
    end
    -- The lines between the buttons of the main bar and the bags.
    for _, bar in ipairs({ MainActionBar, BagsBar }) do
        for _, pool in ipairs({ bar.HorizontalDividersPool, bar.VerticalDividersPool }) do
            for divider in pool:EnumerateActive() do
                for _, region in ipairs({ divider:GetRegions() }) do
                    add(region)
                end
            end
        end
    end
end

local function AddUnitFrames(add)
    for index = 1, 5 do
        local boss = _G["Boss" .. index .. "TargetFrame"]
        add(boss and boss.TargetFrameContainer.FrameTexture)
    end
    if PartyFrame and PartyFrame.PartyMemberFramePool then
        for member in PartyFrame.PartyMemberFramePool:EnumerateActive() do
            add(member.Texture)
            add(member.VehicleTexture)
        end
    end
end

-- The ring around the day and night symbol has no name.
local function AddMinimap(add)
    local diel = MinimapCluster and MinimapCluster.DielFrame
    for _, region in ipairs(diel and { diel:GetRegions() } or {}) do
        if region ~= diel.Background then
            add(region)
        end
    end
end

local function AddStatusBars(add)
    for _, container in ipairs(StatusTrackingBarManager and StatusTrackingBarManager.barContainers or {}) do
        add(container.BarFrameTexture)
    end
end

--[[
Borders to darken. Only textures that Blizzard never colors itself belong here,
because turning a toggle off puts them back to uncolored.
  textures  written like the frames above
  more      calls add(texture) for the ones without a fixed name
]]
ns.InterfaceDark = {
    {
        key = "darkBars", text = "Action bars",
        textures = {
            "MainActionBar.BorderArt", "MainActionBar.EndCaps.LeftEndCap.Texture",
            "MainActionBar.EndCaps.RightEndCap.Texture", "BagsBar.BorderArt",
            "MicroMenu.BorderArt",
        },
        more = AddActionBars,
    },
    {
        key = "darkUnits", text = "Unit frames",
        textures = { -- the dragon around elite targets keeps its color
            "PlayerFrame.PlayerFrameContainer.FrameTexture",
            "PlayerFrame.PlayerFrameContainer.AlternatePowerFrameTexture",
            "PlayerFrame.PlayerFrameContainer.VehicleFrameTexture",
            "PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.LevelBackgroundCircle",
            "PlayerFrame.PlayerFrameContent.PlayerFrameContentContextual.PlayerPortraitCornerIcon",
            "TargetFrame.TargetFrameContainer.FrameTexture",
            "TargetFrame.TargetFrameContent.TargetFrameContentMain.LevelBackgroundCircle",
            "TargetFrame.totFrame.FrameTexture",
            "FocusFrame.TargetFrameContainer.FrameTexture",
            "FocusFrame.TargetFrameContent.TargetFrameContentMain.LevelBackgroundCircle",
            "FocusFrame.totFrame.FrameTexture",
            "PetFrameTexture",
        },
        more = AddUnitFrames,
    },
    {
        key = "darkMinimap", text = "Minimap",
        textures = { "MinimapCompassTexture", "MinimapCompassTextureUnderlay", "MinimapCluster.ZoneTextButton.StateTexture" },
        more = AddMinimap,
    },
    {
        key = "darkCast", text = "Cast bars",
        textures = {
            "PlayerCastingBarFrame.Border", "PlayerCastingBarFrame.TextBorder",
            "OverlayPlayerCastingBarFrame.Border", "OverlayPlayerCastingBarFrame.TextBorder",
            "PetCastingBarFrame.Border", "PetCastingBarFrame.TextBorder",
            "TargetFrame.spellbar.Border", "TargetFrame.spellbar.TextBorder",
            "FocusFrame.spellbar.Border", "FocusFrame.spellbar.TextBorder",
        },
    },
    { key = "darkStatus", text = "XP and reputation bars", textures = {}, more = AddStatusBars },
}

-- Turns "MinimapCluster.Tracking" into the frame, or nil if it doesn't exist.
function ns.FindInterfacePart(path)
    local part = _G
    for field in path:gmatch("[^.]+") do
        part = part[field]
        if part == nil then
            return nil
        end
    end
    return part
end
