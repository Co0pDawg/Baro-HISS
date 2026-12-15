-- Health Interface Second Slot: gives every human a second health interface slot and lets each one hold its own
-- item.
--
-- The slot: CharacterInventory's constructor sizes itself from the inventory element's Slots list (ParseSlotTypes,
-- called for base(...) and again for the slot types), so a Before patch on the constructor adds a HealthInterface
-- entry to a human's list in memory, whatever Human.xml is active, and an After patch puts the list back. It is added
-- at the end, so the other slots keep their indexes. Clients and the server must all run this: their inventories have
-- to be the same size.
--
-- The item: the game groups inventory slots by type. CharacterInventory.TryPutItem(item, index, ...) refuses an empty
-- HealthInterface slot while the other one holds a different item (CharacterInventory.cs:1925-1940), then hands
-- over to the slot-type overload, which fills EVERY empty slot of the type (CharacterInventory.cs:1818-1828). With
-- two HealthInterface slots, one item would sit in both. This Before patch puts the item in the slot it was
-- dropped on and nowhere else. Every other case keeps the game's own path.
--
-- Runs on clients and the server alike: drag and drop (Inventory.cs:1515), received network state
-- (Inventory.ApplyReceivedState, Inventory.cs:2335), the swap fallback (Inventory.cs:3080) and save loading
-- (Character.cs:9111) all reach the index overload. Re-running this file (cl_reloadlua, reloadlua) replaces the
-- patch by its identifier.

local PATCH_ID = "HISS.putInOneHealthSlot"
local CLASS = "Barotrauma.CharacterInventory"
-- CharacterInventory.TryPutItem(Item item, int index, bool allowSwapping, bool allowCombine, Character user,
-- bool createNetworkEvent, bool ignoreCondition, bool triggerOnInsertedEffects, bool ignoreStuckInHand,
-- bool allowReplacingIntactLimb), CharacterInventory.cs:1887.
local TRY_PUT_ITEM_TYPES = {
    "Barotrauma.Item", "System.Int32", "System.Boolean", "System.Boolean", "Barotrauma.Character",
    "System.Boolean", "System.Boolean", "System.Boolean", "System.Boolean", "System.Boolean",
}
-- InvSlotType.HealthInterface (InvSlotType.cs:18). Enum values can reach Lua as numbers or as userdata (whose text
-- is usually the flag name), so each form is checked, and only the exact value counts (not a mask that contains it).
local HEALTH_INTERFACE_VALUE = 512
local HEALTH_INTERFACE_NAME = "HealthInterface"

local logged = {}

local function log_once(message)
    message = tostring(message)
    if logged[message] then
        return
    end
    logged[message] = true
    print("[HISS] " .. message)
end

local function is_health_interface(slot_type)
    if slot_type == nil then
        return false
    end
    if type(slot_type) == "number" then
        return slot_type == HEALTH_INTERFACE_VALUE
    end
    if tostring(slot_type) == HEALTH_INTERFACE_NAME then
        return true
    end
    -- Userdata whose text is not the bare name: compare with the game's own value, when LuaCs provides it.
    local ok, health_interface = pcall(function()
        return InvSlotType.HealthInterface
    end)
    return ok and health_interface ~= nil and slot_type == health_interface
end

-- SlotTypes is an InvSlotType[]: as a registered array it is userdata indexed from 0; copied to a Lua table it is
-- indexed from 1.
local function slot_type_at(inventory, index)
    local slot_types = inventory.SlotTypes
    if slot_types == nil then
        return nil
    end
    if type(slot_types) == "table" then
        return slot_types[index + 1]
    end
    return slot_types[index]
end

-- Item.AllowedSlots is a HashSet: it reaches Lua as a table or as an iterator.
local function has_health_interface_entry(allowed_slots)
    if allowed_slots == nil then
        return false
    end
    if type(allowed_slots) == "table" then
        for _, slot in pairs(allowed_slots) do
            if is_health_interface(slot) then
                return true
            end
        end
        return false
    end
    for slot in allowed_slots do
        if is_health_interface(slot) then
            return true
        end
    end
    return false
end

-- Equipping during a load --------------------------------------------------------------------------
--
-- Between rounds the game loads the crew's inventories on a worker thread. Equipping a wearable there can load its
-- texture, which waits for the main thread; the main thread runs Lua every frame and waits for the Lua lock this
-- patch holds. Neither can go on and the game freezes. So an item placed before the round runs is equipped on the
-- first frame after that, from "think", which runs on the main thread.

local THINK_ID = "HISS.equipAfterLoad"
local pending = {}

local function equip(item, owner, disable_effects)
    local ok, err = pcall(function()
        item.Equip(owner, disable_effects)
    end)
    if not ok then
        log_once("could not equip the item: " .. tostring(err))
    end
end

local function equip_pending()
    if #pending == 0 or not Game.RoundStarted then
        return
    end
    local entries = pending
    pending = {}
    for _, entry in ipairs(entries) do
        -- An item moved or removed since then was handled by whatever moved it.
        local ok, still_there = pcall(function()
            return not entry.item.Removed and not entry.owner.Removed
                and entry.inventory.GetItemAt(entry.index) == entry.item
        end)
        if ok and still_there then
            equip(entry.item, entry.owner, entry.disable_effects)
        elseif not ok then
            log_once("could not check a loaded item: " .. tostring(still_there))
        end
    end
end

-- Puts the item in the target slot when that slot is an empty HealthInterface slot the item fits. Mirrors the
-- game's own placement (CharacterInventory.cs:1818-1828): PutItem, then Equip (after the load, if one is running).
local function put_in_one_health_slot(inventory, ptable)
    local item = ptable["item"]
    local index = ptable["index"]
    if item == nil or type(index) ~= "number" then
        return
    end
    if index < 0 or index >= inventory.Capacity then
        return
    end
    if not is_health_interface(slot_type_at(inventory, index)) then
        return
    end
    -- An occupied slot keeps the game's swap path.
    if inventory.GetItemAt(index) ~= nil then
        return
    end
    if item.Removed or inventory.Owner == nil then
        return
    end
    if item.IsStuckInHandSlot and not ptable["ignoreStuckInHand"] then
        return
    end
    if not has_health_interface_entry(item.AllowedSlots) then
        return
    end
    if not inventory.CanBePutInSlot(item, index, ptable["ignoreCondition"], ptable["allowReplacingIntactLimb"]) then
        return
    end
    local user = ptable["user"]
    -- Read before anything changes, so an error here still leaves the whole job to the game.
    local round_started = Game.RoundStarted
    -- removeItem true takes the item out of the slot (or inventory) it was in first, so it ends in this slot only.
    inventory.PutItem(item, index, user, true, ptable["createNetworkEvent"], true)
    -- The item is placed: skip the original method, whose fill-every-slot step would put it in the other
    -- HealthInterface slot as well, and report success as it would.
    ptable.ReturnValue = true
    ptable.PreventExecution = true
    if round_started then
        equip(item, inventory.Owner, user == nil)
    else
        pending[#pending + 1] = {
            item = item, inventory = inventory, index = index, owner = inventory.Owner, disable_effects = user == nil,
        }
    end
end

-- A Lua error never breaks the inventory: it is logged once and the game's own method runs.
-- Returns nothing, so the original method's result is never replaced by accident.
local function guarded(instance, ptable)
    local ok, err = pcall(put_in_one_health_slot, instance, ptable)
    if not ok then
        log_once("error, the game's own placement runs instead: " .. tostring(err))
    end
end

-- The second slot ----------------------------------------------------------------------------------

local SLOT_PATCH_ID = "HISS.addSecondHealthSlot"
local RESTORE_PATCH_ID = "HISS.restoreSlotList"
local CONSTRUCTOR_TYPES = { "Barotrauma.ContentXElement", "Barotrauma.Character", "System.Boolean" }

local function count_health_slots(slots)
    local count = 0
    for name in string.gmatch(slots, "[^,]+") do
        if string.match(name, "^%s*(.-)%s*$") == HEALTH_INTERFACE_NAME then
            count = count + 1
        end
    end
    return count
end

-- The list to put back once the constructor has read it. The element belongs to the character prefab, shared by every
-- human until the game reloads content, so the edit must not outlast the constructor (a game with the mod off, or on a
-- server without it, would otherwise still build two slots).
local edited = nil

local function restore_slot_list()
    if edited then
        local last = edited
        edited = nil
        last.element.SetAttributeValue(last.name, last.slots)
    end
end

local function add_second_slot(ptable)
    local character = ptable["character"]
    local element = ptable["element"]
    if character == nil or element == nil or not character.IsHuman then
        return
    end
    local slots = element.GetAttributeString("slots", nil)
    if slots == nil then
        return
    end
    slots = tostring(slots)
    local count = count_health_slots(slots)
    -- Exactly one gets a second. None is left alone, and so is two or more (an active Human.xml with its own).
    if count ~= 1 then
        log_once("a human inventory lists " .. count .. " health interface slots, left as is")
        return
    end
    local wanted = slots .. ", " .. HEALTH_INTERFACE_NAME
    -- GetAttributeString ignores case and SetAttributeValue does not, so write the spelling the XML uses.
    for _, name in ipairs({ "Slots", "slots" }) do
        element.SetAttributeValue(name, wanted)
        if element.GetAttributeString("slots", nil) == wanted then
            edited = { element = element, name = name, slots = slots }
            log_once("added a second health interface slot to the human inventory")
            return
        end
        -- Another spelling is the one in use: remove the attribute just added.
        element.SetAttributeValue(name, nil)
    end
    log_once("could not edit the human's Slots list, no second slot")
end

local ok_slot, slot_err = pcall(function()
    Hook.Patch(SLOT_PATCH_ID, CLASS, ".ctor", CONSTRUCTOR_TYPES, function(_, ptable)
        local ok, err = pcall(add_second_slot, ptable)
        if not ok then
            log_once("error, no second slot: " .. tostring(err))
        end
    end, Hook.HookMethodType.Before)
    Hook.Patch(RESTORE_PATCH_ID, CLASS, ".ctor", CONSTRUCTOR_TYPES, function()
        local ok, err = pcall(restore_slot_list)
        if not ok then
            log_once("could not put the Slots list back: " .. tostring(err))
        end
    end, Hook.HookMethodType.After)
end)
if not ok_slot then
    log_once("the inventory could not be patched, no second slot: " .. tostring(slot_err))
end

-- One item per slot ---------------------------------------------------------------------------------

local ok_access, access_err = pcall(function()
    LuaUserData.MakeMethodAccessible(LuaUserData.RegisterType(CLASS), "PutItem")
end)
if not ok_access then
    log_once("CharacterInventory.PutItem is not accessible, one item will fill both slots: " .. tostring(access_err))
    return
end

Hook.Add("think", THINK_ID, equip_pending)
Hook.Patch(PATCH_ID, CLASS, "TryPutItem", TRY_PUT_ITEM_TYPES, guarded, Hook.HookMethodType.Before)
