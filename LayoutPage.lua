-- The Layout page in the /ccm window: one-click layouts for your bars, and
-- the stack they make around Blizzard's Personal Resource Display, drawn to
-- scale with your own icons in it, and (Live preview) the border, shadow and
-- keybinds the Look page gives them. Drag a spell from your spellbook onto a
-- row to add it, and an icon onto another to swap them (in its row or
-- another); click an icon for its own size; hover a row for - and + (how
-- many icons fit across) and the arrows (up or down the stack, past the
-- display). All bars sizes every bar together, Show grow arrows marks
-- which way each grows while you arrange them, and Own display width gives
-- the display a width of your own. A shaman's Totems bar shows as a row too,
-- once stacked from its page, with just the arrows, and so does your cast
-- bar while it's on (hanging off the display while it's right against it).
local _, ns = ...
local T = ns.Theme

local CARD_W, CARD_H, CARD_GAP = 80, 66, 6
local TILE_GAP = 2
local EDGE = 140 -- room beside a row for its name and buttons
local CLEAR = 28 -- room kept at the top of the drawing's box for its hint, and at the foot for its buttons
local UNDER = 130 -- room under the box for the five rows of controls there
-- Along the box's foot from the left: the Live preview tick, then "Put
-- back:" and a button for each bar taken out.
local OUT_LABEL, OUT_LEFT = 136, 204
-- Under the box: each slider's track starts 482 along the page, after its
-- label's room, and runs 100 to the value.
local LABEL_ROOM, ALL_BARS_ROOM, TRACK = 100, 190, 100
-- Under the box: where the second column of ticks starts, past the first
-- column's short ones (Snap to grid, Own display width).
local SECOND_TICKS = 170
local SCALE = .7 -- the drawing's largest scale
local HEALTH, POWER = { .1, .8, .1 }, { 0, .5, 1 } -- Blizzard's own colours
local HINT = "- and + change how many fit across; the arrows swap rows. Drag an icon onto another to swap them, to another row, or off to remove it."
local SAVED_W, SAVED_ROW = 236, 24 -- My layouts' box, and each one saved in it

-- A small square button with an arrow on it, in the accent.
local function Arrow(parent, up)
    local button = T:Square(parent, "")
    local art = button:CreateTexture(nil, "ARTWORK")
    art:SetSize(12, 12)
    art:SetPoint("CENTER")
    art:SetTexture(ns.MEDIA .. (up and "UI-ScrollBar-ScrollUpButton-Up" or "UI-ScrollBar-ScrollDownButton-Up"))
    art:SetTexCoord(.25, .75, .25, .75)
    art:SetDesaturated(true)
    T:Paint(function(accent) art:SetVertexColor(accent[1], accent[2], accent[3]) end)
    button.art = art
    return button
end

-- A small square button with two bars side by side on it, in the accent:
-- sharing a row.
local function PairButton(parent)
    local button = T:Square(parent, "")
    for _, x in ipairs({ -3, 3 }) do
        local art = button:CreateTexture(nil, "ARTWORK")
        art:SetSize(4, 8)
        art:SetPoint("CENTER", x, 0)
        T:Paint(function(accent) T:Fill(art, accent) end)
    end
    return button
end

-- Moving a bar by numbers (a player's idea) -------------------------------------------
-- While your bars are unlocked, in place of the box's drag hint: which bar
-- (the one you last dragged on screen; click for the next), where it is as
-- x and y from the middle of your screen (type a number, then Enter), and
-- an arrow each way to move it a pixel (ten with Shift). Your own bars
-- only, out of a fight (Bars.lua B:MoveBar); Blizzard's Cooldown Manager is
-- moved in Edit Mode.
local NUDGES = { { "left", -1, 0 }, { "right", 1, 0 }, { "up", 0, 1 }, { "down", 0, -1 } }
-- The rows' arrow art (pointing up) turned to face each way: its corners'
-- places on the art, top left, bottom left, top right, bottom right.
local TURNED = { up = { .25, .25, .25, .75, .75, .25, .75, .75 }, down = { .25, .75, .25, .25, .75, .75, .75, .25 },
    left = { .75, .25, .25, .25, .75, .75, .25, .75 }, right = { .25, .75, .75, .75, .25, .25, .75, .25 } }

local function NudgeArrow(parent, way)
    local button = T:Square(parent, "")
    local art = button:CreateTexture(nil, "ARTWORK")
    art:SetSize(12, 12)
    art:SetPoint("CENTER")
    art:SetTexture(ns.MEDIA .. "UI-ScrollBar-ScrollUpButton-Up")
    local at = TURNED[way]
    art:SetTexCoord(at[1], at[2], at[3], at[4], at[5], at[6], at[7], at[8])
    art:SetDesaturated(true)
    T:Paint(function(accent) art:SetVertexColor(accent[1], accent[2], accent[3]) end)
    button.art, button.way = art, way
    return button
end

local function MoveStrip(window, box)
    local B = ns.Bars
    local move = CreateFrame("Frame", nil, box)
    move:SetPoint("TOPLEFT", 12, -6)
    move:SetSize(300, 20)
    move:Hide()
    local function Said(ok, why)
        if not ok and why then window:Say(why) end
        window:Refresh()
    end
    local which = T:Button(move, "", 80, 20)
    which:SetPoint("LEFT", 0, 0)
    which:SetScript("OnClick", function()
        local at = 1
        for i, key in ipairs(ns.BAR_KEYS) do
            if key == B.moving then at = i end
        end
        B.moving = ns.BAR_KEYS[at % #ns.BAR_KEYS + 1]
        window:Refresh()
    end)
    window:Hint(which, "The bar the numbers and arrows move: the one you last dragged. Click for the next.")
    move.which = which
    -- x, then y: what it says, and its box.
    local inputs, x = {}, 88
    for _, axis in ipairs({ "x", "y" }) do
        local label = T:Text(move, "GameFontHighlightSmall", T.MUTED)
        label:SetPoint("LEFT", x, 0)
        label:SetText(axis:upper())
        local input = T:Input(move, "", 46)
        input:SetPoint("LEFT", x + 12, 0)
        input:SetScript("OnEnterPressed", function(self)
            local value = tonumber(self:GetText())
            self:ClearFocus()
            local nowX, nowY = B:BarPlace(B.moving)
            if not value then return Said(false, "Type a number of pixels, like 120 or -40.") end
            if not nowX then return Said(B:NudgeBar(B.moving, 0, 0)) end
            Said(B:MoveBar(B.moving, axis == "x" and value or nowX, axis == "y" and value or nowY))
        end)
        input:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            window:Refresh()
        end)
        window:Hint(input, axis == "x" and "Pixels right of the screen's middle, minus for left. Type a number, then Enter."
            or "Pixels above the screen's middle, minus for below. Type a number, then Enter.")
        inputs[axis] = input
        x = x + 64
    end
    move.x, move.y = inputs.x, inputs.y
    -- A pixel each way, ten with Shift.
    move.arrows = {}
    for i, nudge in ipairs(NUDGES) do
        local arrow = NudgeArrow(move, nudge[1])
        arrow:SetPoint("LEFT", x + (i - 1) * 20, 0)
        arrow:SetScript("OnClick", function()
            local step = IsShiftKeyDown and IsShiftKeyDown() and 10 or 1
            Said(B:NudgeBar(B.moving, nudge[2] * step, nudge[3] * step))
        end)
        window:Hint(arrow, "Moves the bar 1 pixel " .. nudge[1] .. ", or 10 with Shift held. Out of combat only.")
        move.arrows[i] = arrow
    end
    -- Shown while unlocked, with the bar picked and where it is now. A box
    -- being typed in keeps what's in it.
    function move:Refresh(shown)
        self:SetShown(shown)
        if not shown then return end
        -- A bar you have: an extra one goes with the profile it's in (another
        -- profile switched to), so then its kind's.
        if not ns.HasBar(B.moving) then B.moving = ns.BAR_KIND[B.moving] or "cd" end
        which:SetLabel(ns.BAR_NAMES[B.moving] or "")
        local now = { B:BarPlace(B.moving) }
        for i, axis in ipairs({ "x", "y" }) do
            local input = inputs[axis]
            if not input:HasFocus() then input:SetText(now[i] and tostring(math.floor(now[i] + .5)) or "") end
        end
    end
    return move
end

-- A preset in miniature: its rows as tiny tiles around the display.
local function Thumbnail(card, preset)
    local tile, gap = 3, 1
    local above, below, sides, widest = {}, {}, {}, 0
    for _, row in ipairs(preset.rows) do
        if row.place == "above" then
            above[#above + 1] = row.across
        elseif row.place == "below" then
            below[#below + 1] = row.across
        else
            sides[row.place] = row.across
        end
        if row.place == "above" or row.place == "below" then widest = math.max(widest, row.across) end
    end
    local function Width(across) return across * (tile + gap) - gap end
    local lines = #above + #below
    local y = -(8 + math.floor((40 - (lines * (tile + 2) + 5)) / 2))
    local function Tiles(across, left)
        for i = 1, across do
            local square = card:CreateTexture(nil, "ARTWORK")
            square:SetSize(tile, tile)
            square:SetPoint("TOPLEFT", card, "TOP", left + (i - 1) * (tile + gap), y)
            square:SetColorTexture(T.TEXT[1], T.TEXT[2], T.TEXT[3], .55)
        end
    end
    for _, across in ipairs(above) do
        Tiles(across, -Width(across) / 2)
        y = y - tile - 2
    end
    local display = card:CreateTexture(nil, "ARTWORK")
    display:SetSize(Width(widest), 3)
    display:SetPoint("TOP", card, "TOP", 0, y)
    T:Paint(function(accent) T:Fill(display, accent) end)
    if sides.left then Tiles(sides.left, -Width(widest) / 2 - 2 - Width(sides.left)) end
    if sides.right then Tiles(sides.right, Width(widest) / 2 + 2) end
    y = y - 5
    for _, across in ipairs(below) do
        Tiles(across, -Width(across) / 2)
        y = y - tile - 2
    end
end

-- An icon's own size from its tile (Squirt's pick, 16 Nov 2026) ---------------------------------
-- A click on one of your icons opens a small box beside it: the spell's
-- name, Size (50% to 150% of its bar's Icon size) and Reset. It sets the
-- same size as the spell panel on its bar's page (B:SetOwnSize), so the two
-- always agree; 100% is the bar's own, so then none is kept. Only that icon
-- changes on your bars, the rest making room; the tiles here stay as drawn.
-- On a packed Buffs or Debuffs bar Size is greyed, saying why. A window
-- pop-up (ns.PagePopup): one at a time, gone on Escape, a click elsewhere,
-- another page or the window closing; and here as the page hides, the icon
-- is dragged, or a refresh finds its tile no longer holds it.
local SIZE_BOX_W, SIZE_BOX_H, SIZE_GAP = 220, 58, 6

local function SizeBox(window)
    local B, base = ns.Bars, ns.ICON_SIZE[3]
    local box = ns.PagePopup(window, SIZE_BOX_W, SIZE_BOX_H)
    local title = T:Heading(box, "")
    title:SetPoint("TOPLEFT", 10, -10)
    title:SetWidth(SIZE_BOX_W - 20 - 60)
    title:SetWordWrap(false)
    local reset = T:Button(box, "Reset", 54, 18)
    reset:SetPoint("TOPRIGHT", -8, -6)
    -- 100% keeps no size: the bar's own.
    local size = T:Slider(box, "Size", ns.ICON_SIZE, 5, SIZE_BOX_W - 20, function(value)
        if box.key then B:SetOwnSize(box.key, box.name, value ~= base and value or nil) end
    end, 40)
    size:SetPoint("TOPLEFT", 10, -30)
    size.value:SetWidth(36)
    local set = size.Set
    function size:Set(value)
        set(self, value)
        self.value:SetText(value .. "%")
    end
    reset:SetScript("OnClick", function()
        if not box.key then return end
        B:SetOwnSize(box.key, box.name, nil)
        size:Set(base)
    end)
    window:Hint(box, "This icon's own size.")
    window:Hint(size, function()
        if box.key and not B:OwnSizeUsable(box.key) then return ns.PackedSizeNote(box.key) end
        return "How big this icon is: 100% is the bar's Icon size. The rest of the bar makes room for it."
    end)
    window:Hint(reset, "Back to the bar's Icon size.")
    box.title, box.size, box.reset = title, size, reset

    -- Kept up to date as the page refreshes, and closed once its tile no
    -- longer holds its icon (stays: false closes it anyway).
    function box:Sync(stays)
        if not self:IsOpen() then return end
        local tile = self.tile
        if not (stays and self.row:IsShown() and tile:IsShown() and tile.name == self.name) then return self:Close() end
        size:Set(ns.OwnSize(self.key, self.name) or base)
        size:SetUsable(B:OwnSizeUsable(self.key))
    end
    -- Opened beside a tile: to its right, or its left where the window's
    -- edge is too close. Clicked again, it closes.
    function box:Toggle(row, tile)
        if self:IsOpen() and self.tile == tile and self.name == tile.name then return self:Close() end
        self.row, self.tile, self.key, self.name = row, tile, row.key, tile.name
        local entry = ns.Spells:Find(tile.name)
        title:SetText((entry and entry.name or tile.name):upper())
        self:ClearAllPoints()
        local right, edge = tile:GetRight(), window:GetRight()
        if type(right) == "number" and type(edge) == "number" and right + SIZE_GAP + SIZE_BOX_W > edge - 8 then
            self:SetPoint("RIGHT", tile, "LEFT", -SIZE_GAP, 0)
        else
            self:SetPoint("LEFT", tile, "RIGHT", SIZE_GAP, 0)
        end
        self:Open(tile)
        self:Sync(true)
    end
    return box
end

-- My layouts (a player's idea): your own, saved by name (Layout.lua L:Save).
-- A click on one sets it up (Undo puts back what it changed), x deletes it
-- (it asks first), and the box at the foot saves your rows as they are now.
local function SavedBox(window, Done)
    local L = ns.Layout
    local box = ns.PagePopup(window, SAVED_W, 100)
    local title = T:Heading(box, "My layouts")
    title:SetPoint("TOPLEFT", 10, -10)
    -- A way out of its own, in the title's row (Squirt, 3 Dec 2026: there was
    -- no button to close it, only a click somewhere else).
    local close = T:Square(box, "x")
    close:SetSize(16, 16)
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() box:Close() end)
    window:Hint(close, "Close My layouts.")
    local none = T:Text(box, "GameFontHighlightSmall", T.MUTED)
    none:SetPoint("TOPLEFT", 10, -32)
    none:SetText("None saved yet.")
    local name = T:Input(box, "Name it", SAVED_W - 20 - 60)
    name:SetPoint("BOTTOMLEFT", 10, 10)
    name:SetMaxLetters(ns.LAYOUT_NAME_MOST)
    local save = T:Button(box, "Save", 54, 20)
    save:SetPoint("BOTTOMRIGHT", -10, 10)
    local rows = {}
    local function Row(i)
        if rows[i] then return rows[i] end
        local row = T:Button(box, "", SAVED_W - 20 - 22, 20)
        row:SetPoint("TOPLEFT", 10, -30 - (i - 1) * SAVED_ROW)
        row:SetScript("OnClick", function(self)
            box:Close()
            Done(L:UseSaved(self.saved))
        end)
        window:Hint(row, function(self)
            return "Set up " .. self.saved .. ": its rows and how many fit across. Your spells and icon sizes stay."
        end)
        row.delete = T:Square(box, "x", true)
        row.delete:SetPoint("LEFT", row, "RIGHT", 4, 0)
        row.delete:SetScript("OnClick", function()
            local saved = row.saved
            window:Ask("Delete " .. saved .. "?", "Your bars stay as they are now.", "Delete", function() Done(L:DeleteSaved(saved)) end)
        end)
        window:Hint(row.delete, function() return "Delete " .. row.saved .. ". It asks first." end)
        rows[i] = row
        return row
    end
    function box:Sync()
        local list = ns.SavedLayouts()
        for i, saved in ipairs(list) do
            local row = Row(i)
            row.saved = saved.name
            row:SetLabel(saved.name)
            row:Show()
            row.delete:Show()
        end
        for i = #list + 1, #rows do
            rows[i]:Hide()
            rows[i].delete:Hide()
        end
        none:SetShown(#list == 0)
        self:SetHeight(30 + math.max(1, #list) * SAVED_ROW + 8 + 30)
    end
    local function Save()
        local text = name:GetText() or ""
        local function Do()
            local ok, message = L:Save(text)
            if ok then name:SetText("") end
            name:ClearFocus()
            box:Sync()
            -- Saved: done here, so it closes (a refusal keeps it open to fix).
            if ok then box:Close() end
            Done(ok, message)
        end
        local typed = text:match("^%s*(.-)%s*$")
        if not L:HasSaved(typed) then return Do() end
        window:Ask("Replace " .. typed .. "?", "You have a layout by that name. Your rows as they are now take its place.", "Replace", Do)
    end
    save:SetScript("OnClick", Save)
    name:SetScript("OnEnterPressed", Save)
    window:Hint(box, "Your own layouts.")
    window:Hint(name, "A name for your rows as they are now. Then Enter, or Save.")
    window:Hint(save, "Save your rows as they are now under that name. Every character can use it.")
    box.title, box.none, box.name, box.save, box.rows, box.close = title, none, name, save, rows, close
    return box
end

function ns.BuildLayoutPage(window, page, width, height)
    local L, B = ns.Layout, ns.Bars
    local inner = width - 32
    local selected -- the row whose buttons stay up after a click
    local function Done(_, message)
        if message then window:Say(message) end
        window:Refresh()
    end

    -- Title row: how things stand, with Undo and a way to stop or start.
    local title = T:Heading(page, "Layout")
    title:SetPoint("TOPLEFT", 16, -16)
    local status = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    status:SetPoint("LEFT", title, "RIGHT", 10, 0)
    local turnOn = T:Button(page, "Turn on", 70, 18)
    turnOn:SetPoint("LEFT", status, "RIGHT", 8, 0)
    turnOn:SetScript("OnClick", function()
        local message = ns.SetBars(true)
        if message then window:Say(message) end
        B:Rebuild()
        window:Refresh()
    end)
    window:Hint(turnOn, "Turn your bars on.")
    local toggle = T:Button(page, "", 90, 20)
    toggle:SetPoint("TOPRIGHT", -16, -12)
    toggle:SetScript("OnClick", function()
        if L:Active() then
            L:TurnOff()
            Done(true, "Your bars stay where they are now.")
        else
            Done(L:LineUp())
        end
    end)
    window:Hint(toggle, function()
        return L:Active() and "Stop the layout. Your bars stay where they are now."
            or "Stack your bars around your resource display again, in your layout."
    end)
    -- Reset asks first: it puts the preset back as it was first set up.
    local function Base() return L:Preset(ns.LayoutData().base) or L.PRESETS[1] end
    local reset = T:Button(page, "Reset", 70, 20)
    reset:SetPoint("RIGHT", toggle, "LEFT", -6, 0)
    reset:SetScript("OnClick", function()
        window:Ask("Reset your layout?", "Back to " .. Base().name
            .. " as first set up: every bar in, no room between rows or icons. Your spells and icon sizes stay.",
            "Reset", function() Done(L:Reset()) end)
    end)
    window:Hint(reset, function() return "Back to " .. Base().name .. " as first set up. It asks first." end)
    local undo = T:Button(page, "Undo", 70, 20)
    undo:SetPoint("RIGHT", reset, "LEFT", -6, 0)
    undo:SetScript("OnClick", function() Done(L:Undo()) end)
    window:Hint(undo, "Undo the last layout you picked, or Reset.")
    page.status, page.turnOn, page.toggle, page.reset, page.undo = status, turnOn, toggle, reset, undo

    -- The presets, each drawn in miniature.
    local cards = {}
    for i, preset in ipairs(L.PRESETS) do
        local card = CreateFrame("Button", nil, page, "BackdropTemplate")
        card:SetSize(CARD_W, CARD_H)
        card:SetPoint("TOPLEFT", 16 + (i - 1) * (CARD_W + CARD_GAP), -38)
        T:Flat(card, T.PANEL, T.BORDER)
        local hover = card:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, .05)
        Thumbnail(card, preset)
        card.label = T:Text(card, "GameFontHighlightSmall")
        card.label:SetPoint("BOTTOM", 0, 7)
        card.label:SetJustifyH("CENTER")
        card.label:SetText(preset.name)
        card.key = preset.key
        card:SetScript("OnClick", function() Done(L:Apply(preset.key)) end)
        window:Hint(card, preset.name .. ": " .. preset.about)
        cards[i] = card
    end
    page.cards = cards

    -- The stack, drawn to scale with your own icons.
    local top = 38 + CARD_H + 12
    local box = CreateFrame("Frame", nil, page, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 16, -top)
    box:SetPoint("BOTTOMRIGHT", -16, UNDER)
    T:Box(box)
    page.box = box
    local boxWidth, boxHeight = inner - 16, height - top - UNDER

    local DRAG = "Drag spells onto a row. Hover it to change it."
    local drag = T:Text(box, "GameFontHighlightSmall", T.MUTED)
    drag:SetPoint("TOPLEFT", 12, -10)
    drag:SetText(DRAG)
    page.dragHint = drag

    -- Bars taken out of the layout, each with a button to put it back, after
    -- the Live preview tick in the box's bottom left corner.
    local outLabel = T:Text(box, "GameFontHighlightSmall", T.MUTED)
    outLabel:SetPoint("BOTTOMLEFT", OUT_LABEL, 12)
    outLabel:SetText("Put back:")
    local outButtons = {}
    -- (Each bar there can be: an extra bar's shows while you have it.)
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        local button = T:Button(box, "+ " .. ns.BAR_NAMES[key], 84, 18)
        button:SetPoint("BOTTOMLEFT", OUT_LEFT, 9)
        button:SetScript("OnClick", function() Done(L:PutBack(key)) end)
        window:Hint(button, "Put " .. ns.BAR_NAMES[key] .. " back in your layout.")
        outButtons[key] = button
    end
    page.outButtons = outButtons

    -- Moving the bars by hand, and back to where they started.
    local home = T:Button(box, "Reset positions", 100, 18)
    home:SetPoint("BOTTOMRIGHT", -12, 9)
    home:SetScript("OnClick", function()
        B:ResetPositions()
        Done(true, "Bars moved back above your action bar. Line up stacks them again.")
    end)
    window:Hint(home, "Puts your bars back above your action bar, out of the layout.")
    local unlock = T:Button(box, "Unlock bars", 90, 18)
    unlock:SetPoint("RIGHT", home, "LEFT", -6, 0)
    unlock:SetScript("OnClick", function()
        if not B:Enabled() then
            window:Say("Turn your bars on first.")
        else
            B:SetUnlocked(not B:IsUnlocked())
        end
        window:Refresh()
    end)
    window:Hint(unlock, function()
        return B:IsUnlocked() and "Lock your bars where they are."
            or "Drag your bars anywhere on screen. Moving one stops the layout. Closing this window locks them again."
    end)
    page.unlock, page.home = unlock, home
    -- Where the Taken out buttons wrap, clear of these two.
    local OUT_RIGHT = inner - 12 - 100 - 6 - 90 - 6
    local move = MoveStrip(window, box)
    page.move = move

    -- Find a debuff: only your class's, then click the spot it goes in the
    -- Debuffs row.
    local placing -- the debuff picked, waiting for its spot
    local Pick
    local MAX_RESULTS = 8
    local FIND = "Your class's debuffs: pick one, then click its spot in the Debuffs row."
    local search = T:Input(box, "Find a debuff to track", 150)
    search:SetPoint("TOPRIGHT", -12, -6)
    local savedBox = SavedBox(window, Done)
    local mine = T:Button(box, "My layouts", 84, 20)
    mine:SetPoint("RIGHT", search, "LEFT", -6, 0)
    -- (Retail: no list of its debuffs to search, so just this at the right.
    -- They're ticked on the Debuffs page.)
    if ns.RETAIL then
        mine:ClearAllPoints()
        mine:SetPoint("TOPRIGHT", box, "TOPRIGHT", -12, -6)
    end
    mine:SetScript("OnClick", function(self)
        if savedBox:IsOpen() then return savedBox:Close() end
        savedBox:ClearAllPoints()
        savedBox:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 0, -2)
        savedBox:Sync()
        savedBox:Open(self)
    end)
    window:Hint(mine, "Save your own layouts by name, and set one up again.")
    page.mine, page.savedBox = mine, savedBox
    window:Hint(search, FIND)
    local cancel = T:Button(box, "Cancel", 70, 20)
    cancel:SetPoint("TOPRIGHT", -12, -6)
    cancel:SetScript("OnClick", function()
        placing = nil
        window:Refresh()
    end)
    window:Hint(cancel, function() return "Stop placing " .. (placing or "the debuff") .. "." end)
    local results = CreateFrame("Frame", nil, box, "BackdropTemplate")
    results:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 0, -2)
    results:SetSize(200, 24)
    results:SetFrameLevel(box:GetFrameLevel() + 40)
    results:EnableMouse(true)
    T:Flat(results, T.PANEL, T.CONTROL_BORDER)
    window:Hint(results, FIND) -- round and under the debuffs it lists
    results:Hide()
    local more = T:Text(results, "GameFontHighlightSmall", T.MUTED)
    local found = {}
    page.search, page.results, page.found, page.cancel = search, results, found, cancel

    -- Your class's debuffs matching the text, the ones you know first. Not
    -- one only another race gets (a troll priest's Hex of Weakness for an
    -- undead priest), which wouldn't show for you.
    local function Debuffs(text)
        local _, class = UnitClass("player")
        local known, other = {}, {}
        text = (text or ""):lower():match("^%s*(.-)%s*$")
        for _, name in ipairs(ns.DEBUFFS and ns.DEBUFFS[class] or {}) do
            if (text == "" or name:lower():find(text, 1, true)) and ns.Spells:ForMe(name, "debuff") then
                table.insert(ns.Spells:Find(name) and known or other, name)
            end
        end
        for _, name in ipairs(other) do known[#known + 1] = name end
        return known
    end
    local function Result(i)
        if found[i] then return found[i] end
        local row = CreateFrame("Button", nil, results)
        row:SetSize(196, 20)
        row:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 20)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, .06)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", 4, 0)
        ns.Style:Zoom(row.icon)
        row.name = T:Text(row, "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row:SetScript("OnClick", function(self) Pick(self.spell) end)
        window:Hint(row, function()
            return row.spell .. (ns.Spells:Find(row.spell) and "" or ", not learned yet")
                .. ": pick it, then click its spot in the Debuffs row."
        end)
        found[i] = row
        return row
    end
    local function ShowResults()
        local list = Debuffs(search:GetText())
        local count = math.min(#list, MAX_RESULTS)
        for i = 1, count do
            local row, name = Result(i), list[i]
            local entry = ns.Spells:Find(name)
            row.spell = name
            row.icon:SetTexture(ns.Spells:Icon(name))
            row.name:SetText(name)
            -- Ones you haven't learned yet are greyed.
            local colour = entry and T.TEXT or T.MUTED
            row.name:SetTextColor(colour[1], colour[2], colour[3])
            row:Show()
        end
        for i = count + 1, #found do found[i]:Hide() end
        local extra = #list - count
        more:ClearAllPoints()
        more:SetPoint("TOPLEFT", 8, -5 - count * 20)
        more:SetText(#list == 0 and "No debuffs match." or ("Type to narrow down " .. extra .. " more."))
        more:SetShown(#list == 0 or extra > 0)
        results:SetHeight(4 + count * 20 + ((#list == 0 or extra > 0) and 18 or 0))
        results:Show()
    end
    search:HookScript("OnEditFocusGained", ShowResults)
    search:SetScript("OnTextChanged", function(_, typed)
        if typed then ShowResults() end
    end)
    search:HookScript("OnEditFocusLost", function()
        if not results:IsMouseOver() then results:Hide() end
    end)
    Pick = function(name)
        results:Hide()
        search:SetText("")
        search:ClearFocus()
        if L:IsHidden("debuff") then
            window:Say("Debuffs is out of your layout. Put it back first.")
        else
            placing = name
        end
        window:Refresh()
    end
    -- A spot picked for the debuff: in the Debuffs row only.
    local function Place(key, spot)
        if key ~= "debuff" then
            window:Say("Debuffs go in the Debuffs row.")
            return window:Refresh()
        end
        local name = placing
        placing = nil
        Done(B:AddAt("debuff", name, spot or #ns.BarData("debuff").spells + 1))
    end
    -- Meanwhile a row's or tile's note says what a click does: an icon in the
    -- Debuffs row gives up its spot to the debuff, the rest of that row puts
    -- it at the end, and no other row takes it. icon: the one on the tile, if
    -- any; row: for the row itself rather than a tile.
    local function PlaceNote(key, icon, row)
        if key ~= "debuff" then return "Debuffs go in the Debuffs row." end
        if row then return "Click to put " .. placing .. " at the end, or click an icon to put it in that spot." end
        local entry = icon and ns.Spells:Find(icon)
        return "Click to put " .. placing .. " here" .. (icon and (", before " .. (entry and entry.name or icon)) or "") .. "."
    end
    page:HookScript("OnHide", function()
        placing = nil
        results:Hide()
    end)

    local rows = {}
    page.rows = rows
    local totemRow -- the Totems bar's, once stacked (TotemRow, below): not in rows
    local display -- the resource display, drawn between the rows
    local function Hovered(row)
        -- (the display's mouse area reaches past the bar: its reach, set in Refresh)
        local reach = row.reach
        local over = reach and row:IsMouseOver(reach[1], reach[2], reach[3], reach[4]) or row:IsMouseOver()
        return over or row.buttons:IsMouseOver() or selected == row.key
    end
    -- The buttons show while the row is hovered or chosen; beside the display
    -- they take the place of the row's name.
    local function ShowButtons(row)
        local on = Hovered(row)
        row.hover:SetShown(on)
        row.buttons:SetShown(on)
        if row.name then
            -- (A shared row's buttons sit above it, clear of its name.)
            local named = not (on and row.place ~= "stack" and not row.paired)
            row.name:SetShown(named)
            row.across:SetShown(named)
        end
    end
    -- A row's buttons (or the display's), each with a note of its own, so
    -- moving from the row onto them and back keeps a note up all the way.
    -- gap: room between the owner and its buttons, which the strip spans and
    -- takes the mouse over, with the owner's note, so crossing it keeps both
    -- the buttons and a note up.
    local function Buttons(owner, width, gap)
        local strip = CreateFrame("Frame", nil, owner)
        strip:SetSize(width + (gap or 0), 18)
        owner.buttons = strip
        if gap then
            strip:EnableMouse(true)
            strip:SetScript("OnEnter", function() ShowButtons(owner) end)
            strip:SetScript("OnLeave", function() ShowButtons(owner) end)
            window:Hint(strip, owner.hint)
        end
        return function(button, x, onClick, note)
            button:SetPoint("LEFT", (gap or 0) + x, 0)
            button:SetScript("OnClick", function()
                selected = owner.key
                onClick()
            end)
            button:HookScript("OnEnter", function() ShowButtons(owner) end)
            button:HookScript("OnLeave", function() ShowButtons(owner) end)
            window:Hint(button, note)
            return button
        end
    end

    -- Where a row sits: above or below the display, or beside it.
    local function RowPlace(key)
        local layout = ns.LayoutData()
        if layout.left == key then return "left" elseif layout.right == key then return "right" end
        for _, above in ipairs(L.List(layout, "above")) do
            if above == key then return "above" end
        end
        return "below"
    end
    local PLACES = { left = "to the left of the display", right = "to the right of the display",
        above = "above the display", below = "below the display" }
    local function InStack(place) return place == "above" or place == "below" end
    -- An arrow's note: which way, past the display or beside it when the row
    -- goes there, the row it swaps places with, and (rows keeping their
    -- width) how many would then fit across each.
    local function MoveNote(key, delta)
        local order, other = L:Rows(), nil
        for i, row in ipairs(order) do
            if row == key then other = order[i + delta] end
        end
        local name, way = L:Name(key), delta < 0 and "up" or "down"
        if not other then return name .. " is already at the " .. (delta < 0 and "top." or "bottom.") end
        -- The bar sharing its row.
        if L:Partner(key) == other then
            return "Move " .. name .. (delta < 0 and " left" or " right") .. ", swapping places with " .. L:Name(other) .. "."
                .. L:Widths(key, other, true)
        end
        -- The Totems bar's row and the cast bar's go past the display, never
        -- beside it (L:Hops).
        if L:Hops(key, other) then
            local lone = (key == ns.TOTEM_ROW or key == ns.CAST_ROW) and key or other
            return "Move " .. L:Name(lone) .. " " .. ((lone == key) == (delta < 0) and "up" or "down") .. " the stack, past the display."
        end
        local from, to = RowPlace(key), RowPlace(other)
        local how = from == to and " the stack"
            or InStack(from) and InStack(to) and " the stack, past the display"
            or (", " .. PLACES[to])
        return "Move " .. name .. " " .. way .. how .. ", swapping places with " .. L:Name(other) .. "."
            .. L:Widths(key, other, true)
    end
    -- Sharing a row: which bar it would join, or leave.
    local function PairNote(key)
        local can, other = L:CanPair(key)
        if not can then return other end
        if L:Partner(key) then return "Give " .. ns.BAR_NAMES[key] .. " and " .. L:Name(other) .. " a row each again." end
        return "Put " .. ns.BAR_NAMES[key] .. " on the same row as " .. L:Name(other) .. ", beside it."
    end
    -- - and +: one fewer or more across, and how many now.
    local function AcrossNote(key, delta)
        local across, limits, name = ns.BarData(key).perRow, ns.BAR_LIMITS.perRow, ns.BAR_NAMES[key]
        if delta > 0 and across >= limits[2] then return name .. " is at the most across, " .. across .. "." end
        if delta < 0 and across <= limits[1] then return name .. " is down to " .. across .. " across, the fewest." end
        return (delta > 0 and "One more icon across" or "One fewer icon across") .. " (" .. across .. " now)."
    end
    -- The row the display's arrow moves it past: the nearest one in the layout.
    local function DisplayNote(delta)
        local layout = ns.LayoutData()
        local list = L.List(layout, delta < 0 and "above" or "below") -- (your cast bar's row in it)
        local first, last, step = 1, #list, 1
        if delta < 0 then first, last, step = #list, 1, -1 end
        for i = first, last, step do
            if L.In(layout, list[i]) then
                -- (A bar sharing that row goes with it.)
                local partner, left = L:Partner(list[i])
                local names = L:Name(list[i])
                if partner then names = left and L:Name(partner) .. " and " .. names or names .. " and " .. L:Name(partner) end
                return "Move your resource display " .. (delta < 0 and "up" or "down") .. " the stack, past " .. names .. "."
            end
        end
        return "Your resource display is already at the " .. (delta < 0 and "top." or "bottom.")
    end

    -- A click on an icon: its own size, in a box beside it (SizeBox).
    local sizeBox = SizeBox(window)
    page.sizeBox = sizeBox

    -- An icon being dragged follows the cursor: onto another icon the two
    -- swap places (in its row or another), onto another row it moves there,
    -- onto the Totems bar's or the cast bar's it stays where it was (they
    -- take no spells), anywhere else it comes off its bar.
    local ghost = CreateFrame("Frame", nil, page)
    ghost:SetSize(24, 24)
    ghost:SetFrameLevel(page:GetFrameLevel() + 40)
    ghost.texture = ghost:CreateTexture(nil, "OVERLAY")
    ghost.texture:SetAllPoints()
    ghost.texture:SetAlpha(.8)
    ns.Style:Zoom(ghost.texture)
    ghost:Hide()
    page.ghost = ghost
    -- The icon it would swap with, or the row it would move to, outlined in
    -- the accent. Takes no mouse.
    local mark = CreateFrame("Frame", nil, box, "BackdropTemplate")
    mark:SetFrameLevel(box:GetFrameLevel() + 30)
    mark:EnableMouse(false)
    T:Flat(mark, { 0, 0, 0, 0 }, T.CONTROL_BORDER)
    T:Paint(function(accent) mark:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    mark:Hide()
    page.mark = mark
    local picked -- { from = bar, name = entry } while an icon is dragged
    local function Named(name)
        local entry = ns.Spells:Find(name)
        return entry and entry.name or name
    end
    -- Where a held icon would land: the row under the mouse, and the icon
    -- there when it's on one (an empty spot is just the row).
    local function Target()
        for key, row in pairs(rows) do
            if row:IsShown() then
                for _, tile in ipairs(row.tiles) do
                    if tile.name and tile:IsShown() and tile:IsMouseOver() then return key, tile end
                end
            end
        end
        for key, row in pairs(rows) do
            if row:IsShown() and row:IsMouseOver() then return key end
        end
        if totemRow and totemRow:IsShown() and totemRow:IsMouseOver() then return ns.TOTEM_ROW end
        local cast = page.castRow -- (made further down)
        if cast and cast:IsShown() and cast:IsMouseOver() then return ns.CAST_ROW end
    end
    -- While an icon is held: what it would swap with or move to outlined,
    -- the footer saying what letting go does, and the icon greyed where
    -- letting go takes it off or the swap would be refused (with why, and
    -- nothing outlined). Only when that changes.
    local said, marked
    local function Track()
        local held = picked
        if not held then
            said, marked = nil, nil
            mark:Hide()
            return window:DragNote(nil)
        end
        local target, onto = Target()
        local name, text, around, refused = Named(held.name), nil, nil, false
        if onto and onto.name ~= held.name then
            local can, why = B:CanTrade(held.bar, held.name, target, onto.name)
            if can then
                text, around = "Let go to swap " .. name .. " and " .. Named(onto.name) .. ".", onto
            else
                refused = true
                text = why and ("Can't swap: " .. why) or ("Can't swap " .. name .. " and " .. Named(onto.name) .. ".")
            end
        elseif target == held.bar then
            text = "Let go to leave " .. name .. " where it is."
        elseif target == ns.TOTEM_ROW or target == ns.CAST_ROW then
            refused, text = true, (target == ns.TOTEM_ROW and "The Totems bar" or "The " .. L:Name(target):lower())
                .. " takes no spells. Let go to leave " .. name .. " where it is."
        elseif target then
            text, around = "Let go to move " .. name .. " to " .. ns.BAR_NAMES[target] .. ".", rows[target].strip
        else
            text = "Let go to take " .. name .. " off " .. ns.BAR_NAMES[held.bar] .. "."
        end
        ghost.texture:SetDesaturated(target == nil or refused)
        if text == said and around == marked then return end
        said, marked = text, around
        mark:SetShown(around ~= nil)
        if around then
            mark:ClearAllPoints()
            mark:SetPoint("TOPLEFT", around, "TOPLEFT", -3, 3)
            mark:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", 3, -3)
        end
        window:DragNote(text)
    end
    ghost:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local scale = self:GetEffectiveScale() -- (its own: the window's Window size included)
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
        Track()
    end)
    local function DropPicked()
        ghost:Hide()
        local from = picked
        picked = nil
        Track()
        -- Dropped after the window closed (Escape, say): it stays where it was.
        if not (from and page:IsVisible()) then return end
        local target, onto = Target()
        if onto and onto.name ~= from.name then
            -- Onto another icon: the two swap places, on one bar or two.
            Done(B:Trade(from.bar, from.name, target, onto.name))
        elseif target == from.bar or target == ns.TOTEM_ROW or target == ns.CAST_ROW then
            window:Refresh()
        elseif target then
            Done(B:Transfer(from.bar, target, from.name))
        else
            Done(B:TakeOff(from.bar, from.name))
        end
    end
    -- The window closing mid-drag drops nothing, and no icon is left on the
    -- cursor for next time. An icon's size box goes too.
    page:HookScript("OnHide", function()
        picked = nil
        ghost:Hide()
        Track()
        sizeBox:Close()
    end)

    -- A tile's key, when it has one to show (worked out as it's drawn). Text
    -- only, so bindings changing in a fight can update it too.
    local function ShowKey(tile)
        ns.Style:SetKey(tile.key, tile.keyed and B:KeyFor(tile.name) or nil)
    end

    local function Tile(row, i)
        local tile = row.tiles[i]
        if tile then return tile end
        tile = CreateFrame("Button", nil, row.strip)
        tile:SetSize(10, 10)
        tile.texture = tile:CreateTexture(nil, "ARTWORK")
        tile.texture:SetAllPoints()
        -- The Look page's border and shadow round it, and its key: textures
        -- and text on the tile itself, so the tile keeps the mouse.
        tile.decor = ns.Style:Decor(tile, tile)
        tile.key = ns.Style:KeyText(tile)
        tile.shape = ns.Style:ShapeKit(tile, tile.texture) -- square, or like your icons drawn like Blizzard's
        tile:RegisterForDrag("LeftButton")
        tile:SetScript("OnDragStart", function(self)
            -- Nothing is still held from a drag that never landed, and no
            -- icon's size box stays up.
            picked = nil
            ghost:Hide()
            Track()
            sizeBox:Close()
            if not self.name then return end
            picked = { bar = row.key, name = self.name }
            ghost.texture:SetTexture(self.texture:GetTexture())
            ghost.texture:SetDesaturated(false)
            ghost:Show()
            -- Picked up: its spot is empty until it lands somewhere.
            ns.Style:Shape(self.shape, nil, true)
            T:Fill(self.texture, T.CONTROL_BORDER)
            ns.Style:ShowDecor(self.decor, false, false)
            self.keyed = false
            ShowKey(self)
        end)
        tile:SetScript("OnDragStop", function()
            DropPicked()
        end)
        -- A spell from your spellbook dropped here joins the row's bar; a
        -- debuff found by the search goes in this spot.
        tile:SetScript("OnReceiveDrag", function() B:Dropped(row.key) end)
        tile.drop = row.key -- held over it, the footer says what dropping does
        -- Otherwise a click keeps the row's buttons up, and on an icon opens
        -- its size box (or closes it, clicked again).
        tile:SetScript("OnClick", function(self)
            if placing then return Place(row.key, self.name and B:Index(row.key, self.name)) end
            if B:Dropped(row.key) then return end
            selected = row.key
            window:Refresh()
            if self.name then sizeBox:Toggle(row, self) end
        end)
        tile:SetScript("OnEnter", function() ShowButtons(row) end)
        tile:SetScript("OnLeave", function() ShowButtons(row) end)
        window:Hint(tile, function(self)
            if placing then return PlaceNote(row.key, self.name) end
            local entry = self.name and ns.Spells:Find(self.name)
            return entry and (entry.name .. ". Click to change its size. Drag it onto another icon to swap them, to another row,"
                .. " or off to remove it.") or HINT
        end)
        row.tiles[i] = tile
        return tile
    end

    local function Row(key)
        if rows[key] then return rows[key] end
        local row = CreateFrame("Button", nil, box)
        row:SetSize(boxWidth, 20) -- sized again on every refresh
        row.key = key
        row.hover = row:CreateTexture(nil, "BACKGROUND")
        row.hover:SetAllPoints()
        row.hover:SetColorTexture(1, 1, 1, .05)
        row.strip = CreateFrame("Frame", nil, row)
        row.strip:SetSize(10, 10)
        row.strip:EnableMouse(false)
        row.tiles = {}
        -- The Look page's border and shadow round a whole bar go round the
        -- icons: an empty region spanning them, which takes no mouse.
        row.span = row.strip:CreateTexture(nil, "BACKGROUND")
        row.span:SetAllPoints(row.strip) -- placed round the icons on every refresh
        row.decor = ns.Style:Decor(row.strip, row.span)
        row.name = T:Text(row, "GameFontHighlightSmall")
        row.name:SetText(ns.BAR_NAMES[key])
        row.across = T:Text(row, "GameFontHighlightSmall", T.MUTED)
        row.more = T:Text(row, "GameFontHighlightSmall", T.MUTED)
        -- Outlines the Debuffs row while a found debuff waits for its spot.
        row.target = CreateFrame("Frame", nil, row, "BackdropTemplate")
        row.target:SetPoint("TOPLEFT", row.strip, "TOPLEFT", -3, 3)
        row.target:SetPoint("BOTTOMRIGHT", row.strip, "BOTTOMRIGHT", 3, -3)
        T:Flat(row.target, { 0, 0, 0, 0 }, T.CONTROL_BORDER)
        T:Paint(function(accent) row.target:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
        row.target:EnableMouse(false)
        row.target:Hide()
        local Button = Buttons(row, 128)
        row.fewer = Button(T:Square(row.buttons, "-", true), 0, function()
            Done(L:SetAcross(key, ns.BarData(key).perRow - 1))
        end, function() return AcrossNote(key, -1) end)
        row.wider = Button(T:Square(row.buttons, "+", true), 22, function()
            Done(L:SetAcross(key, ns.BarData(key).perRow + 1))
        end, function() return AcrossNote(key, 1) end)
        row.up = Button(Arrow(row.buttons, true), 44, function() Done(L:Swap(key, -1)) end,
            function() return MoveNote(key, -1) end)
        row.down = Button(Arrow(row.buttons, false), 66, function() Done(L:Swap(key, 1)) end,
            function() return MoveNote(key, 1) end)
        row.pair = Button(PairButton(row.buttons), 88, function() Done(L:Pair(key)) end, function() return PairNote(key) end)
        -- Taking a bar out asks first.
        row.out = Button(T:Square(row.buttons, "x", true), 110, function()
            window:Ask("Take " .. ns.BAR_NAMES[key] .. " out of your layout?",
                "It won't show until you put it back. Its spells stay.", "Take out",
                function() Done(L:TakeOut(key)) end)
        end, "Take " .. ns.BAR_NAMES[key] .. " out of your layout. It asks first, and its spells stay.")
        row:SetScript("OnEnter", function(self) ShowButtons(self) end)
        row:SetScript("OnLeave", function(self) ShowButtons(self) end)
        window:Hint(row, function() return placing and PlaceNote(key, nil, true) or HINT end)
        -- A spell dropped on a row joins that bar; a found debuff goes at the
        -- end of it; a click without either keeps the row's buttons up.
        row:SetScript("OnReceiveDrag", function(self) B:Dropped(self.key) end)
        row.drop = key -- held over it, the footer says what dropping does
        row:SetScript("OnClick", function(self)
            if placing then return Place(self.key) end
            if B:Dropped(self.key) then return end
            selected = self.key
            window:Refresh()
        end)
        rows[key] = row
        return row
    end

    -- The Totems bar's row (Stack it with my bars, on its page): its four
    -- spots as its own icons, with the arrows. No - or +: its icons across
    -- are set on its page, as is taking it out. Not one of your bars, so it's
    -- kept apart from rows: nothing dropped on it goes on it.
    local function TotemRow()
        if totemRow then return totemRow end
        local key = ns.TOTEM_ROW
        local row = CreateFrame("Button", nil, box)
        row:SetSize(boxWidth, 20) -- sized again on every refresh
        row.key = key
        row.hover = row:CreateTexture(nil, "BACKGROUND")
        row.hover:SetAllPoints()
        row.hover:SetColorTexture(1, 1, 1, .05)
        row.strip = CreateFrame("Frame", nil, row)
        row.strip:SetSize(10, 10)
        row.strip:EnableMouse(false)
        row.tiles = {}
        row.name = T:Text(row, "GameFontHighlightSmall")
        row.name:SetText(L:Name(key))
        row.across = T:Text(row, "GameFontHighlightSmall", T.MUTED)
        row.more = T:Text(row, "GameFontHighlightSmall", T.MUTED)
        local Button = Buttons(row, 40)
        row.up = Button(Arrow(row.buttons, true), 0, function() Done(L:Swap(key, -1)) end,
            function() return MoveNote(key, -1) end)
        row.down = Button(Arrow(row.buttons, false), 22, function() Done(L:Swap(key, 1)) end,
            function() return MoveNote(key, 1) end)
        row:SetScript("OnEnter", function(self) ShowButtons(self) end)
        row:SetScript("OnLeave", function(self) ShowButtons(self) end)
        -- A found debuff waiting for its spot: not here (Place says where).
        row:SetScript("OnClick", function(self)
            if placing then return Place(self.key) end
            selected = self.key
            window:Refresh()
        end)
        window:Hint(row, function()
            if placing then return PlaceNote(key, nil, true) end
            return "Your Totems bar. The arrows move its row. Its other options are on the Totems page."
        end)
        totemRow, page.totemRow = row, row
        return row
    end

    -- The display, with arrows to move it up or down the stack.
    display = CreateFrame("Button", nil, box)
    display:SetSize(100, 14)
    display.key = "display"
    display.hover = display:CreateTexture(nil, "BACKGROUND")
    display.hover:SetPoint("TOPLEFT", -3, 3)
    display.hover:SetPoint("BOTTOMRIGHT", 3, -3)
    display.hover:SetColorTexture(1, 1, 1, .05)
    display.health = display:CreateTexture(nil, "ARTWORK")
    display.health:SetPoint("TOPLEFT")
    display.health:SetPoint("TOPRIGHT")
    display.health:SetHeight(8)
    display.power = display:CreateTexture(nil, "ARTWORK")
    display.power:SetPoint("BOTTOMLEFT")
    display.power:SetPoint("BOTTOMRIGHT")
    display.power:SetHeight(5)
    display:SetScript("OnEnter", function(self) ShowButtons(self) end)
    display:SetScript("OnLeave", function(self) ShowButtons(self) end)
    display:SetScript("OnClick", function(self)
        selected = self.key
        window:Refresh()
    end)
    window:Hint(display, "Your Personal Resource Display. The arrows move it up or down the stack. Move it on screen in Edit Mode.")
    -- Its arrows 8 to its right, the strip under them reaching back to it.
    local Button = Buttons(display, 40, 8)
    display.buttons:SetPoint("LEFT", display, "RIGHT", 0, 0)
    display.up = Button(Arrow(display.buttons, true), 0, function() Done(L:MoveDisplay(-1)) end,
        function() return DisplayNote(-1) end)
    display.down = Button(Arrow(display.buttons, false), 22, function() Done(L:MoveDisplay(1)) end,
        function() return DisplayNote(1) end)
    page.display = display
    -- Your cast bar's row while it has one (Layout.lua): a strip in its
    -- colour, with arrows like the Totems bar's row. Right against the
    -- display it hangs off it, its Gap from it; further out it's a row of its
    -- own, its name on the left. Moved out of a fight (L:Swap).
    local CAST = ns.CAST_ROW
    local castRow = CreateFrame("Button", nil, box)
    castRow:SetSize(100, 10) -- placed and sized on every refresh
    castRow.key = CAST
    castRow.hover = castRow:CreateTexture(nil, "BACKGROUND")
    castRow.hover:SetPoint("TOPLEFT", -3, 3)
    castRow.hover:SetPoint("BOTTOMRIGHT", 3, -3)
    castRow.hover:SetColorTexture(1, 1, 1, .05)
    castRow.name = T:Text(castRow, "GameFontHighlightSmall")
    castRow.name:SetPoint("LEFT", 10, 0)
    castRow.across = T:Text(castRow, "GameFontHighlightSmall", T.MUTED) -- (nothing across: left empty)
    castRow.across:SetPoint("LEFT", castRow.name, "RIGHT", 5, 0)
    castRow:SetScript("OnEnter", function(self) ShowButtons(self) end)
    castRow:SetScript("OnLeave", function(self) ShowButtons(self) end)
    castRow:SetScript("OnClick", function(self)
        selected = self.key
        window:Refresh()
    end)
    window:Hint(castRow, function()
        return "Your " .. L:Name(CAST):lower() .. ". The arrows move it up or down among your rows, past the display too."
            .. " The Cast bar page has the rest."
    end)
    do
        local Arrows = Buttons(castRow, 40, 8)
        castRow.up = Arrows(Arrow(castRow.buttons, true), 0, function() Done(L:Swap(CAST, -1)) end,
            function() return MoveNote(CAST, -1) end)
        castRow.down = Arrows(Arrow(castRow.buttons, false), 22, function() Done(L:Swap(CAST, 1)) end,
            function() return MoveNote(CAST, 1) end)
    end
    castRow:Hide()
    page.castRow = castRow
    local castStrip = castRow:CreateTexture(nil, "ARTWORK")
    castStrip:Hide()
    page.castStrip = castStrip

    -- What's on a bar for you, in order: joined buff entries count once, and
    -- another class's (in a shared profile) not at all.
    local function Entries(key)
        if not ns.AURA_BARS[key] then return (B:Mine(key)) end
        local list = {}
        for _, unit in ipairs(B:Units(key)) do
            for _, name in ipairs(unit) do
                if ns.Spells:ForMe(name, key) then
                    list[#list + 1] = name
                    break
                end
            end
        end
        return list
    end

    -- A row's tiles: your icons, then empty spots up to how many fit across.
    -- With Live preview on, your icons get the border and shadow from the Look
    -- page and their keys, as on your bars: keys on the Cooldowns and Utility
    -- rows only, and only on tiles big enough to read them. Empty spots stay
    -- plain.
    -- (high: the tiles' height, as your icons' Icon height; their art cropped
    -- to it, and their keys sized by the shorter side, face.)
    local function Fill(row, size, fromRight, high)
        local data, entries = ns.BarData(row.key), Entries(row.key)
        high = high or size
        local face = math.min(size, high)
        local live = ns.Get("layoutPreview")
        local border, shadow = ns.Style:DecorFor("icon", true)
        local keys = live and not ns.AURA_BARS[row.key] and ns.Style:KeyReadable(face)
        for i = 1, data.perRow do
            local tile = Tile(row, i)
            tile:SetSize(size, high)
            tile:ClearAllPoints()
            local offset = (i - 1) * (size + TILE_GAP)
            if fromRight then
                tile:SetPoint("TOPRIGHT", row.strip, "TOPRIGHT", -offset, 0)
            else
                tile:SetPoint("TOPLEFT", row.strip, "TOPLEFT", offset, 0)
            end
            local name = entries[i]
            tile.name = name
            -- Drawn like your icons (square, or like Blizzard's: Icon
            -- details' Icons) where drawn in your look and big enough to
            -- read, as keys are; square otherwise, and while empty.
            ns.Style:Shape(tile.shape, size, not (live and name ~= nil and ns.Style:KeyReadable(face)), high / size)
            if name then
                -- A spell you haven't learned yet: its own icon, greyed.
                tile.texture:SetTexture(ns.Spells:Icon(name))
                tile.texture:SetDesaturated(ns.Spells:Find(name) == nil)
                ns.Style:Crop(tile.shape)
            else
                tile.texture:SetDesaturated(false)
                T:Fill(tile.texture, T.CONTROL_BORDER)
            end
            local filled = live and name ~= nil
            ns.Style:ShowDecor(tile.decor, filled and border, filled and shadow)
            -- The same calls as your bars' icons, the tile as the icon.
            tile.keyed = keys and name ~= nil
            ns.Style:KeyLook(tile.key, tile, face, ns.Style:CountdownSize(face))
            ShowKey(tile)
            tile:Show()
        end
        for i = data.perRow + 1, #row.tiles do row.tiles[i]:Hide() end
        row.strip:SetSize(data.perRow * size + (data.perRow - 1) * TILE_GAP, high)
        -- Round the whole bar: your icons in this row, not the empty spots.
        local count = math.min(#entries, data.perRow)
        local boxed = live and count > 0
        if boxed then
            local first, last = row.tiles[1], row.tiles[count]
            if fromRight then first, last = last, first end
            row.span:ClearAllPoints()
            row.span:SetPoint("TOPLEFT", first, "TOPLEFT")
            row.span:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT")
        end
        local barBorder, barShadow = B:BarDecorFor(row.key)
        ns.Style:ShowDecor(row.decor, boxed and barBorder, boxed and barShadow)
        row.more:SetText(#entries > data.perRow and ("+" .. (#entries - data.perRow)) or "")
        row.across:SetText(data.perRow .. " across")
        row.fewer:SetUsable(data.perRow > ns.BAR_LIMITS.perRow[1])
        row.wider:SetUsable(data.perRow < ns.BAR_LIMITS.perRow[2])
        row.up:SetUsable(L:CanSwap(row.key, -1))
        row.down:SetUsable(L:CanSwap(row.key, 1))
        row.pair:SetUsable((L:CanPair(row.key)))
    end

    -- The Totems row's tiles: each element's art in the order picked, as many
    -- across as its page says, then the next line. (size, high: a tile's
    -- width and height.)
    local function FillTotems(row, size, high)
        local M = ns.Totems
        local data, order = M:Data(), M:Order()
        local across = math.min(data.perRow, #order)
        for i, letter in ipairs(order) do
            local tile = row.tiles[i]
            if not tile then
                tile = row.strip:CreateTexture(nil, "ARTWORK")
                ns.Style:Zoom(tile)
                row.tiles[i] = tile
            end
            tile:SetTexture(M:Art(letter))
            tile:SetSize(size, high)
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", row.strip, "TOPLEFT", (i - 1) % across * (size + TILE_GAP),
                -math.floor((i - 1) / across) * (high + TILE_GAP))
        end
        local lines = math.ceil(#order / across)
        row.strip:SetSize(across * size + (across - 1) * TILE_GAP, lines * high + (lines - 1) * TILE_GAP)
        row.across:SetText(across .. " across")
        row.up:SetUsable(L:CanSwap(row.key, -1))
        row.down:SetUsable(L:CanSwap(row.key, 1))
    end

    -- A row across the middle, its name on the left and buttons on the right.
    -- (high: its tiles' height, Icon height; tall: the row's, its lines of
    -- them, for the Totems bar's.)
    local function Stacked(row, y, tile, high, tall)
        row.place, row.paired = "stack", nil
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -y)
        row:SetSize(boxWidth, tall or high)
        row.strip:ClearAllPoints()
        row.strip:SetPoint("CENTER")
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", 10, 0)
        row.across:ClearAllPoints()
        row.across:SetPoint("LEFT", row.name, "RIGHT", 5, 0)
        row.buttons:ClearAllPoints()
        row.buttons:SetPoint("RIGHT", -8, 0)
        row.more:ClearAllPoints()
        row.more:SetPoint("LEFT", row.strip, "RIGHT", 6, 0)
        if row.key == ns.TOTEM_ROW then FillTotems(row, tile, high) else Fill(row, tile, false, high) end
    end

    -- A row beside the display, or beside the bar it shares a row with: tiles
    -- against it, name and buttons outside. paired: sharing a row with
    -- another bar, where there's little room outside its tiles, so its
    -- buttons sit just above the row instead, clear of its "+2" and its name
    -- (Squirt, 3 Dec 2026: the buttons hid Buffs' count beside Utility).
    local function Beside(row, side, y, tile, lineHeight, rowWidth, high, paired)
        row.place, row.paired = side, paired or nil
        row:ClearAllPoints()
        row:SetSize(rowWidth, lineHeight)
        row.strip:ClearAllPoints()
        row.name:ClearAllPoints()
        row.across:ClearAllPoints()
        row.buttons:ClearAllPoints()
        row.more:ClearAllPoints()
        if side == "left" then
            row:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -y)
            row.strip:SetPoint("RIGHT")
            row.name:SetPoint("LEFT", 10, 0)
            row.across:SetPoint("LEFT", row.name, "RIGHT", 5, 0)
            if paired then
                row.buttons:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 8, 0)
            else
                row.buttons:SetPoint("LEFT", 8, 0)
            end
            row.more:SetPoint("RIGHT", row.strip, "LEFT", -6, 0)
        else
            row:SetPoint("TOPRIGHT", box, "TOPRIGHT", -8, -y)
            row.strip:SetPoint("LEFT")
            row.across:SetPoint("RIGHT", -10, 0)
            row.name:SetPoint("RIGHT", row.across, "LEFT", -5, 0)
            if paired then
                row.buttons:SetPoint("BOTTOMRIGHT", row, "TOPRIGHT", -8, 0)
            else
                row.buttons:SetPoint("RIGHT", -8, 0)
            end
            row.more:SetPoint("LEFT", row.strip, "RIGHT", 6, 0)
        end
        Fill(row, tile, side == "left", high)
    end

    local function Draw()
        local layout = ns.LayoutData()
        -- Only the bars in the layout are drawn; taken-out ones get a button.
        -- (An extra bar you don't have now isn't drawn at all.)
        -- Each line is one bar, or two sharing a row.
        local function In(key) return L.In(layout, key) end
        local above, below, sides = L.Lines(layout, "above"), L.Lines(layout, "below"), {}
        for _, side in ipairs({ "left", "right" }) do if In(layout[side]) then sides[side] = layout[side] end end
        -- Your cast bar's row: the nearest line on its side is right against
        -- the display, drawn hanging off it (its Gap from it, as on screen);
        -- anywhere else it's a line of its own.
        local castRoom = In(CAST) and ns.CastBar:Room() or nil
        local castOver = castRoom ~= nil and #above > 0 and above[#above][1] == CAST
        local castUnder = castRoom ~= nil and #below > 0 and below[1][1] == CAST
        if castOver then table.remove(above) end
        if castUnder then table.remove(below, 1) end
        local castNear = castOver or castUnder
        -- The Totems bar's row goes by its own choices: its four spots, as
        -- many across as its page says, in lines.
        local totems = ns.Totems and ns.Totems:Data()
        local function Data(key) return key == ns.TOTEM_ROW and totems or ns.BarData(key) end
        local function Across(key) return key == ns.TOTEM_ROW and math.min(totems.perRow, totems.count) or Data(key).perRow end
        local function Lines(key) return key == ns.TOTEM_ROW and math.ceil(totems.count / Across(key)) or 1 end
        -- Each bar's icons at their size on screen (All bars included).
        local function Size(key) return ns.IconSize(Data(key)) end
        -- And how tall (Icon height): the rows as tall as the bars' icons.
        local function High(key) return ns.IconHeight(Data(key), Size(key)) end
        local function Real(key) return Across(key) * Size(key) + (Across(key) - 1) * Data(key).spacing end
        -- A row's lines of icons, all of them: one, but for the Totems bar's;
        -- the cast bar's room for its row.
        local function Tall(key)
            if key == CAST then return castRoom end
            return Lines(key) * High(key) + (Lines(key) - 1) * Data(key).spacing
        end
        -- A line's bars together (the cast bar's goes by the display's width).
        local between = L.Between(layout)
        local function Wide(line)
            if line[1] == CAST then return 0 end
            return Real(line[1]) + (line[2] and between + Real(line[2]) or 0)
        end
        local function Most(line, of) return line[2] and math.max(of(line[1]), of(line[2])) or of(line[1]) end
        -- The display: as wide as the row it's to match, or
        -- your own width, so it's right before the game has resized it;
        -- otherwise as it is now.
        local displayReal = ns.Get("prdMatch") and L:RowsWidth() or ns.Get("prdOwnWidth") and ns.Get("prdWidth") or nil
        if not displayReal then
            local shown = L:Display()
            displayReal = shown and shown.width or 200
        end
        local shown = L:Display()
        local displayTall = shown and shown.height or 20
        -- One scale for everything, so the rows keep their proportions and
        -- sit together as they will on screen, with your row spacing. It
        -- fits across the box, and down it too, for big icons.
        local widest, middle = displayReal, displayReal
        for _, list in ipairs({ above, below }) do
            for _, row in ipairs(list) do widest = math.max(widest, Wide(row)) end
        end
        -- (A cast bar of your own width wider still: room for its name and arrows too.)
        if castRoom and ns.Get("castOwnWidth") then widest = math.max(widest, ns.Get("castWidth")) end
        for _, key in pairs(sides) do middle = middle + layout.gap + Real(key) end
        local line = displayTall
        for _, key in pairs(sides) do line = math.max(line, High(key)) end
        -- (The cast bar right against the display hangs off it, its Gap from
        -- it: Cast bar page, 4, or 0 for none.)
        local tall = math.max(line, (line + displayTall) / 2 + (castNear and ns.Get("castGap") + castRoom or 0))
        for _, list in ipairs({ above, below }) do
            for _, row in ipairs(list) do tall = tall + Most(row, Tall) + layout.gap end
        end
        local scale = math.min(SCALE, (boxWidth - 2 * EDGE) / math.max(1, widest, middle),
            (boxHeight - 2 * CLEAR) / math.max(1, tall))
        local function Tile(key) return math.max(6, math.floor(Size(key) * scale)) end
        local function TileHigh(key) return math.max(6, math.floor(High(key) * scale)) end
        local castHeight = castRoom and math.max(3, math.floor(castRoom * scale + .5)) or 0
        -- (and a row's, every line of its tiles; the cast bar's strip)
        local function RowHigh(key)
            if key == CAST then return castHeight end
            return Lines(key) * TileHigh(key) + (Lines(key) - 1) * TILE_GAP
        end
        local gap = math.floor(layout.gap * scale + .5)
        local displayWidth = math.floor(displayReal * scale)
        local displayHeight = math.max(6, math.floor(displayTall * scale + .5))
        local sideTile = 0
        for _, key in pairs(sides) do sideTile = math.max(sideTile, TileHigh(key)) end
        local lineHeight = math.max(displayHeight, sideTile)
        local castGap = castNear and ns.Get("castGap") > 0 and math.max(1, math.floor(ns.Get("castGap") * scale + .5)) or 0
        local lineBottom = math.max(lineHeight, (lineHeight + displayHeight) / 2 + (castNear and castGap + castHeight or 0))
        local total = lineBottom
        for _, list in ipairs({ above, below }) do
            for _, row in ipairs(list) do total = total + Most(row, RowHigh) + gap end
        end
        for _, row in pairs(rows) do row:Hide() end
        if totemRow then totemRow:Hide() end
        castRow:Hide()
        -- The cast bar's row, its strip's top at `top`: across the box with
        -- its name, like a bar's (wide), or just round its strip with its
        -- arrows beside it, as the display has them, while bars sit beside
        -- the display on its line.
        local castWide = math.max(20, ns.Get("castOwnWidth") and math.min(boxWidth, math.floor(ns.Get("castWidth") * scale)) or displayWidth)
        local function PlaceCast(top, wide)
            castRow:ClearAllPoints()
            castRow.buttons:ClearAllPoints()
            if wide then
                castRow:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -top)
                castRow:SetSize(boxWidth, castHeight)
                castRow.buttons:SetPoint("RIGHT", -8, 0)
            else
                castRow:SetPoint("TOPLEFT", box, "TOPLEFT", 8 + math.floor((boxWidth - castWide) / 2), -top)
                castRow:SetSize(castWide, castHeight)
                castRow.buttons:SetPoint("LEFT", castRow, "RIGHT", 0, 0)
            end
            castRow.place = wide and "stack" or "beside"
            castRow.name:SetText(wide and L:Name(CAST) or "")
            castRow.up:SetUsable(L:CanSwap(CAST, -1))
            castRow.down:SetUsable(L:CanSwap(CAST, 1))
            castRow:Show()
        end
        local function Draws(row)
            row:Show()
            -- The Debuffs row, outlined while a found debuff waits for its spot.
            row.target:SetShown(placing ~= nil and row.key == "debuff")
            return row
        end
        -- A row above or below the display: a bar's, or the Totems bar's.
        local function Drawn(key)
            if key ~= ns.TOTEM_ROW then return Draws(Row(key)) end
            TotemRow():Show()
            return totemRow
        end
        -- A line of the stack: one row across the middle, or two sharing it,
        -- each against the room between them, the pair in the middle, and
        -- level at the edge nearest the display (up: its foot). How tall it is.
        local function Strip(key) return Across(key) * Tile(key) + (Across(key) - 1) * TILE_GAP end
        local function DrawLine(line, at, up)
            if line[1] == CAST then
                PlaceCast(at, true)
                return castHeight
            end
            local high = Most(line, RowHigh)
            if not line[2] then
                Stacked(Drawn(line[1]), at, Tile(line[1]), TileHigh(line[1]), RowHigh(line[1]))
                return high
            end
            local space = math.max(TILE_GAP, math.floor(between * scale + .5))
            local edge = (boxWidth - Strip(line[1]) - space - Strip(line[2])) / 2
            for i, side in ipairs({ "left", "right" }) do
                local key = line[i]
                local own = TileHigh(key)
                Beside(Draws(Row(key)), side, at + (up and high - own or 0), Tile(key), own, edge + Strip(key), own, true)
            end
            return high
        end
        local y = math.max(CLEAR, math.floor((boxHeight - total) / 2))
        for _, row in ipairs(above) do y = y + DrawLine(row, y, true) + gap end
        -- The cast bar right over the display takes the same room at the top
        -- of its line as it otherwise does at the bottom.
        local lineStart = y
        local lineTop = y + (castOver and lineBottom - lineHeight or 0)
        local displayTop = lineTop + (lineHeight - displayHeight) / 2
        display:ClearAllPoints()
        display:SetPoint("TOP", box, "TOP", 0, -displayTop)
        display:SetSize(math.max(20, displayWidth), displayHeight)
        -- Its mouse area reaches into the free room round it, so its arrows
        -- show without finding the thin bar itself (a player's report): up
        -- to 6 above and below, short of any row there, and across the box
        -- while nothing sits beside it.
        local up = #above > 0 and displayTop - (lineStart - gap) or displayTop
        local down = #below > 0 and lineStart + lineBottom + gap - (displayTop + displayHeight) or 6
        -- (Short of the cast bar's row hanging off it, which has arrows of its own.)
        if castOver then up = castGap end
        if castUnder then down = castGap end
        up, down = math.max(0, math.min(6, math.floor(up))), math.max(0, math.min(6, math.floor(down)))
        local across = next(sides) == nil and math.max(0, math.floor((boxWidth - math.max(20, displayWidth)) / 2)) or 0
        display:SetHitRectInsets(-across, -across, -up, -down)
        display.reach = { up, -down, -across, across }
        display.health:SetHeight(math.max(2, math.ceil(displayHeight * .6)))
        display.power:SetHeight(math.max(2, displayHeight - math.ceil(displayHeight * .6) - 1))
        -- Switched off, it's drawn faintly where it would be.
        display:SetAlpha(L:DisplayOff() and .3 or 1)
        for side, key in pairs(sides) do
            Beside(Draws(Row(key)), side, lineTop, Tile(key), lineHeight, (boxWidth - displayWidth) / 2 - gap, TileHigh(key))
        end
        castStrip:SetShown(castRoom ~= nil)
        if castRoom then
            castStrip:ClearAllPoints()
            if castOver then
                castStrip:SetPoint("BOTTOM", display, "TOP", 0, castGap)
                PlaceCast(displayTop - castGap - castHeight, next(sides) == nil)
            elseif castUnder then
                castStrip:SetPoint("TOP", display, "BOTTOM", 0, -castGap)
                PlaceCast(displayTop + displayHeight + castGap, next(sides) == nil)
            else
                castStrip:SetPoint("CENTER", castRow, "CENTER")
            end
            castStrip:SetSize(castWide, castHeight)
            T:Fill(castStrip, ns.CastBar:Colour())
        end
        y = y + lineBottom + gap
        for _, row in ipairs(below) do y = y + DrawLine(row, y) + gap end
        local health, power = ns.ColourKey("prdHealth"), ns.ColourKey("prdPower")
        T:Fill(display.health, health ~= "default" and ns.Style:BarColour(health) or HEALTH)
        T:Fill(display.power, power ~= "default" and ns.Style:BarColour(power) or POWER)
        display.up:SetUsable(L:CanMoveDisplay(-1))
        display.down:SetUsable(L:CanMoveDisplay(1))
        for _, row in pairs(rows) do ShowButtons(row) end
        if totemRow then ShowButtons(totemRow) end
        ShowButtons(castRow)
        ShowButtons(display)
        -- Put back: a button for each bar taken out.
        local x, line, any = OUT_LEFT, 9, false
        for _, key in ipairs(ns.ALL_BAR_KEYS) do
            local button, out = outButtons[key], layout.hidden[key] == true and ns.HasBar(key)
            button:SetShown(out)
            if out then
                if x + 84 > OUT_RIGHT then x, line = OUT_LEFT, line + 22 end
                button:ClearAllPoints()
                button:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", x, line)
                x, any = x + 90, true
            end
        end
        outLabel:SetShown(any)
        -- While a found debuff waits for its spot, the box says so.
        drag:SetText(placing and ("Click a spot in the Debuffs row for " .. placing .. ".") or DRAG)
        search:SetShown(placing == nil and not ns.RETAIL)
        mine:SetShown(placing == nil)
        cancel:SetShown(placing ~= nil)
        -- An icon's size box, while its tile still holds it (and no debuff
        -- waits for its spot).
        sizeBox:Sync(placing == nil)
    end

    -- Below the box: the display, the size of all your bars, and the space
    -- between rows and icons.
    local function Tick(label, y, note, onClick, x)
        local check = T:Check(page, label, onClick)
        check:SetPoint("BOTTOMLEFT", x or 16, y)
        window:Hint(check, note)
        return check
    end
    -- Its note: a rogue's or a druid's combo points, while ticked, stay in its spot (Resource.lua).
    local function ShownNote()
        local _, class = UnitClass("player")
        local combo = ns.Get("prdCombo") and (class == "ROGUE" or class == "DRUID")
        return "Blizzard's display, as in Options > Combat. Off, your rows close up"
            .. (combo and " and combo points stay put" or "") .. "."
    end
    local shown = Tick("Show the Personal Resource Display", 36,
        ShownNote, function(self)
            local on, why
            if self:GetChecked() then on, why = ns.TurnOn("nameplateShowSelf") else on, why = ns.TurnOff("nameplateShowSelf") end
            if not on then
                window:Say(why or "It couldn't be changed here: Options > Combat > Personal Resource Display.")
            else
                window:Say("Your Personal Resource Display is " .. (self:GetChecked() and "on" or "off")
                    .. ". Reload to finish (Look page, or /reload).")
            end
            L:Stack()
            window:Refresh()
        end)
    page.shown = shown
    -- When its health and power bars show (a player's idea, 17 Dec 2026), in
    -- a pop-up (ComboSetUp.lua ns.DisplayShowSetUp) over the button.
    page.showWhen = T:Button(page, "Show when", 74, 18)
    page.showWhen:SetPoint("LEFT", shown, "RIGHT", 8, 0)
    page.showWhen:SetScript("OnClick", function(self)
        window.displayShow = window.displayShow or (ns.DisplayShowSetUp and ns.DisplayShowSetUp(window))
        if window.displayShow then window.displayShow:Toggle(self) end
    end)
    window:Hint(page.showWhen, "The health bar, and on its own the power bar, can show only under (or over) a percent.")
    local match = Tick("Match the display to my rows", 14,
        "While your bars are stacked, the display is as wide as your widest row, or the row you pick beside this."
            .. " Off, it keeps Edit Mode's Bar Width, or your own width above.",
        function(self)
            ns.Set("prdMatch", self:GetChecked())
            if L:Active() then L:Stack() elseif ns.Resource then ns.Resource:Match() end
            window:Refresh()
        end)
    page.match = match
    -- Which row (a player's idea), beside it while it's ticked: each click
    -- the next, your widest first, then each row from the top.
    page.matchRow = T:Button(page, "", 84, 18)
    page.matchRow:SetPoint("LEFT", match, "RIGHT", 8, 0)
    page.matchRow:SetScript("OnClick", function()
        L:NextMatchRow()
        if L:Active() then L:Stack() end
        if InCombatLockdown() then window:Say("The display's width changes once the fight ends.") end
        window:Refresh()
    end)
    window:Hint(page.matchRow, function()
        local row = L:MatchRow()
        local name = row and L:Name(row.line[1]) .. (row.line[2] and " and " .. L:Name(row.line[2]) or "") or "widest"
        return "The display is as wide as your " .. name .. " row. Click for the next one."
    end)
    -- The drawing with your icons as your bars show them: the drawing's own
    -- tick, in its box's bottom left corner, level with Unlock bars on the
    -- right. (Beside the display's tick its label ran into Row spacing.)
    local live = T:Check(box, "Live preview", function(self)
        ns.Set("layoutPreview", self:GetChecked())
        window:Refresh()
    end)
    live:SetPoint("BOTTOMLEFT", 12, 10)
    window:Hint(live, "Shows icons with the Look page's border, shadow and keybinds, as on your bars.")
    page.live = live
    -- Rows and icons touch unless you give them room.
    local function Spacing(label, limits, y, note, set)
        local slider = T:Slider(page, label, limits, 1, LABEL_ROOM + TRACK + 40, function(value)
            local _, message = set(value)
            if message then window:Say(message) end
            window:Refresh()
        end, LABEL_ROOM)
        slider:SetPoint("BOTTOMRIGHT", -16, y)
        window:Hint(slider, note)
        return slider
    end
    local spacing = Spacing("Row spacing", ns.ROW_GAP, 34, "The room between your rows, and between them and the display.",
        function(value) return L:SetGap(value) end)
    local iconSpacing = Spacing("Icon spacing", ns.ICON_GAP, 12, "The room between the icons in every row.",
        function(value) return L:SetSpacing(value) end)
    page.spacing, page.iconSpacing = spacing, iconSpacing
    -- Every bar bigger or smaller together, above the spacing sliders: a
    -- longer label, so its track starts 90 further in, lined up with theirs.
    local allBars = T:Slider(page, "All bars", ns.BAR_SCALE, 5, ALL_BARS_ROOM + TRACK + 40, function(value)
        B:SetScale(value)
        window:Refresh()
    end, ALL_BARS_ROOM)
    allBars:SetPoint("BOTTOMRIGHT", -16, 56)
    window:Hint(allBars, "Sizes all your bars together, in proportion. 100 is each bar's own Icon size. Icons never go under 20.")
    page.allBars = allBars
    -- Arrows on your bars for the way each grows, while you arrange them:
    -- level with All bars, on its left.
    local growArrows = Tick("Show grow arrows", 58,
        "While your bars are unlocked, or in Edit Mode, an arrow on each shows which way it grows as icons come and go,"
            .. " and where a new row goes.", function(self)
            ns.Set("growArrows", self:GetChecked())
            B:ApplyArrows()
            window:Refresh()
        end)
    page.growArrows = growArrows
    -- Snap to grid (a player's ask on Discord, 4 Dec 2026; Snap.lua): a
    -- fifth row, over Own display width; the grid's size beside it, at the
    -- right, greyed while it's off.
    page.snap = Tick("Snap to grid", 102, "A bar you let go after dragging lands on the nearest line of a grid, or lines up with"
        .. " your other bars' edges and middles. The grid shows while your bars are unlocked.", function(self)
            ns.Set("snapGrid", self:GetChecked())
            if ns.Snap then ns.Snap:Refresh() end
            window:Refresh()
        end)
    page.snapSize = T:Slider(page, "Grid size", ns.SNAP_SIZE, 8, LABEL_ROOM + TRACK + 40, function(value)
        ns.Set("snapSize", value)
        if ns.Snap then ns.Snap:Refresh() end
        window:Refresh()
    end, LABEL_ROOM)
    page.snapSize:SetPoint("BOTTOMRIGHT", -16, 100)
    window:Hint(page.snapSize, "How big the grid's squares are. Tick Snap to grid to use it.")
    -- Two more ticks (6 Dec 2026), in a second column of short ones clear of
    -- the sliders on the right: Move the stack on its own beside Snap to
    -- grid, both about moving; Close up empty rows beside Own display width.
    page.freeStack = Tick("Move the stack on its own", 102, "Your rows stack round a spot of their own, not the Personal"
        .. " Resource Display. Unlock bars and drag the purple stack handle to move them all together. Reset positions puts"
        .. " it back.", function(self)
            Done(L:SetFreeStack(self:GetChecked()))
        end, SECOND_TICKS)
    page.closeRows = Tick("Close up empty rows", 80, "Out of combat, a bar showing nothing right now (no debuffs on your"
        .. " target, or hidden out of combat) takes no room, and the rows past it move up. In a fight every row is back in"
        .. " its place.", function(self)
            Done(L:SetCloseRows(self:GetChecked()))
        end, SECOND_TICKS)
    -- A width of your own for the display (a player's idea): a fourth row,
    -- over Show grow arrows and All bars; the slider shows while it's ticked
    -- and greys while Match sets the width. Out of a fight only.
    local function Widen()
        L:Stack()
        if InCombatLockdown() then window:Say("The display's width changes once the fight ends.") end
        window:Refresh()
    end
    page.ownWidth = Tick("Own display width", 80, "Off, the display keeps Edit Mode's Bar Width. On, it's as wide as you pick."
        .. " Match the display to my rows still wins while your bars are stacked.", function(self)
            ns.Set("prdOwnWidth", self:GetChecked())
            Widen()
        end)
    -- A longer label than the spacing sliders': 20 more room, so its track still lines up with theirs.
    page.displayWidth = T:Slider(page, "Display width", ns.PRD_WIDTH, 1, LABEL_ROOM + 20 + TRACK + 40, function(value)
        ns.Set("prdWidth", value)
        Widen()
    end, LABEL_ROOM + 20)
    page.displayWidth:SetPoint("BOTTOMRIGHT", -16, 78)
    window:Hint(page.displayWidth, function()
        if L:MatchWidth() then
            return "Match the display to my rows sets the width while your bars are stacked. Untick it to use yours."
        end
        return "How wide the display's bars are, in icon units: 6 icons of 40 is 240."
    end)

    local function Refresh()
        local layout, active, on = ns.LayoutData(), L:Active(), B:Enabled()
        local text, colour, barsOff = nil, T.MUTED, false
        -- Each short enough to stay clear of Undo, or of Reset where Undo
        -- can't show (no layout picked yet).
        if not on then
            text, colour, barsOff = "Your bars are off.", T.WARN, true
        elseif B:IsUnlocked() then
            text = active and layout.freeStack and "Unlocked: drag a bar, or the Stack handle."
                or "Unlocked: drag a bar on screen to move it."
        elseif active and layout.freeStack and layout.stackX then
            text = "Your rows stay where you put the stack."
        elseif active and L:DisplayOff() then
            -- (Combo points staying up in its spot: Resource.lua R:AwayRoom.)
            local combo = ns.Resource and ns.Resource:AwayRoom()
            text = combo and "Your rows close up round your combo points." or "Your rows close up where the display would be."
        elseif active then
            text = "Your bars follow your resource display."
        elseif L.moved then
            text = "You moved a bar, so they're no longer stacked."
        elseif layout.preset or layout.base then -- picked once, even if edited since
            text = "Your bars stay where you put them."
        else
            text = "Pick a layout to stack your bars around the display."
        end
        status:SetText(text)
        status:SetTextColor(colour[1], colour[2], colour[3])
        turnOn:SetShown(barsOff)
        toggle:SetShown(on)
        toggle:SetLabel(active and "Turn off" or "Line up")
        unlock:SetLabel(B:IsUnlocked() and "Lock bars" or "Unlock bars")
        undo:SetShown(L.undo ~= nil)
        for _, card in ipairs(cards) do
            local border = active and layout.preset == card.key and T:Accent() or T.BORDER
            card:SetBackdropBorderColor(border[1], border[2], border[3], 1)
        end
        match:SetChecked(ns.Get("prdMatch"))
        local picked = L:MatchRow()
        page.matchRow:SetLabel(picked and L:Name(picked.line[1]) or "Widest row")
        page.matchRow:SetShown(ns.Get("prdMatch") and true or false)
        page.ownWidth:SetChecked(ns.Get("prdOwnWidth"))
        page.displayWidth:SetShown(ns.Get("prdOwnWidth") and true or false)
        page.displayWidth:Set(ns.Get("prdWidth"))
        page.displayWidth:SetUsable(L:MatchWidth() == nil)
        shown:SetChecked(ns.PersonalDisplayOn())
        live:SetChecked(ns.Get("layoutPreview"))
        growArrows:SetChecked(ns.Get("growArrows"))
        page.snap:SetChecked(ns.Get("snapGrid"))
        page.snapSize:Set(ns.Get("snapSize"))
        page.snapSize:SetUsable(ns.Get("snapGrid") == true)
        page.freeStack:SetChecked(layout.freeStack)
        page.closeRows:SetChecked(layout.closeRows)
        spacing:Set(layout.gap)
        iconSpacing:Set(layout.spacing)
        allBars:Set(ns.Get("barScale"))
        -- Unlocked: the numbers to move a bar by, in place of the drag hint
        -- (not while a found debuff waits for its spot: that says so there).
        move:Refresh(on and B:IsUnlocked() and placing == nil)
        drag:SetShown(not move:IsShown())
        Draw()
    end

    -- A failure is reported once in chat instead of leaving the page half drawn.
    local function Report(err)
        page.drawError = tostring(err)
        if not page.reported then
            page.reported = true
            print("|cffffd100" .. ns.TITLE .. ":|r the Layout page couldn't be drawn. Please report this: " .. page.drawError)
        end
    end

    function page:Refresh()
        local ok, err = pcall(Refresh)
        page.drawError = nil
        if not ok then Report(err) end
    end

    -- Your bindings or action bars changed (Keybinds.lua): the keys again,
    -- nothing redrawn.
    local function ShowKeys()
        for _, row in pairs(rows) do
            for _, tile in ipairs(row.tiles) do
                if tile:IsShown() then ShowKey(tile) end
            end
        end
    end

    function page:ShowKeys()
        local ok, err = pcall(ShowKeys)
        if not ok then Report(err) end
    end
end
