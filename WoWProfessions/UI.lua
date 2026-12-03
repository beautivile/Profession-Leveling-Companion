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

local function ShowEntryTooltip(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    if e.t == "s" and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(e.id)
    else
        GameTooltip:SetHyperlink((e.t == "s" and "spell:" or "item:") .. e.id)
    end
    GameTooltip:Show()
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
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = row
    end
    return row
end

local function Render()
    local guide = CurrentGuide()
    local width = frame.content:GetWidth()
    local n, y = 0, 0

    local function Add(text, font, indent, entry)
        n = n + 1
        local row = AcquireRow(n)
        row.entry = entry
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

    if not guide then
        Add(("No guide data is bundled for %s."):format(ns.flavorLabel), "GameFontDisable")
    else
        Add(guide.title, "GameFontNormalLarge")
        Add("Source: " .. ns.SITE_NAME .. " - see the link below for the full guide.", "GameFontDisableSmall")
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

        local anySteps = false
        for _, section in ipairs(guide.sections) do
            Add("Skill " .. section.range, "GameFontNormal")
            local lastLabel
            for _, e in ipairs(section.steps) do
                anySteps = true
                if e.label ~= lastLabel then
                    lastLabel = e.label
                    if e.label then Add(e.label, "GameFontNormalSmall", 8) end
                end
                local line = ("%dx |cffffffff%s|r"):format(e.n, EntryName(e))
                if e.sub then line = ("|cffffd040%s|r  "):format(e.sub) .. line end
                if e.mats then line = line .. "  |cff909090- " .. e.mats .. "|r" end
                Add(line, "GameFontHighlight", 12, e)
            end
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
    frame.scroll:SetVerticalScroll(0)

    frame.url:SetText(guide and guide.url or ns.SITE_URL)
    frame.url:SetCursorPosition(0)
end

-- ---------------------------------------------------------------- navigation
local function SelectGuide(index)
    state.guide = index
    local guide = CurrentGuide()
    if ns.db and guide then ns.db.prof = guide.prof end
    for i, b in ipairs(profButtons) do
        if i == index then b:LockHighlight() else b:UnlockHighlight() end
    end
    Render()
end

local function SelectExpansion(index)
    local exps = ns.GetExpansions()
    if #exps == 0 then
        frame.expLabel:SetText(ns.flavorLabel)
        Render()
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
    urlLabel:SetText("Full guide (Ctrl+C to copy):")
    frame.url = CreateFrame("EditBox", "WoWProfessionsUrlBox", frame, "InputBoxTemplate")
    frame.url:SetAutoFocus(false)
    frame.url:SetHeight(20)
    frame.url:SetPoint("LEFT", urlLabel, "RIGHT", 10, 0)
    frame.url:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
    frame.url:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    frame.url:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    frame.url:SetScript("OnTextChanged", function(self, userInput)
        if userInput then -- keep it read-only
            local guide = CurrentGuide()
            self:SetText(guide and guide.url or ns.SITE_URL)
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
        if self:IsShown() then
            local pos = self.scroll:GetVerticalScroll()
            Render()
            self.scroll:SetVerticalScroll(pos)
        end
    end)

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
        Render()
    end
end
