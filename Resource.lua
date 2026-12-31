-- Blizzard's Personal Resource Display (Options > Combat), restyled like the
-- Tracked Bars: its health and power bars in the same design, each in
-- Blizzard's colour or one of yours. Some specs get a second mana bar under
-- the main one: it's hidden while the main bar is mana too, so it never just
-- repeats it, and half as tall in bear, cat and other forms. While a layout
-- stacks your bars around it, it can be as wide as your widest row, or a
-- width of your own (Layout page, a player's idea). Combo points, which
-- Forever's display leaves out, can go under or over it (and stay up in its
-- spot with it switched off), and your health and power as text on its bars.
-- Your power and combo points can also stand upright beside your bars (a
-- player's idea): the power as a bar of the addon's own, never Blizzard's.
-- Visual only. Blizzard still decides what shows and where: only colours,
-- textures, sizes and the addon's own pieces change, and no key is ever
-- written on Blizzard's frames.
local _, ns = ...

local R = {}
ns.Resource = R

local Style = ns.Style
local BG_ATLAS = "UI-HUD-CoolDownManager-Bar-BG" -- the art behind each bar
local MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0

local bars = setmetatable({}, { __mode = "k" }) -- restyled bars and what's added to them
R.restyled = bars -- (read by ResourceExtras.lua: Colour by amount)
local painting = setmetatable({}, { __mode = "k" }) -- a colour the addon is setting itself

-- Something went wrong restyling the display: you're told once.
local function Fault(err)
    if R.lastError then return end
    R.lastError = tostring(err)
    print("|cffffd100" .. ns.TITLE .. ":|r couldn't restyle the Personal Resource Display. Please report this: " .. R.lastError)
end

-- fn as a post-hook for Blizzard's display, with anything going wrong
-- reported once and never handed back: Blizzard calls these in the middle of
-- its own work (UpdatePowerBar sets the bar's colour before it notes your
-- power type and sets up the rest), which must always carry on.
local function Safely(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then Fault(err) end
    end
end

local function Solid(texture, colour, alpha)
    texture:SetColorTexture(colour[1], colour[2], colour[3], alpha or 1)
end

local function Inset(region, anchor, inset)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", anchor, "TOPLEFT", inset, -inset)
    region:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -inset, inset)
end

-- The colour key for the power you have now: a druid's cat form energy and
-- bear form rage can each have their own (a player's idea, 14 Dec 2026), and
-- one left alone takes Personal power's, as does a power the game won't say.
-- Druids only, as only they get the two rows (Window.lua).
R.FORM_COLOURS = { ENERGY = "prdEnergyColour", RAGE = "prdRageColour" }
function R:PowerKey()
    local _, class = UnitClass("player")
    if class == "DRUID" and type(UnitPowerType) == "function" then
        local _, token = UnitPowerType("player")
        local known = type(token) == "string" and not (issecretvalue and issecretvalue(token))
        local setting = known and self.FORM_COLOURS[token]
        local key = setting and ns.ColourKey(setting) or "default"
        if key ~= "default" then return key end
    end
    return ns.ColourKey("prdPower")
end

-- The colour you picked for the bar, or nil on Blizzard's (state.blizzard,
-- the one Blizzard gave it). The extra mana bar (not state.main) is always mana.
local function Own(state)
    local key = state.main and R:PowerKey() or ns.ColourKey(state.setting)
    if key ~= "default" then return Style:BarColour(key) end
end

-- One of Blizzard's own parts by its key, if it's there.
local function Part(frame, key)
    local part = frame and frame[key]
    if type(part) == "table" then return part end
end

-- Blizzard's own textures beside a bar's fill, which take its texture too:
-- heals on the way on the health bar, and what a cast will cost at the end
-- of the power bar. Blizzard only colours, places and sizes them, and never
-- sets their texture or alpha again. Its shield stripes and glows stay as
-- they are: the stripes are what mark a shield.
local HEAL_PIECES = { "myHealPrediction", "otherHealPrediction" }
local COST_PIECES = { "ManaCostPredictionBar" }

local function Pieces(bar, keys)
    local list = {}
    for _, key in ipairs(keys or {}) do
        local piece = Part(bar, key)
        if piece and piece:GetObjectType() == "Texture" then list[#list + 1] = piece end
    end
    return list
end

-- The flash of power just spent, over the end of the power bar: Blizzard
-- tints it like the bar each time it sets the bar up, so it's tinted again
-- after that, in the bar's colour (Blizzard's own, unless you picked one).
local function Spent(bar)
    local flash = Part(Part(bar, "FeedbackFrame"), "BarTexture")
    if flash and flash:GetObjectType() == "Texture" then return flash end
end

-- The bright glow Blizzard fades in and out over that same spent piece.
local function SpentGlow(bar)
    local glow = Part(Part(bar, "FeedbackFrame"), "LossGlowTexture")
    if glow and glow:GetObjectType() == "Texture" then return glow end
end

-- With Hide spent flash ticked (a player's idea) both are made unseen, so the
-- bar drops straight to your new power; Blizzard still plays them. A tint's
-- alpha can't do it: on a texture it's the same alpha Blizzard sets to 1 as
-- each flash starts (Squirt's test, 22 Nov 2026: the flash still showed). So
-- the flash becomes a clear colour texture (no alpha brings it back) and gets
-- the bar's texture again when unticked; the glow, drawn by adding light,
-- is tinted black, which adds none, and gets Blizzard's white back.
local function Flash(state, colour, outline)
    if not state.flash then return end
    local hide = ns.Get("prdHideSpent")
    if hide then
        if not state.flashClear then
            state.flash:SetColorTexture(0, 0, 0, 0)
            state.flashClear = true
        end
    else
        if state.flashClear then
            state.flash:SetTexture(state.texture or Style:BarTexture())
            state.flashClear = nil
        end
        state.flash:SetVertexColor(colour[1], colour[2], colour[3], outline and .45 or 1)
    end
    if state.glow and (hide or state.glowHidden) then
        if hide then state.glow:SetVertexColor(0, 0, 0) else state.glow:SetVertexColor(1, 1, 1, 1) end
        state.glowHidden = hide or nil
    end
end

-- What a cast will cost, at the end of the power bar.
local function CostPiece(bar)
    local cost = Part(bar, COST_PIECES[1])
    if cost and cost:GetObjectType() == "Texture" then return cost end
end

-- Blizzard draws what a cast will cost lighter than its bar: on this display
-- its mana bar is 0.1, 0.25, 1 and the cost 0, 0.447, 1
-- (Blizzard_PersonalResourceDisplay .lua:97 and .xml:96, build 70425), as
-- light to the eye as the bar taken 22.5% of the way to white. A colour of
-- yours is taken the same way.
local COST_LIGHTER = .225

-- How light a colour looks to the eye (relative luminance: 0 black, 1 white).
local function Linear(c)
    if c <= .04045 then return c / 12.92 end
    return ((c + .055) / 1.055) ^ 2.4
end

local function Luminance(r, g, b)
    return .2126 * Linear(r) + .7152 * Linear(g) + .0722 * Linear(b)
end

-- How far the lighter shade must stand out from the bar (contrast ratio, the
-- lighter's luminance + .05 over the bar's + .05). Blizzard's own cost blue
-- stands out 1.51 from its bar; the step does 1.22 to 1.67 on the palette and
-- 1.13 (hunter green) or more on the class colours, but 1.02 on the rogue's
-- pale yellow and nothing at all on a priest's white, which has no lighter
-- shade. Below 1.1 (any grey lighter than .829, say) the cost goes the same
-- step darker instead, 22.5% of the way to black: 1.7 on those two, and 1.58
-- or more on any colour the lighter shade fails.
local COST_STANDOUT = 1.1

-- What a cast will cost on your colour: the lighter shade, or the darker one
-- when the lighter wouldn't stand out from the bar.
local function CostShade(colour)
    local t, r, g, b = COST_LIGHTER, colour[1], colour[2], colour[3]
    local lr, lg, lb = r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t
    if (Luminance(lr, lg, lb) + .05) / (Luminance(r, g, b) + .05) >= COST_STANDOUT then return lr, lg, lb end
    return r * (1 - t), g * (1 - t), b * (1 - t)
end

-- Blizzard's own colour for what a cast will cost, picked as Blizzard picks
-- it for your power (UpdatePowerBar in Blizzard_PersonalResourceDisplay.lua):
-- the power's own, or mana's when it has none (or no name, as Blizzard then
-- looks nothing up).
local function BlizzardCost()
    local kind, token, altR = UnitPowerType("player")
    local list, info = type(PowerBarColor) == "table" and PowerBarColor or {}, nil
    if not (issecretvalue and (issecretvalue(kind) or issecretvalue(token) or issecretvalue(altR))) and token then
        info = list[token]
        if not info and not altR and kind then info = list[kind] end
    end
    local colour = type(info) == "table" and info.predictionColor or POWERBAR_PREDICTION_COLOR_MANA
    if type(colour) == "table" and colour.GetRGBA then return colour end
end

-- What a cast will cost in a lighter shade of the colour you picked for the
-- bar (a darker one on white or a colour nearly as light: CostShade), set
-- again after each time Blizzard sets its own (as your power type changes).
-- The tint itself is solid: for Outline the piece's own alpha makes it
-- see-through like the fill. On Blizzard's colours it keeps Blizzard's, put
-- back only if yours was on it.
local function CostTint(state, own)
    local cost = state.cost
    if not cost then return end
    if own then
        local r, g, b = CostShade(own)
        cost:SetVertexColor(r, g, b, 1)
        state.tinted = true
    elseif state.tinted then
        state.tinted = nil
        local colour = BlizzardCost()
        if colour then cost:SetVertexColor(colour:GetRGBA()) end
    end
end

-- The bar's fill in the texture chosen on the Look page, and Blizzard's
-- pieces beside it, set only when it changes: Look also runs each time
-- Blizzard recolours the bar.
local function Fill(bar, state)
    local texture = Style:BarTexture()
    if state.texture == texture then return end
    state.texture = texture
    bar:SetStatusBarTexture(texture)
    for _, piece in ipairs(state.pieces) do piece:SetTexture(texture) end
    if state.flash and not state.flashClear then state.flash:SetTexture(texture) end -- (kept clear: Flash)
end

-- The track's darkness chosen on the Look page (and Block's warmer track),
-- set only when either changes.
local function Track(state)
    local dark, block = Style:Darkness(), Style:Block()
    if state.dark == dark and state.block == block then return end
    state.dark, state.block = dark, block
    for _, track in ipairs(state.tracks) do track:SetColorTexture(Style:TrackColour()) end
end

local function Look(bar, state)
    local design, own = ns.Get("barStyle"), Own(state)
    local colour, outline = own or state.blizzard, design == "outline"
    Fill(bar, state)
    Track(state)
    Style:ShowSheen(state.sheen, design == "glass")
    -- Flat, or faded with Colour fade (the fade's put on again each time
    -- Blizzard recolours the bar, as its colour wipes the fade).
    painting[bar] = true
    Style:FillColour(bar, colour, outline and .45 or 1)
    painting[bar] = nil
    -- Colour by amount, over that (ResourceExtras.lua), from the colour it has now.
    state.colourNow = colour
    if ns.ResourceExtras then ns.ResourceExtras:Paint(bar, state) end
    -- A 1px edge round the bar: black, or the bar's colour for Outline; with
    -- Thick edges, a second pixel inside it, and Block's warm line inside those.
    local edge = outline and colour or { 0, 0, 0 }
    Solid(state.edge, edge)
    Style:ShowInnerEdge(state.inner, edge)
    Style:ShowBlockLine(state.line)
    -- Blizzard's pieces beside the fill as see-through as it for Outline
    -- (set only when that changes), the spent flash in the bar's colour, and
    -- what a cast will cost in a lighter shade of yours (darker on white).
    local alpha = outline and .45 or 1
    if state.alpha ~= alpha then
        state.alpha = alpha
        for _, piece in ipairs(state.pieces) do piece:SetAlpha(alpha) end
    end
    Flash(state, colour, outline)
    CostTint(state, own)
end

-- Look, with anything going wrong reported once, and the bar never left
-- marked as one the addon is colouring should it stop half-way.
local function TryLook(bar, state)
    local ok, err = pcall(Look, bar, state)
    painting[bar] = nil
    if not ok then Fault(err) end
end

-- pieces: the keys of Blizzard's textures beside the bar's fill; main: the
-- main power bar, with the spent flash and what a cast will cost.
local function Restyle(bar, setting, pieces, main)
    if not bar or bars[bar] then return end
    -- Blizzard's pieces start at full alpha, so nothing is set on them until Outline.
    local state = { setting = setting, main = main, tracks = {}, pieces = Pieces(bar, pieces), alpha = 1,
        flash = main and Spent(bar) or nil, glow = main and SpentGlow(bar) or nil, cost = main and CostPiece(bar) or nil }
    Fill(bar, state)
    -- Blizzard's art behind the bar becomes its track (Track colours it).
    for _, region in ipairs({ bar:GetRegions() }) do
        if region:GetObjectType() == "Texture" and region:GetAtlas() == BG_ATLAS then
            state.tracks[#state.tracks + 1] = region
            Inset(region, bar, 0)
        end
    end
    state.edge = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
    Inset(state.edge, bar, -1)
    state.inner = Style:InnerEdge(bar, bar)
    state.line = Style:BlockLine(bar, bar)
    -- Glass: a soft shine over the top half.
    local shine = bar:CreateTexture(nil, "OVERLAY", nil, -8)
    shine:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    shine:SetPoint("BOTTOMRIGHT", bar, "RIGHT", 0, 0)
    shine:SetColorTexture(1, 1, 1, .16)
    state.sheen = Style:Sheen(bar, shine)
    local r, g, b = bar:GetStatusBarColor()
    state.blizzard = { r or 1, g or 1, b or 1 }
    bars[bar] = state
    -- Blizzard sets the colour as your power changes; keep its colour for
    -- Default, and your own or the design's on top. Run through TryLook:
    -- UpdatePowerBar sets it first, and the rest of its work must still run.
    hooksecurefunc(bar, "SetStatusBarColor", function(self, red, green, blue)
        if painting[self] then return end
        state.blizzard = { red, green, blue }
        TryLook(self, state)
    end)
    Look(bar, state)
end

-- Whether the extra mana bar is hidden right now: a layout leaves no room for it.
local extraHidden = false

function R:ExtraHidden()
    return extraHidden
end

-- The display's bars changed which are showing (a form change, say): a
-- layout closes up or makes room.
local function Restack()
    if ns.Layout then ns.Layout:Stack() end
end

-- The extra mana bar: hidden while your main bar is mana too, and half as
-- tall in forms, so your mana is still there but out of the way. A power
-- type the game won't say keeps it as it was.
local function ExtraMana(frame)
    local extra = frame and frame.AlternatePowerBar
    if not extra or extra.powerName ~= "MANA" then return end
    local kind = UnitPowerType("player")
    if issecretvalue and issecretvalue(kind) then return end
    local tidy, caster = ns.Get("prdHideRepeat"), kind == MANA
    extra:SetAlpha(tidy and caster and 0 or 1)
    local full = frame.PowerBar and frame.PowerBar:GetHeight()
    if type(full) == "number" and full > 0 then
        extra:SetHeight(tidy and not caster and math.max(2, math.floor(full / 2 + .5)) or full)
    end
    local hidden = tidy and caster or false
    if hidden ~= extraHidden then
        extraHidden = hidden
        Restack()
    end
end

-- Combo points ---------------------------------------------------------------------
-- Blizzard left combo points out of Forever's display (until 70291, below), so
-- the addon draws its own under the display's lowest bar: five segments as wide as the display, in
-- the Tracked Bars design and texture and a colour of your choice. Flat by
-- default, so they stay sharp at any size, and they stretch or shrink with the
-- display. Their height and spot are yours to pick (a player's idea, the
-- Look page's Set up): as tall as the power bar or 3 to 30, under the
-- display or over its health bar.
-- With the display switched off (Options, or Edit Mode's Visibility Hidden)
-- they stay up on their own (Squirt's yes, 19 Nov 2026, for setups of icons
-- only): the row moves off the display onto the screen, in the display's
-- spot, as wide as it, your cast bar under it and a layout's rows round it
-- (Layout.lua L:Display, R:PlaceAway). Only the addon's own row moves.
-- Rogues, and druids in cat form. The count can be secret in combat, so each
-- segment is a bar from i - 1 to i handed the count as it is: the game fills
-- it, and the addon never reads the number.
local COMBO = Enum and Enum.PowerType and Enum.PowerType.ComboPoints or 4
local ENERGY = Enum and Enum.PowerType and Enum.PowerType.Energy or 3
local COMBO_MAX = 5
local COMBO_GAP = 3 -- between segments, clear of each one's 1px edge
local COMBO_RED = { .87, .2, .13 } -- the colour they start in
R.COMBO_RED = COMBO_RED -- and on the Look page's swatch for them
local combo -- the row, made with the display, or once it's wanted with the display switched off
local comboShown = false
local comboAway = false -- shown away from the display, while that's switched off
local comboOff -- whether the display was switched off as the row was last put in place

local function ComboColour()
    local key = ns.ColourKey("prdComboColour")
    if key ~= "default" then return Style:BarColour(key) end
    return COMBO_RED
end

-- One of the addon's own bars on the display (a combo segment, the energy
-- bar): its track, edges and shine, coloured by OwnLook.
local function MakeOwn(parent, texture)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(texture)
    -- Its track, coloured by OwnLook with the darkness chosen.
    bar.background = bar:CreateTexture(nil, "BACKGROUND")
    bar.background:SetAllPoints()
    bar.edge = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
    Inset(bar.edge, bar, -1)
    bar.inner = Style:InnerEdge(bar, bar)
    bar.line = Style:BlockLine(bar, bar)
    local shine = bar:CreateTexture(nil, "OVERLAY", nil, -8)
    shine:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    shine:SetPoint("BOTTOMRIGHT", bar, "RIGHT", 0, 0)
    shine:SetColorTexture(1, 1, 1, .16)
    bar.sheen = Style:Sheen(bar, shine)
    return bar
end

-- The design chosen, in this colour, flat or faded; the texture only when it
-- changes (retexture), as for the display's own bars. No Glass shine on a
-- bar standing upright (plain): the shine runs along a bar's top half.
local function OwnLook(bar, colour, texture, retexture, plain)
    local design = ns.Get("barStyle")
    local outline = design == "outline"
    local edge = outline and colour or { 0, 0, 0 }
    if retexture then bar:SetStatusBarTexture(texture) end
    Style:FillColour(bar, colour, outline and .45 or 1)
    bar.background:SetColorTexture(Style:TrackColour())
    Solid(bar.edge, edge)
    Style:ShowInnerEdge(bar.inner, edge)
    Style:ShowBlockLine(bar.line)
    Style:ShowSheen(bar.sheen, design == "glass" and not plain)
end

local function ComboLook()
    if not combo then return end
    local colour, texture = ComboColour(), Style:BarTexture()
    local retexture = combo.texture ~= texture
    combo.texture = texture
    for _, bar in ipairs(combo.segments) do OwnLook(bar, colour, texture, retexture, combo.column) end
end

-- The segments share the row's width, whatever it is now; standing as a
-- column (combo.column), its height, the first point at the bottom.
local function ComboLayout()
    local column = combo.column
    local size
    if column then size = combo:GetHeight() else size = combo:GetWidth() end
    if not (type(size) == "number" and size > 0) then return end
    local each = (size - (COMBO_MAX - 1) * COMBO_GAP) / COMBO_MAX
    for i, bar in ipairs(combo.segments) do
        local at = (i - 1) * (each + COMBO_GAP)
        bar:ClearAllPoints()
        if column then
            bar:SetPoint("BOTTOMLEFT", combo, "BOTTOMLEFT", 0, at)
            bar:SetPoint("BOTTOMRIGHT", combo, "BOTTOMRIGHT", 0, at)
            bar:SetHeight(each)
        else
            bar:SetPoint("TOPLEFT", combo, "TOPLEFT", at, 0)
            bar:SetPoint("BOTTOMLEFT", combo, "BOTTOMLEFT", at, 0)
            bar:SetWidth(each)
        end
    end
end

-- Into a column or back into a row: each segment fills the way it stands.
local function ComboShape(column)
    if (combo.column or false) == column then return end
    combo.column = column
    for _, bar in ipairs(combo.segments) do bar:SetOrientation(column and "VERTICAL" or "HORIZONTAL") end
    ComboLook()
end

-- parent: the display, or the screen while the display is switched off.
local function MakeCombo(parent)
    -- (Retail: as many as you can hold, 6 or 7 with talents. Audit 31 Dec 2026.)
    if ns.RETAIL and UnitPowerMax then
        local ok, most = pcall(UnitPowerMax, "player", Enum and Enum.PowerType and Enum.PowerType.ComboPoints or 4)
        if ok and issecretvalue and not issecretvalue(most) and type(most) == "number" and most >= 5 and most <= 10 then
            COMBO_MAX = most
        end
    end
    combo = CreateFrame("Frame", nil, parent)
    R.combo = combo -- (for the tests)
    combo.home = parent
    combo:SetSize(1, 1)
    combo:Hide()
    combo.segments = {}
    combo.texture = Style:BarTexture()
    for i = 1, COMBO_MAX do
        local bar = MakeOwn(combo, combo.texture)
        bar:SetMinMaxValues(i - 1, i)
        bar:SetValue(0)
        combo.segments[i] = bar
    end
    combo:SetScript("OnSizeChanged", ComboLayout)
    ComboLook()
end

-- Rogues always, druids while their power is energy (cat form). A power type
-- the game won't say keeps things as they were.
local function ComboWanted()
    if not ns.Get("prdCombo") then return false end
    local _, class = UnitClass("player")
    if class == "ROGUE" then return true end
    if class ~= "DRUID" then return false end
    local power = UnitPowerType("player")
    if issecretvalue and issecretvalue(power) then return comboShown end
    return power == ENERGY
end

-- The power bar's height, while the game gives a plain one; else 8.
local function PowerHeight(frame)
    local height = frame and frame.PowerBar and frame.PowerBar:GetHeight()
    if type(height) == "number" and not (issecretvalue and issecretvalue(height)) and height > 0 then return height end
    return 8
end

-- How tall the combo points are: your own height (3 to 30), or the power
-- bar's while it's 0 (a saved 1 or 2 counts as 0).
function R:ComboHeight()
    local own = ns.Get("prdComboHeight")
    if type(own) == "number" and own >= ns.COMBO_HEIGHT_LOW then return own end
    return PowerHeight(_G.PersonalResourceDisplayFrame)
end

-- A row under the lowest bar that shows, Blizzard's own padding apart, as
-- tall as the power bar (or half, as the extra mana bar is in forms), or
-- the height given.
local function Underneath(row, frame, half, height)
    local below = frame.PowerBar
    local extra = frame.AlternatePowerBar
    if extra and extra:IsShown() and not extraHidden then below = extra end
    if not (below and below:IsShown()) then below = frame.HealthBarsContainer or frame end
    local padding = type(frame.GetBarPadding) == "function" and frame:GetBarPadding() or 4
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -padding)
    row:SetPoint("TOPRIGHT", below, "BOTTOMRIGHT", 0, -padding)
    if height then
        row:SetHeight(height)
    else
        local full = PowerHeight(frame)
        row:SetHeight(half and math.max(2, math.floor(full / 2 + .5)) or full)
    end
end

-- A row over the top bar that shows (the health bar, or the power bar with
-- Edit Mode's Hide Health Bar), Blizzard's own padding apart, this tall.
-- Reads only which bars show and the padding, as Underneath does. Hands back
-- which bar it sat on, so a change of bar moves the layout too.
local function Over(row, frame, height)
    local health, power, extra = frame.HealthBarsContainer, frame.PowerBar, frame.AlternatePowerBar
    local top, name = frame, "frame"
    if health and health:IsShown() then
        top, name = health, "health"
    elseif power and power:IsShown() then
        top, name = power, "power"
    elseif extra and extra:IsShown() and not extraHidden then
        top, name = extra, "extra"
    end
    local padding = type(frame.GetBarPadding) == "function" and frame:GetBarPadding() or 4
    row:ClearAllPoints()
    row:SetPoint("BOTTOMLEFT", top, "TOPLEFT", 0, padding)
    row:SetPoint("BOTTOMRIGHT", top, "TOPRIGHT", 0, padding)
    row:SetHeight(height)
    return name
end

-- Your points now, handed straight to the segments.
local function ComboPoints()
    if not (combo and combo:IsShown()) then return end
    local points = UnitPower("player", COMBO)
    for _, bar in ipairs(combo.segments) do bar:SetValue(points) end
end

-- Since Forever 1.60.1 (70291) the display draws the game's own combo points
-- too, for rogues and druids, under the bars (its ClassFrameContainer). While
-- ours show, the game's are made see-through, so there's one set: only their
-- alpha, as with the extra mana bar above (nothing shown, hidden, moved or
-- set on them), and back to full when ours go. Edit Mode's own Hide Class
-- Resources still works as before.
local classMuted = false
local function MuteClassFrame(frame, mute)
    local container = frame and frame.ClassFrameContainer
    if not container or mute == classMuted then return end
    classMuted = mute
    container:SetAlpha(mute and 0 or 1)
end

-- What the row listens for (made for rogues and druids): nothing while combo
-- points are off; while they're on, what can show or hide them (your power
-- type, form, a loading screen); and while they show, your points and target
-- too. Changed only when that changes.
local comboEvents -- the listener, once made
local comboHearing -- "off", "on" or "shown": what it listens for now
local COMBO_UNIT_EVENTS = { "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local COMBO_EVENTS = { "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD" }

local function ComboListen()
    if not comboEvents then return end
    local want = not ns.Get("prdCombo") and "off" or comboShown and "shown" or "on"
    if want == comboHearing then return end
    comboHearing = want
    comboEvents:UnregisterAllEvents()
    if want == "off" then return end
    for _, event in ipairs(COMBO_UNIT_EVENTS) do comboEvents:RegisterUnitEvent(event, "player") end
    for _, event in ipairs(COMBO_EVENTS) do comboEvents:RegisterEvent(event) end
    if want == "shown" then
        comboEvents:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
        comboEvents:RegisterEvent("PLAYER_TARGET_CHANGED")
    end
end

-- Whether the display is switched off, as the layout reads it (Layout.lua
-- L:DisplayOff: Options, or Edit Mode's Visibility Hidden).
local function DisplayOff()
    return ns.Layout ~= nil and ns.Layout:DisplayOff() == true
end

-- The row's own frame onto the display, or onto the screen while it's away:
-- only the addon's row moves, nothing is set on Blizzard's.
local function Home(parent)
    if combo.home == parent then return end
    combo.home = parent
    combo:SetParent(parent)
end

-- Standing upright beside your bars (Vertical, a player's idea): your bars'
-- edges as Layout.lua last gave them (R:PlaceVertical), and what puts the
-- column and the vertical power bar there (both further down).
local vertSpan, PlaceUpright

-- Shows or hides the row and puts it in place, under the display or over
-- it, at its height. With the display switched off it goes onto the screen
-- at its height, placed in the display's spot as your bars stack
-- (R:PlaceAway); while the display is on but not loaded yet, there's
-- nothing to sit on. As a column it stands beside your bars instead, once
-- it knows where they are, on the display (so it shows and fades with it)
-- or on the screen while that's switched off. True when a layout must make
-- room again: the row came or went, or its spot or height changed while it
-- shows.
local function ComboSet()
    if not comboEvents then return false end
    local frame = _G.PersonalResourceDisplayFrame
    local off = DisplayOff()
    comboOff = off
    local column = ns.Get("prdComboColumn") == true
    local want = (off or frame ~= nil) and ComboWanted() and (not column or vertSpan ~= nil)
    if want and not combo then MakeCombo(off and UIParent or frame) end
    if not combo then
        ComboListen()
        return false
    end
    local away, moved = want and off and not column, false
    if want then
        local height, on = R:ComboHeight(), "below"
        ComboShape(column)
        if column then
            Home(off and UIParent or frame)
            on = "column " .. ns.Get("prdComboSide")
        elseif away then
            Home(UIParent)
            combo:SetHeight(height)
            on = "away"
        else
            Home(frame)
            if ns.Get("prdComboAt") == "above" then on = "above " .. Over(combo, frame, height) else Underneath(combo, frame, false, height) end
        end
        local spot = on .. " " .. height
        moved = spot ~= combo.spot
        combo.spot = spot
    end
    MuteClassFrame(frame, want)
    combo:SetShown(want)
    ComboPoints()
    local changed = want ~= comboShown or moved
    comboShown, comboAway = want, away
    if want and column then PlaceUpright() end
    ComboListen()
    return changed
end

-- The same, and a layout makes room for it, or moves again when its spot or
-- height changes while it shows.
local function ComboUpdate()
    if ComboSet() then Restack() end
end

-- The row's listener, for the classes with combo points, made as the addon
-- starts, the display there or not. It hears nothing until they're ticked
-- (ComboListen, from ComboSet). Any power's change counts, not only combo
-- points', as for the game's own.
local function ComboStart()
    if comboEvents then return end
    local _, class = UnitClass("player")
    if class ~= "ROGUE" and class ~= "DRUID" then return end
    comboEvents = CreateFrame("Frame")
    comboEvents:SetScript("OnEvent", function(_, event)
        if event == "UNIT_POWER_FREQUENT" or event == "PLAYER_TARGET_CHANGED" then ComboPoints() else ComboUpdate() end
    end)
end

-- Before your bars stack again (Layout.lua L:Stack): the row onto the
-- display or away from it, should the display have just been switched on or
-- off, so the stack makes room for it where it is now. Nothing while combo
-- points are off or the display's the same; it never stacks again itself.
function R:Rehome()
    if comboEvents and ns.Get("prdCombo") and DisplayOff() ~= comboOff then ComboSet() end
end

-- How much room the row takes away from the display (switched off): its
-- height, which a layout and your cast bar leave in the display's spot. Nil
-- while it isn't away.
function R:AwayRoom()
    if comboShown and comboAway then return R:ComboHeight() end
    return nil
end

-- Puts the row, while it's away, in the display's spot (display, from
-- Layout.lua L:Display or where the stack goes without it, as tall as
-- R:AwayRoom and the restyle's edges): at its top, your cast bar under it
-- (CastBar.lua C:Under). As wide as your cast bar there, so the row's own
-- edges sit where the display's were too; narrower than 40, the display's
-- usual 200.
function R:PlaceAway(display)
    if not (combo and comboShown and comboAway and display) then return end
    local edge = display.edge or 0
    local width = display.width
    if edge > 0 then width = width - 2 end
    if not (width >= 40) then width = ns.PRD_WIDTH[3] end
    combo:ClearAllPoints()
    combo:SetPoint("TOP", UIParent, "CENTER", display.x, display.y + display.height / 2 - edge)
    combo:SetSize(width, R:ComboHeight())
end

-- Energy out of cat form ---------------------------------------------------------
-- For druids who want their energy in sight in their other forms: one bar in
-- the combo points' spot (free outside cat form), half as tall as the power
-- bar like the extra mana bar in forms, in the Tracked Bars design
-- and texture and the game's energy colour. In cat form energy is the
-- display's main bar, so this one hides. The game fills it: your energy goes
-- to it as it is, never read.
local ENERGY_YELLOW = { 1, 1, 0 }
local energy -- the bar, made for druids once the display is there
local energyShown = false
local energyEvents -- its listener
local energyHearing -- "off", "on" or "shown", as for combo points

local function EnergyLook()
    if not energy then return end
    local info = type(PowerBarColor) == "table" and PowerBarColor.ENERGY
    local colour = type(info) == "table" and type(info.r) == "number" and { info.r, info.g, info.b } or ENERGY_YELLOW
    local key = ns.ColourKey("prdEnergyColour") -- (yours for cat form energy, if you picked one)
    if key ~= "default" then colour = Style:BarColour(key) end
    local texture = Style:BarTexture()
    local retexture = energy.texture ~= texture
    energy.texture = texture
    OwnLook(energy, colour, texture, retexture)
end

local function MakeEnergy(frame)
    energy = MakeOwn(frame, Style:BarTexture())
    energy.texture = Style:BarTexture()
    energy:SetMinMaxValues(0, 100)
    energy:SetValue(0)
    energy:Hide()
    EnergyLook()
end

-- While it's ticked and your power isn't energy. A power type the game won't
-- say keeps things as they were.
local function EnergyWanted()
    if not ns.Get("prdEnergy") then return false end
    local power = UnitPowerType("player")
    if issecretvalue and issecretvalue(power) then return energyShown end
    return power ~= ENERGY
end

local function EnergyFill()
    if not (energy and energy:IsShown()) then return end
    energy:SetMinMaxValues(0, UnitPowerMax("player", ENERGY))
    energy:SetValue(UnitPower("player", ENERGY))
end

-- Nothing while it's off; while it's on, your form and power type; while it
-- shows, your energy too.
local function EnergyListen()
    if not energyEvents then return end
    local want = not ns.Get("prdEnergy") and "off" or energyShown and "shown" or "on"
    if want == energyHearing then return end
    energyHearing = want
    energyEvents:UnregisterAllEvents()
    if want == "off" then return end
    energyEvents:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
    for _, event in ipairs(COMBO_EVENTS) do energyEvents:RegisterEvent(event) end
    if want == "shown" then
        energyEvents:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
        energyEvents:RegisterUnitEvent("UNIT_MAXPOWER", "player")
    end
end

local function EnergyUpdate()
    local frame = _G.PersonalResourceDisplayFrame
    if not (frame and energy) then return end
    local want = EnergyWanted()
    if want then Underneath(energy, frame, true) end
    energy:SetShown(want)
    EnergyFill()
    local changed = want ~= energyShown
    energyShown = want
    EnergyListen()
    if changed then Restack() end
end

-- The row under the display while it shows (combo points or energy, never
-- both), so a layout counts it as part of the display. Not the combo points
-- while they're away from it (R:AwayRoom has their room then), nor standing
-- as a column beside your bars.
function R:ComboRow()
    return comboShown and not comboAway and not combo.column and combo or energyShown and energy or nil
end

-- Text on the display's bars -------------------------------------------------------
-- Your health and power as text on the display's health bar and main power
-- bar, as set up from the Look page: in the middle, or a pair at the left
-- and right ends, each your value now, it and the most it can be, or a
-- percent. Off by default. The text is the addon's own, on frames of its own
-- over Blizzard's bars that take no mouse, so it hides and fades with them.
-- Forever keeps your health and power secret, in and out of combat, so the
-- game's numbers go straight into its own text calls: never read, compared,
-- added up or joined. While it shows on a bar, Blizzard's own text there
-- (Edit Mode's Show Bar Text) goes see-through: only its alpha, and back to
-- full when ours goes.
-- A druid's extra mana bar in forms and energy bar out of cat form can have
-- text too (off until picked): each always its own power, mana or energy.
-- The health bar's ends can show heals on their way to you and the shields
-- on you too, as numbers only: Blizzard's own heal and shield pieces on the
-- bar stay as they are.
local SPOTS = { "centre", "left", "right" }
local TEXT_KINDS = { "health", "power", "extra", "energy" }
local TEXT_KEYS = {
    health = { at = "prdHealthAt", centre = "prdHealthCentre", left = "prdHealthLeft", right = "prdHealthRight", size = "prdHealthSize" },
    power = { at = "prdPowerAt", centre = "prdPowerCentre", left = "prdPowerLeft", right = "prdPowerRight", size = "prdPowerSize" },
    extra = { at = "prdExtraAt", centre = "prdExtraCentre", left = "prdExtraLeft", right = "prdExtraRight", size = "prdExtraSize" },
    energy = { at = "prdEnergyAt", centre = "prdEnergyCentre", left = "prdEnergyLeft", right = "prdEnergyRight", size = "prdEnergySize" },
}
local POWER_EVENTS = { "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local TEXT_EVENTS = {
    health = { "UNIT_HEALTH", "UNIT_MAXHEALTH" },
    power = POWER_EVENTS,
    extra = POWER_EVENTS,
    energy = POWER_EVENTS,
}
local MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
-- The power each of those bars always shows, by number and by the word the
-- game's power events name it with.
local OWN_POWER = { extra = { MANA, "MANA" }, energy = { ENERGY, "ENERGY" } }
-- And after each loading screen, as Blizzard's own display does: your
-- numbers can settle then without an event of their own.
local TEXT_REFRESH = "PLAYER_ENTERING_WORLD"
local BLIZZARD_TEXT = { "TextString", "LeftText", "RightText" }
local TEXT_INSET, TEXT_GAP = 4, 2 -- from the bar's ends, and either side of its middle for a pair
local holders = {} -- each bar's text, by kind, made the first time it's ticked
R.textHolders = holders -- for the tests
local textOn = false

-- Plain numbers for the Set up panel's preview (Window.lua).
local SAMPLES = {
    health = { Current = function() return 4321 end, Max = function() return 5120 end, Percent = function() return 84.4 end,
        Heals = function() return 1200 end, Absorbs = function() return 850 end },
    power = { Current = function() return 1876 end, Max = function() return 2400 end, Percent = function() return 78.2 end },
    extra = { Current = function() return 1240 end, Max = function() return 2400 end, Percent = function() return 51.7 end },
    energy = { Current = function() return 80 end, Max = function() return 100 end, Percent = function() return 80 end },
}

-- Your power type, plain, or nil for the game's own choice of your current one.
local function PowerType()
    local kind = UnitPowerType("player")
    if issecretvalue and issecretvalue(kind) then return nil end
    return kind
end

-- The game's numbers for your bars, handed on as they come. A percent goes
-- through the game's own 0 to 100 curve; on a build without the curve or the
-- call (checked as the text is made), percent spots stay blank.
local function GameSource(kind)
    local curve = CurveConstants and CurveConstants.ScaleTo100 or nil
    if kind == "health" then
        -- Heals on their way to you (from anyone, you too) and the shields
        -- on you, should the game have the calls.
        return {
            Current = function() return UnitHealth("player") end,
            Max = function() return UnitHealthMax("player") end,
            Percent = curve and UnitHealthPercent and function() return UnitHealthPercent("player", false, curve) end or nil,
            Heals = UnitGetIncomingHeals and function() return UnitGetIncomingHeals("player") end or nil,
            Absorbs = UnitGetTotalAbsorbs and function() return UnitGetTotalAbsorbs("player") end or nil,
        }
    end
    local own = OWN_POWER[kind]
    if own then
        local power = own[1]
        return {
            Current = function() return UnitPower("player", power) end,
            Max = function() return UnitPowerMax("player", power) end,
            Percent = curve and UnitPowerPercent and function() return UnitPowerPercent("player", power, false, curve) end or nil,
        }
    end
    return {
        Current = function() return UnitPower("player", PowerType()) end,
        Max = function() return UnitPowerMax("player", PowerType()) end,
        Percent = curve and UnitPowerPercent and function() return UnitPowerPercent("player", PowerType(), false, curve) end or nil,
    }
end

-- A number as the game writes it: 4,321, or 4.3K. Should a build lack the
-- call, the number goes on as it is.
local function Number(value)
    if AbbreviateNumbers and ns.Get("prdTextNumbers") == "short" then return AbbreviateNumbers(value) end
    if BreakUpLargeNumbers then return BreakUpLargeNumbers(value) end
    return value
end

-- The health bar's heals on their way to you and the shields on you, each
-- in its marks: +1200 coming, (850) shielded. The game keeps both secret,
-- so they're never compared or added up: the game's own calls write the
-- number and leave it blank at 0 (whole numbers, no commas). On a build
-- without those calls, the number as the game writes it, 0 too. No number
-- at all (none coming, or no call): blank.
local EXTRA_MARKS = { heals = { "+", "" }, absorbs = { "(", ")" } }
local EXTRA_SOURCES = { heals = "Heals", absorbs = "Absorbs" }
local EXTRA_EVENTS = { "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED" }

local function Extra(text, format, source)
    local get, marks = source[EXTRA_SOURCES[format]], EXTRA_MARKS[format]
    local value = get and get()
    if type(value) ~= "number" then return text:SetText("") end
    local util = C_StringUtil
    if util and util.TruncateWhenZero and util.WrapString then
        text:SetText(util.WrapString(util.TruncateWhenZero(value), marks[1], marks[2]))
    else
        text:SetFormattedText(marks[1] .. "%s" .. marks[2], Number(value))
    end
end

-- One spot's text: the value now, it and the most it can be, a percent (with
-- its % sign, or bare: 100 at full), heals or shields, or nothing.
local function Put(text, format, source)
    if format == "value" then
        text:SetFormattedText("%s", Number(source.Current()))
    elseif format == "both" then
        text:SetFormattedText("%s / %s", Number(source.Current()), Number(source.Max()))
    elseif format == "percent" and source.Percent then
        text:SetFormattedText("%.0f%%", source.Percent())
    elseif format == "bare" and source.Percent then
        text:SetFormattedText("%.0f", source.Percent())
    elseif EXTRA_MARKS[format] then
        Extra(text, format, source)
    else
        text:SetText("")
    end
end

-- A bar's text size: its own, or (0) the size all of it shares.
function R:TextSize(kind)
    local size = kind and TEXT_KEYS[kind] and ns.Get(TEXT_KEYS[kind].size) or 0
    if size == 0 then size = ns.Get("prdTextSize") end
    return size
end

-- kind's text font: the Look page's at the bar's size, or one of the game's own.
local function TextFont(kind)
    local size, key = R:TextSize(kind), ns.Get("prdTextFont")
    if key == "look" then return Style:Font(size) end
    return Style:FontIn(key, size)
end

-- A bar's three spots for text, on frame (the addon's own): the middle, and
-- a left and right pair, each half the bar, so a long pair is cut short
-- rather than run into each other. Each has its font before any text.
function R:TextSlots(frame, kind)
    local slots = { font = TextFont(kind) }
    for _, spot in ipairs(SPOTS) do
        local text = frame:CreateFontString(nil, "OVERLAY")
        text:SetFontObject(slots.font)
        text:SetWordWrap(false)
        slots[spot] = text
    end
    slots.centre:SetJustifyH("CENTER")
    slots.centre:SetPoint("LEFT", frame, "LEFT", TEXT_INSET, 0)
    slots.centre:SetPoint("RIGHT", frame, "RIGHT", -TEXT_INSET, 0)
    slots.left:SetJustifyH("LEFT")
    slots.left:SetPoint("LEFT", frame, "LEFT", TEXT_INSET, 0)
    slots.left:SetPoint("RIGHT", frame, "CENTER", -TEXT_GAP, 0)
    slots.right:SetJustifyH("RIGHT")
    slots.right:SetPoint("LEFT", frame, "CENTER", TEXT_GAP, 0)
    slots.right:SetPoint("RIGHT", frame, "RIGHT", -TEXT_INSET, 0)
    slots.formats = { centre = "none", left = "none", right = "none" }
    return slots
end

-- The font and kind's size chosen, set only when they change.
local function Dress(slots, kind)
    local font = TextFont(kind)
    if slots.font == font then return end
    slots.font = font
    for _, spot in ipairs(SPOTS) do slots[spot]:SetFontObject(font) end
end

-- What each spot shows on kind's bar as chosen ("none" where it isn't
-- used), and a spot no longer used emptied.
local function Arrange(slots, kind)
    local keys, formats = TEXT_KEYS[kind], {}
    local at = ns.Get(keys.at)
    formats.centre = at == "centre" and ns.Get(keys.centre) or "none"
    formats.left = at == "sides" and ns.Get(keys.left) or "none"
    formats.right = at == "sides" and ns.Get(keys.right) or "none"
    for _, spot in ipairs(SPOTS) do
        if formats[spot] == "none" and slots.formats[spot] ~= "none" then slots[spot]:SetText("") end
    end
    slots.formats = formats
    slots.any = formats.centre ~= "none" or formats.left ~= "none" or formats.right ~= "none"
    -- Heals or shields at an end: their own events are heard too.
    slots.extras = EXTRA_MARKS[formats.left] ~= nil or EXTRA_MARKS[formats.right] ~= nil
end

-- The spots in use, from source.
local function Write(slots, source)
    local formats = slots.formats
    for _, spot in ipairs(SPOTS) do
        local format = formats[spot]
        if format ~= "none" then Put(slots[spot], format, source) end
    end
end

-- The Set up panel's preview (Window.lua): kind's text from plain numbers,
-- through the same code as your bars, so the two always match.
function R:WriteSample(slots, kind)
    Dress(slots, kind)
    Arrange(slots, kind)
    Write(slots, SAMPLES[kind])
end

-- Blizzard's own text on the bar see-through while ours shows there, and
-- back to full after: only its alpha, set only when that changes.
local function MuteBlizzard(holder, mute)
    -- (The energy bar is the addon's own: no Blizzard text on it.)
    if holder.muted == mute or holder.kind == "energy" then return end
    holder.muted = mute
    for _, key in ipairs(BLIZZARD_TEXT) do
        local text = Part(holder.bar, key)
        if text then text:SetAlpha(mute and 0 or 1) end
    end
end

-- Something went wrong with the text: you're told once.
local function TextFault(err)
    if R.textError then return end
    R.textError = tostring(err)
    print("|cffffd100" .. ns.TITLE .. ":|r couldn't show text on the Personal Resource Display. Please report this: " .. R.textError)
end

-- Should the game refuse a number (a build that keeps one some other way),
-- the bar's text goes blank, stops listening and is put away, and
-- Blizzard's own text there comes back.
local function Broken(holder, err)
    holder.broken = true
    holder:UnregisterAllEvents()
    for _, spot in ipairs(SPOTS) do holder.slots[spot]:SetText("") end
    MuteBlizzard(holder, false)
    holder:Hide()
    TextFault(err)
end

-- Your numbers now, while the bar is in sight; one coming back into sight
-- is brought up to date as it shows.
local function Update(holder)
    if not holder:IsVisible() then return end
    local ok, err = pcall(Write, holder.slots, holder.source)
    if not ok then Broken(holder, err) end
end

-- The power bar's events: a change to a power other than the one on the bar
-- (a druid's mana ticking in cat form, say) is left alone, as Blizzard's own
-- display does. Only when both names are plain words that differ: anything
-- else, or no name, still writes.
local POWER_CHANGES = { UNIT_POWER_FREQUENT = true, UNIT_MAXPOWER = true }

local function Plain(word)
    return type(word) == "string" and not (issecretvalue and issecretvalue(word))
end

local function PowerEvent(holder, event, _, token)
    if POWER_CHANGES[event] and Plain(token) then
        local own = OWN_POWER[holder.kind]
        local current = own and own[2] or select(2, UnitPowerType("player"))
        if Plain(current) and current ~= token then return end
    end
    Update(holder)
end

-- The bars the text goes on: the display's health bar and main power bar,
-- its extra mana bar, and the addon's own energy bar (a druid's, once made).
local function TextBar(frame, kind)
    if kind == "health" then return Part(Part(frame, "HealthBarsContainer"), "healthBar") end
    if kind == "extra" then return Part(frame, "AlternatePowerBar") end
    if kind == "energy" then return energy end
    return Part(frame, "PowerBar")
end

-- level, or part's frame level if that's higher.
local function Above(level, part)
    local over = part and part:GetFrameLevel()
    if type(over) == "number" and over > level then return over end
    return level
end

-- Above everything Blizzard draws on the bar: the health bar's lost max
-- health (its own bar at level 100), and the power bar's full-power pulse
-- (a frame a level above the bar, with its spike and glow frames a level
-- above that), yet under Edit Mode's highlight.
local function TextLevel(frame, bar, kind)
    local level = bar:GetFrameLevel()
    if kind == "health" then return Above(level, Part(Part(frame, "HealthBarsContainer"), "TempMaxHealthLoss")) + 1 end
    -- The extra mana bar and the addon's energy bar have no pulse: just over them.
    if kind ~= "power" then return level + 2 end
    local pulse = Part(bar, "FullPowerFrame")
    return Above(Above(Above(level + 1, pulse), Part(pulse, "SpikeFrame")), Part(pulse, "PulseFrame")) + 1
end

local function MakeHolder(frame, kind)
    local bar = TextBar(frame, kind)
    if not bar then return nil end
    local holder = CreateFrame("Frame", nil, bar)
    holder:SetAllPoints(bar)
    holder:SetFrameLevel(TextLevel(frame, bar, kind))
    holder:EnableMouse(false)
    holder:Hide()
    holder.bar, holder.kind, holder.source, holder.muted = bar, kind, GameSource(kind), false
    holder.slots = R:TextSlots(holder, kind)
    holder:SetScript("OnEvent", kind == "health" and Update or PowerEvent)
    holder:SetScript("OnShow", Update)
    return holder
end

-- Shows, updates or puts away the text as chosen. Nothing is made until
-- it's first ticked, and while it's off nothing listens.
local function ApplyText()
    local frame = _G.PersonalResourceDisplayFrame
    local on = ns.Get("prdText") == true
    if not (frame and (on or textOn)) then return end
    textOn = on
    for _, kind in ipairs(TEXT_KINDS) do
        -- A bar's frame is made once it has text to show (the extra mana and
        -- energy bars start with none).
        if on and not holders[kind] and ns.Get(TEXT_KEYS[kind].at) ~= "off" then holders[kind] = MakeHolder(frame, kind) end
        local holder = holders[kind]
        if holder then
            local slots = holder.slots
            Dress(slots, kind)
            Arrange(slots, kind)
            local show = on and slots.any and not holder.broken
            holder:UnregisterAllEvents()
            if show then
                for _, event in ipairs(TEXT_EVENTS[kind]) do holder:RegisterUnitEvent(event, "player") end
                if slots.extras then
                    for _, event in ipairs(EXTRA_EVENTS) do holder:RegisterUnitEvent(event, "player") end
                end
                holder:RegisterEvent(TEXT_REFRESH)
            end
            MuteBlizzard(holder, show)
            local was = holder:IsShown()
            holder:SetShown(show)
            if show and was then Update(holder) end
        end
    end
end

-- The same, with anything going wrong reported once, as the text's own faults are.
local function TryText()
    local ok, err = pcall(ApplyText)
    if not ok then TextFault(err) end
end

-- Vertical ---------------------------------------------------------------------------
-- Your power bar and combo points standing upright beside your bars (a
-- player's idea, Look page: the power bar's under Health and power text's
-- Set up, the combo points' under their own Set up). Off unless ticked.
-- Blizzard's display can't be turned on its side (its bars are never
-- rotated, sized, shown, hidden or written on), so the power bar is one of
-- the addon's own, like the druids' energy bar: the game fills it from the
-- bottom, your power and the most it can be handed to it as they come,
-- never read. The display's own power bar stays as it is: Edit Mode's Hide
-- Power Bar hides it. Each stands on the side picked, as tall as your bars
-- stacked by a layout (or the display alone without one), the layout's
-- space between rows apart from them; both on one side, the power bar
-- nearest. On the display, so they show and fade with it, or on the screen
-- while it's switched off.
local VERT_EDGE = 1 -- the restyle's 1px edge round each, outside the bar
local VERT_LEAST = 8 -- shorter than this, there's nothing to stand beside
local MANA_BLUE = { 0, 0, 1 }
local vert -- the bar, made the first time it's ticked
local vertShown = false
local vertEvents -- its listener, made with it
local vertHearing = false
R.VERT_EDGE = VERT_EDGE -- (for the tests)

-- The power bar's colour: yours for the display's power bar, else the one
-- Blizzard gave the restyled bar, else your power's own (a word the game
-- won't say: mana's).
local function VertColour()
    local key = R:PowerKey()
    if key ~= "default" then return Style:BarColour(key) end
    local frame = _G.PersonalResourceDisplayFrame
    local state = frame and bars[frame.PowerBar]
    if state and state.blizzard then return state.blizzard end
    local _, token = UnitPowerType("player")
    local info = Plain(token) and type(PowerBarColor) == "table" and PowerBarColor[token] or nil
    if type(info) == "table" and type(info.r) == "number" then return { info.r, info.g, info.b } end
    return MANA_BLUE
end

local function VertLook()
    if not vert then return end
    local texture = Style:BarTexture()
    local retexture = vert.texture ~= texture
    vert.texture = texture
    OwnLook(vert, VertColour(), texture, retexture, true)
end

-- Your power now and the most it can be, straight from the game.
local function VertFill()
    if not (vert and vert:IsShown()) then return end
    local kind = PowerType()
    vert:SetMinMaxValues(0, UnitPowerMax("player", kind))
    vert:SetValue(UnitPower("player", kind))
end

-- While it shows: your power, its most, your power type (its colour) and
-- loading screens; nothing at all while it doesn't.
local function VertListen()
    if not vertEvents or vertHearing == vertShown then return end
    vertHearing = vertShown
    vertEvents:UnregisterAllEvents()
    if not vertShown then return end
    for _, event in ipairs(POWER_EVENTS) do vertEvents:RegisterUnitEvent(event, "player") end
    vertEvents:RegisterEvent(TEXT_REFRESH)
end

local function MakeVert()
    vert = MakeOwn(UIParent, Style:BarTexture())
    R.vertical = vert -- (for the tests)
    vert.texture = Style:BarTexture()
    vert:SetOrientation("VERTICAL")
    vert:SetMinMaxValues(0, 1)
    vert:SetValue(0)
    vert:Hide()
    vertEvents = CreateFrame("Frame")
    vertEvents:SetScript("OnEvent", function(_, event)
        if event == "UNIT_DISPLAYPOWER" or event == TEXT_REFRESH then VertLook() end
        VertFill()
    end)
    VertLook()
end

-- How many of the screen's units one of frame's is.
local function Units(frame)
    local mine, screen = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if type(mine) == "number" and mine > 0 and type(screen) == "number" and screen > 0 then return screen / mine end
    return 1
end

-- One bar standing beside your bars: on side, out from their edge, width
-- wide, as tall as them (or share of that, from their top: the power bar's
-- Height, Squirt 3 Dec 2026), its edges inside theirs.
local function Beside(bar, side, out, width, share)
    local span, k = vertSpan, Units(bar)
    local x = side == "left" and span.left - out or span.right + out
    local tall = (span.top - span.bottom - 2 * VERT_EDGE) * (share or 1)
    bar:ClearAllPoints()
    bar:SetPoint(side == "left" and "TOPRIGHT" or "TOPLEFT", UIParent, "CENTER", x * k, (span.top - VERT_EDGE) * k)
    bar:SetSize(width * k, math.max(VERT_LEAST, tall) * k)
end

-- Both bars beside your bars, each clear of its neighbour's edge by the gap.
PlaceUpright = function()
    if not vertSpan then return end
    local gap, width = vertSpan.gap or 0, ns.Get("prdVertWidth")
    local side = ns.Get("prdVertSide")
    if vertShown then Beside(vert, side, gap + VERT_EDGE, width, (ns.Get("prdVertHeight") or 100) / 100) end
    if comboShown and combo.column then
        local own, out = ns.Get("prdComboSide"), gap + VERT_EDGE
        if vertShown and own == side then out = out + width + 2 * VERT_EDGE + gap end
        Beside(combo, own, out, R:ComboHeight())
        ComboLayout()
    end
end

-- Shows or hides the power bar as ticked, once there's a spot for it, on
-- the display or the screen, and puts both bars in place.
local function VertUpdate()
    local want = ns.Get("prdVertical") == true and vertSpan ~= nil
    if want and not vert then MakeVert() end
    if not vert then return end
    if want then
        local frame = _G.PersonalResourceDisplayFrame
        local home = frame and not DisplayOff() and frame or UIParent
        if vert:GetParent() ~= home then vert:SetParent(home) end
    end
    vertShown = want
    vert:SetShown(want)
    VertListen()
    VertFill()
    PlaceUpright()
end

-- Hide the flat bar (Squirt, 3 Dec 2026: two power bars is one too many,
-- and players shouldn't need Edit Mode for it): with the vertical power bar
-- on, the display's own power bar is made invisible, its alpha only. Its
-- space stays, nothing of Blizzard's is hidden or moved, and Edit Mode's own
-- Hide Power Bar is never set from here (Edit Mode taint). Put back only if
-- this made it invisible.
local flatHidden = false
local function FlatAlpha()
    local frame = _G.PersonalResourceDisplayFrame
    local power = frame and frame.PowerBar
    if not power then return end
    if ns.Get("prdVertical") == true and ns.Get("prdHideFlat") == true then
        power:SetAlpha(0)
        flatHidden = true
    elseif flatHidden then
        power:SetAlpha(1)
        flatHidden = false
    end
end
R.FlatAlpha = FlatAlpha -- (for the tests)

-- Only under (or over) a percent (a player's idea, 17 Dec 2026): the health
-- bar, and on its own the power bar, shown only while your health or power
-- is at or under the percent picked (power: or over it, for rage). Your
-- health and power can be secret in a fight, so they're never read: the
-- game puts the percent through a curve of the addon's (1 shown, 0 not) and
-- the answer goes on the bar's alpha as it comes, which the game allows.
-- Alpha only, as Hide the flat bar: the space stays, nothing is hidden or
-- moved, and its text (a child of the bar) goes with it. Shown in full
-- while Edit Mode is open. Put back only if this changed it.
local only = { curves = {}, touched = {}, editing = false }

local function OnlyCurve(how, at)
    local key = how .. at
    if only.curves[key] then return only.curves[key] end
    local make = C_CurveUtil and C_CurveUtil.CreateCurve
    if not make then return nil end
    local ok, curve = pcall(make)
    if not ok or not curve then return nil end
    if Enum and Enum.LuaCurveType then pcall(curve.SetType, curve, Enum.LuaCurveType.Linear) end
    local share, low = at / 100, how == "under" and 1 or 0
    curve:AddPoint(0, low)
    curve:AddPoint(share, low)
    curve:AddPoint(share + .00001, 1 - low)
    curve:AddPoint(1, 1 - low)
    only.curves[key] = curve
    return curve
end

-- The alpha for a bar ("health" or "power"), as the game hands it back, or
-- nil while it's to show as Blizzard has it.
local function OnlyAlpha(kind)
    local health = kind == "health"
    local how = ns.Get(health and "prdHealthOnly" or "prdPowerOnly")
    if (how ~= "under" and how ~= "over") or (health and how == "over") or only.editing then return nil end
    local curve = OnlyCurve(how, ns.Get(health and "prdHealthOnlyAt" or "prdPowerOnlyAt"))
    if not curve then return nil end
    local ok, got
    if health then
        if not UnitHealthPercent then return nil end
        ok, got = pcall(UnitHealthPercent, "player", false, curve)
    else
        if not UnitPowerPercent then return nil end
        ok, got = pcall(UnitPowerPercent, "player", nil, false, curve)
    end
    if not ok or got == nil then return nil end
    return got
end

local function OnlyPart(part, kind)
    if not part then return end
    local alpha = OnlyAlpha(kind)
    if alpha == nil then
        if only.touched[kind] then
            only.touched[kind] = nil
            part:SetAlpha(1)
        end
        return
    end
    if pcall(part.SetAlpha, part, alpha) then only.touched[kind] = true end
end

local function OnlyUpdate()
    local frame = _G.PersonalResourceDisplayFrame
    if not frame then return end
    OnlyPart(frame.HealthBarsContainer, "health")
    -- (Hide the flat bar keeps the power bar invisible.)
    if not flatHidden then OnlyPart(frame.PowerBar, "power") end
end
R.OnlyUpdate, R.OnlyAlpha = OnlyUpdate, OnlyAlpha -- (for the tests)

-- Listens only while a bar is set to show under or over a percent.
local function OnlyListen()
    local want = ns.Get("prdHealthOnly") == "under" or ns.Get("prdPowerOnly") ~= "always"
    if want and not only.events then
        only.events = CreateFrame("Frame")
        only.events:SetScript("OnEvent", OnlyUpdate)
        if EventRegistry and EventRegistry.RegisterCallback then
            pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Enter", function()
                only.editing = true
                OnlyUpdate()
            end, only)
            pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Exit", function()
                only.editing = false
                OnlyUpdate()
            end, only)
        end
    end
    local events = only.events
    if not events then return end
    if want then
        events:RegisterUnitEvent("UNIT_HEALTH", "player")
        events:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
        events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
        events:RegisterUnitEvent("UNIT_MAXPOWER", "player")
        events:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
        events:RegisterEvent("PLAYER_ENTERING_WORLD")
    else
        events:UnregisterAllEvents()
    end
end

local function OnlyApply()
    OnlyListen()
    OnlyUpdate()
end

-- Your bars' edges from the middle of the screen, in the screen's units
-- (Layout.lua L:Stack: left, right, top and bottom, and the gap between
-- rows), or nil with nothing to stand beside. Both bars go there.
function R:PlaceVertical(span)
    if span and not (span.top - span.bottom >= VERT_LEAST and span.right > span.left) then span = nil end
    vertSpan = span
    if combo and ns.Get("prdComboColumn") then ComboSet() end
    VertUpdate()
end

-- The width the display was given to match your rows, while it's matching.
local matched

-- As wide as your widest row while a layout holds your bars (and the choice
-- is on), or else as wide as your own width while that's ticked: the same
-- widths Blizzard's own Bar Width setting changes, set after Blizzard sets
-- its own. Otherwise its width is Blizzard's again. Never in combat; it
-- waits for the fight to end.
function R:Match()
    local frame = _G.PersonalResourceDisplayFrame
    if not frame then return end
    if InCombatLockdown() then
        self.pendingMatch = true
        return
    end
    self.pendingMatch = nil
    local want = ns.Layout and ns.Layout:MatchWidth()
    -- Or a width of your own (Layout page, a player's idea) while nothing matches it to your rows.
    if not want and ns.Get("prdOwnWidth") then want = ns.Get("prdWidth") end
    local width
    if want then
        local own = frame:GetEffectiveScale()
        if not (type(own) == "number" and own > 0) then return end
        width = want * UIParent:GetEffectiveScale() / own
    elseif matched then
        local base, percent = frame.defaultBarWidth, frame.barWidthPercent
        if type(base) == "number" and type(percent) == "number" then width = base * percent / 100 end
    end
    if not width then return end
    matched = want and width or nil
    for _, part in ipairs({ frame, frame.HealthBarsContainer, frame.PowerBar, frame.AlternatePowerBar, frame.ClassFrameContainer }) do
        if part then part:SetWidth(width) end
    end
end

-- Blizzard has just set its own width (Edit Mode): the match or your own
-- width goes back on, and anything beside the display moves (without a
-- layout, Stack only does that and places the cast bar).
local function Rematch()
    matched = nil
    if ns.Layout then
        ns.Layout:Stack()
    elseif ns.CastBar then
        ns.CastBar:Place()
    end
end

local function Hook()
    local frame = _G.PersonalResourceDisplayFrame
    if not frame then return false end
    if ns.loaded.prdSkin then
        local health = frame.HealthBarsContainer and frame.HealthBarsContainer.healthBar or frame.healthbar
        Restyle(health, "prdHealth", HEAL_PIECES)
        Restyle(frame.PowerBar, "prdPower", COST_PIECES, true)
        -- (Retail: only a mana extra bar takes the power colour; a monk's
        -- Stagger keeps its own warning colours, Ebon Might and Soul
        -- Fragments theirs. Audit 31 Dec 2026.)
        local extra = frame.AlternatePowerBar
        if not ns.RETAIL or (extra and extra.powerName == "MANA") then
            Restyle(extra, "prdPower")
            -- (ResourceExtras.lua: the extra bar is always mana, and the swing
            -- cost goes on the main power bar.)
            if bars[extra] then bars[extra].powerType = 0 end
        end
        if ns.ResourceExtras then ns.ResourceExtras.main, ns.ResourceExtras.extra = frame.PowerBar, frame.AlternatePowerBar end
    end
    -- Combo points, for the classes that have them (the row may be up
    -- already, away from the display while it was switched off), and
    -- their listener (ComboStart).
    local _, class = UnitClass("player")
    if (class == "ROGUE" or class == "DRUID") and not combo then MakeCombo(frame) end
    ComboStart()
    -- Energy in other forms, for druids: silent too until ticked.
    if class == "DRUID" then
        MakeEnergy(frame)
        energyEvents = CreateFrame("Frame")
        energyEvents:SetScript("OnEvent", function(_, event)
            if event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" then EnergyFill() else EnergyUpdate() end
        end)
    end
    -- Your power changing, and Edit Mode setting the bars' height, padding
    -- and which show.
    local function Changed(self)
        ExtraMana(self)
        ComboUpdate()
        EnergyUpdate()
        VertLook() -- (Blizzard has just coloured its power bar for your power)
        FlatAlpha() -- (and may have shown it again)
        OnlyUpdate() -- (your power type may have changed)
        -- Blizzard has just tinted the spent flash again, setting the power
        -- bar up, and what a cast will cost if your power type changed.
        local power = Part(self, "PowerBar")
        local state = power and bars[power]
        if state then
            local own = Own(state)
            Flash(state, own or state.blizzard, ns.Get("barStyle") == "outline")
            CostTint(state, own)
        end
    end
    -- Hooked through Safely: anything going wrong is reported once, never
    -- handed back to Blizzard's call (Edit Mode's setters carry on after).
    local hooked = Safely(Changed)
    for _, method in ipairs({ "UpdatePowerBar", "UpdateAlternatePowerBar", "SetPowerBarHeight", "SetBarPadding",
        "SetHidePower", "SetHideAltPower", "SetHideHealth" }) do
        if type(frame[method]) == "function" then hooksecurefunc(frame, method, hooked) end
    end
    if type(frame.UpdateBarWidth) == "function" then hooksecurefunc(frame, "UpdateBarWidth", Safely(Rematch)) end
    Changed(frame)
    OnlyListen()
    TryText()
    return true
end

-- Whether the display is there to restyle: Blizzard loads it once it's on.
function R:Shown()
    return _G.PersonalResourceDisplayFrame ~= nil
end

-- Redraws the bars after a choice changes.
function R:Apply()
    for bar, state in pairs(bars) do TryLook(bar, state) end
    ExtraMana(_G.PersonalResourceDisplayFrame)
    ComboLook()
    ComboUpdate()
    EnergyLook()
    EnergyUpdate()
    VertLook()
    VertUpdate()
    FlatAlpha()
    OnlyApply()
    TryText()
end

function R:Start()
    if self.started then return end
    self.started = true
    local ok, found = pcall(Hook)
    if ok and found then return end
    if not ok then
        Fault(found)
        return
    end
    -- Combo points can stay up with the display switched off before
    -- Blizzard has loaded it (Hook takes the row over once it has); your
    -- bars stack round them as they start.
    local fine, err = pcall(function()
        ComboStart()
        ComboSet()
    end)
    if not fine then Fault(err) end
    -- Blizzard loads the display when it's switched on; wait for it.
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("ADDON_LOADED")
    watcher:SetScript("OnEvent", function(frame, _, name)
        if name ~= "Blizzard_PersonalResourceDisplay" then return end
        frame:UnregisterAllEvents()
        local fine, err = pcall(Hook)
        if not fine then Fault(err) end
    end)
end
