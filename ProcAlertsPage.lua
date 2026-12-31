-- The Proc alerts page in the /ccm window, under More (Squirt, 23 Dec 2026,
-- his list of procs by class): turn the alerts on, tick your class's procs,
-- pick their size and the sound, and move them where you want them
-- (ProcAlerts.lua). Nothing is ticked until you tick it.
local _, ns = ...
local T = ns.Theme

local ROW = 40 -- between the procs' rows
local COLUMN = 200 -- between the procs' three columns
local ICON = 32 -- a proc's picture, before its tick
local DEBUFF_COLUMN = 150 -- between the four debuff types, in one row

local function Apply()
    if ns.ProcAlerts then ns.ProcAlerts:Apply() end
end

local LookPanel -- (below)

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

-- Choose a look (Squirt, 28 Dec 2026: "add with a live preview"): every
-- Shield arc look in a tile, each playing a shield taking hits, breaking and
-- coming back, in the colour picked. Click one to use it. Made the first time
-- it's opened, over the window, and gone with the page.
local LOOK_COLUMNS, TILE_W, TILE_H, TILE_GAP, NAME_H = 5, 114, 96, 4, 18
local DEMO = { 1, .8, .62, .45, .3, .15, 0, 0 } -- the shield, step by step, then gone a moment
local DEMO_FULL, DEMO_STEP = 300, .8
LookPanel = function(window, page)
    if page.lookPanel then return page.lookPanel end
    local A = ns.ShieldArc
    local keys = ns.SHIELD_STYLE_KEYS
    local rows = math.ceil(#keys / LOOK_COLUMNS)
    local panel = CreateFrame("Frame", nil, window, "BackdropTemplate")
    panel:SetSize(12 + LOOK_COLUMNS * (TILE_W + TILE_GAP) - TILE_GAP + 12, 44 + rows * (TILE_H + TILE_GAP) + 8)
    panel:SetPoint("CENTER", page, "CENTER", 0, 0)
    panel:SetFrameLevel(window:GetFrameLevel() + 68)
    panel:EnableMouse(true)
    T:Flat(panel, T.BG, T.BORDER)
    local title = T:Heading(panel, "Choose a look")
    title:SetPoint("TOPLEFT", 12, -12)
    local done = T:Button(panel, "Done", 80, 20)
    done:SetPoint("TOPRIGHT", -12, -10)
    done:SetScript("OnClick", function() panel:Hide() end)
    panel.tiles = {}
    for i, key in ipairs(keys) do
        local tile = CreateFrame("Button", nil, panel, "BackdropTemplate")
        tile:SetSize(TILE_W, TILE_H)
        tile:SetPoint("TOPLEFT", 12 + ((i - 1) % LOOK_COLUMNS) * (TILE_W + TILE_GAP), -(44 + math.floor((i - 1) / LOOK_COLUMNS) * (TILE_H + TILE_GAP)))
        T:Flat(tile, T.FIELD, T.CONTROL_BORDER)
        local area = CreateFrame("Frame", nil, tile)
        area:SetPoint("TOPLEFT", 2, -2)
        area:SetPoint("BOTTOMRIGHT", -2, NAME_H)
        area:SetClipsChildren(true)
        area:EnableMouse(false)
        tile.view = A:View(area)
        -- The look fitted into the tile, its number's room counted in.
        local x0, y0, x1, y1 = A:Bounds(key)
        local spot = A.LOOKS[key].text
        if not spot[2] then y0, y1 = math.min(y0, spot[5] - 12), math.max(y1, spot[5] + 12) end
        local size = math.min((TILE_W - 10) / (x1 - x0), (TILE_H - NAME_H - 10) / (y1 - y0))
        tile.size, tile.ox, tile.oy = size, -(x0 + x1) / 2 * size, -(y0 + y1) / 2 * size
        A:Lay(tile.view, key, tile.size, tile.ox, tile.oy)
        tile.name = T:Text(tile, "GameFontHighlightSmall")
        tile.name:SetPoint("BOTTOM", 0, 4)
        tile.name:SetText(ns.SHIELD_STYLE_NAMES[key] or key)
        tile.key = key
        tile:SetScript("OnClick", function()
            ns.Set("shieldArcStyle", key)
            A:Apply()
            page:Refresh()
        end)
        window:Hint(tile, (ns.SHIELD_STYLE_NAMES[key] or key) .. ". Click to use it.")
        panel.tiles[key] = tile
        panel.tiles[i] = tile
    end
    -- The picked one edged in the accent; every look in the colour picked.
    function panel:Refresh()
        local accent, colour = T:Accent(), A:ColourKey()
        for _, tile in ipairs(self.tiles) do
            local picked = tile.key == (ns.Get("shieldArcStyle") or "one")
            local edge = picked and accent or T.CONTROL_BORDER
            tile:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
            if tile.view.theme ~= colour then A:Lay(tile.view, tile.key, tile.size, tile.ox, tile.oy, colour) end
            A:Ghosts(tile.view, ns.Get("shieldArcGhost") == true)
            A:Paint(tile.view, colour)
        end
    end
    -- Each tile a few steps apart, so they don't all move at once.
    local step, wait = 0, 0
    local function Play()
        for i, tile in ipairs(panel.tiles) do
            local value = math.floor(DEMO_FULL * DEMO[(step + i) % #DEMO + 1] + .5)
            A:Feed(tile.view, value, DEMO_FULL, true, value > 0 and tostring(value) or "")
        end
    end
    panel:SetScript("OnUpdate", function(_, elapsed)
        wait = wait + elapsed
        if wait < DEMO_STEP then return end
        wait = 0
        step = step + 1
        Play()
    end)
    panel:SetScript("OnShow", function(self)
        self:Refresh()
        Play()
    end)
    panel:Hide()
    page.lookPanel = panel
    return panel
end

function ns.BuildProcAlertsPage(window, page, width)
    local title = T:Heading(page, "Proc alerts")
    title:SetPoint("TOPLEFT", 16, -16)
    local about = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    about:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    about:SetWidth(width - 32)
    about:SetJustifyH("LEFT")
    about:SetText("A big icon near your character while a proc is up, with its time and a sound.")

    -- Each character its own (armrule, CurseForge, 31 Dec 2026): on the
    -- title's row, clear of the line under it. Off unless ticked (Core.lua
    -- ns.SetProcPerProfile).
    -- Unticking asks first (Squirt, 31 Dec 2026): the other characters' own
    -- proc alerts go, and this character's become everyone's.
    local perChar = T:Check(page, "Each character its own", function(self)
        if not self:GetChecked() and ns.ProcPerProfile() then
            self:SetChecked(true)
            window:Ask("Turn off Each character its own?", "This character's proc alerts become every character's,"
                .. " and the other characters' own are lost.", "Turn off", function()
                window:Say(ns.SetProcPerProfile(false))
                page:Refresh()
            end)
            return
        end
        window:Say(ns.SetProcPerProfile(self:GetChecked()))
        self:SetChecked(ns.ProcPerProfile())
    end)
    perChar:SetPoint("LEFT", title, "LEFT", 220, 0)
    perChar:SetSize(18 + (perChar.text:GetStringWidth() or 0), 16)
    window:Hint(perChar, "Each character keeps its own proc alerts: which are ticked, their size, sound, glow and spots."
        .. " Characters sharing a profile share them.")
    page.perChar = perChar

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

    -- Each proc its own size (Squirt, 29 Dec 2026): off, every alert is Size;
    -- on, scrolling over one in Unlock all (or Move the alerts) sizes just it.
    local each = T:Check(page, "Place and size each icon", function(self)
        ns.Set("procAlertEach", self:GetChecked())
        Apply()
    end)
    each:SetPoint("LEFT", glowLabel, "LEFT", 270, 0)
    each:SetSize(18 + (each.text:GetStringWidth() or 0), 16)
    window:Hint(each, "While moving the alerts, drag a proc to put it anywhere and scroll over it to size just that one. Off, they sit in a row at Size.")
    page.each = each
    ns.RefreshProcPage = function() if page:IsShown() then page:Refresh() end end

    -- Trigger glows (TriggerGlows.lua; a player's idea, Squirt's yes 29 Dec
    -- 2026): a tick and a colour for each trigger, and the action bars too,
    -- in a column of their own right of the alerts' settings, so the page's
    -- rows below keep their room.
    local TG = ns.TriggerGlows
    local triggerHeading = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    triggerHeading:SetPoint("TOPLEFT", on, "TOPLEFT", 450, 0)
    triggerHeading:SetText("TRIGGER GLOWS")
    page.triggerHeading = triggerHeading
    local function Triggered()
        if TG then TG:Apply() end
        page:Refresh()
    end
    page.triggerColours = {}
    local function Trigger(label, setting, colourSetting, trigger, x, note, colourNote)
        local tick = T:Check(page, label, function(self)
            ns.Set(setting, self:GetChecked())
            Triggered()
        end)
        tick:SetPoint("TOPLEFT", triggerHeading, "BOTTOMLEFT", 30, x)
        tick:SetSize(18 + (tick.text:GetStringWidth() or 0), 16)
        window:Hint(tick, note)
        local choice = ns.ColourChoice(window, page, 20, ns.SettingChoice(colourSetting, {
            keys = ns.GLOW_COLOUR_KEYS,
            colourOf = function(key) return TG and TG:KeyColour(key) or { 1, .82, 0 } end,
            shown = function() return TG and TG:Colour(trigger) or { 1, .82, 0 } end,
            pick = function(key)
                ns.Set(colourSetting, key)
                Triggered()
            end,
            note = function(key) return (ns.GLOW_COLOUR_NAMES[key] or key) .. " glow." end,
            about = colourNote,
        }, Triggered))
        choice:SetPoint("LEFT", tick, "RIGHT", 8, 0)
        page.triggerColours[#page.triggerColours + 1] = choice
        return tick
    end
    page.triggerInterrupt = Trigger("Interrupt", "triggerInterrupt", "triggerInterruptColour", "interrupt", -10,
        "Your interrupt glows while your target casts something you can interrupt: Kick, Pummel, Shield Bash, Earth Shock, Counterspell, Spell Lock, Silence, Feral Charge.",
        "The interrupt glow's colour. Click for the colours.")
    page.triggerBreak = Trigger("Break free", "triggerBreak", "triggerBreakColour", "breakFree", -36,
        "Will of the Forsaken, Blink and Berserker Rage glow while you're feared, stunned, charmed, asleep or incapacitated.",
        "The break free glow's colour. Click for the colours.")
    page.triggerDispel = Trigger("Dispel", "triggerDispel", "triggerDispelColour", "dispel", -62,
        "Your cures glow while you have a debuff they remove: Remove Curse, Cleanse, Purify, Cure Poison, Abolish Poison, Cure Disease, Abolish Disease, Dispel Magic.",
        "The dispel glow's colour. Click for the colours.")
    local onBars = T:Check(page, "On action bars", function(self)
        ns.Set("triggerActionBars", self:GetChecked())
        Triggered()
    end)
    onBars:SetPoint("TOPLEFT", triggerHeading, "BOTTOMLEFT", 30, -88)
    onBars:SetSize(18 + (onBars.text:GetStringWidth() or 0), 16)
    window:Hint(onBars, "The same glows on the game's action bars, wherever the spell sits.")
    page.triggerBars = onBars
    local test = T:Button(page, "Test", 50, 20)
    test:SetPoint("LEFT", triggerHeading, "LEFT", 120, 0)
    test:SetScript("OnClick", function() if TG then TG:Preview() end end)
    window:Hint(test, "Lights the ticked glows for a few seconds so you can see them.")
    page.triggerTest = test

    local heading = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    heading:SetPoint("TOPLEFT", glowLabel, "BOTTOMLEFT", 0, -22)
    heading:SetText("YOUR PROCS")
    page.heading = heading
    page.none = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    page.none:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -12)
    page.none:SetText("No procs on the list for your class yet.")
    page.rows = {}

    -- Debuffs on you (armrule, CurseForge, 26 Dec 2026): a tick for each
    -- type, every class, in a row of their own under your procs.
    local debuffHeading = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    debuffHeading:SetText("DEBUFFS ON YOU")
    page.debuffHeading = debuffHeading
    page.debuffRows = {}
    local P = ns.ProcAlerts
    for i, debuff in ipairs(P and P.DEBUFFS or {}) do
        local row = Row(page)
        row.proc = debuff.name
        row.icon:SetPoint("TOPLEFT", debuffHeading, "BOTTOMLEFT", (i - 1) * DEBUFF_COLUMN, -10)
        row.tick.text:SetText(debuff.name)
        row.tick:SetSize(18 + (row.tick.text:GetStringWidth() or 0), 16)
        window:Hint(row.tick, "An alert while you have a " .. debuff.debuff:lower() .. " debuff, in its colour, in a fight too.")
        page.debuffRows[i] = row
    end

    -- Shield arc (Squirt, 28 Dec 2026): priests and mages only, under the
    -- debuffs (ShieldArc.lua). Placed in Refresh, as the debuffs move.
    local A = ns.ShieldArc
    if A and A:ForMe() then
        local function Lay() A:Apply() end
        local shieldHeading = T:Text(page, "GameFontHighlightSmall", T.MUTED)
        shieldHeading:SetText("SHIELD ARC")
        page.shieldHeading = shieldHeading
        local arc = T:Check(page, "Show shield arc", function(self)
            ns.Set("shieldArc", self:GetChecked())
            Lay()
        end)
        arc:SetPoint("TOPLEFT", shieldHeading, "BOTTOMLEFT", 0, -12)
        window:Hint(arc, "A glowing curve by your character showing how much of your shield is left, in a fight too.")
        page.arc = arc
        local amount = T:Check(page, "Show the amount", function(self)
            ns.Set("shieldArcAmount", self:GetChecked())
            Lay()
        end)
        amount:SetPoint("LEFT", arc, "LEFT", 170, 0)
        window:Hint(amount, "Your shield's amount by the curve, gone as it breaks.")
        page.arcAmount = amount
        local ghost = T:Check(page, "Faint outline", function(self)
            ns.Set("shieldArcGhost", self:GetChecked())
            Lay()
            page:Refresh()
        end)
        ghost:SetPoint("LEFT", arc, "LEFT", 320, 0)
        window:Hint(ghost, "A dim outline of the whole look behind it, so you can see how much shield is gone.")
        page.arcGhost = ghost
        local arcMove = T:Button(page, "Move", 80, 20)
        arcMove:SetPoint("LEFT", arc, "LEFT", 470, 0)
        arcMove:SetScript("OnClick", function()
            local frame = _G.FECMShieldArc
            A:Move(not (frame and frame.moving))
            page:Refresh()
        end)
        window:Hint(arcMove, "Shows the curve full so you can drag it where you want it. Right-click it to finish.")
        page.arcMove = arcMove
        -- A row's label and its choices.
        local function Choice(label, x, y, anchor, keys, names, setting, width, gap, notes)
            local text = T:Text(page, "GameFontHighlight")
            text:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
            text:SetText(label)
            local items = {}
            for _, key in ipairs(keys) do items[#items + 1] = { key = key, label = names[key] } end
            local choice = T:Segmented(page, items, width, function(key)
                ns.Set(setting, key)
                Lay()
                page:Refresh()
            end)
            choice:SetPoint("LEFT", text, "LEFT", gap, 0)
            for _, button in ipairs(choice.buttons) do window:Hint(button, notes[button.key]) end
            choice.label = text
            return choice
        end
        -- Look: its name on a button that opens every look, each playing (LookPanel).
        local lookLabel = T:Text(page, "GameFontHighlight")
        lookLabel:SetPoint("TOPLEFT", arc, "BOTTOMLEFT", 0, -16)
        lookLabel:SetText("Look")
        local arcLook = T:Button(page, "", 170, 20)
        arcLook:SetPoint("LEFT", lookLabel, "LEFT", 60, 0)
        arcLook:SetScript("OnClick", function()
            local panel = LookPanel(window, page)
            panel:SetShown(not panel:IsShown())
        end)
        window:Hint(arcLook, "Shows every look playing, so you can pick one.")
        arcLook.label2 = lookLabel
        page.arcLook = arcLook
        page.arcColour = Choice("Theme", 240, 0, lookLabel, A:Themes(), ns.SHIELD_COLOUR_NAMES, "shieldArcColour", 72 * #A:Themes(), 50, {
            gold = "Holy gold.",
            shadow = "Shadowy purple with dark smoke drifting off it.",
            arcane = "Arcane purple with a shimmer. The wings, orb and crest in their arcane pictures.",
            frost = "Icy blue with sparkles. The wings, orb and crest in their frost pictures.",
            fire = "Fiery orange with embers. The wings, orb and crest in their fire pictures.",
        })
        page.arcColour.label:ClearAllPoints()
        page.arcColour.label:SetPoint("LEFT", lookLabel, "LEFT", 240, 0)
        page.arcFull = Choice("Full", 0, -18, lookLabel, ns.SHIELD_FULL_KEYS, ns.SHIELD_FULL_NAMES, "shieldArcFull", 200, 60, {
            shield = "A full curve is your biggest shield, read from its spell before a fight.",
            health = "A full curve is your max health, so a small shield shows a short curve.",
        })
        local arcSize = T:Slider(page, "Size", ns.SHIELD_SIZE, 10, 290, function(value)
            ns.Set("shieldArcSize", value)
            Lay()
        end, 50)
        arcSize:SetPoint("LEFT", page.arcFull.label, "LEFT", 290, 0)
        page.arcSize = arcSize
        -- Priests: Shadow while in Shadowform, whatever colour is picked.
        if A:Class() == "PRIEST" then
            local shadow = T:Check(page, "Shadow in Shadowform", function(self)
                ns.Set("shieldArcShadowform", self:GetChecked())
                Lay()
                page:Refresh()
            end)
            shadow:SetPoint("TOPLEFT", page.arcFull.label, "BOTTOMLEFT", 0, -18)
            window:Hint(shadow, "Turns the look Shadow, smoke and all, while you're in Shadowform.")
            page.arcShadow = shadow
        end
        page:HookScript("OnHide", function() if page.lookPanel then page.lookPanel:Hide() end end)
    end

    function page:Refresh()
        local P = ns.ProcAlerts
        self.on:SetChecked(ns.Get("procAlerts") == true)
        self.perChar:SetChecked(ns.ProcPerProfile())
        self.sound:SetChecked(ns.Get("procAlertSound") == true)
        self.size:Set(ns.Get("procAlertSize"))
        self.each:SetChecked(ns.Get("procAlertEach") == true)
        self.glow:SetSelected(ns.Get("procAlertGlow"))
        self.triggerInterrupt:SetChecked(ns.Get("triggerInterrupt") == true)
        self.triggerBreak:SetChecked(ns.Get("triggerBreak") == true)
        self.triggerDispel:SetChecked(ns.Get("triggerDispel") == true)
        self.triggerBars:SetChecked(ns.Get("triggerActionBars") == true)
        for _, choice in ipairs(self.triggerColours) do choice:Paint() end
        local holder = _G.FECMProcAlerts
        move:SetText(holder and holder.moving and "Done" or "Move the alerts")
        if holder then holder.moveButton = move end
        local list = P and P:List() or {}
        local picks = ns.ProcPicks()
        for i, proc in ipairs(list) do
            local row = self.rows[i] or Row(self)
            self.rows[i] = row
            row.proc = proc.name
            if not row.hinted then -- (its whole name, where the column cuts it short)
                row.hinted = true
                window:Hint(row.tick, function() return row.proc end)
            end
            local column, line = (i - 1) % 3, math.floor((i - 1) / 3)
            row.icon:ClearAllPoints()
            row.icon:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", column * COLUMN, -(10 + line * ROW))
            row.icon:SetTexture(P:Art(proc))
            -- A long name cut short to its column (Squirt, 1 Jan 2027: retail's
            -- "Elemental Blast: Critical Strike" ran into the next one).
            local text = row.tick.text
            text:SetWidth(0)
            text:SetWordWrap(false)
            text:SetText(proc.name)
            local wide = math.min(text:GetStringWidth() or 0, COLUMN - ICON - 32)
            text:SetWidth(wide)
            row.tick:SetSize(18 + wide, 16)
            row.tick:SetChecked(picks[proc.name] == true)
            row.icon:Show()
            row.tick:Show()
        end
        for i = #list + 1, #self.rows do
            self.rows[i].icon:Hide()
            self.rows[i].tick:Hide()
        end
        self.none:SetShown(#list == 0)
        -- Under the last line of procs (or the none line).
        local lines = math.max(1, math.ceil(#list / 3))
        self.debuffHeading:ClearAllPoints()
        self.debuffHeading:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -(10 + lines * ROW + 8))
        for i, row in ipairs(self.debuffRows) do
            row.icon:SetTexture(P and P:Art(P.DEBUFFS[i]) or 134400)
            row.tick:SetChecked(picks[row.proc] == true)
        end
        -- Shield arc, under the debuffs' row.
        if self.shieldHeading then
            self.shieldHeading:ClearAllPoints()
            self.shieldHeading:SetPoint("TOPLEFT", self.debuffHeading, "BOTTOMLEFT", 0, -(10 + ICON + 16))
            self.arc:SetChecked(ns.Get("shieldArc") == true)
            self.arcAmount:SetChecked(ns.Get("shieldArcAmount") == true)
            self.arcLook:SetLabel(ns.SHIELD_STYLE_NAMES[ns.Get("shieldArcStyle")] or ns.SHIELD_STYLE_NAMES.one)
            if self.arcShadow then self.arcShadow:SetChecked(ns.Get("shieldArcShadowform") == true) end
            self.arcGhost:SetChecked(ns.Get("shieldArcGhost") == true)
            if self.lookPanel and self.lookPanel:IsShown() then self.lookPanel:Refresh() end
            self.arcColour:SetSelected(ns.ShieldArc:ThemeKey())
            self.arcFull:SetSelected(ns.Get("shieldArcFull"))
            self.arcSize:Set(ns.Get("shieldArcSize"))
            local frame = _G.FECMShieldArc
            self.arcMove:SetLabel(frame and frame.moving and "Done" or "Move")
            if frame then frame.moveButton = self.arcMove end
        end
    end
end
