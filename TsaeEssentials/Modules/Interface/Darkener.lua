-- Tints Blizzard's own borders dark, so their shapes stay the same.
local _, ns = ...

local Darkener = {
    dark = {}, -- [key of a part] = { [texture] = true }
    brightness = ns.InterfaceBrightness,
}
ns.InterfaceDarkener = Darkener

local function SetDark(texture, dark)
    local brightness = dark and Darkener.brightness or 1
    texture:SetDesaturated(dark) -- gold becomes gray first
    texture:SetVertexColor(brightness, brightness, brightness)
end

local function ForEachTexture(part, callback)
    local function Add(texture)
        if texture then
            callback(texture)
        end
    end
    for _, path in ipairs(part.textures) do
        Add(ns.FindInterfacePart(path))
    end
    if part.more then
        part.more(Add)
    end
end

-- Also changes the borders that are dark already.
function Darkener:SetBrightness(brightness)
    if self.brightness == brightness then
        return
    end
    self.brightness = brightness
    for _, textures in pairs(self.dark) do
        for texture in pairs(textures) do
            SetDark(texture, true)
        end
    end
end

-- part is an entry of ns.InterfaceDark. Enabling it again also catches textures the
-- game has made since.
function Darkener:SetEnabled(part, enabled)
    local dark = self.dark[part.key]
    if enabled then
        dark = dark or {}
        self.dark[part.key] = dark
        ForEachTexture(part, function(texture)
            if not dark[texture] then
                dark[texture] = true
                SetDark(texture, true)
            end
        end)
    elseif dark then
        for texture in pairs(dark) do
            SetDark(texture, false)
        end
        self.dark[part.key] = nil
    end
end
