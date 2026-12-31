-- The Skyriding page in the /ccm window, under More (retail only; Squirt,
-- 1 Jan 2027): one tick to turn the bar on, its size and spacing, Move the
-- bar, a preview of it in your order (drag an icon onto another to swap
-- them) and every Skyriding ability you know, ticked to be on the bar.
-- Skyriding.lua does the work.
local _, ns = ...
local T = ns.Theme

local LABEL = 80 -- room for a slider's label before its track
local SLIDER = 280 -- each slider's width
local TRAY = 40 -- each preview icon
local TRAY_GAP = 6
local COLUMN = 240 -- the abilities' columns
local ROW = 30

function ns.BuildSkyridingPage(window, page, width)
    local S = ns.Skyriding
    local function Changed()
        S:Changed()
        page:Refresh()
    end
    local title = T:Heading(page, "Skyriding")
    title:SetPoint("TOPLEFT", 16, -16)
    local about = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    about:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    about:SetWidth(width - 32)
    about:SetJustifyH("LEFT")
    about:SetText("A bar of your Skyriding abilities that shows only while you're on a Skyriding mount.")

    local on = T:Check(page, "Show the Skyriding bar", function(self)
        ns.Set("skyriding", self:GetChecked())
        Changed()
    end)
    on:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -16)
    window:Hint(on, "Shows your Skyriding abilities, with their cooldowns and charges, while you're on a Skyriding mount.")
    page.on = on

    local size = T:Slider(page, "Size", ns.SKY_SIZE, 2, SLIDER, function(value)
        ns.Set("skyridingSize", value)
        S:Apply()
    end, LABEL)
    size:SetPoint("TOPLEFT", on, "BOTTOMLEFT", 0, -16)
    window:Hint(size, "How big the bar's icons are.")
    page.size = size

    local spacing = T:Slider(page, "Spacing", ns.SKY_SPACING, 1, SLIDER, function(value)
        ns.Set("skyridingSpacing", value)
        S:Apply()
    end, LABEL)
    spacing:SetPoint("TOPLEFT", size, "BOTTOMLEFT", 0, -10)
    window:Hint(spacing, "The room between the bar's icons.")
    page.spacing = spacing

    local move = T:Button(page, "Move the bar", 120, 20)
    move:SetPoint("LEFT", size, "RIGHT", 24, 0)
    move:SetScript("OnClick", function()
        local holder = _G.FECMSkyriding
        S:Move(not (holder and holder.moving))
        page:Refresh()
    end)
    window:Hint(move, "Shows the bar so you can drag it where you want it, and scroll over it to resize. Right-click it to finish.")
    page.move = move

    -- Your bar: its icons in order. Drag one onto another to swap them.
    local trayHeading = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    trayHeading:SetPoint("TOPLEFT", spacing, "BOTTOMLEFT", 0, -22)
    trayHeading:SetText("YOUR BAR")
    local trayNote = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    trayNote:SetPoint("LEFT", trayHeading, "RIGHT", 10, 0)
    trayNote:SetText("Drag an icon onto another to swap them.")
    local tray = CreateFrame("Frame", nil, page, "BackdropTemplate")
    tray:SetPoint("TOPLEFT", trayHeading, "BOTTOMLEFT", 0, -8)
    tray:SetSize(width - 32, TRAY + 16)
    T:Flat(tray, T.FIELD, T.CONTROL_BORDER)
    page.tray = tray
    local reset = T:Button(page, "Default order", 110, 20)
    reset:SetPoint("BOTTOMRIGHT", tray, "TOPRIGHT", 0, 4)
    reset:SetScript("OnClick", function()
        ns.SetSkySpells(nil)
        Changed()
        window:Say("The Skyriding bar has every ability you know again, in your spellbook's order.")
    end)
    window:Hint(reset, "Every Skyriding ability you know, in your spellbook's order.")
    page.icons = {}

    -- The order as it is now, as a list to change and save.
    local function Order()
        local list = {}
        for i, id in ipairs(S:Spells()) do list[i] = id end
        return list
    end
    local function Dropped(from)
        for to, other in ipairs(page.icons) do
            if other:IsShown() and other ~= from and other:IsMouseOver() then
                local list = Order()
                local a, b = from.index, to
                if list[a] and list[b] then
                    list[a], list[b] = list[b], list[a]
                    ns.SetSkySpells(list)
                    Changed()
                end
                return
            end
        end
    end
    local function TrayIcon(i)
        local icon = page.icons[i]
        if icon then return icon end
        icon = CreateFrame("Button", nil, tray)
        icon:SetSize(TRAY, TRAY)
        icon:SetPoint("LEFT", tray, "LEFT", 8 + (i - 1) * (TRAY + TRAY_GAP), 0)
        icon.art = icon:CreateTexture(nil, "ARTWORK")
        icon.art:SetAllPoints()
        ns.Style:Zoom(icon.art)
        icon.index = i
        icon:RegisterForDrag("LeftButton")
        icon:SetScript("OnDragStart", function(self) self:SetAlpha(.4) end)
        icon:SetScript("OnDragStop", function(self)
            self:SetAlpha(1)
            Dropped(self)
        end)
        window:Hint(icon, function()
            local name = icon.spellID and C_Spell.GetSpellName(icon.spellID) or ""
            return name .. ": drag it onto another icon to swap them."
        end)
        page.icons[i] = icon
        return icon
    end
    local empty = T:Text(tray, "GameFontHighlightSmall", T.MUTED)
    empty:SetPoint("LEFT", 10, 0)
    empty:SetText("Tick abilities below to put them on the bar.")
    page.empty = empty

    -- Every Skyriding ability you know: ticked ones are on the bar.
    local listHeading = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    listHeading:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", 0, -18)
    listHeading:SetText("SKYRIDING ABILITIES")
    page.rows = {}
    local function Row(i)
        local row = page.rows[i]
        if row then return row end
        row = {}
        local column, line = (i - 1) % 3, math.floor((i - 1) / 3)
        row.icon = page:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(24, 24)
        row.icon:SetPoint("TOPLEFT", listHeading, "BOTTOMLEFT", column * COLUMN, -(10 + line * ROW))
        ns.Style:Zoom(row.icon)
        row.tick = T:Check(page, " ", function(self)
            local list, id = Order(), row.spellID
            local at
            for n, have in ipairs(list) do
                if have == id then at = n end
            end
            if self:GetChecked() and not at then
                list[#list + 1] = id
            elseif not self:GetChecked() and at then
                table.remove(list, at)
            end
            ns.SetSkySpells(list)
            Changed()
        end)
        row.tick:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        page.rows[i] = row
        return row
    end
    page.none = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    page.none:SetPoint("TOPLEFT", listHeading, "BOTTOMLEFT", 0, -10)
    page.none:SetText("You don't know any Skyriding abilities yet.")
    ns.RefreshSkyPage = function() if page:IsShown() then page:Refresh() end end

    function page:Refresh()
        self.on:SetChecked(ns.Get("skyriding") == true)
        self.size:Set(ns.Get("skyridingSize"))
        self.spacing:Set(ns.Get("skyridingSpacing"))
        local holder = _G.FECMSkyriding
        move:SetText(holder and holder.moving and "Done" or "Move the bar")
        if holder then holder.moveButton = move end
        local spells, on = S:Spells(), {}
        for i, id in ipairs(spells) do
            on[id] = true
            local icon = TrayIcon(i)
            icon.spellID = id
            icon.art:SetTexture(C_Spell.GetSpellTexture(id))
            icon:Show()
        end
        for i = #spells + 1, #self.icons do self.icons[i]:Hide() end
        self.empty:SetShown(#spells == 0)
        local known = S:Known()
        for i, id in ipairs(known) do
            local row = Row(i)
            row.spellID = id
            row.icon:SetTexture(C_Spell.GetSpellTexture(id))
            row.tick.text:SetText(C_Spell.GetSpellName(id) or "")
            row.tick:SetSize(18 + (row.tick.text:GetStringWidth() or 0), 16)
            row.tick:SetChecked(on[id] == true)
            row.icon:Show()
            row.tick:Show()
        end
        for i = #known + 1, #self.rows do
            self.rows[i].icon:Hide()
            self.rows[i].tick:Hide()
        end
        self.none:SetShown(#known == 0)
    end
end
