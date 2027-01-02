-- What's new: this version's notes, shown once after the addon updates (a
-- first install has nothing new to show), then any time from What's new in
-- /ccm or /ccm new. The releases before it follow underneath. Drawn in the
-- window's flat style. Show me what's new beside Got it tours the steps the
-- update added (Tour.lua), when it added any.
local _, ns = ...
local T = ns.Theme

-- Newest first, word for word as in CHANGELOG.txt (Tools/TestNotes.mjs checks).
-- Notes waiting for their version number are "Unreleased".
ns.NOTES = {
    {
        version = "1.14.10",
        sections = {
            { "Fixed", {
                "Fixed joined weapon imbues always showing the first one's icon instead of the one you have on.",
            } },
        },
    },
    {
        version = "1.14.9",
        sections = {
            { "Added", {
                "Added sharper icons on the Totems bar.",
            } },
            { "Fixed", {
                "Fixed spells and items with long cooldowns showing as ready after you restart your PC.",
                "Fixed an error while moving the Shield arc with Max health picked.",
            } },
        },
    },
    {
        version = "1.14.8",
        sections = {
            { "Added", {
                "Added Show cooldowns while missing to Debuffs bars, with a colour for its numbers.",
                "Added Stacks to a spell's Light up settings: it greys once its debuff has that many stacks.",
                "Added Each character its own to Proc alerts.",
                "Added Over or Under to an icon's Health and Mana settings.",
                "Added Arcane Blast's stacks to the Buffs bar.",
                "Added spell charges: a spell with charges shows how many are left.",
            } },
            { "Changed", {
                "Spells that turn into another spell now show that spell's icon and cooldown.",
                "Turning off Each character its own or Other settings per profile now asks first.",
            } },
            { "Fixed", {
                "Fixed Trigger Glows throwing errors in battlegrounds.",
            } },
        },
    },
    {
        version = "1.14.7",
        sections = {
            { "Added", {
                "Added Trigger glows: your interrupt, break free and cure spells glow when you can use them, in a colour you pick, on your action bars too.",
                "Added Unlock all: move and resize your bars and alerts all at once.",
                "Added Place and size each icon for proc alerts.",
            } },
        },
    },
    {
        version = "1.14.6",
        sections = {
            { "Added", {
                "Added Shield arc for priests and mages: A look by your character shows how much of your shield is left, with 19 looks to pick from.",
                "Added Debuffs on you: An alert while you have a magic, curse, disease or poison debuff.",
                "Added 52 more sounds, in groups.",
                "Added Show keybinds to Buffs bars.",
            } },
            { "Fixed", {
                "Fixed buff and debuff times not showing on Cooldowns and Utility bars after changing form in combat. Thanks to NoNamePaul94 for the fix.",
            } },
        },
    },
    {
        version = "1.14.5",
        sections = {
            { "Added", {
                "Added Watch: A Debuffs bar can show your debuffs on your focus instead of your target.",
            } },
            { "Fixed", {
                "Fixed proc alerts blocking mouse clicks where they show.",
            } },
        },
    },
    {
        version = "1.14.4",
        sections = {
            { "Added", {
                "Added Hide in BGs: Hide a buff while you're in a battleground.",
                "Added Purge on target: An alert while your target has a buff you can purge.",
            } },
            { "Changed", {
                "Changed the Buffs page search to find Boosted Disenchanting by name.",
            } },
        },
    },
    {
        version = "1.14.3",
        sections = {
            { "Added", {
                "Added Proc alerts: A big icon near your character while a proc is up, with its time and a sound.",
            } },
            { "Fixed", {
                "Fixed your look going back to the default on another character with Other settings per profile on.",
            } },
        },
    },
    {
        version = "1.14.2",
        sections = {
            { "Added", {
                "Added Glow when ready: An icon glows while its spell is off cooldown, or on Debuffs, glows when missing only while it's ready.",
            } },
        },
    },
    {
        version = "1.14.1",
        sections = {
            { "Added", {
                "Added support for tracking multiple instances of the same proc.",
                "Added Ignore Range: Prevent an icon or bar from turning red when out of range.",
                "Added Show or hide an icon based on active talents.",
                "Added Announce: Call out your spells in chat when used and when ready.",
            } },
            { "Fixed", {
                "Fixed an error when tabbing between targets with the DoTs band on nameplates.",
            } },
        },
    },
    {
        version = "1.14.0",
        sections = {
            { "Added", {
                "Show when: the display's health bar can show only under a percent, and the power bar under or over one.",
                "Show spell cost: one cast of a spell you pick shows at the end of your power bar, with a mark for each cast after it.",
                "Show in full on mouseover: a bar faded or hidden out of combat shows in full while your mouse is over its spot.",
                "Tooltips on icons: hover an icon on your bars for its tooltip, like the game's, with its cooldown left.",
                "Buffs or Debuffs bars can follow your cursor.",
                "A Cooldowns or Utility bar can sit by your focus's nameplate as a kick bar.",
                "Buffs can make your action bar buttons glow while they're up.",
                "In combat: a bar can fade or hide in a fight. In its Hide when.",
                "Click a buff to cast it: click a buff on your Buffs bars to cast it, like Inner Fire once it runs out.",
            } },
            { "Fixed", {
                "Riptide's 8 sec and Spearing Strike's 15 sec cooldowns from Forever's latest update.",
                "A talent your current spec doesn't have, like Preparation after a dual spec swap, no longer shows on your bars.",
                "Swap with my form's Editing tip now says the bar keeps your pick until you close the window.",
            } },
        },
    },
    {
        version = "1.13.3",
        sections = {
            { "Added", {
                "Match the display to my rows: pick which row it matches, with the button beside the tick on the Layout page.",
                "Cast bar Gap: how far it sits from your resource display, 0 for none.",
                "Your cast bar has its own row on the Layout page: move it up or down among your rows with its arrows.",
            } },
            { "Fixed", {
                "Explosive Trap on a Debuffs bar lights for its fire again after Forever's 15 Dec update.",
            } },
        },
    },
    {
        version = "1.13.2",
        sections = {
            { "Added", {
                "Druids can give cat energy and bear rage their own power bar colours.",
                "Light up when: combo points can be \"or less\".",
                "Light up when: your mana is under a %.",
                "Light up when: a friendly target is missing your buff, for the classes you pick. Out of combat only.",
                "Find Minerals and Find Herbs can be found by name on the Buffs page.",
            } },
            { "Changed", {
                "Searching Arcane Blast's stacks (400573) now points to \"Show your debuffs on you\".",
            } },
        },
    },
    {
        version = "1.13.1",
        sections = {
            { "Added", {
                "Light up when: a spell can wait for combo points, a health percent, or your target casting something you can interrupt. In the spell's own panel.",
                "Other settings per profile: health and resource bars, cast bar, pulse and look can follow your profile.",
                "Quick and Long pulses each have their own Grows to.",
            } },
            { "Fixed", {
                "Ghostly Strike's Ambush and Garrote buff can be tracked by ID.",
                "Typing an elixir's buff ID or name on the Buffs page finds it.",
            } },
        },
    },
    {
        version = "1.13.0",
        sections = {
            { "Added", {
                "Highlight power: your power bar changes colour at levels you pick, like 25, 50 and 80. Look page, Health and power text, Set up, then Levels.",
                "Melee weaving (experimental), on the Cast bar page.",
                "Hide when: No attackable target and Target out of range.",
                "Countdowns can change colour as they run out, and show tenths near the end: Look page, Icon details.",
                "New font: Accidental Presidency.",
            } },
            { "Fixed", {
                "No more \"forbidden object\" errors from the Buffs bar in battlegrounds (some still got through).",
                "Pet abilities can be added to bars by name.",
                "Spell data updated for the latest patch, including Boot Knife's new buff.",
            } },
        },
    },
    {
        version = "1.12.2",
        sections = {
            { "Added", {
                "Ready glow can be turned off: pick Off under Look > Ready glow.",
            } },
        },
    },
    {
        version = "1.12.1",
        sections = {
            { "Added", {
                "Countdown outline: Thick, Thin or None under Look > Icon details.",
            } },
            { "Fixed", {
                "A talent your other spec doesn't have now leaves your bars when you swap spec.",
                "No more \"forbidden object\" errors from the Buffs bar in battlegrounds.",
            } },
        },
    },
    {
        version = "1.12.0",
        sections = {
            { "Added", {
                "Sound when the buff ends: on the Buffs page, click a buff's icon and tick Sound when the buff ends. Debuffs have it too.",
                "Show queued spell: Look page, Health and power text, Set up, tick Show queued spell. The spell going off next shows beside your cast bar.",
                "Cooldowns 2, Utility 2 and the other extra bars can swap with your form too, like Stealth: tick Swap with my form on the bar's page.",
                "DoTs list: click DoTs under More, then Move to drag the list anywhere. Reset puts it back.",
                "Move the stack on its own: on the Layout page, tick Move the stack on its own, then Unlock bars and drag the stack's handle.",
                "New extra bars now go right under their own kind, not at the bottom.",
                "Close up empty rows: on the Layout page, empty bars stop leaving gaps out of combat.",
                "Search settings: type in the box at the top of the settings list, like \"sound\" or \"bigger\", and click a result to go straight to it.",
                "A gold dot on a spell's icon shows it has its own settings, and a line by the icons says to click one for glow, sound and more.",
                "A page that's switched off now says so, with a Tick it button to turn it on.",
            } },
        },
    },
    {
        version = "1.11.1",
        sections = {
            { "Added", {
                "Snap to grid: on the Layout page, tick Snap to grid, then drag a bar. It lands on the grid or lines up with your other bars.",
                "Pet Buffs: add a Buffs bar, click Watch my pet on its page and tick your pet's buffs, like Bestial Wrath.",
                "Pet abilities can pulse: click Cooldown pulse under More and tick them under Pet, like Spell Lock or Bite.",
            } },
            { "Fixed", {
                "Volley's new 30 second cooldown and Lightning Mastery's 2 minutes.",
                "Spell data updated for the latest druid and warrior talent changes.",
            } },
        },
    },
    {
        version = "1.11.0",
        sections = {
            { "Added", {
                "Two bars on one row: on the Layout page, hover a row and click its || button.",
                "My layouts: on the Layout page, click My layouts, type a name and Save. Click one to set it up again.",
                "Hide when: on a bar's page, click Hide when beside Out of combat and tick mounted, flying, resting, a stance or no target. Apply to all bars copies it to every bar.",
                "Window size: General page, Size, from 70 to 130%.",
                "Vertical power bar: Look page, Health and power text, Set up, tick Vertical power bar. Pick its side, width and height, and Hide the flat bar if you like.",
                "Vertical combo points: Look page, Combo points, Set up, tick Vertical.",
                "DoTs: click DoTs under More and tick Show my damage over time spells. Your DoTs' time and damage, and a band on your target's health bar.",
                "Resource fill: click Resource fill under More. A spell you can't pay for fills up as your power comes back.",
                "Elixirs and flasks: listed under Potions on the Buffs page.",
                "Mine only: on the Buffs page, click a buff's icon, tick Play a sound, then Mine only.",
                "Bar options per profile: click your profile's name at the top and tick it.",
            } },
            { "Changed", {
                "The side menu fits without scrolling: its pages are now tiles.",
            } },
            { "Fixed", {
                "Death Wish: its icon shows 30 seconds from your cast, then its cooldown.",
                "Cooldown pulse no longer pulses every spell after an interrupt.",
            } },
        },
    },
    {
        version = "1.10.23",
        sections = {
            { "Added", {
                "Buffs pages: more buffs can be found by name, like Holy Strength from Crusader.",
            } },
            { "Changed", {
                "Early resets too is now on by default (Cooldown pulse page).",
            } },
            { "Fixed", {
                "Buffs and Debuffs bars keep Icons per row when missing ones aren't greyed.",
            } },
        },
    },
    {
        version = "1.10.22",
        sections = {
            { "Added", {
                "Potions: the potions you carry that give a buff, beside Trinkets on the Buffs page.",
                "Close gaps: icons hidden by When ready or On cooldown close up out of combat (Cooldowns and Utility pages).",
                "Colour by amount: your health bar goes from green to red as it drops, and your power bar darkens as it empties.",
                "Show queued swing cost: Heroic Strike, Cleave, Maul or Raptor Strike shows its cost on your power bar until it lands.",
            } },
            { "Changed", {
                "Play a sound on a buff now says another player's same buff plays it too.",
                "Spell data brought up to game build 71139.",
                "Buffs page: Icons per row and New rows show greyed with why, instead of vanishing, while buffs sit in one row.",
            } },
            { "Fixed", {
                "A warlock's Shadow and Flame procs show on the Buffs page.",
            } },
        },
    },
    {
        version = "1.10.21",
        sections = {
            { "Added", {
                "Cooldown only: one icon can show its cooldown instead of its buff or debuff time (click its icon).",
                "Buffs pages find consumables by name: type elixir, flask or mongoose in the add box.",
                "Light up for anyone's debuffs: a Debuffs bar can light its icons for the debuffs anyone cast, not just yours.",
                "In colour: missing buffs can show in colour instead of grey (Buffs page).",
            } },
            { "Fixed", {
                "Chastise shows on a shadow priest's bars, and Boot Knife counts as a rogue debuff.",
                "Reactive abilities light up on clients in other languages.",
            } },
        },
    },
    {
        version = "1.10.20",
        sections = {
            { "Added", {
                "Colour by time left: a spell's countdown turns green, yellow then red as it runs out (click its icon).",
                "Lit in any stance: Overpower lights up after a dodge in every stance.",
                "Always show: the swing timer stays up, empty, between swings.",
                "Switch with my talents: each talent tree can switch to one of your own profiles, not just its role's.",
                "Single buffs can hide while your pet is out, or show only in instances (click a buff's icon).",
                "Warn at 1s, for a countdown that turns red only for its last second.",
            } },
        },
    },
    {
        version = "1.10.19",
        sections = {
            { "Added", {
                "Keep colour: a bar's icons stay in colour while on cooldown.",
                "Buffs bars can hide while your pet is out, or outside instances.",
                "In colour: missing debuffs can show in colour instead of grey (Debuffs page).",
                "Show keybinds: debuff icons show the key that casts them, greyed ones too (Debuffs page).",
                "The window's - button makes it a small strip, so you can see your bars while you move them.",
            } },
            { "Fixed", {
                "Unsealed Wrath can go on the Buffs bar to show its Echo stacks.",
                "Switch with my talents now follows dual spec.",
                "Layout page: your resource display's arrows are easier to find.",
                "Camper's Lure now shows its own name and icon on your weapon.",
                "Hide spent flash now really hides the flash and its glow.",
            } },
        },
    },
    {
        version = "1.10.18",
        sections = {
            { "Added", {
                "Totems bar can sit in your layout as a row with your other bars (Totems page; order it on the Layout page).",
                "Searing and Magma Totems turn red when you move out of their range (Red when out of range).",
                "Combo points stay up when the resource display is switched off.",
                "Big stacks: buff icons can show their stack count as the big number (Icon details).",
                "Swap to my next ammo: when you run out, the best arrows or shot in your bags go in, out of a fight (General page).",
                "Hide spent flash: your power bar drops straight away when you spend.",
                "Shared strings now bring the Totems bar, and can switch off the resource display (the import says so first).",
            } },
        },
    },
    {
        version = "1.10.17",
        sections = {
            { "Added", {
                "Totems bar for shamans: your totems' time left, red when out of range.",
                "Display width: set your resource display to an exact width (Layout page).",
                "Combo points can be taller or shorter, and can go above the display.",
                "Show only when I can't afford it: a bar's icons stay hidden until you lack the mana, rage or energy.",
            } },
            { "Fixed", {
                "Well Fed and other food buffs now show in the Buffs search.",
                "Well Fed from Prowler Steak, Sunrise Omelette and feasts now lights the Well Fed icon.",
                "Stormstrike's cooldown matches the game's new 8 seconds.",
            } },
        },
    },
    {
        version = "1.10.16",
        sections = {
            { "Added", {
                "Play a sound: a buff or debuff can play a sound when it lands, in a fight too.",
                "Sound on procs: proc pulses can play your pulse sound.",
                "Glow while active now works on debuffs too, like a proc.",
                "Stay hidden with an enemy targeted: hidden bars stay hidden until combat.",
            } },
        },
    },
    {
        version = "1.10.15",
        sections = {
            { "Added", {
                "Icon height: make your bars' icons wider or taller than square.",
                "Totem time: totem icons show how long your totem has left.",
                "Swap with my form now works on the Debuffs bar too.",
                "Layout page: click an icon to change just that icon's size.",
            } },
            { "Fixed", {
                "Demonic Sacrifice no longer glows as missing while your demon's buff is up.",
            } },
        },
    },
    {
        version = "1.10.14",
        sections = {
            { "Added", {
                "Presets page: links to presets and community setups on www.squirtsaddons.com.",
                "Key press glow: icons light up gold while you hold their key (off by default).",
                "Cooldown pulse: early resets can pulse, like Improved Stormstrike after a parry.",
                "Count ticks works on Deep Wound, Deadly Poison, Penance, Lacerating Strikes and Explosive Trap.",
                "Trap icons can show the trap you last laid.",
                "Cooldowns and Utility icons can count a DoT's ticks.",
            } },
            { "Fixed", {
                "Gift of the Wild no longer glows as missing under Mark of the Wild.",
            } },
            { "Changed", {
                "Shared profiles now bring tick counts, glows and every icon option.",
            } },
        },
    },
    {
        version = "1.10.13",
        sections = {
            { "Changed", {
                "Options no longer say experimental.",
            } },
            { "Fixed", {
                "Wand shots no longer flash up icons hidden while ready.",
                "Spellstone and an oil on one weapon are both read reliably.",
                "Others only now ignores your own stones, poisons and shaman weapons.",
            } },
        },
    },
    {
        version = "1.10.12",
        sections = {
            { "Added", {
                "Main/Off hand enchant: Others only, so a stone can't hide a missing oil.",
                "Dim until Warn at: an icon stays dark until near its end.",
                "Trinket 1 and Trinket 2 on Buffs: your trinket's buff and its time.",
                "Glow for more procs: Shadow Bolt glows while Nightfall's proc is up.",
                "Four extra bars now, two of each kind.",
            } },
            { "Changed", {
                "Pet abilities on cooldown bars only show while that pet is out.",
                "Extra bars now show like the others, with + Add a bar.",
            } },
            { "Fixed", {
                "Weapon enchants: a stone and an oil on one weapon are both seen.",
                "Debuff search: added 48 missing debuffs.",
                "Swap with my form: Fear Ward and Confounding Flash stay in Shadowform.",
                "Morning Glory Dew's new Drink shows with your other Drink buffs.",
            } },
        },
    },
    {
        version = "1.10.11",
        sections = {
            { "Added", {
                "Keybinds: show on Blizzard's icons while keeping Blizzard's own look.",
                "Your bars: icons can now look like Blizzard's Cooldown Manager.",
            } },
        },
    },
    {
        version = "1.10.10",
        sections = {
            { "Added", {
                "Added procs to Cooldown pulse.",
                "Profile import: using the look also turns on what the sharer had on.",
            } },
        },
    },
    {
        version = "1.10.9",
        sections = {
            { "Added", {
                "What's New: option to stop it opening after updates.",
            } },
        },
    },
    {
        version = "1.10.8",
        sections = {
            { "Fixed", {
                "Keybinds: now follow bar addons that swap pages by stance.",
            } },
        },
    },
    {
        version = "1.10.7",
        sections = {
            { "Added", {
                "Cast bar: drag it anywhere on your screen.",
                "Cast bar: option to sit where Blizzard's cast bar normally is.",
            } },
        },
    },
    {
        version = "1.10.6",
        sections = {
            { "Added", {
                "Cast bar: can sit above the resource display.",
            } },
        },
    },
    {
        version = "1.10.5",
        sections = {
            { "Added", {
                "Cast bar Text size: name and time, bigger or smaller.",
                "Show reagent count: casts left on Vanish and Blind.",
                "Cast bar Own width: set your own bar width.",
            } },
            { "Fixed", {
                "Cooldown pulse: wands no longer pulse ready spells.",
            } },
        },
    },
    {
        version = "1.10.4",
        sections = {
            { "Added", {
                "Glow while active: buffs can glow while they're up, any size.",
            } },
        },
    },
    {
        version = "1.10.3",
        sections = {
            { "Added", {
                "Firestone, Spellstone and Imbue scrolls on the Buffs bar.",
                "Main and off hand enchant icons, with a glow when empty.",
                "Optional global cooldown swipe.",
            } },
            { "Changed", {
                "Drag a poison or stone from your bags onto the Buffs bar.",
            } },
            { "Fixed", {
                "Wound Poison II-IV and Crippling Poison II now show.",
                "Debuffs bars light only for your own debuffs.",
                "Second bars have a < back to the first.",
            } },
        },
    },
    {
        version = "1.10.2",
        sections = {
            { "Added", {
                "Talent procs from every class now come up in the Buffs and Debuffs search, like Missile Barrage and Maelstrom Weapon.",
            } },
            { "Changed", {
                "Spell data updated for this week's Forever patch, like Shank and Reckless Swings.",
            } },
            { "Fixed", {
                "The cooldown pulse no longer goes off in a fight for a spell that's already ready, for players still seeing it after 1.10.1.",
                "Spells you don't have yet show your own class's icon in the bar search.",
            } },
        },
    },
    {
        version = "1.10.1",
        sections = {
            { "Fixed", {
                "The cooldown pulse no longer goes off again and again in a fight for a spell that's already ready.",
            } },
        },
    },
    {
        version = "1.10.0",
        sections = {
            { "Added", {
                "Extra bars: + Another bar adds a second Cooldowns, Utility, Buffs or Debuffs bar, each with its own spells, size and options. (experimental)",
                "Click an icon on a bar's page for its own settings: font, size, ticks and Warn at. (experimental)",
                "Three free fonts: Barlow Semi Condensed, Saira Semi Condensed and Fira Sans Condensed. (experimental)",
                "Icon details > Text: show the countdown as 3m, 2m, 1m, then 59s. (experimental)",
                "Ticked only on each bar's spell list, to see just the spells on that bar. (experimental)",
                "Health and power text: Percent (no sign), and Incoming heals and Absorbs at the ends of your health bar. (experimental)",
                "Move your bars by numbers: with them unlocked, the Layout page has X and Y boxes and 1 px arrows. (experimental)",
                "Weapon enchants and rogue poisons light on your Buffs bar while they're on your weapon, with their time left.",
            } },
            { "Changed", {
                "Turning on your bars turns Blizzard's Cooldown Manager off, so you don't see both. Turning your bars off brings it back.",
                "Totems and weapon enchants (and rogue poisons) each have their own section in the spell lists.",
                "Each font choice is one box now: click it for a list, every font in its own face.",
                "Spell data updated for launch, with spells trainers no longer teach and rune spells off the lists.",
                "New druid ranks follow the form rules, and Cure and Abolish Disease work in Shadowform.",
            } },
            { "Fixed", {
                "A totem's icon on your Buffs bar lights for its buff.",
                "Countdown numbers stay centred on icons with no key.",
                "An empty extra bar no longer stretches your health and power bars.",
                "The Buffs list's search finds passives with a buff of their own, like Plainsrunning.",
                "Explosive Trap, Elemental Mastery, Totemic Projection, Twist of Light, Read Leyline and Skysight keep working after the game's renames.",
                "Ice Lance can be pulsed at every rank, and the hunter's Lacerate and Feral Charge (Bear) are on the spell lists.",
            } },
        },
    },
    {
        version = "1.9.1",
        sections = {
            { "Added", {
                "Soul Shards for warlocks: drag one onto a bar to see how many you carry, greyed at 0.",
                "Tick sound (Cast bar page): a sound on each tick of a channelled spell, like Drain Soul or Drain Life.",
            } },
        },
    },
    {
        version = "1.9.0",
        sections = {
            { "Added", {
                "Only when missing for single buffs: tick it beside a buff and its icon shows only while that buff is missing.",
                "Icon details (Look page): swipe colour and see-through, countdown size, colour and spot, and the edge line.",
                "Block design for bars: slimmer bars with a thin warm line inside a black edge.",
                "Colour fade: bars fill with a soft gradient of their colour.",
            } },
            { "Changed", {
                "Colour rows are one swatch now: click it for the colours, or Custom for any colour.",
            } },
        },
    },
    {
        version = "1.8.2",
        sections = {
            { "Added", {
                "On the edge for Count ticks: the number sits centred on the icon's border, half outside.",
                "Glow when missing on the Debuffs bar: a debuff of yours glows while it's missing from the enemy you target.",
            } },
            { "Fixed", {
                "Count ticks now works on a joined icon, like Bane of Agony with Bane of Doom.",
                "Talent spells (Innervate, Cold Blood, Preparation and more) now show in the spell search before you learn them.",
            } },
        },
    },
    {
        version = "1.8.1",
        sections = {
            { "Added", {
                "Group one-at-a-time spells: Seals, Auras, Aspects, Curses, Banes, Stings and Judgements share one icon (General page).",
                "Glow when missing: a buff's icon glows while it's missing, like a Seal that fell off.",
                "Count ticks: a debuff's icon counts its ticks like stacks, with your pick of spot, size and colour.",
            } },
            { "Fixed", {
                "Missing spells and ranks (Seal of Command, Holy Shock, Curse of Exhaustion and more) can now be added.",
                "The Buffs list no longer shows other classes' spells.",
            } },
        },
    },
    {
        version = "1.8.0",
        sections = {
            { "Added", {
                "Presets on the Look page: a whole look in one click, with live preview and Undo.",
                "Latency on the cast bar: a zone showing its ms, in a colour you pick.",
                "Cast bar time can show time left / whole cast, like 1.5 / 3.0.",
                "Health and power text on a druid's extra mana and energy bars, each with its own size.",
                "Game font: shows Chinese, Korean and Russian names, picked for you if your game is in one (experimental).",
            } },
            { "Fixed", {
                "Channel tick marks are now all the same width at any UI scale.",
            } },
        },
    },
    {
        version = "1.7.3",
        sections = {
            { "Added", {
                "Tick marks on channelled spells, on the Cast bar page, in the colour, style and width you like.",
            } },
            { "Fixed", {
                "Channelled spells show their name on the cast bar instead of \"Channeling\".",
            } },
        },
    },
    {
        version = "1.7.2",
        sections = {
            { "Added", {
                "Druids can show an energy bar in their other forms, on the Look page (experimental).",
            } },
        },
    },
    {
        version = "1.7.1",
        sections = {
            { "Added", {
                "New option on the Cast bar page: show the time left on a batch of crafts.",
                "A line in chat when a newer version is out. It uses a hidden chat channel and can be turned off on the General page.",
            } },
            { "Fixed", {
                "Added missing debuffs to the Debuffs bar, like rank 1 spells and some stuns.",
            } },
        },
    },
    {
        version = "1.7.0",
        sections = {
            { "Added", {
                "Text on your resource display's health and power bars: layout, format, size and font (experimental).",
                "Keep them greyed with no target, on the Debuffs bar (experimental).",
            } },
            { "Changed", {
                "Spell data updated for Forever's latest patch.",
                "The minimap button starts in a new spot, clear of our other addons' buttons. A spot you dragged it to stays.",
                "The Look page says it restyles your resource display too.",
                "Untested options are marked \"(experimental)\".",
            } },
            { "Fixed", {
                "The mana a spell will cost now uses your bar texture and colour.",
                "Swap with my form is set per profile, so ticking it on one character no longer changes your others.",
                "Read Leyline, Salvation and Mass Salvation stay on your bars after the game renamed them.",
                "Saving over a role profile no longer moves its bars when Positions per profile is on.",
                "Cooldown pulse: a potion you've run out of says \"none left\".",
                "Dark Inspiration can go on the Buffs bar by name.",
                "Show missing debuffs greyed can be clicked along its whole label.",
            } },
        },
    },
    {
        version = "1.6.0",
        sections = {
            { "Added", {
                "On cooldown: Show, Dim or Hide, for each bar. A player's idea.",
                "Dim when you can't cast it: icons dim while you lack the mana, rage, energy or range.",
                "Dimmed icons slider: how much of a dimmed icon shows, from 10% to 90%.",
                "Swap with my form: each form, stance or Stealth gets its own icons on the Cooldowns and Utility bars. A player's idea.",
                "What's new walks you to the new options.",
            } },
            { "Fixed", {
                "Thistle Tea, and other food and drink with a cooldown, can now go on your bars. A player's report.",
            } },
        },
    },
    {
        version = "1.5.9",
        sections = {
            { "Added", {
                "Only show missing on the Buffs bar: a buff shows only while it's not on you. Changes in a fight show once it ends.",
            } },
        },
    },
    {
        version = "1.5.8",
        sections = {
            { "Added", {
                "Darkness slider on the Look page: the empty part of your bars, from today's look to solid black.",
                "Thick edges on the Look page: a 2px edge round your bars and their icons.",
            } },
            { "Changed", {
                "Two buffs with the same name read alike: \"Energized (ID 1259691)\" and \"Energized (ID 1270842)\".",
                "Spell data updated for Forever's latest build. Traps saved under their old names keep working.",
            } },
            { "Fixed", {
                "Rogue poisons, Read Ley Line, Skysight, Bloodrage, Vanish, totems and more now light on the Buffs and Debuffs bars.",
                "Hunter pet abilities show the pet's own cooldown. (Needs testing)",
                "Ranks of one buff (totems, talent auras, foods) share one icon again. (Needs testing)",
                "A buff's ID added on Cooldowns or Utility no longer gets stuck there.",
                "Cooldown pulse: potions move on to the one you carry, and an item you've run out of doesn't pulse.",
            } },
        },
    },
    {
        version = "1.5.7",
        sections = {
            { "Fixed", {
                "Two buffs with the same name, like the Skyborne's two Energized, can each go on the Buffs or Debuffs bar by spell ID.",
            } },
        },
    },
    {
        version = "1.5.6",
        sections = {
            { "Added", {
                "Positions per profile (Profile menu, off by default): each profile keeps its own bar spots and sizes.",
            } },
            { "Fixed", {
                "With Combo points under your energy bar on, the game's own new combo points no longer show as well.",
            } },
        },
    },
    {
        version = "1.5.5",
        sections = {
            { "Added", {
                "Tank, Healer and Damage profiles in the Profile menu.",
                "Switch with my talents (off by default): changes to your main talent tree's role profile.",
            } },
            { "Fixed", {
                "The minimap button's tooltip fits the addon's name.",
            } },
        },
    },
    {
        version = "1.5.4",
        sections = {
            { "Added", {
                "The Debuffs bar can show your debuffs on you, like Weakened Soul.",
                "Share your profile as text, or import one someone shared, from the Profile menu.",
            } },
            { "Fixed", {
                "A bar you're dragging stays on your mouse when your bags or spells change.",
            } },
        },
    },
    {
        version = "1.5.3",
        sections = {
            { "Fixed", {
                "Unticking Use my bars gives your resource display its own width back at once.",
                "A bar you're dragging is let go when the settings close mid-drag.",
                "What's new and the first-time welcome still show if you reload before they appear.",
            } },
            { "Improved", {
                "Lighter on your game, most of all with Use my bars off.",
                "Lighter in a fight: bars, cast bar, swing timer, keybinds and Cooldown pulse only redo what changed.",
            } },
            { "Changed", {
                "Your bars turn red out of range the moment the game says so.",
                "The settings, the tour and What's new point you to buttons rather than /ccm (it still works).",
                "Bars with buffs, debuffs or buff and debuff times fade right out instead of hiding (it looks the same).",
                "All bars, Show grow arrows, Dim when ready and Best you carry are no longer marked Needs testing.",
            } },
        },
    },
    {
        version = "1.5.2",
        sections = {
            { "Added", {
                "The minimap button can be free-floating: tick it on the General page, then drag it anywhere.",
            } },
            { "Changed", {
                "Escape now closes the settings during a fight too.",
                "The settings and What's new close along with the game's other windows, for example at a loading screen.",
                "The minimap button's tooltip now matches the addon's look.",
            } },
        },
    },
    {
        version = "1.5.1",
        sections = {
            { "Changed", {
                "If Forever Enhanced Cooldown Pulse is installed, only one of the two pulses runs at a time.",
            } },
        },
    },
    {
        version = "1.5.0",
        sections = {
            { "Added", {
                "Cooldown pulse, under More: a big icon pops up in the middle of your screen when a cooldown you tick is ready.",
                "Quick and Long pulse styles, each with its own size, time and sound, plus 15 sounds and a Master volume option.",
                "A \"?\" button on every page shows you how that page works.",
            } },
            { "Changed", {
                "Reactive abilities like Riposte now show the game's proc glow, or a gold edge if you prefer (Look page).",
                "Your bars glow whenever the game lights a spell up on your action bars.",
                "New logo, and the settings window is purple by default.",
                "Labels on the Layout page no longer run into each other.",
            } },
        },
    },
    {
        version = "1.4.4",
        sections = {
            { "Changed", {
                "The \"Show me what's new\" tooltip now matches the addon's look.",
                "Trying to add a debuff you put on yourself now points you to \"Show your debuffs on you\".",
            } },
        },
    },
    {
        version = "1.4.3",
        sections = {
            { "Added", {
                "Cooldowns and Utility bars can show a spell's buff or debuff time, like Shadow Word: Pain.",
                "Buffs bar can show your debuffs on you, like Weakened Soul.",
            } },
        },
    },
    {
        version = "1.4.2",
        sections = {
            { "Changed", {
                "Switching the Cooldown Manager or resource display from /ccm now asks for a reload.",
                "Smoother gear set swaps.",
                "Lighter icon updates in combat.",
                "New profiles are named with your surname.",
                "The tour points to Raid Timers under More.",
                "Pull countdown and Show me what's new are no longer marked Needs testing.",
            } },
            { "Fixed", {
                "Your rows close up when the resource display is Hidden in Edit Mode.",
                "Potions and healthstones move to the higher rank as soon as you level up.",
            } },
        },
    },
    {
        version = "1.4.1",
        sections = {
            { "Added", {
                "Raid Timers: size sliders for the countdown bar, its numbers, raid warnings and boss emotes, or all at once.",
                "Raid Timers: an Edit Mode button beside Boss cast bars.",
                "Show me what's new now tours the Raid Timers page.",
            } },
            { "Changed", {
                "Raid Timers: the \"In the game\" section is gone, for a tidier page.",
            } },
        },
    },
    {
        version = "1.4.0",
        sections = {
            { "Added", {
                "Raid Timers (under More): restyles the pull countdown, raid warnings, boss emotes and boss cast bars to match your bars. Each part stays off until you tick it.",
            } },
            { "Updated", {
                "Ready for the level 30 patch: the druid's Shifting Power and the warlock's Soul Harvest.",
            } },
            { "Fixed", {
                "Tracked Bar colours now stay at every rank of a spell.",
            } },
            { "Note", {
                "The level 30 patch merged spell ranks, so check Cooldown Settings for any ranked spells Blizzard moved.",
            } },
        },
    },
    {
        version = "1.3.0",
        sections = {
            { "Added", {
                "Swap icons: drop one icon onto another to swap them.",
                "The footer tells you what dropping a spell will do, or why it can't go there.",
                "/ccm reset asks before resetting your layout.",
                "Gold edge on Victory Rush, Hammer of Wrath and Divine Grace when they're ready.",
            } },
            { "Changed", {
                "Passive spells can't go on bars, but Reincarnation still can. Passives with their own buff, like Plainsrunning, can go on Buffs.",
                "Row arrows show how many icons fit across.",
                "Keybinds on icons is no longer marked Needs testing.",
            } },
            { "Fixed", {
                "Shared profiles no longer show another race's racials.",
                "No more empty box beside a short last row.",
            } },
        },
    },
    {
        version = "1.2.1",
        sections = {
            { "Fixed", {
                "Items and potions you don't carry no longer show on your bars; the bar closes up and they come back when you have one. Putting one on while you carry none says so.",
                "Ammo no longer shows for classes that never use it (a warlock sharing a hunter's profile). Hunters, warriors and rogues still see it greyed at 0 when out.",
            } },
        },
    },
    {
        version = "1.2.0",
        sections = {
            { "Added", {
                "Healthstones, Healing Potions and Mana Potions: one icon that shows the best one you carry and switches as your bags change. Tick it under Items, or drag any rank onto a bar.",
                "When ready: Show, Dim or Hide, for each bar.",
                "Font and bar texture choice on the Look page.",
                "Show grow arrows on the Layout page: while your bars are unlocked or in Edit Mode, arrows show which way each bar grows.",
            } },
            { "Fixed", {
                "Cast bar: its shadow no longer sticks out past the resource display and your rows, and it lines up with the display switched off or at other Edit Mode sizes.",
            } },
        },
    },
    {
        version = "1.1.0",
        sections = {
            { "Added", {
                "Keybinds on icons: the key that casts each spell or uses each item, from your action bars, on your Cooldowns and Utility bars and on Blizzard's Cooldown Manager icons. At the bottom, top left, top or top right, in the size you pick; the Look page's sample icons show it as you change it. Off by default, in /ccm > Look.",
                "All bars: one slider on the Layout page sizes all your bars together, keeping their sizes next to each other. Each bar's Icon size still fine-tunes it.",
                "Layout page: your icons show the border, shadow and keybinds from the Look page. Untick Live preview for plain icons.",
                "Drag items onto your bars: ammo of any kind from your bags or character panel becomes one icon that follows whatever ammo you have equipped, with its count. Trinkets, potions and your Hearthstone can be dragged in too.",
                "What's new: after an update, Show me what's new walks you through just the new features.",
                "Made with love by Squirt in the /ccm footer, in your window accent colour.",
            } },
            { "Changed", {
                "Every button and setting in /ccm explains itself in the footer when you hover it.",
                "Click a spell's name in a bar's list to tick it, like its tick box.",
                "\"Each spell shows once, at your highest rank\" is now on the bar pages, by the spell list.",
            } },
            { "Fixed", {
                "Swing timer: when your auto-attack or Auto Shot stops (the target died, or you stopped), the bar stops and fades instead of filling on.",
                "Layout page: a row's help stays up while you use its - + arrows and x, and the resource display's arrows can be reached by hovering.",
            } },
        },
    },
    {
        version = "1.0.0",
        sections = {
            { "Blizzard's Cooldown Manager", {
                "A new look: square icons with big, bold countdown numbers, and Tracked Bars in three designs (Glass, Split and Outline) and six colours. Any Tracked Bar can have a colour of its own. On by default, in /ccm > Look.",
                "Borders and shadows on the Look page: a thin border and a soft shadow, each round every icon or round whole bars, on Blizzard's Cooldown Manager icons and your own bars. Off until you pick them.",
                "Your Personal Resource Display's health and power bars get the same look, in Blizzard's colours or your own. The extra mana bar some specs get hides in caster form and is half size in forms.",
                "Combo points under your energy bar for rogues and druids in cat form, which Forever's display leaves out: five sharp segments as wide as the display, in your bar design and a colour of your own. Off until you tick it on the Look page.",
                "If Blizzard's Cooldown Manager or Personal Resource Display is off, /ccm tells you and can turn it on.",
            } },
            { "Your own bars", {
                "Cooldowns, Utility, Buffs and Debuffs bars, set up in /ccm by ticking spells or dragging them in from your spellbook. Each spell shows once, at your highest rank, and switches when you train a new one. Off until you tick Use my bars on the General page.",
                "Cooldown icons show the sweep and countdown in combat: grey while cooling down, red out of range, blue without enough mana, and a gold edge when a reactive ability like Overpower is ready.",
                "Buffs bar: your buffs and class procs (Clearcasting, Shadow Trance and more) with time left and stacks. Buffs from other players count at any rank, group versions too.",
                "Debuffs bar: your own debuffs on your target.",
                "Join entries on the Buffs and Debuffs bars to show one icon for whichever is up, for seals, auras, aspects or stings.",
                "Each bar has its own icon size, spacing and options: hide when ready, spell names, countdown numbers, and show, fade or hide out of combat. Unlock to drag bars anywhere.",
                "Icons per row: more icons than fit across go onto another row, and each bar grows from its centre or from either edge.",
                "Layout page: one click stacks your bars around your Personal Resource Display, as a pyramid, wide rows, sides and more, flush or with the room you choose between rows and icons. The display widens to your widest row, or hide it and the rows close up; your bars follow it as it moves or changes with your form.",
                "Change a layout row by row: how many icons fit across, which bar goes in which row, and where the display sits in the stack. Drag icons between rows, or off a row to remove them. Take a whole bar out, or Reset back to the preset.",
                "Find a debuff on the Layout page: only your class's debuffs are listed, and you pick the spot in the Debuffs row it goes in.",
                "Cast bar page: your own cast bar right under your Personal Resource Display, in your bar design and colour, with the spell's icon, name and time left, and a live preview. Blizzard's cast bar is hidden while it's on. Off by default; off, your rows close up so another addon's cast bar works as before.",
                "Swing timer on the Cast bar page: your main hand and ranged swings (Auto Shot for hunters), in the cast bar's spot under your Personal Resource Display, in your bar design and a colour of its own, with a live preview. A cast takes the spot while it lasts. Off by default.",
                "Trinkets, potions, your Hearthstone and ammo can go on a bar too. Search to add spells outside your spellbook by name or spell ID, or tick Show all ranks to use a lower rank.",
            } },
            { "Settings", {
                "The first time you log in with the addon, its settings open with a quick tour of the basics: each step opens the right page and points at what it's about, and some let you try it. Skip it, or take it again any time from the General page or with /ccm tour.",
                "A minimap button: click it for the settings, right-click for What's new, and drag it round the minimap. Turn it off on the General page.",
                "Found a bug or have an idea? The Discord button on the General page and in What's new gives you the invite, or type /ccm discord.",
                "Profiles: each character gets its own lists, and characters can share one, even across classes: each character only shows its own class's spells and racials. Use on all characters puts one profile on every character. Switch, copy, rename or delete them from the Profile menu.",
                "Pick the window's accent colour on the Look page, and find EraUI, my other addon, under More from Squirt on the General page.",
            } },
        },
    },
}

local WIDTH, HEADER = 520, 42
local TOP, FOOT = 82, 52 -- above and below the notes
local TEXT = WIDTH - 48 -- the notes' width, clear of the scroll thumb
local BULLET = 16 -- bullet text indent
local MAX_HEIGHT = 620
local HISTORY = 3 -- this version's notes and the two before

local N = {}
ns.Notes = N

-- This version's notes and the ones before, or the newest if this version has
-- none (a copy straight from the source).
local function Entries()
    local version, start = ns.Version(), 1
    for i, entry in ipairs(ns.NOTES) do
        if entry.version == version then
            start = i
            break
        end
    end
    local list = {}
    for i = start, math.min(#ns.NOTES, start + HISTORY - 1) do list[#list + 1] = ns.NOTES[i] end
    return list
end

local function Label(version)
    return version:match("^%d") and "Version " .. version or version
end

local window

local function Build()
    window = CreateFrame("Frame", "FECMNotes", UIParent, "BackdropTemplate")
    window:SetSize(WIDTH, 400)
    window:SetPoint("CENTER", 0, 40)
    window:SetFrameStrata("FULLSCREEN_DIALOG")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    T:Flat(window, T.BG, T.CONTROL_BORDER)
    T:Paint(function(accent) window:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    window:Hide()
    -- Set before anything hooks it: setting a script later drops hooks.
    window:SetScript("OnHide", function(self)
        self:StopMovingOrSizing() -- closed mid-drag, it never hears the mouse let go
        -- Shown by itself after an update with steps: however it's closed
        -- (Got it, the X, Escape), the walkthrough of what's new follows
        -- (Squirt, 30 Dec 2026). Once: the flag goes as it starts.
        if self.autoTour and ns.Tour then
            local seen = self.seen
            self.autoTour = nil
            ns.Tour:StartNews(seen)
        end
    end)
    ns.CloseOnEscape(window)
    ns.notes = window

    local header = T:TitleBar(window, HEADER)
    window.close = header.close
    local fade = T:Fade(window, T.FADE.page)
    fade:SetPoint("TOPLEFT", 1, -(HEADER + 1))
    fade:SetPoint("BOTTOMRIGHT", -1, 1)

    local entries = Entries()
    local heading = T:Heading(window, "What's new")
    heading:SetPoint("TOPLEFT", 20, -(HEADER + 18))
    window.version = T:Text(window, "GameFontHighlightSmall", T.MUTED)
    window.version:SetPoint("LEFT", heading, "RIGHT", 10, 0)
    window.version:SetText(Label(entries[1].version))

    -- The notes scroll between the heading and the footer, pinned by two
    -- corners, again once shown (see the bar page).
    local scroll = T:Scroll(window, TEXT)
    local function Pin()
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", 20, -TOP)
        scroll:SetPoint("BOTTOMRIGHT", -28, FOOT)
        scroll:ScrollTo(scroll:GetVerticalScroll() or 0)
    end
    Pin()
    window:HookScript("OnShow", function() C_Timer.After(0, Pin) end)
    window.scroll = scroll
    local content = scroll.content

    -- Each row with the space above it; placed by Layout once the text has
    -- its width.
    local flow = {}
    window.flow = flow
    for index, entry in ipairs(entries) do
        local gap = 0
        if index > 1 then
            local rule = content:CreateTexture(nil, "ARTWORK")
            rule:SetHeight(1)
            T:Fill(rule, T.BORDER)
            flow[#flow + 1] = { rule = rule, gap = 22 }
            local older = T:Text(content, "GameFontHighlight", T.MUTED)
            older:SetWidth(TEXT)
            older:SetText(Label(entry.version))
            flow[#flow + 1] = { text = older, gap = 14 }
            gap = 12
        end
        for s, section in ipairs(entry.sections) do
            local title = T:Heading(content, section[1])
            title:SetWidth(TEXT)
            flow[#flow + 1] = { text = title, gap = s > 1 and 18 or gap }
            for i, item in ipairs(section[2]) do
                local text = T:Text(content, "GameFontHighlight")
                text:SetWidth(TEXT - BULLET)
                text:SetText(item)
                -- A small accent square level with the first line.
                local _, size = text:GetFont()
                local dot = content:CreateTexture(nil, "ARTWORK")
                dot:SetSize(4, 4)
                T:Paint(function(accent) T:Fill(dot, accent) end)
                flow[#flow + 1] = { text = text, indent = BULLET, dot = dot, gap = i == 1 and 8 or 6,
                    dotY = math.max(2, math.floor((size or 12) / 2) - 1) }
            end
        end
    end

    -- Rows top to bottom; the window grows to fit, up to the screen.
    function window:Layout()
        local y = 0
        for _, row in ipairs(flow) do
            y = y + row.gap
            local region = row.rule or row.text
            region:ClearAllPoints()
            region:SetPoint("TOPLEFT", row.indent or 0, -y)
            if row.dot then
                row.dot:ClearAllPoints()
                row.dot:SetPoint("TOPLEFT", 4, -(y + row.dotY))
            end
            if row.rule then
                region:SetPoint("TOPRIGHT", 0, -y)
                y = y + 1
            else
                y = y + math.max(1, row.text:GetStringHeight() or 12)
            end
        end
        content:SetHeight(math.max(1, y))
        local room = math.max(200, math.min(MAX_HEIGHT, (UIParent:GetHeight() or MAX_HEIGHT) - 40))
        self:SetHeight(math.max(200, math.min(room, TOP + y + FOOT + 12)))
        scroll:ScrollTo(scroll:GetVerticalScroll() or 0)
    end
    window:RegisterEvent("UI_SCALE_CHANGED")
    window:RegisterEvent("DISPLAY_SIZE_CHANGED")
    window:SetScript("OnEvent", function(self) if self:IsShown() then self:Layout() end end)

    -- Two short lines on the left: where to take a bug or an idea, and how to
    -- see this again. On the right Got it, then Show me what's new while
    -- there's a tour of it, then the Discord button.
    local ask = T:Text(window, "GameFontHighlightSmall")
    ask:SetPoint("BOTTOMLEFT", 20, 27)
    ask:SetText("Found a bug or have an idea?")
    local hint = T:Text(window, "GameFontHighlightSmall", T.MUTED)
    hint:SetPoint("BOTTOMLEFT", 20, 13)
    hint:SetText("See it again in the settings.")
    window.hint = hint
    local done = T:Button(window, "Got it", 100, 24)
    done:SetPoint("BOTTOMRIGHT", -16, 14)
    T:Paint(function(accent) done:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    -- Shown by itself after an update that added steps (the user: show me
    -- what's new by itself), Got it goes on into their tour.
    done:SetScript("OnClick", function()
        window:Hide() -- (the tour, if it's due, follows as it hides: OnHide)
    end)
    window.done = done
    -- Closes this for the tour, which opens the settings. Its tooltip says
    -- what it does, as the label has no room to.
    local tour = T:Button(window, "Show me what's new", 120, 24)
    tour:SetPoint("RIGHT", done, "LEFT", -8, 0)
    tour:SetScript("OnClick", function()
        window:Hide()
        if ns.Tour then ns.Tour:StartNews(window.seen) end
    end)
    tour:HookScript("OnEnter", function(self)
        T:ShowTip(self, "Show me what's new", "A quick tour of what's new, a page at a time.")
    end)
    tour:HookScript("OnLeave", function() T:HideTip() end)
    window.tour = tour
    local discord = T:Button(window, "Discord", 80, 24)
    discord:SetPoint("RIGHT", done, "LEFT", -8, 0)
    discord:SetScript("OnClick", function() if ns.ShowDiscord then ns.ShowDiscord() end end)
    window.discord, window.ask = discord, ask
end

-- seen: after an update, the version whose notes were seen before it, so
-- the tour takes in every step since. Opened by hand, the tour offered is
-- the latest update's. auto: shown by itself after the update; with steps
-- to tour, Got it starts them, so Show me what's new isn't needed beside it.
function ns.ShowNotes(seen, auto)
    if #ns.NOTES == 0 then return end
    if not window then Build() end
    window.seen = type(seen) == "string" and seen or nil
    local tour = ns.Tour ~= nil and #ns.Tour:News(window.seen) > 0
    window.autoTour = auto == true and tour
    window.tour:SetShown(tour and not window.autoTour)
    window.discord:ClearAllPoints()
    window.discord:SetPoint("RIGHT", window.tour:IsShown() and window.tour or window.done, "LEFT", -8, 0)
    -- Raid Timers' secure Edit Mode button taken away first, or it would sit
    -- on top of this and take its clicks (RaidTimersPage.lua).
    if ns.EditModeAway then ns.EditModeAway() end
    window:Show()
    window:Raise()
    window:Layout()
    window.scroll:ScrollTo(0)
end

-- Once per version: a moment after the first login with it, and never in
-- combat. A first install has nothing new to show: the window opens instead,
-- with the offer of a tour. Each is marked seen only as it shows, so a
-- reload or logout before then (or during a fight) keeps it due.
function N:Start()
    local version, seen = ns.Version(), ns.NotesSeen()
    local welcome = ns.firstInstall or ns.WelcomeDue()
    if seen == version and not welcome then return end
    -- Turned off: marked seen all the same, so turning it back on later
    -- doesn't bring up the notes of updates long past.
    if not welcome and (#ns.NOTES == 0 or ns.Get("noWhatsNew")) then
        ns.SetNotesSeen(version)
        return
    end
    local events = CreateFrame("Frame")
    local due, waiting = false, false
    local function ShowWhenFree()
        if not due or InCombatLockdown() then return end
        due = false
        events:UnregisterAllEvents()
        ns.SetNotesSeen(version)
        if not welcome then return ns.ShowNotes(seen, true) end
        ns.SetWelcomeDue(false)
        if ns.Tour then ns.Tour:Welcome() else ns.ShowWindow() end
    end
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(_, event)
        if event ~= "PLAYER_ENTERING_WORLD" then return ShowWhenFree() end
        if waiting then return end
        waiting = true
        C_Timer.After(2, function()
            due = true
            ShowWhenFree()
        end)
    end)
end

-- Holidays ------------------------------------------------------------------------
-- A thank-you for the festive season (Squirt, 6 Dec 2026: "happy festive
-- holiday season ... thank you for all the support", worded for everyone,
-- not one holiday). Once a season per account, from 20 December to
-- 5 January, a few seconds after logging in, never in a fight, after What's
-- new if that's open. EraUI shows the same thanks: whichever of the two
-- shows first leaves a mark (SQUIRT_HOLIDAY_SHOWN), and the other only
-- marks its season seen, so a player with both sees it once. Not with What's
-- new turned off (noWhatsNew): no popups wanted. /ccm holiday shows it any
-- time, for a look.
local holiday

-- The season this date falls in (the year its December is in), or nil.
local function Season()
    local now = type(date) == "function" and date("*t")
    if type(now) ~= "table" then return nil end
    if now.month == 12 and now.day >= 20 then return now.year end
    if now.month == 1 and now.day <= 5 then return now.year - 1 end
end

local function BuildHoliday()
    holiday = CreateFrame("Frame", "FECMHoliday", UIParent, "BackdropTemplate")
    holiday:SetSize(420, 300)
    holiday:SetPoint("CENTER", 0, 80)
    holiday:SetFrameStrata("FULLSCREEN_DIALOG")
    holiday:SetToplevel(true)
    holiday:SetClampedToScreen(true)
    holiday:EnableMouse(true)
    holiday:SetMovable(true)
    holiday:RegisterForDrag("LeftButton")
    holiday:SetScript("OnDragStart", holiday.StartMoving)
    holiday:SetScript("OnDragStop", holiday.StopMovingOrSizing)
    T:Flat(holiday, T.BG, T.CONTROL_BORDER)
    T:Paint(function(accent) holiday:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    holiday:Hide()
    holiday:SetScript("OnHide", function(self) self:StopMovingOrSizing() end)
    ns.CloseOnEscape(holiday)
    T:TitleBar(holiday, HEADER)

    -- A night sky under the title: deep blue at the top fading into the
    -- window's own colour, with snow falling through it.
    local sky = CreateFrame("Frame", nil, holiday)
    sky:SetPoint("TOPLEFT", 1, -(HEADER + 1))
    sky:SetPoint("BOTTOMRIGHT", -1, 1)
    sky:SetClipsChildren(true)
    local glow = sky:CreateTexture(nil, "BACKGROUND")
    glow:SetPoint("TOPLEFT")
    glow:SetPoint("TOPRIGHT")
    glow:SetHeight(170)
    glow:SetColorTexture(1, 1, 1, 1)
    if glow.SetGradient and CreateColor then
        glow:SetGradient("VERTICAL", CreateColor(T.BG[1], T.BG[2], T.BG[3], 0), CreateColor(.10, .16, .34, .9))
    else
        glow:SetColorTexture(.10, .16, .34, .4)
    end
    -- Flakes of a few sizes, each falling at its own speed from its own
    -- spot, over and over; only while the window shows.
    for i = 1, 26 do
        local flake = sky:CreateTexture(nil, "ARTWORK")
        local size = 2 + (i * 7) % 4
        flake:SetSize(size, size)
        flake:SetColorTexture(1, 1, 1, .35 + ((i * 13) % 5) * .1)
        local x = ((i * 53) % 410) + 4
        flake:SetPoint("TOPLEFT", sky, "TOPLEFT", x, 8)
        local fall = flake:CreateAnimationGroup()
        fall:SetLooping("REPEAT")
        local move = fall:CreateAnimation("Translation")
        move:SetOffset(((i % 3) - 1) * 14, -270)
        move:SetDuration(6 + (i * 11) % 7)
        move:SetStartDelay((i * 0.37) % 5)
        fall:Play()
    end

    -- A row of the season's things from the game: fireworks, a gift, a
    -- snowball, each bobbing a little, out of step with the others.
    local ICONS = { 135989, 133202, 132387, 135808, 136006 }
    -- Everything else sits in front of the snow.
    local front = CreateFrame("Frame", nil, holiday)
    front:SetAllPoints()
    front:SetFrameLevel(sky:GetFrameLevel() + 2)
    local row = CreateFrame("Frame", nil, front)
    row:SetSize(#ICONS * 44 - 10, 34)
    row:SetPoint("TOP", 0, -(HEADER + 16))
    for i, file in ipairs(ICONS) do
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(34, 34)
        icon:SetPoint("LEFT", (i - 1) * 44, 0)
        icon:SetTexture(file)
        icon:SetTexCoord(.07, .93, .07, .93)
        local bob = icon:CreateAnimationGroup()
        bob:SetLooping("BOUNCE")
        local up = bob:CreateAnimation("Translation")
        up:SetOffset(0, 4)
        up:SetDuration(1.1 + i * .15)
        up:SetSmoothing("IN_OUT")
        bob:Play()
    end

    local heading = front:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    heading:SetPoint("TOP", row, "BOTTOM", 0, -14)
    heading:SetTextColor(1, .84, .35)
    heading:SetText("Happy holidays!")
    local body = T:Text(front, "GameFontHighlight")
    body:SetPoint("TOP", heading, "BOTTOM", 0, -12)
    body:SetWidth(370)
    body:SetJustifyH("CENTER")
    body:SetSpacing(3)
    body:SetText("Thank you for all your support this year. Your comments, ideas and bug reports"
        .. " have shaped this addon from the start.\n\nWishing you a happy festive season and a great new year.")
    local name = T:Text(front, "GameFontHighlight", T.MUTED)
    name:SetPoint("BOTTOMLEFT", 20, 20)
    name:SetText("Squirt")
    local done = T:Button(front, "Thanks!", 100, 24)
    done:SetPoint("BOTTOMRIGHT", -16, 14)
    T:Paint(function(accent) done:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    done:SetScript("OnClick", function() holiday:Hide() end)
end

function ns.ShowHoliday()
    if not holiday then BuildHoliday() end
    if ns.EditModeAway then ns.EditModeAway() end
    holiday:Show()
    holiday:Raise()
end

function ns.HolidayStart()
    local season = Season()
    if not season or ns.HolidaySeen() == season then return end
    local events = CreateFrame("Frame")
    local function Try()
        if ns.HolidaySeen() == season or InCombatLockdown() then return end
        -- After What's new, not over it.
        if ns.notes and ns.notes:IsShown() then return end
        events:UnregisterAllEvents()
        ns.SetHolidaySeen(season)
        if ns.Get("noWhatsNew") or SQUIRT_HOLIDAY_SHOWN == season then return end
        SQUIRT_HOLIDAY_SHOWN = season
        ns.ShowHoliday()
    end
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    C_Timer.After(5, function()
        Try()
        if ns.notes and ns.notes:IsShown() then ns.notes:HookScript("OnHide", function() C_Timer.After(1, Try) end) end
    end)
    events:SetScript("OnEvent", Try)
end
