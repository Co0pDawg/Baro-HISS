-- Offline tests for Health Interface Second Slot, run from the repo root on reference Lua or on MoonSharp:
--   lua tests/run_tests.lua
--   pwsh -NoProfile -File tools/run_moonsharp.ps1
-- They load the real Lua/Autorun/hiss.lua against stub LuaCs globals (Hook, InvSlotType, LuaUserData), capture the
-- TryPutItem patch it registers, and call it with stub inventories and items laid out like the mod's human
-- (CharacterInventory slots 18 and 23 are HealthInterface, 19-22 the prosthetic slots).

local script_dir = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local HISS_FILE = script_dir .. "/../HealthInterfaceSecondSlot/Lua/Autorun/hiss.lua"

-- The tests swap print to capture the mod's log lines (and wrap type, below), so results go through the real print.
local real_print = print
local passed, failed = 0, 0

local function check(name, condition, detail)
    if condition then
        passed = passed + 1
    else
        failed = failed + 1
        real_print("FAIL " .. name .. (detail and (": " .. detail) or ""))
    end
end

local function eq(name, got, want)
    check(name, got == want, "got " .. tostring(got) .. ", want " .. tostring(want))
end

-- Stub LuaCs globals -------------------------------------------------------------------------------

local log_lines = {}
local patches = {}       -- by identifier, as LuaCs keeps them
local patch_calls = {}   -- every Hook.Patch call, in order
local accessible = {}    -- every MakeMethodAccessible call
local access_fails = false
local BEFORE = { "Before" }
local AFTER = { "After" }
local CHARACTER_INVENTORY_DESCRIPTOR = { "descriptor of Barotrauma.CharacterInventory" }

local SLOT_VALUES = {
    None = 0, Any = 1, RightHand = 2, LeftHand = 4, Head = 8, InnerClothes = 16, OuterClothes = 32, Headset = 64,
    Card = 128, Bag = 256, HealthInterface = 512, RightHandProsthetic = 1024, LeftHandProsthetic = 2048,
    RightLegProsthetic = 4096, LeftLegProsthetic = 8192,
}

-- Stand-ins for C# userdata: tables that the wrapped global `type` reports as "userdata". hiss.lua calls the
-- global `type` when it runs, so it sees them as userdata too.
local fake_userdata = {}
local real_type = type
type = function(value)
    if fake_userdata[value] then
        return "userdata"
    end
    return real_type(value)
end

local function as_userdata(value)
    fake_userdata[value] = true
    return value
end

-- How enum values reach Lua in this run:
--   "number": the flag value.
--   "named":  userdata whose text is the flag name, a new object on every read, so identity never matches.
--   "opaque": userdata whose text is not the name; equal (__eq) to another of the same value.
local enum_mode = "number"

local function slot_value(name)
    local value = 0
    for part in string.gmatch(name, "%a+") do
        value = value + SLOT_VALUES[part]
    end
    return value
end

local OPAQUE_ENUM = {
    __tostring = function()
        return "Barotrauma.InvSlotType"
    end,
    __eq = function(a, b)
        return rawget(a, "value") == rawget(b, "value")
    end,
}

local function slot(name)
    if enum_mode == "number" then
        return slot_value(name)
    end
    if enum_mode == "opaque" then
        return as_userdata(setmetatable({ value = slot_value(name) }, OPAQUE_ENUM))
    end
    return as_userdata(setmetatable({}, { __tostring = function() return name end }))
end

local INV_SLOT_TYPE = setmetatable({}, {
    __index = function(_, name)
        return slot(name)
    end,
})
InvSlotType = INV_SLOT_TYPE

Game = { RoundStarted = true }
local hooks = {}         -- Hook.Add callbacks, by event and name

Hook = {
    Add = function(event, name, callback)
        hooks[event .. "/" .. name] = callback
    end,
    HookMethodType = { Before = BEFORE, After = AFTER },
    Patch = function(identifier, class_name, method_name, parameter_types, callback, hook_type)
        local entry = {
            identifier = identifier,
            class_name = class_name,
            method_name = method_name,
            parameter_types = parameter_types,
            callback = callback,
            hook_type = hook_type,
        }
        patch_calls[#patch_calls + 1] = entry
        patches[identifier] = entry
        return identifier
    end,
}

LuaUserData = {
    RegisterType = function(name)
        if name == "Barotrauma.CharacterInventory" then
            return CHARACTER_INVENTORY_DESCRIPTOR
        end
        return { "descriptor of " .. tostring(name) }
    end,
    MakeMethodAccessible = function(descriptor, method_name)
        if access_fails then
            error("method not found")
        end
        accessible[#accessible + 1] = { descriptor = descriptor, method_name = method_name }
    end,
}

print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[#parts + 1] = tostring((select(i, ...)))
    end
    log_lines[#log_lines + 1] = table.concat(parts, "\t")
end

local function global_names()
    local names = {}
    for key in pairs(_G) do
        names[key] = true
    end
    return names
end

local function new_globals(before)
    local added = {}
    for key in pairs(_G) do
        if not before[key] then
            added[#added + 1] = tostring(key)
        end
    end
    table.sort(added)
    return table.concat(added, ",")
end

local function reset_stubs()
    log_lines = {}
    patches = {}
    patch_calls = {}
    accessible = {}
    hooks = {}
    Game.RoundStarted = true
    access_fails = false
end

local function load_hiss()
    local chunk, err = loadfile(HISS_FILE)
    if chunk == nil then
        error("could not load " .. HISS_FILE .. ": " .. tostring(err))
    end
    chunk()
end

-- Stub game objects ---------------------------------------------------------------------------------

local HUMAN_SLOTS = {
    "Card", "Headset", "Head", "InnerClothes", "OuterClothes", "LeftHand", "RightHand", "Bag",
    "Any", "Any", "Any", "Any", "Any", "Any", "Any", "Any", "Any", "Any",
    "HealthInterface", "RightHandProsthetic", "LeftHandProsthetic", "RightLegProsthetic", "LeftLegProsthetic",
    "HealthInterface",
}
local FIRST_HI, SECOND_HI, PROSTHETIC, ANY_SLOT = 18, 23, 19, 8

local function new_character(name)
    return { Name = name }
end

-- A CharacterInventory with HUMAN_SLOTS. Every index is the C# one (from 0), except in a SlotTypes table copy.
-- Items are put by index: slots[i] holds at most one item.
-- How SlotTypes reaches Lua in this run: "table" (a copy indexed from 1) or "userdata" (the array, from 0).
local slot_types_mode = "table"

local function new_inventory(owner)
    local inventory = { slots = {}, puts = {}, can_put_calls = {}, can_put = true }
    local slot_types = {}
    for i, name in ipairs(HUMAN_SLOTS) do
        if slot_types_mode == "table" then
            slot_types[i] = slot(name)
        else
            slot_types[i - 1] = slot(name)
        end
    end
    if slot_types_mode == "userdata" then
        as_userdata(slot_types)
    end
    inventory.SlotTypes = slot_types
    inventory.Capacity = #HUMAN_SLOTS
    inventory.Owner = owner
    inventory.GetItemAt = function(index)
        return inventory.slots[index]
    end
    inventory.CanBePutInSlot = function(item, index, ignore_condition, allow_replacing_intact_limb)
        inventory.can_put_calls[#inventory.can_put_calls + 1] = {
            item = item,
            index = index,
            ignore_condition = ignore_condition,
            allow_replacing_intact_limb = allow_replacing_intact_limb,
        }
        return inventory.can_put
    end
    inventory.PutItem = function(item, index, user, remove_item, create_network_event, trigger_on_inserted)
        inventory.puts[#inventory.puts + 1] = {
            item = item,
            index = index,
            user = user,
            remove_item = remove_item,
            create_network_event = create_network_event,
            trigger_on_inserted = trigger_on_inserted,
        }
        -- Inventory.PutItem (Inventory.cs:2756): removeItem takes the item out of where it was first.
        if remove_item then
            for i = 0, inventory.Capacity - 1 do
                if inventory.slots[i] == item then
                    inventory.slots[i] = nil
                end
            end
        end
        inventory.slots[index] = item
    end
    return inventory
end

-- How Item.AllowedSlots reaches Lua in this run: "table" or "iterator".
local allowed_mode = "table"

local function new_item(name, allowed_names)
    local item = {
        Name = name,
        IsStuckInHandSlot = false,
        Removed = false,
        equips = {},
    }
    item.Equip = function(character, disable_equip_effects)
        item.equips[#item.equips + 1] = { character = character, disable_equip_effects = disable_equip_effects }
    end
    local function allowed_slots()
        local values = {}
        for i, slot_name in ipairs(allowed_names) do
            values[i] = slot(slot_name)
        end
        if allowed_mode == "table" then
            return values
        end
        local i = 0
        return function()
            i = i + 1
            return values[i]
        end
    end
    return setmetatable(item, {
        __index = function(_, key)
            if key == "AllowedSlots" then
                return allowed_slots()
            end
            return nil
        end,
    })
end

local function eyes()
    return new_item("eyes", { "Any", "HealthInterface" })
end

local function genesplicer()
    return new_item("genesplicer", { "Any", "HealthInterface" })
end

local function new_ptable(item, index, user)
    return {
        item = item,
        index = index,
        allowSwapping = true,
        allowCombine = false,
        user = user,
        createNetworkEvent = true,
        ignoreCondition = false,
        triggerOnInsertedEffects = true,
        ignoreStuckInHand = false,
        allowReplacingIntactLimb = false,
    }
end

local function slots_holding(inventory, item)
    local found = {}
    for i = 0, inventory.Capacity - 1 do
        if inventory.slots[i] == item then
            found[#found + 1] = tostring(i)
        end
    end
    return table.concat(found, ",")
end

-- Part 1: registration ------------------------------------------------------------------------------

reset_stubs()
local globals_before = global_names()
load_hiss()
eq("loading leaks no globals", new_globals(globals_before), "")
eq("three Hook.Patch calls on load", #patch_calls, 3)
local patch = patches["HISS.putInOneHealthSlot"] or {}
eq("patch identifier", patch.identifier, "HISS.putInOneHealthSlot")
eq("patch class", patch.class_name, "Barotrauma.CharacterInventory")
eq("patch method", patch.method_name, "TryPutItem")
eq("patch is a Before prefix", patch.hook_type, BEFORE)
eq("patch callback is a function", type(patch.callback), "function")
local WANT_TYPES = {
    "Barotrauma.Item", "System.Int32", "System.Boolean", "System.Boolean", "Barotrauma.Character",
    "System.Boolean", "System.Boolean", "System.Boolean", "System.Boolean", "System.Boolean",
}
local types = patch.parameter_types or {}
eq("patch names 10 parameter types", #types, #WANT_TYPES)
for i, want in ipairs(WANT_TYPES) do
    eq("parameter type " .. i, types[i], want)
end
eq("PutItem made accessible once", #accessible, 1)
eq("PutItem made accessible on the CharacterInventory descriptor",
    accessible[1] and accessible[1].descriptor, CHARACTER_INVENTORY_DESCRIPTOR)
eq("the accessible method is PutItem", accessible[1] and accessible[1].method_name, "PutItem")
eq("loading prints nothing", #log_lines, 0)

load_hiss()
eq("reloading calls Hook.Patch again", #patch_calls, 6)
eq("reloading reuses the identifier", patch_calls[6] and patch_calls[6].identifier, "HISS.putInOneHealthSlot")
local patch_count = 0
for _ in pairs(patches) do
    patch_count = patch_count + 1
end
eq("reloading leaves one patch per identifier", patch_count, 3)

reset_stubs()
access_fails = true
load_hiss()
eq("only the slot patches when PutItem cannot be made accessible", #patch_calls, 2)
eq("that patch adds the slot", patch_calls[1] and patch_calls[1].identifier, "HISS.addSecondHealthSlot")
eq("one line logged when PutItem cannot be made accessible", #log_lines, 1)
check("the line names the mod", (log_lines[1] or ""):find("[HISS]", 1, true) ~= nil, log_lines[1])

-- Part 2: the patch -----------------------------------------------------------------------------------

local function run_patch_cases(label)
    reset_stubs()
    load_hiss()
    local callback = patches["HISS.putInOneHealthSlot"].callback

    local function call(inventory, ptable)
        return select("#", callback(inventory, ptable))
    end

    local function case(name)
        return label .. ": " .. name
    end

    local function expect_vanilla(name, inventory, ptable)
        local returned = call(inventory, ptable)
        eq(case(name .. ", returns nothing"), returned, 0)
        eq(case(name .. ", no PreventExecution"), ptable.PreventExecution, nil)
        eq(case(name .. ", no ReturnValue"), ptable.ReturnValue, nil)
        eq(case(name .. ", no PutItem"), #inventory.puts, 0)
    end

    -- Empty second slot, health-interface item: placed there only.
    do
        local owner = new_character("owner")
        local user = new_character("user")
        local inventory = new_inventory(owner)
        local item = eyes()
        local ptable = new_ptable(item, SECOND_HI, user)
        eq(case("placed: returns nothing"), call(inventory, ptable), 0)
        eq(case("placed: ReturnValue true"), ptable.ReturnValue, true)
        eq(case("placed: PreventExecution"), ptable.PreventExecution, true)
        eq(case("placed: only in the second slot"), slots_holding(inventory, item), "23")
        eq(case("placed: first slot stays empty"), inventory.slots[FIRST_HI], nil)
        eq(case("placed: one PutItem"), #inventory.puts, 1)
        local put = inventory.puts[1] or {}
        eq(case("placed: PutItem index"), put.index, SECOND_HI)
        eq(case("placed: PutItem user"), put.user, user)
        eq(case("placed: PutItem removeItem"), put.remove_item, true)
        eq(case("placed: PutItem createNetworkEvent"), put.create_network_event, true)
        eq(case("placed: PutItem triggerOnInsertedEffects"), put.trigger_on_inserted, true)
        local can = inventory.can_put_calls[1] or {}
        eq(case("placed: CanBePutInSlot index"), can.index, SECOND_HI)
        eq(case("placed: CanBePutInSlot ignoreCondition"), can.ignore_condition, false)
        eq(case("placed: CanBePutInSlot allowReplacingIntactLimb"), can.allow_replacing_intact_limb, false)
        eq(case("placed: equipped once"), #item.equips, 1)
        eq(case("placed: equipped on the owner"), item.equips[1] and item.equips[1].character, owner)
        eq(case("placed: equip effects on with a user"),
            item.equips[1] and item.equips[1].disable_equip_effects, false)
    end

    -- Flags passed through.
    do
        local inventory = new_inventory(new_character("owner"))
        local ptable = new_ptable(eyes(), SECOND_HI, nil)
        ptable.createNetworkEvent = false
        ptable.ignoreCondition = true
        ptable.allowReplacingIntactLimb = true
        call(inventory, ptable)
        local put = inventory.puts[1] or {}
        local can = inventory.can_put_calls[1] or {}
        eq(case("no network event passed to PutItem"), put.create_network_event, false)
        eq(case("ignoreCondition passed to CanBePutInSlot"), can.ignore_condition, true)
        eq(case("allowReplacingIntactLimb passed to CanBePutInSlot"), can.allow_replacing_intact_limb, true)
        local item = ptable.item
        eq(case("no user: equip effects off"), item.equips[1] and item.equips[1].disable_equip_effects, true)
    end

    -- Occupied target: the game's swap path.
    do
        local inventory = new_inventory(new_character("owner"))
        inventory.slots[SECOND_HI] = genesplicer()
        expect_vanilla("occupied target", inventory, new_ptable(eyes(), SECOND_HI, new_character("user")))
    end

    -- Targets that are not health-interface slots.
    do
        local inventory = new_inventory(new_character("owner"))
        expect_vanilla("prosthetic target", inventory, new_ptable(eyes(), PROSTHETIC, new_character("user")))
        inventory = new_inventory(new_character("owner"))
        expect_vanilla("Any target", inventory, new_ptable(eyes(), ANY_SLOT, new_character("user")))
        inventory = new_inventory(new_character("owner"))
        expect_vanilla("slot before the first HI slot", inventory, new_ptable(eyes(), 17, new_character("user")))
        inventory = new_inventory(new_character("owner"))
        expect_vanilla("slot before the second HI slot", inventory, new_ptable(eyes(), 22, new_character("user")))
    end

    -- Items without a plain HealthInterface entry.
    do
        local inventory = new_inventory(new_character("owner"))
        local wrench = new_item("wrench", { "Any", "RightHand", "LeftHand" })
        expect_vanilla("item without HealthInterface", inventory, new_ptable(wrench, SECOND_HI, new_character("u")))
        inventory = new_inventory(new_character("owner"))
        local combined = new_item("combined", { "HealthInterface, RightHandProsthetic" })
        expect_vanilla("item whose only entry combines HealthInterface with another slot", inventory,
            new_ptable(combined, SECOND_HI, new_character("u")))
        inventory = new_inventory(new_character("owner"))
        expect_vanilla("item with no allowed slots", inventory,
            new_ptable(new_item("none", {}), SECOND_HI, new_character("u")))
    end

    -- CanBePutInSlot false.
    do
        local inventory = new_inventory(new_character("owner"))
        inventory.can_put = false
        expect_vanilla("CanBePutInSlot false", inventory, new_ptable(eyes(), SECOND_HI, new_character("u")))
    end

    -- Stuck in hand.
    do
        local inventory = new_inventory(new_character("owner"))
        local item = eyes()
        item.IsStuckInHandSlot = true
        expect_vanilla("stuck in hand", inventory, new_ptable(item, SECOND_HI, new_character("u")))
        inventory = new_inventory(new_character("owner"))
        local ptable = new_ptable(item, SECOND_HI, new_character("u"))
        ptable.ignoreStuckInHand = true
        call(inventory, ptable)
        eq(case("stuck in hand with ignoreStuckInHand is placed"), slots_holding(inventory, item), "23")
        eq(case("stuck in hand with ignoreStuckInHand prevents the original"), ptable.PreventExecution, true)
    end

    -- Nil item, indexes out of range, removed item, no owner.
    do
        local inventory = new_inventory(new_character("owner"))
        expect_vanilla("nil item", inventory, new_ptable(nil, SECOND_HI, new_character("u")))
        expect_vanilla("index -1", inventory, new_ptable(eyes(), -1, new_character("u")))
        expect_vanilla("index = Capacity", inventory, new_ptable(eyes(), 24, new_character("u")))
        expect_vanilla("nil index", inventory, new_ptable(eyes(), nil, new_character("u")))
        local removed = eyes()
        removed.Removed = true
        expect_vanilla("removed item", inventory, new_ptable(removed, SECOND_HI, new_character("u")))
        local ownerless = new_inventory(nil)
        expect_vanilla("inventory without owner", ownerless, new_ptable(eyes(), SECOND_HI, new_character("u")))
    end

    -- The gene splicer case: the first slot is the target while the second holds a different item.
    do
        local inventory = new_inventory(new_character("owner"))
        local worn = eyes()
        inventory.slots[SECOND_HI] = worn
        local splicer = genesplicer()
        local ptable = new_ptable(splicer, FIRST_HI, new_character("u"))
        call(inventory, ptable)
        eq(case("splicer placed in the first slot only"), slots_holding(inventory, splicer), "18")
        eq(case("eyes stay in the second slot"), slots_holding(inventory, worn), "23")
        eq(case("splicer: ReturnValue true"), ptable.ReturnValue, true)
        eq(case("splicer: PreventExecution"), ptable.PreventExecution, true)
    end

    -- Moving an item from one health-interface slot to the other.
    do
        local inventory = new_inventory(new_character("owner"))
        local item = eyes()
        inventory.slots[FIRST_HI] = item
        local ptable = new_ptable(item, SECOND_HI, new_character("u"))
        call(inventory, ptable)
        eq(case("moved: ends in the second slot only"), slots_holding(inventory, item), "23")
        eq(case("moved: PutItem with removeItem true"), inventory.puts[1] and inventory.puts[1].remove_item, true)
        eq(case("moved: PreventExecution"), ptable.PreventExecution, true)
    end

    -- An error inside the patch: logged once, the game's method runs.
    do
        log_lines = {}
        local inventory = new_inventory(new_character("owner"))
        inventory.GetItemAt = function()
            error("boom")
        end
        expect_vanilla("error in the patch", inventory, new_ptable(eyes(), SECOND_HI, new_character("u")))
        eq(case("error logged once"), #log_lines, 1)
        check(case("error line names the mod"), (log_lines[1] or ""):find("[HISS]", 1, true) ~= nil, log_lines[1])
        expect_vanilla("same error again", inventory, new_ptable(eyes(), SECOND_HI, new_character("u")))
        eq(case("same error not logged twice"), #log_lines, 1)
    end

    -- Equip fails after the item is placed: the original still does not run.
    do
        log_lines = {}
        local inventory = new_inventory(new_character("owner"))
        local item = eyes()
        item.Equip = function()
            error("equip failed")
        end
        local ptable = new_ptable(item, SECOND_HI, new_character("u"))
        eq(case("equip error: returns nothing"), call(inventory, ptable), 0)
        eq(case("equip error: still placed"), slots_holding(inventory, item), "23")
        eq(case("equip error: ReturnValue true"), ptable.ReturnValue, true)
        eq(case("equip error: PreventExecution"), ptable.PreventExecution, true)
        eq(case("equip error: logged once"), #log_lines, 1)
    end
end

local RUNS = {
    { enum = "number", allowed = "table", slot_types = "table" },
    { enum = "named", allowed = "iterator", slot_types = "table" },
    { enum = "named", allowed = "table", slot_types = "table" },
    { enum = "number", allowed = "iterator", slot_types = "userdata" },
    { enum = "named", allowed = "iterator", slot_types = "userdata" },
    { enum = "opaque", allowed = "table", slot_types = "userdata" },
    { enum = "opaque", allowed = "iterator", slot_types = "table" },
}
for _, run in ipairs(RUNS) do
    enum_mode, allowed_mode, slot_types_mode = run.enum, run.allowed, run.slot_types
    run_patch_cases(run.enum .. " enums, " .. run.allowed .. " AllowedSlots, " .. run.slot_types .. " SlotTypes")
end

-- Opaque enum values without the InvSlotType global: nothing matches, the game's path runs, nothing is logged.
do
    enum_mode, allowed_mode, slot_types_mode = "opaque", "table", "userdata"
    reset_stubs()
    load_hiss()
    local callback = patches["HISS.putInOneHealthSlot"].callback
    InvSlotType = nil
    local inventory = new_inventory(new_character("owner"))
    local ptable = new_ptable(eyes(), SECOND_HI, new_character("u"))
    callback(inventory, ptable)
    InvSlotType = INV_SLOT_TYPE
    eq("opaque enums without InvSlotType: no PreventExecution", ptable.PreventExecution, nil)
    eq("opaque enums without InvSlotType: no PutItem", #inventory.puts, 0)
    eq("opaque enums without InvSlotType: nothing logged", #log_lines, 0)
end

-- The second slot: the constructor patch against a stub ContentXElement (get ignores case, set does not).
do
    reset_stubs()
    load_hiss()
    local slot_patch = patches["HISS.addSecondHealthSlot"] or {}
    eq("slot patch: class", slot_patch.class_name, "Barotrauma.CharacterInventory")
    eq("slot patch: constructor", slot_patch.method_name, ".ctor")
    eq("slot patch: parameter types", table.concat(slot_patch.parameter_types or {}, ","),
        "Barotrauma.ContentXElement,Barotrauma.Character,System.Boolean")
    eq("slot patch: runs before", slot_patch.hook_type, BEFORE)

    local ONE = "Card, HealthInterface, RightHandProsthetic"
    local function new_element(attribute, value)
        local element = { attributes = {} }
        if attribute then
            element.attributes[1] = { name = attribute, value = value }
        end
        element.GetAttributeString = function(name, default)
            for _, a in ipairs(element.attributes) do
                if a.name:lower() == name:lower() then
                    return a.value
                end
            end
            return default
        end
        element.SetAttributeValue = function(name, v)
            for i, a in ipairs(element.attributes) do
                if a.name == name then
                    if v == nil then
                        table.remove(element.attributes, i)
                    else
                        a.value = v
                    end
                    return
                end
            end
            element.attributes[#element.attributes + 1] = { name = name, value = v }
        end
        return element
    end
    local restore = patches["HISS.restoreSlotList"] or {}
    eq("restore patch: constructor", restore.method_name, ".ctor")
    eq("restore patch: runs after", restore.hook_type, AFTER)
    -- What the constructor reads between the two patches; `left` is what the element holds afterwards.
    local left
    local function build(element, is_human)
        slot_patch.callback(nil, { element = element, character = { IsHuman = is_human }, spawnInitialItems = true })
        local seen = element.GetAttributeString("slots", nil)
        restore.callback(nil, { element = element })
        left = element.GetAttributeString("slots", nil)
        return seen
    end

    eq("slot: human with one gets a second, at the end", build(new_element("Slots", ONE), true),
        ONE .. ", HealthInterface")
    eq("slot: the list is put back", left, ONE)
    local lower = new_element("slots", ONE)
    eq("slot: lower-case attribute name", build(lower, true), ONE .. ", HealthInterface")
    eq("slot: lower-case list is put back", left, ONE)
    eq("slot: no extra attribute left behind", #lower.attributes, 1)
    eq("slot: not a human", build(new_element("Slots", ONE), false), ONE)
    eq("slot: two already", build(new_element("Slots", ONE .. ",HealthInterface"), true), ONE .. ",HealthInterface")
    eq("slot: none", build(new_element("Slots", "Card, Any"), true), "Card, Any")
    eq("slot: no list", build(new_element(), true), nil)
    local shared = new_element("Slots", ONE)
    build(shared, true)
    eq("slot: the next human on the same element gets it too", build(shared, true), ONE .. ", HealthInterface")
    eq("slot: and the element is still put back", left, ONE)
    local broken = { GetAttributeString = function() error("boom") end }
    local ok = pcall(slot_patch.callback, nil, { element = broken, character = { IsHuman = true } })
    check("slot: a Lua error stays inside the patch", ok)
end

-- Loading: equipping on the game's worker thread deadlocks with the main thread, so it waits for the round.
do
    enum_mode, allowed_mode, slot_types_mode = "number", "table", "table"
    reset_stubs()
    load_hiss()
    local callback = patches["HISS.putInOneHealthSlot"].callback
    local think = hooks["think/HISS.equipAfterLoad"]
    check("load: a think hook is registered", think ~= nil)
    Game.RoundStarted = false
    local owner = new_character("owner")
    local inventory = new_inventory(owner)
    local first, second = eyes(), genesplicer()
    local ptable = new_ptable(first, FIRST_HI, nil)
    callback(inventory, ptable)
    callback(inventory, new_ptable(second, SECOND_HI, nil))
    eq("load: placed at once", slots_holding(inventory, first), "18")
    eq("load: the second too", slots_holding(inventory, second), "23")
    eq("load: the original is skipped", ptable.PreventExecution, true)
    think()
    eq("load: not equipped while loading", #first.equips + #second.equips, 0)
    Game.RoundStarted = true
    think()
    eq("load: first equipped once the round runs", #first.equips, 1)
    eq("load: second equipped once the round runs", #second.equips, 1)
    eq("load: equipped on the owner", first.equips[1] and first.equips[1].character, owner)
    eq("load: equip effects stay off", first.equips[1] and first.equips[1].disable_equip_effects, true)
    think()
    eq("load: equipped only once", #first.equips, 1)

    local function load_then(change)
        Game.RoundStarted = false
        local item, holder = eyes(), new_character("holder")
        local inv = new_inventory(holder)
        callback(inv, new_ptable(item, SECOND_HI, nil))
        change(item, inv, holder)
        Game.RoundStarted = true
        think()
        return #item.equips
    end
    eq("load: unchanged item is equipped", load_then(function() end), 1)
    eq("load: removed item is not equipped", load_then(function(item) item.Removed = true end), 0)
    eq("load: removed owner is skipped", load_then(function(_, _, holder) holder.Removed = true end), 0)
    eq("load: moved item is not equipped", load_then(function(_, inv) inv.slots[SECOND_HI] = nil end), 0)
    eq("load: replaced item is not equipped",
        load_then(function(_, inv) inv.slots[SECOND_HI] = genesplicer() end), 0)
    eq("load: nothing logged", #log_lines, 0)

    -- One item that cannot be checked and one that cannot be equipped do not stop the next one.
    Game.RoundStarted = false
    local unchecked, unequippable, good = eyes(), eyes(), eyes()
    local bad_inventory = new_inventory(new_character("a"))
    callback(bad_inventory, new_ptable(unchecked, SECOND_HI, nil))
    bad_inventory.GetItemAt = function() error("boom") end
    unequippable.Equip = function() error("equip failed") end
    callback(new_inventory(new_character("b")), new_ptable(unequippable, SECOND_HI, nil))
    callback(new_inventory(new_character("c")), new_ptable(good, SECOND_HI, new_character("u")))
    Game.RoundStarted = true
    check("load: errors stay inside the hook", pcall(think))
    eq("load: unchecked item is not equipped", #unchecked.equips, 0)
    eq("load: the next item is still equipped", #good.equips, 1)
    eq("load: equip effects on with a user", good.equips[1] and good.equips[1].disable_equip_effects, false)
    eq("load: both errors logged", #log_lines, 2)
    check("load: the failed check is named", (log_lines[1] or ""):find("could not check", 1, true) ~= nil, log_lines[1])
    check("load: the failed equip is named", (log_lines[2] or ""):find("could not equip", 1, true) ~= nil, log_lines[2])

    -- An unreadable round state leaves the whole job to the game: nothing placed, the original runs.
    local real_game = Game
    Game = setmetatable({}, { __index = function() error("no game") end })
    local inv, untouched = new_inventory(new_character("d")), new_ptable(eyes(), SECOND_HI, nil)
    callback(inv, untouched)
    Game = real_game
    eq("load: unreadable round state places nothing", #inv.puts, 0)
    eq("load: unreadable round state runs the original", untouched.PreventExecution, nil)
end

print = real_print
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then
    os.exit(1)
end
