-- luacheck config for Health Interface Second Slot. Run from the repo root:
--   luacheck HealthInterfaceSecondSlot/Lua tests
-- MoonSharp (the LuaCs interpreter) is close to Lua 5.2.
std = "lua52"
max_line_length = 120

-- Engine globals provided by LuaCs, read-only for the mod.
local luacs_globals = { "Game", "Hook", "InvSlotType", "LuaUserData" }

files["HealthInterfaceSecondSlot/Lua"] = {
    read_globals = luacs_globals,
}

-- The tests define stubs for the same globals, swap print to capture the mod's log lines, and wrap type so stub
-- tables can pass for C# userdata.
files["tests"] = {
    globals = { "Game", "Hook", "InvSlotType", "LuaUserData", "print", "type" },
}
