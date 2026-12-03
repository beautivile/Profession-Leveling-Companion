-- Minimap button: left-click opens the guide window, drag moves it around the
-- minimap edge. Written without libraries so the addon has no dependencies.
-- If another addon provides LibDataBroker, the guide is also offered there so
-- bar addons (Titan Panel, Bazooka, ElvUI data texts ...) can show it.
local _, ns = ...

local ICON = "Interface\\Icons\\INV_Misc_Book_09"
local button

local function Place()
    local angle = math.rad(ns.db.minimap.angle or 215)
    local radius = (Minimap:GetWidth() or 140) / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale() or 1
    if not (mx and my and px and py) then return end
    ns.db.minimap.angle = math.deg(math.atan2(py / scale - my, px / scale - mx))
    Place()
end

local function ShowTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("WoW-Professions Guides")
    GameTooltip:AddLine("Click: open or close the guide", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
    GameTooltip:AddLine("Data by " .. ns.SITE_NAME, 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

function ns.UpdateMinimapButton()
    if not button then return end
    if ns.db.minimap.hide then button:Hide() else button:Show() end
end

function ns.InitMinimap()
    ns.db.minimap = ns.db.minimap or {}

    if Minimap then
        button = CreateFrame("Button", "WoWProfessionsMinimapButton", Minimap)
        button:SetSize(31, 31)
        button:SetFrameStrata("MEDIUM")
        button:SetFrameLevel(8)
        button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

        local icon = button:CreateTexture(nil, "BACKGROUND")
        icon:SetSize(20, 20)
        icon:SetPoint("TOPLEFT", 7, -5)
        icon:SetTexture(ICON)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

        local border = button:CreateTexture(nil, "OVERLAY")
        border:SetSize(53, 53)
        border:SetPoint("TOPLEFT")
        border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnClick", function() ns.ToggleUI() end)
        button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", OnDragUpdate) end)
        button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
        button:SetScript("OnEnter", ShowTooltip)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)

        Place()
        ns.UpdateMinimapButton()
    end

    -- Optional: data-broker launcher, only if some other addon ships the library.
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    if ldb then
        pcall(ldb.NewDataObject, ldb, "WoW-Professions Guides", {
            type = "launcher", icon = ICON, text = "Professions",
            OnClick = function() ns.ToggleUI() end,
            OnTooltipShow = function(tt)
                tt:AddLine("WoW-Professions Guides")
                tt:AddLine("Data by " .. ns.SITE_NAME, 0.6, 0.6, 0.6)
            end,
        })
    end
end
