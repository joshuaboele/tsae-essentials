-- Shared window: title, dragging, saved position and closing with Escape.
local _, ns = ...

--[[
Creates a hidden window. Options:
  name            global frame name
  title           text in the title bar
  width, height
  x               distance from the center of the screen until the player moves it
  db              saved table, the position is kept in db.position
  keepOnEscape    true to leave the window open when Escape is pressed
]]
function ns:CreateWindow(options)
    local db = options.db
    local frame = CreateFrame("Frame", options.name, UIParent, "BasicFrameTemplateWithInset")
    frame:Hide()
    frame:SetSize(options.width, options.height)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true) -- a click brings it in front of our other windows
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, _, relativePoint, x, y = frame:GetPoint(1)
        db.position = { point = point, relativePoint = relativePoint, x = x, y = y }
    end)

    local position = db.position
    if position then
        frame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
    else
        frame:SetPoint("CENTER", options.x or 0, 0)
    end

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText(options.title)

    if not options.keepOnEscape then
        table.insert(UISpecialFrames, options.name) -- closes with Escape
    end
    return frame
end
