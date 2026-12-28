-- The list of profiles, and which one fits where you are now.
local _, ns = ...

-- Battlegrounds use the profile of a group with the same size until they get their own.
local PROFILES = {
    { key = "party5", size = 5, isParty = true },
    { key = "raid10", size = 10 },
    { key = "raid15", size = 15 },
    { key = "raid20", size = 20 },
    { key = "raid40", size = 40 },
    { key = "bg10", size = 10, isBattleground = true, copyOf = "raid10" },
    { key = "bg15", size = 15, isBattleground = true, copyOf = "raid15" },
    { key = "bg40", size = 40, isBattleground = true, copyOf = "raid40" },
}

-- Players per side, by instance ID, in case the game counts them differently.
local BATTLEGROUND_SIZES = {
    [30] = 40, -- Alterac Valley
    [489] = 10, -- Warsong Gulch
    [529] = 15, -- Arathi Basin
    [2107] = 15, -- Arathi Basin, the newer version
    [2997] = 15, -- Darkspear Islands
}

local Profiles = { list = PROFILES, byKey = {} }
ns.RaidFramesProfiles = Profiles

for _, profile in ipairs(PROFILES) do
    Profiles.byKey[profile.key] = profile
end

function Profiles:GetName(profile)
    if profile.isBattleground then
        return ("battleground of %d"):format(profile.size)
    end
    return ("%s of %d"):format(profile.isParty and "party" or "raid", profile.size)
end

-- Rounds up, so a raid of 12 uses the profile for 15.
local function FindRaid(size, isBattleground)
    local largest
    for _, profile in ipairs(PROFILES) do
        if not profile.isParty and (profile.isBattleground or false) == isBattleground then
            if size <= profile.size then
                return profile
            end
            largest = profile
        end
    end
    return largest
end

-- The profile for the raid frames, also when you aren't in a raid group yet.
function Profiles:PickRaid()
    local _, instanceType, _, _, maxPlayers, _, _, instanceID = GetInstanceInfo()
    if instanceType == "pvp" then
        local size = BATTLEGROUND_SIZES[instanceID] or maxPlayers
        return FindRaid(size > 0 and size or GetNumGroupMembers(), true)
    elseif instanceType == "raid" and maxPlayers > 0 then
        return FindRaid(maxPlayers, false)
    end
    return FindRaid(GetNumGroupMembers(), false)
end

-- The profile of the frames you see now, or nil when you're alone.
function Profiles:GetCurrent()
    if IsInRaid() then
        return self:PickRaid()
    elseif IsInGroup() then
        return self.byKey.party5
    end
end

-- The saved place and size: { x, y, size }, maybe with { width, height }, or nil when the game's own should stay.
function Profiles:GetSaved(saved, profile)
    return saved[profile.key] or saved[profile.copyOf]
end
