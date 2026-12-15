# HISS: development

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

## Workshop

Page `docs/workshop/description.bbcode`, preview `docs/workshop/preview.png` (redraw with
`python docs/workshop/make_preview.py docs/workshop/preview.png`, needs Pillow). Tags: Equipment, QOL.

Publish from LocalMods: the game writes the `steamworkshopid` into the LocalMods filelist. Copy it into
`HealthInterfaceSecondSlot/filelist.xml` here, so a later copy to LocalMods updates the same Workshop item.

