-- Optional: vendor locations from the QuestieDB addon.
--
-- Nothing from Questie is bundled here. If the player has QuestieDB installed
-- (it ships with current Questie on the Classic clients), recipe lines that the
-- site does not link to an NPC page ask QuestieDB, at the moment they are
-- shown, which vendors sell the recipe item and where they stand. Without
-- QuestieDB this file does nothing and those lines simply have no waypoint.
--
-- Uses QuestieDB's documented public API (global LibQuestieDB):
--   Item.Get(itemId, "vendors")  -> { npcId, ... } or nil
--   Npc.Get(npcId, "name" | "spawns" | "friendlyToFaction")
--   Support.Get("ZoneDB").private.areaIdToUiMapId  -> Lua source of an areaId -> uiMapId table
local _, ns = ...

local MAX_WAYPOINTS = 5
local cache = {}        -- itemId -> waypoint list, or false when there is none
local areaToMap         -- areaId -> uiMapId, built on first use

local function Lib()
    local lib = LibQuestieDB
    if type(lib) ~= "table" or type(lib.Item) ~= "table" or type(lib.Npc) ~= "table" then return nil end
    if lib.RequireContract then
        local ok, pass = pcall(lib.RequireContract, 1)
        if not ok or not pass then return nil end
    end
    return lib
end

-- QuestieDB ships the zone tables as Lua source strings ("return { ... }").
local function Decode(value)
    if type(value) == "table" then return value end
    if type(value) ~= "string" or not loadstring then return nil end
    local chunk = loadstring(value)
    local ok, result = pcall(chunk or error)
    return ok and type(result) == "table" and result or nil
end

local function AreaToMap(lib, areaId)
    if not areaToMap then
        areaToMap = {}
        local ok, zone = pcall(function() return lib.Support.Get("ZoneDB") end)
        local private = ok and type(zone) == "table" and zone.private
        if type(private) == "table" then
            for _, key in ipairs({ "areaIdToUiMapId", "areaIdToUiMapIdOverride" }) do
                for area, map in pairs(Decode(private[key]) or {}) do areaToMap[area] = map end
            end
        end
    end
    local map = areaToMap[areaId]
    return type(map) == "number" and map > 0 and map or nil
end

local function Get(entity, id, key)
    local ok, value = pcall(entity.Get, id, key)
    return ok and value or nil
end

local function Lookup(lib, itemId)
    local vendors = Get(lib.Item, itemId, "vendors")
    if type(vendors) ~= "table" then return nil end
    local side = UnitFactionGroup and UnitFactionGroup("player")  -- "Alliance" / "Horde"
    side = side and side:sub(1, 1)
    local list = {}
    for _, npcId in ipairs(vendors) do
        local friendly = Get(lib.Npc, npcId, "friendlyToFaction")   -- "A", "H", "AH" or nil
        local usable = type(friendly) ~= "string" or not side or friendly:find(side, 1, true)
        local spawns = usable and Get(lib.Npc, npcId, "spawns")
        if type(spawns) == "table" then
            for areaId, coords in pairs(spawns) do
                local c, map = type(coords) == "table" and coords[1], AreaToMap(lib, areaId)
                if map and type(c) == "table" and (c[1] or 0) > 0 and (c[2] or 0) > 0 then
                    list[#list + 1] = {
                        m = map, x = c[1], y = c[2],
                        name = Get(lib.Npc, npcId, "name") or ("NPC " .. npcId),
                    }
                    break -- one waypoint per vendor
                end
            end
        end
    end
    return #list > 0 and list or nil
end

-- Keep the list short: vendors the guide line names, else those on the
-- player's current map, else the first few.
local function Narrow(list, src)
    local function Filter(test)
        local out = {}
        for _, w in ipairs(list) do
            if test(w) then out[#out + 1] = w end
        end
        return #out > 0 and out or nil
    end
    local named = src and Filter(function(w) return src:find(w.name, 1, true) end)
    if named then return named end
    if #list <= MAX_WAYPOINTS then return list end
    local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local near = here and Filter(function(w) return w.m == here end)
    if near and #near <= MAX_WAYPOINTS then return near end
    local out = {}
    for i = 1, MAX_WAYPOINTS do out[i] = (near or list)[i] end
    return out
end

-- entry: a recipe line from the guide data ({ t = "i", id = itemId, src = "..." }).
-- Returns a waypoint list ({ m, x, y, name }, ..., questie = true) or nil.
function ns.QuestieWaypoints(entry)
    if entry.t ~= "i" then return nil end
    local lib = Lib()
    if not lib then return nil end
    local list = cache[entry.id]
    if list == nil then
        local ok, result = pcall(Lookup, lib, entry.id)
        list = ok and result or false
        cache[entry.id] = list
    end
    if not list then return nil end
    local way = Narrow(list, entry.src)
    way.questie = true
    return way
end
