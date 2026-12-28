-- Finds web links in a line of chat and makes them clickable.
local addonName, ns = ...

local Links = {}
ns.ChatLinks = Links

-- The game hands clicks on "addon" links to addons and does nothing else with them.
local PREFIX = "addon:" .. addonName .. ":url:"
local COLOR = "|cff4fc3f7"

local STARTS = {
    "[hH][tT][tT][pP][sS]?://[^%s%p]",
    "%f[%w][wW][wW][wW]%.[%w%-]+%.%w",
    "%f[%w][dD][iI][sS][cC][oO][rR][dD]%.[gG][gG]/%w",
    "%f[%w][dD][iI][sS][cC][oO][rR][dD]%.[cC][oO][mM]/[iI][nN][vV][iI][tT][eE]/%w",
}

-- The game's own codes in text: links, textures, protected names and colors.
local CODES = {
    "^|H.-|h.-|h", "^|T.-|t", "^|A.-|a", "^|K.-|k", "^|c%x%x%x%x%x%x%x%x", "^|cn.-:", "^|.?",
}

local function FindStart(word)
    local first
    for _, pattern in ipairs(STARTS) do
        local start = word:find(pattern)
        if start and (not first or start < first) then
            first = start
        end
    end
    return first
end

-- "(see https://a.com/b)." ends in punctuation that isn't part of the link, but
-- "https://a.com/b_(c)" does end in a bracket.
local function FindEnd(url)
    while true do
        local last = url:sub(-1)
        local isExtraBracket = last == ")" and select(2, url:gsub("%)", "")) > select(2, url:gsub("%(", ""))
        if not isExtraBracket and not last:find("[%.,;:!%?'\"%]}>*]") then
            return url
        end
        url = url:sub(1, -2)
    end
end

local function AddLink(word)
    local start = FindStart(word)
    if not start then
        return nil -- gsub keeps the word
    end
    local url = FindEnd(word:sub(start))
    return ("%s%s|H%s%s|h%s|h|r%s"):format(word:sub(1, start - 1), COLOR, PREFIX, url, url, word:sub(start + #url))
end

local function MatchCode(text, position)
    for _, pattern in ipairs(CODES) do
        local code = text:match(pattern, position)
        if code then
            return code
        end
    end
end

-- Returns the text with links, or nil when there are none to add.
function Links:Add(text)
    if not text:find(".", 1, true) then -- every link has a dot, most chat doesn't
        return nil
    end
    local parts, position = {}, 1
    while position <= #text do
        local codeStart = text:find("|", position, true) or #text + 1
        local plain = text:sub(position, codeStart - 1):gsub("%S+", AddLink)
        local code = MatchCode(text, codeStart) or ""
        table.insert(parts, plain .. code)
        position = codeStart + #code
    end
    local result = table.concat(parts)
    return result ~= text and result or nil
end

-- The web address of a clicked link, or nil when the link isn't ours.
function Links:GetURL(link)
    if link:sub(1, #PREFIX) == PREFIX then
        return link:sub(#PREFIX + 1)
    end
end
