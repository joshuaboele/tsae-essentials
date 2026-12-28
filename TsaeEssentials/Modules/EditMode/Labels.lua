-- The X and Y shown on every frame while edit mode is open.
local _, ns = ...

local Labels = { byFrame = {} }
ns.EditModeLabels = Labels

local function CreateLabel(frame)
    local label = CreateFrame("Frame", nil, UIParent)
    label:SetFrameStrata("HIGH") -- above edit mode's boxes, below its windows
    label:SetFrameLevel(100) -- also above our own frames, which are in the same layer
    label:SetPoint("BOTTOM", frame.Selection, "BOTTOM", 0, 2)
    label.background = label:CreateTexture(nil, "BACKGROUND")
    label.background:SetAllPoints()
    label.background:SetColorTexture(0, 0, 0, 0.7)
    label.text = label:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label.text:SetPoint("CENTER")
    return label
end

function Labels:Update(systemFrames)
    for _, frame in ipairs(systemFrames) do
        local x, y
        if frame.Selection:IsVisible() then
            x, y = ns.EditModePosition:Get(frame)
        end
        local label = self.byFrame[frame]
        if x and not label then
            label = CreateLabel(frame)
            self.byFrame[frame] = label
        end
        if x then
            label.text:SetText(ns.FormatCoordinate(x) .. ", " .. ns.FormatCoordinate(y))
            label:SetSize(label.text:GetStringWidth() + 6, label.text:GetStringHeight() + 4)
        end
        if label then
            label:SetShown(x ~= nil)
        end
    end
end

function Labels:Hide()
    for _, label in pairs(self.byFrame) do
        label:Hide()
    end
end
