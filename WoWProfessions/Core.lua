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

-- ---------------------------------------------------------------- waypoints
-- list = { {m = uiMapID, x = 0-100, y = 0-100, name = "NPC"}, ... }
-- Uses TomTom when installed, otherwise the built-in map pin where the client
-- has one, otherwise just prints the coordinates.
function ns.SetWaypoints(list)
    for i, w in ipairs(list) do
        local where = ("%s (%.1f, %.1f)"):format(w.name, w.x, w.y)
        if TomTom and TomTom.AddWaypoint then
            TomTom:AddWaypoint(w.m, w.x / 100, w.y / 100, {
                title = w.name, from = "WoW-Professions Guides", persistent = false,
            })
            ns.Print("TomTom waypoint set: " .. where)
        elseif i == 1 and C_Map and C_Map.SetUserWaypoint and UiMapPoint
            and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(w.m)) then
            C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(w.m, w.x / 100, w.y / 100))
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                C_SuperTrack.SetSuperTrackedUserWaypoint(true)
            end
            ns.Print("Map pin set: " .. where)
        else
            ns.Print(where .. " - install the TomTom addon to get a waypoint arrow.")
        end
    end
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
    elseif msg == "minimap" then
        ns.db.minimap.hide = not ns.db.minimap.hide
        ns.UpdateMinimapButton()
        ns.Print("minimap button " .. (ns.db.minimap.hide and "hidden" or "shown") .. ".")
    elseif msg == "auto" then
        ns.db.autoOpen = ns.db.autoOpen == false
        ns.Print("opening the guide with the profession window is now "
            .. (ns.db.autoOpen and "on" or "off") .. ".")
    elseif msg == "help" or msg == "?" then
        ns.Print("/wowprof - open or close the guide")
        ns.Print("/wowprof auto - open the guide together with the profession window (on/off)")
        ns.Print("/wowprof minimap - show or hide the minimap button")
        ns.Print("/wowprof about - game version, data date and credits")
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
    ns.InitMinimap()
    ns.InitSkill()

    local count = 0
    for _, exp in ipairs(ns.GetExpansions()) do count = count + #exp.guides end
    if count == 0 then
        ns.Print(("no guide data bundled for %s (interface %d)."):format(ns.flavorLabel, ns.interface))
    else
        ns.Print(("%d guides for %s. Data by %s - type /wowprof"):format(count, ns.flavorLabel, ns.SITE_NAME))
    end
end)
