# Tsae Essentials

An addon for World of Warcraft: Forever. It is a small base to build a custom UI on, made of separate modules.

## Install

Copy the `TsaeEssentials` folder into `World of Warcraft\_forever_\Interface\AddOns`, then restart the game. After later updates, `/reload` is enough unless files were added.

## Main window

`/tes` opens a window with a button for each module. `/tes help` lists the commands that open a module directly.

## Keybinds

The Keybinds button, or `/tes keys`, opens a list of good keys, best first, split into no modifier, Shift, Ctrl and Alt:

- **Free:** nothing uses the key.
- **On an empty button:** the key is bound to an action button with nothing on it.
- **Used by something you may not need:** for example, opening bags.
- **Remaining keybinds:** 7 to 0 and F5 to F12, which are hard to reach.
- **Used by your abilities:** the spell, item or macro on each key, including modifiers your macros use. With `/cast [mod:shift] A; B` on F1, Shift-F1 counts as used. If a macro could cast several things, only its name is shown.

Above those, it warns you about binds that block your macros. For example, a bind on Shift-1 stops the Shift part of a macro on 1 from working. It never changes a binding.

It doesn't follow macros that `/click` another button. Keys on other action bar addons count as used, but macros on those bars aren't read.

To change which keys are suggested, or their order, edit `Modules/Keybinds/Keys.lua`.

## Adding a module

Create a file under `Modules`, add it to `TsaeEssentials.toc`, and start it with:

```lua
local _, ns = ...
local MyModule = ns:NewModule("MyModule", {
    command = "mine", -- /tes mine, and a button in the main window
    title = "My module", -- text on the button
    description = "What it does",
    defaults = { enabled = true }, -- saved as self.db
})

function MyModule:OnInitialize()
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "OnEnterWorld")
end

-- Runs for the button and for /tes mine.
function MyModule:OnCommand()
end
```

`ns:CreateWindow` makes a window that can be dragged, remembers its position and closes with Escape.

## Tests

`lua5.1 tests/run.lua` runs the addon against a stand-in for the game.
