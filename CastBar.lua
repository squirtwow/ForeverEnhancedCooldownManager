-- Your own cast bar, under Blizzard's Personal Resource Display: a row of
-- your stack (Cooldowns, the display, the cast bar, then Utility and the
-- rest; its arrows on the Layout page move it: Layout.lua), in the Tracked
-- Bars design and a colour of your choice, with the spell's icon, name and
-- time left. Blizzard's own cast bar is made invisible while it's on, never
-- moved, so Edit Mode still has it. Off (the default) it takes no room and
-- the rows close up, so another addon's cast bar works as before. On, it
-- keeps its room between casts, since the Buffs and Debuffs bars under it
-- can't move in a fight. Should the game ever keep a cast's times secret,
-- Blizzard's own bar shows that cast instead.
--
-- A swing timer can share the spot (also off by default): Auto Shot for
-- hunters, the main hand for everyone, from the game's PLAYER_SWING. A cast
-- takes the spot while it lasts, then the swing timer comes back. With only
-- the swing timer on, casts are left to Blizzard's own bar.
local _, ns = ...

local C = {}
ns.CastBar = C

local Style = ns.Style
local GOLD, GREEN, RED = { 1, .7, 0 }, { 0, .8, 0 }, { .85, .15, .1 } -- casting, channelling, broken off
local SILVER = { .66, .68, .72 } -- the swing timer's own colour
local HOLD, FADE = .4, .3 -- a finished or broken cast, or a swing run out, stays up this long, then fades
local PAD = 4 -- the gap Blizzard leaves between its own bars: the weaving bar's from the cast bar (the display's is Gap, ns.CAST_GAP)
local EDGE = 1 -- the bar's own edge, just outside it and its icon
local ALONE = { x = 0, y = -150, width = 200, height = 0, edge = 0 } -- with no display to go under
local MAIN_HAND, RANGED = 16, 18 -- equipment slots
local SWORD, BOW = "Interface\\Icons\\INV_Sword_04", "Interface\\Icons\\INV_Weapon_Bow_05"
local LONGEST = 60 -- seconds: a swing any longer isn't a real one

local row -- your cast bar, once made
local cast -- the cast on it now: { channel, id, start, finish }
local fading -- when the last cast ended, while it fades
local swing -- the swing timer's latest swing: { ranged, total, finish }
local swingEnd -- when the last swing ran out with no new one, while it fades
local drawn -- what the bar is drawn for: "cast", "channel", "broken", "swing", "idle" (Always show's empty swing timer) or nil

-- Secret values can be handed to the game, but never read.
local function Open(value)
    return not (issecretvalue and issecretvalue(value))
end

-- Blizzard's own cast bar -------------------------------------------------------------
-- Invisible while yours is on: its alpha is kept at 0, and the hold-and-fade
-- it plays on an interrupt (which would show it for a second) is stopped as
-- it starts. What Blizzard asks for meanwhile comes back when yours is off,
-- once its own bar is casting, so a finished cast never lingers.
local hidden, hooked, writing = false, false, false
local wanted = 1

local function Conceal(frame)
    if not hidden or writing then return end
    writing = true
    frame:SetAlpha(0)
    writing = false
end

-- fn as a hook on Blizzard's cast bar: anything going wrong is reported once
-- and never handed back, so Blizzard's own cast bar code carries on.
local function Safely(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok and not C.lastError then
            C.lastError = tostring(err)
            print("|cffffd100" .. ns.TITLE .. ":|r couldn't hide Blizzard's cast bar. Please report this: " .. C.lastError)
        end
    end
end

local function Native(show)
    local frame = _G.PlayerCastingBarFrame
    if not frame or (show and not hidden) then return end
    if not hooked then
        hooked = true
        hooksecurefunc(frame, "SetAlpha", Safely(function(self, alpha)
            if writing or not hidden then return end
            wanted = alpha
            Conceal(self)
        end))
        frame:HookScript("OnShow", Safely(Conceal))
        -- Right after Blizzard starts it, before anything is drawn.
        if type(frame.PlayInterruptAnims) == "function" then
            hooksecurefunc(frame, "PlayInterruptAnims", Safely(function(self)
                local hold = self.HoldFadeOutAnim
                if hidden and type(hold) == "table" and hold.Stop then hold:Stop() end
                Conceal(self)
            end))
        end
    end
    if show then
        hidden = false
        writing = true
        frame:SetAlpha((frame.casting or frame.channeling) and wanted or 0)
        writing = false
    elseif not hidden then
        wanted = frame:GetAlpha()
        hidden = true
        Conceal(frame)
    end
end

-- The look -----------------------------------------------------------------------------

-- Your colour, or Blizzard's: gold while casting, green while channelling.
local function Colour(channel)
    local key = ns.ColourKey("castColour")
    if key ~= "default" then return Style:BarColour(key) end
    return channel and GREEN or GOLD
end

-- The cast bar's own colour, for its swatch on the Cast bar page.
function C:CastColour()
    return Colour(false)
end

-- The swing timer's colour: yours, or silver.
function C:SwingColour()
    local key = ns.ColourKey("swingColour")
    if key ~= "default" then return Style:BarColour(key) end
    return SILVER
end

-- The spot's colour, as the Layout page draws it: the cast bar's, or the
-- swing timer's while only that's on.
function C:Colour()
    if not ns.Get("castBar") and ns.Get("swingTimer") then return self:SwingColour() end
    return Colour(false)
end

function C:Hunter()
    local _, class = UnitClass("player")
    return class == "HUNTER"
end

-- What a swing is called: Auto Shot for hunters, and the main hand.
function C:SwingName(ranged)
    if not ranged then return "Main hand" end
    return self:Hunter() and "Auto Shot" or "Ranged"
end

-- A bow or a sword, for the preview and when the weapon's own icon isn't to hand.
function C:SwingIcon(ranged)
    return ranged and BOW or SWORD
end

-- The weapon's own icon.
function C:WeaponIcon(ranged)
    local texture = GetInventoryItemTexture and GetInventoryItemTexture("player", ranged and RANGED or MAIN_HAND)
    if Open(texture) and texture then return texture end
    return self:SwingIcon(ranged)
end

-- A cast bar's parts, for yours and for the window's preview: the spell's
-- icon, then the bar with the spell's name and time left on it.
function C:Make(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(200, 18)
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetPoint("TOPLEFT")
    Style:Zoom(frame.icon)
    frame.iconEdge = frame:CreateTexture(nil, "BACKGROUND")
    frame.iconEdge:SetPoint("TOPLEFT", frame.icon, "TOPLEFT", -EDGE, EDGE)
    frame.iconEdge:SetPoint("BOTTOMRIGHT", frame.icon, "BOTTOMRIGHT", EDGE, -EDGE)
    frame.iconEdge:SetColorTexture(0, 0, 0, 1)
    -- Thick edges: a second black pixel just inside the icon's edge; Block's
    -- warm line inside those.
    frame.iconInner = Style:InnerEdge(frame, frame.icon)
    frame.iconLine = Style:BlockLine(frame, frame.icon)
    local bar = CreateFrame("StatusBar", nil, frame)
    bar.fill = Style:BarTexture()
    bar:SetStatusBarTexture(bar.fill)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    -- The track behind the fill. (Not .track: the tests' layout checks take a
    -- frame's .track for a slider's, and the Cast bar page shows this one.)
    bar.background = bar:CreateTexture(nil, "BACKGROUND")
    bar.background:SetAllPoints()
    bar.background:SetColorTexture(Style:TrackColour())
    -- A 1px edge round the bar (and with Thick edges a second pixel inside
    -- it, and Block's warm line inside those), and Glass's shine over its
    -- top half.
    bar.edge = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
    bar.edge:SetPoint("TOPLEFT", -EDGE, EDGE)
    bar.edge:SetPoint("BOTTOMRIGHT", EDGE, -EDGE)
    bar.inner = Style:InnerEdge(bar, bar)
    bar.line = Style:BlockLine(bar, bar)
    local shine = bar:CreateTexture(nil, "OVERLAY", nil, -8)
    shine:SetPoint("TOPLEFT")
    shine:SetPoint("BOTTOMRIGHT", bar, "RIGHT")
    shine:SetColorTexture(1, 1, 1, .16)
    bar.sheen = Style:Sheen(bar, shine)
    bar.name = bar:CreateFontString(nil, "OVERLAY")
    bar.name:SetFontObject(Style:Font(10))
    bar.name:SetJustifyH("LEFT")
    bar.name:SetWordWrap(false)
    bar.time = bar:CreateFontString(nil, "OVERLAY")
    bar.time:SetFontObject(Style:Font(10))
    bar.time:SetJustifyH("RIGHT")
    bar.time:SetPoint("RIGHT", -4, 0)
    -- Your latency: a zone at the end of a cast (the start of a channel, as
    -- it drains), drawn like the fill (its texture, under Glass's shine),
    -- and how long it is at the right end.
    bar.lag = bar:CreateTexture(nil, "ARTWORK", nil, 7)
    bar.lag:Hide()
    bar.ms = bar:CreateFontString(nil, "OVERLAY")
    bar.ms:SetFontObject(Style:Font(8))
    bar.ms:SetJustifyH("RIGHT")
    bar.ms:SetPoint("RIGHT", -4, 0)
    bar.ms:Hide()
    frame.bar = bar
    -- A soft shadow round the whole cast bar while shadows are on, and no
    -- extra border: its own 1px edges are one (Dress places the shadow).
    frame.decor = Style:Decor(frame, frame, -EDGE)
    -- The choices it was last sized for, and the colour it was last given.
    frame.fit, frame.paint = {}, {}
    return frame
end

local BLACK = { 0, 0, 0 }

-- Sizes a cast bar from your choices: its height, the design, the texture,
-- the darkness, edges and fade, which parts show and its shadow. A cast or a
-- swing starts every second or two, so it's only done again when one of
-- these has changed since. True when it was done.
local function Fit(frame)
    local height, design, texture = ns.Get("castHeight"), ns.Get("barStyle"), Style:BarTexture()
    local withIcon, withTime, withName = ns.Get("castIcon"), ns.Get("castTime"), ns.Get("castName")
    local shadow, border = ns.Get("iconShadow"), ns.Get("iconBorder")
    local dark, thick, fade = ns.Get("barDarkness"), ns.Get("thickEdges"), Style:Fades()
    local whole, ms = ns.Get("castTimeFormat") == "total", ns.Get("castLatency") and ns.Get("castLatencyText")
    local textSize = ns.Get("castTextSize")
    local fit = frame.fit
    if fit.height == height and fit.design == design and fit.texture == texture and fit.icon == withIcon
        and fit.time == withTime and fit.name == withName and fit.shadow == shadow and fit.border == border
        and fit.dark == dark and fit.thick == thick and fit.whole == whole and fit.ms == ms and fit.fade == fade
        and fit.textSize == textSize then
        return false
    end
    fit.height, fit.design, fit.texture, fit.icon, fit.time = height, design, texture, withIcon, withTime
    fit.name, fit.shadow, fit.border, fit.dark, fit.thick = withName, shadow, border, dark, thick
    fit.whole, fit.ms, fit.fade, fit.textSize = whole, ms, fade, textSize
    local bar = frame.bar
    frame:SetHeight(height)
    frame.icon:SetSize(height, height)
    frame.icon:SetShown(withIcon)
    frame.iconEdge:SetShown(withIcon)
    Style:ShowInnerEdge(frame.iconInner, BLACK, withIcon)
    Style:ShowBlockLine(frame.iconLine, withIcon)
    Style:ShowBlockLine(bar.line)
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", withIcon and height + 3 or 0, 0)
    bar:SetPoint("BOTTOMRIGHT")
    -- The texture is only set again when it changes.
    if bar.fill ~= texture then
        bar.fill = texture
        bar:SetStatusBarTexture(texture)
    end
    bar.background:SetColorTexture(Style:TrackColour())
    Style:ShowSheen(bar.sheen, design == "glass")
    -- The text goes by the height, then Text size (100: just the height).
    local scale = textSize / 100
    local font = Style:Font(math.max(9, height * .55) * scale)
    bar.name:SetFontObject(font)
    bar.time:SetFontObject(font)
    -- The ms at the right end, smaller, and the time just left of it: the
    -- name keeps clear of both.
    bar.ms:SetFontObject(Style:Font(math.max(8, height * .4) * scale))
    bar.time:ClearAllPoints()
    if ms then bar.time:SetPoint("RIGHT", bar.ms, "LEFT", -4, 0) else bar.time:SetPoint("RIGHT", -4, 0) end
    local room = (withTime and (whole and 70 or 40) or 4) + (ms and 34 or 0)
    bar.name:ClearAllPoints()
    bar.name:SetPoint("LEFT", 4, 0)
    bar.name:SetPoint("RIGHT", -room, 0)
    bar.name:SetShown(withName)
    bar.time:SetShown(withTime)
    -- The shadow reaches as far out as your rows' does: it starts on the
    -- bar's edge, as theirs starts on their icons, or just past it while a
    -- border sits under their shadow and pushes it out.
    frame.decor.inset = border == shadow and -EDGE or 0
    Style:ShowDecor(frame.decor, false, shadow ~= "off")
    return true
end

-- Sizes and colours a cast bar from your choices. The colour goes with the
-- cast (gold, green, red, or yours), so it's set whenever it changes, and
-- again after a new fit.
local function Dress(frame, colour)
    local fitted = Fit(frame)
    local r, g, b = colour[1], colour[2], colour[3]
    local paint = frame.paint
    if not fitted and paint.r == r and paint.g == g and paint.b == b then return end
    paint.r, paint.g, paint.b = r, g, b
    local outline = frame.fit.design == "outline"
    local bar = frame.bar
    Style:FillColour(bar, colour, outline and .45 or 1)
    local edge = outline and colour or BLACK
    bar.edge:SetColorTexture(edge[1], edge[2], edge[3], 1)
    Style:ShowInnerEdge(bar.inner, edge)
end

-- A cast's colour: red once it's broken off.
function C:Look(frame, channel, broken)
    Dress(frame, broken and RED or Colour(channel))
end

function C:SwingLook(frame)
    Dress(frame, self:SwingColour())
end

-- The time on a bar: seconds left, or left / the whole cast, as chosen.
function C:Time(text, left, total)
    if ns.Get("castTimeFormat") == "total" then
        text:SetFormattedText("%.1f / %.1f", left, total)
    else
        text:SetFormattedText("%.1f", left)
    end
end

-- The latency zone's colour, nearly solid like the fill, in the same red as
-- a broken cast.
local LAG_COLOURS = { red = { RED[1], RED[2], RED[3], .85 }, white = { 1, 1, 1, .7 }, black = { 0, 0, 0, .7 } }

local PALER = .5 -- Paler: this much of the way from the cast bar's colour to white

function C:LagColour(key, channel)
    key = key or ns.ColourKey("castLatencyColour")
    if LAG_COLOURS[key] then return LAG_COLOURS[key] end
    if key == "paler" then
        local own = Colour(channel)
        return { own[1] + (1 - own[1]) * PALER, own[2] + (1 - own[2]) * PALER, own[3] + (1 - own[3]) * PALER, .85 }
    end
    local colour = Style:BarColour(key)
    return { colour[1], colour[2], colour[3], .85 }
end

-- The latency zone on a cast bar, while it's on: this share of the bar, at
-- the right end of a cast or the left of a channel (where each ends), and
-- its ms at the right end if that's ticked. Nil hides it.
function C:Lag(frame, share, ms, channel)
    local bar = frame.bar
    local width = bar:GetWidth()
    if not (share and ns.Get("castLatency") and type(width) == "number" and width > 0) then
        bar.lag:Hide()
        bar.ms:Hide()
        return
    end
    local colour = self:LagColour(nil, channel)
    local side = channel and "LEFT" or "RIGHT"
    -- The bar's own texture, set only when it changes; Outline's see-through
    -- fill gets a see-through zone.
    local texture = Style:BarTexture()
    if bar.lag.texture ~= texture then
        bar.lag.texture = texture
        bar.lag:SetTexture(texture)
    end
    bar.lag:SetVertexColor(colour[1], colour[2], colour[3], ns.Get("barStyle") == "outline" and .45 or colour[4])
    bar.lag:ClearAllPoints()
    bar.lag:SetPoint("TOP" .. side)
    bar.lag:SetPoint("BOTTOM" .. side)
    bar.lag:SetWidth(math.max(1, math.min(1, share) * width))
    bar.lag:Show()
    bar.ms:SetFormattedText("%dms", ms)
    bar.ms:SetShown(ns.Get("castLatencyText") == true)
end

-- Drawing ------------------------------------------------------------------------------
-- One bar, drawn for a cast or a swing. It only ticks while something shows
-- or fades.

local function DrawSwing()
    drawn = "swing"
    C:Lag(row, nil)
    C:SwingLook(row)
    row.bar:SetMinMaxValues(0, swing.total)
    row.icon:SetTexture(C:WeaponIcon(swing.ranged))
    row.bar.name:SetText(C:SwingName(swing.ranged))
    row:SetAlpha(1)
end

-- Always show (Cast bar page, off by default): between swings the swing
-- timer stays up, empty, in and out of combat, with the last hand that
-- swung (Auto Shot for hunters before any). Nothing ticks while it waits.
local lastRanged
local function Always()
    return ns.Get("swingTimer") == true and ns.Get("swingAlways") == true
end

local function Idle()
    drawn = "idle"
    local ranged = lastRanged
    if ranged == nil then ranged = C:Hunter() end
    C:Lag(row, nil)
    C:SwingLook(row)
    row.bar:SetMinMaxValues(0, 1)
    row.bar:SetValue(0)
    row.icon:SetTexture(C:WeaponIcon(ranged))
    row.bar.name:SetText(C:SwingName(ranged))
    row.bar.time:SetText("")
    row:SetAlpha(1)
    row:SetScript("OnUpdate", nil)
end

-- The cast has left the spot: a swing still running takes it back, but one
-- that ran out meanwhile doesn't come back just to fade.
local function Handover(now)
    if swing and swing.finish <= now then swing = nil end
    swingEnd, drawn = nil, nil
end

-- A batch of crafts (Create All or a number): the game says how many casts
-- are left after this one. Each tradeskill cast asks again; a count that
-- doesn't go down starts a new batch. Nil for anything else.
local batch
local function Batch(tradeSkill)
    local api = C_TradeSkillUI and C_TradeSkillUI.GetRemainingRecasts
    if not (ns.Get("castBatch") and api and Open(tradeSkill) and tradeSkill) then batch = nil return nil end
    local ok, left = pcall(api)
    if not ok or not Open(left) or type(left) ~= "number" or left < 0 then batch = nil return nil end
    if not batch or left >= batch.last then
        if left == 0 then batch = nil return nil end
        batch = { total = left + 1 }
    end
    batch.last = left
    local this = { index = batch.total - left, total = batch.total, left = left }
    if left == 0 then batch = nil end
    return this
end

-- Minutes and seconds for the whole batch.
local function Clock(seconds)
    seconds = math.floor(seconds + .5)
    return ("%d:%02d left"):format(math.floor(seconds / 60), seconds % 60)
end

-- Tick marks ---------------------------------------------------------------------------
-- Where each tick of a channelled spell lands, as thin marks across the bar
-- (Cast bar page, off by default). How many times a spell ticks comes from
-- Forever's own spell data: its duration over its period, by spell ID, so each
-- rank has its own (made by Tools/MakeChannelTicks.mjs). The ticks are spread
-- evenly over the channel as it started, so haste is counted, and keep their
-- moments when a hit pushes the channel back: the ones past its new end go.
-- Each is a pair of short light notches, one down from the bar's top edge and
-- one up from its bottom, so they read as ticks rather than splitting the bar
-- into blocks like the combo points.
local CHANNEL_TICKS = {
    [5143] = 3, [5144] = 4, [5145] = 5, [8416] = 5, [8417] = 5, [10211] = 5, [10212] = 5, [25345] = 5, -- Arcane Missiles
    [10] = 8, [6141] = 8, [8427] = 8, [10185] = 8, [10186] = 8, [10187] = 8, -- Blizzard
    [17767] = 5, [17850] = 5, [17851] = 5, [17852] = 5, [17853] = 5, [17854] = 5, -- Consume Shadows
    [689] = 5, [699] = 5, [709] = 5, [7651] = 5, [11699] = 5, [11700] = 5, -- Drain Life
    [5138] = 5, [6226] = 5, [11703] = 5, [11704] = 5, -- Drain Mana
    [1120] = 5, [8288] = 5, [8289] = 5, [11675] = 5, -- Drain Soul
    [12051] = 8, -- Evocation
    [746] = 6, [1159] = 6, [3267] = 7, [3268] = 7, [7926] = 8, [7927] = 8, [10838] = 8, [10839] = 8, [18608] = 8, [18610] = 8, [23567] = 8, [23568] = 8, [23569] = 8, [23696] = 8, [24412] = 8, [24413] = 8, [24414] = 8, [30020] = 10, [470345] = 8, [1290863] = 8, [1290865] = 8, [1290867] = 8, -- First Aid
    [755] = 10, [3698] = 10, [3699] = 10, [3700] = 10, [11693] = 10, [11694] = 10, [11695] = 10, -- Health Funnel
    [1949] = 15, [11683] = 15, [11684] = 15, -- Hellfire
    [16914] = 10, [17401] = 10, [17402] = 10, -- Hurricane
    [136] = 5, [3111] = 5, [3661] = 5, [3662] = 5, [13542] = 5, [13543] = 5, [13544] = 5, -- Mend Pet
    [15407] = 3, [17311] = 3, [17312] = 3, [17313] = 3, [17314] = 3, [18807] = 3, -- Mind Flay
    [5740] = 4, [6219] = 4, [11677] = 4, [11678] = 4, -- Rain of Fire
    [10797] = 6, [19296] = 6, [19299] = 6, [19302] = 6, [19303] = 6, [19304] = 6, [19305] = 6, -- Starshards
    [740] = 5, [8918] = 5, [9862] = 5, [9863] = 5, -- Tranquility
    [1510] = 6, [14294] = 6, [14295] = 6, -- Volley
    [1316697] = 6, -- Wrack
}
-- Retail's own, from its game data (12.1.7, 1 Jan 2027): the channels whose
-- length and ticks both quicken with haste, so the count stays the same. Ones
-- a talent can change, or with too many ticks to mark, are left out.
if ns.RETAIL then
    CHANNEL_TICKS = {
        [5143] = 4, -- Arcane Missiles
        [12051] = 6, -- Evocation
        [205021] = 8, -- Ray of Frost
        [314791] = 4, -- Shifting Power
        [15407] = 6, -- Mind Flay
        [64843] = 4, -- Divine Hymn
        [740] = 6, -- Tranquility
        [101546] = 3, [322729] = 3, -- Spinning Crane Kick
        [115175] = 8, -- Soothing Mist
        [117952] = 4, -- Crackling Jade Lightning
        [443028] = 4, -- Celestial Conduit
        [234153] = 5, -- Drain Life
        [1257052] = 3, -- Dark Harvest
        [257044] = 6, -- Rapid Fire
        [1261193] = 3, -- Boomstick
        [356995] = 3, -- Disintegrate
    }
end
local MARK_COLOURS = { white = { 1, 1, 1, .8 }, black = { 0, 0, 0, .85 } }
local NOTCH = .35 -- each notch's share of the bar's height
local NONE = {}

-- White, black, a bar colour or Custom's, as chosen on the Cast bar page.
function C:MarkColour(key)
    key = key or ns.ColourKey("castTickColour")
    if MARK_COLOURS[key] then return MARK_COLOURS[key] end
    local colour = Style:BarColour(key)
    return { colour[1], colour[2], colour[3], 1 }
end

local function Notch(bar)
    return bar:CreateTexture(nil, "OVERLAY", nil, -6)
end

-- One screen pixel in the bar's own units. A notch a whole number of them
-- wide, its edges on whole pixels too (C:Marks), is drawn crisp and the same
-- width wherever it lands; otherwise one comes out a pixel wider or
-- narrower, or blurred over the next, here and there.
local function Pixel(frame)
    local _, high = GetPhysicalScreenSize and GetPhysicalScreenSize()
    local scale = type(frame.GetEffectiveScale) == "function" and frame:GetEffectiveScale()
    if not (type(high) == "number" and high > 0 and type(scale) == "number" and scale > 0) then return 1 end
    return 768 / high / scale
end

-- Marks on a cast bar's bar at these fractions of its width from the left,
-- in the colour, style and width chosen; any it had past those hide. For
-- your cast bar and the Cast bar page's preview alike.
function C:Marks(bar, at)
    local marks = bar.marks or {}
    bar.marks = marks
    local width, height, shown = bar:GetWidth(), bar:GetHeight(), 0
    if type(width) == "number" and width > 0 then
        local px = Pixel(bar)
        local wide = ns.Get("castTickWidth") * px
        local lines = ns.Get("castTickStyle") == "lines"
        local tall = math.max(2, math.floor((type(height) == "number" and height or 0) * NOTCH / px + .5)) * px
        local colour = self:MarkColour()
        -- Where the bar starts on the screen, so each tick's edge can go on a
        -- whole pixel whatever your UI scale and the bar's place. Drawn a
        -- tenth of a pixel inside each edge: exactly on them, the game's
        -- rounding can tip an edge either way and make a tick a pixel wider
        -- (seen at UI scale 0.65 on 1440p).
        local left = bar.GetLeft and bar:GetLeft()
        local drawn = wide - .2 * px
        for _, share in ipairs(at) do
            local x = share * width
            if type(left) == "number" then
                x = math.floor((left + x - wide / 2) / px + .5) * px + wide / 2 - left
            end
            if x > wide and x < width - wide then
                shown = shown + 1
                local mark = marks[shown]
                if not mark then
                    mark = { top = Notch(bar), bottom = Notch(bar) }
                    marks[shown] = mark
                end
                local top, bottom = mark.top, mark.bottom
                top:SetColorTexture(colour[1], colour[2], colour[3], colour[4])
                top:SetWidth(drawn)
                top:ClearAllPoints()
                top:SetPoint("TOP", bar, "TOPLEFT", x, 0)
                top:Show()
                -- Lines: the top one right down the bar, and no bottom one.
                if lines then
                    top:SetPoint("BOTTOM", bar, "BOTTOMLEFT", x, 0)
                    bottom:Hide()
                else
                    top:SetHeight(tall)
                    bottom:SetColorTexture(colour[1], colour[2], colour[3], colour[4])
                    bottom:SetWidth(drawn)
                    bottom:SetHeight(tall)
                    bottom:ClearAllPoints()
                    bottom:SetPoint("BOTTOM", bar, "BOTTOMLEFT", x, 0)
                    bottom:Show()
                end
            end
        end
    end
    for i = shown + 1, #marks do
        marks[i].top:Hide()
        marks[i].bottom:Hide()
    end
end

local function HideMarks()
    C:Marks(row.bar, NONE)
end

-- Your latency -------------------------------------------------------------------------
-- From pressing a spell (UNIT_SPELLCAST_SENT) to the game starting it, when
-- the game waits for the server: what the zone at its end shows. Otherwise
-- (Forever usually starts a cast as you press it, after a loading screen, or
-- one pressed too long before) the game's own figure, your world latency.
local sent -- when you last pressed a spell
local LAG_LONGEST = 2 -- seconds: a press any longer before its cast isn't its own
local LAG_SHORTEST = .01 -- seconds: any less and the cast started without waiting for the server

local function NetLag()
    if not GetNetStats then return nil end
    local _, _, home, world = GetNetStats()
    local ms = world or home
    if not (Open(ms) and type(ms) == "number" and ms > 0) then return nil end
    return ms / 1000
end

local function ShowLag()
    local lag = cast and cast.lag
    if not lag then return C:Lag(row, nil) end
    C:Lag(row, lag / cast.total, math.floor(lag * 1000 + .5), cast.channel)
end

-- The bar is the time left (full to empty), so the tick k periods in sits as
-- far along as the time left at that moment.
local function PlaceMarks()
    if not (cast and cast.ticks) then return HideMarks() end
    local at = {}
    for k = 1, cast.ticks - 1 do
        at[k] = (cast.finish - (cast.tickStart + k * cast.period)) / cast.total
    end
    C:Marks(row.bar, at)
end

-- Melee and Auto Shot together (a player's idea, 9 Dec 2026: melee weaving,
-- a Raptor Strike fitted in between Auto Shots). Off unless ticked under
-- Swing timer. A bar split in two, as tall and wide as the cast bar: Auto
-- Shot on the top half, its last half second (the shot's
-- wind-up, when you must stand still) in red at its end, and melee on the
-- bottom half, each filling to its own next swing from the game's
-- PLAYER_SWING. One that runs out is held full a moment, then empties.
-- It's a bar of its own in place of the swing timer (Squirt, 10 Dec 2026),
-- so a cast never covers it: right under the cast bar (over it while the
-- cast bar goes above the display), the rows making room, or in the cast
-- bar's own spot while that's off. It moves with the cast bar.
local WINDUP = .5 -- seconds: Auto Shot's wind-up at the end of each shot
local both = {} -- the latest of each: both.ranged, both.melee = { total, finish }
local lastShot -- the last Auto Shot's length, for the red zone between shots
local weave -- its own bar, made with the cast bar
local weaveWas = false -- whether it was on at the last Apply
local pair -- the two halves on it, made the first time

local function Both()
    return ns.Get("swingTimer") == true and ns.Get("swingBoth") == true
end

local function Pair()
    if pair then return pair end
    pair = CreateFrame("Frame", nil, weave.bar)
    pair:SetAllPoints(weave.bar)
    pair:SetFrameLevel(weave.bar:GetFrameLevel() + 2)
    pair.track = pair:CreateTexture(nil, "BACKGROUND")
    pair.track:SetAllPoints()
    local function Half(top)
        local half = CreateFrame("StatusBar", nil, pair)
        if top then
            half:SetPoint("TOPLEFT")
            half:SetPoint("BOTTOMRIGHT", pair, "RIGHT", 0, .5)
        else
            half:SetPoint("TOPLEFT", pair, "LEFT", 0, -.5)
            half:SetPoint("BOTTOMRIGHT")
        end
        half:SetMinMaxValues(0, 1)
        half:SetValue(0)
        return half
    end
    pair.ranged, pair.melee = Half(true), Half(false)
    -- A black line between them.
    pair.split = pair:CreateTexture(nil, "OVERLAY")
    pair.split:SetPoint("LEFT")
    pair.split:SetPoint("RIGHT")
    pair.split:SetHeight(1)
    pair.split:SetColorTexture(0, 0, 0, 1)
    -- The wind-up, at the right end of the Auto Shot half.
    pair.windup = pair.ranged:CreateTexture(nil, "OVERLAY")
    pair.windup:SetPoint("TOPRIGHT")
    pair.windup:SetPoint("BOTTOMRIGHT")
    pair:Hide()
    C.pair = pair -- (for the tests)
    return pair
end

-- Both halves in the bar's texture: Auto Shot in the swing timer's colour,
-- melee paler, the wind-up red.
local function PaintPair()
    local p = Pair()
    local texture = Style:BarTexture()
    if p.texture ~= texture then
        p.texture = texture
        p.ranged:SetStatusBarTexture(texture)
        p.melee:SetStatusBarTexture(texture)
    end
    p.track:SetColorTexture(Style:TrackColour())
    local c = C:SwingColour()
    p.ranged:SetStatusBarColor(c[1], c[2], c[3], 1)
    p.melee:SetStatusBarColor(c[1] + (1 - c[1]) * PALER, c[2] + (1 - c[2]) * PALER, c[3] + (1 - c[3]) * PALER, 1)
    p.windup:SetColorTexture(RED[1], RED[2], RED[3], .85)
end

-- One half: filling to its next swing, held full a moment once run out,
-- empty with none. True while it still has something to show.
local function Fill(half, kind, now)
    local s = both[kind]
    if s and now - s.finish >= HOLD then
        both[kind], s = nil, nil
    end
    if not s then
        half:SetMinMaxValues(0, 1)
        half:SetValue(0)
        return false
    end
    half:SetMinMaxValues(0, s.total)
    half:SetValue(math.min(s.total, s.total - (s.finish - now)))
    return true
end

-- Its look: the swing timer's, the bow's icon, no name or time.
local function DressWeave()
    C:SwingLook(weave)
    PaintPair()
    weave.icon:SetTexture(C:WeaponIcon(true))
    weave.bar.name:SetText("")
    weave.bar.time:SetText("")
end

local function TickBoth()
    -- Off: nothing made, nothing ticking.
    if not Both() then
        if pair then pair:Hide() end
        weave.drawn = nil
        weave:SetAlpha(0)
        weave:SetScript("OnUpdate", nil)
        return
    end
    local now = GetTime()
    local p = Pair()
    if not weave.drawn then
        weave.drawn = true
        DressWeave()
    end
    local shooting = Fill(p.ranged, "ranged", now)
    local swinging = Fill(p.melee, "melee", now)
    if not (Both() and (shooting or swinging or Always())) then
        p:Hide()
        weave.drawn = nil
        weave:SetAlpha(0)
        weave:SetScript("OnUpdate", nil)
        return
    end
    local width, length = p:GetWidth(), both.ranged and both.ranged.total or lastShot
    p.windup:SetShown(length ~= nil and type(width) == "number" and width > 0)
    if p.windup:IsShown() then p.windup:SetWidth(math.max(1, math.min(1, WINDUP / length) * width)) end
    p:Show()
    weave:SetAlpha(1)
    -- Shown always with nothing swinging: nothing ticks while it waits.
    if not (shooting or swinging) then weave:SetScript("OnUpdate", nil) end
end

local function WakeWeave()
    if not weave then return end
    weave:SetScript("OnUpdate", TickBoth)
    TickBoth()
end

local function Tick()
    local now = GetTime()
    if cast then
        local bar, left = row.bar, math.max(0, cast.finish - now)
        bar:SetValue(cast.channel and left or math.min(cast.total, now - cast.start))
        if cast.batch then
            bar.time:SetText(Clock(left + cast.batch.left * cast.total))
        else
            C:Time(bar.time, left, cast.total)
        end
        return
    end
    if fading then
        local gone = now - fading
        if gone < HOLD + FADE then
            if gone > HOLD then row:SetAlpha(1 - (gone - HOLD) / FADE) end
            return
        end
        fading = nil
        Handover(now)
    end
    -- Together: swings are the weaving bar's, so this one holds casts only.
    if Both() then
        swing, swingEnd, drawn = nil, nil, nil
        row:SetAlpha(0)
        row:SetScript("OnUpdate", nil)
        return
    end
    if swing then
        if drawn ~= "swing" then DrawSwing() end
        local left = swing.finish - now
        if left > 0 then
            row.bar:SetValue(swing.total - left)
            C:Time(row.bar.time, left, swing.total)
            return
        end
        -- Run out with no new swing yet: full and held, then it fades, so it
        -- never blinks out between shots.
        row.bar:SetValue(swing.total)
        C:Time(row.bar.time, 0, swing.total)
        swing, swingEnd = nil, swing.finish
    end
    -- Shown always, a swing run out is held, then empties without fading.
    local always = Always()
    if swingEnd and drawn == "swing" then
        local gone = now - swingEnd
        if gone < HOLD + (always and 0 or FADE) then
            row:SetAlpha((not always and gone > HOLD) and 1 - (gone - HOLD) / FADE or 1)
            return
        end
    end
    swingEnd, drawn = nil, nil
    if always then return Idle() end
    -- Nothing left to show: no more work each frame.
    row:SetAlpha(0)
    row:SetScript("OnUpdate", nil)
end

local function Wake()
    row:SetScript("OnUpdate", Tick)
    Tick()
end

-- No cast on the bar any more; a swing timer carries on.
local function DropCast()
    if not (cast or fading) then return end
    cast, fading = nil, nil
    HideMarks()
    C:Lag(row, nil)
    Handover(GetTime())
    Wake()
end

local function DropSwing()
    swing, swingEnd = nil, nil
    both.ranged, both.melee = nil, nil
    WakeWeave()
    if drawn == "swing" or drawn == "idle" then
        drawn = nil
        Wake()
    end
end

-- Whatever's on the bar now, restyled after a choice changes.
local function Restyle()
    if weave and weave.drawn then DressWeave() end
    if drawn == "swing" or drawn == "idle" then
        C:SwingLook(row)
    else
        C:Look(row, drawn == "channel", drawn == "broken")
    end
end

-- Casting ------------------------------------------------------------------------------

local function Begin(channel, fresh)
    local previous = cast
    local keep = cast and not cast.channel and not channel and cast.batch
    local name, text, texture, startMS, endMS, id, tradeSkill, spell, _
    if channel then
        name, text, texture, startMS, endMS, _, _, spell = UnitChannelInfo("player")
    else
        name, text, texture, startMS, endMS, tradeSkill, id = UnitCastingInfo("player")
    end
    if Open(name) and not name then return end
    if not (Open(startMS) and Open(endMS) and Open(id)) then
        DropCast()
        Native(true)
        return
    end
    Native(false)
    -- Edit Mode may have moved Blizzard's bar since the last cast.
    if fresh and ns.Get("castNative") then C:Place() end
    local start, finish = startMS / 1000, endMS / 1000
    cast, fading = { channel = channel, id = id, start = start, finish = finish, total = math.max(.001, finish - start) }, nil
    -- A delay keeps the batch's count; only a new cast asks the game again.
    if not channel then
        if fresh then cast.batch = Batch(tradeSkill) else cast.batch = keep or nil end
        if not Open(text) then cast.batch = nil end
    end
    -- A channel's ticks: a pushback (not fresh) keeps the moments its start gave.
    if channel and ns.Get("castTicks") and Open(spell) and CHANNEL_TICKS[spell] then
        local ticks = CHANNEL_TICKS[spell]
        local same = not fresh and previous and previous.channel and previous.spell == spell and previous.ticks
        cast.spell, cast.ticks = spell, ticks
        cast.tickStart = same and previous.tickStart or start
        cast.period = same and previous.period or cast.total / ticks
    end
    drawn = channel and "channel" or "cast"
    C:Look(row, channel)
    row.bar:SetMinMaxValues(0, cast.total)
    row.icon:SetTexture(texture)
    if cast.batch then
        row.bar.name:SetFormattedText("%s %d / %d", text, cast.batch.index, cast.batch.total)
    elseif channel then
        -- A channel's own name: the game's text for one is just "Channeling".
        row.bar.name:SetText(name)
    else
        row.bar.name:SetText(text)
    end
    PlaceMarks()
    -- Its latency, while that's on: timed from your press as it starts; a
    -- delay or pushback keeps what it had.
    local waited = fresh and sent and GetTime() - sent
    if fresh then sent = nil end
    if not ns.Get("castLatency") then
        cast.lag = nil
    elseif fresh then
        -- Forever starts a cast on your screen as you press it, so the time
        -- between is often nothing: then the game's own figure.
        cast.lag = waited and waited >= LAG_SHORTEST and waited < LAG_LONGEST and waited or NetLag()
    elseif previous and previous.channel == channel and previous.lag then
        cast.lag = previous.lag
    else
        cast.lag = NetLag()
    end
    ShowLag()
    row:SetAlpha(1)
    row:SetScript("OnUpdate", Tick)
    Tick()
end

-- Finished: full, then it fades.
local function Done()
    if not cast.channel then row.bar:SetValue(cast.total) end
    cast, fading = nil, GetTime()
    HideMarks()
end

-- Interrupted or failed: full and red, saying so, then it fades.
local function Broken(text)
    local channel, total = cast.channel, cast.total
    cast, fading = nil, GetTime()
    HideMarks()
    C:Lag(row, nil)
    drawn = "broken"
    C:Look(row, channel, true)
    row.bar:SetValue(total)
    row.bar.name:SetText(text)
    row.bar.time:SetText("")
end

local INTERRUPT_TEXT, FAIL_TEXT = INTERRUPTED or "Interrupted", FAILED or "Failed"

function C:Event(event, id, interruptedBy)
    if not row then return end
    -- You pressed a spell: its latency is timed from now.
    if event == "UNIT_SPELLCAST_SENT" then
        sent = GetTime()
        return
    end
    -- A new world or weapon: the last swing is over.
    if event == "PLAYER_ENTERING_WORLD" or event == "WEAPON_SLOT_CHANGED" then DropSwing() end
    if event == "WEAPON_SLOT_CHANGED" or not ns.Get("castBar") then return end
    if event == "PLAYER_ENTERING_WORLD" then
        local channelling, casting = UnitChannelInfo("player"), UnitCastingInfo("player")
        if not Open(channelling) or channelling then
            Begin(true)
        elseif not Open(casting) or casting then
            Begin(false)
        else
            DropCast()
        end
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_DELAYED" then
        Begin(false, event == "UNIT_SPELLCAST_START")
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        Begin(true, event == "UNIT_SPELLCAST_CHANNEL_START")
    elseif not cast then
        return
    elseif event == "UNIT_SPELLCAST_STOP" then
        if not cast.channel and Open(id) and id == cast.id then Done() end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if cast.channel then
            if not Open(interruptedBy) or interruptedBy ~= nil then Broken(INTERRUPT_TEXT) else Done() end
        end
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        if not cast.channel and Open(id) and id == cast.id then
            Broken(event == "UNIT_SPELLCAST_FAILED" and FAIL_TEXT or INTERRUPT_TEXT)
        end
    end
end

-- Swinging -----------------------------------------------------------------------------

-- The game's PLAYER_SWING: the seconds until the next swing, and which hand
-- (0 main hand, 1 off hand, 2 ranged). The newest main hand or ranged swing
-- shows, filling until the next; the off hand doesn't. A swing the game keeps
-- secret is skipped, never guessed at.
function C:Swing(duration, kind)
    if not (row and ns.Get("swingTimer")) then return end
    if not (Open(duration) and Open(kind)) then return end
    if (kind ~= 0 and kind ~= 2) or type(duration) ~= "number" or not (duration > 0 and duration < LONGEST) then return end
    -- Each kind kept too, for Melee and Auto Shot together.
    both[kind == 2 and "ranged" or "melee"] = { total = duration, finish = GetTime() + duration }
    if kind == 2 then lastShot = duration end
    swing, swingEnd = { ranged = kind == 2, total = duration, finish = GetTime() + duration }, nil
    lastRanged = kind == 2
    -- Together: the weaving bar's, never this one's.
    if Both() then
        swing = nil
        return WakeWeave()
    end
    -- A cast keeps the spot until it's gone.
    if not (cast or fading) then DrawSwing() end
    Wake()
end

-- Auto-attack or Auto Shot switched off (the target died, you stopped, or
-- changed target): that swing isn't coming, so the bar stops where it is and
-- fades instead of filling on. The other kind of swing carries on.
function C:SwingStopped(ranged)
    -- Together: that half empties now; the other carries on.
    if row and both[ranged and "ranged" or "melee"] then
        both[ranged and "ranged" or "melee"] = nil
        if weave and weave.drawn then WakeWeave() end
    end
    if not (row and swing) or swing.ranged ~= ranged then return end
    swing = nil
    if drawn == "swing" then
        swingEnd = GetTime()
        row.bar.time:SetText("")
        Wake()
    end
end

-- Tick sound ---------------------------------------------------------------------------
-- A sound as each tick of a channelled spell lands (Cast bar page, None by
-- default), so you can hear Drain Life or Mind Flay tick without watching the
-- bar. The same moments as the tick marks, from the same data, whether your
-- own cast bar is on or not: it listens on a frame of its own. A pushback
-- drops the ticks past the channel's new end; cut short, no more sound.
local LATE = .25 -- seconds: a tick heard any later than this (a loading screen, a stutter) is skipped
local heard -- the channel being listened to: its start, end, ticks, period and the next tick due
local ear

-- With Sound Effects, at the game's own volume: one of the pulse's sounds.
function C:PlayTick(key)
    local kit = ns.Pulse and ns.Pulse.SOUNDS[key or ns.Get("castTickSound")]
    if kit and PlaySound then pcall(PlaySound, kit, "SFX") end
end

local function StopListening()
    heard = nil
    if ear then ear:SetScript("OnUpdate", nil) end
end

-- Each tick whose moment has come, once; the listening stops after the last.
local function Listen()
    local now = GetTime()
    while heard and heard.next <= heard.ticks do
        local at = heard.start + heard.next * heard.period
        if at > now then return end
        if at > heard.finish + .05 then break end
        if now - at <= LATE then C:PlayTick() end
        heard.next = heard.next + 1
    end
    StopListening()
end

-- The channel as the game gives it: a new one starts listening, an update
-- (a pushback) moves its end and keeps its ticks' moments. An update for a
-- channel not heard from its start (a sound picked partway through) stays
-- silent: its start is all that's left to time the ticks by, and a pushback
-- has already shortened it.
local function Hear(fresh)
    if ns.Get("castTickSound") == "none" then return StopListening() end
    local name, _, _, startMS, endMS, _, _, spell = UnitChannelInfo("player")
    if not (Open(name) and Open(startMS) and Open(endMS) and Open(spell)) then return StopListening() end
    if not (name and CHANNEL_TICKS[spell]) then return StopListening() end
    if not fresh and not (heard and heard.spell == spell) then return StopListening() end
    local start, finish = startMS / 1000, endMS / 1000
    if fresh then
        local ticks = CHANNEL_TICKS[spell]
        heard = { spell = spell, start = start, ticks = ticks, period = math.max(.001, finish - start) / ticks, next = 1 }
    end
    heard.finish = finish
    ear:SetScript("OnUpdate", Listen)
    Listen()
end

-- The channel over. Run to its end, its last tick (due about now, at its
-- end) is heard. Cut short (moving, another spell, the target gone: the game
-- names no one for those either) or broken off, nothing more.
local function Unheard(interruptedBy)
    if not heard then return end
    if Open(interruptedBy) and interruptedBy == nil and heard.next <= heard.ticks then
        local at = heard.start + heard.next * heard.period
        local now = GetTime()
        if at <= heard.finish + .05 and heard.finish - at <= LATE and math.abs(at - now) <= LATE then C:PlayTick() end
    end
    StopListening()
end

function C:Hear(event, interruptedBy)
    if not ear then return end
    if event == "UNIT_SPELLCAST_CHANNEL_STOP" then return Unheard(interruptedBy) end
    Hear(event == "UNIT_SPELLCAST_CHANNEL_START")
end

-- Its place ----------------------------------------------------------------------------

-- How much room it takes under the display while the cast bar or the swing
-- timer is on. None once it's been set free to drag anywhere.
function C:Room()
    if ns.Get("castFree") or ns.Get("castNative") then return nil end
    -- The weaving bar under the cast bar: room for both.
    if ns.Get("castBar") and Both() then return 2 * ns.Get("castHeight") + PAD end
    if ns.Get("castBar") or ns.Get("swingTimer") then return ns.Get("castHeight") end
    return nil
end

-- The weaving bar against the cast bar: in its spot while the cast bar is
-- off, else just under it (just over it while it goes above the display),
-- as wide. Anchored to it, so it moves as the cast bar does, dragged too.
local function PlaceWeave()
    if not weave then return end
    weave:ClearAllPoints()
    if not ns.Get("castBar") then
        weave:SetAllPoints(row)
    elseif ns.Get("castAbove") and not (ns.Get("castFree") or ns.Get("castNative")) then
        weave:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 0, PAD)
        weave:SetPoint("BOTTOMRIGHT", row, "TOPRIGHT", 0, PAD)
    else
        weave:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, -PAD)
        weave:SetPoint("TOPRIGHT", row, "BOTTOMRIGHT", 0, -PAD)
    end
end

-- How far from the display it hangs, under it or over it: Gap on the Cast
-- bar page (a player's idea, 15 Dec 2026), 4 as it always was. At 0 its own
-- 1px edge goes on the restyle's edge round the display, one line between
-- them, or just outside the display's bars without the restyle. None while
-- the display takes no room.
local function Gap(display)
    if not (display.height > 0) then return 0 end
    return math.max(ns.Get("castGap"), EDGE - (display.edge or 0))
end

-- A bar's shadow kept off the display's bars (Style:ShowDecor's flat side):
-- side "TOP" under the display, "BOTTOM" over it, room the space from its
-- edge to the display's bars; nil all round. Once it's been fitted the
-- shadow changes at once; before, its first fit does it.
local function Flat(frame, side, room)
    local decor = frame.decor
    if decor.flat == side and decor.cap == room then return end
    decor.flat, decor.cap = side, room
    if frame.fit.shadow ~= nil then Style:ShowDecor(decor, false, frame.fit.shadow ~= "off") end
end

-- And for a layout's stack (Layout.lua L:Stack), with its row right
-- against the display.
function C:Gap(display)
    return Gap(display)
end

-- Where Blizzard's own cast bar is, from the middle of the screen. Only read,
-- never moved, so Edit Mode still places it. If the game can't say, where it
-- was last read, or the dragged spot before that.
local nativeX, nativeY

local function ReadNative(frame)
    local x, y = frame:GetCenter()
    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if not (Open(x) and Open(y) and Open(scale) and x and y) then return nil end
    local cx, cy = UIParent:GetCenter()
    return x * scale - cx, y * scale - cy
end

local function NativeSpot()
    local frame = _G.PlayerCastingBarFrame
    if frame then
        local ok, x, y = pcall(ReadNative, frame)
        if ok and x and y then
            nativeX, nativeY = math.floor(x + .5), math.floor(y + .5)
        end
    end
    return nativeX or ns.Get("castX"), nativeY or ns.Get("castY")
end

-- How wide the bar is under or over the display. Its own edges, round its
-- icon too, go on the restyle's, so the whole bar is exactly as wide as the
-- display you see, at any Size and while it's switched off (its width still
-- takes them in). Without the restyle they sit where its edges would, just
-- outside the display's bars, like the combo points'. A width of your own:
-- the whole bar you see, still centred on the display.
local function Width(display)
    local width = display.width
    if (display.edge or 0) > 0 then width = width - 2 * EDGE end
    if ns.Get("castOwnWidth") then width = ns.Get("castWidth") - 2 * EDGE end
    return width >= 40 and width or ALONE.width
end

-- Its shadow kept off the display's bars while it's right against the
-- display (touching) at a Gap under the usual 4 (and the weaving bar's, in
-- its spot while the cast bar is off); at 4 and wider, or apart from the
-- display, it goes all round as it always has. up: over the display.
local function Shade(display, up, touching)
    if not (row and weave) then return end
    local close = touching and display.height > 0 and ns.Get("castGap") < ns.CAST_GAP[3]
    local side = close and (up and "BOTTOM" or "TOP") or nil
    local room = close and Gap(display) + (display.edge or 0) or nil
    Flat(row, side, room)
    local alone = not ns.Get("castBar")
    Flat(weave, alone and side or nil, alone and room or nil)
end

-- A row of a layout's stack (Layout.lua L:Stack): its edge nearest the
-- display at y, from the middle of the screen (up: over the display, its
-- foot at y), centred on the display, as wide as it. touching: right against
-- the display, with no row between them. Its room, or nil while it has no
-- row (off, dragged anywhere or at Blizzard's spot).
function C:PlaceAt(display, up, y, touching)
    local height = self:Room()
    if not height then return nil end
    -- Being dragged, it's left to the mouse till it's let go.
    if row and not row.dragging then
        row:ClearAllPoints()
        row:SetPoint(up and "BOTTOM" or "TOP", UIParent, "CENTER", display.x, y)
        row:SetWidth(Width(display))
    end
    PlaceWeave()
    Shade(display, up, touching)
    return height
end

-- Puts the bar under the display (and its combo points), or over it if that's
-- chosen, as wide as it, and gives back where the next row starts: under the
-- bar, or under the display while the bar is off or over it. With the display
-- switched off it sits where that was, under the combo points if they stay up
-- there (the display's height is their room then: Layout.lua L:Display).
-- Dragged anywhere or at Blizzard's spot, it goes there instead.
function C:Under(display)
    local bottom = display.y - display.height / 2
    local height = self:Room()
    local free, native = ns.Get("castFree"), ns.Get("castNative")
    if not (height or free or native) then return bottom end
    if not (free or native) then
        local pad, above = Gap(display), ns.Get("castAbove")
        self:PlaceAt(display, above, above and display.y + display.height / 2 + pad or bottom - pad, true)
        return above and bottom or bottom - pad - height
    end
    if row and not row.dragging then
        row:ClearAllPoints()
        if native then
            local x, y = NativeSpot()
            row:SetPoint("CENTER", UIParent, "CENTER", x, y)
        else
            row:SetPoint("CENTER", UIParent, "CENTER", ns.Get("castX"), ns.Get("castY"))
        end
        row:SetWidth(Width(display))
    end
    PlaceWeave()
    Shade(display, false, false)
    return bottom
end

-- Without a layout: under the display on its own, or where it would be.
-- Combo points staying up with the display switched off go in its spot
-- first, the bar under them (Resource.lua R:PlaceAway); never seen, they
-- take their room where the bar goes alone.
function C:Place()
    local display = ns.Layout and ns.Layout:Display()
    if not display then
        local room = ns.Resource and ns.Resource:AwayRoom()
        display = room and { x = ALONE.x, y = ALONE.y, width = ALONE.width, height = room, edge = ALONE.edge } or ALONE
    end
    if ns.Resource then ns.Resource:PlaceAway(display) end
    self:Under(display)
end

-- Dragging it anywhere (Cast bar page, off by default) ---------------------------------

local mover -- the box to drag it by, made the first time it's needed
local pageOpen = false -- the Cast bar page is showing

-- Keeps where the bar's middle is now, from the middle of the screen.
local function KeepSpot()
    local x, y = row:GetCenter()
    local cx, cy = UIParent:GetCenter()
    if not (x and y and cx and cy) then return end
    ns.Set("castX", math.floor(x - cx + .5))
    ns.Set("castY", math.floor(y - cy + .5))
end

-- Lets go of the bar being dragged, where it is now.
local function LetGo()
    if not (row and row.dragging) then return end
    row.dragging = nil
    row:StopMovingOrSizing()
    if row.SetUserPlaced then row:SetUserPlaced(false) end
    if ns.Snap then ns.Snap:Finish(row) end -- Snap to grid (Layout page)
    KeepSpot()
    C:Place()
end

-- A frame of its own beside the bar, not on it: the bar stays see-through
-- between casts.
local function MakeMover()
    mover = CreateFrame("Frame", nil, UIParent)
    mover:SetPoint("TOPLEFT", row, "TOPLEFT", -4, 4)
    mover:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 4, -4)
    mover:SetFrameLevel(row:GetFrameLevel() + 20)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover.fill = mover:CreateTexture(nil, "BACKGROUND")
    mover.fill:SetAllPoints()
    mover.fill:SetColorTexture(.25, .55, 1, .45)
    mover.label = mover:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    mover.label:SetPoint("CENTER")
    mover.label:SetText("Cast bar")
    mover:SetScript("OnDragStart", function()
        row.dragging = true
        row:SetMovable(true)
        row:SetClampedToScreen(true)
        row:StartMoving()
        if ns.Snap then ns.Snap:Begin(row) end
    end)
    mover:SetScript("OnDragStop", LetGo)
    -- Hidden mid-drag, it never hears the mouse let go.
    mover:SetScript("OnHide", LetGo)
    mover:Hide()
    C.mover = mover
    if ns.Snap then ns.Snap:Track(row) end -- lined up with when a bar is dragged
end

-- The box shows while it's set free and either the Cast bar page is open or
-- the bars are unlocked. Nothing is made for anyone who never ticks it.
function C:ShowMover()
    local show = row ~= nil and row:IsShown() and ns.Get("castFree") == true and not ns.Get("castNative")
        and (pageOpen or (ns.Bars ~= nil and ns.Bars:IsUnlocked()))
    if not show and not mover then return end
    if not mover then MakeMover() end
    mover:SetShown(show and true or false)
end

function C:PageOpen(open)
    pageOpen = open
    self:ShowMover()
end

-- Ticking it starts from where the bar is now, so nothing jumps.
function C:SetFree(on)
    if on and row then KeepSpot() end
    ns.Set("castFree", on and true or false)
    if on then ns.Set("castNative", false) end
end

-- At Blizzard's own cast bar's spot, or dragged: one or the other.
function C:SetNative(on)
    ns.Set("castNative", on and true or false)
    if on then ns.Set("castFree", false) end
end

-- After a choice changes: shown or not (Blizzard's bar back while the cast
-- bar is off), restyled, and the rows moved to make room or close up.
function C:Apply()
    if not row then return end
    -- (Retail has no swing event, so no swing timer there: audit 31 Dec 2026.)
    local casts, swings = ns.Get("castBar") == true, ns.Get("swingTimer") == true and not ns.RETAIL
    row:SetShown(casts or swings)
    if not casts then DropCast() end
    if not swings then DropSwing() end
    Native(not casts)
    -- Always show switched on or off: the empty swing timer up, or gone.
    if not (cast or fading or swing or swingEnd) and (drawn == "idle" or Always()) then
        drawn = nil
        Wake()
    end
    -- Melee and Auto Shot together: the weaving bar up or gone, and swings
    -- off this bar or back on it.
    local together = Both()
    weave:SetShown(together)
    if together ~= weaveWas then
        weaveWas = together
        if not (cast or fading) then
            drawn = nil
            Wake()
        end
        WakeWeave()
    end
    Restyle()
    if ns.Layout then ns.Layout:Stack() else self:Place() end
    -- A channel's marks, and the latency zone, as just chosen.
    if cast and cast.ticks then PlaceMarks() end
    ShowLag()
    self:ShowMover()
    -- Show queued spell's icon beside it, gone with it (ResourceExtras.lua).
    if ns.ResourceExtras and ns.ResourceExtras.Queue then ns.ResourceExtras:Queue() end
end

function C:Start()
    if self.started then return end
    self.started = true
    row = self:Make(UIParent)
    row:SetAlpha(0)
    weave = self:Make(UIParent)
    weave:SetAlpha(0)
    self.weave = weave -- (for the tests)
    -- A channel's tick marks and the latency zone move with the bar's width
    -- (a layout, the display's size).
    row.bar:SetScript("OnSizeChanged", function()
        if not cast then return end
        if cast.ticks then PlaceMarks() end
        ShowLag()
    end)
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
        "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START",
        "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
        events:RegisterUnitEvent(event, "player")
    end
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    -- Forever's own swing events; a client without them just has no swing timer.
    pcall(events.RegisterEvent, events, "PLAYER_SWING")
    pcall(events.RegisterEvent, events, "WEAPON_SLOT_CHANGED")
    -- Auto-attack and Auto Shot switching off.
    pcall(events.RegisterEvent, events, "PLAYER_LEAVE_COMBAT")
    pcall(events.RegisterEvent, events, "STOP_AUTOREPEAT_SPELL")
    -- Retail's empowered casts (an Evoker's Fire Breath, held in stages):
    -- Blizzard's own bar draws those, shown for them, ours back after.
    pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_EMPOWER_START", "player")
    pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_EMPOWER_STOP", "player")
    events:SetScript("OnEvent", function(_, event, ...)
        if event == "UNIT_SPELLCAST_EMPOWER_START" then
            if ns.Get("castBar") == true then
                DropCast()
                Native(true)
            end
        elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" then
            if ns.Get("castBar") == true then Native(false) end
        elseif event == "PLAYER_SWING" then
            C:Swing(...)
        elseif event == "PLAYER_LEAVE_COMBAT" or event == "STOP_AUTOREPEAT_SPELL" then
            C:SwingStopped(event == "STOP_AUTOREPEAT_SPELL")
        else
            local _, id, _, interruptedBy = ...
            C:Event(event, id, interruptedBy)
            if event:find("^UNIT_SPELLCAST_CHANNEL_") then C:Hear(event, interruptedBy) end
        end
    end)
    ear = CreateFrame("Frame")
    self.row, self.ear = row, ear
    self:Apply()
end
