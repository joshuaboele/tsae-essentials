# Tsae Essentials

An addon for World of Warcraft: Forever. It is a small base to build a custom UI on, made of separate modules.

## Install

Copy the `TsaeEssentials` folder into `World of Warcraft\_forever_\Interface\AddOns`, then restart the game. After later updates, `/reload` is enough unless files were added.

## Main window

`/tes` opens a window with a button for each module. `/tes help` lists the commands that open a module directly.

## Keybinds

The Keybinds button, or `/tes keys`, opens a list of good keys, best first, split into no modifier, Shift, Ctrl and Alt:

- **Free:** nothing uses the key.
- **On an empty button:** the key is bound to an action, pet or stance button with nothing on it. Without a pet out, all pet buttons count as empty.
- **Used by something you may not need:** for example, opening bags.
- **Remaining keybinds:** 7 to 0 and F5 to F12, which are hard to reach.
- **Used by your abilities:** the spell, item or macro on each key, including modifiers your macros use. With `/cast [mod:shift] A; B` on F1, Shift-F1 counts as used. If a macro could cast several things, only its name is shown.

Above those, it warns you about binds that block your macros. For example, a bind on Shift-1 stops the Shift part of a macro on 1 from working. It never changes a binding.

It doesn't follow macros that `/click` another button. Keys on other action bar addons count as used, but macros on those bars aren't read.

To change which keys are suggested, or their order, edit `Modules/Keybinds/Keys.lua`.

## Edit mode

The Enhanced edit mode button in the main window opens the game's edit mode, just like `/editmode`. It doesn't work in combat.

When edit mode opens, an Align frames window opens with it, and every frame shows its X and Y. These are the distance from the center of the screen to the center of the frame, so X 0 is centered and the mirror of X 200 is X -200.

Click the frame to align to, then the frame to move:

- **Mirror:** puts it at the same height, on the other side of the screen's center.
- **Same X, Same Y:** copies one of the two values.
- **X and Y fields:** type a value and press Enter.
- **Undo:** takes back the last move made in this window.

**Snap while dragging** pulls a frame to the edges and centers of other frames and the screen, to the grid, and to the mirrored spot of the frame you align to. A yellow line shows what it snaps to. Hold Shift to place a frame freely. Snapped frames stay independent, so moving one doesn't move the other.

**Grid** draws lines from the center of the screen. The center lines are red and every fifth line is brighter. Type the spacing you want, from 5 to 200.

Both only work while the game's own snap and grid are off, so the two never compete.

Click Save in the edit mode window to keep the result. Closing without saving puts the frames back, without the game's usual warning. Save before you switch layouts too, because moves that aren't saved are lost then.

Frames that the game still places itself, such as action bars in their default spot, have to be dragged once before they can be aligned. `/tes edit` hides or shows the window while edit mode is open.

## Interface

The Interface button, or `/tes interface`, opens a window with a toggle for each part, and one per section that turns the whole section on or off. All of them are off at first.

- **Hide action bars:** action bars 1 to 8, numbered as in edit mode, the stance bar and the pet bar. The gryphons and artwork belong to bar 1. Keybinds on hidden bars keep working. Action bars also show while you drag a spell, while the spellbook or talents are open and while you pick a spell from one of their flyouts, and bar 1 shows in vehicles, on flight paths and in temporary forms with their own abilities. Tick **Show bars in combat** to see them during fights too. Without it they stay hidden.
- **Hide other parts:** bags, menu, chat buttons and minimap buttons. The bags also show while you drag something. New mail always stays visible.
- **Dark borders:** action bars, unit frames, minimap, cast bars, and the XP and reputation bars. The dragon around elite targets keeps its color. **Extra dark** makes all of these almost black.
- **Class-colored health bars:** your own frame, your target, your focus and their targets, when they are players. Creatures keep the game's green, and so do players whose class the game hides. For raid-style party and raid frames, the game has its own option.

Hidden parts come back while you point at them, in edit mode and in Quick Keybind Mode. Some also show when they have something to tell you: the menu while one of its buttons pulses, the chat buttons when there is a group to join, and the minimap buttons when you have a calendar invite.

The game can already hide the main bar's artwork. In edit mode, click Action Bar 1 and tick Hide Bar Art.

To make the borders darker or lighter, change the two brightness values at the top of `Modules/Interface/Parts.lua`.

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

To have the button run a macro instead, such as a slash command of the game, set `macro` and add an `OnMacroButton` method. See `Modules/EditMode/EditMode.lua`.

`ns:CreateWindow` makes a window that can be dragged, remembers its position and closes with Escape.

## Tests

`lua5.1 tests/run.lua` runs the addon against a stand-in for the game.
