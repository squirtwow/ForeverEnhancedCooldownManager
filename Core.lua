-- Forever Enhanced Cooldown Manager: saved settings, the /ccm command, Escape
-- for the window and the entry in Options > AddOns. Each feature lives in its
-- own file and starts from here once the saved settings are loaded.
local ADDON, ns = ...

ns.TITLE = "Forever Enhanced Cooldown Manager"
ns.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
-- Running on retail (Squirt playing retail, 31 Dec 2026): Forever's game
-- data (Ranks.lua, the class lists) doesn't fit there, so the parts built on
-- it read the game instead or step aside. Never on Forever.
ns.RETAIL = type(GetBuildInfo) == "function" and (select(4, GetBuildInfo()) or 0) >= 100000

-- The addon's version, filled in when it's packaged for release; "dev" for a
-- copy straight from the source.
function ns.Version()
    local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    local version = get and get(ADDON, "Version")
    if type(version) ~= "string" or version == "" or version:find("@", 1, true) then return "dev" end
    return version
end

-- The version of whatever waits for the next update's number: its notes
-- (Notes.lua) and the tour steps it adds (Tour.lua). The release gives them
-- that number in place of this.
ns.UNRELEASED = "Unreleased"

-- A version as numbers to compare part by part ("1.10.2" is 1, 10, 2), or nil
-- if it isn't one. What's unreleased comes after every release, and a copy
-- straight from the source ("dev") after that.
local function VersionParts(version)
    if version == ns.UNRELEASED then return { math.huge } end
    if version == "dev" then return { math.huge, math.huge } end
    local digits = type(version) == "string" and version:match("^v?(%d+[%d%.]*)")
    if not digits then return nil end
    local parts = {}
    for part in digits:gmatch("%d+") do parts[#parts + 1] = tonumber(part) end
    return parts
end

-- -1, 0 or 1 as version a is older than, the same as or newer than b ("1.1"
-- is "1.1.0"); nil if either isn't a version.
function ns.CompareVersions(a, b)
    a, b = VersionParts(a), VersionParts(b)
    if not (a and b) then return nil end
    for i = 1, math.max(#a, #b) do
        local x, y = a[i] or 0, b[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    return 0
end

-- A game in Chinese, Korean or Russian: Friz Quadrata and the game's other
-- Latin fonts can't write its names, so its own font is the default there.
local LOCALE = GetLocale and GetLocale()
ns.GAME_FONT_FIRST = LOCALE == "zhCN" or LOCALE == "zhTW" or LOCALE == "koKR" or LOCALE == "ruRU"
local FONT = ns.GAME_FONT_FIRST and "game" or "friz"

ns.DEFAULTS = {
    skin = true,
    useBars = false, -- the addon's own bars
    -- On the Buffs and Debuffs bars, one family's one-at-a-time spells side
    -- by side are one icon (Seals, Curses...; General page; a player's idea).
    groupFamilies = true,
    -- Out of combat, an enemy targeted doesn't bring bars set to Fade or Hide
    -- back (General page; a player's idea): off unless ticked.
    oocIgnoreTarget = false,
    -- Out of ammo, the best arrows or shot in your bags go in the ammo slot,
    -- out of a fight (General page, Spells.lua): off unless ticked.
    ammoSwap = false,
    listItems = false, -- show trinkets and bag items in the /ccm spell list
    listRanks = false, -- show every rank you know as its own row
    listTicked = false, -- show only the spells on the bar whose page it is (a player's idea)
    accent = "purple", -- the /ccm window's accent colour (orange until 1.4.4; purple keeps it apart from other addons)
    windowScale = 100, -- the /ccm window's size with its pop-ups and panels, in percent (Look page; a player's ask)
    barStyle = "glass", -- Blizzard's Tracked Bars: glass, split, outline or block
    barColour = "orange", -- and their colour
    colourFade = false, -- every bar's fill fades from a deeper shade of its colour into a lighter one (Look page)
    barTexture = "flat", -- the fill of the addon's bars and the restyled ones: flat, or one of the game's (Look page)
    font = FONT, -- the numbers and text on icons and bars: Friz Quadrata, or another of the game's fonts
    prdSkin = true, -- Blizzard's Personal Resource Display in the same design
    prdHideRepeat = true, -- its second mana bar hidden while the main one is mana
    prdHideSpent = false, -- the flash of power just spent on its power bar tinted clear (a player's idea)
    prdByAmount = false, -- health red when low to green when full, power darker as it empties (ResourceExtras.lua)
    prdQueued = false, -- a next-swing spell's cost as a dark band on its power bar until it goes off (ResourceExtras.lua)
    queuedSpell = false, -- the spell going off next as an icon beside your own cast bar (a player's idea; ResourceExtras.lua)
    prdHighlight = false, -- the power bar in colours of its own from levels up (a player's idea; ResourceExtras.lua)
    -- Its three levels (ns.HIGHLIGHT_LEVELS): each on or off, its level as a
    -- share of your most (60 rage of 100), its colour (one of Colour by time
    -- left's, or Custom) and a pulsing edge round the bar from it.
    -- (Squirt's defaults, 10 Dec 2026: 80 green, 50 orange, 25 red, all on, no glow.)
    prdHigh1 = true, prdHigh1At = 80, prdHigh1Colour = "green", prdHigh1ColourCustom = "", prdHigh1Glow = false,
    prdHigh2 = true, prdHigh2At = 50, prdHigh2Colour = "orange", prdHigh2ColourCustom = "", prdHigh2Glow = false,
    prdHigh3 = true, prdHigh3At = 25, prdHigh3Colour = "red", prdHigh3ColourCustom = "", prdHigh3Glow = false,
    prdHighFull = true, -- at full the bar shows its own colour again (Squirt, 10 Dec 2026: a full rogue stays yellow)
    -- Show spell cost (a player's idea, 18 Dec 2026; ResourceExtras.lua): one
    -- cast of the spell named shaded at the end of the bar it's paid from,
    -- and a mark at each further cast, so the pieces left are the casts left.
    prdCost = false,
    prdCostSpell = "", -- the spell, by name or ID

    prdHealth = "default", -- its bars' colours: Blizzard's, or a bar colour
    prdPower = "default",
    prdEnergyColour = "default", -- a druid's power bar in cat form, or prdPower's colour (a player's idea)
    prdRageColour = "default", -- and in bear form
    prdMatch = true, -- while a layout holds your bars, the display is as wide as your widest row
    prdMatchRow = "widest", -- or as wide as one row you pick (a player's idea): a bar's key, the row it's on
    prdOwnWidth = false, -- a width of your own for the display (a player's idea), while no layout matches it to your rows
    prdWidth = 200,
    prdCombo = false, -- the addon's own combo points under the display
    prdComboColour = "default", -- their colour: the addon's red, or a bar colour
    prdComboHeight = 0, -- their height (a player's idea): 0 as tall as your power bar, or 3 to 30
    prdComboAt = "below", -- under the display's lowest bar, or over its health bar
    prdComboColumn = false, -- or standing as a column beside your bars, filling bottom to top (a player's idea)
    prdComboSide = "right", -- and on which side of them
    prdVertical = false, -- your power as an upright bar of the addon's own beside your bars (a player's idea)
    prdVertSide = "left", -- on which side of them
    prdVertWidth = 10, -- and how wide
    prdVertHeight = 100, -- and how tall, in percent of your bars' height, from their top (Squirt, 3 Dec 2026)
    prdHideFlat = false, -- with it on, the display's own power bar made invisible (Squirt, 3 Dec 2026)
    prdEnergy = false, -- druids: an energy bar under the display out of cat form
    -- The display's health and power bars each shown always, or only under
    -- (or, power only, over) a percent (a player's idea, 17 Dec 2026; ResourceExtras.lua).
    prdHealthOnly = "always",
    prdHealthOnlyAt = 50,
    prdPowerOnly = "always",
    prdPowerOnlyAt = 30,
    -- The addon's own text on the display's health and power bars (Look page,
    -- Set up; Resource.lua): off unless ticked.
    prdText = false,
    prdHealthAt = "centre", -- where on the health bar: centre, sides (a left and right pair) or off
    prdHealthCentre = "value", -- what each spot shows: value, both (value / max) or percent; left and right also none
    -- (and on the health bar heals or absorbs)
    prdHealthLeft = "value",
    prdHealthRight = "percent",
    prdPowerAt = "centre", -- the same for the power bar
    prdPowerCentre = "value",
    prdPowerLeft = "value",
    prdPowerRight = "percent",
    prdExtraAt = "off", -- the same for a druid's extra mana bar in forms, off until picked
    prdExtraCentre = "value",
    prdExtraLeft = "value",
    prdExtraRight = "percent",
    prdEnergyAt = "off", -- and for a druid's energy bar in other forms
    prdEnergyCentre = "value",
    prdEnergyLeft = "value",
    prdEnergyRight = "percent",
    -- Each bar's own size for its text, set in Set up: 0 goes by prdTextSize
    -- (the size all of it had before), the thinner bars start smaller.
    prdHealthSize = 0,
    prdPowerSize = 0,
    prdExtraSize = 10,
    prdEnergySize = 10,
    prdTextNumbers = "full", -- full (4,321) or short (4.3K), both written by the game
    prdTextSize = 10,
    prdTextFont = "look", -- the Look page's font, or one of the game's own just for this text
    castBar = false, -- the addon's own cast bar under the display
    castColour = "default", -- its colour: Blizzard's gold (green channelling), or a bar colour
    castHeight = 18,
    castTextSize = 100, -- the name and time on it, percent of the size its height gives them
    castOwnWidth = false, -- a width of your own for it, instead of the display's
    castWidth = 200,
    castAbove = false, -- over the display instead of under it
    castGap = 4, -- how far from the display, under it or over it: 4 as it always was, 0 for none (a player's idea)
    castFree = false, -- dragged anywhere, instead of hanging off the display
    castNative = false, -- where Blizzard's own cast bar is, instead of hanging off the display
    castX = 0, -- where it was dragged to, its middle from the middle of the screen
    castY = -150,
    castIcon = true, -- the spell's icon, name and time left on it
    castName = true,
    castTime = true,
    castBatch = false, -- crafting a batch (Create All or a number): which one of how many, and the time left for them all
    castTicks = false, -- marks where each tick of a channelled spell lands
    castTickColour = "white", -- their colour: white, black or a bar colour
    castTickStyle = "notches", -- notches at the bar's top and bottom edges, or lines right across
    castTickWidth = 2, -- screen pixels
    castTickSound = "none", -- a sound as each tick of a channelled spell lands (the pulse's sounds), cast bar on or off
    castTimeFormat = "left", -- the time on the bar: seconds left, or left / the whole cast
    castLatency = false, -- your latency as a zone at the end of a cast (the start of a channel)
    castLatencyColour = "red", -- its colour: red, white, black or a bar colour
    castLatencyText = true, -- and how long it is, in ms
    swingTimer = false, -- a swing timer in the cast bar's spot: Auto Shot for hunters, the main hand for everyone
    swingColour = "default", -- its colour: silver, or a bar colour
    swingAlways = false, -- the swing timer stays up between swings, empty, in and out of combat
    swingBoth = false, -- melee and Auto Shot at once, the bar split in two, for melee weaving (a player's idea; CastBar.lua)
    -- Raid Timers: Blizzard's own raid and dungeon timers restyled, each part on its own.
    pullTimer = false, -- the pull and start countdown in your bar design
    pullColour = "default", -- its bar: Blizzard's red, or a bar colour
    pullNumbers = "gold", -- its big numbers: Blizzard's gold, white, or the bar's colour
    raidWarnings = false, -- raid warnings and boss emotes in a font of your choice
    warningFont = FONT,
    warningOutline = "outline", -- none, outline or thick
    warningShadow = true,
    warningColour = "default", -- raid warnings: Blizzard's colour, or a text colour
    emoteColour = "default", -- boss emotes and whispers, the same way
    bossCasts = false, -- the boss frames' cast bars in your bar design
    bossColour = "default", -- their colour: gold (green channelling), or a bar colour
    -- Raid Timers' sizes, in percent of Blizzard's own: each part's, times all of them together.
    pullBarSize = 100, -- the countdown's bar
    pullNumberSize = 100, -- its big numbers
    warningSize = 100, -- raid warning text
    emoteSize = 100, -- boss emote text
    raidSize = 100, -- all four together
    -- Cooldown pulse (More): a big icon in the middle of the screen as a cooldown comes back.
    -- Each cooldown pulses Quick or Long; each style has its own size, time and sound.
    pulse = false, -- on or off
    pulseSize = 272, -- Quick: the icon's size, in the game's units (about a third of the screen's height)
    pulseTime = 10, -- how long each pulse lasts, in tenths of a second
    pulseSound = "none", -- none, chime or bell
    pulseLongSize = 400, -- Long: the same three
    pulseLongTime = 25,
    pulseLongSound = "none",
    pulseMaster = false, -- both styles: the sound at your Master volume, heard with Sound Effects down or off
    pulseSeeThrough = 80, -- both styles: how much of the game shows through it, in percent (see Pulse.lua's Opacity)
    pulseGrow = 135, -- Quick: how big it gets by the end, in percent of its size
    pulseLongGrow = 135, -- and Long's own (Levantou_Rose, CurseForge, 12 Dec 2026; one shared setting before)
    pulseBorder = "thin", -- a dark edge round it: none, thin or thick
    pulseShadow = true, -- and a soft shadow
    pulseItems = true, -- your trinkets, and items on your Cooldowns and Utility bars, are listed too
    pulseProcs = false, -- your class's procs are listed too, each pulsing as it lands
    pulseResets = true, -- a cooldown a talent brings back early pulses too (on by default since 29 Nov 2026: Stormstrike's resets went unseen)
    pulseProcSound = false, -- Sound on procs: each ticked proc plays its style's sound as it lands (the game plays it)
    pulseX = 0, -- where it sits: from the middle of the screen
    pulseY = 0,
    -- Totems bar (More, shamans only; a player's idea): one spot per element, greyed until a totem is down,
    -- then its icon and time left (Totems.lua).
    totemBar = false, -- on or off
    totemSize = 36, -- the icons' size, as a bar's
    totemHeight = 100, -- Icon height: their height as a percent of their width
    totemSpacing = 4,
    totemPerRow = 4, -- 4 is one row, 2 a square, 1 a column
    totemGrow = "centre", -- which way a row grows (ns.GROW)
    totemWrap = "down", -- where a new row goes (ns.WRAP)
    totemOutOfCombat = "show", -- show, fade or hide out of combat
    totemTimer = true, -- the countdown numbers
    totemNames = false, -- names under the icons
    totemRange = false, -- Red when out of range: a totem that buffs you turns red while its buff isn't on you
    totemOrder = "efwa", -- the elements in order: e earth, f fire, w water, a air
    totemX = -300, -- where its middle sits: from the middle of the screen, left of your bars
    totemY = -175,
    -- Resource fill (More; Fill.lua): a spell you can't pay for right now
    -- goes dark and fills up from the bottom with the power it needs, as that
    -- power comes back. Your own bars' icons, and your action bars with
    -- their own tick (FillBars.lua).
    fill = false, -- on or off
    fillBars = false, -- the same fill on your action bars' buttons (FillBars.lua)
    fillStyle = "liquid", -- the look: liquid, flat, frost, ember or arcane
    fillMove = "normal", -- how much it moves: calm, normal or lively
    fillStrength = 70, -- how strong the fill's colour is, in percent
    fillDarkness = 45, -- how dark the part you can't pay for goes, in percent
    fillBubbles = true, -- the bubbles rising in it (sparkles, sparks or motes, by the look)
    fillFlash = true, -- one flash the moment you can pay for it
    fillLine = true, -- a bright line along the surface
    fillDim = true, -- the spell darkens while you can't pay for it
    fillCost = false, -- what it costs, on the icon
    -- DoTs (More; Dots.lua, DotsBand.lua): the damage over time spells you
    -- have running on your target, with the damage still to come marked on
    -- its health bar. Auras seal in a fight, so the times are our own clock's
    -- (your casts), and the figures come from each spell's own description.
    dots = false, -- on or off
    dotBand = true, -- the band on the target's health bar
    dotLine = true, -- a bright line at the band's left edge
    dotSkull = true, -- a skull on the portrait once the band covers the rest of the health
    dotList = true, -- the list of the spells you have running
    dotOthers = false, -- other players' damage over time spells on your target too
    dotNameplates = false, -- the band on enemy nameplates as well as the target frame
    dotBandColour = "default", -- the band's colour: the spell's school, or a bar colour
    dotLineColour = "white", -- the line's colour: white, black or a bar colour
    dotBandStrength = 55, -- how strong the band's colour is over the health bar, in percent
    dotSize = 28, -- the list's icons, as a bar's
    dotSpacing = 4,
    dotRowHeight = 14, -- each row's own bar, beside its icon
    dotPerRow = 8, -- how many rows there are before the list starts another column
    dotGrow = "centre", -- which way a row grows (ns.GROW)
    dotWrap = "down", -- where a new row goes (ns.WRAP)
    dotNumbers = true, -- the damage still to come, on each row
    dotTimer = true, -- the seconds left, on each row
    dotAmber = true, -- a spell with a few seconds left goes amber
    dotProcs = true, -- list the ones a hit sets off (listed and timed, never counted in the band)
    dotOutOfCombat = "show", -- show, fade or hide out of combat
    dotX = 0, -- where the list's middle sits: from the middle of the screen
    dotY = -210,
    iconBorder = "off", -- a thin border round each icon ("icon") or whole bars ("bar")
    iconShadow = "off", -- and a soft shadow, the same way
    barDarkness = 0, -- the empty part of your bars and the restyled ones: 0 as before, 100 solid black (Look page)
    thickEdges = false, -- their edges 2px instead of 1px
    readyGlow = "proc", -- a ready reactive ability on your bars: Blizzard's proc glow, or a plain gold edge ("edge")
    -- Icon details (the Look page's Icon details panel): the cooldown
    -- swipe's colour and how much of the icon shows through it, the
    -- countdown numbers' size, colour and spot, and a line along the
    -- swipe's edge. Each draws the icons as they always looked until it's
    -- changed: your bars', and Blizzard's while the look is on them.
    swipeColour = "black",
    swipeSeeThrough = 30, -- percent of the icon showing through the swipe (70% dark, as Blizzard's own)
    countdownSize = 100, -- percent of the automatic size (about half the icon)
    countdownColour = "white", -- a count colour (ns.COUNT_COLOURS), or Custom
    countdownSpot = "CENTER", -- where on the icon (ns.COUNTDOWN_SPOTS)
    countdownFormat = "game", -- its text: the game's own (2:52), or "minutes" (3m, 2m, 1m, then 59s; a player's idea)
    countdownOutline = "thick", -- its outline (a player's idea): thick from 16 up as always, thin, or none with a soft shadow
    -- Colour by time left on every countdown (Zalik's ask, 8 Dec 2026): off,
    -- or above the first time, down to the second, then to the end, each a
    -- Colour by time left colour (ns.TIME_COLOUR_KEYS or Custom's "#rrggbb").
    -- A spell's own colours and Warn at win (Style.lua S:TimerText).
    timeAll = false,
    timeAllFirst = 10,
    timeAllSecond = 5,
    timeAllAbove = "white",
    timeAllMiddle = "yellow",
    timeAllLast = "red",
    countdownDecimals = 0, -- tenths of a second under this many seconds left (2.3); 0 is off
    swipeEdge = false, -- the edge line on every icon; off, none on yours and Blizzard's own on theirs
    edgeColour = "game", -- its colour: the game's own line, or tinted in a bar colour
    -- Big stacks in the middle (a player's idea): buff icons show their stack
    -- count at the countdown's size in the middle, the countdown small in a corner (Style.lua)
    bigStacks = false,
    -- Your bars' icons square as always, or drawn like Blizzard's Cooldown
    -- Manager's ("blizzard": a player's idea, its look with Swap with my form)
    iconStyle = "square",
    keybinds = false, -- each Cooldowns/Utility icon's key, from your action bars (Look page)
    keybindsPlain = false, -- and on Blizzard's icons with the look off, Blizzard's look kept (Skin.lua, Keys alone)
    keybindPosition = "BOTTOM", -- where on the icon: BOTTOM, TOPLEFT, TOP or TOPRIGHT
    keybindSize = 100, -- its size, as a share of the automatic size that follows the icon
    keyPressGlow = false, -- a gold border on a Cooldowns/Utility icon while you hold the key that casts it (Bars.lua, Icon details)
    -- Tooltips on icons (Icon details): hovering an icon on your own bars
    -- shows the addon's own small box with the game's tooltip text (rank,
    -- mana, range, cast time, what it does) and its cooldown left; in a
    -- fight too unless the second tick is off, as the game's own tooltips
    -- show there (the user's ask, 20 Dec) (BarExtras.lua).
    iconTips = false,
    iconTipsCombat = true,
    -- Click a buff to cast it (Icon details, a player's idea): the game's own
    -- spell buttons over your Buffs bars' spots, placed out of a fight (BarExtras.lua).
    buffClickCast = false,
    -- Announce (the Announce page, BarExtras.lua): where its lines go, any
    -- of them: Say, Yell and Emote inside an instance (outside one, your
    -- group's chat instead: the game blocks them there), Party while in a
    -- party, Raid while in a raid (each its instance chat in an instance
    -- group). Party and Raid unless picked otherwise (Squirt, 22 Dec 2026).
    announceSay = false,
    announceYell = false,
    announceEmote = false,
    announceParty = true,
    announceRaid = true,
    announceSapped = false, -- and "Sapped!" when Sap lands on you (Squirt, 23 Dec 2026), off unless ticked
    -- Its lines in your own words (%spell% is the spell's name); empty is these.
    announceUsed = "%spell% used!",
    announceReady = "%spell% is ready again.",
    -- Proc alerts (the Proc alerts page, ProcAlerts.lua; Squirt, 23 Dec
    -- 2026): off until turned on; how big, and a sound as one comes up.
    procAlerts = false,
    procAlertSize = 64,
    procAlertEach = false, -- Place and size each proc on its own: drag or scroll one in Unlock all (Squirt, 29 Dec 2026)
    procAlertSound = true,
    procAlertGlow = "proc", -- the alerts' glow: the game's proc glow, a gold edge, or none (Squirt, 23 Dec 2026)
    skyriding = false, -- retail: a bar of your Skyriding abilities while you skyride (Skyriding.lua; Squirt, 1 Jan 2027)
    skyridingSize = 40, -- its icons' size
    skyridingSpacing = 4, -- the room between them
    -- Trigger glows (TriggerGlows.lua, on the Proc alerts page; a player's
    -- idea, Squirt's yes 29 Dec 2026): your interrupt glows while your
    -- target casts something you can interrupt, Will of the Forsaken and the
    -- like while you've lost control. Off until ticked; each in its own colour.
    triggerInterrupt = false,
    triggerBreak = false,
    triggerDispel = false, -- your cures glow while you have a debuff they remove (a player's idea, 30 Dec 2026)
    triggerActionBars = false, -- and on your action bars too
    triggerInterruptColour = "gold",
    triggerBreakColour = "white",
    triggerDispelColour = "gold",
    -- Shield arc (ShieldArc.lua, on the Proc alerts page; Squirt, 28 Dec
    -- 2026): priests and mages, off until turned on.
    shieldArc = false,
    shieldArcStyle = "one", -- a crescent on your left or right, both, or the cradle under your feet
    shieldArcColour = "gold", -- the theme: Holy, Shadow, Arcane, Frost or Fire
    shieldArcFull = "shield", -- a full curve is your best shield, or your max health
    shieldArcAmount = true, -- the amount by the curve
    shieldArcSize = 100, -- percent
    shieldArcShadowform = false, -- priests: the Shadow colour while in Shadowform
    shieldArcGhost = false, -- a faint outline of the whole look behind it, while there's a shield
    totemTime = false, -- a totem's icon on a Cooldowns/Utility bar shows its totem's time while it stands (IconAuras.lua, Icon details)
    anyStance = false, -- Overpower lit after a dodge in any stance, not just Battle Stance (Bars.lua; a player's idea, 23 Nov 2026)
    layoutPreview = true, -- the Layout page draws your icons with the Look page's border, shadow and keybinds
    barScale = 100, -- every bar's icons together, as a share of each bar's own size (the Layout page's All bars)
    growArrows = false, -- while your bars are arranged (unlocked or in Edit Mode), an arrow on each for the way it grows
    snapGrid = false, -- a bar let go after a drag lands on a grid's line, or lined up with your other bars (Snap.lua; a player's ask, 4 Dec 2026)
    snapSize = 16, -- the grid's squares, in the screen's units (ns.SNAP_SIZE)
    minimap = true, -- the minimap button
    minimapAngle = 202, -- where it sits round the minimap: degrees anticlockwise from the right (MinimapButton.lua)
    minimapFree = false, -- free-floating: anywhere on the screen, not on the minimap's edge
    minimapX = 0, -- where it sits while free-floating: from the middle of the screen
    minimapY = 0,
    talentSwitch = false, -- another talent tree taking the lead in points switches to its role's profile (profile menu)
    updateNotice = true, -- a line in chat when a newer version is out (General page; SquirtVersions.lua)
    noWhatsNew = false, -- What's new no longer opens by itself after an update (General page; Notes.lua)
}
-- One power type by name, or the number it always has where the game's own
-- list is missing (as Resource.lua reads it).
local function PowerType(name, fallback)
    local kinds = Enum and Enum.PowerType
    local kind = kinds and kinds[name]
    return type(kind) == "number" and kind or fallback
end
-- Resource fill: the powers it fills with, in the order its page lists them,
-- each with the game's power type, the name the game keeps its own colour
-- under, and a colour setting of its own. Health and combo points are left
-- out. Each colour takes a named one, Default (the game's own) or Custom,
-- with Custom's own colour kept beside it as the look's colours are. These
-- are kept out of a shared profile, which never carries one of them (and so
-- the tests' NOT_SHARED lists them), so nobody else's string changes how
-- your fill looks; like every other setting here they are saved for the
-- whole account, not per character.
ns.FILL_POWERS = {
    { key = "mana", kind = PowerType("Mana", 0), token = "MANA", name = "Mana", setting = "fillMana" },
    { key = "rage", kind = PowerType("Rage", 1), token = "RAGE", name = "Rage", setting = "fillRage" },
    { key = "energy", kind = PowerType("Energy", 3), token = "ENERGY", name = "Energy", setting = "fillEnergy" },
}
-- No Focus row: on this client a hunter casts from mana (Arcane Shot is a
-- share of base mana, Aimed Shot 75 Mana), and Focus is a hunter pet's power.
-- The fill only ever reads your own power, never a pet's, so a Focus colour
-- could never be drawn. Mana, Rage and Energy cover every class.
-- Retail (audit 31 Dec 2026): its other powers too, so every spec's spenders
-- fill. Each lists the classes that use it, and the Fill page shows a colour
-- row only for the powers your class uses (FillPage.lua BuildColours), so a
-- shaman sees Mana and Maelstrom and not eleven rows of other classes'.
if ns.RETAIL then
    local uses = {
        mana = "PALADIN PRIEST SHAMAN MAGE WARLOCK MONK DRUID EVOKER",
        rage = "WARRIOR DRUID", energy = "ROGUE MONK DRUID",
    }
    for _, power in ipairs(ns.FILL_POWERS) do power.classes = uses[power.key] end
    for _, more in ipairs({ { "focus", "Focus", 2, "FOCUS", "Focus", "HUNTER" },
        { "runic", "RunicPower", 6, "RUNIC_POWER", "Runic Power", "DEATHKNIGHT" },
        { "shards", "SoulShards", 7, "SOUL_SHARDS", "Soul Shards", "WARLOCK" },
        { "lunar", "LunarPower", 8, "LUNAR_POWER", "Astral Power", "DRUID" },
        { "holy", "HolyPower", 9, "HOLY_POWER", "Holy Power", "PALADIN" },
        { "maelstrom", "Maelstrom", 11, "MAELSTROM", "Maelstrom", "SHAMAN" },
        { "chi", "Chi", 12, "CHI", "Chi", "MONK" },
        { "insanity", "Insanity", 13, "INSANITY", "Insanity", "PRIEST" },
        { "fury", "Fury", 17, "FURY", "Fury", "DEMONHUNTER" },
        { "pain", "Pain", 18, "PAIN", "Pain", "DEMONHUNTER" },
        { "essence", "Essence", 19, "ESSENCE", "Essence", "EVOKER" } }) do
        ns.FILL_POWERS[#ns.FILL_POWERS + 1] = { key = more[1], kind = PowerType(more[2], more[3]), token = more[4],
            name = more[5], setting = "fill" .. more[2], classes = more[6] }
    end
end
for _, power in ipairs(ns.FILL_POWERS) do
    ns.DEFAULTS[power.setting] = "default"
    ns.DEFAULTS[power.setting .. "Custom"] = ""
end

-- The DoTs page's two colours (Dots.lua): each takes a named colour, Default
-- (the spell's own school for the band, white for the line) or Custom, with
-- Custom's own colour kept beside it as the look's colours are. Like the
-- Resource fill's these are kept out of a shared profile, so nobody else's
-- string changes how your band looks (and so the tests' NOT_SHARED lists them).
ns.DOT_COLOURS = { "dotBandColour", "dotLineColour" }
for _, key in ipairs(ns.DOT_COLOURS) do ns.DEFAULTS[key .. "Custom"] = "" end

-- Custom colours (a colour row's pop-up, Custom): each colour setting can
-- hold "custom", its own colour kept beside it as six hex digits in the
-- setting's name with Custom after it ("" until one is picked). The named
-- colours, your class colour and "click again for default" work as before,
-- and picking a named one keeps the custom colour for next time. The
-- Debuffs bar's tick count keeps its own the same way (tickCustom).
ns.CUSTOM = "custom"
ns.CUSTOM_NAME = "Custom"
ns.COLOUR_SETTINGS = { "barColour", "prdHealth", "prdPower", "prdEnergyColour", "prdRageColour", "prdComboColour", "castColour", "castTickColour",
    "castLatencyColour", "swingColour", "pullColour", "warningColour", "emoteColour", "bossColour",
    "swipeColour", "countdownColour", "edgeColour" }
for _, key in ipairs(ns.COLOUR_SETTINGS) do ns.DEFAULTS[key .. "Custom"] = "" end

-- Six hex digits as kept (lower case), or nil for anything else.
function ns.Hex(value)
    if type(value) ~= "string" or not value:find("^%x%x%x%x%x%x$") then return nil end
    return value:lower()
end
ns.DECOR_KEYS = { "off", "icon", "bar" }
ns.DECOR_NAMES = { off = "Off", icon = "Each icon", bar = "Whole bar" }
-- (Off: no ready glow at all, a player's ask on CurseForge, 8 Dec 2026.)
ns.READY_GLOW_KEYS = { "proc", "edge", "off" }
ns.READY_GLOW_NAMES = { proc = "Proc glow", edge = "Gold edge", off = "Off" }
ns.KEYBIND_POSITIONS = { "BOTTOM", "TOPLEFT", "TOP", "TOPRIGHT" }
ns.KEYBIND_POSITION_NAMES = { BOTTOM = "Bottom", TOPLEFT = "Top left", TOP = "Top", TOPRIGHT = "Top right" }
-- Number settings, each within its limits: min, max, default.
ns.CAST_HEIGHT = { 10, 32, 18 }
ns.CAST_TEXT_SIZE = { 60, 160, 100 } -- percent of the size the Height gives the text
ns.CAST_WIDTH = { 100, 500, 200 } -- the whole bar you see, edges and icon included
ns.CAST_GAP = { 0, 20, 4 } -- between it and the display: 0 puts them together, as far as Row spacing goes
ns.PRD_WIDTH = { 100, 400, 200 } -- the display's bars, in the same units as your icons
ns.COMBO_HEIGHT = { 0, 30, 0 } -- the combo points' height: 0 as tall as your power bar
ns.ONLY_AT = { 1, 99, 50 } -- the percent a display bar shows under (or over)
ns.ONLY_KEYS = { "always", "under", "over" }
ns.ONLY_NAMES = { always = "Always", under = "Under", over = "Over" }
ns.COMBO_HEIGHT_LOW = 3 -- the Height slider's low end; a saved 1 or 2 counts as 0
ns.VERT_WIDTH = { 4, 40, 10 } -- the upright power bar's width (Resource.lua)
ns.VERT_HEIGHT = { 20, 100, 100 } -- and its height, in percent of your bars' (Resource.lua)
ns.VERT_SIDES = { "left", "right" } -- which side of your bars an upright bar stands on
ns.VERT_SIDE_NAMES = { left = "Left", right = "Right" }
ns.CAST_SPOT = { -5000, 5000 } -- how far from the middle of the screen it can be dragged
ns.CAST_TICK_WIDTH = { 1, 6, 2 } -- screen pixels
ns.MINIMAP_ANGLE = { 0, 359, 202 }
ns.MINIMAP_PLACE = { -4000, 4000, 0 }
ns.KEYBIND_SIZE = { 50, 150, 100 } -- min, max, default (percent)
ns.BAR_SCALE = { 50, 150, 100 } -- min, max, default (percent)
ns.SNAP_SIZE = { 8, 32, 16 } -- Snap to grid's squares, in the screen's units (Layout page, steps of 8)
ns.WINDOW_SCALE = { 70, 130, 100 } -- the /ccm window's size, in percent (Window.lua); 70 so 100 sits mid-slider (Squirt, 3 Dec 2026)
ns.BAR_DARKNESS = { 0, 100, 0 } -- percent of the way to black
ns.RAID_SIZE = { 50, 200, 100 } -- each Raid Timers size (percent)
ns.RAID_SIZE_ALL = { 50, 150, 100 } -- all of them together, so the biggest is three times Blizzard's
ns.TEXT_SIZE = { 8, 16, 10 } -- the display's health and power text
ns.TEXT_BAR_SIZE = { 0, ns.TEXT_SIZE[2], 0 } -- a bar's own size for it; 0 goes by prdTextSize
-- Icon details: how much of an icon shows through the swipe (all of it at
-- 100: no swipe), and the countdown's size, in percent.
ns.SWIPE_SEE_THROUGH = { 0, 100, 30 }
ns.COUNTDOWN_SIZE = { 50, 150, 100 }
-- Light up when (a spell's own, its panel): combo points and a health
-- percent (min, max, first pick), and whose health.
ns.LIGHT_POINTS = { 1, 5, 3 }
ns.LIGHT_HEALTH = { 1, 99, 20 } -- (a mana percent's limits too)
ns.LIGHT_MANA = 30 -- its first pick
-- Grey at a stack count (armrule, CurseForge, 31 Dec 2026): how many stacks.
ns.LIGHT_STACKS = { 2, 10, 5 }
ns.LIGHT_UNITS = { target = "Target", player = "You" }
ns.LIGHT_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
-- (Retail's four more, audit 31 Dec 2026.)
if ns.RETAIL then
    for _, class in ipairs({ "DEATHKNIGHT", "MONK", "DEMONHUNTER", "EVOKER" }) do ns.LIGHT_CLASSES[#ns.LIGHT_CLASSES + 1] = class end
end
-- The classes picked for a buff your target is missing, in that order with a
-- space between ("MAGE PRIEST"); nil for every class (none picked, or all).
function ns.LightClasses(text)
    if type(text) ~= "string" then return nil end
    local kept = {}
    for _, class in ipairs(ns.LIGHT_CLASSES) do
        if (" " .. text .. " "):find(" " .. class .. " ", 1, true) then kept[#kept + 1] = class end
    end
    if #kept == 0 or #kept == #ns.LIGHT_CLASSES then return nil end
    return table.concat(kept, " ")
end
ns.TIME_STEP = { 1, 60 } -- Colour by time left's two times (a spell's own, below), in seconds left (min, max)
ns.COUNTDOWN_DECIMALS = { 0, 10 } -- Icon details' Decimals: tenths under this many seconds (0: off)
-- Cooldown pulse.
ns.PULSE_SIZE = { 64, 512, 272 }
ns.PULSE_TIME = { 3, 20, 10 } -- tenths of a second: 0.3 to 2 seconds
ns.PULSE_LONG_SIZE = { 64, 512, 400 }
ns.PULSE_LONG_TIME = { 3, 50, 25 } -- 0.3 to 5 seconds
ns.PULSE_SEE_THROUGH = { 0, 90, 80 }
ns.PULSE_GROW = { 100, 160, 135 }
ns.PULSE_PLACE = { -4000, 4000, 0 }
-- Resource fill: how strong the fill's colour is, and how dark the part you
-- can't pay for goes (percent).
ns.FILL_STRENGTH = { 20, 100, 70 }
ns.FILL_DARKNESS = { 0, 80, 45 }
-- DoTs: how strong the band's colour is over the health bar (percent), how
-- tall each row's own bar is beside its icon, and how many rows the list has
-- before it starts another column beside them.
ns.DOT_STRENGTH = { 20, 100, 55 }
ns.DOT_ROW = { 6, 40, 14 }
ns.DOT_PER_ROW = { 1, 12, 8 }
-- Totems bar.
ns.TOTEM_PER_ROW = { 1, 4, 4 }
ns.TOTEM_PLACE = { -4000, 4000, 0 }
-- The Totems bar's row in a layout (Squirt's yes, 19 Nov 2026: rows getting
-- smaller going down, say 6, 6, 5 and 4, the first two the same), above or
-- below the display like a bar's, once ticked on its page. Not a bar: never
-- in ns.BAR_KEYS or ns.BAR_NAMES.
ns.TOTEM_ROW = "totems"
-- Your cast bar's row in a layout (a player's idea, 15 Dec 2026), moved up
-- and down on the Layout page like a bar's (Layout.lua). Kept in the lists
-- only while it's somewhere other than right against the display; not a bar.
ns.CAST_ROW = "cast"
ns.PROC_SIZE = { 32, 128 } -- Proc alerts' size (ProcAlerts.lua)
ns.SHIELD_SIZE = { 50, 200 } -- the Shield arc's size, percent (ShieldArc.lua)
ns.SKY_SIZE = { 20, 80 } -- the Skyriding bar's icons (Skyriding.lua)
ns.SKY_SPACING = { 0, 20 } -- and the room between them
local NUMBERS = { skyridingSize = ns.SKY_SIZE, skyridingSpacing = ns.SKY_SPACING, procAlertSize = ns.PROC_SIZE, shieldArcSize = ns.SHIELD_SIZE, castHeight = ns.CAST_HEIGHT, castTextSize = ns.CAST_TEXT_SIZE, castWidth = ns.CAST_WIDTH, castGap = ns.CAST_GAP, castX = ns.CAST_SPOT, castY = ns.CAST_SPOT,castTickWidth = ns.CAST_TICK_WIDTH, minimapAngle = ns.MINIMAP_ANGLE, keybindSize = ns.KEYBIND_SIZE,
    barScale = ns.BAR_SCALE, windowScale = ns.WINDOW_SCALE, barDarkness = ns.BAR_DARKNESS, pullBarSize = ns.RAID_SIZE, pullNumberSize = ns.RAID_SIZE,
    warningSize = ns.RAID_SIZE, emoteSize = ns.RAID_SIZE, raidSize = ns.RAID_SIZE_ALL, pulseSize = ns.PULSE_SIZE, pulseTime = ns.PULSE_TIME,
    pulseLongSize = ns.PULSE_LONG_SIZE, pulseLongTime = ns.PULSE_LONG_TIME,
    pulseSeeThrough = ns.PULSE_SEE_THROUGH, pulseGrow = ns.PULSE_GROW, pulseLongGrow = ns.PULSE_GROW,
    fillStrength = ns.FILL_STRENGTH, fillDarkness = ns.FILL_DARKNESS,
    pulseX = ns.PULSE_PLACE, pulseY = ns.PULSE_PLACE, minimapX = ns.MINIMAP_PLACE, minimapY = ns.MINIMAP_PLACE,
    prdTextSize = ns.TEXT_SIZE, prdHealthSize = ns.TEXT_BAR_SIZE, prdPowerSize = ns.TEXT_BAR_SIZE,
    prdExtraSize = ns.TEXT_BAR_SIZE, prdEnergySize = ns.TEXT_BAR_SIZE,
    swipeSeeThrough = ns.SWIPE_SEE_THROUGH, countdownSize = ns.COUNTDOWN_SIZE,
    timeAllFirst = ns.TIME_STEP, timeAllSecond = ns.TIME_STEP, countdownDecimals = ns.COUNTDOWN_DECIMALS }
-- Colour by time left on every countdown: its three colours, each one of
-- Colour by time left's own or Custom's "#rrggbb" (ns.TimeColourKey).
ns.TIME_ALL_COLOURS = { timeAllAbove = true, timeAllMiddle = true, timeAllLast = true }
-- Choices a text setting may hold.
ns.ACCENT_KEYS = { "orange", "blue", "teal", "purple", "green" }
ns.BAR_STYLE_KEYS = { "glass", "split", "outline", "block" }
ns.BAR_STYLE_NAMES = { glass = "Glass", split = "Split", outline = "Outline", block = "Block" }
ns.BAR_COLOUR_KEYS = { "orange", "charcoal", "blue", "green", "purple", "class" } -- your class colour last
ns.BAR_COLOUR_NAMES = { orange = "Orange", class = "Class", charcoal = "Charcoal", blue = "Blue", green = "Green", purple = "Purple" }
-- Trigger glows' colours: gold, white, then the bar colours (and Custom).
ns.GLOW_COLOUR_KEYS = { "gold", "white" }
ns.GLOW_COLOUR_NAMES = { gold = "Gold", white = "White" }
for _, key in ipairs(ns.BAR_COLOUR_KEYS) do
    ns.GLOW_COLOUR_KEYS[#ns.GLOW_COLOUR_KEYS + 1] = key
    ns.GLOW_COLOUR_NAMES[key] = ns.BAR_COLOUR_NAMES[key]
end
-- A channel's tick marks: white, black or a bar colour; notches or lines.
ns.TICK_COLOUR_KEYS = { "white", "black" }
for _, key in ipairs(ns.BAR_COLOUR_KEYS) do ns.TICK_COLOUR_KEYS[#ns.TICK_COLOUR_KEYS + 1] = key end
ns.TICK_STYLE_KEYS = { "notches", "lines" }
ns.TICK_STYLE_NAMES = { notches = "Notches", lines = "Lines" }
-- The latency zone: red, paler (the cast bar's own, lighter), white, black or a bar colour.
ns.LATENCY_COLOUR_KEYS = { "red", "paler", "white", "black" } -- paler: a lighter shade of the cast bar's own
for _, key in ipairs(ns.BAR_COLOUR_KEYS) do ns.LATENCY_COLOUR_KEYS[#ns.LATENCY_COLOUR_KEYS + 1] = key end
-- The time on the cast bar: seconds left, or left / the whole cast.
ns.TIME_FORMAT_KEYS = { "left", "total" }
-- The game's own fonts and bar textures, so every player has them (their
-- files are in Style.lua).
-- Game font: the one the rest of your game uses, in your game's language.
-- Then three free fonts shipped in Media\Fonts (a player's idea: narrow
-- road-sign numbers), each under its own licence beside it (OFL 1.1). They
-- write Latin letters (Fira Sans Condensed Cyrillic too), so Game font
-- stays the default where the game is in Chinese, Korean or Russian.
-- Accidental Presidency (Tepid Monkey Fonts, 2000; Zalik's ask on Discord,
-- 8 Dec 2026): free for any use and to pass on for free with its ReadMe.txt
-- unchanged beside it (Media\Fonts\AccidentalPresidency), Latin letters only.
ns.FONT_KEYS = { "friz", "arial", "morpheus", "skurri", "game", "barlow", "saira", "fira", "accidental" }
ns.FONT_NAMES = { friz = "Friz Quadrata", arial = "Arial Narrow", morpheus = "Morpheus", skurri = "Skurri", game = "Game font",
    barlow = "Barlow Semi Condensed", saira = "Saira Semi Condensed", fira = "Fira Sans Condensed",
    accidental = "Accidental Presidency" }
ns.SHIPPED_FONTS = { barlow = true, saira = true, fira = true, accidental = true }
ns.BAR_TEXTURE_KEYS = { "flat", "classic", "raid", "skills" }
ns.BAR_TEXTURE_NAMES = { flat = "Flat", classic = "Classic", raid = "Raid", skills = "Skills" }
-- Raid Timers: the countdown's big numbers, the raid warnings' outline and their
-- text colours (your class colour last; the colours themselves are in RaidTimers.lua).
ns.NUMBER_KEYS = { "gold", "white", "bar" }
ns.NUMBER_NAMES = { gold = "Gold", white = "White", bar = "Bar colour" }
ns.OUTLINE_KEYS = { "none", "outline", "thick" }
ns.OUTLINE_NAMES = { none = "None", outline = "Outline", thick = "Thick" }
ns.TEXT_COLOUR_KEYS = { "white", "gold", "orange", "red", "purple", "class" }
ns.TEXT_COLOUR_NAMES = { white = "White", gold = "Gold", orange = "Orange", red = "Red", purple = "Purple", class = "Class" }
-- Cooldown pulse: the edge round it, the sound with it, and its two styles.
ns.PULSE_BORDER_KEYS = { "none", "thin", "thick" }
ns.PULSE_BORDER_NAMES = { none = "None", thin = "Thin", thick = "Thick" }
-- (27 Dec 2026, zawc's CurseForge idea: the rest of Blizzard's Cooldown
-- Manager sounds that play in Forever, in its groups; Squirt: "maybe have them
-- in catagories so the list isnt so long". Its Short set plays nothing here.)
ns.PULSE_SOUND_KEYS = { "none", "chime", "bell", "trill", "shimmerBell", "magicChimes", "shimmer", "zippy", "synth", "pipe", "brass",
    "warhorn", "fanfare", "gold", "jackpot", "anvil",
    "cat", "chicken", "cow", "gnoll", "goat", "lion", "panther", "rattlesnake", "sheep", "wolf", "boatHorn", "airHorn",
    "bikeHorn", "cashRegister", "jackpotCoins", "jackpotFail", "phoneDial", "phoneRing", "stovePipe", "trashLid", "bubbleSmash",
    "lowThud", "metalClanks", "metalRattle", "metalScrape", "metalWarble", "popClick", "strangeClang", "swordScrape",
    "guitarChug", "guitarPinch", "sourPipe", "bigSynth", "synthBuzz", "whoosh", "choir", "construction", "pigSqueal", "saws",
    "seal", "slow", "smith", "synthStinger", "trumpetRally", "oldBell", "crunchyBell", "drumSplash", "error", "gateOpen",
    "ringout", "rooster", "wolfHowl" }
ns.PULSE_SOUND_NAMES = { none = "None", chime = "Chime", bell = "Bell", trill = "Bell trill", shimmerBell = "Shimmer bell",
    magicChimes = "Magic chimes", shimmer = "Shimmer", zippy = "Zippy magic", synth = "Synth", pipe = "Pitch pipe", brass = "Brass",
    warhorn = "War horn", fanfare = "Fanfare", gold = "Gold", jackpot = "Jackpot bell", anvil = "Anvil",
    cat = "Cat", chicken = "Chicken", cow = "Cow", gnoll = "Gnoll", goat = "Goat", lion = "Lion", panther = "Panther",
    rattlesnake = "Rattlesnake", sheep = "Sheep", wolf = "Wolf", boatHorn = "Boat horn", airHorn = "Air horn",
    bikeHorn = "Bike horn", cashRegister = "Cash register", jackpotCoins = "Jackpot coins", jackpotFail = "Jackpot fail",
    phoneDial = "Phone dial", phoneRing = "Phone ring", stovePipe = "Stove pipe", trashLid = "Trash can lid",
    bubbleSmash = "Bubble smash", lowThud = "Low thud", metalClanks = "Metal clanks", metalRattle = "Metal rattle",
    metalScrape = "Metal scrape", metalWarble = "Metal warble", popClick = "Pop click", strangeClang = "Strange clang",
    swordScrape = "Sword scrape", guitarChug = "Guitar chug", guitarPinch = "Guitar pinch", sourPipe = "Sour pipe",
    bigSynth = "Big synth", synthBuzz = "Synth buzz", whoosh = "Whoosh", choir = "Choir", construction = "Construction",
    pigSqueal = "Pig squeal", saws = "Saws", seal = "Seal", slow = "Slow", smith = "Smith", synthStinger = "Synth stinger",
    trumpetRally = "Trumpet rally", oldBell = "Old bell", crunchyBell = "Crunchy bell", drumSplash = "Drum splash",
    error = "Error", gateOpen = "Gate open", ringout = "Ring out", rooster = "Rooster", wolfHowl = "Wolf howl" }
-- The sounds in groups: the first fifteen, then Blizzard's own groups (War2
-- and War3 as one). A picker's arrows step through the group its sound is
-- in, and its name opens them all (Theme.lua T:SoundMenu).
ns.SOUND_GROUPS = {
    { key = "popular", name = "Popular", sounds = { "chime", "bell", "trill", "shimmerBell", "magicChimes", "shimmer", "zippy", "synth",
        "pipe", "brass", "warhorn", "fanfare", "gold", "jackpot", "anvil" } },
    { key = "animals", name = "Animals", sounds = { "cat", "chicken", "cow", "gnoll", "goat", "lion", "panther", "rattlesnake", "sheep", "wolf" } },
    { key = "devices", name = "Devices", sounds = { "boatHorn", "airHorn", "bikeHorn", "cashRegister", "jackpotCoins", "jackpotFail", "phoneDial", "phoneRing", "stovePipe", "trashLid" } },
    { key = "impacts", name = "Impacts", sounds = { "bubbleSmash", "lowThud", "metalClanks", "metalRattle", "metalScrape", "metalWarble", "popClick", "strangeClang", "swordScrape" } },
    { key = "instruments", name = "Instruments", sounds = { "guitarChug", "guitarPinch", "sourPipe", "bigSynth", "synthBuzz" } },
    { key = "warcraft", name = "Warcraft", sounds = { "whoosh", "choir", "construction", "pigSqueal", "saws", "seal", "slow", "smith", "synthStinger", "trumpetRally", "oldBell", "crunchyBell", "drumSplash", "error", "gateOpen", "ringout", "rooster", "wolfHowl" } },
}
ns.SOUND_GROUP_OF = {}
for _, group in ipairs(ns.SOUND_GROUPS) do
    for _, key in ipairs(group.sounds) do ns.SOUND_GROUP_OF[key] = group end
end
-- The sound by steps from this one through every sound, group after group
-- (None first, where a picker offers it), round in a circle. Squirt: people
-- will only click the arrows, so the arrows reach them all.
local STEP_ALL, STEP_NONE = {}, { "none" }
for _, group in ipairs(ns.SOUND_GROUPS) do
    for _, each in ipairs(group.sounds) do
        STEP_ALL[#STEP_ALL + 1] = each
        STEP_NONE[#STEP_NONE + 1] = each
    end
end
function ns.SoundStep(key, by, withNone)
    local list = withNone and STEP_NONE or STEP_ALL
    local at = 1
    for i, each in ipairs(list) do
        if each == key then at = i end
    end
    return list[(at - 1 + by) % #list + 1]
end
-- Play a sound's choices (an entry on a Buffs or Debuffs bar, Bars.lua
-- B:SetAuraSound): the pulse's sounds but None, as unticked is none.
local AURA_SOUNDS = {}
for _, key in ipairs(ns.PULSE_SOUND_KEYS) do AURA_SOUNDS[key] = key ~= "none" or nil end
function ns.AuraSoundValue(value) return type(value) == "string" and AURA_SOUNDS[value] == true end
ns.PULSE_STYLE_KEYS = { "quick", "long" }
ns.PULSE_STYLE_NAMES = { quick = "Quick", long = "Long" }
-- Resource fill: its five looks, and how much the fill moves (Fill.lua draws
-- each one).
ns.FILL_STYLE_KEYS = { "liquid", "flat", "frost", "ember", "arcane" }
ns.FILL_STYLE_NAMES = { liquid = "Liquid", flat = "Flat", frost = "Frost", ember = "Ember", arcane = "Arcane" }
ns.FILL_MOVE_KEYS = { "calm", "normal", "lively" }
ns.FILL_MOVE_NAMES = { calm = "Calm", normal = "Normal", lively = "Lively" }
-- And the colours one of its powers can fill in: the game's own, then a bar
-- colour.
ns.FILL_COLOUR_KEYS = { "default" }
for _, key in ipairs(ns.BAR_COLOUR_KEYS) do ns.FILL_COLOUR_KEYS[#ns.FILL_COLOUR_KEYS + 1] = key end
-- The display's health and power text: where on each bar, what each spot
-- shows (the centre always shows something), how numbers are written, and
-- its font: the Look page's, or one of the game's own just for it.
ns.TEXT_AT_KEYS = { "centre", "sides", "off" }
ns.TEXT_AT_NAMES = { centre = "Centre", sides = "Left and right", off = "Off" }
-- (bare: a percent with no % sign, a player's idea; full mana shows 100.)
ns.TEXT_FORMAT_KEYS = { "none", "value", "both", "percent", "bare" }
ns.TEXT_FORMAT_NAMES = { none = "None", value = "Value", both = "Value / max", percent = "Percent", bare = "Percent (no sign)",
    heals = "Incoming heals", absorbs = "Absorbs" }
-- The health bar's ends can also show heals on their way to you and the
-- shields on you (a player's idea): the game's numbers, handed straight to
-- the text, never added to your health (Resource.lua). Not the middle,
-- which always shows something: these are blank while there are none.
ns.TEXT_HEALTH_EXTRAS = { "heals", "absorbs" }
ns.TEXT_HEALTH_KEYS = {}
for _, key in ipairs(ns.TEXT_FORMAT_KEYS) do ns.TEXT_HEALTH_KEYS[#ns.TEXT_HEALTH_KEYS + 1] = key end
for _, key in ipairs(ns.TEXT_HEALTH_EXTRAS) do ns.TEXT_HEALTH_KEYS[#ns.TEXT_HEALTH_KEYS + 1] = key end
ns.TEXT_NUMBER_KEYS = { "full", "short" }
ns.TEXT_NUMBER_NAMES = { full = "4,321", short = "4.3K" }
ns.TEXT_FONT_KEYS = { "look" }
for _, key in ipairs(ns.FONT_KEYS) do ns.TEXT_FONT_KEYS[#ns.TEXT_FONT_KEYS + 1] = key end
-- The colours of text on an icon: the Debuffs bar's tick count (below), and
-- the countdown's (Icon details).
ns.COUNT_COLOUR_KEYS = { "white", "gold", "green", "red", "purple" }
ns.COUNT_COLOUR_NAMES = { white = "White", gold = "Gold", green = "Green", red = "Red", purple = "Purple" }
ns.COUNT_COLOURS = { white = { 1, 1, 1 }, gold = { 1, .82, 0 }, green = { .35, .9, .35 }, red = { 1, .25, .2 },
    purple = { .72, .52, 1 } }
-- Colour by time left's colours (a spell's own box, below): the count
-- colours, with a yellow and an orange for the middle stretch (six, so the
-- last swatch's pop-up still fits the window).
ns.TIME_COLOUR_KEYS = { "green", "yellow", "orange", "red", "white", "purple" }
ns.TIME_COLOURS = { yellow = { 1, .92, .25 }, orange = { 1, .58, .15 } }
ns.TIME_COLOUR_NAMES = { yellow = "Yellow", orange = "Orange" }
for key, colour in pairs(ns.COUNT_COLOURS) do ns.TIME_COLOURS[key], ns.TIME_COLOUR_NAMES[key] = colour, ns.COUNT_COLOUR_NAMES[key] end
-- Icon details: the swipe's colours (black, white, then the bar colours),
-- the countdown's spots on the icon, and the edge line's colours (the
-- game's own line, untinted, then a bar colour to tint it).
ns.SWIPE_COLOUR_KEYS = { "black", "white" }
ns.EDGE_COLOUR_KEYS = { "game" }
for _, key in ipairs(ns.BAR_COLOUR_KEYS) do
    ns.SWIPE_COLOUR_KEYS[#ns.SWIPE_COLOUR_KEYS + 1] = key
    ns.EDGE_COLOUR_KEYS[#ns.EDGE_COLOUR_KEYS + 1] = key
end
ns.SWIPE_COLOUR_NAMES = { black = "Black", white = "White" }
ns.EDGE_COLOUR_NAMES = { game = "Game's own" }
for key, name in pairs(ns.BAR_COLOUR_NAMES) do ns.SWIPE_COLOUR_NAMES[key], ns.EDGE_COLOUR_NAMES[key] = name, name end
ns.COUNTDOWN_SPOTS = { "TOPLEFT", "TOP", "TOPRIGHT", "CENTER", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
ns.COUNTDOWN_SPOT_NAMES = { TOPLEFT = "Top left", TOP = "Top", TOPRIGHT = "Top right", CENTER = "Centre",
    BOTTOMLEFT = "Bottom left", BOTTOM = "Bottom", BOTTOMRIGHT = "Bottom right" }
-- The countdown's text: the game's own, or whole minutes then seconds (Style.lua's Timer text).
ns.COUNTDOWN_FORMATS = { "game", "minutes" }
ns.COUNTDOWN_FORMAT_NAMES = { game = "Game (2:52)", minutes = "Minutes, then seconds (3m, 59s)" }
-- The countdown's outline (Style.lua's CountdownFlags).
ns.COUNTDOWN_OUTLINES = { "thick", "thin", "none" }
ns.COUNTDOWN_OUTLINE_NAMES = { thick = "Thick", thin = "Thin", none = "None" }
-- Your bars' icons: square, or drawn like Blizzard's Cooldown Manager (Style.lua's Icons).
ns.ICON_STYLE_KEYS = { "square", "blizzard" }
ns.ICON_STYLE_NAMES = { square = "Square", blizzard = "Blizzard" }
-- Every Icon details setting (the panel's Defaults puts them all back).
ns.ICON_DETAILS = { "swipeColour", "swipeSeeThrough", "countdownSize", "countdownColour", "countdownSpot", "countdownFormat", "countdownOutline", "swipeEdge",
    "edgeColour", "iconStyle", "bigStacks", "timeAll", "timeAllFirst", "timeAllSecond", "timeAllAbove", "timeAllMiddle", "timeAllLast",
    "countdownDecimals" }
local CHOICES = { accent = {}, barStyle = {}, barColour = {}, prdHealth = { default = true }, prdPower = { default = true },
    prdEnergyColour = { default = true }, prdRageColour = { default = true },
    prdComboColour = { default = true }, castColour = { default = true }, swingColour = { default = true },
    iconBorder = { off = true, icon = true, bar = true }, iconShadow = { off = true, icon = true, bar = true },
    keybindPosition = {}, font = {}, barTexture = {}, readyGlow = {}, castTickColour = {}, castTickStyle = {},
    castLatencyColour = {}, castTimeFormat = {}, castTickSound = {} }
for _, key in ipairs(ns.READY_GLOW_KEYS) do CHOICES.readyGlow[key] = true end
CHOICES.procAlertGlow = {}
for _, key in ipairs(ns.READY_GLOW_KEYS) do CHOICES.procAlertGlow[key] = true end
-- The Shield arc's choices (ShieldArc.lua, ProcAlertsPage.lua).
ns.SHIELD_STYLE_KEYS = { "one", "right", "two", "cradle", "segments", "ring", "charges", "hud", "runic", "wings",
    "orb", "shards", "icon", "reticle", "crest", "wave", "chevrons", "plate", "halo" }
ns.SHIELD_STYLE_NAMES = { one = "Left arc", right = "Right arc", two = "Both arcs", cradle = "Cradle", segments = "Segments",
    ring = "Shield ring", charges = "Charges", hud = "HUD arcs", runic = "Runic bar", wings = "Wings", orb = "Orb", shards = "Shards",
    icon = "Icon ring", reticle = "Reticle", crest = "Holy crest", wave = "Waveform", chevrons = "Chevrons", plate = "Bar", halo = "Halo" }
ns.SHIELD_COLOUR_KEYS = { "gold", "shadow", "arcane", "frost", "fire" }
ns.SHIELD_COLOUR_NAMES = { gold = "Holy", shadow = "Shadow", arcane = "Arcane", frost = "Frost", fire = "Fire" }
ns.SHIELD_FULL_KEYS = { "shield", "health" }
ns.SHIELD_FULL_NAMES = { shield = "Your shield", health = "Max health" }
CHOICES.shieldArcStyle, CHOICES.shieldArcColour, CHOICES.shieldArcFull = {}, {}, {}
for _, key in ipairs(ns.SHIELD_STYLE_KEYS) do CHOICES.shieldArcStyle[key] = true end
for _, key in ipairs(ns.SHIELD_COLOUR_KEYS) do CHOICES.shieldArcColour[key] = true end
for _, key in ipairs(ns.SHIELD_FULL_KEYS) do CHOICES.shieldArcFull[key] = true end
for _, key in ipairs(ns.TICK_COLOUR_KEYS) do CHOICES.castTickColour[key] = true end
for _, key in ipairs(ns.TICK_STYLE_KEYS) do CHOICES.castTickStyle[key] = true end
for _, key in ipairs(ns.LATENCY_COLOUR_KEYS) do CHOICES.castLatencyColour[key] = true end
for _, key in ipairs(ns.TIME_FORMAT_KEYS) do CHOICES.castTimeFormat[key] = true end
for _, key in ipairs(ns.ACCENT_KEYS) do CHOICES.accent[key] = true end
for _, key in ipairs(ns.KEYBIND_POSITIONS) do CHOICES.keybindPosition[key] = true end
for _, key in ipairs(ns.BAR_STYLE_KEYS) do CHOICES.barStyle[key] = true end
for _, key in ipairs(ns.FONT_KEYS) do CHOICES.font[key] = true end
for _, key in ipairs(ns.BAR_TEXTURE_KEYS) do CHOICES.barTexture[key] = true end
for _, key in ipairs(ns.BAR_COLOUR_KEYS) do
    CHOICES.barColour[key], CHOICES.prdHealth[key], CHOICES.prdPower[key] = true, true, true
    CHOICES.prdComboColour[key], CHOICES.castColour[key], CHOICES.swingColour[key] = true, true, true
    CHOICES.prdEnergyColour[key], CHOICES.prdRageColour[key] = true, true
end
-- Raid Timers' choices.
for _, key in ipairs({ "pullColour", "bossColour", "warningColour", "emoteColour" }) do CHOICES[key] = { default = true } end
CHOICES.pullNumbers, CHOICES.warningFont, CHOICES.warningOutline = {}, {}, {}
for _, key in ipairs(ns.BAR_COLOUR_KEYS) do CHOICES.pullColour[key], CHOICES.bossColour[key] = true, true end
for _, key in ipairs(ns.TEXT_COLOUR_KEYS) do CHOICES.warningColour[key], CHOICES.emoteColour[key] = true, true end
for _, key in ipairs(ns.NUMBER_KEYS) do CHOICES.pullNumbers[key] = true end
for _, key in ipairs(ns.FONT_KEYS) do CHOICES.warningFont[key] = true end
for _, key in ipairs(ns.OUTLINE_KEYS) do CHOICES.warningOutline[key] = true end
CHOICES.pulseBorder, CHOICES.pulseSound, CHOICES.pulseLongSound = {}, {}, {}
for _, key in ipairs(ns.PULSE_BORDER_KEYS) do CHOICES.pulseBorder[key] = true end
for _, key in ipairs(ns.PULSE_SOUND_KEYS) do
    CHOICES.pulseSound[key], CHOICES.pulseLongSound[key], CHOICES.castTickSound[key] = true, true, true
end
-- The display's health and power text.
CHOICES.prdTextNumbers, CHOICES.prdTextFont = {}, {}
for _, bar in ipairs({ "prdHealth", "prdPower", "prdExtra", "prdEnergy" }) do
    CHOICES[bar .. "At"], CHOICES[bar .. "Centre"], CHOICES[bar .. "Left"], CHOICES[bar .. "Right"] = {}, {}, {}, {}
    for _, key in ipairs(ns.TEXT_AT_KEYS) do CHOICES[bar .. "At"][key] = true end
    for _, key in ipairs(ns.TEXT_FORMAT_KEYS) do
        CHOICES[bar .. "Centre"][key] = key ~= "none" or nil
        CHOICES[bar .. "Left"][key], CHOICES[bar .. "Right"][key] = true, true
    end
end
for _, key in ipairs(ns.TEXT_HEALTH_EXTRAS) do CHOICES.prdHealthLeft[key], CHOICES.prdHealthRight[key] = true, true end
for _, key in ipairs(ns.TEXT_NUMBER_KEYS) do CHOICES.prdTextNumbers[key] = true end
for _, key in ipairs(ns.TEXT_FONT_KEYS) do CHOICES.prdTextFont[key] = true end
-- Icon details.
CHOICES.swipeColour, CHOICES.countdownColour, CHOICES.countdownSpot, CHOICES.edgeColour = {}, {}, {}, {}
CHOICES.countdownFormat, CHOICES.iconStyle, CHOICES.countdownOutline = {}, {}, {}
for _, key in ipairs(ns.COUNTDOWN_OUTLINES) do CHOICES.countdownOutline[key] = true end
for _, key in ipairs(ns.ICON_STYLE_KEYS) do CHOICES.iconStyle[key] = true end
for _, key in ipairs(ns.SWIPE_COLOUR_KEYS) do CHOICES.swipeColour[key] = true end
for _, key in ipairs(ns.COUNT_COLOUR_KEYS) do CHOICES.countdownColour[key] = true end
for _, key in ipairs(ns.COUNTDOWN_SPOTS) do CHOICES.countdownSpot[key] = true end
for _, key in ipairs(ns.COUNTDOWN_FORMATS) do CHOICES.countdownFormat[key] = true end
for _, key in ipairs(ns.EDGE_COLOUR_KEYS) do CHOICES.edgeColour[key] = true end
-- Trigger glows' colours: named, or Custom with its own colour beside it
-- (kept out of ns.COLOUR_SETTINGS, which a share string carries: these stay yours).
CHOICES.triggerInterruptColour, CHOICES.triggerBreakColour = { [ns.CUSTOM] = true }, { [ns.CUSTOM] = true }
CHOICES.triggerDispelColour = { [ns.CUSTOM] = true }
for _, key in ipairs(ns.GLOW_COLOUR_KEYS) do
    CHOICES.triggerInterruptColour[key], CHOICES.triggerBreakColour[key], CHOICES.triggerDispelColour[key] = true, true, true
end
ns.DEFAULTS.triggerInterruptColourCustom, ns.DEFAULTS.triggerBreakColourCustom = "", ""
ns.DEFAULTS.triggerDispelColourCustom = ""
-- Show cooldowns while missing's numbers (r.batsbak's idea, Discord, 31 Dec
-- 2026: "maybe different color for numbers"): the countdown colour as ever
-- (default), a count colour, or Custom with its own beside it. Yours, not
-- shared, as the trigger glows' are.
ns.MISSING_CD_COLOUR_KEYS = { "default" }
for _, key in ipairs(ns.COUNT_COLOUR_KEYS) do ns.MISSING_CD_COLOUR_KEYS[#ns.MISSING_CD_COLOUR_KEYS + 1] = key end
CHOICES.missingCooldownColour = { [ns.CUSTOM] = true }
for _, key in ipairs(ns.MISSING_CD_COLOUR_KEYS) do CHOICES.missingCooldownColour[key] = true end
ns.DEFAULTS.missingCooldownColour, ns.DEFAULTS.missingCooldownColourCustom = "default", ""
-- Resource fill: its look, how much it moves, and one colour a power.
CHOICES.fillStyle, CHOICES.fillMove = {}, {}
for _, key in ipairs(ns.FILL_STYLE_KEYS) do CHOICES.fillStyle[key] = true end
for _, key in ipairs(ns.FILL_MOVE_KEYS) do CHOICES.fillMove[key] = true end
-- Every colour setting takes Custom too, and its colour beside it: six hex
-- digits, or "" for none picked yet. The fill's own colours keep theirs the
-- same way (ns.FILL_POWERS). Like every setting here they are saved for the
-- whole account; what is true of them is that a share string never carries
-- them.
local CUSTOM_KEPT = {}
for _, key in ipairs(ns.COLOUR_SETTINGS) do
    CHOICES[key][ns.CUSTOM] = true
    CUSTOM_KEPT[key .. "Custom"] = true
end
for _, power in ipairs(ns.FILL_POWERS) do
    CHOICES[power.setting] = { [ns.CUSTOM] = true }
    for _, key in ipairs(ns.FILL_COLOUR_KEYS) do CHOICES[power.setting][key] = true end
    CUSTOM_KEPT[power.setting .. "Custom"] = true
end
-- DoTs: the band's colour (the spell's school, or a bar colour) and the
-- line's (white, black or a bar colour), each with Custom and its own colour
-- beside it, as the Resource fill's powers are.
ns.DOT_BAND_COLOUR_KEYS = { "default" }
for _, key in ipairs(ns.BAR_COLOUR_KEYS) do ns.DOT_BAND_COLOUR_KEYS[#ns.DOT_BAND_COLOUR_KEYS + 1] = key end
CHOICES.dotBandColour = { [ns.CUSTOM] = true }
for _, key in ipairs(ns.DOT_BAND_COLOUR_KEYS) do CHOICES.dotBandColour[key] = true end
CHOICES.dotLineColour = { [ns.CUSTOM] = true }
for _, key in ipairs(ns.TICK_COLOUR_KEYS) do CHOICES.dotLineColour[key] = true end
for _, key in ipairs(ns.DOT_COLOURS) do CUSTOM_KEPT[key .. "Custom"] = true end
CUSTOM_KEPT.triggerInterruptColourCustom, CUSTOM_KEPT.triggerBreakColourCustom = true, true
CUSTOM_KEPT.triggerDispelColourCustom = true
CUSTOM_KEPT.missingCooldownColourCustom = true

function ns.Valid(key, value)
    local default = ns.DEFAULTS[key]
    if type(default) == "boolean" then return type(value) == "boolean" end
    if CHOICES[key] then return CHOICES[key][value] == true end
    if CUSTOM_KEPT[key] then return value == "" or ns.Hex(value) == value end
    if ns.TIME_ALL_COLOURS[key] then return ns.TimeColourKey(value) == true end
    local limits = NUMBERS[key]
    if limits then return type(value) == "number" and value >= limits[1] and value <= limits[2] end
    return type(value) == type(default)
end
-- Settings that only take effect after a reload.
ns.RELOAD = {
    skin = true,
    prdSkin = true,
}

-- What a shared profile carries of the look (ProfileShare.lua): how your
-- bars, the restyled bars, your cast bar, Raid Timers, the Cooldown pulse
-- and the Totems bar look, and where they sit. Not a tick that switches a part on or off (those
-- are ns.SHARE_PARTS, below), nor the window's own (its accent, size, lists,
-- preview, grow arrows and the minimap button), nor the update notice.
ns.SHARE_LOOK = { "barStyle", "barColour", "colourFade", "barTexture", "font", "iconBorder", "iconShadow", "barDarkness", "thickEdges", "readyGlow",
    "keybindPosition", "keybindSize", "barScale", "prdHideRepeat", "prdHideSpent", "prdHealth", "prdPower", "prdEnergyColour", "prdRageColour", "prdMatch", "prdMatchRow", "prdOwnWidth", "prdWidth",
    "prdComboColour", "prdComboHeight", "prdComboAt", "prdComboColumn", "prdComboSide", "prdVertSide", "prdVertWidth", "prdVertHeight", "prdHideFlat", "prdHealthOnly", "prdHealthOnlyAt", "prdPowerOnly", "prdPowerOnlyAt", "prdHealthAt", "prdHealthCentre", "prdHealthLeft", "prdHealthRight", "prdPowerAt", "prdPowerCentre", "prdPowerLeft",
    "prdPowerRight", "prdExtraAt", "prdExtraCentre", "prdExtraLeft", "prdExtraRight", "prdEnergyAt", "prdEnergyCentre",
    "prdEnergyLeft", "prdEnergyRight", "prdHealthSize", "prdPowerSize", "prdExtraSize", "prdEnergySize",
    "prdTextNumbers", "prdTextSize", "prdTextFont",
    "castColour", "castHeight", "castTextSize", "castOwnWidth", "castWidth", "castAbove", "castGap", "castFree", "castNative", "castX", "castY", "castIcon", "castName", "castTime", "castTickColour", "castTickStyle", "castTickWidth", "castTimeFormat",
    "castLatencyColour", "castLatencyText", "castTickSound", "swingColour", "swingAlways",
    "swipeColour", "swipeSeeThrough", "countdownSize", "countdownColour", "countdownSpot", "countdownFormat", "countdownOutline", "swipeEdge", "edgeColour",
    "timeAll", "timeAllFirst", "timeAllSecond", "timeAllAbove", "timeAllMiddle", "timeAllLast", "countdownDecimals",
    "iconStyle", "bigStacks", "pullColour", "pullNumbers", "warningFont", "warningOutline", "warningShadow", "warningColour", "emoteColour", "bossColour",
    "pullBarSize", "pullNumberSize", "warningSize", "emoteSize", "raidSize",
    "pulseSize", "pulseTime", "pulseSound", "pulseLongSize", "pulseLongTime", "pulseLongSound", "pulseMaster",
    "pulseSeeThrough", "pulseGrow", "pulseLongGrow", "pulseBorder", "pulseShadow", "pulseItems", "pulseResets", "pulseProcSound", "pulseX", "pulseY" }
-- And each colour's custom one, kept beside it.
for _, key in ipairs(ns.COLOUR_SETTINGS) do ns.SHARE_LOOK[#ns.SHARE_LOOK + 1] = key .. "Custom" end
-- And the Totems bar's own settings (Squirt's yes, 19 Nov 2026: a shaman's
-- string brings the bar with it), its tick a part (below). Not Totem time,
-- an icon's on your Cooldowns and Utility bars.
ns.TOTEM_LOOK = { "totemSize", "totemHeight", "totemSpacing", "totemPerRow", "totemGrow", "totemWrap", "totemOutOfCombat",
    "totemTimer", "totemNames", "totemRange", "totemOrder", "totemX", "totemY" }
for _, key in ipairs(ns.TOTEM_LOOK) do ns.SHARE_LOOK[#ns.SHARE_LOOK + 1] = key end
-- The parts a shared profile carries the ones on of (ProfileShare.lua), each
-- with its name for the message after an import: turned on for you only with
-- its look and layout ticked, and never one turned off. Only ticks off by
-- default: one on by default (the look on Blizzard's bars or display,
-- grouping one-at-a-time spells) is on unless you turned it off, and a
-- string won't undo that. In a string each is its letter, which keeps it
-- short enough for Discord: never change a letter or use one again.
-- classes: switched on for everyone (it's every character's), but only
-- named for these.
ns.SHARE_PARTS = {
    { key = "useBars", code = "u", name = "Your bars" },
    { key = "prdCombo", code = "c", name = "Combo points", classes = { ROGUE = true, DRUID = true } },
    { key = "prdEnergy", code = "e", name = "Energy bar in other forms", classes = { DRUID = true } },
    { key = "prdText", code = "t", name = "Health and power text" },
    { key = "keybinds", code = "k", name = "Keybinds on icons" },
    { key = "keyPressGlow", code = "g", name = "Key press glow" }, -- (since 1.10.14: an older FECM leaves it out and says so)
    { key = "castBar", code = "b", name = "Cast bar" },
    { key = "swingTimer", code = "s", name = "Swing timer" },
    { key = "castBatch", code = "h", name = "Crafting batch time" },
    { key = "castTicks", code = "m", name = "Cast bar tick marks" },
    { key = "castLatency", code = "l", name = "Cast bar latency" },
    { key = "pullTimer", code = "r", name = "Pull countdown" },
    { key = "raidWarnings", code = "w", name = "Raid warnings" },
    { key = "bossCasts", code = "o", name = "Boss cast bars" },
    { key = "pulse", code = "p", name = "Cooldown pulse" },
    { key = "pulseProcs", code = "q", name = "Proc pulses" },
    { key = "totemBar", code = "x", name = "Totems bar", classes = { SHAMAN = true } }, -- (since the update after 1.10.17)
    { key = "prdVertical", code = "v", name = "Vertical power bar" }, -- (since the update after 1.10.23)
}
-- Each entry's own ticks a shared profile carries with the profile
-- (ProfileShare.lua; Squirt, 15 Nov 2026: so a setup from the FECM Setups
-- website looks and works as its screenshots), as the profile keeps them
-- (field -> bar -> name -> true), and the kinds of bar each is for. In a
-- string each is its letter: never change a letter or use one again.
ns.SHARE_TICKS = {
    { field = "countTicks", code = "k", kinds = { debuff = true, cd = true, util = true } }, -- Count ticks
    { field = "glowMissing", code = "o", kinds = { buff = true, debuff = true } }, -- Glow when missing
    { field = "glowActive", code = "v", kinds = { buff = true, debuff = true } }, -- Glow while active
    { field = "handOthers", code = "h", kinds = { buff = true } }, -- Others only, on a hand's enchant
    { field = "dimUntilWarn", code = "d", kinds = { buff = true, debuff = true } }, -- Dim until Warn at
    { field = "missingPicks", code = "e", kinds = { buff = true, debuff = true } }, -- the entry a joined icon shows while none is up
    -- (These two since the update after 1.10.19: an older FECM leaves them out and says so.)
    { field = "hideWithPet", code = "u", kinds = { buff = true } }, -- Hide with my pet
    { field = "onlyInInstances", code = "b", kinds = { buff = true } }, -- Only in instances
    -- (Cooldown only, since the update after 1.10.20: an older FECM leaves
    -- it out and says so. Every small letter is taken, so its code is a
    -- capital, as Colour by time left's is.)
    { field = "cooldownOnly", code = "C", kinds = { cd = true, util = true } }, -- Cooldown only
    -- (Mine only, since the update after 1.10.23: an older FECM leaves it
    -- out and says so. A capital too.)
    { field = "mineOnly", code = "M", kinds = { buff = true } }, -- Mine only, under Play a sound
    -- (Show every copy, since the update after 1.14.0: an older FECM leaves
    -- it out and says so. A capital too.)
    { field = "everyCopy", code = "E", kinds = { buff = true } }, -- Show every copy (both Crusader procs)
    -- (Ignore range on one icon, since the update after 1.14.0. A capital too.)
    { field = "rangeOff", code = "R", kinds = { cd = true, util = true } }, -- Ignore range, one icon's
    -- (Glow when ready, since 1.14.2. A capital too.)
    { field = "glowReady", code = "G", kinds = { cd = true, util = true, debuff = true } }, -- Glow when ready
    -- (Hide in BGs, since the update after 1.14.3. A capital too.)
    { field = "hideInBattlegrounds", code = "B", kinds = { buff = true } }, -- Hide in BGs
}

-- Bars: each bar lists spells by name, so the highest known rank is
-- always the one shown.
-- The four bars everyone has.
ns.BASE_BAR_KEYS = { "cd", "util", "buff", "debuff" }
-- Extra bars (a player's idea: Curse of the Elements on a bar apart from
-- three damage over time spells; then a third cooldown bar, and more rows of
-- one kind): more bars of a kind, added in the window's list and kept in your
-- profile (Extra bars, below). Two of each kind ("2", then "3"), four in
-- all: each aura one is another of the game's secure containers, and the
-- window's bar list has room for eight (Window.lua).
-- In the order kept when a saved profile or a string has more than four.
ns.EXTRA_BAR_KEYS = { "cd2", "util2", "buff2", "debuff2", "cd3", "util3", "buff3", "debuff3" }
-- A kind's extra bars, in the order they're added (one of the four's keys
-- is a key here: nil for an extra bar).
ns.EXTRAS_OF = { cd = { "cd2", "cd3" }, util = { "util2", "util3" }, buff = { "buff2", "buff3" }, debuff = { "debuff2", "debuff3" } }
ns.EXTRA_MAX = 4
-- Every bar there can be, each extra after its kind: what's saved, shared
-- and repaired goes by these.
ns.ALL_BAR_KEYS = { "cd", "cd2", "cd3", "util", "util2", "util3", "buff", "buff2", "buff3", "debuff", "debuff2", "debuff3" }
-- The bars you have now: the four, and the extras in your profile (in the
-- order above), kept up to date in place (ns.SyncBarKeys).
ns.BAR_KEYS = { "cd", "util", "buff", "debuff" }
ns.BAR_NAMES = { cd = "Cooldowns", util = "Utility", buff = "Buffs", debuff = "Debuffs" }
-- Each bar's kind: the bar it's a copy of (each of the four is its own).
ns.BAR_KIND = { cd = "cd", util = "util", buff = "buff", debuff = "debuff" }
-- The bars fed by Blizzard's secure aura container, and what each watches.
-- Debuffs: only yours ("PLAYER": you, your pet or vehicle), so another
-- player's same debuff on your target never lights your icon.
-- open: what a Debuffs bar watches instead with Light up for anyone's
-- debuffs ticked (a player's idea), the same harmful auras with no "PLAYER"
-- in it, so a raid's curses light their icons too (Buffs.lua AnySlots).
ns.AURA_BARS = {
    buff = { unit = "player", filter = "HELPFUL", word = "buff" },
    debuff = { unit = "target", filter = "HARMFUL|PLAYER", open = "HARMFUL", mine = true, word = "debuff" },
}
-- Each extra bar: "<Kind> 2" or "<Kind> 3", of its kind, watching what it does.
for kind, extras in pairs(ns.EXTRAS_OF) do
    for i, key in ipairs(extras) do
        ns.BAR_NAMES[key], ns.BAR_KIND[key], ns.AURA_BARS[key] = ns.BAR_NAMES[kind] .. " " .. (i + 1), kind, ns.AURA_BARS[kind]
    end
end
-- Swap with my form: the Cooldowns and Utility bars, and every Debuffs bar
-- (a player's idea, Squirt's yes 16 Nov 2026: one debuff shown only in a
-- certain form), and since 6 Dec 2026 (terninn's ask, Squirt's yes) the
-- extra cooldown bars too: Cooldowns 2 or 3, Utility 2 or 3. A spell sits on
-- one cooldown bar in each form (ns.KeepApart), so two bars can hold it only
-- where they show it in different forms. Not a Buffs bar.
local SWAP_BARS = { cd = true, util = true, cd2 = true, util2 = true, cd3 = true, util3 = true, debuff = true, debuff2 = true,
    debuff3 = true }
function ns.CanSwap(key)
    return SWAP_BARS[key] == true
end
-- An icon's own size (settings per spell), as a share of its bar's icon
-- size: min, max, default.
ns.ICON_SIZE = { 50, 150, 100 }
-- Glow while active's Glow size, as a share of the glow's usual size: min,
-- max, default (the profile's own, for all its glowing buffs).
ns.GLOW_ACTIVE_SIZE = { 50, 150, 100 }
-- min, max, default. dimOpacity: how much of a dimmed icon shows, in percent
-- (When ready's and On cooldown's Dim, and Dim when you can't cast it); 40
-- is how dim they always were. heightPct: Icon height (a player's idea:
-- icons wider or taller than square), an icon's height as a percent of its
-- size across; 100 is square, as they always were.
ns.BAR_LIMITS = { size = { 20, 64, 36 }, spacing = { 0, 20, 4 }, perRow = { 1, 20, 20 }, dimOpacity = { 10, 90, 40 },
    heightPct = { 50, 150, 100 } }
ns.ROW_GAP = { 0, 20, 0 } -- a layout's space between rows: touching unless you want room
ns.ICON_GAP = { 0, 20, 0 } -- and between the icons in its rows
ns.BAR_MAX_SPELLS = 40
-- Which way a row grows as icons come and go, and where a new row goes when
-- there are more icons than fit across.
ns.GROW = { "centre", "left", "right" }
ns.GROW_NAMES = { centre = "Centre", left = "Left", right = "Right" }
ns.WRAP = { "down", "up" }
ns.WRAP_NAMES = { down = "Below", up = "Above" }
-- The points a saved position can be for; positions saved before rows were
-- from the centre.
local POINTS = { CENTER = true, TOP = true, BOTTOM = true, TOPLEFT = true, TOPRIGHT = true,
    BOTTOMLEFT = true, BOTTOMRIGHT = true }
ns.BAR_POINTS = POINTS -- for checking a shared profile's (ProfileShare.lua)
-- A bar's settings a shared profile carries (its spells are in the profile,
-- and so is Swap with my form, beside the lists it swaps between). Glow
-- for more procs (glowProcs) and Show only when I can't afford it
-- (onlyShort) are a cooldown bar's only.
ns.SHARE_BAR_FIELDS = { "size", "heightPct", "spacing", "perRow", "whenReady", "onCooldown", "dimUnusable", "dimOpacity", "outOfCombat",
    "showMissing", "onlyMissing", "greyedNoTarget", "showNames", "showTimer", "showAuras", "showGCD", "selfDebuffs", "grow", "wrap", "point",
    "x", "y", "tickAt", "tickSize", "tickColour", "tickFrom", "tickEdge", "tickCustom", "glowProcs", "onlyShort",
    "keepColour", "hidePet", "hideOutside", "missingColour", "debuffKeys", "anyCaster", "watch", "closeGaps",
    "hideMounted", "hideTaxi", "hideResting", "hideForm", "hideForms", "hideNoTarget", "hideNoEnemy", "hideRange", "hideMatch",
    "hideSkyriding", "onlySkyriding", "missingCooldown",
    "mouseover", "followCursor", "followX", "followY", "focusPlate", "focusSide", "focusX", "focusY", "combatMode", "ignoreRange" }
-- Show in full on mouseover (BarExtras.lua): a bar faded or hidden out of
-- combat shows in full while your mouse is over its spot. Follow my cursor
-- (a Buffs or Debuffs bar's): the bar sits by your cursor, this far from
-- it. By my focus's nameplate (a Cooldowns or Utility bar's): beside your
-- focus's nameplate on the side picked, this far off, and only while you
-- have a focus you can attack. min, max, default.
ns.FOLLOW_X, ns.FOLLOW_Y = { -200, 200, 0 }, { -200, 200, -40 }
ns.FOCUS_OFFSET = { -100, 100, 0 }
ns.FOCUS_SIDES = { "above", "below", "left", "right" }
ns.FOCUS_SIDE_NAMES = { above = "Above", below = "Below", left = "Left", right = "Right" }
-- Out of combat a bar shows, fades or hides; it comes back in full in combat,
-- with an enemy targeted, while unlocked, or in Edit Mode.
ns.OUT_OF_COMBAT = { "show", "fade", "hide" }
-- Hide when (a player's idea): out of combat a bar also hides while you're
-- mounted, on a flight path, resting, in a stance or form (those picked:
-- hideForms, their lists' numbers as text, "1,5"; with only one form to be
-- in, the tick alone) or have no
-- target (or nothing you can attack targeted, or a target out of range of
-- every spell on the bar), whichever are ticked: when any of them is so, or only when all
-- are (hideMatch). Each bar its own, all off unless ticked (Bars.lua B:HideWhen).
-- Skyriding (retail; Squirt, 31 Dec 2026): hideSkyriding hides a bar while
-- you're on a Skyriding mount, out of combat as the rest. Its opposite,
-- onlySkyriding (Not Skyriding in the pop-up), isn't one of these: it hides a
-- bar whenever you're not on one, in a fight too, for a bar of just your
-- Skyriding abilities (Bars.lua B:UpdateShown).
ns.HIDE_WHEN = { "hideMounted", "hideTaxi", "hideResting", "hideForm", "hideNoTarget", "hideNoEnemy", "hideRange" }
if ns.RETAIL then ns.HIDE_WHEN[#ns.HIDE_WHEN + 1] = "hideSkyriding" end
ns.HIDE_MATCH = { "any", "all" }
ns.HIDE_MATCH_NAMES = { any = "Any of these", all = "All of these" }
ns.OUT_OF_COMBAT_NAMES = { show = "Show", fade = "Fade", hide = "Hide" }
-- The Totems bar's limits and choices (Totems.lua): a bar's, and its order,
-- any of the 24 orders of the four element letters.
-- The display's own width and the combo points' height and spot (players' ideas; Resource.lua).
NUMBERS.prdWidth, NUMBERS.prdComboHeight = ns.PRD_WIDTH, ns.COMBO_HEIGHT
CHOICES.prdComboAt = { below = true, above = true }
-- The health and power bars shown only under or over a percent (a player's idea).
NUMBERS.prdHealthOnlyAt, NUMBERS.prdPowerOnlyAt = ns.ONLY_AT, ns.ONLY_AT
CHOICES.prdHealthOnly = { always = true, under = true }
CHOICES.prdPowerOnly = { always = true, under = true, over = true }
-- The row the display matches: your widest, or the one a bar is on.
CHOICES.prdMatchRow = { widest = true, [ns.TOTEM_ROW] = true }
for _, key in ipairs(ns.ALL_BAR_KEYS) do CHOICES.prdMatchRow[key] = true end
-- The vertical power bar and combo points (a player's idea).
NUMBERS.prdVertWidth, NUMBERS.prdVertHeight = ns.VERT_WIDTH, ns.VERT_HEIGHT
-- The power bar's highlight (a player's idea, 9 Dec 2026; ResourceExtras.lua):
-- three levels, each its settings' keys; a level in percent, and a colour
-- with Custom kept beside it.
ns.HIGHLIGHT_AT = { 1, 100, 60 }
ns.HIGHLIGHT_LEVELS = {}
for i = 1, 3 do
    local level = "prdHigh" .. i
    ns.HIGHLIGHT_LEVELS[i] = { on = level, at = level .. "At", colour = level .. "Colour", glow = level .. "Glow" }
    NUMBERS[level .. "At"] = ns.HIGHLIGHT_AT
    CHOICES[level .. "Colour"] = { [ns.CUSTOM] = true }
    for _, key in ipairs(ns.TIME_COLOUR_KEYS) do CHOICES[level .. "Colour"][key] = true end
    CUSTOM_KEPT[level .. "ColourCustom"] = true
end
CHOICES.prdVertSide, CHOICES.prdComboSide = { left = true, right = true }, { left = true, right = true }
NUMBERS.totemSize, NUMBERS.totemHeight, NUMBERS.totemSpacing = ns.BAR_LIMITS.size, ns.BAR_LIMITS.heightPct, ns.BAR_LIMITS.spacing
NUMBERS.totemPerRow, NUMBERS.totemX, NUMBERS.totemY = ns.TOTEM_PER_ROW, ns.TOTEM_PLACE, ns.TOTEM_PLACE
CHOICES.totemGrow, CHOICES.totemWrap, CHOICES.totemOutOfCombat, CHOICES.totemOrder = {}, {}, {}, {}
for _, key in ipairs(ns.GROW) do CHOICES.totemGrow[key] = true end
for _, key in ipairs(ns.WRAP) do CHOICES.totemWrap[key] = true end
for _, key in ipairs(ns.OUT_OF_COMBAT) do CHOICES.totemOutOfCombat[key] = true end
-- DoTs: the band's strength, its list's icons as a bar's, and where the list
-- sits (ns.TOTEM_PLACE is the shared "dragged anywhere on screen" range).
NUMBERS.dotBandStrength, NUMBERS.dotSize, NUMBERS.dotSpacing = ns.DOT_STRENGTH, ns.BAR_LIMITS.size, ns.BAR_LIMITS.spacing
NUMBERS.dotPerRow, NUMBERS.dotX, NUMBERS.dotY = ns.DOT_PER_ROW, ns.TOTEM_PLACE, ns.TOTEM_PLACE
NUMBERS.dotRowHeight = ns.DOT_ROW
CHOICES.dotGrow, CHOICES.dotWrap, CHOICES.dotOutOfCombat = {}, {}, {}
for _, key in ipairs(ns.GROW) do CHOICES.dotGrow[key] = true end
for _, key in ipairs(ns.WRAP) do CHOICES.dotWrap[key] = true end
for _, key in ipairs(ns.OUT_OF_COMBAT) do CHOICES.dotOutOfCombat[key] = true end
do
    local function Orders(done, left)
        if left == "" then
            CHOICES.totemOrder[done] = true
            return
        end
        for i = 1, #left do Orders(done .. left:sub(i, i), left:sub(1, i - 1) .. left:sub(i + 1)) end
    end
    Orders("", "efwa")
end
-- While its spell is ready an icon shows in full, dims or hides, so the ones
-- cooling down stand out. The same three choices for while it cools down
-- (On cooldown), so the ready ones stand out instead.
ns.WHEN_READY = { "show", "dim", "hide" }
ns.WHEN_READY_NAMES = { show = "Show", dim = "Dim", hide = "Hide" }
ns.BUFF_SLOTS = 16 -- the Buffs bar has one secure slot per buff
-- The Debuffs bar's tick count (Count ticks, a player's idea), and the
-- Cooldowns and Utility bars' (a spell's icon showing its debuff's time):
-- where on the icon, its size as a share of the automatic size, its colour,
-- and whether it starts at 0 or 1 (1 reads like stacks: Bane of Agony's).
ns.TICK_AT_KEYS = { "TOPLEFT", "TOP", "TOPRIGHT", "CENTER", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" } -- down the icon
ns.TICK_AT_NAMES = { TOPLEFT = "Top left", TOP = "Top centre", TOPRIGHT = "Top right", BOTTOMLEFT = "Bottom left",
    BOTTOM = "Bottom centre", BOTTOMRIGHT = "Bottom right", CENTER = "Centre" }
ns.TICK_SIZE = { 50, 200, 100 } -- min, max, default (percent)
-- (Its colours, ns.COUNT_COLOURS, are with Icon details' above.)

local db
ns.loaded = {}
-- A preset's look shown for a moment while you pick one (the Look page's
-- Presets): read before what's saved, and never saved itself, so closing
-- the panel or a reload puts your own look back.
local previewing

-- What's saved (or the default), whatever is being previewed.
function ns.GetSaved(key)
    local value = db and db[key]
    if value == nil or not ns.Valid(key, value) then value = ns.DEFAULTS[key] end
    return value
end

function ns.Get(key)
    if previewing then
        local value = previewing[key]
        if value ~= nil then return value end
    end
    return ns.GetSaved(key)
end

-- The colour a colour setting stands for now: its named choice ("default"
-- too), or for Custom its own colour as "#rrggbb", which every colour lookup
-- reads (ns.HexColour); with none kept, the setting's default. get reads it
-- (ns.Get unless given: ns.GetSaved for what's saved under a preview).
function ns.ColourKey(setting, get)
    get = get or ns.Get
    local key = get(setting)
    if key ~= ns.CUSTOM then return key end
    local hex = ns.Hex(get(setting .. "Custom"))
    return hex and ("#" .. hex) or ns.DEFAULTS[setting]
end

-- A "#rrggbb" colour key's red, green and blue (0 to 1), or nil for any
-- other key. The same table for the same key while it's in use, as a named
-- colour's is (a drag through the game's picker makes a few hundred).
local hexColours, hexCount = {}, 0
function ns.HexColour(key)
    if type(key) ~= "string" or key:sub(1, 1) ~= "#" then return nil end
    local colour = hexColours[key]
    if colour then return colour end
    local hex = ns.Hex(key:sub(2))
    if not hex then return nil end
    if hexCount >= 64 then hexColours, hexCount = {}, 0 end
    colour = { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
    hexColours[key], hexCount = colour, hexCount + 1
    return colour
end

-- The Debuffs bar's tick count colour as a key (its bar settings: data): a
-- named one, or Custom's "#rrggbb"; and the colour itself.
function ns.CountColourKey(data)
    local key = data.tickColour
    if key == ns.CUSTOM then
        local hex = ns.Hex(data.tickCustom)
        return hex and ("#" .. hex) or "white"
    end
    return ns.COUNT_COLOURS[key] and key or "white"
end

function ns.CountColour(key)
    return ns.COUNT_COLOURS[key] or ns.HexColour(key) or ns.COUNT_COLOURS.white
end

-- One of Colour by time left's colours by its key: a named one or Custom's "#rrggbb".
function ns.TimeColour(key)
    return ns.TIME_COLOURS[key] or ns.HexColour(key) or ns.COUNT_COLOURS.white
end

-- Whether a colour can be kept for it: one of its six (ns.TIME_COLOUR_KEYS),
-- or Custom's own as "#rrggbb" (six hex digits, lower case).
local TIME_KEYS = {}
for _, key in ipairs(ns.TIME_COLOUR_KEYS) do TIME_KEYS[key] = true end
function ns.TimeColourKey(value)
    if type(value) ~= "string" then return false end
    if TIME_KEYS[value] then return true end
    local hex = value:sub(2)
    return value:sub(1, 1) == "#" and ns.Hex(hex) == hex
end

-- Shows values (checked by the caller) in place of yours until it's nil again.
function ns.PreviewLook(values)
    previewing = values
end

function ns.Previewing()
    return previewing ~= nil
end

local function Finite(n)
    return type(n) == "number" and n == n and n > -math.huge and n < math.huge
end

local function Limit(value, limits)
    if not Finite(value) then return limits[3] end
    return math.max(limits[1], math.min(limits[2], math.floor(value + .5)))
end

-- Profiles ---------------------------------------------------------------------
-- The spell lists live in profiles, the bars' and the Cooldown pulse's
-- ticks; everything else (look, sizes, places, how the pulse looks) is
-- shared. Each character, told apart by its GUID since two can share a name,
-- uses one profile, at first its own "Name (Class) - Realm". Several
-- characters can share one, and profiles never change in combat.
ns.PROFILE_MAX = 48 -- longest profile name
-- Roles: a profile for each role you play, for your class (Roles, below).
ns.ROLE_KEYS = { "tank", "healer", "damage" }
ns.ROLE_NAMES = { tank = "Tank", healer = "Healer", damage = "Damage" }
-- A talent tree's role (Talents, below): one of those, or None, so nothing
-- switches when it takes the lead. None is no role of its own: no profile.
ns.TREE_ROLE_KEYS = { "tank", "healer", "damage", "none" }
ns.TREE_ROLE_NAMES = { tank = "Tank", healer = "Healer", damage = "Damage", none = "None" }

local active -- this character's profile, once the character is known
local scratch = {} -- lists used before then; never saved

local function Profiles()
    if type(db.profiles) ~= "table" then db.profiles = {} end
    return db.profiles
end

local function Chars()
    if type(db.chars) ~= "table" then db.chars = {} end
    return db.chars
end

local function Repair(spells)
    for i = #spells, 1, -1 do
        if type(spells[i]) ~= "string" or spells[i] == "" then table.remove(spells, i) end
    end
    for i = #spells, ns.BAR_MAX_SPELLS + 1, -1 do spells[i] = nil end
    return spells
end

-- The Cooldown pulse's two lists in a profile, and the one value each keeps:
-- what's ticked (spell names and item keys -> true), and what's switched
-- to Long (-> "long"; the rest are Quick).
local PULSE_LISTS = { pulsePick = true, pulseStyle = "long" }

-- Extra bars (below): whether a profile (or the stand-in lists) has a bar,
-- one of the four always, an extra once added there; and the bars it has,
-- in order.
local function Present(store, key)
    if not ns.BAR_NAMES[key] then return false end
    if ns.EXTRAS_OF[key] then return true end -- one of the four
    local extras = store and store.extraBars
    return type(extras) == "table" and extras[key] == true
end

local function ProfileBars(store)
    local keys = {}
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        if Present(store, key) then keys[#keys + 1] = key end
    end
    return keys
end

-- A profile's extra bars, repaired: the keys this version knows, true each,
-- four at most (in ns.EXTRA_BAR_KEYS' order); none kept leaves no table.
local function RepairExtras(profile)
    local saved, kept, count = profile.extraBars, {}, 0
    if type(saved) == "table" then
        for _, key in ipairs(ns.EXTRA_BAR_KEYS) do
            if saved[key] == true and count < ns.EXTRA_MAX then kept[key], count = true, count + 1 end
        end
    end
    profile.extraBars = count > 0 and kept or nil
    -- Pet Buffs (a player's ask, 4 Dec 2026): the extra Buffs bars set to
    -- watch your pet (ns.SetPetBar), true each; only ones the profile has.
    local pets, keptPets = profile.petBars, {}
    if type(pets) == "table" then
        for _, key in ipairs(ns.EXTRAS_OF.buff) do
            if pets[key] == true and kept[key] then keptPets[key] = true end
        end
    end
    profile.petBars = next(keptPets) ~= nil and keptPets or nil
end

-- Swap with my form (below): whether a form has a list of its own, the one
-- the forms sharing it go by (ns.FORM_LISTS: Bear Form's, for Dire Bear
-- Form too). Its lists are kept under it in a profile.
local function OwnList(form)
    local lists = ns.FORM_LISTS
    return type(form) == "number" and lists ~= nil and lists[form] == form
end
ns.OwnFormList = OwnList

-- A profile's form lists (profile.forms[form][bar], for the Cooldowns,
-- Utility and Debuffs bars: an extra Debuffs bar's only while the profile
-- has it), each repaired as a bar's list is; anything else goes. Left as
-- they are while the forms aren't known (Forms.lua not loaded).
local function RepairForms(profile)
    if profile.forms == nil or not ns.FORM_LISTS then return end
    if type(profile.forms) ~= "table" then
        profile.forms = nil
        return
    end
    for form, lists in pairs(profile.forms) do
        if not OwnList(form) or type(lists) ~= "table" then
            profile.forms[form] = nil
        else
            for key, list in pairs(lists) do
                if not (SWAP_BARS[key] and Present(profile, key)) or type(list) ~= "table" then lists[key] = nil else Repair(list) end
            end
        end
    end
end

-- The names on any of a bar's lists in a profile: its own, and for a bar
-- that can swap with your form each form's (a set). after: only those with
-- an entry before them, which a join can be for.
local function BarNames(store, key, after)
    local names = {}
    local function Add(list)
        for i, name in ipairs(type(list) == "table" and list or {}) do
            if not after or i > 1 then names[name] = true end
        end
    end
    Add(store[key])
    for _, lists in pairs(SWAP_BARS[key] and type(store.forms) == "table" and store.forms or {}) do
        if type(lists) == "table" then Add(lists[key]) end
    end
    return names
end

-- Spells a later build renamed (Spells.lua S:NewName: Read Ley Line is Read
-- Leyline since build 70425): a key saved under the old name moves over to
-- the new one, in each list (each form's too), its joins and the pulse's
-- ticks and Long. A list holding both (the new name added again since)
-- keeps the first, with that one's join. Once moved, nothing is left to move.
-- The names that go either way move later, as the spellbook is read
-- (ns.RenameSaved, below).
local function NewName(key)
    return ns.Spells and ns.Spells.NewName and ns.Spells:NewName(key) or nil
end

local function RenameList(list, joins)
    local names, moved = {}, nil
    for i, key in ipairs(list) do
        local now = NewName(key)
        if now then
            moved = moved or {}
            moved[now] = true
        end
        names[i] = now or key
    end
    if not moved then return end
    local kept, seen, joined = {}, {}, {}
    for i, key in ipairs(list) do
        local now = names[i]
        if not (moved[now] and seen[now]) then
            seen[now] = true
            kept[#kept + 1] = now
            if joins and joined[now] == nil then joined[now] = joins[key] end
        end
        if joins then joins[key] = nil end
    end
    for i = 1, #list do list[i] = kept[i] end
    for key, on in pairs(joined) do joins[key] = on end
end

local function RenameSet(set)
    local moves
    for key in pairs(set) do
        local now = NewName(key)
        if now then
            moves = moves or {}
            moves[key] = now
        end
    end
    for key, now in pairs(moves or {}) do
        if set[now] == nil then set[now] = set[key] end
        set[key] = nil
    end
end

local function RenameSpells(profile)
    for _, key in ipairs(ProfileBars(profile)) do RenameList(profile[key], profile.joins[key]) end
    for _, lists in pairs(type(profile.forms) == "table" and profile.forms or {}) do
        for _, list in pairs(type(lists) == "table" and lists or {}) do
            if type(list) == "table" then RenameList(list) end
        end
    end
    for field in pairs(PULSE_LISTS) do RenameSet(profile[field]) end
    if type(profile.spellLook) == "table" then RenameSet(profile.spellLook) end
    -- And each entry's own choices kept by bar: Warn at, its size, Show the
    -- trap I last laid, Play a sound, Sound when the buff ends, Colour by
    -- time left, Cooldown only, and its ticks (Count ticks, the glows, Only
    -- when missing, Others only, Dim until Warn at, a joined icon's shown
    -- entry, Hide with my pet, Only in instances, Mine only, a talent rule).
    for _, field in ipairs({ "warnAt", "iconSize", "lastTrap", "auraSound", "endSound", "timeColours", "missingPicks", "glowMissing",
        "countTicks", "onlyWhenMissing", "glowActive", "handOthers", "dimUntilWarn", "hideWithPet", "onlyInInstances", "cooldownOnly",
        "mineOnly", "castGlow", "talentRule", "everyCopy", "rangeOff", "glowReady", "hideInBattlegrounds" }) do
        for _, set in pairs(type(profile[field]) == "table" and profile[field] or {}) do
            if type(set) == "table" then RenameSet(set) end
        end
    end
end

-- Whether a profile (or the stand-in lists) has an entry on any of its
-- lists: a bar's, or a form's.
local function InLists(store, name)
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        for _, spell in ipairs(type(store[key]) == "table" and store[key] or {}) do
            if spell == name then return true end
        end
    end
    for _, lists in pairs(type(store.forms) == "table" and store.forms or {}) do
        for _, list in pairs(type(lists) == "table" and lists or {}) do
            for _, spell in ipairs(type(list) == "table" and list or {}) do
                if spell == name then return true end
            end
        end
    end
    return false
end

-- Settings per spell (a player's idea: a font and size per icon), set in
-- the panel a bar page's tray icon opens: an entry's own countdown font (a
-- key of ns.FONT_KEYS) and size (percent of the automatic size, as Icon
-- details' Size), each in place of the Look page's, on every bar it's on
-- and Blizzard's icon for its spell. Kept in the profile by entry
-- (profile.spellLook[entry] = { font, size }); one with neither isn't kept.
-- A look as kept, each field checked: nil when neither is left.
function ns.CleanSpellLook(look)
    if type(look) ~= "table" then return nil end
    local font = type(look.font) == "string" and CHOICES.font[look.font] and look.font or nil
    local size, limits = look.size, ns.COUNTDOWN_SIZE
    if not (type(size) == "number" and size == math.floor(size) and size >= limits[1] and size <= limits[2]) then size = nil end
    local reagents = look.reagents == true or nil -- Show reagent count, in its panel
    -- Light up when (a player's idea, CurseForge 100099197): at N+ combo
    -- points, under a health percent (your target's or yours), or while
    -- your target casts something you can interrupt.
    local points, least = look.points, ns.LIGHT_POINTS
    if not (type(points) == "number" and points == math.floor(points) and points >= least[1] and points <= least[2]) then points = nil end
    local health = type(look.health) == "string" and ns.LIGHT_UNITS[look.health] and look.health or nil
    local at, under = look.healthAt, ns.LIGHT_HEALTH
    if not (type(at) == "number" and at == math.floor(at) and at >= under[1] and at <= under[2]) then at = nil end
    if health then at = at or under[3] else at = nil end
    local interrupt = look.interrupt == true or nil
    -- (At that many combo points or fewer instead, and under a mana
    -- percent: CurseForge 100113466.)
    local less = points ~= nil and look.less == true or nil
    local mana = look.mana
    if not (type(mana) == "number" and mana == math.floor(mana) and mana >= under[1] and mana <= under[2]) then mana = nil end
    -- Or over the percent instead (armrule, CurseForge 100218734).
    local healthOver = health ~= nil and look.healthOver == true or nil
    local manaOver = mana ~= nil and look.manaOver == true or nil
    -- A buff your target is missing (armrule, CurseForge 100122705): for the
    -- classes picked, and not on one flagged for PvP.
    local missing = look.missing == true or nil
    local classes = missing and ns.LightClasses(look.classes) or nil
    local noPvP = missing and look.noPvP == true or nil
    -- Grey at a stack count (armrule, CurseForge, 31 Dec 2026: Sunder Armor at 5).
    local stacks, most = look.stacks, ns.LIGHT_STACKS
    if not (type(stacks) == "number" and stacks == math.floor(stacks) and stacks >= most[1] and stacks <= most[2]) then stacks = nil end
    if not (font or size or reagents or points or health or interrupt or mana or missing or stacks) then return nil end
    return { font = font, size = size, reagents = reagents, points = points, less = less, health = health, healthAt = at,
        interrupt = interrupt, mana = mana, missing = missing, classes = classes, noPvP = noPvP, healthOver = healthOver, manaOver = manaOver,
        stacks = stacks }
end

-- A profile's own looks: only entries on one of its lists (a form's too),
-- each look checked. A profile with none keeps no table for them.
local function RepairLooks(profile)
    if profile.spellLook == nil then return end
    local looks, kept = type(profile.spellLook) == "table" and profile.spellLook or {}, {}
    for name, look in pairs(looks) do
        if type(name) == "string" and InLists(profile, name) then kept[name] = ns.CleanSpellLook(look) end
    end
    profile.spellLook = next(kept) ~= nil and kept or nil
end

-- A profile's warnings (Warn at N seconds left): only an aura bar's, only
-- names on that bar's list, each a whole number of seconds up to an hour.
-- A profile with none keeps no table for them.
local function RepairWarns(profile)
    if profile.warnAt == nil then return end
    local warns, kept = type(profile.warnAt) == "table" and profile.warnAt or {}, {}
    for key, set in pairs(warns) do
        if ns.AURA_BARS[key] and Present(profile, key) and type(set) == "table" then
            -- (A form's list too: Swap with my form on a Debuffs bar.)
            local listed, own = BarNames(profile, key), {}
            for name, seconds in pairs(set) do
                if listed[name] and ns.WarnValue(seconds) then own[name] = seconds end
            end
            if next(own) ~= nil then kept[key] = own end
        end
    end
    profile.warnAt = next(kept) ~= nil and kept or nil
end

-- A profile's Colour by time left, spell by spell (ns.TimeColours): only an
-- aura bar's it has, only names on that bar's lists (a form's too), each
-- one that can be kept (ns.TimeColoursValue), as a table of its own. A
-- profile with none keeps no table for them.
local function RepairTimes(profile)
    if profile.timeColours == nil then return end
    local sets, kept = type(profile.timeColours) == "table" and profile.timeColours or {}, {}
    for key, set in pairs(sets) do
        if ns.AURA_BARS[key] and Present(profile, key) and type(set) == "table" then
            local listed, own = BarNames(profile, key), {}
            for name, colours in pairs(set) do
                if listed[name] then own[name] = ns.TimeColoursValue(colours) end
            end
            if next(own) ~= nil then kept[key] = own end
        end
    end
    profile.timeColours = next(kept) ~= nil and kept or nil
end

-- A profile's sounds (Play a sound, and Sound when the buff ends kept the
-- same way in endSound): only an aura bar's it has, only names on that
-- bar's lists (a form's too), each one of the pulse's sounds but None. A
-- profile with none keeps no table for them.
local function RepairSounds(profile)
    for _, field in ipairs({ "auraSound", "endSound" }) do
        if profile[field] ~= nil then
            local sets, kept = type(profile[field]) == "table" and profile[field] or {}, {}
            for key, set in pairs(sets) do
                if ns.AURA_BARS[key] and Present(profile, key) and type(set) == "table" then
                    local listed, own = BarNames(profile, key), {}
                    for name, sound in pairs(set) do
                        if listed[name] and ns.AuraSoundValue(sound) then own[name] = sound end
                    end
                    if next(own) ~= nil then kept[key] = own end
                end
            end
            profile[field] = next(kept) ~= nil and kept or nil
        end
    end
end

-- Glow my action bars (a player's idea, 19 Dec 2026; Buffs.lua): a buff on
-- a Buffs bar whose spell's buttons on your action bars glow while it's up,
-- kept by bar and entry as the spell's name (profile.castGlow[key][name] =
-- "Overpower"), only once one is typed. Only a Buffs bar's (an extra or a
-- Pet Buffs bar's too), only names on its lists, each a name of up to
-- CAST_GLOW_LONGEST letters. Not carried in share strings: whose buttons
-- glow is your own action bars'.
ns.CAST_GLOW_LONGEST = 60
function ns.CastGlowValue(spell)
    return type(spell) == "string" and spell ~= "" and #spell <= ns.CAST_GLOW_LONGEST and not spell:find("^%s")
        and not spell:find("%s$")
end
local function RepairCastGlows(profile)
    if profile.castGlow == nil then return end
    local sets, kept = type(profile.castGlow) == "table" and profile.castGlow or {}, {}
    for key, set in pairs(sets) do
        if ns.BAR_KIND[key] == "buff" and Present(profile, key) and type(set) == "table" then
            local listed, own = BarNames(profile, key), {}
            for name, spell in pairs(set) do
                if listed[name] and ns.CastGlowValue(spell) then own[name] = spell end
            end
            if next(own) ~= nil then kept[key] = own end
        end
    end
    profile.castGlow = next(kept) ~= nil and kept or nil
end

-- A Buffs bar's buffs that glow your action bars (name -> spell's name), to
-- read: none kept gives an empty table of its own.
function ns.CastGlows(key)
    local sets = ns.ProfileLists().castGlow
    local set = type(sets) == "table" and sets[key]
    return type(set) == "table" and set or {}
end

-- Sets (or with nil, clears) a buff's spell to glow on your action bars.
-- True when it changed.
function ns.SetCastGlow(key, name, spell)
    local store = ns.ProfileLists()
    if not (ns.BAR_KIND[key] == "buff" and Present(store, key)) or type(name) ~= "string"
        or (spell ~= nil and not ns.CastGlowValue(spell)) then
        return false
    end
    if ns.CastGlows(key)[name] == spell then return false end
    if spell ~= nil and type(store.castGlow) ~= "table" then store.castGlow = {} end
    local sets = store.castGlow
    if type(sets) ~= "table" then return false end
    if type(sets[key]) ~= "table" then sets[key] = {} end
    sets[key][name] = spell
    if next(sets[key]) == nil then sets[key] = nil end
    if next(sets) == nil then store.castGlow = nil end
    return true
end

-- Only with talent and Hide with talent (Zero's idea, Squirt's yes 21 Dec
-- 2026; Spells.lua S:ForMe): an entry on any bar shown only while you have
-- a talent, or left off while you have it, kept by bar and entry as the
-- talent's name with its way in front (profile.talentRule[key][name] =
-- "+Improved Succubus" for Only with, "-Improved Succubus" for Hide with).
-- Only names on the bar's lists. Not carried in share strings: talents are
-- your own.
function ns.TalentRuleValue(rule)
    return type(rule) == "string" and rule:find("^[%+%-]") ~= nil and ns.CastGlowValue(rule:sub(2)) == true
end
local function RepairTalentRules(profile)
    if profile.talentRule == nil then return end
    local sets, kept = type(profile.talentRule) == "table" and profile.talentRule or {}, {}
    for key, set in pairs(sets) do
        if ns.BAR_KIND[key] and Present(profile, key) and type(set) == "table" then
            local listed, own = BarNames(profile, key), {}
            for name, rule in pairs(set) do
                if listed[name] and ns.TalentRuleValue(rule) then own[name] = rule end
            end
            if next(own) ~= nil then kept[key] = own end
        end
    end
    profile.talentRule = next(kept) ~= nil and kept or nil
end

-- A bar's entries with a talent rule (name -> "+talent" or "-talent"), to
-- read: none kept gives an empty table of its own.
function ns.TalentRules(key)
    local sets = ns.ProfileLists().talentRule
    local set = type(sets) == "table" and sets[key]
    return type(set) == "table" and set or {}
end

-- Sets (or with nil, clears) an entry's talent rule. True when it changed.
function ns.SetTalentRule(key, name, rule)
    local store = ns.ProfileLists()
    if not (ns.BAR_KIND[key] and Present(store, key)) or type(name) ~= "string"
        or (rule ~= nil and not ns.TalentRuleValue(rule)) then
        return false
    end
    if ns.TalentRules(key)[name] == rule then return false end
    if rule ~= nil and type(store.talentRule) ~= "table" then store.talentRule = {} end
    local sets = store.talentRule
    if type(sets) ~= "table" then return false end
    if type(sets[key]) ~= "table" then sets[key] = {} end
    sets[key][name] = rule
    if next(sets[key]) == nil then sets[key] = nil end
    if next(sets) == nil then store.talentRule = nil end
    return true
end

-- An icon's own size (settings per spell): a whole percent of its bar's
-- icon size that can be kept.
function ns.SizeValue(value)
    local limits = ns.ICON_SIZE
    return type(value) == "number" and value == math.floor(value) and value >= limits[1] and value <= limits[2]
end

-- Glow while active's Glow size as kept: a whole percent within its limits,
-- other than the usual size (a profile at 100% keeps none).
local function GlowSizeValue(value)
    local limits = ns.GLOW_ACTIVE_SIZE
    return type(value) == "number" and value == math.floor(value) and value >= limits[1] and value <= limits[2]
        and value ~= limits[3]
end

-- Whether a name is on any of a bar's lists in a profile: its own, or for
-- a bar that can swap with your form (Cooldowns, Utility, a Debuffs bar) a
-- form's.
local function OnBarLists(store, key, name)
    for _, spell in ipairs(type(store[key]) == "table" and store[key] or {}) do
        if spell == name then return true end
    end
    for _, lists in pairs(SWAP_BARS[key] and type(store.forms) == "table" and store.forms or {}) do
        local list = type(lists) == "table" and lists[key]
        for _, spell in ipairs(type(list) == "table" and list or {}) do
            if spell == name then return true end
        end
    end
    return false
end

-- A profile's icon sizes: only a bar it has, only names on that bar's
-- lists, each a percent that can be kept. None kept leaves no table.
local function RepairSizes(profile)
    if profile.iconSize == nil then return end
    local sizes, kept = type(profile.iconSize) == "table" and profile.iconSize or {}, {}
    for key, set in pairs(sizes) do
        if Present(profile, key) and type(set) == "table" then
            local own = {}
            for name, percent in pairs(set) do
                if type(name) == "string" and OnBarLists(profile, key, name) and ns.SizeValue(percent) then own[name] = percent end
            end
            if next(own) ~= nil then kept[key] = own end
        end
    end
    profile.iconSize = next(kept) ~= nil and kept or nil
end

-- A profile's Show the trap I last laid ticks: only a Cooldowns or Utility
-- bar it has (an extra one too), only names on that bar's lists, true each.
-- None kept leaves no table.
local function RepairTraps(profile)
    if profile.lastTrap == nil then return end
    local sets, kept = type(profile.lastTrap) == "table" and profile.lastTrap or {}, {}
    for key, set in pairs(sets) do
        if not ns.AURA_BARS[key] and Present(profile, key) and type(set) == "table" then
            local own = {}
            for name, on in pairs(set) do
                if on == true and type(name) == "string" and OnBarLists(profile, key, name) then own[name] = true end
            end
            if next(own) ~= nil then kept[key] = own end
        end
    end
    profile.lastTrap = next(kept) ~= nil and kept or nil
end

-- A profile's Cooldown only ticks: the same, only a Cooldowns or Utility bar
-- it has (an extra one too), only names on that bar's lists, true each.
-- None kept leaves no table, so a profile from before this loads unchanged.
local function RepairCooldownOnly(profile)
    if profile.cooldownOnly == nil then return end
    local sets, kept = type(profile.cooldownOnly) == "table" and profile.cooldownOnly or {}, {}
    for key, set in pairs(sets) do
        if not ns.AURA_BARS[key] and Present(profile, key) and type(set) == "table" then
            local own = {}
            for name, on in pairs(set) do
                if on == true and type(name) == "string" and OnBarLists(profile, key, name) then own[name] = true end
            end
            if next(own) ~= nil then kept[key] = own end
        end
    end
    profile.cooldownOnly = next(kept) ~= nil and kept or nil
end

-- A profile's lists, repaired in place, with their joins: on the Buffs and
-- Debuffs bars, the names joined to the entry just before them.
local function Lists(profile)
    -- Its extra bars, then a list for each bar it has; an extra it doesn't
    -- have keeps none.
    RepairExtras(profile)
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        if Present(profile, key) then
            if type(profile[key]) ~= "table" then profile[key] = {} end
            Repair(profile[key])
        else
            profile[key] = nil
        end
    end
    -- Each form's lists, before the choices kept by name below go by them.
    RepairForms(profile)
    -- The picked icon for a joined group while none is up, the buffs that
    -- glow while they're missing, the debuffs that count their ticks, the
    -- buffs shown only while they're missing and the buffs that glow while
    -- they're up (both a Buffs bar's own), and the entries dimmed until
    -- their Warn at time: only names on that aura bar's lists (a form's too,
    -- on a Debuffs bar: Swap with my form). Count ticks is a Cooldowns or
    -- Utility bar's too (an extra one too: a spell's icon counting its
    -- debuff's ticks, IconAuras.lua): names on its lists, a form's too.
    -- Only when missing, Others only, Hide with my pet, Only in instances
    -- and Mine only are a Buffs bar's alone.
    local buffsOnly = { onlyWhenMissing = true, handOthers = true, hideWithPet = true, onlyInInstances = true, mineOnly = true,
        everyCopy = true, hideInBattlegrounds = true }
    -- Ignore range on one icon is a Cooldowns or Utility bar's alone: names
    -- on its lists, as a cooldown bar's Count ticks are.
    for _, field in ipairs({ "missingPicks", "glowMissing", "countTicks", "onlyWhenMissing", "glowActive", "handOthers",
        "dimUntilWarn", "hideWithPet", "onlyInInstances", "mineOnly", "everyCopy", "rangeOff", "glowReady", "hideInBattlegrounds" }) do
        if type(profile[field]) ~= "table" then profile[field] = {} end
        for key, set in pairs(profile[field]) do
            local cooldownBars = field == "rangeOff" -- (a Cooldowns or Utility bar's alone)
            -- (Glow when ready: a Cooldowns, Utility or Debuffs bar's, not a Buffs bar's.)
            if cooldownBars and ns.AURA_BARS[key] or field == "glowReady" and ns.BAR_KIND[key] == "buff" then
                profile[field][key] = nil
            elseif (field == "countTicks" or cooldownBars or field == "glowReady") and not ns.AURA_BARS[key] and Present(profile, key)
                and type(set) == "table" then
                for name, on in pairs(set) do
                    if on ~= true or not OnBarLists(profile, key, name) then set[name] = nil end
                end
            elseif not (ns.AURA_BARS[key] and Present(profile, key)) or type(set) ~= "table"
                or (buffsOnly[field] and ns.BAR_KIND[key] ~= "buff") then
                profile[field][key] = nil
            else
                local listed = BarNames(profile, key)
                for name, on in pairs(set) do
                    if on ~= true or not listed[name] then set[name] = nil end
                end
            end
        end
    end
    if type(profile.joins) ~= "table" then profile.joins = {} end
    for key, joins in pairs(profile.joins) do
        if not (ns.AURA_BARS[key] and Present(profile, key)) or type(joins) ~= "table" then
            profile.joins[key] = nil
        else
            -- (After an entry on any of its lists: a bar's joins are every
            -- form's too, each name joined to the one before it there.)
            local listed = BarNames(profile, key, true)
            for name, on in pairs(joins) do
                if on ~= true or not listed[name] then joins[name] = nil end
            end
        end
    end
    for field, keep in pairs(PULSE_LISTS) do
        if type(profile[field]) ~= "table" then profile[field] = {} end
        for key, value in pairs(profile[field]) do
            if type(key) ~= "string" or key == "" or value ~= keep then profile[field][key] = nil end
        end
    end
    -- Swap with my form's ticks (below): the Cooldowns, Utility and Debuffs
    -- bars' (an extra Debuffs bar's while the profile has it), true each, or
    -- none.
    local ticks = profile.swapForm
    if type(ticks) == "table" then
        for key, on in pairs(ticks) do
            if not (SWAP_BARS[key] and Present(profile, key)) or on ~= true then ticks[key] = nil end
        end
    end
    profile.swapForm = type(ticks) == "table" and next(ticks) ~= nil and ticks or nil
    RepairLooks(profile)
    RepairWarns(profile)
    RepairTimes(profile)
    RepairSounds(profile)
    RepairCastGlows(profile)
    RepairTalentRules(profile)
    RepairSizes(profile)
    RepairTraps(profile)
    RepairCooldownOnly(profile)
    if not GlowSizeValue(profile.glowActiveSize) then profile.glowActiveSize = nil end
    RenameSpells(profile)
    -- Positions per profile: its spots and sizes, repaired as they're used.
    if profile.place ~= nil and type(profile.place) ~= "table" then profile.place = nil end
    -- Bar options per profile: its bars' options, the same.
    if profile.barOptions ~= nil and type(profile.barOptions) ~= "table" then profile.barOptions = nil end
    -- Other settings per profile: its settings, the same.
    if profile.otherSettings ~= nil and type(profile.otherSettings) ~= "table" then profile.otherSettings = nil end
    -- Proc alerts per character: its proc alerts, the same.
    if profile.procSettings ~= nil and type(profile.procSettings) ~= "table" then profile.procSettings = nil end
    return profile
end

-- The profile chosen for every character, new ones included, if there is one.
local function Everyone()
    local name = db and db.everyone
    if type(name) == "string" and Profiles()[name] then return name end
end

-- A table of tables saved by a text key (a class, a character's GUID): the
-- rest let go, then each inner table's entries kept only as keep(key, value)
-- says. Nil if there's nothing.
local function Keyed(saved, keep)
    if type(saved) ~= "table" then return nil end
    for outer, inner in pairs(saved) do
        if type(outer) ~= "string" or type(inner) ~= "table" then
            saved[outer] = nil
        else
            for key, value in pairs(inner) do
                if not keep(key, value) then inner[key] = nil end
            end
        end
    end
    return saved
end

-- Role links (class -> role -> profile name; each to a profile that's
-- there, each profile for one role), each class's talent trees set to a role
-- or None (class -> the tree's group ID -> role), or linked to a profile of
-- your own (class -> the tree's group ID -> profile name; one that's gone
-- is let go, so the tree goes back to its role), and the main tree each character
-- was last seen with (GUID -> the tree's ID; none until one leads), kept
-- only while Switch with my talents is on.
local function RepairRoles(profiles)
    db.roles = Keyed(db.roles, function(role, name)
        return ns.ROLE_NAMES[role] ~= nil and type(name) == "string" and profiles[name] ~= nil
    end)
    for _, links in pairs(db.roles or {}) do
        local taken = {}
        for _, role in ipairs(ns.ROLE_KEYS) do
            if links[role] and taken[links[role]] then links[role] = nil end
            if links[role] then taken[links[role]] = true end
        end
    end
    db.treeRoles = Keyed(db.treeRoles, function(id, role)
        return Finite(id) and id > 0 and ns.TREE_ROLE_NAMES[role] ~= nil
    end)
    db.treeProfiles = Keyed(db.treeProfiles, function(id, name)
        return Finite(id) and id > 0 and type(name) == "string" and profiles[name] ~= nil
    end)
    local mains = db.mainTrees
    if db.talentSwitch ~= true or type(mains) ~= "table" then
        db.mainTrees = nil
    else
        for guid, id in pairs(mains) do
            if type(guid) ~= "string" or not (Finite(id) and id > 0) then mains[guid] = nil end
        end
    end
end

local function RepairProfiles()
    local profiles = Profiles()
    for name, profile in pairs(profiles) do
        if type(name) ~= "string" or type(profile) ~= "table" then profiles[name] = nil else Lists(profile) end
    end
    local chars = Chars()
    for guid, name in pairs(chars) do
        if type(guid) ~= "string" or type(name) ~= "string" then chars[guid] = nil end
    end
    db.everyone = Everyone()
    RepairRoles(profiles)
end

-- Swap with my form ------------------------------------------------------------
-- Ticked on a Cooldowns or Utility bar (a player's idea: other cooldowns in
-- bear form than in cat form), or a Debuffs bar (another player's: one
-- debuff shown only in a certain form), the bar keeps a list of its own for each
-- form you take, in your profile beside the normal ones
-- (profile.forms[form][bar], under the form's list in ns.FORM_LISTS), and
-- shows the one for the form you're in: the normal one ("Normal") in no
-- form, or in a form no class's list is for. Only the icons change: every
-- other setting is the bar's own in every form. A form's list starts, the
-- first time it's wanted, as the normal one without what that form can't
-- cast (Forms.lua's rules, Spells.lua S:FormCasts); after that each list is
-- its own. Unticked, the form lists stay for when it's ticked again. The
-- bar's page can set up another form's list without changing form
-- (Editing), out of a fight. The tick is the profile's too
-- (profile.swapForm[bar] = true), beside the lists it swaps between, so
-- ticking it on one character never changes another's bars (in 1.6.0 it
-- was every character's: MoveSwapTicks, below).
local formNow = 0 -- the list the bars follow: 0 for Normal, else a form's own (OwnList)
local formEditing -- the list the bar's page is setting up (0 for Normal), or nil: your form's
local STEALTH = 30 -- the game's form for a rogue's Stealth (ROGUE_STEALTH)

-- Whether a bar swaps with your form: ticked in the profile you're on (or
-- the stand-in lists, until the character is known), on a bar that can and
-- that it has (an extra Debuffs bar once added).
local function Swaps(key)
    if not SWAP_BARS[key] then return false end
    local store = active and db and Profiles()[active] or scratch
    local ticks = store.swapForm
    return type(ticks) == "table" and ticks[key] == true and Present(store, key)
end

function ns.Swaps(key)
    return Swaps(key)
end

-- Ticks it on or off for a bar, in the profile you're on. What follows
-- from it (lists kept apart, your form read and heard) is Bars.lua's
-- B:SetOption, which the bar's page goes through.
function ns.SetSwaps(key, on)
    if not SWAP_BARS[key] then return end
    local store = ns.ProfileLists()
    local ticks = type(store.swapForm) == "table" and store.swapForm or {}
    ticks[key] = on == true or nil
    store.swapForm = next(ticks) ~= nil and ticks or nil
end

-- In 1.6.0 the tick was every character's (db.bars[bar].swapForm), so a
-- druid ticking it changed a warrior's bars too. Once, as the settings
-- load: a tick saved that way goes into each profile that already has a
-- form's list for that bar (each one that has swapped with it), then it's
-- gone from the bars. Profiles that never swapped stay unticked. (The
-- Cooldowns and Utility bars only, the two 1.6.0 had it on.)
local function MoveSwapTicks()
    local bars = type(db.bars) == "table" and db.bars or {}
    for _, key in ipairs(ns.BASE_BAR_KEYS) do
        local bar = bars[key]
        local ticked = type(bar) == "table" and rawget(bar, "swapForm") == true and (key == "cd" or key == "util")
        if type(bar) == "table" then rawset(bar, "swapForm", nil) end
        for _, profile in pairs(ticked and Profiles() or {}) do
            local made = false
            for _, lists in pairs(type(profile.forms) == "table" and profile.forms or {}) do
                made = made or type(lists) == "table" and type(lists[key]) == "table"
            end
            if made then
                profile.swapForm = type(profile.swapForm) == "table" and profile.swapForm or {}
                profile.swapForm[key] = true
            end
        end
    end
end

-- Whether any bar does.
function ns.AnySwaps()
    for _, key in ipairs(ns.BAR_KEYS) do
        if Swaps(key) then return true end
    end
    return false
end

-- Whether you know a form: one of the spells that put you in it is in your spellbook.
local function KnowsForm(form)
    local givers = ns.FORM_GIVERS and ns.FORM_GIVERS[form]
    if not (givers and ns.Spells) then return false end
    for _, id in ipairs(givers) do
        if ns.Spells:KnowsID(id) then return true end
    end
    return false
end

-- The forms you know, each list once, in the game's order: { form = its
-- list, name = the form's }. Two forms sharing a list (Bear Form and Dire
-- Bear Form) are named for the later one you know.
function ns.KnownForms()
    local forms, lists, order, known, at = ns.FORMS or {}, ns.FORM_LISTS or {}, {}, {}, {}
    for form in pairs(forms) do order[#order + 1] = form end
    table.sort(order)
    for _, form in ipairs(order) do
        local list = lists[form]
        if list and KnowsForm(form) then
            if not at[list] then
                known[#known + 1] = { form = list }
                at[list] = known[#known]
            end
            at[list].name = forms[form]
        end
    end
    return known
end

-- How Swap with my form names what it swaps with, for the classes that only
-- take one (a rogue's Stealth, a priest's Shadowform, a shaman's Ghost Wolf)
-- or take stances (a warrior): the user, on a rogue, "it should not say
-- form". label: the tick's; one: the form's own name, or nil; what: the word
-- for one of them ("form", "stance").
local ONE_FORM = { [30] = true, [28] = true, [16] = true }
local STANCES = { [17] = true, [18] = true, [19] = true }
function ns.SwapWords()
    local known = ns.KnownForms()
    for _, k in ipairs(known) do
        if STANCES[k.form] then return { label = "Swap with my stance", what = "stance" } end
    end
    if #known == 1 and ONE_FORM[known[1].form] and known[1].name then
        return { label = "Swap when in " .. known[1].name, one = known[1].name, what = "form" }
    end
    return { label = "Swap with my form", what = "form" }
end

-- A list's name: Normal, or the form's (Bear Form's for Bear Form and Dire
-- Bear Form: the later one you know, as the page names it).
function ns.FormName(form)
    if form == 0 then return "Normal" end
    for _, known in ipairs(ns.KnownForms()) do
        if known.form == form then return known.name end
    end
    return ns.FORMS and ns.FORMS[form] or "Normal"
end

local function Open(value)
    return not (issecretvalue and issecretvalue(value))
end

-- A cooldown begun before the computer was last started (a player's report:
-- Dedicated Study, 23 hours, back on a bar that hides it "with 7h timer").
-- The game counts from the computer's start, and such a start can come back
-- wrapped round, far ahead of now: still counting down on the sweep, but by
-- the game's own answer not begun yet, so not active.

-- A cooldown's start as a plain number, unwrapped.
local WRAP = 2 ^ 32 / 1000 -- seconds
function ns.CooldownStart(start)
    if start > GetTime() + WRAP / 2 then return start - WRAP end
    return start
end

-- Whether a spell's cooldown (its duration object) is running: the game's
-- answer, secret in a fight, as it is; or true for one that hasn't "begun"
-- by the above. Which those are can only be read out of a fight, so they're
-- remembered for the next one, for as long as the game says the spell has a
-- cooldown at all (isActive, never secret).
local wrapped = {}
function ns.OnCooldown(id, duration)
    local active = duration:IsActive()
    if not duration.HasStarted then return active end
    if Open(active) then
        if active then
            wrapped[id] = nil
            return active
        end
        local begun, none = duration:HasStarted(), duration:IsZero()
        wrapped[id] = Open(begun) and Open(none) and begun == false and none == false or nil
        return wrapped[id] or active
    end
    if not wrapped[id] then return active end
    local info = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(id)
    if type(info) == "table" and Open(info.isActive) and info.isActive == true then return true end
    wrapped[id] = nil
    return active
end

-- The list your form calls for, as the game says: 0 (Normal) for no form or
-- one no list is for (a quest's disguise, a paladin's aura); stealthed with
-- no form, Stealth's for a rogue, should the game not call it a form. Nil
-- when the game won't say (a secret answer, or no way to ask): the bars
-- keep the list they show.
local function GameForm()
    if not GetShapeshiftFormID then return nil end
    local form = GetShapeshiftFormID()
    if not Open(form) then return nil end
    if type(form) == "number" and form ~= 0 then return (ns.FORM_LISTS or {})[form] or 0 end
    local hidden = IsStealthed and IsStealthed()
    if not Open(hidden) then return nil end
    if hidden == true and KnowsForm(STEALTH) then return STEALTH end
    return 0
end

-- Reads your form again, while a bar swaps with it: the bars follow it from
-- now on. True when the list they follow changed. Never read otherwise.
function ns.FollowForm()
    if not ns.AnySwaps() then return false end
    local form = GameForm()
    if form == nil or form == formNow then return false end
    formNow = form
    return true
end

-- The list your form calls for, as last read (0 for Normal).
function ns.FormNow()
    return formNow
end

-- Your form as the game says now, for Hide when (Bars.lua B:HideWhen): its
-- list's number, 0 for none, nil when the game won't say. Read only while a
-- bar is ticked to hide in one.
function ns.ReadForm()
    return GameForm()
end

-- Hide when's forms picked, as kept: their lists' numbers (ns.FORM_LISTS),
-- each once, smallest first, joined by commas ("1,5"); "" for none picked
-- (any form) or anything else.
function ns.HideForms(value)
    if type(value) ~= "string" or value == "" or #value > 64 then return "" end
    local lists, picked, seen = ns.FORM_LISTS or {}, {}, {}
    for part in value:gmatch("[^,]+") do
        local form = tonumber(part:match("^%d%d?$"))
        if form and lists[form] == form and not seen[form] then
            seen[form] = true
            picked[#picked + 1] = form
        end
    end
    table.sort(picked)
    return table.concat(picked, ",")
end

-- The list the bar's page is setting up (0 for Normal), or nil while the
-- bars follow your form. Set to a form you know (or 0), or nil to follow
-- your form again; the caller lays the bars out again.
function ns.EditingForm()
    return formEditing
end

function ns.SetEditingForm(form)
    if form ~= nil and form ~= 0 and not OwnList(form) then return end
    formEditing = form
end

-- The list a bar shows now (0 for Normal): the one the bar's page is
-- setting up, out of a fight, or your form's. Normal unless it swaps.
function ns.ShownForm(key)
    if not Swaps(key) then return 0 end
    if formEditing ~= nil and not InCombatLockdown() then return formEditing end
    return formNow
end

-- The cooldown bars, in the order a spell on two of them in one form stays
-- (Cooldowns, Utility, then Cooldowns 2, Utility 2, Cooldowns 3, Utility 3):
-- a spell sits on one of them at a time, in each form.
local COOLDOWN_BARS, COOLDOWN_BAR = { "cd", "util" }, { cd = true, util = true }
for _, key in ipairs(ns.EXTRA_BAR_KEYS) do
    if not ns.AURA_BARS[key] then COOLDOWN_BARS[#COOLDOWN_BARS + 1], COOLDOWN_BAR[key] = key, true end
end

-- A form's list for a bar, in a profile (or the stand-in lists), made the
-- first time it's wanted from the normal one, without what that form can't
-- cast, nor (on a cooldown bar) what another cooldown bar shows in that form
-- (its own list for it, once made, or its normal one if it doesn't swap).
-- peek: one not made yet is only worked out, as it would be made, and not kept.
local function FormList(store, form, key, peek)
    local lists = type(store.forms) == "table" and store.forms[form] or nil
    if type(lists) == "table" and type(lists[key]) == "table" then return lists[key] end
    local beside = {}
    for _, other in ipairs(COOLDOWN_BAR[key] and COOLDOWN_BARS or {}) do
        if other ~= key and Present(store, other) then
            local theirs
            if Swaps(other) then theirs = type(lists) == "table" and lists[other] or nil else theirs = store[other] end
            for _, name in ipairs(type(theirs) == "table" and theirs or {}) do beside[name] = true end
        end
    end
    local list = {}
    for _, name in ipairs(type(store[key]) == "table" and store[key] or {}) do
        if not beside[name] and (not ns.Spells or ns.Spells:FormCasts(name, form)) then list[#list + 1] = name end
    end
    if peek then return list end
    if type(store.forms) ~= "table" then store.forms = {} end
    if type(store.forms[form]) ~= "table" then store.forms[form] = {} end
    store.forms[form][key] = list
    return list
end

-- A bar's list that shows in a form (0 for Normal) as the bars are ticked
-- now, once made: its own for that form, or its normal one. Nil if not made.
local function ShownIn(store, key, form)
    if form ~= 0 and Swaps(key) then
        local lists = type(store.forms) == "table" and store.forms[form]
        return type(lists) == "table" and type(lists[key]) == "table" and lists[key] or nil
    end
    return type(store[key]) == "table" and store[key] or nil
end

-- The list a bar shows: this character's profile's, or a stand-in until the
-- character is known; with Swap with my form, the form's (ns.ShownForm).
function ns.ActiveList(key)
    local store = ns.ProfileLists()
    -- An extra bar you don't have (removed, or another profile's): an empty
    -- list of its own, never kept, so its frame is laid out with nothing.
    if not Present(store, key) then return {} end
    local form = ns.ShownForm(key)
    if form ~= 0 then return FormList(store, form, key) end
    if type(store[key]) ~= "table" then store[key] = {} end
    return store[key]
end

-- Every list a bar swapping with your form can show, as { form = its list
-- (0 for Normal), list }: the one it shows now first (made now if it wasn't,
-- as ns.ActiveList makes it), then Normal, each form you know, and any other
-- form with a list kept for it. Another form's list not made yet is as it
-- would be made, and isn't made here. For a Debuffs bar with fixed spots,
-- which sets up every one of them out of a fight so a change of form in one
-- shows at once (Buffs.lua F:Layout).
function ns.SwapLists(key)
    local store, out, seen = ns.ProfileLists(), {}, {}
    local function Add(form, make)
        if seen[form] or not (form == 0 or OwnList(form)) then return end
        seen[form] = true
        local list = form == 0 and (type(store[key]) == "table" and store[key] or {}) or FormList(store, form, key, not make)
        out[#out + 1] = { form = form, list = list }
    end
    if not Swaps(key) then
        Add(0)
        return out
    end
    Add(ns.ShownForm(key), true)
    Add(0)
    for _, known in ipairs(ns.KnownForms()) do Add(known.form) end
    local kept = {}
    for form, own in pairs(type(store.forms) == "table" and store.forms or {}) do
        if type(form) == "number" and type(own) == "table" and type(own[key]) == "table" then kept[#kept + 1] = form end
    end
    table.sort(kept)
    for _, form in ipairs(kept) do Add(form) end
    return out
end

-- This character's profile (or the stand-in lists) as it is, its normal
-- lists and each form's alike: for sharing it (ProfileShare.lua).
function ns.ProfileLists()
    return active and db and Profiles()[active] or scratch
end

-- Every list a bar has there, as they are (none made): the normal one, then
-- each form's. For what looks through them all (the items and added spells
-- on them).
function ns.BarLists(key)
    local store = ns.ProfileLists()
    local lists, forms = { type(store[key]) == "table" and store[key] or {} }, {}
    for form, own in pairs(type(store.forms) == "table" and store.forms or {}) do
        if type(form) == "number" and type(own) == "table" and type(own[key]) == "table" then forms[#forms + 1] = form end
    end
    table.sort(forms)
    for _, form in ipairs(forms) do lists[#lists + 1] = store.forms[form][key] end
    return lists
end

-- The other cooldown bars' lists that show beside a bar's list for a form
-- (0 for Normal), as the bars are ticked now: what a spell put on this one
-- comes off (Bars.lua B:Assign). For a bar that doesn't swap (its list shows
-- in every form), every list each other cooldown bar has; else the one each
-- shows in that form, once made (a bar that doesn't swap: its normal one).
-- (One kept while it's unticked gives way as it's ticked again: ns.KeepApart.)
function ns.BesideLists(key, form)
    if not COOLDOWN_BAR[key] then return {} end
    local store, swaps, out = ns.ProfileLists(), Swaps(key), {}
    for _, other in ipairs(COOLDOWN_BARS) do
        if other ~= key and Present(store, other) then
            if not swaps then
                for _, list in ipairs(ns.BarLists(other)) do out[#out + 1] = list end
            else
                local list = ShownIn(store, other, form)
                if list then out[#out + 1] = list end
            end
        end
    end
    return out
end

-- Keeps each spell on one cooldown bar in each form, as they're ticked now
-- (since 6 Dec 2026 per form, so an extra bar swapping with your form can
-- show in Stealth what another shows out of it): where the lists two bars
-- show in a form both have it, it stays on keep's (any cooldown bar's key),
-- then Cooldowns', Utility's, Cooldowns 2's, Utility 2's, Cooldowns 3's and
-- Utility 3's, as a spell on two shows on the first (Bars.lua B:Find), and
-- yield's last (a bar just ticked to swap: its form lists kept from before
-- give way). A bar that doesn't swap shows its list in every form. For lists
-- a tick brings in or out, a profile switched to, or one made from a string;
-- a move between the bars keeps them apart as it goes (B:Assign). True when
-- any list changed. (Each form's lists a profile kept under the old rule,
-- one cooldown bar in every form, already keep this one: nothing moves.)
function ns.KeepApart(keep, yield)
    local store, forms, changed = ns.ProfileLists(), { 0 }, false
    for form in pairs(type(store.forms) == "table" and store.forms or {}) do
        if OwnList(form) then forms[#forms + 1] = form end
    end
    local order = {}
    if COOLDOWN_BAR[keep] then order[1] = keep end
    for _, key in ipairs(COOLDOWN_BARS) do
        if key ~= keep and key ~= yield then order[#order + 1] = key end
    end
    if COOLDOWN_BAR[yield] and yield ~= keep then order[#order + 1] = yield end
    for _, form in ipairs(forms) do
        local taken = {}
        for _, key in ipairs(order) do
            local list = Present(store, key) and ShownIn(store, key, form)
            if type(list) == "table" then
                for i = #list, 1, -1 do
                    if taken[list[i]] then
                        table.remove(list, i)
                        changed = true
                    end
                end
                for _, name in ipairs(list) do taken[name] = true end
            end
        end
    end
    return changed
end

-- This character's choices for an aura bar's entries, kept under field by
-- bar: made the first time they're wanted, for a bar you have. One you don't
-- have (an extra bar removed) gets an empty table of its own, never kept.
local function Choices(field, key)
    local store = ns.ProfileLists()
    if not Present(store, key) then return {} end
    if type(store[field]) ~= "table" then store[field] = {} end
    if type(store[field][key]) ~= "table" then store[field][key] = {} end
    return store[field][key]
end

-- This character's joins for an aura bar.
function ns.Joins(key)
    return Choices("joins", key)
end

-- This character's picks for an aura bar: the entry of a joined icon shown,
-- faded, while none of them is up (by name, true each).
function ns.MissingPicks(key)
    return Choices("missingPicks", key)
end

-- This character's buffs on an aura bar that glow while they're missing
-- (a player's idea: a Seal that fell off), by name, true each.
function ns.GlowMissing(key)
    return Choices("glowMissing", key)
end

-- This character's debuffs on an aura bar whose icons count their ticks (a
-- player's idea: Bane of Agony's), by name, true each. And the spells on a
-- Cooldowns or Utility bar (an extra one too) whose icons count their
-- debuff's ticks while they show its time (Squirt, 14 Nov 2026: Flame
-- Shock's, IconAuras.lua).
function ns.CountTicks(key)
    return Choices("countTicks", key)
end

-- Whether an entry on a bar counts its ticks, read without making a table
-- for that bar (the Cooldowns and Utility bars ask as they're laid out).
function ns.CountsTicks(key, name)
    local sets = ns.ProfileLists().countTicks
    local set = type(sets) == "table" and sets[key]
    return type(set) == "table" and set[name] == true
end

-- A spell gone from a Cooldowns or Utility bar: its Count ticks there goes
-- too, once none of that bar's lists has it (a form's too). An aura bar's
-- goes with its entry (Bars.lua Forget).
function ns.ForgetCountTicks(key, name)
    if ns.AURA_BARS[key] or not ns.CountsTicks(key, name) then return end
    if not OnBarLists(ns.ProfileLists(), key, name) then ns.CountTicks(key)[name] = nil end
end

-- Whether an entry is still on any of a bar's lists (a form's too): a
-- Debuffs bar's entry taken off one form's list keeps its choices while
-- another list has it (Bars.lua Forget).
function ns.OnBarLists(key, name)
    return OnBarLists(ns.ProfileLists(), key, name)
end

-- This character's buffs on a Buffs bar shown only while they're missing
-- from you (Only when missing, ticked buff by buff), by name, true each.
function ns.OnlyWhenMissing(key)
    return Choices("onlyWhenMissing", key)
end

-- This character's buffs on a Buffs bar whose icons glow while they're up
-- (Glow while active), by name, true each.
function ns.GlowActive(key)
    return Choices("glowActive", key)
end

-- This character's hand entries on a Buffs bar ticked Others only (a
-- player's report: a Spellstone hid a missing oil), by name, true each.
function ns.HandOthers(key)
    return Choices("handOthers", key)
end

-- This character's buffs on a Buffs bar ticked Mine only, under Play a
-- sound (a player's report: another player's same buff played it): their
-- sound plays only for a buff you cast, out of a fight (Buffs.lua). By
-- name, true each.
function ns.MineOnly(key)
    return Choices("mineOnly", key)
end

-- This character's buffs on a Buffs bar left off it while your pet is out
-- (Hide with my pet), and those shown only in a dungeon, raid or
-- battleground (Only in instances): a player's idea, for single buffs and
-- not the whole bar. By name, true each.
function ns.HideWithPet(key)
    return Choices("hideWithPet", key)
end

function ns.OnlyInInstances(key)
    return Choices("onlyInInstances", key)
end

-- This character's buffs on a Buffs bar left off it in a battleground (Hide
-- in BGs; a CurseForge player's idea, 24 Dec 2026: Find Minerals and Find
-- Herbs). By name, true each.
function ns.HideInBattlegrounds(key)
    return Choices("hideInBattlegrounds", key)
end

-- This character's buffs on a Buffs bar ticked Show every copy (a player's
-- report, 22 Dec 2026: Crusader on both weapons procs two Holy Strengths,
-- only one showed): up to two icons while the bar packs its icons
-- (Buffs.lua). By name, true each.
function ns.EveryCopy(key)
    return Choices("everyCopy", key)
end

-- This character's icons on a Cooldowns or Utility bar ticked Ignore range
-- (Squirt, 22 Dec 2026: per icon, Cptn's Strider Kick): never red while the
-- target is out of that spell's range (Bars.lua SpellState). The whole
-- bar's is a bar setting (ignoreRange). By name, true each.
function ns.RangeOff(key)
    return Choices("rangeOff", key)
end

-- Glow when ready (a CurseForge player's idea, 22 Dec 2026: Devouring Plague
-- glowing while missing for its whole 24 second cooldown after a resist): on
-- a Cooldowns or Utility bar, the icon glows while its spell is off cooldown;
-- on a Debuffs bar, Glow when missing shows only while the spell is ready.
-- The game's own answer, handed to the glow's visibility, in a fight too.
-- By name, true each.
function ns.GlowReady(key)
    return Choices("glowReady", key)
end

-- The spells ticked on the Announce page (Hail's idea, Squirt's yes 22 Dec
-- 2026; AnnouncePage.lua, BarExtras.lua): "used" and "ready again" in the
-- chats picked there. The account's, by name, true each (each class sees
-- only its own on the page). Not in shared strings: a profile someone
-- imports never starts talking in their chat. Nil-safe before login.
-- Where the sapped alert sits (Squirt, 23 Dec 2026: "can the box be
-- moved?"): its centre from the screen's, { x, y }, or nil for the spot it
-- starts in (BarExtras.lua). The account's.
function ns.SapSpot()
    local spot = db and db.sapSpot
    if type(spot) == "table" and type(spot.x) == "number" and type(spot.y) == "number" then return spot.x, spot.y end
    return nil
end

function ns.SetSapSpot(x, y)
    if not db then return end
    db.sapSpot = type(x) == "number" and type(y) == "number" and { x = x, y = y } or nil
end

-- Proc alerts (Squirt, 23 Dec 2026; ProcAlerts.lua): the procs ticked on its
-- page, by name, true each (the account's: each class sees only its own),
-- and where the alerts sit, from the middle of the screen.
function ns.ProcPicks()
    if not db then return {} end
    if type(db.procPicks) ~= "table" then db.procPicks = {} end
    for name, on in pairs(db.procPicks) do
        if type(name) ~= "string" or on ~= true then db.procPicks[name] = nil end
    end
    return db.procPicks
end

-- Each proc's own size (Each proc its own size), by name, within the Size limits.
function ns.ProcSizes()
    if not db then return {} end
    if type(db.procSizes) ~= "table" then db.procSizes = {} end
    local limits = ns.PROC_SIZE
    for name, size in pairs(db.procSizes) do
        if type(name) ~= "string" or type(size) ~= "number" or size < limits[1] or size > limits[2] then db.procSizes[name] = nil end
    end
    return db.procSizes
end

function ns.SetProcSize(name, size)
    if not (db and type(name) == "string") then return end
    ns.ProcSizes()[name] = type(size) == "number" and size or nil
end

-- Each proc's own spot (Place and size each proc on its own), by name: its
-- middle from the alerts' middle.
function ns.ProcPlaces()
    if not db then return {} end
    if type(db.procPlaces) ~= "table" then db.procPlaces = {} end
    for name, place in pairs(db.procPlaces) do
        if type(name) ~= "string" or type(place) ~= "table" or type(place.x) ~= "number" or type(place.y) ~= "number" then
            db.procPlaces[name] = nil
        end
    end
    return db.procPlaces
end

function ns.SetProcPlace(name, x, y)
    if not (db and type(name) == "string") then return end
    ns.ProcPlaces()[name] = type(x) == "number" and type(y) == "number" and { x = x, y = y } or nil
end

-- Where the small strip (the window made small, Unlock all) was last dragged:
-- its top left from the screen's bottom left (Squirt, 30 Dec 2026).
function ns.SmallSpot()
    local spot = db and db.smallSpot
    if type(spot) == "table" and type(spot.x) == "number" and type(spot.y) == "number" then return spot.x, spot.y end
    return nil
end

function ns.SetSmallSpot(x, y)
    if not db then return end
    db.smallSpot = type(x) == "number" and type(y) == "number" and { x = x, y = y } or nil
end

function ns.ProcSpot()
    local spot = db and db.procSpot
    if type(spot) == "table" and type(spot.x) == "number" and type(spot.y) == "number" then return spot.x, spot.y end
    return nil
end

function ns.SetProcSpot(x, y)
    if not db then return end
    db.procSpot = type(x) == "number" and type(y) == "number" and { x = x, y = y } or nil
end

-- The Skyriding bar (retail, Skyriding.lua): where it sits, its middle from
-- the screen's middle, and its abilities in your order (spell IDs; none
-- kept: every one you know, in your spellbook's order).
function ns.SkySpot()
    local spot = db and db.skyridingSpot
    if type(spot) == "table" and type(spot.x) == "number" and type(spot.y) == "number" then return spot.x, spot.y end
    return nil
end

function ns.SetSkySpot(x, y)
    if not db then return end
    db.skyridingSpot = type(x) == "number" and type(y) == "number" and { x = x, y = y } or nil
end

function ns.SkySpells()
    local kept = db and db.skyridingSpells
    if type(kept) ~= "table" then return nil end
    local out = {}
    for _, id in ipairs(kept) do
        if type(id) == "number" then out[#out + 1] = id end
    end
    return out
end

function ns.SetSkySpells(list)
    if not db then return end
    db.skyridingSpells = type(list) == "table" and list or nil
end

-- Totem cooldowns (retail, Totems.lua): the totems whose cooldowns show on
-- the Totems bar, in your order (spell IDs).
function ns.TotemCDs()
    local kept = db and db.totemCooldowns
    local out = {}
    for _, id in ipairs(type(kept) == "table" and kept or {}) do
        if type(id) == "number" then out[#out + 1] = id end
    end
    return out
end

function ns.SetTotemCDs(list)
    if not db then return end
    db.totemCooldowns = type(list) == "table" and #list > 0 and list or nil
end

-- Where each Shield arc look sits (ShieldArc.lua), from the middle of the
-- screen: its own spot, as the looks sit differently round their middles
-- (Squirt, 28 Dec 2026: the wings went where he'd put the orb).
function ns.ShieldSpot(look)
    local spots = db and db.shieldSpots
    local spot = type(spots) == "table" and spots[look]
    if type(spot) == "table" and type(spot.x) == "number" and type(spot.y) == "number" then return spot.x, spot.y end
    return nil
end

function ns.SetShieldSpot(look, x, y)
    if not db or type(look) ~= "string" then return end
    if type(db.shieldSpots) ~= "table" then db.shieldSpots = {} end
    db.shieldSpots[look] = type(x) == "number" and type(y) == "number" and { x = x, y = y } or nil
end

-- Spells added by name on the Announce page beyond your class's list
-- (Squirt, 23 Dec 2026): the account's, in the order added, each a name
-- once. Whether each is called out is ns.AnnounceSpells, as for the list's.
function ns.AnnounceCustom()
    if not db then return {} end
    local kept, seen = {}, {}
    for _, name in ipairs(type(db.announceCustom) == "table" and db.announceCustom or {}) do
        if type(name) == "string" and name ~= "" and not seen[name:lower()] then
            seen[name:lower()] = true
            kept[#kept + 1] = name
        end
    end
    db.announceCustom = kept
    return kept
end

function ns.AnnounceSpells()
    if not db then return {} end
    if type(db.announceSpells) ~= "table" then db.announceSpells = {} end
    for name, on in pairs(db.announceSpells) do
        if type(name) ~= "string" or on ~= true then db.announceSpells[name] = nil end
    end
    return db.announceSpells
end

-- Whether an entry on a bar is ticked under field (or, with no name, any
-- entry there), read without making a table for that bar: each Buffs bar
-- asks as it's laid out, and as your pet or zone changes.
function ns.Ticked(field, key, name)
    local sets = ns.ProfileLists()[field]
    local set = type(sets) == "table" and sets[key]
    if type(set) ~= "table" then return false end
    if name == nil then return next(set) ~= nil end
    return set[name] == true
end

-- This character's entries on a Buffs or Debuffs bar whose icons stay dark
-- while they're up until their Warn at time is left (Dim until Warn at, a
-- player's idea: Moonfire not ticking down all 12 seconds), by name, true each.
function ns.DimUntilWarn(key)
    return Choices("dimUntilWarn", key)
end

-- And how big their glows are (Glow size): a percent of the usual size, for
-- every Buffs bar at once. Set to the usual size (or anything that can't be
-- kept), none is kept.
function ns.GlowActiveSize()
    local value = ns.ProfileLists().glowActiveSize
    return GlowSizeValue(value) and value or ns.GLOW_ACTIVE_SIZE[3]
end

function ns.SetGlowActiveSize(percent)
    ns.ProfileLists().glowActiveSize = GlowSizeValue(percent) and percent or nil
end

-- This character's own looks by entry (settings per spell), made only when
-- one is set (make).
local function SpellLooks(make)
    local store = active and db and Profiles()[active] or scratch
    if type(store.spellLook) ~= "table" then
        if not make then return nil end
        store.spellLook = {}
    end
    return store.spellLook
end

-- Whether any entry has a look of its own: until one does, nothing more is
-- read for Blizzard's icons (Skin.lua).
function ns.HasSpellLooks()
    local looks = SpellLooks(false)
    return looks ~= nil and next(looks) ~= nil
end

-- An entry's own look ({ font, size }, either nil for the Look page's), or nil.
function ns.SpellLook(name)
    local looks = SpellLooks(false)
    local look = looks and type(name) == "string" and looks[name]
    return type(look) == "table" and look or nil
end

-- A joined icon's look: the first of its entries (in order) with one.
function ns.SpellLookFor(names)
    for _, name in ipairs(names or {}) do
        local look = ns.SpellLook(name)
        if look then return look end
    end
    return nil
end

-- Sets one field of an entry's look (one of LOOK_FIELDS; nil for the usual
-- again), only for an entry on one of your lists. A look left with none
-- goes. True when it changed.
local LOOK_FIELDS = { "font", "size", "reagents", "points", "less", "health", "healthAt", "interrupt", "mana",
    "missing", "classes", "noPvP", "healthOver", "manaOver", "stacks" }
local IS_LOOK_FIELD = {}
for _, field in ipairs(LOOK_FIELDS) do IS_LOOK_FIELD[field] = true end

function ns.SetSpellLook(name, field, value)
    if type(name) ~= "string" or not IS_LOOK_FIELD[field] then return false end
    if not InLists(ns.ProfileLists(), name) then return false end
    local was = ns.SpellLook(name) or {}
    local look = {}
    for _, key in ipairs(LOOK_FIELDS) do look[key] = was[key] end
    look[field] = value
    look = ns.CleanSpellLook(look)
    if value ~= nil and not (look and look[field] == value) then return false end -- not one kept
    local same = true
    for _, key in ipairs(LOOK_FIELDS) do
        if (look and look[key]) ~= was[key] then same = false end
    end
    if same then return false end
    local looks = SpellLooks(look ~= nil)
    if looks then
        looks[name] = look
        if next(looks) == nil then ns.ProfileLists().spellLook = nil end
    end
    return true
end

-- Warn at N seconds left (a player's idea: Siphon Life warning with 3
-- seconds left on the target, Demon Armor with 10 minutes left on you): an
-- aura bar's entry whose icon warns as its time runs low, set in the panel
-- its tray icon opens. Kept by bar and entry, in seconds, only once one is
-- set (profile.warnAt[key][name] = seconds), so a profile from before loads
-- unchanged.
ns.WARN_SECONDS = { 1, 3, 5, 10, 30, 60, 300, 600 } -- the choices offered (1s: a player's idea, a dot's last second)
ns.WARN_MAX = 3600

-- Whether a number of seconds can be kept: a whole number, 1 to an hour.
function ns.WarnValue(value)
    return type(value) == "number" and value == math.floor(value) and value >= 1 and value <= ns.WARN_MAX
end

local function Warns(make)
    local store = ns.ProfileLists()
    if type(store.warnAt) ~= "table" then
        if not make then return nil end
        store.warnAt = {}
    end
    return store.warnAt
end

-- An aura bar's warned entries (name -> seconds), to read: none kept gives
-- an empty table of its own.
function ns.WarnAt(key)
    local warns = Warns(false)
    local set = warns and warns[key]
    return type(set) == "table" and set or {}
end

-- Sets (or with nil, clears) an entry's warning on an aura bar. True when it
-- changed. Whether it's on that bar is the caller's (Bars.lua B:SetWarnAt).
function ns.SetWarnAt(key, name, seconds)
    if not (ns.AURA_BARS[key] and Present(ns.ProfileLists(), key)) or type(name) ~= "string"
        or (seconds ~= nil and not ns.WarnValue(seconds)) then
        return false
    end
    if ns.WarnAt(key)[name] == seconds then return false end
    local warns = Warns(seconds ~= nil)
    if not warns then return false end
    if type(warns[key]) ~= "table" then warns[key] = {} end
    warns[key][name] = seconds
    if next(warns[key]) == nil then warns[key] = nil end
    if next(warns) == nil then ns.ProfileLists().warnAt = nil end
    return true
end

-- Colour by time left (a player's idea: a dot's countdown green above 10
-- seconds, yellow from there, red under 5; set in each spell's own box, not
-- Icon details, Squirt's ask, 23 Nov 2026): an aura bar's entry whose
-- countdown changes colour at two times left, in three colours (Style.lua
-- S:WarnText), where Warn at is offered. Kept by bar and entry only once
-- ticked (profile.timeColours[key][name] = { first time, second time, first
-- colour, middle colour, last colour }: whole seconds, the first over the
-- second; each colour one of ns.TIME_COLOUR_KEYS or Custom's "#rrggbb"), so a
-- profile from before loads unchanged. The entry's own Warn at still wins.
ns.TIME_DEFAULT = { 10, 5, "green", "yellow", "red" } -- as it's ticked

-- A Colour by time left as kept, in a table of its own; nil for anything
-- else (times not whole seconds within ns.TIME_STEP with the first over the
-- second, a colour that isn't one of its own, or more than those five).
function ns.TimeColoursValue(value)
    if type(value) ~= "table" then return nil end
    local count, limits = 0, ns.TIME_STEP
    for _ in pairs(value) do count = count + 1 end
    local function Whole(n) return type(n) == "number" and n == math.floor(n) and n >= limits[1] and n <= limits[2] end
    if count ~= 5 or not (Whole(value[1]) and Whole(value[2]) and value[2] < value[1]) then return nil end
    for i = 3, 5 do
        if not ns.TimeColourKey(value[i]) then return nil end
    end
    return { value[1], value[2], value[3], value[4], value[5] }
end

local function TimeSets(make)
    local store = ns.ProfileLists()
    if type(store.timeColours) ~= "table" then
        if not make then return nil end
        store.timeColours = {}
    end
    return store.timeColours
end

-- An aura bar's entries coloured by time left (name -> their colours, as
-- kept), to read: none kept gives an empty table of its own.
function ns.TimeColours(key)
    local sets = TimeSets(false)
    local set = sets and sets[key]
    return type(set) == "table" and set or {}
end

-- Sets (its colours, kept in a table of its own) or with nil clears an
-- entry's Colour by time left on an aura bar. True when it changed. Whether
-- it's on that bar is the caller's (Bars.lua B:SetTimeColours).
function ns.SetTimeColours(key, name, colours)
    local kept = colours ~= nil and ns.TimeColoursValue(colours) or nil
    if not (ns.AURA_BARS[key] and Present(ns.ProfileLists(), key)) or type(name) ~= "string" or (colours ~= nil and not kept) then
        return false
    end
    local was = ns.TimeColours(key)[name]
    local same = was == nil and kept == nil
    if type(was) == "table" and kept then
        same = true
        for i = 1, 5 do same = same and was[i] == kept[i] end
    end
    if same then return false end
    local sets = TimeSets(kept ~= nil)
    if not sets then return false end
    if type(sets[key]) ~= "table" then sets[key] = {} end
    sets[key][name] = kept
    if next(sets[key]) == nil then sets[key] = nil end
    if next(sets) == nil then ns.ProfileLists().timeColours = nil end
    return true
end

-- Play a sound (a player's idea): an aura bar's entry
-- that plays one of the pulse's sounds the moment its buff or debuff lands,
-- picked in the panel its tray icon opens (the game plays it, Buffs.lua).
-- Kept by bar and entry, as the sound's key, only once one is ticked
-- (profile.auraSound[key][name] = "chime"), so a profile from before loads
-- unchanged. Sound when the buff ends (a player's idea: for a Paladin's
-- seal) is kept the same way in a table of its own (profile.endSound), so
-- either can be ticked without the other.
local function AuraSoundSets(field, make)
    local store = ns.ProfileLists()
    if type(store[field]) ~= "table" then
        if not make then return nil end
        store[field] = {}
    end
    return store[field]
end

local function SoundsOf(field, key)
    local sets = AuraSoundSets(field, false)
    local set = sets and sets[key]
    return type(set) == "table" and set or {}
end

local function SetSoundOf(field, key, name, sound)
    if not (ns.AURA_BARS[key] and Present(ns.ProfileLists(), key)) or type(name) ~= "string"
        or (sound ~= nil and not ns.AuraSoundValue(sound)) then
        return false
    end
    if SoundsOf(field, key)[name] == sound then return false end
    local sets = AuraSoundSets(field, sound ~= nil)
    if not sets then return false end
    if type(sets[key]) ~= "table" then sets[key] = {} end
    sets[key][name] = sound
    if next(sets[key]) == nil then sets[key] = nil end
    if next(sets) == nil then ns.ProfileLists()[field] = nil end
    return true
end

-- An aura bar's entries that play a sound (name -> sound key), to read:
-- none kept gives an empty table of its own.
function ns.AuraSounds(key) return SoundsOf("auraSound", key) end

-- Sets (or with nil, clears) an entry's sound on an aura bar. True when it
-- changed. Whether it can play one is the caller's (Bars.lua B:SetAuraSound).
function ns.SetAuraSound(key, name, sound) return SetSoundOf("auraSound", key, name, sound) end

-- Sound when the buff ends: the same, for the sound as its aura goes
-- (Bars.lua B:SetEndSound).
function ns.EndSounds(key) return SoundsOf("endSound", key) end
function ns.SetEndSound(key, name, sound) return SetSoundOf("endSound", key, name, sound) end

-- The IDs the game gave for the sounds registered now (Buffs.lua F:ApplySounds),
-- kept so the next load can let go of any the game still holds after a reload.
function ns.SaveAuraSounds(ids)
    if not db then return end
    db.auraSoundIDs = type(ids) == "table" and #ids > 0 and ids or nil
end

-- An entry gone from a list: its look goes too once no list of yours has it
-- (a form's included), so putting it back starts afresh, as after a reload.
function ns.ForgetSpellLook(name)
    local looks = SpellLooks(false)
    if not (looks and type(name) == "string" and looks[name] ~= nil) or InLists(ns.ProfileLists(), name) then return end
    looks[name] = nil
    if next(looks) == nil then ns.ProfileLists().spellLook = nil end
end

-- An icon's own size (settings per spell; a player's idea: more control
-- over each icon's size), set in the panel its tray icon opens: a percent of
-- its bar's icon size, kept by bar and entry in the profile
-- (profile.iconSize[bar][name]), only once one is set.
function ns.OwnSize(key, name)
    local sizes = ns.ProfileLists().iconSize
    local set = type(sizes) == "table" and sizes[key]
    local percent = type(set) == "table" and type(name) == "string" and set[name]
    return ns.SizeValue(percent) and percent or nil
end

-- Sets it, or with nil the bar's size again: only for an entry on one of
-- that bar's lists, on a bar you have. True when it changed.
function ns.SetOwnSize(key, name, percent)
    local store = ns.ProfileLists()
    if type(name) ~= "string" or not Present(store, key) or (percent ~= nil and not ns.SizeValue(percent)) then return false end
    if percent ~= nil and not OnBarLists(store, key, name) then return false end
    if ns.OwnSize(key, name) == percent then return false end
    local sizes = type(store.iconSize) == "table" and store.iconSize or {}
    local set = type(sizes[key]) == "table" and sizes[key] or {}
    set[name] = percent
    sizes[key] = next(set) ~= nil and set or nil
    store.iconSize = next(sizes) ~= nil and sizes or nil
    return true
end

-- An entry gone from a bar: its size there goes too, once none of that
-- bar's lists has it (a form's included).
function ns.ForgetOwnSize(key, name)
    if ns.OwnSize(key, name) and not OnBarLists(ns.ProfileLists(), key, name) then ns.SetOwnSize(key, name, nil) end
end

-- The size an entry's icon shows at on a bar whose icons are size across:
-- its own share of that, never under the smallest a bar can have.
function ns.IconSizeFor(key, name, size)
    local percent = ns.OwnSize(key, name)
    if not percent then return size end
    return math.max(ns.BAR_LIMITS.size[1], math.floor(size * percent / 100 + .5))
end

-- Show the trap I last laid (Squirt, 15 Nov 2026, in the Hunter preset
-- review): a trap's entry on a Cooldowns or Utility bar (an extra one too)
-- whose icon shows whichever trap you laid last (Bars.lua), ticked in the
-- panel its tray icon opens. Kept by bar and entry in the profile
-- (profile.lastTrap[bar][name] = true), only once one is ticked, so a
-- profile from before loads unchanged. Shared strings carry it (r,
-- ProfileShare.lua), so a preset made with it ticked swaps traps for
-- whoever imports it (Squirt: "thatll need to be enabled for the traps to
-- swap").
function ns.LastTrap(key, name)
    local sets = ns.ProfileLists().lastTrap
    local set = type(sets) == "table" and sets[key]
    return type(set) == "table" and type(name) == "string" and set[name] == true
end

-- Ticks it, or with false unticks it: only for an entry on one of a
-- Cooldowns or Utility bar's lists, on a bar you have. True when it changed.
function ns.SetLastTrap(key, name, on)
    local store = ns.ProfileLists()
    if type(name) ~= "string" or ns.AURA_BARS[key] or not Present(store, key) then return false end
    if on and not OnBarLists(store, key, name) then return false end
    if ns.LastTrap(key, name) == (on and true or false) then return false end
    local sets = type(store.lastTrap) == "table" and store.lastTrap or {}
    local set = type(sets[key]) == "table" and sets[key] or {}
    set[name] = on and true or nil
    sets[key] = next(set) ~= nil and set or nil
    store.lastTrap = next(sets) ~= nil and sets or nil
    return true
end

-- An entry gone from a bar: its tick there goes too, once none of that
-- bar's lists has it.
function ns.ForgetLastTrap(key, name)
    if ns.LastTrap(key, name) and not OnBarLists(ns.ProfileLists(), key, name) then ns.SetLastTrap(key, name, false) end
end

-- Cooldown only (Squirt, 25 Nov 2026: he put Stormstrike on a Cooldowns bar
-- showing buff and debuff times and its icon showed the 12 seconds of its
-- debuff, not its 8 second cooldown): a spell's entry on a Cooldowns or
-- Utility bar (an extra one too) whose icon shows its cooldown and never a
-- time laid over it (its buff's or debuff's, or its totem's with Totem
-- time), while the rest of that bar shows theirs (IconAuras.lua). Ticked in
-- the panel its tray icon opens. Kept by bar and
-- entry in the profile (profile.cooldownOnly[bar][name] = true), only once
-- one is ticked, so a profile from before loads unchanged. Shared strings
-- carry it (C, ProfileShare.lua), so a preset's icons show what its
-- screenshots do.
function ns.CooldownOnly(key, name)
    local sets = ns.ProfileLists().cooldownOnly
    local set = type(sets) == "table" and sets[key]
    return type(set) == "table" and type(name) == "string" and set[name] == true
end

-- Ticks it, or with false unticks it: only for an entry on one of a
-- Cooldowns or Utility bar's lists, on a bar you have. True when it changed.
function ns.SetCooldownOnly(key, name, on)
    local store = ns.ProfileLists()
    if type(name) ~= "string" or ns.AURA_BARS[key] or not Present(store, key) then return false end
    if on and not OnBarLists(store, key, name) then return false end
    if ns.CooldownOnly(key, name) == (on and true or false) then return false end
    local sets = type(store.cooldownOnly) == "table" and store.cooldownOnly or {}
    local set = type(sets[key]) == "table" and sets[key] or {}
    set[name] = on and true or nil
    sets[key] = next(set) ~= nil and set or nil
    store.cooldownOnly = next(sets) ~= nil and sets or nil
    return true
end

-- An entry gone from a bar: its tick there goes too, once none of that
-- bar's lists has it.
function ns.ForgetCooldownOnly(key, name)
    if ns.CooldownOnly(key, name) and not OnBarLists(ns.ProfileLists(), key, name) then ns.SetCooldownOnly(key, name, false) end
end

-- And its talent rule, once none of the bar's lists has it.
function ns.ForgetTalentRule(key, name)
    if ns.TalentRules(key)[name] ~= nil and not OnBarLists(ns.ProfileLists(), key, name) then ns.SetTalentRule(key, name, nil) end
end

-- Extra bars ---------------------------------------------------------------------
-- Another bar of a kind (Cooldowns 2 and 3, Utility 2 and 3, Buffs 2 and 3,
-- Debuffs 2 and 3), a copy of it in everything but Swap with my form (an
-- extra Debuffs bar has that too, its own lists for each form): added
-- by its kind's + Add a bar line in the window's list (Window.lua), two of
-- each kind and four in all, kept in the profile
-- beside its list (profile.extraBars[bar] = true), so switching profiles
-- brings it or takes it away. Its settings and place are every character's,
-- as the four bars' are. Never changed in a fight. One removed leaves a gap
-- (Cooldowns 3 with no Cooldowns 2): the next one added fills it.
local present = { cd = true, util = true, buff = true, debuff = true } -- the bars you have now

-- ns.BAR_KEYS (and ns.HasBar) as the profile you're on has them, kept in
-- place: after it loads or switches, and as a bar is added or removed.
function ns.SyncBarKeys()
    local keys = ProfileBars(ns.ProfileLists())
    for i = #ns.BAR_KEYS, 1, -1 do ns.BAR_KEYS[i] = nil end
    present = {}
    for i, key in ipairs(keys) do
        ns.BAR_KEYS[i], present[key] = key, true
    end
    -- An extra Buffs bar watching your pet is named Pet Buffs (the second
    -- such, Pet Buffs 2); back to Buffs 2 or 3 once it watches you again.
    local pets = 0
    for i, key in ipairs(ns.EXTRAS_OF.buff) do
        if ns.PetBar(key) then
            pets = pets + 1
            ns.BAR_NAMES[key] = pets == 1 and "Pet Buffs" or "Pet Buffs " .. pets
        else
            ns.BAR_NAMES[key] = ns.BAR_NAMES.buff .. " " .. (i + 1)
        end
    end
end

function ns.HasBar(key)
    return present[key] == true
end

-- Pet Buffs (a player's ask, 4 Dec 2026: Bestial Wrath and Frenzy on a BM
-- hunter's pet): an extra Buffs bar (Buffs 2 or 3) can watch your pet's
-- buffs instead of yours, set on its page and kept in the profile
-- (profile.petBars[bar] = true). Its game container watches "pet" (Buffs.lua),
-- and it's gone while no pet is out (Bars.lua B:Away).
function ns.PetBar(key)
    if not (present[key] and ns.BAR_KIND[key] == "buff" and not ns.EXTRAS_OF[key]) then return false end
    local store = ns.ProfileLists()
    return type(store) == "table" and type(store.petBars) == "table" and store.petBars[key] == true
end

-- The unit an aura bar watches: its kind's (you for Buffs, your target for
-- Debuffs), your pet for a Pet Buffs bar, or your focus for a Debuffs bar
-- set to Watch: Focus. Nil for a cooldown bar.
function ns.AuraUnit(key)
    local aura = ns.AURA_BARS[key]
    if not aura then return nil end
    if ns.BAR_KIND[key] == "debuff" then
        local saved = db and type(db.bars) == "table" and db.bars[key]
        if type(saved) == "table" and rawget(saved, "watch") == "focus" then return "focus" end
        return aura.unit
    end
    return ns.PetBar(key) and "pet" or aura.unit
end

-- Sets an extra Buffs bar to watch your pet (on) or you: true, or false and
-- why not. Out of a fight only (its game container changes unit).
function ns.SetPetBar(key, on)
    if not (present[key] and ns.BAR_KIND[key] == "buff" and not ns.EXTRAS_OF[key]) then
        return false, "Only Buffs 2 or Buffs 3 can watch your pet."
    end
    if InCombatLockdown() then return false, "Finish combat first." end
    if not active then return false, "Your profile hasn't loaded yet." end
    local store = ns.ProfileLists()
    store.petBars = type(store.petBars) == "table" and store.petBars or {}
    store.petBars[key] = on and true or nil
    if next(store.petBars) == nil then store.petBars = nil end
    ns.SyncBarKeys()
    return true
end

-- Whether another of a kind's extra bars can be added now: true and the key
-- of its first one you haven't got, or false and why not.
function ns.CanAddBar(kind)
    local extras = ns.EXTRAS_OF[kind]
    if not extras then return false, "There's no such bar." end
    local key
    for _, extra in ipairs(extras) do
        if not key and not present[extra] then key = extra end
    end
    if not key then
        return false, ns.BAR_NAMES[extras[1]] .. " and " .. ns.BAR_NAMES[extras[2]] .. " are there already: two extra bars of"
            .. " a kind at most."
    end
    if #ns.BAR_KEYS - #ns.BASE_BAR_KEYS >= ns.EXTRA_MAX then
        return false, "You have " .. ns.EXTRA_MAX .. " extra bars already: remove one on its page first."
    end
    if InCombatLockdown() then return false, "Finish combat first." end
    if not active then return false, "Your profile hasn't loaded yet." end
    return true, key
end

-- Adds it to the profile you're on, empty: true and its key, or false and
-- why not. Bars.lua B:AddBar makes it.
function ns.AddBar(kind)
    local ok, key = ns.CanAddBar(kind)
    if not ok then return false, key end
    local store = ns.ProfileLists()
    store.extraBars = type(store.extraBars) == "table" and store.extraBars or {}
    store.extraBars[key] = true
    store[key] = {}
    -- The first time, it starts with its kind's icon size, spacing and icons
    -- across, so it lines up with that bar (not 20 across, stretching a
    -- display matched to your rows). Its own settings after that are kept.
    local first = not (type(db.bars) == "table" and type(db.bars[key]) == "table" and rawget(db.bars[key], "perRow") ~= nil)
    ns.SyncBarKeys()
    if first then
        local from, to = ns.BarData(kind), ns.BarData(key)
        if from and to then
            to.size, to.heightPct, to.spacing, to.perRow = from.size, from.heightPct, from.spacing, from.perRow
        end
    end
    -- Every time, new or coming back (Squirt, 6 Dec: a re-added Cooldowns 2
    -- went back to its old spot at the bottom), its row goes under its kind.
    ns.SettleNewBar(key)
    return true, key
end

-- A new extra bar's row (Squirt, 6 Dec 2026: a new Cooldowns 2 landed at the
-- bottom of the stack, under empty bars, far from Cooldowns): each time
-- it's added, it goes right after the last bar of its kind in your layout
-- (Cooldowns 2 after Cooldowns, Cooldowns 3 after Cooldowns 2), above or
-- below the display as that one is, and after the bar sharing its row, so a
-- pair stays a pair. With its kind beside the display, it's the first row
-- under it. Added again later, it goes there again too.
-- Out of a fight only, as adding a bar is (ns.CanAddBar).
function ns.SettleNewBar(key)
    local layout, kind = ns.LayoutData(), ns.BAR_KIND[key]
    if not (layout and kind and kind ~= key) then return end
    local kin = { [kind] = true }
    -- Only those before it in number, so a Cooldowns 2 added back goes
    -- between Cooldowns and Cooldowns 3, not under Cooldowns 3.
    for _, extra in ipairs(ns.EXTRAS_OF[kind] or {}) do
        if extra == key then break end
        if present[extra] then kin[extra] = true end
    end
    -- Out of where ns.LayoutData put it (the end of the rows under the display).
    for _, place in ipairs({ "above", "below" }) do
        local list = layout[place]
        for i = #list, 1, -1 do
            if list[i] == key then table.remove(list, i) end
        end
    end
    if layout.left == key then layout.left = nil end
    if layout.right == key then layout.right = nil end
    layout.beside[key] = nil
    -- The last of its kind, top to bottom: the rows above, beside, then below.
    local place, at
    for _, where in ipairs({ "above", "below" }) do
        for i, other in ipairs(layout[where]) do
            if kin[other] then place, at = where, i end
        end
        if where == "above" and (kin[layout.left] or kin[layout.right]) then place, at = "below", 0 end
    end
    if not place then
        layout.below[#layout.below + 1] = key
        return
    end
    local list = layout[place]
    -- (Past the bar sharing that row.)
    while list[at + 1] ~= nil and layout.beside[list[at + 1]] do at = at + 1 end
    table.insert(list, at + 1, key)
end

-- Removes an extra bar from the profile you're on, with its list and its
-- entries' choices there (joins, picks, glow, ticks, only when missing,
-- Warn at and Dim until Warn at, Play a sound, icon sizes, Show the trap I last laid); a
-- look goes once no list of yours has its entry.
-- Its settings stay, for when one is added again (its row goes back under
-- its kind: ns.SettleNewBar). True, or false
-- and why not. Bars.lua B:RemoveBar empties its frame.
function ns.RemoveBar(key)
    if not ns.BAR_NAMES[key] or ns.EXTRAS_OF[key] then return false, "Only an extra bar can be removed." end
    if not present[key] then return false, ns.BAR_NAMES[key] .. " isn't there." end
    if InCombatLockdown() then return false, "Finish combat first." end
    if not active then return false, "Your profile hasn't loaded yet." end
    local store = ns.ProfileLists()
    local names = {}
    for name in pairs(BarNames(store, key)) do names[#names + 1] = name end
    local extras = type(store.extraBars) == "table" and store.extraBars or {}
    extras[key] = nil
    store.extraBars = next(extras) ~= nil and extras or nil
    store[key] = nil
    -- (Added again later, it watches you until set to your pet.)
    if type(store.petBars) == "table" then
        store.petBars[key] = nil
        if next(store.petBars) == nil then store.petBars = nil end
    end
    -- An extra Debuffs bar's own lists for each form, and its Swap with my form.
    for _, lists in pairs(type(store.forms) == "table" and store.forms or {}) do
        if type(lists) == "table" then lists[key] = nil end
    end
    if type(store.swapForm) == "table" then
        store.swapForm[key] = nil
        if next(store.swapForm) == nil then store.swapForm = nil end
    end
    for _, field in ipairs({ "joins", "missingPicks", "glowMissing", "countTicks", "onlyWhenMissing", "glowActive", "handOthers", "warnAt",
        "iconSize", "dimUntilWarn", "lastTrap", "auraSound", "endSound", "hideWithPet", "onlyInInstances", "timeColours", "cooldownOnly",
        "mineOnly", "castGlow", "talentRule", "everyCopy", "rangeOff", "glowReady", "hideInBattlegrounds" }) do
        local sets = store[field]
        if type(sets) == "table" then sets[key] = nil end
    end
    for _, field in ipairs({ "warnAt", "iconSize", "lastTrap", "auraSound", "endSound", "timeColours", "cooldownOnly", "castGlow",
        "talentRule" }) do
        if type(store[field]) == "table" and next(store[field]) == nil then store[field] = nil end
    end
    for _, name in ipairs(names) do ns.ForgetSpellLook(name) end
    ns.SyncBarKeys()
    return true
end

local function PlayerGUID()
    local guid = UnitGUID and UnitGUID("player")
    return type(guid) == "string" and guid ~= "" and guid or nil
end

local UNKNOWN = UNKNOWNOBJECT or "Unknown"

-- Text cut to at most max bytes, never through the middle of a letter, and
-- without a space left at the end.
local function Cut(text, max)
    if #text <= max then return text end
    local cut = max
    -- A byte from 128 to 191 carries on the letter before it.
    while cut > 0 and (text:byte(cut + 1) or 0) >= 128 and (text:byte(cut + 1) or 0) < 192 do cut = cut - 1 end
    return (text:sub(1, cut):gsub("%s+$", ""))
end

-- "Name Surname (Class) - Realm", cut to fit a profile name: Forever gives
-- the surname apart, and it tells two characters of one first name apart. On
-- a character's very first login the game may not know its name yet: nil
-- then, unless a name is needed now anyway.
local function OwnName(anyway)
    local name, surname
    if UnitName then name, surname = UnitName("player") end
    if type(name) ~= "string" or name == "" or name == UNKNOWN then
        if not anyway then return nil end
        name = UNKNOWN
    elseif not (issecretvalue and issecretvalue(surname)) and type(surname) == "string" and surname ~= "" then
        name = name .. " " .. surname
    end
    local class = UnitClass and UnitClass("player") or UNKNOWN
    local realm = GetRealmName and GetRealmName() or ""
    if realm == "" then return Cut(("%s (%s)"):format(name, class), ns.PROFILE_MAX) end
    return Cut(("%s (%s) - %s"):format(name, class, realm), ns.PROFILE_MAX)
end

-- The name itself if it's free, otherwise with a number after it, cut
-- shorter where needed so it still fits.
local function FreeName(name)
    local profiles, candidate, n = Profiles(), name, 1
    while profiles[candidate] do
        n = n + 1
        local suffix = " " .. n
        candidate = Cut(name, ns.PROFILE_MAX - #suffix) .. suffix
    end
    return candidate
end

-- Positions per profile and Bar options per profile (below): defined after
-- the copy helpers they use.
local SavePlace, LoadPlace, PlaceForCopy, PlaceAtLogin
local SaveOptions, LoadOptions, OptionsForCopy, OptionsAtLogin

-- Works out this character's profile, making its own on its first login
-- (or using the one chosen for every character). The first character to log
-- in after profiles arrived keeps the lists that were saved before them. A
-- new profile waits until the game knows the character's name, at login at
-- the latest ("final").
function ns.ResolveProfile(final)
    if active then return true end
    local guid = db and PlayerGUID()
    if not guid then return false end
    local profiles, chars = Profiles(), Chars()
    local name = chars[guid]
    if not profiles[name] and Everyone() then
        name = Everyone()
        chars[guid] = name
    elseif not profiles[name] then
        local own = OwnName(final)
        if not own then return false end
        local legacy = next(profiles) == nil
        name = FreeName(own)
        local profile = {}
        for _, key in ipairs(ns.BASE_BAR_KEYS) do
            local bar = type(db.bars) == "table" and db.bars[key]
            local old = legacy and type(bar) == "table" and rawget(bar, "spells")
            profile[key] = type(old) == "table" and old or {}
        end
        profiles[name] = profile
        chars[guid] = name
    end
    if type(db.bars) == "table" then
        for _, bar in pairs(db.bars) do
            if type(bar) == "table" then rawset(bar, "spells", nil) end
        end
    end
    Lists(profiles[name])
    -- The Cooldown pulse's test builds kept its ticks for every character:
    -- the first profile to load takes them.
    for field, keep in pairs(PULSE_LISTS) do
        if type(db[field]) == "table" then
            for key, value in pairs(db[field]) do
                if type(key) == "string" and key ~= "" and value == keep then profiles[name][field][key] = value end
            end
        end
        db[field] = nil
    end
    active = name
    -- Its extra bars, if it has any.
    ns.SyncBarKeys()
    PlaceAtLogin()
    OptionsAtLogin()
    -- Other settings per profile: this character's profile brings its own
    -- (another character's may still be on screen). Usually before anything
    -- is made; when the character wasn't known until login, the bars and
    -- restyled Blizzard bars were already drawn with the other character's
    -- settings, so login redraws them (ns.loginSwap; Topo, Discord, 23 Dec:
    -- the texture went back to Glass on every alt).
    if db.otherPerProfile == true and db.otherOwner ~= active then ns.loginSwap = ns.OtherSwap(active) or nil end
    -- Proc alerts per character: this character's own.
    if db.procPerProfile == true and db.procOwner ~= active and ns.ProcSwap(active) and ns.ProcAlerts then
        ns.ProcAlerts:Apply()
    end
    return true
end

function ns.ProfileName()
    return active
end

function ns.ProfileNames()
    local names = {}
    if not db then return names end
    for name in pairs(Profiles()) do names[#names + 1] = name end
    table.sort(names, function(a, b)
        if a:lower() ~= b:lower() then return a:lower() < b:lower() end
        return a < b
    end)
    return names
end

-- How many characters use a profile.
function ns.ProfileUsers(name)
    local count = 0
    for _, used in pairs(db and Chars() or {}) do
        if used == name then count = count + 1 end
    end
    return count
end

local function Blocked()
    if InCombatLockdown() then return "Profiles can't change in combat." end
    if not active then return "Your profile hasn't loaded yet." end
end

local function CleanName(text)
    local name = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
    if name == "" then return nil, "Type a profile name first." end
    if #name > ns.PROFILE_MAX then return nil, "Profile names can be up to " .. ns.PROFILE_MAX .. " characters." end
    if name:find("[%c|]") then return nil, "Profile names can't use the | character." end
    return name
end

-- Every switch clears what the talents last said (Talents, below), so the
-- menu never shows a note about a profile you've since left; a switch the
-- talents make says it again after. With Positions per profile on, the
-- profile you leave keeps where your bars are and how big, and the one you
-- switch to brings its own. Bar options per profile the same, for the rest
-- of each bar's options.
local function Switch(name)
    if db.placePerProfile == true then
        SavePlace()
        if LoadPlace(name) and ns.Layout then ns.Layout.undo, ns.Layout.moved = nil, nil end
    end
    if db.barOptionsPerProfile == true then
        SaveOptions()
        LoadOptions(name)
    end
    local other = ns.OtherSwap(name)
    local procs = ns.ProcSwap(name) -- (Proc alerts per character)
    Chars()[PlayerGUID()] = name
    active = name
    ns.talentNote = nil
    -- Its extra bars come, and another profile's go.
    ns.SyncBarKeys()
    if ns.Bars and ns.Bars.started then ns.Bars:Changed() end
    if ns.Pulse and ns.Pulse.started then ns.Pulse:Apply() end
    -- The new profile's own looks for its spells on Blizzard's icons.
    if ns.Skin and ns.Skin.started then ns.Skin:ApplySpellLooks() end
    -- Other settings per profile: everything else it brought in.
    if other then ns.OtherApplied() end
    if (procs or other) and ns.ProcAlerts then
        ns.ProcAlerts:Apply()
        if ns.RefreshProcPage then ns.RefreshProcPage() end
    end
end

-- Role links, and talent trees linked to a profile, follow a profile
-- renamed (to its new name) and let go of one deleted (to nil: the tree
-- goes back to its role), for every class.
local function Relink(from, to)
    for _, field in ipairs({ "roles", "treeProfiles" }) do
        for _, links in pairs(type(db[field]) == "table" and db[field] or {}) do
            for key, name in pairs(type(links) == "table" and links or {}) do
                if name == from then links[key] = to end
            end
        end
    end
end

function ns.UseProfile(name)
    local why = Blocked()
    if why then return false, why end
    if not Profiles()[name] then return false, ('No profile is called "%s".'):format(tostring(name)) end
    if name == active then return true, "You're already using " .. name .. "." end
    Switch(name)
    return true, "Now using " .. name .. "."
end

-- A profile's form lists (Swap with my form), copied: each form's, each
-- bar's in it, sharing nothing with them. Nil for none.
local function CopyForms(forms)
    if type(forms) ~= "table" then return nil end
    local copy = {}
    for form, lists in pairs(forms) do
        if type(lists) == "table" then
            copy[form] = {}
            for key, list in pairs(lists) do
                if type(list) == "table" then
                    local own = {}
                    for i, spell in ipairs(list) do own[i] = spell end
                    copy[form][key] = own
                end
            end
        end
    end
    return copy
end

-- A copy of a profile's lists: its bars' (each form's too, and which bars
-- swap with your form), their joins and the Cooldown pulse's ticks, sharing
-- nothing with it.
local function Duplicate(from)
    local profile = { joins = {}, forms = CopyForms(from.forms) }
    if type(from.swapForm) == "table" then
        profile.swapForm = {}
        for key, on in pairs(from.swapForm) do profile.swapForm[key] = on end
    end
    -- Its extra bars too, each with its list, and which watch your pet.
    if type(from.extraBars) == "table" then
        profile.extraBars = {}
        for key, on in pairs(from.extraBars) do profile.extraBars[key] = on end
    end
    if type(from.petBars) == "table" then
        profile.petBars = {}
        for key, on in pairs(from.petBars) do profile.petBars[key] = on end
    end
    for _, key in ipairs(ProfileBars(from)) do
        local list = {}
        for i, spell in ipairs(type(from[key]) == "table" and from[key] or {}) do list[i] = spell end
        profile[key] = list
    end
    for key, joins in pairs(type(from.joins) == "table" and from.joins or {}) do
        profile.joins[key] = {}
        for name in pairs(joins) do profile.joins[key][name] = true end
    end
    -- And which entry each joined icon shows, faded, while none is up, which
    -- buffs glow while they're missing, which entries count their ticks,
    -- which buffs show only while they're missing and which glow while up,
    -- which entries stay dim until their Warn at time, and which buffs go
    -- while your pet is out or show only in instances, and which buffs' sounds
    -- are Mine only, and which show every copy, and which ignore range.
    for _, field in ipairs({ "missingPicks", "glowMissing", "countTicks", "onlyWhenMissing", "glowActive", "handOthers",
        "dimUntilWarn", "hideWithPet", "onlyInInstances", "mineOnly", "everyCopy", "rangeOff", "glowReady", "hideInBattlegrounds" }) do
        profile[field] = {}
        for key, set in pairs(type(from[field]) == "table" and from[field] or {}) do
            profile[field][key] = {}
            for name in pairs(type(set) == "table" and set or {}) do profile[field][key][name] = true end
        end
    end
    for field in pairs(PULSE_LISTS) do
        profile[field] = {}
        for key, value in pairs(type(from[field]) == "table" and from[field] or {}) do profile[field][key] = value end
    end
    -- And each entry's own look (settings per spell).
    if type(from.spellLook) == "table" then
        profile.spellLook = {}
        for name, look in pairs(from.spellLook) do profile.spellLook[name] = ns.CleanSpellLook(look) end
    end
    -- And how big its buffs' glows while they're up are (Glow size).
    profile.glowActiveSize = GlowSizeValue(from.glowActiveSize) and from.glowActiveSize or nil
    -- And each warned entry's seconds (Warn at N seconds left), each icon's
    -- own size, each trap ticked Show the trap I last laid, each entry's
    -- sound (Play a sound, Sound when the buff ends) and each icon ticked
    -- Cooldown only (Lists checks them), each buff's Glow my action bars,
    -- and each entry's talent rule.
    for _, field in ipairs({ "warnAt", "iconSize", "lastTrap", "auraSound", "endSound", "cooldownOnly", "castGlow", "talentRule" }) do
        if type(from[field]) == "table" then
            profile[field] = {}
            for key, set in pairs(from[field]) do
                if type(set) == "table" then
                    profile[field][key] = {}
                    for name, value in pairs(set) do profile[field][key][name] = value end
                end
            end
        end
    end
    -- And each entry's Colour by time left, each in a table of its own.
    if type(from.timeColours) == "table" then
        profile.timeColours = {}
        for key, set in pairs(from.timeColours) do
            if type(set) == "table" then
                profile.timeColours[key] = {}
                for name, colours in pairs(set) do profile.timeColours[key][name] = ns.TimeColoursValue(colours) end
            end
        end
    end
    profile.place = PlaceForCopy(from)
    profile.barOptions = OptionsForCopy(from)
    profile.otherSettings = ns.OtherForCopy(from)
    profile.procSettings = ns.ProcForCopy(from)
    return profile
end

local function Create(text, copy)
    local why = Blocked()
    if why then return false, why end
    local name, problem = CleanName(text)
    if not name then return false, problem end
    if Profiles()[name] then return false, name .. " already exists." end
    Profiles()[name] = copy and Duplicate(Profiles()[active]) or Lists({})
    Switch(name)
    return true, (copy and "Copied your lists to " or "Made ") .. name .. ", and switched to it."
end

-- A new, empty profile.
function ns.NewProfile(text)
    return Create(text, false)
end

-- A new profile starting with this character's lists.
function ns.CopyProfile(text)
    return Create(text, true)
end

-- The profile chosen for every character, if any.
function ns.EveryoneProfile()
    return db and Everyone()
end

-- This character's profile for every character, and for any made later.
-- Each one only shows its own class's spells from it.
function ns.UseOnAll()
    local why = Blocked()
    if why then return false, why end
    local chars = Chars()
    for guid in pairs(chars) do chars[guid] = active end
    db.everyone = active
    return true, "All your characters use " .. active .. " now, and new ones will too."
end

-- Whether every character known uses this profile, as chosen for them all.
function ns.OnAll(name)
    if name == nil or name ~= ns.EveryoneProfile() then return false end
    for _, used in pairs(Chars()) do
        if used ~= name then return false end
    end
    return true
end

-- Gives this character's profile a new name, for every character using it.
local function Rename(name)
    local profiles, chars = Profiles(), Chars()
    profiles[name], profiles[active] = profiles[active], nil
    for guid, used in pairs(chars) do
        if used == active then chars[guid] = name end
    end
    if db.everyone == active then db.everyone = name end
    Relink(active, name)
    if db.placeOwner == active then db.placeOwner = name end
    if db.optionsOwner == active then db.optionsOwner = name end
    if db.otherOwner == active then db.otherOwner = name end
    active = name
    ns.talentNote = nil -- it may name the old name
end

function ns.RenameProfile(text)
    local why = Blocked()
    if why then return false, why end
    local name, problem = CleanName(text)
    if not name then return false, problem end
    if name == active then return true, "That's already its name." end
    if Profiles()[name] then return false, name .. " already exists." end
    Rename(name)
    return true, "Renamed to " .. name .. "."
end

-- A profile made before the game knew the character's name ("Unknown
-- (Paladin)") takes the name, while it's still that character's alone.
function ns.NameUnknownProfile()
    local own = OwnName()
    if not (active and own) or active == own or Profiles()[own] then return false end
    local prefix = UNKNOWN .. " ("
    if active:sub(1, #prefix) ~= prefix or ns.ProfileUsers(active) ~= 1 then return false end
    Rename(own)
    return true
end

-- Whether a profile can be deleted now: true, its name and how many other
-- characters use it, or false and why. The exact name is looked up first, so
-- a profile named before names were kept short can still go.
function ns.CanDeleteProfile(text)
    local why = Blocked()
    if why then return false, why end
    local name = type(text) == "string" and Profiles()[text] and text
    if not name then
        local problem
        name, problem = CleanName(text)
        if not name then return false, problem end
        if not Profiles()[name] then return false, ('No profile is called "%s".'):format(name) end
    end
    local me, others = PlayerGUID(), 0
    for guid, used in pairs(Chars()) do
        if used == name and guid ~= me then others = others + 1 end
    end
    return true, name, others
end

-- Deletes the named profile. Other characters that used it, even ones since
-- deleted, are let go of: at their next login they get a profile as a new
-- character would. Deleting your own leaves you on a new, empty profile of
-- your own.
function ns.DeleteProfile(text)
    local ok, name = ns.CanDeleteProfile(text)
    if not ok then return false, name end
    local profiles, chars = Profiles(), Chars()
    profiles[name] = nil
    for guid, used in pairs(chars) do
        if used == name then chars[guid] = nil end
    end
    if db.everyone == name then db.everyone = nil end
    Relink(name, nil)
    -- The spots on screen are that profile's: they stay, for whichever
    -- profile you're on next (nothing saves them back into the deleted one).
    -- Its bar options the same.
    if db.placeOwner == name then db.placeOwner = nil end
    if db.optionsOwner == name then db.optionsOwner = nil end
    if db.otherOwner == name then db.otherOwner = nil end
    if name == active then
        local fresh = FreeName(OwnName(true))
        profiles[fresh] = Lists({})
        Switch(fresh)
        return true, "Deleted " .. name .. ". You're now on " .. fresh .. "."
    end
    ns.PruneCustom()
    return true, "Deleted " .. name .. "."
end

-- A copy of a list, or of a table one level deep; empty for anything else.
local function CopyList(list)
    local copy = {}
    for i, value in ipairs(type(list) == "table" and list or {}) do copy[i] = value end
    return copy
end

local function CopyTable(from)
    local copy = {}
    for key, value in pairs(type(from) == "table" and from or {}) do
        copy[key] = type(value) == "table" and CopyList(value) or value
    end
    return copy
end

local function CopySet(from)
    local copy = {}
    for key, value in pairs(type(from) == "table" and from or {}) do
        if type(value) ~= "table" then copy[key] = value end
    end
    return copy
end

-- The Layout page's arrangement, copied: which bars are taken out and which
-- share a row are by name, the rest lists or plain values.
local function CopyLayout(from)
    local layout = CopyTable(from)
    layout.hidden = CopySet(type(from) == "table" and from.hidden)
    layout.beside = CopySet(type(from) == "table" and from.beside)
    return layout
end
ns.CopyLayout = CopyLayout

-- Positions per profile ---------------------------------------------------------
-- Off unless ticked (Profile menu). Your bars' spots and sizes are every
-- character's (db.bars, db.layout), and all the drawing reads them there.
-- While the tick is on, each profile also keeps a copy (profile.place): a
-- switch saves the one on screen into the profile you leave (db.placeOwner,
-- whose spots are on screen) and puts the next profile's in its place. So
-- a Hunter and a Warlock on their own profiles keep their own bar spots.
-- "Where and how big": each bar's spot, grow and wrap directions, icon size,
-- spacing and icons per row, and the whole Layout page arrangement. The
-- look (colours, border, font, All bars) stays every character's.
local PLACE_FIELDS = { "size", "heightPct", "spacing", "perRow", "grow", "wrap", "point", "x", "y" }

-- Whether a bar's settings are worth keeping or setting from saved (from):
-- one of the four always, an extra bar once it has some (one never added
-- keeps none).
local function Settled(key, from)
    return ns.EXTRAS_OF[key] ~= nil or type(from) == "table" or type(db.bars) == "table" and type(db.bars[key]) == "table"
end

-- The spots and sizes on screen now, sharing nothing with them.
local function Snapshot()
    local place = { bars = {}, layout = CopyLayout(db.layout) }
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        local bar, saved = type(db.bars) == "table" and db.bars[key], {}
        if type(bar) == "table" then
            for _, field in ipairs(PLACE_FIELDS) do saved[field] = rawget(bar, field) end
        end
        if Settled(key) then place.bars[key] = saved end
    end
    return place
end

-- A profile's saved spots, copied (for a profile made from it).
local function CopyPlace(place)
    if type(place) ~= "table" then return nil end
    local copy = { bars = {}, layout = CopyLayout(place.layout) }
    for key, bar in pairs(type(place.bars) == "table" and place.bars or {}) do copy.bars[key] = CopySet(bar) end
    return copy
end

-- The profile whose spots are on screen keeps them.
SavePlace = function()
    local owner = db.placeOwner
    local profile = type(owner) == "string" and Profiles()[owner]
    if type(profile) == "table" then profile.place = Snapshot() end
end

-- A profile's spots and sizes on screen, each value repaired as it goes in
-- (ns.BarData, ns.LayoutData). A profile with none yet (made before the
-- tick, or new) takes the ones on screen. True if anything changed.
LoadPlace = function(name)
    db.placeOwner = name
    local profile = Profiles()[name]
    local place = type(profile) == "table" and profile.place
    if type(place) ~= "table" then return false end
    local bars = type(place.bars) == "table" and place.bars or {}
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        if Settled(key, bars[key]) then
            local data, from = ns.BarData(key), type(bars[key]) == "table" and bars[key] or {}
            for _, field in ipairs(PLACE_FIELDS) do data[field] = from[field] end
            ns.BarData(key)
        end
    end
    db.layout = CopyLayout(place.layout)
    ns.LayoutData()
    return true
end

function ns.PlacePerProfile()
    return db ~= nil and db.placePerProfile == true
end

-- Ticks Positions per profile on or off. On: every profile starts with the
-- spots on screen, so nothing moves until you move it. Off: the spots on
-- screen are every character's again, and the profiles' copies go.
function ns.SetPlacePerProfile(on)
    if not db then return "" end
    on = on == true
    if on == ns.PlacePerProfile() then return "" end
    if InCombatLockdown() then return "Profiles can't change in combat." end
    db.placePerProfile = on or nil
    local profiles = Profiles()
    if on then
        for _, profile in pairs(profiles) do profile.place = Snapshot() end
        db.placeOwner = active
        return "Each profile keeps its own bar spots and sizes now, starting with the ones you have."
    end
    for _, profile in pairs(profiles) do profile.place = nil end
    db.placeOwner = nil
    return "Your bar spots and sizes are every character's again."
end

-- At login, the profile this character uses brings its spots: another
-- character's may still be on screen. Before the bars are made.
PlaceAtLogin = function()
    if db.placePerProfile ~= true or not active or db.placeOwner == active then return end
    SavePlace()
    if LoadPlace(active) and ns.Bars and ns.Bars.started then ns.Bars:Changed() end
end

-- A copy of the profile you're on, for a new profile made from it: its
-- spots are the ones on screen.
PlaceForCopy = function(from)
    if db.placePerProfile ~= true then return nil end
    if from == Profiles()[active] then return Snapshot() end
    return CopyPlace(from and from.place)
end

-- Bar options per profile ---------------------------------------------------------
-- Off unless ticked (Profile menu), under Positions per profile and working
-- the same way, for the rest of what each bar keeps: what it shows when
-- (When ready, On cooldown, Out of combat, Hide with my pet), dimming, its
-- countdown, names, tick counts, colours and every other tick on its page.
-- They're every character's (db.bars) unless ticked; while ticked each
-- profile also keeps a copy (profile.barOptions), saved into the profile you
-- leave (db.optionsOwner, whose options are on screen) as the next one's go
-- in. A player's ask: a Hunter profile copied for a Druid, and the Buffs
-- bar's choices changed on both. Spots and sizes (PLACE_FIELDS) stay with
-- Positions per profile, so the two ticks never fight over a value. Every
-- value a bar keeps is copied, not a list of them, so an option added later
-- comes along too.
local NOT_OPTIONS = { spells = true } -- (a bar's list is the profile's already)
for _, field in ipairs(PLACE_FIELDS) do NOT_OPTIONS[field] = true end

-- A bar's options (bar: as kept in db.bars, or a profile's copy), copied.
local function BarOptions(bar)
    local options = {}
    for field, value in pairs(type(bar) == "table" and bar or {}) do
        if type(field) == "string" and not NOT_OPTIONS[field] and type(value) ~= "function" then
            options[field] = type(value) == "table" and CopyTable(value) or value
        end
    end
    return options
end

-- Every bar's options on screen now, sharing nothing with them.
local function OptionsNow()
    local options = {}
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        if Settled(key) then options[key] = BarOptions(type(db.bars) == "table" and db.bars[key]) end
    end
    return options
end

-- The profile whose options are on screen keeps them.
SaveOptions = function()
    local owner = db.optionsOwner
    local profile = type(owner) == "string" and Profiles()[owner]
    if type(profile) == "table" then profile.barOptions = OptionsNow() end
end

-- A profile's bar options on screen, in place of the ones there (an option
-- its copy lacks goes back to its default), each repaired as it goes in
-- (ns.BarData). A profile with none yet (made before the tick, or new)
-- keeps the ones on screen. True if anything changed.
LoadOptions = function(name)
    db.optionsOwner = name
    local profile = Profiles()[name]
    local saved = type(profile) == "table" and profile.barOptions
    if type(saved) ~= "table" then return false end
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        if Settled(key, saved[key]) then
            local data = ns.BarData(key)
            for field in pairs(BarOptions(data)) do data[field] = nil end
            for field, value in pairs(BarOptions(saved[key])) do data[field] = value end
            ns.BarData(key)
        end
    end
    return true
end

function ns.BarOptionsPerProfile()
    return db ~= nil and db.barOptionsPerProfile == true
end

-- Ticks Bar options per profile on or off. On: every profile starts with
-- the options on screen, so nothing changes until you change it (a save
-- from before the tick loads just as it did). Off: the options on screen
-- are every character's again, and the profiles' copies go.
function ns.SetBarOptionsPerProfile(on)
    if not db then return "" end
    on = on == true
    if on == ns.BarOptionsPerProfile() then return "" end
    if InCombatLockdown() then return "Profiles can't change in combat." end
    db.barOptionsPerProfile = on or nil
    local profiles = Profiles()
    if on then
        for _, profile in pairs(profiles) do profile.barOptions = OptionsNow() end
        db.optionsOwner = active
        return "Each profile keeps its own bar options now, starting with the ones you have."
    end
    for _, profile in pairs(profiles) do profile.barOptions = nil end
    db.optionsOwner = nil
    return "Your bar options are every character's again."
end

-- At login, the profile this character uses brings its options: another
-- character's may still be on screen. Before the bars are made.
OptionsAtLogin = function()
    if db.barOptionsPerProfile ~= true or not active or db.optionsOwner == active then return end
    SaveOptions()
    if LoadOptions(active) and ns.Bars and ns.Bars.started then ns.Bars:Changed() end
end

-- A copy of a profile's options, for a new profile made from it: the
-- profile you're on's are the ones on screen.
OptionsForCopy = function(from)
    if db.barOptionsPerProfile ~= true then return nil end
    if from == Profiles()[active] then return OptionsNow() end
    local saved = type(from) == "table" and from.barOptions
    if type(saved) ~= "table" then return nil end
    local copy = {}
    for key, bar in pairs(saved) do copy[key] = BarOptions(bar) end
    return copy
end

-- Other settings per profile ---------------------------------------------------------
-- Off unless ticked (Profile menu), under Bar options per profile and
-- working the same way, for the rest: every setting kept for every
-- character (ns.DEFAULTS, read through ns.Get), so the resource and health
-- bars, cast bar, pulse, totems, dots, look and the rest. A player's ask
-- (mugiwaramike, CurseForge, 11 Dec 2026): "Is there a way to just have
-- everything be saved per profile?" While ticked each profile keeps a copy
-- (profile.otherSettings), saved into the profile you leave (db.otherOwner,
-- whose settings are on screen) as the next one's go in. Not the addon's
-- own window, the minimap button, the layout helpers or the notices, which
-- are yours on every character. Every setting is copied, not a list of
-- them, so one added later comes along too.
local ACCOUNT_ONLY = {}
-- Proc alerts per character's settings (below): while it's ticked these
-- are its own, so Other settings per profile leaves them where they are as
-- it brings a profile's in (Squirt, 31 Dec 2026: with both ticked, the
-- next character's came in first and were saved as the last one's procs).
local PROC_KEYS = { "procAlerts", "procAlertSize", "procAlertEach", "procAlertSound", "procAlertGlow" }
local PROC_TABLES = { "procPicks", "procSizes", "procPlaces", "procSpot" }
local PROC_KEY = {}
for _, key in ipairs(PROC_KEYS) do PROC_KEY[key] = true end
for _, key in ipairs({ "accent", "windowScale", "listItems", "listRanks", "listTicked", "layoutPreview", "growArrows",
    "snapGrid", "snapSize", "minimap", "minimapAngle", "minimapFree", "minimapX", "minimapY", "talentSwitch",
    "updateNotice", "noWhatsNew" }) do ACCOUNT_ONLY[key] = true end

-- The settings on screen now (or a profile's copy, from), sharing nothing with them.
local function OtherNow(from)
    from = from or db
    local settings = {}
    for key in pairs(ns.DEFAULTS) do
        local value = type(from) == "table" and from[key]
        if not ACCOUNT_ONLY[key] and value ~= nil and type(value) ~= "function" then
            settings[key] = type(value) == "table" and CopyTable(value) or value
        end
    end
    return settings
end

-- The profile whose settings are on screen keeps them.
local function SaveOther()
    local owner = db.otherOwner
    local profile = type(owner) == "string" and Profiles()[owner]
    if type(profile) == "table" then profile.otherSettings = OtherNow() end
end

-- A profile's settings on screen, in place of the ones there (one its copy
-- lacks goes back to its default; ns.Get repairs each as it's read). A
-- profile with none yet (made before the tick, or new) keeps the ones on
-- screen. True if anything changed.
local function LoadOther(name)
    db.otherOwner = name
    local profile = Profiles()[name]
    local saved = type(profile) == "table" and profile.otherSettings
    if type(saved) ~= "table" then return false end
    local procsOwn = db.procPerProfile == true
    for key in pairs(ns.DEFAULTS) do
        if not ACCOUNT_ONLY[key] and not (procsOwn and PROC_KEY[key]) then
            local value = saved[key]
            db[key] = type(value) == "table" and CopyTable(value) or value
        end
    end
    return true
end

function ns.OtherPerProfile()
    return db ~= nil and db.otherPerProfile == true
end

-- Ticks Other settings per profile on or off. On: every profile starts with
-- the settings on screen, so nothing changes until you change it. Off: the
-- settings on screen are every character's again, and the profiles' copies go.
function ns.SetOtherPerProfile(on)
    if not db then return "" end
    on = on == true
    if on == ns.OtherPerProfile() then return "" end
    if InCombatLockdown() then return "Profiles can't change in combat." end
    db.otherPerProfile = on or nil
    local profiles = Profiles()
    if on then
        for _, profile in pairs(profiles) do profile.otherSettings = OtherNow() end
        db.otherOwner = active
        return "Each profile keeps its own other settings now, starting with the ones you have."
    end
    for _, profile in pairs(profiles) do profile.otherSettings = nil end
    db.otherOwner = nil
    return "Your other settings are every character's again."
end

-- What a switch, a login or an import needs to bring a profile's settings
-- in, and to keep the ones you leave (ns.OtherSwap: save, then load name).
-- True if anything changed. Nil name: only save, and the next load is new.
function ns.OtherSwap(name)
    if not db or db.otherPerProfile ~= true then return false end
    SaveOther()
    if name == nil then
        db.otherOwner = nil
        return false
    end
    return LoadOther(name)
end

-- A copy of a profile's settings, for a new profile made from it: the
-- profile you're on's are the ones on screen.
function ns.OtherForCopy(from)
    if db.otherPerProfile ~= true then return nil end
    if from == Profiles()[active] then return OtherNow() end
    local saved = type(from) == "table" and from.otherSettings
    if type(saved) ~= "table" then return nil end
    return OtherNow(saved)
end

-- Proc alerts per character (armrule, CurseForge, 31 Dec 2026: "make the
-- proc alert settings char specific"): while ticked (the Proc alerts page)
-- each profile, a character's own unless shared, keeps its own proc alerts:
-- on or off, size, sound, glow, which are ticked, and their sizes and spots.
-- Saved into the profile you leave (db.procOwner) as the next one's come
-- in, as Other settings per profile does; with both ticked these follow
-- this copy (swapped after it). A profile with none yet keeps those on screen.

local function ProcNow()
    local copy = {}
    for _, key in ipairs(PROC_KEYS) do copy[key] = db[key] end
    for _, key in ipairs(PROC_TABLES) do
        if type(db[key]) == "table" then copy[key] = CopyTable(db[key]) end
    end
    return copy
end

local function SaveProcs()
    local owner = db.procOwner
    local profile = type(owner) == "string" and Profiles()[owner]
    if type(profile) == "table" then profile.procSettings = ProcNow() end
end

local function LoadProcs(name)
    db.procOwner = name
    local profile = Profiles()[name]
    local saved = type(profile) == "table" and profile.procSettings
    if type(saved) ~= "table" then return false end
    for _, key in ipairs(PROC_KEYS) do db[key] = saved[key] end
    for _, key in ipairs(PROC_TABLES) do db[key] = type(saved[key]) == "table" and CopyTable(saved[key]) or nil end
    return true
end

function ns.ProcPerProfile()
    return db ~= nil and db.procPerProfile == true
end

-- On: every profile starts with the proc alerts on screen, so nothing
-- changes until you change them. Off: those on screen are every
-- character's again, and the profiles' copies go.
function ns.SetProcPerProfile(on)
    if not db then return "" end
    on = on == true
    if on == ns.ProcPerProfile() then return "" end
    db.procPerProfile = on or nil
    for _, profile in pairs(Profiles()) do profile.procSettings = on and ProcNow() or nil end
    db.procOwner = on and active or nil
    if on then return "Each character keeps its own proc alerts now, starting with these." end
    return "Your proc alerts are every character's again."
end

-- Save the profile you leave's, then bring name's in. True if anything
-- changed. Nil name: only save, and the next load is new.
function ns.ProcSwap(name)
    if not db or db.procPerProfile ~= true then return false end
    SaveProcs()
    if name == nil then
        db.procOwner = nil
        return false
    end
    return LoadProcs(name)
end

-- A copy for a new profile made from another: the profile you're on's are
-- the ones on screen.
function ns.ProcForCopy(from)
    if db.procPerProfile ~= true then return nil end
    if from == Profiles()[active] then return ProcNow() end
    local saved = type(from) == "table" and from.procSettings
    return type(saved) == "table" and CopyTable(saved) or nil
end

-- After a profile's settings came in: everything that shows them reads them
-- again (the look, bars, display, cast bar, Raid Timers, pulse, Totems,
-- dots, fill and keys on icons). One that only a reload brings in (turning
-- the cast bar on, say) says so in the menu (ns.NeedsReload).
function ns.OtherApplied()
    if ns.ProfileShare and ns.ProfileShare.RedrawLook then ns.ProfileShare.RedrawLook() end
    if ns.Totems then ns.Totems:Apply() end -- (does nothing until it's begun, or for another class)
    if ns.Dots and ns.Dots.started then ns.Dots:Apply() end
    if ns.Fill and ns.Fill.started then ns.Fill:Apply() end
    if ns.Keybinds and ns.Keybinds.Update then ns.Keybinds:Update() end
end

-- A shared profile's look, bar sizes and spots, layout and Tracked Bar
-- colours in place of yours, everything it leaves out at its default (it
-- only carries what differs), but for settings a string from its version
-- says nothing of (setup.keep, ProfileShare.lua): those stay yours. Each is
-- repaired as it goes in.
local function UseSetup(setup)
    local look = type(setup.look) == "table" and setup.look or {}
    local keep = type(setup.keep) == "table" and setup.keep or {}
    local keepLook, keepBars = type(keep.look) == "table" and keep.look or {}, type(keep.bars) == "table" and keep.bars or {}
    for _, key in ipairs(ns.SHARE_LOOK) do
        local value = look[key]
        if value ~= nil and ns.Valid(key, value) then db[key] = value elseif keepLook[key] ~= true then db[key] = nil end
    end
    local bars = type(setup.bars) == "table" and setup.bars or {}
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        if Settled(key, bars[key]) then
            local data, from = ns.BarData(key), type(bars[key]) == "table" and bars[key] or {}
            local own = type(keepBars[key]) == "table" and keepBars[key] or {}
            for _, field in ipairs(ns.SHARE_BAR_FIELDS) do
                if from[field] ~= nil or own[field] ~= true then data[field] = from[field] end
            end
            ns.BarData(key)
        end
    end
    db.layout = CopyLayout(setup.layout)
    ns.LayoutData()
    db.barColours = CopySet(setup.colours)
    db.barCustom = CopySet(setup.custom)
    ns.BarColours()
end

-- Every name on a bar in any profile (each form's lists too), in the lists
-- used before the character is known, and in bars saved before profiles
-- (name -> true).
local function NamesInUse()
    local used = {}
    local function Mark(lists)
        for _, key in ipairs(ns.ALL_BAR_KEYS) do
            for _, spell in ipairs(type(lists[key]) == "table" and lists[key] or {}) do used[spell] = true end
        end
        for _, own in pairs(type(lists.forms) == "table" and lists.forms or {}) do
            if type(own) == "table" then Mark(own) end
        end
    end
    for _, profile in pairs(Profiles()) do
        if type(profile) == "table" then Mark(profile) end
    end
    Mark(scratch)
    for _, key in ipairs(ns.BASE_BAR_KEYS) do
        local bar = type(db.bars) == "table" and db.bars[key]
        local old = type(bar) == "table" and rawget(bar, "spells")
        if type(old) == "table" then Mark({ [key] = old }) end
    end
    return used
end

-- A profile someone shared (read and checked by ProfileShare.lua) as a new
-- profile under the name given, with a number after it if that's taken, and
-- switched to: the profile you were on stays as it is. Spells it added by
-- name or ID come too, but only names none of your profiles has on a bar:
-- spells added by ID are every profile's, so one of yours (added by you, or
-- a name the game doesn't know) never takes on the string's IDs.
-- withLook: its look, bar sizes and spots, and layout too, in place of yours
-- (they're every character's). Never in combat.
function ns.ImportProfile(text, shared, withLook)
    local why = Blocked()
    if why then return false, why end
    if type(shared) ~= "table" or type(shared.lists) ~= "table" then return false, "Paste a profile first." end
    local name, problem = CleanName(text)
    if not name then return false, problem end
    name = FreeName(name)
    -- Each form's lists too (Swap with my form), checked as the bars' are,
    -- and which bars swap with your form.
    -- Its extra bars too, each with its list (Lists keeps those it has).
    local profile = { joins = {}, pulsePick = CopySet(shared.pick), pulseStyle = CopySet(shared.style),
        forms = CopyForms(shared.forms), swapForm = CopySet(shared.swap), extraBars = CopySet(shared.extras) }
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        if ns.EXTRAS_OF[key] or type(shared.lists[key]) == "table" then profile[key] = CopyList(shared.lists[key]) end
    end
    for key in pairs(ns.AURA_BARS) do
        local joins = type(shared.joins) == "table" and shared.joins[key]
        if type(joins) == "table" then profile.joins[key] = CopySet(joins) end
    end
    -- The buffs shown only while they're missing (Lists keeps those on a
    -- Buffs bar's list).
    profile.onlyWhenMissing = {}
    for key, set in pairs(type(shared.only) == "table" and shared.only or {}) do
        if type(set) == "table" then profile.onlyWhenMissing[key] = CopySet(set) end
    end
    -- Each icon's own size (Lists keeps those on its bar's lists).
    if type(shared.sizes) == "table" then
        profile.iconSize = {}
        for key, set in pairs(shared.sizes) do
            if ns.BAR_NAMES[key] and type(set) == "table" then profile.iconSize[key] = CopySet(set) end
        end
    end
    -- Each trap icon ticked Show the trap I last laid (Lists keeps those on
    -- a Cooldowns or Utility bar's lists).
    if type(shared.traps) == "table" then
        profile.lastTrap = {}
        for key, set in pairs(shared.traps) do
            if ns.BAR_NAMES[key] and not ns.AURA_BARS[key] and type(set) == "table" then profile.lastTrap[key] = CopySet(set) end
        end
    end
    -- Each entry's own ticks (ns.SHARE_TICKS: Count ticks, Glow when missing
    -- and the rest), on a bar of a kind that has it (Lists keeps those on
    -- its lists), and how big its buffs' glows while up are (Lists drops a
    -- size that can't be kept). A string from before them has none.
    local options = type(shared.options) == "table" and shared.options or {}
    for _, tick in ipairs(ns.SHARE_TICKS) do
        profile[tick.field] = {}
        for key, set in pairs(type(options[tick.field]) == "table" and options[tick.field] or {}) do
            if ns.BAR_NAMES[key] and tick.kinds[ns.BAR_KIND[key]] and type(set) == "table" then profile[tick.field][key] = CopySet(set) end
        end
    end
    profile.glowActiveSize = shared.glowSize
    -- Each entry's own look (Lists keeps those on its lists).
    if type(shared.looks) == "table" then
        profile.spellLook = {}
        for spell, look in pairs(shared.looks) do
            if type(spell) == "string" then profile.spellLook[spell] = ns.CleanSpellLook(look) end
        end
    end
    -- Each warned entry's seconds (Lists keeps those on its bar's lists, a form's too).
    if type(shared.warns) == "table" then
        profile.warnAt = {}
        for key, set in pairs(shared.warns) do
            if ns.AURA_BARS[key] and type(set) == "table" then profile.warnAt[key] = CopySet(set) end
        end
    end
    -- Each entry's Colour by time left, each in a table of its own (Lists
    -- keeps those on its bar's lists, a form's too). A string from before
    -- it has none.
    if type(shared.times) == "table" then
        profile.timeColours = {}
        for key, set in pairs(shared.times) do
            if ns.AURA_BARS[key] and type(set) == "table" then
                profile.timeColours[key] = {}
                for spell, colours in pairs(set) do profile.timeColours[key][spell] = ns.TimeColoursValue(colours) end
            end
        end
    end
    -- Each entry's sound (Play a sound; Lists keeps those on its bar's lists, a form's too).
    if type(shared.sounds) == "table" then
        profile.auraSound = {}
        for key, set in pairs(shared.sounds) do
            if ns.AURA_BARS[key] and type(set) == "table" then profile.auraSound[key] = CopySet(set) end
        end
    end
    -- And each entry's Sound when the buff ends, the same way. A string from before it has none.
    if type(shared.endSounds) == "table" then
        profile.endSound = {}
        for key, set in pairs(shared.endSounds) do
            if ns.AURA_BARS[key] and type(set) == "table" then profile.endSound[key] = CopySet(set) end
        end
    end
    local custom, yours = ns.CustomSpells(), NamesInUse()
    Profiles()[name] = Lists(profile)
    -- One shared from before a spell's new name goes by the new one, as its
    -- keys on the bars now do (Lists).
    for spell, ids in pairs(type(shared.added) == "table" and shared.added or {}) do
        local now = NewName(spell) or spell
        if type(now) == "string" and custom[now] == nil and not yours[now] then custom[now] = CopyList(ids) end
    end
    ns.CustomSpells()
    if withLook and type(shared.setup) == "table" then
        -- Positions per profile: the profile you leave keeps its own spots,
        -- and the imported ones on screen become the new profile's.
        if db.placePerProfile == true then
            SavePlace()
            db.placeOwner = nil
        end
        -- Bar options per profile the same: yours stay with the profile you
        -- leave, and the import's are the new profile's.
        if db.barOptionsPerProfile == true then
            SaveOptions()
            db.optionsOwner = nil
        end
        -- And other settings per profile.
        ns.OtherSwap(nil)
        ns.ProcSwap(nil)
        UseSetup(shared.setup)
    end
    Switch(name)
    return true, "Imported " .. name .. (withLook and " with its look and layout" or "") .. ", and switched to it.", name
end

-- Roles ---------------------------------------------------------------------------
-- Tank, Healer and Damage in the profile menu: a profile for each role you
-- play, linked for your class (db.roles: class -> role -> profile name), so
-- every character of that class finds the same three. Clicking a role
-- switches to its profile; the first time, your lists are saved as it,
-- named for your class and the role ("Druid Healer"). Right-click saves your
-- lists over it. A link follows its profile renamed and goes with it
-- deleted. Links are your own: a shared profile never carries one.

local function Plain(value)
    return not (issecretvalue and issecretvalue(value))
end

-- Your class: its file name ("DRUID", for links and talent trees) and its
-- name as the game shows it ("Druid", in a role profile's name); nil while
-- the game doesn't say.
local function Class()
    if not UnitClass then return nil end
    local name, file = UnitClass("player")
    if not (Plain(name) and Plain(file)) or type(name) ~= "string" or type(file) ~= "string" or name == "" or file == "" then
        return nil
    end
    return file, name
end

local function RoleLinks(class)
    if type(db.roles) ~= "table" then db.roles = {} end
    if type(db.roles[class]) ~= "table" then db.roles[class] = {} end
    return db.roles[class]
end

-- A role's profile for your class, while it's there.
function ns.RoleProfile(role)
    local class = db and Class()
    local links = class and type(db.roles) == "table" and db.roles[class]
    local name = type(links) == "table" and links[role]
    if type(name) == "string" and Profiles()[name] then return name end
    return nil
end

-- The name a role's first profile gets: your class and the role ("Druid
-- Healer"), with a number after it if that's taken.
function ns.RoleName(role)
    local _, className = Class()
    if not (db and className and ns.ROLE_NAMES[role]) then return nil end
    return FreeName(Cut(className .. " " .. ns.ROLE_NAMES[role], ns.PROFILE_MAX))
end

-- Why a role can't be used or saved now, or nil.
local function RoleBlocked(role)
    local why = Blocked()
    if why then return why end
    if not ns.ROLE_NAMES[role] then return "There's no such role." end
    if not Class() then return "Your class isn't known yet." end
end
ns.RoleBlocked = RoleBlocked

-- Your lists as a role's first profile, linked for your class: its name.
local function MakeRole(role)
    local name = ns.RoleName(role)
    Profiles()[name] = Duplicate(Profiles()[active])
    RoleLinks((Class()))[role] = name
    return name
end

-- Switches to a role's profile, making it from your lists the first time.
-- Never in combat.
function ns.UseRole(role)
    local why = RoleBlocked(role)
    if why then return false, why end
    ns.talentNote = nil
    local word, name = ns.ROLE_NAMES[role], ns.RoleProfile(role)
    if name == active then return true, ("You're already on %s, your %s profile."):format(name, word) end
    if name then
        Switch(name)
        return true, ("Now using %s, your %s profile."):format(name, word)
    end
    name = MakeRole(role)
    Switch(name)
    return true, ("Saved your lists as %s, your %s profile, and switched to it."):format(name, word)
end

-- Your lists saved over a role's profile (the menu asks first), or as its
-- first one; you stay on the profile you're on. Never in combat.
function ns.SaveRole(role)
    local why = RoleBlocked(role)
    if why then return false, why end
    ns.talentNote = nil
    local word, name = ns.ROLE_NAMES[role], ns.RoleProfile(role)
    if name == active then return true, ("You're on %s: it saves as you go."):format(name) end
    if not name then return true, ("Saved your lists as %s, your %s profile."):format(MakeRole(role), word) end
    -- Only the lists: with Positions per profile on, the role keeps its own
    -- bar spots and sizes, not the ones on screen now; with Bar options per
    -- profile on, its own bar options too.
    local place, options, other = Profiles()[name].place, Profiles()[name].barOptions, Profiles()[name].otherSettings
    local procs = Profiles()[name].procSettings
    Profiles()[name] = Duplicate(Profiles()[active])
    Profiles()[name].place, Profiles()[name].barOptions, Profiles()[name].otherSettings = place, options, other
    Profiles()[name].procSettings = procs
    ns.PruneCustom()
    return true, ("Saved your lists over %s, your %s profile."):format(name, word)
end

-- Talents ---------------------------------------------------------------------------
-- Switch with my talents (off unless ticked): each of your class's talent
-- trees is set to a role, and when another tree takes the lead in points (a
-- respec, or points spent levelling), the addon switches to that role's
-- profile, after the fight if you're in one. Only a change of main tree
-- switches, so a role picked by hand stays until the next one. A tree set
-- to None never switches (you pick a role yourself), but still counts as
-- your main tree. A tree can be linked to one of your profiles instead of a
-- role (a player's idea: a warlock's two damage trees, each with its own
-- profile), and switches to it by the same rules (db.treeProfiles, class ->
-- the tree's ID -> profile name). A character with no points spent yet has no main tree:
-- its first point only notes one. Forever's talents are trait trees: your
-- class has one, its talent trees are that tree's groups, and a group's
-- points are what's spent in it, read as the game's own talent frame reads
-- them (C_Traits; seen in game 2026-10-08: "Assassination = 10, Combat = 3",
-- with no answer at all for a tree with none spent).

-- A tree's role unless you set one: by the name the game gives it. A
-- druid's Feral Combat is tank and cat alike, so it's None.
local TREE_ROLES = {
    WARRIOR = { Protection = "tank" },
    PALADIN = { Holy = "healer", Protection = "tank" },
    PRIEST = { Discipline = "healer", Holy = "healer" },
    SHAMAN = { Restoration = "healer" },
    DRUID = { Restoration = "healer", ["Feral Combat"] = "none" },
}
local TALENT_EVENTS = { "PLAYER_ENTERING_WORLD", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "TRAIT_CONFIG_LIST_UPDATED",
    "ACTIVE_TALENT_GROUP_CHANGED" }
if ns.RETAIL then TALENT_EVENTS[#TALENT_EVENTS + 1] = "PLAYER_SPECIALIZATION_CHANGED" end -- (a spec change there)
local talentWatch -- the frame hearing talent changes, made the first time the tick is on
local talentWaiting -- a check held until the fight ends

-- A plain number from a call, or nil.
local function Number(ok, value)
    if ok and Plain(value) and Finite(value) then return value end
end

-- Your active talents' config: the one your spec group fights with, read
-- as Forever's own talent window reads it (its Camelot ClassTalentsFrame:
-- the active spec group's combat config). C_ClassTalents' answer is only
-- the fallback: with dual spec it can stay on your first spec's (a
-- player's report, 21 Nov: Fury to Protection never switched).
local function TalentConfig()
    local talents, spec = C_ClassTalents, C_SpecializationInfo
    if type(spec) == "table" and type(spec.GetActiveSpecGroup) == "function" and type(spec.GetCombatConfigIDForSpecGroup) == "function" then
        local group = Number(pcall(spec.GetActiveSpecGroup))
        local config = group and Number(pcall(spec.GetCombatConfigIDForSpecGroup, group))
        if config then return config end
    end
    if type(talents) == "table" and type(talents.GetActiveConfigID) == "function" then
        return Number(pcall(talents.GetActiveConfigID))
    end
end

-- Your talent trees in the game's order: { id, name, points } each; nil
-- while they can't be read.
function ns.TalentTrees()
    -- Retail (audit 31 Dec 2026): your specs, the one you're in leading,
    -- each with the role the game gives it. Talent groups are Forever's.
    local specs = ns.RETAIL and C_SpecializationInfo
    if specs and specs.GetSpecialization and specs.GetSpecializationInfo and specs.GetNumSpecializationsForClassID then
        local _, _, classID = UnitClass("player")
        local okN, count = pcall(specs.GetNumSpecializationsForClassID, classID)
        local okC, current = pcall(specs.GetSpecialization)
        if not (okN and okC and Plain(count) and Plain(current) and Finite(count) and Finite(current) and count > 0) then return nil end
        local trees, roles = {}, { TANK = "tank", HEALER = "healer", DAMAGER = "damage" }
        for i = 1, count do
            local ok, id, name, _, _, role = pcall(specs.GetSpecializationInfo, i)
            if ok and Plain(id) and Finite(id) and id > 0 and Plain(name) and type(name) == "string" and name ~= "" then
                trees[#trees + 1] = { id = id, name = name, points = i == current and 1 or 0, role = Plain(role) and roles[role] or nil }
            end
        end
        return #trees > 0 and trees or nil
    end
    local traits = C_Traits
    local config = type(traits) == "table" and TalentConfig()
    if not config then return nil end
    local ok, info = pcall(traits.GetConfigInfo, config)
    local treeIDs = ok and Plain(info) and type(info) == "table" and info.treeIDs
    local tree = Plain(treeIDs) and type(treeIDs) == "table" and Number(true, treeIDs[1])
    if not tree then return nil end
    local got, groups = pcall(traits.GetGroupDisplayInfoByTreeID, tree)
    if not (got and Plain(groups) and type(groups) == "table") then return nil end
    local trees, ids, byID = {}, {}, {}
    for _, group in ipairs(groups) do
        local id = Plain(group) and type(group) == "table" and Number(true, group.groupID)
        local name = id and group.displayName
        if id and Plain(name) and type(name) == "string" and name ~= "" and not byID[id] then
            byID[id] = { id = id, name = name, points = 0 }
            trees[#trees + 1], ids[#ids + 1] = byID[id], id
        end
    end
    if #trees == 0 then return nil end
    -- A tree with nothing spent may not be answered for: none in it.
    local spent, infos = pcall(traits.GetGroupCurrencyInfo, config, ids)
    for _, entry in ipairs(spent and Plain(infos) and type(infos) == "table" and infos or {}) do
        local id = Plain(entry) and type(entry) == "table" and Number(true, entry.traitNodeGroupID)
        local currencies = id and byID[id] and entry.currencyInfos
        local first = Plain(currencies) and type(currencies) == "table" and currencies[1]
        local points = Plain(first) and type(first) == "table" and Number(true, first.spent)
        if points and points > 0 then byID[id].points = points end
    end
    return trees
end

-- The name of the spell one talent entry teaches, or nil.
local function TalentName(traits, config, entry)
    local has, about = pcall(traits.GetEntryInfo, config, entry)
    local definition = has and Plain(about) and type(about) == "table" and Number(true, about.definitionID)
    if not definition then return nil end
    local found, spec = pcall(traits.GetDefinitionInfo, definition)
    local spell = found and Plain(spec) and type(spec) == "table" and Number(true, spec.spellID)
    if not (spell and C_Spell and C_Spell.GetSpellName) then return nil end
    local named, name = pcall(C_Spell.GetSpellName, spell)
    return named and Plain(name) and type(name) == "string" and name ~= "" and name or nil
end

-- Your class's talents that teach a spell, by the spell's name: true where
-- your active spec has a point in it, false where it hasn't; nil while the
-- talents can't be read. (terninn, 18 Dec 2026: Preparation stayed on the
-- bar in the spec without it.) Read as the talent window reads them.
function ns.TalentSpells()
    local traits = C_Traits
    local config = type(traits) == "table" and TalentConfig()
    if not config then return nil end
    local ok, info = pcall(traits.GetConfigInfo, config)
    local treeIDs = ok and Plain(info) and type(info) == "table" and info.treeIDs
    local tree = Plain(treeIDs) and type(treeIDs) == "table" and Number(true, treeIDs[1])
    if not tree then return nil end
    local got, nodes = pcall(traits.GetTreeNodes, tree)
    if not (got and Plain(nodes) and type(nodes) == "table") then return nil end
    local names, any = {}, false
    for _, nodeID in ipairs(nodes) do
        local id = Number(true, nodeID)
        local read, node = false, nil
        if id then read, node = pcall(traits.GetNodeInfo, config, id) end
        if read and Plain(node) and type(node) == "table" then
            local active = Plain(node.activeEntry) and type(node.activeEntry) == "table" and node.activeEntry
            local entry = active and Number(true, active.entryID)
            if not entry and Plain(node.entryIDs) and type(node.entryIDs) == "table" then entry = Number(true, node.entryIDs[1]) end
            local has, about = false, nil
            if entry then has, about = pcall(traits.GetEntryInfo, config, entry) end
            local definition = has and Plain(about) and type(about) == "table" and Number(true, about.definitionID)
            local found, spec = false, nil
            if definition then found, spec = pcall(traits.GetDefinitionInfo, definition) end
            local spell = found and Plain(spec) and type(spec) == "table" and Number(true, spec.spellID)
            local named, name = false, nil
            if spell and C_Spell and C_Spell.GetSpellName then named, name = pcall(C_Spell.GetSpellName, spell) end
            if named and Plain(name) and type(name) == "string" and name ~= "" then
                local ranks = (Number(true, node.ranksPurchased) or 0) + (Number(true, node.activeRank) or 0)
                names[name] = names[name] == true or ranks > 0
                any = true
            end
            -- (Retail's choice talents: the ones you didn't choose, not taken.)
            if ns.RETAIL and Plain(node.entryIDs) and type(node.entryIDs) == "table" and #node.entryIDs > 1 then
                for _, other in ipairs(node.entryIDs) do
                    local skipped = other ~= entry and TalentName(traits, config, other)
                    if skipped then names[skipped] = names[skipped] == true end
                end
            end
        end
    end
    if not any then return nil end
    return names
end

-- The tree with the most points; nil with none spent, or two level at the top.
local function MainTree(trees)
    local main, level
    for _, tree in ipairs(trees) do
        if tree.points > 0 and (not main or tree.points > main.points) then
            main, level = tree, false
        elseif main and tree.points == main.points then
            level = true
        end
    end
    if not level then return main end
end

-- What the talents last did, for the menu and the footer: switched you, or
-- found the role had no profile. Said once, never in chat: in the footer at
-- once with the window open, else the next time it opens (Say only keeps
-- it for the next refresh, and opening refreshes; a window not made yet
-- says ns.talentNote when it's made, Window.lua).
local function TalentNote(text)
    ns.talentNote = text
    local window = ns.window
    if not window then return end
    window:Say(text)
    if window:IsShown() then window:Refresh() end
end

-- The talents' older note no longer holds (a new main tree with nothing to
-- switch, or a new role for the main tree), so it goes from the menu, and
-- from the footer if it was waiting there for the window to open. Quiet:
-- the caller refreshes the window itself.
local function DropTalentNote(quiet)
    local old, window = ns.talentNote, ns.window
    ns.talentNote = nil
    if not (old and window) then return end
    if window.message == old then window:Say(nil) end
    if not quiet and window:IsShown() then window:Refresh() end
end

-- A tree's role (or "none"): the one you set for it, or the one its name
-- suggests (Damage for any not listed).
function ns.TreeRole(tree)
    local class = db and Class()
    local saved = class and type(db.treeRoles) == "table" and type(db.treeRoles[class]) == "table" and db.treeRoles[class][tree.id]
    if ns.TREE_ROLE_NAMES[saved] then return saved end
    -- (Retail: the role the game gives the spec, ns.TalentTrees.)
    return tree.role or class and TREE_ROLES[class] and TREE_ROLES[class][tree.name] or "damage"
end

-- The profile of your own a tree is linked to, while it's there; nil while
-- the tree goes by its role.
function ns.TreeProfile(tree)
    local class = db and Class()
    local links = class and type(db.treeProfiles) == "table" and db.treeProfiles[class]
    local name = type(links) == "table" and links[tree.id]
    if type(name) == "string" and Profiles()[name] then return name end
    return nil
end

-- One of a tree's links for your class saved (field: "treeRoles" or
-- "treeProfiles"). A new pick for your main tree drops the talents' note
-- about it (the menu refreshes after), but switches nothing: only a change
-- of main tree does.
local function LinkTree(field, class, id, value, changed)
    if type(db[field]) ~= "table" then db[field] = {} end
    if type(db[field][class]) ~= "table" then db[field][class] = {} end
    db[field][class][id] = value
    local guid = PlayerGUID()
    if changed and guid and type(db.mainTrees) == "table" and db.mainTrees[guid] == id then DropTalentNote(true) end
end

-- A tree set to a role (or None) for your class, by its ID (name, the
-- tree's own, gives its default role). It lets go of any profile the tree
-- was linked to.
function ns.SetTreeRole(id, role, name)
    local class = db and Class()
    if not (class and Finite(id) and id > 0 and ns.TREE_ROLE_NAMES[role]) then return end
    local tree = { id = id, name = name }
    local before, linked = ns.TreeRole(tree), ns.TreeProfile(tree)
    local links = type(db.treeProfiles) == "table" and db.treeProfiles[class]
    if type(links) == "table" then links[id] = nil end
    LinkTree("treeRoles", class, id, role, role ~= before or linked ~= nil)
end

-- A tree linked to one of your profiles for your class, by its ID: when it
-- takes the lead, that profile is switched to, whatever its role. Its role
-- stays saved under it, for when the link goes (the profile deleted).
function ns.SetTreeProfile(id, profile)
    local class = db and Class()
    if not (class and Finite(id) and id > 0 and type(profile) == "string" and Profiles()[profile]) then return end
    LinkTree("treeProfiles", class, id, profile, profile ~= ns.TreeProfile({ id = id }))
end

-- Looks at your talents: the main tree changed since it was last seen,
-- the profile it's linked to is switched to, else its role's profile (if it
-- has one, and the tree isn't set to None). In a fight it waits for the
-- fight to end. The first look on a
-- character (or after the tick goes on) only notes the main tree; with no
-- points spent (a new character, or talents not sent yet) there's none to
-- note, so the first tree to lead is only noted too.
function ns.CheckTalents()
    if not (db and active and ns.Get("talentSwitch")) then return end
    local guid = PlayerGUID()
    if not guid then return end
    if InCombatLockdown() then
        talentWaiting = true
        if talentWatch then talentWatch:RegisterEvent("PLAYER_REGEN_ENABLED") end
        return
    end
    local trees = ns.TalentTrees()
    if not trees then return end
    local main = MainTree(trees)
    if type(db.mainTrees) ~= "table" then db.mainTrees = {} end
    local last = db.mainTrees[guid]
    if last == nil then
        if main then db.mainTrees[guid] = main.id end
        return
    end
    if not main or main.id == last then return end
    db.mainTrees[guid] = main.id
    local linked = ns.TreeProfile(main)
    if linked == active then return DropTalentNote() end -- already there
    if linked then
        Switch(linked)
        return TalentNote(("Your main talent tree is now %s: switched to %s."):format(main.name, linked))
    end
    local role = ns.TreeRole(main)
    if role == "none" then return DropTalentNote() end -- you pick a role yourself
    local word, name = ns.ROLE_NAMES[role], ns.RoleProfile(role)
    if not name then
        return TalentNote(("Your main talent tree is now %s, but %s has no profile yet: click %s to make one.")
            :format(main.name, word, word))
    end
    if name == active then return DropTalentNote() end -- already there
    Switch(name)
    TalentNote(("Your main talent tree is now %s: switched to %s, your %s profile."):format(main.name, name, word))
end

-- Hears talent changes while the tick is on (and nothing while it's off).
local function ListenTalents()
    local on = ns.Get("talentSwitch")
    if not talentWatch then
        if not on then return end
        talentWatch = CreateFrame("Frame")
        talentWatch:SetScript("OnEvent", function(self, event)
            if event == "PLAYER_REGEN_ENABLED" then
                self:UnregisterEvent(event)
                if not talentWaiting then return end
                talentWaiting = nil
            end
            ns.CheckTalents()
        end)
    end
    for _, event in ipairs(TALENT_EVENTS) do
        if on then talentWatch:RegisterEvent(event) else talentWatch:UnregisterEvent(event) end
    end
end

-- Switch with my talents on or off: either way each character notes its
-- main tree afresh, so only a change of main tree from now on switches.
function ns.SetTalentSwitch(on)
    if not db then return end
    on = on == true
    ns.talentNote, db.mainTrees = nil, nil
    ns.Set("talentSwitch", on)
    ListenTalents()
    ns.CheckTalents()
    return on and "Your profile now follows your main talent tree." or "Your profile no longer follows your talents."
end

-- Bars ---------------------------------------------------------------------------

-- A bar's spells aren't stored with it: reading them gives this character's list.
local SPELLS = {}
for _, key in ipairs(ns.ALL_BAR_KEYS) do
    SPELLS[key] = { __index = function(_, field)
        if field == "spells" then return ns.ActiveList(key) end
    end }
end

-- A bar's settings, repaired in place if anything is missing or invalid. Its
-- spells come from this character's profile.
function ns.BarData(key)
    if not db or not ns.BAR_NAMES[key] then return nil end
    if type(db.bars) ~= "table" then db.bars = {} end
    local bar = db.bars[key]
    if type(bar) ~= "table" then
        bar = {}
        db.bars[key] = bar
    end
    if getmetatable(bar) ~= SPELLS[key] then setmetatable(bar, SPELLS[key]) end
    -- Lists saved before profiles, kept until the character is known.
    local old = rawget(bar, "spells")
    if old ~= nil then
        if type(old) == "table" then Repair(old) else rawset(bar, "spells", nil) end
    end
    bar.size = Limit(bar.size, ns.BAR_LIMITS.size)
    bar.heightPct = Limit(bar.heightPct, ns.BAR_LIMITS.heightPct) -- Icon height: square unless you choose
    bar.spacing = Limit(bar.spacing, ns.BAR_LIMITS.spacing)
    -- Bars set to hide when ready before Dim joined it still hide.
    if not ns.WHEN_READY_NAMES[bar.whenReady] then
        bar.whenReady = bar.hideReady == true and "hide" or "show"
    end
    bar.hideReady = nil
    -- While its spell cools down: in full unless you choose otherwise, as
    -- before this choice existed. And dimmed while you can't cast it (no
    -- mana, out of range, not usable now), off unless ticked.
    if not ns.WHEN_READY_NAMES[bar.onCooldown] then bar.onCooldown = "show" end
    bar.dimUnusable = bar.dimUnusable == true
    -- How much of a dimmed icon shows: 40% unless you choose, as dim as
    -- they were before you could.
    bar.dimOpacity = Limit(bar.dimOpacity, ns.BAR_LIMITS.dimOpacity)
    -- Swap with my form is each profile's now (MoveSwapTicks moved 1.6.0's
    -- tick there as the settings loaded). Only show what your form can use,
    -- which it replaced, was never released: its tick goes.
    bar.swapForm = nil
    bar.onlyForm = nil
    -- Bars set to "only in combat" before this choice existed hide.
    if not ns.OUT_OF_COMBAT_NAMES[bar.outOfCombat] then
        bar.outOfCombat = bar.combatOnly == true and "hide" or "show"
    end
    bar.combatOnly = nil
    bar.showMissing = bar.showMissing == true
    -- A Buffs bar only (an extra one too): a buff shows only while it's not
    -- on you, off unless ticked. (A target's debuffs change in a fight, when
    -- the addon can't read them.)
    local kind = ns.BAR_KIND[key]
    bar.onlyMissing = kind == "buff" and bar.onlyMissing == true
    -- A Debuffs bar only (a player's idea): its missing debuffs greyed
    -- stay with no enemy targeted, off unless ticked.
    bar.greyedNoTarget = kind == "debuff" and bar.greyedNoTarget == true
    -- A Debuffs bar only (a player's idea, 31 Dec 2026: one rotation bar for a
    -- bear): a missing debuff's greyed spot shows its spell's cooldown, so a
    -- spell with no debuff can sit there too (Buffs.lua MissingCooldown). Off
    -- unless ticked.
    bar.missingCooldown = kind == "debuff" and bar.missingCooldown == true
    -- The Buffs and Debuffs bars (a player's idea, and on the Buffs bar
    -- since a player asked for his missing buffs in colour, 24 Nov 2026):
    -- its missing spots in colour rather than grey, still faded. Off unless
    -- ticked.
    bar.missingColour = ns.AURA_BARS[key] ~= nil and bar.missingColour == true
    -- A Debuffs bar (a player's idea), and a Buffs bar since 26 Dec 2026:
    -- the key that casts each debuff or buff on its icon, with the Look
    -- page's keybinds on. Off unless ticked.
    bar.debuffKeys = (kind == "debuff" or kind == "buff") and bar.debuffKeys == true
    -- A Debuffs bar only (a player's idea): its icons light up for their
    -- debuffs whoever cast them, not only you. Off unless ticked.
    bar.anyCaster = kind == "debuff" and bar.anyCaster == true
    -- Watch (a player's idea, 24 Dec 2026: Fear on his focus while he kills
    -- his target): a Debuffs bar watches your target or your focus. Your
    -- target unless set (ns.AuraUnit); none on any other bar.
    if kind == "debuff" then bar.watch = bar.watch == "focus" and "focus" or "target" else bar.watch = nil end
    -- A Buffs bar only (a player's idea): the bar gone while your pet is
    -- out, or while you're outside a dungeon, raid or battleground, each
    -- off unless ticked (Bars.lua UpdateShown).
    bar.hidePet = kind == "buff" and bar.hidePet == true
    bar.hideOutside = kind == "buff" and bar.hideOutside == true
    -- Hide when (a player's idea): every bar, each tick off unless ticked,
    -- the forms picked kept as text, and Any of these unless All is picked.
    for _, field in ipairs(ns.HIDE_WHEN) do bar[field] = bar[field] == true end
    bar.hideForms = ns.HideForms(bar.hideForms)
    if not ns.HIDE_MATCH_NAMES[bar.hideMatch] then bar.hideMatch = "any" end
    -- Show in full on mouseover (a player's idea): every bar, off unless ticked.
    bar.mouseover = bar.mouseover == true
    -- Not Skyriding (retail): every bar, off unless ticked.
    bar.onlySkyriding = bar.onlySkyriding == true
    -- In combat (a player's idea, Zalik): Show, Fade or Hide in a fight,
    -- every bar, Show unless picked (Bars.lua B:UpdateShown).
    if not ns.OUT_OF_COMBAT_NAMES[bar.combatMode] then bar.combatMode = "show" end
    -- Follow my cursor: a Buffs or Debuffs bar's own (an extra one's too),
    -- off unless ticked, with how far from the cursor it sits.
    bar.followCursor = ns.AURA_BARS[key] ~= nil and bar.followCursor == true
    bar.followX, bar.followY = Limit(bar.followX, ns.FOLLOW_X), Limit(bar.followY, ns.FOLLOW_Y)
    -- By my focus's nameplate: a Cooldowns or Utility bar's (an extra one's
    -- too), off unless ticked, above it unless another side is picked.
    bar.focusPlate = not ns.AURA_BARS[key] and bar.focusPlate == true
    if not ns.FOCUS_SIDE_NAMES[bar.focusSide] then bar.focusSide = "above" end
    bar.focusX, bar.focusY = Limit(bar.focusX, ns.FOCUS_OFFSET), Limit(bar.focusY, ns.FOCUS_OFFSET)
    bar.showNames = bar.showNames == true
    bar.showTimer = bar.showTimer ~= false -- countdown numbers, on unless turned off
    bar.showAuras = bar.showAuras == true -- buff and debuff times on cooldown icons, off unless ticked
    bar.showGCD = bar.showGCD == true -- the global cooldown's sweep on cooldown icons after each cast, off unless ticked
    -- Glow for more procs: cooldown icons glow for procs the game doesn't
    -- light (IconAuras.lua), off unless ticked. Shared with the look and
    -- layout, a cooldown bar's only (ProfileShare.lua).
    bar.glowProcs = bar.glowProcs == true
    -- Show only when I can't afford it (a player's idea): icons hidden until
    -- you can't afford them, a cooldown bar's only, off unless ticked.
    bar.onlyShort = not ns.AURA_BARS[key] and bar.onlyShort == true
    -- Keep colour on cooldown (a player's ask): a cooldown bar's icons stay
    -- in colour while they cool down, not greyed. Off unless ticked; shared
    -- with the look and layout (ProfileShare.lua).
    bar.keepColour = not ns.AURA_BARS[key] and bar.keepColour == true
    -- Close up gaps: out of combat, an icon hidden by When ready or On
    -- cooldown gives up its spot. A cooldown bar's only, off unless ticked.
    bar.closeGaps = not ns.AURA_BARS[key] and bar.closeGaps == true
    -- Ignore range for the whole bar (Squirt, 22 Dec 2026; ticked from any
    -- icon's box, beside that icon's own): never red out of range. A
    -- cooldown bar's only, off unless ticked (Bars.lua SpellState).
    bar.ignoreRange = not ns.AURA_BARS[key] and bar.ignoreRange == true
    bar.selfDebuffs = bar.selfDebuffs == true -- the Buffs and Debuffs bars: debuffs you put on yourself, off unless ticked
    bar.selfPicks = nil -- (picks of them, tried 31 Dec 2026: the game won't match a debuff on you by its ID)
    -- The tick count of the Debuffs bar, and of the Cooldowns and Utility
    -- bars (Count ticks on a spell's icon, IconAuras.lua), each bar its own:
    -- top left, its automatic size, white, from 1, unless you choose.
    -- Custom keeps its colour beside it, and without one is white again.
    local counts = kind ~= "buff"
    bar.tickAt = counts and ns.TICK_AT_NAMES[bar.tickAt] and bar.tickAt or "TOPLEFT"
    bar.tickSize = counts and Limit(bar.tickSize, ns.TICK_SIZE) or ns.TICK_SIZE[3]
    bar.tickCustom = counts and ns.Hex(bar.tickCustom) or ""
    bar.tickColour = counts and (ns.COUNT_COLOURS[bar.tickColour] or (bar.tickColour == ns.CUSTOM and bar.tickCustom ~= ""))
        and bar.tickColour or "white"
    bar.tickFrom = counts and bar.tickFrom == 0 and 0 or 1
    bar.tickEdge = counts and bar.tickEdge == true -- On the edge: centred on the icon's border, off unless ticked
    bar.perRow = Limit(bar.perRow, ns.BAR_LIMITS.perRow)
    if not ns.GROW_NAMES[bar.grow] then bar.grow = "centre" end
    if not ns.WRAP_NAMES[bar.wrap] then bar.wrap = "down" end
    if not POINTS[bar.point] then bar.point = nil end
    if not (Finite(bar.x) and Finite(bar.y) and math.abs(bar.x) < 4000 and math.abs(bar.y) < 4000) then
        bar.x, bar.y, bar.point = nil, nil, nil
    end
    return bar
end

-- A bar's icon size on screen: its own size (data, from ns.BarData) times the
-- size for all bars, so a bigger bar stays bigger. Never under the smallest
-- size a bar can have, where the countdown and keybind still fit; at most 96
-- (a 64 bar at 150). At 100 it's the bar's own size.
function ns.IconSize(data)
    local size = math.floor(data.size * ns.Get("barScale") / 100 + .5)
    return math.max(ns.BAR_LIMITS.size[1], size)
end

-- Icon height (a player's idea: "different size ratio for icons"): a bar's
-- icons are their size across (width, from ns.IconSize or an icon's own
-- size) and its Icon height's share of that tall, whole pixels. At 100,
-- square: the width itself, as always.
function ns.IconHeight(data, width)
    local percent = type(data) == "table" and data.heightPct or 100
    if type(percent) ~= "number" or percent == 100 then return width end
    return math.max(1, math.floor(width * percent / 100 + .5))
end

-- The size an icon's text goes by (its countdown, counts and key): its
-- shorter side, so they fit a short icon. The width while square.
function ns.IconFace(data, width)
    return math.min(width, ns.IconHeight(data, width))
end

-- How tall an icon is for how wide (height over width), for the art's crop
-- (Style:Shape). 1 while square.
function ns.IconRatio(data, width)
    if width <= 0 then return 1 end
    return ns.IconHeight(data, width) / width
end

-- Layouts: your bars stacked around Blizzard's Personal Resource Display.
-- Which bars sit above it and below it (each top to bottom) and beside it,
-- each bar once, and whether the layout holds them now. Repaired in place.
-- The Totems bar's row (ns.TOTEM_ROW) is kept once, above or below, never
-- beside it, and only there when ticked on its page: never added here. Your
-- cast bar's (ns.CAST_ROW) the same, only while it's moved away from the
-- display (Layout.lua); neither shares a row.
function ns.LayoutData()
    if not db then return nil end
    if type(db.layout) ~= "table" then db.layout = {} end
    local layout = db.layout
    layout.on = layout.on == true
    if type(layout.preset) ~= "string" then layout.preset = nil end
    -- The preset last picked, which Reset goes back to.
    if type(layout.base) ~= "string" then layout.base = nil end
    layout.gap = Limit(layout.gap, ns.ROW_GAP)
    layout.spacing = Limit(layout.spacing, ns.ICON_GAP)
    -- Move the stack on its own (a Discord player who plays with the display
    -- switched off, 6 Dec 2026): the rows round a spot of the addon's own,
    -- from the middle of the screen, once its handle is dragged (stackX and
    -- stackY, both or neither; none: where the display is). And Close up
    -- empty rows: a row showing nothing out of a fight takes no room
    -- (Layout.lua). Both off unless ticked on the Layout page.
    layout.freeStack = layout.freeStack == true
    layout.closeRows = layout.closeRows == true
    if not (Finite(layout.stackX) and Finite(layout.stackY) and math.abs(layout.stackX) < 4000 and math.abs(layout.stackY) < 4000) then
        layout.stackX, layout.stackY = nil, nil
    end
    -- Bars taken out: they keep their row and spells, but don't show.
    if type(layout.hidden) ~= "table" then layout.hidden = {} end
    for key, out in pairs(layout.hidden) do
        if not ns.BAR_NAMES[key] or out ~= true then layout.hidden[key] = nil end
    end
    local seen = {}
    local function Take(key, row)
        if (ns.BAR_NAMES[key] or row and (key == ns.TOTEM_ROW or key == ns.CAST_ROW)) and not seen[key] then
            seen[key] = true
            return key
        end
    end
    for _, place in ipairs({ "above", "below" }) do
        local list = {}
        for _, key in ipairs(type(layout[place]) == "table" and layout[place] or {}) do
            list[#list + 1] = Take(key, true)
        end
        layout[place] = list
    end
    layout.left, layout.right = Take(layout.left), Take(layout.right)
    -- A bar missing from every place goes under the display.
    for _, key in ipairs(ns.BAR_KEYS) do
        if not seen[key] then layout.below[#layout.below + 1] = Take(key) end
    end
    -- Bars sharing the row of the bar before them (a player's idea): two to
    -- a row at most, above or below the display, never with the Totems bar's
    -- or the cast bar's.
    if type(layout.beside) ~= "table" then layout.beside = {} end
    local beside, shares = layout.beside, {}
    for _, place in ipairs({ "above", "below" }) do
        local list = layout[place]
        for i = 2, #list do
            local key, before = list[i], list[i - 1]
            if beside[key] == true and not shares[before] and ns.BAR_NAMES[key] and ns.BAR_NAMES[before] then
                shares[key] = true
            end
        end
    end
    for key in pairs(beside) do
        if not shares[key] then beside[key] = nil end
    end
    return layout
end

-- Your own layouts (a player's idea), saved by name on the Layout page for
-- every character: { name, bars (what a layout changes on each), layout }.
-- Repaired in place; what's in each is repaired as it's used.
ns.LAYOUTS_MOST, ns.LAYOUT_NAME_MOST = 8, 20
function ns.SavedLayouts()
    if not db then return {} end
    if type(db.savedLayouts) ~= "table" then db.savedLayouts = {} end
    local list, kept = db.savedLayouts, {}
    for _, saved in ipairs(list) do
        if type(saved) == "table" and type(saved.name) == "string" and saved.name ~= "" and type(saved.bars) == "table"
            and type(saved.layout) == "table" and #kept < ns.LAYOUTS_MOST then
            kept[#kept + 1] = saved
        end
    end
    for key in pairs(list) do list[key] = nil end
    for i, saved in ipairs(kept) do list[i] = saved end
    return list
end

-- The layout as saved, read without repairing it, for what's asked often:
-- which bars are taken out, on every target change and fight. It's
-- repaired as the settings load, and every change to it goes through
-- ns.LayoutData first.
function ns.SavedLayout()
    local layout = db and db.layout
    return type(layout) == "table" and layout or nil
end

-- Blizzard's Tracked Bars coloured one by one: the bar's spell ID -> a bar
-- colour, or Custom with its own colour kept beside it (db.barCustom: the
-- same ID -> six hex digits, kept while the bar has a colour of its own).
-- Bars not listed use the colour for all bars. Both tables, repaired.
function ns.BarColours()
    if not db then return {}, {} end
    if type(db.barColours) ~= "table" then db.barColours = {} end
    if type(db.barCustom) ~= "table" then db.barCustom = {} end
    local colours, custom = db.barColours, db.barCustom
    for id, key in pairs(colours) do
        if not (Finite(id) and id > 0 and ns.Valid("barColour", key) and (key ~= ns.CUSTOM or ns.Hex(custom[id]))) then
            colours[id] = nil
        end
    end
    for id, hex in pairs(custom) do
        local kept = colours[id] ~= nil and ns.Hex(hex) or nil
        if kept ~= hex then custom[id] = kept end
    end
    return colours, custom
end

-- Spell ID -> its spell's name in ns.RANKS (Ranks.lua), made the first time
-- it's needed, and again if the list itself changes.
local rankNames, rankList = {}, nil
local function RankName(id)
    if ns.RANKS ~= rankList then
        rankList, rankNames = ns.RANKS, {}
        for name, ids in pairs(rankList or {}) do
            for _, rank in ipairs(ids) do rankNames[rank] = name end
        end
    end
    return rankNames[id]
end

-- Every rank of the spell with this ID, highest first; none if it has no ranks listed.
local function SameSpell(spellID)
    local name = RankName(spellID)
    local ids, found = name and ns.RANKS[name] or {}, {}
    for i = #ids, 1, -1 do found[#found + 1] = ids[i] end
    return found
end

-- A Tracked Bar's own colour by its spell ID, or nil for the colour for all
-- bars. Since build 70170 Blizzard shows every rank of a spell on one bar,
-- under one of its ranks (usually the first), so a colour saved at any rank
-- counts: the highest rank with one, even over the bar's own ID. Before,
-- learning a rank dropped the colour, so the highest rank's is the latest
-- pick. A spell with no ranks listed has only its own ID. Custom gives its
-- own colour as "#rrggbb" (ns.HexColour).
function ns.BarColourFor(spellID)
    local key, hex = ns.BarChoiceFor(spellID)
    if key == ns.CUSTOM then return "#" .. hex end
    return key
end

-- The same as picked, for the Look page: its key (Custom's too, or nil),
-- and the custom colour kept beside it, if any.
function ns.BarChoiceFor(spellID)
    if not (Finite(spellID) and spellID > 0) then return nil end
    local colours, custom = ns.BarColours()
    for _, id in ipairs(SameSpell(spellID)) do
        if colours[id] then return colours[id], custom[id] end
    end
    return colours[spellID], custom[spellID]
end

-- One of the Cooldown pulse's lists in this character's profile (repaired
-- with the rest of it), or a stand-in until the character is known.
local function PulseList(field)
    local store = active and db and Profiles()[active] or scratch
    if type(store[field]) ~= "table" then store[field] = {} end
    return store[field]
end

-- Cooldown pulse: the spells (by name), items (by key) and procs ("proc:"
-- and their buff's ID, the same in every language, Pulse.lua) you ticked ->
-- true. Every spell you know with a cooldown is listed, and your items;
-- none pulses until it's ticked (the user: new ones show as you learn
-- them, and you choose). Kept in the profile, as the bars' lists are.
function ns.PulsePicks()
    return PulseList("pulsePick")
end

function ns.SetPulsePick(key, pick)
    if not db or type(key) ~= "string" or key == "" then return end
    ns.PulsePicks()[key] = pick and true or nil
end

-- Cooldown pulse: the spells, items and procs switched to the Long style, by
-- key -> "long". Everything else is Quick. Kept in the profile too.
function ns.PulseStyles()
    return PulseList("pulseStyle")
end

function ns.SetPulseStyle(key, style)
    if not db or type(key) ~= "string" or key == "" then return end
    ns.PulseStyles()[key] = style == "long" and "long" or nil
end

-- DoTs (Dots.lua): the damage over time spells you never want in the list,
-- by name -> true. Everything you cast is listed until you untick it, so
-- this holds only what you took out and an empty table means the whole
-- list. Kept in this character's profile beside the Cooldown pulse's ticks,
-- and put right as it's read (as ns.CustomSpells is), so no pass over the
-- profiles has to know about it.
function ns.DotsLeftOut()
    local out = PulseList("dotLeftOut")
    for name, on in pairs(out) do
        if type(name) ~= "string" or name == "" or on ~= true then out[name] = nil end
    end
    return out
end

-- Whether a spell of that name belongs in the list: everything does until
-- it's unticked.
function ns.DotListed(name)
    if type(name) ~= "string" or name == "" then return false end
    return ns.DotsLeftOut()[name] ~= true
end

function ns.SetDotListed(name, listed)
    if not db or type(name) ~= "string" or name == "" then return end
    ns.DotsLeftOut()[name] = (not listed) and true or nil
end

-- Spells added by name or ID that aren't in your spellbook: name -> spell IDs.
-- A spell pinned to one ID ("Energized#1270842", Spells.lua) carries its ID
-- in its key, so it's never in here.
function ns.CustomSpells()
    if not db then return {} end
    if type(db.custom) ~= "table" then db.custom = {} end
    for name, ids in pairs(db.custom) do
        local valid = type(name) == "string" and name ~= "" and type(ids) == "table" and #ids > 0
        for _, id in ipairs(valid and ids or {}) do
            if not Finite(id) then valid = false end
        end
        if not valid then db.custom[name] = nil end
    end
    return db.custom
end

function ns.AddCustom(name, ids)
    ns.CustomSpells()[name] = ids
end

-- An added spell under a name a later build changed goes under the new one,
-- as its keys on the bars do (RenameSpells), its IDs joined to any the new
-- name has already, each once.
local function RenameCustom()
    local custom, moves = ns.CustomSpells(), nil
    for name in pairs(custom) do
        local now = NewName(name)
        if now then
            moves = moves or {}
            moves[name] = now
        end
    end
    for name, now in pairs(moves or {}) do
        local ids, seen = custom[now] or {}, {}
        for _, id in ipairs(ids) do seen[id] = true end
        for _, id in ipairs(custom[name]) do
            if not seen[id] then
                seen[id] = true
                ids[#ids + 1] = id
            end
        end
        custom[now], custom[name] = ids, nil
    end
end

-- All of that again, once your spellbook shows which of two names your game
-- uses (Spells.lua FollowNames: the names Blizzard's notes gave for launch).
function ns.RenameSaved()
    if not db then return end
    for _, profile in pairs(Profiles()) do
        if type(profile) == "table" and type(profile.joins) == "table" then RenameSpells(profile) end
    end
    RenameCustom()
end

-- Forgets added spells once they're on no bar in any profile.
function ns.PruneCustom()
    if not db then return end
    local custom, used = ns.CustomSpells(), NamesInUse()
    for name in pairs(custom) do
        if not used[name] then custom[name] = nil end
    end
end

-- Update notices ---------------------------------------------------------------------
-- "Tell me when an update is out" (General page): the shared update notices
-- (SquirtVersions.lua, the same file in each of Squirt's addons on
-- CurseForge) swap versions with other players in hidden addon messages and
-- say once a session in chat when a newer one is out. A copy straight from
-- the source ("dev") listens, but has no version to share or be told about.

local function Notices()
    local notices = _G.SquirtVersions
    return type(notices) == "table" and type(notices.Register) == "function" and notices or nil
end

local function NoticeUpdates()
    local notices = Notices()
    if not notices then return end
    notices:Register({ code = "CM", title = ns.TITLE, colour = "ffd100", version = ns.Version(),
        IsOn = function() return ns.Get("updateNotice") == true end, Print = function(line) print(line) end })
end

-- Changes ---------------------------------------------------------------------------
-- Everything lives in the saved settings, which the game writes at logout and
-- on a reload; a change only needs the window redrawn. The Cooldown pulse
-- switched on or off is told to Forever Enhanced Cooldown Pulse too (Pulse.lua),
-- and the update notice's tick to the shared update notices.

local batching = 0 -- while a preset sets many at once, the window redraws once after

function ns.Set(key, value)
    if not db then return end
    db[key] = value
    if key == "pulse" and ns.Pulse and ns.Pulse.Notify then ns.Pulse:Notify() end
    if key == "updateNotice" then
        local notices = Notices()
        if notices and type(notices.Refresh) == "function" then notices:Refresh() end
    end
    if batching == 0 and ns.window and ns.window:IsShown() then ns.window:Refresh() end
end

-- Many changes at once (a preset): fn sets them, then the window redraws
-- once. Anything going wrong still ends the batch and is passed on.
function ns.SetMany(fn)
    batching = batching + 1
    local ok, err = pcall(fn)
    batching = batching - 1
    if ns.window and ns.window:IsShown() then ns.window:Refresh() end
    if not ok then error(err, 0) end
end

-- A Tracked Bar's own colour, or nil to go back to the colour for all bars.
-- Kept under the bar's spell ID; any other rank's colour goes, so it can't
-- come back in its place. Custom takes its colour (hex, six hex digits);
-- a named colour keeps the custom one beside it for next time.
function ns.SetBarColour(spellID, key, hex)
    if not db or not (Finite(spellID) and spellID > 0) then return end
    local colours, custom = ns.BarColours()
    local _, kept = ns.BarChoiceFor(spellID)
    hex = ns.Hex(hex) or kept
    for _, id in ipairs(SameSpell(spellID)) do colours[id], custom[id] = nil, nil end
    if key == ns.CUSTOM and not hex then key = nil end
    colours[spellID] = key ~= nil and ns.Valid("barColour", key) and key or nil
    custom[spellID] = colours[spellID] ~= nil and hex or nil
    if ns.window and ns.window:IsShown() then ns.window:Refresh() end
end

-- What's new: the version whose notes were last shown, or passed over for
-- the welcome on a first install. Marked as they show (Notes.lua), so a
-- reload or logout before then keeps them due.
function ns.NotesSeen()
    return db and type(db.notesSeen) == "string" and db.notesSeen or nil
end

function ns.SetNotesSeen(version)
    if not db then return end
    db.notesSeen = version
end

-- The holiday thanks' last season shown (its December's year: Notes.lua).
function ns.HolidaySeen()
    return db ~= nil and type(db.holidaySeen) == "number" and db.holidaySeen or nil
end

function ns.SetHolidaySeen(season)
    if db then db.holidaySeen = season end
end

-- A first install's welcome, until it shows: still due after a reload or
-- logout before it does, when the settings file isn't empty any more.
function ns.WelcomeDue()
    return db ~= nil and db.welcomeDue == true
end

function ns.SetWelcomeDue(due)
    if db then db.welcomeDue = due and true or nil end
end

-- The ? in the window's title bar: clicked at least once, on any character.
-- Until then it pulses and a note points it out (Window.lua).
function ns.HelpSeen()
    return db ~= nil and db.helpSeen == true
end

function ns.SetHelpSeen()
    if not db then return end
    db.helpSeen = true
end

-- One of Blizzard's own settings switched from here (ns.TurnOn, ns.TurnOff):
-- the game reacts to it straight away, inside the addon's click, so a reload
-- finishes it cleanly.
local switched = false

function ns.NeedsReload()
    if switched then return true end
    for key in pairs(ns.RELOAD) do
        if ns.Get(key) ~= ns.loaded[key] then return true end
    end
    return false
end

function ns.CooldownManagerOn()
    if not (C_CVar and C_CVar.GetCVarBool) then return true end
    return C_CVar.GetCVarBool("cooldownViewerEnabled") ~= false
end

-- Blizzard's Personal Resource Display, Options > Combat.
function ns.PersonalDisplayOn()
    if not (C_CVar and C_CVar.GetCVarBool) then return true end
    return C_CVar.GetCVarBool("nameplateShowSelf") ~= false
end

-- Switches one of Blizzard's own settings on, outside combat: true when it's
-- on afterwards, or false and why not. Switched, a reload is asked for.
function ns.TurnOn(cvar)
    if InCombatLockdown() then return false, "Finish combat first." end
    if not (C_CVar and C_CVar.SetCVar and C_CVar.GetCVarBool) then return false end
    pcall(C_CVar.SetCVar, cvar, "1")
    local on = C_CVar.GetCVarBool(cvar) == true
    if on then switched = true end
    return on
end

-- And off again, when you ask: true when it's off afterwards.
function ns.TurnOff(cvar)
    if InCombatLockdown() then return false, "Finish combat first." end
    if not (C_CVar and C_CVar.SetCVar and C_CVar.GetCVarBool) then return false end
    pcall(C_CVar.SetCVar, cvar, "0")
    local off = C_CVar.GetCVarBool(cvar) == false
    if off then switched = true end
    return off
end

-- Your bars turned on or off by a click of yours (General's tick, a Turn on
-- button, a layout). You've come for these or Blizzard's, not both (Squirt's
-- call, 3 Nov 2026), so Blizzard's Cooldown Manager goes off as your bars come
-- on, at that moment only: someone using just its new look never turns your
-- bars on, and bars already on at login change nothing. Turned off here, it
-- comes back as your bars go off. What to tell you about it, or nil.
function ns.SetBars(on)
    ns.Set("useBars", on)
    if on then
        if not ns.CooldownManagerOn() then return nil end
        if not ns.TurnOff("cooldownViewerEnabled") then
            return "Your bars are on. Blizzard's Cooldown Manager is still on: Options > Gameplay > Advanced Options turns it off."
        end
        if db then db.hidManager = true end
        return "Your bars are on and Blizzard's Cooldown Manager is off. Reload to finish (Look page, or /reload)."
    end
    if not (db and db.hidManager) then return nil end
    db.hidManager = nil
    if ns.CooldownManagerOn() then return nil end
    if not ns.TurnOn("cooldownViewerEnabled") then
        return "Blizzard's Cooldown Manager is still off: the Look page turns it on."
    end
    return "Your bars are off and Blizzard's Cooldown Manager is back on. Reload to finish (Look page, or /reload)."
end

-- Escape closes the /ccm window and What's new through the game's own list
-- of windows Escape closes (UISpecialFrames), never by changing key bindings:
-- a binding changed from addon code has the game rebuild your action bars
-- and state inside the addon's code, which then breaks on your hidden health
-- (thousands of errors, 2026-10-06). The game reads that list inside a
-- securecall, so the entries stay out of the rest of its Escape handling.
-- One Escape closes every listed window that's open; a tour ends as its
-- window closes (Tour.lua). Like the game's own windows on that list, they
-- also close whenever the game closes all windows: the interface coming
-- back after Alt+Z (the game's Escape brings it back first), a loading
-- screen, death, losing control of your character, or a centre or full
-- screen panel of the game's opening (Edit Mode, Help).
local escapeListed = {}
function ns.CloseOnEscape(frame)
    local name = frame and frame:GetName()
    if not name or escapeListed[name] or type(UISpecialFrames) ~= "table" then return end
    escapeListed[name] = true
    table.insert(UISpecialFrames, name)
end

-- Options > AddOns ------------------------------------------------------------------

local function BuildOptionsEntry()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local canvas = CreateFrame("Frame")
    local title = canvas:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(ns.TITLE)
    local about = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    about:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    about:SetWidth(560)
    about:SetJustifyH("LEFT")
    about:SetText("A cleaner look for Blizzard's Cooldown Manager and Personal Resource Display, plus cooldown, buff and cast bars of your own. Click below or the minimap button for the settings, or type /ccm.")
    local open = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
    open:SetSize(160, 24)
    open:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -14)
    open:SetText("Open settings")
    open:SetScript("OnClick", function() if ns.ShowWindow then ns.ShowWindow() end end)
    local category = Settings.RegisterCanvasLayoutCategory(canvas, ns.TITLE)
    Settings.RegisterAddOnCategory(category)
end

-- Startup -------------------------------------------------------------------------

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")

local function Load()
    ForeverEnhancedCooldownManagerDB = type(ForeverEnhancedCooldownManagerDB) == "table" and ForeverEnhancedCooldownManagerDB or {}
    db = ForeverEnhancedCooldownManagerDB
    -- An empty settings file: the addon's first login on this account.
    ns.firstInstall = next(db) == nil
    if db.welcomeDue ~= true then db.welcomeDue = nil end -- the welcome not shown yet: true, or not saved at all
    if ns.firstInstall then db.welcomeDue = true end
    db.probe = nil -- results of a development check the released addon doesn't have
    db.devTickTest, db.devTickProbe, db.devTickPace = nil, nil, nil -- and of the tick count's test (/ccm ticks)
    db.devSoundLog = nil -- and a development build's aura sound log
    db.devTotemProbe = nil -- and the Totems bar's development check (Totems.lua); this line stays after release
    -- And Colour by time left as one setting for every countdown, from a
    -- development build (never released): it's each spell's own now.
    for _, key in ipairs({ "timeColours", "timeStepHigh", "timeStepLow", "timeColourHigh", "timeColourMid", "timeColourLow" }) do
        db[key] = nil
        db[key .. "Custom"] = nil
    end
    local saved = db.auraSoundIDs
    db.auraSoundIDs = nil
    if ns.BuffBar then ns.BuffBar:DropSavedSounds(saved) end -- sounds the game may still hold from before a reload, let go before any are made
    db.session = nil -- a login count earlier builds kept
    db.pulseMin, db.pulseAdd = nil, nil -- the Cooldown pulse's first test build: a shortest cooldown, and spells added by name
    db.pulseSkip = nil -- and its second: items pulsed unless unticked
    -- Grows to was one setting for both styles: Long starts from yours.
    if db.pulseLongGrow == nil and db.pulseGrow ~= nil then db.pulseLongGrow = db.pulseGrow end
    if db.helpSeen ~= true then db.helpSeen = nil end -- the ? clicked once: true, or not saved at all
    -- Everything saved is checked and repaired now, before anything uses it.
    RepairProfiles()
    MoveSwapTicks()
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        if Settled(key) then ns.BarData(key) end
    end
    ns.LayoutData()
    RenameCustom()
    ns.BarColours()
    -- Each custom colour kept as six hex digits, or not at all; a colour in
    -- Custom with none kept beside it goes back to its default.
    for _, key in ipairs(ns.COLOUR_SETTINGS) do
        local hex = ns.Hex(db[key .. "Custom"])
        db[key .. "Custom"] = hex
        if db[key] == ns.CUSTOM and not hex then db[key] = nil end
    end
    -- And the Resource fill's own colours, the same way.
    for _, power in ipairs(ns.FILL_POWERS) do
        local hex = ns.Hex(db[power.setting .. "Custom"])
        db[power.setting .. "Custom"] = hex
        if db[power.setting] == ns.CUSTOM and not hex then db[power.setting] = nil end
    end
    ns.ResolveProfile()
    ListenTalents()
    for key in pairs(ns.RELOAD) do ns.loaded[key] = ns.Get(key) end

    SLASH_FECM1 = "/ccm"
    SLASH_FECM2 = "/fecm"
    SlashCmdList.FECM = function(msg)
        msg = type(msg) == "string" and msg:lower() or ""
        if msg:match("^%s*reset%s*$") and ns.AskReset then
            ns.AskReset()
        elseif msg:match("^%s*new%s*$") and ns.ShowNotes then
            ns.ShowNotes()
        elseif msg:match("^%s*tour%s*$") and ns.Tour then
            ns.Tour:Start()
        elseif msg:match("^%s*discord%s*$") and ns.ShowDiscord then
            ns.ShowDiscord()
        elseif msg:match("^%s*presets%s*$") and ns.ShowPresets then
            ns.ShowPresets()
        elseif msg:match("^%s*debug%s*$") and ns.ShowDebug then
            ns.ShowDebug()
        elseif msg:match("^%s*holiday%s*$") and ns.ShowHoliday then
            ns.ShowHoliday()
        elseif ns.Toggle then
            ns.Toggle()
        end
    end
    BuildOptionsEntry()

    if ns.loaded.skin and ns.Skin then ns.Skin:Start() end
    if ns.Keybinds then ns.Keybinds:Start() end
    if ns.Skin then ns.Skin:StartKeys() end
    if ns.Resource then ns.Resource:Start() end
    if ns.CastBar then ns.CastBar:Start() end
    if ns.RaidTimers then ns.RaidTimers:Start() end
    if ns.Bars then ns.Bars:Start() end
    if ns.Pulse then ns.Pulse:Start() end
    if ns.Fill then ns.Fill:Start() end
    if ns.FillBars then ns.FillBars:Start() end
    if ns.Totems then ns.Totems:Start() end
    if ns.Dots then ns.Dots:Start() end
    if ns.DotsBand then ns.DotsBand:Start() end
    if ns.Layout then ns.Layout:Start() end
    if ns.MinimapButton then ns.MinimapButton:Start() end
    if ns.Notes then ns.Notes:Start() end
    if ns.HolidayStart then ns.HolidayStart() end
    NoticeUpdates()
end

loader:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        self:UnregisterEvent("ADDON_LOADED")
        Load()
    elseif event == "PLAYER_LOGIN" and db then
        self:UnregisterEvent("PLAYER_LOGIN")
        -- In case the character, or its name, wasn't known yet when the
        -- settings loaded.
        if not active and ns.ResolveProfile(true) then
            if ns.Bars then ns.Bars:Rebuild() end
            -- Its spells' own looks on Blizzard's icons (settings per spell).
            if ns.Skin and ns.Skin.started then ns.Skin:ApplySpellLooks() end
        end
        -- Other settings per profile: this character's came in at load or
        -- just now, so everything showing them reads them again.
        if ns.loginSwap then
            ns.loginSwap = nil
            ns.OtherApplied()
        end
        if ns.NameUnknownProfile() and ns.window and ns.window:IsShown() then ns.window:Refresh() end
        -- Play a sound and Sound on procs: registered with the game only from now on (Buffs.lua).
        if ns.BuffBar then ns.BuffBar:SoundsReady() end
        -- Proc alerts: started now, and only while turned on (ProcAlerts.lua).
        if ns.ProcAlerts then ns.ProcAlerts:Start() end
        -- Shield arc: the same, only while turned on (ShieldArc.lua).
        if ns.ShieldArc then ns.ShieldArc:Start() end
        -- The Skyriding bar: retail only, while turned on (Skyriding.lua).
        if ns.Skyriding then ns.Skyriding:Start() end
    end
end)
