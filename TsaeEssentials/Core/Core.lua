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

local function Initialize()
    TsaeEssentialsDB = TsaeEssentialsDB or {}
    ApplyDefaults(TsaeEssentialsDB, { version = 1, mainWindow = {}, modules = {} })

    for _, module in ipairs(ns.moduleOrder) do
        local settings = TsaeEssentialsDB.modules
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
