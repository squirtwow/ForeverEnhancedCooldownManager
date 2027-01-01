-- The look shared by Blizzard's restyled Cooldown Manager and the addon's own
-- bars: square icon art zoomed past its built-in bevel with no frame around
-- it, big bold countdown numbers, and bars in a colour of your choice. The
-- font and the bars' texture can be chosen too, on the Look page.
local _, ns = ...

local S = {}
ns.Style = S

S.FLAT = "Interface\\Buttons\\WHITE8X8"
-- Colours for Blizzard's Tracked Bars; "class" (not listed) is your class colour.
S.BAR_COLOURS = {
    orange = { 1, .5, .25 }, -- Blizzard's own
    charcoal = { .36, .38, .41 },
    blue = { .24, .55, .88 },
    green = { .38, .74, .30 },
    purple = { .6, .43, .91 },
}
-- A bar colour by its key; "class" is your class colour, and a Custom
-- colour's "#rrggbb" (ns.ColourKey) itself.
function S:BarColour(key)
    if key == "class" then
        local _, class = UnitClass("player")
        local colour = class and (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class)
            or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
        if colour then return { colour.r, colour.g, colour.b } end
    end
    return S.BAR_COLOURS[key] or ns.HexColour(key) or S.BAR_COLOURS.orange
end
S.TRACK = { .08, .08, .09, .85 } -- behind a bar's fill
S.ZOOM = { .08, .92, .08, .92 } -- trims the icon art's own bevelled edge

-- The fills a bar can have, as chosen on the Look page: flat colour, or one
-- of the game's own bar textures, each tinted in the bar's colour.
S.BAR_TEXTURES = {
    flat = S.FLAT,
    classic = "Interface\\TargetingFrame\\UI-StatusBar", -- the unit frames' bars
    raid = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill", -- the raid frames' health bars
    skills = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar", -- the character sheet's skill bars
}

function S:BarTexture()
    return S.BAR_TEXTURES[ns.Get("barTexture")] or S.FLAT
end

-- The fonts the numbers and text can be in: the game's own, so every player
-- has them. Friz Quadrata is the /ccm window's too. Game font is the one the
-- rest of the game is in, for its language: Friz Quadrata in English, a
-- Chinese, Korean or Cyrillic one where the others can't write the names.
-- Then the three free fonts shipped with the addon (Media\Fonts, each with
-- its licence beside it); should the game not find one, Face below writes
-- in Friz Quadrata instead.
S.FONTS = {
    friz = "Fonts\\FRIZQT__.TTF",
    arial = "Fonts\\ARIALN.TTF",
    morpheus = "Fonts\\MORPHEUS.ttf",
    skurri = "Fonts\\skurri.ttf",
    barlow = ns.MEDIA .. "Fonts\\BarlowSemiCondensed-SemiBold.ttf",
    saira = ns.MEDIA .. "Fonts\\SairaSemiCondensed-SemiBold.ttf",
    fira = ns.MEDIA .. "Fonts\\FiraSansCondensed-SemiBold.ttf",
    -- (Its file name as it came, beside its ReadMe.txt: neither may be changed.)
    accidental = ns.MEDIA .. "Fonts\\AccidentalPresidency\\accid___.ttf",
}
local FONT = S.FONTS.friz
S.FONTS.game = type(STANDARD_TEXT_FONT) == "string" and STANDARD_TEXT_FONT ~= "" and STANDARD_TEXT_FONT or FONT
local THICK = 16 -- from this size up, a heavier outline
local made = {}

function S:FontFile()
    return S.FONTS[ns.Get("font")] or FONT
end

-- Puts a font in file at its size, or in Friz Quadrata should the game ever
-- refuse file, so the text never goes blank.
local function Face(font, file, size, flags)
    if file ~= FONT then
        local ok, done = pcall(font.SetFont, font, file, size, flags)
        if ok and done ~= false then return end
    end
    font:SetFont(FONT, size, flags)
end

local function Outline(size)
    return size >= THICK and "THICKOUTLINE" or "OUTLINE"
end

-- The countdown's own outline (Icon details, a player's idea): Thick as
-- always (the heavier one from 16 up), Thin (the light one at every size)
-- or None, with a soft shadow in its place so the numbers stay readable.
local function CountdownFlags(size, way)
    way = way or ns.Get("countdownOutline")
    if way == "thin" then return "OUTLINE" end
    if way == "none" then return "" end
    return Outline(size)
end

local function CountdownShadow(font, way)
    if (way or ns.Get("countdownOutline")) == "none" then
        font:SetShadowColor(0, 0, 0, .9)
        font:SetShadowOffset(1, -1)
    else
        font:SetShadowOffset(0, 0)
    end
end

-- An outlined font of the given size, made once and shared. No drop shadow,
-- so the numbers stay crisp over bright icon art.
function S:Font(size)
    size = math.max(8, math.floor(size + .5))
    local name = "FECMFont" .. size
    if not made[size] then
        local font = CreateFont(name)
        Face(font, self:FontFile(), size, Outline(size))
        font:SetShadowOffset(0, 0)
        font:SetTextColor(1, 1, 1)
        made[size] = font
    end
    return name
end

-- The same, but always in the face key (one of S.FONTS) whatever the Look
-- page's font, for text with a font of its own: the resource display's
-- health and power text. Made once and shared; a new Look page font leaves
-- them be.
local own = {}

function S:FontIn(key, size)
    local file = S.FONTS[key]
    if not file then return self:Font(size) end
    size = math.max(8, math.floor(size + .5))
    local name = "FECMFont" .. key .. size
    if not own[name] then
        local font = CreateFont(name)
        Face(font, file, size, Outline(size))
        font:SetShadowOffset(0, 0)
        font:SetTextColor(1, 1, 1)
        own[name] = font
    end
    return name
end

-- A countdown in a colour of its own (Icon details): a font for each size,
-- made once and shared, so counts and keys in that size keep theirs.
local numbers = {}

-- A new font chosen: every font made so far takes it, and the text drawn in
-- them follows by itself: countdowns, counts and keys, your cast bar, and
-- Blizzard's restyled icons and Tracked Bars, with nothing set on them again.
function S:ApplyFont()
    local file = self:FontFile()
    for size, font in pairs(made) do Face(font, file, size, Outline(size)) end
    for _, font in pairs(numbers) do Face(font, file, font.fontSize, CountdownFlags(font.fontSize, font.outlineKey)) end
end

-- Spell names under icons: the game's own small text (in Friz Quadrata or
-- Game font), or a copy of it in the font chosen, the same size and shadow.
local NAMES = "GameFontHighlightSmall"
local names

function S:NameFont()
    local file, small = self:FontFile(), _G[NAMES]
    if file == FONT or ns.Get("font") == "game" or not (small and small.GetFont) then return NAMES end
    if not names then
        names = CreateFont("FECMNames")
        names:CopyFontObject(small)
    end
    local _, size, flags = small:GetFont()
    Face(names, file, size or 10, flags or "")
    return "FECMNames"
end

-- Each font's name in its own face, for the Look page to pick from.
local samples = {}

function S:SampleFont(key)
    local name = "FECMSample" .. key
    if not samples[key] then
        local font = CreateFont(name)
        Face(font, S.FONTS[key] or FONT, 11, "")
        font:SetShadowOffset(1, -1)
        samples[key] = font
    end
    return name
end

-- Countdown numbers about half the icon's height, times the size picked in
-- Icon details (or percent: a spell's own size, settings per spell); stacks
-- and counts smaller.
function S:CountdownSize(iconSize, percent)
    local size = math.max(11, iconSize * .5)
    percent = percent or ns.Get("countdownSize")
    if percent ~= 100 then size = size * percent / 100 end
    return math.floor(size + .5)
end

-- A countdown font in a colour of its own, made once for its size (and
-- face, for a spell's own font: settings per spell) and shared. file: the
-- face, nil to follow the Look page's.
local spellNumbers = {} -- in a spell's own font: by name

local function Coloured(store, slot, name, file, size, key)
    -- Each outline is a font of its own (its name says which), as the game
    -- takes a countdown's font when it's handed one: a new outline is a new
    -- font to hand over, not the same one changed.
    local way = ns.Get("countdownOutline")
    if way ~= "thick" then slot, name = way .. slot, name .. way end
    local font = store[slot]
    if not font then
        font = CreateFont(name)
        font.fontSize, font.outlineKey = size, way
        Face(font, file or S:FontFile(), size, CountdownFlags(size, way))
        CountdownShadow(font, way)
        store[slot] = font
    end
    if font.colourKey ~= key then
        font.colourKey = key
        local colour = ns.CountColour(key)
        font:SetTextColor(colour[1], colour[2], colour[3])
    end
    return name
end

-- The countdown's font: the shared one for its size while the numbers are
-- white, as they always were; in another colour (Icon details), that
-- size's own font in that colour. look: a spell's own font and size
-- (settings per spell, ns.SpellLook), each in place of the Look page's, or
-- nil, which is exactly as before. stacked: a buff icon, its countdown
-- smaller while Big stacks in the middle is ticked (S:BigStacks).
function S:Countdown(iconSize, look, stacked)
    if self:BigStacks(stacked) then look = { font = look and look.font, size = S.SMALL_COUNTDOWN } end
    local size, key = self:CountdownSize(iconSize, look and look.size), ns.ColourKey("countdownColour")
    local own = look and S.FONTS[look.font] and look.font or nil
    -- White with the Thick outline: the shared fonts, exactly as always.
    local plain = key == "white" and ns.Get("countdownOutline") == "thick"
    if own then
        if plain then return self:FontIn(own, size) end
        size = math.max(8, size)
        local name = "FECMCountdown" .. own .. size
        return Coloured(spellNumbers, name, name, S.FONTS[own], size, key)
    end
    if plain then return self:Font(size) end
    size = math.max(8, size)
    -- (Kept by size, so a new Look page font reaches them: S:ApplyFont.)
    return Coloured(numbers, size, "FECMCountdown" .. size, nil, size, key)
end

-- A look's fields as one word, to tell whether an icon's changed.
function S:LookKey(look)
    if not look then return "" end
    return tostring(look.font or "") .. "/" .. tostring(look.size or "")
end

function S:Count(iconSize)
    return self:Font(math.max(12, iconSize * .36))
end

-- A Debuffs bar icon's tick count (Buffs.lua): smaller, so in its corner it
-- stays clear of the countdown, times the size picked for it (percent).
function S:Ticks(iconSize, percent)
    return self:Font(iconSize * .28 * (percent or 100) / 100)
end

function S:Zoom(texture)
    texture:SetTexCoord(S.ZOOM[1], S.ZOOM[2], S.ZOOM[3], S.ZOOM[4])
end

-- Borders and shadows --------------------------------------------------------------
-- Around each icon or around a whole bar, as chosen on the Look page: a 1px
-- black border on the edge, and a soft shadow fading out past it. Both are
-- rings of plain colour, so they stay sharp at any size.
local SHADOW = { .55, .35, .18, .07 } -- the shadow's rings, from the inside out

-- A 1px black ring of four strips, hidden until placed and shown.
local function Ring(owner, layer, sublevel, alpha)
    local ring = {}
    for i = 1, 4 do
        ring[i] = owner:CreateTexture(nil, layer, nil, sublevel)
        ring[i]:SetColorTexture(0, 0, 0, alpha)
        ring[i]:Hide()
    end
    return ring
end

-- Puts a ring round region, `out` pixels outside its edge. With a flat side
-- ("TOP" or "BOTTOM", S:ShowDecor), its two ends reach no further past that
-- edge than cap.
local function Place(ring, region, out, flat, cap)
    local up = flat == "TOP" and math.min(out, cap) or out
    local down = flat == "BOTTOM" and math.min(out, cap) or out
    local top, bottom, left, right = ring[1], ring[2], ring[3], ring[4]
    top:ClearAllPoints()
    top:SetPoint("BOTTOMLEFT", region, "TOPLEFT", -(out + 1), out)
    top:SetPoint("BOTTOMRIGHT", region, "TOPRIGHT", out + 1, out)
    top:SetHeight(1)
    bottom:ClearAllPoints()
    bottom:SetPoint("TOPLEFT", region, "BOTTOMLEFT", -(out + 1), -out)
    bottom:SetPoint("TOPRIGHT", region, "BOTTOMRIGHT", out + 1, -out)
    bottom:SetHeight(1)
    left:ClearAllPoints()
    left:SetPoint("TOPRIGHT", region, "TOPLEFT", -out, up)
    left:SetPoint("BOTTOMRIGHT", region, "BOTTOMLEFT", -out, -down)
    left:SetWidth(1)
    right:ClearAllPoints()
    right:SetPoint("TOPLEFT", region, "TOPRIGHT", out, up)
    right:SetPoint("BOTTOMLEFT", region, "BOTTOMRIGHT", out, -down)
    right:SetWidth(1)
end

-- Shows or hides a ring's four sides, but for a flat side's when it would
-- reach past cap (a ring `out` pixels out).
local function Show(ring, shown, out, flat, cap)
    local skip = flat and out + 1 > cap and (flat == "TOP" and 1 or 2) or nil
    for i, strip in ipairs(ring) do strip:SetShown(shown and i ~= skip) end
end

-- The rings themselves, on the decor's owner, all hidden.
local function Rings(decor)
    local owner = decor.owner
    decor.border, decor.shadow = Ring(owner, "BORDER", -8, 1), {}
    for i, alpha in ipairs(SHADOW) do decor.shadow[i] = Ring(owner, "BACKGROUND", -8, alpha) end
    decor.borderShown, decor.shadowShown = false, false
end

-- The pieces for one icon or bar, on owner around region. inset: how far
-- inside region the icon art's edge is. Both are off unless chosen, so the
-- rings (20 textures) are only made the first time either is shown; now
-- makes them at once (an icon of Blizzard's aura container, which only
-- takes art as it's made).
function S:Decor(owner, region, inset, now)
    local decor = { owner = owner, region = region, inset = inset or 0 }
    if now then Rings(decor) end
    return decor
end

-- Whether the border and the shadow go round each icon ("icon") or round
-- whole bars ("bar"), as chosen. own: for your bars' icons, which skip
-- both while drawn like Blizzard's (Icons, below): square rings fight its
-- rounded frame. Blizzard's restyled icons, the cast bar and the Look
-- page's own preview ask without it, so they keep them.
function S:DecorFor(scope, own)
    if own and self:Rounded() then return false, false end
    return ns.Get("iconBorder") == scope, ns.Get("iconShadow") == scope
end

-- Shows or hides the border and the shadow; the shadow starts outside the
-- border when both show. Only what changed is set: the rings are placed
-- again when where they go changes (and not while both are off), and shown
-- or hidden when that changes. Blizzard's rows ask on every relayout, your
-- cast bar on every cast. A flat side (decor.flat "TOP" or "BOTTOM", only
-- room for decor.cap pixels there: your cast bar close to the display,
-- CastBar.lua) keeps the shadow's rings off what's there: a ring that won't
-- fit loses that side, and every ring's ends stop at the cap.
function S:ShowDecor(decor, border, shadow)
    if not decor then return end
    border, shadow = border and true or false, shadow and true or false
    if not decor.border then
        if not (border or shadow) then return end
        Rings(decor)
    end
    local region, inset, flat, cap = decor.region, decor.inset, decor.flat, decor.cap
    local start = -inset
    local first = start + (border and 1 or 0) -- the shadow's first ring
    local reshow = false
    if (border or shadow) and (decor.placed ~= region or decor.placedInset ~= inset or decor.placedBorder ~= border
        or decor.placedFlat ~= flat or decor.placedCap ~= cap) then
        -- A flat side, or one just gone: which sides show may change too.
        reshow = flat ~= nil or decor.placedFlat ~= nil
        decor.placed, decor.placedInset, decor.placedBorder, decor.placedFlat, decor.placedCap = region, inset, border, flat, cap
        Place(decor.border, region, start)
        for i, ring in ipairs(decor.shadow) do Place(ring, region, first + i - 1, flat, cap) end
    end
    if decor.borderShown ~= border then
        decor.borderShown = border
        Show(decor.border, border)
    end
    if decor.shadowShown ~= shadow or reshow then
        decor.shadowShown = shadow
        for i, ring in ipairs(decor.shadow) do Show(ring, shadow, first + i - 1, flat, cap) end
    end
end

-- Icons ----------------------------------------------------------------------------
-- Icon details' Icons (a player's idea: Blizzard's look with Swap with my
-- form): your bars' icons square as always, or drawn like Blizzard's
-- Cooldown Manager icons in the game's own art, on the addon's own frames
-- (nothing of Blizzard's is touched): the whole icon art rounded by its
-- mask, in its frame, with its swipe, and its shadow while out of range.
-- Each icon keeps a kit of its pieces; the mask, frame and shadow are only
-- made the first time Blizzard is picked.
S.BLIZZARD_MASK = "UI-HUD-CoolDownManager-Mask"
S.BLIZZARD_FRAME = "UI-HUD-CoolDownManager-IconOverlay"
S.BLIZZARD_RANGE = "UI-CooldownManager-OORshadow"
S.BLIZZARD_SWIPE = "Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe"
S.AURA_SWIPE = { 1, .95, .57, .7 } -- Blizzard's gold swipe over a buff or debuff of the spell's that's up
-- How far the art reaches past the icon, as a share of its size. 0: an icon
-- of size N is Blizzard's own size-N icon (its art the icon, its frame as
-- far out as Blizzard's). Blizzard's mask leaves a little of the edge empty,
-- and Blizzard's own rows sit 4 closer than their spacing says to close it
-- (its GetAdditionalPaddingOffset); your Spacing stays as set, and the
-- Blizzard choice's hover says so.
local ART_OUT = 0
local NAME_GAP = 3 -- names under an icon: this far under it, or under Blizzard's frame

-- Whether your icons are drawn like Blizzard's.
function S:Rounded()
    return ns.Get("iconStyle") == "blizzard"
end

-- How far Blizzard's frame reaches past an icon's art of size (across, then
-- up and down): its own 9,8 at 50, 8,7 at 40 and 6,5 at 30, and in step
-- between and past them.
function S:FrameOut(size)
    return math.floor(2 + .15 * size), math.floor(1 + .15 * size)
end

-- How far an icon of size drawn like Blizzard's reaches: its art past the
-- icon (out), then Blizzard's frame past the art (across, up and down).
local function Reach(size)
    local out = math.floor(size * ART_OUT + .5)
    local x, y = S:FrameOut(size + 2 * out)
    return out, x, y
end

-- How much lower names go under an icon of size drawn like Blizzard's (0
-- while square): under Blizzard's frame. Bars.lua and Layout.lua leave that
-- much more room under a row of icons with names.
function S:NameDrop(size)
    if not self:Rounded() then return 0 end
    local out, _, y = Reach(size)
    return out + y
end

-- The pieces Blizzard's look adds, hidden, on the kit's owner (the art's own
-- frame, where its mask must be): the mask, the frame round the art, and the
-- shadow out of range over both. Under any text on the owner (a key).
-- Should the game refuse any of them (an aura container's icon, say), that
-- icon stays square, its bar working as before, and /ccm debug says why.
local function Pieces(kit)
    local ok, err = pcall(function()
        local owner, art = kit.owner, kit.art
        local mask = owner:CreateMaskTexture()
        mask:SetAtlas(S.BLIZZARD_MASK)
        mask:SetAllPoints(art)
        local frame = owner:CreateTexture(nil, "OVERLAY", nil, -2)
        frame:SetAtlas(S.BLIZZARD_FRAME)
        frame:Hide()
        local range = owner:CreateTexture(nil, "OVERLAY", nil, -1)
        range:SetAtlas(S.BLIZZARD_RANGE)
        range:SetAllPoints(art)
        range:SetVertexColor(1, 1, 1, .5)
        range:Hide()
        kit.mask, kit.frame, kit.range = mask, frame, range
    end)
    if ok then return end
    kit.refused = true
    if not S.shapeError then S.shapeError = tostring(err) end
end

-- The mask on the art or off it. Refused (as above), the art stays whole
-- under the frame.
local function Mask(kit, on)
    local art = kit.art
    local ok, err = pcall(on and art.AddMaskTexture or art.RemoveMaskTexture, art, kit.mask)
    if ok then
        kit.masked = on
    elseif not S.shapeError then
        S.shapeError = tostring(err)
    end
end

-- For /ccm debug: what the game refused of Blizzard's look, if anything.
function S:ShapeReport()
    return S.shapeError and (" (refused: " .. S.shapeError .. ")") or ""
end

-- One icon's kit. owner: the frame its art (a texture) is on and fills;
-- cooldowns: the sweeps over the art. Made square, as every icon is; now
-- makes the pieces at once (an aura container's icon, which only takes art
-- as it's made). label: the name under the owner (placed NAME_GAP under it),
-- moved under Blizzard's frame while drawn like Blizzard's.
function S:ShapeKit(owner, art, cooldowns, now, label)
    local kit = { owner = owner, art = art, cooldowns = cooldowns or {}, rounded = false, swipe = S.FLAT, label = label }
    if now then Pieces(kit) end
    return kit
end

-- A sweep made later (the global cooldown's, a weapon enchant's time), in
-- the kit's swipe now.
function S:Sweep(kit, cooldown)
    table.insert(kit.cooldowns, cooldown)
    cooldown:SetSwipeTexture(kit.swipe)
end

-- Out of range (far) or not: Blizzard's shadow over the icon while it's
-- drawn like Blizzard's. Only a change is set.
function S:Far(kit, far)
    kit.far = far
    local shown = far == true and kit.rounded == true
    if kit.range and kit.farShown ~= shown then
        kit.farShown = shown
        kit.range:SetShown(shown)
    end
end

-- A spot gone from sight with its art (the Debuffs bar's greyed spots with
-- no enemy): Blizzard's frame round it goes too. Only a change is set.
function S:Away(kit, away)
    away = away == true
    if kit.away == away then return end
    kit.away = away
    if kit.frame then kit.frame:SetShown(kit.rounded and not away) end
end

-- The part of an icon's art an icon shows: whole while rounded, zoomed past
-- its bevel while square, then (Icon height: ratio, its height over its
-- width) its long side cut back evenly at both ends, so the art keeps its
-- shape on an icon wider or taller than square rather than stretching.
-- Left, right, top, bottom.
function S:Coords(ratio, rounded)
    local left, right, top, bottom = 0, 1, 0, 1
    if not rounded then left, right, top, bottom = S.ZOOM[1], S.ZOOM[2], S.ZOOM[3], S.ZOOM[4] end
    ratio = ratio or 1
    if ratio < 1 then
        local middle, half = (top + bottom) / 2, (bottom - top) * ratio / 2
        top, bottom = middle - half, middle + half
    elseif ratio > 1 then
        local middle, half = (left + right) / 2, (right - left) / ratio / 2
        left, right = middle - half, middle + half
    end
    return left, right, top, bottom
end

-- Retail's cooldown icons, sharp (as the Totems bar's, Totems.lua SharpFit;
-- Squirt, 1 Jan 2027: "can the icons be better quality?"): the game's icon
-- art is 64 dots across, so a square icon 44 to 60 of the screen's pixels
-- wide shows that many of them, one dot a pixel, not squeezed. How many, or
-- nil: drawn as before. Only kits marked fine (Bars.lua's icons). To undo:
-- take that mark off.
local ART = 64
function S:Dots(kit)
    if not (ns.RETAIL and kit.fine and kit.size) or kit.rounded or (kit.ratio or 1) ~= 1 then return nil end
    local _, tall = nil, nil
    if GetPhysicalScreenSize then _, tall = GetPhysicalScreenSize() end
    local scale = kit.owner:GetEffectiveScale()
    if type(tall) ~= "number" or tall <= 0 or type(scale) ~= "number" or scale <= 0 then return nil end
    local dots = math.floor(kit.size * scale * tall / 768 + .5)
    return dots >= 44 and dots <= 60 and dots or nil
end

-- The art's coordinates as it's drawn now: whole while rounded, zoomed past
-- its bevel while square (again after new art: the Layout page's tiles),
-- cropped for its icon's height (S:Coords).
function S:Crop(kit)
    local ratio = kit.ratio or 1
    local dots = self:Dots(kit)
    kit.dots = dots
    if dots then
        local from = math.floor((ART - dots) / 2)
        return kit.art:SetTexCoord(from / ART, (from + dots) / ART, from / ART, (from + dots) / ART)
    end
    if ratio == 1 then
        if kit.rounded then kit.art:SetTexCoord(0, 1, 0, 1) else self:Zoom(kit.art) end
        return
    end
    kit.art:SetTexCoord(self:Coords(ratio, kit.rounded))
end

-- Draws an icon as picked at size (its frame's; nil keeps the last), or
-- square whatever's picked (square: a Layout page tile too small or empty).
-- ratio: its height over its width (Icon height; nil keeps the last, 1 at
-- first), its art cropped to it; drawn like Blizzard's, the mask and frame
-- stretch with the icon. Only a change is set, and nothing at all while it
-- stays square.
function S:Shape(kit, size, square, ratio)
    if not kit then return end
    kit.size = size or kit.size
    local cropped = kit.ratio or 1
    kit.ratio = ratio or cropped
    local rounded = not square and kit.size ~= nil and self:Rounded()
    if rounded and not (kit.mask or kit.refused) then Pieces(kit) end
    if kit.refused then rounded = false end
    if kit.rounded == rounded and (not rounded or kit.drawn == kit.size) then
        if kit.ratio ~= cropped or self:Dots(kit) ~= kit.dots then self:Crop(kit) end
        return
    end
    kit.rounded = rounded
    local art, owner = kit.art, kit.owner
    art:ClearAllPoints()
    local drop = 0
    if rounded then
        local out, x, y = Reach(kit.size)
        kit.drawn, drop = kit.size, out + y
        art:SetPoint("TOPLEFT", owner, "TOPLEFT", -out, out)
        art:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", out, -out)
        if not kit.masked then Mask(kit, true) end
        local frame = kit.frame
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", art, "TOPLEFT", -x, y)
        frame:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", x, -y)
        frame:SetShown(kit.away ~= true)
    else
        kit.drawn = nil
        art:SetAllPoints(owner)
        if kit.masked then Mask(kit, false) end
        if kit.frame then kit.frame:Hide() end
    end
    if kit.label then
        kit.label:ClearAllPoints()
        kit.label:SetPoint("TOP", owner, "BOTTOM", 0, -(NAME_GAP + drop))
    end
    self:Crop(kit)
    self:Far(kit, kit.far)
    -- New swipe art, and its colour (Icon details) again: the game can set
    -- a swipe white with new art.
    local swipe = rounded and S.BLIZZARD_SWIPE or S.FLAT
    if kit.swipe ~= swipe then
        kit.swipe = swipe
        local colour, alpha = self:Swipe()
        for _, cooldown in ipairs(kit.cooldowns) do
            cooldown:SetSwipeTexture(swipe)
            cooldown:SetSwipeColor(colour[1], colour[2], colour[3], alpha)
        end
    end
end

-- Darkness and thick edges ---------------------------------------------------------
-- Two choices on the Look page for your cast bar and swing timer, combo
-- points, the resource display and Blizzard's Tracked Bars: how dark the
-- empty part of each bar is, and a 2px edge instead of 1px. Both off by
-- default, so the bars look as they always have. The fill never changes.
local SHEEN = .16 -- Glass's shine

-- How far the empty part goes from today's track (0) to solid black (1).
function S:Darkness()
    return ns.Get("barDarkness") / 100
end

-- The track behind a bar's fill: S.TRACK (Block's warmer one while Block is
-- the design), that far toward solid black.
function S:TrackColour()
    local dark, track = self:Darkness(), self:Block() and S.BLOCK_TRACK or S.TRACK
    local keep = 1 - dark
    return track[1] * keep, track[2] * keep, track[3] * keep, track[4] + (1 - track[4]) * dark
end

-- Glass's shine on a bar: `over`, the bar's own shine texture across its top
-- half (or a strip `height` tall along its top), and while the bars are
-- darkened `rest` too, so the shine splits where the fill ends: `over` stops
-- there, and `rest` covers the empty part, fading as the darkness grows, so a
-- dark bar's empty part stays dark. Nothing else goes over the empty part,
-- so Blizzard's heal prediction on the health bar still shows. Unsplit,
-- `over` runs the whole bar as the shine always has.
local function Span(sheen, fill)
    local bar, height, over, rest = sheen.bar, sheen.height, sheen.over, sheen.rest
    local stop = fill or bar
    over:ClearAllPoints()
    over:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    if height then
        over:SetPoint("TOPRIGHT", stop, "TOPRIGHT", 0, 0)
    else
        over:SetPoint("BOTTOMRIGHT", stop, "RIGHT", 0, 0)
    end
    if not fill then return end
    rest:ClearAllPoints()
    rest:SetPoint("TOPLEFT", fill, "TOPRIGHT", 0, 0)
    if height then
        rest:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, 0)
    else
        rest:SetPoint("BOTTOMRIGHT", bar, "RIGHT", 0, 0)
    end
end

-- The shine on bar, from its own texture `over`, placed as it always was.
-- The empty part's is only made the first time the bars are darkened, so
-- nothing more is made while darkness stays at 0.
function S:Sheen(bar, over, height)
    return { bar = bar, over = over, height = height }
end

-- Shows the shine for Glass (glass true), split where the fill ends while
-- the bars are darkened. It's anchored again only when that changes or the
-- fill does (a new texture can bring a new one), and the empty part's shine
-- set only when the darkness changes. A bar that can't say where its fill
-- is keeps the whole shine.
function S:ShowSheen(sheen, glass)
    local dark = self:Darkness()
    local fill = glass and dark > 0 and sheen.bar:GetStatusBarTexture() or nil
    if fill ~= sheen.fill then
        sheen.fill = fill
        if fill and not sheen.rest then
            sheen.rest = sheen.bar:CreateTexture(nil, "OVERLAY", nil, -8)
            if sheen.height then sheen.rest:SetHeight(sheen.height) end
        end
        Span(sheen, fill)
    end
    sheen.over:SetShown(glass)
    if sheen.rest then sheen.rest:SetShown(fill ~= nil) end
    if not fill then return end
    local alpha = SHEEN * (1 - dark)
    if sheen.alpha ~= alpha then
        sheen.alpha = alpha
        sheen.rest:SetColorTexture(1, 1, 1, alpha)
    end
end

-- Thick edges: a second pixel just inside region's 1px edge (a bar's, or an
-- icon's beside one), so every size and gap stays as it is. Over the fill,
-- the art, Glass's shine and Split's box, under any text. Its four strips
-- are only made the first time it shows, as the borders' rings are.
function S:InnerEdge(owner, region)
    return { owner = owner, region = region, r = 0, g = 0, b = 0, shown = false }
end

-- Shown while Thick edges is on (and shown isn't false: its icon is
-- hidden), in colour like the edge it thickens. Only what changed is set.
function S:ShowInnerEdge(ring, colour, shown)
    local thick = shown ~= false and ns.Get("thickEdges") == true
    if thick and not ring[1] then
        for i, strip in ipairs(Ring(ring.owner, "OVERLAY", -5, 1)) do ring[i] = strip end
        Place(ring, ring.region, -1)
    end
    if thick and (ring.r ~= colour[1] or ring.g ~= colour[2] or ring.b ~= colour[3]) then
        ring.r, ring.g, ring.b = colour[1], colour[2], colour[3]
        for _, strip in ipairs(ring) do strip:SetColorTexture(colour[1], colour[2], colour[3], 1) end
    end
    if ring.shown ~= thick then
        ring.shown = thick
        Show(ring, thick)
    end
end

-- Block ----------------------------------------------------------------------------
-- The fourth Design on the Look page, beside Glass, Split and Outline: each
-- bar in its colour with no shine, in a 1px black edge with a thin warm
-- line just inside it, on a warmer dark track, and Blizzard's Tracked Bars
-- slimmer (Skin.lua). The icons beside the bars (the Tracked Bars', your
-- cast bar's) get the same warm line. The line sits over the fill and under
-- any text, one pixel in, or two with Thick edges (inside that second black
-- pixel). Its four strips are only made the first time Block shows.
S.BLOCK_TRACK = { .11, .085, .075, .92 } -- Block's track: a warm near-black
local BLOCK_LINE = { 1, .84, .59, .35 } -- its line: a soft warm cream

function S:Block()
    return ns.Get("barStyle") == "block"
end

-- thin: on a bar that never takes Thick edges (Raid Timers'), always one pixel in.
function S:BlockLine(owner, region, thin)
    return { owner = owner, region = region, thin = thin, shown = false }
end

-- Shown while Block is the design (and shown isn't false: its icon is
-- hidden), placed again only when Thick edges changes. Only what changed is set.
function S:ShowBlockLine(line, shown)
    local on = shown ~= false and self:Block()
    if on then
        if not line[1] then
            for i = 1, 4 do
                local strip = line.owner:CreateTexture(nil, "OVERLAY", nil, -6)
                strip:SetColorTexture(BLOCK_LINE[1], BLOCK_LINE[2], BLOCK_LINE[3], BLOCK_LINE[4])
                strip:Hide()
                line[i] = strip
            end
        end
        local inset = not line.thin and ns.Get("thickEdges") == true and -2 or -1
        if line.inset ~= inset then
            line.inset = inset
            Place(line, line.region, inset)
        end
    end
    if line.shown ~= on then
        line.shown = on
        Show(line, on)
    end
end

-- Colour fade ----------------------------------------------------------------------
-- A tick on the Look page that works with any design: each bar's fill fades
-- left to right from a deeper shade of its colour into a lighter one. The
-- named colours each have a pair of their own (Orange, Purple and Blue as
-- Forever Enhanced XP Bar's fills); any other colour (your class's, a
-- Custom one, Blizzard's own on the resource display, the cast bar's gold)
-- is taken a step deeper and a step lighter. Only colours go in, never a
-- bar's values. A vertex colour wipes a gradient in the game, so it's put on
-- again each time the bar's colour is (S:FillColour). A colour the game
-- keeps secret stays flat, and should the game refuse a gradient (an error,
-- kept quietly for /ccm debug), every bar stays flat for the session.
local FADE_DEEP, FADE_LIGHT = .8, .4 -- any other colour: this much of it, and this far to white
local FADES = { -- deeper, then lighter
    [S.BAR_COLOURS.orange] = { { .94, .51, .12 }, { 1, .75, .24 } },
    [S.BAR_COLOURS.purple] = { { .42, .42, .97 }, { .77, .43, .97 } },
    [S.BAR_COLOURS.blue] = { { .23, .5, .94 }, { .5, .77, 1 } },
    [S.BAR_COLOURS.green] = { { .18, .62, .29 }, { .48, .88, .54 } },
    [S.BAR_COLOURS.charcoal] = { { .23, .24, .27 }, { .48, .5, .55 } },
}
local fadeRefused = false

-- Whether bars fade now: ticked, and the game hasn't refused one.
function S:Fades()
    return ns.Get("colourFade") == true and not fadeRefused
end

-- colour's two ends: the deeper one (left), then the lighter one.
function S:FadeEnds(colour)
    local pair = FADES[colour]
    if pair then return pair[1], pair[2] end
    local r, g, b = colour[1], colour[2], colour[3]
    return { r * FADE_DEEP, g * FADE_DEEP, b * FADE_DEEP },
        { r + (1 - r) * FADE_LIGHT, g + (1 - g) * FADE_LIGHT, b + (1 - b) * FADE_LIGHT }
end

local function Gradient(texture, from, to, alpha)
    texture:SetGradient("HORIZONTAL", CreateColor(from[1], from[2], from[3], alpha), CreateColor(to[1], to[2], to[3], alpha))
end

-- A status bar's fill in colour, alpha as see-through as it is (Outline's
-- .45), flat, then faded over that while Colour fade is ticked. True when
-- it's faded. The flat colour goes on first, so it's what shows wherever a
-- fade doesn't.
function S:FillColour(bar, colour, alpha)
    alpha = alpha or 1
    bar:SetStatusBarColor(colour[1], colour[2], colour[3], alpha)
    if not self:Fades() or type(CreateColor) ~= "function" then return false end
    if issecretvalue and (issecretvalue(colour[1]) or issecretvalue(colour[2]) or issecretvalue(colour[3])) then return false end
    local fill = bar:GetStatusBarTexture()
    if not fill then return false end
    local from, to = self:FadeEnds(colour)
    local ok, err = pcall(Gradient, fill, from, to, alpha)
    if ok then return true end
    fadeRefused = true
    S.fadeError = tostring(err)
    bar:SetStatusBarColor(colour[1], colour[2], colour[3], alpha)
    return false
end

-- Keybinds -------------------------------------------------------------------------
-- The key that casts an icon's spell, in one corner or along one edge of its
-- art, sized with the icon. Your bars, Blizzard's icons and the Look page's
-- preview all draw it here, so they always match.
local KEY_SHARE = .3 -- automatic size: this share of the icon art's size (36 -> 11, below the count's 13)
local KEY_MIN = 8 -- smallest readable text; also S:Font's floor
local KEY_GLYPH = .75 -- how tall numbers and capitals draw, as a share of the font size
local KEY_EDGE = 2 -- from the icon art's edge
local KEY_GAP = 1 -- between the key and the countdown's numbers
S.KEY_COLOUR = { .9, .9, .9 } -- near white, just under the countdown's pure white
local KEY_POINTS = { -- point on the art, x/y offset direction (times KEY_EDGE), justification
    BOTTOM = { "BOTTOM", 0, 1, "CENTER" }, TOP = { "TOP", 0, -1, "CENTER" },
    TOPLEFT = { "TOPLEFT", 1, -1, "LEFT" }, TOPRIGHT = { "TOPRIGHT", -1, -1, "RIGHT" },
}

-- The key's automatic size on an icon: a share of its art, times the size chosen.
local function Wanted(art, scale)
    return math.floor(art * KEY_SHARE * scale / 100 + .5)
end

-- Size for an icon's key, and how far its countdown moves to stay clear (+ up for a
-- bottom key, - down for a top one). art: the icon art's size; countdown: its font size.
function S:KeyFit(art, countdown, position, scale)
    local half = KEY_GLYPH * countdown / 2
    local room = art / 2 - half -- edge to the countdown's numbers
    local most = math.floor((art - 2 * half - KEY_EDGE - KEY_GAP - 1) / KEY_GLYPH) -- countdown moved as far as it may go
    local size = Wanted(art, scale)
    size = math.max(KEY_MIN, math.min(size, most))
    local need = KEY_EDGE + KEY_GLYPH * size + KEY_GAP - room
    local lift = need > 0 and math.ceil(need) or 0
    if position ~= "BOTTOM" then lift = -lift end
    return size, lift
end

-- Whether a key reads on an icon this small, whatever size is chosen: the icon is
-- at least as big as the smallest your bars can have, where KeyFit still fits it
-- inside the art and clear of the countdown. The Layout page's small drawing of
-- your bars leaves it off on smaller tiles, rather than draw a smudge; on the rest
-- the size chosen only resizes it, as on your bars.
function S:KeyReadable(art)
    return art >= ns.BAR_LIMITS.size[1]
end

-- The addon's own text for a key, on parent (a frame above the icon's sweep), hidden until it has one.
function S:KeyText(parent)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetFontObject(self:Font(KEY_MIN))
    text:SetTextColor(S.KEY_COLOUR[1], S.KEY_COLOUR[2], S.KEY_COLOUR[3])
    text:SetWordWrap(false)
    text:SetJustifyH("CENTER")
    text:SetWidth(20)
    text:SetPoint("BOTTOM", parent, "BOTTOM", 0, KEY_EDGE)
    text:Hide()
    return text -- no height: a FontString shorter than its font draws nothing
end

-- Places and sizes it as chosen; returns the countdown's lift (0 with keybinds off), which
-- S:KeyRoom only gives an icon that shows a key.
function S:KeyLook(text, region, art, countdown)
    local position = ns.Get("keybindPosition")
    local size, lift = self:KeyFit(art, countdown, position, ns.Get("keybindSize"))
    local at = KEY_POINTS[position] or KEY_POINTS.BOTTOM
    text:SetFontObject(self:Font(size))
    text:SetTextColor(S.KEY_COLOUR[1], S.KEY_COLOUR[2], S.KEY_COLOUR[3])
    -- One line as wide as the art: a long key is cut short, as Blizzard's own are.
    text:SetWidth(math.max(1, art - 2 * KEY_EDGE))
    text:SetJustifyH(at[4])
    text:ClearAllPoints()
    text:SetPoint(at[1], region, at[1], at[2] * KEY_EDGE, at[3] * KEY_EDGE)
    return ns.Get("keybinds") and lift or 0
end

-- The key, or nothing (no key, or keybinds off). Text only: safe in combat.
-- Returns whether it shows, for where the icon's count goes.
function S:SetKey(text, key)
    local shown = ns.Get("keybinds") and key ~= nil or false
    text:SetText(key or "")
    text:SetShown(shown)
    return shown
end

-- Whether an icon's count goes top-right: only while its own key shows along the bottom.
function S:CountUp(keyed)
    return keyed == true and ns.Get("keybinds") == true and ns.Get("keybindPosition") == "BOTTOM"
end

-- Room for the key: the count goes top-right while the icon's key shows along the bottom (keyed),
-- bottom-right otherwise, as on an icon with no key; the countdown's numbers move by lift, only
-- on an icon that shows a key (keyed): one with none keeps them in its middle.
-- box/inset: where the count sits; around: what the numbers sit on (S:NumbersAt).
-- stacked: a buff icon (S:BigStacks), its numbers in its own spot.
function S:KeyRoom(count, box, inset, numbers, around, lift, keyed, stacked)
    if count and box then
        count:ClearAllPoints()
        if self:CountUp(keyed) then
            count:SetPoint("TOPRIGHT", box, "TOPRIGHT", -inset, -inset)
        else
            count:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -inset, inset)
        end
    end
    if numbers and around then self:NumbersAt(numbers, around, keyed == true and lift or 0, stacked) end
end

-- Icon details ---------------------------------------------------------------------
-- The Look page's Icon details: the cooldown swipe's colour and how much of
-- the icon shows through it, the countdown numbers' size, colour and spot,
-- and a line along the swipe's edge. At the defaults the icons look as they
-- always have: a 70% black swipe, white numbers half the icon's height in
-- its middle, and no edge line on your bars (Blizzard's keep their own).
S.SWIPE_COLOURS = { black = { 0, 0, 0 }, white = { 1, 1, 1 } }
local UNTINTED = { 1, 1, 1 } -- the game's own edge line
local SPOT_EDGE = 1 -- a countdown in a corner or along an edge: this far in from the art's edge
local SPOTS = { -- x and y offset directions (times SPOT_EDGE), from the spot's own point on the icon
    TOPLEFT = { 1, -1 }, TOP = { 0, -1 }, TOPRIGHT = { -1, -1 },
    BOTTOMLEFT = { 1, 1 }, BOTTOM = { 0, 1 }, BOTTOMRIGHT = { -1, 1 },
}

-- A swipe colour by its key: black, white, a bar colour or Custom's "#rrggbb".
function S:SwipeColour(key)
    return S.SWIPE_COLOURS[key] or self:BarColour(key)
end

-- The swipe as picked: its colour, and how much of it shows (1 solid).
function S:Swipe()
    return self:SwipeColour(ns.ColourKey("swipeColour")), (100 - ns.Get("swipeSeeThrough")) / 100
end

-- The edge line's tint by its key: none for the game's own line, else a bar
-- colour or Custom's "#rrggbb".
function S:EdgeColour(key)
    if key == "game" then return UNTINTED end
    return self:BarColour(key)
end

-- Whether the swipe or its edge line differ from the defaults: until they
-- do, Blizzard's icons are left exactly as Blizzard draws them.
function S:SwipeChanged()
    return ns.Get("swipeColour") ~= ns.DEFAULTS.swipeColour or ns.Get("swipeSeeThrough") ~= ns.DEFAULTS.swipeSeeThrough
        or ns.Get("swipeEdge") == true
end

-- Timer text (a player's idea): the countdown's numbers as the game writes
-- them (2:52), or in whole minutes rounded up and then seconds under a
-- minute (3m, 2m, 1m, then 59s). Only through the cooldown's own setters: a
-- formatter of the game's, made once, and the game's switch from 1:31 to a
-- count of minutes moved down to a minute. At the default nothing is set on
-- any cooldown; one changed and set back gets the game's own again (no
-- formatter, and the switch where the game keeps it, read once off a
-- cooldown of the addon's own made for that, never off Blizzard's).
local MINUTE = 60
local formatter -- minutes then seconds; false once the game can't make it
local gameSwitch -- the game's own switch; false once it can't be read
local timed = setmetatable({}, { __mode = "k" }) -- cooldowns showing minutes then seconds

local function Formatter()
    if formatter ~= nil then return formatter or nil end
    formatter = false
    local util, enum = C_StringUtil, Enum
    if type(util) ~= "table" or type(util.CreateSecondsFormatter) ~= "function" or type(enum) ~= "table"
        or not (enum.SecondsFormatterAbbreviation and enum.SecondsFormatterInterval and enum.SecondsFormatterRounding) then
        return nil
    end
    -- The rest are finishing touches: one the game turns down leaves the others.
    local function Try(made, method, value)
        local done, err = pcall(function() made[method](made, value) end)
        if not done and not S.timerError then S.timerError = method .. ": " .. tostring(err) end
    end
    local ok, made = pcall(function()
        local made = util.CreateSecondsFormatter()
        made:SetDefaultAbbreviation(enum.SecondsFormatterAbbreviation.OneLetter) -- 3 m, 59 s
        if enum.SecondsFormatterIntervalWhitespace then -- 3m, 59s (a few languages keep the space)
            Try(made, "SetStripIntervalWhitespace", enum.SecondsFormatterIntervalWhitespace.Strip)
        end
        made:SetDesiredUnitCount(1) -- 3m, not 2m 52s
        Try(made, "SetMinInterval", enum.SecondsFormatterInterval.Seconds)
        Try(made, "SetRounding", enum.SecondsFormatterRounding.RoundUp) -- as the game counts: 0.4 left reads 1s
        Try(made, "SetCanRoundUpLastUnit", true) -- 2:52 reads 3m until 2:00 reads 2m
        Try(made, "SetCanRoundUpIntervals", true) -- 59.6 seconds reads 1m, not 60s
        return made
    end)
    if ok and made then formatter = made end
    if not ok then S.timerError = tostring(made) end
    return formatter or nil
end

local function GameSwitch()
    if gameSwitch ~= nil then return gameSwitch or nil end
    gameSwitch = false
    local made, probe = pcall(CreateFrame, "Cooldown")
    if not (made and probe) then return nil end
    probe:SetSize(1, 1)
    probe:Hide()
    if type(probe.GetCountdownAbbrevThreshold) ~= "function" then return nil end
    local ok, value = pcall(probe.GetCountdownAbbrevThreshold, probe)
    if ok and not (issecretvalue and issecretvalue(value)) and type(value) == "number" then gameSwitch = value end
    return gameSwitch or nil
end

-- For /ccm debug: how Timer text went, once it has been picked.
function S:TimerReport()
    if formatter == nil and gameSwitch == nil then return "" end
    return (" (formatter %s, game's switch %s%s)"):format(formatter and "made" or formatter == false and "none" or "not made",
        tostring(gameSwitch), S.timerError and ("; " .. S.timerError) or "")
end

-- Warn at N seconds left (a player's idea: Siphon Life with 3 seconds left;
-- Buffs.lua F:Warns): an aura icon's countdown turns red from N seconds
-- left. Its time is secret in a fight, so the game picks the colour: a
-- number rule of the game's set as the cooldown's formatter, out of combat,
-- that writes each stretch of time as the Timer text picked does (the
-- game's 2:52 or 3m, 2m, 1m, then 59s), in red under N. One rule set is
-- made for each format and number of seconds, and shared.
local warned = setmetatable({}, { __mode = "k" }) -- warned cooldowns: their seconds
local warnFormatters = {} -- by format and seconds; false where the game can't make it
local RED = "|cffff4040"

-- Each stretch of time and how it's written, from its first second (from).
-- noClock: the game's 2:52 left out, written in minutes (if the game turns
-- down a rule with two numbers).
-- decimals: under this many seconds, tenths of a second (2.3), as Icon
-- details' Decimals asks; 0 or nil for none.
local function Segments(minutes, switch, noClock, decimals)
    local rounding = Enum.NumericRuleFormatRounding
    local up, down = rounding.Up, rounding.Down
    local function In(div) return { { div = div, step = 1, rounding = up } } end
    local tenths = type(decimals) == "number" and decimals > 0 and decimals or nil
    if minutes then
        -- From 59 seconds, as Timer text's own: 59.6 seconds reads 1m, not 60s.
        local segments = { { from = tenths or 0, format = "%ds", step = 1, rounding = up },
            { from = 59, format = "%dm", components = In(60) }, { from = 59 * 60, format = "%dh", components = In(3600) } }
        if tenths then table.insert(segments, 1, { from = 0, format = "%.1f", step = .1, rounding = up }) end
        return segments
    end
    local segments = { { from = tenths or 0, format = "%d", step = 1, rounding = up } }
    if tenths then table.insert(segments, 1, { from = 0, format = "%.1f", step = .1, rounding = up }) end
    local clock = not noClock and type(switch) == "number" and switch > MINUTE and math.min(switch, 3600) or MINUTE
    if clock > MINUTE then
        segments[#segments + 1] = { from = MINUTE, format = "%d:%02d", step = 1, rounding = up,
            components = { { div = 60, step = 1, rounding = down }, { mod = 60, step = 1, rounding = down } } }
    end
    if clock < 3600 then segments[#segments + 1] = { from = clock, format = "%dm", components = In(60) } end
    segments[#segments + 1] = { from = 3600, format = "%dh", components = In(3600) }
    return segments
end

-- The rules for the game: each stretch as it's written, in the colour of
-- each band of time it reaches. bands: from no time left up, each { upto =
-- the seconds it ends at, code = its colour's |c code, or nil for the
-- countdown's own }, the last with no upto; a stretch reaching past a band
-- goes on from there in the next. Warn at's: red below its seconds, then
-- as before.
local function BandRules(segments, bands)
    local rules = {}
    for i, segment in ipairs(segments) do
        local from, after = segment.from, segments[i + 1] and segments[i + 1].from or math.huge
        for _, band in ipairs(bands) do
            if from >= after then break end
            local upto = band.upto or math.huge
            if upto > from then
                rules[#rules + 1] = { threshold = from, format = band.code and (band.code .. segment.format .. "|r") or segment.format,
                    step = segment.step, rounding = segment.rounding, components = segment.components }
                from = upto
            end
        end
    end
    return rules
end

-- A number rule formatter of the game's for bands of time (BandRules), in
-- the Timer text picked: one kept in cache under name (with the format and
-- the game's switch), false there where the game can't make it. A rule
-- with two numbers turned down (the game's 1:31) is tried again in minutes;
-- the first refusal is kept in S[err] for /ccm debug.
-- Icon details' Decimals: tenths under this many seconds left, or 0.
local function Decimals()
    local value = ns.Get("countdownDecimals")
    return type(value) == "number" and value > 0 and value or 0
end

local function BandFormatter(cache, minutes, name, bands, err)
    local switch = not minutes and GameSwitch() or nil
    local tenths = Decimals()
    local key = (minutes and "minutes" or "game") .. "/" .. name .. "/" .. tostring(switch) .. "/" .. tenths
    local made = cache[key]
    if made ~= nil then return made or nil end
    cache[key] = false
    local util, enum = C_StringUtil, Enum
    if type(util) ~= "table" or type(util.CreateNumericRuleFormatter) ~= "function" or type(enum) ~= "table"
        or type(enum.NumericRuleFormatRounding) ~= "table" then return nil end
    local function Make(noClock, plain)
        return pcall(function()
            local formatter = util.CreateNumericRuleFormatter()
            for _, rule in ipairs(BandRules(Segments(minutes, switch, noClock, not plain and tenths or 0), bands)) do
                formatter:AddBreakpoint(rule)
            end
            return formatter
        end)
    end
    local ok, result = Make(false, false)
    -- Tenths the game turns down: the rest as before, in whole seconds.
    if not ok and tenths > 0 then
        if not S[err] then S[err] = tostring(result) end
        ok, result = Make(false, true)
    end
    if not ok and not minutes then
        if not S[err] then S[err] = tostring(result) end
        ok, result = Make(true, true)
    end
    if ok and result then
        cache[key] = result
    elseif not S[err] then
        S[err] = tostring(result)
    end
    return cache[key] or nil
end

local function WarnFormatter(minutes, seconds)
    return BandFormatter(warnFormatters, minutes, tostring(seconds), { { upto = seconds, code = RED }, {} }, "warnError")
end

-- Colour by time left (a player's idea: a dot's countdown green above 10
-- seconds, yellow from there, red under 5), set spell by spell in each
-- spell's own box (Core.lua ns.TimeColours): that entry's countdown on the
-- Buffs and Debuffs bars in three colours, split at two times left. Its
-- time is secret in a fight, so the game picks the colour, as for Warn at:
-- a number rule set of the game's as the cooldown's formatter, set out of
-- combat (Buffs.lua F:Warns), that writes each stretch of time as the Timer
-- text picked does, in the colour of its band. Nothing in Lua reads or
-- compares the time. The entry's own Warn at wins (S:TimerText). One rule
-- set for each text, times and colours, shared by every icon with them;
-- past TIME_KEEP made, the ones no icon uses now are let go (a drag through
-- the game's colour picker makes a few hundred).
local coloured = setmetatable({}, { __mode = "k" }) -- coloured cooldowns: their colours as bands (TimeLook)
local looks = setmetatable({}, { __mode = "k" }) -- a spell's colours as kept -> TimeLook's, so each is worked out once
local timeFormatters, timeNames = {}, {} -- by text, colours' name and the game's switch; false where the game can't
local timeCount = { kept = 0, made = 0, refused = 0 }
local TIME_KEEP = 40

-- A colour as the |c code that starts text in it.
local function Code(colour)
    local function Byte(share) return math.max(0, math.min(255, math.floor(share * 255 + .5))) end
    return ("|cff%02x%02x%02x"):format(Byte(colour[1]), Byte(colour[2]), Byte(colour[3]))
end

-- A spell's Colour by time left as kept ({ first time, second time, first,
-- middle and last colours }) as its three bands, from no time left up (the
-- last colour under the second time, the middle colour up to the first,
-- then the first colour), and a name for its rules: { name, bands }. Nil
-- for times that aren't numbers (Core.lua keeps none).
local function TimeLook(colours)
    local look = looks[colours]
    if look then return look end
    if type(colours[1]) ~= "number" or type(colours[2]) ~= "number" then return nil end
    local bands = { { upto = colours[2], code = Code(ns.TimeColour(colours[5])) },
        { upto = colours[1], code = Code(ns.TimeColour(colours[4])) }, { code = Code(ns.TimeColour(colours[3])) } }
    look = { name = colours[1] .. "/" .. colours[2] .. "/" .. bands[1].code .. bands[2].code .. bands[3].code, bands = bands }
    looks[colours] = look
    return look
end

-- Colour by time left on every countdown (Icon details, Zalik's ask, 8 Dec
-- 2026): the five settings as one spell's colours, worked out again only
-- when one changes. Nil while it's off, or with times the wrong way round.
local allLook, allSeen
local function AllLook()
    if not ns.Get("timeAll") then return nil end
    local now = { ns.Get("timeAllFirst"), ns.Get("timeAllSecond"), ns.Get("timeAllAbove"), ns.Get("timeAllMiddle"),
        ns.Get("timeAllLast") }
    local seen = table.concat({ tostring(now[1]), tostring(now[2]), tostring(now[3]), tostring(now[4]), tostring(now[5]) }, "|")
    if seen ~= allSeen then
        allSeen = seen
        local value = ns.TimeColoursValue(now)
        allLook = value and TimeLook(value) or nil
    end
    return allLook
end

local function TimeFormatter(minutes, look)
    -- (Its key with the game's switch, as BandFormatter keeps it.)
    local key = (minutes and "minutes" or "game") .. "/" .. look.name .. "/" .. tostring(not minutes and GameSwitch() or nil)
        .. "/" .. Decimals()
    local kept = timeFormatters[key]
    if kept ~= nil then return kept or nil end
    if timeCount.kept >= TIME_KEEP then
        local used = {}
        for _, other in pairs(coloured) do used[other.name] = true end
        if allLook then used[allLook.name] = true end
        timeCount.kept = 0
        for other, name in pairs(timeNames) do
            if used[name] then
                timeCount.kept = timeCount.kept + 1
            else
                timeFormatters[other], timeNames[other] = nil, nil
            end
        end
    end
    local made = BandFormatter(timeFormatters, minutes, look.name, look.bands, "timeError")
    timeNames[key], timeCount.kept = look.name, timeCount.kept + 1
    if made then timeCount.made = timeCount.made + 1 else timeCount.refused = timeCount.refused + 1 end
    return made
end

-- For /ccm debug: whether the game made Colour by time left's rules.
function S:TimeReport()
    return ("rules made %d, refused %d%s"):format(timeCount.made, timeCount.refused, S.timeError and ("; " .. S.timeError) or "")
end

-- Sets (seconds) or clears (nil) an aura icon's warning, and its Colour by
-- time left (colours, as kept: Core.lua ns.TimeColours) or none, then its
-- numbers in the Timer text picked. Only changes are sent. Out of combat
-- only, as the aura containers' icons change (Buffs.lua F:Warns).
function S:WarnText(cooldown, seconds, colours)
    if not cooldown then return end
    local look = type(colours) == "table" and TimeLook(colours) or nil
    local was = coloured[cooldown]
    if warned[cooldown] == seconds and (was and was.name) == (look and look.name) then return end
    warned[cooldown], coloured[cooldown] = seconds, look
    self:TimerText(cooldown)
end

-- A cooldown's warning (seconds), or nil.
function S:Warned(cooldown)
    return cooldown and warned[cooldown] or nil
end

-- For the tests: a cooldown's Colour by time left as its rules' name (its
-- times, then its colours' codes), or nil.
function S:Coloured(cooldown)
    local look = cooldown and coloured[cooldown]
    return look and look.name or nil
end

-- For /ccm debug: whether the game made the warnings' rules.
function S:WarnReport()
    local made, refused = 0, 0
    for _, formatter in pairs(warnFormatters) do
        if formatter then made = made + 1 else refused = refused + 1 end
    end
    return ("rules made %d, refused %d%s"):format(made, refused, S.warnError and ("; " .. S.warnError) or "")
end

-- One cooldown's numbers in the Timer text picked: the addon's own, or
-- Blizzard's (a cosmetic setter, as its countdown's font is). A warned one
-- (Warn at) takes its own rules, in that Timer text, red from its seconds;
-- else one coloured by time left (a spell's own, S:WarnText) takes its
-- three colours' rules, else Icon details' colours for every countdown
-- (AllLook) while ticked. Decimals (tenths near the end) go in whichever
-- rules it gets, or rules of their own with none of those.
local plainFormatters = {} -- Decimals alone: by text, the game's switch and seconds
function S:TimerText(cooldown)
    if not cooldown then return end
    local minutes = ns.Get("countdownFormat") == "minutes"
    local warn, look = warned[cooldown], coloured[cooldown] or AllLook()
    local tenths = Decimals() > 0
    if not minutes and not warn and not look and not tenths and not timed[cooldown] then return end
    local made
    if warn then
        made = WarnFormatter(minutes, warn)
    elseif look then
        made = TimeFormatter(minutes, look)
    elseif tenths then
        made = BandFormatter(plainFormatters, minutes, "plain", { {} }, "timerError")
    end
    if not (minutes or made or timed[cooldown]) then return end
    -- Read before the first change, so it can be put back.
    local switch = GameSwitch()
    local useFormatter, useSwitch = type(cooldown.SetCountdownFormatter) == "function",
        type(cooldown.SetCountdownAbbrevThreshold) == "function"
    -- (A game's aura icon turned away in a battleground: left as it is, and
    -- asked again next time, as Buffs.lua's Fit does.)
    if minutes or made then
        made = made or Formatter()
        if made and useFormatter and not pcall(cooldown.SetCountdownFormatter, cooldown, made) then return end
        if switch and useSwitch then pcall(cooldown.SetCountdownAbbrevThreshold, cooldown, MINUTE) end
        timed[cooldown] = true
    else
        if useFormatter and not pcall(cooldown.SetCountdownFormatter, cooldown, nil) then return end
        if switch and useSwitch then pcall(cooldown.SetCountdownAbbrevThreshold, cooldown, switch) end
        timed[cooldown] = nil
    end
end

-- One of the addon's own cooldowns (your bars' icons, their buff and debuff
-- times, the Buffs and Debuffs bars' icons, the panel's preview) in the
-- swipe, edge line and Timer text picked. At the defaults these are the
-- calls each was always made with: a 70% black swipe and no edge line.
function S:CooldownLook(cooldown)
    local colour, alpha = self:Swipe()
    cooldown:SetSwipeColor(colour[1], colour[2], colour[3], alpha)
    local edge = ns.Get("swipeEdge") == true
    cooldown:SetDrawEdge(edge)
    if edge then
        local tint = self:EdgeColour(ns.ColourKey("edgeColour"))
        cooldown:SetEdgeColor(tint[1], tint[2], tint[3], 1)
    end
    self:TimerText(cooldown)
end

-- The countdown's numbers in the spot picked: in the middle (moved up or
-- down by lift, clear of a key), or in a corner or along an edge, just in
-- from it. around: the art they sit on (its cooldown). stacked: a buff
-- icon, its numbers in S:Spot's spot.
function S:NumbersAt(numbers, around, lift, stacked)
    local spot = self:Spot(stacked)
    local at = SPOTS[spot]
    numbers:ClearAllPoints()
    if at then
        numbers:SetPoint(spot, around, spot, at[1] * SPOT_EDGE, at[2] * SPOT_EDGE)
    else
        numbers:SetPoint("CENTER", around, "CENTER", 0, lift or 0)
    end
end

-- An aura icon's countdown (the Buffs and Debuffs bars', and the buff and
-- debuff times over your cooldown icons: the game's aura containers' own
-- icons) in the spot picked: placed as the icon is made, in the middle of
-- its art as on your bars' icons (not left wherever the game would put it),
-- then set again only when the spot changes. parts: the icon's
-- { cooldown }, which keeps the spot set last. A Buffs bar icon's
-- (parts.buff) count too, in the middle with big stacks (in parts.box, the
-- frame it sits in), and back in its corner after.
function S:AuraNumbers(parts)
    local big = self:BigStacks(parts.buff)
    if parts.count and parts.box and parts.big ~= big and (big or parts.big) then
        self:StacksAt(parts.count, parts.box, 1, parts.buff)
    end
    parts.big = big
    local spot = self:Spot(parts.buff)
    if parts.spot == spot then return end
    local get = parts.cooldown.GetCountdownFontString
    local found = type(get) == "function" and get(parts.cooldown) or nil
    if not found then return end
    parts.spot = spot
    self:NumbersAt(found, parts.cooldown, 0, parts.buff)
end

-- Big stacks in the middle (Icon details, a player's idea): on buff icons
-- (your Buffs bars' and Blizzard's), the stack count at the countdown's
-- size in the middle, and the countdown smaller, in the Spot picked, or
-- along the bottom while that's the middle. Swapped on every buff icon
-- while ticked, stacks or none: a count can be secret in a fight, so it's
-- never read. stacked: the icon is a buff icon.
S.SMALL_COUNTDOWN = 72 -- the countdown beside big stacks: this percent of its automatic size, about a count's
function S:BigStacks(stacked)
    return stacked == true and ns.Get("bigStacks") == true
end

-- Where an icon's countdown goes (stacked: a buff icon).
function S:Spot(stacked)
    local spot = ns.Get("countdownSpot")
    if self:BigStacks(stacked) and not SPOTS[spot] then return "BOTTOM" end
    return spot
end

-- A buff icon's stack count font: a count's, or the countdown's with big stacks.
function S:Stacks(iconSize, look, stacked)
    if self:BigStacks(stacked) then return self:Countdown(iconSize, look) end
    return self:Count(iconSize)
end

-- Its count in the middle of box with big stacks, else in the corner, inset in from it.
function S:StacksAt(count, box, inset, stacked)
    count:ClearAllPoints()
    if self:BigStacks(stacked) then
        count:SetPoint("CENTER", box, "CENTER", 0, 0)
    else
        count:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -inset, inset)
    end
end

-- Every icon again after a change in Icon details: your bars' and Blizzard's.
function S:ApplyDetails()
    if ns.Bars and ns.Bars.started then ns.Bars:ApplyIconDetails() end
    if ns.Skin and ns.Skin.started then ns.Skin:ApplyIconDetails() end
    if ns.Totems then ns.Totems:Restyle() end -- and the Totems bar's (Totems.lua)
end
