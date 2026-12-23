-- The procs we can show. The spell IDs and the choice of art come from the addon
-- SpellActivationOverlay by ennvina (MIT). The art is in the game's own files.
local _, ns = ...

--[[
  key       name of the setting
  text      shown in the window
  spellID   the buff you get
  texture   the game's art, by file number
  scale     size of the art, 1 if left out
  sides     where it goes: LEFT, RIGHT (mirrored) or TOP
]]
ns.ProcList = {
    { key = "shadowTrance", text = "Shadow Trance (Warlock)", spellID = 17941, texture = 449492, sides = { "LEFT", "RIGHT" } },
    { key = "decimation", text = "Decimation (Warlock)", spellID = 440873, texture = 457658, scale = 0.8, sides = { "TOP" } },
}
