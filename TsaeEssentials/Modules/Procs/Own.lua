-- The procs you add yourself: the art and places to pick from, and what we keep of them.
local _, ns = ...

local Own = {
    MAX = 12,
    lookups = {}, -- spells whose name we asked the game for: "asked" or "answered", by ID
}
ns.OwnProcs = Own

-- The game's own art, by file number. Tall art is made for the sides, the rest for above.
Own.ART = {
    { texture = 449492, text = "Purple star", tall = true },
    { texture = 656728, text = "Purple shadow", tall = true },
    { texture = 449486, text = "Pink arc", tall = true },
    { texture = 449490, text = "Flames", tall = true },
    { texture = 449493, text = "Orange blade", tall = true },
    { texture = 962497, text = "Red slash", tall = true },
    { texture = 449489, text = "Ice", tall = true },
    { texture = 458740, text = "Frost", tall = true },
    { texture = 1057288, text = "Fire and lightning", tall = true },
    { texture = 603339, text = "Golden lightning", tall = true },
    { texture = 459313, text = "Golden burst", tall = true },
    { texture = 450933, text = "Holy light", tall = true },
    { texture = 450915, text = "Sun", tall = true },
    { texture = 450914, text = "Moon", tall = true },
    { texture = 450929, text = "Green vines", tall = true },
    { texture = 510823, text = "Orange leaves", tall = true },
    { texture = 450932, text = "Green smoke", tall = true },
    { texture = 449494, text = "Shield", tall = true },
    { texture = 450921, text = "White arc", tall = true },
    { texture = 457658, text = "Explosion" },
    { texture = 449487, text = "Red burst" },
    { texture = 898423, text = "Glowing embers" },
    { texture = 450930, text = "Frozen arch" },
    { texture = 460831, text = "Green arch" },
    { texture = 2851788, text = "Water" },
    { texture = 450927, text = "Lightning bolts" },
    { texture = 467696, text = "Charged rocks" },
    { texture = 463452, text = "Shooting stars" },
    { texture = 450928, text = "Crosshair" },
    { texture = 469752, text = "White flash" },
}

Own.PLACES = {
    { key = "SIDES", text = "Left and right", sides = { "LEFT", "RIGHT" } },
    { key = "SIDES_OUT", text = "Left and right, further out", sides = { "LEFT", "RIGHT" }, offset = 1 },
    { key = "LEFT", text = "Left", sides = { "LEFT" } },
    { key = "RIGHT", text = "Right", sides = { "RIGHT" } },
    { key = "TOP", text = "Above", sides = { "TOP" }, isAbove = true },
    { key = "TOP_OUT", text = "Above, higher up", sides = { "TOP" }, offset = 1, isAbove = true },
}

local function Find(list, field, value)
    for _, item in ipairs(list) do
        if item[field] == value then
            return item
        end
    end
end

-- One layer for Art:Fill. Falls back to the first choice if a saved one is gone.
local function GetLayer(texture, placeKey)
    local art = Find(Own.ART, "texture", texture) or Own.ART[1]
    local place = Find(Own.PLACES, "key", placeKey) or Own.PLACES[1]
    return {
        texture = art.texture,
        sides = place.sides,
        offset = place.offset,
        turned = (art.tall or false) == (place.isAbove or false),
    }
end

function Own:GetKey(spellID)
    return "own" .. spellID
end

-- In the same form as the ones in List.lua. Changes in look give another proc.look.
function Own:MakeProc(entry)
    return {
        key = self:GetKey(entry.spellID),
        text = entry.name,
        spellIDs = { entry.spellID },
        layers = { GetLayer(entry.texture, entry.place) },
        look = entry.texture .. entry.place,
    }
end

function Own:IsInClassList(spellID)
    for _, proc in ipairs(ns.ProcList) do
        if tContains(proc.spellIDs, spellID) then
            return true
        end
    end
    return false
end

-- The procs of your class followed by your own.
function Own:GetAllProcs(entries)
    local procs = {}
    for _, proc in ipairs(ns.ProcList) do
        table.insert(procs, proc)
    end
    for _, entry in ipairs(entries) do
        if not self:IsInClassList(entry.spellID) then -- after Copy Setup from another class
            table.insert(procs, self:MakeProc(entry))
        end
    end
    return procs
end

function Own:Find(entries, spellID)
    return Find(entries, "spellID", spellID)
end

-- Returns the name and icon of a spell, or nil and what to tell the player.
function Own:Lookup(spellID)
    if not spellID or spellID == 0 then
        return nil, ""
    elseif self:IsInClassList(spellID) then
        return nil, "Already in your class list"
    elseif not C_Spell.DoesSpellExist(spellID) then
        return nil, "No spell has this ID"
    end
    local name = C_Spell.GetSpellName(spellID)
    if (not name or name == "") and not self.lookups[spellID] then
        self.lookups[spellID] = "asked" -- once, or an empty answer would make us ask forever
        C_Spell.RequestLoadSpellData(spellID)
        name = C_Spell.GetSpellName(spellID) -- the game may answer right away
    end
    if not name or name == "" then
        return nil, self.lookups[spellID] == "asked" and "Looking it up..." or "This spell has no name"
    end
    return name, C_Spell.GetSpellTexture(spellID)
end

-- The game answered. Returns true if we asked for this spell.
function Own:OnSpellData(spellID)
    if self.lookups[spellID] then
        self.lookups[spellID] = "answered"
        return true
    end
    return false
end
