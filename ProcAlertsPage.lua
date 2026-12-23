-- The Proc alerts page in the /ccm window, under More (Squirt, 23 Dec 2026,
-- his list of procs by class): turn the alerts on, tick your class's procs,
-- pick their size and the sound, and move them where you want them
-- (ProcAlerts.lua). Nothing is ticked until you tick it.
local _, ns = ...
local T = ns.Theme

local ROW = 40 -- between the procs' rows
local COLUMN = 200 -- between the procs' three columns
local ICON = 32 -- a proc's picture, before its tick

local function Apply()
    if ns.ProcAlerts then ns.ProcAlerts:Apply() end
end

-- One spot in the procs' grid: its picture and its tick. Made as needed and kept.
local function Row(page)
    local row = {}
    row.icon = page:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetTexCoord(.08, .92, .08, .92)
    row.tick = T:Check(page, " ", function(self)
        ns.ProcPicks()[row.proc] = self:GetChecked() and true or nil
        Apply()
    end)
    row.tick:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    return row
end

function ns.BuildProcAlertsPage(window, page, width)
    local title = T:Heading(page, "Proc alerts")
    title:SetPoint("TOPLEFT", 16, -16)
    local about = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    about:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    about:SetWidth(width - 32)
    about:SetJustifyH("LEFT")
    about:SetText("A big icon near your character while a proc is up, with its time and a sound.")

    local on = T:Check(page, "Show proc alerts", function(self)
        ns.Set("procAlerts", self:GetChecked())
        Apply()
        page:Refresh()
    end)
    on:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -16)
    window:Hint(on, "Shows an alert for each proc ticked below while it's up, in a fight too.")
    page.on = on

    local sound = T:Check(page, "Play a sound", function(self)
        ns.Set("procAlertSound", self:GetChecked())
        Apply()
    end)
    sound:SetPoint("LEFT", on, "LEFT", 220, 0)
    window:Hint(sound, "A chime as a proc comes up.")
    page.sound = sound

    local size = T:Slider(page, "Size", ns.PROC_SIZE, 4, 300, function(value)
        ns.Set("procAlertSize", value)
        Apply()
    end, 60)
    size:SetPoint("TOPLEFT", on, "BOTTOMLEFT", 0, -16)
    page.size = size

    -- Move the alerts: shows them to drag with this window out of the way; a
    -- right-click on them finishes and brings the window back here.
    local move = T:Button(page, "Move the alerts", 120, 20)
    move:SetPoint("LEFT", size, "RIGHT", 24, 0)
    move:SetScript("OnClick", function()
        local P = ns.ProcAlerts
        if not P then return end
        local holder = _G.FECMProcAlerts
        P:Move(not (holder and holder.moving))
        page:Refresh()
    end)
    window:Hint(move, "Shows the alerts so you can drag them where you want them. Right-click them to finish.")
    page.move = move

    -- Glow: the game's proc glow round the alerts, a gold edge, or none
    -- (Squirt, 23 Dec 2026: for anyone who wants less of it).
    local glowLabel = T:Text(page, "GameFontHighlight")
    glowLabel:SetPoint("TOPLEFT", size, "BOTTOMLEFT", 0, -18)
    glowLabel:SetText("Glow")
    local items = {}
    for _, key in ipairs(ns.READY_GLOW_KEYS) do items[#items + 1] = { key = key, label = ns.READY_GLOW_NAMES[key] } end
    local glow = T:Segmented(page, items, 200, function(key)
        ns.Set("procAlertGlow", key)
        Apply()
        page:Refresh()
    end)
    glow:SetPoint("LEFT", glowLabel, "LEFT", 60, 0)
    local NOTES = {
        proc = "The game's proc glow round each alert.",
        edge = "A plain gold edge round each alert.",
        off = "No glow round the alerts.",
    }
    for _, button in ipairs(glow.buttons) do window:Hint(button, NOTES[button.key]) end
    glow.label = glowLabel
    page.glow = glow

    local heading = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    heading:SetPoint("TOPLEFT", glowLabel, "BOTTOMLEFT", 0, -22)
    heading:SetText("YOUR PROCS")
    page.heading = heading
    page.none = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    page.none:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -12)
    page.none:SetText("No procs on the list for your class yet.")
    page.rows = {}

    function page:Refresh()
        local P = ns.ProcAlerts
        self.on:SetChecked(ns.Get("procAlerts") == true)
        self.sound:SetChecked(ns.Get("procAlertSound") == true)
        self.size:Set(ns.Get("procAlertSize"))
        self.glow:SetSelected(ns.Get("procAlertGlow"))
        local holder = _G.FECMProcAlerts
        move:SetText(holder and holder.moving and "Done" or "Move the alerts")
        if holder then holder.moveButton = move end
        local list = P and P:List() or {}
        local picks = ns.ProcPicks()
        for i, proc in ipairs(list) do
            local row = self.rows[i] or Row(self)
            self.rows[i] = row
            row.proc = proc.name
            local column, line = (i - 1) % 3, math.floor((i - 1) / 3)
            row.icon:ClearAllPoints()
            row.icon:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", column * COLUMN, -(10 + line * ROW))
            row.icon:SetTexture(P:Art(proc))
            row.tick.text:SetText(proc.name)
            row.tick:SetSize(18 + (row.tick.text:GetStringWidth() or 0), 16)
            row.tick:SetChecked(picks[proc.name] == true)
            row.icon:Show()
            row.tick:Show()
        end
        for i = #list + 1, #self.rows do
            self.rows[i].icon:Hide()
            self.rows[i].tick:Hide()
        end
        self.none:SetShown(#list == 0)
    end
end
