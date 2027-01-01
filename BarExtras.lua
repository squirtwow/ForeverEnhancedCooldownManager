-- Your bars' extras: what they do with your mouse, your cursor and your focus.
-- * Show in full on mouseover (each bar's Hide when): a bar faded or hidden
--   out of combat shows in full while your mouse is over its spot. The bars
--   never take the mouse (they stay click-through), and a hidden frame can't
--   say the mouse is over it, so the cursor is held against the bar's spot
--   by numbers, by one small poll that only runs while a ticked bar is faded
--   or hidden with something on it.
-- * Follow my cursor (a Buffs or Debuffs bar's Follow): the bar sits by your
--   cursor, out of your layout's rows, and goes back to its own spot when
--   unticked or while your bars are arranged. The Buffs and Debuffs bars
--   hold the game's aura containers, which may not be moved in a fight: there
--   it follows only while the game says it can (IsProtected), else it waits
--   where the fight found it.
-- * By my focus's nameplate (a Cooldowns or Utility bar's Follow): the bar
--   sits beside your focus's nameplate while you have a focus you can attack,
--   and is hidden while you haven't. No nameplate (off screen, too far, or
--   one the game keeps from addons): the bar shows in its own spot.
-- * Tooltips on icons (Icon details): hovering an icon on your own bars shows
--   a small box of the addon's own (never the game's tooltip) with the game's
--   tooltip text for it, read through the tooltip reader (else its name and
--   what it does), and its cooldown left, polled only while it's ticked and a
--   bar is in sight; in a fight too unless In combat too is unticked.
-- Nothing here is set on a frame of Blizzard's: a nameplate is only anchored
-- to and asked whether it's forbidden.
local _, ns = ...

local X = {}
ns.BarExtras = X

local HOVER_POLL = .1 -- how often the mouse is looked for over a faded or hidden bar
local TIP_POLL = .05 -- and over your icons, with Tooltips on icons
local PAD = 2 -- a bar's spot reaches this far past its edges for the mouse
local TIP_WIDTH = 230

local function Open(value)
    return not (issecretvalue and issecretvalue(value))
end

-- Whether the game won't let the addon move a frame now: in a fight, one it
-- says is protected or whose anchors are restricted (the Buffs and Debuffs
-- bars hold its aura containers). Out of a fight, never.
local function Stuck(frame)
    if not InCombatLockdown() then return false end
    for _, method in ipairs({ "IsProtected", "IsAnchoringRestricted" }) do
        local ask = frame[method]
        if type(ask) == "function" then
            local ok, answer = pcall(ask, frame)
            if not ok or not Open(answer) or answer then return true end
        end
    end
    return false
end

-- Each bar the addon has made.
local function Each(fn)
    local B = ns.Bars
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        local bar = B:Get(key)
        if bar then fn(bar, key) end
    end
end

-- Whether the cursor is over a frame's spot, shown or not: its rectangle, in
-- the screen's units, against the cursor's (the game gives the cursor in the
-- screen's pixels; the frame's own scale turns one into the other).
function X:Over(frame)
    if not (frame and type(GetCursorPosition) == "function") then return false end
    local x, y = GetCursorPosition()
    local cx, cy = frame:GetCenter()
    local scale = frame:GetEffectiveScale()
    if type(x) ~= "number" or type(y) ~= "number" or type(cx) ~= "number" or type(cy) ~= "number"
        or type(scale) ~= "number" or scale <= 0 then
        return false
    end
    local width, height = frame:GetWidth() or 0, frame:GetHeight() or 0
    x, y = x / scale, y / scale
    return math.abs(x - cx) <= width / 2 + PAD and math.abs(y - cy) <= height / 2 + PAD
end

-- Show in full on mouseover ---------------------------------------------------------------

-- From Bars.lua B:UpdateShown, for each bar: whether it shows in full now
-- for the mouse. mode: what out of combat would make it ("fade" or "hide");
-- arranging: in a fight, unlocked or in Edit Mode, when it's in full anyway.
-- A bar with nothing on it has nothing to show.
function X:Hovered(bar, mode, arranging)
    local wanted = not arranging and (mode == "fade" or mode == "hide") and bar.data.mouseover == true and (bar.count or 0) > 0
    bar.hoverWanted = wanted or nil
    if not wanted then bar.hovered = nil end
    bar.hoverShown = wanted and bar.hovered or nil
    return bar.hoverShown == true
end

local hoverDriver
local function HoverTick(self, elapsed)
    self.wait = (self.wait or 0) - elapsed
    if self.wait > 0 then return end
    self.wait = HOVER_POLL
    local changed = false
    Each(function(bar)
        if bar.hoverWanted then
            local over = X:Over(bar) or nil
            if over ~= bar.hovered then bar.hovered, changed = over, true end
        end
    end)
    if changed then ns.Bars:UpdateShown() end
end

-- Follow my cursor ----------------------------------------------------------------------------

-- Whether a bar sits by your cursor now: ticked, on, and not while your bars
-- are arranged (unlocked or in Edit Mode), when it's back in its spot to be
-- placed.
function X:Following(bar)
    return bar ~= nil and bar.kind == "aura" and type(bar.data) == "table" and bar.data.followCursor == true
        and ns.Bars:Enabled() and not ns.Bars:Arranging()
end

-- One small frame of the addon's own kept on the cursor, every frame while a
-- bar following it is in sight; the bars hang off it.
local cursor
local followers = {} -- the bars hanging off it now (X:Shown)
local function FollowTick(self)
    local x, y = GetCursorPosition()
    if type(x) ~= "number" or type(y) ~= "number" or (x == self.x and y == self.y) then return end
    -- In a fight, still while the game won't let it or any bar on it move.
    if Stuck(self) then return end
    for i = 1, #followers do
        if Stuck(followers[i]) then return end
    end
    local scale = self:GetEffectiveScale()
    if type(scale) ~= "number" or scale <= 0 then return end
    self.x, self.y = x, y
    self:ClearAllPoints()
    self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
end
local function Cursor()
    if not cursor then
        cursor = CreateFrame("Frame", nil, UIParent)
        cursor:SetSize(1, 1)
        cursor:EnableMouse(false)
        cursor:SetPoint("CENTER")
        X.cursor = cursor -- (for the tests)
    end
    cursor.x = nil
    FollowTick(cursor)
    return cursor
end

-- By my focus's nameplate -------------------------------------------------------------------

-- Whether you have a focus you can attack: there, attackable and not dead.
-- An answer the game keeps secret counts as yes, so the bar stays.
function X:FocusUp()
    local there = UnitExists("focus")
    if not Open(there) then return true end
    if not there then return false end
    local foe = UnitCanAttack("player", "focus")
    if not Open(foe) then return true end
    if not foe then return false end
    local dead = type(UnitIsDeadOrGhost) == "function" and UnitIsDeadOrGhost("focus")
    if Open(dead) and dead == true then return false end
    return true
end

-- From Bars.lua B:UpdateShown: whether a bar ticked By my focus's nameplate
-- hides now, with no focus you can attack (in a fight too). Never while your
-- bars are arranged.
function X:FocusAway(bar)
    return bar.kind == "cooldown" and bar.data.focusPlate == true and not ns.Bars:Arranging() and not self:FocusUp()
end

-- Your focus's nameplate, or nil: none, one the game keeps from addons, or
-- an answer it won't give.
local function FocusPlate()
    local plates = C_NamePlate
    if not (plates and type(plates.GetNamePlateForUnit) == "function") then return nil end
    local ok, plate = pcall(plates.GetNamePlateForUnit, "focus")
    if not ok or type(plate) ~= "table" then return nil end
    if type(plate.IsForbidden) == "function" then
        local asked, forbidden = pcall(plate.IsForbidden, plate)
        if not asked or not Open(forbidden) or forbidden then return nil end
    end
    return plate
end

-- Each side: the bar's point and the plate's it goes to.
local SIDES = { above = { "BOTTOM", "TOP" }, below = { "TOP", "BOTTOM" }, left = { "RIGHT", "LEFT" }, right = { "LEFT", "RIGHT" } }

-- From Bars.lua's Place: whether the bar is held here rather than in its own
-- spot (point: the one it's held by there). By your cursor or your focus's
-- nameplate; in a fight, one the game won't let move stays where it is.
function X:Holds(bar, point)
    local data = bar.data
    if self:Following(bar) then
        if Stuck(bar) then return true end
        local anchor = Cursor()
        bar:ClearAllPoints()
        bar:SetPoint(point, anchor, "CENTER", data.followX, data.followY)
        bar.heldBy = "cursor"
        return true
    end
    if bar.kind == "cooldown" and data.focusPlate == true and ns.Bars:Enabled() and not ns.Bars:Arranging() and self:FocusUp() then
        local plate = FocusPlate()
        if plate then
            if Stuck(bar) then return true end
            local side = SIDES[data.focusSide] or SIDES.above
            local ok = pcall(function()
                bar:ClearAllPoints()
                bar:SetPoint(side[1], plate, side[2], data.focusX, data.focusY)
            end)
            if ok then
                bar.heldBy = "focus"
                return true
            end
        end
    end
    bar.heldBy = nil
    return false
end

-- Each class's spells that stop a cast, by name, the first known going on an
-- empty bar ticked By my focus's nameplate (a warrior's both).
X.INTERRUPTS = { ROGUE = { "Kick" }, WARRIOR = { "Pummel", "Shield Bash" }, MAGE = { "Counterspell" }, SHAMAN = { "Earth Shock" },
    PRIEST = { "Silence" }, PALADIN = { "Hammer of Justice" }, WARLOCK = { "Spell Lock" }, DRUID = { "Feral Charge", "Bash" },
    HUNTER = { "Scatter Shot", "Intimidation" } }
-- Retail's (audit 31 Dec 2026): every class, Earth Shock no interrupt there.
if ns.RETAIL then
    X.INTERRUPTS = { ROGUE = { "Kick" }, WARRIOR = { "Pummel" }, MAGE = { "Counterspell" }, SHAMAN = { "Wind Shear" },
        PRIEST = { "Silence" }, PALADIN = { "Rebuke", "Avenger's Shield" }, WARLOCK = { "Spell Lock", "Axe Toss" },
        DRUID = { "Skull Bash", "Solar Beam" }, HUNTER = { "Counter Shot", "Muzzle" }, DEATHKNIGHT = { "Mind Freeze" },
        MONK = { "Spear Hand Strike" }, DEMONHUNTER = { "Disrupt" }, EVOKER = { "Quell" } }
end

-- Your class's interrupts you know, by name.
function X:Interrupts()
    local _, class = UnitClass("player")
    local known = {}
    for _, name in ipairs(self.INTERRUPTS[class] or {}) do
        if ns.Spells:Find(name) then known[#known + 1] = name end
    end
    return known
end

-- Ticked on a bar with nothing on it: your interrupts go on it. The names
-- put on it, none when it had something already.
function X:OfferInterrupts(key)
    local added = {}
    if #ns.BarData(key).spells > 0 then return added end
    for _, name in ipairs(self:Interrupts()) do
        if ns.Bars:Add(key, name) then added[#added + 1] = name end
    end
    return added
end

-- Your focus changing, a nameplate coming or going, your focus turning
-- friendly, hostile or dead: once on the next frame, however many came, and
-- only while a bar you have is ticked.
local FOCUS_EVENTS = { "PLAYER_FOCUS_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }
local FOCUS_UNIT_EVENTS = { "UNIT_FLAGS", "UNIT_FACTION", "UNIT_HEALTH" }
local focusEar, refocusing, lastFocus = nil, false, nil
local function Refocus()
    refocusing = false
    local up = X:FocusUp()
    lastFocus = up
    Each(function(bar, key)
        if bar.kind == "cooldown" and bar.data.focusPlate == true then ns.Bars:Replace(key) end
    end)
    ns.Bars:UpdateShown()
end
local function FocusHeard(_, event)
    -- (Your focus's health: only once it dies or comes back.)
    if event == "UNIT_HEALTH" and X:FocusUp() == lastFocus then return end
    if refocusing then return end
    refocusing = true
    C_Timer.After(0, Refocus)
end
local function HearFocus(on)
    if not on then
        if focusEar then focusEar:UnregisterAllEvents() end
        return
    end
    if not focusEar then
        focusEar = CreateFrame("Frame")
        focusEar:SetScript("OnEvent", FocusHeard)
        X.focusEar = focusEar -- (for the tests)
    end
    if focusEar.heard then return end
    for _, event in ipairs(FOCUS_EVENTS) do pcall(focusEar.RegisterEvent, focusEar, event) end
    for _, event in ipairs(FOCUS_UNIT_EVENTS) do pcall(focusEar.RegisterUnitEvent, focusEar, event, "focus") end
    lastFocus = X:FocusUp()
end

-- Tooltips on icons ---------------------------------------------------------------------------

local tip
local function Tip()
    if tip then return tip end
    local T = ns.Theme
    tip = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    tip:SetFrameStrata("TOOLTIP")
    tip:SetClampedToScreen(true)
    tip:EnableMouse(false)
    if T then T:Flat(tip, T.BG, T.CONTROL_BORDER) end
    tip.title = tip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    tip.title:SetPoint("TOPLEFT", 10, -9)
    tip.title:SetJustifyH("LEFT")
    -- The title's right side (the rank), and the rows between the title and
    -- the text (mana and range, cast time and cooldown), as the game's
    -- tooltip lays them out (Say).
    tip.rank = tip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tip.rank:SetPoint("TOPRIGHT", -10, -10)
    tip.rank:SetJustifyH("RIGHT")
    tip.rank:SetTextColor(.5, .5, .5)
    tip.rows = {}
    tip.text = tip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tip.text:SetWidth(TIP_WIDTH)
    tip.text:SetJustifyH("LEFT")
    tip.text:SetWordWrap(true)
    tip.cool = tip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tip.cool:SetJustifyH("LEFT")
    tip.cool:SetTextColor(1, .82, 0)
    tip:Hide()
    X.tip = tip -- (for the tests)
    return tip
end

-- A spell's own text, plain or nothing (in a fight the game may keep it).
local function Describe(id)
    local spell = C_Spell
    if type(id) ~= "number" or not (spell and type(spell.GetSpellDescription) == "function") then return nil end
    local ok, text = pcall(spell.GetSpellDescription, id)
    if not ok or not Open(text) or type(text) ~= "string" or text == "" then return nil end
    return text
end

-- One of the game's colours from its tooltip reader, or nil.
local function Colour(colour)
    if type(colour) ~= "table" or not Open(colour) then return nil end
    local r, g, b = colour.r, colour.g, colour.b
    if not (Open(r) and Open(g) and Open(b)) then return nil end
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return nil end
    return { r, g, b }
end

-- A text from the tooltip reader, or nil (none, or held back).
local function Plain(text)
    if not Open(text) or type(text) ~= "string" or text == "" then return nil end
    return text
end

-- The game's own tooltip lines for a spell or an item, read through the
-- tooltip reader (never the game's tooltip itself): { left, right,
-- leftColour, rightColour } each, the name's line first. Nil when the game
-- won't say, or holds any part of it back (then the box says less: Say).
local function GameLines(spellID, itemID)
    local reader = C_TooltipInfo
    if type(reader) ~= "table" then return nil end
    local get, id = nil, nil
    if itemID and type(reader.GetItemByID) == "function" then
        get, id = reader.GetItemByID, itemID
    elseif spellID and type(reader.GetSpellByID) == "function" then
        get, id = reader.GetSpellByID, spellID
    end
    if not get or type(id) ~= "number" then return nil end
    local out, held = {}, false
    local ok = pcall(function()
        local info = get(id)
        if type(info) ~= "table" or not Open(info) then
            held = true
            return
        end
        local lines = info.lines
        if type(lines) ~= "table" or not Open(lines) then
            held = true
            return
        end
        for _, line in ipairs(lines) do
            if type(line) ~= "table" or not Open(line) then
                held = true
                return
            end
            if not (Open(line.leftText) and Open(line.rightText)) then
                held = true
                return
            end
            local left, right = Plain(line.leftText), Plain(line.rightText)
            if left or right then
                out[#out + 1] = { left = left or "", right = right, leftColour = Colour(line.leftColor),
                    rightColour = Colour(line.rightColor) }
            end
        end
    end)
    if not ok or held or #out == 0 then return nil end
    return out
end

-- A spell's rank as the game's tooltip says it ("Rank 3"), which the
-- tooltip reader leaves out (seen 20 Dec: Renew with no rank): the game's
-- own words for it, else its place in its ranks (ns.RANKS), else nil.
local function RankOf(spellID, name)
    if type(spellID) ~= "number" then return nil end
    local spell = C_Spell
    local ask = spell and spell.GetSpellSubtext or GetSpellSubtext
    if type(ask) == "function" then
        local ok, text = pcall(ask, spellID)
        if ok and Open(text) and type(text) == "string" and text:match("^Rank %d+$") then return text end
    end
    local ranks = type(name) == "string" and ns.RANKS and ns.RANKS[name]
    if type(ranks) ~= "table" or #ranks < 2 then return nil end
    for i, id in ipairs(ranks) do
        if id == spellID then return "Rank " .. i end
    end
    return nil
end

-- A row of the box: a left text and a right one, made as needed.
local function Row(box, i)
    local row = box.rows[i]
    if row then return row end
    row = {}
    row.left = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.left:SetJustifyH("LEFT")
    row.left:SetWordWrap(true)
    row.right = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.right:SetJustifyH("RIGHT")
    box.rows[i] = row
    return row
end

local function Paint(text, colour, r, g, b)
    if colour then text:SetTextColor(colour[1], colour[2], colour[3]) else text:SetTextColor(r, g, b) end
end

-- Seconds as the tooltip says them.
local function Left(seconds)
    seconds = math.ceil(seconds)
    if seconds >= 60 then return ("Cooldown: %d:%02d left"):format(math.floor(seconds / 60), seconds % 60) end
    return ("Cooldown: %d sec left"):format(seconds)
end

-- An icon's cooldown left, as words, or nil: none, the global cooldown, or
-- a time the game keeps secret.
local function Cooling(spellID, itemID)
    local start, duration
    if itemID and C_Item and type(C_Item.GetItemCooldown) == "function" then
        local ok, a, b = pcall(C_Item.GetItemCooldown, itemID)
        if ok then start, duration = a, b end
    elseif spellID and C_Spell and type(C_Spell.GetSpellCooldown) == "function" then
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
        if ok and Open(info) and type(info) == "table" then start, duration = info.startTime, info.duration end
    end
    if not (Open(start) and Open(duration)) or type(start) ~= "number" or type(duration) ~= "number" then return nil end
    if duration <= 1.5 or start == 0 then return nil end
    local left = ns.CooldownStart(start) + duration - GetTime()
    if left <= 0 then return nil end
    return Left(left)
end

-- What the box says for one of your bar's entries (by name, the first of a
-- joined icon's): its name, its spell's text (an item's use), and its
-- cooldown left on a Cooldowns or Utility bar.
local function Say(box, name, cools)
    local first = type(name) == "string" and name:match("^[^+]+") or name
    local entry = first and ns.Spells:Find(first)
    if not entry then return false end
    box.title:SetText(entry.shown or entry.name or first)
    local spellID, itemID = entry.spellID, nil
    if entry.itemID and (entry.kind == "item" or entry.kind == "slot" or entry.kind == "family") then
        itemID = entry.itemID
        if C_Item and type(C_Item.GetItemSpell) == "function" then
            local ok, _, use = pcall(C_Item.GetItemSpell, itemID)
            spellID = ok and Open(use) and type(use) == "number" and use or nil
        end
    end
    if not spellID and type(entry.ids) == "table" then spellID = entry.ids[1] end
    -- The game's own lines when it says them all (the user: "make it like
    -- the game's tooltip"): the name with its rank on the right, then each
    -- line (mana and range, cast time and cooldown), the last one, its
    -- description, wrapped below. Else the name and the spell's text.
    local lines = GameLines(itemID and nil or spellID, itemID)
    local rows, said = {}, nil
    box.title:SetTextColor(1, .82, 0)
    box.rank:SetText("")
    if lines then
        box.title:SetText(lines[1].left ~= "" and lines[1].left or (entry.shown or entry.name or first))
        Paint(box.title, lines[1].leftColour, 1, 1, 1)
        local rank = lines[1].right or (not itemID and RankOf(spellID, entry.name or first)) or nil
        box.rank:SetText(rank or "")
        Paint(box.rank, lines[1].right and lines[1].rightColour, .5, .5, .5)
        local last = #lines
        if last >= 2 and not lines[last].right then
            said = lines[last]
            last = last - 1
        end
        for i = 2, last do rows[#rows + 1] = lines[i] end
        box.text:SetText(said and said.left or "")
        Paint(box.text, said and said.leftColour, 1, .82, 0)
    else
        box.text:SetText(Describe(spellID) or "")
        box.text:SetTextColor(1, 1, 1)
    end
    local cool = cools and Cooling(entry.spellID, itemID) or nil
    box.cool:SetText(cool or "")
    -- How wide: the title and rank side by side, each row's two sides, and
    -- the wrapped text's width while there is some.
    local GAP = 16
    local text = box.text:GetText() ~= ""
    local width = math.ceil(box.title:GetStringWidth() or 0)
    if box.rank:GetText() ~= "" then width = width + GAP + math.ceil(box.rank:GetStringWidth() or 0) end
    if text then width = math.max(width, TIP_WIDTH) end
    if cool then width = math.max(width, math.ceil(box.cool:GetStringWidth() or 0)) end
    for i, line in ipairs(rows) do
        local row = Row(box, i)
        row.left:SetText(line.left)
        Paint(row.left, line.leftColour, 1, 1, 1)
        row.right:SetText(line.right or "")
        Paint(row.right, line.rightColour, 1, 1, 1)
        if line.right then
            row.left:SetWidth(0)
            width = math.max(width, math.ceil(row.left:GetStringWidth() or 0) + GAP + math.ceil(row.right:GetStringWidth() or 0))
        else
            row.left:SetWidth(TIP_WIDTH)
            width = math.max(width, math.min(TIP_WIDTH, math.ceil(row.left:GetStringWidth() or 0)))
        end
    end
    for i = #rows + 1, #box.rows do
        box.rows[i].left:Hide()
        box.rows[i].right:Hide()
    end
    -- Then each piece down from the title.
    local y = 9 + (box.title:GetStringHeight() or 12) + 3
    for i = 1, #rows do
        local row = box.rows[i]
        row.left:ClearAllPoints()
        row.left:SetPoint("TOPLEFT", 10, -y)
        row.right:ClearAllPoints()
        row.right:SetPoint("TOPRIGHT", -10, -y)
        row.left:Show()
        row.right:Show()
        y = y + math.max(row.left:GetStringHeight() or 12, rows[i].right and (row.right:GetStringHeight() or 12) or 0) + 2
    end
    box.text:ClearAllPoints()
    box.text:SetPoint("TOPLEFT", 10, -(y + (#rows > 0 and 3 or 2)))
    if text then y = y + (#rows > 0 and 3 or 2) + (box.text:GetStringHeight() or 12) + 2 end
    box.cool:ClearAllPoints()
    box.cool:SetPoint("TOPLEFT", 10, -(y + 3))
    if cool then y = y + 3 + (box.cool:GetStringHeight() or 12) end
    box:SetSize(width + 20, math.ceil(y + 9))
    return true
end

-- The icon on your bars the mouse is over now, and its entry's name and
-- whether its cooldown shows; nil for none. A packed Buffs or Debuffs icon
-- is the game's own: asked out of a fight only.
local function Hovering(fighting)
    local found, name, cools
    Each(function(bar)
        if found or not bar:IsVisible() or bar:GetAlpha() <= 0 then return end
        if bar.kind == "cooldown" then
            for i = 1, bar.count or 0 do
                local icon = bar.icons[i]
                if icon and icon:IsVisible() and icon.name and icon:IsMouseOver() then
                    found, name, cools = icon, icon.name, true
                    return
                end
            end
            return
        end
        for i = 1, bar.count or 0 do
            local holder = bar.holders and bar.holders[i]
            if holder and holder:IsVisible() and bar.names[i] and holder:IsMouseOver() then
                found, name = holder, bar.names[i]
                return
            end
        end
        if fighting or not ns.BuffBar:Packed(bar.data) then return end
        for _, parts in ipairs(bar.groupParts or {}) do
            local button = parts.button
            if button and parts.index and bar.names[parts.index] then
                local ok, over = pcall(function() return button:IsVisible() and button:IsMouseOver() end)
                if ok and over == true then
                    found, name = button, bar.names[parts.index]
                    return
                end
            end
        end
    end)
    return found, name, cools
end

local tipDriver
local function HideTip()
    if tip then
        tip:Hide()
        tip.owner, tip.name = nil, nil
    end
end
local function TipTick(self, elapsed)
    self.wait = (self.wait or 0) - elapsed
    if self.wait > 0 then return end
    self.wait = TIP_POLL
    local fighting = InCombatLockdown()
    if fighting and ns.Get("iconTipsCombat") ~= true then return HideTip() end
    local icon, name, cools = Hovering(fighting)
    if not icon then return HideTip() end
    local box = Tip()
    if not Say(box, name, cools) then return HideTip() end
    if box.owner ~= icon then
        box.owner, box.name = icon, name
        box:ClearAllPoints()
        box:SetPoint("BOTTOM", icon, "TOP", 0, 6)
    end
    box:Show()
end

-- Whether Tooltips on icons is on, with your bars.
function X:TipsOn()
    return ns.Get("iconTips") == true and ns.Bars:Enabled()
end

-- Click a buff to cast it (a player's idea, furiant) --------------------------------------------
-- The game's own spell buttons (SecureActionButtonTemplate), invisible, one
-- over each spot on a Buffs bar whose buff is a spell you know: a click
-- casts it (Inner Fire run out, greyed: click it). The game lets the addon
-- make, place, show or hide such a button out of a fight only, so they're
-- placed where the spots sit on the screen (never anchored to the bar,
-- which may move in a fight) and left as they are in one: clicks still
-- cast. Not on a bar following your cursor, nor while your bars are
-- arranged. Off unless ticked (Icon details).
local CAST_POLL = .5 -- how often the spots are looked at again, out of a fight
local casters, castDriver = {}, nil

-- A spell of yours by its name, as the button casts it (your best rank), or nil.
local function Castable(name)
    if type(name) ~= "string" or name == "" or not (C_Spell and type(C_Spell.GetSpellInfo) == "function") then return nil end
    local ok, info = pcall(C_Spell.GetSpellInfo, name)
    if not ok or type(info) ~= "table" or not Open(info) then return nil end
    local id, own = info.spellID, info.name
    if not (Open(id) and Open(own)) or type(id) ~= "number" then return nil end
    if not (ns.Spells and ns.Spells.KnowsID and ns.Spells:KnowsID(id)) then return nil end
    return type(own) == "string" and own ~= "" and own or name
end

local function Caster(i)
    local button = casters[i]
    if button then return button end
    button = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("type", "spell")
    button:Hide()
    casters[i] = button
    X.casters = casters -- (for the tests)
    return button
end

-- A frame's spot on the screen in UIParent's units: left, bottom, width, height, or nil.
local function OnScreen(frame)
    local ok, l, b, w, h, scale = pcall(function()
        return frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight(), frame:GetEffectiveScale()
    end)
    local ui = UIParent:GetEffectiveScale()
    if not ok then return nil end
    local values = { l, b, w, h, scale, ui }
    for i = 1, 6 do
        local v = values[i]
        if not Open(v) or type(v) ~= "number" then return nil end
    end
    if ui <= 0 or w <= 0 or h <= 0 then return nil end
    local k = scale / ui
    return l * k, b * k, w * k, h * k
end

-- Out of a fight: a button over each spot that has one, the rest hidden.
function X:PlaceCasters()
    if InCombatLockdown() then return end
    local B, n = ns.Bars, 0
    local on = ns.Get("buffClickCast") == true and B:Enabled() and not B:Arranging()
    if on then
        Each(function(bar, key)
            if bar.kind ~= "aura" or ns.BAR_KIND[key] ~= "buff" or self:Following(bar) then return end
            if not (bar:IsVisible() and bar:GetAlpha() > 0) then return end
            for i = 1, bar.count or 0 do
                local holder, name = bar.holders and bar.holders[i], bar.names and bar.names[i]
                local spell = holder and holder:IsVisible() and type(name) == "string" and Castable(name:match("^[^+@#]+"))
                local l, b, w, h
                if spell then l, b, w, h = OnScreen(holder) end
                if l then
                    n = n + 1
                    local button = Caster(n)
                    button:SetAttribute("spell", spell)
                    button.spell = spell
                    button:ClearAllPoints()
                    button:SetSize(w, h)
                    button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
                    button:SetFrameStrata(holder:GetFrameStrata())
                    button:SetFrameLevel(holder:GetFrameLevel() + 20)
                    button:Show()
                end
            end
        end)
    end
    for i = n + 1, #casters do casters[i]:Hide() end
    X.castCount = n
end

local function CastTick(self, elapsed)
    self.wait = (self.wait or 0) - elapsed
    if self.wait > 0 then return end
    self.wait = CAST_POLL
    X:PlaceCasters()
end

-- Click a buff to cast it ticked or unticked (Icon details).
function X:SetCasts(on)
    ns.Set("buffClickCast", on == true)
    self:Shown()
end

-- The drivers ------------------------------------------------------------------------------------

-- From Bars.lua B:UpdateShown, after every bar is shown or hidden: each poll
-- runs only while it has something to do. The mouse over a faded or hidden
-- bar ticked for it; the cursor while a bar following it is in sight; your
-- icons while Tooltips on icons is on and a bar is in sight; your focus
-- while a bar is ticked for it.
function X:Shown()
    local B = ns.Bars
    local hover, follow, sighted, focus = false, false, false, false
    local on = B:Enabled()
    wipe(followers)
    Each(function(bar, key)
        -- Held by your cursor or focus now, or let go (unticked, or your bars
        -- arranged): put where it belongs.
        local plate = bar.kind == "cooldown" and bar.data.focusPlate == true and on and not B:Arranging() and self:FocusUp()
            and FocusPlate() ~= nil
        if self:Following(bar) ~= (bar.heldBy == "cursor") or plate ~= (bar.heldBy == "focus") then B:Replace(key) end
        if bar.hoverWanted then hover = true end
        local seen = bar:IsShown() and bar:GetAlpha() > 0
        if seen then sighted = true end
        if self:Following(bar) then followers[#followers + 1] = bar end
        if seen and self:Following(bar) then follow = true end
        if on and bar.kind == "cooldown" and bar.data.focusPlate == true then focus = true end
    end)
    if hover and not hoverDriver then
        hoverDriver = CreateFrame("Frame")
        X.hoverDriver = hoverDriver -- (for the tests)
    end
    -- (Each script set or taken off only as that changes.)
    if hoverDriver and hoverDriver.on ~= hover then
        hoverDriver.on = hover
        hoverDriver:SetScript("OnUpdate", hover and HoverTick or nil)
    end
    if follow and not (cursor and cursor.on) then
        Cursor():SetScript("OnUpdate", FollowTick)
        cursor.on = true
    elseif not follow and cursor and cursor.on then
        cursor:SetScript("OnUpdate", nil)
        cursor.on = nil
    end
    local tips = sighted and self:TipsOn()
    if tips and not tipDriver then
        tipDriver = CreateFrame("Frame")
        X.tipDriver = tipDriver -- (for the tests)
    end
    if tipDriver and tipDriver.on ~= tips then
        tipDriver.on = tips
        tipDriver:SetScript("OnUpdate", tips and TipTick or nil)
    end
    if not tips then HideTip() end
    HearFocus(focus)
    if focusEar then focusEar.heard = focus or nil end
    -- Click a buff to cast it: looked at while ticked, placed now (out of a fight).
    local casts = ns.Get("buffClickCast") == true and on
    if casts and not castDriver then
        castDriver = CreateFrame("Frame")
        X.castDriver = castDriver -- (for the tests)
    end
    if castDriver and castDriver.on ~= casts then
        castDriver.on = casts
        castDriver:SetScript("OnUpdate", casts and CastTick or nil)
    end
    if casts or #casters > 0 then self:PlaceCasters() end
    self:HearCasts()
    self:HearSap()
end

-- Tooltips on icons ticked or unticked (Icon details).
function X:SetTips(on)
    ns.Set("iconTips", on == true)
    self:Shown()
end

-- Announce (Hail's idea, Squirt's yes 22 Dec 2026: Innervate, and any
-- class's spells, the player's own pick): a spell ticked on the Announce
-- page (AnnouncePage.lua; on a bar or not) says "<spell> used!" as you cast
-- it, and "<spell> is ready again." once its cooldown is over, in each chat
-- picked there (Say, Yell, Party, Raid: Channels). Never while the game
-- keeps addons from chat:
-- a "used" line that can't go then is dropped (it would come too late); a
-- "ready" line waits until chat is free (up to HOLD). When it's ready comes
-- from the game's cooldown when it says, else the spell's own cooldown.
-- Nothing hidden (a secret value) is compared, used or sent. The cast is
-- heard only while some spell is ticked (X:HearCasts, from X:Shown).
local GCD = 1.6 -- seconds: a cooldown this short is only the global cooldown
local RETRY, HOLD = 2, 300 -- seconds between tries while chat is locked, and how long a ready line keeps trying
local castEar
local waiting = {} -- spell name (lower case) -> the newest cast's token
X.waiting = waiting -- (for the tests)

-- The spells ticked on the Announce page, by name in lower case. Nil when none.
local function Announced()
    local names
    for name, on in pairs(ns.AnnounceSpells and ns.AnnounceSpells() or {}) do
        if on == true and type(name) == "string" then
            names = names or {}
            names[name:lower()] = true
        end
    end
    return names
end

-- The chats to speak in now, by the channels picked (Core.lua announceSay,
-- announceYell, announceEmote, announceParty, announceRaid), each once:
-- * Say, Yell and Emote inside an instance (a dungeon, raid or
--   battleground). Outside one the game blocks an addon saying, yelling
--   or emoting on its own (Squirt's test, 22 Dec 2026: "Interface action
--   failed"; in the Deadmines, Say went), so there they go to your
--   party's or raid's chat instead, and nowhere while you're on your own.
-- * Party while in a party and Raid while in a raid, each its instance
--   chat in an instance group.
-- Empty when none of the picked ones can hear it.
local function Asked(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, value = pcall(fn, ...)
    return ok and Open(value) and value == true
end

local function Channels()
    local list, seen = {}, {}
    local function Add(channel)
        if not seen[channel] then
            seen[channel] = true
            list[#list + 1] = channel
        end
    end
    local raid = Asked(IsInRaid)
    local grouped = raid or Asked(IsInGroup)
    local instance = LE_PARTY_CATEGORY_INSTANCE and Asked(IsInGroup, LE_PARTY_CATEGORY_INSTANCE)
    local groupChat = grouped and (instance and "INSTANCE_CHAT" or raid and "RAID" or "PARTY") or nil
    local inside = Asked(IsInInstance)
    for _, pick in ipairs({ { "announceSay", "SAY" }, { "announceYell", "YELL" }, { "announceEmote", "EMOTE" } }) do
        if ns.Get(pick[1]) == true then
            if inside then Add(pick[2]) elseif groupChat then Add(groupChat) end
        end
    end
    if raid and ns.Get("announceRaid") ~= false then
        Add(groupChat)
    elseif grouped and not raid and ns.Get("announceParty") ~= false then
        Add(groupChat)
    end
    return list
end

-- Whether the game won't let addons send chat now (a hidden answer counts as yes).
local function ChatLocked()
    local info = C_ChatInfo
    if type(info) ~= "table" or type(info.InChatMessagingLockdown) ~= "function" then return false end
    local ok, locked = pcall(info.InChatMessagingLockdown)
    return ok and (not Open(locked) or locked == true)
end

-- One line in every picked chat that can hear it now: true when it went,
-- or none can hear it. An emote has its own words (emote), as the game
-- puts your name before it ("Squirt used Kick!").
function X:Say(text, emote)
    local channels = Channels()
    if #channels == 0 then return true end
    if ChatLocked() then return false end
    local say = type(C_ChatInfo) == "table" and C_ChatInfo.SendChatMessage or SendChatMessage
    if type(say) ~= "function" then return true end
    for _, channel in ipairs(channels) do
        pcall(say, channel == "EMOTE" and emote or text, channel)
    end
    return true
end

-- A line in your own words (the Announce page's When cast and When ready),
-- %spell% the spell's name; empty is the default. No | (the game's own
-- marks), and no longer than the game sends.
function X:Line(key, spell)
    local text = tostring(ns.Get(key) or ""):match("^%s*(.-)%s*$")
    if text == "" then text = ns.DEFAULTS[key] or "" end
    text = text:gsub("%%spell%%", function() return spell end):gsub("|", "")
    if #text > 250 then text = text:sub(1, 250) end
    return text
end

local function SpellName(id)
    local api = C_Spell
    if type(api) ~= "table" or type(api.GetSpellName) ~= "function" then return nil end
    local ok, name = pcall(api.GetSpellName, id)
    if ok and Open(name) and type(name) == "string" and name ~= "" then return name end
    return nil
end

-- Seconds left on the spell's cooldown as the game says it (0 when ready),
-- or nil when it won't say. The global cooldown alone counts as ready.
local function Left(id)
    local api = C_Spell
    if type(api) ~= "table" or type(api.GetSpellCooldown) ~= "function" then return nil end
    local ok, info = pcall(api.GetSpellCooldown, id)
    if not (ok and Open(info) and type(info) == "table") then return nil end
    local start, duration = info.startTime, info.duration
    if not (Open(start) and Open(duration)) or type(start) ~= "number" or type(duration) ~= "number" then return nil end
    if duration <= GCD or start == 0 then return 0 end
    return math.max(0, ns.CooldownStart(start) + duration - GetTime())
end

-- The spell's own cooldown in seconds, or nil.
local function Base(id)
    if type(GetSpellBaseCooldown) ~= "function" then return nil end
    local ok, ms = pcall(GetSpellBaseCooldown, id)
    if ok and Open(ms) and type(ms) == "number" and ms / 1000 > GCD then return ms / 1000 end
    return nil
end

-- The ready line, tried again while chat is locked, unless the spell's been cast again meanwhile.
local function SayReady(key, spell, token, since)
    if waiting[key] ~= token then return end
    if X:Say(X:Line("announceReady", spell), "has " .. spell .. " ready again.") then
        waiting[key] = nil
        return
    end
    since = since or GetTime()
    if GetTime() - since >= HOLD then return end
    C_Timer.After(RETRY, function() SayReady(key, spell, token, since) end)
end

-- Waits out the cooldown, then says it's ready (asking the game first, when it says).
local function WaitReady(id, key, spell, token, wait)
    C_Timer.After(wait, function()
        if waiting[key] ~= token then return end
        local left = Left(id)
        if left and left > .5 then return WaitReady(id, key, spell, token, left) end
        SayReady(key, spell, token)
    end)
end

function X:Cast(id)
    if not Open(id) or type(id) ~= "number" then return end
    local names = Announced()
    if not names then return end
    local spell = SpellName(id)
    if not spell or not names[spell:lower()] then return end
    local key = spell:lower()
    self:Say(X:Line("announceUsed", spell), "used " .. spell .. "!")
    local token = {}
    waiting[key] = token
    -- The game may not have started the cooldown yet as the cast lands, so a moment first.
    C_Timer.After(.2, function()
        if waiting[key] ~= token then return end
        local wait = Left(id)
        if not wait or wait <= 0 then wait = Base(id) end
        if not wait then
            waiting[key] = nil
            return
        end
        WaitReady(id, key, spell, token, wait)
    end)
end

-- Your casts heard only while some spell is ticked to announce.
function X:HearCasts()
    local wanted = Announced() ~= nil
    if wanted and not castEar then
        castEar = CreateFrame("Frame")
        X.castEar = castEar -- (for the tests)
        castEar:SetScript("OnEvent", function(_, _, unit, _, id)
            if unit == "player" then X:Cast(id) end
        end)
    end
    if castEar and castEar.on ~= wanted then
        castEar.on = wanted
        if wanted then
            if not pcall(castEar.RegisterUnitEvent, castEar, "UNIT_SPELLCAST_SUCCEEDED", "player") then
                pcall(castEar.RegisterEvent, castEar, "UNIT_SPELLCAST_SUCCEEDED")
            end
        else
            pcall(castEar.UnregisterEvent, castEar, "UNIT_SPELLCAST_SUCCEEDED")
            wipe(waiting)
        end
    end
end

-- When I'm sapped (Squirt's ask, 23 Dec 2026, on the Announce page): "I want
-- anyone near me to know I was sapped, to help." Spotted by the game's own
-- loss of control alert (the red "Sapped" banner): its spell is Sap, read
-- only where the game leaves it open. Then:
-- * "Sapped!" goes at once to the chats the game lets an addon post to on
--   its own (X:Say: your party's or raid's, and inside a dungeon, raid or
--   battleground Say, Yell or Emote as picked).
-- * Outside an instance the game blocks an addon saying anything nearby on
--   its own (Squirt's tests, 22 Dec 2026), so a button comes up in the
--   middle of the screen instead: a click is yours, which the game allows,
--   and it says "Sapped!" in /say (and /yell or as an emote, as picked).
--   Gone after the click, when the Sap ends, or after HELP_FOR seconds.
-- Heard only while ticked.
local SAP = { [2070] = true, [6770] = true, [11297] = true, [1324482] = true, [1324483] = true, [1324484] = true }
X.SAP = SAP -- (for the tests)
local HELP_FOR = 60
local sapEar, sapped, helpButton

-- Whether the game's loss of control alert says you're sapped now. Nil when
-- it won't say (its answers hidden).
local function Sapped()
    local api = C_LossOfControl
    if type(api) ~= "table" or type(api.GetActiveLossOfControlDataCount) ~= "function" then return nil end
    local ok, count = pcall(api.GetActiveLossOfControlDataCount)
    if not (ok and Open(count) and type(count) == "number") then return nil end
    -- (By its words as well as its spell: on Forever the alert's spell ID
    -- came back 0 with "Sapped" as its words, Squirt's check 23 Dec 2026.)
    local unknown = false
    for i = 1, count do
        local got, data = pcall(api.GetActiveLossOfControlData, i)
        local entry = got and Open(data) and type(data) == "table" and data or nil
        local id, text = entry and entry.spellID, entry and entry.displayText
        local idOpen, textOpen = id ~= nil and Open(id), text ~= nil and Open(text)
        if idOpen and SAP[id] then return true end
        if textOpen and type(text) == "string" and text:lower() == "sapped" then return true end
        if not (idOpen or textOpen) then unknown = true end
    end
    -- Hidden from addons (its spell and words came back secret, Squirt's
    -- check 23 Dec 2026): Sap is the one loss of control that leaves you out
    -- of combat (a stun, Polymorph, Blind or Gouge each starts a fight), so
    -- one you're under out of combat is taken as Sap.
    if unknown then
        local fine, fighting = pcall(UnitAffectingCombat, "player")
        if fine and Open(fighting) then return fighting ~= true end
        return nil
    end
    return false
end

-- The button, made the first time it's wanted: a plain one of the addon's
-- own, never a secure one, so it works in a fight too.
-- Its look (Squirt, 23 Dec 2026: "i dont like the box"): an alert of its
-- own, a dark box with a red edge, the Sap icon, SAPPED! in red and what a
-- click does under it; the edge brightens under the mouse.
local SAP_ICON = 132310 -- Sap's icon, if the game won't say
local function HelpButton()
    if helpButton then return helpButton end
    helpButton = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
    helpButton:SetSize(250, 54)
    helpButton:SetFrameStrata("FULLSCREEN_DIALOG") -- (over the /ccm window too, for Move the alert)
    helpButton:SetToplevel(true)
    helpButton:HookScript("OnShow", function(self) self:Raise() end)
    -- Where you put it (Move the alert, on the Announce page: X:MoveSap),
    -- else a little over the middle of the screen.
    function helpButton:Place()
        local x, y = ns.SapSpot()
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "CENTER", x or 0, y or 150)
    end
    helpButton:Place()
    helpButton:SetMovable(true)
    helpButton:RegisterForDrag("LeftButton")
    helpButton:SetScript("OnDragStart", function(self) if self.moving then self:StartMoving() end end)
    helpButton:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local cx, cy = UIParent:GetCenter()
        local scale = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        ns.SetSapSpot(math.floor(x * scale - cx + .5), math.floor(y * scale - cy + .5))
        self:Place()
    end)
    helpButton:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
    helpButton:SetBackdropColor(.06, .04, .04, .92)
    helpButton:SetBackdropBorderColor(.75, .12, .1, 1)
    local icon = helpButton:CreateTexture(nil, "ARTWORK")
    icon:SetSize(38, 38)
    icon:SetPoint("LEFT", 8, 0)
    local ok, art = pcall(C_Spell.GetSpellTexture, 11297)
    icon:SetTexture(ok and Open(art) and art or SAP_ICON)
    icon:SetTexCoord(.08, .92, .08, .92)
    local title = helpButton:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -3)
    title:SetText("SAPPED!")
    title:SetTextColor(1, .22, .18)
    local hint = helpButton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 10, 3)
    hint:SetText("Click to tell people near you")
    hint:SetTextColor(.85, .85, .85)
    helpButton.hint = hint
    helpButton:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(1, .3, .25, 1) end)
    helpButton:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(.75, .12, .1, 1) end)
    helpButton:SetScript("OnClick", function(self)
        -- Being placed: a click puts it away, nothing said.
        if self.moving then return X:MoveSap(false) end
        local say = type(C_ChatInfo) == "table" and C_ChatInfo.SendChatMessage or SendChatMessage
        if type(say) == "function" then
            local any = false
            for _, pick in ipairs({ { "announceSay", "SAY", "Sapped!" }, { "announceYell", "YELL", "Sapped!" },
                { "announceEmote", "EMOTE", "is sapped!" } }) do
                if ns.Get(pick[1]) == true then
                    any = true
                    pcall(say, pick[3], pick[2])
                end
            end
            if not any then pcall(say, "Sapped!", "SAY") end
        end
        self:Hide()
    end)
    helpButton:Hide()
    X.helpButton = helpButton -- (for the tests)
    return helpButton
end

-- Move the alert (the Announce page): shown so it can be dragged, saying so,
-- until it's clicked or this is called with false. Never while you're
-- really sapped: then a click on it always speaks.
function X:MoveSap(on)
    local button = HelpButton()
    if on and sapped then return end
    button.moving = on and true or nil
    button.hint:SetText(on and "Drag to move, then click to finish" or "Click to tell people near you")
    button:Place()
    button:SetShown(on and true or false)
end

local function SapCheck()
    local on = Sapped()
    if on == true and not sapped then
        sapped = true
        X:Say("Sapped!", "is sapped!")
        local inside = false
        local ok, value = pcall(IsInInstance)
        if ok and Open(value) then inside = value == true end
        if not inside then
            local button = HelpButton()
            button:Show()
            local shown = button
            C_Timer.After(HELP_FOR, function() if helpButton == shown then shown:Hide() end end)
        end
    elseif on == false and sapped then
        sapped = false
        if helpButton then helpButton:Hide() end
    end
end

function X:HearSap()
    local wanted = ns.Get("announceSapped") == true
    if wanted and not sapEar then
        sapEar = CreateFrame("Frame")
        X.sapEar = sapEar -- (for the tests)
        sapEar:SetScript("OnEvent", SapCheck)
    end
    if sapEar and sapEar.on ~= wanted then
        sapEar.on = wanted
        -- (Yours alone, as the game's own alert listens: LossOfControlFrame.lua.)
        for _, event in ipairs({ "LOSS_OF_CONTROL_ADDED", "LOSS_OF_CONTROL_UPDATE" }) do
            if wanted then
                if not pcall(sapEar.RegisterUnitEvent, sapEar, event, "player") then pcall(sapEar.RegisterEvent, sapEar, event) end
            else
                pcall(sapEar.UnregisterEvent, sapEar, event)
            end
        end
        if not wanted then
            sapped = nil
            if helpButton then helpButton:Hide() end
        end
    end
end

-- Announce's listeners on from the start, whatever the bars are doing: at
-- login and after each loading screen (X:Shown sets them again as you change
-- anything).
local start = CreateFrame("Frame")
start:RegisterEvent("PLAYER_ENTERING_WORLD")
start:SetScript("OnEvent", function()
    if not ns.AnnounceSpells then return end
    X:HearCasts()
    X:HearSap()
end)

-- Tell people I'm sapped, a key of the player's own in Key Bindings
-- (Bindings.xml; Squirt's ask, 23 Dec 2026): while the sapped alert is up,
-- as a click on it. Nothing otherwise, so a stray press never speaks.
BINDING_HEADER_FECM = "Forever Enhanced Cooldown Manager"
BINDING_NAME_FECM_SAPPED = "Tell people I'm sapped"
function FECM_TellSapped()
    if helpButton and helpButton:IsShown() and not helpButton.moving then helpButton:Click() end
end
