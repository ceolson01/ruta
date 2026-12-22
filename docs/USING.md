# Using Ruta

**The menu** lists every action in sections: halves, quarters, thirds, size and position,
displays, tiling, marked windows, and undo. Each item has a small diagram of where the window goes,
and its shortcut. Saved groups are in a Groups submenu under tiling. The Shortcuts tab in
Settings lists the same sections, and is where you change a shortcut.

**Repeat-press cycling.** Press a snap shortcut again and the window cycles through sizes
(½, ⅔, ⅓). Press a tile shortcut again and it tries the next grid shape. Both only work while
the windows are still where Ruta put them.

**Groups.** Settings ▸ Groups saves a set of apps. Each group gets a shortcut, which you can
change in Shortcuts, and is in the menu's Groups submenu.

**The picker** (Ctrl+⌥+P) lists apps with windows. Check the ones to tile and press Return.

**Marking.** Ctrl+⌥+M marks or unmarks the focused window. Ctrl+⌥+⇧+M tiles the marked ones.

**Tiling** (Settings ▸ Tiling) sets leftover cells, window order, grid size and whether a repeat
press cycles. On a portrait display the column and row limits swap, so the grid stacks windows
down the long side. **General** sets the gaps (none by default, so windows sit flush), the menu bar
icon, ignored apps and Open at login.

**Snap Areas** (Settings ▸ Snap Areas) is on by default: drag a window to the left or right
edge for a half, the top edge to maximize, or a corner for a quarter. A preview shows where the
window will land, and releasing snaps it. Drag a snapped or tiled window away and it gets its
own size back once the pointer is a few points from where you grabbed it, with that spot still
under the pointer, so a click on its title bar leaves it be (also on by default: **Restore size
when dragged away**). A window you've made larger or smaller since keeps that size, and so does
one Undo just put back, since Undo can't tell whose size that was. The tab turns these off or
switches individual zones. macOS has its own drag-to-tile, which acts on the same drags, so turn
off its tiling switches; the tab says which. Drag-to-snap watches the left mouse button, and
never the keyboard.

**Restore and Undo.** Restore (Ctrl+⌥+⌫) puts a window Ruta moved back where you had it, and
Undo (Ctrl+⌥+Z) puts back the last layout. Getting its size back as you drag a window away
isn't a layout, so Undo skips it. Drop the window on a zone and Restore still knows where you
had it before.

**Open at login** is in Settings ▸ General. If macOS wants your approval, the setting says so
and has a button to open Login Items & Extensions in System Settings.

**Updates.** **Check for Updates…** in the menu asks GitHub for the newest version. If there is one,
**Install and Reopen** in Settings ▸ About puts it in place. Your settings and the Accessibility
permission stay. Ruta never checks on its own.

**Config.** Settings are saved in `~/Library/Application Support/Ruta/config.json`
(`Ruta Dev` for the development build). Edit it by hand and Ruta reloads it live.

**URLs.** `ruta://run?command=snap-left-half` runs a command. The identifiers are listed in
[RutaCommand+Identifier.swift](../Packages/RutaKit/Sources/RutaCore/Commands/RutaCommand+Identifier.swift).
