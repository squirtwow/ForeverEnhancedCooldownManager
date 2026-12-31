-- Retail only (Squirt plays retail with a friend, 1 Jan 2027): the buffs
-- Blizzard's Cooldown Manager leaves out, for the Buffs bar's list.
-- Generated from the 12.1.7.71586 game tables (wago.tools db2), each ID
-- checked there: it exists and puts an aura on you. On Forever this file
-- does nothing.
--  * TALENT_AURAS: a talent's spell ID (class, spec and hero trees) and
--    the buffs it gives that Blizzard's lists miss. Spells.lua offers
--    them only while you have the talent (IsPlayerSpell).
--  * BUFFS: flasks, runes, potions, food, enchant procs, Shaman imbues,
--    Rogue poisons, group buffs and gathering tracking; each its section
--    and, where it's one class's, that class. Weapon oils, stones, ammo
--    and Paladin rites enchant the weapon (no aura), so they're not here.
local _, ns = ...
if not ns.RETAIL then return end

ns.RETAIL_TALENT_AURAS = {
    -- DEATHKNIGHT
    [1234559] = { 1234689 }, -- Desecrate
    [1238900] = { 1238902 }, -- Grave Mastery
    [1241858] = { 1270491 }, -- Unholy Devotion
    [1263743] = { 1263729 }, -- Blood Mist
    [1264296] = { 1264304 }, -- Lifeblood
    [1265574] = { 288977 }, -- Transfusion
    [1265790] = { 1265968, 1265982 }, -- Boiling Point
    [1267028] = { 1267044 }, -- Blood Bond
    [197147] = { 1227017 }, -- Festering Wound
    [205727] = { 205725 }, -- Anti-Magic Barrier
    [253593] = { 253595 }, -- Inexorable Assault
    [288848] = { 1278154 }, -- Necromancer's Cunning
    [316916] = { 1229313 }, -- Cleaving Strikes
    [374049] = { 454886 }, -- Suppression
    [374598] = { 454871, 374609 }, -- Blood Draw
    [377190] = { 377192, 377195 }, -- Enduring Strength
    [390283] = { 331931 }, -- Superstrain
    [391458] = { 391459 }, -- Sanguine Ground
    [391546] = { 1233429 }, -- March of Darkness
    [433934] = { 433981, 434493 }, -- Newly Turned
    [434028] = { 434029 }, -- Vampiric Speed
    [434033] = { 434034 }, -- Blood-Soaked Ground
    [434100] = { 434105, 334555, 434107 }, -- Vampiric Aura
    [434143] = { 460049 }, -- Infliction of Sorrow
    [437122] = { 440447 }, -- Death's Messenger
    [440031] = { 443532 }, -- Bind in Darkness
    [440282] = { 440290, 440289 }, -- Rune Carved Plates
    [443560] = { 469169 }, -- Swift and Painful
    [444008] = { 445163, 455044 }, -- On a Paler Horse
    [444010] = { 444347, 444010 }, -- Death Charge
    [444047] = { 444505 }, -- Mograine's Might
    [444083] = { 453773 }, -- Pact of the Apocalypse
    [454851] = { 454863 }, -- Vestigial Shell
    -- DEMONHUNTER
    [1215617] = { 1213511 }, -- Predator's Thirst
    [1242492] = { 1242504 }, -- Emptiness
    [1253415] = { 1256312 }, -- Celestial Echoes
    [1253676] = { 1265768, 1264087 }, -- Doomsayer
    [1256307] = { 1256308 }, -- Dark Matter
    [1260008] = { 1260013 }, -- Grim Focus
    [1266329] = { 1266616 }, -- Demon Muzzle
    [1266497] = { 1266619 }, -- First In, Last Out
    [1272422] = { 1272778 }, -- Voidrush
    [1272453] = { 1272462 }, -- Volatile Instinct
    [178940] = { 163073 }, -- Shattered Souls
    [204254] = { 163073 }, -- Shattered Souls
    [205411] = { 358528 }, -- Desperate Instincts
    [320331] = { 273238 }, -- Infernal Armor
    [320364] = { 427912, 427913, 427914, 427915 }, -- Immolation Aura
    [320378] = { 427912, 427913, 427914, 427915 }, -- Immolation Aura
    [320635] = { 198813 }, -- Vengeful Bonds
    [389688] = { 389890 }, -- Tactical Retreat
    [389705] = { 393009, 337546 }, -- Fel Flame Fortification
    [389720] = { 391171 }, -- Calcified Spikes
    [389846] = { 389847, 338804 }, -- Felfire Haste
    [390152] = { 393831 }, -- Collective Anguish
    [427776] = { 427901 }, -- Deflecting Dance
    [442502] = { 442503 }, -- Warblade's Hunger
    [452402] = { 162264, 452416, 1246160 }, -- Voidsurge
    [452406] = { 453286 }, -- Set Fire to the Pain
    [452410] = { 453314 }, -- Enduring Torment
    [452415] = { 452416, 1246160 }, -- Demonic Intensity
    -- DRUID
    [114107] = { 114108 }, -- Soul of the Forest
    [1213597] = { 382912 }, -- Perfectly-Honed Instincts
    [1217941] = { 1232285 }, -- Lifetreading
    [1232897] = { 378989, 378990, 378991, 378992 }, -- Lycara's Inspiration
    [1251876] = { 1251877 }, -- Gift of an Ancient Guardian
    [1253461] = { 1253462 }, -- Waking Nightmare
    [1264776] = { 1264618 }, -- Dryad's Dance
    [1264899] = { 1264905, 1264911 }, -- Spirit of the Thicket
    [1278789] = { 1278800 }, -- Natural Resilience
    [158476] = { 114108 }, -- Soul of the Forest
    [158477] = { 114108 }, -- Soul of the Forest
    [158504] = { 145162, 372152 }, -- Dream of Cenarius
    [159456] = { 1066, 33943, 40120, 165961, 439555 }, -- Travel Form
    [16949] = { 210649 }, -- Feral Instinct
    [203651] = { 1301989 }, -- Overgrowth
    [210706] = { 93622 }, -- Gore
    [289237] = { 236185, 236187, 236188, 290640, 295966, 411231 }, -- Master Shapeshifter
    [343238] = { 201192, 201589 }, -- Entangling Roots
    [377210] = { 372505 }, -- Ursoc's Fury
    [377847] = { 340556, 382912 }, -- Well-Honed Instincts
    [378988] = { 378989, 378990, 378991, 378992 }, -- Lycara's Teachings
    [385786] = { 385787 }, -- Matted Fur
    [391548] = { 252071, 421442 }, -- Ashamane's Guidance
    [392220] = { 1272262 }, -- Flash of Clarity
    [392302] = { 189877 }, -- Power of the Archdruid
    [394094] = { 394108 }, -- Sundered Firmament
    [400129] = { 400126 }, -- Forestwalk
    [400533] = { 400534 }, -- Wild Synthesis
    [424058] = { 274297 }, -- Boundless Moonlight
    [424113] = { 274297 }, -- The Eternal Moon
    [428859] = { 449001, 428866 }, -- Power of Nature
    [429536] = { 102560 }, -- Astral Insight
    [439882] = { 439887, 439888 }, -- Root Network
    [440118] = { 455496 }, -- Implant
    [450598] = { 450599 }, -- Astral Communion
    [455797] = { 455801 }, -- Cenarius' Might
    [468146] = { 468152, 203407 }, -- Reactive Resin
    [471492] = { 471491 }, -- Ursol's Warding
    -- EVOKER
    [1261448] = { 436336 }, -- Concentrated Power
    [1261452] = { 436336 }, -- Refined Essence
    [369990] = { 375583 }, -- Ancient Flame
    [371257] = { 381923 }, -- Renewing Breath
    [371806] = { 371807, 387642, 403760, 455962 }, -- Recall
    [372469] = { 372470 }, -- Scarlet Adaptation
    [374348] = { 374349 }, -- Renewing Blaze
    [375556] = { 378105 }, -- Tailwind
    [376207] = { 1239574 }, -- Delay Harm
    [395153] = { 373770, 373771 }, -- Sands of Time
    [404195] = { 404381, 404369 }, -- Defy Fate
    [406041] = { 406043 }, -- Nourishing Sands
    [406380] = { 413984 }, -- Mastery: Timewalker
    [410352] = { 410355, 413924, 414356 }, -- Stretch Time
    [410643] = { 410651 }, -- Molten Blood
    [431615] = { 409895 }, -- Reverberations
    [431657] = { 431654 }, -- Primacy
    [431874] = { 460688 }, -- Double-time
    [432008] = { 432061 }, -- Motes of Acceleration
    [436335] = { 436336 }, -- Mass Disintegrate
    [438587] = { 438588 }, -- Mass Eruption
    [441246] = { 441248 }, -- Unrelenting Siege
    [445074] = { 445134 }, -- Shape of Flame
    [459120] = { 459152 }, -- Rumbling Earth
    -- HUNTER
    [1232739] = { 1235388, 186254 }, -- Wildspeaker
    [1253172] = { 1292687, 271020 }, -- Shrapnel Bomb
    [1258404] = { 202627, 263892 }, -- Catlike Reflexes
    [1262409] = { 1262408 }, -- Lethal Calibration
    [1264291] = { 1236975 }, -- Blighted Quiver
    [1264775] = { 1236566, 1264774 }, -- Sharpened Fangs
    [1264934] = { 272790, 272795 }, -- Frenzy
    [1265051] = { 257946 }, -- Thrill of the Hunt
    [1311963] = { 459859 }, -- Bombardier
    [231548] = { 38373, 212704, 357140 }, -- The Beast Within
    [270581] = { 260387 }, -- Natural Mending
    [385539] = { 385540, 339400 }, -- Rejuvenating Wind
    [392053] = { 392054 }, -- Piercing Fangs
    [400456] = { 388909 }, -- Salvo
    [407412] = { 1265063 }, -- Bloody Frenzy
    [459546] = { 459547 }, -- No Hard Feelings
    [467644] = { 1232992 }, -- The Bell Tolls
    [467911] = { 467922 }, -- Bleak Powder
    [471348] = { 474257 }, -- On Target
    [472476] = { 472478 }, -- Ursine Fury
    [472550] = { 471881 }, -- Fury of the Wyvern
    [472707] = { 472708, 472710 }, -- Shell Cover
    [474738] = { 386877 }, -- Unerring Vision
    [474746] = { 474751, 474747 }, -- Solitary Companion
    -- MAGE
    [1216953] = { 327478, 382106 }, -- Freezing Winds
    [1243307] = { 453601, 458388 }, -- Aether Attunement
    [1244090] = { 1244092, 1244093 }, -- Temporal Realignment
    [1248825] = { 198121, 378760 }, -- Frostbite
    [1254756] = { 165979, 246261 }, -- Ignition
    [1254828] = { 288800, 288803, 383492, 383493 }, -- Wildfire
    [1261080] = { 1242974 }, -- Infused Splinters
    [190427] = { 36032, 145433 }, -- Arcane Charge
    [321387] = { 1217242, 321388, 321390 }, -- Enlightened
    [383634] = { 383637, 365199 }, -- Fiery Rush
    [383676] = { 393939 }, -- Impetus
    [383980] = { 383997 }, -- Arcane Tempo
    [384858] = { 384859, 384860 }, -- Orb Barrage
    [431189] = { 431190 }, -- Severe Temperatures
    [443783] = { 1247908 }, -- Splinterstorm
    [444752] = { 444754 }, -- Slippery Slinging
    [444986] = { 458411, 471742 }, -- Spellfrost Teachings
    [448658] = { 448659 }, -- Invocation: Arcane Phoenix
    [450831] = { 453385 }, -- Fire's Ire
    [451035] = { 451049 }, -- Burden of Power
    [451466] = { 166868 }, -- Pyromaniac
    [453282] = { 203277, 453283 }, -- Flame Accelerant
    -- MONK
    [1242910] = { 198533 }, -- Jade Infusion
    [1243287] = { 122783 }, -- Diffuse Magic
    [1248989] = { 1248992 }, -- Celestial Conduit
    [1262329] = { 1262768, 1263438 }, -- Empty the Cellar
    [1265129] = { 1265307 }, -- Bring Me Another
    [1265141] = { 1265140, 1265145 }, -- Bring Me Another
    [1266740] = { 1266743 }, -- Reinvigoration
    [1271105] = { 228563, 418361 }, -- Meditative Focus
    [1272821] = { 451242, 452684, 452685, 452688, 1250530, 1250961 }, -- Wisdom of the Wall
    [157411] = { 166646, 364944, 365080 }, -- Windwalking
    [196740] = { 196741 }, -- Hit Combo
    [202577] = { 205655 }, -- Dome of Mist
    [322740] = { 1242270 }, -- Mighty Stomp
    [325095] = { 344361 }, -- Touch of Death
    [325215] = { 344361 }, -- Touch of Death
    [343730] = { 178342, 212142, 330901, 1250997 }, -- Spinning Crane Kick
    [383714] = { 278767, 383733 }, -- Training of Niuzao
    [387046] = { 387047 }, -- Elusive Footwork
    [387276] = { 274774 }, -- Strength of Spirit
    [387638] = { 331512 }, -- Shadowboxing Treads
    [387991] = { 337993, 387995 }, -- Tear of Morning
    [388218] = { 388219, 388220 }, -- Calming Coalescence
    [388491] = { 287831, 287835, 287836, 287837, 388497, 388498, 388499, 388500 }, -- Secret Infusion
    [388511] = { 388513 }, -- Overflowing Mists
    [388548] = { 199565 }, -- Mists of Life
    [388551] = { 388555 }, -- Uplifted Spirits
    [388682] = { 276025 }, -- Misty Peaks
    [389579] = { 390105 }, -- Save Them All
    [392982] = { 331512 }, -- Shadowboxing Treads
    [394123] = { 337296, 450832 }, -- Fatal Touch
    [414131] = { 414143 }, -- Yu'lon's Grace
    [414132] = { 432180 }, -- Dance of the Wind
    [442747] = { 442749 }, -- Niuzao's Protection
    [443059] = { 448508 }, -- Jade Sanctuary
    [443087] = { 460127 }, -- Courage of the White Tiger
    [443566] = { 443569 }, -- Chi-Ji's Swiftness
    [443571] = { 443572 }, -- Inner Compass
    [443589] = { 443592 }, -- Unity Within
    [446260] = { 331673 }, -- Crane Style
    [450391] = { 450380 }, -- Chi Wave
    [450508] = { 450711, 450769, 450521, 450526, 450531 }, -- Aspect of Harmony
    [450529] = { 1292922 }, -- Coalescence
    [450553] = { 450552 }, -- Jade Walk
    [450560] = { 195381 }, -- Healing Winds
    [450569] = { 450574, 450572, 450571 }, -- Flow of Chi
    [450595] = { 450596 }, -- Spirit's Essence
    [450867] = { 450820, 450805 }, -- Purified Spirit
    [450870] = { 450769 }, -- Harmonic Gambit
    [450889] = { 451508, 451514 }, -- Balanced Stratagem
    [450912] = { 451084 }, -- Path of Resurgence
    [450986] = { 451061 }, -- Against All Odds
    [450991] = { 451214 }, -- Whirling Steel
    [450992] = { 451230 }, -- Predictive Training
    [450993] = { 451233 }, -- Vigilant Watch
    [451017] = { 451181 }, -- Clarity of Purpose
    [451036] = { 451452, 451253 }, -- Mantra of Purity
    [451043] = { 452701 }, -- Roar from the Heavens
    [451529] = { 451859 }, -- Knowledge of the Broken Temple
    [452137] = { 452117 }, -- Flurry of Xuen
    [454969] = { 454970 }, -- Memory of the Monastery
    [457974] = { 451943, 388193, 388203 }, -- Jadefire Stomp
    [467293] = { 388026 }, -- Jadefire Teachings
    [467316] = { 467317 }, -- Jade Empowerment
    -- PALADIN
    [1241288] = { 1241410, 1277026, 1291678 }, -- Hammer of Wrath
    [1241805] = { 1241866 }, -- Glistening Radiance
    [1241945] = { 333123, 337757, 385126 }, -- Blessing of Dusk
    [1263920] = { 1264050 }, -- Born in Sunlight
    [1270916] = { 210294 }, -- Divine Favor
    [1271221] = { 394709 }, -- Unending Light
    [1277651] = { 414204 }, -- Rising Sunlight
    [157047] = { 157128, 461578 }, -- Saved by the Light
    [183416] = { 333122, 337747, 385127 }, -- Blessing of Dawn
    [200430] = { 211210 }, -- Protection of Tyr
    [315867] = { 406957 }, -- Judgment
    [327977] = { 406957 }, -- Judgment
    [353367] = { 204150, 204335 }, -- Aegis of Light
    [358934] = { 204150, 204335 }, -- Aegis of Light
    [378279] = { 393108, 337852, 393879 }, -- Gift of the Golden Val'kyr
    [383388] = { 383389 }, -- Relentless Inquisitor
    [384914] = { 397191 }, -- Recompense
    [387791] = { 387792 }, -- Empyreal Ward
    [387801] = { 394454 }, -- Echoing Blessings
    [392938] = { 392939, 414407, 414408 }, -- Veneration
    [404834] = { 382522 }, -- Consecrated Blade
    [406101] = { 379017, 211903 }, -- Faith's Armor
    [414443] = { 414444, 414445 }, -- Shining Righteousness
    [431413] = { 431415 }, -- Sun Sear
    [431425] = { 431907, 431910, 463073 }, -- Sun's Avatar
    [431480] = { 431481 }, -- Gleaming Rays
    [431482] = { 431539 }, -- Morning Star
    [432615] = { 452244 }, -- Endless Wrath
    [432990] = { 442221 }, -- Unrelenting Charger
    [432992] = { 433710 }, -- Bonds of Fellowship
    [433015] = { 433019 }, -- Blessed Assurance
    [433106] = { 460822 }, -- Divine Guidance
    [445200] = { 445206 }, -- Blessing of An'she
    [447985] = { 447988, 448087, 196917, 448005 }, -- Light of the Martyr
    [448040] = { 448086, 448087 }, -- Bestow Light
    [461243] = { 414397 }, -- Light's Protection
    [461244] = { 414133, 461499 }, -- Overflowing Light
    [461287] = { 461471 }, -- Liberation
    [469309] = { 205191 }, -- Eye for an Eye
    [469434] = { 114250 }, -- Selfless Healer
    [469476] = { 355575 }, -- Divine Reach
    [85043] = { 85416 }, -- Grand Crusader
    -- PRIEST
    [108942] = { 335986 }, -- Phantasm
    [1240364] = { 423726 }, -- Death's Torment
    [1250378] = { 1250385 }, -- Spectral Illusion
    [1252217] = { 187464 }, -- Shadow Mend
    [193063] = { 193065 }, -- Protective Light
    [215768] = { 355851 }, -- Blaze of Light
    [321291] = { 390628 }, -- Death and Madness
    [372969] = { 1234583, 1235193 }, -- Holy Ray
    [373280] = { 1243113, 1243114 }, -- Idol of N'Zoth
    [373446] = { 373447, 337661 }, -- Translucent Image
    [373450] = { 337749 }, -- Light's Inspiration
    [377065] = { 194022, 377066 }, -- Mental Fortitude
    [390676] = { 390677, 215962 }, -- Inspiration
    [406788] = { 288343 }, -- Thought Harvester
    [414553] = { 28804, 414556 }, -- Epiphany
    [440766] = { 1246768 }, -- Assured Safety
    [450138] = { 450150 }, -- Void Empowerment
    [453783] = { 391403, 391401 }, -- Manifested Power
    [453845] = { 453850, 453846 }, -- Resonant Energy
    -- ROGUE
    [108209] = { 112942 }, -- Shadow Focus
    [1249809] = { 1249810 }, -- Finish the Job
    [1259469] = { 193358, 315997 }, -- Grand Melee
    [1265387] = { 1265787 }, -- Implacable
    [1265861] = { 1265935 }, -- Gravedigger
    [1265862] = { 1265935 }, -- Gravedigger
    [193539] = { 193538 }, -- Alacrity
    [196976] = { 196980 }, -- Master of Shadows
    [257505] = { 257506 }, -- Shot in the Dark
    [280716] = { 108211 }, -- Leeching Poison
    [378996] = { 426605 }, -- Recuperator
    [381543] = { 252277 }, -- Virulent Poisons
    [381839] = { 145211 }, -- Sleight of Hand
    [382015] = { 394203, 341134 }, -- The Rotten
    [382517] = { 341550, 383405 }, -- Deeper Daggers
    [382528] = { 393969 }, -- Danse Macabre
    [393970] = { 393971 }, -- Soothing Darkness
    [428387] = { 428389 }, -- Terrifying Pace
    [428486] = { 428488 }, -- Exhilarating Execution
    [454433] = { 457333, 457343 }, -- Death's Arrival
    [470669] = { 323558, 323559, 323560, 354835, 354838, 375913, 375914, 375915, 375916, 394136, 394138, 394140, 470671 }, -- Echoing Reprimand
    -- SHAMAN
    [1251026] = { 210727 }, -- Overcharge
    [1260666] = { 1260667 }, -- Fire Nova
    [1260874] = { 1260880 }, -- Primal Catalyst
    [1270450] = { 1270453 }, -- Mystic Knowledge
    [1279819] = { 381755 }, -- Primordial Bond
    [262647] = { 262652 }, -- Forceful Winds
    [377933] = { 329538 }, -- Astral Bulwark
    [378077] = { 131558 }, -- Spiritwalker's Aegis
    [378266] = { 329572 }, -- Flames of the Cauldron
    [381726] = { 298767 }, -- Mountains Will Fall
    [390370] = { 390371 }, -- Ashen Catalyst
    [443446] = { 444490 }, -- Final Calling
    [445025] = { 458269 }, -- Totemic Rebound
    [445034] = { 461242 }, -- Lively Totems
    [454026] = { 224125 }, -- Rolling Thunder
    [455096] = { 455097, 470532 }, -- Arc Discharge
    [455590] = { 457566 }, -- Earthsurge
    [462368] = { 462568 }, -- Elemental Resistance
    -- WARLOCK
    [108415] = { 108446, 281542 }, -- Soul Link
    [1250768] = { 1250772, 387458 }, -- Imp Gang Boss
    [1250897] = { 1281559 }, -- Hellbent Commander
    [1250921] = { 387496 }, -- Antoran Armaments
    [1265801] = { 1271712 }, -- Frequent Traveler
    [1268709] = { 1269643 }, -- Diabolic Oculi
    [1268884] = { 1269042 }, -- Manifested Avarice
    [1270695] = { 387062 }, -- Pact of the Eredar
    [1271699] = { 262080 }, -- Empowered Healthstone
    [1276746] = { 1276767 }, -- Tyrant's Oblation
    [1276748] = { 427687 }, -- Reign of Tyranny
    [1276947] = { 205146 }, -- Demonic Calling
    [1281511] = { 1281512 }, -- To Hell and Back
    [1311653] = { 108370, 228974 }, -- Soul Leech
    [266086] = { 266087 }, -- Rain of Chaos
    [267214] = { 272591 }, -- Sacrificed Souls
    [385881] = { 386869 }, -- Teachings of the Black Harvest
    [386124] = { 387847, 44977, 387846 }, -- Fel Armor
    [386194] = { 339673, 386195 }, -- Carnivorous Stalkers
    [386617] = { 171397 }, -- Demonic Fortitude
    [387108] = { 196546 }, -- Conflagration of Chaos
    [429115] = { 434559 }, -- Infernal Vitality
    [429130] = { 434561 }, -- Infernal Bulwark
    [429581] = { 456323 }, -- Abyssal Dominion
    [440059] = { 449587 }, -- Aura of Enfeeblement
    [449614] = { 61595 }, -- Demonic Soul
    [449701] = { 387636 }, -- Gorebound Fortitude
    [455449] = { 455489 }, -- Mark of Shatug
    [455450] = { 428453 }, -- Mark of F'harg
    -- WARRIOR
    [1261046] = { 1261148 }, -- Brute Force
    [1261057] = { 1261216 }, -- Master Tactician
    [1265570] = { 1265575 }, -- Executioner's Wrath
    [1270709] = { 1270840 }, -- Cut to the Bone
    [1271948] = { 1277108 }, -- Javelineer
    [184783] = { 199854 }, -- Tactician
    [202560] = { 1234772 }, -- Best Served Cold
    [262231] = { 262232 }, -- War Machine
    [319158] = { 266157 }, -- Victory Rush
    [382946] = { 392778 }, -- Wild Strikes
    [383287] = { 1265406 }, -- Bloodborne
    [383486] = { 200876, 383485 }, -- Focus in Chaos
    [383854] = { 280270 }, -- Improved Raging Blow
    [385704] = { 1265406 }, -- Bloodborne
    [386630] = { 386631, 386632, 346369, 346370 }, -- Battlelord
    [392936] = { 392937 }, -- Wrath and Fury
    [424742] = { 1244157, 384102, 1219209 }, -- Battlefield Commander
    [438590] = { 438591 }, -- Keep Your Feet on the Ground
    [438597] = { 438598 }, -- Storm Shield
    [444776] = { 446044, 458386 }, -- Relentless Pursuit
}

ns.RETAIL_BUFFS = {
    { section = "flasks", ids = { 1235111 } }, -- Flask of the Shattered Sun
    { section = "flasks", ids = { 1235110 } }, -- Flask of the Blood Knights
    { section = "flasks", ids = { 1235108 } }, -- Flask of the Magisters
    { section = "flasks", ids = { 1235057 } }, -- Flask of Thalassian Resistance
    { section = "flasks", ids = { 1264426 } }, -- Void-Touched
    { section = "flasks", ids = { 1276682 } }, -- Vantus Rune: Midnight Falls
    { section = "flasks", ids = { 1300174 } }, -- Vantus Rune: Rotmire
    { section = "potions", ids = { 1236994 } }, -- Potion of Recklessness
    { section = "potions", ids = { 1236616 } }, -- Light's Potential
    { section = "potions", ids = { 1236998 } }, -- Draught of Rampant Abandon
    { section = "potions", ids = { 1238443 } }, -- Potion of Zealotry
    { section = "potions", ids = { 1295147, 1295132 } }, -- Lustrous Gleam
    { section = "potions", ids = { 1295024 } }, -- Onerous Burden
    { section = "potions", ids = { 1263074 } }, -- Amani Extract
    { section = "potions", ids = { 1235568 } }, -- Light's Preservation
    { section = "potions", ids = { 1236551 } }, -- Shrouded in Void
    { section = "potions", ids = { 1236652 } }, -- Enlightened
    { section = "potions", ids = { 1239479 } }, -- Potion of Devoured Dreams
    { section = "food", ids = { -- Well Fed and Hearty Well Fed (533)
        19705, 19706, 19708, 19709, 19710, 19711, 24799, 24870, 25694, 25941, 33254, 33256,
        33257, 33259, 33261, 33263, 33265, 33268, 35272, 42293, 43764, 45245, 45619, 46682,
        46687, 46899, 53284, 57079, 57097, 57100, 57102, 57107, 57111, 57139, 57286, 57288,
        57291, 57294, 57325, 57327, 57329, 57332, 57334, 57356, 57358, 57360, 57363, 57365,
        57367, 57371, 57373, 57399, 59230, 62349, 64057, 65410, 65412, 65414, 65415, 65416,
        66623, 87545, 87546, 87547, 87548, 87549, 87550, 87551, 87552, 87554, 87555, 87556,
        87557, 87558, 87559, 87560, 87561, 87562, 87563, 87564, 87565, 87634, 87635, 87697,
        87699, 99305, 99478, 100368, 100373, 100375, 100377, 104264, 104267, 104271, 104272, 104273,
        104274, 104275, 104276, 104277, 104278, 104279, 104280, 104281, 104282, 104283, 105226, 108028,
        108031, 108032, 110645, 114733, 124151, 124210, 124211, 124212, 124213, 124214, 124215, 124216,
        124217, 124218, 124219, 124220, 124221, 125070, 125071, 125102, 125104, 125106, 125108, 125113,
        125115, 130342, 130343, 130344, 130345, 130346, 130347, 130348, 130350, 130351, 130352, 130353,
        130354, 130355, 130356, 131828, 133428, 133593, 133594, 133595, 133596, 134219, 134506, 134712,
        134887, 135076, 135440, 140410, 145304, 146804, 146805, 146806, 146807, 146808, 146809, 147312,
        159372, 160600, 160722, 160724, 160726, 160778, 160793, 160832, 160839, 160883, 160885, 160889,
        160893, 160895, 160897, 160900, 160902, 165802, 168349, 168475, 174062, 174077, 174078, 174079,
        174080, 175218, 175219, 175220, 175222, 175223, 175784, 175785, 177931, 180745, 180746, 180747,
        180748, 180749, 180750, 185736, 185786, 188534, 192004, 201223, 201330, 201332, 201334, 201336,
        201350, 201634, 201635, 201636, 201637, 201638, 201639, 201640, 201641, 201679, 201695, 207076,
        215607, 216343, 216353, 216828, 225597, 225598, 225599, 225600, 225601, 225602, 225603, 225604,
        225605, 225606, 226805, 226807, 230061, 251234, 251247, 251248, 257408, 257410, 257413, 257415,
        257418, 257420, 257422, 257424, 259448, 259449, 259452, 259453, 259454, 259455, 259456, 259457,
        262571, 267948, 267949, 267950, 267951, 272817, 285719, 285720, 285721, 286171, 288074, 288075,
        290467, 290468, 290469, 290726, 292884, 293778, 294238, 294365, 294439, 294472, 294473, 296178,
        296455, 297034, 297035, 297037, 297039, 297040, 297116, 297117, 297118, 297119, 308430, 308434,
        308474, 308488, 308504, 308506, 308509, 308514, 308520, 308525, 308629, 308637, 316243, 316863,
        316870, 316871, 319386, 320779, 321689, 327701, 327702, 327704, 327705, 327706, 327707, 327708,
        327709, 327714, 327715, 327851, 327860, 327877, 332915, 340111, 341449, 347173, 347520, 382145,
        382146, 382149, 382150, 382152, 382153, 382154, 382155, 382156, 382157, 382230, 382231, 382232,
        382234, 382235, 382236, 382246, 382247, 386723, 396092, 398458, 406941, 417336, 439608, 442522,
        451916, 451917, 451918, 451920, 451921, 454137, 454177, 454178, 454179, 454180, 455369, 456406,
        456410, 457049, 457284, 461845, 461853, 461854, 461855, 461856, 461857, 461858, 461859, 461860,
        461861, 461922, 461924, 461925, 461927, 461937, 461938, 461939, 461940, 461942, 461943, 461944,
        461945, 461946, 461947, 461948, 461949, 461957, 461958, 461959, 461960, 465481, 1219182, 1219183,
        1219184, 1219185, 1232086, 1232087, 1232089, 1232091, 1232313, 1232316, 1232317, 1232318, 1232320, 1232321,
        1232324, 1232325, 1232490, 1232491, 1232492, 1232493, 1232496, 1232498, 1232500, 1232501, 1232582, 1232584,
        1232585, 1233400, 1233401, 1233402, 1233403, 1233404, 1233405, 1233406, 1233407, 1233408, 1254815, 1283372,
        1284616, 1284617, 1284618, 1284619, 1294727, 1305151, 1305152, 1305154, 1305156, 454188, 462180, 462181,
        462182, 462183, 462184, 462185, 462186, 462187, 462188, 462189, 462190, 462191, 462192, 462193,
        462194, 462195, 462196, 462197, 462198, 462199, 462200, 462201, 462202, 462203, 462204, 462205,
        462206, 462207, 462208, 462209, 462210, 1232076, 1232078, 1232080, 1232082, 1233703, 1233704, 1233705,
        1233706, 1233707, 1233708, 1233709, 1233710, 1233711, 1233712, 1233713, 1233714, 1233715, 1233716, 1233717,
        1233718, 1233719, 1233720, 1233721, 1233722, 1233723, 1233724, 1233725, 1233726, 1233727, 1233728, 1233729,
        1233730, 1233731, 1233732, 1233733, 1284641, 1284642, 1284643, 1284644, 1284647, 1284648, 1284649, 1284650,
        1285644, 1305150, 1305153, 1305155, 1305157,
    } },
    { section = "enchants", ids = { 1241762 } }, -- Frenzied Focus
    { section = "enchants", ids = { 1241761 } }, -- Precision of the Dragonhawk
    { section = "enchants", ids = { 1241759 } }, -- Genius Insight
    { section = "enchants", ids = { 1241715 } }, -- Might of the Void
    { section = "enchants", ids = { 1241764 } }, -- Nature's Tenacity
    { section = "enchants", ids = { 1297652 } }, -- Rite of the Hash'ey
    { section = "imbues", class = "SHAMAN", ids = { 319773 } }, -- Windfury Weapon
    { section = "imbues", class = "SHAMAN", ids = { 319778 } }, -- Flametongue Weapon
    { section = "imbues", class = "SHAMAN", ids = { 382021, 382022 } }, -- Earthliving Weapon
    { section = "imbues", class = "SHAMAN", ids = { 457481 } }, -- Tidecaller's Guard
    { section = "imbues", class = "SHAMAN", ids = { 462742 } }, -- Thunderstrike Ward
    { section = "imbues", class = "ROGUE", ids = { 315584 } }, -- Instant Poison
    { section = "imbues", class = "ROGUE", ids = { 2823 } }, -- Deadly Poison
    { section = "imbues", class = "ROGUE", ids = { 8679 } }, -- Wound Poison
    { section = "imbues", class = "ROGUE", ids = { 381664 } }, -- Amplifying Poison
    { section = "imbues", class = "ROGUE", ids = { 3408 } }, -- Crippling Poison
    { section = "imbues", class = "ROGUE", ids = { 5761 } }, -- Numbing Poison
    { section = "imbues", class = "ROGUE", ids = { 381637 } }, -- Atrophic Poison
    { section = "group", ids = { 1459 } }, -- Arcane Intellect
    { section = "group", ids = { 21562 } }, -- Power Word: Fortitude
    { section = "group", ids = { 1126 } }, -- Mark of the Wild
    { section = "group", ids = { 6673 } }, -- Battle Shout
    { section = "group", ids = { 462854 } }, -- Skyfury
    { section = "group", ids = { 381732, 381741, 381746, 381748, 381749, 381750, 381751, 381752, 381753, 381754, 381756, 381757, 381758 } }, -- Blessing of the Bronze
    { section = "tracking", ids = { 2383 } }, -- Find Herbs
    { section = "tracking", ids = { 2580 } }, -- Find Minerals
    { section = "tracking", ids = { 43308 } }, -- Find Fish
}
