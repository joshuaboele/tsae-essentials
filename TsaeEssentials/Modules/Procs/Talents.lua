--[[
Tells which talents you have. It only decides what the window says about a proc: the art
follows the buff itself, so a mistake here never hides a proc.

Forever's talents work like Retail's: a tree of nodes, each with one or more entries.
]]
local _, ns = ...

local Talents = { known = {} } -- [name] = true if you have it, false if you don't
ns.ProcTalents = Talents

local function AddEntries(known, configID, node)
    local learned = {}
    for _, entryID in ipairs(node.entryIDsWithCommittedRanks) do
        learned[entryID] = true
    end
    for _, entryID in ipairs(node.entryIDs) do
        local entry = C_Traits.GetEntryInfo(configID, entryID)
        local definition = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
        local name = definition and definition.spellID and C_Spell.GetSpellName(definition.spellID)
        if name then
            known[name] = known[name] or learned[entryID] or false
        end
    end
end

-- Reads the talents of the spec you are in now.
function Talents:Read()
    self.known = {}
    local configID = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(C_SpecializationInfo.GetActiveSpecGroup())
    local config = configID and C_Traits.GetConfigInfo(configID)
    for _, treeID in ipairs(config and config.treeIDs or {}) do
        for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
            local node = C_Traits.GetNodeInfo(configID, nodeID)
            if node then
                AddEntries(self.known, configID, node)
            end
        end
    end
end

-- Only true when the talent is in your tree and you don't have it. In another language
-- than English the names don't match, and then we say nothing.
function Talents:IsMissing(proc)
    return proc.talent ~= nil and self.known[proc.talent] == false
end
