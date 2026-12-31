-- The Cast bar page in the /ccm window: your own cast bar under the Personal
-- Resource Display, and a swing timer that can share its spot, shown in a
-- live preview in the Look page's design, and their choices: each on or off,
-- their colours, the height, and whether the icon, name and time left show.
local _, ns = ...
local T = ns.Theme

local SWATCH = 20 -- a colour's swatch, which opens its colours
local SAMPLE ={ name = "Hearthstone", icon = "Interface\\Icons\\INV_Misc_Rune_01", total = 3 }
-- The batch preview: a few crafts of a long batch, counting down.
local BATCH_SAMPLE = { name = "Roasted Boar Meat", icon = "Interface\\Icons\\INV_Misc_Food_14", total = 3, count = 133, from = 4 }
local SWING_SAMPLE = 2.8 -- seconds between the preview's swings
-- The tick marks preview: a channel of five ticks, draining, with a mark
-- where each of the first four lands (the last is at its end).
local TICK_SAMPLE = { name = "Drain Life", icon = "Interface\\Icons\\Spell_Shadow_LifeDrain02", total = 5 }
local TICK_AT = { .8, .6, .4, .2 }
local SAMPLE_LAG = .18 -- seconds: the preview's latency
local DIM = .35 -- a preview bar whose tick is off
local SOUND_WIDTH = 150 -- the tick sound's picker

function ns.BuildCastBarPage(window, page, width)
    local C = ns.CastBar
    local inner = width - 32
    local function Changed()
        C:Apply()
        window:Refresh()
    end

    local title = T:Heading(page, "Cast bar")
    title:SetPoint("TOPLEFT", 16, -16)
    local status = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    status:SetPoint("LEFT", title, "RIGHT", 10, 0)
    page.status = status

    -- The preview: a cast bar like yours, filling over and over, and a swing
    -- timer under it. Each grows away from the middle as the height changes.
    local tray = CreateFrame("Frame", nil, page, "BackdropTemplate")
    tray:SetPoint("TOPLEFT", 16, -38)
    tray:SetSize(inner, 120)
    T:Flat(tray, T.PANEL, T.BORDER)
    local sample = C:Make(tray)
    sample:SetPoint("BOTTOMLEFT", tray, "LEFT", 12, 17)
    sample:SetWidth(300)
    sample.icon:SetTexture(SAMPLE.icon)
    sample.bar.name:SetText(SAMPLE.name)
    sample.bar:SetMinMaxValues(0, SAMPLE.total)
    local elapsed = 0
    sample:SetScript("OnUpdate", function(_, delta)
        elapsed = (elapsed + delta) % SAMPLE.total
        sample.bar:SetValue(elapsed)
        C:Time(sample.bar.time, SAMPLE.total - elapsed, SAMPLE.total)
    end)
    -- Its latency zone, while that's on, as wide as the bar lets it be.
    local function SampleLag()
        C:Lag(sample, SAMPLE_LAG / SAMPLE.total, math.floor(SAMPLE_LAG * 1000 + .5), false)
    end
    sample.bar:SetScript("OnSizeChanged", SampleLag)
    page.sample = sample
    local swingSample = C:Make(tray)
    swingSample:SetPoint("TOPLEFT", tray, "LEFT", 12, 11)
    swingSample:SetWidth(300)
    swingSample.bar:SetMinMaxValues(0, SWING_SAMPLE)
    local swung = 0
    swingSample:SetScript("OnUpdate", function(_, delta)
        swung = (swung + delta) % SWING_SAMPLE
        swingSample.bar:SetValue(swung)
        C:Time(swingSample.bar.time, SWING_SAMPLE - swung, SWING_SAMPLE)
    end)
    page.swingSample = swingSample
    local batchSample = C:Make(tray)
    batchSample:SetPoint("TOPLEFT", swingSample, "BOTTOMLEFT", 0, -6)
    batchSample:SetWidth(300)
    batchSample.icon:SetTexture(BATCH_SAMPLE.icon)
    batchSample.bar:SetMinMaxValues(0, BATCH_SAMPLE.total)
    local crafted = 0
    batchSample:SetScript("OnUpdate", function(_, delta)
        crafted = (crafted + delta) % (BATCH_SAMPLE.total * 5)
        local index = BATCH_SAMPLE.from + math.floor(crafted / BATCH_SAMPLE.total)
        local into = crafted % BATCH_SAMPLE.total
        batchSample.bar:SetValue(into)
        batchSample.bar.name:SetFormattedText("%s %d / %d", BATCH_SAMPLE.name, index, BATCH_SAMPLE.count)
        local left = math.floor((BATCH_SAMPLE.total - into) + (BATCH_SAMPLE.count - index) * BATCH_SAMPLE.total + .5)
        batchSample.bar.time:SetFormattedText("%d:%02d left", math.floor(left / 60), left % 60)
    end)
    page.batchSample = batchSample
    local tickSample = C:Make(tray)
    tickSample:SetWidth(300)
    tickSample.icon:SetTexture(TICK_SAMPLE.icon)
    tickSample.bar.name:SetText(TICK_SAMPLE.name)
    tickSample.bar:SetMinMaxValues(0, TICK_SAMPLE.total)
    local drained = 0
    tickSample:SetScript("OnUpdate", function(_, delta)
        drained = (drained + delta) % TICK_SAMPLE.total
        tickSample.bar:SetValue(TICK_SAMPLE.total - drained)
        C:Time(tickSample.bar.time, TICK_SAMPLE.total - drained, TICK_SAMPLE.total)
    end)
    tickSample.bar:SetScript("OnSizeChanged", function(bar) C:Marks(bar, TICK_AT) end)
    page.tickSample = tickSample
    local previewNote = T:Text(tray, "GameFontHighlightSmall", T.MUTED)
    previewNote:SetPoint("RIGHT", -12, 0)
    previewNote:SetJustifyH("RIGHT")
    previewNote:SetText("Preview. Changes show straight away.")

    local options = CreateFrame("Frame", nil, page)
    options:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", 0, -12)
    options:SetSize(inner, 280)
    page.options = options
    local function Tick(label, key, y, note)
        local check = T:Check(options, label, function(self)
            ns.Set(key, self:GetChecked())
            Changed()
        end)
        check:SetPoint("TOPLEFT", 0, y)
        window:Hint(check, note)
        return check
    end
    local shown = Tick("Show my cast bar under the resource display", "castBar", -4,
        "On, Blizzard's own cast bar is hidden. Off, another addon's cast bar works as before, and with the swing timer off too your rows close up.")
    local swings = Tick("Swing timer in this spot", "swingTimer", -26,
        "Main hand and ranged swings: Auto Shot for hunters, Ranged for other classes. A cast takes the spot while it lasts. "
        .. "Forever's own swing timers and EraUI's are separate: turn those off if you don't want two.")
    -- Always show, beside the swing timer's tick while that's on.
    local always = Tick("Always show", "swingAlways", -26,
        "The swing timer stays up between swings, empty, in and out of combat, instead of fading away.")
    always:ClearAllPoints()
    always:SetPoint("LEFT", swings, "RIGHT", 14, 0)
    page.always = always
    -- Both ticks as one part, for the tour to outline and put its box under.
    local ticks = CreateFrame("Frame", nil, options)
    ticks:SetPoint("TOPLEFT", shown, "TOPLEFT")
    ticks:SetPoint("BOTTOMLEFT", swings, "BOTTOMLEFT")
    ticks:SetWidth(math.max(shown:GetWidth(), swings:GetWidth()))
    page.ticks = ticks

    -- A width of their own, beside the swing timer's tick: its slider beside it, only while ticked.
    local ownWidth = Tick("Own width", "castOwnWidth", -26,
        "Off, your cast bar and swing timer are as wide as your resource display. On, pick their width, to line them up with your rows.")
    ownWidth:ClearAllPoints()
    ownWidth:SetPoint("TOPLEFT", 300, -26)
    local barWidth = T:Slider(options, "", ns.CAST_WIDTH, 1, inner - 300 - 96, function(value)
        ns.Set("castWidth", value)
        Changed()
    end, 1)
    barWidth:SetPoint("TOPLEFT", 396, -26)
    window:Hint(barWidth, "How wide your cast bar and swing timer are, icon included. They stay centred on your resource display.")
    page.ownWidth, page.barWidth = ownWidth, barWidth

    -- Over the display instead of under it, in the free space under Own width:
    -- right against it on that side, wherever its arrows on the Layout page
    -- had put it among your rows (Layout.lua).
    local above = T:Check(options, "Above the resource display", function(self)
        ns.Set("castAbove", self:GetChecked())
        if ns.Layout then ns.Layout:CastHome() end
        Changed()
    end)
    above:SetPoint("TOPLEFT", 300, -54)
    window:Hint(above, "Your cast bar and swing timer go just over your resource display instead of under it."
        .. " On the Layout page, their row's arrows move them among your rows.")
    page.above = above

    -- Off the display altogether: the blue box drags it, under Above.
    local free = T:Check(options, "Drag it anywhere", function(self)
        C:SetFree(self:GetChecked())
        Changed()
    end)
    free:SetPoint("TOPLEFT", 300, -82)
    window:Hint(free, "Lets you place your cast bar and swing timer anywhere. Drag the blue box to move them.")
    page.free = free

    -- Or just where Blizzard's own cast bar is, beside it: one or the other.
    local atNative = T:Check(options, "At Blizzard's spot", function(self)
        C:SetNative(self:GetChecked())
        Changed()
    end)
    atNative:SetPoint("TOPLEFT", 450, -82)
    window:Hint(atNative, "Your cast bar and swing timer sit where Blizzard's own cast bar is, as Edit Mode places it.")
    page.atNative = atNative
    page:HookScript("OnShow", function() C:PageOpen(true) end)
    page:HookScript("OnHide", function() C:PageOpen(false) end)

    -- A colour for one of them: its swatch opens the colours, and the
    -- chosen one clicked again goes back to its own (shown: the colour in use).
    local function Colours(caption, key, y, note, about, shown)
        local label = T:Text(options, "GameFontHighlight")
        label:SetPoint("TOPLEFT", 0, y - 4)
        label:SetText(caption)
        local choice = ns.ColourChoice(window, options, SWATCH, ns.SettingChoice(key, {
            keys = ns.BAR_COLOUR_KEYS,
            colourOf = function(colour) return ns.Style:BarColour(colour) end,
            shown = shown,
            pick = function(colour)
                ns.Set(key, ns.Get(key) ~= colour and colour or "default")
                Changed()
            end,
            note = note,
            about = about,
        }, Changed))
        choice:SetPoint("TOPLEFT", 100, y)
        local chosen = T:Text(options, "GameFontHighlightSmall", T.MUTED)
        chosen:SetPoint("TOPLEFT", 100 + choice:GetWidth() + 8, y - 4)
        choice.caption = label
        return choice, chosen
    end
    local colour, chosen = Colours("Cast colour", "castColour", -54,
        "A colour for your cast bar. Click it again for Blizzard's gold, green while channelling.",
        "Your cast bar's colour. Click for the colours.", function() return C:CastColour() end)
    local swingColour, swingChosen = Colours("Swing colour", "swingColour", -82,
        "A colour for your swing timer. Click it again for silver.",
        "Your swing timer's colour. Click for the colours.", function() return C:SwingColour() end)
    page.colour, page.swatches, page.chosen = colour, colour.swatches, chosen
    page.swingColour, page.swingSwatches, page.swingChosen = swingColour, swingColour.swatches, swingChosen
    -- Both rows of colours, their labels and swatches, as one part for the
    -- page's walkthrough (the ? in the title bar) to outline.
    local colours = CreateFrame("Frame", nil, options)
    colours:SetPoint("TOPLEFT", 0, -54)
    colours:SetSize(100 + colour:GetWidth(), 48)
    page.colours = colours

    local height = T:Slider(options, "Height", ns.CAST_HEIGHT, 1, 280, function(value)
        ns.Set("castHeight", value)
        Changed()
    end)
    height:SetPoint("TOPLEFT", 0, -114)
    window:Hint(height, "How tall your cast bar and swing timer are.")
    page.height = height

    local icon = Tick("Icon", "castIcon", -146, "The spell's icon at the left end, or your weapon's for the swing timer.")
    -- How far from the display, beside Icon (a player's idea, 15 Dec 2026):
    -- 4 where it's always been, 0 right against it.
    local gap = T:Slider(options, "Gap", ns.CAST_GAP, 1, 180, function(value)
        ns.Set("castGap", value)
        Changed()
    end, 80)
    gap:SetPoint("TOPLEFT", 100, -146)
    window:Hint(gap, "The space between your cast bar and your resource display, under it or over it. 0 puts them right together.")
    page.gap = gap
    local name = Tick("Name", "castName", -168, "The spell's name on the bar, or Main hand, Auto Shot or Ranged for the swing timer.")
    local timer = Tick("Time left", "castTime", -190, "Seconds left, at the right end.")
    -- The right-hand column: crafting beside the height, then the tick marks
    -- and, while they're on, their colour, style and width under them.
    local RIGHT = 300
    local batch = Tick("Crafting: time left for the batch", "castBatch", -114,
        "With Create All or a number of crafts, the bar shows which one you're on, like 4 / 133, and the time left for them all.")
    batch:ClearAllPoints()
    batch:SetPoint("TOPLEFT", RIGHT, -114)
    local marks = Tick("Tick marks on channelled spells", "castTicks", -146,
        "Marks on the bar where each tick of a channelled spell lands, like Drain Life, Mind Flay or Arcane Missiles.")
    marks:ClearAllPoints()
    marks:SetPoint("TOPLEFT", RIGHT, -146)
    page.shown, page.swing, page.icon, page.name, page.timer, page.batch = shown, swings, icon, name, timer, batch
    page.marks = marks
    -- A sound as each tick lands, cast bar on or off, under the tick marks'
    -- tick (beside their colour while that shows): its name between two
    -- arrows, which step through every one of the pulse's sounds and play
    -- each one; its name opens every group (T:SoundMenu). None (the default) is off.
    local soundNote = "A sound on each tick of a channelled spell, like Mind Flay, cast bar on or off. The arrows play each"
        .. " sound in turn; click the name to see them in groups."
    local soundLabel = T:Text(options, "GameFontHighlight")
    soundLabel:SetText("Sound")
    local sound = CreateFrame("Frame", nil, options, "BackdropTemplate")
    sound:SetSize(SOUND_WIDTH, 20)
    T:Flat(sound, T.FIELD, T.CONTROL_BORDER)
    local function PlaceSound(ticking)
        local x = ticking and RIGHT + 96 or RIGHT
        soundLabel:ClearAllPoints()
        soundLabel:SetPoint("TOPLEFT", x, -176)
        sound:ClearAllPoints()
        sound:SetPoint("TOPLEFT", x + 44, -172)
    end
    PlaceSound(false)
    local function Step(by)
        local key = ns.SoundStep(ns.Get("castTickSound"), by, true)
        ns.Set("castTickSound", key)
        C:PlayTick(key)
        Changed()
    end
    sound.back = T:Square(sound, "<")
    sound.back:SetPoint("LEFT", 1, 0)
    sound.back:SetScript("OnClick", function() Step(-1) end)
    sound.next = T:Square(sound, ">")
    sound.next:SetPoint("RIGHT", -1, 0)
    sound.next:SetScript("OnClick", function() Step(1) end)
    sound.play = CreateFrame("Button", nil, sound)
    sound.play:SetSize(SOUND_WIDTH - 2 * 18 - 8, 18)
    sound.play:SetPoint("CENTER")
    sound.play:SetScript("OnClick", function()
        T:SoundMenu(sound, ns.Get("castTickSound"), function(key)
            ns.Set("castTickSound", key)
            C:PlayTick(key)
            Changed()
        end, true)
    end)
    sound.name = T:Text(sound.play, "GameFontHighlightSmall")
    sound.name:SetPoint("CENTER")
    sound.name:SetJustifyH("CENTER")
    T:DropMark(sound.play, sound.name)
    sound.label = soundLabel
    for _, button in ipairs({ sound.back, sound.play, sound.next }) do window:Hint(button, soundNote) end
    page.tickSound = sound
    local tickParts = {}
    local tickColourLabel = T:Text(options, "GameFontHighlight")
    tickColourLabel:SetPoint("TOPLEFT", RIGHT, -176)
    tickColourLabel:SetText("Colour")
    tickParts[#tickParts + 1] = tickColourLabel
    local tickColour = ns.ColourChoice(window, options, SWATCH, ns.SettingChoice("castTickColour", {
        keys = ns.TICK_COLOUR_KEYS,
        colourOf = function(key) return C:MarkColour(key) end,
        shown = function() return C:MarkColour() end,
        pick = function(key)
            ns.Set("castTickColour", key)
            Changed()
        end,
        note = function(key)
            return (key == "white" and "White" or key == "black" and "Black" or ns.BAR_COLOUR_NAMES[key]) .. " tick marks."
        end,
        about = "The tick marks' colour. Click for the colours.",
    }, Changed))
    tickColour:SetPoint("TOPLEFT", RIGHT + 52, -172)
    tickParts[#tickParts + 1] = tickColour
    local styleLabel = T:Text(options, "GameFontHighlight")
    styleLabel:SetPoint("TOPLEFT", RIGHT, -198)
    styleLabel:SetText("Style")
    tickParts[#tickParts + 1] = styleLabel
    local styles = {}
    for _, key in ipairs(ns.TICK_STYLE_KEYS) do styles[#styles + 1] = { key = key, label = ns.TICK_STYLE_NAMES[key] } end
    local tickStyle = T:Segmented(options, styles, 120, function(key)
        ns.Set("castTickStyle", key)
        Changed()
    end)
    tickStyle:SetPoint("TOPLEFT", RIGHT + 52, -194)
    for _, button in ipairs(tickStyle.buttons) do
        window:Hint(button, "Notches are short marks on the bar's edges. Lines go right across it.")
    end
    tickParts[#tickParts + 1] = tickStyle
    local tickWidth = T:Slider(options, "Width", ns.CAST_TICK_WIDTH, 1, inner - RIGHT - 184, function(value)
        ns.Set("castTickWidth", value)
        Changed()
    end, 44)
    tickWidth:SetPoint("TOPLEFT", RIGHT + 184, -194)
    window:Hint(tickWidth, "How wide each tick mark is, in screen pixels.")
    tickParts[#tickParts + 1] = tickWidth
    page.tickColour, page.tickSwatches, page.tickStyle, page.tickWidth = tickColour, tickColour.swatches, tickStyle, tickWidth
    -- Latency, under the tick marks (and their choices while they show):
    -- the tick and Show ms beside it, then, while it's on, its colour.
    local latency = Tick("Latency on the bar", "castLatency", -204,
        "Your latency as a zone at the end of each cast, the start of a channel: once the bar reaches it, the cast is"
        .. " done on the server, so you can start the next.")
    local latencyMs = Tick("Show ms", "castLatencyText", -204, "How long the zone is, in ms, at the right end of the bar.")
    local latencyLabel = T:Text(options, "GameFontHighlight")
    latencyLabel:SetText("Colour")
    local latencyColour = ns.ColourChoice(window, options, SWATCH, ns.SettingChoice("castLatencyColour", {
        keys = ns.LATENCY_COLOUR_KEYS,
        colourOf = function(key) return C:LagColour(key) end,
        shown = function() return C:LagColour() end,
        pick = function(key)
            ns.Set("castLatencyColour", key)
            Changed()
        end,
        note = function(key)
            return key == "paler" and "A paler shade of your cast bar's own colour for the latency zone."
                or ((key == "red" and "Red" or key == "white" and "White" or key == "black" and "Black"
                or ns.BAR_COLOUR_NAMES[key]) .. " latency zone, in your bar's texture.")
        end,
        about = "The latency zone's colour. Click for the colours.",
    }, Changed))
    page.latency, page.latencyMs, page.latencyColour, page.latencySwatches = latency, latencyMs, latencyColour, latencyColour.swatches
    -- Where they go: under the tick sound, or under the tick marks' choices.
    local function PlaceLatency(ticking)
        local y = ticking and -222 or -204
        latency:ClearAllPoints()
        latency:SetPoint("TOPLEFT", RIGHT, y)
        latencyMs:ClearAllPoints()
        latencyMs:SetPoint("TOPLEFT", RIGHT + 170, y)
        latencyLabel:ClearAllPoints()
        latencyLabel:SetPoint("TOPLEFT", RIGHT, y - 26)
        latencyColour:ClearAllPoints()
        latencyColour:SetPoint("TOPLEFT", RIGHT + 52, y - 22)
    end
    PlaceLatency(false) -- a place from the start, so its pop-up has one to go under
    -- The time: seconds left, or left / the whole cast, beside Time left.
    local timeFormat = T:Segmented(options, { { key = "left", label = "1.5" }, { key = "total", label = "1.5 / 3.0" } }, 180,
        function(key)
            ns.Set("castTimeFormat", key)
            Changed()
        end)
    timeFormat:SetPoint("TOPLEFT", 100, -190)
    for _, button in ipairs(timeFormat.buttons) do
        window:Hint(button, "The time on the bar: seconds left, or seconds left / the whole cast.")
    end
    page.timeFormat = timeFormat
    -- How big the name and time are, beside Name, as Time left's choice is.
    local textSize = T:Slider(options, "Text size", ns.CAST_TEXT_SIZE, 10, 180, function(value)
        ns.Set("castTextSize", value)
        Changed()
    end, 80)
    textSize.value:SetWidth(36)
    local setTextSize = textSize.Set
    function textSize:Set(value)
        setTextSize(self, value)
        self.value:SetText(value .. "%")
    end
    textSize:SetPoint("TOPLEFT", 100, -168)
    window:Hint(textSize, "How big the name and time are on your cast bar and swing timer. 100% is the size the Height gives them.")
    page.textSize = textSize
    -- The height and the three ticks under it (Gap, Text size and the time's
    -- choice beside them) as one part, for the walkthrough.
    local parts = CreateFrame("Frame", nil, options)
    parts:SetPoint("TOPLEFT", 0, -114)
    parts:SetSize(280, 190 + 20 - 114)
    page.parts = parts

    -- Melee and Auto Shot together (a player's idea, 9 Dec 2026: melee
    -- weaving), under Time left, only while the swing timer's on.
    local together = Tick("Melee weaving", "swingBoth", -222,
        "Its own bar under the cast bar: Auto Shot on top with its last half second in red, melee below. For melee weaving.")
    page.together = together

    -- Under the left-hand column, clear of the right's.
    local about = T:Text(options, "GameFontHighlightSmall", T.MUTED)
    about:SetPoint("TOPLEFT", 0, -248)
    about:SetWidth(280)
    -- (Shorter, 10 Dec 2026, so Melee and Auto Shot together fits above it.)
    about:SetText("It sits under your resource display and keeps its room between casts.")
    page.about = about
    -- While the cast bar and the swing timer are both off: "The cast bar is
    -- off." and Tick it, which ticks the cast bar's tick; the rest dimmed,
    -- both ticks in full (Theme.lua T:OffLine). The preview bars dim on
    -- their own (Refresh).
    T:OffLine(window, page, { name = "The cast bar", after = title, status = status, ticks = { shown, swings },
        parts = { options } })

    local function Paint(choice, label, key, default)
        local picked = ns.Get(key)
        choice:Paint()
        label:SetText(picked == "default" and default or picked == ns.CUSTOM and ns.CUSTOM_NAME or ns.BAR_COLOUR_NAMES[picked])
    end

    function page:Refresh()
        -- (Retail: no swing timer, so its ticks are gone. Audit 31 Dec 2026.)
        local casts, swinging = ns.Get("castBar"), ns.Get("swingTimer") and not ns.RETAIL
        self.off:Update(casts or swinging)
        local over = ns.Get("castAbove") and true or false
        local where = over and "above" or "under"
        local dragged = ns.Get("castFree") and true or false
        local atSpot = ns.Get("castNative") and true or false
        if atSpot and (casts or swinging) then
            status:SetText(casts and "Where Blizzard's cast bar is, which stays hidden." or "Swing timer where Blizzard's cast bar is.")
        elseif dragged and casts and swinging then
            status:SetText("Cast bar and swing timer where you dragged them. Blizzard's cast bar is hidden.")
        elseif dragged and casts then
            status:SetText("Where you dragged it. Blizzard's cast bar is hidden.")
        elseif dragged and swinging then
            status:SetText("Swing timer where you dragged it. Casts show on Blizzard's cast bar.")
        elseif casts and swinging then
            status:SetText("Cast bar and swing timer " .. where .. " your resource display. Blizzard's cast bar is hidden.")
        elseif casts then
            status:SetText((over and "Above" or "Under") .. " your Personal Resource Display. Blizzard's cast bar is hidden.")
        elseif swinging then
            status:SetText("Swing timer " .. where .. " your resource display. Casts show on Blizzard's cast bar.")
        else
            status:SetText("Off. Your rows close up, and other cast bar addons work as before.")
        end
        about:SetText(dragged and "It stays where you drag it, and your rows close up."
            or ("It sits " .. (over and "above" or "under") .. " your resource display and keeps its room between casts."))
        shown:SetChecked(casts)
        swings:SetChecked(swinging)
        swings:SetShown(not ns.RETAIL)
        for _, part in ipairs({ swingColour, swingColour.caption, swingChosen }) do part:SetShown(not ns.RETAIL) end
        always:SetChecked(ns.Get("swingAlways"))
        always:SetShown(swinging and true or false)
        together:SetChecked(ns.Get("swingBoth"))
        together:SetShown(swinging and true or false)
        above:SetChecked(over)
        free:SetChecked(dragged)
        atNative:SetChecked(atSpot)
        ownWidth:SetChecked(ns.Get("castOwnWidth"))
        barWidth:SetShown(ns.Get("castOwnWidth") and true or false)
        barWidth:Set(ns.Get("castWidth"))
        icon:SetChecked(ns.Get("castIcon"))
        name:SetChecked(ns.Get("castName"))
        timer:SetChecked(ns.Get("castTime"))
        batch:SetChecked(ns.Get("castBatch"))
        marks:SetChecked(ns.Get("castTicks"))
        sound.name:SetText(ns.PULSE_SOUND_NAMES[ns.Get("castTickSound")] or ns.PULSE_SOUND_NAMES.none)
        height:Set(ns.Get("castHeight"))
        gap:Set(ns.Get("castGap"))
        textSize:Set(ns.Get("castTextSize"))
        Paint(colour, chosen, "castColour", "Blizzard's gold")
        Paint(swingColour, swingChosen, "swingColour", "Silver")
        C:Look(sample, false)
        C:Look(batchSample, false)
        C:SwingLook(swingSample)
        -- Auto Shot for hunters, the main hand for everyone else.
        local ranged = C:Hunter()
        swingSample.icon:SetTexture(C:SwingIcon(ranged))
        swingSample.bar.name:SetText(C:SwingName(ranged))
        -- Each preview bar dims while its tick is off.
        sample:SetAlpha(casts and 1 or DIM)
        swingSample:SetAlpha(swinging and 1 or DIM)
        -- The tick marks' choices and preview only while they're on.
        local ticking = ns.Get("castTicks") and true or false
        for _, piece in ipairs(tickParts) do piece:SetShown(ticking) end
        tickColour:Paint()
        tickStyle:SetSelected(ns.Get("castTickStyle"))
        tickWidth:Set(ns.Get("castTickWidth"))
        -- Latency: Show ms and the colours only while it's on.
        local lagging = ns.Get("castLatency") and true or false
        latency:SetChecked(lagging)
        latencyMs:SetChecked(ns.Get("castLatencyText"))
        latencyMs:SetShown(lagging)
        latencyLabel:SetShown(lagging)
        latencyColour:SetShown(lagging)
        latencyColour:Paint()
        PlaceLatency(ticking)
        PlaceSound(ticking)
        timeFormat:SetSelected(ns.Get("castTimeFormat"))
        SampleLag()
        C:Look(tickSample, true)
        tickSample:SetAlpha(casts and 1 or DIM)
        C:Marks(tickSample.bar, TICK_AT)
        -- The batch and tick previews only while their ticks are on, under
        -- the swing timer: the tray grows for them, and the rows stay in its
        -- middle (for two, at any height).
        local batching = ns.Get("castBatch") and true or false
        batchSample:SetShown(batching)
        tickSample:SetShown(ticking)
        local extras = (batching and 1 or 0) + (ticking and 1 or 0)
        tray:SetHeight(extras == 2 and 156 or extras == 1 and 120 or 92)
        local shift = extras == 2 and ns.Get("castHeight") + 6 or extras == 1 and 14 or 0
        sample:ClearAllPoints()
        sample:SetPoint("BOTTOMLEFT", tray, "LEFT", 12, 3 + shift)
        swingSample:ClearAllPoints()
        swingSample:SetPoint("TOPLEFT", tray, "LEFT", 12, -3 + shift)
        tickSample:ClearAllPoints()
        tickSample:SetPoint("TOPLEFT", batching and batchSample or swingSample, "BOTTOMLEFT", 0, -6)
    end
end
