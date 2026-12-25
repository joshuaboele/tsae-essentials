-- Gives this character the edit mode layout and our options of another one. It is a
-- one-time copy, afterwards each character has its own again.
local _, ns = ...

local Layouts, Scale, Window = ns.CopySetupLayouts, ns.CopySetupScale, ns.CopySetupWindow

local NO_CHARACTERS = "There is nothing to copy from yet.\n\nLog in once on the character you want to copy, then log out and come back here."
local PICK = "Pick the character whose setup you want here."
local AFTER = "Not copied: Graphics and keybinds.\n\nThe other character stays as it is. If you change something there later, copy again."

local NUM_EXTRA_BARS = 7 -- action bars 2 to 8
local BARS_DELAY = 5 -- seconds the server gets to send the action bars back

local CopySetup = ns:NewModule("CopySetup", {
    command = "copy",
    title = "Copy Setup",
    description = "Use another character's setup here",
})

function CopySetup:OnInitialize()
    self:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED", "SaveLayout")
    self:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", "SaveLayout") -- each spec has its own
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "OnEnteringWorld")
    EventRegistry:RegisterCallback("EditMode.SavedLayouts", self.SaveLayout, self)
    self:RegisterEvent("PLAYER_LOGOUT", "SaveScale")
    self:RegisterEvent("PLAYER_LOGIN", "KeepScale")
    self:RegisterEvent("PLAYER_REGEN_ENABLED", "OnCombatEnd")
    self:RegisterEvent("UI_SCALE_CHANGED", "OnGameScale")
    self:RegisterEvent("DISPLAY_SIZE_CHANGED", "OnGameScale")
    self:RegisterEvent("CVAR_UPDATE", "OnSetting")
    hooksecurefunc("SetActionBarToggles", function(...) self:SaveBars(...) end)
end

-- Which extra action bars are turned on in the game's options, one value per bar.
local function ReadBars(...)
    local bars = {}
    for index = 1, NUM_EXTRA_BARS do
        bars[index] = select(index, ...) and true or false
    end
    return bars
end

function CopySetup:SaveBars(...)
    ns.character.bars = ReadBars(...)
    ns.character.wantedBars = nil
end

local function HasWantedBars()
    local bars = ReadBars(GetActionBarToggles())
    for index, wanted in ipairs(ns.character.wantedBars) do
        if bars[index] ~= wanted then
            return false
        end
    end
    return true
end

-- The server keeps these, so just after a copy we can still get the old ones back.
-- Bars that arrive late may not show until the next reload.
function CopySetup:CheckBars()
    if not ns.character.wantedBars or HasWantedBars() then
        self:SaveBars(GetActionBarToggles())
    elseif not self.isWaitingForBars then
        self.isWaitingForBars = true
        C_Timer.After(BARS_DELAY, function()
            self.isWaitingForBars = false
            if ns.character.wantedBars then -- the player didn't change them in the meantime
                self:SaveBars(GetActionBarToggles())
                ns:Print("the action bars came in late. If you miss one, type /reload once.")
            end
        end)
    end
end

function CopySetup:KeepScale()
    Scale:Keep()
end

function CopySetup:OnCombatEnd()
    Scale:OnCombatEnd()
end

function CopySetup:OnGameScale()
    Scale:OnGameChange()
end

function CopySetup:OnSetting(_, name)
    Scale:OnSetting(name)
end

-- The scale of the whole interface. Some addons set it, so it can differ per character.
function CopySetup:SaveScale()
    if not self.isReloading then
        ns.character.scale = UIParent:GetScale()
    end
end

-- The layouts can also have arrived before we were listening.
function CopySetup:OnEnteringWorld()
    self:CheckBars()
    Scale:Keep() -- the game has set its own by now
    if EditModeManagerFrame:IsInitialized() then
        self:SaveLayout()
    end
end

-- Keeps the layout in use where other characters can read it.
function CopySetup:SaveLayout()
    if self.isReloading then
        return
    end
    ns.character.layout = Layouts:Read() or ns.character.layout
    self:Report()
end

-- After the reload, says whether the game really took it.
function CopySetup:Report()
    local copied = ns.character.copied
    if not copied then
        return
    end
    ns.character.copied = nil
    if ns.character.layout and ns.character.layout.layoutName == copied.layoutName then
        ns:Print(("this character now has the setup of %s, with the edit mode layout \"%s\"."):format(copied.from, copied.layoutName))
    else
        ns:Print(("the options of %s are copied, but the game didn't switch to the edit mode layout \"%s\". Look for it in the list in edit mode."):format(copied.from, copied.layoutName))
    end
    if #copied.refused > 0 then
        ns:Print("the game refused these Game Tweaks: " .. table.concat(copied.refused, ", "))
    end
end

-- Those we have a layout of, the last one played first.
function CopySetup:GetCharacters()
    local characters = {}
    for _, character in pairs(TsaeEssentialsDB.characters) do
        if character ~= ns.character and character.layout then
            table.insert(characters, character)
        end
    end
    table.sort(characters, function(a, b) return a.lastSeen > b.lastSeen end)
    return characters
end

local function GetName(character)
    if character.realm == ns.character.realm then
        return character.fullName
    end
    return character.fullName .. " - " .. character.realm
end

local function GetColoredName(character)
    local color = RAID_CLASS_COLORS[character.class]
    return color and color:WrapTextInColorCode(GetName(character)) or GetName(character)
end

function CopySetup:OnCommand()
    if not Window.frame then
        Window:Create(self.db, {
            GetCharacters = function() return self:GetCharacters() end,
            GetText = GetColoredName,
            IsPicked = function(character) return character == self.picked end,
            Pick = function(character)
                self.picked = character
                self:Update()
            end,
            Copy = function() self:Copy() end,
        })
    elseif Window.frame:IsShown() then
        Window.frame:Hide()
        return
    end
    local characters = self:GetCharacters()
    if #characters == 1 then
        self.picked = characters[1]
    end
    Window:UpdateMenu()
    self:Update()
    Window.frame:Show()
end

function CopySetup:Update(message)
    if not self.picked then
        Window:Update(#self:GetCharacters() == 0 and NO_CHARACTERS or PICK, false)
        return
    end
    local plan, problem = Layouts:Plan(self.picked.layout)
    if not plan then
        Window:Update("|cffff6060" .. problem .. "|r", false)
        return
    end
    local lines = {
        plan.isNew and ("Edit mode: adds the layout \"%s\" to this character and switches to it. Your other layouts stay."):format(plan.name)
            or ("Edit mode: switches to the layout \"%s\", which this character already has."):format(plan.name),
        ("Action bars: turns on the same extra bars as on %s, and the others off."):format(GetName(self.picked)),
        ("Options: replaces this character's Tsae Essentials options with those of %s."):format(GetName(self.picked)),
        AFTER,
    }
    local scale = Scale:GetNew(self.picked)
    if scale then
        table.insert(lines, 2, ("Interface scale: changes from %.2f to %.2f, as on %s. Everything on your screen changes size with it."):format(UIParent:GetScale(), scale, GetName(self.picked)))
    end
    if message then
        table.insert(lines, 1, "|cffff6060" .. message .. "|r")
    end
    Window:Update(table.concat(lines, "\n\n"), true)
end

local function GetProblem()
    if InCombatLockdown() then
        return "You can't copy in combat."
    elseif EditModeManagerFrame:IsEditModeActive() then
        return "Close edit mode first."
    end
end

function CopySetup:Copy()
    local source, problem = self.picked, GetProblem()
    local plan = source and not problem and Layouts:Plan(source.layout)
    if not plan then
        self:Update(problem)
        return
    end

    -- The layout goes first: if the game stops us here, nothing else has changed.
    self.isReloading = true
    local done, reason = pcall(Layouts.Apply, Layouts, source.layout, plan)
    if not done then
        self.isReloading = false
        self:Update("The game refused the edit mode layout. Your options and action bars are unchanged.")
        geterrorhandler()(reason)
        return
    end
    ns.character.copied = {
        from = GetName(source),
        layoutName = plan.name,
        refused = self:CopyOptions(source),
    }
    ns.character.copiedScale = Scale:GetNew(source) or ns.character.copiedScale
    if source.bars then
        xpcall(SetActionBarToggles, geterrorhandler(), unpack(source.bars, 1, NUM_EXTRA_BARS))
        ns.character.wantedBars = CopyTable(source.bars)
    end
    ReloadUI()
end

-- Returns the names of settings the game refused.
function CopySetup:CopyOptions(source)
    local refused = {}
    local settings = {}
    for name, saved in pairs(source.modules) do
        settings[name] = CopyTable(saved)
    end
    for _, module in ipairs(ns.moduleOrder) do
        if module.OnCopySetup and settings[module.name] then
            -- One broken module must not leave us with half a copy.
            local done, names = xpcall(module.OnCopySetup, geterrorhandler(), module, settings[module.name], module.db)
            tAppendAll(refused, done and names or {})
        end
    end
    -- The modules read these after the reload.
    ns.character.modules = settings
    ns.character.mainWindow = CopyTable(source.mainWindow)
    return refused
end
