-- Shield arc (Squirt, 28 Dec 2026: "something like a proc ... that shows me
-- on my screen the absorb shield ... curved"): a look by your character
-- showing how much shield you have left, for priests and mages (Power Word:
-- Shield, Ice Barrier, Mana Shield, Fire Ward, Frost Ward). It slides down as
-- hits land and is gone when the shield breaks. Nineteen looks (his Gemini
-- design sheets: the arcs, a ring, charges, wings, an orb, a crest...), picked
-- from live previews (ProcAlertsPage.lua's Choose a look), in four colours,
-- one of them Shadow, with smoke drifting off it.
--
-- The game keeps your shield's amount secret (UnitGetTotalAbsorbs), so it is
-- never compared or worked out here. Every piece of a look is a StatusBar:
-- one that drains has the shield handed to it, its picture cut off past the
-- value, sliding there the game's own way (StatusBarInterpolation); one that
-- only shows while there's a shield (a frame, ticks, the orb's glass) runs 0
-- to 1, so any shield fills it and none empties it. The number is the game's
-- own writer, blank at 0. With no shield every bar is empty: nothing shows.
-- What a full drain means is an open number: your best shield's amount, read
-- from its spell text out of a fight, or your max health.
-- Off until turned on, on the Proc alerts page (ProcAlertsPage.lua).
local _, ns = ...

local S = {}
ns.ShieldArc = S

local DEFAULT_Y = -20 -- round your character, from the middle of the screen
local SHADOWFORM = 28 -- GetShapeshiftFormID's Shadowform (Forms.lua)
local SMOOTH = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
S.CLASSES = { PRIEST = true, MAGE = true }
-- Each class's shields, each by its ranks, lowest first (Forever's SpellName,
-- build 70707). The best known rank of each is read; the biggest is a full drain.
S.SHIELDS = {
    PRIEST = { { 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 } },
    MAGE = {
        { 11426, 13031, 13032, 13033 }, -- Ice Barrier
        { 1463, 8494, 8495, 10191, 10192, 10193 }, -- Mana Shield
        { 543, 8457, 8458, 10223, 10225 }, -- Fire Ward
        { 6143, 8461, 8462, 10177, 28609 }, -- Frost Ward
    },
}
-- Retail's (audit 31 Dec 2026): Power Word: Shield, and each mage spec's barrier.
if ns.RETAIL then
    S.SHIELDS.PRIEST = { { 17 } }
    S.SHIELDS.MAGE = { { 11426 }, { 235450 }, { 235313 } } -- Ice, Prismatic, Blazing Barrier
end
-- The Icon ring's picture: your class's shield spell.
S.ICONS = { PRIEST = "Interface\\Icons\\Spell_Holy_PowerWordShield", MAGE = "Interface\\Icons\\Spell_Ice_Lament" }
-- The themes (Squirt, 28 Dec 2026: Holy and Shadow for priests, then a set
-- each for Arcane, Frost and Fire mages, open to everyone): the colour the
-- drawn pieces take, and the painted set the wings, orb and crest use (his
-- Gemini pictures in their own colours; Holy and Shadow paint the gold set).
S.COLOURS = { gold = { 1, .85, .48 }, shadow = { .62, .36, 1 }, arcane = { .8, .52, 1 }, frost = { .62, .86, 1 }, fire = { 1, .55, .2 } }
S.PAINTED = {
    arcane = { Wing = "Wing_Arcane", WingRight = "WingRight_Arcane", OrbFill = "OrbFill_Arcane", OrbShell = "OrbShell_Arcane",
        CrestFrame = "CrestFrame_Arcane", CrestShield = "CrestShield_Arcane" },
    frost = { Wing = "Wing_Frost", WingRight = "WingRight_Frost", OrbFill = "OrbFill_Frost", OrbShell = "OrbShell_Frost",
        CrestFrame = "CrestFrame_Frost", CrestShield = "CrestShield_Frost" },
    fire = { Wing = "Wing_Fire", WingRight = "WingRight_Fire", OrbFill = "OrbFill_Fire", OrbShell = "OrbShell_Fire",
        CrestFrame = "CrestFrame_Fire", CrestShield = "CrestShield_Fire" },
}
-- Each set's crest: its shield's size and how far its middle sits below the
-- frame's, in the frame picture's own 256 (Tools/ImportShieldArt.mjs found
-- each frame's empty middle).
S.CREST = { gold = { 119.0, 9.1 }, arcane = { 116.2, 9.4 }, frost = { 114.0, 7.6 }, fire = { 118.5, 13.7 } }
local CREST_FRAME, CREST_Y = 140, 120 -- the crest look's frame, at 100%
-- Each theme's moving effect: wisps of its picture drifting off the draining
-- pieces and fading, over and over (Shadow's smoke, Arcane's shimmer, Frost's
-- sparkles, Fire's embers): how many, their colour, size, rise and sway.
S.EFFECTS = {
    shadow = { art = "Smoke", colour = { .42, .16, .72 }, count = 8, size = { 30, 18 }, rise = { 34, 20 }, sway = 10, time = 2.4, peak = .75 },
    arcane = { art = "Sparkle", colour = { .88, .64, 1 }, count = 10, size = { 10, 8 }, rise = { 22, 14 }, sway = 8, time = 2.0, peak = .9 },
    frost = { art = "Sparkle", colour = { .84, .96, 1 }, count = 10, size = { 9, 7 }, rise = { -10, 8 }, sway = 6, time = 1.8, peak = 1 },
    fire = { art = "Ember", colour = { 1, .58, .18 }, count = 12, size = { 6, 6 }, rise = { 50, 24 }, sway = 12, time = 1.3, peak = 1 },
}
local GHOST = .22 -- the faint outline of a draining piece, where it was (Squirt, 28 Dec 2026)

-- Each look's pieces at 100%, from the holder's middle (up is +y): the
-- picture (Media/<art>.tga; ICON for the spell's own), its size and place,
-- and how it drains: "v" empties from the top down, "h" from its right end,
-- "hr" from its left end (a pair of "hr" left and "h" right shrink in toward
-- the middle), none only shows while there's a shield. Then the number's
-- spot: its point, on piece `to` (else the holder), and where.
local ICON = "ICON"
S.LOOK_KEYS = ns.SHIELD_STYLE_KEYS -- (Core.lua, with their names)
S.LOOKS = {
    one = { { "ArcLeft", 40, 160, -70, 0, "v" }, text = { "BOTTOM", 1, "TOP", 0, 6 } },
    right = { { "ArcRight", 40, 160, 70, 0, "v" }, text = { "BOTTOM", 1, "TOP", 0, 6 } },
    two = { { "ArcLeft", 36, 150, -62, 0, "v" }, { "ArcRight", 36, 150, 62, 0, "v" }, text = { "TOP", nil, "CENTER", 0, -96 } },
    cradle = { { "CradleLeft", 100, 50, -50, -78, "hr" }, { "CradleRight", 100, 50, 50, -78, "h" }, text = { "TOP", nil, "CENTER", 0, -112 } },
    segments = { { "SegLeft", 40, 160, -70, 0, "v" }, text = { "TOP", 1, "BOTTOM", 0, -4 } },
    ring = { { "RingTicks", 112, 112, 0, 110, nil, .6 }, { "RingLeft", 50, 100, -25, 110, "v" }, { "RingRight", 50, 100, 25, 110, "v" },
        { "CrestShield", 50, 50, 0, 112 }, text = { "CENTER", nil, "CENTER", 0, 60 } },
    charges = { { "Charges", 30, 120, -80, 0, "v" }, { "ChargesFrame", 30, 120, -80, 0, nil, .8 }, text = { "TOP", 1, "BOTTOM", 0, -4 } },
    hud = { { "ArcLeft", 36, 150, -70, 0, "v" }, { "HudTicksLeft", 36, 150, -70, 0, nil, .8 }, { "ArcRight", 36, 150, 70, 0, "v" },
        { "HudTicksRight", 36, 150, 70, 0, nil, .8 }, text = { "TOP", nil, "CENTER", 0, -84 } },
    runic = { { "RuneFrame", 180, 23, 0, -92, nil, .9 }, { "RuneBar", 180, 23, 0, -92, "h" }, text = { "LEFT", 1, "RIGHT", 6, 0 } },
    wings = { { "Wing", 110, 110, -62, 10, "v" }, { "WingRight", 110, 110, 62, 10, "v" }, text = { "TOP", nil, "CENTER", 0, -56 } },
    orb = { { "OrbFill", 110, 110, 0, 120, "v" }, { "OrbShell", 110, 110, 0, 120 }, text = { "CENTER", nil, "CENTER", 0, 120 } },
    shards = { { "ShardsLeft", 90, 45, -45, 105, "hr" }, { "ShardsRight", 90, 45, 45, 105, "h" }, text = { "TOP", nil, "CENTER", 0, 80 } },
    icon = { { ICON, 34, 34, 0, 110 }, { "RingLeft", 27, 54, -13.5, 110, "v" }, { "RingRight", 27, 54, 13.5, 110, "v" },
        text = { "BOTTOM", nil, "CENTER", 0, 140 } },
    reticle = { { "Reticle", 90, 90, 0, 0, nil, .35 }, { "BracketLeft", 40, 120, -72, 0, "v" }, { "BracketRight", 40, 120, 72, 0, "v" },
        text = { "TOP", nil, "CENTER", 0, -68 } },
    -- (The crest's shield sits in its frame's empty middle: Tools/ImportShieldArt.mjs.)
    crest = { { "CrestFrame", 140, 140, 0, 120 }, { "CrestShield", 65, 65, 0, 115, "v", nil, "crest" }, text = { "TOP", nil, "CENTER", 0, 48 } },
    wave = { { "WaveLeft", 100, 50, -50, -92, "hr" }, { "WaveRight", 100, 50, 50, -92, "h" }, text = { "TOP", nil, "CENTER", 0, -118 } },
    chevrons = { { "ChevLeft", 46, 46, -48, -92, "hr" }, { "ChevRight", 46, 46, 48, -92, "h" }, text = { "CENTER", nil, "CENTER", 0, -92 } },
    plate = { { "PlateFrame", 160, 20, 12, -94, nil, .9 }, { "PlateBar", 160, 20, 12, -94, "h" }, { "CrestShield", 30, 30, -74, -94 },
        text = { "RIGHT", 1, "RIGHT", -8, 0, .75 } },
    halo = { { "HaloPoints", 100, 100, 0, 115, nil, .9 }, { "HaloLeft", 39, 78, -19.5, 115, "v" }, { "HaloRight", 39, 78, 19.5, 115, "v" },
        text = { "BOTTOM", nil, "CENTER", 0, 168 } },
}

local function Open(value)
    return not (issecretvalue and issecretvalue(value))
end

function S:Class()
    local _, class = UnitClass("player")
    return class
end

function S:ForMe()
    -- (Retail: every class. The game counts anyone's shields, and one without
    -- a shield spell of its own fills up at your max health.)
    return ns.RETAIL or self.CLASSES[self:Class() or ""] == true
end

function S:On()
    return ns.Get("shieldArc") == true and self:ForMe()
end

-- A shield rank's amount from its spell text ("absorbing 321 damage",
-- "Absorbs 120 physical damage"), if you know it and the text is open.
local function Amount(id)
    if not (IsPlayerSpell and IsPlayerSpell(id)) then return nil end
    local get = C_Spell and C_Spell.GetSpellDescription or GetSpellDescription
    if not get then return nil end
    local ok, text = pcall(get, id)
    if not ok or type(text) ~= "string" or not Open(text) then return nil end
    -- (Thousands written with commas, as retail's "absorbing 52,391": audit 31 Dec 2026.)
    local amount = text:match("[Aa]bsorb%a* ([%d,]+)")
    return amount and tonumber((amount:gsub(",", ""))) or nil
end

-- Your best shield's amount, read out of a fight only (spell power seals in one).
local best = 0
function S:Measure()
    if InCombatLockdown() then return best end
    local most = 0
    for _, ranks in ipairs(self.SHIELDS[self:Class() or ""] or {}) do
        for i = #ranks, 1, -1 do
            local amount = Amount(ranks[i])
            if amount then
                most = math.max(most, amount)
                break
            end
        end
    end
    best = most
    return best
end

-- What a full drain stands for: your best shield, else (or when picked) your max health.
function S:Full()
    if ns.Get("shieldArcFull") ~= "health" and best > 0 then return best end
    local most = UnitHealthMax and UnitHealthMax("player")
    if type(most) == "number" then return most end -- (maybe secret: only ever handed to the bars)
    return math.max(best, 1)
end

-- In Shadowform, as the game says; what it last said while it won't.
local shadowform = false
function S:Shadowform()
    local form = GetShapeshiftFormID and GetShapeshiftFormID()
    if Open(form) then shadowform = form == SHADOWFORM end
    return shadowform
end

-- The colour to paint in: the one picked, or Shadow in Shadowform when ticked.
-- Each class's themes (Squirt, 28 Dec 2026: "mage should only have the 3
-- mage ones"): any of its own, never locked to a spec.
S.THEMES = { PRIEST = { "gold", "shadow" }, MAGE = { "arcane", "frost", "fire" } }
function S:Themes()
    return self.THEMES[self:Class() or ""] or self.THEMES.PRIEST
end

-- The theme picked, if it's one of your class's, else your class's first.
function S:ThemeKey()
    local key, themes = ns.Get("shieldArcColour"), self:Themes()
    for _, own in ipairs(themes) do
        if own == key then return key end
    end
    return themes[1]
end

-- The theme to paint in: the one picked, or Shadow in Shadowform when ticked.
function S:ColourKey()
    if ns.Get("shieldArcShadowform") == true and self:Class() == "PRIEST" and self:Shadowform() then return "shadow" end
    return self:ThemeKey()
end

-- A look's box round its pieces, at 100%: for fitting it into a preview.
function S:Bounds(key)
    local look = self.LOOKS[key] or self.LOOKS.one
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, part in ipairs(look) do
        x0, x1 = math.min(x0, part[4] - part[2] / 2), math.max(x1, part[4] + part[2] / 2)
        y0, y1 = math.min(y0, part[5] - part[3] / 2), math.max(y1, part[5] + part[3] / 2)
    end
    return x0, y0, x1, y1
end

-- A view: a frame holding a look's pieces and its number. The holder on your
-- screen has one; so does each preview on the Choose a look panel.
function S:View(parent)
    local view = CreateFrame("Frame", nil, parent)
    view:SetAllPoints()
    view:EnableMouse(false)
    view.bars = {}
    view.text = view:CreateFontString(nil, "OVERLAY")
    view.text:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
    view.text:SetShadowOffset(1, -1)
    view.text:SetShadowColor(0, 0, 0, .8)
    return view
end

-- Lays a look into a view at a size, its middle moved by (ox, oy), its
-- painted pieces from the theme's set.
function S:Lay(view, key, size, ox, oy, theme)
    local look = self.LOOKS[key] or self.LOOKS.one
    local set = self.PAINTED[theme or ""]
    ox, oy = ox or 0, oy or 0
    view.look, view.theme = key, theme
    for i, part in ipairs(look) do
        local bar = view.bars[i]
        if not bar then
            bar = CreateFrame("StatusBar", nil, view)
            bar:EnableMouse(false)
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            bar.track = bar:CreateTexture(nil, "BACKGROUND")
            bar.track:SetAllPoints()
            bar.track:Hide()
            view.bars[i] = bar
        end
        local painted = set ~= nil and set[part[1]] ~= nil
        local art = part[1] == ICON and (self.ICONS[self:Class() or ""] or self.ICONS.PRIEST)
            or ns.MEDIA .. (painted and set[part[1]] or part[1]) .. ".tga"
        bar:SetStatusBarTexture(art)
        bar.track:SetTexture(art)
        bar.drain = part[6]
        bar.icon = part[1] == ICON or painted -- (its own colours: not painted over)
        local w, h, x, y = part[2], part[3], part[4], part[5]
        if part[8] == "crest" then
            local fit = self.CREST[theme or ""] or self.CREST.gold
            w = fit[1] / 256 * CREST_FRAME
            h, y = w, CREST_Y - fit[2] / 256 * CREST_FRAME
        end
        bar.alpha = part[7] or 1
        bar:SetOrientation(part[6] == "v" and "VERTICAL" or "HORIZONTAL")
        bar:SetReverseFill(part[6] == "hr")
        bar:SetSize(w * size, h * size)
        bar:SetFrameLevel(view:GetFrameLevel() + i)
        bar:ClearAllPoints()
        bar:SetPoint("CENTER", view, "CENTER", ox + x * size, oy + y * size)
        bar:SetAlpha(bar.alpha)
        bar:Show()
        -- Faint outline: the whole piece, dim, behind it. A 0-to-1 bar too,
        -- so it's there only while there's a shield.
        if part[6] then
            local ghost = bar.ghost
            if not ghost then
                ghost = CreateFrame("StatusBar", nil, view)
                ghost:EnableMouse(false)
                ghost:SetMinMaxValues(0, 1)
                ghost:SetValue(0)
                bar.ghost = ghost
            end
            ghost:SetStatusBarTexture(art)
            ghost:ClearAllPoints()
            ghost:SetAllPoints(bar)
            ghost:SetFrameLevel(view:GetFrameLevel())
            ghost:SetAlpha(GHOST)
            ghost:SetShown(view.ghostOn == true)
        elseif bar.ghost then
            bar.ghost:Hide()
        end
    end
    for i = #look + 1, #view.bars do
        view.bars[i]:Hide()
        if view.bars[i].ghost then view.bars[i].ghost:Hide() end
    end
    local spot = look.text
    view.text:SetFont(STANDARD_TEXT_FONT, math.max(6, math.floor(18 * size * (spot[6] or 1) + .5)), "OUTLINE")
    view.text:ClearAllPoints()
    if spot[2] then
        view.text:SetPoint(spot[1], view.bars[spot[2]], spot[3], spot[4] * size, spot[5] * size)
    else
        view.text:SetPoint(spot[1], view, "CENTER", ox + spot[4] * size, oy + spot[5] * size)
    end
end

-- Paints a view's pieces (the spell's own picture stays as it is).
function S:Paint(view, key)
    local colour = self.COLOURS[key] or self.COLOURS.gold
    for _, bar in ipairs(view.bars) do
        if bar.icon then
            bar:SetStatusBarColor(1, 1, 1, 1)
            bar.track:SetVertexColor(1, 1, 1, .18)
            if bar.ghost then bar.ghost:SetStatusBarColor(1, 1, 1, 1) end
        else
            bar:SetStatusBarColor(colour[1], colour[2], colour[3], 1)
            bar.track:SetVertexColor(colour[1], colour[2], colour[3], .18)
            if bar.ghost then bar.ghost:SetStatusBarColor(colour[1], colour[2], colour[3], 1) end
        end
    end
end

-- Faint outlines on or off for a view's draining pieces.
function S:Ghosts(view, on)
    view.ghostOn = on and true or false
    for _, bar in ipairs(view.bars) do
        if bar.ghost then bar.ghost:SetShown(view.ghostOn and bar:IsShown() and bar.drain ~= nil) end
    end
end

-- Hands a view the shield: a draining piece runs 0 to full (sliding there
-- when smooth), a showing piece 0 to 1. The number as the game writes it.
function S:Feed(view, value, full, smooth, words)
    for _, bar in ipairs(view.bars) do
        if bar:IsShown() then
            if bar.ghost and bar.ghost:IsShown() then
                bar.ghost:SetMinMaxValues(0, 1)
                bar.ghost:SetValue(value)
            end
            if bar.drain then
                bar:SetMinMaxValues(0, full)
                if smooth and SMOOTH then bar:SetValue(value, SMOOTH) else bar:SetValue(value) end
            else
                bar:SetMinMaxValues(0, 1)
                bar:SetValue(value)
            end
        end
    end
    view.text:SetText(words or "")
end

-- The holder, where you put it (Move), else round your character. It never
-- takes the mouse: while moving, a box of its own over it does (grab), held
-- down to carry it and let go to drop it, right-click to finish. (Squirt,
-- 28 Dec 2026: the game's drag "locks my mouse" and missed most clicks.)
local holder
local function Drop(frame)
    if not frame.carrying then return end
    frame.carrying = nil
    frame:StopMovingOrSizing()
    local x, y = frame:GetCenter()
    local cx, cy = UIParent:GetCenter()
    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    ns.SetShieldSpot(ns.Get("shieldArcStyle"), math.floor(x * scale - cx + .5), math.floor(y * scale - cy + .5))
    S:Place()
end
local function Holder()
    if holder then return holder end
    holder = CreateFrame("Frame", "FECMShieldArc", UIParent)
    holder:SetSize(240, 340)
    holder:SetFrameStrata("MEDIUM")
    holder:SetFrameLevel(18)
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:EnableMouse(false)
    holder.view = S:View(holder)
    holder.bars = holder.view.bars
    holder.text = holder.view.text
    holder.effects = {}
    local grab = CreateFrame("Frame", nil, holder)
    grab:SetAllPoints()
    grab:SetFrameStrata("DIALOG")
    grab.fill = grab:CreateTexture(nil, "BACKGROUND")
    grab.fill:SetAllPoints()
    grab.fill:SetColorTexture(0, 0, 0, .35)
    -- A thin gold edge round it, one line a side.
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local line = grab:CreateTexture(nil, "BORDER")
        line:SetColorTexture(1, .85, .48, .7)
        line:SetPoint(side[1])
        line:SetPoint(side[2])
        if side[1] == "TOPLEFT" and side[2] == "TOPRIGHT" or side[1] == "BOTTOMLEFT" then line:SetHeight(1) else line:SetWidth(1) end
    end
    grab:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and holder.moving then
            holder.carrying = true
            holder:StartMoving()
        end
    end)
    grab:SetScript("OnMouseUp", function(_, button)
        Drop(holder)
        if button == "RightButton" then S:Move(false) end
    end)
    grab:SetScript("OnHide", function() Drop(holder) end)
    -- Scroll to resize while it moves (Squirt, 29 Dec 2026). Hidden while locked, so it never takes the wheel then.
    grab:SetScript("OnMouseWheel", function(_, delta)
        if not holder.moving or InCombatLockdown() then return end
        local limits = ns.SHIELD_SIZE
        local size = tonumber(ns.Get("shieldArcSize")) or 100
        ns.Set("shieldArcSize", math.max(limits[1], math.min(limits[2], size + (delta > 0 and 10 or -10))))
        S:Apply()
        if ns.RefreshProcPage then ns.RefreshProcPage() end
    end)
    grab:EnableMouse(true)
    grab:Hide()
    holder.grab = grab
    holder.hint = grab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    holder.hint:SetPoint("TOP", grab, "BOTTOM", 0, -4)
    holder.hint:SetText("Hold the left button to move it. Scroll to resize. Right-click to finish.")
    -- Named over it as the others are while they move (Squirt, 29 Dec 2026).
    holder.title = ns.Theme:Heading(grab, "Shield arc")
    holder.title:SetPoint("BOTTOM", grab, "TOP", 0, 6)
    return holder
end

-- A theme's effect: wisps drifting off the draining pieces and fading, over
-- and over. Each is a 0-to-1 StatusBar too, so with no shield there's none.
-- Each theme keeps its own wisps (frame.effects), made the first time it's used.
local function Wisp(frame, key, i)
    local spec = S.EFFECTS[key]
    local list = frame.effects[key] or {}
    frame.effects[key] = list
    local wisp = list[i]
    if wisp then return wisp end
    wisp = CreateFrame("StatusBar", nil, frame)
    wisp:EnableMouse(false)
    wisp:SetStatusBarTexture(ns.MEDIA .. spec.art .. ".tga")
    wisp:SetMinMaxValues(0, 1)
    wisp:SetValue(0)
    local time = spec.time + (i % 3) * spec.time / 6
    local drift = wisp:CreateAnimationGroup()
    drift:SetLooping("REPEAT")
    local move = drift:CreateAnimation("Translation")
    move:SetDuration(time)
    move:SetOffset(((i * 37) % (2 * spec.sway + 1)) - spec.sway, spec.rise[1] + (i * 13) % spec.rise[2])
    local fadeIn = drift:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(spec.peak)
    fadeIn:SetDuration(time * .3)
    local fadeOut = drift:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(spec.peak)
    fadeOut:SetToAlpha(0)
    fadeOut:SetStartDelay(time * .3)
    fadeOut:SetDuration(time * .7)
    wisp.drift = drift
    list[i] = wisp
    return wisp
end
local function Effects(frame, theme, size)
    local drains = {}
    for _, bar in ipairs(frame.bars) do
        if bar:IsShown() and bar.drain then drains[#drains + 1] = bar end
    end
    for key, spec in pairs(S.EFFECTS) do
        local on = key == theme
        for i = 1, spec.count do
            local wisp = (on or (frame.effects[key] and frame.effects[key][i])) and Wisp(frame, key, i)
            if wisp then
                local bar = on and drains[(i - 1) % math.max(1, #drains) + 1]
                if bar then
                    local w, h = bar:GetSize()
                    local across = (spec.size[1] + (i * 7) % spec.size[2]) * size
                    wisp:SetSize(across, across)
                    wisp:ClearAllPoints()
                    wisp:SetPoint("CENTER", bar, "CENTER", (((i * 29) % 11) / 10 - .5) * w, (((i * 17) % 11) / 10 - .5) * h)
                    wisp:SetStatusBarColor(spec.colour[1], spec.colour[2], spec.colour[3], 1)
                    wisp:SetFrameLevel(frame.view:GetFrameLevel() + (key == "shadow" and 0 or 12))
                    wisp:Show()
                    if not wisp.drift:IsPlaying() then
                        C_Timer.After((i - 1) * spec.time / spec.count, function() if wisp:IsShown() then wisp.drift:Play() end end)
                    end
                else
                    wisp.drift:Stop()
                    wisp:Hide()
                end
            end
        end
    end
end

function S:Place()
    local frame = Holder()
    local x, y = ns.ShieldSpot(ns.Get("shieldArcStyle"))
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x or 0, y or DEFAULT_Y)
end

-- The look picked, at its size and colour, on your screen.
function S:Dress()
    local frame = Holder()
    local size = (tonumber(ns.Get("shieldArcSize")) or 100) / 100
    local colour = self:ColourKey()
    frame.view.ghostOn = ns.Get("shieldArcGhost") == true
    self:Lay(frame.view, ns.Get("shieldArcStyle"), size, 0, 0, colour)
    self:Paint(frame.view, colour)
    Effects(frame, colour, size)
end

-- The shield now, straight from the game to the pieces and the number.
function S:Update()
    local frame = holder
    if not frame or not frame:IsShown() then return end
    local full = self:Full()
    local value = frame.moving and full or (UnitGetTotalAbsorbs and UnitGetTotalAbsorbs("player"))
    if type(value) ~= "number" then value = 0 end
    local util, words = C_StringUtil, ""
    if ns.Get("shieldArcAmount") ~= true then
        words = ""
    elseif frame.moving then
        words = full -- (as it is: with Max health picked it can be the game's own secret, 1 Jan 2027)
    elseif util and util.TruncateWhenZero then
        words = util.TruncateWhenZero(value)
    end
    self:Feed(frame.view, value, full, not frame.moving, words)
    for _, list in pairs(frame.effects) do
        for _, wisp in ipairs(list) do
            wisp:SetMinMaxValues(0, 1)
            wisp:SetValue(value)
        end
    end
end

local listener
local function Hear(on)
    if not listener then
        listener = CreateFrame("Frame")
        listener:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_ENABLED" or event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then S:Measure() end
            if event == "UPDATE_SHAPESHIFT_FORM" or event == "PLAYER_ENTERING_WORLD" then S:Dress() end
            S:Update()
        end)
    end
    listener:UnregisterAllEvents()
    if not on then return end
    listener:RegisterUnitEvent("UNIT_ABSORB_AMOUNT_CHANGED", "player")
    listener:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
    listener:RegisterEvent("PLAYER_REGEN_ENABLED")
    listener:RegisterEvent("SPELLS_CHANGED")
    listener:RegisterEvent("PLAYER_ENTERING_WORLD")
    listener:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
end

-- Shown and listening only while turned on (or being moved).
function S:Apply()
    local on = self:On()
    local frame = holder
    if not on and not (frame and frame.moving) then
        if frame then frame:Hide() end
        Hear(false)
        return
    end
    frame = Holder()
    self:Measure()
    self:Place()
    frame:Show()
    self:Dress()
    local moving = frame.moving == true
    for _, bar in ipairs(frame.bars) do bar.track:SetShown(moving and bar.drain ~= nil) end
    frame.grab:SetShown(moving)
    Hear(on)
    self:Update()
end

-- Move: the look shown full to drag, with the window out of the way; a
-- right-click on it finishes and brings the window back to this page.
function S:Move(on)
    if InCombatLockdown() then return end
    local frame = Holder()
    local was = frame.moving
    frame.moving = on and true or nil
    if frame.moveButton then frame.moveButton:SetLabel(on and "Done" or "Move") end
    self:Apply()
    -- With Unlock all on, the window stays the small strip it is.
    local all = ns.AllUnlocked and ns.AllUnlocked()
    if on and ns.window and not all then ns.window:Hide() end
    if was and not on and not all and ns.ShowWindow and not (ns.window and ns.window:IsShown()) then
        ns.ShowWindow()
        if ns.window and ns.window.pages and ns.window.pages.procs then ns.window:Select("procs") end
    end
end

-- Unlock all (Window.lua): out to drag with everything else, while it's on.
function S:MoveAll(on)
    local moving = holder ~= nil and holder.moving == true
    if on and self:On() and not moving then
        self:Move(true)
    elseif not on and moving then
        self:Move(false)
    end
end

-- Started as you log in (Core.lua); does nothing until turned on.
function S:Start()
    self:Apply()
end
