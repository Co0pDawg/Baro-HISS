# Baro-HISS: Health Interface Second Slot

A Barotrauma mod that gives every human a second health interface slot, the slot implants and eye prosthetics
go in, so a character can wear two at once. Made for
[Prosthetics Plus](https://steamcommunity.com/sharedfiles/filedetails/?id=3853019943), whose eyes and chest
implants share that slot.

- Game: Barotrauma 1.15.38.1, with [Lua For Barotrauma](https://steamcommunity.com/sharedfiles/filedetails/?id=2559634234)
  (LuaCs) enabled.
- Package: `HealthInterfaceSecondSlot/`, named **Health Interface Second Slot**.

## What it changes

Nothing in the game's files or XML. `hiss.lua` adds the slot in memory: a `Before` patch on the
`CharacterInventory` constructor (identifier `HISS.addSecondHealthSlot`) appends `HealthInterface` to a human's
`Slots` list when it has exactly one, and an `After` patch (`HISS.restoreSlotList`) puts the list back. It works with whatever `Human.xml` is active, so mods that override the human
need no compatibility patch. A human that already has two or none is left alone, and the console says so.

In multiplayer the server and every client must run it, or their inventories differ in size. `Items/none.xml` holds
no items; it is there so the server makes clients enable the mod. The server cannot make them enable client-side
Lua: a player without Lua For Barotrauma on their own game reads more inventory slots than they have, which is likely
to break their inventories or disconnect them.

`HealthInterfaceSecondSlot/Lua/Autorun/hiss.lua` makes the second slot take items on its own. The game groups slots
by type: `CharacterInventory.TryPutItem(item, index, ...)` refuses an empty HealthInterface slot while the other one
holds a different item, and otherwise fills every empty HealthInterface slot with the one item. The script is one
`Before` patch on that method (identifier `HISS.putInOneHealthSlot`): when the target is an empty HealthInterface
slot the item fits, it puts the item there only (taking it out of the slot it was in), equips it and skips the
original. Everything else, including dropping onto an occupied slot, keeps the game's own path. A Lua error is
logged once (`[HISS]` in the console) and the game's method runs. LuaCs loads the script from `Lua/Autorun`, so
`filelist.xml` does not list it. It runs on clients and the server alike.

While a level loads, the item is placed at once but equipped from a `think` hook (`HISS.equipAfterLoad`) on the first
frame of the round. The game loads inventories on a worker thread, and equipping there froze the game: the texture
load waits for the main thread, which waits for the Lua lock the patch holds.

Known gaps:

- The game's other `TryPutItem` overload (by slot type, `CharacterInventory.cs:1716`) still fills both empty
  HealthInterface slots. It is reached only when an implant goes to a character with no free `Any` slot through
  quick-transfer (`CharacterInventory.cs:956`) or an item spawn whose slot index fails (`Item.cs:4066`). LuaCs
  1.0.67 cannot patch it: `Hook.Patch` resolves parameter types without interfaces, and its `allowedSlots`
  parameter is an `IEnumerable<InvSlotType>`.
- A save made without the script, with one item in both slots, reloads that way: loading puts the item at every
  saved index (`Character.cs:9111-9121`). Drag the item out and back in once.

## Install for development

Copy `HealthInterfaceSecondSlot/` to `<Barotrauma>/LocalMods/HealthInterfaceSecondSlot` and enable it.

## Tests and lint

From the repo root:

- `lua tests/run_tests.lua` on Lua 5.4 (MoonSharp is close to 5.2, and the tests run on both). They load the real
  `hiss.lua` against stub LuaCs globals and stub inventories laid out like the mod's human.
- The same tests on MoonSharp, the interpreter the game uses: `pwsh -NoProfile -File tools/run_moonsharp.ps1`
  (PowerShell 7). It finds `MoonSharp.Interpreter.dll` in the installed Lua For Barotrauma, or takes `-Dll <path>`.
- Lint: `luacheck HealthInterfaceSecondSlot/Lua tests` (config in `.luacheckrc`).

What the stubs can't show: how the game hands `SlotTypes` (an array) and `AllowedSlots` (a set) and enum values to
Lua. The script handles a table or userdata array, a table or iterator set, and numeric or named enum values, but
only a game run settles which ones LuaCs uses. After a change, run `cl_reloadlua` in single player and check the
console has no `[HISS]` or `[LUA ERROR]` lines.

## After a game update

Check that the `CharacterInventory` constructor still takes `(ContentXElement, Character, bool)` and still sizes
itself from the `slots` attribute, and that `TryPutItem(Item, int, ...)` still has the parameters `hiss.lua` patches.
If a patch fails to apply, the console shows a `[HISS]` line.

## Workshop

Page `docs/workshop/description.bbcode`, preview `docs/workshop/preview.png` (redraw with
`python docs/workshop/make_preview.py docs/workshop/preview.png`, needs Pillow). Tags: Equipment, QOL.

Publish from LocalMods: the game writes the `steamworkshopid` into the LocalMods filelist. Copy it into
`HealthInterfaceSecondSlot/filelist.xml` here, so a later copy to LocalMods updates the same Workshop item.

## License

MIT for the code and docs.
