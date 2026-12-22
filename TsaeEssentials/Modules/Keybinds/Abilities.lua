-- Finds out which spell, item or macro sits behind a binding.
local _, ns = ...

local BUTTONS_PER_BAR = 12
local FIRST_CHARACTER_MACRO = (MAX_ACCOUNT_MACROS or 120) + 1

-- First action slot of each bar, by binding name.
local BARS = {
    MULTIACTIONBAR1BUTTON = { number = 2, firstSlots = { 61 } },
    MULTIACTIONBAR2BUTTON = { number = 3, firstSlots = { 49 } },
    MULTIACTIONBAR3BUTTON = { number = 4, firstSlots = { 25 } },
    MULTIACTIONBAR4BUTTON = { number = 5, firstSlots = { 37 } },
    MULTIACTIONBAR5BUTTON = { number = 6, firstSlots = { 145 } },
    MULTIACTIONBAR6BUTTON = { number = 7, firstSlots = { 157 } },
    MULTIACTIONBAR7BUTTON = { number = 8, firstSlots = { 169 } },
    -- Bar 1 swaps with stances, forms and stealth, and with its second page.
    ACTIONBUTTON = { number = 1, firstSlots = { 1, 73, 85, 97, 109, 13 } },
}
local SECOND_PAGE = 13

local ACTION_TYPE_NAMES = {
    companion = "Mount or pet",
    summonmount = "Mount",
    summonpet = "Pet",
    equipmentset = "Equipment set",
    flyout = "Spell menu",
}

local Abilities = {}
ns.KeybindAbilities = Abilities

-- Item names arrive from the server. Each one is asked for once; the module
-- refreshes the list when it arrives.
local requestedItems = {}

function Abilities:IsRequestedItem(itemID)
    return requestedItems[itemID] == true
end

local function DescribeItem(itemID)
    local name = C_Item.GetItemNameByID(itemID)
    if not name and not requestedItems[itemID] then
        requestedItems[itemID] = true
        C_Item.RequestLoadItemDataByID(itemID)
    end
    return name or "Item " .. itemID, C_Item.GetItemIconByID(itemID)
end

-- Turns the text after /cast or /use into a name and icon.
local function DescribeMacroAction(text)
    text = text:gsub("^!", "")

    local equipmentSlot = tonumber(text)
    if equipmentSlot then
        local itemID = GetInventoryItemID and GetInventoryItemID("player", equipmentSlot)
        if itemID then
            return DescribeItem(itemID)
        end
        return "Equipment slot " .. equipmentSlot
    end
    local itemID = tonumber(text:match("^item:(%d+)"))
    if itemID then
        return DescribeItem(itemID)
    end

    local withoutRank = text:gsub("%s*%(.-%)%s*$", "")
    local spell = C_Spell.GetSpellInfo(text) or C_Spell.GetSpellInfo(withoutRank)
    if spell then
        return spell.name, spell.iconID
    end
    return text, C_Item.GetItemIconByID(text)
end

local function GetActionModifier(action)
    return GetModifiedClick and GetModifiedClick(action)
end

-- { [name] = { { body, icon }, ... } }. A list, because names can repeat.
function Abilities:ReadMacros()
    self.macros = {}
    local function Read(first, count)
        for index = first, first + count - 1 do
            local name, icon, body = GetMacroInfo(index)
            if name then
                self.macros[name] = self.macros[name] or {}
                table.insert(self.macros[name], { body = body or "", icon = icon })
            end
        end
    end
    local accountCount, characterCount = GetNumMacros()
    Read(1, accountCount)
    Read(FIRST_CHARACTER_MACRO, characterCount)
end

-- "Fel Domination (fh)" plus an icon. Only the macro's name if what it casts isn't clear.
function Abilities:DescribeMacro(name, held)
    local copies = self.macros[name] or {}
    local label = name:find("%S") and name or "unnamed macro"
    local icon = copies[1] and copies[1].icon

    -- With two macros of the same name there is no telling which one this is.
    local action = #copies == 1 and ns.GetMacroAction(copies[1].body, held, GetActionModifier)
    if action then
        local actionName, actionIcon = DescribeMacroAction(action)
        return ("%s (%s)"):format(actionName, label), actionIcon or icon
    end
    return label, icon
end

-- { SHIFT = "macro name" } for the modifiers these macros react to.
function Abilities:GetClaimedModifiers(macroNames)
    local claimed = {}
    for _, name in ipairs(macroNames) do
        for _, macro in ipairs(self.macros[name] or {}) do
            for modifier in pairs(ns.GetMacroModifiers(macro.body, GetActionModifier)) do
                claimed[modifier] = claimed[modifier] or name
            end
        end
    end
    return claimed
end

-- Returns name, icon, and the macro's name if the slot holds one.
function Abilities:DescribeSlot(slot)
    local actionType, id = GetActionInfo(slot)
    local text = C_ActionBar.GetActionText(slot)
    local slotIcon = C_ActionBar.GetActionTexture(slot)

    if actionType == "macro" then
        -- `id` can be the spell rather than the macro, so go by name.
        local macroName = text or ""
        local name, icon = self:DescribeMacro(macroName)
        return name, icon or slotIcon, macroName
    end

    local name
    if actionType == "spell" and id then
        name = C_Spell.GetSpellName(id)
    elseif actionType == "item" and id then
        name = DescribeItem(id)
    elseif actionType == "flyout" and id and GetFlyoutInfo then
        name = GetFlyoutInfo(id)
    end
    return name or text or ACTION_TYPE_NAMES[actionType] or "Unknown action", slotIcon
end

local function DescribeBarButton(bar, button)
    local info = { macros = {}, isEmpty = true }
    local names, seen = {}, {}
    for _, firstSlot in ipairs(bar.firstSlots) do
        local slot = firstSlot + button - 1
        if C_ActionBar.HasAction(slot) then
            local name, icon, macroName = Abilities:DescribeSlot(slot)
            if macroName then
                table.insert(info.macros, macroName)
            end
            -- The second page only matters when nothing else is on the button.
            local isSecondPage = firstSlot == SECOND_PAGE
            if not seen[name] and (info.isEmpty or not isSecondPage) then
                seen[name] = true
                table.insert(names, isSecondPage and name .. " (page 2)" or name)
                info.icon = info.icon or icon
            end
            info.isEmpty = false
        end
    end
    info.label = info.isEmpty and ("Empty button (Action Bar %d, button %d)"):format(bar.number, button)
        or table.concat(names, " / ")
    return info
end

local function DescribePetButton(index)
    local name, texture, isToken = GetPetActionInfo(index)
    if not name then
        local label = PetHasActionBar() and "Empty pet button %d" or "Pet button %d (no pet out)"
        return { label = label:format(index), macros = {}, isEmpty = true }
    end
    if isToken then
        name, texture = _G[name] or name, _G[texture] or texture
    end
    return { label = name .. " (pet)", icon = texture, macros = {} }
end

local function DescribeStanceButton(index)
    if index > GetNumShapeshiftForms() then
        return { label = "Empty stance button " .. index, macros = {}, isEmpty = true }
    end
    local texture, _, _, spellID = GetShapeshiftFormInfo(index)
    local name = spellID and C_Spell.GetSpellName(spellID)
    return { label = name or "Stance button " .. index, icon = texture, macros = {} }
end

-- What a binding does: { label, icon, macros = { names }, isEmpty }.
-- Returns nil if it isn't an ability, such as opening a bag.
function Abilities:DescribeBinding(command)
    local prefix, button = command:match("^(.-BUTTON)(%d+)$")
    button = tonumber(button)
    if BARS[prefix] and button <= BUTTONS_PER_BAR then
        return DescribeBarButton(BARS[prefix], button)
    elseif prefix == "BONUSACTIONBUTTON" then
        return DescribePetButton(button)
    elseif prefix == "SHAPESHIFTBUTTON" then
        return DescribeStanceButton(button)
    end

    local kind, argument = command:match("^(%u+) (.+)$")
    if kind == "MACRO" then
        local label, icon = self:DescribeMacro(argument)
        return { label = label, icon = icon, macros = { argument } }
    elseif kind == "SPELL" or kind == "ITEM" then
        local label, icon = DescribeMacroAction(argument)
        return { label = label, icon = icon, macros = {} }
    elseif kind == "CLICK" or prefix == "EXTRAACTIONBUTTON" then
        return { label = GetBindingText(command, "BINDING_NAME_"), macros = {} }
    end
end
