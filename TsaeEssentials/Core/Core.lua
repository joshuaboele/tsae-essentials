-- Shared base: modules, events and saved settings.
local addonName, ns = ...

ns.modules = {} -- by name
ns.moduleOrder = {}

local PREFIX = "|cff4fc3f7Tsae Essentials|r: "

function ns:Print(message)
    print(PREFIX .. message)
end

-- One broken module must not stop the others from loading.
local function SafeCall(func, ...)
    return xpcall(func, geterrorhandler(), ...)
end

-- Fill in missing settings without touching what the player already has.
local function ApplyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then
                target[key] = {}
            end
            ApplyDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
end

local eventFrame = CreateFrame("Frame")
local listeners = {} -- [event] = { [module] = method name }

local Module = {}
Module.__index = Module

-- Calls module[method](module, event, ...) when the event fires.
function Module:RegisterEvent(event, method)
    if not listeners[event] then
        listeners[event] = {}
        eventFrame:RegisterEvent(event)
    end
    listeners[event][self] = method
end

--[[
Creates a module. Fields it may use:
  defaults        table of settings, available as module.db once loaded
  command         word after /tes that runs module:OnCommand(rest), also gives it
                  a button in the main window, which runs module:OnCommand("")
  oldCommand      an earlier command that keeps working, not listed in the help
  macro           macro text the button runs instead, as if the player typed it.
                  module:OnMacroButton() runs just before it. Not in combat
  title           text on that button, the module's name if left out
  description     optional, shown under the button and in the /tes help
  isShared        true when all characters use the same settings. Copy Setup skips them
  OnCopySetup     called as module:OnCopySetup(new, old) just before settings copied from
                  another character replace this one's. It may change new, and returns
                  a list of what the game refused, or nil
  OnInitialize    called once, after saved settings are ready
]]
function ns:NewModule(name, fields)
    assert(not self.modules[name], "module already exists: " .. name)
    local module = setmetatable(fields or {}, Module)
    module.name = name
    self.modules[name] = module
    table.insert(self.moduleOrder, module)
    return module
end

-- What we keep for the character you play: modules, mainWindow, and what Copy Setup
-- needs to know. Everything is in one file, so other characters can read it.
local function GetCharacter()
    local db = TsaeEssentialsDB
    for oldKey, old in pairs(db.characters) do
        if not old.fullName then -- the first test version mixed up characters with one first name
            db.characters[oldKey] = nil
        end
    end
    -- In Forever a name has two parts, and other characters can share the first one.
    local name, realm = NameUtil.GetUnmodifiedUnitFullName("player"), GetRealmName()
    local key = name .. "-" .. realm
    local character = db.characters[key]
    if not character then
        -- Up to 0.12.0 all characters shared db.modules. Those settings stay there, so
        -- every character starts with them the first time we see it.
        character = { modules = {}, mainWindow = CopyTable(db.mainWindow) }
        for moduleName, settings in pairs(db.modules) do
            local module = ns.modules[moduleName]
            if not (module and module.isShared) then
                character.modules[moduleName] = CopyTable(settings)
            end
        end
        db.characters[key] = character
    end
    character.fullName, character.realm = name, realm
    character.class = select(2, UnitClass("player"))
    character.lastSeen = time()
    return character
end

local function Initialize()
    TsaeEssentialsDB = TsaeEssentialsDB or {}
    ApplyDefaults(TsaeEssentialsDB, { version = 1, mainWindow = {}, modules = {}, characters = {}, layoutSizes = {} })
    ns.character = GetCharacter()

    for _, module in ipairs(ns.moduleOrder) do
        local settings = (module.isShared and TsaeEssentialsDB or ns.character).modules
        settings[module.name] = settings[module.name] or {}
        ApplyDefaults(settings[module.name], module.defaults or {})
        module.db = settings[module.name]

        if module.OnInitialize then
            SafeCall(module.OnInitialize, module)
        end
    end
end

eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" and ... == addonName then
        Initialize()
    end
    for module, method in pairs(listeners[event] or {}) do
        SafeCall(module[method], module, event, ...)
    end
end)
