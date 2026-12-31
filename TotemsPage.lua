-- The Totems page in the /ccm window, under More, for shamans only (a
-- player's idea): one tick to turn the bar on, a preview of it with your
-- choices, where it sits with Move and Reset (or Stack it with my bars, a
-- row in your layout: Layout.lua), Red when out of range, its size,
-- spacing, rows, names, countdown numbers and out of combat choice, and the
-- order of the four elements. Totems.lua does the work.
local _, ns = ...
local T = ns.Theme

local LABEL = 108 -- room for a slider's label before its track: Icons per row, the longest
local SLIDER = 280 -- each slider's width, as on a bar's page
local COLUMN = 320 -- the right-hand column
local PILL_LABEL = 100 -- a choice's buttons start this far past its label
local PREVIEW_WIDTH, PREVIEW_HEIGHT = 380, 72 -- the preview's box
local PICKER, PICKER_STEP = 112, 120 -- each order picker's width, and from one to the next

-- A choice's buttons, from its keys and their names.
local function Choices(keys, names)
    local items = {}
    for _, key in ipairs(keys) do items[#items + 1] = { key = key, label = names[key] } end
    return items
end

-- Changed: saved, the bar as chosen, the page again.
local function Changed(window, key, value)
    ns.Set(key, value)
    ns.Totems:Apply()
    window:Refresh()
end

-- The preview, and where the bar sits with Move and Reset.
local function BuildTray(window, page, inner)
    local M = ns.Totems
    local tray = CreateFrame("Frame", nil, page, "BackdropTemplate")
    tray:SetPoint("TOPLEFT", 16, -38)
    tray:SetSize(inner, 104)
    T:Flat(tray, T.PANEL, T.BORDER)
    page.tray = tray
    local function Caption(text, x)
        local caption = T:Text(tray, "GameFontHighlightSmall", T.MUTED)
        caption:SetPoint("TOPLEFT", x, -8)
        caption:SetText(text)
    end
    Caption("PREVIEW", 12)
    Caption("WHERE IT SHOWS", 408)

    -- The bar as your choices make it, smaller to fit, never with the
    -- game's buff slots (Totems.lua NewPreview).
    local box = CreateFrame("Frame", nil, tray)
    box:SetPoint("TOPLEFT", 12, -24)
    box:SetSize(PREVIEW_WIDTH, PREVIEW_HEIGHT)
    box:SetClipsChildren(true)
    box:EnableMouse(true)
    window:Hint(box, function()
        if ns.Get("totemRange") then
            return "A preview with your choices: two totems down, one out of range, and an element with none."
        end
        return "A preview with your choices: three totems down and an element with none."
    end)
    local preview = M:NewPreview(box)
    preview:SetPoint("CENTER")
    page.previewBox, page.preview = box, preview

    local move = T:Button(tray, "Move", 80, 22)
    move:SetPoint("TOPLEFT", 408, -26)
    move:SetScript("OnClick", function()
        local ok, why = M:StartMove()
        if not ok then
            window:Say(why)
            window:Refresh()
        end
    end)
    window:Hint(move, function()
        if ns.Layout:HoldsTotems() then return "It's in your layout: order it on the Layout page." end
        return "Hides this window and shows a box over the bar. Drag it where you want it, then click Done."
    end)
    local reset = T:Button(tray, "Reset", 80, 22)
    reset:SetPoint("TOPLEFT", 496, -26)
    reset:SetScript("OnClick", function()
        M:ResetPlace()
        -- In your layout, it stays there: its own spot is for when it leaves.
        window:Say(ns.Layout:HoldsTotems() and "Its own spot is back where it started. It stays in your layout."
            or "The Totems bar is back where it started.")
        window:Refresh()
    end)
    window:Hint(reset, function()
        if ns.Layout:HoldsTotems() then return "Puts its own spot back where it started, for when it leaves your layout." end
        return "Puts the Totems bar back where it started, left of your bars."
    end)
    local where = T:Text(tray, "GameFontHighlightSmall", T.MUTED)
    where:SetPoint("TOPLEFT", 408, -56)
    where:SetWidth(inner - 420)
    page.move, page.reset, page.where = move, reset, where
end

-- The choices: on or off and Red when out of range, the sliders on the left,
-- names and countdown numbers under them, out of combat and rows on the
-- right, and Stack it with my bars under those.
local function BuildOptions(window, page, inner)
    local M = ns.Totems
    local options = CreateFrame("Frame", nil, page)
    options:SetPoint("TOPLEFT", page.tray, "BOTTOMLEFT", 0, -10)
    options:SetSize(inner, 190)
    page.options = options

    local function Tick(label, key, x, y, note)
        local check = T:Check(options, label, function(self) Changed(window, key, self:GetChecked()) end)
        check:SetPoint("TOPLEFT", x, y)
        check.key = key
        window:Hint(check, note)
        return check
    end
    page.master = Tick("Show the Totems bar", "totemBar", 0, 0, "One spot for each element, greyed until you drop a totem,"
        .. " then that totem with its time left, in a fight too. It never takes the mouse.")
    -- Greyed while the game can't show it (Totems.lua CanRange).
    page.range = Tick("Red when out of range", "totemRange", COLUMN, 0, function()
        if not M:CanRange() then return "Your game can't show the range warning." end
        return "Totems that buff you turn red when you're out of range. Searing and Magma turn red past their reach."
    end)

    page.sliders = {}
    local function Slider(label, key, limits, step, y, note)
        local slider = T:Slider(options, label, limits, step, SLIDER, function(value) Changed(window, key, value) end, LABEL)
        slider:SetPoint("TOPLEFT", 0, y)
        slider.key = key
        window:Hint(slider, note)
        page.sliders[#page.sliders + 1] = slider
        return slider
    end
    -- All bars (the Layout page) sizes them too: while it isn't 100, the
    -- note says what size they show at.
    page.size = Slider("Icon size", "totemSize", ns.BAR_LIMITS.size, 2, -26, function()
        local scale = ns.Get("barScale")
        if scale == 100 then return "How big the totems are. All bars on the Layout page sizes them too." end
        local shown = ns.IconSize({ size = ns.Get("totemSize") })
        return "Their own size. All bars on the Layout page is at " .. scale .. ", so they show at " .. shown
            .. (shown <= ns.BAR_LIMITS.size[1] and ", the smallest they go." or ".")
    end)
    local height = Slider("Icon height", "totemHeight", ns.BAR_LIMITS.heightPct, 5, -47,
        "How tall the icons are, as a share of their width. 100% is square.")
    -- Its value as a share, "100%", with room for it up to the track.
    height.value:SetWidth(36)
    local setHeight = height.Set
    function height:Set(value)
        setHeight(self, value)
        self.value:SetText(value .. "%")
    end
    page.height = height
    page.spacing = Slider("Spacing", "totemSpacing", ns.BAR_LIMITS.spacing, 1, -68, "The room between the totems.")
    page.across = Slider("Icons per row", "totemPerRow", ns.TOTEM_PER_ROW, 1, -89,
        "How many fit across before the next row starts: 4 is one row, 2 a square, 1 a column.")

    page.timer = Tick("Show countdown numbers", "totemTimer", 0, -113, "The time left on each totem, counting down.")
    page.names = Tick("Show totem names", "totemNames", 0, -135,
        "Each totem's name under its icon, or its element's while none is down.")
    -- A row in your layout (Layout.lua StackTotems): kept in the layout's
    -- own rows, not a setting, so it goes with the layout.
    local stack = T:Check(options, "Stack it with my bars", function(self)
        local _, message = ns.Layout:StackTotems(self:GetChecked())
        if message then window:Say(message) end
        window:Refresh()
    end)
    stack:SetPoint("TOPLEFT", COLUMN, -113)
    window:Hint(stack, "It takes a row in your layout, under your other rows. Put it in order on the Layout page.")
    page.stack = stack

    -- A label, then its buttons PILL_LABEL along.
    local function Pills(label, key, keys, names, width, y, note)
        local text = T:Text(options, "GameFontHighlight")
        text:SetPoint("TOPLEFT", COLUMN, y - 4)
        text:SetText(label)
        local pills = T:Segmented(options, Choices(keys, names), width, function(picked) Changed(window, key, picked) end)
        pills:SetPoint("TOPLEFT", COLUMN + PILL_LABEL, y)
        pills.label, pills.key = text, key
        for _, button in ipairs(pills.buttons) do window:Hint(button, note) end
        return pills
    end
    page.outOfCombat = Pills("Out of combat", "totemOutOfCombat", ns.OUT_OF_COMBAT, ns.OUT_OF_COMBAT_NAMES, 156, -26, function()
        if ns.Get("oocIgnoreTarget") then
            return "Out of combat. Back in full in combat, on this page, while moving it and in Edit Mode."
        end
        return "Out of combat. Back in full in combat, with an enemy targeted, on this page, while moving it and in Edit Mode."
    end)
    page.grow = Pills("Grow", "totemGrow", ns.GROW, ns.GROW_NAMES, 156, -48,
        "Which way a row grows: from its centre, or from its right or left edge.")
    page.wrap = Pills("New rows", "totemWrap", ns.WRAP, ns.WRAP_NAMES, 110, -70,
        "Where the next row goes when there are more totems than fit across.")
end

-- The order: one picker for each spot, first to last, its element's name
-- between two arrows. An arrow steps that spot to the next element, which
-- swaps places with it (Totems.lua SetOrderAt).
local function BuildOrder(window, page)
    local M = ns.Totems
    local options = page.options
    local label = T:Text(options, "GameFontHighlight")
    label:SetPoint("TOPLEFT", 0, -165)
    label:SetText("Order")
    page.orderLabel, page.order = label, {}
    local note = "Which element goes in each spot, first to last. The arrows change it, swapping the two spots."
    local letters = { "e", "f", "w", "a" }
    for index = 1, 4 do
        local picker = CreateFrame("Frame", nil, options, "BackdropTemplate")
        picker:SetSize(PICKER, 20)
        picker:SetPoint("TOPLEFT", 100 + (index - 1) * PICKER_STEP, -161)
        T:Flat(picker, T.FIELD, T.CONTROL_BORDER)
        local function Step(by)
            local at = 1
            for i, letter in ipairs(letters) do
                if letter == picker.selected then at = i end
            end
            M:SetOrderAt(index, letters[(at - 1 + by) % #letters + 1])
            window:Refresh()
        end
        picker.back = T:Square(picker, "<")
        picker.back:SetPoint("LEFT", 1, 0)
        picker.back:SetScript("OnClick", function() Step(-1) end)
        picker.next = T:Square(picker, ">")
        picker.next:SetPoint("RIGHT", -1, 0)
        picker.next:SetScript("OnClick", function() Step(1) end)
        picker.name = T:Text(picker, "GameFontHighlightSmall")
        picker.name:SetPoint("CENTER")
        picker.name:SetJustifyH("CENTER")
        picker:EnableMouse(true)
        picker.label = label
        function picker:SetSelected(letter)
            self.selected = letter
            local element = M.ELEMENTS[letter]
            self.name:SetText(element and element.name or "")
        end
        picker.buttons = { picker.back, picker.next }
        window:Hint(picker, note)
        for _, button in ipairs(picker.buttons) do window:Hint(button, note) end
        page.order[index] = picker
    end
end

-- Totem cooldowns (retail only; Squirt, 1 Jan 2027: "a simple drag and
-- drop from the empty space"): in the order pickers' room (retail has no
-- elements), a row of the totems whose cooldowns show on the bar, and under
-- it every totem you know. Drag one from the list into the row to add it,
-- drag one in the row onto another to swap them, or out of the row to take
-- it off. Totems.lua draws them.
local CD_ICON, CD_GAP = 32, 6
local function BuildCooldowns(window, page, inner)
    local M = ns.Totems
    local options = page.options
    local heading = T:Text(options, "GameFontHighlightSmall", T.MUTED)
    heading:SetPoint("TOPLEFT", 0, -168) -- (clear of Show totem names)
    heading:SetText("TOTEM COOLDOWNS")
    local note = T:Text(options, "GameFontHighlightSmall", T.MUTED)
    note:SetPoint("LEFT", heading, "RIGHT", 10, 0)
    note:SetText("Drag a totem into the row to see its cooldown on the bar. Drag it out to take it off.")
    local row = CreateFrame("Frame", nil, options, "BackdropTemplate")
    row:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -8)
    row:SetSize(inner, CD_ICON + 12)
    T:Flat(row, T.FIELD, T.CONTROL_BORDER)
    local empty = T:Text(row, "GameFontHighlightSmall", T.MUTED)
    empty:SetPoint("LEFT", 10, 0)
    empty:SetText("Drag totems here.")
    local listHeading = T:Text(options, "GameFontHighlightSmall", T.MUTED)
    listHeading:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, -12)
    listHeading:SetText("YOUR TOTEMS")
    local parts = { heading = heading, note = note, row = row, empty = empty, listHeading = listHeading, picked = {}, known = {} }
    page.cooldowns = parts
    local function Save(list)
        ns.SetTotemCDs(list)
        M:Apply()
        window:Refresh()
    end
    local function Index(list, id)
        for n, have in ipairs(list) do
            if have == id then return n end
        end
    end
    -- An icon to drag: from the row (inRow) or the list.
    local function Icon(parent, inRow)
        local icon = CreateFrame("Button", nil, parent)
        icon:SetSize(CD_ICON, CD_ICON)
        icon.art = icon:CreateTexture(nil, "ARTWORK")
        icon.art:SetAllPoints()
        ns.Style:Zoom(icon.art)
        icon:RegisterForDrag("LeftButton")
        icon:SetScript("OnDragStart", function(self) self:SetAlpha(.4) end)
        icon:SetScript("OnDragStop", function(self)
            self:SetAlpha(1)
            local list, id = M:CooldownSpells(), self.spellID
            local overRow = row:IsMouseOver()
            if inRow then
                local from = Index(list, id)
                if not overRow then
                    if from then table.remove(list, from) end
                    return Save(list)
                end
                for _, other in ipairs(parts.picked) do
                    if other:IsShown() and other ~= self and other:IsMouseOver() then
                        local to = Index(list, other.spellID)
                        if from and to then list[from], list[to] = list[to], list[from] end
                        return Save(list)
                    end
                end
            elseif overRow and not Index(list, id) then
                list[#list + 1] = id
                Save(list)
            end
        end)
        window:Hint(icon, function()
            local name = icon.spellID and C_Spell.GetSpellName(icon.spellID) or ""
            if inRow then return name .. ": drag it out of the row to take it off, or onto another to swap them." end
            return name .. ": drag it into the row above to see its cooldown on the bar."
        end)
        return icon
    end
    function parts:Refresh()
        local shown = ns.RETAIL == true
        for _, part in ipairs({ self.heading, self.note, self.row, self.listHeading }) do part:SetShown(shown) end
        if not shown then
            for _, icon in ipairs(self.known) do icon:Hide() end
            return
        end
        local picked, on = M:CooldownSpells(), {}
        for i, id in ipairs(picked) do
            on[id] = true
            local icon = self.picked[i] or Icon(self.row, true)
            self.picked[i] = icon
            icon:ClearAllPoints()
            icon:SetPoint("LEFT", self.row, "LEFT", 6 + (i - 1) * (CD_ICON + CD_GAP), 0)
            icon.spellID = id
            icon.art:SetTexture(C_Spell.GetSpellTexture(id))
            icon:Show()
        end
        for i = #picked + 1, #self.picked do self.picked[i]:Hide() end
        self.empty:SetShown(#picked == 0)
        local known = M:KnownTotems()
        for i, id in ipairs(known) do
            local icon = self.known[i] or Icon(options, false)
            self.known[i] = icon
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", self.listHeading, "BOTTOMLEFT", (i - 1) * (CD_ICON + CD_GAP), -8)
            icon.spellID = id
            icon.art:SetTexture(C_Spell.GetSpellTexture(id))
            icon.art:SetDesaturated(on[id] == true)
            icon:Show()
        end
        for i = #known + 1, #self.known do self.known[i]:Hide() end
    end
end

function ns.BuildTotemsPage(window, page, width)
    local M = ns.Totems
    local inner = width - 32
    local title = T:Heading(page, "Totems")
    title:SetPoint("TOPLEFT", 16, -16)
    local status = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    status:SetPoint("LEFT", title, "RIGHT", 10, 0)
    page.title, page.status = title, status
    BuildTray(window, page, inner)
    BuildOptions(window, page, inner)
    BuildOrder(window, page)
    BuildCooldowns(window, page, inner)
    -- While it's off: "The Totems bar is off." and Tick it, the rest dimmed
    -- (Theme.lua T:OffLine).
    T:OffLine(window, page, { name = "The Totems bar", after = title, status = status, ticks = { page.master },
        parts = { page.tray, page.options } })
    -- In full while the page is open (Totems.lua PageOpen).
    page:HookScript("OnShow", function() M:PageOpen(true) end)
    page:HookScript("OnHide", function() M:PageOpen(false) end)

    function page:Refresh()
        local on = ns.Get("totemBar") == true
        self.master:SetChecked(on)
        self.off:Update(on)
        self.range:SetChecked(ns.Get("totemRange") == true)
        self.range:SetUsable(M:CanRange())
        self.timer:SetChecked(ns.Get("totemTimer") == true)
        self.names:SetChecked(ns.Get("totemNames") == true)
        self.stack:SetChecked(ns.Layout:TotemsStacked())
        for _, slider in ipairs(self.sliders) do slider:Set(ns.Get(slider.key)) end
        for _, pills in ipairs({ self.outOfCombat, self.grow, self.wrap }) do pills:SetSelected(ns.Get(pills.key)) end
        for index, letter in ipairs(M:Order()) do
            if self.order[index] then self.order[index]:SetSelected(letter) end
        end
        -- (Retail: no elements to order, nor their buffs to go red by.)
        self.range:SetShown(not ns.RETAIL)
        if self.orderLabel then self.orderLabel:SetShown(not ns.RETAIL) end
        for _, picker in pairs(self.order) do picker:SetShown(not ns.RETAIL) end
        self.cooldowns:Refresh() -- (retail: totem cooldowns, in the order's room)

        -- How many are down: out of a fight only (the game won't say in one).
        local said = "Off. Tick the box below to start."
        if on then
            local down = M:Down()
            if down == nil then
                said = "On."
            elseif down == 0 then
                said = "On. Drop a totem to see its time."
            elseif down == 1 then
                said = "On. 1 totem down."
            else
                said = "On. " .. down .. " totems down."
            end
        end
        self.status:SetText(said)
        local moved = ns.Get("totemX") ~= ns.DEFAULTS.totemX or ns.Get("totemY") ~= ns.DEFAULTS.totemY
        self.where:SetText(ns.Layout:HoldsTotems() and "In your layout. Order it on the Layout page."
            or moved and "Where you dragged it." or "Left of your bars, where it starts.")

        -- The preview, drawn smaller to fit its box.
        local w, h = M:DrawPreview(self.preview)
        local scale = 1
        if type(w) == "number" and w > 0 then scale = math.min(scale, PREVIEW_WIDTH / w) end
        if type(h) == "number" and h > 0 then scale = math.min(scale, PREVIEW_HEIGHT / h) end
        self.preview:SetScale(scale)
    end
end
