local addonName, ns = ...

local WIDTH, HEIGHT = 760, 540
local LEFT_W = 170

local frame            -- built on first use
local profButtons = {}
local rows = {}
local state = { exp = 1, guide = 1 }

-- ---------------------------------------------------------------- helpers
local function EntryName(e)
    if e.t == "s" then return ns.SpellName(e.id, e.name) end
    return ns.ItemName(e.id, e.name)
end

-- A private tooltip instead of GameTooltip: the game only attaches the
-- "currently equipped" comparison tooltips to its own GameTooltip/ItemRefTooltip,
-- so hovering a guide line never pops up item comparisons.
local tip
local function Tooltip()
    if not tip then
        tip = CreateFrame("GameTooltip", "WoWProfessionsTooltip", UIParent, "GameTooltipTemplate")
        tip.shoppingTooltips = nil
        tip.supportsItemComparison = false
    end
    return tip
end

local function HideComparison()
    if ShoppingTooltip1 then ShoppingTooltip1:Hide() end
    if ShoppingTooltip2 then ShoppingTooltip2:Hide() end
end

local function ShowEntryTooltip(self)
    local e = self.entry
    if not e then return end
    local t = Tooltip()
    t:SetOwner(self, "ANCHOR_CURSOR")
    if e.t == "s" and t.SetSpellByID then
        t:SetSpellByID(e.id)
    else
        t:SetHyperlink((e.t == "s" and "spell:" or "item:") .. e.id)
    end
    local way = self.way
    if way then
        t:AddLine(" ")
        for _, w in ipairs(way) do
            t:AddLine(("Click: waypoint to %s (%.1f, %.1f)"):format(w.name, w.x, w.y), 0.4, 0.8, 1)
        end
        if way.questie then
            t:AddLine("Vendor location from the QuestieDB addon", 0.6, 0.6, 0.6)
        end
    end
    t:AddLine("Right-click: Wowhead link to copy", 0.6, 0.6, 0.6)
    t:Show()
    HideComparison()
end

local function HideEntryTooltip()
    if tip then tip:Hide() end
end

-- The game cannot open a browser, so links go into the copy box at the bottom.
local function ShowLink(label, url)
    frame.urlLabel:SetText(label)
    frame.urlText = url
    frame.url:SetText(url)
    frame.url:SetCursorPosition(0)
end

local function OnEntryClick(self, button)
    local e = self.entry
    if button == "RightButton" then
        if e then
            ShowLink("Wowhead (Ctrl+C to copy):", ns.WowheadURL(e.t, e.id))
            frame.url:SetFocus()
            frame.url:HighlightText()
        end
    elseif self.way then
        ns.SetWaypoints(self.way)
    end
end

local function CurrentExpansion()
    return ns.GetExpansions()[state.exp]
end

local function CurrentGuide()
    local exp = CurrentExpansion()
    return exp and exp.guides[state.guide]
end

-- ---------------------------------------------------------------- content rows
local function AcquireRow(i)
    local row = rows[i]
    if not row then
        row = CreateFrame("Button", nil, frame.content)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.text:SetPoint("TOPLEFT", 0, -2)
        row.text:SetJustifyH("LEFT")
        row.text:SetJustifyV("TOP")
        row.text:SetWordWrap(true)
        row:SetScript("OnEnter", ShowEntryTooltip)
        row:SetScript("OnLeave", HideEntryTooltip)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", OnEntryClick)
        rows[i] = row
    end
    return row
end

local DIM = "|cff707070"

local function ParseRange(text)
    local lo, hi = (text or ""):match("(%d+)%s*%-%s*(%d+)")
    return tonumber(lo), tonumber(hi)
end

-- follow = scroll to the skill range the player is in (used when a guide is
-- opened); otherwise the scroll position is kept (bag / skill updates).
local function Render(follow)
    local guide = CurrentGuide()
    local width = frame.content:GetWidth()
    local n, y = 0, 0
    local keep = (not follow) and frame.scroll:GetVerticalScroll() or 0
    local skill, skillMax = ns.GetSkill(guide, CurrentExpansion())
    local hereY

    local function Add(text, font, indent, entry)
        n = n + 1
        local row = AcquireRow(n)
        row.entry = entry
        row.way = nil
        row.text:SetFontObject(font or "GameFontHighlight")
        row.text:SetWidth(width - (indent or 0))
        row.text:SetText(text)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame.content, "TOPLEFT", indent or 0, -y)
        local h = math.max(14, row.text:GetStringHeight() or 14) + 4
        row:SetSize(width - (indent or 0), h)
        row:Show()
        y = y + h
    end

    -- "Where do I get this recipe?" lines, as written on the site
    local function AddRecipes(list, indent)
        for _, e in ipairs(list) do
            local text = e.src or (EntryName(e) .. " - see the full guide for where to get it")
            -- location from the site when it links the NPC, else from QuestieDB if installed
            local way = e.way or ns.QuestieWaypoints(e)
            if way then text = text .. "  |cff40c0ff[click for waypoint]|r" end
            Add("|cff66ccffRecipe:|r " .. text, "GameFontHighlightSmall", indent, e)
            rows[n].way = way
        end
    end

    if not guide then
        Add(("No guide data is bundled for %s."):format(ns.flavorLabel), "GameFontDisable")
    else
        Add(guide.title, "GameFontNormalLarge")
        Add("Source: " .. ns.SITE_NAME .. " - see the link below for the full guide.", "GameFontDisableSmall")
        if skill then
            Add(("|cff40ff40Your skill: %d|r%s"):format(skill, skillMax and skillMax > 0
                and (" / %d"):format(skillMax) or ""), "GameFontNormal")
        elseif ns.CanFollow(guide) then
            Add(ns.flavor == "retail"
                and "Open this profession's window once so the guide can follow your skill."
                or "You have not learned this profession on this character.", "GameFontDisableSmall")
        end
        y = y + 6

        if #guide.shopping > 0 then
            Add("Shopping list", "GameFontNormal")
            local lastLabel
            for _, e in ipairs(guide.shopping) do
                if e.label and e.label ~= lastLabel then
                    lastLabel = e.label
                    Add(e.label, "GameFontNormalSmall", 8)
                end
                local line = ("%dx %s"):format(e.n, EntryName(e))
                if e.t == "i" then
                    local have = ns.ItemCount(e.id)
                    local color = have >= e.n and "ff40ff40" or (have > 0 and "ffffd040" or "ff909090")
                    line = line .. ("  |c%s(have %d)|r"):format(color, have)
                end
                if e.note then line = line .. "  |cff909090" .. e.note .. "|r" end
                Add(line, "GameFontHighlight", 12, e)
            end
            y = y + 8
        end

        if guide.recipes and #guide.recipes > 0 then
            Add("Recipes to get", "GameFontNormal")
            AddRecipes(guide.recipes, 12)
            y = y + 8
        end

        local anySteps = false
        for _, section in ipairs(guide.sections) do
            -- where the player's skill sits relative to this range
            local lo, hi = ParseRange(section.range)
            local done = skill and hi and skill >= hi
            local here = skill and lo and hi and skill >= lo and skill < hi
            if here and not hereY then hereY = y end
            if done then
                Add(DIM .. "Skill " .. section.range .. "  (done)|r", "GameFontNormal")
            elseif here then
                Add("|cff40ff40Skill " .. section.range .. "   << you are here|r", "GameFontNormal")
            else
                Add("Skill " .. section.range, "GameFontNormal")
            end
            local lastLabel
            for _, e in ipairs(section.steps) do
                anySteps = true
                if e.label ~= lastLabel then
                    lastLabel = e.label
                    if e.label then Add(e.label, "GameFontNormalSmall", 8) end
                end
                local subLo, subHi = ParseRange(e.sub)
                local stepDone = done or (skill and subHi and skill >= subHi)
                local stepHere = here and subLo and subHi and skill >= subLo and skill < subHi
                local line
                if stepDone then
                    line = DIM .. (e.sub and (e.sub .. "  ") or "") .. ("%dx %s"):format(e.n, EntryName(e))
                        .. (e.mats and ("  - " .. e.mats) or "") .. "|r"
                else
                    line = ("%dx |cffffffff%s|r"):format(e.n, EntryName(e))
                    if e.sub then line = ("|cffffd040%s|r  "):format(e.sub) .. line end
                    if e.mats then line = line .. "  |cff909090- " .. e.mats .. "|r" end
                    if stepHere then line = "|cff40ff40>>|r " .. line end
                end
                Add(line, "GameFontHighlight", 12, e)
            end
            if section.recipes then AddRecipes(section.recipes, 12) end
            if section.refs then
                for _, e in ipairs(section.refs) do
                    Add("|cff909090Mentioned:|r " .. EntryName(e), "GameFontHighlightSmall", 12, e)
                end
            end
            y = y + 4
        end

        y = y + 6
        if not anySteps then
            Add("This guide is mostly routes, zones and maps, which only the website can show.", "GameFontHighlight")
        end
        Add("Explanations, maps, trainer locations and alternatives are in the full guide on "
            .. ns.SITE_NAME .. " (copy the link below).", "GameFontDisable")
    end

    for i = n + 1, #rows do rows[i]:Hide() end
    frame.content:SetHeight(math.max(1, y))
    local maxScroll = math.max(0, y - (frame.scroll:GetHeight() or 0))
    if follow then
        frame.scroll:SetVerticalScroll(math.min(hereY and math.max(0, hereY - 4) or 0, maxScroll))
    else
        frame.scroll:SetVerticalScroll(math.min(keep, maxScroll))
    end

    -- Only reset the link box when another guide is shown, so a bag update
    -- does not wipe a Wowhead link the player is about to copy.
    if frame.linkGuide ~= (guide or false) then
        frame.linkGuide = guide or false
        ShowLink("Full guide (Ctrl+C to copy):", guide and guide.url or ns.SITE_URL)
    end
end

-- ---------------------------------------------------------------- navigation
local function SelectGuide(index)
    state.guide = index
    local guide = CurrentGuide()
    if ns.db and guide then ns.db.prof = guide.prof end
    for i, b in ipairs(profButtons) do
        if i == index then b:LockHighlight() else b:UnlockHighlight() end
    end
    Render(true)
end

local function SelectExpansion(index)
    local exps = ns.GetExpansions()
    if #exps == 0 then
        frame.expLabel:SetText(ns.flavorLabel)
        Render(true)
        return
    end
    state.exp = ((index - 1) % #exps) + 1
    local exp = exps[state.exp]
    if ns.db then ns.db.exp = exp.key end
    frame.expLabel:SetText(exp.name)

    local wanted, pick = ns.db and ns.db.prof, 1
    for i, guide in ipairs(exp.guides) do
        local b = profButtons[i]
        if not b then
            b = CreateFrame("Button", nil, frame.list, "UIPanelButtonTemplate")
            b:SetSize(LEFT_W - 8, 22)
            b:SetPoint("TOPLEFT", 0, -(i - 1) * 23)
            b:SetScript("OnClick", function(self) SelectGuide(self.index) end)
            profButtons[i] = b
        end
        b.index = i
        b:SetText(guide.prof)
        b:Show()
        if guide.prof == wanted then pick = i end
    end
    for i = #exp.guides + 1, #profButtons do profButtons[i]:Hide() end
    frame.list:SetHeight(math.max(1, #exp.guides * 23))
    SelectGuide(pick)
end

-- ---------------------------------------------------------------- frame
local function Build()
    frame = CreateFrame("Frame", "WoWProfessionsFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    tinsert(UISpecialFrames, "WoWProfessionsFrame") -- close with Escape

    local title = frame.TitleText or frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if not frame.TitleText then title:SetPoint("TOP", 0, -6) end
    title:SetText(("WoW-Professions Guides - %s %s"):format(ns.flavorLabel, ns.gameVersion))

    -- expansion selector (only useful on retail, where every expansion has guides)
    local multi = #ns.GetExpansions() > 1
    local prev = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    prev:SetSize(24, 22)
    prev:SetPoint("TOPLEFT", 12, -30)
    prev:SetText("<")
    prev:SetScript("OnClick", function() SelectExpansion(state.exp + 1) end) -- list is newest first
    local nextB = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    nextB:SetSize(24, 22)
    nextB:SetPoint("LEFT", prev, "RIGHT", 2, 0)
    nextB:SetText(">")
    nextB:SetScript("OnClick", function() SelectExpansion(state.exp - 1) end)
    frame.expLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    if multi then
        frame.expLabel:SetPoint("LEFT", nextB, "RIGHT", 8, 0)
    else
        prev:Hide()
        nextB:Hide()
        frame.expLabel:SetPoint("TOPLEFT", 14, -33)
    end

    local stamp = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    stamp:SetPoint("TOPRIGHT", -14, -36)
    stamp:SetText("Data last changed: " .. (ns.data.updated or "unknown"))

    -- profession list (left)
    local listScroll = CreateFrame("ScrollFrame", "WoWProfessionsListScroll", frame, "UIPanelScrollFrameTemplate")
    listScroll:SetPoint("TOPLEFT", 12, -60)
    listScroll:SetPoint("BOTTOMLEFT", 12, 70)
    listScroll:SetWidth(LEFT_W - 4)
    frame.list = CreateFrame("Frame", nil, listScroll)
    frame.list:SetSize(LEFT_W - 8, 1)
    listScroll:SetScrollChild(frame.list)

    -- guide content (right)
    frame.scroll = CreateFrame("ScrollFrame", "WoWProfessionsContentScroll", frame, "UIPanelScrollFrameTemplate")
    frame.scroll:SetPoint("TOPLEFT", LEFT_W + 40, -60)
    frame.scroll:SetPoint("BOTTOMRIGHT", -34, 70)
    frame.content = CreateFrame("Frame", nil, frame.scroll)
    frame.content:SetSize(WIDTH - LEFT_W - 40 - 34 - 6, 1)
    frame.scroll:SetScrollChild(frame.content)

    -- link to the full guide (select + Ctrl-C)
    local urlLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    urlLabel:SetPoint("BOTTOMLEFT", 14, 46)
    urlLabel:SetWidth(170)
    urlLabel:SetJustifyH("LEFT")
    urlLabel:SetText("Full guide (Ctrl+C to copy):")
    frame.urlLabel = urlLabel
    frame.url = CreateFrame("EditBox", "WoWProfessionsUrlBox", frame, "InputBoxTemplate")
    frame.url:SetAutoFocus(false)
    frame.url:SetHeight(20)
    frame.url:SetPoint("LEFT", urlLabel, "RIGHT", 10, 0)
    frame.url:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    frame.url:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    frame.url:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    frame.url:SetScript("OnTextChanged", function(self, userInput)
        if userInput then -- keep it read-only
            self:SetText(frame.urlText or ns.SITE_URL)
            self:HighlightText()
        end
    end)

    -- attribution, always visible
    local credit = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    credit:SetPoint("BOTTOMLEFT", 14, 10)
    credit:SetPoint("BOTTOMRIGHT", -14, 10)
    credit:SetHeight(28)
    credit:SetJustifyH("LEFT")
    credit:SetWordWrap(true)
    credit:SetText("|cffffd040" .. ns.SITE_URL .. "|r  -  " .. ns.ATTRIBUTION)

    -- refresh "have" counts while open
    frame:RegisterEvent("BAG_UPDATE_DELAYED")
    frame:SetScript("OnEvent", function(self)
        if self:IsShown() then Render() end
    end)
    frame:SetScript("OnHide", function(self) self.autoOpened = nil end)

    -- restore last selection, else the client's current expansion
    local start = ns.DefaultExpansionIndex()
    if ns.db and ns.db.exp then
        for i, exp in ipairs(ns.GetExpansions()) do
            if exp.key == ns.db.exp then start = i end
        end
    end
    SelectExpansion(start)
end

function ns.ToggleUI()
    if not frame then
        Build()
        frame:Show()
    elseif frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
        Render(true)
    end
end

-- Re-draw after a skill change, keeping the scroll position.
function ns.RefreshUI()
    if frame and frame:IsShown() then Render() end
end

-- Show the guide for a profession (English name as on the site), optionally in
-- a given expansion. auto = opened by the profession window, so it closes with
-- it; toggle = a second call for the guide already on screen closes it.
-- Returns false when there is no such guide for this game version.
function ns.ShowGuideFor(prof, expKey, auto, toggle)
    local exps = ns.GetExpansions()
    local function Find(index)
        local exp = exps[index]
        if not exp then return nil end
        for g, guide in ipairs(exp.guides) do
            if guide.prof == prof then return g end
        end
    end

    local expIndex
    for i, exp in ipairs(exps) do
        if expKey and exp.key == expKey and Find(i) then expIndex = i end
    end
    if not expIndex then
        local candidates = { frame and state.exp or false, ns.DefaultExpansionIndex() }
        for i = 1, #exps do candidates[#candidates + 1] = i end
        for _, i in ipairs(candidates) do
            if i and Find(i) then expIndex = i break end
        end
    end
    if not expIndex then return false end

    local wasShown = frame and frame:IsShown()
    local same = wasShown and state.exp == expIndex and state.guide == Find(expIndex)
    if same then
        if toggle then frame:Hide() end
        return true
    end
    if not frame then
        if ns.db then ns.db.prof = prof end
        Build()
    end
    if ns.db then ns.db.prof = prof end
    SelectExpansion(expIndex)
    frame:Show()
    if auto and not wasShown then frame.autoOpened = true end
    return true
end

function ns.HideIfAutoOpened()
    if frame and frame.autoOpened and frame:IsShown() then frame:Hide() end
end
