local addonName, ns = ...

local PREFIX = "|cff33ccffWoW-Professions|r: "

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end

-- ---------------------------------------------------------------- data access
ns.data = ns.data or { expansions = {}, updated = nil, source = ns.SITE_URL }

function ns.GetExpansions()
    return ns.data.expansions
end

-- The expansion the client is currently on (retail ships guides for every
-- expansion; classic clients only have one).
local function CurrentExpansionLevel()
    if GetServerExpansionLevel then return GetServerExpansionLevel() end
    if GetExpansionLevel then return GetExpansionLevel() end
    return LE_EXPANSION_LEVEL_CURRENT or 0
end

function ns.DefaultExpansionIndex()
    local exps = ns.GetExpansions()
    local level = CurrentExpansionLevel()
    for i, exp in ipairs(exps) do
        if exp.level == level then return i end
    end
    return 1 -- data is sorted newest first
end

-- Days since the bundled data was generated (nil if unknown).
function ns.DataAgeDays()
    local y, m, d = (ns.data.updated or ""):match("^(%d+)-(%d+)-(%d+)$")
    if not y then return nil end
    local t = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
    return math.max(0, math.floor((time() - t) / 86400))
end

-- ---------------------------------------------------------------- game API shims
function ns.ItemName(id, fallback)
    local name
    if C_Item and C_Item.GetItemNameByID then
        name = C_Item.GetItemNameByID(id)
    elseif GetItemInfo then
        name = GetItemInfo(id)
    end
    return name or fallback
end

function ns.SpellName(id, fallback)
    local name
    if C_Spell and C_Spell.GetSpellName then
        name = C_Spell.GetSpellName(id)
    elseif GetSpellInfo then
        name = GetSpellInfo(id)
    end
    return name or fallback
end

function ns.ItemCount(id)
    if C_Item and C_Item.GetItemCount then
        return C_Item.GetItemCount(id, true) or 0
    elseif GetItemCount then
        return GetItemCount(id, true) or 0
    end
    return 0
end

-- ---------------------------------------------------------------- commands
local function About()
    ns.Print(("%s data for %s (game %s, interface %d)."):format(
        ns.SITE_NAME, ns.flavorLabel, ns.gameVersion, ns.interface))
    ns.Print(ns.ATTRIBUTION)
    ns.Print("Full guides: " .. ns.SITE_URL)
    local age = ns.DataAgeDays()
    if ns.data.updated then
        ns.Print(("Data last changed: %s%s."):format(ns.data.updated, age and (" (%d days ago)"):format(age) or ""))
    end
end

SLASH_WOWPROFESSIONS1 = "/wowprof"
SLASH_WOWPROFESSIONS2 = "/wowprofessions"
SLASH_WOWPROFESSIONS3 = "/wprof"
SlashCmdList["WOWPROFESSIONS"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "about" or msg == "credits" then
        About()
    else
        ns.ToggleUI()
    end
end

-- Retail addon-compartment (minimap dropdown) entry, see the .toc.
function WoWProfessions_OnAddonCompartmentClick()
    ns.ToggleUI()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
    if name ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")
    WoWProfessionsDB = WoWProfessionsDB or {}
    ns.db = WoWProfessionsDB

    local count = 0
    for _, exp in ipairs(ns.GetExpansions()) do count = count + #exp.guides end
    if count == 0 then
        ns.Print(("no guide data bundled for %s (interface %d)."):format(ns.flavorLabel, ns.interface))
    else
        ns.Print(("%d guides for %s. Data by %s - type /wowprof"):format(count, ns.flavorLabel, ns.SITE_NAME))
    end
end)
