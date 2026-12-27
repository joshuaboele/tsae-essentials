-- Changes game settings and remembers what they were. Shared by all modules.
local _, ns = ...

local Backup = {}
ns.Backup = Backup

-- The game writes saved values only on /reload, logout or a normal exit.
Backup.isUnsaved = false
Backup.SAVE_HINT = "Type /reload once, so your old settings are safe even if the game crashes."

-- "1", "1.0" and "1.000000" are the same value. Multisampling reads as "samples,coverage".
local function IsSame(a, b)
    a, b = tostring(a):match("^[^,]*"), tostring(b):match("^[^,]*")
    local numberA, numberB = tonumber(a), tonumber(b)
    if numberA and numberB then
        return math.abs(numberA - numberB) < 0.001
    end
    return a:lower() == b:lower()
end

-- The game refuses some changes without an error, so read the value back.
local function Write(name, value)
    pcall(C_CVar.SetCVar, name, tostring(value))
    return IsSame(C_CVar.GetCVar(name), value)
end

-- account: values shared by all characters. characters: the ones the game keeps
-- per character, by character.
local function GetSaved()
    local db = TsaeEssentialsDB
    if not db.backup then
        -- Up to 0.6.0 the Graphics module kept these itself.
        local old = db.modules.Graphics or {}
        db.backup = { account = old.account or {}, characters = old.characters or {} }
        old.account, old.characters = nil, nil
    end
    return db.backup
end

-- Whether the game keeps this setting per character.
function Backup:IsPerCharacter(name)
    return select(4, C_CVar.GetCVarInfo(name)) or false
end

local function GetStore(name)
    local saved = GetSaved()
    if not Backup:IsPerCharacter(name) then
        return saved.account
    end
    local character = UnitGUID("player")
    saved.characters[character] = saved.characters[character] or {}
    return saved.characters[character]
end

function Backup:Exists(name)
    return C_CVar.GetCVar(name) ~= nil
end

function Backup:Has(name)
    return self:Exists(name) and GetStore(name)[name] ~= nil
end

function Backup:IsSetTo(name, value)
    return self:Exists(name) and IsSame(C_CVar.GetCVar(name), value)
end

-- Returns true once the setting has the value.
function Backup:Set(name, value)
    local store, current = GetStore(name), C_CVar.GetCVar(name)
    local entry = store[name]
    -- What the player set by hand since our last change is the value to go back to.
    local original = entry and IsSame(current, entry.applied) and entry.original or current
    local done = Write(name, value)

    local now = C_CVar.GetCVar(name)
    if IsSame(now, original) then
        store[name] = nil
    else
        store[name] = { original = original, applied = now }
        self.isUnsaved = true
    end
    return done
end

-- Returns "restored", "kept" when the player changed it by hand since, "failed",
-- or nil when there is nothing to put back. A failed one can be tried again.
function Backup:Restore(name)
    if not self:Has(name) then
        return nil
    end
    local store = GetStore(name)
    local entry = store[name]
    if not IsSame(C_CVar.GetCVar(name), entry.applied) then
        store[name] = nil
        return "kept"
    end
    if not Write(name, entry.original) then
        return "failed"
    end
    store[name] = nil
    return "restored"
end
