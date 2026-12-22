-- /tes <module command> [arguments]
local _, ns = ...

local DEFAULT_COMMAND = "keys" -- what /tes does on its own

local function PrintHelp()
    ns:Print("commands")
    for _, module in ipairs(ns.moduleOrder) do
        if module.command then
            print(("  /tes %s - %s"):format(module.command, module.description or module.name))
        end
    end
end

SLASH_TSAEESSENTIALS1 = "/tes"
SlashCmdList.TSAEESSENTIALS = function(message)
    local command, rest = message:match("^%s*(%S*)%s*(.-)%s*$")
    command = command == "" and DEFAULT_COMMAND or command:lower()

    for _, module in ipairs(ns.moduleOrder) do
        if module.command == command and module.OnCommand then
            module:OnCommand(rest)
            return
        end
    end
    PrintHelp()
end
