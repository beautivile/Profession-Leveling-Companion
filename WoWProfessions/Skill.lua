-- Reads the player's profession skill and reacts to the profession window:
--   * ns.GetSkill(guide, expansion) -> level, max   (nil when unknown)
--   * opens the matching guide when a profession window opens (optional)
--   * adds a small "Guide" button to the profession window
--
-- Every game version exposes skills differently, so each API is used only when
-- it exists and nothing here is required for the rest of the addon to work.
local _, ns = ...

-- Guide profession name (English, as on the site) -> skill line id.
local SKILL_LINE = {
    ["Alchemy"] = 171, ["Blacksmithing"] = 164, ["Enchanting"] = 333, ["Engineering"] = 202,
    ["Inscription"] = 773, ["Jewelcrafting"] = 755, ["Leatherworking"] = 165, ["Tailoring"] = 197,
    ["Herbalism"] = 182, ["Mining"] = 186, ["Skinning"] = 393, ["Cooking"] = 185,
    ["Fishing"] = 356, ["First Aid"] = 129, ["Archaeology"] = 794, ["Lockpicking"] = 633,
}
local PROF_BY_LINE = {}
for name, id in pairs(SKILL_LINE) do PROF_BY_LINE[id] = name end

-- Retail keeps one skill per expansion; the client names them like this.
local RETAIL_EXPANSIONS = {
    { "midnight", "midnight" }, { "khaz algar", "tww" }, { "dragon isles", "dragonflight" },
    { "shadowlands", "shadowlands" }, { "kul tiran", "bfa" }, { "zandalari", "bfa" },
    { "legion", "legion" }, { "draenor", "draenor" }, { "pandaria", "pandaria" },
    { "cataclysm", "cataclysm" }, { "northrend", "northrend" }, { "outland", "outland" },
    { "classic", "vanilla" },
}

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g end
    return nil
end

-- Localized profession name, for clients that only report skills by name.
local function LocalName(line)
    return C_TradeSkillUI and Safe(C_TradeSkillUI.GetTradeSkillDisplayName, line) or nil
end

local function ProfFromName(name)
    if type(name) ~= "string" then return nil end
    if SKILL_LINE[name] then return name end
    for prof, line in pairs(SKILL_LINE) do
        if LocalName(line) == name then return prof end
    end
    return nil
end

local function ExpansionKey(text)
    text = type(text) == "string" and text:lower() or ""
    for _, pair in ipairs(RETAIL_EXPANSIONS) do
        if text:find(pair[1], 1, true) then return pair[2] end
    end
    return nil
end

-- ---------------------------------------------------------------- retail cache
-- Per-expansion skill is only readable while the profession window is open,
-- so it is remembered per character.
local function CharSkills()
    if not ns.db then return nil end
    local key = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
    ns.db.skills = ns.db.skills or {}
    ns.db.skills[key] = ns.db.skills[key] or {}
    return ns.db.skills[key]
end

local function UpdateRetailCache()
    if ns.flavor ~= "retail" or not C_TradeSkillUI then return end
    local base = Safe(C_TradeSkillUI.GetBaseProfessionInfo)
    local infos = Safe(C_TradeSkillUI.GetChildProfessionInfos)
    local store = CharSkills()
    if type(base) ~= "table" or type(infos) ~= "table" or not store then return end
    local line = base.professionID
    if not PROF_BY_LINE[line] then return end
    store[line] = store[line] or {}
    for _, info in ipairs(infos) do
        local key = ExpansionKey((info.expansionName or "") .. " " .. (info.professionName or ""))
        if key and (info.maxSkillLevel or 0) > 0 then
            store[line][key] = { info.skillLevel or 0, info.maxSkillLevel }
        end
    end
end

-- ---------------------------------------------------------------- skill lookup
-- Returns level, max - or nil when the profession is unknown / not readable.
function ns.GetSkill(guide, exp)
    local line = guide and SKILL_LINE[guide.prof]
    if not line then return nil end

    if ns.flavor == "retail" then
        local store = CharSkills()
        local entry = store and store[line] and exp and store[line][exp.key]
        if entry then return entry[1], entry[2] end
        return nil
    end

    -- Cataclysm / Mists: profession slots
    if GetProfessions and GetProfessionInfo then
        local slots = { Safe(GetProfessions) }
        for i = 1, 6 do
            if slots[i] then
                local _, _, level, max, _, _, skillLine = Safe(GetProfessionInfo, slots[i])
                if skillLine == line then return level, max end
            end
        end
    end

    -- Classic Era / TBC / Wrath / Forever: the skills list, matched by name
    if GetNumSkillLines and GetSkillLineInfo then
        local localName = LocalName(line)
        for i = 1, (Safe(GetNumSkillLines) or 0) do
            local name, isHeader, _, rank, _, _, max = Safe(GetSkillLineInfo, i)
            if name and not isHeader and (name == guide.prof or name == localName) then
                return rank, max
            end
        end
    end
    return nil
end

-- True when the addon knows how to read this profession's skill at all.
function ns.CanFollow(guide)
    return guide and SKILL_LINE[guide.prof] ~= nil
end

-- ---------------------------------------------------------------- open profession window
-- Which profession (English guide name) and, on retail, which expansion the
-- open profession window is showing.
local function OpenProfession()
    if C_TradeSkillUI then
        local base = Safe(C_TradeSkillUI.GetBaseProfessionInfo)
        if type(base) == "table" and PROF_BY_LINE[base.professionID] then
            local child = Safe(C_TradeSkillUI.GetChildProfessionInfo)
            local key = type(child) == "table"
                and ExpansionKey((child.expansionName or "") .. " " .. (child.professionName or ""))
            return PROF_BY_LINE[base.professionID], key or nil
        end
        local id, name, _, _, _, parent = Safe(C_TradeSkillUI.GetTradeSkillLine)
        local prof = PROF_BY_LINE[parent or 0] or PROF_BY_LINE[id or 0] or ProfFromName(name)
        if prof then return prof end
    end
    local prof = ProfFromName((Safe(GetTradeSkillLine)))
    if prof then return prof end
    return ProfFromName((Safe(GetCraftDisplaySkillLine)))   -- old Enchanting window
end

local buttons = {}
local function AttachButton(parent)
    if not parent or buttons[parent] then return end
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(54, 20)
    if ns.flavor == "vanilla" or ns.flavor == "forever" or ns.flavor == "tbc" or ns.flavor == "wrath" then
        b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -62, -14)   -- old-style window art
    else
        b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -28, -1)    -- title bar, left of the close button
    end
    b:SetText("Guide")
    b:SetScript("OnClick", function()
        local prof, key = OpenProfession()
        if not (prof and ns.ShowGuideFor(prof, key, false, true)) then ns.ToggleUI() end
    end)
    buttons[parent] = b
end

local pending = false   -- window opened, profession not readable yet
local function OnProfessionShown()
    AttachButton(ProfessionsFrame or TradeSkillFrame)
    AttachButton(CraftFrame)
    UpdateRetailCache()
    local prof, key = OpenProfession()
    if not prof then return end
    pending = false
    if ns.db and ns.db.autoOpen ~= false then
        ns.ShowGuideFor(prof, key, true)
    end
end

function ns.InitSkill()
    local f = CreateFrame("Frame")
    -- Not every event exists in every client; registering an unknown one errors.
    for _, event in ipairs({
        "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "CRAFT_SHOW", "CRAFT_CLOSE",
        "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_UPDATE", "CRAFT_UPDATE",
        "SKILL_LINES_CHANGED", "CHAT_MSG_SKILL",
    }) do
        pcall(f.RegisterEvent, f, event)
    end
    f:SetScript("OnEvent", function(_, event)
        if event == "TRADE_SKILL_SHOW" or event == "CRAFT_SHOW" then
            pending = true
            OnProfessionShown()
        elseif event == "TRADE_SKILL_CLOSE" or event == "CRAFT_CLOSE" then
            pending = false
            ns.HideIfAutoOpened()
        else
            if pending then OnProfessionShown() end
            UpdateRetailCache()
            ns.RefreshUI()      -- skill may have gone up
        end
    end)
end
