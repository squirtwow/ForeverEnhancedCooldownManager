-- Everything a bar can show, one entry each: your spells at their
-- highest known rank, your class's talent procs, your trinkets and usable bag
-- items, healthstones and potions whatever their rank, and spells added by
-- name or ID. Bars store each entry's key (a spell name, "item:<id>",
-- "slot:<n>" or "family:<name>"), so training a new rank, swapping a trinket
-- or carrying a better potion moves every bar along without any change to
-- the saved setup. Two more kinds of key carry a number after the name: a
-- fixed rank, "Name@N", and a spell pinned to one ID, "Name#ID" (S:Pin).
local _, ns = ...

local S = {}
ns.Spells = S

local BANK = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
local ITEM = Enum and Enum.SpellBookItemType or {}
local TRINKETS = { 13, 14 }
local BAGS = 4

-- Buffs that talents put on you, which have no spellbook entry. The Forever
-- client holds only these IDs (checked against its game data). Dark
-- Inspiration (build 70425) is the buff, never its hidden talent (1326159).
-- A warlock's Shadow (1293816) and Flame (426311), the two 20 second damage
-- buffs Shadow and Flame gives (a player's report, 26 Nov 2026), are named by
-- the talent's own text alone ($1293816d and $426311d in 426316), so nothing
-- in the tables leads to them and the generated lists can't find them.
local PROCS = {
    DRUID = { 16870, 16886 }, -- Clearcasting, Nature's Grace
    MAGE = { 12536 }, -- Clearcasting
    PRIEST = { 15271, 1326168 }, -- Spirit Tap, Dark Inspiration
    SHAMAN = { 16246, 16257 }, -- Clearcasting, Flurry
    WARRIOR = { 12966, 12880, 402975 }, -- Flurry, Enrage, Victorious
    WARLOCK = { 17941, 1293816, 426311 }, -- Shadow Trance, Shadow, Flame
    ROGUE = { 14143 }, -- Remorseless
    HUNTER = { 6150 }, -- Quick Shots
    PALADIN = { 20050, 20128 }, -- Vengeance, Redoubt
}
S.PROCS = PROCS
-- Buffs a talent of yours puts on your pet (a player's ask, 4 Dec 2026),
-- for a Pet Buffs bar alone (Core.lua ns.PetBar): listed as procs, marked
-- pet, only on such a bar (BarPage.lua Fits, Bars.lua B:Fits). Kept apart
-- from PROCS, which the Cooldown pulse is built from (yours only).
local PET_PROCS = {
    HUNTER = { 19615 }, -- Frenzy (the Frenzy talent's, 19621: Ranks.lua PASSIVE_BUFFS)
}
S.PET_PROCS = PET_PROCS

-- A buff's group version counts as the same buff. Salvation and Blessing of
-- Light have no pair now: since Forever's 30 Oct hotfix no trainer teaches
-- them or their group versions, and build 70753's data has no name for any of
-- the four, so Ranks.lua leaves them out. Nor has Blessing of Sanctuary:
-- neither it nor its group version is in Forever's data (build 70707).
local GROUP = {
    ["Mark of the Wild"] = "Gift of the Wild",
    ["Power Word: Fortitude"] = "Prayer of Fortitude",
    ["Arcane Intellect"] = "Arcane Brilliance",
    ["Divine Spirit"] = "Prayer of Spirit",
    ["Shadow Protection"] = "Prayer of Shadow Protection",
    ["Blessing of Might"] = "Greater Blessing of Might",
    ["Blessing of Wisdom"] = "Greater Blessing of Wisdom",
    ["Blessing of Kings"] = "Greater Blessing of Kings",
}
-- And the other way round (a player's report, 15 Nov 2026): a Gift of the
-- Wild icon glowed as missing while Mark of the Wild was on you.
local SINGLE = {}
for one, group in pairs(GROUP) do SINGLE[group] = one end

-- Names a later build gave a spell: one saved by its old name still counts
-- as the new one. Build 70291 dropped "Effect" from the trap debuffs' names
-- (and Grounding Totem's buff's), and "Aura" from Frost Trap's; build 70707
-- did the same for Explosive Trap's (its fire now shares the trap's name).
-- Build 70425 renamed the Skyborne's Read Ley Line and the paladin's two
-- Salvations (same spell IDs). The last three pairs go both ways (EITHER).
local RENAMED = {
    ["Immolation Trap Effect"] = "Immolation Trap",
    ["Freezing Trap Effect"] = "Freezing Trap",
    ["Frost Trap Aura"] = "Frost Trap",
    ["Grounding Totem Effect"] = "Grounding Totem",
    ["Explosive Trap Effect"] = "Explosive Trap",
    ["Read Ley Line"] = "Read Leyline",
    ["Blessing of Salvation"] = "Salvation",
    ["Greater Blessing of Salvation"] = "Mass Salvation",
    ["Elemental Mastery"] = "Lightning Mastery", ["Lightning Mastery"] = "Elemental Mastery",
    ["Totemic Projection"] = "Totemic Call", ["Totemic Call"] = "Totemic Projection",
    ["Twist of Light"] = "Unsealed Wrath", ["Unsealed Wrath"] = "Twist of Light",
}

-- Of those, the ones whose saved keys move over to the new name as the
-- profiles load (Core.lua): a spell from your spellbook is kept by its name
-- alone, so one kept under its old name matched nothing, and its icon and
-- pulse tick were gone. The trap names stay as they were saved, still
-- counting as the new ones.
local MOVED = { ["Read Ley Line"] = true, ["Blessing of Salvation"] = true, ["Greater Blessing of Salvation"] = true }

-- Names from Blizzard's notes for launch (3 Nov 2026), where which one your
-- game uses depends on its build and hotfixes: build 70707 has the three old
-- ones, 70753 only Unsealed Wrath, and a new name may come with a new spell
-- ID (no data has Totemic Call's new form). So each counts as the other, and
-- a saved key moves to whichever your own spellbook shows (FollowNames),
-- either way, as often as that changes. Showing neither, nothing moves.
local EITHER = {
    ["Elemental Mastery"] = true, ["Lightning Mastery"] = true,
    ["Totemic Projection"] = true, ["Totemic Call"] = true,
    ["Twist of Light"] = true, ["Unsealed Wrath"] = true,
}
-- A saved name, for this session: the name your spellbook shows instead.
local following = {}

-- Debuff IDs the game's skill data leaves out of a spell's ranks (the ranks
-- come from it, Ranks.lua), checked against build 70425's data: Judgement of
-- the Crusader's first rank puts its own debuff on the target (21183, a
-- player's report: rank 1 never lit on the Debuffs bar), and spells whose
-- debuff is another spell they trigger: Charge's stun (and a boar's Charge),
-- Intercept's stuns, Seal of Justice's stun, Nature's Grasp's roots, and
-- Frost and Ice Armor's chill on whoever hits you. And a totem's buff (a
-- player's report: they never lit): the spell you cast only summons the
-- totem, which gives the buff as another spell, checked against build 70753's
-- data. One rank's ID is enough: ns.AURA_FAMILIES has the buff's other ranks.
-- (Windfury and Flametongue Totem's are in ns.SPELL_AURAS, from the same data.
-- Totems that give you no buff, Searing Totem say, have nothing to light.)
-- And Turn Undead's with the Turn Evil talent (2026-11-13, an audit after a
-- player missed Shadow Vulnerability): the talent turns each rank into Turn
-- Evil's of that rank (1328374 to 1328372, checked against build 70938's
-- data), so the target carries those instead.
-- And Demonic Sacrifice (2026-11-16, a player's report: it glowed as missing
-- while up): the sacrificed demon's buff is a spell of its own, one per
-- demon (imp, voidwalker, succubus, felhunter), checked against build
-- 70938's data.
local EXTRA_IDS = {
    ["Demonic Sacrifice"] = { 18789, 18790, 18791, 18792 },
    ["Judgement of the Crusader"] = { 21183 },
    ["Charge"] = { 7922, 25999 },
    ["Intercept"] = { 20253, 20614, 20615 },
    ["Seal of Justice"] = { 20170 },
    ["Nature's Grasp"] = { 19970, 19971, 19972, 19973, 19974, 19975 },
    ["Frost Armor"] = { 6136 },
    ["Ice Armor"] = { 7321 },
    ["Turn Undead"] = { 1328374, 1328373, 1328372 },
    ["Strength of Earth Totem"] = { 8076 },
    ["Stoneskin Totem"] = { 8072 },
    ["Grace of Air Totem"] = { 8836 },
    ["Mana Spring Totem"] = { 5677 },
    ["Mana Tide Totem"] = { 16191 },
    ["Healing Stream Totem"] = { 5672 },
    ["Fire Resistance Totem"] = { 8185 },
    ["Frost Resistance Totem"] = { 8182 },
    ["Nature Resistance Totem"] = { 10596 },
    ["Windwall Totem"] = { 15108 },
    ["Grounding Totem"] = { 8178 },
}

-- A saved key's name now, for a spell that moved: a fixed rank's "@N" or a
-- pinned ID's "#ID" stays after it. Nil for any other key.
function S:NewName(key)
    if type(key) ~= "string" then return nil end
    local name, after = key:match("^([^#@]+)(.*)$")
    local now = name and (following[name] or MOVED[name] and RENAMED[name])
    return now and now .. after or nil
end

-- A table's entry for a spell's name, or for the name a later build gave it.
local function ByName(map, name)
    if not map then return nil end
    return map[name] or RENAMED[name] and map[RENAMED[name]]
end

-- The same for the bars (a trap's tick pace under its old name, Bars.lua).
function S:ByName(map, name)
    return ByName(map, name)
end

S.LINES = { procs = "Procs", items = "Items", added = "Added", totems = "Totems", weapons = "Weapon enchants", trinkets = "Trinkets",
    potions = "Potions" }
-- Retail's own lines on the Buffs list (RetailAuras.lua): its sections.
S.RETAIL_LINES = { talents = "Talents", flasks = "Flasks and runes", potions = "Potions", food = "Food", enchants = "Weapon enchants",
    imbues = "Imbues and poisons", group = "Group buffs", tracking = "Tracking" }

-- Healthstones and potions come in ranks, and you carry whichever you have:
-- a family is one entry for every rank of one, showing the best you carry.
-- Item IDs from the Forever client's own item tables (build 1.60.1.70009),
-- weakest first by what each restores. A rank's twins sit beside it:
-- Improved Healthstone's, the conjured Perishable potions (after the plain
-- ones, so they show first: they don't last), and the battleground and other
-- same-named ones. Discolored and Restored potions work differently, so
-- they stay single items.
local FAMILIES = {
    { key = "family:healthstone", name = "Healthstones", items = {
        19004, 5512, 19005, -- Minor
        19006, 5511, 19007, -- Lesser
        19008, 5509, 19009, -- Healthstone
        19010, 5510, 19011, -- Greater
        19012, 9421, 19013, -- Major
        224464, -- (retail's Demonic Healthstone)
    } },
    { key = "family:healing", name = "Healing Potions", items = {
        118, 268881, -- Minor
        858, 268882, -- Lesser
        929, 268883, -- Healing Potion
        1710, 223914, -- Greater
        3928, 18839, -- Superior, Combat Healing Potion
        13446, 223913, -- Major
    } },
    { key = "family:mana", name = "Mana Potions", mana = true, items = {
        2455, 3385, 3827, 6149, -- Minor, Lesser, Mana Potion, Greater
        13443, 18841, -- Superior, Combat Mana Potion
        13444, -- Major
    } },
}
S.FAMILIES = FAMILIES
-- Mana Potions are only offered to classes with mana (or kept on a bar).
local NO_MANA = { WARRIOR = true, ROGUE = true }
-- Only these classes fire bows, guns and crossbows, so only they use ammo.
local AMMO_CLASSES = { HUNTER = true, WARRIOR = true, ROGUE = true }
local FAMILY_NOTE = "Best you carry"

local familyOf, familyByKey = {}, {}
for _, family in ipairs(FAMILIES) do
    familyByKey[family.key] = family
    for _, id in ipairs(family.items) do familyOf[id] = family end
end
-- The item each family showed last, kept over each scan: what it shows while
-- the game hides your bags in a fight, or once you carry none.
local shown = {}

-- The entries, by key, and every spell ID in your spellbook (which forms you
-- know, Core.lua's Swap with my form).
local list, byKey, knownIDs = {}, {}, {}

local function Open(value)
    return not (issecretvalue and issecretvalue(value))
end

local function Text(value)
    return type(value) == "string" and Open(value) and value ~= "" and value or nil
end

-- Your class's pets' abilities with a cooldown (ns.PET_PULSE, from the game
-- data), by name, or none while the game won't say your class.
local function MyPets()
    local pets = ns.PET_PULSE
    local _, class = UnitClass("player")
    if not (pets and Open(class) and type(class) == "string") then return {} end
    return pets[class] or {}
end

-- The pet's own spell IDs of your class's pet ability that no class list
-- names (a felhunter's Devour Magic, an imp's Phase Shift, a voidwalker's
-- Suffering), or nil. The game finds no spell by a name only your pet
-- knows, so the add box couldn't find Devour Magic by name (a CurseForge
-- comment, 8 Dec 2026): it's offered, added and judged by these IDs. A name
-- the class lists hold (Spell Lock, a hunter's pet's Bite) goes as before.
local function PetOnly(name)
    if type(name) ~= "string" or (ns.RANKS and ns.RANKS[name]) then return nil end
    return MyPets()[name]
end

-- A hunter's traps: every rank of each shares one cooldown with the others,
-- so a trap's icon can show whichever you laid last (Show the trap I last
-- laid, Bars.lua).
local TRAPS = { ["Freezing Trap"] = true, ["Immolation Trap"] = true, ["Frost Trap"] = true, ["Explosive Trap"] = true }

-- The trap a bar entry is (by its key, a fixed rank's too), or nil.
function S:Trap(key)
    -- (Retail: traps don't share a cooldown there. Audit 31 Dec 2026.)
    if type(key) ~= "string" or RETAIL then return nil end
    local name = key:match("^[^@#]+")
    return TRAPS[name] and name or nil
end

-- The trap a spell ID lays (any rank's, from the game data: ns.RANKS), or
-- nil. A secret ID is never looked at. Made the first time it's asked.
local trapIDs
function S:TrapOf(id)
    if not Open(id) or type(id) ~= "number" then return nil end
    if not trapIDs then
        trapIDs = {}
        for name in pairs(TRAPS) do
            for _, each in ipairs(ns.RANKS and ns.RANKS[name] or {}) do trapIDs[each] = name end
        end
    end
    return trapIDs[id]
end

-- Spells pinned to one ID. Two spells can share a name (up to build 70707
-- the Skyborne's racial gives two buffs called Energized, 1270842 for 15
-- seconds and 1259691 for longer), and an entry kept by name watches every ID it
-- was given. On the Buffs and Debuffs bars, an ID whose name is already in
-- your lists, for another spell, goes on as an entry of its own, kept as
-- "Energized#1270842", which watches that ID alone (and the aura of its own
-- a passive gives). It needs nothing remembered (ns.CustomSpells): the key
-- carries it. Spell names never hold # or @, so no key saved before means
-- anything else now.
local MAX_ID = 2147483647 -- the biggest spell ID
local MAX_KEY = 64 -- the longest key a shared profile keeps (ProfileShare.lua)

-- A pinned key's spell name and ID, or nil for any other key.
local function Pinned(key)
    if type(key) ~= "string" then return nil end
    local name, id = key:match("^([^#@]+)#([1-9]%d*)$")
    id = tonumber(id)
    if not (name and id and id <= MAX_ID) then return nil end
    return name, id
end

function S:Pinned(key)
    return Pinned(key)
end

-- The key a spell's name and ID are pinned under, or nil when they can't be
-- (a name too long to share with the ID after it).
local function PinKey(name, id)
    if type(name) ~= "string" or name == "" or name:find("[#@]") then return nil end
    if type(id) ~= "number" or id < 1 or id > MAX_ID or id ~= math.floor(id) then return nil end
    local key = ("%s#%d"):format(name, id)
    return #key <= MAX_KEY and key or nil
end

-- How a pinned entry is named, in the window and under its icon.
local function PinName(name, id)
    return ("%s (ID %d)"):format(name, id)
end

function S:PinName(name, id)
    return PinName(name, id)
end

-- The spell's own name in an entry's key: without a fixed rank's "@N" or a
-- pinned ID's "#ID".
local function Base(key)
    return (key:gsub("@%d+$", ""):gsub("#%d+$", ""))
end

-- Each ID of an aura that's one buff in several (ns.AURA_FAMILIES: a totem
-- buff's ranks, Well Fed from any food), with all of them. Made the first
-- time it's needed, and again if the list itself changes.
local families, familyList = {}, nil
local function Family(id)
    if ns.AURA_FAMILIES ~= familyList then
        familyList, families = ns.AURA_FAMILIES, {}
        for _, ids in ipairs(familyList or {}) do
            for _, each in ipairs(ids) do families[each] = ids end
        end
    end
    return families[id]
end

-- Every spell ID a buff of this name can carry: the ranks you know, all ranks
-- in the game data, and its group version. A passive added by its ID also
-- carries the aura of its own it gives (Plainsrunning's speed buff), which
-- is what lights it on the Buffs or Debuffs bar. Any of them that leads to
-- an aura with another ID (Bloodrage's rage buff, Vanish's stealth, a
-- poison's debuff on the target, a totem's buff on everyone near it:
-- ns.SPELL_AURAS, and by the aura's name ns.NAME_AURAS) carries that too,
-- and an aura that's one buff in several IDs carries them all (a totem
-- buff's other ranks, Well Fed from another food). A consumable's buff
-- carries the same buff from the other items of its name (ns.NAME_AURAS
-- again: the greater potion's Fire Protection beside the potion's, every
-- Scroll of Agility rank's Agility). With no name, just the IDs known and
-- their auras (a spell pinned to one ID). A name a later build changed
-- counts as the new one too.
-- Retail's Cooldown Manager data (ReadViewer, below): each spell's other
-- aura IDs, and the buffs and procs tracked for your spec.
local RETAIL = ns.RETAIL
-- Retail's forms (audit 31 Dec 2026), beside Forms.lua's Forever ones: the
-- spells that give a warrior's stances, Shadowform, Subterfuge's Stealth and
-- talented Moonkin Form there; flight and its swimming count as Travel Form.
if RETAIL and ns.FORM_GIVERS and ns.FORM_LISTS and ns.FORMS then
    local more = { [17] = 386164, [18] = 386208, [19] = 386196, [28] = 232698, [30] = 115191, [31] = 197625 }
    for form, id in pairs(more) do
        ns.FORM_GIVERS[form] = ns.FORM_GIVERS[form] or {}
        table.insert(ns.FORM_GIVERS[form], id)
    end
    ns.FORMS[35], ns.FORM_LISTS[35], ns.FORM_GIVERS[35] = "Moonkin Form", 31, {}
    ns.FORM_LISTS[4], ns.FORM_LISTS[27], ns.FORM_LISTS[29] = 3, 3, 3
end
local viewerLinks, viewerBuffs = {}, {}

local function BuffIDs(name, known)
    local ids, seen = {}, {}
    local function Add(list)
        for _, id in ipairs(list or {}) do
            if not seen[id] then
                seen[id] = true
                ids[#ids + 1] = id
            end
        end
    end
    Add(known)
    -- Retail (audit 31 Dec 2026): the IDs known, and the other aura IDs
    -- Blizzard's Cooldown Manager links to them. Forever's tables by name
    -- below would add Forever's IDs.
    if RETAIL then
        for _, id in ipairs(known or {}) do Add(viewerLinks[id]) end
        return ids
    end
    local ranks, named = ns.RANKS or {}, ns.NAME_AURAS or {}
    if name then
        local now = RENAMED[name]
        Add(ranks[name])
        if GROUP[name] then Add(ranks[GROUP[name]]) end
        if SINGLE[name] then Add(ranks[SINGLE[name]]) end
        if now then Add(ranks[now]) end
        if now and GROUP[now] then Add(ranks[GROUP[now]]) end
        if now and SINGLE[now] then Add(ranks[SINGLE[now]]) end
        Add(named[name])
        if now then Add(named[now]) end
        Add(EXTRA_IDS[name])
        -- A pet's ability no class list names: every rank of the pet's own.
        Add(PetOnly(name))
    end
    for _, id in ipairs(known or {}) do
        Add(viewerLinks[id]) -- (retail: Blizzard's Cooldown Manager's other aura IDs, ReadViewer)
        Add(ns.PASSIVE_BUFFS and ns.PASSIVE_BUFFS[id])
        Add(ns.PASSIVE_DEBUFFS and ns.PASSIVE_DEBUFFS[id])
    end
    -- Only the IDs so far: an aura's own auras aren't followed.
    local auras = ns.SPELL_AURAS or {}
    for i = 1, #ids do Add(auras[ids[i]]) end
    for i = 1, #ids do Add(Family(ids[i])) end
    return ids
end

local function Add(entry)
    if byKey[entry.key] then return byKey[entry.key] end
    byKey[entry.key] = entry
    list[#list + 1] = entry
    return entry
end

-- Which of EITHER's names your spellbook shows, passives too, as last read.
local bookNames = {}

-- A warlock's Firestone and Spellstone go on a weapon from the bag, so no
-- spell in the spellbook is named for them. Each is an entry of its own in
-- the Weapon enchants section once you know any rank of the spell that
-- makes it, lit by any of its stones (Buffs.lua). From build 70790's data:
-- each rank of the maker, the spell its stone casts (in the same order) and
-- the stones' icon, which the maker shows too. Only for the Buffs bar: it has
-- no cooldown, and puts no aura on anyone.
local STONES = {
    { name = "Firestone", makers = { 6366, 17951, 17952, 17953 }, ids = { 758, 17945, 17947, 17949 }, icon = 134085 },
    { name = "Spellstone", makers = { 2362, 17727, 17728 }, ids = { 1237152, 1237156, 1237159 }, icon = 134131 },
}

local function AddStones()
    for _, stone in ipairs(STONES) do
        local best
        for rank, id in ipairs(stone.makers) do
            if knownIDs[id] then best = rank end
        end
        if best then
            local known = {}
            for i, id in ipairs(stone.ids) do known[i] = id end
            Add({ key = stone.name, name = stone.name, kind = "enchant", line = S.LINES.weapons, known = known,
                byRank = {}, rank = 0, spellID = stone.ids[best], icon = stone.icon, rankText = "" })
        end
    end
end

-- Arcane Blast's stacks (furiant on CurseForge, 30 Dec 2026): a debuff on
-- you, which the game never lets an addon pick out by its ID, so counted
-- from your casts instead (Buffs.lua F:StackCast). An entry of its own once
-- you know any rank (build 70707's data: up to 4 stacks, 15 sec from the
-- first cast). Only for the Buffs bar, as a stone is.
S.STACK_CASTS = { [400574] = true, [1239696] = true, [1239697] = true, [1239699] = true, [1239700] = true }
S.STACKS_NAME, S.STACKS_MAX, S.STACKS_LASTS = "Arcane Blast's stacks", 4, 15

local function AddStacks()
    if RETAIL then return end -- (Forever's Arcane Blast; retail's charges are a power)
    for id in pairs(S.STACK_CASTS) do
        if knownIDs[id] then
            -- (Listed with Arcane Blast, in its spellbook line.)
            local blast = byKey["Arcane Blast"]
            Add({ key = S.STACKS_NAME, name = S.STACKS_NAME, kind = "enchant", stacks = true, line = blast and blast.line or "",
                known = { 400573 }, byRank = {}, rank = 0, spellID = 400573,
                icon = C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(400573) or 135735, rankText = "" })
            return
        end
    end
end

-- Main hand enchant and Off hand enchant, for every class, first in the
-- Weapon enchants section: each lit by whatever is on that hand for a time,
-- an oil or a sharpening stone too, and showing which (Buffs.lua). Only for
-- the Buffs bar, as a stone is. Kept on a bar as "hand:main" and "hand:off"
-- (ProfileShare.lua knows them); each rests on its slot's own picture.
local HANDS = {
    { key = "hand:main", name = "Main hand enchant", slot = 16, icon = "Interface\\Paperdoll\\UI-PaperDoll-Slot-MainHand" },
    { key = "hand:off", name = "Off hand enchant", slot = 17, icon = "Interface\\Paperdoll\\UI-PaperDoll-Slot-SecondaryHand" },
}
S.HAND_KEYS = {}
for _, hand in ipairs(HANDS) do S.HAND_KEYS[hand.key] = true end

local function AddHands()
    for _, hand in ipairs(HANDS) do
        Add({ key = hand.key, name = hand.name, kind = "enchant", line = S.LINES.weapons, hand = hand.slot, known = {},
            byRank = {}, rank = 0, icon = hand.icon, rankText = "" })
    end
end

-- Retail (Squirt's idea, 1 Jan 2027): the spells inside your spellbook's
-- flyouts (a mage's portals, a hunter's Call Pet) and your pet's own, which
-- the book's lines leave out. Each a plain spell on its own line, as the
-- book's are; never a passive, nor a dungeon teleport (Path of ...).
local function RetailExtra(name, spellID, icon, line)
    if not (name and spellID) or name:find("^Path of ") then return end
    local entry = byKey[name] or Add({ key = name, name = name, kind = "spell", line = line, known = {}, byRank = {}, rank = -1 })
    entry.known[#entry.known + 1] = spellID
    knownIDs[spellID] = true
    if entry.rank < 0 then entry.spellID, entry.icon, entry.rank, entry.rankText = spellID, icon, 0, "" end
end

local function RetailFlyout(flyoutID)
    if not (GetFlyoutInfo and GetFlyoutSlotInfo) or type(flyoutID) ~= "number" then return end
    local ok, title, _, slots, known = pcall(GetFlyoutInfo, flyoutID)
    if not (ok and known and type(slots) == "number") then return end
    for slot = 1, slots do
        local got, spellID, _, isKnown, spellName = pcall(GetFlyoutSlotInfo, flyoutID, slot)
        if got and isKnown and C_Spell.IsSpellPassive and not C_Spell.IsSpellPassive(spellID) then
            RetailExtra(Text(spellName), spellID, C_Spell.GetSpellTexture(spellID), Text(title) or "")
        end
    end
end

local function RetailPet()
    local pet = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
    if not (pet and C_SpellBook.HasPetSpells) then return end
    local count = C_SpellBook.HasPetSpells()
    if type(count) ~= "number" then return end
    for index = 1, count do
        local kind = C_SpellBook.GetSpellBookItemType(index, pet)
        if kind ~= ITEM.FutureSpell and kind ~= ITEM.Flyout then
            local item = C_SpellBook.GetSpellBookItemInfo(index, pet)
            if item and not item.isPassive then
                RetailExtra(Text(item.name), item.spellID or item.actionID, item.iconID, "Pet")
            end
        end
    end
end

-- (Retail: a passive with a cooldown worth watching, a shaman's Reincarnation.)
local REINCARNATION = 20608

local function ScanSpellbook()
    if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines) then return end
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
        if info and not info.shouldHide and (info.offSpecID or 0) == 0 then
            local first = (info.itemIndexOffset or 0) + 1
            local last = (info.itemIndexOffset or 0) + (info.numSpellBookItems or 0)
            for index = first, last do
                local kind = C_SpellBook.GetSpellBookItemType(index, BANK)
                if RETAIL and kind == ITEM.Flyout then
                    local flyout = C_SpellBook.GetSpellBookItemInfo(index, BANK)
                    RetailFlyout(flyout and flyout.actionID)
                elseif kind ~= ITEM.FutureSpell and kind ~= ITEM.Flyout then
                    local item = C_SpellBook.GetSpellBookItemInfo(index, BANK)
                    local name = item and Text(item.name)
                    local spellID = item and (item.spellID or item.actionID)
                    if name and EITHER[name] then bookNames[name] = true end
                    -- (Retail: the dungeon teleports, Path of ..., left out:
                    -- dozens of them, nothing to track. Squirt, 31 Dec 2026.)
                    if name and spellID and (not item.isPassive or RETAIL and spellID == REINCARNATION) and not (RETAIL and name:find("^Path of ")) then
                        local sub = Text(item.subName) or ""
                        local rank = tonumber(sub:match("%d+")) or 0
                        local entry = byKey[name] or Add({ key = name, name = name, kind = "spell",
                            line = info.name or "", known = {}, byRank = {}, rank = -1 })
                        entry.known[#entry.known + 1] = spellID
                        knownIDs[spellID] = true
                        if rank > 0 then entry.byRank[rank] = { spellID = spellID, icon = item.iconID } end
                        if rank >= entry.rank then
                            entry.spellID, entry.icon, entry.rank = spellID, item.iconID, rank
                            entry.rankText = sub
                        end
                    end
                end
            end
        end
    end
    if RETAIL then RetailPet() end
    AddStones()
    AddStacks()
    AddHands()
    -- Totems and weapon enchants (a rogue's poisons and a warlock's stones
    -- too) are sections of their own on the lists, after your spellbook's
    -- lines, each in the order it came (the two hands first).
    local spells, totems, hands, weapons, enchants = {}, {}, {}, {}, ns.WEAPON_ENCHANTS or {}
    for _, entry in ipairs(list) do
        local section = spells
        if entry.hand then
            section = hands
        elseif entry.name:find(" Totem$") then
            section, entry.line = totems, S.LINES.totems
        elseif enchants[entry.name] then
            section, entry.line = weapons, S.LINES.weapons
        end
        section[#section + 1] = entry
    end
    local at = 0
    for _, section in ipairs({ spells, totems, hands, weapons }) do
        for _, entry in ipairs(section) do
            at = at + 1
            list[at] = entry
        end
    end
    for _, entry in ipairs(list) do
        entry.ids = BuffIDs(entry.name, entry.known)
        -- Every rank below the highest can also be tracked on its own, as
        -- "Name@N", for players who cast a lower rank on purpose.
        entry.lower = {}
        for rank = 1, entry.rank - 1 do
            local known = entry.byRank[rank]
            if known then
                local fixed = { key = entry.name .. "@" .. rank, name = entry.name .. " (Rank " .. rank .. ")",
                    baseName = entry.name, kind = "rank", line = entry.line, rank = rank, rankText = "Rank " .. rank,
                    spellID = known.spellID, icon = known.icon or entry.icon }
                byKey[fixed.key] = fixed
                entry.lower[#entry.lower + 1] = fixed
            end
        end
    end
end

-- The name your spellbook shows of two that count as one (EITHER): keys saved
-- under the other move over to it, in every profile (Core.lua), once each way.
-- With both in your spellbook they're two spells, and nothing moves.
local function FollowNames()
    local moved = false
    for name in pairs(bookNames) do
        local other = RENAMED[name]
        if not bookNames[other] and following[other] ~= name then
            following[other], following[name] = name, nil
            moved = true
        end
    end
    if moved and ns.RenameSaved then ns.RenameSaved() end
end

-- Retail (Squirt playing retail, 31 Dec 2026): Blizzard's own Cooldown
-- Manager data for your spec. Each spell's other aura IDs (a buff kept under
-- another ID than its spell), so the Buffs and Debuffs bars light for them,
-- and the buffs and procs it tracks for your spec (Lava Surge), listed with
-- the procs. On Forever, Ranks.lua does both, so this reads nothing there.
local viewerSeen = {}
local slotBuffs = {} -- (retail: each trinket slot's buffs, its procs too, as the game lists them: ReadViewer)
local function ReadViewer()
    wipe(viewerLinks)
    wipe(viewerBuffs)
    wipe(viewerSeen)
    wipe(slotBuffs)
    local api = C_CooldownViewer
    if not (RETAIL and api and api.GetCooldownViewerCategorySet and api.GetCooldownViewerCooldownInfo) then return end
    local kinds = Enum and Enum.CooldownViewerCategory or {}
    -- Tracked buffs and bars, raid buffs (Blessing of the Bronze), the ones
    -- for any spec, and your trinkets' (audit 31 Dec 2026: all nine sets).
    local buffKinds = { [kinds.TrackedBuff or 2] = true, [kinds.TrackedBar or 3] = true, [kinds.GroupBuff or 4] = true,
        [kinds.SpecAgnosticTracked or 6] = true, [kinds.EquipSlotTracked or 8] = true }
    for category = 0, 8 do
        local ok, ids = pcall(api.GetCooldownViewerCategorySet, category, false)
        for _, cooldownID in ipairs(ok and type(ids) == "table" and ids or {}) do
            local fine, info = pcall(api.GetCooldownViewerCooldownInfo, cooldownID)
            local spell = fine and type(info) == "table" and info.spellID
            -- What the trinket worn in a slot can put on you (1 Jan 2027): for
            -- the Trinket 1 and Trinket 2 entries (AddTrinkets), no proc of its own.
            local slot = fine and type(info) == "table" and category == (kinds.EquipSlotTracked or 8) and info.equipSlot
            if Open(slot) and type(slot) == "number" then
                local buffs = slotBuffs[slot] or {}
                slotBuffs[slot] = buffs
                for _, linked in ipairs(info.linkedSpellIDs or {}) do
                    if Open(linked) and type(linked) == "number" then buffs[#buffs + 1] = linked end
                end
                spell = nil
            end
            if Open(spell) and type(spell) == "number" then
                local links = viewerLinks[spell] or {}
                for _, linked in ipairs(info.linkedSpellIDs or {}) do
                    if Open(linked) and type(linked) == "number" then links[#links + 1] = linked end
                end
                viewerLinks[spell] = links
                -- And by the spell it's turned into, which your icon may show.
                local over = info.overrideSpellID
                if Open(over) and type(over) == "number" and over ~= spell then viewerLinks[over] = links end
                if buffKinds[category] and not viewerSeen[spell] then
                    viewerSeen[spell] = true
                    viewerBuffs[#viewerBuffs + 1] = spell
                end
            end
        end
    end
end

-- A buff offered on the Buffs list by its first ID's name: one your list
-- has by that name already (Dancing Rune Weapon, Voidform, Spell
-- Reflection: their buff under another ID) takes these IDs too, so its
-- Buffs bar spot lights (talent audit, 31 Dec 2026); else a new entry.
local function Offer(ids, line)
    local id = ids[1]
    local name = C_Spell.GetSpellName and Text(C_Spell.GetSpellName(id))
    if not name then return end
    local have = byKey[name]
    if have and have.ids then
        local seen = {}
        for _, old in ipairs(have.ids) do seen[old] = true end
        for _, new in ipairs(ids) do
            if not seen[new] then
                seen[new] = true
                have.ids[#have.ids + 1] = new
            end
        end
    elseif not have then
        Add({ key = name, name = name, kind = "proc", line = line, ids = ids, spellID = id,
            icon = C_Spell.GetSpellTexture(id), rankText = "" })
    end
end

-- Retail's own buffs (RetailAuras.lua, Squirt's idea, 1 Jan 2027: scan
-- what you have, plus short fixed lists): a talent's buffs only while you
-- have the talent, hero talents too (IsPlayerSpell: read again as your
-- talents or spec change, Bars.lua), then the fixed lists, a class's for
-- that class only.
local function RetailBuffs(class)
    local known = IsPlayerSpell or (C_SpellBook and C_SpellBook.IsSpellKnown)
    if known then
        for talent, auras in pairs(ns.RETAIL_TALENT_AURAS or {}) do
            local ok, has = pcall(known, talent)
            if ok and has == true then
                -- Each buff by its own name (one talent can give two).
                local byName = {}
                for _, id in ipairs(auras) do
                    local name = C_Spell.GetSpellName and Text(C_Spell.GetSpellName(id))
                    if name then
                        byName[name] = byName[name] or {}
                        table.insert(byName[name], id)
                    end
                end
                for _, ids in pairs(byName) do Offer(ids, S.RETAIL_LINES.talents) end
            end
        end
    end
    for _, buff in ipairs(ns.RETAIL_BUFFS or {}) do
        if not buff.class or buff.class == class then Offer(buff.ids, S.RETAIL_LINES[buff.section] or S.LINES.procs) end
    end
end

local function ScanProcs()
    local _, class = UnitClass("player")
    -- Retail: the buffs and procs Blizzard's Cooldown Manager tracks for
    -- your spec, unless the spellbook has them already.
    for _, id in ipairs(viewerBuffs) do
        local ids = { id }
        for _, linked in ipairs(viewerLinks[id] or {}) do ids[#ids + 1] = linked end
        Offer(ids, S.LINES.procs)
    end
    -- (Retail: Forever's lists step aside, their IDs aren't retail's;
    -- retail's own come instead.)
    if RETAIL then return RetailBuffs(class) end
    for _, id in ipairs(PROCS[class] or {}) do
        local name = C_Spell.GetSpellName and Text(C_Spell.GetSpellName(id))
        if name and not byKey[name] then
            Add({ key = name, name = name, kind = "proc", line = S.LINES.procs, ids = { id }, spellID = id,
                icon = C_Spell.GetSpellTexture(id), rankText = "" })
        end
    end
    -- Your pet's (a Pet Buffs bar's), unless the spellbook has it already.
    for _, id in ipairs(PET_PROCS[class] or {}) do
        local name = C_Spell.GetSpellName and Text(C_Spell.GetSpellName(id))
        if name and not byKey[name] then
            Add({ key = name, name = name, kind = "proc", line = S.LINES.procs, ids = { id }, spellID = id,
                icon = C_Spell.GetSpellTexture(id), rankText = "", pet = true })
        end
    end
end

local function ItemName(itemID, link)
    local name = Text(link) and link:match("%[(.-)%]")
    if not name and C_Item and C_Item.GetItemNameByID then name = Text(C_Item.GetItemNameByID(itemID)) end
    return name or ("Item " .. itemID)
end

local function AddItem(itemID, link, icon)
    return Add({ key = "item:" .. itemID, name = ItemName(itemID, link), kind = "item", line = S.LINES.items,
        itemID = itemID, icon = icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)), rankText = "" })
end

-- Moves a family on to the item it should show now: the best one you carry
-- and can use (a potion above your level can't be), else the best you carry,
-- else the one it showed before. Anything the game hides keeps it as it is.
-- Also notes the name of the one you carry, for its label (none when you're
-- out, or until the game has the name). The bars call this as your bags
-- change; true when anything changed.
function S:Pick(entry)
    local family = entry and entry.family
    if not family then return false end
    local best, carried
    for i = #family.items, 1, -1 do
        local id = family.items[i]
        local count = C_Item.GetItemCount(id, false, true)
        if not Open(count) then return false end
        if type(count) == "number" and count > 0 then
            local usable = C_Item.IsUsableItem(id)
            if not Open(usable) then return false end
            carried = carried or id
            if usable then
                best = id
                break
            end
        end
    end
    local have = carried ~= nil
    best = best or carried or entry.itemID
    local current = have and C_Item.GetItemNameByID and Text(C_Item.GetItemNameByID(best)) or nil
    if best == entry.itemID and have == entry.have and current == entry.current then return false end
    shown[entry.key] = best
    entry.itemID, entry.have, entry.current = best, have, current
    entry.icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(best) or entry.icon
    return true
end

-- Whether you carry any of a bag item, or any rank of a healthstone or potion
-- family: true or false, or nil while the game won't say (the bars then keep
-- what they knew). An item worn (a cloak with a use, say) counts as carried.
-- Only asked of bag items and families; trinkets and ammo aren't.
function S:Carries(entry)
    local ids
    if entry and entry.kind == "family" then
        ids = entry.family.items
    elseif entry and entry.kind == "item" then
        ids = { entry.itemID }
    else
        return nil
    end
    for _, id in ipairs(ids) do
        local count = C_Item.GetItemCount(id, false, true)
        if not (Open(count) and type(count) == "number") then return nil end
        if count > 0 then return true end
    end
    if entry.kind == "item" and C_Item.IsEquippedItem then
        local worn = C_Item.IsEquippedItem(entry.itemID)
        if not Open(worn) then return nil end
        if worn then return true end
    end
    return false
end

local function AddFamily(family)
    local itemID = shown[family.key] or family.items[1]
    local entry = Add({ key = family.key, name = family.name, kind = "family", line = S.LINES.items, family = family,
        itemID = itemID, icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID), rankText = FAMILY_NOTE })
    S:Pick(entry)
    return entry
end

-- Food, drink and recipes can be used but have no cooldown to show: food
-- and drink only wait out the game's short shared one (1 second; 10 for
-- alcohol). But for these Food & Drink items, whose own item data sets a
-- cooldown of their own (ItemEffect CoolDownMSec or CategoryCoolDownMSec
-- over the 1.5 second global cooldown), each with a name in ItemSparse, in
-- Blizzard's game tables for Forever build 1.60.1.70374 (read from the
-- installed game client) and 1.60.1.70245 alike. A player's report:
-- Thistle Tea couldn't be added. Tools/TestFoodCooldowns.mjs checks this
-- list against those tables.
local COOLDOWN_FOOD = {
    [1072] = true, -- Full Moonshine: 120 s, the potions' category (4)
    [6522] = true, -- Deviate Fish: 10 s of its own
    [6657] = true, -- Savory Deviate Delight: 10 s of its own
    [7676] = true, -- Thistle Tea: 300 s of its own, 120 s on category 1153
    [11951] = true, -- Whipper Root Tuber: 120 s on category 1153
}
local RECIPE, CONSUMABLE, FOOD_AND_DRINK = 9, 0, 5
local function NoCooldown(itemID)
    if not (C_Item and C_Item.GetItemInfoInstant) then return false end
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    if classID == RECIPE then return true end
    return classID == CONSUMABLE and subclassID == FOOD_AND_DRINK and not COOLDOWN_FOOD[itemID]
end

-- Your two trinket slots, whatever is in them, your ammunition for its
-- count (for a class that uses it), then usable items in your bags.
local AMMO = INVSLOT_AMMO or 0
local AMMO_ICON = "Interface\\Icons\\INV_Ammo_Arrow_01"

local function AddAmmo(itemID)
    Add({ key = "ammo", name = itemID and ("Ammo: " .. ItemName(itemID, GetInventoryItemLink("player", AMMO))) or "Ammo",
        kind = "ammo", line = S.LINES.items, slot = AMMO, itemID = itemID,
        icon = itemID and GetInventoryItemTexture("player", AMMO) or AMMO_ICON, rankText = "" })
end

-- Whether your class uses ammo. Any other class (a warlock on a profile
-- shared with a hunter, say) isn't offered it and passes over it on a bar,
-- where it stays for the characters that use it. Unknown: it does.
function S:UsesAmmo()
    if RETAIL then return false end -- (retail has no ammo)
    local _, class = UnitClass("player")
    if not (Open(class) and type(class) == "string") then return true end
    return AMMO_CLASSES[class] == true
end

-- A warlock's Soul Shards: one icon counting how many you carry, greyed at
-- 0, like the ammo. Offered in the Items list whether you carry any or not.
S.SOUL_SHARD = 6265
local SHARD_ICON = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02"

local function AddShards()
    local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(S.SOUL_SHARD)
    Add({ key = "shards", name = "Soul Shards", kind = "shards", line = S.LINES.items, itemID = S.SOUL_SHARD,
        icon = Open(icon) and icon or SHARD_ICON, rankText = "" })
end

-- Whether your class uses Soul Shards: only warlocks. Any other class on a
-- shared profile passes over them on a bar, where they stay for the
-- warlock. Unknown: it does.
function S:UsesShards()
    if RETAIL then return false end -- (retail's shards are a power, not an item)
    local _, class = UnitClass("player")
    if not (Open(class) and type(class) == "string") then return true end
    return class == "WARLOCK"
end

-- Trinket 1 and Trinket 2 (a player's report: no trinket buff and its time
-- on the Buffs page), for every class, in a Trinkets section of their own,
-- the Buffs bar's alone: each is the buff your trinket in that slot puts on
-- you as you use it, lit with its time left while it's up (the game's own
-- icon for it, as any buff's), greyed while it isn't. Kept on a bar as
-- "trinket:1" and "trinket:2" (ProfileShare.lua knows them); each rests on
-- its trinket's picture, or the slot's with none there. The buff is the use
-- spell's own (the spell C_Item.GetItemSpell names) for every trinket in
-- Forever's data (build 70888) but four, whose use casts another spell that
-- buffs you (TRINKET_BUFFS; Lifegiving Gem's by the game's script, which the
-- tables don't show, so kept by hand in the tool). The uses in
-- TRINKET_NO_BUFF put no buff on you (a summon, a heal, mana, a debuff on
-- your target, a buff on your pet, a 0.1 second immunity): that entry stays
-- missing and its hint says why. Printed by node Tools/MakeTrinketBuffs.mjs.
local TRINKET_BUFFS = {
    [23725] = { 23782 }, -- Lifegiving Gem
    [467499] = { 467498 }, -- item 230249
    [1295272] = { 1295661 }, -- Parachute-Priest Pager
    [1309685] = { 1309728 }, -- Satchel of Potions
}
local TRINKET_NO_BUFF = {}
for _, id in ipairs({
    835, 1139, 4073, 5579, 6251, 8312, 8342, 8344, 9515, 11209,
    13006, 13120, 13237, 14537, 15712, 17283, 17712, 18307, 18308, 18805,
    19804, 21954, 22563, 22564, 22891, 22999, 23064, 23075, 23133, 23134,
    23273, 23274, 23276, 23277, 23359, 23442, 23453, 23595, 23720, 24354,
    24531, 24532, 24571, 24854, 24865, 25112, 25892, 26066, 26391, 26789,
    28760, 30161, 435895, 435900, 436069, 436342, 436373, 436381, 436383, 438273,
    438305, 443265, 459221, 461084, 461231, 462214, 462358, 465789, 467459, 467525,
    467720, 468458, 474386, 1214206, 1214214, 1219506, 1226215, 1230980, 1232057, 1233908,
    1269268, 1269339, 1270941, 1292252, 1293306, 1294063, 1294617, 1295270, 1295271, 1296564,
    1296664, 1298497, 1299440, 1299443, 1302359, 1308917, 1315190, 1315557, 1315849, 1317424,
    1317740, 1318944, 1319256, 1320579,
}) do TRINKET_NO_BUFF[id] = true end

local TRINKET_ENTRIES = {
    { key = "trinket:1", name = "Trinket 1", slot = 13 },
    { key = "trinket:2", name = "Trinket 2", slot = 14 },
}
S.TRINKET_KEYS = {}
for _, trinket in ipairs(TRINKET_ENTRIES) do S.TRINKET_KEYS[trinket.key] = true end
local TRINKET_ICON = "Interface\\Paperdoll\\UI-PaperDoll-Slot-Trinket"

-- What each trinket slot held as last read, by slot: { why, item, name,
-- icon, spell, ids }. why: "empty" (nothing there), "nouse" (no use, or
-- one that's passive), "nobuff" (its use puts no buff on you), "loading"
-- (the game hasn't loaded it yet: asked to, and read again once it has,
-- Bars.lua) or "buff" (ids: its buff's IDs). Read out of a fight only: in
-- one the last read stays, and held says to read again as it ends
-- (Bars.lua); one the game won't say about keeps the last read too.
local worn, held = {}, false

local function ReadTrinket(slot)
    local id = GetInventoryItemID("player", slot)
    if not Open(id) then return nil end
    if id == nil then return { why = "empty" } end
    local api = C_Item and C_Item.GetItemSpell
    if type(id) ~= "number" or type(api) ~= "function" then return nil end
    local texture = GetInventoryItemTexture("player", slot)
    local read = { item = id, name = ItemName(id, GetInventoryItemLink("player", slot)), icon = Open(texture) and texture or nil }
    local ok, _, spell = pcall(api, id)
    if not (ok and Open(spell)) then return nil end
    if type(spell) ~= "number" then
        local cached = C_Item.IsItemDataCachedByID
        local loaded = type(cached) ~= "function" or cached(id)
        if Open(loaded) and loaded == false then
            if type(C_Item.RequestLoadItemDataByID) == "function" then pcall(C_Item.RequestLoadItemDataByID, id) end
            read.why = "loading"
        else
            read.why = "nouse"
        end
        return read
    end
    read.spell = spell
    if TRINKET_NO_BUFF[spell] then
        read.why = "nobuff"
        return read
    end
    -- (A trinket's own passive, should the game name one: no use.)
    local passive = C_Spell and C_Spell.IsSpellPassive
    if type(passive) == "function" then
        local asked, is = pcall(passive, spell)
        if asked and Open(is) and is == true then
            read.why = "nouse"
            return read
        end
    end
    read.why, read.ids = "buff", BuffIDs(nil, TRINKET_BUFFS[spell] or { spell })
    return read
end

local function AddTrinkets()
    local fighting = InCombatLockdown()
    held = false
    for _, trinket in ipairs(TRINKET_ENTRIES) do
        local read = not fighting and ReadTrinket(trinket.slot) or nil
        if read then worn[trinket.slot] = read end
        if fighting then held = true end
        read = worn[trinket.slot] or { why = "unread" }
        -- Retail: with the buffs the game says it can put on you, its procs
        -- too, so one with no use lights as well.
        local more = RETAIL and not fighting and read.item and slotBuffs[trinket.slot] or nil
        if more and #more > 0 then
            local ids, have = {}, {}
            for _, list in ipairs({ read.ids or {}, more }) do
                for _, id in ipairs(list) do
                    if not have[id] then
                        have[id] = true
                        ids[#ids + 1] = id
                    end
                end
            end
            read.why, read.ids, read.procs = "buff", ids, true
        end
        Add({ key = trinket.key, name = trinket.name, kind = "trinket", line = S.LINES.trinkets, trinket = trinket.slot,
            ids = read.ids or {}, icon = read.icon or TRINKET_ICON, rankText = "", worn = read })
    end
end

-- Potions (a player's ask, beside Trinkets): each potion you carry whose use
-- puts a buff on you, in a Potions section of its own, the Buffs bar's
-- alone, lit while that buff is on you. "potion:<item ID>" (ProfileShare.lua
-- knows it), resting on the potion's own picture. A potion is a consumable
-- the game files as a potion, an elixir or a flask, or one named so (elixirs
-- and flasks too since 2 Dec 2026). Each is its own entry, so a battle
-- elixir and a guardian elixir drunk together light one icon each. One whose
-- use only restores health or mana leaves nothing to watch: its spell's text
-- gives no time (no "sec", "min", "hour" or "Lasts") and is left out, as are
-- the Healing and Mana Potions families (Items). One whose text isn't loaded
-- yet is listed.
local POTION_CLASS, POTION_SUBCLASSES = 0, { [1] = true, [2] = true, [3] = true } -- potion, elixir, flask
local POTION_WORDS = { "Potion", "Elixir", "Flask" }

local function Lasts(spell)
    local api = C_Spell and C_Spell.GetSpellDescription
    if type(api) ~= "function" then return true end
    local ok, text = pcall(api, spell)
    if not ok or not Open(text) or type(text) ~= "string" or text == "" then return true end
    return text:find("%d+ sec") or text:find("%d+ min") or text:find("hour") or text:find("Lasts") or false
end

local function IsPotion(itemID, name)
    if familyOf[itemID] then return false end
    local info = C_Item and C_Item.GetItemInfoInstant
    if type(info) == "function" then
        local ok, _, _, _, _, _, class, sub = pcall(info, itemID)
        if ok and Open(class) and Open(sub) and class == POTION_CLASS and POTION_SUBCLASSES[sub] then return true end
    end
    if type(name) ~= "string" then return false end
    for _, word in ipairs(POTION_WORDS) do
        if name:find(word, 1, true) then return true end
    end
    return false
end

-- One potion's entry. carried: it's in your bags, so it must be a potion
-- with a buff to list; else it's one already on a Buffs bar, kept as it is.
-- A potion the game hadn't loaded when it was read (one just out of the mail,
-- seen 27 Nov 2026: listed only once it was moved in the bags): asked to load,
-- and read again once it has (GET_ITEM_INFO_RECEIVED, S:TrinketWaiting).
local potionWaiting = {}

local function AddPotion(itemID, link, icon, carried)
    local name = ItemName(itemID, link)
    local ok, _, spell = pcall(C_Item.GetItemSpell, itemID)
    if not (ok and Open(spell) and type(spell) == "number") then
        local cached = C_Item.IsItemDataCachedByID
        local loaded = type(cached) ~= "function" or cached(itemID)
        if Open(loaded) and loaded == false and type(C_Item.RequestLoadItemDataByID) == "function" then
            potionWaiting[itemID] = true
            pcall(C_Item.RequestLoadItemDataByID, itemID)
        end
        return
    end
    if carried and not (IsPotion(itemID, name) and Lasts(spell)) then return end
    Add({ key = "potion:" .. itemID, name = name, kind = "potion", line = S.LINES.potions, itemID = itemID,
        ids = BuffIDs(nil, { spell }), icon = icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)),
        rankText = "" })
end

local function AddPotions()
    if not (C_Container and C_Container.GetContainerNumSlots) then return end
    for bag = 0, BAGS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local itemID = info and info.itemID
            if itemID and Open(itemID) and not byKey["potion:" .. itemID] then
                AddPotion(itemID, info.hyperlink, info.iconFileID, true)
            end
        end
    end
    -- A potion on a Buffs bar stays when you've drunk your last one (seen
    -- 27 Nov 2026: it went off the bar the moment it was drunk), so its buff
    -- still lights for as long as it lasts.
    if type(ns.BarLists) ~= "function" then return end
    for _, key in ipairs(ns.BAR_KEYS or {}) do
        if ns.BAR_KIND and ns.BAR_KIND[key] == "buff" then
            for _, spells in ipairs(ns.BarLists(key)) do
                for _, name in ipairs(spells) do
                    local id = type(name) == "string" and tonumber(name:match("^potion:(%d+)$"))
                    if id and not byKey[name] then AddPotion(id, nil, nil, false) end
                end
            end
        end
    end
end

-- Whether a trinket slot was last read in a fight, so isn't read yet: read
-- again as it ends (Bars.lua).
function S:TrinketsHeld()
    return held
end

-- Whether a trinket worn now, or a potion carried, waits for the game to load
-- it (its use unknown): read again once it has (GET_ITEM_INFO_RECEIVED, Bars.lua).
function S:TrinketWaiting(itemID)
    if potionWaiting[itemID] then
        potionWaiting[itemID] = nil
        return true
    end
    for _, read in pairs(worn) do
        if read.why == "loading" and read.item == itemID then return true end
    end
    return false
end

-- What a trinket entry lights for, or why it can't: its row's hint (BarPage.lua).
function S:TrinketNote(entry)
    local read = entry and entry.worn or {}
    local why, name = read.why, read.name
    if why == "buff" and read.procs then return "It lights while a buff from " .. name .. " is on you, with its time left." end
    if why == "buff" then return "It lights while the buff from using " .. name .. " is on you, with its time left." end
    if why == "empty" then return "No trinket is in that slot, so it shows as missing." end
    if why == "nouse" then return name .. " has no use, so it shows as missing." end
    if why == "nobuff" then return "Using " .. name .. " puts no buff on you, so it shows as missing." end
    if why == "loading" then return "The game hasn't loaded " .. name .. " yet. It's read again once it has." end
    return "It lights while the buff from using the trinket in that slot is on you. Your trinkets are read out of combat."
end

local function ScanItems()
    for index, slot in ipairs(TRINKETS) do
        local itemID = GetInventoryItemID("player", slot)
        if itemID then
            local link = GetInventoryItemLink("player", slot)
            Add({ key = "slot:" .. slot, name = "Trinket " .. index .. ": " .. ItemName(itemID, link), kind = "slot",
                line = S.LINES.items, slot = slot, itemID = itemID,
                icon = GetInventoryItemTexture("player", slot), rankText = "" })
        end
    end
    local ammo = GetInventoryItemID("player", AMMO)
    if ammo and S:UsesAmmo() then AddAmmo(ammo) end
    if S:UsesShards() then AddShards() end
    -- Healthstones and potions, one entry each whatever rank you carry.
    local _, class = UnitClass("player")
    for _, family in ipairs(FAMILIES) do
        -- (Retail: Healthstones only; Forever's potions are never carried there,
        -- and retail's own are listed from your bags.)
        if not (family.mana and NO_MANA[class]) and not (RETAIL and family.key ~= "family:healthstone") then AddFamily(family) end
    end
    if C_Container and C_Container.GetContainerNumSlots then
        for bag = 0, BAGS do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                local itemID = info and info.itemID
                if itemID and not byKey["item:" .. itemID] and C_Item.GetItemSpell(itemID) and not NoCooldown(itemID) then
                    AddItem(itemID, info.hyperlink, info.iconFileID)
                end
            end
        end
    end
    -- Your trinkets' buffs, after the items (the Buffs page lists no items),
    -- then the buffs of the potions you carry.
    AddTrinkets()
    AddPotions()
end

-- Whether you or your pet know any of these spells: nil while the game
-- won't say.
local function Knows(ids)
    local book = C_SpellBook
    if not (book and book.IsSpellKnown) then return nil end
    local banks = { BANK }
    local pet = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet
    if pet then banks[2] = pet end
    local hidden = false
    for _, id in ipairs(ids or {}) do
        for _, bank in ipairs(banks) do
            local known = book.IsSpellKnown(id, bank)
            if not Open(known) then
                hidden = true
            elseif known then
                return true
            end
        end
    end
    if hidden then return nil end
    return false
end

-- Whether a spell ID in ns.RANKS is a debuff no one casts, there for the
-- Debuffs bar alone (ns.DEBUFF_AURAS: Charge Stun, Winter's Chill's, a
-- poison's on the target). No other bar goes by one: it never cools down.
local function DebuffAura(id)
    return ns.DEBUFF_AURAS ~= nil and ns.DEBUFF_AURAS[id] == true
end

-- A pet's ability that a class list names, for your class (ns.PET_SPELLS,
-- from the game data): a warlock's demon's (the succubus's Seduction, the
-- felhunter's Spell Lock) or a hunter's pet's (Growl, Bite, a boar's
-- Charge, a cat's Claw...): the pet's own spell IDs, or nil. Squirt's call
-- (2026-11-13), once the debuff audit made both demon spells warlock names,
-- then for a hunter's pets too ("Yea plz same as lock"): on a cooldown bar
-- each shows only while that pet is out (S:ForMe) and goes by the pet's
-- spell. Only your class's: a druid's Growl, Claw or Dash and a warrior's
-- Charge are their own spells. While the game won't say your class, a name
-- only that class has (Seduction, a pet's Bite), as before.
local function PetSpells(name)
    local pets = ns.PET_SPELLS
    if pets == nil or type(name) ~= "string" then return nil end
    local _, class = UnitClass("player")
    if Open(class) and type(class) == "string" then return pets[class] and pets[class][name] or nil end
    for owner, spells in pairs(pets) do
        if spells[name] and ns.SPELL_CLASSES and ns.SPELL_CLASSES[name] == owner then return spells[name] end
    end
    return nil
end

-- The highest rank of these spells that you or your pet know, or nil: a
-- hunter typing Growl means his pet's, not a druid's. Never a debuff no one
-- casts (the game may say you know Turn Evil's turn: the talent counts).
local function HighestKnown(ids)
    for i = #ids, 1, -1 do
        if not DebuffAura(ids[i]) and Knows({ ids[i] }) == true then return ids[i] end
    end
    return nil
end

-- The highest rank of these spells with a cooldown of its own (the game
-- data's, ns.COOLDOWNS), else the highest: what a spell no one knows yet
-- goes by. Where a druid's or warrior's spell and a pet's share a name
-- (Growl, Charge), the highest ranks are the pet's; a helper listed after
-- the spell itself (Frenzied Regeneration's 22845) has no cooldown to show.
-- A debuff no one casts only when the name has nothing else (Charge Stun):
-- Winter's Chill goes by its talent, Wound Poison by the craft.
local function Highest(ids)
    local cooldowns = ns.COOLDOWNS or {}
    local last
    for i = #ids, 1, -1 do
        if not DebuffAura(ids[i]) then
            if cooldowns[ids[i]] then return ids[i] end
            last = last or ids[i]
        end
    end
    return last or ids[#ids]
end

-- The pet's own spell your class's pet ability (PetSpells) takes with it
-- onto a cooldown bar when it was added with none of the pet's IDs, so it
-- goes by the pet's spell there (Tracked), never a debuff no one casts:
-- Spell Lock put on the Debuffs bar by its silence 24259, a hunter's Growl
-- saved in 1.5.7 by a druid's 6795. The rank you or your pet know, else the
-- highest, as adding the name there new gives (S:Resolve). Nil for
-- anything else: no bar or an aura bar, an entry pinned to one ID, or one
-- with a pet's ID already. (A review of the demon change, 2026-11-13: Spell
-- Lock on the Debuffs bar by 24259 was turned away from Cooldowns by name,
-- "is a debuff on your target", felhunter out or not.)
local function PetJoin(entry, bar)
    if not (entry and entry.added and not entry.pinned and bar ~= nil) then return nil end
    if ns.AURA_BARS and ns.AURA_BARS[bar] then return nil end
    local pet = PetSpells(entry.name)
    if not pet then return nil end
    for _, id in ipairs(entry.added) do
        for _, own in ipairs(pet) do
            if id == own then return nil end
        end
    end
    return HighestKnown(pet) or Highest(pet)
end

-- The spell an added entry's cooldown, range and tooltip go by: the ID it
-- was added with (the last, when it was given more), so a hunter's pet
-- ability goes by the pet's own spell. While you and your pet don't know
-- that one, the highest rank of its name you do (the pet out now has
-- another rank, or a druid's Growl was saved by name), else the one added.
-- One the game data no longer lists under that name (the teaching spell a
-- pet ability was saved by before) gives way to the data's highest rank,
-- unless that's a debuff no one casts: the felhunter's Spell Lock, added by
-- its ID, isn't its silence. A pet's ability (PetSpells) goes by the rank
-- of the pet's own spell you or your pet know (Spell Lock's rank 1 while the
-- felhunter has no rank 2), not its name's in ns.RANKS (the silence), and
-- one of the pet's own it was added with stays while no pet knows it (the
-- fox's Trickster's Dance: ns.RANKS holds the hunter's Beast Training
-- spell, which has no cooldown).
local function Tracked(name, added)
    local id = added[#added]
    -- (Retail: the ID added as it is; Forever's ranks of the name aren't retail's.)
    local ranks = not RETAIL and ns.RANKS and ns.RANKS[name] or nil
    -- A pet's ability no class list names (Devour Magic): the rank your pet
    -- knows, when that isn't the one added.
    local own = not ranks and PetOnly(name)
    if own and Knows({ id }) ~= true then return HighestKnown(own) or id end
    if not ranks or Knows({ id }) == true then return id end
    local pet = PetSpells(name)
    local known = HighestKnown(pet or ranks)
    if known then return known end
    for _, rank in ipairs(pet or {}) do
        if rank == id then return id end
    end
    for _, rank in ipairs(ranks) do
        if rank == id then return id end
    end
    local highest = Highest(ranks)
    if DebuffAura(highest) then return id end
    return highest
end

-- Anything on a bar that isn't in your spellbook or bags right now: spells
-- added by name or ID (each keeping the IDs it was added with, as added),
-- spells pinned to one ID (watching that one), items you've run out of (the
-- bars leave them off until you carry one again), your ammo with none
-- equipped, and Mana Potions kept on a bar by a class without mana (a
-- profile shared with one that has it). An added spell with one of its name
-- pinned beside it shows its own IDs in the list, so the two read apart.
-- Every list a bar has counts: each form's too (Swap with my form), so a
-- form's own show as you change into it.
local function ScanSaved()
    local custom = ns.CustomSpells and ns.CustomSpells() or {}
    local saves = {}
    for _, key in ipairs(ns.BAR_KEYS) do
        for _, spells in ipairs(ns.BarLists(key)) do
            for _, saved in ipairs(spells) do saves[#saves + 1] = saved end
        end
    end
    for _, saved in ipairs(saves) do
        if not byKey[saved] then
            local itemID = tonumber(saved:match("^item:(%d+)$"))
            if saved == "ammo" then
                -- None equipped now: shown empty, to a class that uses it.
                if S:UsesAmmo() then AddAmmo(nil) end
            elseif familyByKey[saved] then
                AddFamily(familyByKey[saved])
            elseif itemID then
                AddItem(itemID)
            elseif Pinned(saved) then
                -- Its own ID only: not its name's other ranks or group version.
                local name, id = Pinned(saved)
                Add({ key = saved, name = PinName(name, id), baseName = name, kind = "spell", line = S.LINES.added,
                    ids = BuffIDs(nil, { id }), spellID = id, icon = C_Spell.GetSpellTexture(id), rankText = "",
                    added = { id }, pinned = id })
            elseif custom[saved] then
                -- A scroll's imbue (Imbue Flame) is the Buffs bar's alone, as a stone is.
                local ids = BuffIDs(saved, custom[saved])
                Add({ key = saved, name = saved, kind = ns.IMBUE_SPELLS and ns.IMBUE_SPELLS[saved] and "enchant" or "spell",
                    line = S.LINES.added, ids = ids,
                    spellID = Tracked(saved, custom[saved]), icon = C_Spell.GetSpellTexture(ids[1]), rankText = "",
                    added = custom[saved] })
            end
        end
    end
    -- An entry kept by name beside a pinned one of that name is shown the
    -- same way, its ID in brackets ("Energized (ID 1259691)"), so the two
    -- read alike; shown is for the window only, the name stays the spell's.
    for _, entry in ipairs(list) do
        local plain = entry.pinned and byKey[entry.baseName]
        if plain and plain.added and not plain.shown then
            plain.shown = ("%s (%s %s)"):format(plain.name, #plain.added > 1 and "IDs" or "ID", table.concat(plain.added, ", "))
        end
    end
end

-- The list is only read when something wants it: after your spellbook, gear,
-- bags or bars change (S:Stale) it waits, and is read again the next time
-- anything looks in it. With your bars off, /ccm closed and the Cooldown
-- pulse off, nothing does, so it's never read at all.
local stale, reads = true, 0
-- Your talents' spells as last read (ns.TalentSpells): name = taken or not.
local talents = nil

function S:Scan()
    stale, reads = false, reads + 1
    talents = ns.TalentSpells and ns.TalentSpells() or nil
    wipe(list)
    wipe(byKey)
    wipe(knownIDs)
    wipe(bookNames)
    ReadViewer()
    ScanSpellbook()
    FollowNames()
    ScanProcs()
    ScanItems()
    ScanSaved()
    return list
end

local function Ready()
    if stale then S:Scan() end
end

-- Something the list holds may have changed: it's read again when next wanted.
function S:Stale()
    stale = true
end

-- How many times the list has been read, and whether it may hold something
-- new since the read-th time: read again since, or waiting to be.
function S:Reads()
    return reads
end

function S:Changed(read)
    return stale or reads ~= read
end

-- The list, read again first if anything changed since.
function S:Fresh()
    Ready()
    return list
end

-- Retail: the buffs and procs Blizzard's Cooldown Manager tracks for your
-- spec (ReadViewer), each as its IDs with its other aura IDs after, for Proc
-- alerts and the Cooldown pulse. Empty on Forever.
-- The procs among them, for Proc alerts and the pulse's proc sounds: not
-- the buff of a spell you cast yourself (Astral Shift, Ghost Wolf, a totem:
-- Squirt, 1 Jan 2027, a retail shaman's list ran off the page), which is
-- a spell of your spellbook by that name.
function S:ViewerProcs()
    Ready()
    local out = {}
    for _, id in ipairs(viewerBuffs) do
        local name = C_Spell.GetSpellName and Text(C_Spell.GetSpellName(id))
        local entry = name and byKey[name]
        if entry and entry.kind == "spell" then id = nil end
        -- (And by the game's own answer: a spellbook spell by that name, not
        -- a passive, as Flame Shock's debuff is under another ID than the spell.)
        if id and name and C_Spell.GetSpellInfo and C_SpellBook and C_SpellBook.FindSpellBookSlotForSpell then
            local ok, info = pcall(C_Spell.GetSpellInfo, name)
            local own = ok and type(info) == "table" and info.spellID
            if Open(own) and type(own) == "number" then
                local found, slot = pcall(C_SpellBook.FindSpellBookSlotForSpell, own)
                local passive = C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(own)
                if found and Open(slot) and slot and not passive then id = nil end
            end
        end
        local ids = { id }
        if id then
            for _, linked in ipairs(viewerLinks[id] or {}) do ids[#ids + 1] = linked end
            out[#out + 1] = ids
        end
    end
    return out
end

-- The list as last read, even if something has changed since. For the tests.
function S:List()
    return list
end

function S:Find(key)
    Ready()
    return byKey[key]
end

-- Whether a spell ID is in your spellbook (any rank you know is).
function S:KnowsID(id)
    Ready()
    return knownIDs[id] == true
end

-- Swap with my form: whether a bar entry can be cast in a form (that form's
-- list, ns.FORM_LISTS: Bear Form's counts for Dire Bear Form too), by the
-- game's own rules (Forms.lua), for a new form's list made from your normal
-- one. Items, ammo and any spell the rules don't name cast in every form. A
-- spell goes by its ID (the rank you know, a fixed rank's, a pinned one's),
-- else by its name's ranks in the game data (another character's, in a
-- shared profile). A rule that needs stealth too goes by its forms (Pounce
-- in Cat Form, Ambush in Stealth): a list is for a form, stealthed or not.
function S:FormCasts(key, form)
    local spells, rules, lists = ns.FORM_SPELLS, ns.FORM_RULES, ns.FORM_LISTS
    -- (Retail: Forever's form rules don't fit, so every spell goes along. Audit 31 Dec 2026.)
    if RETAIL or not (spells and rules and lists and type(key) == "string") then return true end
    local entry = self:Find(key) -- an item's has no spell
    local _, pinned = Pinned(key)
    local ids = entry and entry.spellID and { entry.spellID } or pinned and { pinned } or ns.RANKS and ns.RANKS[Base(key)] or {}
    for _, id in ipairs(ids) do
        local rule = spells[id] and rules[spells[id]]
        if rule then
            for _, at in ipairs(rule) do
                if lists[at] == form then return true end
            end
            return false
        end
    end
    return true
end

-- The classes whose talents give each proc, by the proc's name.
local procClasses
local function ProcClasses()
    if procClasses then return procClasses end
    procClasses = {}
    for class, ids in pairs(PROCS) do
        for _, id in ipairs(ids) do
            local name = C_Spell.GetSpellName and Text(C_Spell.GetSpellName(id))
            if name then procClasses[name] = (procClasses[name] or "") .. " " .. class end
        end
    end
    return procClasses
end

-- Whether a list of class tokens or race IDs ("DRUID HUNTER", "95 96") holds
-- yours: nil while the game won't say who you are.
local function Holds(list, mine)
    if not (Open(mine) and (type(mine) == "string" or type(mine) == "number")) then return nil end
    return (" " .. list .. " "):find(" " .. mine .. " ", 1, true) ~= nil
end

-- Whether a spell is only other classes' (its classes, or a proc's, name
-- none of yours); false while the game won't say your class, or when no
-- class is named.
function S:AnotherClass(key)
    -- (Retail: Forever's class lists don't fit there; audit 31 Dec 2026.)
    if type(key) ~= "string" or RETAIL then return false end
    local name = Base(key)
    local classes = (ByName(ns.SPELL_CLASSES, name) or "") .. " " .. (ProcClasses()[name] or "")
    if not classes:find("%a") then return false end
    local _, class = UnitClass("player")
    return Holds(classes, class) == false
end

-- Items on a bar by key: a trinket slot, a bag item, or a healthstone or
-- potion family.
local function ItemKey(key)
    return key:find("^item:%d+$") ~= nil or key:find("^slot:%d+$") ~= nil or key:find("^family:") ~= nil
end

-- Passive spells, by ID, from the game data (ns.PASSIVES, and the passives
-- with an aura of their own, a totem's buff among them), and every ID the
-- data covers: those and every ID in ns.RANKS, which are active unless
-- listed as passive. Gathered the first time it's asked.
local passiveIDs, coveredIDs
local function Gather()
    if passiveIDs then return end
    passiveIDs, coveredIDs = {}, {}
    for _, ids in pairs(ns.PASSIVES or {}) do
        for _, id in ipairs(ids) do passiveIDs[id], coveredIDs[id] = true, true end
    end
    for _, links in ipairs({ ns.PASSIVE_BUFFS or {}, ns.PASSIVE_DEBUFFS or {} }) do
        for id in pairs(links) do passiveIDs[id], coveredIDs[id] = true, true end
    end
    for _, ids in pairs(ns.RANKS or {}) do
        for _, id in ipairs(ids) do coveredIDs[id] = true end
    end
end
-- What the game said of spells the data doesn't cover.
local asked = {}

-- Whether a spell is passive: from the game data, or for a spell it doesn't
-- cover (one from a later build) from the game, never from a hidden answer.
-- Nil while no one can say.
local function IsPassive(id)
    if type(id) ~= "number" then return nil end
    -- (Retail: the game's own answer; Forever's data covers other spells under
    -- some of the same IDs.)
    if not RETAIL then
        Gather()
        if coveredIDs[id] then return passiveIDs[id] == true end
    end
    if asked[id] ~= nil then return asked[id] end
    local api = C_Spell and C_Spell.IsSpellPassive
    if not api then return nil end
    local ok, passive = pcall(api, id)
    if not (ok and Open(passive) and type(passive) == "boolean") then return nil end
    asked[id] = passive
    return passive
end

-- Why spells can't be tracked on a bar because they're passive: nil when
-- they can. Passive only when every one is (a name shared with an active
-- spell, a troll's Regeneration and a mage's, is told apart by its IDs) and
-- the game data or the game says so. A passive has nothing to track on the
-- Cooldowns or Utility bar, nor on the Buffs or Debuffs bar unless it gives
-- an aura of its own there that comes and goes (Plainsrunning's speed buff,
-- a talent's proc of the same name) or is one (a totem's buff). A debuff no
-- one casts (DebuffAura: Charge Stun) is tracked the same way, as the
-- debuff a passive gives: on the Debuffs bar only.
local function Untracked(name, ids, bar)
    if type(ids) ~= "table" or #ids == 0 then return nil end
    for _, id in ipairs(ids) do
        if not DebuffAura(id) and IsPassive(id) ~= true then return nil end
    end
    local buff, debuff, passive = false, false, false
    for _, id in ipairs(ids) do
        buff = buff or (ns.PASSIVE_BUFFS ~= nil and ns.PASSIVE_BUFFS[id] ~= nil)
        debuff = debuff or DebuffAura(id) or (ns.PASSIVE_DEBUFFS ~= nil and ns.PASSIVE_DEBUFFS[id] ~= nil)
        passive = passive or not DebuffAura(id)
    end
    -- (An extra bar goes by its kind: Buffs 2 as Buffs.)
    local kind = ns.BAR_KIND and ns.BAR_KIND[bar] or bar
    if (kind == "buff" and buff) or (kind == "debuff" and debuff) then return nil end
    if not passive then return name .. " is a debuff on your target. It only goes on the Debuffs bar." end
    if buff then return name .. " is passive. Only its buff can be tracked, on the Buffs bar." end
    if debuff then return name .. " is passive. Only its debuff can be tracked, on the Debuffs bar." end
    return name .. " is passive, so there's nothing to track."
end

-- The spells a bar entry is judged by: the ones it was added with (a pinned
-- one's ID), or for a name with nothing else to go on (another character's
-- spell that isn't in your spellbook), the game data's IDs for that name.
-- None for your own spells, procs and items: the spellbook passes over
-- passives.
local function Judged(key)
    local entry = byKey[key]
    if entry then return entry.added end
    local _, id = Pinned(key)
    if id then return { id } end
    local name = Base(key)
    return ByName(ns.RANKS, name) or ByName(ns.PASSIVES, name)
end

-- Why an entry can't be tracked on a bar because it's passive (Underwater
-- Breathing anywhere, Plainsrunning but on the Buffs bar), or nil.
function S:PassiveNote(key, bar)
    if type(key) ~= "string" then return nil end
    Ready()
    local entry = byKey[key]
    return Untracked(entry and entry.name or Base(key), Judged(key), bar)
end

-- The same for what "Add by name or spell ID" finds, as it would go on a bar:
-- judged by the ID dragged or typed, else the IDs it would be remembered by,
-- else the entry's. A troll mage dragging the troll's Regeneration is told
-- it's passive, though the mage's Regeneration is in the spellbook. Your
-- pet's ability added before by none of the pet's IDs (Spell Lock by its
-- silence) is judged on a cooldown bar by the pet's spell it takes there
-- (S:Resolve with the bar).
function S:AddNote(text, bar)
    local found, ids, id = self:Resolve(text, bar)
    if not found then return nil end
    local entry = byKey[found]
    return Untracked(entry and entry.name or found, (id and { id }) or ids or Judged(found), bar)
end

-- Debuffs your own spells put on you. Neither aura bar can show one added by
-- name: the Buffs bar reads your buffs, the Debuffs bar your target's debuffs,
-- and the game hides a debuff on you from a spell ID lookup. "Show your
-- debuffs on you", on either bar, shows them instead (Buffs.lua, F:ApplySelf).
local SELF_DEBUFFS = { [6788] = "Weakened Soul", [11196] = "Recently Bandaged", [25771] = "Forbearance" }

-- One line in the footer (two spilled out of the window in game; 94 letters,
-- Recently Bandaged's, fit on one).
local function SelfNote(name)
    return name .. " can't go on a bar by name. Tick \"Show your debuffs on you\" on Buffs or Debuffs."
end

-- Arcane Blast's stacks are one too (a player's 400573, 14 Dec 2026; the game
-- data marks it a debuff), but the spell itself goes on a cooldown bar by its
-- name: so by the stacks' ID on any bar, by name only on the aura bars.
local STACKS_ID, STACKS_SPELL = 400573, "arcane blast"
local STACKS_NOTE = "For Arcane Blast's stacks, tick \"Arcane Blast's stacks\" in the Buffs bar's list."

-- Why typed text (a name or spell ID) or a bar entry's key can't go on a bar
-- (bar: its key) because it's one of those debuffs, pointing to the tick that
-- shows it, or nil.
function S:SelfDebuffNote(text, bar)
    if type(text) == "number" then text = tostring(text) end
    if type(text) ~= "string" then return nil end
    local trimmed = Base(text:match("^%s*(.-)%s*$"))
    local id, lower = tonumber(trimmed), trimmed:lower()
    if not RETAIL and (id == STACKS_ID or (bar and ns.AURA_BARS[bar] and lower == STACKS_SPELL)) then return STACKS_NOTE end
    for spellID, name in pairs(SELF_DEBUFFS) do
        if spellID == id or name:lower() == lower then return SelfNote(name) end
    end
    return nil
end

-- The same while typing in the add box: from three letters, any of those
-- debuffs whose name holds the text, or nil.
function S:SelfDebuffMatch(text, bar)
    if type(text) ~= "string" then return nil end
    local lower = text:lower():match("^%s*(.-)%s*$")
    if #lower < 3 then return self:SelfDebuffNote(text, bar) end
    for _, name in pairs(SELF_DEBUFFS) do
        if name:lower():find(lower, 1, true) then return SelfNote(name) end
    end
    return self:SelfDebuffNote(text, bar) -- (Arcane Blast whole: "arcane" finds plenty else)
end

-- Whether every one of these IDs is an aura no one learns as a spell
-- (Energized from Read Leyline, Well Fed from food; ns.AURA_ONLY, from the
-- game data). A pet's ability (a bat's Sonic Blast) or a talent (Holy
-- Shield) isn't, though no class or race in the data names it: someone
-- knows it.
local function OnlyAuras(ids)
    local auras = ns.AURA_ONLY
    if not (auras and ids and ids[1]) then return false end
    for _, id in ipairs(ids) do
        if not auras[id] then return false end
    end
    return true
end

-- Buffs no one learns that are one buff in several IDs (Well Fed from any
-- food, Food, Drink), by the game's name for them: name -> first ID. The add
-- box finds them by name, as it does the spells someone learns (ns.RANKS).
-- Made the first time it's needed, and again if the list itself changes.
local auraNames, auraNamesFrom = nil, nil
-- And single auras no one learns either, asked for by players who could only
-- add them by ID: Holy Strength, the Crusader enchant's buff (Wreck, Discord,
-- 27 Nov 2026). By the game's own name, so it's found in any language.
-- (Demonic Brand needs nothing here: Ranks.lua already has it as a warlock
-- debuff, the talent 1293695 with its brand 1293696.)
-- And Find Minerals and Find Herbs (armrule, CurseForge, 14 Dec 2026):
-- learned with a profession, so no class's list has them, though each is a
-- buff on you like any other. And Boosted Disenchanting (armrule again, 24
-- Dec 2026), the buff from standing near an Arcane Salvager.
local NAMED_AURAS = { 20007, 2580, 2383, 1283701 }
local function AuraNames()
    if auraNames and auraNamesFrom == ns.AURA_FAMILIES then return auraNames end
    local found, ranks = {}, ns.RANKS or {}
    for _, ids in ipairs(ns.AURA_FAMILIES or {}) do
        if OnlyAuras(ids) then
            for _, id in ipairs(ids) do
                local name = C_Spell.GetSpellName and Text(C_Spell.GetSpellName(id))
                if name and not ranks[name] and not found[name] then found[name] = id end
            end
        end
    end
    for _, id in ipairs(NAMED_AURAS) do
        local name = C_Spell.GetSpellName and Text(C_Spell.GetSpellName(id))
        if name and not ranks[name] and not found[name] then found[name] = id end
    end
    -- Nothing named yet: try again next time rather than keep an empty list.
    if next(found) then auraNames, auraNamesFrom = found, ns.AURA_FAMILIES end
    return found
end

-- The buff a consumable puts on you (Elixir of the Mongoose, Flask of the
-- Titans, Rallying Cry of the Dragonslayer), by its name in lower case:
-- ns.ITEM_BUFFS, from the game data, holds each name with the spell ID of the
-- buff it puts on. No one learns one as a spell, and the game finds none by a
-- name while it isn't on you, so the add box looks them up here, as it does
-- the food buffs (AuraNames). Only the Buffs bar takes one (Bars.lua Vet).
-- Made the first time it's needed, and again if the list itself changes: the
-- add box reads it on every keystroke.
local buffNames, buffNamesFrom = nil, nil
local function ItemBuffs()
    if buffNames and buffNamesFrom == ns.ITEM_BUFFS then return buffNames end
    local found = {}
    for name in pairs(ns.ITEM_BUFFS or {}) do
        local lower = name:lower()
        -- Two names the same but for their capitals (none in the data now):
        -- the first alphabetically, so the same one is found every time.
        if not found[lower] or name < found[lower] then found[lower] = name end
    end
    -- Nothing in the list yet: try again next time rather than keep an empty one.
    if next(found) then buffNames, buffNamesFrom = found, ns.ITEM_BUFFS end
    return found
end

-- A consumable's buff by its spell ID (17539, Greater Arcane Elixir): the
-- game finds no name for one that isn't on you, so a typed ID found nothing
-- (Oleg, Discord, 11 Dec 2026). The name from ns.ITEM_BUFFS, or nil. Two
-- names for one buff: the first alphabetically, so it's the same every time.
local buffByID, buffByIDFrom = nil, nil
function S:ItemBuffName(id)
    if type(id) ~= "number" then return nil end
    if not (buffByID and buffByIDFrom == ns.ITEM_BUFFS) then
        local found = {}
        for name, buff in pairs(ns.ITEM_BUFFS or {}) do
            if not found[buff] or name < found[buff] then found[buff] = name end
        end
        if not next(found) then return nil end
        buffByID, buffByIDFrom = found, ns.ITEM_BUFFS
    end
    return buffByID[id]
end

-- Whether an entry on a bar is for you. One profile can serve every class and
-- race: each character passes over what only other characters can have, which
-- stays in the profile for them. Anything in your own spellbook, procs or bags
-- is yours. A passive added to a bar shows for no one where it has nothing to
-- track (S:PassiveNote), and stays in the profile. A buff added by name stays
-- on the Buffs bar whoever casts it (another class's buff can land on you, a
-- gnome priest's Contingency Plan too), unless it's a racial, which no one
-- else can give you. Otherwise a spell is yours when your class and race can
-- have it (ns.SPELL_CLASSES and ns.SPELL_RACES): so not another race's
-- racial (Plainsrunning's buff for anyone but a tauren), nor a race-only
-- class spell. A spell neither names (a profession's, another character's
-- general spell, an all-class one you haven't got) is yours on a cooldown bar
-- only once you know it. Ammo is only for the classes that use it; items are
-- everyone's (the bars leave off any you don't carry). A spell saved by a
-- name a later build changed goes by its new name's classes and races (a
-- hunter's Immolation Trap Effect). With remember, the IDs B:Add would
-- remember a spell by, it's judged as it would be once added, by those
-- IDs, and for good rather than just now: Bars.lua Vet turns away an add
-- that could never show for you, with nothing left in the window to take
-- it off (another class's or race's spell, or on a cooldown bar a buff's
-- ID no one learns, while the game says you don't know it). One you or
-- your pet don't know yet (a talent not taken, a demon's spell while
-- another demon is out, a pet's ability with no pet out) still goes on,
-- and shows once you do, as it always did.
function S:ForMe(key, bar, remember, ruled)
    if type(key) ~= "string" then return false end
    if key == "ammo" then return self:UsesAmmo() end
    if key == "shards" then return self:UsesShards() end
    Ready()
    -- Only with talent or Hide with talent (S:TalentHides): left off the
    -- bar, kept in the profile. (ruled: judged as if it had none, S:TalentAway.)
    if not (remember or ruled) and self:TalentHides(key, bar) then return false end
    -- A talent your spec has no point in leaves the cooldown bars, kept in
    -- the profile for the spec that has it (terninn, 18 Dec 2026: Preparation
    -- stayed on the bar after a dual spec swap). About to be added, it goes
    -- on, and shows once you take it.
    -- (Retail: a spell in your spellbook stays. The talent read there takes in
    -- other specs' and hero trees' nodes, so a name you have from elsewhere,
    -- a Mistweaver's Detox, read as untaken. Talent audit, 31 Dec 2026.)
    if not remember and talents and talents[Base(key)] == false and not (ns.AURA_BARS and bar and ns.AURA_BARS[bar])
        and not (RETAIL and byKey[key] and not byKey[key].added) then
        return false
    end
    local entry = byKey[key]
    if entry and not entry.added then return true end
    if ItemKey(key) then return true end
    local name = Base(key)
    local ids = entry and entry.ids
    if remember then
        if Untracked(name, remember, bar) then return false end
        -- As ScanSaved would watch it: a pinned one by its own ID alone.
        local _, pinned = Pinned(key)
        ids = BuffIDs(not pinned and name or nil, remember)
    elseif self:PassiveNote(key, bar) then
        return false
    end
    local added = entry ~= nil or remember ~= nil
    -- Retail (audit 31 Dec 2026): Forever's class and race lists don't fit
    -- (DK's Death Coil is a warlock's there), so none judge it.
    local classes = not RETAIL and ByName(ns.SPELL_CLASSES, name) or nil
    local procs = not RETAIL and ProcClasses()[name] or nil
    local races = not RETAIL and ByName(ns.SPELL_RACES, name) or nil
    local racial = races and not classes and not procs
    if added and (ns.BAR_KIND and ns.BAR_KIND[bar] or bar) == "buff" and not racial then return true end
    if classes or procs then
        -- While the game won't say your class, it's yours, as it always was.
        local _, class = UnitClass("player")
        if Holds((classes or "") .. " " .. (procs or ""), class) == false then return false end
        -- A pet's ability on a cooldown bar (PetSpells: a warlock's
        -- succubus's Seduction or felhunter's Spell Lock, a hunter's pet's
        -- Growl, Bite or a boar's Charge) shows only while you or your pet
        -- know it, so while a pet that has it is out, as a demon's did before
        -- the debuff audit gave it a class (Squirt, 2026-11-13: "only show if
        -- that pet is out and it's on the bar", then "Yea plz same as lock"
        -- for a hunter's pets, which showed for every hunter, pet out or
        -- not). Another pet out, or none: hidden, kept in the profile. About
        -- to be added (remember), it goes on whichever pet is out, or none.
        -- The IDs it was added with count too (a rank the data doesn't have
        -- yet). A druid's Growl and a warrior's Charge aren't these.
        local pet = not remember and not (ns.AURA_BARS and ns.AURA_BARS[bar]) and PetSpells(name)
        if pet then
            local known = {}
            for _, id in ipairs(pet) do known[#known + 1] = id end
            for _, id in ipairs(entry and entry.added or {}) do known[#known + 1] = id end
            return Knows(known) ~= false
        end
        if not races then return true end
    end
    if races then
        local race
        if UnitRace then race = select(3, UnitRace("player")) end
        local holds = Holds(races, race)
        if holds ~= nil then return holds end
    end
    -- Anything else not in your spellbook isn't yours, unless added by name
    -- or ID. On the Buffs or Debuffs bar that stays, as it always did: a
    -- talent's or item's effect (an item's Armor Shatter)
    -- is never a spell you know, and only lights while it's up. On a cooldown
    -- bar it's yours once you or your pet know it (and while the game won't
    -- say). About to be added there, only an aura's ID no one ever learns is
    -- judged by that now: anything else goes on, shown once it's known.
    if not added then return false end
    if ns.AURA_BARS and ns.AURA_BARS[bar] then return true end
    if remember and not OnlyAuras(remember) then return true end
    return Knows(ids) ~= false
end

-- Whether an entry on a bar shows there for no one, whichever character
-- uses the profile: on the Cooldowns or Utility bar, a spell no class, race
-- or proc names, remembered only by auras no one learns as a spell (a
-- buff's ID ticked there before such an add was turned away). It's hidden
-- from everyone, with nothing in the window to take it off: Clear takes
-- these too (Bars.lua B:Clear). A pet's ability or a talent another
-- character added stays for them.
function S:Leftover(key, bar)
    if type(key) ~= "string" or (ns.AURA_BARS and ns.AURA_BARS[bar]) then return false end
    Ready()
    local entry = byKey[key]
    local name = Base(key)
    if ByName(ns.SPELL_CLASSES, name) then return false end
    if ProcClasses()[name] or ByName(ns.SPELL_RACES, name) then return false end
    return OnlyAuras(entry and entry.added)
end

-- Whether an entry on a cooldown bar is your class's pet ability hidden now
-- only because no pet that knows it is out (S:ForMe's pet rule: a hunter's
-- Growl with no pet, a boar's Charge with a wolf out, a warlock's Spell Lock
-- with the imp). It's still yours: the bar's page lists it, saying so, to
-- be unticked, Clear takes it, and adding it again says why it isn't
-- showing (Bars.lua). A review of the hunter change (2026-11-13) found a
-- boar's Charge stuck in the profile once the boar was gone, with no row,
-- no icon and no Clear to take it off. A pet's ability no class list names
-- (the voidwalker's Consume Shadows) isn't one: as before, it could be
-- another character's.
-- Only with talent and Hide with talent (Zero's idea, Squirt's yes 21 Dec
-- 2026; Core.lua ns.TalentRules): whether an entry's talent rule leaves it
-- off its bar now. Only with: while your active spec hasn't got the talent.
-- Hide with: while it has. While your talents can't be read, or the talent
-- isn't one of your class's, it shows.
function S:TalentHides(key, bar)
    if type(key) ~= "string" or bar == nil or not ns.TalentRules then return false end
    local rule = ns.TalentRules(bar)[key]
    if type(rule) ~= "string" then return false end
    Ready()
    local has = talents and talents[rule:sub(2)]
    if has == nil then return false end
    if rule:sub(1, 1) == "+" then return has == false end
    return has == true
end

-- Whether an entry is off its bar only for its talent rule, so the bar's
-- page still lists it, to be changed back.
function S:TalentAway(key, bar)
    return self:TalentHides(key, bar) and self:ForMe(key, bar, nil, true)
end

-- Whether a name is one of your class's talents as last read: true or
-- false, or nil while your talents can't be read.
function S:IsTalent(name)
    Ready()
    if not talents then return nil end
    return type(name) == "string" and talents[name] ~= nil
end

-- The talent's name as your talents spell it (any capitals typed), or nil.
function S:TalentName(name)
    Ready()
    if not (talents and type(name) == "string") then return nil end
    if talents[name] ~= nil then return name end
    local lower = name:lower()
    for known in pairs(talents) do
        if known:lower() == lower then return known end
    end
end

function S:PetAway(key, bar)
    if type(key) ~= "string" or (ns.AURA_BARS and ns.AURA_BARS[bar]) then return false end
    if not PetSpells(Base(key)) or self:PassiveNote(key, bar) then return false end
    return not self:ForMe(key, bar)
end

-- The IDs your class's pet ability is judged and kept by as it's dragged
-- onto a cooldown bar from another bar (Bars.lua B:Transfer, B:CanTrade on
-- the Layout page): the ones it was added with, with the pet's own spell
-- joining them when none is (PetJoin; true then too), as adding its name on
-- that bar does. Judged by these as about to be added (S:ForMe's remember),
-- it moves whichever pet is out, or none, and stays hidden there till a pet
-- that knows it is out (S:PetAway). Nil for anything else, judged as
-- before. Squirt, 2026-11-13 ("Yea"), after the reviews of the demon and
-- hunter changes found such a move turned away with "can't show on the ...
-- bar for you" while no such pet was out.
function S:PetMove(key, bar)
    if type(key) ~= "string" or (ns.AURA_BARS and ns.AURA_BARS[bar]) then return nil end
    Ready()
    local entry = byKey[key]
    if not (entry and entry.added and not entry.pinned and PetSpells(entry.name)) then return nil end
    local join = PetJoin(entry, bar)
    if not join then return entry.added end
    local ids = {}
    for i, id in ipairs(entry.added) do ids[i] = id end
    ids[#ids + 1] = join
    return ids, true
end

-- The auras one spell ID can carry: its own, and those it leads to (BuffIDs,
-- with no name). For an icon fixed to one rank ("Name@N"), which has no
-- IDs of its own to go by.
function S:AuraIDs(id)
    return BuffIDs(nil, { id })
end

-- An entry's icon, even for a spell you haven't learned yet (from the game
-- data), so the window only shows a question mark for something unknown.
function S:Icon(key)
    Ready()
    local entry = byKey[key]
    if entry and entry.icon then return entry.icon end
    local _, pinned = Pinned(key)
    local ids = pinned and { pinned } or type(key) == "string" and ByName(ns.RANKS, Base(key))
    -- The first ID your game knows: a rank from a later build may be first.
    for _, id in ipairs(ids or {}) do
        local icon = C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
        if icon then return icon end
    end
    return 134400
end

-- Trinkets, bag items, healthstones and potions, ammunition and Soul
-- Shards: nothing that puts an aura on anyone.
function S:IsItem(entry)
    return entry.kind == "item" or entry.kind == "slot" or entry.kind == "ammo" or entry.kind == "family"
        or entry.kind == "shards"
end

-- The healthstone or potion family an item is a rank of, if any: dragging
-- any rank in adds the family. Its key and name.
function S:Family(itemID)
    return Open(itemID) and itemID ~= nil and familyOf[itemID] or nil
end

-- Arrows or shot of any kind or level, equipped or not: what goes in the ammo
-- slot, by where it's worn or its item class. Anything unreadable isn't ammo.
function S:IsAmmo(itemID)
    if not (Open(itemID) and type(itemID) == "number" and C_Item and C_Item.GetItemInfoInstant) then return false end
    local _, _, _, worn, _, classID = C_Item.GetItemInfoInstant(itemID)
    if Open(worn) and worn == "INVTYPE_AMMO" then return true end
    local projectile = Enum and Enum.ItemClass and Enum.ItemClass.Projectile or 6
    return Open(classID) and classID == projectile or false
end

-- Names to offer while typing in the add box. Your own spells, procs and items
-- come before other classes' spells from the game data; within each, names
-- that start with the text, then a word that does, then (from three letters
-- on) any match, each alphabetically. One you don't have yet, from the game
-- data, shows the icon of its first ID your class has (iconID), else its
-- first ID's: a name classes share under IDs of their own (a rogue's Poised
-- and a druid's, a druid's Claw and a pet's) can have an icon for each
-- (ns.ID_CLASSES), and a first rank is the one you'd learn first. With the
-- bar they're for, the names only another bar takes are left out of the
-- search (the consumable buffs, which the Buffs bar alone takes).
function S:Suggest(text, limit, bar)
    text = type(text) == "string" and text:lower():match("^%s*(.-)%s*$") or ""
    if #text < 2 then return {} end
    Ready()
    local seen, found = {}, {}
    local _, class = UnitClass("player")
    local byID = ns.ID_CLASSES or {}
    local function IconID(ids)
        if type(class) == "string" then
            for _, id in ipairs(ids) do
                local owners = byID[id]
                if owners and (" " .. owners .. " "):find(" " .. class .. " ", 1, true) then return id end
            end
        end
        return ids[1]
    end
    local function Consider(name, icon, spellID, own, iconID)
        if seen[name] then return end
        seen[name] = true
        local lower = name:lower()
        local at = lower:find(text, 1, true)
        if not at then return end
        local place = at == 1 and 1 or lower:sub(at - 1, at - 1):match("[%s%p]") and 2 or 3
        if place == 3 and #text < 3 then return end
        found[#found + 1] = { name = name, icon = icon, spellID = spellID, iconID = iconID, tier = (own and 0 or 3) + place }
    end
    -- Not the items in your bags for the Buffs or Debuffs bar, which takes
    -- none: an elixir's name is then its buff's, from the game data below.
    local aura = bar ~= nil and ns.AURA_BARS and ns.AURA_BARS[bar]
    for _, entry in ipairs(list) do
        if not (aura and S:IsItem(entry)) then Consider(entry.name, entry.icon, entry.spellID, true) end
    end
    -- (Retail: only your own lists and pets. Forever's names below would
    -- offer Forever's spells and buffs. Audit 31 Dec 2026.)
    if not RETAIL then
        for name, ids in pairs(ns.RANKS or {}) do Consider(name, nil, ids[#ids], false, IconID(ids)) end
    end
    -- Your pets' abilities no class list names (a felhunter's Devour Magic).
    for name, ids in pairs(MyPets()) do
        if PetOnly(name) then Consider(name, nil, ids[#ids], false) end
    end
    if not RETAIL then
    -- The scrolls' imbues (Imbue Flame), for the Buffs bar (B:WouldShow).
    for name, id in pairs(ns.IMBUE_SPELLS or {}) do Consider(name, nil, id, false) end
    -- Food buffs no one learns (Well Fed), for the Buffs bar too.
    for name, id in pairs(AuraNames()) do Consider(name, nil, id, false) end
    -- The buff a consumable puts on you (type "elixir" or "mongoose"): no list
    -- of yours has one, as nobody casts it. Its icon is the buff's own
    -- (spellID, BarPage.lua). Only for the Buffs bar, which is the only one
    -- that takes one (Bars.lua Vet): there are hundreds of them, enough for a
    -- short search to crowd out the spells another bar's page could show, and
    -- that page would look up every one of them to turn it away. With no bar
    -- given, they're all offered.
    if bar == nil or (ns.BAR_KIND and ns.BAR_KIND[bar]) == "buff" then
        for name, id in pairs(ns.ITEM_BUFFS or {}) do Consider(name, nil, id, false) end
    end
    -- Passives with an aura of their own too (Plainsrunning's speed buff): the
    -- spellbook passes over them, and that aura can go on the Buffs or Debuffs
    -- bar. Where one can't go, the caller turns it away (S:AddNote,
    -- B:WouldShow). A passive with no aura has nothing to track anywhere.
    for name, ids in pairs(ns.PASSIVES or {}) do
        for _, id in ipairs(ids) do
            if (ns.PASSIVE_BUFFS and ns.PASSIVE_BUFFS[id]) or (ns.PASSIVE_DEBUFFS and ns.PASSIVE_DEBUFFS[id]) then
                Consider(name, nil, ids[#ids], false, IconID(ids))
                break
            end
        end
    end
    end -- (not RETAIL)
    table.sort(found, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        return a.name < b.name
    end)
    local out = {}
    for i = 1, math.min(#found, limit or 8) do out[i] = found[i] end
    return out
end

-- Works out what "Add by name or spell ID" means. Returns the key to store,
-- the spell IDs to remember when it isn't in your spellbook (by name, the
-- game data's: the highest rank you or your pet know, else its highest
-- with a cooldown, so a hunter's Growl is his pet's even with the pet away),
-- and the ID given (if one was), or nil and why. With the bar it's going on:
-- your class's pet ability added before by none of the pet's IDs (Spell
-- Lock on the Debuffs bar by its silence 24259) goes on a cooldown bar by
-- the pet's spell, given as if typed (PetJoin), so it joins those IDs.
function S:Resolve(text, bar)
    text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
    if text == "" then return nil, "Type a spell name or ID first." end
    Ready()
    local id = tonumber(text)
    if id then
        local name = C_Spell.GetSpellName and Text(C_Spell.GetSpellName(id))
        if not name then
            -- A consumable's buff while it isn't on you: by the game data's name.
            local buff = S:ItemBuffName(id)
            if buff then return buff, { id } end
            return nil, "No spell has ID " .. id .. "."
        end
        if byKey[name] then return name, nil, id end
        return name, { id }, id
    end
    local lower = text:lower()
    -- On the Buffs or Debuffs bar an item in your bags by its name comes
    -- after a consumable's buff of that name (an elixir's is its buff's):
    -- that bar takes no items, and turns away any other (Bars.lua B:Fits).
    local aura = bar ~= nil and ns.AURA_BARS and ns.AURA_BARS[bar]
    local itemKey
    for key, entry in pairs(byKey) do
        if entry.name:lower() == lower then
            if not (aura and S:IsItem(entry)) then return key, nil, PetJoin(entry, bar) end
            itemKey = itemKey or key
        end
    end
    -- A consumable's buff (Elixir of the Mongoose): by the buff's own ID from
    -- the game data, as the game finds no name for a buff that isn't on you.
    -- One lookup, and ahead of the lists below, because the add box resolves
    -- every name it offers again on every keystroke (BarPage.lua) and no name
    -- here is in any of those lists: the game data leaves out every name they
    -- hold (Tools/GenerateRanks.mjs), so none of them would answer first.
    -- Retail (audit 31 Dec 2026): the game's own answer next. Forever's
    -- names below would lead to Forever's IDs (Healing Wave, Death Coil).
    if RETAIL then
        local info = C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(text)
        local name = info and Text(info.name)
        if name and type(info.spellID) == "number" and Open(info.spellID) then return name, { info.spellID } end
        if itemKey then return itemKey, nil, PetJoin(byKey[itemKey], bar) end
    end
    local buff = ItemBuffs()[lower]
    if buff then return buff, { ns.ITEM_BUFFS[buff] } end
    if itemKey then return itemKey, nil, PetJoin(byKey[itemKey], bar) end
    for name, ids in pairs(ns.RANKS or {}) do
        if name:lower() == lower then
            -- A pet's ability goes by the pet's own spell (PetSpells),
            -- whichever pet is out, or none: the felhunter's Spell Lock,
            -- never its silence, with the imp out too; a hunter's Growl or
            -- Charge, never a druid's or warrior's; the fox's Trickster's
            -- Dance, not its Beast Training spell (Squirt, 2026-11-13). By
            -- the rank you or your pet know, else its highest.
            local pet = PetSpells(name)
            local best = HighestKnown(pet or ids) or Highest(pet or ids)
            -- Only a debuff no one casts by this name in the data (Charge
            -- Stun): a spell of it the game finds comes first, as before the
            -- debuff was listed.
            local info = DebuffAura(best) and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(text)
            local found = info and Text(info.name)
            if found and type(info.spellID) == "number" and Open(info.spellID) and not DebuffAura(info.spellID) then
                return found, { info.spellID }
            end
            return name, { best }
        end
    end
    -- Your pet's ability no class list names (Devour Magic): the game won't
    -- find it by name. By the rank your pet knows, else its highest.
    for name, ids in pairs(MyPets()) do
        if name:lower() == lower and PetOnly(name) then return name, { HighestKnown(ids) or Highest(ids) } end
    end
    -- An imbue a scroll puts on (Imbue Flame): a spell the game won't find by
    -- a name you don't know (Buffs.lua).
    for name, id in pairs(ns.IMBUE_SPELLS or {}) do
        if name:lower() == lower then return name, { id } end
    end
    -- A food buff no one learns (Well Fed): by any food's ID, as the game
    -- won't find it by name while it isn't on you.
    for name, id in pairs(AuraNames()) do
        if name:lower() == lower then return name, { id } end
    end
    local info = C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(text)
    local name = info and Text(info.name)
    if name and info.spellID then return name, { info.spellID } end
    return nil, "No spell called \"" .. text .. "\" was found."
end

-- The key a spell ID (typed, searched or dragged) goes on a bar under when
-- it's pinned already in your lists (on any bar, so the Cooldowns bar never
-- hands its ID to the entry of its name too), or on the Buffs or Debuffs bar
-- when it's another spell of a name in your lists: pinned to that ID, when
-- the entry of that name watches none of the auras it would (the second
-- Energized). A name only another profile has (remembered for every
-- profile, ns.CustomSpells) counts too, so adding the other one first here
-- never changes what that profile's entry watches. Nil when it goes by its
-- name, as before: a name not in your lists yet, an ID whose aura its entry
-- watches already (the Flurry talent, whose buff is the Flurry proc's; a
-- mage's Regeneration where a troll's is saved; another rank of an aura,
-- or Well Fed from another food, which an entry watches with the rest:
-- BuffIDs), and any other ID on the Cooldowns and Utility bars. So ranks
-- join one icon, as before 1.5.7, and only two different spells of one name
-- get one each.
-- A spell's second buff that does something else and can end on its own,
-- so typing its ID gives it an icon of its own beside the spell's: Ghostly
-- Strike's 1329326, Ambush or Garrote out of stealth, used up by either,
-- while the dodge buff (14278) stays (Nasacrim, CurseForge, 11 Dec 2026).
local OWN_ICON = { [1329326] = true }
function S:Pin(id, bar)
    if type(id) ~= "number" then return nil end
    local name = C_Spell.GetSpellName and Text(C_Spell.GetSpellName(id))
    local key = name and PinKey(name, id)
    if not key then return nil end
    Ready()
    if byKey[key] then return key end
    if not (ns.AURA_BARS and ns.AURA_BARS[bar]) then return nil end
    local entry = byKey[name]
    local remembered = not entry and ns.CustomSpells and ns.CustomSpells()[name]
    if not (entry or remembered) then return nil end
    if OWN_ICON[id] then return key end
    local watched = {}
    for _, each in ipairs(entry and (entry.ids or {}) or BuffIDs(name, remembered)) do watched[each] = true end
    for _, aura in ipairs(BuffIDs(nil, { id })) do
        if watched[aura] then return nil end
    end
    return key
end

-- Swap to my next ammo (General page, off unless ticked): out of ammo, the
-- best arrows or shot in your bags for your bow, gun or crossbow go in the
-- ammo slot. Out of a fight only (one that runs out in a fight swaps as it
-- ends), never while dead. Best is the highest item level you can use, then
-- the most you carry. While unticked nothing is heard.
do
    local RANGED = INVSLOT_RANGED or 18
    local WEAPON = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2
    -- What each ranged weapon fires (weapon subclass to projectile
    -- subclass): bows and crossbows arrows, guns shot. Thrown and wands none.
    local FIRES = { [2] = 2, [18] = 2, [3] = 3 }
    local EVENTS = { "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP",
        "PLAYER_UNGHOST", "PLAYER_ALIVE", "GET_ITEM_INFO_RECEIVED" }
    local AGAIN = 5 -- seconds before the same ammo is tried again, if the game turned it down
    local swapper, listening
    local lastID, lastAt = nil, 0

    local function Number(value)
        return Open(value) and type(value) == "number" and value or nil
    end

    -- The projectile subclass your ranged weapon fires, or nil.
    local function Fires()
        local id = Number(GetInventoryItemID("player", RANGED))
        if not (id and C_Item and C_Item.GetItemInfoInstant) then return nil end
        local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(id)
        if Number(class) ~= WEAPON then return nil end
        return FIRES[Number(subclass) or -1]
    end

    -- Out: no ammo in the slot, or none of it left.
    local function Out()
        if not GetInventoryItemID("player", AMMO) then return true end
        return Number(GetInventoryItemCount("player", AMMO)) == 0
    end

    -- The best ammo of that kind in your bags you can use, or nil.
    local function Best(kind)
        local level = Number(UnitLevel("player"))
        local Info = C_Item and C_Item.GetItemInfo or GetItemInfo
        if not (level and Info and C_Container and C_Container.GetContainerNumSlots) then return nil end
        local best, bestLevel, bestCount
        for bag = 0, BAGS do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                local id = info and Number(info.itemID)
                if id and S:IsAmmo(id) then
                    local _, _, _, _, _, _, subclass = C_Item.GetItemInfoInstant(id)
                    local _, _, _, itemLevel, needs = Info(id)
                    itemLevel, needs = Number(itemLevel), Number(needs)
                    if Number(subclass) == kind and itemLevel and (needs or 0) <= level then
                        local count = Number(C_Item.GetItemCount(id, false, false)) or 0
                        if count > 0 and (not best or itemLevel > bestLevel or (itemLevel == bestLevel and count > bestCount)) then
                            best, bestLevel, bestCount = id, itemLevel, count
                        end
                    end
                end
            end
        end
        return best
    end

    -- Swaps if you're out and can, and says what went in (or nil).
    function S:SwapAmmo()
        if not (ns.Get("ammoSwap") and S:UsesAmmo()) then return nil end
        if InCombatLockdown() or UnitIsDeadOrGhost("player") or not Out() then return nil end
        local kind = Fires()
        local id = kind and Best(kind)
        local Equip = C_Item and C_Item.EquipItemByName or EquipItemByName
        if not (id and Equip) then return nil end
        local now = GetTime()
        if id == lastID and now - lastAt < AGAIN then return nil end
        lastID, lastAt = id, now
        Equip(id)
        return id
    end

    -- Listens while ticked (and for a class that uses ammo), and swaps at
    -- once if you're out.
    function S:ApplyAmmoSwap()
        local want = ns.Get("ammoSwap") and S:UsesAmmo() or false
        if want and not swapper then
            swapper = CreateFrame("Frame")
            swapper:SetScript("OnEvent", function() S:SwapAmmo() end)
        end
        if want ~= (listening or false) and swapper then
            for _, event in ipairs(EVENTS) do
                if want then pcall(swapper.RegisterEvent, swapper, event) else swapper:UnregisterEvent(event) end
            end
            listening = want
        end
        if want then S:SwapAmmo() end
    end

    -- Listening from login when it's ticked; heard once, then let go.
    local login = CreateFrame("Frame")
    login:RegisterEvent("PLAYER_LOGIN")
    login:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        S:ApplyAmmoSwap()
    end)
end
