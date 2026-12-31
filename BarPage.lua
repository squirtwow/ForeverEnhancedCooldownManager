-- A bar's page in the /ccm window: its icons in the order they show (drag
-- one onto another to swap them, x to take it off), its options, and a
-- searchable list of your spells with a tick box to put each on the bar.
local _, ns = ...
local T = ns.Theme

local ICON, GAP = 32, 12 -- icons in the tray; the gap fits the join button
-- The gap on the Cooldowns and Utility bars' trays, which have no join
-- buttons: a full bar (40) takes three rows there, so with their taller
-- options the spell list under them still shows two rows and more.
local TIGHT = 8
local ROW, HEADER_ROW = 22, 20 -- spell list rows
-- The options' height: the Buffs and Debuffs bars' (a Debuffs bar a row
-- more for Light up for anyone's debuffs), two rows more on a
-- Debuffs bar counting ticks, and on the Cooldowns and Utility bars two rows
-- more for On cooldown's tick and Dimmed icons, then Show the global
-- cooldown's tick under them, which ends at its foot, so the spell list
-- under a full bar still shows two rows. (Never taller there: their tick
-- count is set in a counting spell's own panel, PanelTickLook, as two rows
-- more here would leave a full bar's page no spell list.)
local OPTIONS, OPTIONS_TALL, OPTIONS_COOLDOWN = 134, 178, 189
local EMPTY = {
    cd = "Nothing here yet. Tick spells in the list below, or drag them here from your spellbook or bags.",
    util = "Nothing here yet. Tick spells in the list below, or drag them here from your spellbook or bags.",
    buff = "Nothing here yet. Tick spells that buff you, or your class procs, in the list below, or drag them here.",
    debuff = "Nothing here yet. Tick spells that put a debuff on your target in the list below, or drag them here.",
}

-- The note in the tray, by bar kind (a Cooldowns or Utility spell's panel
-- has no glow or sound), the short one where only that fits, and the room a
-- line of its own takes (RefreshTray).
local TRAY_NOTE = {
    cd = "Click a spell's icon for its own settings: size, font and more.",
    buff = "Click a spell's icon for its own settings: glow, sound and more.",
    debuff = "Click a spell's icon for its own settings: glow, sound and more.",
    short = "Click an icon for its own settings.",
    line = 14,
}

local function Full(key)
    return ns.BAR_NAMES[key] .. " is full."
end

-- The tick count's hovers: on the Debuffs page and in a Cooldowns or
-- Utility spell's panel. Two spots say more, after where it sits.
local TICK_AT_MORE = {
    BOTTOMRIGHT = " Bottom right is where stacks show, so the two can overlap.",
    CENTER = " The centre is the countdown's: untick Show countdown numbers to keep it clear.",
}
local TICK_FROM_NOTE = "Starts at 1 as the debuff lands, like stacks. Unticked, it starts at 0."
local TICK_EDGE_NOTE = "Puts the count half outside the icon's edge so it covers less. Not for the centre spot."
-- What Show only when I can't afford it (a player's idea) leaves greyed says.
local SHORT_NOTE = "Not with Show only when I can't afford it: an icon there shows in full or not at all."
-- And for what would show over its hidden icons (buff and debuff time, procs).
local SHORT_OVER = "Not with Show only when I can't afford it: it would show over this bar's hidden icons."

-- The "Show your debuffs on you" tick on each aura bar's page (the Debuffs
-- one seen working in game 2026-10-08, so no experimental label).
local SELF_TICK = { buff = "Show your debuffs on you", debuff = "Show your debuffs on you" }
local SELF_LABEL = { buff = SELF_TICK.buff, debuff = SELF_TICK.debuff }

-- The Debuffs bar's tick count colour, in parent: a swatch that opens the
-- colours, Custom's kept beside them (tickCustom). For the bar showing
-- (state.bar).
local function TickColour(window, parent, state)
    local B = ns.Bars
    local function Data() return ns.BarData(state.bar) end
    local function Set(key, hex)
        Data().tickCustom = hex
        B:SetOption(state.bar, "tickColour", key)
        window:Refresh()
    end
    return ns.ColourChoice(window, parent, 20, {
        keys = ns.COUNT_COLOUR_KEYS,
        colourOf = function(key) return ns.COUNT_COLOURS[key] end,
        chosen = function() return Data().tickColour end,
        shown = function() return ns.CountColour(ns.CountColourKey(Data())) end,
        pick = function(key) Set(key, Data().tickCustom) end,
        note = function(key) return ns.COUNT_COLOUR_NAMES[key] .. " tick count." end,
        about = "The tick count's colour. Click for the colours.",
        custom = function() return Data().tickCustom end,
        setCustom = function(hex) Set(ns.CUSTOM, hex) end,
        restore = Set,
    })
end

-- A ticked aura's own ticks' hovers (Glow when missing, Only when missing,
-- Count ticks): the same on its row in the spell list and in its panel.
local function GlowNote(bar, name)
    local debuff = ns.BAR_KIND[bar] == "debuff" -- (Debuffs 2 too)
    -- (A buff ticked Only when missing has a spot of its own.)
    if name and not ns.Bars:MissingSpot(bar, name) then
        return debuff and "Tick Show missing debuffs greyed first: the glow shows on a missing debuff's greyed spot."
            or "Tick Show missing buffs greyed or Only when missing first: the glow shows on a missing buff's greyed spot."
    end
    if debuff then
        return "Its icon glows while it's missing from an enemy you target, like a Judgement that fell off."
    end
    return "Its icon glows while the buff is missing, like a Seal that fell off."
end

-- (bar: the Buffs bar whose page or panel it's on: Buffs 2 has its own.)
local function OnlyNote(bar)
    if ns.BarData(bar or "buff").onlyMissing then
        return "Not needed with Only show missing, which already shows every buff only while it's missing."
    end
    return "Shows this buff only while it's missing. Changes in combat show once the fight ends."
end

-- Glow while active, in a buff's own panel: what it does, or why it can't.
local function ActiveNote(bar, name)
    local B = ns.Bars
    if ns.BAR_KIND[bar] == "debuff" then
        return "Its icon glows while the debuff is on your target, like a proc."
    end
    if name and not B:ActiveUsable(bar, name) then
        if ns.BarData(bar).onlyMissing then
            return "Not with Only show missing: a buff has no icon while it's on you, so nothing to glow."
        end
        if not B:WarnUsable(bar, name) then
            return "Not for a buff shown Only when missing: it has no icon while it's on you, so nothing to glow."
        end
        return "Not for a weapon enchant: only a buff's icon can glow while it's up."
    end
    return "Its icon glows while the buff is on you, like a proc. Best for short procs."
end

local function TicksNote(bar, name, label)
    local B = ns.Bars
    local pace = name and B:TickPace(name) or 0
    local seconds = "every " .. pace .. (pace == 1 and " second" or " seconds")
    local every = seconds .. " for " .. (label or "it")
    -- On a Cooldowns or Utility bar: while its icon shows its debuff's time.
    if not ns.AURA_BARS[bar] then
        if ns.BarData(bar).onlyShort then return SHORT_OVER end
        if not ns.BarData(bar).showAuras then
            return "Tick Show buff and debuff time first: the count shows while this icon shows its debuff's time on your target."
        end
        -- An icon left out of the times (Cooldown only) has no debuff time
        -- to count along with.
        if name and B:CooldownOnly(bar, name) then
            return "Not with Cooldown only: the count needs the debuff's time, which Cooldown only leaves out."
        end
        -- A trap showing the trap last laid still counts (and times) its own
        -- trap's debuff alone, whichever trap's picture it shows.
        if name and B:ShowsLastTrap(bar, name) then
            return "Counts only " .. (label or name) .. "'s ticks, " .. seconds .. ", even when the icon shows another trap."
        end
        return "Counts its ticks, " .. every .. ", while this icon shows the debuff's time. Resets when you reapply it."
    end
    local clash = name and B:TickClash(bar, name)
    local found = clash and ns.Spells:Find(clash)
    if clash then
        return "Can't count while it shares an icon with " .. (found and found.name or clash) .. ": the game can't tell the two apart."
    end
    return "Counts its ticks on its icon, " .. every .. ", starting again when you reapply it."
end

-- Cooldown only, in a spell's own panel on a Cooldowns or Utility bar
-- (Squirt, 25 Nov 2026: Stormstrike's icon showed its debuff's 12 seconds
-- in place of its 8 second cooldown): what it does, or that the bar shows
-- no times anyway (it's shown there only while it's ticked, so it can be
-- unticked).
local function CoolNote(bar)
    local data = ns.BarData(bar)
    if data.onlyShort or not data.showAuras then
        return "This bar shows no buff or debuff time, so this icon shows its cooldown already."
    end
    return "Shows this spell's cooldown, not its buff or debuff time. A change in combat shows once the fight ends."
end

-- Settings per spell ---------------------------------------------------------------
-- (A player's idea: a font and size per icon.) Clicking an icon in a bar
-- page's tray opens its own panel over the window: its icon with a
-- countdown going round, at the bar's size, then its countdown's own font
-- and size, each the Look page's until picked (kept by entry in your
-- profile: Bars.lua B:SetSpellLook), and on the Buffs and Debuffs pages its
-- own ticks from the spell list, so they're there without scrolling to its
-- row. Like the Look page's panels its shade leaves the footer clear, so
-- each control still says what it does there. Made the first time it opens.
-- (tight: the closest its rows go, from row, in a box too tall for the
-- window; endAt: Sound when the buff ends' own sound, past its longer words.)
local PANEL = { width = 470, at = 96, row = 26, tight = 21, own = 84, tray = { 42, 64 }, soundAt = 150, sound = 160, mineAt = 324,
    endAt = 236, away = { 168, 316 }, squeeze = 6, light = 180, unit = 104, side = 78 }
local PANEL_TIME = 75 -- the preview's cooldown, round and round: past a minute, then seconds
local PANEL_NOTE = "On every bar it's on, and on Blizzard's icon for it while the look is on the Cooldown Manager."
local PANEL_AURAS = " The Buffs and Debuffs bars change once you're out of combat."
local PANEL_OFF = " Show countdown numbers is off on this bar."

-- The preview's icon, in the middle of its tray, its cooldown starting
-- again as it ends while the panel shows.
local function PanelIcon(tray)
    local icon = CreateFrame("Frame", nil, tray)
    icon:SetSize(36, 36)
    icon:SetPoint("CENTER")
    icon.art = icon:CreateTexture(nil, "ARTWORK")
    icon.art:SetAllPoints()
    ns.Style:Zoom(icon.art)
    local cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    cooldown:SetAllPoints(icon.art)
    cooldown:SetSwipeTexture(ns.Style.FLAT)
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(false)
    cooldown:SetScript("OnCooldownDone", function(self)
        if tray:IsVisible() then self:SetCooldown(GetTime(), PANEL_TIME) end
    end)
    icon.cooldown = cooldown
    icon.shape = ns.Style:ShapeKit(icon, icon.art, { cooldown }) -- square or like Blizzard's, as your bars'
    return icon
end

-- The preview in the spell's look, at its size on its bar (its own, where
-- its bar can show one; within the tray), drawn by the calls your bars'
-- icons use. As tall as its bar's Icon height makes it (within the tray
-- too), its art cropped to fit and its numbers by the shorter side, in the
-- colours its countdown takes there (Warn at, Colour by time left).
local function PaintPanelIcon(icon, bar, name)
    local S = ns.Style
    local data = ns.BarData(bar)
    local shown = ns.IconSize(data)
    if ns.Bars:OwnSizeUsable(bar) then shown = ns.IconSizeFor(bar, name, shown) end
    local size = math.max(24, math.min(PANEL.tray[2] - 12, shown))
    local high = math.max(12, math.min(PANEL.tray[2] - 12, ns.IconHeight(data, size)))
    icon:SetSize(size, high)
    S:Shape(icon.shape, size, nil, high / size)
    icon.art:SetTexture(ns.Spells:Icon(name))
    icon.art:SetDesaturated(ns.Spells:Find(name) == nil)
    local cooldown = icon.cooldown
    -- On the Buffs and Debuffs pages its Warn at and Colour by time left
    -- too, where its icon would show them.
    local B = ns.Bars
    local usable = B:WarnUsable(bar, name)
    S:WarnText(cooldown, usable and B:WarnAt(bar, name) or nil, usable and B:TimeColours(bar, name) or nil)
    S:CooldownLook(cooldown)
    cooldown:SetCountdownFont(S:Countdown(math.min(size, high), ns.SpellLook(name)))
    local get = cooldown.GetCountdownFontString
    local numbers = type(get) == "function" and get(cooldown) or nil
    if numbers then S:NumbersAt(numbers, cooldown, 0) end
end

-- The font row: the Look page's first (its name in that font), then each
-- font in its own face.
local function PanelFont(window, dialog, shade, Changed)
    local keys = { "look" }
    for _, key in ipairs(ns.FONT_KEYS) do keys[#keys + 1] = key end
    return ns.FontChoice(window, dialog, 260, {
        keys = keys,
        name = function(key) return key == "look" and "Look page" or ns.FONT_NAMES[key] end,
        face = function(key) return ns.Style:SampleFont(key == "look" and ns.Get("font") or key) end,
        note = function(key)
            if key == "look" then return "The Look page's font, now " .. ns.FONT_NAMES[ns.Get("font")] .. "." end
            return (ns.FONT_NOTES and ns.FONT_NOTES[key] or ns.FONT_NAMES[key]) .. ", just for this spell's countdown."
        end,
        pick = function(key)
            ns.Bars:SetSpellLook(shade.name, "font", key ~= "look" and key or nil)
            Changed()
        end,
        about = "This spell's countdown font: the Look page's, or one of its own. Click for the fonts.",
    })
end

-- The size row: Its own, then how big while it's ticked (a percent, as
-- Icon details' Size); unticked, the Look page's.
local function PanelSize(window, dialog, shade, Changed)
    local own = T:Check(dialog, "Its own", function(self)
        local value = self:GetChecked() and (shade.size.current or ns.Get("countdownSize")) or nil
        ns.Bars:SetSpellLook(shade.name, "size", value)
        Changed()
    end)
    window:Hint(own, "Gives this spell's countdown a size of its own, in place of Icon details' Size on the Look page.")
    local size = T:Slider(dialog, "", ns.COUNTDOWN_SIZE, 5, PANEL.width - 16 - PANEL.at - PANEL.own, function(value)
        if ns.SpellLook(shade.name) and ns.SpellLook(shade.name).size then
            ns.Bars:SetSpellLook(shade.name, "size", value)
            Changed()
        end
    end, 0)
    size.value:SetWidth(36)
    local set = size.Set
    function size:Set(value)
        set(self, value)
        self.value:SetText(value .. "%")
    end
    window:Hint(size, function()
        if not own:GetChecked() then return "Tick Its own first: until then it's Icon details' Size." end
        return "How big this spell's countdown is. 100% is about half the icon."
    end)
    return own, size
end

-- The icon's own size on this bar (a player's idea: more control over each
-- icon's size): Its own, then how big while it's ticked, a percent of the
-- bar's Icon size; unticked, the bar's. On a packed Buffs or Debuffs bar
-- both are greyed, saying why: the game draws those icons, all one size.
local function PackedNote(bar)
    local word = ns.AURA_BARS[bar] and ns.AURA_BARS[bar].word or "buff"
    return "Icons on this bar share one size. Tick Show missing " .. word .. "s greyed to size each one."
end
ns.PackedSizeNote = PackedNote -- the Layout page's icon size box says the same

local function PanelIconSize(window, dialog, shade, Changed)
    local B = ns.Bars
    local own = T:Check(dialog, "Its own", function(self)
        B:SetOwnSize(shade.bar, shade.name, self:GetChecked() and (shade.iconSize.current or ns.ICON_SIZE[3]) or nil)
        Changed()
    end)
    window:Hint(own, function()
        if not B:OwnSizeUsable(shade.bar) then return PackedNote(shade.bar) end
        return "Gives this icon a size of its own on " .. ns.BAR_NAMES[shade.bar] .. ", in place of the bar's Icon size."
    end)
    local size = T:Slider(dialog, "", ns.ICON_SIZE, 5, PANEL.width - 16 - PANEL.at - PANEL.own, function(value)
        if ns.OwnSize(shade.bar, shade.name) then
            B:SetOwnSize(shade.bar, shade.name, value)
            Changed()
        end
    end, 0)
    size.value:SetWidth(36)
    local set = size.Set
    function size:Set(value)
        set(self, value)
        self.value:SetText(value .. "%")
    end
    window:Hint(size, function()
        if not B:OwnSizeUsable(shade.bar) then return PackedNote(shade.bar) end
        if not own:GetChecked() then return "Tick Its own first: until then it's the bar's Icon size." end
        return "How big this icon is: 100% is the bar's Icon size. The rest of the bar makes room for it."
    end)
    return own, size
end

-- Its own ticks from the spell list, each in a row of its own.
local function PanelTicks(window, dialog, shade, Changed)
    local B = ns.Bars
    local glow = T:Check(dialog, "Glow when missing", function(self)
        B:SetGlowMissing(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(glow, function() return GlowNote(shade.bar, shade.name) end)
    local only = T:Check(dialog, "Only when missing", function(self)
        B:SetOnlyWhenMissing(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(only, function() return OnlyNote(shade.bar) end)
    local ticks = T:Check(dialog, "Count ticks", function(self)
        B:SetCountTicks(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(ticks, function() return TicksNote(shade.bar, shade.name, shade.label) end)
    -- Glow while active: only here, as the list row has no room for it
    -- (seen working in game, 8 Nov 2026, so not marked experimental).
    local active = T:Check(dialog, "Glow while active", function(self)
        B:SetGlowActive(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(active, function() return ActiveNote(shade.bar, shade.name) end)
    -- Show reagent count: only for a spell that uses one, on Cooldowns or Utility.
    local reagents = T:Check(dialog, "Show reagent count", function(self)
        B:SetShowsReagents(shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(reagents, "How many times your reagents let you cast this, on its icon, like your Flash Powder for Vanish.")
    -- Others only: a Main hand or Off hand enchant's alone (a player's report).
    local others = T:Check(dialog, "Others only", function(self)
        B:SetHandOthers(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(others, "Lights only for oils, sharpening stones and scroll imbues, not Spellstone, poisons or shaman weapon buffs.")
    -- Show the trap I last laid: a trap's alone, on Cooldowns or Utility
    -- (Squirt, 15 Nov 2026).
    local trap = T:Check(dialog, "Show the trap I last laid", function(self)
        B:SetLastTrap(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(trap, "Traps share one cooldown, so this icon shows whichever trap you laid last.")
    -- Lit in any stance: Overpower's alone, on Cooldowns or Utility (a
    -- player's idea, 23 Nov 2026). One choice for every Overpower icon.
    local stance = T:Check(dialog, "Lit in any stance", function(self)
        B:SetAnyStance(self:GetChecked())
        Changed()
    end)
    window:Hint(stance, "Overpower lights up after a dodge in any stance, so you can switch to Battle Stance.")
    -- Cooldown only: a spell's alone, on a Cooldowns or Utility bar showing
    -- buff and debuff times (Squirt, 25 Nov 2026), so one icon can be left
    -- out of them. In the row above Count ticks (shade:Refresh), as a ticked
    -- Count ticks opens the tick count's own rows under it and those would
    -- sit between the two ticks otherwise.
    local coolOnly = T:Check(dialog, "Cooldown only", function(self)
        B:SetCooldownOnly(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(coolOnly, function() return CoolNote(shade.bar) end)
    return glow, only, ticks, active, reagents, others, trap, stance, coolOnly
end

-- Light up when (a player's idea, CurseForge 100099197): a spell's own, on a
-- Cooldowns or Utility bar, kept with its look (on every bar it's on). Combo
-- points for a rogue or druid (or one set already, so it can be unticked),
-- a health percent (your target's or yours) and your target's cast you can
-- interrupt, a row each: its tick, then its choices from PANEL.light.
local function PanelLight(window, dialog, shade, Changed)
    local B = ns.Bars
    local light = {}
    local function Look() return ns.SpellLook(shade.name) or {} end
    local width = PANEL.width - 16 - PANEL.light
    light.points = T:Check(dialog, "Combo points", function(self)
        B:SetSpellLook(shade.name, "points", self:GetChecked() and (light.count.current or ns.LIGHT_POINTS[3]) or nil)
        if self:GetChecked() and light.less.selected == "less" then B:SetSpellLook(shade.name, "less", true) end
        Changed()
    end)
    window:Hint(light.points, "Lights up only at this many combo points or more, or this many or less. Otherwise it's grey, like a spell you can't cast.")
    light.count = T:Slider(dialog, "", ns.LIGHT_POINTS, 1, width - PANEL.unit - 6, function(value)
        if Look().points then
            B:SetSpellLook(shade.name, "points", value)
            Changed()
        end
    end, 0)
    local setCount = light.count.Set
    function light.count:Set(value)
        setCount(self, value)
        self.value:SetText(tostring(value))
    end
    window:Hint(light.count, function()
        if not light.points:GetChecked() then return "Tick Combo points first." end
        return "How many combo points it lights up at."
    end)
    light.less = T:Segmented(dialog, { { key = "more", label = "Or more" }, { key = "less", label = "Or less" } }, PANEL.unit,
        function(key)
            light.less:SetSelected(key)
            if Look().points then
                B:SetSpellLook(shade.name, "less", key == "less" or nil)
                Changed()
            end
        end)
    window:Hint(light.less, "Or more for a finisher, like Eviscerate at 5. Or less for a builder, so it goes grey once you have enough.")
    light.health = T:Check(dialog, "Health", function(self)
        B:SetSpellLook(shade.name, "health", self:GetChecked() and (light.unit.selected or "target") or nil)
        if self:GetChecked() and light.at.current then B:SetSpellLook(shade.name, "healthAt", light.at.current) end
        Changed()
    end)
    window:Hint(light.health, "Grey until the health picked is at or under this, like Execute at 20%, or at or over it. Works in combat.")
    -- Under or over the percent (armrule's idea, CurseForge 100218734).
    light.healthOver = T:Segmented(dialog, { { key = "under", label = "Under" }, { key = "over", label = "Over" } }, PANEL.side,
        function(key)
            light.healthOver:SetSelected(key)
            if Look().health then
                B:SetSpellLook(shade.name, "healthOver", key == "over" or nil)
                Changed()
            end
        end)
    window:Hint(light.healthOver, "Under for Execute: it lights as their health drops. Over for something to use while health is high.")
    light.at = T:Slider(dialog, "", ns.LIGHT_HEALTH, 1, width - PANEL.unit - 6, function(value)
        if Look().health then
            B:SetSpellLook(shade.name, "healthAt", value)
            Changed()
        end
    end, 0)
    light.at.value:SetWidth(36)
    local setAt = light.at.Set
    function light.at:Set(value)
        setAt(self, value)
        self.value:SetText(value .. "%")
    end
    window:Hint(light.at, function()
        if not light.health:GetChecked() then return "Tick Health first." end
        return Look().healthOver and "The health it lights up at, or over." or "The health it lights up at, or under."
    end)
    light.unit = T:Segmented(dialog, { { key = "target", label = "Target" }, { key = "player", label = "You" } }, PANEL.unit,
        function(key)
            light.unit:SetSelected(key)
            if Look().health then
                B:SetSpellLook(shade.name, "health", key)
                Changed()
            end
        end)
    window:Hint(light.unit, "Whose health: your target's or yours.")
    light.mana = T:Check(dialog, "Mana", function(self)
        B:SetSpellLook(shade.name, "mana", self:GetChecked() and (light.manaAt.current or ns.LIGHT_MANA) or nil)
        Changed()
    end)
    window:Hint(light.mana, "Grey until your mana is at or under this, like Evocation at 30%, or at or over it. Works in combat.")
    light.manaOver = T:Segmented(dialog, { { key = "under", label = "Under" }, { key = "over", label = "Over" } }, PANEL.side,
        function(key)
            light.manaOver:SetSelected(key)
            if Look().mana then
                B:SetSpellLook(shade.name, "manaOver", key == "over" or nil)
                Changed()
            end
        end)
    window:Hint(light.manaOver, "Under for Evocation: it lights as your mana runs low. Over for a costly spell, lit while you have plenty.")
    light.manaAt = T:Slider(dialog, "", ns.LIGHT_HEALTH, 1, width, function(value)
        if Look().mana then
            B:SetSpellLook(shade.name, "mana", value)
            Changed()
        end
    end, 0)
    light.manaAt.value:SetWidth(36)
    local setMana = light.manaAt.Set
    function light.manaAt:Set(value)
        setMana(self, value)
        self.value:SetText(value .. "%")
    end
    window:Hint(light.manaAt, function()
        if not light.mana:GetChecked() then return "Tick Mana first." end
        return Look().manaOver and "The mana it lights up at, or over." or "The mana it lights up at, or under."
    end)
    light.cast = T:Check(dialog, "Target casting something I can interrupt", function(self)
        B:SetSpellLook(shade.name, "interrupt", self:GetChecked() and true or nil)
        Changed()
    end)
    window:Hint(light.cast, "Shaded until your target casts a spell you can interrupt.")
    -- Grey at a stack count (armrule's idea, CurseForge, 31 Dec 2026), a
    -- row of its own (IconAuras.lua Stacked). (Not sooner under a health
    -- percent too, as asked: the game won't let the addon touch the cover
    -- in a fight, so the target's health can't change it.)
    light.stacks = T:Check(dialog, "Stacks", function(self)
        B:SetSpellLook(shade.name, "stacks", self:GetChecked() and (light.stacksAt.current or ns.LIGHT_STACKS[3]) or nil)
        Changed()
    end)
    window:Hint(light.stacks, "Grey once its debuff on your target has this many stacks, like Sunder Armor at 5."
        .. " Needs Show buff and debuff time on this bar. Works in combat.")
    light.stacksAt = T:Slider(dialog, "", ns.LIGHT_STACKS, 1, width - PANEL.unit - 6, function(value)
        if Look().stacks then
            B:SetSpellLook(shade.name, "stacks", value)
            Changed()
        end
    end, 0)
    local setStacks = light.stacksAt.Set
    function light.stacksAt:Set(value)
        setStacks(self, value)
        self.value:SetText(tostring(value))
    end
    window:Hint(light.stacksAt, function()
        if not light.stacks:GetChecked() then return "Tick Stacks first." end
        return "How many stacks it goes grey at."
    end)
    -- A buff you put on others (armrule's idea, CurseForge 100122705), then,
    -- while it's ticked, not on a PvP flagged player, and which classes.
    light.missing = T:Check(dialog, "Target missing this buff", function(self)
        B:SetSpellLook(shade.name, "missing", self:GetChecked() and true or nil)
        Changed()
    end)
    window:Hint(light.missing, "Grey until a friendly target is missing this buff. Out of combat only: in a fight the game hides their buffs.")
    light.noPvP = T:Check(dialog, "Not if PvP flagged", function(self)
        B:SetSpellLook(shade.name, "noPvP", self:GetChecked() and true or nil)
        Changed()
    end)
    window:Hint(light.noPvP, "Stays grey for a player flagged for PvP, so buffing them doesn't flag you.")
    light.classLabel = T:Text(dialog, "GameFontHighlight")
    light.classLabel:SetText("Only for")
    light.classes = {}
    for i, class in ipairs(ns.LIGHT_CLASSES) do
        local button = CreateFrame("Button", nil, dialog)
        button:SetSize(20, 20)
        button.class = class
        button.art = button:CreateTexture(nil, "ARTWORK")
        button.art:SetAllPoints()
        ns.ClassArt(button.art, class)
        button:SetScript("OnClick", function()
            local picked = " " .. (Look().classes or "") .. " "
            local at = picked:find(" " .. class .. " ", 1, true)
            if at then picked = picked:sub(1, at) .. picked:sub(at + #class + 1) else picked = picked .. class end
            B:SetSpellLook(shade.name, "classes", ns.LightClasses(picked))
            Changed()
        end)
        window:Hint(button, function()
            local called = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class:sub(1, 1) .. class:sub(2):lower()
            return called .. ": click the classes this buff is for. With none picked it's for every class."
        end)
        light.classes[i] = button
    end

    -- Shown for a spell on a Cooldowns or Utility bar, set as its look is.
    function light:Refresh(bar, name)
        local entry = ns.Spells:Find(name)
        local spell = not ns.AURA_BARS[bar] and entry and (entry.kind == "spell" or entry.kind == "rank") or false
        local look = ns.SpellLook(name) or {}
        local _, class = UnitClass("player")
        self.on = spell
        self.combo = spell and (class == "ROGUE" or class == "DRUID" or look.points ~= nil)
        self.points:SetChecked(look.points ~= nil)
        self.count:Set(look.points or ns.LIGHT_POINTS[3])
        self.count:SetUsable(look.points ~= nil)
        if look.points then self.less:SetSelected(look.less and "less" or "more") else self.less:SetSelected(self.less.selected or "more") end
        self.less:SetUsable(look.points ~= nil)
        -- (A warrior or rogue has no mana; one set already stays, so it can be unticked.)
        -- (Retail: any class with mana, so not a hunter, DK or DH. Audit 31 Dec 2026.)
        local hasMana = class ~= "WARRIOR" and class ~= "ROGUE"
        if ns.RETAIL then
            local ok, most = pcall(UnitPowerMax, "player", 0)
            hasMana = ok and issecretvalue ~= nil and not issecretvalue(most) and type(most) == "number" and most > 0
        end
        self.magic = spell and (hasMana or look.mana ~= nil)
        self.mana:SetChecked(look.mana ~= nil)
        self.manaAt:Set(look.mana or ns.LIGHT_MANA)
        self.manaAt:SetUsable(look.mana ~= nil)
        self.manaOver:SetSelected(look.manaOver and "over" or "under")
        self.manaOver:SetUsable(look.mana ~= nil)
        self.health:SetChecked(look.health ~= nil)
        self.at:Set(look.healthAt or ns.LIGHT_HEALTH[3])
        self.at:SetUsable(look.health ~= nil)
        self.healthOver:SetSelected(look.healthOver and "over" or "under")
        self.healthOver:SetUsable(look.health ~= nil)
        self.unit:SetSelected(look.health or self.unit.selected or "target")
        self.unit:SetUsable(look.health ~= nil)
        self.cast:SetChecked(look.interrupt == true)
        -- Stacks: not while it counts its ticks, which use the same spot on
        -- the icon (a DoT's ticks, not a debuff that stacks); one set
        -- already stays, so it can be unticked.
        self.stackable = spell and (not B:CountsTicks(bar, name) or look.stacks ~= nil)
        self.stacks:SetChecked(look.stacks ~= nil)
        self.stacksAt:Set(look.stacks or ns.LIGHT_STACKS[3])
        self.stacksAt:SetUsable(look.stacks ~= nil)
        self.buff = spell and (B:BuffsOthers(entry.spellID) or look.missing == true)
        self.missing:SetChecked(look.missing == true)
        self.noPvP:SetChecked(look.noPvP == true)
        for _, button in ipairs(self.classes) do
            local on = not look.classes or (" " .. look.classes .. " "):find(" " .. button.class .. " ", 1, true) ~= nil
            button.art:SetDesaturated(not on)
            button:SetAlpha(on and 1 or .35)
        end
    end
    -- Its rows from row on, those it shows; how many.
    function light:Place(At, row)
        local used = 0
        for _, part in ipairs({ self.points, self.count, self.less }) do part:SetShown(self.combo) end
        for _, part in ipairs({ self.health, self.healthOver, self.at, self.unit, self.cast }) do part:SetShown(self.on) end
        for _, part in ipairs({ self.mana, self.manaOver, self.manaAt }) do part:SetShown(self.magic) end
        for _, part in ipairs({ self.stacks, self.stacksAt }) do part:SetShown(self.stackable) end
        if self.combo then
            At(self.points, 16, row, 2)
            At(self.count, PANEL.light, row)
            At(self.less, PANEL.width - 16 - PANEL.unit, row)
            used = used + 1
        end
        if self.on then
            At(self.health, 16, row + used, 2)
            At(self.healthOver, PANEL.at, row + used)
            At(self.at, PANEL.light, row + used)
            At(self.unit, PANEL.width - 16 - PANEL.unit, row + used)
            used = used + 1
            if self.magic then
                At(self.mana, 16, row + used, 2)
                At(self.manaOver, PANEL.at, row + used)
                At(self.manaAt, PANEL.light, row + used)
                used = used + 1
            end
            At(self.cast, 16, row + used, 2)
            used = used + 1
            if self.stackable then
                At(self.stacks, 16, row + used, 2)
                At(self.stacksAt, PANEL.light, row + used)
                used = used + 1
            end
        end
        local open = self.buff and self.missing:GetChecked() or false
        self.missing:SetShown(self.buff)
        self.noPvP:SetShown(open)
        self.classLabel:SetShown(open)
        for _, button in ipairs(self.classes) do button:SetShown(open) end
        if self.buff then
            At(self.missing, 16, row + used, 2)
            used = used + 1
        end
        if open then
            At(self.noPvP, 250, row + used - 1, 2)
            At(self.classLabel, 16, row + used, 4)
            for i, button in ipairs(self.classes) do At(button, PANEL.at + (i - 1) * 28, row + used, 1) end
            used = used + 1
        end
        return used
    end
    return light
end

-- Hide with my pet and Only in instances (a player's idea: for single buffs,
-- not the whole bar), in a buff's own panel on a Buffs page, side by side
-- beside Only when missing in its row. Off unless ticked.
local AWAY_AFTER = " If you're in a fight, it changes once the fight ends."
local function PanelAway(window, dialog, shade, Changed)
    local B = ns.Bars
    local pet = T:Check(dialog, "Hide with my pet", function(self)
        B:SetHideWithPet(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(pet, "Hides this buff while your pet or demon is out." .. AWAY_AFTER)
    local inside = T:Check(dialog, "Only in instances", function(self)
        B:SetOnlyInInstances(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(inside, "Shows this buff only in dungeons, raids and battlegrounds, and hides it everywhere else." .. AWAY_AFTER)
    -- Hide in BGs (a CurseForge player's idea, 24 Dec 2026: Find Minerals
    -- and Find Herbs), in Dim until Warn at's row under Hide with my pet.
    local battle = T:Check(dialog, "Hide in BGs", function(self)
        B:SetHideInBattlegrounds(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(battle, "Hides this buff while you're in a battleground." .. AWAY_AFTER)
    shade.battle = battle
    -- Show each proc (was Show every copy; a player's report: Crusader on both weapons, two Holy
    -- Strengths, one icon), on Dim until Warn at's row: a Buffs bar's alone.
    -- Always clickable; ticked on a bar with Only show missing (which hides
    -- the buff while it's up), it asks first to turn that off (Squirt, 22
    -- Dec 2026: "a pop up pops up"), and Cancel leaves both as they were.
    local every = T:Check(dialog, "Show each proc", function(self)
        local bar, name = shade.bar, shade.name
        if self:GetChecked() and not B:EveryCopyUsable(bar) then
            self:SetChecked(false)
            window:Ask("Turn off Only show missing?", "Show each proc needs it off on this bar, so this buff shows while"
                .. " it's on you. Your other buffs then show while they're up too.", "Turn off", function()
                B:SetOption(bar, "onlyMissing", false)
                B:SetEveryCopy(bar, name, true)
                window:Refresh()
            end)
            return
        end
        B:SetEveryCopy(bar, name, self:GetChecked())
        Changed()
    end)
    window:Hint(every, function()
        local note = "Two icons when this buff is on you twice, like Holy Strength from Crusader on both weapons."
        if not B:EveryCopyUsable(shade.bar) then
            note = note .. " Ticking it asks to turn off Only show missing on this bar."
        elseif not ns.BuffBar:Packed(ns.BarData(shade.bar)) then
            note = note .. " It gets a second spot beside it for the other copy."
        end
        return note
    end)
    return pet, inside, every
end

-- A Cooldowns or Utility bar's tick count (Count ticks on a spell's icon,
-- Squirt's, 14 Nov 2026): where on the icon, from 1, on the edge, its size
-- and colour, as the Debuffs page has under its options. Here, beside and
-- under a ticked Count ticks, for every icon counting ticks on that bar
-- (the hovers say so): two more rows on the bar's page would leave a full
-- bar no room for its spell list.
local function PanelTickLook(window, dialog, shade, Changed)
    local B = ns.Bars
    local function Set(field, value)
        B:SetOption(shade.bar, field, value)
        Changed()
    end
    local function Every() return " on each icon counting ticks on " .. ns.BAR_NAMES[shade.bar] end
    -- The seven spots across the panel, each as wide as its name needs.
    local items = { fit = true }
    for _, key in ipairs(ns.TICK_AT_KEYS) do items[#items + 1] = { key = key, label = ns.TICK_AT_NAMES[key] } end
    local at = T:Segmented(dialog, items, PANEL.width - 32, function(key) Set("tickAt", key) end)
    for _, button in ipairs(at.buttons) do
        window:Hint(button, function() return "Where the tick count sits" .. Every() .. "." .. (TICK_AT_MORE[button.key] or "") end)
    end
    local from = T:Check(dialog, "Start at 1", function(self) Set("tickFrom", self:GetChecked() and 1 or 0) end)
    window:Hint(from, TICK_FROM_NOTE)
    local edge = T:Check(dialog, "On the edge", function(self) Set("tickEdge", self:GetChecked()) end)
    window:Hint(edge, TICK_EDGE_NOTE)
    -- Its size (a share, "100%"), then its colour: one swatch that opens the colours.
    local sizeLabel = T:Text(dialog, "GameFontHighlight")
    sizeLabel:SetText("Count size")
    local size = T:Slider(dialog, "", ns.TICK_SIZE, 10, 250, function(value) B:SetOption(shade.bar, "tickSize", value) end, 0)
    size.value:SetWidth(36)
    local set = size.Set
    function size:Set(value)
        set(self, value)
        self.value:SetText(value .. "%")
    end
    window:Hint(size, function() return "How big the tick count is" .. Every() .. ": 100% follows the icon's size." end)
    local colour = T:Text(dialog, "GameFontHighlight")
    colour:SetText("Colour")
    local choice = TickColour(window, dialog, shade)
    return { at = at, from = from, edge = edge, sizeLabel = sizeLabel, size = size, colour = colour, choice = choice }
end

-- Glow size, right under Glow while active and shown with it: how big the
-- glow is, a percent of its usual size. The profile's, for every buff that
-- glows, not this one's alone; greyed while this one's tick is off or greyed.
local function PanelGlowSize(window, dialog, shade, Changed)
    local B = ns.Bars
    local function Usable() return B:ActiveUsable(shade.bar, shade.name) and B:GlowsActive(shade.bar, shade.name) end
    local label = T:Text(dialog, "GameFontHighlight")
    label:SetText("Glow size")
    local size = T:Slider(dialog, "", ns.GLOW_ACTIVE_SIZE, 10, PANEL.width - 16 - PANEL.at, function(value)
        if Usable() then B:SetGlowActiveSize(value) end
        Changed() -- (greyed, it shows the kept size again)
    end, 0)
    size.value:SetWidth(36)
    local set = size.Set
    function size:Set(value)
        set(self, value)
        self.value:SetText(value .. "%")
    end
    window:Hint(size, function()
        if not B:ActiveUsable(shade.bar, shade.name) then return ActiveNote(shade.bar, shade.name) end
        if not B:GlowsActive(shade.bar, shade.name) then return "Tick Glow while active first: this sizes its glow." end
        return "How big Glow while active's glow is, on every buff and debuff, not only this one. 100% is normal."
    end)
    return label, size, Usable
end

-- A sound's picker: the sound's name between two arrows, which step through
-- every one of the pulse's sounds (not None: unticked is none) and play each
-- one; its name opens every group (T:SoundMenu). Get gives the sound ticked (nil while unticked), Set
-- keeps a new one, and greyed says what to tick first.
local function SoundPicker(window, dialog, Get, Set, greyed)
    local picker = CreateFrame("Frame", nil, dialog, "BackdropTemplate")
    picker:SetSize(PANEL.sound, 20)
    T:Flat(picker, T.FIELD, T.CONTROL_BORDER)
    local function Step(by)
        local now = Get()
        if not now then return end
        local key = ns.SoundStep(now, by, false)
        Set(key)
        ns.Pulse:PlaySound(key)
    end
    picker.back = T:Square(picker, "<")
    picker.back:SetPoint("LEFT", 1, 0)
    picker.back:SetScript("OnClick", function() Step(-1) end)
    picker.next = T:Square(picker, ">")
    picker.next:SetPoint("RIGHT", -1, 0)
    picker.next:SetScript("OnClick", function() Step(1) end)
    picker.play = CreateFrame("Button", nil, picker)
    picker.play:SetSize(PANEL.sound - 2 * 18 - 8, 18)
    picker.play:SetPoint("CENTER")
    picker.play:SetScript("OnClick", function()
        local now = Get()
        if not now then return end
        T:SoundMenu(picker, now, function(key)
            Set(key)
            ns.Pulse:PlaySound(key)
        end, false)
    end)
    picker.name = T:Text(picker.play, "GameFontHighlightSmall")
    picker.name:SetPoint("CENTER")
    picker.name:SetJustifyH("CENTER")
    T:DropMark(picker.play, picker.name)
    for _, button in ipairs({ picker.back, picker.play, picker.next }) do
        window:Hint(button, function()
            if not picker.usable then return greyed() end
            return "The sound it plays. The arrows play each sound in turn, and clicking the name shows them all in groups."
        end)
    end
    -- Its sound's name, greyed until it's ticked.
    function picker:Paint(key, usable)
        self.name:SetText(ns.PULSE_SOUND_NAMES[key] or "")
        self:SetAlpha(usable and 1 or .45)
        self.usable = usable
        if not usable then T:CloseSoundMenu(self) end -- (unticked: its menu goes too)
    end
    return picker
end

-- Sound when the buff ends: its words follow the bar's kind.
local function EndLabel(bar)
    return ns.BAR_KIND[bar] == "debuff" and "Sound when the debuff ends" or "Sound when the buff ends"
end

-- Play a sound (a player's idea), in a buff's or debuff's own panel, right
-- under Glow while active: its tick, then beside it its sound (SoundPicker),
-- greyed until ticked.
local function PanelSound(window, dialog, shade, Changed)
    local B = ns.Bars
    local tick = T:Check(dialog, "Play a sound", function(self)
        if B:SetAuraSound(shade.bar, shade.name, self:GetChecked() and "chime" or nil) and self:GetChecked() then
            ns.Pulse:PlaySound("chime")
        end
        Changed()
    end)
    window:Hint(tick, function()
        if ns.BAR_KIND[shade.bar] == "debuff" then
            return "Plays a sound when this debuff lands on your target, in combat too. Another player's copy also sets it off."
        end
        if B:MineOnly(shade.bar, shade.name) then
            return "Plays a sound when you put this buff on yourself. With Mine only ticked, out of combat only."
        end
        return "Plays a sound when this buff lands on you, in combat too. Another player's copy also sets it off."
    end)
    -- Mine only (Oleg's ask, Squirt's yes): a buff's alone, beside the sound
    -- in its row (a row of its own would leave the Buffs page's fullest panel
    -- taller than the window), greyed until Play a sound or Sound when the
    -- buff ends is ticked, and for both. Off unless ticked.
    local mine = T:Check(dialog, "Mine only", function(self)
        B:SetMineOnly(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(mine, function()
        local why = " It only works out of combat, since the addon can't see your own buffs during a fight."
        if not (B:AuraSound(shade.bar, shade.name) or B:EndSound(shade.bar, shade.name)) then
            return "Tick Play a sound or Sound when the buff ends first." .. why
        end
        return "Plays the sound only when the buff is yours, never for another player's same buff." .. why
    end)
    local picker = SoundPicker(window, dialog, function() return B:AuraSound(shade.bar, shade.name) end, function(key)
        B:SetAuraSound(shade.bar, shade.name, key)
        Changed()
    end, function() return "Tick Play a sound first, then pick its sound here." end)
    return tick, picker, mine
end

-- Sound when the buff ends (a player's idea, for a Paladin's seal; Squirt's
-- yes, 6 Dec 2026): a row of its own right under Play a sound, its tick and
-- beside it its own sound (SoundPicker), greyed until ticked. Either can be
-- ticked without the other. "debuff" in its words on a Debuffs bar.
local function PanelEndSound(window, dialog, shade, Changed)
    local B = ns.Bars
    local tick = T:Check(dialog, EndLabel("buff"), function(self)
        if B:SetEndSound(shade.bar, shade.name, self:GetChecked() and "chime" or nil) and self:GetChecked() then
            ns.Pulse:PlaySound("chime")
        end
        Changed()
    end)
    window:Hint(tick, function()
        if ns.BAR_KIND[shade.bar] == "debuff" then
            return "Plays a sound when this debuff ends on your target, in combat too. Another player's copy also sets it off."
        end
        if B:MineOnly(shade.bar, shade.name) then
            return "Plays a sound when your own buff ends. With Mine only ticked, out of combat only."
        end
        return "Plays a sound when this buff ends on you, in combat too. Another player's copy also sets it off."
    end)
    local picker = SoundPicker(window, dialog, function() return B:EndSound(shade.bar, shade.name) end, function(key)
        B:SetEndSound(shade.bar, shade.name, key)
        Changed()
    end, function() return "Tick " .. EndLabel(shade.bar) .. " first, then pick its sound here." end)
    return tick, picker
end

-- Warn at N seconds left (a player's idea: Siphon Life with 3 seconds left,
-- Demon Armor with 10 minutes left), on the Buffs and Debuffs pages: Off,
-- then each time offered, as pills (1s .. 10m).
local function WarnLength(seconds)
    if seconds >= 60 then
        local minutes = math.floor(seconds / 60)
        return ("%d %s"):format(minutes, minutes == 1 and "minute" or "minutes")
    end
    return ("%d %s"):format(seconds, seconds == 1 and "second" or "seconds")
end

local function WarnNote(bar, name, seconds)
    local buff = ns.BAR_KIND[bar] == "buff" -- (Buffs 2 too)
    if not ns.Bars:WarnUsable(bar, name) then
        if ns.BarData(bar).onlyMissing then
            return "Not with Only show missing: a buff has no icon while it's on you, so nothing to warn on."
        end
        return "Not for a buff shown Only when missing: it has no icon while it's on you, so nothing to warn on."
    end
    if seconds == 0 then return "No warning: its countdown stays as it is." end
    local text = "Its countdown turns red with " .. WarnLength(seconds) .. " left"
    -- A hand entry's spot is the addon's own: no red edge (that's an aura's).
    local entry = ns.Spells:Find(name)
    if entry and entry.hand then
        if buff and ns.BuffBar:Fixed(ns.BarData(bar)) then text = text .. ". Out of combat its icon glows too" end
    elseif ns.BuffBar:Fixed(ns.BarData(bar)) then
        text = text .. ", with a red edge round its icon" .. (buff and ". Out of combat its icon glows too" or "")
    else
        text = text .. ". Tick Show missing " .. (buff and "buffs" or "debuffs") .. " greyed for a red edge round its icon too"
    end
    return text .. "."
end

local function PanelWarn(window, dialog, shade)
    local items = { { key = 0, label = "Off" } }
    for _, seconds in ipairs(ns.WARN_SECONDS) do
        items[#items + 1] = { key = seconds, label = seconds >= 60 and ("%dm"):format(math.floor(seconds / 60)) or (seconds .. "s") }
    end
    local warn = T:Segmented(dialog, items, PANEL.width - 16 - PANEL.at, function(seconds)
        ns.Bars:SetWarnAt(shade.bar, shade.name, seconds)
        window:Refresh()
    end)
    for _, button in ipairs(warn.buttons) do
        window:Hint(button, function() return WarnNote(shade.bar, shade.name, button.key) end)
    end
    local label = T:Text(dialog, "GameFontHighlight")
    label:SetText("Warn at")
    return label, warn
end

-- Dim until Warn at (a player's idea: Moonfire's icon not ticking down all
-- 12 seconds), right under Warn at on the Buffs and Debuffs pages: greyed
-- with why where it can't show, kept as ticked.
local function DimNote(bar, name)
    local B = ns.Bars
    if not B:WarnUsable(bar, name) then
        if ns.BarData(bar).onlyMissing then
            return "Not with Only show missing: a buff has no icon while it's on you, so nothing to dim."
        end
        return "Not for a buff shown Only when missing: it has no icon while it's on you, so nothing to dim."
    end
    if ns.BAR_KIND[bar] == "buff" and not B:ActiveUsable(bar, name) then
        return "Not for weapon enchants."
    end
    if not ns.BuffBar:Fixed(ns.BarData(bar)) then
        local word = ns.AURA_BARS[bar] and ns.AURA_BARS[bar].word or "buff"
        return "Tick Show missing " .. word .. "s greyed first: the dimmed icon needs a spot of its own."
    end
    if not B:IconWarns(bar, name) then return "Pick a Warn at time first: its icon lights up from then." end
    return "Its icon stays dark while the buff is up, then lights up with its countdown at the Warn at time."
end

local function PanelDim(window, dialog, shade, Changed)
    local dim = T:Check(dialog, "Dim until Warn at", function(self)
        ns.Bars:SetDimUntilWarn(shade.bar, shade.name, self:GetChecked())
        Changed()
    end)
    window:Hint(dim, function() return DimNote(shade.bar, shade.name) end)
    return dim
end

-- Colour by time left (a player's idea: a dot's countdown green, then
-- yellow, then red as it runs out; set in each spell's own box, not Icon
-- details: Squirt's ask, 23 Nov 2026), wherever Warn at is: its tick on Glow
-- when missing's row, right of it, and while it's ticked one row under it:
-- the first colour, the first time, the middle colour, the second time and
-- the last colour, left to right as a countdown runs down. Ticked, it starts
-- at 10 and 5 seconds, green, yellow and red (ns.TIME_DEFAULT). Each time
-- stops a second short of the other and never moves it (Squirt's test of
-- the Look page's first version, 23 Nov 2026). Kept for this entry on this
-- bar alone (Bars.lua B:SetTimeColours).
local TIME = { swatch = 20, arrow = 12, slider = 104, gap = 6 }

local function TimeNote(bar, name)
    if not ns.Bars:WarnUsable(bar, name) then
        if ns.BarData(bar).onlyMissing then
            return "Not with Only show missing: a buff has no icon while it's on you, so no countdown to colour."
        end
        return "Not for a buff shown Only when missing: it has no icon while it's on you, so no countdown to colour."
    end
    if not ns.BarData(bar).showTimer then return "Show countdown numbers is off on this bar, so no countdown to colour." end
    return "Its countdown changes colour at the two times you pick below. Warn at's red takes over if set."
end

-- The tick and its row: row.tick, row.parts (the five, left to right);
-- row:Refresh() shows them as kept, row:Place(line) puts the tick on that
-- row and, while it's ticked, the colours and times on the next (1 back
-- when they took a row, else 0); row:SetShown(on) shows or hides it all.
-- With the bar's countdown numbers off there's nothing to colour: the tick
-- is greyed (usable while ticked, to untick it) and the row stays shut, so
-- the box is no taller.
local function PanelTime(window, dialog, shade, Changed)
    local B = ns.Bars
    local row = {}
    local function Now() return B:TimeColours(shade.bar, shade.name) or ns.TIME_DEFAULT end
    local function Numbers() return ns.BarData(shade.bar).showTimer and true or false end
    local function Usable() return B:WarnUsable(shade.bar, shade.name) and Numbers() end
    local function Note() return TimeNote(shade.bar, shade.name) end
    -- One of its five changed (at), the rest as kept.
    local function Set(at, value)
        local colours = {}
        for i, kept in ipairs(Now()) do colours[i] = kept end
        colours[at] = value
        B:SetTimeColours(shade.bar, shade.name, colours)
        Changed()
    end
    row.tick = T:Check(dialog, "Colour by time left", function(self)
        B:SetTimeColours(shade.bar, shade.name, self:GetChecked() and ns.TIME_DEFAULT or nil)
        Changed()
    end)
    window:Hint(row.tick, Note)
    -- A colour's swatch, opening the colours (Custom first, kept as "#rrggbb").
    local function Colour(at, about, note)
        local choice = ns.ColourChoice(window, dialog, TIME.swatch, {
            keys = ns.TIME_COLOUR_KEYS,
            colourOf = ns.TimeColour,
            chosen = function()
                local key = Now()[at]
                return ns.TIME_COLOURS[key] and key or ns.CUSTOM
            end,
            shown = function() return ns.TimeColour(Now()[at]) end,
            pick = function(key) Set(at, key) end,
            note = function(key) return ns.TIME_COLOUR_NAMES[key] .. note end,
            about = function() return Usable() and about or Note() end,
            custom = function()
                local key = Now()[at]
                return ns.TIME_COLOURS[key] and "" or tostring(key):sub(2)
            end,
            setCustom = function(hex) Set(at, "#" .. hex) end,
            restore = function(key, hex)
                if key == ns.CUSTOM then key = ns.Hex(hex) and ("#" .. ns.Hex(hex)) or ns.TIME_DEFAULT[at] end
                Set(at, key)
            end,
        })
        choice:SetMotionScriptsWhileDisabled(true)
        return choice
    end
    -- A time's slider, in whole seconds ("10s"): the first stops a second
    -- over the second, the second a second under the first.
    local function Step(at, about)
        local slider = T:Slider(dialog, "", ns.TIME_STEP, 1, TIME.slider, function(value)
            local now = Now()
            if at == 1 and value <= now[2] then value = math.min(ns.TIME_STEP[2], now[2] + 1) end
            if at == 2 and value >= now[1] then value = math.max(ns.TIME_STEP[1], now[1] - 1) end
            Set(at, value)
        end, 0)
        slider.value:SetWidth(30)
        local set = slider.Set
        function slider:Set(value)
            set(self, value)
            self.value:SetText(value .. "s")
        end
        window:Hint(slider, function() return Usable() and about(Now()) or Note() end)
        return slider
    end
    row.parts = {
        Colour(3, "This spell's countdown colour above the first time. Click for the colours.", " above the first time."),
        Step(1, function(now)
            return ("The first time: under %ds left this spell's countdown turns from the first colour to the middle one."):format(now[1])
        end),
        Colour(4, "This spell's countdown colour from the first time down to the second. Click for the colours.",
            " from the first time down to the second."),
        Step(2, function(now)
            return ("The second time: under %ds left this spell's countdown takes the last colour, to the end."):format(now[2])
        end),
        Colour(5, "This spell's countdown colour under the second time, to the end. Click for the colours.",
            " under the second time, to the end."),
    }
    -- (Its row open: ticked, with the bar's countdown numbers on.)
    local function Open() return row.tick:GetChecked() and Numbers() end
    function row:SetShown(on)
        self.tick:SetShown(on)
        for _, part in ipairs(self.parts) do part:SetShown(on and Open()) end
    end
    function row:Refresh()
        local kept = B:TimeColours(shade.bar, shade.name)
        local usable = Usable()
        self.tick:SetChecked(kept ~= nil)
        -- (Greyed where it can't show, unless ticked, so it can be unticked.)
        self.tick:SetUsable(usable or kept ~= nil)
        local now = Now()
        self.parts[2]:Set(now[1])
        self.parts[4]:Set(now[2])
        for i, part in ipairs(self.parts) do
            if i % 2 == 0 then
                part:SetUsable(usable)
            else
                part:Paint()
                part:SetEnabled(usable)
                part:SetAlpha(usable and 1 or .35)
            end
        end
    end
    function row:Place(At, line)
        At(self.tick, PANEL.away[1], line, 2)
        local open = Open()
        local x = PANEL.at
        for i, part in ipairs(self.parts) do
            part:SetShown(open)
            if open then At(part, x, line + 1) end
            x = x + (i % 2 == 1 and TIME.swatch + TIME.arrow or TIME.slider) + TIME.gap
        end
        return open and 1 or 0
    end
    return row
end

-- Which of its own ticks the entry has on its bar: Glow when missing on the
-- Buffs and Debuffs bars, Only when missing and Glow while active on Buffs,
-- Count ticks on Debuffs for one that ticks, Play a sound on both for one
-- with an aura; Count ticks for a spell whose debuff ticks, Show reagent
-- count for a spell that uses one, and Show the trap I last laid for a
-- trap, on Cooldowns and Utility. Each shown and set as its row in the list
-- is (Glow while active, Play a sound and the Cooldowns and Utility bars'
-- own have no row there). Hide with my pet and Only in instances are set
-- here too, and shown with Only when missing (shade:Refresh).
-- Cooldown only is a spell's on a Cooldowns or Utility bar showing buff and
-- debuff times (an item's icon shows none of its own), and stays there while
-- it's ticked on a bar that stopped showing them, so it can be unticked.
local function PaintTicks(shade, bar, name)
    local B = ns.Bars
    local aura, kind = ns.AURA_BARS[bar] ~= nil, ns.BAR_KIND[bar] -- (an extra bar goes by its kind)
    local entry = ns.Spells:Find(name)
    shade.glow:SetChecked(B:GlowsMissing(bar, name))
    shade.glow:SetUsable(B:MissingSpot(bar, name))
    shade.only:SetChecked(B:OnlyWhenMissing(bar, name))
    shade.only:SetUsable(not ns.BarData(bar).onlyMissing)
    shade.pet:SetChecked(B:HidesWithPet(bar, name))
    shade.inside:SetChecked(B:OnlyInInstances(bar, name))
    shade.battle:SetChecked(B:HidesInBattlegrounds(bar, name))
    -- Count ticks greyed while its icon can't count (its hover says why),
    -- unless it's ticked, so it can be unticked: on the Debuffs bar shared
    -- with another that's in the way, on a Cooldowns or Utility bar while
    -- the debuff's time isn't shown, or while this icon is left out of the
    -- times (Cooldown only).
    local counts = aura and not B:TickClash(bar, name)
        or not aura and ns.BarData(bar).showAuras == true and not ns.BarData(bar).onlyShort
            and not B:CooldownOnly(bar, name)
    shade.ticks:SetChecked(B:CountsTicks(bar, name))
    shade.ticks:SetUsable(shade.ticks:GetChecked() or counts)
    shade.active:SetChecked(B:GlowsActive(bar, name))
    shade.active:SetUsable(B:ActiveUsable(bar, name))
    shade.reagents:SetChecked(B:ShowsReagents(name))
    shade.others:SetChecked(B:HandOthers(bar, name))
    shade.trap:SetChecked(B:ShowsLastTrap(bar, name))
    shade.stance:SetChecked(B:LitInAnyStance())
    shade.coolOnly:SetChecked(B:CooldownOnly(bar, name))
    -- Play a sound, and its sound beside it (Chime until one's picked).
    local sound = B:AuraSound(bar, name)
    shade.sound:SetChecked(sound ~= nil)
    shade.soundPick:Paint(sound or "chime", sound ~= nil)
    -- Sound when the buff ends, and its own sound beside it, in the row
    -- under (its words follow the bar).
    local ends = B:EndSound(bar, name)
    shade.endSound.text:SetText(EndLabel(bar))
    shade.endSound:SetWidth(18 + (shade.endSound.text:GetStringWidth() or 0))
    shade.endSound:SetChecked(ends ~= nil)
    shade.endPick:Paint(ends or "chime", ends ~= nil)
    -- Mine only beside Play a sound, a Buffs bar's alone, greyed until either is ticked.
    shade.mine:SetChecked(B:MineOnly(bar, name))
    shade.mine:SetUsable((sound ~= nil or ends ~= nil) and B:MineOnlyUsable(bar, name))
    -- (On a Cooldowns or Utility bar a spell's alone, a fixed rank's too: an
    -- item puts no debuff on anyone.)
    local spell = entry and (entry.kind == "spell" or entry.kind == "rank")
    local ticks = B:TickPace(name) ~= nil and (kind == "debuff" or not aura and spell)
    -- Cooldown only: while this bar shows buff and debuff times for a spell's
    -- icon to be left out of, or while it's ticked already.
    local times = not aura and spell and (ns.BarData(bar).showAuras == true and not ns.BarData(bar).onlyShort
        or B:CooldownOnly(bar, name))
    return { aura and shade.glow or nil, kind == "buff" and shade.only or nil,
        ticks and shade.ticks or nil, aura and shade.active or nil,
        B:UsesReagent(bar, name) and shade.reagents or nil, kind == "buff" and entry and entry.hand and shade.others or nil,
        not aura and ns.Spells:Trap(name) and shade.trap or nil, aura and B:SoundUsable(bar, name) and shade.sound or nil,
        not aura and spell and B:AnyStance(entry) and shade.stance or nil, times and shade.coolOnly or nil }
end

-- Glow my action bars (a player's idea): a Buffs bar buff's own, the spell
-- whose buttons on your action bars glow while it's up, typed by name or ID
-- (Bars.lua B:SetCastGlow), Enter to keep it, emptied to clear it. Beside
-- it, how many buttons hold that spell now. In Glow while active's row, to
-- its right (shade:Refresh): no row of its own, so the Buffs page's fullest
-- panel still fits the window as it did.
local CAST = { at = 166, label = 86, box = 110 }
local function PanelCast(window, dialog, shade, Changed)
    local B = ns.Bars
    local label = T:Text(dialog, "GameFontHighlight")
    label:SetText("Action bars")
    local box = T:Input(dialog, "Spell to glow", CAST.box)
    local function Typed(self)
        if not shade.bar then return end
        local text = (self:GetText() or ""):match("^%s*(.-)%s*$")
        if text == (B:CastGlow(shade.bar, shade.name) or "") then return end
        local ok, said = B:SetCastGlow(shade.bar, shade.name, text)
        if not ok then window:Say(said) end
        Changed()
    end
    box:HookScript("OnEnterPressed", Typed)
    box:HookScript("OnEditFocusLost", Typed)
    window:Hint(box, function()
        if not B:CastGlowUsable(shade.bar, shade.name) then
            return "Not for a buff shown only while it's missing, or a weapon's enchant."
        end
        return "While this buff is up, your action bar buttons for this spell glow, in combat too. Type a spell, like Overpower,"
            .. " then press Enter. Empty it to stop."
    end)
    window:Hint(label, "While this buff is up, the buttons for the spell typed beside it glow on your action bars.")
    local found = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    found:SetWidth(PANEL.width - CAST.at - CAST.label - CAST.box - 6 - 16)
    found:SetJustifyH("LEFT")
    found:SetWordWrap(false)
    -- What's kept now, and how many of your buttons hold it.
    function box:Paint(bar, name)
        local spell, usable = B:CastGlow(bar, name), B:CastGlowUsable(bar, name)
        if not self:HasFocus() then
            self:SetText(spell or "")
            self.placeholder:SetShown(spell == nil)
        end
        self:SetEnabled(usable or spell ~= nil)
        self:SetAlpha((usable or spell ~= nil) and 1 or .35)
        local keys, count = ns.Keybinds, 0
        if spell and keys and keys.read then count = #keys:ButtonsHolding(spell) end
        found:SetText(not spell and "" or count == 0 and "None on bars" or count == 1 and "1 button" or (count .. " buttons"))
    end
    return label, box, found
end

-- Ignore range (Cptn's idea; Squirt, 22 Dec 2026: per icon, and the whole
-- bar from the same box): a spell's, on a Cooldowns or Utility bar, a row
-- of its own (shade:Refresh). This icon, then Whole bar beside it, which
-- ticks every icon on the bar (Bars.lua SpellState); while that's on,
-- this icon's own shows ticked and greyed.
local function PanelRange(window, dialog, shade, Changed)
    local B = ns.Bars
    local icon = T:Check(dialog, "Ignore range", function(self)
        B:SetRangeOff(shade.bar, shade.name, self:GetChecked())
        B:RefreshAll()
        Changed()
    end)
    window:Hint(icon, "This icon doesn't turn red while your target is out of its range.")
    local whole = T:Check(dialog, "Whole bar", function(self)
        B:SetOption(shade.bar, "ignoreRange", self:GetChecked())
        B:RefreshAll()
        Changed()
    end)
    window:Hint(whole, "No icon on this bar turns red while your target is out of range.")
    return icon, whole
end

-- Glow when ready (a CurseForge player's idea, 22 Dec 2026; Bars.lua
-- B:SetGlowReady): on a Cooldowns or Utility bar, between Ignore range and
-- Whole bar; on a Debuffs bar, beside Glow when missing, greyed till that's on.
local function PanelReady(window, dialog, shade, Changed)
    local B = ns.Bars
    local tick = T:Check(dialog, "Glow when ready", function(self)
        B:SetGlowReady(shade.bar, shade.name, self:GetChecked())
        B:RefreshAll()
        Changed()
    end)
    window:Hint(tick, function()
        if ns.BAR_KIND[shade.bar] == "debuff" then
            return "Glow when missing waits until this spell is off cooldown."
        end
        return "This icon glows while its spell is off cooldown."
    end)
    return tick
end

-- Only with talent and Hide with talent (Zero's idea, Squirt's yes 21 Dec
-- 2026; Bars.lua B:SetTalentRule): a row of its own under Icon size, on
-- every bar: which way, then the talent typed by name, Enter to keep it,
-- emptied to clear it. The way is greyed until a talent is kept.
local TALENT = { way = 170, box = 170, gap = 8 }
local function PanelTalent(window, dialog, shade, Changed)
    local B = ns.Bars
    local label = T:Text(dialog, "GameFontHighlight")
    label:SetText("Talent")
    window:Hint(label, "Show this icon only while you have a talent, or hide it while you do.")
    local way = T:Segmented(dialog, { { key = "only", label = "Only with" }, { key = "hide", label = "Hide with" } }, TALENT.way,
        function(key)
            B:SetTalentWay(shade.bar, shade.name, key)
            Changed()
        end)
    for _, button in ipairs(way.buttons) do
        window:Hint(button, function()
            if not B:TalentRule(shade.bar, shade.name) then return "Type a talent beside this first." end
            return button.key == "only" and "Shows this icon only while your spec has the talent."
                or "Hides this icon while your spec has the talent."
        end)
    end
    local box = T:Input(dialog, "Talent name", TALENT.box)
    local function Typed(self)
        if not shade.bar then return end
        local text = (self:GetText() or ""):match("^%s*(.-)%s*$")
        if text == (B:TalentRule(shade.bar, shade.name) or "") then return end
        local ok, said = B:SetTalentRule(shade.bar, shade.name, text)
        if not ok then window:Say(said) end
        Changed()
    end
    box:HookScript("OnEnterPressed", Typed)
    box:HookScript("OnEditFocusLost", Typed)
    window:Hint(box, "Type one of your talents, like Improved Succubus, then press Enter. Empty it to stop.")
    -- What's kept now.
    function box:Paint(bar, name)
        local talent, kept = B:TalentRule(bar, name)
        if not self:HasFocus() then
            self:SetText(talent or "")
            self.placeholder:SetShown(talent == nil)
        end
        way:SetSelected(kept)
        way:SetUsable(talent ~= nil)
    end
    return label, way, box
end

local function SpellPanel(window)
    local B = ns.Bars
    local shade = CreateFrame("Frame", nil, window)
    shade:SetPoint("TOPLEFT")
    shade:SetPoint("BOTTOMRIGHT", 0, ns.WINDOW_FOOTER or 28)
    -- Over the profile menu (60), under the tour (70) and Are you sure? (80).
    shade:SetFrameLevel(window:GetFrameLevel() + 64)
    shade:EnableMouse(true) -- nothing behind it can be clicked meanwhile
    local dim = shade:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, .45)
    shade:Hide()
    local dialog = CreateFrame("Frame", nil, shade, "BackdropTemplate")
    dialog:SetSize(PANEL.width, 300)
    dialog:SetPoint("CENTER", 0, -(ns.WINDOW_HEADER or 42) / 2)
    T:Flat(dialog, T.PANEL, T.CONTROL_BORDER)
    shade.dialog = dialog
    local title = T:Heading(dialog, "")
    title:SetPoint("TOPLEFT", 16, -16)
    local quiet = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    quiet:SetPoint("LEFT", title, "RIGHT", 8, 0)
    shade.title, shade.quiet = title, quiet
    local tray = CreateFrame("Frame", nil, dialog, "BackdropTemplate")
    tray:SetPoint("TOPLEFT", 16, -PANEL.tray[1])
    tray:SetSize(PANEL.width - 32, PANEL.tray[2])
    T:Flat(tray, T.FIELD, T.BORDER)
    shade.tray, shade.preview = tray, PanelIcon(tray)
    local function Changed() window:Refresh() end

    -- The rows, each a label at the left and its choices from PANEL.at,
    -- pitch apart (PANEL.row, closer in a box too tall: shade:Refresh).
    local top, pitch = -(PANEL.tray[1] + PANEL.tray[2] + 14), PANEL.row
    local function At(region, x, row, down)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", x, top - row * pitch - (down or 0))
    end
    local fontLabel = T:Text(dialog, "GameFontHighlight")
    fontLabel:SetText("Font")
    At(fontLabel, 16, 0, 4)
    shade.font = PanelFont(window, dialog, shade, Changed)
    At(shade.font, PANEL.at, 0)
    local sizeLabel = T:Text(dialog, "GameFontHighlight")
    sizeLabel:SetText("Size")
    At(sizeLabel, 16, 1, 4)
    shade.own, shade.size = PanelSize(window, dialog, shade, Changed)
    At(shade.own, PANEL.at, 1, 2)
    At(shade.size, PANEL.at + PANEL.own, 1)
    -- The icon's own size on this bar, under its countdown's.
    local iconLabel = T:Text(dialog, "GameFontHighlight")
    iconLabel:SetText("Icon size")
    At(iconLabel, 16, 2, 4)
    shade.ownIcon, shade.iconSize = PanelIconSize(window, dialog, shade, Changed)
    At(shade.ownIcon, PANEL.at, 2, 2)
    At(shade.iconSize, PANEL.at + PANEL.own, 2)
    shade.glow, shade.only, shade.ticks, shade.active, shade.reagents, shade.others, shade.trap, shade.stance, shade.coolOnly =
        PanelTicks(window, dialog, shade, Changed)
    shade.pet, shade.inside, shade.every = PanelAway(window, dialog, shade, Changed)
    shade.range, shade.rangeBar = PanelRange(window, dialog, shade, Changed)
    shade.ready = PanelReady(window, dialog, shade, Changed)
    shade.sound, shade.soundPick, shade.mine = PanelSound(window, dialog, shade, Changed)
    shade.endSound, shade.endPick = PanelEndSound(window, dialog, shade, Changed)
    shade.tickLook = PanelTickLook(window, dialog, shade, Changed)
    shade.glowSizeLabel, shade.glowSize, shade.glowSizeUsable = PanelGlowSize(window, dialog, shade, Changed)
    shade.warnLabel, shade.warn = PanelWarn(window, dialog, shade)
    shade.dim = PanelDim(window, dialog, shade, Changed)
    shade.time = PanelTime(window, dialog, shade, Changed)
    shade.light = PanelLight(window, dialog, shade, Changed)
    shade.castLabel, shade.cast, shade.castFound = PanelCast(window, dialog, shade, Changed)
    shade.talentLabel, shade.talentWay, shade.talent = PanelTalent(window, dialog, shade, Changed)
    local note = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    note:SetWidth(PANEL.width - 32)
    shade.note = note
    local done = T:Button(dialog, "Done", 90, 22)
    done:SetPoint("BOTTOMRIGHT", -16, 14)
    done:SetScript("OnClick", function() shade:Hide() end)
    window:Hint(done, "Close this panel.")
    local defaults = T:Button(dialog, "Defaults", 90, 22)
    defaults:SetPoint("RIGHT", done, "LEFT", -6, 0)
    defaults:SetScript("OnClick", function()
        B:ClearSpellLook(shade.name)
        B:SetOwnSize(shade.bar, shade.name, nil)
        Changed()
    end)
    window:Hint(defaults, "Resets this spell's countdown font and size and its icon size. Its ticks stay.")
    shade.done, shade.defaults = done, defaults
    window:HookScript("OnHide", function() shade:Hide() end)

    -- The choices as they are now: its own ticks in rows under the size,
    -- the note under them, and the panel as tall as they need. Gone with
    -- its entry (taken off the bar). closer: its rows' pitch, when laid out
    -- again closer to fit the window (below); else PANEL.row.
    function shade:Refresh(closer)
        local bar, name = self.bar, self.name
        if not (bar and name and B:Index(bar, name)) then return self:Hide() end
        pitch = type(closer) == "number" and closer or PANEL.row
        At(fontLabel, 16, 0, 4)
        At(self.font, PANEL.at, 0)
        At(sizeLabel, 16, 1, 4)
        At(self.own, PANEL.at, 1, 2)
        At(self.size, PANEL.at + PANEL.own, 1)
        At(iconLabel, 16, 2, 4)
        At(self.ownIcon, PANEL.at, 2, 2)
        At(self.iconSize, PANEL.at + PANEL.own, 2)
        local entry = ns.Spells:Find(name)
        self.label = entry and entry.name or name
        title:SetText(((entry and (entry.shown or entry.name)) or name):upper())
        quiet:SetText("on " .. ns.BAR_NAMES[bar])
        local look = ns.SpellLook(name) or {}
        self.font:SetSelected(look.font or "look")
        self.own:SetChecked(look.size ~= nil)
        self.size:Set(look.size or ns.Get("countdownSize"))
        self.size:SetUsable(look.size ~= nil)
        -- Its icon's own size: kept on a packed bar, but greyed there.
        local ownSize, sizable = ns.OwnSize(bar, name), B:OwnSizeUsable(bar)
        self.ownIcon:SetChecked(ownSize ~= nil)
        self.ownIcon:SetUsable(sizable)
        self.iconSize:Set(ownSize or ns.ICON_SIZE[3])
        self.iconSize:SetUsable(sizable and ownSize ~= nil)
        local shown = PaintTicks(self, bar, name)
        -- Its talent (Only with, Hide with) in a row of its own under Icon size.
        At(self.talentLabel, 16, 3, 4)
        At(self.talentWay, PANEL.at, 3)
        At(self.talent, PANEL.at + TALENT.way + TALENT.gap, 3)
        self.talent:Paint(bar, name)
        local rows = 4
        -- Warn at, on the Buffs and Debuffs pages, under the size, and Dim
        -- until Warn at right under it.
        local aura = ns.AURA_BARS[bar] ~= nil
        self.warnLabel:SetShown(aura)
        self.warn:SetShown(aura)
        self.dim:SetShown(aura)
        self.every:SetShown(false) -- (shown below, on a Buffs bar)
        self.battle:SetShown(false) -- (and Hide in BGs)
        -- Colour by time left wherever Warn at is: its tick on Glow when
        -- missing's row (on Dim until Warn at's while that one isn't
        -- shown), and its colours and times right under it while ticked.
        local time = self.time
        if aura then time:Refresh() end
        time:SetShown(aura)
        if aura then
            At(self.warnLabel, 16, rows, 4)
            At(self.warn, PANEL.at, rows)
            self.warn:SetSelected(B:WarnAt(bar, name) or 0)
            self.warn:SetUsable(B:WarnUsable(bar, name))
            rows = rows + 1
            At(self.dim, 16, rows, 2)
            self.dim:SetChecked(B:DimsUntilWarn(bar, name))
            self.dim:SetUsable(B:DimUsable(bar, name))
            -- Show every copy at the end of Dim until Warn at's row, a Buffs bar's.
            local buff = ns.BAR_KIND[bar] == "buff"
            self.every:SetShown(buff)
            self.battle:SetShown(buff) -- (Hide in BGs between them, under Hide with my pet)
            if buff then
                At(self.battle, PANEL.away[1], rows, 2)
                At(self.every, PANEL.away[2], rows, 2)
                self.every:SetChecked(B:EveryCopy(bar, name))
                self.every:SetUsable(true) -- (with Only show missing on, a tick asks first: PanelAway)
            end
            -- Glow when ready in the same spot on a Debuffs bar, greyed till Glow when missing is on.
            if ns.BAR_KIND[bar] == "debuff" then
                At(self.ready, PANEL.away[2], rows, 2)
                self.ready:SetChecked(B:GlowReady(bar, name))
                self.ready:SetUsable(B:GlowsMissing(bar, name) or B:GlowReady(bar, name))
            end
            rows = rows + 1
            if shown[1] ~= self.glow then rows = rows + time:Place(At, rows - 1) end
        end
        -- Ignore range, on a Cooldowns or Utility page, in the row under the
        -- talent: this icon, then the whole bar beside it.
        local found = ns.Spells:Find(name)
        local ranged = not aura and found ~= nil and (found.kind == "spell" or found.kind == "rank")
        self.range:SetShown(ranged)
        self.rangeBar:SetShown(ranged)
        if ranged then
            At(self.range, 16, rows, 2)
            At(self.rangeBar, PANEL.away[2], rows, 2)
            local whole = ns.BarData(bar).ignoreRange == true
            self.range:SetChecked(whole or B:RangeOff(bar, name))
            self.range:SetUsable(not whole)
            self.rangeBar:SetChecked(whole)
            At(self.ready, PANEL.away[1], rows, 2)
            self.ready:SetChecked(B:GlowReady(bar, name))
            self.ready:SetUsable(true)
            rows = rows + 1
        end
        -- (Glow when ready: a Debuffs bar's in Dim until Warn at's row, above.)
        self.ready:SetShown(ranged or ns.BAR_KIND[bar] == "debuff")
        -- (Which of them this entry has, as PaintTicks gives them back: in
        -- any of its places, and it leaves gaps for the ones it hasn't.)
        local has = {}
        for _, tick in pairs(shown) do has[tick] = true end
        for _, tick in ipairs({ self.glow, self.only, self.active, self.sound, self.coolOnly, self.ticks, self.reagents, self.others,
            self.trap, self.stance }) do
            local on = has[tick] == true
            tick:SetShown(on)
            if on then
                At(tick, 16, rows, 2)
                rows = rows + 1
            end
            if tick == self.glow and on and aura then rows = rows + time:Place(At, rows - 1) end
            -- Hide with my pet and Only in instances beside Only when missing
            -- in its row, shown with it (a Buffs bar's): no row of their own,
            -- so the Buffs page's tallest panel still fits the window.
            if tick == self.only then
                self.pet:SetShown(on)
                self.inside:SetShown(on)
                if on then
                    At(self.pet, PANEL.away[1], rows - 1, 2)
                    At(self.inside, PANEL.away[2], rows - 1, 2)
                end
            end
            -- Glow size in the row under Glow while active, shown with it.
            if tick == self.active then
                -- (Action bars, beside it in its row, a Buffs bar's own.)
                local casting = on and ns.BAR_KIND[bar] == "buff"
                for _, part in ipairs({ self.castLabel, self.cast, self.castFound }) do part:SetShown(casting) end
                if casting then
                    At(self.castLabel, CAST.at, rows - 1, 4)
                    At(self.cast, CAST.at + CAST.label, rows - 1)
                    At(self.castFound, CAST.at + CAST.label + CAST.box + 6, rows - 1, 5)
                    self.cast:Paint(bar, name)
                end
                self.glowSizeLabel:SetShown(on)
                self.glowSize:SetShown(on)
                if on then
                    At(self.glowSizeLabel, 16, rows, 4)
                    At(self.glowSize, PANEL.at, rows)
                    self.glowSize:Set(ns.GlowActiveSize())
                    self.glowSize:SetUsable(self.glowSizeUsable())
                    rows = rows + 1
                end
            end
            -- Play a sound's sound, beside its tick in the same row.
            if tick == self.sound then
                self.soundPick:SetShown(on)
                if on then At(self.soundPick, PANEL.soundAt, rows - 1) end
                -- And Mine only after it, on a Buffs bar.
                local mine = on and ns.BAR_KIND[bar] == "buff"
                self.mine:SetShown(mine)
                if mine then At(self.mine, PANEL.mineAt, rows - 1, 2) end
                -- Sound when the buff ends in its own row right under, its
                -- sound beside it, wherever Play a sound shows (and the game
                -- can play one as an aura goes).
                local ends = on and B:EndSoundUsable(bar, name)
                self.endSound:SetShown(ends)
                self.endPick:SetShown(ends)
                if ends then
                    At(self.endSound, 16, rows, 2)
                    At(self.endPick, PANEL.endAt, rows)
                    rows = rows + 1
                end
            end
            -- A ticked Count ticks on a Cooldowns or Utility bar: its bar's
            -- tick count, Start at 1 and On the edge beside it, the spots
            -- in the row under, then its size and colour.
            if tick == self.ticks then
                local look, counting = self.tickLook, on and not aura and tick:GetChecked()
                for _, part in pairs(look) do part:SetShown(counting) end
                if counting then
                    local data = ns.BarData(bar)
                    At(look.from, 150, rows - 1, 2)
                    At(look.edge, 270, rows - 1, 2)
                    At(look.at, 16, rows)
                    At(look.sizeLabel, 16, rows + 1, 4)
                    At(look.size, PANEL.at, rows + 1)
                    At(look.colour, 360, rows + 1, 4)
                    At(look.choice, 410, rows + 1)
                    look.at:SetSelected(data.tickAt)
                    look.from:SetChecked(data.tickFrom == 1)
                    look.edge:SetChecked(data.tickEdge == true)
                    look.size:Set(data.tickSize)
                    look.choice:Paint()
                    rows = rows + 2
                end
            end
        end
        -- Light up when's rows, a spell's on a Cooldowns or Utility bar, under its ticks.
        self.light:Refresh(bar, name)
        rows = rows + self.light:Place(At, rows)
        note:SetText(PANEL_NOTE .. (aura and PANEL_AURAS or "") .. (ns.BarData(bar).showTimer and "" or PANEL_OFF))
        At(note, 16, rows, 4)
        local changed = look.font ~= nil or look.size ~= nil or ownSize ~= nil
        defaults:SetEnabled(changed)
        defaults:SetAlpha(changed and 1 or .45)
        -- As tall as its rows need. A box a touch taller than the window has
        -- room for gives up a few pixels under its note (PANEL.squeeze at
        -- most) to stay clear of the title bar and the footer. One taller
        -- still (the fullest, with Colour by time left's row open and Sound
        -- when the buff ends' row) is laid out again with its rows closer,
        -- no closer than PANEL.tight, so it fits.
        local tall = math.ceil(-top + rows * pitch + 4 + math.max(24, note:GetStringHeight() or 0) + 10 + 22 + 14)
        local room = math.floor((window:GetHeight() or 0) - (ns.WINDOW_HEADER or 42) - (ns.WINDOW_FOOTER or 28))
        if room > 0 and tall - PANEL.squeeze > room and pitch > PANEL.tight and rows > 0 then
            return self:Refresh(math.max(PANEL.tight, pitch - math.ceil((tall - PANEL.squeeze - room) / rows)))
        end
        dialog:SetHeight(room > 0 and math.max(tall - PANEL.squeeze, math.min(tall, room)) or tall)
        PaintPanelIcon(self.preview, bar, name)
    end
    -- Open for an entry on a bar: the preview's cooldown starts part way round.
    function shade:Open(bar, name)
        self.bar, self.name = bar, name
        self:Show()
        self.preview.cooldown:SetCooldown(GetTime() - 10, PANEL_TIME)
        self:Refresh()
    end
    return shade
end

-- Hide when (a player's idea): a small pop-up from the Hide when button
-- beside a bar's Out of combat choice. Out of combat the bar also hides
-- while you're mounted, on a flight path, resting, in a stance or form
-- (any, or those picked) or have no target, whichever are ticked: when any
-- of them is so, or only while all are. Each bar its own, all off unless
-- ticked (Bars.lua B:HideWhen). A window pop-up (ns.PagePopup): one at a
-- time, gone on Escape, a click elsewhere, another page or the window
-- closing. Made the first time it opens.
local HIDE = { width = 300, row = 22, col = 150, pick = { 28, 164 }, pills = 190 }
local HIDE_TICKS = {
    { "hideMounted", "Mounted", "Hides this bar while you're on a mount." },
    { "hideTaxi", "On a flight path", "Hides this bar while you fly on a flight path." },
    { "hideResting", "Resting", "Hides this bar while you're resting, in an inn or a city." },
    { "hideNoTarget", "No target", "Hides this bar while you have nothing targeted." },
    -- (a player's idea, CurseForge 100094357: no target, a friendly or a dead one)
    { "hideNoEnemy", "No attackable target", "Hides this bar while nothing you can attack is targeted: no target, a friendly one or a dead one." },
    -- (the same player's second idea: shown again once you can reach it)
    { "hideRange", "Target out of range", "Hides this bar while your target is out of range of every spell on it. It shows once one can reach. Out of combat only." },
}
-- Retail's Skyriding (Squirt, 31 Dec 2026), there only (Forever has none):
-- hide a bar while on a Skyriding mount, or (Not Skyriding) keep a bar of
-- your Skyriding abilities for then alone, in a fight too.
if ns.RETAIL then
    HIDE_TICKS[#HIDE_TICKS + 1] = { "hideSkyriding", "Skyriding", "Hides this bar while you're on a Skyriding mount." }
    HIDE_TICKS[#HIDE_TICKS + 1] = { "onlySkyriding", "Not Skyriding", "Hides this bar whenever you're not on a Skyriding mount,"
        .. " in combat too. Make a bar for your Skyriding abilities and tick this: it shows only while you skyride." }
end
HIDE.paired = 4 -- (the first four two to a row)
HIDE.rows = HIDE.paired / 2 + #HIDE_TICKS - HIDE.paired
function ns.HideWhenPopup(window)
    local B = ns.Bars
    local popup = ns.PagePopup(window, HIDE.width, 200)
    local title = T:Heading(popup, "Hide when")
    title:SetPoint("TOPLEFT", 10, -10)
    local about = T:Text(popup, "GameFontHighlightSmall", T.MUTED)
    about:SetPoint("TOPLEFT", 10, -30)
    about:SetText("Out of combat, this bar also hides while:")
    window:Hint(popup, "More times this bar hides out of combat.")
    local function Data() return ns.BarData(popup.bar) end
    local function Set(field, value)
        B:SetOption(popup.bar, field, value)
        window:Refresh()
        popup:Refresh()
    end
    popup.ticks = {}
    -- The short ones two to a row; the long ones after them (No attackable
    -- target, Target out of range) a row each, so neither runs into another.
    for i, spec in ipairs(HIDE_TICKS) do
        local check = T:Check(popup, spec[2], function(self) Set(spec[1], self:GetChecked()) end)
        local row = i <= HIDE.paired and math.floor((i - 1) / 2) or HIDE.paired / 2 + i - HIDE.paired - 1
        check:SetPoint("TOPLEFT", (i <= HIDE.paired and i % 2 == 0) and HIDE.col or 10, -52 - row * HIDE.row)
        window:Hint(check, spec[3])
        popup.ticks[spec[1]] = check
    end
    -- In a stance or form: its words follow the class (ns.SwapWords), and
    -- with more than one, the ones you know under it to pick from (none
    -- picked: nothing hides yet, Squirt 3 Dec 2026).
    local form = T:Check(popup, "In a form", function(self) Set("hideForm", self:GetChecked()) end)
    form:SetPoint("TOPLEFT", 10, -52 - HIDE.rows * HIDE.row) -- (the row under the ticks)
    popup.ticks.hideForm = form
    local function Words() return ns.SwapWords() end
    window:Hint(form, function()
        local words = Words()
        if words.one then return "Hides this bar while you're in " .. words.one .. "." end
        return "Hides this bar while you're in a " .. words.what .. ". Tick the ones below to pick which."
    end)
    popup.forms = {}
    local function Picked()
        local set = {}
        for n in Data().hideForms:gmatch("%d+") do set[tonumber(n)] = true end
        return set
    end
    local function Pick(list, on)
        local set, picked = Picked(), {}
        set[list] = on or nil
        for n in pairs(set) do picked[#picked + 1] = n end
        Set("hideForms", ns.HideForms(table.concat(picked, ",")))
    end
    local function FormTick(i)
        if popup.forms[i] then return popup.forms[i] end
        local check = T:Check(popup, "", function(self) Pick(self.form, self:GetChecked()) end)
        window:Hint(check, function()
            if not Data().hideForm then return "Tick " .. form.text:GetText() .. " first." end
            return "Hides this bar in " .. (check.text:GetText() or "this") .. "."
        end)
        popup.forms[i] = check
        return check
    end
    -- Any of these or All of these.
    local matchLabel = T:Text(popup, "GameFontHighlight")
    matchLabel:SetText("Hide when")
    local items = {}
    for _, key in ipairs(ns.HIDE_MATCH) do items[#items + 1] = { key = key, label = ns.HIDE_MATCH_NAMES[key] } end
    local match = T:Segmented(popup, items, HIDE.pills, function(key) Set("hideMatch", key) end)
    window:Hint(match.buttons[1], "Hides the bar when any ticked one applies.")
    window:Hint(match.buttons[2], "Hides the bar only when all ticked ones apply, like mounted with no target.")
    -- Show in full on mouseover (BarExtras.lua): under Any or All, for this
    -- bar faded or hidden out of combat, by Out of combat or by these.
    local hover = T:Check(popup, "Show in full on mouseover", function(self) Set("mouseover", self:GetChecked()) end)
    window:Hint(hover, "Out of combat, while this bar is faded or hidden, it shows in full while your mouse is over its spot."
        .. " It still lets clicks through.")
    popup.ticks.mouseover = hover
    -- In combat (a player's idea, Zalik): the other way round, this bar
    -- faded or hidden in a fight. Show unless picked (Bars.lua B:UpdateShown).
    local combatLabel = T:Text(popup, "GameFontHighlight")
    combatLabel:SetText("In combat")
    local combatItems = {}
    for _, key in ipairs(ns.OUT_OF_COMBAT) do combatItems[#combatItems + 1] = { key = key, label = ns.OUT_OF_COMBAT_NAMES[key] } end
    local combat = T:Segmented(popup, combatItems, HIDE.pills, function(key) Set("combatMode", key) end)
    window:Hint(combat.buttons[1], "This bar shows in a fight as always.")
    window:Hint(combat.buttons[2], "This bar fades in a fight. It shows in full while unlocked and in Edit Mode.")
    window:Hint(combat.buttons[3], "This bar hides in a fight. It shows while unlocked and in Edit Mode.")
    popup.combat, popup.combatLabel = combat, combatLabel
    local back = T:Text(popup, "GameFontHighlightSmall", T.MUTED)
    back:SetWidth(HIDE.width - 20)
    back:SetWordWrap(true)
    -- Apply to all bars (Squirt, 3 Dec 2026: hiding every bar shouldn't take
    -- a visit to each): this bar's Hide when choices onto every other bar you
    -- have, in one click. Each can still be changed on its own after.
    local everyBar = T:Button(popup, "Apply to all bars", 130, 20)
    everyBar:SetScript("OnClick", function()
        local data = Data()
        for _, key in ipairs(ns.BAR_KEYS) do
            if key ~= popup.bar then
                for _, field in ipairs(ns.HIDE_WHEN) do B:SetOption(key, field, data[field] == true) end
                B:SetOption(key, "hideForms", data.hideForms)
                B:SetOption(key, "hideMatch", data.hideMatch)
                B:SetOption(key, "mouseover", data.mouseover == true)
                B:SetOption(key, "combatMode", data.combatMode)
            end
        end
        window:Refresh()
        popup:Refresh()
    end)
    window:Hint(everyBar, "Copy these Hide when choices to every other bar.")
    popup.title, popup.about, popup.matchLabel, popup.match, popup.back = title, about, matchLabel, match, back
    popup.everyBar = everyBar

    function popup:Refresh()
        if not self.bar then return end
        local data = Data()
        for field, check in pairs(self.ticks) do check:SetChecked(data[field]) end
        -- Target out of range: a cooldown bar's only (Buffs and Debuffs have no spells to reach with).
        self.ticks.hideRange:SetShown(not ns.AURA_BARS[self.bar])
        -- The stance or form row only for a character who knows one.
        local known, words = ns.KnownForms(), Words()
        local forms = #known > 0
        local label = words.one and ("In " .. words.one) or ("In a " .. words.what)
        form.text:SetText(label)
        form:SetWidth(18 + (form.text:GetStringWidth() or 0)) -- the label is its click area
        form:SetShown(forms)
        local y = -52 - (HIDE.rows + (forms and 1 or 0)) * HIDE.row
        local picks = forms and not words.one and #known > 1
        local set = Picked()
        for i, known1 in ipairs(picks and known or {}) do
            local check = FormTick(i)
            check.form = known1.form
            check.text:SetText(known1.name or "")
            check:SetWidth(18 + (check.text:GetStringWidth() or 0))
            check:ClearAllPoints()
            check:SetPoint("TOPLEFT", HIDE.pick[2 - i % 2], y - math.floor((i - 1) / 2) * HIDE.row)
            check:SetChecked(set[known1.form] == true)
            check:SetUsable(data.hideForm == true)
            check:Show()
        end
        local shown = picks and #known or 0
        for i = shown + 1, #self.forms do self.forms[i]:Hide() end
        y = y - math.ceil(shown / 2) * HIDE.row - 6
        matchLabel:ClearAllPoints()
        matchLabel:SetPoint("TOPLEFT", 10, y - 4)
        match:ClearAllPoints()
        match:SetPoint("TOPLEFT", HIDE.width - 10 - HIDE.pills, y)
        match:SetSelected(data.hideMatch)
        hover:ClearAllPoints()
        hover:SetPoint("TOPLEFT", 10, y - 26)
        y = y - HIDE.row
        combatLabel:ClearAllPoints()
        combatLabel:SetPoint("TOPLEFT", 10, y - 30)
        combat:ClearAllPoints()
        combat:SetPoint("TOPLEFT", HIDE.width - 10 - HIDE.pills, y - 26)
        combat:SetSelected(data.combatMode)
        y = y - HIDE.row + 2
        back:ClearAllPoints()
        back:SetPoint("TOPLEFT", 10, y - 28)
        -- (One line: the pop-up must fit over the window's footer with a
        -- druid's five forms to pick.)
        local fight = data.combatMode == "show" and "in combat, " or ""
        back:SetText(ns.Get("oocIgnoreTarget") and ("Back " .. fight .. "unlocked and in Edit Mode.")
            or ("Back " .. fight .. "with an enemy targeted, or unlocked."))
        local below = y - 28 - (back:GetStringHeight() or 12) - 8
        everyBar:ClearAllPoints()
        everyBar:SetPoint("TOPLEFT", 10, below)
        self:SetHeight(math.ceil(-below + 20 + 10))
    end
    -- Under the button that opened it, lined up with its right edge (it sits
    -- at the page's right); clicked again, it closes.
    function popup:Toggle(owner, bar)
        if self:IsOpen() and self.bar == bar then return self:Close() end
        self.bar = bar
        self:ClearAllPoints()
        self:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4)
        self:Open(owner)
        self:Refresh()
    end
    return popup
end

-- Follow (BarExtras.lua): a small pop-up from the Follow button under Hide
-- when. A Buffs or Debuffs bar can sit by your cursor; a Cooldowns or
-- Utility bar beside your focus's nameplate, shown only while you have a
-- focus you can attack (an empty bar ticked gets your class's interrupt).
-- Each with how far from it, right and up. Made the first time it opens; a
-- window pop-up as Hide when is.
local FOLLOW = { width = 300, row = 24, label = 50, pills = 220 }
function ns.FollowPopup(window)
    local B = ns.Bars
    local popup = ns.PagePopup(window, FOLLOW.width, 200)
    local title = T:Heading(popup, "Follow")
    title:SetPoint("TOPLEFT", 10, -10)
    local about = T:Text(popup, "GameFontHighlightSmall", T.MUTED)
    about:SetPoint("TOPLEFT", 10, -30)
    about:SetText("In place of its own spot, this bar sits:")
    window:Hint(popup, "Where this bar sits.")
    local function Set(field, value)
        B:SetOption(popup.bar, field, value)
        window:Refresh()
        popup:Refresh()
    end
    local function Slider(label, field, limits, note)
        local slider = T:Slider(popup, label, limits, 1, FOLLOW.width - 20, function(value) Set(field, value) end, FOLLOW.label)
        window:Hint(slider, note)
        return slider
    end
    -- A Buffs or Debuffs bar: by your cursor.
    local cursor = T:Check(popup, "Follow my cursor", function(self) Set("followCursor", self:GetChecked()) end)
    window:Hint(cursor, "This bar sits by your mouse cursor and moves with it. Back in its own spot while your bars are unlocked."
        .. " In a fight the game may hold it where the fight found it.")
    local cursorX = Slider("Right", "followX", ns.FOLLOW_X, "How far right of your cursor it sits, in pixels. Minus for left.")
    local cursorY = Slider("Up", "followY", ns.FOLLOW_Y, "How far above your cursor it sits, in pixels. Minus for below.")
    -- A Cooldowns or Utility bar: by your focus's nameplate. Ticked on an
    -- empty bar, your class's interrupt goes on it.
    local focus = T:Check(popup, "By my focus's nameplate", function(self)
        local on = self:GetChecked()
        Set("focusPlate", on)
        local added = on and ns.BarExtras and ns.BarExtras:OfferInterrupts(popup.bar) or {}
        if #added > 0 then
            window:Say(table.concat(added, " and ") .. " added for your focus.")
            window:Refresh()
        end
    end)
    window:Hint(focus, "This bar sits beside your focus's nameplate, and shows only while you have a focus you can attack."
        .. " Ticked on an empty bar, your interrupt goes on it.")
    local sideLabel = T:Text(popup, "GameFontHighlight")
    sideLabel:SetText("Side")
    local items = {}
    for _, key in ipairs(ns.FOCUS_SIDES) do items[#items + 1] = { key = key, label = ns.FOCUS_SIDE_NAMES[key] } end
    local side = T:Segmented(popup, items, FOLLOW.pills, function(key) Set("focusSide", key) end)
    for _, button in ipairs(side.buttons) do
        window:Hint(button, "Which side of your focus's nameplate the bar sits on.")
    end
    local focusX = Slider("Right", "focusX", ns.FOCUS_OFFSET, "How far right it sits from there, in pixels. Minus for left.")
    local focusY = Slider("Up", "focusY", ns.FOCUS_OFFSET, "How far up it sits from there, in pixels. Minus for down.")
    local note = T:Text(popup, "GameFontHighlightSmall", T.MUTED)
    note:SetWidth(FOLLOW.width - 20)
    note:SetWordWrap(true)
    popup.title, popup.about, popup.cursor, popup.cursorX, popup.cursorY = title, about, cursor, cursorX, cursorY
    popup.focus, popup.sideLabel, popup.side, popup.focusX, popup.focusY, popup.note = focus, sideLabel, side, focusX, focusY, note

    -- The bar's own part only: by your cursor on a Buffs or Debuffs bar, by
    -- your focus on a Cooldowns or Utility bar, each greyed until ticked.
    function popup:Refresh()
        if not self.bar then return end
        local data, aura = ns.BarData(self.bar), ns.AURA_BARS[self.bar] ~= nil
        for _, part in ipairs({ cursor, cursorX, cursorY }) do part:SetShown(aura) end
        for _, part in ipairs({ focus, sideLabel, side, focusX, focusY }) do part:SetShown(not aura) end
        local y = -52
        local function Row(region, x, down)
            region:ClearAllPoints()
            region:SetPoint("TOPLEFT", x or 10, y - (down or 0))
            y = y - FOLLOW.row
        end
        if aura then
            cursor:SetChecked(data.followCursor)
            cursorX:Set(data.followX)
            cursorY:Set(data.followY)
            cursorX:SetUsable(data.followCursor)
            cursorY:SetUsable(data.followCursor)
            Row(cursor)
            Row(cursorX)
            Row(cursorY)
            note:SetText("Your layout's rows close up while it follows. Unticked, it goes back to its own spot.")
        else
            focus:SetChecked(data.focusPlate)
            side:SetSelected(data.focusSide)
            side:SetUsable(data.focusPlate)
            focusX:Set(data.focusX)
            focusY:Set(data.focusY)
            focusX:SetUsable(data.focusPlate)
            focusY:SetUsable(data.focusPlate)
            Row(focus)
            sideLabel:ClearAllPoints()
            sideLabel:SetPoint("TOPLEFT", 10, y - 4)
            side:ClearAllPoints()
            side:SetPoint("TOPLEFT", FOLLOW.width - 10 - FOLLOW.pills, y)
            y = y - FOLLOW.row
            Row(focusX)
            Row(focusY)
            note:SetText("Set a focus with Set Focus on a unit's menu. With its nameplate out of sight, the bar shows in its own spot.")
        end
        note:ClearAllPoints()
        note:SetPoint("TOPLEFT", 10, y - 4)
        self:SetHeight(math.ceil(-y + 4 + (note:GetStringHeight() or 12) + 12))
    end
    -- Under the button that opened it, lined up with its right edge; clicked
    -- again, it closes.
    function popup:Toggle(owner, bar)
        if self:IsOpen() and self.bar == bar then return self:Close() end
        self.bar = bar
        self:ClearAllPoints()
        self:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4)
        self:Open(owner)
        self:Refresh()
    end
    return popup
end

function ns.BuildBarPage(window, page, width)
    local B = ns.Bars
    local state = { bar = "cd", search = "" }
    local inner = width - 32
    local perRow = math.floor((inner - 12 + GAP) / (ICON + GAP))
    local perRowTight = math.floor((inner - 12 + TIGHT) / (ICON + TIGHT)) -- the Cooldowns and Utility trays'

    -- Title row -------------------------------------------------------------------
    local title = T:Heading(page, "")
    title:SetPoint("TOPLEFT", 16, -16)
    -- On a second bar's page (Buffs 2), a "<" before the title goes back to
    -- its first bar; the title moves along after it (Refresh).
    local back = T:Square(page, "<")
    back:SetPoint("TOPLEFT", 14, -13)
    back:SetScript("OnClick", function() window:Select(ns.BAR_KIND[state.bar]) end)
    window:Hint(back, function() return "Back to " .. ns.BAR_NAMES[ns.BAR_KIND[state.bar]] .. "." end)
    back:Hide()
    page.back = back
    local count = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    count:SetPoint("LEFT", title, "RIGHT", 10, 0)
    page.count = count
    -- While your bars are off, a way to turn them on right here.
    local off = T:Text(page, "GameFontHighlightSmall", T.WARN)
    off:SetPoint("LEFT", title, "RIGHT", 10, 0)
    off:SetText("Your bars are off.")
    local turnOn = T:Button(page, "Turn on", 70, 18)
    turnOn:SetPoint("LEFT", off, "RIGHT", 8, 0)
    turnOn:SetScript("OnClick", function()
        local message = ns.SetBars(true)
        if message then window:Say(message) end
        B:Rebuild()
        window:Refresh()
    end)
    window:Hint(turnOn, "Turn your bars on.")
    page.turnOn = turnOn
    -- A bar taken out of your layout says so, with a way to put it back.
    local out = T:Text(page, "GameFontHighlightSmall", T.WARN)
    out:SetPoint("LEFT", title, "RIGHT", 10, 0)
    out:SetText("Taken out of your layout.")
    local putBack = T:Button(page, "Put back", 70, 18)
    putBack:SetPoint("LEFT", out, "RIGHT", 8, 0)
    putBack:SetScript("OnClick", function()
        local _, message = ns.Layout:PutBack(state.bar)
        window:Say(message)
        window:Refresh()
    end)
    window:Hint(putBack, function() return "Put " .. ns.BAR_NAMES[state.bar] .. " back in your layout." end)
    page.putBack = putBack

    -- Clearing asks for a second click within a few seconds.
    local clear = T:Button(page, "", 130, 20)
    clear:SetPoint("TOPRIGHT", -16, -12)
    clear:SetScript("OnClick", function()
        local key = state.bar
        if state.armed == key then
            state.armed = nil
            B:Clear(key)
            window:Say(ns.BAR_NAMES[key] .. " cleared.")
        else
            state.armed = key
            C_Timer.After(4, function()
                if state.armed == key then
                    state.armed = nil
                    if window:IsShown() then window:Refresh() end
                end
            end)
        end
        window:Refresh()
    end)
    window:Hint(clear, function()
        local name = ns.BAR_NAMES[state.bar]
        -- Buffs or debuffs added before they were turned away, which show
        -- there for no one, go too (B:Leftovers): said only while there are any.
        local also = ""
        if #B:Leftovers(state.bar) > 0 then
            also = ", and buffs or debuffs added to it that can't show there"
        end
        -- So do your pet's abilities hidden till their pet is out (B:Waiting).
        if #B:Waiting(state.bar) > 0 then
            also = also .. ", and pet abilities hidden until their pet is out"
        end
        return state.armed == state.bar and ("Click again to take every icon off " .. name .. also .. ".")
            or ("Take every icon off " .. name .. also .. ". It asks for a second click.")
    end)
    page.clear = clear

    -- Extra bars (a player's idea: Curse of the Elements on a bar apart from
    -- three damage over time spells; then a third cooldown bar): added by
    -- the + Add a bar lines in the list on the left (Window.lua), where each
    -- has its own item. On an extra bar's page, Remove bar left of Clear (it
    -- asks first), and the "<" before its title goes back to its kind's.
    local another = T:Button(page, "Remove bar", 96, 20)
    another:SetScript("OnClick", function()
        local key = state.bar
        window:Ask("Remove " .. ns.BAR_NAMES[key] .. "?", "Its spells and their settings go from this profile. You can"
            .. " add it again with + Add a bar in the list.", "Remove", function()
            local ok, message = B:RemoveBar(key)
            window:Say(message)
            if ok then window:Select(ns.BAR_KIND[key]) else window:Refresh() end
        end)
    end)
    window:Hint(another, function()
        local key = state.bar
        return "Remove " .. ns.BAR_NAMES[key] .. " and its spells from this profile. It asks first."
    end)
    page.another = another
    -- Pet Buffs (a player's ask, 4 Dec 2026): on an extra Buffs bar of a
    -- hunter or warlock (or one already set so), left of Remove bar: the
    -- bar watches your pet's buffs instead of yours (Core.lua ns.SetPetBar).
    local pet = T:Button(page, "", 100, 20)
    pet:SetScript("OnClick", function()
        local _, message = B:SetPetBar(state.bar, not ns.PetBar(state.bar))
        if message then window:Say(message) end
        window:Refresh()
    end)
    window:Hint(pet, function()
        if ns.PetBar(state.bar) then return "Watch your own buffs on this bar again, as " .. ns.BAR_NAMES.buff .. " does." end
        return "Watch your pet's buffs on this bar, like Bestial Wrath or Frenzy. Shows only while your pet is out."
    end)
    another.pet, page.pet = pet, pet -- (read through Remove bar's button: the page's refresh is at its upvalue limit)

    -- The tray: the bar's icons, left to right --------------------------------------
    local tray = CreateFrame("Frame", nil, page, "BackdropTemplate")
    tray:SetPoint("TOPLEFT", 16, -38)
    tray:SetSize(inner, 16 + ICON) -- a real size from the start, before the first refresh
    T:Flat(tray, T.PANEL, T.BORDER)
    -- A spell dragged from your spellbook (any spellbook) or an action bar,
    -- or an item, dropped here joins the bar.
    tray:EnableMouse(true)
    tray:SetScript("OnReceiveDrag", function() B:Dropped(state.bar) end)
    tray:SetScript("OnMouseUp", function() B:Dropped(state.bar) end)
    -- Held over the tray or its icons, the footer says what dropping does.
    local function Bar() return state.bar end
    tray.drop = Bar
    window:Hint(tray, "Drop a spell or item here from your spellbook, bags or action bars. Drag an icon onto another to swap them.")
    local empty = T:Text(tray, "GameFontHighlightSmall", T.MUTED)
    empty:SetPoint("LEFT", 12, 0)
    empty:SetWidth(inner - 24)
    -- How to reach a spell's own settings (Squirt's yes, 6 Dec 2026), at the
    -- tray's right: placed on refresh (RefreshTray).
    tray.note = T:Text(tray, "GameFontHighlightSmall", T.MUTED)
    tray.note:SetJustifyH("RIGHT")
    page.tray, page.icons = tray, {}

    -- The icon being dragged follows the cursor.
    local ghost = CreateFrame("Frame", nil, page)
    ghost:SetSize(ICON, ICON)
    ghost:SetFrameLevel(page:GetFrameLevel() + 40)
    ghost.texture = ghost:CreateTexture(nil, "OVERLAY")
    ghost.texture:SetAllPoints()
    ghost.texture:SetAlpha(.8)
    ns.Style:Zoom(ghost.texture)
    ghost:Hide()
    page.ghost = ghost
    -- The icon it would swap with, outlined in the accent. Takes no mouse.
    local mark = CreateFrame("Frame", nil, tray, "BackdropTemplate")
    mark:SetFrameLevel(tray:GetFrameLevel() + 10)
    mark:EnableMouse(false)
    T:Flat(mark, { 0, 0, 0, 0 }, T.CONTROL_BORDER)
    T:Paint(function(accent) mark:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    mark:Hide()
    page.mark = mark

    -- Where a dragged icon lands: onto another icon swaps the two (the
    -- place and the icon), anywhere else in the tray puts it last; nil off
    -- the bar.
    local function DropTarget()
        for _, icon in ipairs(page.icons) do
            if icon:IsShown() and icon:IsMouseOver() then return icon.index, icon end
        end
        if tray:IsMouseOver() then return #ns.BarData(state.bar).spells end
    end

    -- While an icon is held: the one it would swap with outlined, the footer
    -- saying what letting go does, and the held icon greyed where letting go
    -- takes it off. Only when that changes.
    local said, marked
    local function Track()
        local from, held = state.drag, state.held
        if not (from and held) then
            said, marked = nil, nil
            mark:Hide()
            return window:DragNote(nil)
        end
        local to, onto = DropTarget()
        local swap = onto ~= nil and to ~= from
        local text
        if swap then
            text = "Let go to swap " .. held.name .. " and " .. onto.name .. "."
        elseif to == from then
            text = "Let go to leave " .. held.name .. " where it is."
        elseif to then
            text = "Let go to put " .. held.name .. " last."
        else
            text = "Let go to take " .. held.name .. " off " .. ns.BAR_NAMES[state.bar] .. "."
        end
        ghost.texture:SetDesaturated(to == nil)
        local around = swap and onto or nil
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
    -- The window closing mid-drag drops nothing: the icon's spot comes back,
    -- and no icon is left on the cursor for next time.
    page:HookScript("OnHide", function()
        state.drag, state.held = nil, nil
        ghost:Hide()
        Track()
        for _, icon in ipairs(page.icons) do icon:SetAlpha(1) end
    end)

    local function TrayIcon(i)
        local icon = page.icons[i]
        if icon then return icon end
        icon = CreateFrame("Button", nil, tray)
        icon:SetSize(ICON, ICON) -- placed on refresh: each bar's tray has its own gap
        icon.texture = icon:CreateTexture(nil, "ARTWORK")
        icon.texture:SetAllPoints()
        ns.Style:Zoom(icon.texture)
        local hover = icon:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, .12)
        icon.remove = T:Square(icon, "x")
        icon.remove:SetSize(14, 14)
        icon.remove:SetPoint("CENTER", icon, "TOPRIGHT", -1, -1)
        icon.remove:SetScript("OnClick", function()
            B:Remove(state.bar, icon.index)
            window:Refresh()
        end)
        window:Hint(icon.remove, function() return "Take " .. (icon.name or "it") .. " off " .. ns.BAR_NAMES[state.bar] .. "." end)
        -- On the Buffs and Debuffs bars, the button in the gap before an icon
        -- joins it to the one before, or splits them again; a line under the
        -- pair shows they're joined.
        icon.link = T:Square(tray, "+")
        icon.link:SetSize(14, 14)
        icon.link:SetPoint("CENTER", icon, "LEFT", -GAP / 2, 0)
        icon.link:SetFrameLevel(icon:GetFrameLevel() + 3)
        icon.link:SetScript("OnClick", function()
            -- Split off, it needs an icon of its own: a full bar says so.
            local _, message = B:SetJoined(state.bar, icon.index, not B:Joined(state.bar, icon.index))
            if message then window:Say(message) end
            window:Refresh()
        end)
        window:Hint(icon.link, function()
            local spells = ns.BarData(state.bar).spells
            if B:Kindred(state.bar, spells[icon.index - 1], spells[icon.index]) then return B.FAMILY_TIED end
            return B:Joined(state.bar, icon.index) and "Split this from the one before."
                or "Join this to the one before: they'll show as one icon, lit by whichever is up."
        end)
        icon.bridge = tray:CreateTexture(nil, "ARTWORK")
        icon.bridge:SetHeight(3)
        icon.bridge:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", -(ICON + GAP), -3)
        icon.bridge:SetPoint("TOPRIGHT", icon, "BOTTOMRIGHT", 0, -3)
        T:Paint(function(accent) T:Fill(icon.bridge, accent) end)
        icon:RegisterForDrag("LeftButton")
        icon:SetScript("OnDragStart", function(self)
            state.drag, state.held = self.index, self
            self:SetAlpha(0) -- picked up: its spot is empty until it lands
            ghost.texture:SetTexture(self.texture:GetTexture())
            ghost.texture:SetDesaturated(false)
            ghost:Show()
        end)
        icon:SetScript("OnDragStop", function(self)
            ghost:Hide()
            self:SetAlpha(1)
            local from = state.drag
            local to, onto = DropTarget()
            state.drag, state.held = nil, nil
            Track()
            if from and onto and to ~= from then
                -- Onto another icon: the two swap places.
                local _, message = B:Swap(state.bar, from, to)
                if message then window:Say(message) end
                window:Refresh()
            elseif from and to and to ~= from then
                local _, message = B:MoveTo(state.bar, from, to)
                if message then window:Say(message) end
                window:Refresh()
            elseif from and not to then
                -- Dragged off the bar: taken off it.
                local _, message = B:TakeOff(state.bar, ns.BarData(state.bar).spells[from])
                window:Say(message)
                window:Refresh()
            end
        end)
        -- A spell or item dropped on an icon, or clicked onto it, joins the
        -- bar, as on the tray round it; a click with nothing held opens the
        -- icon's own panel (below).
        icon:SetScript("OnReceiveDrag", function() B:Dropped(state.bar) end)
        -- Right-clicked in a joined icon (a player's idea): this one shows,
        -- faded, while none of them is up; a dot marks it.
        -- Clicked with nothing held (a player's idea, settings per spell): its
        -- own panel, for its countdown's font and size and its own ticks.
        icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        icon:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                if B:PickMissing(state.bar, self.index) then window:Refresh() end
                return
            end
            if B:Holding() then
                B:Dropped(state.bar)
                return
            end
            local name = ns.BarData(state.bar).spells[self.index]
            if not name then return end
            window.spellPanel = window.spellPanel or SpellPanel(window)
            window.spellPanel:Open(state.bar, name)
            window:Refresh()
        end)
        icon.pick = icon:CreateTexture(nil, "OVERLAY")
        icon.pick:SetSize(6, 6)
        icon.pick:SetPoint("BOTTOMLEFT", 2, 2)
        T:Paint(function(accent) T:Fill(icon.pick, accent) end)
        icon.pick:Hide()
        -- A gold dot, top left (Squirt's yes, 6 Dec 2026): something of its
        -- own is set in that panel (Bars.lua B:OwnSettings). On a dark edge,
        -- to show on light art too. Set on refresh, which the panel's every
        -- change asks for.
        icon.own = icon:CreateTexture(nil, "OVERLAY", nil, 2)
        icon.own:SetSize(9, 9)
        icon.own:SetPoint("TOPLEFT", 1, -1)
        T:Fill(icon.own, { 0, 0, 0, .85 })
        icon.own.dot = icon:CreateTexture(nil, "OVERLAY", nil, 3)
        icon.own.dot:SetSize(7, 7)
        icon.own.dot:SetPoint("CENTER", icon.own)
        T:Fill(icon.own.dot, T.GOLD)
        icon.own:Hide()
        icon.own.dot:Hide()
        icon.drop = Bar
        -- The footer names the icon under the mouse; its x says what it does.
        -- One added before the add box turned it away (Weakened Soul) says why it never shows.
        window:Hint(icon, function(self)
            if not self.name then return nil end
            if ns.Spells:SelfDebuffNote(self.spellName or self.name, state.bar) then
                -- This page's own tick, or where to find one (one line: 93 letters at most).
                if SELF_TICK[ns.BAR_KIND[state.bar]] then
                    return self.name .. " can't show here. Tick \"" .. SELF_TICK[ns.BAR_KIND[state.bar]] .. "\" and drag it off the bar."
                end
                return self.name .. " can't show here. Drag it off, and tick \"" .. SELF_TICK.buff .. "\" on Buffs."
            end
            -- In a joined icon: right-click picks the one shown, faded, while none is up.
            -- With the gold dot, what it means (two lines at most).
            local own = self.own:IsShown()
            if B:Joined(state.bar, self.index) or B:Joined(state.bar, self.index + 1) then
                if own then
                    return self.name .. ". Gold dot: it has its own settings, click for them. Right-click: the one shown, faded,"
                        .. " while none of its icon is up."
                end
                return self.name .. ". Click: its own settings. Right-click: the one shown, faded, while none of its icon is up."
                    .. " Drag it onto another icon to swap them."
            end
            if own then
                return self.name .. ". Gold dot: it has its own settings. Click to see them. Drag it onto another icon to swap"
                    .. " them, or off the bar to take it off."
            end
            return self.name .. ". Click: its own settings. Drag it onto another icon to swap them, or off the bar to take it off."
        end)
        page.icons[i] = icon
        return icon
    end

    -- Options ------------------------------------------------------------------------
    -- Two columns: the sliders with how the icons show under them on the
    -- left, Out of combat, the ticks and which way rows grow on the right.
    -- The Cooldowns and Utility bars' pages are taller, for On cooldown's
    -- tick, how dim and Show the global cooldown (OPTIONS_COOLDOWN, set on
    -- refresh).
    local options = CreateFrame("Frame", nil, page)
    options:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", 0, -12)
    options:SetSize(inner, OPTIONS_COOLDOWN)
    page.optionsArea = options
    -- Room before each slider's track for the longest label, Icons per row.
    local sliderLabel = 108
    local size = T:Slider(options, "Icon size", ns.BAR_LIMITS.size, 2, 280, function(value)
        B:SetOption(state.bar, "size", value)
        window:Refresh()
    end, sliderLabel)
    size:SetPoint("TOPLEFT", 0, -2)
    -- All bars (the Layout page) sizes every bar on top of this one: while it
    -- isn't 100, the note says what size this bar's icons are on screen.
    window:Hint(size, function()
        local scale = ns.Get("barScale")
        if scale == 100 then return "This bar's icon size. All bars on the Layout page sizes every bar together." end
        local shown = ns.IconSize(ns.BarData(state.bar))
        return "This bar's own size. All bars on the Layout page is at " .. scale .. ", so its icons show at "
            .. shown .. (shown <= ns.BAR_LIMITS.size[1] and ", the smallest they go." or ".")
    end)
    -- Under it, Icon height (a player's idea: "different size ratio for
    -- icons"): how tall the icons are, as a share of their size across, 100%
    -- square as always. The art is cropped to fit, never stretched. The
    -- three sliders under Icon size close up to make room for it.
    local height = T:Slider(options, "Icon height", ns.BAR_LIMITS.heightPct, 5, 280, function(value)
        B:SetOption(state.bar, "heightPct", value)
        window:Refresh()
    end, sliderLabel)
    height:SetPoint("TOPLEFT", 0, -23)
    -- Its value as a share, "100%", with room for it up to the track.
    height.value:SetWidth(36)
    local setHeight = height.Set
    function height:Set(value)
        setHeight(self, value)
        self.value:SetText(value .. "%")
    end
    window:Hint(height, "How tall your icons are, as a share of their width. 100% is square.")
    local spacing = T:Slider(options, "Spacing", ns.BAR_LIMITS.spacing, 1, 280, function(value)
        B:SetOption(state.bar, "spacing", value)
        window:Refresh()
    end, sliderLabel)
    spacing:SetPoint("TOPLEFT", 0, -44)
    window:Hint(spacing, "The room between this bar's icons.")
    -- More icons than fit across go on another row. (Not the tray's perRow.)
    local across = T:Slider(options, "Icons per row", ns.BAR_LIMITS.perRow, 1, 280, function(value)
        B:SetOption(state.bar, "perRow", value)
        window:Refresh()
    end, sliderLabel)
    across:SetPoint("TOPLEFT", 0, -65)
    window:Hint(across, "How many icons fit across before the next row starts.")
    page.size, page.height, page.spacing, page.across = size, height, spacing, across

    local function Option(label, field, y, note, x)
        local check = T:Check(options, label, function(self)
            B:SetOption(state.bar, field, self:GetChecked())
            window:Refresh()
        end)
        check:SetPoint("TOPLEFT", x or 320, y)
        window:Hint(check, note)
        return check
    end
    -- Buffs only show while they're on you, so their bar offers this instead
    -- of When ready (below), in the same spot under the sliders. Greyed while
    -- Only show missing (under it) is on, which it doesn't go with; its own
    -- choice is kept.
    -- (Each by the page's own bar, or for an extra bar its kind: Buffs 2 as Buffs.)
    local showMissing = Option("Show missing buffs greyed", "showMissing", -85, function()
        local kind = ns.BAR_KIND[state.bar]
        if kind == "buff" and ns.BarData(state.bar).onlyMissing then
            return "Not with Only show missing, which shows only the buffs you're missing."
        end
        if kind ~= "debuff" then return "Buffs missing from you show greyed in their spot, instead of hidden." end
        -- Debuffs: only with an enemy targeted, unless kept greyed (under it).
        if ns.BarData(state.bar).greyedNoTarget then
            return "Debuffs missing from your target show greyed in their spot, instead of hidden, with an enemy targeted or not."
        end
        return "With an enemy targeted, debuffs missing from it show greyed in their spot instead of hidden."
    end, 0)
    -- The Debuffs bar only, under that, in Only show missing's spot (a
    -- player's idea): its greyed spots kept with no enemy targeted. Greyed
    -- out while missing debuffs greyed is off, which it goes with; its own
    -- choice is kept.
    local keepGreyed = Option("Keep them greyed with no target", "greyedNoTarget", -107, function()
        if not ns.BarData(state.bar).showMissing then
            return "Tick Show missing debuffs greyed first: this keeps those greyed spots with no target."
        end
        return "Keeps missing debuffs greyed with no enemy targeted. Fade or Hide out of combat still applies."
    end, 0)
    -- The Buffs bar only: each buff only while it's not on you, under the
    -- sliders. Not on the Debuffs bar: your target's debuffs change in a
    -- fight, when the addon can't read them.
    local onlyMissing = Option("Only show missing", "onlyMissing", -107,
        "Shows a buff only while it's not on you. The game hides your buffs from addons in a fight, so changes then show"
            .. " once it ends.", 0)
    -- The Buffs bar only (a player's idea), beside those two: the bar gone
    -- while your pet is out, or outside instances. Off unless ticked. Short
    -- labels, to fit the left half's right side, as Keep colour does: the
    -- longer one beside Only show missing, which leaves it more room.
    local hidePet = Option("Hide w/ pet", "hidePet", -85,
        "This bar hides while your pet or demon is out, in a fight too. It comes back while unlocked and in Edit Mode.", 210)
    local hideOutside = Option("Only in instances", "hideOutside", -107,
        "This bar shows only in dungeons, raids and battlegrounds, and hides everywhere else. It comes back while unlocked"
            .. " and in Edit Mode.", 160)
    -- The Buffs and Debuffs bars (a player's idea, the Buffs bar's since a
    -- player asked for his missing buffs in colour): their missing spots in
    -- colour, still faded. Off unless ticked.
    -- On a Debuffs bar, beside Show missing debuffs greyed (its label longer
    -- than the Buffs one, so further right than Hide w/ pet), with a short
    -- label to end before New rows. A Buffs bar has Hide w/ pet in that spot
    -- and no room for a row of its own (its page is the tightest: four tray
    -- rows), so there it sits beside Show countdown numbers (its spot set
    -- on refresh).
    local missingColour = Option("In colour", "missingColour", -85, function()
        local data = ns.BarData(state.bar)
        if ns.BAR_KIND[state.bar] == "buff" then
            if not (data.showMissing or ns.BuffBar:OnlyMissing(data)) then
                return "Tick Show missing buffs greyed or Only show missing first: this shows those spots in colour."
            end
            return "Missing buffs show in colour in their spots instead of grey, still faded."
        end
        if not data.showMissing then
            return "Tick Show missing debuffs greyed first: this shows those spots in colour."
        end
        return "Missing debuffs show in colour in their spots instead of grey, still faded."
    end, 232)
    missingColour:SetWidth(18 + (missingColour.text:GetStringWidth() or 0)) -- the label is its click area
    -- The Debuffs bar only (a player's idea), beside Show spell names (in
    -- its spot while packed debuffs have no names): the key that casts each
    -- debuff on its icon, usable with the Look page's Keybinds on icons. Off
    -- unless ticked.
    -- On a Buffs bar too (a player's idea, 26 Dec 2026), in the same spot.
    local debuffKeys = Option("Show keybinds", "debuffKeys", -22, function()
        local what = ns.BAR_KIND[state.bar] == "buff" and "buff" or "debuff"
        if ns.Get("keybinds") ~= true then
            return "Tick Keybinds on icons on the Look page first: this puts them on your " .. what .. "s too."
        end
        if what == "buff" then
            return "Shows the action bar key that casts each buff on its icon, sized and placed as on the Look page."
                .. " A buff someone else put on you has none."
        end
        return "Shows each debuff's action bar key on its icon, sized and placed as on the Look page."
    end, 470)
    debuffKeys:SetWidth(18 + (debuffKeys.text:GetStringWidth() or 0)) -- the label is its click area
    -- The Debuffs bar only (a player's idea, 23 Nov 2026: a warlock who
    -- wants to see which curses the other warlocks in his raid already have
    -- on the boss, beside his own curse group): its icons light up for their
    -- debuffs whoever cast them, not only you. A row of its own under Keep
    -- them greyed with no target, or under the tick count's two rows while
    -- they show (its spot set on refresh). Off unless ticked.
    local anyCaster = Option("Light up for anyone's debuffs", "anyCaster", -129,
        "Each icon lights up while its debuff is on your target, whoever cast it, so another player's counts too."
            .. " Unticked, only the ones you cast count. A change in a fight shows once it ends.", 0)
    -- The Debuffs bar only (a player's idea, 31 Dec 2026: one rotation bar),
    -- a row of its own under Watch: each greyed spot shows its spell's
    -- cooldown (Buffs.lua MissingCooldown). Usable with missing debuffs
    -- greyed, whose spots it draws on. Off unless ticked.
    local missingCooldown = Option("Show cooldowns while missing", "missingCooldown", -173, function()
        if not ns.BarData(state.bar).showMissing then
            return "Tick Show missing debuffs greyed first: the cooldowns show on those greyed spots."
        end
        return "While a debuff isn't up, its greyed spot shows the spell's cooldown. A spell with no debuff can go on"
            .. " this bar too and shows just its cooldown."
    end, 0)
    missingCooldown:SetWidth(18 + (missingCooldown.text:GetStringWidth() or 0)) -- the label is its click area
    -- And beside it, its numbers' colour (r.batsbak's idea: a colour apart
    -- from the debuff time's), the countdown colour unless picked.
    local function CooldownsChanged()
        B:Changed()
        window:Refresh()
    end
    local cooldownColour = ns.ColourChoice(window, options, 20, ns.SettingChoice("missingCooldownColour", {
        keys = ns.MISSING_CD_COLOUR_KEYS,
        colourOf = function(key)
            if key == "default" then return ns.HexColour(ns.ColourKey("countdownColour")) or ns.COUNT_COLOURS[ns.Get("countdownColour")] or { 1, 1, 1 } end
            return ns.COUNT_COLOURS[key] or { 1, 1, 1 }
        end,
        shown = function()
            local key = ns.ColourKey("missingCooldownColour")
            if key == "default" then key = ns.ColourKey("countdownColour") end
            return ns.HexColour(key) or ns.COUNT_COLOURS[key] or { 1, 1, 1 }
        end,
        pick = function(key)
            ns.Set("missingCooldownColour", ns.Get("missingCooldownColour") ~= key and key or "default")
            CooldownsChanged()
        end,
        note = function(key)
            if key == "default" then return "The countdown colour from the Look page." end
            return (ns.COUNT_COLOUR_NAMES[key] or key) .. " cooldown numbers."
        end,
        about = "The colour of the cooldown numbers on greyed spots, so they stand apart from a debuff's time. Click for the colours.",
    }, CooldownsChanged))
    cooldownColour:SetPoint("LEFT", missingCooldown, "RIGHT", 8, 0)
    options.ticks = { hidePet = hidePet, hideOutside = hideOutside, missingColour = missingColour, debuffKeys = debuffKeys,
        anyCaster = anyCaster, missingCooldown = missingCooldown, cooldownColour = cooldownColour }
    local showNames = Option("Show spell names", "showNames", -22, "Each spell's name under its icon.")
    local showTimer = Option("Show countdown numbers", "showTimer", -44, "The numbers counting down on this bar's icons.")
    -- The cooldown bars only: an icon shows the time left on the buff its
    -- spell put on you or its debuff on your target, as Blizzard's does.
    local showAuras = Option("Show buff and debuff time", "showAuras", -107, function()
        if ns.BarData(state.bar).onlyShort then return SHORT_OVER end
        return "While a spell's buff or debuff is up, like Shadow Word: Pain, its icon shows the time left with a gold edge."
    end)
    -- The cooldown bars only, under that: Swap with my form (a player's
    -- idea), a list of icons for each form you take, in the row On
    -- cooldown's tick makes on the left. Only for a character who knows a
    -- form (not a mage, hunter, warlock or paladin, nor a druid before Bear
    -- Form).
    -- Its words follow the class (ns.SwapWords): "Swap when in Stealth" on a
    -- rogue, "Swap with my stance" on a warrior.
    -- On a Debuffs bar too (a player's idea: one debuff shown only in a
    -- certain form), in the right column under your debuffs on you (or
    -- under the tick count's rows while it shows), off unless ticked. Its
    -- note says that packed, a change in a fight waits for it to end
    -- (Buffs.lua F:ShowForm).
    local swapForm = Option("Swap with my form", "swapForm", -129, function()
        local words = ns.SwapWords()
        local what = ns.AURA_BARS[state.bar] and "debuffs" or "icons"
        local text
        if words.one then
            text = words.one .. " gets its own " .. what .. " on this bar, swapped as you go in and out of it."
        else
            text = "Each " .. words.what .. " gets its own " .. what .. " on this bar, swapped as you change."
        end
        if ns.AURA_BARS[state.bar] and ns.BuffBar:Packed(ns.BarData(state.bar)) then
            text = text .. " A change in a fight shows once it ends, unless Show missing debuffs greyed is ticked."
        end
        return text
    end)
    -- And with it ticked, under it, Editing: whose icons the tray and the
    -- bar show, to set up another form's without changing form. Your form's
    -- unless you pick one; leaving the page, closing the window or a fight
    -- goes back to it. The arrows step through Normal and the forms you know.
    local editing = CreateFrame("Frame", nil, options, "BackdropTemplate")
    editing:SetSize(156, 20)
    editing:SetPoint("TOPLEFT", 420, -151)
    T:Flat(editing, T.FIELD, T.CONTROL_BORDER)
    editing.label = T:Text(options, "GameFontHighlight")
    editing.label:SetPoint("TOPLEFT", 320, -155)
    editing.label:SetText("Editing")
    local function EditingNote()
        local words = ns.SwapWords()
        local follow = words.one or ("your " .. words.what)
        if InCombatLockdown() then return "Not in a fight: your bars follow " .. follow .. " until it ends." end
        -- The bar keeps the pick while this page is open (a player thought
        -- the swap was broken: stealthing with the window up changed nothing).
        -- One footer line (100 characters at most).
        local keeps = " The bar shows it until you close this window."
        if words.one then
            return "Set up " .. words.one .. "'s icons without using it." .. keeps
        end
        return "Set up a " .. words.what .. "'s icons without changing " .. words.what .. "." .. keeps
    end
    -- In a fight the arrows say why they do nothing (they aren't greyed:
    -- nothing would ungrey them as it ends).
    local function StepForm(by)
        if InCombatLockdown() then
            window:Say(EditingNote())
            return window:Refresh()
        end
        local choices, now, at = { 0 }, ns.ShownForm(state.bar), 1
        for _, known in ipairs(ns.KnownForms()) do choices[#choices + 1] = known.form end
        for i, form in ipairs(choices) do
            if form == now then at = i end
        end
        ns.SetEditingForm(choices[(at - 1 + by) % #choices + 1])
        B:FormChanged()
        window:Refresh()
    end
    editing.back = T:Square(editing, "<")
    editing.back:SetPoint("LEFT", 1, 0)
    editing.back:SetScript("OnClick", function() StepForm(-1) end)
    editing.next = T:Square(editing, ">")
    editing.next:SetPoint("RIGHT", -1, 0)
    editing.next:SetScript("OnClick", function() StepForm(1) end)
    -- The form's name between them, which says what the arrows do too.
    editing.show = CreateFrame("Button", nil, editing)
    editing.show:SetSize(156 - 2 * 18 - 8, 18)
    editing.show:SetPoint("CENTER")
    editing.name = T:Text(editing.show, "GameFontHighlightSmall")
    editing.name:SetPoint("CENTER")
    editing.name:SetJustifyH("CENTER")
    editing.show:EnableMouse(true)
    for _, part in ipairs({ editing.back, editing.show, editing.next }) do window:Hint(part, EditingNote) end
    -- A form picked there lets go as you leave the page or pick another
    -- bar: the bars follow your form again.
    local function FollowAgain()
        if ns.EditingForm() == nil then return end
        ns.SetEditingForm(nil)
        B:FormChanged()
    end
    page:HookScript("OnHide", FollowAgain)
    -- The Buffs and Debuffs bars, in the same spot, each its own (its label
    -- set on refresh: SELF_LABEL).
    local showSelf = Option(SELF_LABEL.buff, "selfDebuffs", -107, function()
        if ns.BAR_KIND[state.bar] == "debuff" then
            return "Debuffs you put on yourself, like Weakened Soul, at the end of this bar. Not with missing debuffs greyed."
        end
        return "Debuffs you put on yourself, like Weakened Soul, after your buffs. Not with missing buffs greyed or Only show missing."
    end)

    -- A label and joined buttons for a choice, with the footer explaining it:
    -- note is the same for every button, or one for each choice by its key.
    -- fit: each button as wide as its label needs.
    local function Pills(label, x, y, width, keys, names, field, note, fit)
        local text = T:Text(options, "GameFontHighlight")
        text:SetPoint("TOPLEFT", x, y - 4)
        text:SetText(label)
        local choices = { fit = fit }
        for _, key in ipairs(keys) do choices[#choices + 1] = { key = key, label = names[key] } end
        local pills
        pills = T:Segmented(options, choices, width, function(key)
            -- A layout decides which way its bars grow. (held: true, or what
            -- holds it in words: Show only when I can't afford it.)
            if pills.held then
                window:Say(type(pills.held) == "string" and pills.held or "Your layout sets this. Change it on the Layout page.")
            else
                B:SetOption(state.bar, field, key)
            end
            window:Refresh()
        end)
        pills:SetPoint("TOPLEFT", x + 100, y)
        for _, button in ipairs(pills.buttons) do
            local own = type(note) == "table" and note[button.key] or note
            window:Hint(button, function()
                if type(pills.held) == "string" then return pills.held end
                if pills.held then return "Your layout sets this. Change it on the Layout page." end
                if type(own) == "function" then return own() end
                return own
            end)
        end
        pills.label = text
        return pills
    end
    -- Watch (a player's idea, 24 Dec 2026: Fear on his focus while he kills
    -- his target): a Debuffs bar's own row under Light up for anyone's
    -- debuffs, its spot set on refresh. Your target unless set; each bar its
    -- own, so Debuffs 2 can watch your focus beside Debuffs on your target.
    -- (Kept in options.ticks: the page's refresh is at its upvalue limit.)
    options.ticks.watch = Pills("Watch", 0, -151, 120, { "target", "focus" }, { target = "Target", focus = "Focus" }, "watch", {
        target = "This bar shows your debuffs on your target.",
        focus = "This bar shows your debuffs on your focus instead of your target, like Fear on a second enemy."
            .. " A change in a fight shows once it ends.",
    })
    -- The same choice on both When ready and On cooldown: Hide leaves the bar
    -- with nothing showing, Dim every icon dimmed, so nothing stands out.
    -- Each one's note says so while the other is on it too.
    local function Both(other, choice)
        if ns.BarData(state.bar)[other] ~= choice then return "" end
        return choice == "hide" and " Both are on Hide, so this bar shows nothing." or " Both are on Dim, so every icon is dimmed."
    end
    -- When ready: each icon in full, dimmed or hidden while its spell is
    -- ready, under the sliders.
    local whenReady = Pills("When ready", 0, -85, 156, ns.WHEN_READY, ns.WHEN_READY_NAMES, "whenReady", {
        show = "Each icon shows in full while it's ready.",
        dim = function() return "Each icon dims while it's ready, so the ones cooling down stand out." .. Both("onCooldown", "dim") end,
        hide = function() return "Each icon hides while it's ready, so only the ones cooling down show." .. Both("onCooldown", "hide") end,
    })
    -- The label and its choices as one part, for the tour to outline: the
    -- label ends above the buttons, so a box hung from it sat too high.
    local readyPart = CreateFrame("Frame", nil, options)
    readyPart:SetPoint("TOPLEFT", 0, -85)
    readyPart:SetSize(100 + 156, 20)
    whenReady.part = readyPart
    -- On cooldown, under it: the other way round, each icon in full, dimmed
    -- or hidden while its spell cools down (a player's idea).
    local onCooldown = Pills("On cooldown", 0, -107, 156, ns.WHEN_READY, ns.WHEN_READY_NAMES, "onCooldown", {
        show = "Every icon shows in full while it cools down.",
        dim = function()
            return "Each icon dims while it cools down, so the ones ready stand out." .. Both("whenReady", "dim")
        end,
        hide = function()
            return "Each icon hides while it cools down, so only the ready ones show." .. Both("whenReady", "hide")
        end,
    })
    -- And under that, an icon you can't cast now (blue, grey or red: no
    -- mana, rage or energy, out of range, or not usable yet) dimmed too,
    -- never more than dimmed: one hidden stays hidden. Off unless ticked.
    local dimUnusable = Option("Dim when you can't cast it", "dimUnusable", -129, function()
        if ns.BarData(state.bar).onlyShort then return SHORT_NOTE end
        return "Dims an icon while you can't cast it: not enough mana, rage or energy, out of range, or not usable yet."
    end, 0)
    -- And under that, how much of a dimmed icon shows (each Dim and the
    -- tick), each bar its own, 40% as it always was. Greyed while nothing
    -- on the bar dims.
    local dimOpacity = T:Slider(options, "Dimmed icons", ns.BAR_LIMITS.dimOpacity, 5, 280, function(value)
        B:SetOption(state.bar, "dimOpacity", value)
    end, sliderLabel)
    dimOpacity:SetPoint("TOPLEFT", 0, -151)
    -- Its value as a share, "40%", with room for it up to the track.
    dimOpacity.value:SetWidth(36)
    local setDim = dimOpacity.Set
    function dimOpacity:Set(value)
        setDim(self, value)
        self.value:SetText(value .. "%")
    end
    local function Dims(data)
        if data.onlyShort then return false end
        return data.whenReady == "dim" or data.onCooldown == "dim" or data.dimUnusable == true
    end
    window:Hint(dimOpacity, function()
        if ns.BarData(state.bar).onlyShort then return SHORT_NOTE end
        if not Dims(ns.BarData(state.bar)) then
            return "Nothing on this bar dims yet. Pick Dim on When ready or On cooldown, or tick Dim when you can't cast it."
        end
        return "How much of a dimmed icon shows: lower is fainter. Used by Dim above and by Dim when you can't cast it."
    end)
    -- On cooldown, its tick and Dimmed icons as one part, for the page's walkthrough.
    local cooldownPart = CreateFrame("Frame", nil, options)
    cooldownPart:SetPoint("TOPLEFT", 0, -107)
    cooldownPart:SetSize(280, 151 - 107 + 20)
    onCooldown.part = cooldownPart
    -- And under that, the cooldown bars only: the global cooldown's swipe on
    -- the icons after each cast, each bar its own, off unless ticked.
    local showGCD = Option("Show the global cooldown", "showGCD", -173,
        "After each cast, this bar's icons show the global cooldown's swipe, like your action bars."
            .. " An icon cooling down keeps showing its own cooldown.", 0)
    -- And beside it, the cooldown bars only (a player's report: Nightfall
    -- never lit Shadow Bolt): a spell's icon glows while a proc the game
    -- doesn't light is on you (IconAuras.lua), each bar its own, off unless
    -- ticked.
    local glowProcs = Option("Glow for more procs", "glowProcs", -173, function()
        if ns.BarData(state.bar).onlyShort then return SHORT_OVER end
        return "Lights a spell while a proc for it is up, even where the game doesn't, like Shadow Bolt with Shadow Trance."
    end)
    -- And beside Show the global cooldown, the cooldown bars only (a
    -- player's ask): icons stay in colour while they cool down, each bar its
    -- own, off unless ticked. Its short label fits the row's right half.
    local keepColour = Option("Keep colour", "keepColour", -173,
        "This bar's icons stay in colour while they cool down, instead of turning grey.", 210)
    -- Beside Dim when you can't cast it, the cooldown bars only (two players
    -- asked): icons hidden by When ready or On cooldown give up their spots
    -- out of combat. Its short label fits the row's right half.
    local closeGaps = Option("Close gaps", "closeGaps", -129, function()
        local data = ns.BarData(state.bar)
        local note = "Out of combat, hidden icons give up their spot so the rest close up. In combat every icon keeps its spot."
        if not (data.whenReady == "hide" or data.onCooldown == "hide" or data.onlyShort) then
            note = note .. " Nothing on this bar hides yet: set When ready or On cooldown to Hide."
        end
        return note
    end, 222)
    -- (Kept on Keep colour beside it: the page's Refresh is at the game's
    -- 60 upvalues, so it reaches this one through that one.)
    keepColour.closeGaps = closeGaps
    -- The cooldown bars only (a player's idea): the bar's icons hidden, each
    -- shown only while you lack the mana, rage or energy for it, each bar its
    -- own, off unless ticked. In the right column under New rows, or under
    -- Editing while that shows (placed on refresh).
    local onlyShort = Option("Show only when I can't afford it", "onlyShort", -151,
        "This bar's icons stay hidden, and one shows only while you haven't the mana, rage or energy to cast it."
            .. " When ready, On cooldown and Dim don't apply here.")
    -- Out of combat: show, fade or hide. The footer explains when bars come back.
    -- (Narrower than Grow's, for Hide when beside it.)
    local outOfCombat = Pills("Out of combat", 320, 0, 110, ns.OUT_OF_COMBAT, ns.OUT_OF_COMBAT_NAMES, "outOfCombat", function()
        if ns.Get("oocIgnoreTarget") then
            return "Out of combat. Bars come back in full in combat, while unlocked, and in Edit Mode."
        end
        return "Out of combat. Bars come back in full in combat, with an enemy targeted, while unlocked, and in Edit Mode."
    end)
    -- Beside it, Hide when (a player's idea): more times the bar hides out
    -- of combat, in a pop-up (ns.HideWhenPopup), lit in the accent while any
    -- is ticked. (Kept on Out of combat's choices: the page's Refresh is at
    -- the game's 60 upvalues, so it reaches this one through that one.)
    do
        local hideWhen = T:Button(options, "Hide when", 70, 20)
        hideWhen:SetPoint("TOPLEFT", 536, 0)
        hideWhen:SetScript("OnClick", function(self)
            window.hideWhenPanel = window.hideWhenPanel or ns.HideWhenPopup(window)
            window.hideWhenPanel:Toggle(self, state.bar)
        end)
        window:Hint(hideWhen, function()
            local words, form = ns.SwapWords(), ""
            if #ns.KnownForms() > 0 then form = words.one and (", in " .. words.one) or (", in a " .. words.what) end
            return "More times this bar hides out of combat: mounted, on a flight path, resting" .. form .. ", or with no target."
        end)
        -- Lit while any is ticked on the page's bar; the pop-up follows too.
        function hideWhen:Paint(key)
            -- (Show in full on mouseover, in the pop-up too, lights it as well.)
            local data = ns.BarData(key)
            local on = data.mouseover == true or (data.combatMode ~= nil and data.combatMode ~= "show")
            for _, field in ipairs(ns.HIDE_WHEN) do on = on or data[field] == true end
            local colour = on and T:Accent() or T.TEXT
            self.label:SetTextColor(colour[1], colour[2], colour[3])
            local panel = window.hideWhenPanel
            if panel and panel:IsOpen() and panel.bar == key then panel:Refresh() end
        end
        outOfCombat.hideWhen = hideWhen
        page.hideWhen = hideWhen
        -- Follow (BarExtras.lua), beside New rows: a Buffs or Debuffs bar by
        -- your cursor, a Cooldowns or Utility bar by your focus's nameplate,
        -- in a pop-up (ns.FollowPopup), lit while ticked. (Kept on Out of
        -- combat's choices too, for the page's Refresh.)
        local follow = T:Button(options, "Follow", 70, 20)
        follow:SetPoint("TOPLEFT", 536, -85)
        follow:SetScript("OnClick", function(self)
            window.followPanel = window.followPanel or ns.FollowPopup(window)
            window.followPanel:Toggle(self, state.bar)
        end)
        window:Hint(follow, function()
            if ns.AURA_BARS[state.bar] then return "Have this bar follow your mouse cursor." end
            return "Have this bar sit by your focus's nameplate, as a kick bar."
        end)
        function follow:Paint(key)
            local data = ns.BarData(key)
            local on = data.followCursor == true or data.focusPlate == true
            local colour = on and T:Accent() or T.TEXT
            self.label:SetTextColor(colour[1], colour[2], colour[3])
            local panel = window.followPanel
            if panel and panel:IsOpen() and panel.bar == key then panel:Refresh() end
        end
        outOfCombat.follow = follow
        page.follow = follow
    end
    local grow = Pills("Grow", 320, -63, 156, ns.GROW, ns.GROW_NAMES, "grow",
        "Which way a row grows as icons come and go: from its centre, or from its right or left edge.")
    local wrap = Pills("New rows", 320, -85, 110, ns.WRAP, ns.WRAP_NAMES, "wrap",
        "Where the next row goes when there are more icons than fit across.")
    -- The Debuffs bar's tick count (Count ticks, a player's idea: where on
    -- the icon, from 1 like stacks or from 0, its size and colour), in two
    -- rows under the rest while any of the bar's debuffs counts. (The
    -- Cooldowns and Utility bars' own is in a counting spell's panel.)
    local AT_NOTE = "Where the tick count sits on each icon."
    local tickAt = Pills("Tick count", 0, -129, 500, ns.TICK_AT_KEYS, ns.TICK_AT_NAMES, "tickAt", {
        TOPLEFT = AT_NOTE, TOP = AT_NOTE, TOPRIGHT = AT_NOTE, BOTTOMLEFT = AT_NOTE, BOTTOM = AT_NOTE,
        BOTTOMRIGHT = AT_NOTE .. TICK_AT_MORE.BOTTOMRIGHT, CENTER = AT_NOTE .. TICK_AT_MORE.CENTER,
    }, true)
    local tickFrom = T:Check(options, "Start at 1", function(self)
        B:SetOption(state.bar, "tickFrom", self:GetChecked() and 1 or 0)
        window:Refresh()
    end)
    -- Under the spots, after the size and colours (the seven spots take the row).
    tickFrom:SetPoint("TOPLEFT", 398, -153)
    window:Hint(tickFrom, TICK_FROM_NOTE)
    -- And beside it, On the edge (a player's ask): the count centred on the
    -- icon's border at its spot, half outside, like durations on nameplates.
    local tickEdge = T:Check(options, "On the edge", function(self)
        B:SetOption(state.bar, "tickEdge", self:GetChecked())
        window:Refresh()
    end)
    tickEdge:SetPoint("TOPLEFT", 492, -153)
    window:Hint(tickEdge, TICK_EDGE_NOTE)
    -- Its size, then its colour: one swatch that opens the colours, so the
    -- slider has the room the row of swatches had.
    local tickSize = T:Slider(options, "Size", ns.TICK_SIZE, 10, 260, function(value)
        B:SetOption(state.bar, "tickSize", value)
    end, 44)
    tickSize:SetPoint("TOPLEFT", 0, -151)
    -- Its value as a share, "100%", with room for it up to the track.
    tickSize.value:SetWidth(36)
    local setTickSize = tickSize.Set
    function tickSize:Set(value)
        setTickSize(self, value)
        self.value:SetText(value .. "%")
    end
    window:Hint(tickSize, "How big the tick count is: 100% follows the icon's size.")
    local tickColour = T:Text(options, "GameFontHighlight")
    tickColour:SetPoint("TOPLEFT", 276, -155)
    tickColour:SetText("Colour")
    local tickChoice = TickColour(window, options, state)
    tickChoice:SetPoint("TOPLEFT", 326, -151)
    -- Whether any of the page's Debuffs bar's debuffs (Debuffs 2's on its
    -- own page) counts its ticks now: one of yours (not another class's in a
    -- shared profile, whose tick you can't see).
    local function Counting()
        local key = state.bar
        for _, name in ipairs(ns.BarData(key).spells) do
            if B:CountsTicks(key, name) and ns.Spells:ForMe(name, key) and B:TickPace(name) then return true end
        end
        return false
    end
    page.options = { whenReady = whenReady, onCooldown = onCooldown, dimUnusable = dimUnusable, dimOpacity = dimOpacity,
        showGCD = showGCD, glowProcs = glowProcs, onlyShort = onlyShort, keepColour = keepColour, closeGaps = closeGaps, showMissing = showMissing, keepGreyed = keepGreyed,
        onlyMissing = onlyMissing, hidePet = hidePet, hideOutside = hideOutside, showNames = showNames, showTimer = showTimer, showAuras = showAuras, swapForm = swapForm,
        editing = editing,
        showSelf = showSelf, outOfCombat = outOfCombat, grow = grow, wrap = wrap,
        tickAt = tickAt, tickFrom = tickFrom, tickEdge = tickEdge, tickSize = tickSize, tickColour = tickColour,
        tickChoice = tickChoice, tickSwatches = tickChoice.swatches }

    -- The spell list -------------------------------------------------------------------
    local listPanel = CreateFrame("Frame", nil, page, "BackdropTemplate")
    listPanel:SetPoint("TOPLEFT", options, "BOTTOMLEFT", 0, -10)
    listPanel:SetPoint("BOTTOMRIGHT", -16, 12)
    T:Box(listPanel)
    -- (Narrow enough for Ticked only beside Show items and Show all ranks.)
    local search = T:Input(listPanel, "Search by name or spell ID", 224)
    search:SetPoint("TOPLEFT", 8, -8)
    search:SetScript("OnTextChanged", function(self)
        state.search = (self:GetText() or ""):lower():match("^%s*(.-)%s*$")
        window:Refresh()
    end)
    -- With a debuff on you typed in it (Weakened Soul), hovering it keeps that tip.
    window:Hint(search, function()
        return ns.Spells:SelfDebuffMatch(state.search, state.bar)
            or "Find a spell by name or ID. Three letters or more also finds spells outside your spellbook."
    end)
    page.search = search
    -- Trinkets and bag items only join the list when asked.
    local showItems = T:Check(listPanel, "Show items", function(self)
        ns.Set("listItems", self:GetChecked())
        window:Refresh()
    end)
    showItems:SetPoint("LEFT", search, "RIGHT", 14, 0)
    window:Hint(showItems, "Lists trinkets and usable bag items. Healthstones and potions are one icon each, whatever the rank.")
    -- Every rank you know as its own row, for casting a lower rank on purpose.
    local showRanks = T:Check(listPanel, "Show all ranks", function(self)
        ns.Set("listRanks", self:GetChecked())
        window:Refresh()
    end)
    showRanks:SetPoint("LEFT", showItems, "RIGHT", 14, 0)
    window:Hint(showRanks, "Every rank you know as its own row, for casting a lower rank on purpose.")
    -- Only the spells on this bar, so their own ticks are quick to reach (a
    -- player's idea): after the two ticks, or beside the search where an
    -- aura bar has neither (Refresh).
    local ticked = T:Check(listPanel, "Ticked only", function(self)
        ns.Set("listTicked", self:GetChecked())
        window:Refresh()
    end)
    ticked:SetPoint("LEFT", showRanks, "RIGHT", 14, 0)
    window:Hint(ticked, "Lists only the spells on this bar, with their own ticks.")
    page.showItems, page.showRanks, page.ticked = showItems, showRanks, ticked
    -- How the list shows ranks, on a line of its own under the search: too
    -- long to fit beside it with the two ticks.
    local ranks = T:Text(listPanel, "GameFontHighlightSmall", T.MUTED)
    ranks:SetPoint("TOPLEFT", 10, -34)
    ranks:SetWidth(inner - 20)
    page.ranks = ranks

    local listWidth = inner - 30
    -- On this client a scroll area pinned while the page is still hidden is
    -- never placed, and draws nothing; one placed by a single corner and a
    -- size isn't either. So it's pinned by two corners, again a moment after
    -- the page shows, once everything around it has been laid out.
    local scroll = T:Scroll(listPanel, listWidth)
    local function Pin()
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 8, -50)
        scroll:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -16, 6)
        scroll:ScrollTo(scroll:GetVerticalScroll() or 0)
    end
    Pin()
    page:HookScript("OnShow", function() C_Timer.After(0, Pin) end)
    window:Hint(scroll.thumb, ns.SCROLL_NOTE)
    page.list, page.listPanel = scroll, listPanel
    local rows = {}
    page.rows = rows

    -- Adds a spell that isn't in your spellbook, by name or ID, to this bar.
    local function AddOther(text)
        local _, message = B:Add(state.bar, text)
        window:Say(message)
    end

    local function Ticked(row, checked)
        local bar = state.bar
        if row.other then
            if checked then AddOther(row.other) end
        else
            local ok
            if ns.AURA_BARS[bar] then
                ok = B:SetAura(bar, row.spell, checked)
            else
                ok = B:Assign(row.spell, checked and bar or nil)
            end
            if not ok then window:Say(Full(bar)) end
        end
        window:Refresh()
    end

    local function Row(i)
        local row = rows[i]
        if row then return row end
        row = CreateFrame("Frame", nil, scroll.content)
        row:SetSize(listWidth, ROW)
        row.check = T:Check(row, nil, function(self) Ticked(row, self:GetChecked()) end)
        row.check:SetPoint("LEFT", 4, 0)
        -- The whole row is the tick's, as a tick's label is elsewhere: its
        -- spell's icon, name and rank click it too, and say what it does.
        row.check:SetHitRectInsets(-4, -(listWidth - 20), -(ROW - 16) / 2, -(ROW - 16) / 2)
        -- What ticking or unticking this row does, for the spell it holds now.
        -- A healthstone or potion family says how it works as it's put on,
        -- and one you carry none of (an item too) that it shows once you do.
        window:Hint(row.check, function()
            local bar, name = ns.BAR_NAMES[state.bar], row.label or ""
            if row.other and row.pinned then return "Add " .. name .. " to " .. bar .. " as its own icon, for this spell ID only." end
            if row.other then return "Add " .. name .. " to " .. bar .. ", by name: it isn't in your spellbook." end
            local entry = row.spell and ns.Spells:Find(row.spell)
            -- A trinket's buff says what it lights for, or why it can't,
            -- ticked too (it shows missing on the bar meanwhile).
            local trinket = entry and entry.trinket and (" " .. ns.Spells:TrinketNote(entry)) or ""
            if row.check:GetChecked() then return "Take " .. name .. " off " .. bar .. "." .. trinket end
            local family = (entry and entry.kind == "family"
                and " One icon for the best one you carry, switching as your bags change." or "")
                .. (entry and entry.kind == "shards" and " It counts how many you carry." or "")
                .. (entry and entry.hand and " It lights while that hand has an oil, stone, poison or imbue on, and shows which." or "")
                .. trinket
                .. (row.spell and B:CarryNote(row.spell) or "")
            local on = not ns.AURA_BARS[state.bar] and row.spell and B:Find(row.spell)
            if on and on ~= state.bar then return "Move " .. name .. " here from " .. ns.BAR_NAMES[on] .. "." .. family end
            return "Put " .. name .. " on " .. bar .. "." .. family
        end)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        ns.Style:Zoom(row.icon)
        row.name = T:Text(row, "GameFontHighlight")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.name:SetWordWrap(false)
        row.rank = T:Text(row, "GameFontHighlightSmall", T.MUTED)
        row.rank:SetPoint("LEFT", row.name, "RIGHT", 5, 0)
        -- Which other bar has the spell, right after its name and rank, so
        -- it can't be read as another row's.
        row.where = T:Text(row, "GameFontHighlightSmall", T.MUTED)
        row.where:SetPoint("LEFT", row.name, "RIGHT", 10, 0)
        row.header = T:Text(row, "GameFontHighlightSmall", T.MUTED)
        row.header:SetPoint("BOTTOMLEFT", 4, 3)
        -- On the Buffs and Debuffs pages, a ticked aura's own tick at the row's
        -- end (a player's idea): its icon glows while it's missing. Over the row's
        -- tick, whose click covers the whole row. A missing buff only shows
        -- (and glows) in its own spot, so it's greyed, saying why, until
        -- Show missing buffs greyed or Only show missing is ticked (the user:
        -- like Keep them greyed with no target); its own choice is kept.
        row.glow = T:Check(row, "Glow when missing", function(self)
            if row.spell then B:SetGlowMissing(state.bar, row.spell, self:GetChecked()) end
            window:Refresh()
        end)
        row.glow:SetWidth(18 + (row.glow.text:GetStringWidth() or 0))
        row.glow:SetPoint("RIGHT", -8, 0)
        row.glow:SetFrameLevel(row.check:GetFrameLevel() + 2)
        window:Hint(row.glow, function() return GlowNote(state.bar, row.spell) end)
        row.glow:Hide()
        -- On the Buffs page, a ticked buff's own Only when missing (a
        -- player's ask), just left of Glow when missing: its icon shows only
        -- while it's missing from you, in a spot of its own, as Only show
        -- missing does for every buff. Greyed, saying why, while Only show
        -- missing is on; its own choice is kept.
        row.only = T:Check(row, "Only when missing", function(self)
            if row.spell then B:SetOnlyWhenMissing(state.bar, row.spell, self:GetChecked()) end
            window:Refresh()
        end)
        row.only:SetWidth(18 + (row.only.text:GetStringWidth() or 0))
        row.only:SetPoint("RIGHT", -8, 0)
        row.only:SetFrameLevel(row.check:GetFrameLevel() + 2)
        window:Hint(row.only, function() return OnlyNote(state.bar) end)
        row.only:Hide()
        -- On the Debuffs page, a ticked debuff that ticks gets one there too
        -- (a player's idea: Bane of Agony's ticks): its icon counts them.
        row.ticks = T:Check(row, "Count ticks", function(self)
            if row.spell then B:SetCountTicks(state.bar, row.spell, self:GetChecked()) end
            window:Refresh()
        end)
        row.ticks:SetWidth(18 + (row.ticks.text:GetStringWidth() or 0))
        row.ticks:SetPoint("RIGHT", -8, 0)
        row.ticks:SetFrameLevel(row.check:GetFrameLevel() + 2)
        window:Hint(row.ticks, function() return TicksNote(state.bar, row.spell, row.label) end)
        row.ticks:Hide()
        rows[i] = row
        return row
    end

    -- Refresh ---------------------------------------------------------------------------
    local y, n

    local function Header(text)
        n = n + 1
        local row = Row(n)
        row:SetHeight(HEADER_ROW)
        row:SetPoint("TOPLEFT", 0, -y)
        row.header:SetText(text:upper())
        row.header:Show()
        row.spell, row.other, row.pinned = nil, nil, nil
        for _, part in ipairs({ row.check, row.icon, row.name, row.rank, row.where, row.glow, row.ticks, row.only }) do part:Hide() end
        row:Show()
        y = y + HEADER_ROW
    end

    local function Entry(icon, name, rankText, indent)
        n = n + 1
        local row = Row(n)
        row:SetHeight(ROW)
        row:SetPoint("TOPLEFT", 0, -y)
        row.header:Hide()
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", indent and 44 or 26, 0)
        row.icon:SetTexture(icon or 134400)
        row.name:SetText(name)
        row.rank:SetText(rankText or "")
        row.where:SetText("")
        row.where:ClearAllPoints()
        row.where:SetPoint("LEFT", (rankText or "") ~= "" and row.rank or row.name, "RIGHT", 10, 0)
        for _, part in ipairs({ row.check, row.icon, row.name, row.rank, row.where }) do part:Show() end
        row.glow:Hide() -- a ticked buff's only (Spell)
        row.ticks:Hide() -- and a ticked debuff's
        row.only:Hide() -- and a ticked buff's
        row:Show()
        y = y + ROW
        return row
    end

    local function Spell(entry, indent, rankText)
        local row = Entry(entry.icon, indent and entry.rankText or entry.shown or entry.name, rankText, indent)
        row.spell, row.other, row.label, row.pinned = entry.key, nil, entry.name, nil
        if ns.AURA_BARS[state.bar] then
            local on = B:HasAura(state.bar, entry.key)
            row.check:SetChecked(on)
            -- Glow when missing, for a buff or debuff on the bar.
            row.glow:SetShown(on)
            row.glow:SetChecked(B:GlowsMissing(state.bar, entry.key))
            if on then row.glow:SetUsable(B:MissingSpot(state.bar, entry.key)) end
            -- Only when missing, on the Buffs page for a buff on the bar,
            -- just left of Glow when missing; greyed while Only show missing
            -- does it for every buff.
            local kind = ns.BAR_KIND[state.bar] -- (an extra bar goes by its kind)
            local only = kind == "buff" and on
            row.only:SetShown(only)
            row.only:SetChecked(B:OnlyWhenMissing(state.bar, entry.key))
            if only then
                row.only:SetUsable(not ns.BarData(state.bar).onlyMissing)
                row.only:ClearAllPoints()
                row.only:SetPoint("RIGHT", row.glow, "LEFT", -14, 0)
            end
            -- Count ticks, on the Debuffs page for a debuff on the bar that
            -- ticks, just left of Glow when missing; greyed while its icon
            -- can't count (its hint says why), unless it's ticked, so it can
            -- be unticked.
            local ticks = kind == "debuff" and on and B:TickPace(entry.key) ~= nil
            row.ticks:SetShown(ticks)
            row.ticks:SetChecked(B:CountsTicks(state.bar, entry.key))
            if ticks then
                row.ticks:SetUsable(row.ticks:GetChecked() or not B:TickClash(state.bar, entry.key))
                row.ticks:ClearAllPoints()
                row.ticks:SetPoint("RIGHT", row.glow, "LEFT", -14, 0)
            end
        else
            local on = B:Find(entry.key)
            row.check:SetChecked(on == state.bar)
            -- A spell sits on one cooldown bar at a time; ticking it here moves it.
            if on and on ~= state.bar then
                row.where:SetText("on " .. ns.BAR_NAMES[on])
            elseif ns.Spells:PetAway(entry.key, state.bar) then
                -- Your pet's ability with no pet that knows it out: hidden on
                -- the bar, listed so it can be taken off (Spells.lua S:PetAway).
                row.where:SetText("shows while a pet that knows it is out")
            end
        end
        -- Left off the bar by its talent rule (Spells.lua S:TalentAway): listed, saying so.
        if (row.where:GetText() or "") == "" and ns.Spells:TalentAway(entry.key, state.bar) then
            row.where:SetText("hidden by its talent")
        end
    end

    -- What this bar can hold: procs have no cooldown of their own and are
    -- buffs on you, items put no aura on anyone, and a fixed rank adds
    -- nothing to an aura bar, which already counts every rank. A warlock's
    -- stones only light on your weapon, and a trinket's buff is on you, so
    -- only on the Buffs bar.
    -- (With Ticked only, an item on the bar is listed with Show items off.)
    local function Fits(entry, onlyTicked)
        local item, kind = ns.Spells:IsItem(entry), ns.BAR_KIND[state.bar]
        -- (Your pet's own procs, Frenzy say, only on a Pet Buffs bar: Spells.lua PET_PROCS.)
        if entry.pet and not ns.PetBar(state.bar) then return false end
        if kind == "buff" then return not item and entry.kind ~= "rank" end
        if entry.kind == "enchant" or entry.kind == "trinket" or entry.kind == "potion" then return false end
        if kind == "debuff" then return not item and entry.kind ~= "rank" and entry.kind ~= "proc" end
        if item then return ns.Get("listItems") or onlyTicked end
        return entry.kind ~= "proc"
    end

    -- Whether a spell is on this page's bar: its row's tick.
    local function OnBar(key)
        if ns.AURA_BARS[state.bar] then return B:HasAura(state.bar, key) == true end
        return B:Find(key) == state.bar
    end

    -- Ticked only: an entry and the lower ranks under it that are on the
    -- bar, or nil when neither is. Otherwise all of them.
    local function Listed(entry, lower, onlyTicked)
        if not onlyTicked then return lower end
        local ranks = {}
        for _, fixed in ipairs(lower) do
            if OnBar(fixed.key) then ranks[#ranks + 1] = fixed end
        end
        if OnBar(entry.key) or #ranks > 0 then return ranks end
        return nil
    end

    local function RefreshList()
        y, n = 0, 0
        local list = ns.Spells:Fresh()
        local text, listRanks = state.search, ns.Get("listRanks") and not ns.AURA_BARS[state.bar]
        local onlyTicked = ns.Get("listTicked") == true
        local id = tonumber(text)
        local line
        local known = {}
        for _, entry in ipairs(list) do
            -- Another character's spell added to a shared profile, or a
            -- passive with nothing to track here, stays off your list, as it
            -- stays off your bar (unticking it here would take it off
            -- theirs). Nor is it offered under Other spells, but for an ID
            -- that isn't passive given for a passive's name (the mage's
            -- Regeneration, where a troll's is saved). Known by name and by
            -- key: a spell pinned to one ID is known by both. Not an item in
            -- your bags on the Buffs or Debuffs page, which lists no items:
            -- an elixir has its buff's name, and the buff was never offered.
            local itemHere = ns.AURA_BARS[state.bar] and ns.Spells:IsItem(entry)
            if not itemHere and not ns.Spells:PassiveNote(entry.key, state.bar) then
                known[entry.name], known[entry.key] = true, true
            end
            -- On the Buffs page another class's spell added by name shows
            -- only while it's on this bar (a priest's Fortitude you track):
            -- not one another character added to another bar (a hunter's
            -- Call Pet in a shared profile). Your pet's ability hidden on a
            -- cooldown bar till a pet that knows it is out is listed, saying
            -- so (Spell), to be taken off (Spells.lua S:PetAway).
            local elsewhere = ns.BAR_KIND[state.bar] == "buff" and entry.added and ns.Spells:AnotherClass(entry.key)
                and not B:HasAura(state.bar, entry.key)
            local lower = listRanks and entry.lower or {}
            local ranks = Fits(entry, onlyTicked) and not elsewhere
                and (ns.Spells:ForMe(entry.key, state.bar) or ns.Spells:PetAway(entry.key, state.bar)
                    or ns.Spells:TalentAway(entry.key, state.bar))
                and (text == "" or entry.name:lower():find(text, 1, true) or (id and entry.spellID == id))
                and Listed(entry, lower, onlyTicked)
            if ranks then
                if text == "" and entry.line ~= line then
                    line = entry.line
                    Header(line or "")
                end
                Spell(entry, false, #lower > 0 and ("Highest (Rank " .. entry.rank .. ")") or entry.rankText)
                -- Lower ranks under the spell, each fixed to that rank.
                for _, fixed in ipairs(ranks) do Spell(fixed, true, "") end
            end
        end
        -- Searching also finds spells outside your spellbook, by name or ID.
        -- Not a passive this bar can't track (Underwater Breathing), which
        -- would only be turned away, nor one that wouldn't show here for you
        -- (another class's spell, a buff's ID on the Cooldowns page), which
        -- is turned away too. On the Buffs and Debuffs bars, an ID for
        -- another spell of a name already in your lists (the second
        -- Energized) is offered too: it goes on pinned to that ID. Not with
        -- Ticked only: none of them is on the bar.
        if not onlyTicked and (#text >= 3 or id) then
            local others = {}
            if id then
                local name = C_Spell.GetSpellName and C_Spell.GetSpellName(id)
                -- A consumable's buff not on you: the game has no name for it.
                if type(name) ~= "string" then name = ns.Spells:ItemBuffName(id) end
                local pinned = type(name) == "string" and ns.Spells:Pin(id, state.bar)
                if type(name) == "string" and not known[pinned or name] and not ns.Spells:AddNote(text, state.bar)
                    and not ns.Spells:SelfDebuffNote(text, state.bar) -- (a debuff on you: the footer says where)
                    and B:WouldShow(state.bar, text) then
                    local label = name .. " (ID " .. id .. ")"
                    others[1] = { name = pinned and label or name, label = label, lookup = text,
                        icon = C_Spell.GetSpellTexture(id), pinned = pinned or nil }
                end
            else
                -- Eight at most, from two dozen names, as some may not show
                -- here (another class's spell, a buff's name on a cooldown
                -- bar). The bar goes with the text, so the search leaves out
                -- the names only another bar takes: there are hundreds of
                -- consumable buffs, enough for a short search to fill two
                -- dozen names on its own, and this page would look up every
                -- one of them only to turn it away.
                for _, found in ipairs(ns.Spells:Suggest(text, 24, state.bar)) do
                    if #others < 8 and not known[found.name] and not ns.Spells:AddNote(found.name, state.bar)
                        and not ns.Spells:SelfDebuffNote(found.name, state.bar)
                        and B:WouldShow(state.bar, found.name) then
                        others[#others + 1] = { name = found.name, label = found.name, lookup = found.name,
                            icon = found.icon or ((found.iconID or found.spellID) and C_Spell.GetSpellTexture(found.iconID or found.spellID)) }
                    end
                end
            end
            if #others > 0 then
                Header("Other spells")
                for _, other in ipairs(others) do
                    local row = Entry(other.icon, other.label, "")
                    row.spell, row.other, row.label, row.pinned = nil, other.lookup, other.name, other.pinned
                    row.check:SetChecked(false)
                end
            end
        end
        -- Typing a debuff on you (Weakened Soul): the footer says where it's
        -- shown, on every refresh, as a message lasts until the next one.
        local selfNote = ns.Spells:SelfDebuffMatch(text, state.bar)
        if selfNote then window:Say(selfNote) end
        if n == 0 then
            Header(selfNote and "A debuff on you: see below" or text ~= "" and "No matches"
                or onlyTicked and "Nothing on this bar yet" or "Nothing to list")
        end
        for i = n + 1, #rows do rows[i]:Hide() end
        scroll.content:SetHeight(math.max(1, y))
        scroll:ScrollTo(scroll:GetVerticalScroll() or 0)
    end

    local function RefreshTray()
        local aura = ns.AURA_BARS[state.bar] ~= nil
        -- Your own entries: another class's, in a shared profile, stay hidden.
        local names, places = B:Mine(state.bar, true)
        -- Closer on the Cooldowns and Utility bars (TIGHT), with no join buttons.
        local cols, gap = aura and perRow or perRowTight, aura and GAP or TIGHT
        for n, key in ipairs(names) do
            local icon, i = TrayIcon(n), places[n]
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", 8 + ((n - 1) % cols) * (ICON + gap), -8 - math.floor((n - 1) / cols) * (ICON + gap))
            local entry = ns.Spells:Find(key)
            -- Named as in the list (two of one name read "Name (ID n)"); the
            -- self-debuff check below goes by the spell's own name.
            icon.index, icon.name, icon.spellName = i, entry and (entry.shown or entry.name) or key, entry and entry.name or key
            -- A spell you haven't learned yet shows greyed, in its own icon,
            -- as does one its talent rule leaves off the bar now.
            icon.texture:SetTexture(ns.Spells:Icon(key))
            icon.texture:SetDesaturated(entry == nil or ns.Spells:TalentHides(key, state.bar))
            -- An entry joins the one just before it, so only to one you can see.
            local follows = aura and n > 1 and places[n - 1] == i - 1
            local joined = follows and B:Joined(state.bar, i)
            icon.link:SetShown(follows)
            icon.link:SetLabel(joined and "-" or "+")
            local colour = joined and T:Accent() or T.MUTED
            icon.link.label:SetTextColor(colour[1], colour[2], colour[3])
            -- An icon starting a new row has its partner at the end of the row above.
            icon.bridge:SetShown(joined and (n - 1) % cols ~= 0)
            icon.pick:SetShown(aura and B:Picked(state.bar, i) and (B:Joined(state.bar, i) or B:Joined(state.bar, i + 1)))
            local own = B:OwnSettings(state.bar, key)
            icon.own:SetShown(own)
            icon.own.dot:SetShown(own)
            icon:Show()
        end
        -- Icons not in use go, with their join button and line: those sit on
        -- the tray, so hiding the icon alone would leave them behind.
        for n = #names + 1, #page.icons do
            local icon = page.icons[n]
            icon:Hide()
            icon.link:Hide()
            icon.bridge:Hide()
        end
        local lines = math.max(1, math.ceil(#names / cols))
        local trayHeight = 16 + lines * ICON + (lines - 1) * gap
        -- The note: right of the last row's icons where it fits; else on a
        -- line of its own under them while the tray is short of a full bar's
        -- rows (that one more row's room is spare on every page); else the
        -- short one on the last row, or none. None while the bar is empty.
        local note, kind = tray.note, ns.BAR_KIND[state.bar]
        local room = inner - 10 - (8 + (#names - (lines - 1) * cols) * (ICON + gap) - gap + 12)
        local rowMiddle = 8 + (lines - 1) * (ICON + gap) + ICON / 2
        note:SetText(TRAY_NOTE[kind] or TRAY_NOTE.cd)
        note:ClearAllPoints()
        if #names == 0 then
            note:Hide()
        elseif (note:GetStringWidth() or 0) <= room then
            note:SetPoint("RIGHT", tray, "TOPRIGHT", -10, -rowMiddle)
            note:Show()
        elseif lines < math.ceil(ns.BAR_MAX_SPELLS / cols) then
            trayHeight = trayHeight + TRAY_NOTE.line
            note:SetPoint("BOTTOMRIGHT", -10, 6)
            note:Show()
        else
            note:SetText(TRAY_NOTE.short)
            note:SetPoint("RIGHT", tray, "TOPRIGHT", -10, -rowMiddle)
            note:SetShown((note:GetStringWidth() or 0) <= room)
        end
        tray:SetHeight(trayHeight)
        empty:SetShown(#names == 0)
        empty:SetText(EMPTY[ns.BAR_KIND[state.bar]])
    end

    local function Refresh(key)
        if key ~= state.bar then
            state.bar, state.armed = key, nil
            scroll:ScrollTo(0)
            FollowAgain()
        end
        -- A bar swapping with your form shows the form you're in now, even
        -- with your bars off (when nothing hears it change).
        if ns.Swaps(key) and ns.FollowForm() then B:FormChanged() end
        local data = ns.BarData(key)
        local spells = B:Mine(key)
        local name = ns.BAR_NAMES[key]
        title:SetText(name:upper())
        local second = ns.EXTRAS_OF[key] == nil
        back:SetShown(second)
        title:ClearAllPoints()
        if second then title:SetPoint("LEFT", back, "RIGHT", 6, 0) else title:SetPoint("TOPLEFT", 16, -16) end
        local on = B:Enabled()
        local taken = on and ns.Layout ~= nil and ns.Layout:IsHidden(key)
        off:SetShown(not on)
        turnOn:SetShown(not on)
        out:SetShown(taken)
        putBack:SetShown(taken)
        count:SetShown(on and not taken)
        local aura = ns.AURA_BARS[key]
        local word = aura and aura.word or "icon"
        count:SetText(#spells == 0 and "Empty" or (#spells .. " " .. word .. (#spells == 1 and "" or "s")
            .. ", drag to reorder"))
        clear:SetLabel(state.armed == key and "Click again to clear" or ("Clear " .. name))
        -- Also while only buffs that show there for no one are left, so they
        -- can go (B:Leftovers), or your pet's abilities hidden till their pet
        -- is out (B:Waiting).
        clear:SetShown(#spells > 0 or state.armed == key or #B:Leftovers(key) > 0 or #B:Waiting(key) > 0)
        -- An extra bar's page: Remove bar, left of Clear (in its place while
        -- it's hidden). The four's add theirs from the list (Window.lua).
        -- (Where either shows, the ?'s note stays away: Window.lua.)
        another:SetShown(not ns.EXTRAS_OF[key])
        another:ClearAllPoints()
        if clear:IsShown() then another:SetPoint("RIGHT", clear, "LEFT", -6, 0) else another:SetPoint("TOPRIGHT", -16, -12) end
        -- Watch my pet, left of Remove bar: an extra Buffs bar's, for a class
        -- with a pet or a bar already watching one.
        local _, class = UnitClass("player")
        local petBar = ns.PetBar(key)
        another.pet:SetShown(ns.BAR_KIND[key] == "buff" and not ns.EXTRAS_OF[key]
            and (petBar or class == "HUNTER" or class == "WARLOCK"))
        another.pet:SetLabel(petBar and "Watch me" or "Watch my pet")
        another.pet:ClearAllPoints()
        another.pet:SetPoint("RIGHT", another, "LEFT", -6, 0)
        RefreshTray()
        size:Set(data.size)
        height:Set(data.heightPct)
        spacing:Set(data.spacing)
        across:Set(data.perRow)
        -- Icons per row and New rows apply on every bar, packed buffs too: the
        -- game's own aura layout wraps at the row width it's given (Buffs.lua
        -- F:Rows, 29 Nov 2026). (They were greyed on a packed bar for a day,
        -- on the mistaken belief that the game keeps those to one row.)
        local held = ns.Layout ~= nil and ns.Layout:Active()
        for _, pills in ipairs({ grow, wrap }) do
            pills.held = held
            pills:SetAlpha(held and .4 or 1)
            pills.label:SetAlpha(held and .4 or 1)
        end
        grow:SetSelected(data.grow)
        wrap:SetSelected(data.wrap)
        -- When ready, On cooldown, its tick, Dimmed icons and Show the global
        -- cooldown: the cooldown bars only, taller for them.
        for _, part in ipairs({ whenReady, whenReady.label, onCooldown, onCooldown.label, dimUnusable, dimOpacity, showGCD, glowProcs,
            onlyShort, keepColour, keepColour.closeGaps }) do
            part:SetShown(not aura)
        end
        -- (Retail: the game lights every proc itself, 1 Jan 2027.)
        if ns.RETAIL then glowProcs:Hide() end
        -- Show only when I can't afford it: When ready, On cooldown and Dim
        -- greyed with why while it's ticked, their choices kept.
        local short = not aura and data.onlyShort == true
        for _, pills in ipairs({ whenReady, onCooldown }) do
            pills.held = short and SHORT_NOTE or nil
            pills:SetAlpha(short and .4 or 1)
            pills.label:SetAlpha(short and .4 or 1)
        end
        -- The tick count's two rows, while a Debuffs bar counts any (a
        -- Cooldowns or Utility bar's are in a counting spell's panel).
        local kind = ns.BAR_KIND[key] -- (an extra bar's options are its kind's)
        local counting = kind == "debuff" and Counting()
        for _, part in ipairs({ tickAt, tickAt.label, tickFrom, tickEdge, tickSize, tickColour, tickChoice }) do part:SetShown(counting) end
        tickChoice:Paint()
        tickAt:SetSelected(data.tickAt)
        tickFrom:SetChecked(data.tickFrom == 1)
        tickEdge:SetChecked(data.tickEdge == true)
        tickSize:Set(data.tickSize)
        options:SetHeight(not aura and OPTIONS_COOLDOWN or counting and OPTIONS_TALL or OPTIONS)
        onCooldown:SetSelected(data.onCooldown)
        dimUnusable:SetChecked(data.dimUnusable)
        dimUnusable:SetUsable(not data.onlyShort)
        onlyShort:SetChecked(data.onlyShort)
        dimOpacity:Set(data.dimOpacity)
        dimOpacity:SetUsable(Dims(data))
        showGCD:SetChecked(data.showGCD)
        keepColour:SetChecked(data.keepColour)
        keepColour.closeGaps:SetChecked(data.closeGaps)
        glowProcs:SetChecked(data.glowProcs)
        glowProcs:SetUsable(not data.onlyShort)
        showMissing:SetShown(aura ~= nil)
        showMissing.text:SetText("Show missing " .. word .. "s greyed")
        showMissing:SetWidth(18 + (showMissing.text:GetStringWidth() or 0)) -- the label is its click area
        onlyMissing:SetShown(kind == "buff")
        onlyMissing:SetChecked(data.onlyMissing)
        -- (Read from the page's options: this function is at the game's limit of 60 upvalues.)
        for _, field in ipairs({ "hidePet", "hideOutside" }) do
            options.ticks[field]:SetShown(kind == "buff")
            options.ticks[field]:SetChecked(data[field])
        end
        -- Packed buffs have no fixed spot to put a name under.
        showNames:SetShown(not aura or not ns.BuffBar:Packed(data))
        whenReady:SetSelected(data.whenReady)
        showMissing:SetChecked(data.showMissing)
        showMissing:SetUsable(not data.onlyMissing)
        -- The Debuffs bar's own, usable with missing debuffs greyed ticked.
        keepGreyed:SetShown(kind == "debuff")
        keepGreyed:SetChecked(data.greyedNoTarget)
        keepGreyed:SetUsable(data.showMissing)
        -- In colour: on a Debuffs bar beside missing debuffs greyed, on a
        -- Buffs bar beside Show countdown numbers (its own row is full, and
        -- Show keybinds has the spot beside Show spell names since 26 Dec
        -- 2026), usable with either tick that leaves greyed spots.
        local colour = options.ticks.missingColour
        colour:SetShown(aura ~= nil)
        colour:SetChecked(data.missingColour)
        colour:SetUsable(data.showMissing == true or (kind == "buff" and data.onlyMissing == true))
        if aura and colour.placedAt ~= kind then
            colour.placedAt = kind
            colour:ClearAllPoints()
            colour:SetPoint("TOPLEFT", kind == "buff" and 510 or 232, kind == "buff" and -44 or -85)
        end
        -- Show keybinds: beside Show spell names, or in its spot while packed
        -- icons have no names; usable with the Look page's keybinds on. On
        -- a Buffs bar too since 26 Dec 2026.
        local keys = options.ticks.debuffKeys
        keys:SetShown(aura ~= nil)
        keys:SetChecked(data.debuffKeys)
        keys:SetUsable(ns.Get("keybinds") == true)
        local keysAt = showNames:IsShown() and 470 or 320
        if keys.placedAt ~= keysAt then
            keys.placedAt = keysAt
            keys:ClearAllPoints()
            keys:SetPoint("TOPLEFT", keysAt, -22)
        end
        -- Light up for anyone's debuffs: a row of its own on the left, under
        -- the tick count's two rows while those show.
        local anyone = options.ticks.anyCaster
        anyone:SetShown(kind == "debuff")
        anyone:SetChecked(data.anyCaster)
        local anyAt = counting and -173 or -129
        if anyone.placedAt ~= anyAt then
            anyone.placedAt = anyAt
            anyone:ClearAllPoints()
            anyone:SetPoint("TOPLEFT", 0, anyAt)
        end
        -- Watch: Target or Focus, its own row under that.
        local watch = options.ticks.watch
        watch:SetShown(kind == "debuff")
        watch.label:SetShown(kind == "debuff")
        watch:SetSelected(data.watch or "target")
        if watch.placedAt ~= anyAt then
            watch.placedAt = anyAt
            watch:ClearAllPoints()
            watch:SetPoint("TOPLEFT", 100, anyAt - 22)
            watch.label:ClearAllPoints()
            watch.label:SetPoint("TOPLEFT", 0, anyAt - 26)
        end
        -- Show cooldowns while missing: a row of its own under Watch.
        local cooldowns = options.ticks.missingCooldown
        cooldowns:SetShown(kind == "debuff")
        cooldowns:SetChecked(data.missingCooldown)
        cooldowns:SetUsable(data.showMissing == true)
        options.ticks.cooldownColour:SetShown(kind == "debuff")
        options.ticks.cooldownColour:Paint()
        if cooldowns.placedAt ~= anyAt then
            cooldowns.placedAt = anyAt
            cooldowns:ClearAllPoints()
            cooldowns:SetPoint("TOPLEFT", 0, anyAt - 44)
        end
        showNames:SetChecked(data.showNames)
        outOfCombat:SetSelected(data.outOfCombat)
        outOfCombat.hideWhen:Paint(key) -- (Hide when: lit while any is ticked)
        outOfCombat.follow:Paint(key) -- (and Follow)
        showTimer:SetChecked(data.showTimer)
        showAuras:SetShown(not aura)
        showAuras:SetChecked(data.showAuras)
        showAuras:SetUsable(not data.onlyShort)
        -- Swap with my form, for a character who knows a form (ticked in
        -- your profile); Editing with it ticked, naming whose icons show.
        -- (Every cooldown bar, Cooldowns 2 and 3 and Utility 2 and 3 too since
        -- 6 Dec 2026, and every Debuffs bar: not a Buffs bar.)
        local forms, swaps = ns.CanSwap(key) and #ns.KnownForms() > 0, ns.Swaps(key)
        swapForm:SetShown(forms)
        swapForm:SetChecked(swaps)
        if forms then
            local label = ns.SwapWords().label
            if swapForm.text:GetText() ~= label then
                swapForm.text:SetText(label)
                swapForm:SetWidth(18 + (swapForm.text:GetStringWidth() or 0)) -- the label is its click area
            end
        end
        local picking = forms and swaps
        editing:SetShown(picking)
        editing.label:SetShown(picking)
        if picking then editing.name:SetText(ns.FormName(ns.ShownForm(key))) end
        -- On a Debuffs bar's page, under your debuffs on you in the right
        -- column, or under the tick count's two rows while they show; Editing
        -- under it as ever, and the options taller for each.
        local swapAt = aura and counting and -173 or -129
        if swapForm.placedAt ~= swapAt then
            swapForm.placedAt = swapAt
            swapForm:ClearAllPoints()
            swapForm:SetPoint("TOPLEFT", 320, swapAt)
            editing:ClearAllPoints()
            editing:SetPoint("TOPLEFT", 420, swapAt - 22)
            editing.label:ClearAllPoints()
            editing.label:SetPoint("TOPLEFT", 320, swapAt - 26)
        end
        -- (A Debuffs page is three rows taller: Light up for anyone's debuffs,
        -- then Watch, then Show cooldowns while missing, on the left; Swap with my form and Editing sit beside
        -- them on the right, so they need no rows of their own there.)
        if aura then
            local base = counting and OPTIONS_TALL or OPTIONS
            if kind == "debuff" then
                options:SetHeight(base + 66)
            else
                options:SetHeight(base + (forms and 22 or 0) + (picking and 22 or 0))
            end
        end
        -- Show only when I can't afford it: under Editing while that shows,
        -- the options a row taller then; in its spot otherwise.
        if not aura then
            local shortAt = picking and -195 or -151
            if onlyShort.placedAt ~= shortAt then
                onlyShort.placedAt = shortAt
                onlyShort:ClearAllPoints()
                onlyShort:SetPoint("TOPLEFT", 320, shortAt)
            end
            options:SetHeight(OPTIONS_COOLDOWN + (picking and 22 or 0))
        end
        showSelf:SetShown(aura ~= nil)
        showSelf:SetChecked(data.selfDebuffs)
        if aura then
            showSelf.text:SetText(SELF_LABEL[kind])
            showSelf:SetWidth(18 + (showSelf.text:GetStringWidth() or 0)) -- the label is its click area
        end
        showItems:SetShown(not aura)
        showRanks:SetShown(not aura and not ns.RETAIL) -- (retail has no ranks)
        showItems:SetChecked(ns.Get("listItems"))
        showRanks:SetChecked(ns.Get("listRanks"))
        ticked:ClearAllPoints()
        ticked:SetPoint("LEFT", aura and search or showRanks, "RIGHT", 14, 0)
        ticked:SetChecked(ns.Get("listTicked"))
        -- An aura bar already counts every rank; Show all ranks lists the lower ones.
        ranks:SetText(aura and "Each spell shows once, and counts every rank."
            or ns.Get("listRanks") and "Each spell at your highest rank, with the lower ranks you know under it."
            or "Each spell shows once, at your highest rank.")
        RefreshList()
        -- A spell's own panel, while it's open for this bar (another bar's goes).
        local panel = window.spellPanel
        if panel and panel:IsShown() then
            if panel.bar == key then panel:Refresh() else panel:Hide() end
        end
    end

    -- A failure is reported once in chat instead of leaving the page half drawn.
    function page:Refresh(key)
        local ok, err = pcall(Refresh, key)
        page.listError = not ok and tostring(err) or nil
        if not ok and not page.reported then
            page.reported = true
            print("|cffffd100" .. ns.TITLE .. ":|r this page couldn't be drawn. Please report this: " .. page.listError)
        end
    end
end
