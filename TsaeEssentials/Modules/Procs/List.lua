-- The procs we can show, by class. Most spell IDs and some of the art come from the addon
-- SpellActivationOverlay by ennvina (MIT). The art is in the game's own files.
local _, ns = ...

--[[
  key       name of the setting, must differ between classes
  text      shown in the window
  spellIDs  the buff you get. More than one if we don't know which one Forever uses
  talent    English name of the talent that gives it, left out if it isn't a talent
  unsure    the buff or what gives it still has to be checked in game
  silent    no sound, for buffs that come all the time
  layers    the art. Each layer has:
    texture   the game's art, by file number
    sides     where it goes: LEFT, RIGHT (mirrored) or TOP
    scale     size of the art, 1 if left out
    offset    how far outwards, in widths of the art, 0 if left out
    stacks    only shown from this many stacks
    color     red, green and blue, from 0 to 1. Lower stacks are dimmed, they stay under the higher ones
    still     doesn't pulse
    turned    tall art used above, or wide art used at a side
]]
local BOTH, LEFT, RIGHT, TOP = { "LEFT", "RIGHT" }, { "LEFT" }, { "RIGHT" }, { "TOP" }

local LISTS = {
    WARLOCK = {
        { key = "shadowTrance", text = "Shadow Trance", spellIDs = { 17941 }, talent = "Nightfall",
            layers = { { texture = 449492, sides = BOTH } } },
        { key = "decimation", text = "Decimation", spellIDs = { 440873 }, talent = "Decimation",
            layers = { { texture = 457658, sides = TOP, scale = 0.8 } } },
    },
    MAGE = {
        { key = "mageClearcasting", text = "Clearcasting", spellIDs = { 12536 }, talent = "Arcane Concentration",
            layers = { { texture = 450921, sides = BOTH, offset = 1 } } },
        { key = "missileBarrage", text = "Missile Barrage", spellIDs = { 400589 }, talent = "Missile Barrage",
            layers = { { texture = 449486, sides = BOTH, offset = 0.5 } } },
        { key = "heatingUp", text = "Heating Up", spellIDs = { 400625 }, talent = "Heating Up", silent = true,
            layers = {
                { texture = 449490, sides = BOTH, scale = 0.5, still = true, color = { 0.7, 0.7, 0.7 } },
                { texture = 449490, sides = BOTH, scale = 0.75, still = true, stacks = 2, color = { 0.85, 0.85, 0.85 } },
                { texture = 449490, sides = BOTH, stacks = 3 },
            } },
        { key = "fingersOfFrost", text = "Fingers of Frost", spellIDs = { 400670 }, talent = "Fingers of Frost",
            layers = {
                { texture = 449489, sides = LEFT },
                { texture = 449489, sides = RIGHT, stacks = 2 },
            } },
        { key = "witsEnd", text = "Wit's End", spellIDs = { 1300140 }, unsure = true,
            layers = { { texture = 450921, sides = BOTH, offset = 1.3, color = { 0.3, 0.5, 1 } } } },
    },
    DRUID = {
        { key = "druidClearcasting", text = "Clearcasting", spellIDs = { 16870 },
            layers = { { texture = 450929, sides = BOTH, offset = 0.5 } } },
        { key = "naturesGrace", text = "Nature's Grace", spellIDs = { 16886 }, talent = "Nature's Grace",
            layers = { { texture = 469752, sides = TOP, scale = 0.7 } } },
        { key = "eclipse", text = "Eclipse", spellIDs = { 408255, 441260 }, talent = "Eclipse", unsure = true, silent = true,
            layers = { { texture = 450914, sides = LEFT } } },
    },
    PRIEST = {
        { key = "holyPurpose", text = "Holy Purpose", spellIDs = { 1284536 }, talent = "Searing Light",
            layers = { { texture = 450933, sides = BOTH } } },
    },
    PALADIN = {
        { key = "infusionOfLight", text = "Infusion of Light", spellIDs = { 437063, 53672 }, talent = "Infusion of Light", unsure = true,
            layers = { { texture = 459313, sides = BOTH } } },
    },
    SHAMAN = {
        { key = "shamanClearcasting", text = "Clearcasting", spellIDs = { 16246 }, talent = "Elemental Focus",
            layers = { { texture = 450921, sides = BOTH } } },
        { key = "maelstromWeapon", text = "Maelstrom Weapon", spellIDs = { 408505 }, talent = "Maelstrom Weapon", silent = true,
            layers = {
                { texture = 1028136, sides = TOP, still = true, color = { 0.5, 0.5, 0.5 } },
                { texture = 1028137, sides = TOP, still = true, stacks = 2, color = { 0.6, 0.6, 0.6 } },
                { texture = 1028138, sides = TOP, still = true, stacks = 3, color = { 0.75, 0.75, 0.75 } },
                { texture = 1028139, sides = TOP, still = true, stacks = 4, color = { 0.9, 0.9, 0.9 } },
                { texture = 450927, sides = TOP, stacks = 5 },
            } },
    },
    HUNTER = {
        { key = "rapidKilling", text = "Rapid Killing", spellIDs = { 415407 }, talent = "Rapid Killing",
            layers = { { texture = 450928, sides = TOP } } },
        { key = "mongooseBite", text = "Mongoose Bite ready", spellIDs = { 1310726 }, talent = "Expose Prey",
            layers = { { texture = 450916, sides = BOTH } } },
    },
    ROGUE = {
        { key = "remorseless", text = "Remorseless", spellIDs = { 14143 }, talent = "Remorseless Attacks",
            layers = { { texture = 450931, sides = TOP } } },
        { key = "ghostlyStrike", text = "Ghostly Strike", spellIDs = { 1329326 }, talent = "Ghostly Strike",
            layers = { { texture = 449493, sides = BOTH } } },
    },
    WARRIOR = {
        { key = "overpower", text = "Overpower ready", spellIDs = { 1289681, 1282733 }, unsure = true,
            layers = { { texture = 449493, sides = BOTH } } },
    },
}

local _, class = UnitClass("player")
ns.ProcList = LISTS[class] or {}
ns.ProcLists = LISTS
