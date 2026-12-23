# HISS: how it works

The technical description of the patches, known gaps and checks after a game update. The README has the short version.

## What it changes

Nothing in the game's files or XML. `hiss.lua` adds the slot in memory: a `Before` patch on the
`CharacterInventory` constructor (identifier `HISS.addSecondHealthSlot`) appends `HealthInterface` to a human's
`Slots` list when it has exactly one, and an `After` patch (`HISS.restoreSlotList`) puts the list back. It works with whatever `Human.xml` is active, so mods that override the human
need no compatibility patch. A human that already has two or none is left alone, and the console says so.
Anime Waifu 1.0.208 replaces `Human.xml` and lists one `HealthInterface` slot, so by a read of its file it gets the
second; this has not been tried in game.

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

## After a game update

Check that the `CharacterInventory` constructor still takes `(ContentXElement, Character, bool)` and still sizes
itself from the `slots` attribute, and that `TryPutItem(Item, int, ...)` still has the parameters `hiss.lua` patches.
If a patch fails to apply, the console shows a `[HISS]` line.

