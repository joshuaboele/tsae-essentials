-- /tes opens the main window, /tes <module command> [arguments] goes straight to a module
local _, ns = ...

local function PrintHelp()
    ns:Print("commands")
    print("  /tes - Open the main window")
    for _, module in ipairs(ns.moduleOrder) do
        if module.command then
            print(("  /tes %s - %s"):format(module.command, module.description or module.title or module.name))
        end
    end
end

SLASH_TSAEESSENTIALS1 = "/tes"
SlashCmdList.TSAEESSENTIALS = function(message)
    local command, rest = message:match("^%s*(%S*)%s*(.-)%s*$")
    command = command:lower()

    if command == "" then
        ns.MainWindow:Toggle()
        return
    end

    for _, module in ipairs(ns.moduleOrder) do
        if (module.command == command or module.oldCommand == command) and module.OnCommand then
            module:OnCommand(rest)
            return
        end
    end
    PrintHelp()
end
