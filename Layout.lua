-- Layouts: your own bars stacked in rows around Blizzard's Personal Resource
-- Display, above it, below it or beside it, flush against it and each other
-- unless you ask for room. One click sets up a preset; on the Layout page
-- each row's width can change, bars can swap rows (the rows keep their
-- shape) and the display can move up or down the stack. The addon only reads
-- where the display is (Edit Mode places it) and, if asked, widens its bars
-- to your widest row or a width of your own (Resource.lua). A bar dragged by
-- hand leaves the layout. A shaman's Totems bar can take a row too (Stack it
-- with my bars, on its page: ns.TOTEM_ROW), placed like a bar's but with its
-- own size and icons across, set on its page. Two bars can share a row, side
-- by side (layout.beside), and a layout of your own can be saved by name.
-- The stack can also have a spot of its own, moved by a handle (Move the
-- stack on its own), and rows showing nothing can close up out of a fight
-- (Close up empty rows). Your cast bar is a row too while it's on (CAST,
-- below), right against the display unless moved.
local _, ns = ...

local L = {}
ns.Layout = L

local NAMES = 14 -- room for spell names under a row
local FALLBACK_Y = -150 -- where the stack goes with no display: under the middle
-- What a layout changes on a bar, and Undo puts back. Not icon sizes: a
-- layout never changes them, so ones you set after it stay.
local FIELDS = { "x", "y", "point", "spacing", "perRow", "grow", "wrap" }

-- Each row: the bar, above or below the display (top to bottom) or beside
-- it, and how many icons fit across. Your icon sizes stay as you set them.
L.PRESETS = {
    { key = "pyramid", name = "Pyramid", about = "6, 5, 4 and 3 across.", rows = {
        { bar = "cd", place = "above", across = 6 },
        { bar = "util", place = "below", across = 5 },
        { bar = "buff", place = "below", across = 4 },
        { bar = "debuff", place = "below", across = 3 } } },
    { key = "wide", name = "Wide", about = "12, 7, 5 and 4 across.", rows = {
        { bar = "cd", place = "above", across = 12 },
        { bar = "util", place = "below", across = 7 },
        { bar = "buff", place = "below", across = 5 },
        { bar = "debuff", place = "below", across = 4 } } },
    { key = "stack", name = "Centre stack", about = "Buffs on top, then cooldowns; utility and debuffs underneath.", rows = {
        { bar = "buff", place = "above", across = 4 },
        { bar = "cd", place = "above", across = 6 },
        { bar = "util", place = "below", across = 5 },
        { bar = "debuff", place = "below", across = 4 } } },
    { key = "even", name = "Even", about = "8 across on every row.", rows = {
        { bar = "cd", place = "above", across = 8 },
        { bar = "util", place = "below", across = 8 },
        { bar = "buff", place = "below", across = 8 },
        { bar = "debuff", place = "below", across = 8 } } },
    { key = "sides", name = "Sides", about = "Buffs left of the display, debuffs right.", rows = {
        { bar = "cd", place = "above", across = 8 },
        { bar = "buff", place = "left", across = 4 },
        { bar = "debuff", place = "right", across = 4 },
        { bar = "util", place = "below", across = 6 } } },
    { key = "twin", name = "Twin rows", about = "Two rows of 10 above the display.", rows = {
        { bar = "util", place = "above", across = 10 },
        { bar = "cd", place = "above", across = 10 },
        { bar = "buff", place = "below", across = 6 },
        { bar = "debuff", place = "below", across = 6 } } },
    { key = "funnel", name = "Funnel", about = "Everything above the display, widest nearest: 3, 4, 5 and 6.", rows = {
        { bar = "debuff", place = "above", across = 3 },
        { bar = "buff", place = "above", across = 4 },
        { bar = "util", place = "above", across = 5 },
        { bar = "cd", place = "above", across = 6 } } },
}
local PRESET = {}
for _, preset in ipairs(L.PRESETS) do PRESET[preset.key] = preset end

function L:Preset(key)
    return PRESET[key]
end

local function Copy(list)
    local copy = {}
    for i, value in ipairs(list) do copy[i] = value end
    return copy
end

local function IndexOf(list, value)
    for i, item in ipairs(list) do
        if item == value then return i end
    end
end

-- Your cast bar's row (a player's idea, 15 Dec 2026: "moved up and down
-- like all the other parts"). While the cast bar or swing timer is on and
-- hangs off the display (not dragged anywhere or at Blizzard's spot:
-- CastBar.lua C:Room), it's a row of the stack, moved by its arrows on the
-- Layout page like the Totems bar's, never beside the display or sharing a
-- row. Its side is Above the resource display's (Cast bar page), which the
-- arrows tick or untick as it goes past the display. Its spot on that side
-- is kept in the layout's lists (ns.CAST_ROW) only while it's away from the
-- display: kept nowhere, or on the other side (the tick changed since), it's
-- right against the display, so a layout from before has it where it was.
-- Right against it, it's its Gap from it; further out, Row spacing.
local CAST = ns.CAST_ROW

-- A row kept to itself: the Totems bar's or the cast bar's.
local function Alone(key)
    return key == ns.TOTEM_ROW or key == CAST
end

local function CastSide()
    return ns.Get("castAbove") and "above" or "below"
end

-- A place's rows as stacked (above or below the display, each top to
-- bottom): the cast bar's in its spot on its side, or right against the
-- display there; never on the other side.
local function List(layout, place)
    local list = layout[place]
    local at = IndexOf(list, CAST)
    local mine = place == CastSide()
    if mine == (at ~= nil) then return list end
    local copy = Copy(list)
    if at then
        table.remove(copy, at)
    elseif place == "above" then
        copy[#copy + 1] = CAST
    else
        table.insert(copy, 1, CAST)
    end
    return copy
end
L.List = List -- and for the Layout page's notes

-- Whether a layout holds your bars now.
function L:Active()
    local layout = ns.LayoutData()
    return layout ~= nil and layout.on and ns.Bars:Enabled() or false
end

-- The display showing (say it's set to show only in combat) stacks the bars
-- around it again, and hiding (switched off in Options, say) closes the rows
-- up. Post-hooks on Blizzard's frame, set once. Anything going wrong there
-- is reported once and never handed back to Blizzard's code.
local watching
local function Restack()
    local ok, err = pcall(L.Stack, L)
    if not ok and not L.lastError then
        L.lastError = tostring(err)
        print("|cffffd100" .. ns.TITLE .. ":|r couldn't place your bars round the Personal Resource Display. Please report this: "
            .. L.lastError)
    end
end

local function Watch(frame)
    if watching or not frame.HookScript then return end
    watching = true
    frame:HookScript("OnShow", Restack)
    frame:HookScript("OnHide", Restack)
end

-- The display's bars you can see now: health, power, the extra mana bar
-- unless it's tucked away, and the addon's combo points while they show on
-- it (Forever's display has none of its own). Not the frame around them, which
-- keeps a minimum height.
local function Bars(frame)
    local list = {}
    -- Edit Mode's Hide Health Bar hides the container, not the bar in it.
    local health = frame.HealthBarsContainer
    if health and health:IsShown() then list[#list + 1] = health.healthBar or health end
    list[#list + 1] = frame.PowerBar
    if not (ns.Resource and ns.Resource:ExtraHidden()) then list[#list + 1] = frame.AlternatePowerBar end
    list[#list + 1] = ns.Resource and ns.Resource:ComboRow()
    -- Retail's class resources under the bars (runes, Holy Power, Soul
    -- Shards, Chi, Arcane Charges, Essence) count too, so rows don't sit on
    -- them. Forever's display has none. Audit 31 Dec 2026.
    local class = ns.RETAIL and frame.ClassFrameContainer
    if class and class:IsShown() and (class:GetAlpha() or 0) > 0 then list[#list + 1] = class end
    return list
end

-- The width the display's bars are given now (Resource.lua R:Match): your
-- widest row while it's matched to them, else your own width while that's
-- ticked; nil while it keeps Blizzard's.
local function Given(self)
    local want = self:MatchWidth()
    if not want and ns.Get("prdOwnWidth") then want = ns.Get("prdWidth") end
    return want
end

-- The display's middle and size, from the middle of the screen, in the bars'
-- own units, edges included, so rows sit flush against it; edge is how far
-- the restyle's edges reach past its bars. While the game can't say (it's
-- hidden until combat, say), where it was last seen. Switched off, it takes
-- no room, so the rows close up where it was; but combo points staying up
-- on their own keep their room there, the restyle's edges round them
-- (Resource.lua R:AwayRoom). Switched off and not measured just now (not
-- loaded, say), it's as wide as it's been given since (Given), so the combo
-- points and your cast bar keep up with your rows. Nil when it's never been
-- there.
function L:Display()
    local frame = _G.PersonalResourceDisplayFrame
    local layout = ns.LayoutData()
    local display
    if frame then
        Watch(frame)
        local screen = UIParent:GetEffectiveScale()
        local left, right, bottom, top, edge
        for _, region in ipairs(Bars(frame)) do
            local shown = region and region.GetRect and region:IsShown()
            local ok, x, y, width, height
            if shown then ok, x, y, width, height = pcall(region.GetRect, region) end
            if ok and x and y and width and height and width > 0 and height > 0 then
                local scale = region:GetEffectiveScale() / screen
                x, y, width, height = x * scale, y * scale, width * scale, height * scale
                left, right = math.min(left or x, x), math.max(right or x + width, x + width)
                bottom, top = math.min(bottom or y, y), math.max(top or y + height, y + height)
                -- The restyle draws a 1px edge round each bar, in the
                -- display's own size (Edit Mode's Size), not the screen's.
                if ns.loaded.prdSkin then edge = math.max(edge or 0, scale) end
            end
        end
        if left then
            edge = edge or 0
            local cx, cy = UIParent:GetCenter()
            display = { x = (left + right) / 2 - cx, y = (bottom + top) / 2 - cy,
                width = right - left + 2 * edge, height = top - bottom + 2 * edge, edge = edge }
            if layout then layout.display = display end
        end
    end
    local measured = display ~= nil
    local seen = layout and layout.display
    if not display and type(seen) == "table" and type(seen.x) == "number" and type(seen.y) == "number"
        and type(seen.width) == "number" and type(seen.height) == "number" then
        display = seen
        -- Seen before its edge was kept: measured with the restyle's 1px.
        if type(display.edge) ~= "number" then display.edge = ns.loaded.prdSkin and 1 or 0 end
    end
    if display and self:DisplayOff() then
        local room = ns.Resource and ns.Resource:AwayRoom()
        local width, given = display.width, not measured and Given(self)
        if given then width = given + 2 * display.edge end
        return { x = display.x, y = display.y, width = width, height = room and room + 2 * display.edge or 0,
            edge = display.edge, off = true }
    end
    return display
end

-- Whether the display takes no room: switched off in Options, or Edit Mode's
-- Visibility set to Hidden (read from Blizzard's own setting, never changed).
-- In Combat and Always keep its space.
function L:DisplayOff()
    if not ns.PersonalDisplayOn() then return true end
    local frame = _G.PersonalResourceDisplayFrame
    local settings = Enum and Enum.PersonalResourceDisplayVisibleSetting
    if not (frame and settings and settings.Hidden ~= nil) then return false end
    local setting = frame.visibleSetting
    if issecretvalue and issecretvalue(setting) then return false end
    return setting == settings.Hidden
end

-- Whether a bar is taken out of the layout: it keeps its row and spells, but
-- doesn't show. Read as saved: asked for each bar on every target change
-- and fight.
function L:IsHidden(key)
    local hidden = (ns.SavedLayout() or {}).hidden
    return type(hidden) == "table" and hidden[key] == true
end

-- Whether a bar is in the layout now: not taken out, and one you have (an
-- extra bar keeps its row while another profile is on, or it's removed).
-- The Totems bar's row: while that bar is on and yours (a shaman's); else it
-- takes no room, but stays saved. The cast bar's: while it takes room by the
-- display (on, and not dragged anywhere or at Blizzard's spot).
local function In(layout, key)
    if key == ns.TOTEM_ROW then return ns.Get("totemBar") == true and ns.Totems ~= nil and ns.Totems:ForMe() end
    if key == CAST then return ns.CastBar ~= nil and ns.CastBar:Room() ~= nil end
    return key ~= nil and not layout.hidden[key] and ns.HasBar(key)
end
L.In = In -- and for the Layout page's drawing

-- A row's name: its bar's, the Totems bar's, or the cast bar's (the swing
-- timer's while that's on alone).
function L:Name(key)
    if key == CAST then return ns.Get("castBar") and "Cast bar" or "Swing timer" end
    return key == ns.TOTEM_ROW and "Totems" or ns.BAR_NAMES[key]
end

-- The bars in a place (above or below the display) that are in the layout.
local function Placed(layout, place)
    local keys = {}
    for _, key in ipairs(List(layout, place)) do
        if In(layout, key) then keys[#keys + 1] = key end
    end
    return keys
end

-- The same as the rows you see (a player's idea): one bar, or two sharing a
-- row side by side. A bar sharing (layout.beside) goes with the one right
-- before it in the list; while that one's taken out, it has the row alone.
local function Lines(layout, place)
    local lines, before = {}, nil
    for _, key in ipairs(List(layout, place)) do
        if In(layout, key) then
            local line = lines[#lines]
            if layout.beside[key] and line and line[1] == before then
                line[2] = key
            else
                lines[#lines + 1] = { key }
            end
        end
        before = key
    end
    return lines
end
L.Lines = Lines -- and for the Layout page's drawing

-- The bar sharing this one's row, and whether that's to its left; or nil.
function L:Partner(key)
    local layout = ns.LayoutData()
    for _, place in ipairs({ "above", "below" }) do
        for _, line in ipairs(Lines(layout, place)) do
            if line[2] == key then return line[1], true end
            if line[2] and line[1] == key then return line[2], false end
        end
    end
end

-- The room between two bars sharing a row: Row spacing, or Icon spacing
-- while that's more.
function L.Between(layout)
    return math.max(layout.gap, layout.spacing)
end

-- How wide the Totems bar's row is: its spots across, at their size.
local function TotemsWidth()
    local data = ns.Totems:Data()
    local across = math.min(data.perRow, data.count)
    return across * ns.IconSize(data) + (across - 1) * data.spacing
end

-- How wide a row is (one bar, or two side by side), with every tile filled.
-- A bar with no spells on it adds nothing (a new, empty Buffs 2 doesn't
-- stretch the display to its 20 across); the Totems bar always has its four.
-- Nil for a row with nothing on it, and for the cast bar's (it takes the
-- display's width, so the display never matches it).
local function RowWidth(layout, line)
    local wide
    for _, key in ipairs(line) do
        local data, own = not Alone(key) and ns.BarData(key), nil
        if key == ns.TOTEM_ROW then
            own = TotemsWidth()
        elseif data and type(data.spells) == "table" and #data.spells > 0 then
            own = data.perRow * ns.IconSize(data) + (data.perRow - 1) * data.spacing
        end
        if own then wide = wide and wide + L.Between(layout) + own or own end
    end
    return wide
end

-- Your widest row above or below the display.
function L:WidestRow()
    local layout, widest = ns.LayoutData(), 0
    for _, place in ipairs({ "above", "below" }) do
        for _, line in ipairs(Lines(layout, place)) do
            widest = math.max(widest, RowWidth(layout, line) or 0)
        end
    end
    return widest > 0 and widest or nil
end

-- The rows the display can match (a player's idea), top to bottom as you see
-- them: each its bars and how wide it is. An empty one isn't offered.
function L:MatchRows()
    local layout, rows = ns.LayoutData(), {}
    local function Offer(line)
        local wide = RowWidth(layout, line)
        if wide then rows[#rows + 1] = { line = line, width = wide } end
    end
    local above = Lines(layout, "above") -- (the nearest the display first)
    for i = #above, 1, -1 do Offer(above[i]) end
    for _, line in ipairs(Lines(layout, "below")) do Offer(line) end
    return rows
end

-- The row picked for it: the one its bar is on now, and its place among
-- them. Nil for your widest row, or while that bar has no row (taken out,
-- beside the display, empty), when your widest is used until it's back.
function L:MatchRow()
    local picked = ns.Get("prdMatchRow")
    if picked == "widest" then return nil end
    for i, row in ipairs(self:MatchRows()) do
        if row.line[1] == picked or row.line[2] == picked then return row, i end
    end
    return nil
end

-- The next one: your widest row, then each from the top, and round again.
function L:NextMatchRow()
    local _, at = self:MatchRow()
    local row = self:MatchRows()[(at or 0) + 1]
    ns.Set("prdMatchRow", row and row.line[1] or "widest")
end

-- As wide as the row picked, or your widest.
function L:RowsWidth()
    local row = self:MatchRow()
    return row and row.width or self:WidestRow()
end

-- How wide the display should be, or nil while it keeps Blizzard's width.
function L:MatchWidth()
    if not (self:Active() and ns.Get("prdMatch")) then return nil end
    return self:RowsWidth()
end

-- Puts the bars in place: rows above the display from the nearest upwards,
-- rows below from the nearest downwards (your cast bar's among them while
-- it's on: just its Gap from the display with no row between them taking
-- room), and the ones beside it level with its middle, touching unless
-- you've asked for space between them. A bar with nothing on it takes no
-- room, unless the bars are unlocked. The Buffs and Debuffs bars catch up
-- after a fight. Without a layout, only the cast bar is put under the display,
-- once the display has your own width, or Blizzard's back if it was matched
-- to your rows (Use my bars unticked, say), so the cast bar takes it.
-- The Totems bar, once placed here and no longer (its row taken out, the
-- layout off, or another one in its place), goes back to its own spot.
-- Combo points staying up with the display switched off sit in its spot,
-- your cast bar under them (Resource.lua R:PlaceAway; without a layout,
-- CastBar.lua C:Place puts them there).
local function LetGo()
    if not L.totemsPlaced then return end
    L.totemsPlaced = nil
    ns.Totems:Place()
end

-- The vertical power bar and combo points (a player's idea) stand beside
-- your bars (Resource.lua R:PlaceVertical): your bars' outer edges from the
-- middle of the screen, the display's to start with, then each row's as
-- it's placed, and the layout's space between rows to keep from them.
-- Without a layout, the display's alone.
local function Span(display, gap)
    return { left = display.x - display.width / 2, right = display.x + display.width / 2,
        top = display.y + display.height / 2, bottom = display.y - display.height / 2, gap = gap or 0 }
end

-- A row's width, centred on the display, or a bar beside it (x is its
-- inner edge, top its top), taken into the edges.
local function Across(span, x, width)
    if type(width) ~= "number" or width <= 0 then return end
    span.left, span.right = math.min(span.left, x - width / 2), math.max(span.right, x + width / 2)
end

local function Aside(span, side, x, top, bar)
    local width, height = bar:GetWidth(), bar:GetHeight()
    if type(width) ~= "number" or type(height) ~= "number" or width <= 0 then return end
    if side == "left" then span.left = math.min(span.left, x - width) else span.right = math.max(span.right, x + width) end
    span.top, span.bottom = math.max(span.top, top), math.min(span.bottom, top - height)
end

local function RowWidth(key)
    local bar = key == ns.TOTEM_ROW and ns.Totems.bar or ns.Bars:Get(key)
    return bar and bar:GetWidth()
end

-- A spot under your bars for another addon to sit in
-- (ForeverEnhancedCooldownManagerAPI.DockAnchor, for Forever Enhanced Mana
-- Bar, 2 Dec 2026): a frame of this addon's own on the screen, as wide as
-- your bars and level with their foot, moved each time they're stacked.
-- Nothing is drawn on it and it takes no mouse.
local function Dock(span)
    if not span then return end
    local dock = ns.dockFrame
    if not dock then
        dock = CreateFrame("Frame", nil, UIParent)
        dock:EnableMouse(false)
        ns.dockFrame = dock
    end
    dock:ClearAllPoints()
    dock:SetPoint("TOPLEFT", UIParent, "CENTER", span.left, span.bottom)
    dock:SetSize(math.max(1, span.right - span.left), 1)
end

local function Upright(span)
    Dock(span)
    if ns.Resource and ns.Resource.PlaceVertical then ns.Resource:PlaceVertical(span) end
end

-- Move the stack on its own (a Discord player who plays with the display
-- switched off, 6 Dec 2026; Layout page, off unless ticked): once its handle
-- has been dragged, the rows stack round a spot of the addon's own
-- (layout.stackX and stackY, from the middle of the screen) instead of the
-- display, which is no part of the stack then: no room is kept for it, only
-- for combo points staying up in its spot (Resource.lua R:AwayRoom), which
-- go with it, your cast bar under them as before. Until the handle is first
-- dragged (or after Reset positions) the stack sits where it always has.
-- Blizzard's display is only ever read, as before; the handle and the rows
-- are the addon's own frames.
local function Own(layout, display)
    if not (layout.freeStack and layout.stackX and layout.stackY) then return display end
    local edge = display.edge or 0
    local room = ns.Resource and ns.Resource:AwayRoom()
    return { x = layout.stackX, y = layout.stackY, width = display.width, height = room and room + 2 * edge or 0,
        edge = edge, off = true, own = true }
end

-- The stack's handle: a small gold box of the addon's own, over the middle
-- of the stack, while the bars are unlocked and the tick is on. Dragged like
-- a bar's mover, and through Snap to grid the same way (Snap.lua), lined up
-- with anything but the stack's own frames, which follow it once it's let
-- go. Never in a fight (the Buffs and Debuffs bars can't move then).
local HANDLE_W, HANDLE_H = 128, 28
local handle

-- The stack's own frames, which move with the handle (left out of Snap to
-- grid's lines while it's dragged).
local function Stacked()
    local set = {}
    for _, key in ipairs(L:Rows()) do
        local bar = not Alone(key) and ns.Bars:Get(key)
        if bar then set[bar] = true end
    end
    if L.totemsPlaced and ns.Totems and ns.Totems.bar then set[ns.Totems.bar] = true end
    local cast = ns.CastBar and ns.CastBar.row
    if cast and not ns.Get("castFree") and not ns.Get("castNative") then set[cast] = true end
    return set
end

-- Lets go of the handle, where it is now: the stack's spot kept and the
-- rows moved there.
local function DropHandle()
    if not (handle and handle.dragging) then return end
    handle.dragging = nil
    handle:StopMovingOrSizing()
    if handle.SetUserPlaced then handle:SetUserPlaced(false) end
    if ns.Snap then ns.Snap:Finish(handle) end
    local x, y = handle:GetCenter()
    local cx, cy = UIParent:GetCenter()
    if x and y and cx and cy then
        local layout = ns.LayoutData()
        layout.stackX, layout.stackY = math.floor(x - cx + .5), math.floor(y - cy + .5)
    end
    L:Stack()
    if ns.window and ns.window:IsShown() then ns.window:Refresh() end
end

local function MakeHandle()
    handle = CreateFrame("Frame", nil, UIParent)
    handle:SetSize(HANDLE_W, HANDLE_H)
    -- Over the bars and their movers, so it can be caught where they meet.
    handle:SetFrameStrata("HIGH")
    handle:SetMovable(true)
    handle:SetClampedToScreen(true)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    -- A solid purple box with a white edge, so it stands out over the
    -- blue bar movers and a yellow energy bar (Squirt, 6 Dec: the first,
    -- see-through gold one was hard to see).
    handle.edge = handle:CreateTexture(nil, "BACKGROUND")
    handle.edge:SetAllPoints()
    handle.edge:SetColorTexture(1, 1, 1, 1)
    handle.fill = handle:CreateTexture(nil, "BORDER")
    handle.fill:SetPoint("TOPLEFT", 2, -2)
    handle.fill:SetPoint("BOTTOMRIGHT", -2, 2)
    handle.fill:SetColorTexture(.42, .27, .85, 1)
    handle.label = handle:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    handle.label:SetPoint("CENTER")
    handle.label:SetText("Drag to move stack")
    handle:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        self.dragging = true
        self:StartMoving()
        if ns.Snap then ns.Snap:Begin(self, Stacked()) end
    end)
    handle:SetScript("OnDragStop", DropHandle)
    -- Hidden mid-drag (the bars locked), it's let go where it is.
    handle:SetScript("OnHide", DropHandle)
    handle:Hide()
    L.handle = handle
end

-- Shown over the stack's middle while it's wanted; made the first time.
local function ShowHandle(layout, display)
    local want = layout ~= nil and layout.freeStack and display ~= nil and ns.Bars:IsUnlocked()
    if not want then
        if handle then handle:Hide() end
        return
    end
    if not handle then MakeHandle() end
    if not handle.dragging then
        handle:ClearAllPoints()
        handle:SetPoint("CENTER", UIParent, "CENTER", display.x, display.y)
    end
    handle:Show()
end

-- Close up empty rows (Squirt, 6 Dec 2026: a big gap between Cooldowns and a
-- new Cooldowns 2, from the bars between them showing nothing; Layout page,
-- off unless ticked): out of a fight a row whose bars show nothing right now
-- (Bars.lua B:Empty: no debuffs on your target, Hide out of combat, every
-- icon hidden with Close up gaps) takes no room, and the rows past it close
-- up. Read again as bars come and go (B:UpdateShown, your buffs changing,
-- a weapon enchant), never polled. In a fight every row is back in its
-- place: the Buffs and Debuffs bars hold the game's aura containers, which
-- can't move then, so the full stack is put back just as the fight starts
-- (PLAYER_REGEN_DISABLED, before the game locks them), and a bar lighting up
-- in the fight already has its room. Should the game have locked them
-- first, the rows stay exactly as they were till it ends, so nothing moves
-- half way. A row of two bars closes only while both show nothing; the
-- Totems bar's always shows its four. The bars in a closed row stay where
-- the row was, out of sight, so nothing is laid out again as it opens.
local NONE = {}
local closedSet = NONE
L.closedKey = "" -- the closed rows' bars, for telling a change
local fighting = false

local function Closing(layout)
    if not layout.closeRows or ns.Bars:Arranging() then return NONE, "" end
    if InCombatLockdown() then return closedSet, L.closedKey end
    if fighting then return NONE, "" end
    local set, names = {}, {}
    for _, place in ipairs({ "above", "below" }) do
        for _, key in ipairs(layout[place]) do
            if not Alone(key) and In(layout, key) and ns.Bars:Empty(key) then
                set[key] = true
                names[#names + 1] = key
            end
        end
    end
    return set, table.concat(names, " ")
end

-- Whether the tick is on and your bars are stacked (Bars.lua hears your
-- buffs for it).
function L:ClosesUp()
    local layout = ns.SavedLayout()
    return type(layout) == "table" and layout.closeRows == true and self:Active()
end

-- Whether a row is closed now. For the tests.
function L:Closed(key)
    return closedSet[key] == true
end

-- A bar came or went (Bars.lua): the rows stacked again when that changes
-- which are closed. Nothing while the tick is off.
function L:Reclose()
    local saved = ns.SavedLayout()
    if self.reclosing or type(saved) ~= "table" or not (saved.closeRows == true or self.closedKey ~= "") then return end
    if not self:Active() then return end
    local _, key = Closing(ns.LayoutData())
    if key == self.closedKey then return end
    self.reclosing = true
    local ok, err = pcall(self.Stack, self)
    self.reclosing = nil
    if not ok then error(err, 0) end
end

function L:Stack()
    -- Combo points onto the display or off it first, should it have just
    -- been switched on or off.
    if ns.Resource then ns.Resource:Rehome() end
    if not self:Active() then
        closedSet, self.closedKey = NONE, ""
        ShowHandle(nil)
        if ns.Resource then ns.Resource:Match() end
        if ns.CastBar then ns.CastBar:Place() end
        LetGo()
        local display, layout = self:Display(), ns.LayoutData()
        Upright(display and Span(display, layout and layout.gap) or nil)
        return false
    end
    if InCombatLockdown() then self.pending = true end
    local layout, B = ns.LayoutData(), ns.Bars
    local gap = layout.gap
    if ns.Resource then ns.Resource:Match() end
    local display = self:Display()
    self.found = display ~= nil
    -- (Never seen: under the middle, with room for combo points away from it.)
    display = display or { x = 0, y = FALLBACK_Y, width = self:MatchWidth() or 0,
        height = ns.Resource and ns.Resource:AwayRoom() or 0, edge = 0 }
    -- Move the stack on its own: its own spot, once its handle's been dragged.
    display = Own(layout, display)
    ShowHandle(layout, display)
    -- Close up empty rows: the rows taking no room now.
    local closed
    closed, self.closedKey = Closing(layout)
    closedSet = closed
    if ns.Resource then ns.Resource:PlaceAway(display) end
    -- Each bar grows away from the display; laid out again if that changed.
    local function Grow(key, grow, wrap)
        local data = ns.BarData(key)
        if data.grow ~= grow or data.wrap ~= wrap then
            data.grow, data.wrap = grow, wrap
            B:Relayout(key)
        end
        return data
    end
    -- Room for names under a bar's last row (under Blizzard's frame round
    -- icons drawn like Blizzard's: Style:NameDrop).
    local function Names(data)
        return data.showNames and NAMES + ns.Style:NameDrop(ns.IconSize(data)) or 0
    end
    local function Room(key, data)
        local bar = B:Get(key)
        if not (bar and (bar.count > 0 or B:IsUnlocked())) then return nil end
        -- A bar by your cursor takes no room in its row (BarExtras.lua).
        if ns.BarExtras and ns.BarExtras:Following(bar) then return nil end
        return bar:GetHeight() + Names(data)
    end
    -- The Totems bar's row, its point at y as a bar's, its own choices kept
    -- (Totems.lua). In a fight once it holds the game's slots it isn't moved
    -- till the fight ends, but its room is kept. Its room; none before it's made.
    local held
    local function Totems(point, y)
        local bar, data = ns.Totems.bar, ns.Totems:Data()
        if not bar then return nil end
        held = true
        local names = Names(data)
        if not ns.Totems:PlaceAt(point, display.x, point == "BOTTOM" and y + names or y) then self.pending = true end
        return bar:GetHeight() + names
    end
    local span = Span(display, gap)
    -- A row, its edge nearest the display at `at`: its room, if it has any,
    -- with how wide it is taken into the edges. Two bars sharing it grow away
    -- from the room between them, the pair centred; one with nothing on it
    -- leaves the other the row.
    local function Line(line, edge, wrap, at)
        local up = edge == "BOTTOM"
        if line[1] == ns.TOTEM_ROW then
            local room = Totems(edge, at)
            if room then Across(span, display.x, RowWidth(line[1])) end
            return room
        end
        local pair = line[2] ~= nil
        for _, key in ipairs(line) do pair = pair and Room(key, ns.BarData(key)) ~= nil end
        if not pair then
            local most
            for _, key in ipairs(line) do
                local data = Grow(key, "centre", wrap)
                -- Names hang under the icons, so the bar sits above them.
                B:PlaceAt(key, edge, display.x, up and at + Names(data) or at)
                local room = Room(key, data)
                if room then
                    Across(span, display.x, RowWidth(key))
                    most = math.max(most or 0, room)
                end
            end
            return most
        end
        local left, right = Grow(line[1], "left", wrap), Grow(line[2], "right", wrap)
        local names, between = math.max(Names(left), Names(right)), L.Between(layout)
        local base = up and at + names or at
        local leftWide, rightWide = RowWidth(line[1]) or 0, RowWidth(line[2]) or 0
        local wide = leftWide + between + rightWide
        local x = display.x - wide / 2
        B:PlaceAt(line[1], edge .. "RIGHT", x + leftWide, base)
        B:PlaceAt(line[2], edge .. "LEFT", x + leftWide + between, base)
        Across(span, display.x, wide)
        return math.max(B:Get(line[1]):GetHeight(), B:Get(line[2]):GetHeight()) + names
    end
    -- A closed row (Close up empty rows): its bars placed where it is, as
    -- ever, but it takes no room and its width isn't taken into the edges.
    local function Shut(line)
        return line[1] ~= ns.TOTEM_ROW and closed[line[1]] == true and (line[2] == nil or closed[line[2]] == true)
    end
    local function Row(line, edge, wrap, at)
        if not Shut(line) then return Line(line, edge, wrap, at) end
        local kept = span
        span = Span(display, gap)
        Line(line, edge, wrap, at)
        span = kept
        return nil
    end
    -- Each side's rows from the display outwards (up: the rows above it),
    -- Row spacing from it and between them; your cast bar's right against
    -- the display (no row nearer it taking room) its Gap from it instead
    -- (CastBar.lua), its shadow kept off the display.
    local top, foot = display.y + display.height / 2, display.y - display.height / 2
    local function Side(lines, up)
        local sign, edge = up and 1 or -1, up and top or foot
        local y, touching = edge + sign * gap, true
        for i = up and #lines or 1, up and 1 or #lines, up and -1 or 1 do
            local line, room = lines[i], nil
            if line[1] == CAST then
                if touching then y = edge + sign * ns.CastBar:Gap(display) end
                room = ns.CastBar:PlaceAt(display, up, y, touching)
            else
                room = Row(line, up and "BOTTOM" or "TOP", up and "up" or "down", y)
            end
            if room then
                if up then span.top = y + room else span.bottom = y - room end
                y = y + sign * (room + gap)
                touching = false
            end
        end
    end
    Side(Lines(layout, "above"), true)
    Side(Lines(layout, "below"), false)
    -- Dragged anywhere or at Blizzard's spot, your cast bar has a place of
    -- its own instead (CastBar.lua).
    if ns.CastBar and not In(layout, CAST) then ns.CastBar:Under(display) end
    for _, side in ipairs({ "left", "right" }) do
        local key = layout[side]
        if In(layout, key) then
            local data = Grow(key, side, "down")
            local x = side == "left" and display.x - display.width / 2 - gap or display.x + display.width / 2 + gap
            -- (The first row's middle level with the display's: as tall as its icons, Icon height.)
            local top = display.y + ns.IconHeight(data, ns.IconSize(data)) / 2
            B:PlaceAt(key, side == "left" and "TOPRIGHT" or "TOPLEFT", x, top)
            local bar = B:Get(key)
            if bar and (bar.count > 0 or B:IsUnlocked()) and not (ns.BarExtras and ns.BarExtras:Following(bar)) then
                Aside(span, side, x, top, bar)
            end
        end
    end
    if held then self.totemsPlaced = true else LetGo() end
    Upright(span)
    return true
end

-- What a layout changes on each bar, as it is now.
local function BarsNow()
    local bars = {}
    for _, key in ipairs(ns.BAR_KEYS) do
        local data, saved = ns.BarData(key), {}
        for _, field in ipairs(FIELDS) do saved[field] = data[field] end
        bars[key] = saved
    end
    return bars
end

-- Everything a layout changes, for Undo (Above the resource display too: a
-- layout of your own sets it for its cast bar's row).
local function Snapshot()
    local copy = { bars = BarsNow(), useBars = ns.Get("useBars"), castAbove = ns.GetSaved("castAbove") }
    local layout = ns.LayoutData()
    local hidden, beside = {}, {}
    for key in pairs(layout.hidden) do hidden[key] = true end
    for key in pairs(layout.beside) do beside[key] = true end
    copy.layout = { on = layout.on, preset = layout.preset, base = layout.base, above = Copy(layout.above),
        below = Copy(layout.below), left = layout.left, right = layout.right, gap = layout.gap,
        spacing = layout.spacing, hidden = hidden, beside = beside }
    return copy
end

-- Sets your bars up as a preset: each bar's place and how many icons fit
-- across, with the layout's icon spacing. Your spells and icon sizes stay
-- as they are.
function L:Apply(key)
    local preset = PRESET[key]
    if not preset then return false, "There's no layout called that." end
    if InCombatLockdown() then return false, "Finish combat first." end
    self.undo, self.moved = Snapshot(), nil
    local totems = self:TotemsStacked()
    local layout = ns.LayoutData()
    layout.above, layout.below, layout.left, layout.right, layout.beside = {}, {}, nil, nil, {}
    for _, row in ipairs(preset.rows) do
        local data = ns.BarData(row.bar)
        data.perRow, data.spacing = row.across, layout.spacing
        if row.place == "left" or row.place == "right" then
            layout[row.place] = row.bar
        else
            table.insert(layout[row.place], row.bar)
        end
    end
    layout.on, layout.preset, layout.base = true, key, key
    -- An extra bar (Extra bars, Core.lua) goes under the display, last
    -- (ns.LayoutData), with the layout's icon spacing too.
    for _, bar in ipairs(ns.BAR_KEYS) do
        if not ns.EXTRAS_OF[bar] then ns.BarData(bar).spacing = layout.spacing end
    end
    ns.LayoutData()
    -- The Totems bar's row stays in, at the bottom.
    if totems then layout.below[#layout.below + 1] = ns.TOTEM_ROW end
    local note = not ns.Bars:Enabled() and ns.SetBars(true) or nil
    ns.Bars:Rebuild()
    return true, note or (preset.name .. " is set up. Tick spells for each bar, then size them to taste.")
end

-- Puts back what the last preset or Reset changed.
function L:Undo()
    local copy = self.undo
    if not copy then return false end
    if InCombatLockdown() then return false, "Finish combat first." end
    self.undo = nil
    for key, saved in pairs(copy.bars) do
        local data = ns.BarData(key)
        for _, field in ipairs(FIELDS) do data[field] = saved[field] end
    end
    local layout = ns.LayoutData()
    for field, value in pairs(copy.layout) do layout[field] = value end
    -- These can be empty, which the copy leaves out.
    layout.left, layout.right, layout.base = copy.layout.left, copy.layout.right, copy.layout.base
    layout.preset = copy.layout.preset
    if ns.GetSaved("castAbove") ~= copy.castAbove then ns.Set("castAbove", copy.castAbove) end
    local note = ns.Get("useBars") ~= copy.useBars and ns.SetBars(copy.useBars) or nil
    ns.Bars:Rebuild()
    if ns.Resource then ns.Resource:Match() end
    return true, note or "Put back as it was."
end

-- The layout as its preset was first set up: every bar back in, no room
-- between rows or icons. Your spells and icon sizes stay; Undo puts it back.
function L:Reset()
    if InCombatLockdown() then return false, "Finish combat first." end
    local layout = ns.LayoutData()
    local undo = Snapshot()
    layout.gap, layout.spacing, layout.hidden = 0, 0, {}
    local ok, message = self:Apply(layout.base or L.PRESETS[1].key)
    self.undo = undo
    if ok then message = PRESET[ns.LayoutData().base].name .. " is back as it was first set up." end
    return ok, message
end

-- Takes a bar out of the layout: its row closes up and it doesn't show, but
-- it keeps its spells and place for when it's put back.
function L:TakeOut(key)
    if InCombatLockdown() then return false, "Finish combat first." end
    local layout = ns.LayoutData()
    layout.hidden[key] = true
    ns.Bars:Rebuild()
    return true, ns.BAR_NAMES[key] .. " is out of your layout. Put it back any time."
end

function L:PutBack(key)
    if InCombatLockdown() then return false, "Finish combat first." end
    ns.LayoutData().hidden[key] = nil
    ns.Bars:Rebuild()
    return true, ns.BAR_NAMES[key] .. " is back in your layout."
end

-- A change on the Layout page stacks the bars again, as your own layout.
local function Edited()
    local layout = ns.LayoutData()
    layout.on, layout.preset = true, nil
    L.moved = nil
    return layout
end

-- Before the rows change: your cast bar's row written into the lists where
-- it's stacked now, so it moves like any row. Only while it has a row.
local function Settle(layout)
    if not In(layout, CAST) then return end
    layout.above, layout.below = Copy(List(layout, "above")), Copy(List(layout, "below"))
end

-- After: Above the resource display ticked or not for the side its row is on
-- (while it has a row, or always for a layout of your own set up again), and
-- nothing kept for it while it's right against the display, where it goes
-- without, or on the other side.
local function Kept(layout, always)
    local above, below = IndexOf(layout.above, CAST), IndexOf(layout.below, CAST)
    if not (above or below) then return end
    local up = above ~= nil
    if (always or In(layout, CAST)) and ns.GetSaved("castAbove") ~= up then ns.Set("castAbove", up) end
    local side = CastSide()
    if above and (side ~= "above" or above == #layout.above) then table.remove(layout.above, above) end
    if below and (side ~= "below" or below == 1) then table.remove(layout.below, below) end
end

-- Above the resource display ticked or not on the Cast bar page: your cast
-- bar's row goes right against the display on that side.
function L:CastHome()
    local layout = ns.LayoutData()
    if not layout then return end
    for _, place in ipairs({ "above", "below" }) do
        local at = IndexOf(layout[place], CAST)
        if at then table.remove(layout[place], at) end
    end
end

-- The space between rows, and between the rows and the display.
function L:SetGap(gap)
    if InCombatLockdown() then return false, "Finish combat first." end
    ns.LayoutData().gap = gap
    ns.LayoutData()
    self:Stack()
    return true
end

-- The space between the icons in every row of the layout.
function L:SetSpacing(spacing)
    if InCombatLockdown() then return false, "Finish combat first." end
    local layout = ns.LayoutData()
    layout.spacing = spacing
    layout = ns.LayoutData()
    for _, key in ipairs(ns.BAR_KEYS) do ns.BarData(key).spacing = layout.spacing end
    ns.Bars:Rebuild()
    return true
end

-- Move the stack on its own, ticked or not (Layout page). Its spot is kept
-- either way, for when it's ticked again. True, and what to do next.
function L:SetFreeStack(on)
    if InCombatLockdown() then return false, "Finish combat first." end
    ns.LayoutData().freeStack = on and true or false
    self:Stack()
    if not on then return true, "Your rows stack round the resource display again." end
    if not self:Active() then return true, "Line up your bars first, then Unlock bars and drag the purple stack handle." end
    return true, "Unlock bars and drag the purple stack handle to move your rows."
end

-- Reset positions (Bars.lua): the stack's own spot goes, so it sits where
-- the display is again until its handle is dragged.
function L:HomeStack()
    local layout = ns.LayoutData()
    if layout then layout.stackX, layout.stackY = nil, nil end
end

-- Close up empty rows, ticked or not (Layout page). True, and what it does.
function L:SetCloseRows(on)
    if InCombatLockdown() then return false, "Finish combat first." end
    ns.LayoutData().closeRows = on and true or false
    ns.Bars:HearAuras() -- (your buffs heard for it while it's on)
    self:Stack()
    if not on then return true, "Every row keeps its place again." end
    return true, "Empty rows close up out of combat. In a fight every row is back in its place."
end

-- How many icons fit across a row.
function L:SetAcross(key, across)
    if InCombatLockdown() then return false, "Finish combat first." end
    local limits = ns.BAR_LIMITS.perRow
    Edited()
    ns.Bars:SetOption(key, "perRow", math.max(limits[1], math.min(limits[2], across)))
    return true
end

-- The rows in the layout, top to bottom: those above the display, the ones
-- beside it, then those below.
function L:Rows()
    local layout, rows = ns.LayoutData(), {}
    for _, key in ipairs(Placed(layout, "above")) do rows[#rows + 1] = key end
    for _, side in ipairs({ "left", "right" }) do
        if In(layout, layout[side]) then rows[#rows + 1] = layout[side] end
    end
    for _, key in ipairs(Placed(layout, "below")) do rows[#rows + 1] = key end
    return rows
end

function L:CanSwap(key, delta)
    local rows = self:Rows()
    local at = IndexOf(rows, key)
    return at ~= nil and rows[at + delta] ~= nil
end

-- The row kept to itself (the Totems bar's or the cast bar's) of two being
-- swapped, and the other; nil for two bars.
local function Lone(key, other)
    if Alone(key) then return key, other end
    if Alone(other) then return other, key end
end

-- Whether swapping these two rows moves the Totems bar's (or the cast
-- bar's) past the display instead: it never goes beside it, so with a row
-- beside the display it goes past it (and past the rows beside it), which
-- stay. With two bars sharing the row on the display's other side, it goes
-- past it too. Two rows kept to themselves just trade places.
function L:Hops(key, other)
    local lone, bar = Lone(key, other)
    if not lone or Alone(bar) then return false end
    local layout = ns.LayoutData()
    if layout.left == bar or layout.right == bar then return true end
    local above = List(layout, "above")
    return self:Partner(bar) ~= nil and (IndexOf(above, bar) ~= nil) ~= (IndexOf(above, lone) ~= nil)
end

-- What swapping two bars' rows does to how many fit across each: rows keep
-- their width, so each bar takes the other's. Said before the swap (ahead)
-- or after it; nothing when they're the same, or for the Totems bar's row
-- (its icons across are its own, set on its page) or the cast bar's.
function L:Widths(key, other, ahead)
    if Alone(key) or Alone(other) then return "" end
    local mine, theirs = ns.BarData(key).perRow, ns.BarData(other).perRow
    if mine == theirs then return "" end
    if ahead then mine, theirs = theirs, mine end
    return " Rows keep their width, so " .. ns.BAR_NAMES[key] .. (ahead and " would be " or " is now ") .. mine
        .. " across and " .. ns.BAR_NAMES[other] .. " " .. theirs .. "."
end

-- Swaps a bar with the row above or below it. The rows keep how many fit
-- across, so a preset's shape stays with the bars in a new order; each bar
-- keeps its own icon size. The Totems bar's row and the cast bar's trade
-- places only, or go past the display (Hops); the cast bar's going past it
-- ticks or unticks Above the resource display (Kept). True, and what changed.
function L:Swap(key, delta)
    if InCombatLockdown() then return false, "Finish combat first." end
    if not self:CanSwap(key, delta) then return false end
    local layout = Edited()
    Settle(layout)
    local rows = self:Rows()
    local other = rows[IndexOf(rows, key) + delta]
    if self:Hops(key, other) then
        local lone = Lone(key, other)
        local from = IndexOf(layout.above, lone) and "above" or "below"
        table.remove(layout[from], IndexOf(layout[from], lone))
        if from == "above" then table.insert(layout.below, 1, lone) else layout.above[#layout.above + 1] = lone end
        Kept(layout)
        self:Stack()
        return true, self:Name(lone) .. " moved " .. (from == "above" and "down" or "up") .. " past the display."
    end
    local partner, mine = self:Partner(other), self:Partner(key)
    local function Switch(a, b)
        local function Trade(value)
            if value == a then return b elseif value == b then return a end
            return value
        end
        for _, place in ipairs({ "above", "below" }) do
            for i, value in ipairs(layout[place]) do layout[place][i] = Trade(value) end
        end
        layout.left, layout.right = Trade(layout.left), Trade(layout.right)
    end
    Switch(key, other)
    if not (Alone(key) or Alone(other)) then
        local a, b, beside = ns.BarData(key), ns.BarData(other), layout.beside
        a.perRow, b.perRow = b.perRow, a.perRow
        -- A shared row stays shared, by the bars on it now.
        beside[key], beside[other] = beside[other], beside[key]
    elseif Alone(key) and partner then
        Switch(key, partner) -- past both bars of a shared row
    elseif Alone(other) and mine then
        Switch(other, mine) -- a shared row's bar takes both past it
    end
    Kept(layout)
    ns.Bars:Rebuild()
    return true, self:Name(key) .. " and " .. self:Name(other) .. (partner == key and " swapped places." or " swapped rows.")
        .. self:Widths(key, other)
end

-- Two bars on one row (a player's idea): whether this bar can share the row
-- above it, on its side of the display, or go back to a row of its own.
-- True, and the bar it would join or leave; or false, and why not.
function L:CanPair(key)
    local layout, partner = ns.LayoutData(), self:Partner(key)
    if partner then return true, partner end
    local place = IndexOf(layout.above, key) and "above" or IndexOf(layout.below, key) and "below"
    if not place then return false, "A bar beside the display can't share a row." end
    local before
    for _, line in ipairs(Lines(layout, place)) do
        if line[1] == key then break end
        before = line
    end
    if not before then
        return false, self:Name(key) .. " is the first row " .. place .. " the display: no row over it to share."
    end
    if before[1] == ns.TOTEM_ROW then return false, "The Totems bar keeps its row to itself." end
    if before[1] == CAST then return false, "The " .. self:Name(CAST):lower() .. " keeps its row to itself." end
    if before[2] then return false, "The row over it already has two bars." end
    return true, before[1]
end

function L:Pair(key)
    if InCombatLockdown() then return false, "Finish combat first." end
    local can, other = self:CanPair(key)
    if not can then return false, other end
    local partner, left = self:Partner(key)
    local layout = Edited()
    if partner then
        layout.beside[left and key or partner] = nil
    else
        local list = IndexOf(layout.above, key) and layout.above or layout.below
        table.remove(list, IndexOf(list, key))
        table.insert(list, IndexOf(list, other) + 1, key)
        layout.beside[key] = true
    end
    ns.Bars:Rebuild()
    if partner then return true, self:Name(key) .. " and " .. self:Name(partner) .. " have a row each again." end
    return true, self:Name(key) .. " shares a row with " .. self:Name(other) .. "."
end

-- Layouts of your own, saved by name (a player's idea): your rows as they
-- are now, or your bars where you dragged them, and how many fit across
-- each. Your spells and icon sizes aren't part of it. Every character's.
local function Saved(name)
    for i, saved in ipairs(ns.SavedLayouts()) do
        if saved.name:lower() == name:lower() then return saved, i end
    end
end

function L:HasSaved(name)
    return Saved(name) ~= nil
end

function L:Save(name)
    name = (name or ""):match("^%s*(.-)%s*$")
    if name == "" then return false, "Type a name for it first." end
    if #name > ns.LAYOUT_NAME_MOST then return false, "That name is too long." end
    local list, _, at = ns.SavedLayouts(), Saved(name)
    if not at and #list >= ns.LAYOUTS_MOST then
        return false, "You have " .. ns.LAYOUTS_MOST .. " saved. Delete one first."
    end
    local layout = ns.CopyLayout(ns.LayoutData())
    layout.display = nil -- where the display was last seen isn't part of it
    -- Your cast bar's row where it is now, so its side comes back with it.
    layout.above, layout.below = Copy(List(layout, "above")), Copy(List(layout, "below"))
    list[at or #list + 1] = { name = name, bars = BarsNow(), layout = layout }
    return true, name .. " is saved."
end

function L:UseSaved(name)
    if InCombatLockdown() then return false, "Finish combat first." end
    local saved = Saved(name)
    if not saved then return false end
    self.undo, self.moved = Snapshot(), nil
    for key, fields in pairs(saved.bars) do
        if ns.BAR_NAMES[key] and ns.HasBar(key) and type(fields) == "table" then
            local data = ns.BarData(key)
            for _, field in ipairs(FIELDS) do data[field] = fields[field] end
            ns.BarData(key)
        end
    end
    local layout, copy = ns.LayoutData(), ns.CopyLayout(saved.layout)
    copy.display = layout.display
    for field in pairs(layout) do layout[field] = nil end
    for field, value in pairs(copy) do layout[field] = value end
    ns.LayoutData()
    -- Your cast bar's row back where it was saved, its side too (one saved
    -- before it had a row: where it is now).
    Kept(layout, true)
    local note = not ns.Bars:Enabled() and ns.SetBars(true) or nil
    ns.Bars:Rebuild()
    return true, note or (saved.name .. " is set up.")
end

function L:DeleteSaved(name)
    local saved, at = Saved(name)
    if not saved then return false end
    table.remove(ns.SavedLayouts(), at)
    return true, saved.name .. " is deleted."
end

-- The Totems bar's row ---------------------------------------------------------------------
-- Ticked on its page (TotemsPage.lua): its row is in your layout's lists,
-- the one place that's kept. It shows while that bar is on and yours (In).

-- Whether your layout has the Totems bar's row, showing or not.
function L:TotemsStacked()
    local layout = ns.LayoutData()
    return layout ~= nil and (IndexOf(layout.above, ns.TOTEM_ROW) or IndexOf(layout.below, ns.TOTEM_ROW)) ~= nil
end

-- Whether the layout places the Totems bar now (Totems.lua asks).
function L:HoldsTotems()
    return self:Active() and self:TotemsStacked() and In(ns.LayoutData(), ns.TOTEM_ROW)
end

-- Stack it with my bars: its row goes in at the bottom of your layout, or
-- comes out (the bar back in its own spot). Out of a fight. True, and what
-- changed.
function L:StackTotems(on)
    if InCombatLockdown() then return false, "Finish combat first." end
    local layout = ns.LayoutData()
    for _, place in ipairs({ "above", "below" }) do
        local at = IndexOf(layout[place], ns.TOTEM_ROW)
        if at then table.remove(layout[place], at) end
    end
    if on then layout.below[#layout.below + 1] = ns.TOTEM_ROW end
    self:Stack() -- (out, the bar goes back to its own spot: LetGo)
    if not on then return true, "The Totems bar is out of your layout, back in its own spot." end
    -- Saved, but no row while the bar's off (In).
    if not In(layout, ns.TOTEM_ROW) then return true, "The Totems bar joins your layout once you tick Show the Totems bar." end
    if not self:Active() then return true, "The Totems bar joins your layout once you line up your bars (Layout page)." end
    return true, "The Totems bar is the bottom row of your layout. Order it on the Layout page."
end

function L:CanMoveDisplay(delta)
    return #Placed(ns.LayoutData(), delta < 0 and "above" or "below") > 0
end

-- Moves the display up or down past one row, which changes sides of it
-- (taken-out rows on the way go with it, and an extra bar's you don't have).
-- Past your cast bar's, that ticks or unticks Above the resource display.
function L:MoveDisplay(delta)
    if InCombatLockdown() then return false, "Finish combat first." end
    if not self:CanMoveDisplay(delta) then return false end
    local layout = Edited()
    Settle(layout)
    local moved
    local function Move()
        if delta < 0 then
            moved = table.remove(layout.above)
            table.insert(layout.below, 1, moved)
        else
            moved = table.remove(layout.below, 1)
            table.insert(layout.above, moved)
        end
    end
    repeat Move() until In(layout, moved)
    -- A bar sharing that row goes with it.
    local after = layout.below[1]
    if delta < 0 and layout.beside[moved] or delta > 0 and after and layout.beside[after] then Move() end
    Kept(layout)
    self:Stack()
    return true
end

-- Your bars stay where they are, and the display gets Blizzard's width or
-- your own back, the cast bar following it (its own frame: fine in a fight).
-- The Totems bar stays where it is too, that spot its own now; or, sent
-- home (Reset positions, Bars.lua), back to the spot it had before.
function L:TurnOff(home)
    local layout = ns.LayoutData()
    if not (layout and layout.on) then return end
    local held = self:HoldsTotems()
    layout.on = false
    if held and not home then ns.Totems:Keep() end
    if home then LetGo() end
    if ns.Resource then ns.Resource:Match() end
    if ns.CastBar then ns.CastBar:Place() end
end

-- A bar dragged by hand.
function L:Moved()
    if not self:Active() then return end
    self:TurnOff()
    self.moved = true
end

-- Stacks the bars again in the layout they were last in.
function L:LineUp()
    if InCombatLockdown() then return false, "Finish combat first." end
    ns.LayoutData().on = true
    self.moved = nil
    local note = not ns.Bars:Enabled() and ns.SetBars(true) or nil
    ns.Bars:Rebuild()
    return true, note or "Your bars are stacked again."
end

function L:Start()
    if self.started then return end
    self.started = true
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_LOADED",
        "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "CVAR_UPDATE" }) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", function(_, event, name)
        if event == "PLAYER_REGEN_DISABLED" then
            -- A fight starting, just before the game locks the aura bars:
            -- the stack's handle let go where it is, and every closed row
            -- back in its place (Close up empty rows).
            fighting = true
            DropHandle()
            if L.closedKey ~= "" then L:Stack() end
            return
        end
        if event == "PLAYER_REGEN_ENABLED" then
            fighting = false
            if ns.Resource and ns.Resource.pendingMatch then
                ns.Resource:Match()
                -- Without a layout, the cast bar takes the display's new width too.
                if not L:Active() and ns.CastBar then ns.CastBar:Place() end
            end
            if L.pending then
                L.pending = nil
                L:Stack()
            end
            -- Close up empty rows: the rows showing nothing close up again.
            L:Reclose()
        elseif event == "CVAR_UPDATE" then
            -- The display switched on or off in Options: the rows make room
            -- or close up.
            if type(name) == "string" and not (issecretvalue and issecretvalue(name))
                and name:lower() == "nameplateshowself" then
                L:Stack()
            end
        elseif event ~= "ADDON_LOADED" or name == "Blizzard_PersonalResourceDisplay" then
            -- Edit Mode puts the display in place as the world loads, as
            -- it's switched on, and again when the screen changes size.
            C_Timer.After(1, function() L:Stack() end)
        end
    end)
end
