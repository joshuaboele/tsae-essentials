-- /tsae <module command> [arguments]
local _, ns = ...

local function PrintHelp()
    ns:Print("commands")
    for _, module in ipairs(ns.moduleOrder) do
        if module.command then
            print(("  /tsae %s - %s"):format(module.command, module.description or module.name))
        end
    end
end

SLASH_TSAEESSENTIALS1 = "/tsae"
SlashCmdList.TSAEESSENTIALS = function(message)
    local command, rest = message:match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()

    for _, module in ipairs(ns.moduleOrder) do
        if module.command == command and module.OnCommand then
            module:OnCommand(rest)
            return
        end
    end
    PrintHelp()
end
