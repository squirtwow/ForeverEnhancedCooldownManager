-- Search settings: a box at the top of the /ccm window's list, over Presets.
-- As you type, up to eight settings drop down under it, each with where it
-- lives; a click, or the arrows and Enter, goes there: its page opens (the
-- way a click on the page in the list does), then the panel it sits in if
-- it's in one, and its row glows in the accent for a moment. A setting in
-- the box a spell's icon opens lights up the bar's icons instead, and the
-- footer says to click one.
--
-- Every setting in the window is in the list below, found on screen by the
-- words on its row (Theme.lua keeps every text the window makes), so the
-- list holds names, not frames. Each has words a player might look for it
-- by without knowing its name, and every word typed must start a word of
-- its name, those words or its page's (any order, any case).
-- Tools/TestSearch.lua builds every page and panel and fails on a setting
-- with no entry here, and on an entry it can't find on its page.
local _, ns = ...
local T = ns.Theme

-- The box: in from the list's sides, down from its top and as high as a
-- control; ROOM is what it adds over Presets (its 20 and 4 under it:
-- Presets keeps its own 6 over it, now over the box).
local BOX = { side = 8, top = 6, high = 20 }
local ROOM = 24
-- The results, under the box: as wide as the name and its place need, a
-- row each, at most MOST, in from the edges by PAD.
local DROP = { width = 340, row = 32, pad = 4 }
local MOST = 8
-- Over the window's pop-ups (68), under the tour (70) and Are you sure? (80).
local DROP_LEVEL = 69
local FLASH_TIME, FLASH_FULL = 2, .95 -- a found row's glow (half a second longer at full: Squirt, 6 Dec 2026): how long, and how long at full before it fades
local FLASH_REACH = 260 -- a row found by its label alone glows this far right
local NOTHING = "Nothing matches that"
-- Clicked into with nothing typed: settings hidden away in a spell's box or
-- a panel, that players miss (Squirt, 6 Dec 2026: "popular searches when
-- you click into the search box", then "maybe the stuff thats hidden
-- away"), under a heading HEAD high. Picked by hand; nothing counts what
-- anyone searches.
local POPULAR_TITLE, HEAD = "Easy to miss", 18
local POPULAR = {
    "Play a sound", "Sound when the buff ends", "Glow while active", "Glow when missing",
    "Show queued spell", "Show reagent count", "Switch with my talents", "Share my profile",
}
local ARROW = " \226\128\186 " -- the › between a page and the panel on it

-- Words for a few ideas many settings share, written @name in a setting's
-- words below.
local SHARED = {
    size = "size sizes bigger biger smaller smaler larger large big small tiny huge scale scaling resize grow shrink zoom",
    colour = "colour colours color colors coloured colored colur color tint hue shade paint",
    grey = "grey gray greyed grayed greyscale grayscale desaturate desaturated faded",
    hide = "hide hidden hiding invisible vanish disappear show shown visible fade",
    glow = "glow glowing highlight shine shiny sparkle proc flash light lit border",
    sound = "sound sounds audio chime noise alert alarm ding beep play volume ping warning",
    timer = "timer timers countdown count down time seconds clock numbers duration cd",
    font = "font fonts typeface letters lettering text writing",
    spot = "spot position place placement where location anchor corner",
    spacing = "spacing space gap gaps padding distance apart room",
    keybind = "keybind keybinds keybinding key keys hotkey hotkeys binding bindings button shortcut",
    combat = "combat fight fighting ooc",
    resource = "resource personal display prd health power mana rage energy bars",
    move = "move moving drag dragging position reposition place unlock",
}

-- The pages: their names in the list (where a result says it is), and
-- words that count as being on any setting there.
local PAGES = {
    cd = { "Cooldowns", "cooldowns cooldown cds cd essential bar" },
    util = { "Utility", "utility utilities util bar" },
    buff = { "Buffs", "buffs buff auras aura bar" },
    debuff = { "Debuffs", "debuffs debuff dots dot auras aura bar" },
    look = { "Look", "look skin style theme appearance" },
    layout = { "Layout", "layout layouts arrange" },
    cast = { "Cast bar", "cast casting castbar" },
    general = { "General", "general" },
    raid = { "Raid Timers", "raid raids timers timer boss bosses" },
    pulse = { "Pulse", "pulse pulses cooldown cooldowns" },
    totems = { "Totems", "totems totem shaman" },
    fill = { "Resource fill", "resource fill" },
    dots = { "DoTs", "dots dot damage over time" },
    announce = { "Announce", "announce announcing chat call out" },
    procs = { "Proc alerts", "proc procs alert alerts big icon character trigger glow glows interrupt kick break free fear" },
    presets = { "Presets", "presets preset" },
}

-- The panels a setting can be in: the page they're on (a bar's page when
-- none), what a result calls them, the panel itself and the button that
-- opens it (paths from the window), or, for the two that open from an icon,
-- the part to light up instead and what the footer says. stay: opened over
-- whatever page is showing.
local PANELS = {
    text = { page = "look", where = "Health and power text, Set up", frame = "textPanel", open = "prdTextSetUp" },
    icon = { page = "look", where = "Icon details", frame = "iconPanel", open = "iconDetails" },
    presets = { page = "look", where = "Presets", frame = "presetsPanel", open = "presets" },
    combo = { page = "look", where = "Combo points, Set up", frame = "comboSetUp", open = "comboSetUpButton" },
    show = { page = "layout", where = "Show when, by Show the Personal Resource Display", frame = "displayShow", open = "pages.layout.showWhen" },
    hide = { where = "Hide when", frame = "hideWhenPanel", open = "pages.bar.hideWhen" },
    follow = { where = "Follow", frame = "followPanel", open = "pages.bar.follow" },
    spell = { where = "click a spell's icon", frame = "spellPanel", spot = "pages.bar.tray",
        say = "Click a spell's icon on the bar: %s is in the box it opens." },
    dots = { page = "dots", where = "Choose spells", frame = "dotsPanel", open = "pages.dots.choose" },
    profiles = { stay = true, where = "your profile's name, top right", frame = "profilePanel", open = "profileButton" },
    size = { page = "layout", where = "click an icon in the preview", frame = "pages.layout.sizeBox", spot = "pages.layout.box",
        say = "Click an icon in the preview: %s is in the box beside it." },
}

-- The settings ---------------------------------------------------------------------
-- Add(page, name, words, more): page is a page's key, or a list of the bar
-- kinds a bar's setting is on (one result for each). more: panel (above);
-- label, the words on its row when they aren't its name (or a list, any of
-- them); nth, which of a page's rows with that label; target, a path from
-- the window to light up instead of a row; needs, the tick that shows it
-- (first: what the footer says then, if not "Tick ... first"), or only,
-- why it may not show; covers, other labels on its row; reach, how far
-- right its glow goes.
local LIST = {}
local function Add(page, name, words, more)
    local entry = more or {}
    entry.page, entry.name, entry.words = page, name, words
    LIST[#LIST + 1] = entry
end

local ALL = { "cd", "util", "buff", "debuff" }
local COOL = { "cd", "util" }
local AURA = { "buff", "debuff" }
-- In the box a spell's icon opens (label false: a row with no words of its own).
local function Spell(more)
    more = more or {}
    more.panel = "spell"
    return more
end

-- A bar's page.
Add(ALL, "Icon size", "icon icons @size")
Add(ALL, "Icon height", "height tall taller short shorter rectangle stretch squash flat wide @size")
Add(ALL, "Spacing", "icons @spacing")
Add(ALL, "Icons per row", "per row rows across columns column wrap width how many count line")
Add({ "cd", "util", "buff" }, "Show spell names", "name names label labels title words under @hide",
    { needs = "Only show missing" })
Add(ALL, "Show countdown numbers", "@timer digits text @hide")
Add(COOL, "Show buff and debuff time", "aura auras buff debuff time duration gold edge dot dots uptime active")
Add(COOL, "When ready", "ready available usable off cooldown @hide dim")
Add(COOL, "On cooldown", "cooldown cd recharge recharging used @hide dim")
Add(COOL, "Dim when you can't cast it", "dim darken darker usable unusable range out of range mana rage energy cant cast @grey")
Add(COOL, "Dimmed icons", "dim dimmed darkness dark see through transparent transparency alpha opacity")
Add(COOL, "Show the global cooldown", "gcd global cooldown swipe spin spinner")
Add(COOL, "Glow for more procs", "@glow procs reactive overpower revenge execute riposte counterattack")
Add(COOL, "Keep colour", "@colour keep color @grey cooldown")
Add(COOL, "Close gaps", "close gaps gap hidden collapse shift empty spots @spacing")
Add(COOL, "Show only when I can't afford it", "afford cant cost mana rage energy power resource short only missing @hide")
Add({ "cd", "util", "debuff" }, "Swap with my form", "form forms swap switch change stance stances stealth shapeshift bear cat prowl",
    { only = "It shows once you know a form or stance, like Stealth or Bear Form." })
Add(AURA, "Show missing icons greyed", "missing absent reminder not up @grey",
    { label = { "Show missing buffs greyed", "Show missing debuffs greyed", "Show missing icons greyed" } })
Add({ "debuff" }, "Keep them greyed with no target", "no target targetless keep @grey missing",
    { needs = { "Show missing debuffs greyed", "Show missing icons greyed" } })
Add({ "debuff" }, "Show cooldowns while missing", "cooldown cooldowns missing greyed rotation spell no debuff primal bite",
    { needs = { "Show missing debuffs greyed", "Show missing icons greyed" } })
Add({ "buff" }, "Only show missing", "missing only reminder absent not up @hide")
Add({ "buff" }, "Hide with my pet", "pet pets demon minion summon summoned @hide", { label = "Hide w/ pet" })
Add({ "buff" }, "Only in instances", "instance instances dungeon dungeons raid raids battleground battlegrounds bg pvp inside @hide")
Add(AURA, "In colour", "@colour missing not greyed")
Add(AURA, "Show keybinds", "@keybind debuff buff icons")
Add({ "debuff" }, "Light up for anyone's debuffs", "anyone anyones others other players raid group party any caster shared")
Add({ "debuff" }, "Watch", "focus target watch fear sheep polymorph second enemy unit")
Add(AURA, "Show your debuffs on you", "self me you my player harmful own debuffs on me")
Add(ALL, "Out of combat", "@combat @hide fade faded invisible")
Add(ALL, "Hide when", "hide hidden mounted mount flight path taxi resting rest inn city no target form stance stealth",
    { label = "Hide when", target = "pages.bar.hideWhen" })
Add(ALL, "Grow", "grow direction centre center middle left right align alignment @spot")
Add(ALL, "New rows", "rows row wrap below above second new line up down direction")
Add({ "debuff" }, "Tick count", "ticks tick count counting dot dots @spot",
    { only = "Tick Count ticks on a debuff's row first: the tick count's choices show under the options." })
Add({ "debuff" }, "Start at 1", "ticks count from one zero start first",
    { only = "Tick Count ticks on a debuff's row first: the tick count's choices show under the options." })
Add({ "debuff" }, "On the edge", "edge border ticks count outside half",
    { only = "Tick Count ticks on a debuff's row first: the tick count's choices show under the options." })
Add({ "debuff" }, "Tick count size", "ticks count @size", { label = "Size",
    only = "Tick Count ticks on a debuff's row first: the tick count's choices show under the options." })
Add({ "debuff" }, "Tick count colour", "ticks count @colour", { label = "Colour",
    only = "Tick Count ticks on a debuff's row first: the tick count's choices show under the options." })
Add(COOL, "Show items", "items item trinkets trinket potions potion bandages consumables gear equipment list")
Add(COOL, "Show all ranks", "ranks rank lower downrank down rank list")
Add(ALL, "Ticked only", "ticked chosen picked selected list filter only mine")
Add({ "buff" }, "Weapon enchants", "firestone weapon enchant enchants poison poisons oil oils sharpening stone imbue main off hand",
    { label = { "Main hand enchant", "Off hand enchant" } })
Add(ALL, "Add a bar", "add extra another second third new more bars cooldowns 2 utility 2 buffs 2 debuffs 2 create",
    { stay = true, target = "addBar", only = "Tick a spell onto the bar first: + Add a bar shows under it in the list." })

-- The box a spell's icon opens on a bar's page.
Add(ALL, "Its own font", "@font countdown numbers per spell this spell one spell", Spell({ label = "Font" }))
Add(ALL, "Its own countdown size", "@size @timer per spell this spell one spell", Spell({ label = "Size", covers = { "Its own" } }))
Add(ALL, "Its own icon size", "icon @size per spell this spell one spell single", Spell({ label = "Icon size" }))
Add(ALL, "Only with talent", "talent talents spec specs build taken picked only with hide with @hide", Spell({ label = "Talent" }))
Add(AURA, "Glow when missing", "@glow missing absent reminder fell off gone", Spell())
Add({ "buff" }, "Only when missing", "missing only reminder absent not up @hide", Spell())
Add({ "buff" }, "Hide with my pet", "pet pets demon minion summon @hide", Spell({ label = "Hide with my pet" }))
Add({ "buff" }, "Only in instances", "instance instances dungeon raid battleground bg pvp inside @hide", Spell())
Add({ "buff" }, "Show each proc", "each every copy copies twice both two double dual weapons crusader holy strength proc procs", Spell())
Add({ "buff" }, "Hide in BGs", "battleground battlegrounds bg bgs pvp warsong arathi alterac hide find minerals herbs tracking @hide", Spell())
Add({ "cd", "util", "debuff" }, "Count ticks", "ticks tick count counting dot dots hot hots number", Spell())
Add(AURA, "Glow while active", "@glow active up running on proc procs", Spell())
Add(AURA, "Glow size", "@glow @size active", Spell())
Add({ "buff" }, "Glow my action bars", "@glow action bar bars button buttons proc ability spell up active",
    Spell({ label = "Action bars" }))
Add(COOL, "Show reagent count", "reagent reagents count components component items left how many soul shard shards", Spell())
Add({ "buff" }, "Others only", "others other players hand blessing given on others", Spell())
Add(COOL, "Show the trap I last laid", "trap traps hunter laid last freezing frost immolation explosive", Spell())
Add(COOL, "Lit in any stance", "stance stances form any battle defensive berserker lit warrior", Spell())
Add(COOL, "Cooldown only", "cooldown only no aura buff debuff time ignore", Spell())
Add(COOL, "Ignore range", "range out of range red tint far melee distance ignore", Spell())
Add({ "cd", "util", "debuff" }, "Glow when ready", "glow ready off cooldown available usable devouring plague missing resist", Spell())
Add(COOL, "Whole bar","range out of range red tint far melee distance ignore whole bar every icon", Spell())
Add(COOL, "Combo points", "combo points point cp finisher builder light lit up rogue druid eviscerate rip minimum or less more fewer", Spell())
Add(COOL, "Health", "health hp percent execute low target light lit up below under over above high", Spell())
Add(COOL, "Mana", "mana percent low evocation light lit up below under over above high", Spell())
Add(COOL, "Stacks", "stacks stack count sunder armor lacerate debuff enough grey light lit up", Spell())
Add(COOL, "Target missing this buff", "buff buffing missing target friendly blessing fortitude intellect mark light lit up", Spell())
Add(COOL, "Not if PvP flagged", "pvp flag flagged buff target", Spell())
Add(COOL, "Only for", "class classes buff blessing target paladin", Spell())
Add(COOL, "Target casting something I can interrupt", "interrupt kick pummel cast casting light lit up target", Spell())
Add(AURA, "Play a sound", "@sound aura gained gain lands applied apply proc starts", Spell())
Add({ "buff" }, "Mine only", "mine my own only cast by me @sound", Spell())
Add(AURA, "Sound when the buff ends", "@sound expire expires expired expiring end ends ending fade fades drop drops falls off gone"
    .. " removed runs out debuff", Spell({ label = { "Sound when the buff ends", "Sound when the debuff ends" } }))
Add(COOL, "Tick count spot", "ticks count @spot", Spell({ label = false }))
Add(COOL, "Start at 1", "ticks count from one zero start first", Spell())
Add(COOL, "On the edge", "edge border ticks count outside half", Spell())
Add(COOL, "Tick count size", "ticks count @size", Spell({ label = "Count size" }))
Add(COOL, "Tick count colour", "ticks count @colour", Spell({ label = "Colour" }))
Add(AURA, "Warn at", "warn warning low time running out expire expiring seconds alert refresh reapply", Spell())
Add(AURA, "Dim until Warn at", "dim until warn @grey fade faded", Spell())
Add(AURA, "Colour by time left", "@colour time left running out expire red yellow green", Spell())

-- Hide when, beside a bar's Out of combat.
Add(ALL, "Mounted", "mount mounted riding horse @hide", { panel = "hide" })
Add(ALL, "On a flight path", "flight path taxi flying gryphon wyvern @hide", { panel = "hide" })
Add(ALL, "Resting", "rest resting inn city town @hide", { panel = "hide" })
Add(ALL, "No target", "no target targetless nothing targeted @hide", { panel = "hide" })
Add(ALL, "No attackable target", "no attackable target enemy hostile friendly dead corpse @hide", { panel = "hide" })
Add(ALL, "Target out of range", "target out of range reach distance far close yards @hide",
    { panel = "hide", only = "Only on bars with spells: not Buffs or Debuffs." })
Add(ALL, "In a form", "form forms stance stances stealth shapeshift bear cat travel ghost wolf @hide",
    { panel = "hide", label = "In a form", only = "Only for classes with forms or stances." })
Add(ALL, "Hide when any or all", "any all of these match @hide", { panel = "hide", label = "Hide when", nth = 2 })
Add(ALL, "Show in full on mouseover", "mouse mouseover hover over cursor faded full @hide", { panel = "hide" })
Add(ALL, "In combat", "combat fight hide fade in combat hidden during @hide", { panel = "hide" })
-- Follow, beside New rows.
Add(AURA, "Follow my cursor", "follow cursor mouse pointer move with stick buffs at cursor @move", { panel = "follow" })
Add(COOL, "By my focus's nameplate", "focus nameplate plate kick interrupt counterspell pummel bar beside @move",
    { panel = "follow" })
Add(COOL, "Which side of the nameplate", "side above below left right focus nameplate @spot",
    { panel = "follow", label = "Side", needs = "By my focus's nameplate" })
Add(ALL, "How far it sits", "right left up down offset distance pixels away from cursor nameplate @spot",
    { panel = "follow", label = { "Right", "Up" } })

-- Look.
Add("look", "Design", "design style bars tracked glass split outline block shape")
Add("look", "Bar colour", "@colour tracked bars bar class", { label = "Colour" })
Add("look", "Colour fade", "@colour fade gradient deeper lighter shading")
Add("look", "Border", "border borders outline edge edges frame black icon icons")
Add("look", "Shadow", "shadow shadows drop dark behind")
Add("look", "Apply this look to the Cooldown Manager", "skin restyle blizzard cooldown manager essential utility square icons")
Add("look", "Apply this look to the Personal Resource Display", "skin restyle @resource")
Add("look", "Tidy extra mana bar", "extra mana second druid tidy shapeshift @hide")
Add("look", "Combo points", "combo points cp cps rogue cat druid segments")
Add("look", "Hide spent flash", "spent flash energy rage mana drop power animation @hide")
Add("look", "Show energy bar in other forms", "energy druid bear caster form forms other",
    { only = "Druids only: their energy under the display in caster, bear and other forms." })
Add("look", "Keybinds on icons", "@keybind on icons")
Add("look", "Blizzard look", "@keybind blizzard plain own look")
Add("look", "Keybind spot", "@keybind @spot bottom top", { target = "keyPlace" })
Add("look", "Keybind size", "@keybind @size", { label = "Size" })
Add("look", "Font", "@font numbers")
Add("look", "Texture", "texture textures bar bars statusbar flat classic raid skills")
Add("look", "Darkness", "dark darkness background empty black see through")
Add("look", "Thick edges", "thick thicker edge edges border borders outline 2px")
Add("look", "Health and power text", "@resource text numbers number values percent")
Add("look", "Each bar", "each bar tracked bars own colour color @colour one by one druid cat bear form energy rage mana power", { label = "Each bar" })
Add("look", "Ready glow", "@glow ready gold edge proc")
Add("look", "Window accent", "window accent theme orange blue teal purple green @colour")
Add("look", "Look presets", "presets preset look clean bold minimal classic one click quick setup keep mine",
    { panel = "presets", label = "Presets", covers = { "Font", "Colour", "Also turn on", "Keybinds on icons", "Health and power text",
        "The look on Blizzard's bars", "Your own cast bar", "Cast bar tick marks", "Cast bar latency", "Combo points",
        "Energy bar in other forms", "Tidy extra mana bar" } })

-- Icon details, from the Look page.
Add("look", "Icon shape", "icon icons shape square blizzard round zoom crop", { panel = "icon", label = "Icons" })
Add("look", "Swipe colour", "swipe spiral overlay dark cooldown clock @colour", { panel = "icon", label = "Swipe" })
Add("look", "Swipe see-through", "swipe see through transparent transparency alpha opacity", { panel = "icon", label = "See-through" })
Add("look", "Countdown size", "@timer @size", { panel = "icon", label = "Size", covers = { "Countdown" } })
Add("look", "Countdown colour", "@timer @colour", { panel = "icon", label = "Colour" })
Add("look", "Countdown spot", "@timer @spot", { panel = "icon", label = "Spot" })
Add("look", "Countdown text", "@timer format minutes seconds mm ss", { panel = "icon", label = "Text" })
Add("look", "Countdown outline", "@timer outline shadow border thick thin bold heavy stroke", { panel = "icon", label = "Outline" })
Add("look", "Colour by time left on every icon", "@timer @colour red yellow green running out ends ending time left",
    { panel = "icon", label = "Colours" })
Add("look", "Countdown decimals", "@timer decimals tenths seconds 2.3 point milliseconds precise exact", { panel = "icon", label = "Decimals" })
Add("look", "Edge line", "edge line border swipe bright", { panel = "icon" })
Add("look", "Big stacks in the middle", "stacks stack charges count counts big middle centre center", { panel = "icon" })
Add("look", "Key press glow", "@keybind press pressed keypress click clicked @glow", { panel = "icon" })
Add("look", "Totem time", "totem totems shaman time timer", { panel = "icon" })
Add("look", "Click a buff to cast it", "click cast buff missing recast inner fire self buff button mouse", { panel = "icon" })
Add("look", "Tooltips on icons","tooltip tooltips tip hover mouse over spell description info name", { panel = "icon" })
Add("look", "Tooltips in combat", "tooltip tooltips tip hover @combat", { panel = "icon", label = "In combat too",
    needs = "Tooltips on icons" })

-- Health and power text, from the Look page.
Add("look", "Which bar's text", "bar health power mana energy extra which", { panel = "text", label = "Bar" })
Add("look", "Where the text goes", "@spot centre center left right off @resource text",
    { panel = "text", label = { "Health", "Power", "Extra mana", "Energy" } })
Add("look", "What the text shows", "value max percent percentage format number numbers absorbs incoming heals @resource text",
    { panel = "text", label = { "Centre", "Left", "Right" }, only = "Pick Centre or Left and right for that bar first." })
Add("look", "Text size", "@size @resource text", { panel = "text", label = "Size" })
Add("look", "Numbers", "numbers number short long thousands k format 4.3k", { panel = "text" })
Add("look", "Text font", "@font @resource", { panel = "text", label = "Font" })
Add("look", "Colour by amount", "@colour health power text red green low", { panel = "text" })
Add("look", "Show queued swing cost", "queue queued swing heroic strike maul cleave raptor rage cost next", { panel = "text" })
Add("look", "Show queued spell", "queue queued next cast spell icon", { panel = "text" })
Add("look", "Highlight power", "@colour highlight power rage energy mana level threshold 60 stand out", { panel = "text" })
Add("look", "Show spell cost", "spell cost costs casts left oom mana power form shift count marks", { panel = "text" })
Add("look", "Highlight power levels", "highlight power rage energy mana level levels threshold percent 30 60 80 colours",
    { panel = "text", label = "At", covers = { "Level 1", "Level 2", "Level 3", "Own colour at full" },
        only = "Tick Highlight power first, then click Levels beside it." })
Add("look", "Highlight power glow", "highlight power rage glow pulse edge stand out", { panel = "text", label = "Glow",
    only = "Tick Highlight power first, then click Levels beside it." })
Add("look", "Vertical power bar", "vertical power bar standing upright column side", { panel = "text" })
Add("look", "Vertical power bar side", "vertical side left right", { panel = "text", label = "Side" })
Add("look", "Vertical power bar width", "vertical width wide thin @size", { panel = "text", label = "Width" })
Add("look", "Vertical power bar height", "vertical height tall @size", { panel = "text", label = "Height" })
Add("look", "Hide the flat bar", "flat bar hide vertical power", { panel = "text" })

-- Combo points' Set up, from the Look page.
Add("look", "Combo points height", "combo points cp height tall @size", { panel = "combo", label = "Height" })
Add("look", "Combo points spot", "combo points cp below above under over @spot", { panel = "combo", label = "Spot" })
Add("look", "Combo points column", "combo points cp vertical column beside", { panel = "combo", label = "Vertical" })
Add("look", "Combo points side", "combo points cp side left right", { panel = "combo", label = "Side" })

-- Layout.
Add("layout", "Pick a layout", "layout layouts pyramid wide centre center stack even sides twin funnel around display",
    { target = "pages.layout.cards.1" })
Add("layout", "Line up", "line up layout on off turn around display", { label = { "Line up", "Turn off" } })
Add("layout", "Reset layout", "reset default start over", { label = "Reset", nth = 1 })
Add("layout", "Undo", "undo back revert put back", { only = "Undo shows once you've picked a layout or used Reset." })
Add("layout", "Unlock bars", "unlock lock @move", { label = { "Unlock bars", "Lock bars" } })
Add("layout", "Unlock all", "unlock lock all everything edit mode layout mode procs dots pulse shield @move", { target = "unlockAll" })
Add("layout", "Reset positions", "reset positions default home action bar back")
if not ns.RETAIL then Add("layout", "Find a debuff to track", "find search debuff track add", { target = "pages.layout.search" }) end
Add("layout", "Move a bar by numbers", "numbers x y coordinates exact nudge offset pixel pixels @move",
    { target = "pages.layout.move", needs = { "Unlock bars", "Lock bars" },
        first = "Click Unlock bars first: the numbers show while your bars are unlocked." })
Add("layout", "My layouts", "my layouts save saved own named restore")
Add("layout", "Move the cast bar among my rows", "cast castbar swing timer row rows order up down arrows above below under over @move",
    { target = "pages.layout.castRow", only = "Your cast bar has a row here while it's on and not dragged anywhere or at Blizzard's spot." })
Add("layout", "Show the Personal Resource Display", "@resource show on off nameplate")
Add("layout", "Show health bar when low", "@resource health hp low under percent only hide fade when", { panel = "show", label = "Health" })
Add("layout", "Show power bar when low or high", "@resource power mana rage energy low under over percent only hide fade when",
    { panel = "show", label = "Power" })
Add("layout", "Health bar percent", "@resource health hp low under percent", { panel = "show", label = "Percent", nth = 1 })
Add("layout", "Power bar percent", "@resource power mana rage energy under over percent", { panel = "show", label = "Percent", nth = 2 })
Add("layout", "Match the display to my rows", "match width wide widest pick choose which row @resource rows same")
Add("layout", "Live preview", "live preview show")
Add("layout", "Row spacing", "rows row @spacing vertical")
Add("layout", "Icon spacing", "icons icon @spacing")
Add("layout", "All bars", "all bars @size every")
Add("layout", "Show grow arrows", "grow arrows arrow direction")
Add("layout", "Snap to grid", "snap grid line up lineup align alignment @move")
Add("layout", "Grid size", "grid snap @size squares", { needs = "Snap to grid" })
Add("layout", "Move the stack on its own", "stack own handle @resource anchor @move")
Add("layout", "Close up empty rows", "close empty rows @spacing collapse")
Add("layout", "Own display width", "width wide @resource own")
Add("layout", "Display width", "width wide @resource @size", { needs = "Own display width" })
Add("layout", "One bar's icon size", "bar icons @size preview click", { panel = "size", label = "Size" })

-- Cast bar.
Add("cast", "Show my cast bar under the resource display", "cast bar castbar casting show on off")
Add("cast", "Swing timer in this spot", "swing swings timer melee auto attack auto shot ranged weapon")
Add("cast", "Always show", "swing always show empty between", { needs = "Swing timer in this spot" })
Add("cast", "Melee weaving","melee auto shot autoshot weave weaving raptor strike hunter swing both split",
    { needs = "Swing timer in this spot" })
Add("cast", "Own width", "width wide own @size")
Add("cast", "Cast bar width", "width wide @size", { target = "pages.cast.barWidth", needs = "Own width" })
Add("cast", "Above the resource display", "above over top @resource @spot")
Add("cast", "Drag it anywhere", "drag anywhere free @move")
Add("cast", "At Blizzard's spot", "blizzard blizzards own spot default @spot")
Add("cast", "Cast colour", "@colour cast")
Add("cast", "Swing colour", "@colour swing")
Add("cast", "Height", "height tall @size")
Add("cast", "Cast bar gap", "@spacing @resource flush touching together close", { label = "Gap" })
Add("cast", "Icon", "icon icons spell picture")
Add("cast", "Name", "name names spell text")
Add("cast", "Time left", "time left @timer")
Add("cast", "Time format", "time format total left seconds @timer", { target = "pages.cast.timeFormat" })
Add("cast", "Text size", "text @size name time")
Add("cast", "Crafting: time left for the batch", "crafting craft batch create all professions profession time left")
Add("cast", "Tick marks on channelled spells", "ticks tick marks channel channelled channeled channeling drain life mind flay arcane missiles")
Add("cast", "Tick sound", "ticks tick @sound channel", { label = "Sound", needs = "Tick marks on channelled spells" })
Add("cast", "Tick mark colour", "ticks tick marks @colour", { label = "Colour", nth = 1, needs = "Tick marks on channelled spells" })
Add("cast", "Tick mark style", "ticks tick marks style notches lines", { label = "Style", needs = "Tick marks on channelled spells" })
Add("cast", "Tick mark width", "ticks tick marks width thin thick @size", { label = "Width", needs = "Tick marks on channelled spells" })
Add("cast", "Latency on the bar", "latency lag ping ms spell queue window")
Add("cast", "Show ms", "latency lag ping ms milliseconds", { needs = "Latency on the bar" })
Add("cast", "Latency colour", "latency lag @colour", { label = "Colour", nth = 2, needs = "Latency on the bar" })

-- General.
Add("general", "Use my bars", "bars on off enable disable use addon my own")
Add("general", "Group one-at-a-time spells", "group seal seals aura auras aspect aspects curse curses sting stings judgement judgment families")
Add("general", "Stay hidden with an enemy targeted", "hidden target enemy @hide stay")
Add("general", "Swap to my next ammo", "ammo arrows arrow bullets shot hunter quiver swap",
    { only = "Only for classes that use ammo, like hunters." })
Add("general", "Show the minimap button", "minimap map button icon")
Add("general", "Free-floating", "minimap button free floating anywhere @move")
Add("general", "Window size", "window @size this", { label = "Size" })
Add("general", "Tell me when an update is out", "update updates new version notice notify")
Add("general", "No What's new pop-up", "whats new popup pop up notes changelog")
Add("general", "Take the tour", "tour help tutorial guide walkthrough start")
Add("general", "Discord", "discord help support bug bugs ideas chat")
Add("general", "EraUI", "eraui era ui", { label = "EraUI" })
-- (Not on retail: they're Forever's.)
if not ns.RETAIL then
Add("presets", "Presets for every spec", "presets preset setups setup spec specs class classes build builds ready made website site import share",
    { target = "nav.presets" })
Add("presets", "Official presets", "official presets preset spec specs class classes ready made setups website site")
Add("presets", "Community setups", "community setups setup players shared share strings import website site")
end

-- Raid Timers.
Add("raid", "Pull and start countdown", "pull pulltimer countdown start @timer")
Add("raid", "Pull timer colour", "pull countdown @colour", { label = "Colour", nth = 1 })
Add("raid", "Countdown numbers", "numbers number gold white pull countdown big", { label = "Numbers" })
Add("raid", "Bar size", "pull countdown bar @size")
Add("raid", "Number size", "pull countdown numbers number @size")
Add("raid", "Boss cast bars", "boss bosses cast casts castbar interrupt kick")
Add("raid", "Boss cast bar colour", "boss cast @colour", { label = "Colour", nth = 2 })
Add("raid", "Raid warnings and boss emotes", "raid warning warnings boss emote emotes rw text messages")
Add("raid", "Warning font", "raid warning emote @font", { label = "Font" })
Add("raid", "Outline", "outline outlined thick text raid warning emote")
Add("raid", "Warning shadow", "shadow raid warning emote text", { label = "Shadow" })
Add("raid", "Warning colour", "raid warning warnings @colour", { label = "Warnings" })
Add("raid", "Emote colour", "boss emote emotes @colour", { label = "Emotes" })
Add("raid", "Warning size", "raid warning @size")
Add("raid", "Emote size", "boss emote @size")
Add("raid", "All sizes", "all sizes every @size")

-- Cooldown pulse.
Add("pulse", "Pulse an icon when a cooldown is ready", "pulse flash icon ready cooldown middle screen center centre alert")
Add("pulse", "Quick or long", "quick long edit style kind", { label = "Edit" })
Add("pulse", "Pulse size", "pulse @size", { label = "Size" })
Add("pulse", "Shows for", "shows for how long duration time seconds length")
Add("pulse", "Pulse sound", "pulse @sound", { label = "Sound" })
Add("pulse", "See-through", "see through transparent transparency alpha opacity")
Add("pulse", "Grows to", "grows grow zoom @size animation")
Add("pulse", "Pulse border", "border borders edge thin thick none", { label = "Border" })
Add("pulse", "Pulse shadow", "shadow shadows drop dark behind", { label = "Shadow" })
Add("pulse", "Trinkets and potions too", "trinket trinkets potion potions items item")
Add("pulse", "Procs too", "procs proc reactive")
Add("pulse", "Early resets too", "early reset resets refresh refreshed")
Add("pulse", "Sound on procs", "procs proc @sound")
Add("pulse", "Play at Master volume", "master volume loud muted sound effects off @sound")
Add("pulse", "Which cooldowns pulse", "which cooldowns spells list tick choose pet pets", { label = "Which cooldowns" })
Add("pulse", "Move the pulse", "@move pulse", { label = "Move" })

-- Totems (shamans).
Add("totems", "Show the Totems bar", "totem totems bar show on off")
Add("totems", "Red when out of range", "range out of range red far away distance")
Add("totems", "Totem icon size", "totem icon @size", { label = "Icon size" })
Add("totems", "Totem icon height", "totem icon height tall @size", { label = "Icon height" })
Add("totems", "Totem spacing", "totem @spacing", { label = "Spacing" })
Add("totems", "Totems per row", "totem per row across columns", { label = "Icons per row" })
Add("totems", "Totem countdown numbers", "totem @timer", { label = "Show countdown numbers" })
Add("totems", "Show totem names", "totem names name label")
Add("totems", "Stack it with my bars", "stack layout bars rows with")
Add("totems", "Totems out of combat", "totem @combat @hide", { label = "Out of combat" })
Add("totems", "Totems grow", "totem grow direction left right centre center", { label = "Grow" })
Add("totems", "Totems new rows", "totem rows wrap below above", { label = "New rows" })
Add("totems", "Totem order", "order earth fire water air element elements", { label = "Order" })
Add("totems", "Move the Totems bar", "totem @move", { label = "Move" })

-- Resource fill.
Add("fill", "Fill an icon I can't pay for", "fill liquid mana rage energy afford cant pay cost resource")
Add("fill", "Fill my action bars too", "action bars actionbar buttons fill")
Add("fill", "Fill look", "liquid flat frost ember arcane style look", { label = "Look" })
Add("fill", "Movement", "movement calm normal lively wave waves animation")
Add("fill", "Fill strength", "strength strong bright opacity alpha", { label = "Strength" })
Add("fill", "Fill darkness", "darkness dark empty", { label = "Darkness" })
Add("fill", "Bubbles", "bubbles bubble fizz fizzy froth rising")
Add("fill", "Flash when I can pay", "flash ready afford pay @glow")
Add("fill", "Bright line on the surface", "line surface bright top edge")
Add("fill", "Darken the spell", "darken dark dim spell icon @grey")
Add("fill", "Show what it costs", "cost costs mana rage energy number price")
Add("fill", "Fill colours", "@colour mana rage energy", { label = { "Mana", "Rage", "Energy" } })
Add("fill", "Game's colours", "games game default blizzard colours colors reset @colour")

-- DoTs.
Add("dots", "Show my damage over time spells", "dot dots damage over time on off show")
Add("dots", "Mark the damage on the health bar", "mark band health bar target damage")
Add("dots", "Bright line at the band's edge", "bright line edge band")
Add("dots", "Skull when it is enough", "skull enough kill lethal dies dead")
Add("dots", "List the spells", "dot dots damage over time list rows spells")
Add("dots", "Show the damage left", "damage left numbers number")
Add("dots", "DoT countdown numbers", "dot @timer", { label = "Show countdown numbers" })
Add("dots", "List the ones a hit sets off", "procs proc hit sets off ignite deep wounds")
Add("dots", "Mark other players' spells too", "others other players party raid group")
Add("dots", "Mark it on nameplates too", "nameplate nameplates plates enemy")
Add("dots", "Amber as it runs out", "amber orange running out expire expiring warn @colour")
Add("dots", "Band strength", "band strength strong opacity alpha bright", { label = "Strength" })
Add("dots", "DoT icon size", "dot icon @size", { label = "Icon size" })
Add("dots", "Row height", "row rows height tall @size")
Add("dots", "DoT spacing", "dot @spacing", { label = "Spacing" })
Add("dots", "Per column", "per column columns rows how many")
Add("dots", "DoTs grow", "dot grow direction left right centre center", { label = "Grow" })
Add("dots", "DoTs new rows", "dot rows wrap below above", { label = "New rows" })
Add("dots", "DoTs out of combat", "dot @combat @hide", { label = "Out of combat" })
Add("dots", "Move the DoTs list", "dot dots list @move reset", { label = "Place" })
Add("dots", "Band colour", "band @colour", { label = "Band" })
Add("dots", "Line colour", "line @colour", { label = "Line" })
Add("dots", "Choose spells", "choose which spells untick dot dots list", { panel = "dots", label = "Which spells" })
Add("announce", "Say in", "chat announce where channel say", { label = "Say in", covers = { "Say" } })
Add("announce", "Yell", "yell shout chat announce dungeon", { label = "Yell" })
Add("announce", "Emote", "emote emotes /e chat announce dungeon", { label = "Emote" })
Add("announce", "Party", "party group chat announce", { label = "Party" })
Add("announce", "Raid", "raid chat announce", { label = "Raid" })
Add("announce", "When cast", "words wording message line text custom own used cast announce", { label = "When cast" })
Add("announce", "When ready", "words wording message line text custom own ready cooldown announce", { label = "When ready" })
Add("announce", "Add a spell", "add spell own custom extra missing name type announce", { label = "YOUR SPELLS" })
Add("announce", "When I'm sapped", "sap sapped rogue stun cc crowd control announce", { label = "When I'm sapped" })
-- (Every class's spells on the list: the page shows only yours, AnnouncePage.lua.)
local announced = {}
for _, list in pairs(ns.ANNOUNCE_SPELLS or {}) do for _, name in ipairs(list) do announced[#announced + 1] = name end end
for _, list in pairs(ns.ANNOUNCE_PORTALS or {}) do for _, name in ipairs(list) do announced[#announced + 1] = name end end
Add("announce", "Your spells", "spell spells innervate rebirth kick counterspell cooldown used ready announce", { label = "YOUR SPELLS", covers = announced })
-- Proc alerts (23 Dec 2026): every class's procs (the page shows only yours, ProcAlerts.lua).
local procNames = {}
for _, list in pairs(ns.ProcAlerts and ns.ProcAlerts.LISTS or {}) do for _, proc in ipairs(list) do procNames[#procNames + 1] = proc.name end end
Add("procs", "Show proc alerts", "proc procs alert alerts on show big icon", { label = "Show proc alerts" })
Add("procs", "Play a sound", "sound chime proc alert", { label = "Play a sound" })
Add("procs", "Size", "size big small bigger smaller proc alert", { label = "Size" })
Add("procs", "Glow", "glow proc edge gold off less none proc alert", { label = "Glow" })
Add("procs", "Place and size each icon", "each own size place spot spread apart separate bigger smaller different scroll resize drag proc alert", { label = "Place and size each icon" })
Add("procs", "Each character its own", "character characters alt alts own per profile separate proc alert", { label = "Each character its own" })
Add("procs", "Move the alerts", "move drag place where position proc alert", { label = "Show proc alerts" })
-- Trigger glows (29 Dec 2026), in their own column at the top.
Add("procs", "Interrupt glow", "interrupt kick pummel shield bash earth shock counterspell spell lock silence feral charge glow trigger cast casting", { label = "Interrupt" })
Add("procs", "Break free glow", "break free will forsaken blink berserker rage fear feared charm stun stunned sleep glow trigger control", { label = "Break free" })
Add("procs", "Dispel glow", "dispel cure cleanse purify remove curse lesser poison disease magic abolish decurse debuff glow trigger", { label = "Dispel" })
Add("procs", "On action bars", "action bar bars buttons glow trigger interrupt break free", { label = "On action bars" })
Add("procs", "Your procs", "proc procs clearcasting overpower riposte shadow trance enrage", { label = "YOUR PROCS", covers = procNames })
Add("procs", "Purge on target", "purge dispel magic devour steal stealable target enemy buff alert", { label = "YOUR PROCS" })
-- Debuffs on you (26 Dec 2026): a tick for each type.
local debuffNames = {}
for _, debuff in ipairs(ns.ProcAlerts and ns.ProcAlerts.DEBUFFS or {}) do debuffNames[#debuffNames + 1] = debuff.name end
Add("procs", "Debuffs on you", "debuff debuffs type magic curse disease poison dispel cleanse decurse alert on me", { label = "DEBUFFS ON YOU", covers = debuffNames })
-- Shield arc (28 Dec 2026): priests and mages only, so only listed for them.
if ns.ShieldArc and ns.ShieldArc:ForMe() then
    Add("procs", "Shield arc", "shield absorb absorbs power word ice barrier mana ward priest mage curve arc crescent", { label = "Show shield arc" })
    Add("procs", "Shield arc amount", "amount number shield absorb text arc", { label = "Show the amount" })
    Add("procs", "Faint outline", "outline faint ghost track empty behind where it was shield arc", { label = "Faint outline" })
    Add("procs", "Shield arc look", "look style design crescent arc ring wings orb crest halo bar shards preview shield", { label = "Look" })
    if ns.ShieldArc:Class() == "PRIEST" then
        Add("procs", "Shadow in Shadowform", "shadow shadowform form purple smoke priest shield arc", { label = "Shadow in Shadowform" })
    end
    Add("procs", "Shield arc theme", "theme @colour holy gold shadow arcane frost fire ice flame purple blue shield arc", { label = "Theme" })
    Add("procs", "Full shield arc", "full max health biggest shield arc scale", { label = "Full" })
    Add("procs", "Move the shield arc", "move drag place where position shield arc", { label = "Show shield arc" })
end

-- Profiles, from your profile's name in the title bar.
Add("profiles", "Profiles", "profile profiles switch change character characters alt alts", { panel = "profiles", label = "Profiles" })
Add("profiles", "Use on all characters", "profile all characters account alts every", { panel = "profiles" })
Add("profiles", "New profile", "profile new create make", { panel = "profiles", label = "New" })
Add("profiles", "Copy profile", "profile copy duplicate clone", { panel = "profiles", label = "Copy" })
Add("profiles", "Rename profile", "profile rename name", { panel = "profiles", label = "Rename" })
Add("profiles", "Import a profile", "import string paste code profile setup", { panel = "profiles", label = "Import" })
Add("profiles", "Share my profile", "share export string copy code send friend profile", { panel = "profiles", label = "Share" })
Add("profiles", "Find presets", "presets preset website site setups spec", { panel = "profiles" })
Add("profiles", "Positions per profile", "positions position profile own layout", { panel = "profiles" })
Add("profiles", "Bar options per profile", "options settings profile own bar bars", { panel = "profiles" })
Add("profiles", "Other settings per profile", "other settings everything all profile own health resource cast pulse look",
    { panel = "profiles" })
Add("profiles", "Switch with my talents", "talents talent spec specs dual switch swap automatic", { panel = "profiles" })
Add("profiles", "Roles", "role roles tank healer damage dps heal", { panel = "profiles", label = "Roles" })

-- In the list down the left.
Add("nav", "What's new", "whats new notes changelog changes version update", { stay = true, target = "news" })

-- The index ------------------------------------------------------------------------

local S = {}
ns.Search = S

-- Lower case, no apostrophes, and the words in it.
local function Words(text, into)
    into = into or {}
    for word in tostring(text or ""):lower():gsub("'", ""):gmatch("%w+") do into[#into + 1] = word end
    return into
end

-- With each @name written out.
local function Spelled(words)
    return (tostring(words or ""):gsub("@(%a+)", function(name) return SHARED[name] or name end))
end

-- One entry for each page a setting is on, with its place and its words.
local entries = {}
for _, entry in ipairs(LIST) do
    local pages = type(entry.page) == "table" and entry.page or { entry.page }
    for _, page in ipairs(pages) do
        local one = {}
        for key, value in pairs(entry) do one[key] = value end
        one.page = page
        local panel = one.panel and PANELS[one.panel]
        local named = PAGES[page] and PAGES[page][1]
        if panel and panel.stay then
            one.where = "Profiles" .. ARROW .. panel.where
        elseif panel then
            one.where = (named or "") .. ARROW .. panel.where
        else
            one.where = named or "The list down the left"
        end
        one.title = Words(one.name)
        one.all = Words(one.name)
        Words(Spelled(one.words), one.all)
        Words(PAGES[page] and (PAGES[page][1] .. " " .. PAGES[page][2]), one.all)
        if panel then Words(panel.where, one.all) end
        local labels = type(one.label) == "table" and one.label or one.label == false and {} or { one.label or one.name }
        one.labels = labels
        entries[#entries + 1] = one
    end
end
S.entries, S.PANELS, S.PAGES, S.MOST, S.ROOM = entries, PANELS, PAGES, MOST, ROOM

-- A path from the window ("pages.bar.tray"; a number for a list's place).
local function Path(window, path)
    local at = window
    for part in path:gmatch("[^.]+") do
        if type(at) ~= "table" then return nil end
        at = at[tonumber(part) or part]
    end
    return at
end
S.Path = Path

-- Whether this window has the setting's page: the Totems page for shamans,
-- the pages only there after a full restart, a pop-up's own file.
local function Here(window, entry)
    if entry.page == "profiles" or entry.page == "nav" or ns.BAR_NAMES[entry.page] then return true end
    if not (window.pages and window.pages[entry.page]) then return false end
    local panel = entry.panel and PANELS[entry.panel]
    return not (panel and panel.open == "comboSetUpButton" and not ns.ComboSetUp)
end

-- Does each word typed start a word of these? And the score: a word of the
-- name counts most, the name's first more still.
local function Starts(word, list)
    for i, have in ipairs(list) do
        if have:sub(1, #word) == word then return i end
    end
end

-- The settings matching what's typed, best first, at most `most` (all if
-- nil). window: only its pages, and its page's own first.
function S:Find(text, window, most)
    local typed = Words(text)
    if #typed == 0 then return {} end
    local found = {}
    for order, entry in ipairs(entries) do
        if not window or Here(window, entry) then
            local score = 0
            for _, word in ipairs(typed) do
                local inName = Starts(word, entry.title)
                if inName then
                    score = score + (inName == 1 and 6 or 4) + (entry.title[inName] == word and 1 or 0)
                elseif Starts(word, entry.all) then
                    score = score + 1
                else
                    score = nil
                    break
                end
            end
            if score then
                local selected = window and window.selected
                if selected and (selected == entry.page or ns.BAR_KIND[selected] == entry.page) then score = score + 2 end
                found[#found + 1] = { entry = entry, score = score, order = order }
            end
        end
    end
    table.sort(found, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.order < b.order
    end)
    local list = {}
    for i, hit in ipairs(found) do
        if most and i > most then break end
        list[i] = hit.entry
    end
    return list
end

-- The popular searches this window has, each on the page showing if it's
-- there, else its first page.
function S:Popular(window)
    local selected = window and window.selected
    local list = {}
    for _, name in ipairs(POPULAR) do
        local first, here
        for _, entry in ipairs(entries) do
            if entry.name == name and (not window or Here(window, entry)) then
                first = first or entry
                if selected and (selected == entry.page or ns.BAR_KIND[selected] == entry.page) then
                    here = entry
                    break
                end
            end
        end
        if here or first then list[#list + 1] = here or first end
        if #list >= MOST then break end
    end
    return list
end
S.POPULAR, S.POPULAR_TITLE = POPULAR, POPULAR_TITLE

-- Finding a setting on screen ------------------------------------------------------

-- Inside this frame, however deep.
local function Inside(region, root)
    local at, steps = region, 0
    while at and steps < 60 do
        if at == root then return true end
        at, steps = at.GetParent and at:GetParent() or nil, steps + 1
    end
    return false
end

-- What the setting is in: its page, or its panel once that's open.
function S:Root(window, entry)
    local panel = entry.panel and PANELS[entry.panel]
    if panel then return Path(window, panel.frame) end
    if entry.page == "nav" then return window.navFrame end
    return window.pages[ns.BAR_NAMES[entry.page] and "bar" or entry.page]
end

-- The text on its row in root: the nth with one of its labels, or else the
-- first in sight, or else the first.
local function Labelled(root, labels, nth)
    local wanted = {}
    for _, label in ipairs(labels) do wanted[label:lower()] = true end
    local first, count = nil, 0
    for _, text in ipairs(T.texts) do
        local said = text:GetText()
        if type(said) == "string" and wanted[said:lower()] and Inside(text, root) then
            count = count + 1
            if nth then
                if count == nth then return text end
            else
                if text:IsVisible() then return text end
                first = first or text
            end
        end
    end
    return first
end

-- The part to light up for a setting (the window's own, once its page and
-- panel are open): the frame named, its tick, slider, button or box, or its
-- label alone (then true).
function S:Target(window, entry)
    if entry.target == "addBar" then
        local line = window.navPlus and window.navPlus[entry.page]
        return line
    end
    if entry.target then return Path(window, entry.target) end
    local root = self:Root(window, entry)
    if not root then return nil end
    local text = Labelled(root, entry.labels, entry.nth)
    if not text then return nil end
    local parent = text:GetParent()
    if parent and parent ~= root and (parent.text == text or parent.label == text or parent.placeholder == text) then
        return parent
    end
    return text, true
end

-- In sight in a list that scrolls, if it's in one.
local function IntoView(target)
    local at, steps = target.GetParent and target:GetParent(), 0
    while at and steps < 60 do
        -- (A list of the window's own, T:Scroll: its ScrollTo is ours, not the game's.)
        if at.content and rawget(at, "ScrollTo") then
            local top, from = target:GetTop(), at.content:GetTop()
            if type(top) == "number" and type(from) == "number" then at:ScrollTo(from - top - 8) end
            return
        end
        at, steps = at:GetParent(), steps + 1
    end
end

-- The glow: one, moved to each setting found, full for a moment and then
-- fading out.
local function Glow(window)
    local flash = window.searchFlash
    if flash then return flash end
    flash = CreateFrame("Frame", nil, window, "BackdropTemplate")
    flash:EnableMouse(false)
    flash:Hide()
    T:Flat(flash, T.PANEL, T.BORDER)
    T:Paint(function(accent)
        flash:SetBackdropColor(accent[1], accent[2], accent[3], .22)
        flash:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
    end)
    flash:SetScript("OnUpdate", function(self, elapsed)
        self.left = (self.left or 0) - (elapsed or 0)
        if self.left <= 0 then return self:Hide() end
        local fading = FLASH_TIME - FLASH_FULL
        self:SetAlpha(math.min(1, self.left / fading))
    end)
    window:HookScript("OnHide", function() flash:Hide() end)
    window.searchFlash = flash
    return flash
end

function S:Flash(window, target, alone, reach)
    local flash = Glow(window)
    local owner = alone and target:GetParent() or target
    flash:SetFrameLevel(((owner and owner.GetFrameLevel and owner:GetFrameLevel()) or window:GetFrameLevel()) + 8)
    flash:ClearAllPoints()
    if alone then
        flash:SetPoint("TOPLEFT", target, "TOPLEFT", -6, 6)
        flash:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", -6, -6)
        flash:SetWidth(reach or FLASH_REACH)
    else
        flash:SetPoint("TOPLEFT", target, "TOPLEFT", -5, 5)
        flash:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 5, -5)
    end
    flash.left, flash.target = FLASH_TIME, target
    flash:SetAlpha(1)
    flash:Show()
end

-- Going to a setting: its page (a bar's: the one of its kind showing, else
-- the first), its panel, then its row lit. Says in the footer what to do
-- for one that needs a click on an icon, a tick first, or isn't for you.
function S:Go(window, entry)
    local panel = entry.panel and PANELS[entry.panel]
    local key = panel and panel.page or entry.page
    if ns.BAR_NAMES[key] and ns.BAR_KIND[window.selected] == key then key = window.selected end
    local said = panel and panel.say and panel.say:format(entry.name)
    local stay = entry.stay or (panel and panel.stay)
    if said then window:Say(said) end
    if not stay then window:Select(key) end
    -- Its panel opened by its own button (one over any page left open, as
    -- that button would shut it).
    local frame = panel and Path(window, panel.frame)
    local opener = panel and panel.open and Path(window, panel.open)
    if opener and not (panel.stay and frame and frame:IsShown()) then opener:Click() end
    local target, alone
    if panel and panel.spot then
        target = Path(window, panel.spot)
    else
        target, alone = self:Target(window, entry)
    end
    if not target then return false end
    if not target:IsVisible() then
        -- The tick that shows it, lit instead, or why it isn't there.
        local needs = type(entry.needs) == "table" and entry.needs or entry.needs and { entry.needs }
        local tick, lone
        if needs then tick, lone = self:Target(window, { labels = needs, page = entry.page, panel = entry.panel }) end
        if tick and not tick:IsVisible() then tick = nil end
        window:Say(tick and (entry.first or ("Tick " .. needs[1] .. " first: " .. entry.name .. " shows once it's on.")) or entry.only
            or (entry.name .. " shows once it applies here."))
        window:Refresh()
        if tick then
            IntoView(tick)
            self:Flash(window, tick, lone)
        end
        return true, target
    end
    IntoView(target)
    self:Flash(window, target, alone, entry.reach)
    -- On a page that's off (Theme.lua T:OffLine) its rows are dimmed: the
    -- footer says how to turn it on, unless it's one of its ticks being lit.
    local page = not stay and window.pages and window.pages[key]
    local off = page and page.off
    if off and off.off then
        local own = false
        for _, tick in ipairs(off.ticks) do own = own or target == tick or target:GetParent() == tick end
        if not own then window:Say(off.name .. " is off: click Tick it at the top first.") end
    end
    return true, target
end

-- The box and its results ----------------------------------------------------------

-- Builds the box at the top of the list (nav) and its results, and gives
-- back the room it takes there, for Presets and the bars to go under.
function ns.BuildSearch(window, nav)
    local box = T:Input(nav, "Search settings", 150)
    box:SetPoint("TOPLEFT", BOX.side, -BOX.top)
    box:SetPoint("RIGHT", -BOX.side, 0)
    box:SetHeight(BOX.high)
    box:SetMaxLetters(40)
    window:Hint(box, "Type a word, like sound or bigger, then click a setting to go straight to it. Arrows and Enter work too.")
    window.searchBox = box

    local drop = CreateFrame("Frame", nil, window, "BackdropTemplate")
    drop:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
    drop:SetSize(DROP.width, DROP.row + 2 * DROP.pad)
    drop:SetFrameLevel(window:GetFrameLevel() + DROP_LEVEL)
    drop:EnableMouse(true) -- what's under it isn't clicked by mistake
    T:Flat(drop, T.PANEL, T.CONTROL_BORDER)
    T:Paint(function(accent) drop:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    drop:Hide()
    window.searchDrop = drop
    local nothing = T:Text(drop, "GameFontHighlightSmall", T.MUTED)
    nothing:SetPoint("TOPLEFT", 10, -(DROP.pad + 10))
    nothing:SetText(NOTHING)
    drop.nothing = nothing
    local heading = T:Text(drop, "GameFontNormalSmall", T.MUTED)
    heading:SetPoint("TOPLEFT", 10, -(DROP.pad + 4))
    heading:SetText(POPULAR_TITLE)
    heading:Hide()
    drop.heading = heading

    local rows, shown, lit = {}, {}, 1
    drop.rows = rows
    local function Light(index)
        lit = index
        for i, row in ipairs(rows) do
            local on = i == index and row:IsShown()
            row.fill:SetShown(on)
            row.mark:SetShown(on)
        end
    end
    local function Close()
        drop:Hide()
    end
    local function Go(entry)
        Close()
        box:ClearFocus()
        if entry then S:Go(window, entry) end
    end
    for i = 1, MOST do
        local row = CreateFrame("Button", nil, drop)
        row:SetPoint("TOPLEFT", DROP.pad, -(DROP.pad + (i - 1) * DROP.row))
        row:SetPoint("RIGHT", -DROP.pad, 0)
        row:SetHeight(DROP.row)
        row.fill = row:CreateTexture(nil, "BACKGROUND")
        row.fill:SetAllPoints()
        T:Fill(row.fill, T.SELECTED)
        row.mark = row:CreateTexture(nil, "ARTWORK")
        row.mark:SetPoint("TOPLEFT")
        row.mark:SetPoint("BOTTOMLEFT")
        row.mark:SetWidth(3)
        T:Paint(function(accent) T:Fill(row.mark, accent) end)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, .04)
        row.name = T:Text(row, "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 10, -4)
        row.name:SetPoint("RIGHT", -8, 0)
        row.name:SetWordWrap(false)
        row.where = T:Text(row, "GameFontHighlightSmall", T.MUTED)
        row.where:SetPoint("TOPLEFT", 10, -18)
        row.where:SetPoint("RIGHT", -8, 0)
        row.where:SetWordWrap(false)
        row:SetScript("OnClick", function(self) Go(self.entry) end)
        row:SetScript("OnEnter", function() Light(i) end)
        row:Hide()
        rows[i] = row
    end

    -- What's typed: its matches, the first lit. Nothing typed: the popular
    -- searches while the box has the keys, else the list closes.
    local function Update()
        local text = box:GetText() or ""
        local popular = not text:find("%w")
        if popular and not (box.HasFocus and box:HasFocus()) then
            shown = {}
            return Close()
        end
        shown = popular and S:Popular(window) or S:Find(text, window, MOST)
        local top = popular and HEAD or 0
        heading:SetShown(popular)
        for i, row in ipairs(rows) do
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", DROP.pad, -(DROP.pad + top + (i - 1) * DROP.row))
            row:SetPoint("RIGHT", -DROP.pad, 0)
            local entry = shown[i]
            row.entry = entry
            row:SetShown(entry ~= nil)
            if entry then
                row.name:SetText(entry.name)
                row.where:SetText(entry.where)
            end
        end
        nothing:SetShown(#shown == 0)
        drop:SetHeight(math.max(1, #shown) * DROP.row + 2 * DROP.pad + top)
        drop:Show()
        Light(1)
    end
    drop.Update = Update
    box:SetScript("OnTextChanged", Update)
    box:SetScript("OnEnterPressed", function()
        if drop:IsShown() and shown[lit] then return Go(shown[lit]) end
        Close()
        box:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        Close()
        self:ClearFocus()
    end)
    box:SetScript("OnArrowPressed", function(_, key)
        if not drop:IsShown() or #shown == 0 then return end
        if key == "DOWN" then Light(math.min(#shown, lit + 1)) elseif key == "UP" then Light(math.max(1, lit - 1)) end
    end)
    -- Back into the box: edged in the accent, and the list again for what's
    -- still in it.
    box:HookScript("OnEditFocusGained", function()
        local accent = T:Accent()
        box:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
        Update()
    end)
    box:HookScript("OnEditFocusLost", function()
        box:SetBackdropBorderColor(T.CONTROL_BORDER[1], T.CONTROL_BORDER[2], T.CONTROL_BORDER[3], 1)
    end)
    -- A click anywhere but the box or the list closes it, and lets the keys
    -- go back to the game.
    drop:SetScript("OnShow", function(self) pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
    drop:SetScript("OnHide", function(self) pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
    drop:SetScript("OnEvent", function()
        if drop:IsMouseOver() or box:IsMouseOver() then return end
        Close()
        box:ClearFocus()
    end)
    -- The window closing takes the list and the keys with it.
    window:HookScript("OnHide", function()
        Close()
        box:ClearFocus()
    end)
    return ROOM
end
