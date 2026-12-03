-- Detects which game client is running so only the matching guide data is kept.
-- Loaded first; every Data\*.lua file checks ns.flavor and bails out if it is
-- not meant for this client.
local addonName, ns = ...

local version, build, _, interface = GetBuildInfo()
interface = tonumber(interface) or 0

-- Interface number ranges -> flavor key used by the data files.
local flavor, label
if interface >= 60000 then
    flavor, label = "retail", "Retail"
elseif interface >= 50000 then
    flavor, label = "mists", "Mists of Pandaria Classic"
elseif interface >= 40000 then
    flavor, label = "cata", "Cataclysm Classic"
elseif interface >= 30000 then
    flavor, label = "wrath", "Wrath of the Lich King Classic"
elseif interface >= 20000 then
    flavor, label = "tbc", "Burning Crusade Classic"
elseif interface >= 16000 then
    flavor, label = "forever", "WoW Forever"
else
    flavor, label = "vanilla", "Classic Era"
end

ns.addonName = addonName
ns.flavor = flavor
ns.flavorLabel = label
ns.gameVersion = version or "?"
ns.interface = interface

-- Wowhead keeps one database per game version, under these URL prefixes.
local WOWHEAD_PATH = {
    retail = "", mists = "mop-classic/", cata = "cata/", wrath = "wotlk/",
    tbc = "tbc/", forever = "forever/", vanilla = "classic/",
}

-- Link to the Wowhead page of an item ("i") or spell ("s") for this client.
function ns.WowheadURL(kind, id)
    return ("https://www.wowhead.com/%s%s=%d"):format(
        WOWHEAD_PATH[flavor] or "", kind == "s" and "spell" or "item", id)
end

ns.TITLE = "Profession Leveling Companion"
ns.SITE_NAME = "WoW-Professions.com"
ns.SITE_URL = "https://www.wow-professions.com"
ns.ATTRIBUTION = "All guide data is from WoW-Professions.com and belongs to its author. "
    .. "This addon is only a conduit to that information and claims none of it."
