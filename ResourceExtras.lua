-- Two extras on the Personal Resource Display's bars, as restyled by
-- Resource.lua (a player's ideas, 28 Nov 2026), each off unless ticked on the
-- Look page:
--   Colour by amount: health from red when low through yellow to green when
--   full; power in its own colour, darker as it empties.
--   Queued swing cost: with Heroic Strike, Cleave, Maul or Raptor Strike
--   waiting for your next swing, what it will cost sits as a dark band at the
--   end of your power bar until the swing goes off.
-- And Show queued spell (6 Dec 2026): the spell going off next, as an icon
-- beside your own cast bar (below).
-- Your health and power are hidden from addons, so nothing here ever reads,
-- compares or works out a sum with them. The game reads them itself: through
-- a colour curve, handing back a colour that goes straight onto the bar, and
-- as the most a status bar can hold, so the cost lands at the right spot.
-- Whether a spell waits for your swing and what it costs are open, even in a
-- fight (SpellDocumentation.lua). Visual only, on the addon's own pieces and
-- the bars' fill colour, as Resource.lua does.
local _, ns = ...

local X = {}
ns.ResourceExtras = X

local function Open(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Open(v) and type(v) == "number" and v or nil end

---------------------------------------------------------------------------
-- Colour by amount
---------------------------------------------------------------------------

local LOW, MID, HEALTHY = { 1, .12, .12 }, { 1, .82, .1 }, { .15, .85, .2 }
-- Power keeps its own colour and darkens as it empties (Squirt, 28 Nov 2026:
-- red to yellow to its colour ran rage red to yellow to red, and barely moved
-- energy's yellow). EMPTY is how much of the colour is left at nothing.
local EMPTY = .3
local curves = {}

-- The highlight's steps (a player's idea, 9 Dec 2026: rage in colours of its
-- own at levels picked, like 30, 60 and 80): the colour below a level runs
-- to just under it, then the level's from just under it. Both points sit
-- within a fifty-thousandth of the level, closer than one point of power on
-- any bar, so the colour turns at the same amount as the glow (Rings, below).
local STEP_BEFORE, STEP_AT = .00002, .00001

-- One curve per colour and kind, made once. Health: red, yellow at half,
-- then green. Power, mode "dim": its colour darkened at empty, then in full;
-- "flat": its colour all the way. levels: the highlight's, lowest first
-- (Highlight), each its colour from its share of the bar up; under the
-- lowest the bar's own colour as its mode runs.
local function Curve(colour, mode, levels)
    local r, g, b = Number(colour[1]), Number(colour[2]), Number(colour[3])
    if not (r and g and b) then return nil end
    local key = string.format("%s %.3f %.3f %.3f", mode, r, g, b)
    for _, level in ipairs(levels or {}) do
        local c = level.colour
        key = key .. string.format(" %.3f %.3f %.3f %.4f", c[1], c[2], c[3], level.at)
    end
    if levels and levels.full then key = key .. " full" end
    if curves[key] ~= nil then return curves[key] or nil end
    local make = C_CurveUtil and C_CurveUtil.CreateColorCurve
    local ok, curve = pcall(make)
    if not ok or not curve or type(CreateColor) ~= "function" then
        curves[key] = false
        return nil
    end
    if Enum and Enum.LuaCurveType then pcall(curve.SetType, curve, Enum.LuaCurveType.Linear) end
    -- The bar's own colour at a share of it, as this mode runs.
    local function At(share)
        if mode ~= "dim" then return CreateColor(r, g, b) end
        local k = EMPTY + (1 - EMPTY) * share
        return CreateColor(r * k, g * k, b * k)
    end
    if mode == "health" then
        curve:AddPoint(0, CreateColor(LOW[1], LOW[2], LOW[3]))
        curve:AddPoint(.5, CreateColor(MID[1], MID[2], MID[3]))
        curve:AddPoint(1, CreateColor(r, g, b))
    elseif levels and #levels > 0 then
        -- The colour in use under each level: the bar's own (as its mode
        -- runs) under the first, then each level's own.
        local below = At
        curve:AddPoint(0, At(0))
        for _, level in ipairs(levels) do
            local before = level.at - STEP_BEFORE
            if before > 0 then curve:AddPoint(before, below(before)) end
            local c = level.colour
            curve:AddPoint(level.at - STEP_AT, CreateColor(c[1], c[2], c[3]))
            below = function() return CreateColor(c[1], c[2], c[3]) end
        end
        -- Own colour at full: the top level's colour to just under full, the
        -- bar's own at full (a level at 100% itself keeps full).
        if levels.full and levels[#levels].at < 1 then
            curve:AddPoint(1 - STEP_AT, below(1 - STEP_AT))
            curve:AddPoint(1, At(1))
        else
            curve:AddPoint(1, below(1))
        end
    else
        curve:AddPoint(0, At(0))
        curve:AddPoint(1, At(1))
    end
    curves[key] = curve
    return curve
end

-- The highlight's levels in use while ticked, lowest first: each its share
-- (0.6 for 60%), colour and glow, and .full for Own colour at full. Two at
-- the same level: the later one's. Nil with none on.
local function Highlight()
    if ns.Get("prdHighlight") ~= true then return nil end
    local list, at = {}, {}
    for _, keys in ipairs(ns.HIGHLIGHT_LEVELS) do
        local share = Number(ns.Get(keys.at))
        if ns.Get(keys.on) == true and share then
            share = share / 100
            local level = { at = share, colour = ns.TimeColour(ns.ColourKey(keys.colour)), glow = ns.Get(keys.glow) == true }
            if at[share] then list[at[share]] = level else
                list[#list + 1] = level
                at[share] = #list
            end
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.at < b.at end)
    list.full = ns.Get("prdHighFull") == true
    return list
end

-- The colour the game hands back goes onto the fill as it is: never opened.
local function Lay(texture, result)
    texture:SetVertexColor(result:GetRGB())
end

-- One restyled bar (Resource.lua's Look calls this after colouring it). The
-- highlight goes on the display's main power bar only (X.main): the extra
-- mana bar beside rage or energy keeps its own.
function X:Paint(bar, state)
    if not (bar and state) then return end
    local health = state.setting == "prdHealth"
    local byAmount = ns.Get("prdByAmount") == true
    local levels
    if not health and bar == X.main then levels = Highlight() end
    if not (byAmount or levels) then return end
    local curve
    if health then
        curve = Curve(HEALTHY, "health")
    else
        curve = Curve(state.colourNow or HEALTHY, byAmount and "dim" or "flat", levels)
    end
    if not curve then return end
    local ok, result
    if health then
        ok, result = pcall(UnitHealthPercent, "player", true, curve)
    else
        ok, result = pcall(UnitPowerPercent, "player", state.powerType, false, curve)
    end
    if not ok or result == nil then return end
    local texture = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if texture then pcall(Lay, texture, result) end
end

local function PaintAll()
    local restyled = ns.Resource and ns.Resource.restyled
    if not restyled then return end
    for bar, state in pairs(restyled) do X:Paint(bar, state) end
end

---------------------------------------------------------------------------
-- Queued swing cost
---------------------------------------------------------------------------

-- The next-swing spells, every rank (Ranks.lua), by their English names
-- only as keys into that list: what's checked is each rank's ID.
local SWINGS = { "Heroic Strike", "Cleave", "Maul", "Raptor Strike" }
local SHADE = { 0, 0, 0, .55 }

-- Every rank's ID of the next-swing spells, as a set.
local swingIDs
local function SwingIDs()
    if swingIDs then return swingIDs end
    swingIDs = {}
    for _, name in ipairs(SWINGS) do
        for _, id in ipairs(ns.RANKS and ns.RANKS[name] or {}) do swingIDs[id] = true end
    end
    return swingIDs
end

-- The action bar slots holding one of them (as a spell, or a macro that
-- casts one), found again whenever your bars change. The game marks a
-- waiting swing on its button (IsCurrentAction, seen in a fight 28 Nov 2026:
-- slot 109 while Heroic Strike waited) but not on the spell itself
-- (C_Spell.IsCurrentSpell answered false then).
-- The same look over your bars also keeps every spell on them, each once
-- (spells: the IDs Show queued spell asks the game about, below).
local MAX_SLOT = 180
local slots, spells, slotsDirty = {}, {}, true
local function Call(api, ...)
    if type(api) ~= "function" then return nil end
    local ok, a, b = pcall(api, ...)
    if ok then return a, b end
    return nil
end
local function FindSlots()
    slotsDirty = false
    slots, spells = {}, {}
    local info = C_ActionBar and C_ActionBar.GetActionInfo or GetActionInfo
    local ids, seen = SwingIDs(), {}
    for slot = 1, MAX_SLOT do
        local kind, id = Call(info, slot)
        if Open(kind) and Open(id) then
            if kind == "macro" then id = Call(GetMacroSpell, id) end
            if Open(id) and type(id) == "number" then
                if ids[id] then slots[#slots + 1] = { slot = slot, id = id } end
                if (kind == "spell" or kind == "macro") and not seen[id] then seen[id], spells[#spells + 1] = true, id end
            end
        end
    end
end

-- The spell waiting for your swing, by the ID of its rank, or nil.
local function Queued()
    if slotsDirty then FindSlots() end
    local current = C_ActionBar and C_ActionBar.IsCurrentAction or IsCurrentAction
    for _, held in ipairs(slots) do
        local on = Call(current, held.slot)
        if Open(on) and on == true then return held.id end
    end
    return nil
end

-- What it costs, in the bar's own power.
local function Cost(id)
    local ask = C_Spell and C_Spell.GetSpellPowerCost
    if type(ask) ~= "function" then return nil end
    local ok, costs = pcall(ask, id)
    if not ok or type(costs) ~= "table" then return nil end
    for _, entry in ipairs(costs) do
        local cost = type(entry) == "table" and Number(entry.cost)
        if cost and cost > 0 then return cost end
    end
    return nil
end

-- The band: a clip over the bar, and inside it a bar that fills leftwards
-- from where your power ends, as wide as the whole bar, holding as much as
-- your power can (the game's number, handed on as it is) with the cost in it.
local band
local function Band(bar)
    if band and band.owner == bar then return band end
    local clip = CreateFrame("Frame", nil, bar)
    clip:SetAllPoints(bar)
    clip:SetClipsChildren(true)
    clip:SetFrameLevel(bar:GetFrameLevel() + 3)
    local cost = CreateFrame("StatusBar", nil, clip)
    cost:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    cost:SetStatusBarColor(SHADE[1], SHADE[2], SHADE[3], SHADE[4])
    cost:SetReverseFill(true)
    local fill = bar:GetStatusBarTexture()
    cost:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
    cost:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
    -- Its own line where the cost begins, so it reads as a part held back.
    local edge = cost:CreateTexture(nil, "OVERLAY")
    edge:SetColorTexture(1, 1, 1, .7)
    edge:SetWidth(1)
    edge:SetPoint("TOP", cost:GetStatusBarTexture(), "TOPLEFT", 0, 0)
    edge:SetPoint("BOTTOM", cost:GetStatusBarTexture(), "BOTTOMLEFT", 0, 0)
    clip:Hide()
    band = { owner = bar, clip = clip, cost = cost }
    return band
end

local function Hide()
    if band then band.clip:Hide() end
end

local function ShowCost()
    local bar = X.main
    if not (bar and ns.Get("prdQueued") and bar:IsVisible()) then return Hide() end
    local id = Queued()
    local cost = id and Cost(id)
    if not cost then return Hide() end
    local width = Number(bar:GetWidth())
    if not width or width <= 0 then return Hide() end
    local b = Band(bar)
    b.cost:SetWidth(width)
    local ok = pcall(b.cost.SetMinMaxValues, b.cost, 0, UnitPowerMax("player"))
    if not ok then return Hide() end
    b.cost:SetValue(cost)
    b.clip:Show()
end

---------------------------------------------------------------------------
-- Highlight's glow (a player's idea, 9 Dec 2026)
---------------------------------------------------------------------------
-- A level's Glow: a pulsing edge in its colour round the main power bar
-- while your power is at that level or over it. Your power is never read:
-- each side of an edge is a status bar that holds from one under the level
-- to the level itself, handed your power as it is, so the game fills it all
-- at the level and over and leaves it empty under (power comes in whole
-- points). One edge per glowing level, all in the same spot just outside
-- the bar's own 1px edge, the higher levels' over the lower ones', so the
-- highest one reached shows. They pulse together, as one frame.
local RING_SIZE, RING_GAP = 2, 1
local glow -- { owner, frame, pulse, rings }

local function Edge(frame, level)
    local ring = CreateFrame("Frame", nil, frame)
    ring:SetAllPoints(frame)
    ring:SetFrameLevel(frame:GetFrameLevel() + level)
    local sides = {}
    local function Side(a, b, wide)
        local side = CreateFrame("StatusBar", nil, ring)
        side:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        side:SetPoint(a)
        side:SetPoint(b)
        if wide then side:SetHeight(RING_SIZE) else side:SetWidth(RING_SIZE) end
        side:SetMinMaxValues(0, 1)
        side:SetValue(0)
        sides[#sides + 1] = side
    end
    Side("TOPLEFT", "TOPRIGHT", true)
    Side("BOTTOMLEFT", "BOTTOMRIGHT", true)
    Side("TOPLEFT", "BOTTOMLEFT", false)
    Side("TOPRIGHT", "BOTTOMRIGHT", false)
    ring:Hide()
    return { frame = ring, sides = sides }
end

local function Glow(bar)
    if glow and glow.owner == bar then return glow end
    if glow then glow.frame:Hide() end
    local out = RING_SIZE + RING_GAP
    local frame = CreateFrame("Frame", nil, bar)
    frame:SetPoint("TOPLEFT", -out, out)
    frame:SetPoint("BOTTOMRIGHT", out, -out)
    frame:SetFrameLevel(bar:GetFrameLevel() + 4)
    local rings = {}
    for i = 1, #ns.HIGHLIGHT_LEVELS do rings[i] = Edge(frame, i) end
    -- The pulse: from full to faint and back, all the time it's up.
    local pulse = frame:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(.25)
    fade:SetDuration(.5)
    frame:Hide()
    glow = { owner = bar, frame = frame, pulse = pulse, rings = rings }
    X.glow = glow -- (for the tests)
    return glow
end

local function HideRing()
    if glow then
        glow.frame:Hide()
        glow.pulse:Stop()
    end
end

local function ShowRing()
    local bar = X.main
    local glowing = {}
    for _, level in ipairs(Highlight() or {}) do
        if level.glow then glowing[#glowing + 1] = level end
    end
    if not (bar and #glowing > 0) then return HideRing() end
    local kind = Number(UnitPowerType("player"))
    local most = kind and Number(UnitPowerMax("player", kind))
    if not most or most <= 0 then return HideRing() end
    local g = Glow(bar)
    local now = UnitPower("player", kind)
    for i, ring in ipairs(g.rings) do
        local level = glowing[i]
        ring.frame:SetShown(level ~= nil)
        if level then
            local need = math.max(1, math.ceil(level.at * most - .0001))
            local colour = level.colour
            for _, side in ipairs(ring.sides) do
                side:SetStatusBarColor(colour[1], colour[2], colour[3], 1)
                side:SetMinMaxValues(need - 1, need)
                side:SetValue(now)
            end
        end
    end
    g.frame:Show()
    if not g.pulse:IsPlaying() then g.pulse:Play() end
end

---------------------------------------------------------------------------
-- Queued spell (terninn's ask, Squirt's yes, 6 Dec 2026)
---------------------------------------------------------------------------
-- Off unless ticked (Show queued spell, beside Show queued swing cost): the
-- spell that goes off next, as a small icon just right of your own cast bar.
-- A spell the game holds for you while a cast or the global cooldown runs
-- (IsCurrentSpell for a spell on your bars that isn't the one being cast,
-- nor Attack, Auto Shot or one waiting for a target) comes first; else one
-- waiting for your next swing (Queued(), as the cost's band). Only while your
-- cast bar or swing timer is on (Cast bar page): it sits beside that bar,
-- in a cast or between them. Driven by the game's events alone, heard only
-- while ticked; nothing runs each frame.
local ATTACK = 6603 -- current while you auto-attack
local QUEUE_EVENTS = { "CURRENT_SPELL_CAST_CHANGED", "ACTIONBAR_UPDATE_STATE", "PLAYER_ENTERING_WORLD" }
local QUEUE_UNIT_EVENTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }
local queue -- the icon, made the first time it shows

-- Whether the game answers true for a spell (secret or no answer: false).
local function Says(api, id)
    local on = Call(api, id)
    return Open(on) and on == true
end

local function NameOf(id)
    local name = Call(C_Spell and C_Spell.GetSpellName, id)
    if not Open(name) then return nil end
    if type(name) ~= "string" then name = Call(GetSpellInfo, id) end
    return Open(name) and type(name) == "string" and name or nil
end

-- The spell held for after the cast or the global cooldown, by ID, or nil.
local function Held()
    if slotsDirty then FindSlots() end
    local targeting = Call(SpellIsTargeting)
    if Open(targeting) and targeting then return nil end
    local castName, _, _, _, _, _, _, _, castID = UnitCastingInfo("player")
    local channelName, _, _, _, _, _, _, channelID = UnitChannelInfo("player")
    local busy = {}
    for _, v in ipairs({ castID, channelID }) do
        if Open(v) and type(v) == "number" then busy[v] = true end
    end
    local busyName = {}
    for _, v in ipairs({ castName, channelName }) do
        if Open(v) and type(v) == "string" then busyName[v] = true end
    end
    local current = C_Spell and C_Spell.IsCurrentSpell or IsCurrentSpell
    local repeating = C_Spell and C_Spell.IsAutoRepeatSpell or IsAutoRepeatSpell
    local swings = SwingIDs()
    for _, id in ipairs(spells) do
        if id ~= ATTACK and not busy[id] and not swings[id] and Says(current, id) and not Says(repeating, id) then
            local name = NameOf(id)
            if not (name and busyName[name]) then return id end
        end
    end
    return nil
end

local function QueueIcon()
    if queue then return queue end
    queue = CreateFrame("Frame", nil, UIParent)
    queue.edge = queue:CreateTexture(nil, "BACKGROUND")
    queue.edge:SetPoint("TOPLEFT", -1, 1)
    queue.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    queue.edge:SetColorTexture(0, 0, 0, 1)
    queue.icon = queue:CreateTexture(nil, "ARTWORK")
    queue.icon:SetAllPoints()
    if ns.Style and ns.Style.Zoom then ns.Style:Zoom(queue.icon) end
    queue:Hide()
    X.queue = queue
    return queue
end

local function HideQueue()
    if queue then
        queue:Hide()
        queue.id = nil
    end
end

-- Shows the next spell beside your cast bar, or nothing.
local function ShowNext()
    local row = ns.CastBar and ns.CastBar.row
    if not (ns.Get("queuedSpell") and row and row:IsShown()) then return HideQueue() end
    local id = Held() or Queued()
    local texture = id and Call(C_Spell and C_Spell.GetSpellTexture or GetSpellTexture, id)
    if not Open(texture) or not texture then return HideQueue() end
    local q = QueueIcon()
    local size = Number(row:GetHeight()) or 18
    if size < 12 then size = 12 end
    q:SetSize(size, size)
    q:ClearAllPoints()
    q:SetPoint("LEFT", row, "RIGHT", 4, 0)
    q.icon:SetTexture(texture)
    q.id = id
    q:Show()
end

local queueWatch = CreateFrame("Frame")
queueWatch:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then return X:Queue() end
    local ok = pcall(ShowNext)
    if not ok then HideQueue() end
end)
queueWatch:RegisterEvent("PLAYER_LOGIN")
local listening = false

-- Its events heard while ticked, and the icon as things are now.
function X:Queue()
    local want = ns.Get("queuedSpell") == true
    if want ~= listening then
        listening = want
        for _, event in ipairs(QUEUE_EVENTS) do
            pcall(want and queueWatch.RegisterEvent or queueWatch.UnregisterEvent, queueWatch, event)
        end
        for _, event in ipairs(QUEUE_UNIT_EVENTS) do
            if want then pcall(queueWatch.RegisterUnitEvent, queueWatch, event, "player") else pcall(queueWatch.UnregisterEvent, queueWatch, event) end
        end
    end
    local ok = pcall(ShowNext)
    if not ok then HideQueue() end
end

---------------------------------------------------------------------------
-- Show spell cost (a player's idea, 18 Dec 2026)
---------------------------------------------------------------------------
-- The spell named on the text panel: one cast's cost shaded at the end of
-- the power bar it's paid from, and a thin mark at each further cast back
-- along the fill, so the pieces left are the casts left (form swaps on the
-- druid's extra mana bar in cat form, say). Your power is never read: the
-- shade and marks hang off the fill's right end, each placed from the cost,
-- your most and the bar's width (all open), and a clip over the bar cuts off
-- whatever runs past its start.
local COST_SHADE, COST_MARK = { 0, 0, 0, .4 }, { 0, 0, 0, .85 }
local COST_MARKS = 40 -- the most marks drawn: more than that can't be told apart
local POWER_WORDS = { [0] = "mana", [1] = "rage", [2] = "focus", [3] = "energy" }
if ns.RETAIL then -- (its class powers, 1 Jan 2027: Enum.PowerType's numbers)
    for kind, word in pairs({ [4] = "combo points", [5] = "runes", [6] = "Runic Power", [7] = "Soul Shards", [8] = "Astral Power",
        [9] = "Holy Power", [11] = "Maelstrom", [12] = "Chi", [13] = "Insanity", [17] = "Fury", [18] = "Pain", [19] = "Essence" }) do
        POWER_WORDS[kind] = word
    end
end
local costParts = {} -- per bar: { clip, holder, shade, marks }
local costShown -- the bar showing it, and costKey what it was laid out for
local costKey

-- The spell named, by its ID: a number as it is, a name looked up among
-- your spells. Nil with none named or none found.
local function CostSpell()
    local text = ns.Get("prdCostSpell")
    if type(text) ~= "string" then return nil end
    text = text:match("^%s*(.-)%s*$")
    if text == "" then return nil end
    local id = tonumber(text)
    if id then return id end
    local info = Call(C_Spell and C_Spell.GetSpellInfo, text)
    return type(info) == "table" and Number(info.spellID) or nil
end

-- What one cast costs and in which power (Enum.PowerType), or nil.
local function CostOf(id)
    local costs = Call(C_Spell and C_Spell.GetSpellPowerCost, id)
    if type(costs) ~= "table" then return nil end
    for _, entry in ipairs(costs) do
        local cost = type(entry) == "table" and Number(entry.cost)
        if cost and cost > 0 then return cost, Number(entry.type) end
    end
    return nil
end

-- For the text panel: the spell found, its name, icon and cost in words
-- ("Cat Form", icon, "180 mana"), or nil with none found.
function X:CostInfo()
    local id = CostSpell()
    if not id then return nil end
    local name = Call(C_Spell and C_Spell.GetSpellName, id)
    local icon = Call(C_Spell and C_Spell.GetSpellTexture, id)
    local cost, kind = CostOf(id)
    local words = cost and (math.floor(cost + .5) .. " " .. (POWER_WORDS[kind] or "power")) or "no cost"
    return Open(name) and name or tostring(id), Open(icon) and icon or nil, words
end

-- The bar it's paid from: the main power bar in that power, else a druid's
-- extra mana bar while it's up beside rage or energy.
local function CostBar(kind)
    local now = Call(UnitPowerType, "player")
    if not Open(now) then return nil end
    if kind == nil or kind == now then return X.main end
    local extra = X.extra
    if kind == 0 and extra and extra:IsVisible() and Number(extra:GetAlpha()) and extra:GetAlpha() > 0 then return extra end
    return nil
end

-- A bar's shade and marks, made the first time: a clip over the bar, and in
-- it a holder pinned to the fill's right end.
local function CostParts(bar)
    if costParts[bar] then return costParts[bar] end
    local clip = CreateFrame("Frame", nil, bar)
    clip:SetAllPoints(bar)
    clip:SetClipsChildren(true)
    clip:SetFrameLevel(bar:GetFrameLevel() + 2)
    local holder = CreateFrame("Frame", nil, clip)
    local fill = bar:GetStatusBarTexture()
    holder:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
    holder:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
    holder:SetWidth(1)
    local shade = holder:CreateTexture(nil, "ARTWORK")
    shade:SetColorTexture(COST_SHADE[1], COST_SHADE[2], COST_SHADE[3], COST_SHADE[4])
    shade:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
    shade:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
    clip:Hide()
    costParts[bar] = { clip = clip, holder = holder, shade = shade, marks = {} }
    return costParts[bar]
end

local function HideSpellCost()
    for _, parts in pairs(costParts) do parts.clip:Hide() end
    costShown, costKey = nil, nil
end

-- Laid out again only when the spell, its cost, your most or the bar's
-- width changed.
local function ShowSpellCost()
    if not ns.Get("prdCost") then return HideSpellCost() end
    local id = CostSpell()
    if not id then return HideSpellCost() end
    local cost, kind = CostOf(id)
    if not cost then return HideSpellCost() end
    local bar = CostBar(kind)
    if not (bar and bar:IsVisible()) then return HideSpellCost() end
    local most = Number(Call(UnitPowerMax, "player", kind))
    local width = Number(bar:GetWidth())
    if not (most and most > 0 and width and width > 0) then return HideSpellCost() end
    local key = string.format("%s %s %.2f %s %.2f", tostring(bar), tostring(id), cost, tostring(most), width)
    if key == costKey then return end
    if costShown and costShown ~= bar then costParts[costShown].clip:Hide() end
    local parts = CostParts(bar)
    local step = width * cost / most
    parts.shade:SetWidth(math.max(1, step))
    -- A mark where each further cast begins: the first at the shade's start.
    local count = math.min(COST_MARKS, math.floor(most / cost))
    for i = 1, math.max(count, #parts.marks) do
        local mark = parts.marks[i]
        if i <= count then
            if not mark then
                mark = parts.holder:CreateTexture(nil, "OVERLAY")
                mark:SetColorTexture(COST_MARK[1], COST_MARK[2], COST_MARK[3], COST_MARK[4])
                mark:SetWidth(1)
                parts.marks[i] = mark
            end
            mark:ClearAllPoints()
            mark:SetPoint("TOP", parts.holder, "TOPRIGHT", -i * step, 0)
            mark:SetPoint("BOTTOM", parts.holder, "BOTTOMRIGHT", -i * step, 0)
            mark:Show()
        elseif mark then
            mark:Hide()
        end
    end
    parts.clip:Show()
    costShown, costKey = bar, key
end

-- Each update (the driver below), with anything going wrong hiding it.
X.costParts = costParts -- (read by the tests)
function X:SpellCost()
    local ok = pcall(ShowSpellCost)
    if not ok then HideSpellCost() end
end

---------------------------------------------------------------------------
-- Driving it
---------------------------------------------------------------------------

local driver = CreateFrame("Frame")
local waited = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + (Number(elapsed) or 0)
    if waited < .1 then return end
    waited = 0
    local ok = pcall(ShowCost)
    if not ok then Hide() end
    X:SpellCost()
end)
driver:SetScript("OnEvent", function(_, _, unit)
    if unit == nil or (Open(unit) and unit == "player") then
        PaintAll()
        local ok = pcall(ShowRing)
        if not ok then HideRing() end
    end
end)
for _, event in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
    "PLAYER_ENTERING_WORLD" }) do
    pcall(driver.RegisterUnitEvent, driver, event, "player")
end
pcall(driver.RegisterEvent, driver, "PLAYER_ENTERING_WORLD")

-- Your bars changed: which slots hold a next-swing spell is found again.
local barsWatch = CreateFrame("Frame")
barsWatch:SetScript("OnEvent", function() slotsDirty = true end)
for _, event in ipairs({ "ACTIONBAR_SLOT_CHANGED", "UPDATE_BONUS_ACTIONBAR", "ACTIONBAR_PAGE_CHANGED", "SPELLS_CHANGED",
    "UPDATE_MACROS", "PLAYER_ENTERING_WORLD" }) do
    pcall(barsWatch.RegisterEvent, barsWatch, event)
end

-- A tick changed on the Look page: painted again now, the band hidden at once.
function X:Refresh()
    if ns.Resource and ns.Resource.Apply then pcall(ns.Resource.Apply, ns.Resource) end
    PaintAll()
    if not ns.Get("prdQueued") then Hide() end
    HideSpellCost() -- (laid out again on the next update, with the spell as it is now)
    local ok = pcall(ShowRing)
    if not ok then HideRing() end
    self:Queue()
end
