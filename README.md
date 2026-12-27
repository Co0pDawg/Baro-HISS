# Health Interface Second Slot

Gives every human a second health interface slot, the slot implants and eye prosthetics go in, so a character can wear two at once. Made for [Prosthetics Plus](https://steamcommunity.com/sharedfiles/filedetails/?id=3853019943), whose eyes and chest implants share that slot.

<!-- screenshot: docs/images/hiss.png (in-game, added later) -->

## Get it

[Health Interface Second Slot on the Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3855123434) (HISS). To install it from this repo instead, copy the `HealthInterfaceSecondSlot` folder to `<Barotrauma>/LocalMods/HealthInterfaceSecondSlot` and enable it.

Requirements:

- Barotrauma **1.15.38.1**.
- [Lua For Barotrauma](https://steamcommunity.com/sharedfiles/filedetails/?id=2559634234) (LuaCs) enabled.
- In multiplayer, the server and every client must run the mod, or their inventories differ in size. A player without Lua For Barotrauma on their own game reads more inventory slots than they have, which is likely to break their inventories or disconnect them.

## What it does

- Every human gets a second health interface slot, so two implants or eye prosthetics can be worn at once (for example Prosthetics Plus eyes and a chest implant).
- Each health interface slot holds its own item. Without the mod's script the game puts one item in both slots, or refuses the second slot while the first is in use.
- It changes nothing in the game's files or XML, so mods that override the human need no compatibility patch. A human that already has two health interface slots, or none, is left alone, and the console says so.

## Testing status

- The Lua logic has offline tests run under MoonSharp, the Lua engine LuaCs uses (they also run on Lua 5.4).
- Tested in game (1.1.0) with BetterHealthUI (Rework) 2.3.1.0. Not tried in game: Anime Waifu and Neurotrauma.
- After a change, run `cl_reloadlua` in single player and check the console has no `[HISS]` or `[LUA ERROR]` lines.
- Multiplayer has not been tested.

## Known issues

- An implant that goes to a character with no free general slot through quick-transfer, or an item spawn whose slot index fails, can still fill both empty health interface slots.
- A save made without the script, with one item in both slots, reloads that way. Drag the item out and back in once.
- The technical details of these gaps are in [docs/how-it-works.md](docs/how-it-works.md).

## For developers

How the patches work, the test, lint and publishing steps and what to check after a game update are in [docs/how-it-works.md](docs/how-it-works.md) and [docs/development.md](docs/development.md). Run the tests with `lua tests/run_tests.lua` (or `pwsh -NoProfile -File tools/run_moonsharp.ps1` for MoonSharp) and lint with `luacheck HealthInterfaceSecondSlot/Lua tests`. Changes are listed in [CHANGELOG.md](CHANGELOG.md).

## License

MIT for the code and docs.

<sub>🤖 Generated with [Claude Code](https://claude.com/claude-code), built with [Orc-istration](https://github.com/Co0pDawg/Orc-istration) 🧌 in [Orca ADE](https://github.com/stablyai/orca) 🐋</sub>
