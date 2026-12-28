-- Reads the game's edit mode layouts. Shared by modules.
local _, ns = ...

-- The game leaves its own presets out of the list, but does count them in the
-- numbers it gives layouts. Edit mode puts them in front too, also when it saves.
function ns.GetEditModeLayouts()
    local info = C_EditMode.GetLayouts()
    local layouts = EditModePresetLayoutManager:GetCopyOfPresetLayouts()
    tAppendAll(layouts, info.layouts)
    info.layouts = layouts
    return info
end
