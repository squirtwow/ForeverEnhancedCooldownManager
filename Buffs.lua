-- The Buffs and Debuffs bars: your buffs and class procs while they're on
-- you, and your own debuffs on your target; either can also show the debuffs
-- you put on yourself (F:ApplySelf). Auras are secret in combat, so
-- the icons come from Blizzard's secure aura container, the same way the
-- portrait CC works in EraUI: each icon gets its look once, before the game
-- restricts it, and the addon only ever tells the container which spell IDs
-- belong where, never in combat. Entries joined together (seals, auras,
-- aspects, stings) share one icon that lights for whichever is up.
--
-- Two layouts:
-- * Packed (the default): one aura group per entry, in your order. Blizzard's
--   own layout places only the ones that are up, side by side and centred on
--   the bar, so there are no gaps, even in combat. Groups size themselves, so
--   the icon size comes from scaling the container.
-- * Fixed, with "Show missing ... greyed": one slot per entry, each following
--   a holder frame of the addon's own that keeps its place and shows the
--   entry greyed while it's missing.
-- * Only show missing (the Buffs bar, F:Check): the fixed slots and holders,
--   but only for the buffs that aren't on you, side by side. Which are on you
--   is read out of combat only (the game keeps your buffs secret in a fight),
--   so in a fight the bar stays as it was: a buff cast then draws over its
--   greyed spot in its slot as usual, and one that drops shows once it's over.
-- * Only when missing (the Buffs bar, ticked buff by buff): those buffs alone
--   go that way, each in a fixed slot and holder of its own while it's
--   missing; the rest stay as they are, packed or greyed. On a packed bar
--   their spots lead the row and the game's packed icons follow (F:Spots).
local _, ns = ...

local F = {}
ns.BuffBar = F

local Style = ns.Style
local BASE = 36 -- packed icons are drawn at this size, then scaled

local function Open(value)
    return not (issecretvalue and issecretvalue(value))
end

-- What the container is told about a slot or group: its spell IDs, and on
-- the Debuffs bar, only a player's (the bar's "HARMFUL|PLAYER" filter then
-- keeps only yours: this flag alone lets any player's through).
-- any: a slot or group of the Debuffs bar's anyone's set (Light up for
-- anyone's debuffs), whose own filter has no "PLAYER" in it. There it's the
-- filter that does the work and no flag goes with the IDs, so whoever cast
-- the debuff its icon lights.
local function Filters(bar, ids, any)
    return { includeSpellIDs = ids, isFromPlayerOrPlayerPet = not any and ns.AURA_BARS[bar.key].mine or nil }
end

function F:Available()
    return CustomAuraContainerSlotDefaultOptions ~= nil
end

-- Only show missing: the Buffs bar's own (ns.BarData keeps it off on the
-- Debuffs bar).
function F:OnlyMissing(data)
    return data ~= nil and data.onlyMissing == true
end

function F:Packed(data)
    return not (data.showMissing or self:OnlyMissing(data))
end

-- Only when missing: whether any buff on the Buffs bar is ticked to show
-- only while it's missing (not with the bar's own Only show missing, which
-- already does it for all). From the saved picks, so it's known before the
-- bar is laid out.
function F:Flagged(key, data)
    if ns.BAR_KIND[key] ~= "buff" or data == nil or self:OnlyMissing(data) then return false end
    return next(ns.OnlyWhenMissing(key)) ~= nil
end

-- Whether the bar reads which of your buffs are on you: with Only show
-- missing, or any buff ticked Only when missing.
function F:Watches(key, data)
    return self:OnlyMissing(data) or self:Flagged(key, data)
end

-- Whether entry i shows only while it's missing: every entry with Only show
-- missing, else one ticked Only when missing (bar.only, F:Layout).
function F:Hides(bar, i)
    return self:OnlyMissing(bar.data) or bar.only ~= nil and bar.only[i] == true
end

-- Whether a buff on the bar as laid out is ticked Only when missing: a tick
-- on another character's buff in a shared profile isn't (it has no icon
-- here). Before the bar is first laid out, from the saved picks (F:Flagged).
function F:Ticked(bar, key, data)
    if bar and bar.only then return next(bar.only) ~= nil end
    return self:Flagged(key, data)
end

-- Hide with my pet and Only in instances (a player's idea: for single
-- buffs, not the whole bar), ticked buff by buff on a Buffs bar (Buffs 2
-- too): whether your pet or demon is out, and whether you're in a dungeon,
-- raid or battleground. When the game won't say, nothing is left out.
function F:PetOut()
    if type(UnitExists) ~= "function" then return false end
    local out = UnitExists("pet")
    return Open(out) and out and true or false
end

function F:Inside()
    if type(IsInInstance) ~= "function" then return true end
    local inside = IsInInstance()
    if not Open(inside) then return true end
    return inside and true or false
end

-- In a battleground (Hide in BGs). When the game won't say, not.
function F:Battleground()
    if type(IsInInstance) ~= "function" then return false end
    local inside, kind = IsInInstance()
    if not (Open(inside) and Open(kind)) then return false end
    return inside and kind == "pvp" and true or false
end

-- The buffs on a Buffs bar left off it now (by name, true each): those
-- ticked Hide with my pet while your pet is out, those ticked Only in
-- instances while you're outside one, and those ticked Hide in BGs while
-- you're in a battleground. Then a word for why, kept as the bar
-- is laid out, so it's laid out again only when that changes (Bars.lua
-- B:AwayChanged). The game is asked only while one is ticked.
function F:Away(key)
    local away = {}
    if ns.BAR_KIND[key] ~= "buff" then return away, "" end
    local pet = ns.Ticked("hideWithPet", key) and self:PetOut()
    local outside = ns.Ticked("onlyInInstances", key) and not self:Inside()
    if pet then
        for name in pairs(ns.HideWithPet(key)) do away[name] = true end
    end
    if outside then
        for name in pairs(ns.OnlyInInstances(key)) do away[name] = true end
    end
    local battle = ns.Ticked("hideInBattlegrounds", key) and self:Battleground()
    if battle then
        for name in pairs(ns.HideInBattlegrounds(key)) do away[name] = true end
    end
    return away, (pet and "pet" or "") .. (outside and " outside" or "") .. (battle and " bg" or "")
end

-- Every entry keeping a spot of its own, greyed while missing: with missing
-- ones greyed, and not with Only show missing, whose spots come and go.
function F:Fixed(data)
    return data.showMissing == true and not self:OnlyMissing(data)
end

-- Swap with my form on a Debuffs bar with fixed spots: every form's
-- entries get a slot and spot out of a fight, and only the form's showing
-- are in sight, so a change of form in one shows at once (F:ShowForm).
-- Packed, the bar is laid out again for each form, out of a fight only.
function F:Follows(key, data)
    return ns.AURA_BARS[key] ~= nil and data ~= nil and self:Fixed(data) and ns.Swaps(key)
end

-- Keep them greyed with no target (the Debuffs bar's own, a player's idea):
-- with missing debuffs greyed, their spots stay with no enemy targeted
-- (ns.BarData keeps it off on the Buffs bar).
function F:KeepGreyed(data)
    return data ~= nil and data.greyedNoTarget == true and self:Fixed(data)
end

-- Light up for anyone's debuffs (a Debuffs bar's own, a player's idea, 23
-- Nov 2026: a warlock who wants to see which curses the other warlocks in
-- his raid already have on the boss, beside his own curse group). Its icons
-- light for their debuffs whoever cast them, through a second set of slots
-- and groups watching "HARMFUL" rather than "HARMFUL|PLAYER" (AnySlots).
-- (ns.BarData keeps it off on a Buffs bar, and only a bar with an open
-- filter of its own can have it.)
function F:Anyone(key, data)
    local aura = ns.AURA_BARS[key]
    return aura ~= nil and aura.open ~= nil and data ~= nil and data.anyCaster == true
end

-- Missing in colour (the Buffs and Debuffs bars, a player's idea): the
-- missing spots keep their colour, still faded. On a Buffs bar it goes with
-- missing buffs greyed or Only show missing (ns.BarData keeps it off on a
-- cooldown bar).
function F:InColour(data)
    return data ~= nil and data.missingColour == true
end

-- In colour ticked or unticked: the greyed spots take it at once, in a fight
-- too (a player's test, 22 Nov 2026: it waited for the fight to end). Their
-- icons are the addon's own textures, so that's safe; the rest of the bar
-- still catches up after the fight. A hand entry's spot is F:PaintEnchants's.
function F:PaintMissing(bar)
    if not bar or not bar.holders then return end
    local grey = not self:InColour(bar.data)
    for i = 1, ns.BUFF_SLOTS do
        local holder = bar.holders[i]
        if holder and holder.icon and not (bar.imbues and bar.imbues[i]) then holder.icon:SetDesaturated(grey) end
    end
end

-- Sizes an icon's numbers for its size, and shows or hides the countdown,
-- in the spot picked in Icon details; look: its entry's own countdown font
-- and size (settings per spell), or nil for the Look page's. An aura
-- container's icon is drawn square or like Blizzard's at that size too
-- (out of a fight, as it's made or laid out; a weapon enchant's own time
-- has no art of its own: its spot's). high: its height (Icon height; nil
-- while square), the art cropped to it and the numbers sized by the
-- shorter side. A Buffs bar's icon (parts.buff): its count and countdown
-- swapped with Big stacks in the middle (Style:BigStacks).
local function Fit(parts, size, showTimer, look, high)
    -- An icon the game has locked (in a battleground, even after a fight:
    -- Squirt's "forbidden object" on SetCountdownFont, 7 Dec 2026) keeps what it has.
    -- IsForbidden can say no while the game still turns our code away (seen in
    -- a battleground, 8 Dec 2026), so the first call is asked under pcall:
    -- turned away, the icon is left as it is.
    local cooldown = parts.cooldown
    if cooldown.IsForbidden and cooldown:IsForbidden() then return end
    high = high or size
    local face = math.min(size, high)
    if not pcall(cooldown.SetCountdownFont, cooldown, Style:Countdown(face, look, parts.buff)) then return end
    if parts.shape then Style:Shape(parts.shape, size, nil, high / size) end
    cooldown:SetHideCountdownNumbers(not showTimer)
    parts.count:SetFontObject(Style:Stacks(face, look, parts.buff))
    Style:AuraNumbers(parts)
end

-- Icon details (the Look page) on the bar's icons as made: each packed
-- icon's and each fixed spot's, square or like Blizzard's and its numbers
-- sized as laid out (in its entry's own look). Only out of a fight
-- (Bars.lua AuraDetails). (Packed icons are BASE across, parts.high tall.)
function F:Details(bar)
    local function Detail(parts, size, look, high)
        high = high or size
        -- The game's aura icon, turned away in a battleground: left as it is (Fit).
        if not pcall(parts.cooldown.SetCountdownFont, parts.cooldown, Style:Countdown(math.min(size, high), look, parts.buff)) then
            return
        end
        if parts.shape then Style:Shape(parts.shape, size, nil, high / size) end
        Style:CooldownLook(parts.cooldown)
        if parts.buff then parts.count:SetFontObject(Style:Stacks(math.min(size, high), look, true)) end
        Style:AuraNumbers(parts)
    end
    local looks = bar.looks or {}
    for _, parts in ipairs(bar.groupParts or {}) do Detail(parts, BASE, parts.index and looks[parts.index], parts.high) end
    for _, holder in ipairs(bar.holders or {}) do
        Style:Shape(holder.shape) -- the spot itself, at its size as laid out
        -- (Every set on the spot: the one in use and, with Light up for
        -- anyone's debuffs made, the other, so both are ready.)
        for _, parts in ipairs(holder.slots or {}) do Detail(parts, holder.size or BASE, holder.look, holder.high) end
        if holder.enchant then Detail(holder.enchant, holder.size or BASE, holder.look, holder.high) end
    end
    self:Keys(bar) -- the numbers just placed again: clear of a key once more
end

-- Show keybinds (the Debuffs bar's own, a player's idea; Squirt's yes, 21 Nov
-- 2026): the key that casts each entry's debuff (Bars.lua B:KeyFor; a joined
-- entry's first spell with one) on its icon, packed or in a fixed spot,
-- placed and sized as the Look page's keybinds, the countdown moved clear and
-- the count up top as on your cooldown icons. Only with the Look page's
-- Keybinds on icons (Style:SetKey). The text is the addon's own, made with
-- the icon (Look), but the icons are the game's: set out of a fight only, so
-- in one it waits for the fight's end. Each icon is set again only when what
-- it shows changes, and never touched while it has never shown a key.
-- On a Buffs bar too (a player's idea, 26 Dec 2026): the key that casts
-- each buff, as Frost Armor or a weapon imbue; one cast on you by someone
-- else has none, so shows nothing. The setting keeps its first name.
function F:Keys(bar)
    local kind = bar and ns.BAR_KIND[bar.key]
    if not (bar and bar.container) or (kind ~= "debuff" and kind ~= "buff") then return end
    if InCombatLockdown() then
        local later = F.keysLater
        if not later then
            later = CreateFrame("Frame")
            later:SetScript("OnEvent", function(frame)
                frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
                ns.Bars:ShowKeys()
            end)
            F.keysLater = later
        end
        later:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local function KeyOf(name)
        if not name then return nil end
        for part in name:gmatch("[^+]+") do
            local key = ns.Bars:KeyFor(part)
            if key then return key end
        end
    end
    local function Set(parts, name, size, high, look)
        local text = parts.keyText
        if not text then return end
        local key = KeyOf(name)
        if key == nil and parts.keySig == nil then return end
        local face = math.min(size, high or size)
        local countdown = Style:CountdownSize(face, look and look.size)
        local sig = table.concat({ key or "", face, countdown, tostring(ns.Get("keybinds")), tostring(ns.Get("keybindPosition")),
            tostring(ns.Get("keybindSize")), tostring(Style:Spot(parts.buff)) }, "|")
        if parts.keySig == sig then return end
        parts.keySig = sig
        local lift = Style:KeyLook(text, parts.box, face, countdown)
        local keyed = Style:SetKey(text, key)
        local get = parts.cooldown.GetCountdownFontString
        local numbers = type(get) == "function" and get(parts.cooldown) or nil
        Style:KeyRoom(parts.count, parts.box, 1, numbers, parts.cooldown, lift, keyed, parts.buff)
    end
    -- A greyed spot's own key (Squirt's ask, 22 Nov 2026: the key to press to
    -- put the debuff back). The addon's own text on its own spot, made the
    -- first time it has a key; the lit icon draws over it with its own key.
    -- It hides with the spot (F:UpdateTarget).
    local function SpotKey(holder, name)
        local key, text = KeyOf(name), holder.spotKey
        if not text then
            if key == nil then return end
            text = Style:KeyText(holder)
            holder.spotKey = text
            text:SetAlpha(bar.enemy == false and 0 or 1)
        end
        local face = math.min(holder.size or BASE, holder.high or holder.size or BASE)
        local countdown = Style:CountdownSize(face, holder.look and holder.look.size)
        local sig = table.concat({ key or "", face, countdown, tostring(ns.Get("keybinds")), tostring(ns.Get("keybindPosition")),
            tostring(ns.Get("keybindSize")) }, "|")
        if holder.spotKeySig == sig then return end
        holder.spotKeySig = sig
        Style:KeyLook(text, holder, face, countdown)
        Style:SetKey(text, key)
    end
    local on = bar.data ~= nil and bar.data.debuffKeys == true
    local names, looks = bar.names or {}, bar.looks or {}
    for _, parts in ipairs(bar.groupParts or {}) do
        if parts.index then Set(parts, on and names[parts.index] or nil, BASE, parts.high, looks[parts.index]) end
    end
    for i, holder in ipairs(bar.holders or {}) do
        -- (Every set on the spot, so the other is ready too: SlotLook.)
        for _, parts in ipairs(holder.slots or {}) do
            Set(parts, on and names[i] or nil, holder.size or BASE, holder.high, holder.look)
        end
        SpotKey(holder, on and holder.slot and names[i] or nil)
    end
end

-- Settings per spell: a packed entry's icon in its entry's own look (or the
-- Look page's again), set only when that changes. Out of a fight (F:Layout).
-- By its shorter side (face: Icon height).
local function GroupFont(parts, look, face)
    local key = Style:LookKey(look) .. "|" .. face
    if parts.lookKey == key then return end
    -- (Turned away in a battleground: asked again next time.)
    if not pcall(parts.cooldown.SetCountdownFont, parts.cooldown, Style:Countdown(face, look, parts.buff)) then return end
    parts.lookKey = key
    if parts.buff then parts.count:SetFontObject(Style:Stacks(face, look, true)) end
end

-- Count ticks (a player's idea: how many times Bane of Agony has ticked),
-- ticked per debuff on the Debuffs page: how often each debuff of yours
-- ticks on a target, in seconds, from the game's data (printed by
-- node Tools/MakeTickPeriods.mjs).
ns.TICK_PERIODS = {
    ["Arcane Missiles"] = 1,
    ["Bane of Agony"] = 2,
    ["Black Arrow"] = 2,
    ["Corruption"] = 3,
    ["Deadly Poison"] = 3,
    ["Deadly Poison II"] = 3,
    ["Deadly Poison III"] = 3,
    ["Deadly Poison IV"] = 3,
    ["Deadly Poison V"] = 3,
    ["Deep Wound"] = 3,
    ["Devouring Plague"] = 3,
    ["Drain Life"] = 1,
    ["Drain Mana"] = 1,
    ["Drain Soul"] = 3,
    ["Entangling Roots"] = 3,
    ["Explosive Trap"] = 2,
    ["Fireball"] = 2,
    ["Flame Shock"] = 3,
    ["Frostfire Bolt"] = 3,
    ["Garrote"] = 3,
    ["Holy Fire"] = 2,
    ["Immolate"] = 3,
    ["Immolation Trap"] = 3,
    ["Insect Swarm"] = 2,
    ["Lacerate"] = 3,
    ["Lacerating Strikes"] = 3,
    ["Mind Flay"] = 1,
    ["Moonfire"] = 3,
    ["Penance"] = 1,
    ["Pounce Bleed"] = 3,
    ["Pyroblast"] = 3,
    ["Rake"] = 3,
    ["Rend"] = 3,
    ["Rip"] = 2,
    ["Rupture"] = 2,
    ["Savage Rend"] = 3,
    ["Scorpid Poison"] = 2,
    ["Serpent Sting"] = 3,
    ["Shadow Word: Pain"] = 3,
    ["Siphon Life"] = 3,
    ["Starshards"] = 1,
    ["Tendon Rip"] = 3,
    ["Viper Sting"] = 2,
    ["Web"] = 1,
    ["Wrack"] = 1,
}

-- And how long each debuff of yours lasts, in seconds (each length its ranks
-- have, and each a combo point more makes: Rupture), from the same data: a joined icon holding debuffs that tick at
-- different paces counts only while a counted one is up, told apart by its
-- length (Bane of Agony 24, Bane of Doom 60; B:IconTicks).
ns.DEBUFF_LASTS = {
    ["Aftermath"] = { 5 },
    ["Arcane Missiles"] = { 3, 4, 5 },
    ["Bane of Agony"] = { 24 },
    ["Bane of Doom"] = { 60 },
    ["Bane of Havoc"] = { 300 },
    ["Banish"] = { 20, 30 },
    ["Bash"] = { 2, 3, 4 },
    ["Black Arrow"] = { 30 },
    ["Blackout"] = { 3 },
    ["Blast Wave"] = { 6 },
    ["Blind"] = { 10 },
    ["Boar Charge"] = { 1 },
    ["Challenging Roar"] = { 6 },
    ["Challenging Shout"] = { 6 },
    ["Charge Stun"] = { 1 },
    ["Chastise"] = { 2 },
    ["Cheap Shot"] = { 4 },
    ["Chilled"] = { 1.5, 5 },
    ["Concussion Blow"] = { 5 },
    ["Concussive Shot"] = { 4 },
    ["Cone of Cold"] = { 6 },
    ["Confounding Flash"] = { 3 },
    ["Consecration"] = { 0.6, 8 },
    ["Corruption"] = { 12, 15, 18 },
    ["Counterattack"] = { 5 },
    ["Counterspell - Silenced"] = { 2, 4 },
    ["Crippling Poison"] = { 12 },
    ["Curse of Exhaustion"] = { 12 },
    ["Curse of Recklessness"] = { 120 },
    ["Curse of Tongues"] = { 30 },
    ["Curse of Weakness"] = { 120 },
    ["Curse of the Elements"] = { 300 },
    ["Deadly Poison"] = { 12 },
    ["Deadly Poison II"] = { 12 },
    ["Deadly Poison III"] = { 12 },
    ["Deadly Poison IV"] = { 12 },
    ["Deadly Poison V"] = { 12 },
    ["Death Coil"] = { 3 },
    ["Death Mark"] = { 6 },
    ["Deep Wound"] = { 12 },
    ["Demonic Brand"] = { 10 },
    ["Demoralizing Roar"] = { 30 },
    ["Demoralizing Screech"] = { 30 },
    ["Demoralizing Shout"] = { 45 },
    ["Devouring Plague"] = { 24 },
    ["Disarm"] = { 10 },
    ["Dismember"] = { 6 },
    ["Distract"] = { 10 },
    ["Drain Life"] = { 5, 15 },
    ["Drain Mana"] = { 5 },
    ["Drain Soul"] = { 15 },
    ["Dust Cloud"] = { 30 },
    ["Entangling Roots"] = { 12, 15, 18, 21, 24, 27 },
    ["Entrapment"] = { 5 },
    ["Explosive Trap"] = { 20 },
    ["Expose Armor"] = { 30 },
    ["Faerie Fire"] = { 40 },
    ["Fear"] = { 10, 15, 20 },
    ["Feral Charge"] = { 4 },
    ["Fire Vulnerability"] = { 30 },
    ["Fireball"] = { 4, 6, 8 },
    ["Flame Shock"] = { 12 },
    ["Flare"] = { 30 },
    ["Freezing Trap"] = { 10, 15, 20 },
    ["Frost Nova"] = { 8 },
    ["Frost Shock"] = { 8 },
    ["Frost Trap"] = { 30 },
    ["Frostbite"] = { 5 },
    ["Frostbolt"] = { 5, 6, 7, 8, 9 },
    ["Frostbrand Attack"] = { 8 },
    ["Frostfire Bolt"] = { 9 },
    ["Garrote"] = { 18 },
    ["Gouge"] = { 4 },
    ["Growl"] = { 3 },
    ["Hammer of Justice"] = { 3, 4, 5, 6 },
    ["Hamstring"] = { 15 },
    ["Harass"] = { 10, 20, 30 },
    ["Hemorrhage"] = { 15 },
    ["Hex of Weakness"] = { 120 },
    ["Hibernate"] = { 20, 30, 40 },
    ["Holy Fire"] = { 10 },
    ["Howl of Terror"] = { 10, 15 },
    ["Hunter's Mark"] = { 120 },
    ["Hurricane"] = { 10 },
    ["Ignite"] = { 4 },
    ["Immolate"] = { 15 },
    ["Immolation Trap"] = { 15 },
    ["Impact"] = { 2 },
    ["Improved Concussive Shot"] = { 3 },
    ["Improved Hamstring"] = { 5 },
    ["Improved Wing Clip"] = { 5 },
    ["Insect Swarm"] = { 12 },
    ["Intercept Stun"] = { 3 },
    ["Intimidating Shout"] = { 8 },
    ["Intimidation"] = { 3, 15 },
    ["Judgement of Fury"] = { 3 },
    ["Judgement of Justice"] = { 10 },
    ["Judgement of Light"] = { 40 },
    ["Judgement of Wisdom"] = { 40 },
    ["Judgement of the Crusader"] = { 40 },
    ["Kidney Shot"] = { 1, 2, 3, 4, 5, 6 },
    ["Lacerate"] = { 15, 21 },
    ["Lacerating Strikes"] = { 21 },
    ["Lava Breath"] = { 10 },
    ["Mind Control"] = { 60 },
    ["Mind Flay"] = { 3 },
    ["Mind Soothe"] = { 15 },
    ["Mind Vision"] = { 60 },
    ["Mind-numbing Poison"] = { 10 },
    ["Mind-numbing Poison II"] = { 12 },
    ["Mind-numbing Poison III"] = { 14 },
    ["Mine!"] = { 3 },
    ["Mocking Blow"] = { 6 },
    ["Moonfire"] = { 9, 12 },
    ["Mortal Strike"] = { 10 },
    ["Penance"] = { 2 },
    ["Piercing Howl"] = { 6 },
    ["Pinch"] = { 9 },
    ["Polymorph"] = { 20, 30, 40, 50 },
    ["Polymorph: Cow"] = { 50 },
    ["Pounce"] = { 2 },
    ["Pounce Bleed"] = { 18 },
    ["Psychic Scream"] = { 8 },
    ["Pyroblast"] = { 12 },
    ["Pyroclasm"] = { 3 },
    ["Rake"] = { 9 },
    ["Rend"] = { 9, 12, 15, 18, 21 },
    ["Repentance"] = { 6 },
    ["Rip"] = { 12 },
    ["Riposte"] = { 6 },
    ["Rupture"] = { 6, 8, 10, 12, 14, 16 },
    ["Sap"] = { 25, 35, 45 },
    ["Savage Rend"] = { 18 },
    ["Scare Beast"] = { 10, 15, 20 },
    ["Scatter Shot"] = { 4 },
    ["Scorpid Poison"] = { 10 },
    ["Scorpid Sting"] = { 20 },
    ["Seduction"] = { 15 },
    ["Serpent Sting"] = { 12, 15 },
    ["Shackle Undead"] = { 30, 40, 50 },
    ["Shadow Vulnerability"] = { 12 },
    ["Shadow Weaving"] = { 15 },
    ["Shadow Word: Pain"] = { 18 },
    ["Shadowburn"] = { 8 },
    ["Silence"] = { 5 },
    ["Silenced"] = { 3 },
    ["Silenced - Kick"] = { 2 },
    ["Siphon Life"] = { 30 },
    ["Soothe Animal"] = { 15 },
    ["Spell Lock"] = { 3 },
    ["Starfire Stun"] = { 3 },
    ["Starshards"] = { 6 },
    ["Stormstrike"] = { 12 },
    ["Stun"] = { 2 },
    ["Subjugate Demon"] = { 300 },
    ["Sunder Armor"] = { 30 },
    ["Tainted Blood Effect"] = { 10 },
    ["Tame Beast"] = { 20 },
    ["Taunt"] = { 3 },
    ["Tendon Rip"] = { 9 },
    ["Thunder Clap"] = { 10, 14, 18, 22, 26, 30 },
    ["Touch of Weakness"] = { 120, 600 },
    ["Turn Evil"] = { 10, 15, 20 },
    ["Turn Undead"] = { 10, 15, 20 },
    ["Vampiric Embrace"] = { 30 },
    ["Vindication"] = { 10 },
    ["Viper Sting"] = { 8 },
    ["War Stomp"] = { 2 },
    ["Web"] = { 4 },
    ["Wing Clip"] = { 10 },
    ["Winter's Chill"] = { 15 },
    ["Wound Poison"] = { 15 },
    ["Wrack"] = { 6 },
}

-- A tick count's rule: the aura's time so far over its pace, rounded down
-- (from 0), or up (from 1, like stacks: 1 as it lands, 2 after the first
-- tick). From 1, the time is taken as at least a moment, so it never reads
-- 0 as it lands.
local function Ticking(seconds, from)
    local rounding = Enum.NumericRuleFormatRounding
    if from == 1 then
        return { threshold = 0, min = .01, format = "%d", components = { { div = seconds, step = 1, rounding = rounding.Up } } }
    end
    return { threshold = 0, format = "%d", components = { { div = seconds, step = 1, rounding = rounding.Down } } }
end

-- A colour curve for a count's colour by how long its aura lasts (TotalDuration),
-- where the game has them: its colour while shown, see-through for a joined
-- icon's other debuffs (F:Ticks). Nil where it can't.
local function TickCurve()
    local util = C_CurveUtil
    if type(util) ~= "table" or type(util.CreateColorCurve) ~= "function" or type(CreateColor) ~= "function" then return nil end
    local ok, curve = pcall(function()
        local curve = util.CreateColorCurve()
        curve:AddPoint(0, CreateColor(1, 1, 1, 1))
        return curve
    end)
    return ok and curve or nil
end

-- A Debuffs bar icon's tick count. The addon can't read an aura's time in a
-- fight (nor the combat log), so the game draws it: the aura's time so far,
-- through a rule the addon sets out of combat (F:Ticks), which starts again
-- as the debuff is put back on, coloured by a curve on how long the aura
-- lasts where the game has them (ticks.curve). Hidden until its entry counts;
-- where it sits, its size and colour are the bar's (F:Ticks). Nil when the
-- game can't. A curve the game turns down leaves the count without one.
local function TickCount(button, top)
    local util, enum = C_StringUtil, Enum
    if not (type(util) == "table" and type(util.CreateNumericRuleFormatter) == "function" and type(enum) == "table"
        and enum.DurationTextBindingProperty and enum.NumericRuleFormatRounding) then return nil end
    local ok, ticks = pcall(function()
        local formatter = util.CreateNumericRuleFormatter()
        formatter:AddBreakpoint(Ticking(2, 0))
        local frame = CreateFrame("Frame", nil, top)
        frame:SetAllPoints()
        frame:Hide()
        local text = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        text:SetPoint("TOPLEFT", 1, -1)
        local format = { formatString = "{}", components = {
            { property = enum.DurationTextBindingProperty.ElapsedDuration, formatter = formatter } } }
        local curve = enum.DurationTextBindingProperty.TotalDuration and TickCurve()
        if curve and not pcall(button.SetDurationText, button, text, { textFormat = format,
            textColor = { curve = curve, property = enum.DurationTextBindingProperty.TotalDuration } }) then
            curve = nil
        end
        -- Whether the game took them: joined icons count only where it does (B:IconTicks).
        if curve then F.curves = true elseif F.curves == nil then F.curves = false end
        if not curve then button:SetDurationText(text, { textFormat = format }) end
        return { frame = frame, text = text, formatter = formatter, rule = "2:0", curve = curve }
    end)
    return ok and ticks or nil
end
-- Shared with Count ticks on the Cooldowns and Utility icons (IconAuras.lua):
-- the same count in a slot of its own over a spell's icon.
F.TickCount = TickCount

-- Glow while active ------------------------------------------------------------------
-- A ticked buff's icon glows while it's up, like a proc. The addon can't tell
-- in a fight whether a buff is up, and needn't: the glow is a frame inside
-- the game's own icon, made hidden with the icon, so it's only drawn while
-- the game shows that icon. The addon shows or hides it out of a fight only
-- (F:Actives). It has no scripts, so the container never runs the addon's
-- code as it shows and hides its icons. It's the Look page's gold edge and,
-- in the Proc glow style, a looping proc animation on the addon's own
-- texture too, handed to the game to play while the icon shows. The texture
-- starts see-through, so if the game won't take or play it, the edge shows alone.
-- Glow size (the profile's) makes both smaller or bigger: the loop's spread
-- past the icon, and the edge's width.
local ACTIVE_ATLAS = "UI-HUD-ActionBar-Proc-Loop-Flipbook"
local ACTIVE_SPREAD = 1.4 -- the loop spreads this far past the icon, as the game's proc glow does

-- The glow for a Buffs bar icon, hidden: { frame, strips (the edge's sides),
-- loop (nil when the game didn't take it) }, or nil if it can't be made.
local function ActiveGlow(button, top)
    local made, frame, strips = pcall(function()
        local edge, sides = ns.NewEdge(button)
        edge:SetFrameLevel(top:GetFrameLevel() + 1)
        return edge, sides
    end)
    if not made then return nil end
    local active = { frame = frame, strips = strips, width = ns.EDGE_WIDTH }
    local loop = CreateFrame("Frame", nil, frame)
    loop:SetPoint("CENTER")
    loop:SetSize(BASE * ACTIVE_SPREAD, BASE * ACTIVE_SPREAD)
    local taken = pcall(function()
        local art = loop:CreateTexture(nil, "ARTWORK")
        art:SetAllPoints()
        art:SetAtlas(ACTIVE_ATLAS)
        art:SetAlpha(0)
        -- As the game's own proc loop: seen while it plays, over and over.
        local spin = art:CreateAnimationGroup()
        spin:SetLooping("REPEAT")
        local seen = spin:CreateAnimation("Alpha")
        seen:SetFromAlpha(1)
        seen:SetToAlpha(1)
        seen:SetDuration(.001)
        seen:SetOrder(1)
        local flip = spin:CreateAnimation("FlipBook")
        flip:SetFlipBookRows(6)
        flip:SetFlipBookColumns(5)
        flip:SetFlipBookFrames(30)
        flip:SetDuration(1)
        flip:SetOrder(2)
        local hand = button.AddAuraShownAnimation
        if type(hand) ~= "function" then error("the game takes no animation") end
        hand(button, spin)
    end)
    if taken then active.loop = loop else loop:Hide() end
    return active
end
-- Shared with the cooldown bars' glow for more procs (IconAuras.lua), the
-- same glow inside a slot's icon over a spell's.
F.ActiveGlow = ActiveGlow

-- Glow my action bars (a player's idea, 19 Dec 2026): a Buffs bar entry
-- whose spell's buttons on your action bars glow while it's up. The game
-- keeps your buffs secret in a fight, so nothing here asks whether it's up:
-- the glows hang in a holder inside the game's own icon for the entry, which
-- the game shows only while the buff is on you, so they show and go with it,
-- in a fight too. Each glow is a frame of the addon's own drawn over a bar
-- button (anchored to it, never set on it), placed out of a fight only
-- (F:CastGlows). The holder ignores the bar's own opacity, so a Buffs bar
-- faded or hidden out of combat still lights your buttons.
local CAST_MOST = 6 -- glows for one buff at most (the buttons holding its spell)
local CAST_EDGE = 3
local CAST_OUT = 2 -- how far past the button's edge each glow sits
local function CastHolder(button)
    local made, holder = pcall(function()
        local frame = CreateFrame("Frame", nil, button)
        frame:SetSize(1, 1)
        frame:SetPoint("CENTER")
        frame:EnableMouse(false)
        if frame.SetIgnoreParentAlpha then frame:SetIgnoreParentAlpha(true) end
        return frame
    end)
    if not made then return nil end
    holder.pieces = {}
    return holder
end

-- Runs once per icon, before the client restricts it in combat. Everything
-- supplied to the icon must be a descendant of its button. A packed icon
-- carries its own border and shadow; a fixed one's holder has them. A
-- Debuffs bar entry's icon can count ticks too (counts), and a Buffs bar
-- entry's can glow while it's up (active). look: its entry's own countdown
-- font and size (settings per spell), or nil. high: its height (Icon
-- height; nil while square). buff: on a Buffs bar (Big stacks in the middle).
local function Look(button, size, showTimer, decorate, counts, look, active, high, buff)
    button:EnableMouse(false)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    Style:Zoom(icon)
    button:SetIcon(icon)
    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetAllPoints(icon)
    cooldown:SetSwipeTexture(Style.FLAT)
    cooldown:SetReverse(true)
    Style:CooldownLook(cooldown) -- the swipe and edge line picked in Icon details
    cooldown:SetDrawBling(false)
    button:SetDurationCooldown(cooldown)
    -- Stack counts sit above the sweep.
    local top = CreateFrame("Frame", nil, button)
    top:SetAllPoints()
    top:SetFrameLevel(cooldown:GetFrameLevel() + 1)
    local count = top:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    count:SetPoint("BOTTOMRIGHT", -1, 1)
    button:SetApplicationCount(count)
    -- Square, or drawn like Blizzard's (Icon details' Icons): its pieces made
    -- now, as the container's icons only take art as they're made (Fit draws it).
    local parts = { cooldown = cooldown, count = count, box = top, buff = buff == true,
        shape = Style:ShapeKit(button, icon, { cooldown }, true) }
    if counts then parts.ticks = TickCount(button, top) end
    -- Show keybinds (F:Keys, a Debuffs or Buffs bar's): made now, hidden
    -- until it has a key.
    if counts or buff then parts.keyText = Style:KeyText(top) end
    if active then parts.active = ActiveGlow(button, top) end
    -- A Buffs bar's icon: a holder of the addon's own for its glows on your
    -- action bars (F:CastGlows), made now with the rest.
    if buff then parts.cast = CastHolder(button) end
    if decorate then
        -- Made now: the container's icons only take art as they're made.
        parts.decor = Style:Decor(button, button, 0, true)
        Style:ShowDecor(parts.decor, Style:DecorFor("icon", true))
    end
    Fit(parts, size, showTimer, look, high)
    parts.lookKey = Style:LookKey(look) .. "|" .. math.min(size, high or size)
    return parts
end

-- Blizzard runs a slot's or group's look (initializeFrame) on every icon it
-- makes for it, and makes them as the addon adds the slot or group: one for a
-- slot, a batch of ten for a group (Blizzard_CustomAuraContainer.lua). It
-- would only make more in the middle of its own update, for a group showing
-- more auras than it has icons. So a group never shows more than were made
-- (AddGroup), and a look does nothing unless the addon is adding right then:
-- the container never runs the addon's code while it updates. IconAuras.lua
-- adds its slots the same way.
local adding = false

-- Adds a slot or group ("AddAuraSlot" or "AddAuraGroup"), its look allowed
-- for just this call.
function F.Add(container, method, ...)
    adding = true
    local ok, result = pcall(container[method], container, ...)
    adding = false
    if not ok then error(result, 0) end
    return result
end

-- A look that only works while the addon is adding its slot or group.
function F.Guard(look)
    return function(button)
        if adding then look(button) end
    end
end

-- A slot's numbers take its holder's size; a later size change refits them.
-- any: the Debuffs bar's second slot on this spot (Light up for anyone's
-- debuffs), which looks the same and sits in the same place. holder.slots
-- holds every set's pieces, for the looks that go on all of them (F:Details,
-- F:Keys, F:Layout); holder.slot is the set in use (Live), which the counts,
-- warnings and glows go on.
local function SlotLook(holder, key, any)
    return function(button)
        button:SetAllPoints(holder)
        local parts = Look(button, holder.size or BASE, holder.showTimer ~= false, false, ns.BAR_KIND[key] == "debuff", holder.look,
            ns.AURA_BARS[key] ~= nil, holder.high, ns.BAR_KIND[key] == "buff")
        holder.slots = holder.slots or {}
        holder.slots[#holder.slots + 1] = parts
        if any then holder.anySlot = parts else holder.mineSlot, holder.slot = parts, parts end
    end
end

-- A packed entry's group (index: its place) keeps its icons' tick counts or
-- glows and its entry's own look; the group of your debuffs on you has none.
-- BASE across and the bar's Icon height of that tall (bar.groupHigh); the
-- button is kept (parts.button) to follow a new height (F:Apply).
local function GroupLook(bar, index)
    return function(button)
        local high = bar.groupHigh or BASE
        button:SetSize(BASE, high)
        local parts = Look(button, BASE, bar.data.showTimer, true, ns.BAR_KIND[bar.key] == "debuff" and index ~= nil,
            index and bar.looks and bar.looks[index] or nil, ns.AURA_BARS[bar.key] ~= nil and index ~= nil, high,
            ns.BAR_KIND[bar.key] == "buff")
        parts.index, parts.button, parts.high = index, button, high
        bar.groupParts[#bar.groupParts + 1] = parts
        if parts.ticks then
            bar.groupTicks[index] = bar.groupTicks[index] or {}
            table.insert(bar.groupTicks[index], parts.ticks)
        end
    end
end

-- Warn at N seconds left -------------------------------------------------------------
-- (A player's idea: Siphon Life warning with 3 seconds left on the target,
-- Demon Armor with 10 minutes left on you.) The addon can't read an aura's
-- time in a fight, so it hands the game rules it runs itself, set out of
-- combat (F:Warns):
-- * the entry's countdown turns red from N seconds left (its cooldown's
--   formatter, Style:WarnText), packed or in a fixed spot;
-- * round a fixed spot, a red edge from N seconds left: a second slot for the
--   entry (w1..w16, beside b1..b16) on the same spells, whose icon draws only
--   its time left, through a rule that writes the edge (a texture in its
--   text) under N and nothing from N. Slots are independent, so both take
--   the same aura, and the edge goes as it ends or is recast (the game
--   starts its time again). A packed bar's icons have no spot to ring.
-- * out of a fight, your own buff's spot glows from N seconds left (the
--   Look page's ready glow), from your buffs read then (F:LowTime).
-- * Dim until Warn at (a player's idea: Moonfire's icon not ticking down all
--   12 seconds, only near its end), ticked per entry: the same edge slot's
--   rule draws, from N seconds up, the entry's own icon art darkened over
--   the spot, a pixel past it all round, hiding the game's icon, its sweep
--   and its numbers under it (the edge slot's text sits above them all). From
--   N down it draws the edge as before, so the icon lights up with its red
--   countdown, and a recast dims it again. Missing, the greyed spot shows as
--   before. Hiding it outright can't be done: nothing the game draws shows
--   only while an aura is missing, so the addon's greyed spot is always
--   there under the game's icon, and with nothing over it, an icon with
--   time left would look missing. Fixed spots only, as the edge.
local MARK = ns.MEDIA .. "LowEdge" -- a soft white square ring, tinted in its text
local MARK_SPREAD = 1.25 -- the ring's art is this much bigger than the icon it sits round
local MARK_COLOUR = "255:64:64"
local DIM_COLOUR = "77:77:77" -- Dim until Warn at: the icon's own art at under a third of its brightness

-- Whether the game can draw the edge: its number rules and an icon's time left.
local function CanMark()
    local util, enum = C_StringUtil, Enum
    return type(util) == "table" and type(util.CreateNumericRuleFormatter) == "function" and type(enum) == "table"
        and type(enum.DurationTextBindingProperty) == "table" and enum.DurationTextBindingProperty.RemainingDuration ~= nil
end

-- The edge as text, size across and high tall (Icon height; square without).
-- (A texture in text takes its height first.)
local function Edge(size, high)
    return ("|T%s:%d:%d:0:0:64:64:0:64:0:64:%s|t"):format(MARK, high or size, size, MARK_COLOUR)
end

-- Dim until Warn at: an entry's icon art as text, size across and high
-- tall, trimmed as the icons are (Style:Coords: zoomed, and cropped to the
-- icon's height) and darkened. Nil for art that can't be written in text
-- (none, or a name with the text's own marks in it).
local function Cover(icon, size, high)
    if not (type(icon) == "number" or type(icon) == "string" and icon ~= "" and not icon:find("[|:]")) then return nil end
    high = high or size
    local left, right, top, bottom = Style:Coords(high / size, false)
    local function At(share) return math.floor(share * 100 + .5) end
    return ("|T%s:%d:%d:0:0:100:100:%d:%d:%d:%d:%s|t"):format(tostring(icon), high, size, At(left), At(right), At(top),
        At(bottom), DIM_COLOUR)
end

-- A w-slot's icon: over its entry's spot, never taking the mouse, drawing
-- only its time left (nothing until a rule is set) on a layer above the
-- b-slot's icon, its sweep and its counts. Made as the slot is added.
-- any: the Debuffs bar's edge slot for its anyone's set (Light up for
-- anyone's debuffs), kept beside the first; holder.mark is the set in use
-- (Live), which F:Warns writes its rule on.
local function MarkLook(holder, any)
    return function(button)
        button:EnableMouse(false)
        button:SetAllPoints(holder)
        local ok, mark = pcall(function()
            local formatter = C_StringUtil.CreateNumericRuleFormatter()
            formatter:AddBreakpoint({ threshold = 0, format = "" })
            local frame = CreateFrame("Frame", nil, button)
            frame:SetAllPoints()
            frame:SetFrameLevel(button:GetFrameLevel() + 5)
            local text = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
            text:SetPoint("CENTER")
            button:SetDurationText(text, { textFormat = { formatString = "{}", components = {
                { property = Enum.DurationTextBindingProperty.RemainingDuration, formatter = formatter } } } })
            return { frame = frame, text = text, formatter = formatter, rule = "" }
        end)
        local made = ok and mark or nil
        if any then holder.anyMark = made else holder.mineMark, holder.mark = made, made end
        if not ok and not F.markError then F.markError = tostring(mark) end
    end
end

-- A group, never showing more icons than Blizzard made as it was added.
local function AddGroup(container, key, filter, options)
    F.Add(container, "AddAuraGroup", key, filter, options)
    local made = container:GetAuraGroupFrameCount(key)
    if Open(made) and type(made) == "number" and made < options.maxFrameCount then
        container:SetAuraGroupMaxFrameCount(key, made)
    end
end

-- Weapon enchants --------------------------------------------------------------------
-- (A player's report: a shaman's never lit.) Rockbiter Weapon, a rogue's
-- poisons and the like sit on the weapon, not on you, so the aura container
-- can't see them. The addon reads your two hands itself and draws the entry's
-- own spot: lit with its time left while it's on, greyed while it's missing,
-- and on a packed bar there only while it's on. Each spell's name with the
-- enchants its ranks put on a weapon, from build 70753's data (SpellEffect's
-- effect 360, and 54 for the last ID of a shaman's four and the later poisons).
-- A warlock's Firestone and Spellstone (every stone's), from build 70790's
-- (effect 360).
local ENCHANTS = {
    ["Rockbiter Weapon"] = { 29, 6, 1, 503, 1663, 683, 1664, 7568 },
    ["Flametongue Weapon"] = { 5, 4, 3, 523, 1665, 1666, 7567 },
    ["Frostbrand Weapon"] = { 2, 12, 524, 1667, 1668, 7566 },
    ["Windfury Weapon"] = { 283, 284, 525, 1669, 7569 },
    ["Sebacious Poison"] = { 7254 },
    ["Numbing Poison"] = { 7255 },
    ["Atrophic Poison"] = { 7256 },
    ["Occult Poison I"] = { 7542 },
    ["Occult Poison II"] = { 7651 },
    ["Firestone"] = { 1803, 1823, 1824, 1825 },
    ["Spellstone"] = { 8059, 8060, 8061 },
}
-- The poisons with a name per rank: any of them counts as the family. (The
-- spells that make Wound Poison II to IV and Crippling Poison II have a
-- numeral, 13228-13230 and 3421 in build 70790; what each puts on, and the
-- spell its item casts, go by the plain name.)
for name, ids in pairs({ ["Instant Poison"] = { 323, 324, 325, 623, 624, 625 }, ["Deadly Poison"] = { 7, 8, 626, 627, 2630 },
    ["Mind-numbing Poison"] = { 35, 23, 643 }, ["Wound Poison"] = { 703, 704, 705, 706 }, ["Crippling Poison"] = { 22, 603 } }) do
    for rank, numeral in ipairs({ "", " II", " III", " IV", " V", " VI" }) do
        if ids[rank] then ENCHANTS[name .. numeral] = ids end
    end
end
-- The imbues Forever's scrolls put on (Scroll of Imbue Flame...), from build
-- 70790's (effect 360): each one's spell and the enchant it puts on. The
-- scroll casts the spell, so no list of yours has it: its name is found here
-- (Spells.lua), and it's the Buffs bar's alone, like a warlock's stones. Not
-- the test imbue (8696) nor an NPC's Instant Toxin (42).
local IMBUES = {
    ["Imbue Accuracy"] = { 1302306, 8711 },
    ["Imbue Baleflame"] = { 1302219, 8706 },
    ["Imbue Balefrost"] = { 1302305, 8714 },
    ["Imbue Chillknife"] = { 1296225, 8698 },
    ["Imbue Flame"] = { 1302304, 8713 },
    ["Imbue Frost"] = { 1302283, 8709 },
    ["Imbue Greater Flame"] = { 1302311, 8716 },
    ["Imbue Greater Frost"] = { 1302312, 8717 },
    ["Imbue Iceknife"] = { 1302284, 8710 },
    ["Imbue Lesser Flame"] = { 1295720, 8700 },
    ["Imbue Manablade"] = { 1302308, 8715 },
    ["Imbue Precision"] = { 1302310, 8718 },
    ["Imbue Quickening"] = { 1302307, 8712 },
    ["Imbue Spark"] = { 1302227, 8707 },
    ["Imbue Striking"] = { 1302217, 8708 },
}
ns.IMBUE_SPELLS = {}
for name, imbue in pairs(IMBUES) do
    ns.IMBUE_SPELLS[name] = imbue[1]
    ENCHANTS[name] = { imbue[2] }
end
-- Retail (audit 31 Dec 2026): a rogue's poisons are buffs on you there, not
-- weapon enchants, so they go as any buff; and a shaman's weapons put on
-- retail's own enchants (Windfury 5401, Flametongue 5400, Earthliving 6498).
if ns.RETAIL then
    ENCHANTS = { ["Windfury Weapon"] = { 5401 }, ["Flametongue Weapon"] = { 5400 }, ["Earthliving Weapon"] = { 6498 } }
end
-- (The spell lists give these a section of their own: Spells.lua.)
ns.WEAPON_ENCHANTS = ENCHANTS
-- Your class's own enchants (a warlock's stones, a rogue's poisons, a
-- shaman's weapons), not a scroll's imbue: a hand entry ticked Others only
-- leaves these out even with no entry of their own on the bar (a player's
-- report: a Spellstone still hid a missing oil). Every ID of theirs, true each.
local OWN_ENCHANTS = {}
for name, list in pairs(ENCHANTS) do
    if not IMBUES[name] then
        for _, id in ipairs(list) do OWN_ENCHANTS[id] = true end
    end
end

-- Main hand enchant and Off hand enchant (Spells.lua: entry.hand, the slot):
-- lit while anything at all is on that hand for a time (an oil, a stone, a
-- poison, an imbue), showing which: its name and icon here, or for one not
-- here the weapon's own icon (as the game's own buff button shows it) and
-- "Weapon enchant". A hand with no weapon in it (nothing there, a shield, a
-- held-in-off-hand item) has nothing missing: no glow, and no spot where
-- spots come and go. Every temporary weapon enchant a player can get, by its
-- enchant ID: the name and icon of the item that puts it on (a scroll by its
-- imbue's name), else the spell's. Printed by node Tools/MakeHandEnchants.mjs
-- from build 70790's data.
ns.HAND_ENCHANTS = {
    [1] = { "Rockbiter Weapon", 136086 },
    [2] = { "Frostbrand Weapon", 135847 },
    [3] = { "Flametongue Weapon", 135814 },
    [4] = { "Flametongue Weapon", 135814 },
    [5] = { "Flametongue Weapon", 135814 },
    [6] = { "Rockbiter Weapon", 136086 },
    [7] = { "Deadly Poison", 132290 },
    [8] = { "Deadly Poison II", 132290 },
    [12] = { "Frostbrand Weapon", 135847 },
    [13] = { "Coarse Sharpening Stone", 135249 },
    [14] = { "Heavy Sharpening Stone", 135250 },
    [19] = { "Rough Weightstone", 135255 },
    [20] = { "Coarse Weightstone", 135256 },
    [21] = { "Heavy Weightstone", 135257 },
    [22] = { "Crippling Poison", 132274 },
    [23] = { "Mind-numbing Poison II", 136066 },
    [25] = { "Shadow Oil", 134803 },
    [26] = { "Frost Oil", 134800 },
    [29] = { "Rockbiter Weapon", 136086 },
    [35] = { "Mind-numbing Poison", 136066 },
    [40] = { "Rough Sharpening Stone", 135248 },
    [263] = { "Shiny Bauble", 134335 },
    [264] = { "Nightcrawlers", 134324 },
    [265] = { "Bright Baubles", 134139 },
    [266] = { "Aquadynamic Fish Attractor", 133982 },
    [283] = { "Windfury Weapon", 136018 },
    [284] = { "Windfury Weapon", 136018 },
    [323] = { "Instant Poison", 132273 },
    [324] = { "Instant Poison II", 132273 },
    [325] = { "Instant Poison III", 132273 },
    [483] = { "Solid Sharpening Stone", 135251 },
    [484] = { "Solid Weightstone", 135258 },
    [503] = { "Rockbiter Weapon", 136086 },
    [523] = { "Flametongue Weapon", 135814 },
    [524] = { "Frostbrand Weapon", 135847 },
    [525] = { "Windfury Weapon", 136018 },
    [603] = { "Crippling Poison II", 132274 },
    [623] = { "Instant Poison IV", 132273 },
    [624] = { "Instant Poison V", 132273 },
    [625] = { "Instant Poison VI", 132273 },
    [626] = { "Deadly Poison III", 132290 },
    [627] = { "Deadly Poison IV", 132290 },
    [643] = { "Mind-numbing Poison III", 136066 },
    [683] = { "Rockbiter Weapon", 136086 },
    [703] = { "Wound Poison", 134197 },
    [704] = { "Wound Poison II", 134197 },
    [705] = { "Wound Poison III", 134197 },
    [706] = { "Wound Poison IV", 134197 },
    [1643] = { "Dense Sharpening Stone", 135252 },
    [1663] = { "Rockbiter Weapon", 136086 },
    [1664] = { "Rockbiter Weapon", 136086 },
    [1665] = { "Flametongue Weapon", 135814 },
    [1666] = { "Flametongue Weapon", 135814 },
    [1667] = { "Frostbrand Weapon", 135847 },
    [1668] = { "Frostbrand Weapon", 135847 },
    [1669] = { "Windfury Weapon", 136018 },
    [1703] = { "Dense Weightstone", 135259 },
    [1803] = { "Lesser Firestone", 134085 },
    [1823] = { "Firestone", 134085 },
    [1824] = { "Greater Firestone", 134085 },
    [1825] = { "Major Firestone", 134085 },
    [2506] = { "Elemental Sharpening Stone", 135228 },
    [2623] = { "Minor Wizard Oil", 134711 },
    [2624] = { "Minor Mana Oil", 134878 },
    [2625] = { "Lesser Mana Oil", 134879 },
    [2626] = { "Lesser Wizard Oil", 134725 },
    [2627] = { "Wizard Oil", 134726 },
    [2628] = { "Brilliant Wizard Oil", 134727 },
    [2629] = { "Brilliant Mana Oil", 134722 },
    [2630] = { "Deadly Poison V", 132290 },
    [2684] = { "Consecrated Sharpening Stone", 135249 },
    [2685] = { "Blessed Wizard Oil", 134806 },
    [7098] = { "Blackfathom Sharpening Stone", 134417 },
    [7254] = { "Sebacious Poison", 132108 },
    [7255] = { "Numbing Poison", 132098 },
    [7256] = { "Atrophic Poison", 132100 },
    [7542] = { "Occult Poison I", 135935 },
    [7566] = { "Frostbrand Weapon", 135847 },
    [7567] = { "Flametongue Weapon", 135814 },
    [7568] = { "Rockbiter Weapon", 136086 },
    [7569] = { "Windfury Weapon", 136018 },
    [7602] = { "Conductive Shield Coating", 134722 },
    [7644] = { "Magnificent Trollshine", 134876 },
    [7651] = { "Occult Poison II", 135935 },
    [8059] = { "Spellstone", 134131 },
    [8060] = { "Greater Spellstone", 134131 },
    [8061] = { "Major Spellstone", 134131 },
    [8698] = { "Imbue Chillknife", 4549168 },
    [8700] = { "Imbue Lesser Flame", 4549170 },
    [8706] = { "Imbue Baleflame", 4549170 },
    [8707] = { "Imbue Spark", 4549170 },
    [8708] = { "Imbue Striking", 4549172 },
    [8709] = { "Imbue Frost", 4549168 },
    [8710] = { "Imbue Iceknife", 4549168 },
    [8711] = { "Imbue Accuracy", 4549172 },
    [8712] = { "Imbue Quickening", 4549172 },
    [8713] = { "Imbue Flame", 4549170 },
    [8714] = { "Imbue Balefrost", 4549168 },
    [8715] = { "Imbue Manablade", 4549172 },
    [8716] = { "Imbue Greater Flame", 4549170 },
    [8717] = { "Imbue Greater Frost", 4549168 },
    [8718] = { "Imbue Precision", 4549172 },
    [8773] = { "Camper's Lure", 134895 }, -- build 71037
}

-- Inventory slot: Enum.WeaponSlot.
local HANDS = { [16] = 0, [17] = 1 }
local PERMANENT = 1 -- Enum.ItemEnchantType.Permanent
-- What's on each hand as last read: false for nothing, else a list of { id,
-- ends (nil with no timer), total }, one for each enchant on it (a player's
-- report: on Forever a stone and an oil sit on one weapon together). One the
-- game won't say about keeps what it was, so in a fight the time left runs
-- on from the last answer. And whether each holds a weapon (Armed), kept the
-- same way; never read counts as one.
local hands, armed = {}, {}

-- The game's three ways of asking, each giving the hand's enchants as a list
-- of { id, seconds left }, false for none, or nil when it won't say (a secret
-- answer): Prep's Hands.lua found Forever's imbues may show in one and not
-- another. The first names only one (an imbue before an oil, Blizzard's
-- notes say); the second lists them all.
local ENCHANT_SOURCES = {
    { function() return type(C_PaperDollInfo) == "table" and C_PaperDollInfo.GetTemporaryEnchantmentInfo end, function(api, slot)
        local info = api(slot)
        if not Open(info) then return nil end
        if info == nil then return false end
        local id, ms, timed = info.enchantID, info.remainingTimeMs, info.hasExpirationTime
        if not (Open(id) and Open(ms) and Open(timed)) or type(id) ~= "number" then return nil end
        return { { id, timed ~= false and type(ms) == "number" and ms / 1000 or nil } }
    end },
    { function() return type(C_Item) == "table" and C_Item.GetWeaponEnchantInfo end, function(api, slot)
        local list = api(HANDS[slot])
        if not Open(list) or type(list) ~= "table" then return nil end
        -- (A player's report, a Spellstone and an oil on one weapon: one the
        -- game won't say about no longer loses the other with it; and an
        -- imbue with no timer, read as 0 left, isn't taken as run out.)
        local found, held = {}, false
        for _, each in pairs(list) do
            local has, kind = each.hasEnchant, each.enchantType
            if not (Open(has) and Open(kind)) then
                held = true
            elseif has == true and kind ~= PERMANENT then
                local id, ms = each.enchantID, each.timeLeft
                if not (Open(id) and Open(ms)) or type(id) ~= "number" then
                    held = true
                else
                    found[#found + 1] = { id, type(ms) == "number" and ms > 0 and ms / 1000 or nil }
                end
            end
        end
        if found[1] then return found, held end
        if held then return nil end
        return false
    end },
    { function() return GetWeaponEnchantInfo end, function(api, slot)
        local values, at = { api() }, slot == 16 and 0 or 4
        local has, ms, id = values[at + 1], values[at + 2], values[at + 4]
        if not Open(has) then return nil end
        if not has then return false end
        if not (Open(ms) and Open(id)) or type(id) ~= "number" then return nil end
        return { { id, type(ms) == "number" and ms / 1000 or nil } }
    end },
}

-- A hand's enchants, each with its seconds left, from every way that names
-- one (each enchant once, as the first way to name it says); false only when
-- one said none and none held back; nil when the game won't say. Second:
-- whether some way held one back, so one read before may still be on.
local function ReadHand(slot)
    local none, held, found, seen = false, false, nil, {}
    for _, source in ipairs(ENCHANT_SOURCES) do
        local api = source[1]()
        if api then
            local ok, list, partly = pcall(source[2], api, slot)
            if ok and type(list) == "table" then
                if partly then held = true end
                for _, each in ipairs(list) do
                    if not seen[each[1]] then
                        seen[each[1]] = true
                        found = found or {}
                        found[#found + 1] = each
                    end
                end
            elseif ok and list == false then
                none = true
            else
                held = true
            end
        end
    end
    if found then return found, held end
    if none and not held then return false end
    return nil
end

-- Whether a hand holds a weapon, which something can go on: true or false,
-- or nil while the game won't say. Nothing there, a shield or a
-- held-in-off-hand item isn't one (a fishing pole is).
local function Armed(slot)
    if type(GetInventoryItemID) ~= "function" then return nil end
    local id = GetInventoryItemID("player", slot)
    if not Open(id) then return nil end
    if id == nil then return false end
    local info = C_Item and C_Item.GetItemInfoInstant
    if type(info) ~= "function" then return nil end
    local ok, _, _, _, _, _, class = pcall(info, id)
    if not (ok and Open(class)) or type(class) ~= "number" then return nil end
    return class == (Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2)
end

-- Whether a Buffs bar has an entry that's a weapon enchant.
function F:HasEnchants(bar)
    return bar ~= nil and bar.imbues ~= nil and next(bar.imbues) ~= nil
end

-- Reads both hands. (A timer read a moment later is the same one, not news.)
function F:ReadEnchants()
    local now = GetTime()
    for slot in pairs(HANDS) do
        local list, held = ReadHand(slot)
        if list == false then
            hands[slot] = false
        elseif list then
            local was, kept, named = {}, {}, {}
            for _, old in ipairs(hands[slot] or {}) do was[old.id] = old end
            for _, each in ipairs(list) do
                local id, left = each[1], each[2]
                local old, ends = was[id], left and now + left or nil
                if not old or (old.ends == nil) ~= (ends == nil) or (ends and math.abs(old.ends - ends) > 2) then
                    old = { id = id, ends = ends, total = left }
                end
                named[id] = true
                kept[#kept + 1] = old
            end
            -- (One the game held back this time keeps what it was, still
            -- running down, as a whole hand held back does.)
            if held then
                for _, old in ipairs(hands[slot] or {}) do
                    if not named[old.id] and (not old.ends or old.ends > now) then kept[#kept + 1] = old end
                end
            end
            hands[slot] = kept
        end
        local weapon = Armed(slot)
        if weapon ~= nil then armed[slot] = weapon end
    end
end

-- Whether one of these enchants is on a hand (any at all on a hand of its
-- own: ids.hands, a hand entry's), and when the soonest to end ends, how
-- long it had when read, which it is and on which hand. bare: an entry of
-- hands alone (ids.handsOnly) with no weapon in any of them, so nothing's
-- missing. ids.skip: a hand entry ticked Others only, which an enchant with
-- an entry of its own on the bar, or one of your class's own, doesn't light.
-- Arcane Blast's stacks, counted from your casts (Spells.lua S.STACK_CASTS):
-- the game never lets an addon pick a debuff on you out by its ID, so its
-- own aura can't be watched. Up to S.STACKS_MAX, for S.STACKS_LASTS seconds
-- from the first cast; a cast after they've run out starts again at one.
local stacks = { count = 0, ends = nil }

-- Your cast heard (Bars.lua): true when it was an Arcane Blast. Its spell
-- ID may be secret, which is never one.
function F:StackCast(id)
    local casts = ns.Spells and ns.Spells.STACK_CASTS
    if not (casts and Open(id) and type(id) == "number" and casts[id]) then return false end
    local now = GetTime()
    if stacks.ends and stacks.ends > now then
        stacks.count = math.min(stacks.count + 1, ns.Spells.STACKS_MAX)
    else
        stacks.count, stacks.ends = 1, now + ns.Spells.STACKS_LASTS
    end
    return true
end

-- Whether a bar has a spot for them.
function F:HasStacks(bar)
    for _, ids in pairs(bar and bar.imbues or {}) do
        if ids.stacks then return true end
    end
    return false
end

-- How many now (0 once they've run out).
local function Stacks()
    if stacks.ends and stacks.ends > GetTime() then return stacks.count end
    stacks.count, stacks.ends = 0, nil
    return 0
end

local function EnchantOn(ids)
    -- (Arcane Blast's stacks: lit while there are any, with their time.)
    if ids.stacks then
        local on = Stacks() > 0
        return on, on and stacks.ends or nil, on and ns.Spells.STACKS_LASTS or nil, nil, nil, false
    end
    local now, on, ends, total, id, at = GetTime(), false, nil, nil, nil, nil
    local bare, skip = ids.handsOnly == true, ids.skip
    for slot in pairs(HANDS) do
        local own = ids.hands ~= nil and ids.hands[slot] == true
        for _, hand in ipairs(hands[slot] or {}) do
            if ((own and not (skip and skip[hand.id])) or ids[hand.id]) and (not hand.ends or hand.ends > now)
                and (not on or (hand.ends and (not ends or hand.ends < ends))) then
                on, ends, total, id, at = true, hand.ends, hand.total, hand.id, slot
            end
        end
        if own and armed[slot] ~= false then bare = false end
    end
    return on, ends, total, id, at, bare and not on
end

-- A hand entry's spot shows what's on that hand: the enchant's icon and
-- name; joined weapon enchants (a player's report, 2 Jan 2027: Flametongue
-- and Rockbiter always showed the first) the one of them that's on (joined:
-- its entry). Or its own while nothing is (as laid out: holder.restIcon and
-- restName). Each only set as it changes. The addon's own texture and text,
-- so fine in a fight.
local UNKNOWN_ICON = 134400 -- the question mark, if the weapon's own icon can't be had
local function Which(holder, id, slot, joined)
    local icon, name = holder.restIcon, holder.restName
    if id and joined then
        icon, name = joined.icon or icon, joined.name or name
    elseif id then
        local known = ns.HAND_ENCHANTS[id]
        if known then
            name, icon = known[1], known[2]
        else
            -- (Its texture may be secret: only tested once Open says it isn't.)
            local texture
            if type(GetInventoryItemTexture) == "function" then texture = GetInventoryItemTexture("player", slot) end
            name, icon = "Weapon enchant", Open(texture) and texture or UNKNOWN_ICON
        end
    end
    if holder.whichIcon ~= icon then
        holder.whichIcon = icon
        holder.icon:SetTexture(icon)
    end
    if holder.whichName ~= name then
        holder.whichName = name
        holder.label:SetText(name)
    end
end

-- For /ccm debug: what a weapon enchant entry last read on your hands.
function F:EnchantReport(bar, i)
    local ids = bar and bar.imbues and bar.imbues[i]
    if not ids then return "" end
    local on, _, _, id, _, bare = EnchantOn(ids)
    return " | weapon enchant " .. (on and ("on, " .. tostring(id)) or bare and "none, no weapon" or "missing")
end

-- For /ccm debug: what a trinket entry last read in its slot (Spells.lua):
-- why it lights or can't, the trinket and its use's spell.
function F:TrinketReport(bar, i)
    local read = bar and bar.trinkets and bar.trinkets[i]
    if not read then return "" end
    return " | trinket " .. tostring(read.why) .. (read.item and (", item " .. tostring(read.item)) or "")
        .. (read.spell and (", use " .. tostring(read.spell)) or "")
end

-- Seconds until an enchant on a hand runs out, or nil with none running.
function F:NextEnchantEnd()
    local now, soonest = GetTime(), nil
    if stacks.ends and stacks.ends > now then soonest = stacks.ends end
    for slot in pairs(HANDS) do
        for _, hand in ipairs(hands[slot] or {}) do
            if hand.ends and hand.ends > now and (not soonest or hand.ends < soonest) then soonest = hand.ends end
        end
    end
    return soonest and soonest - now or nil
end

-- A spot's own time left, as an aura's icon draws it. Made the first time it's wanted.
local function EnchantParts(holder)
    if holder.enchant then return holder.enchant end
    local cooldown = CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
    cooldown:SetAllPoints(holder.icon)
    Style:Sweep(holder.shape, cooldown) -- in its spot's swipe art, square or Blizzard's
    cooldown:SetReverse(true)
    Style:CooldownLook(cooldown)
    cooldown:SetDrawBling(false)
    local count = holder:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    count:SetPoint("BOTTOMRIGHT", -1, 1)
    holder.enchant = { cooldown = cooldown, count = count, box = holder, buff = true } -- (only on Buffs bars)
    return holder.enchant
end

-- Each weapon enchant's spot lit or greyed, with its time left; a spot that
-- was one and now holds something else goes back as it was. The addon's own
-- textures and cooldown, so fine in a fight.
function F:PaintEnchants(bar)
    if not (bar and bar.holders) then return end
    local packed = self:Packed(bar.data)
    for i = 1, ns.BUFF_SLOTS do
        local holder, ids = bar.holders[i], bar.imbues[i]
        if ids then
            local on, ends, total, id, slot, bare = EnchantOn(ids)
            -- (In colour: a missing enchant's spot keeps its colour too, so
            -- a Windfury or poison spot isn't grey while it's off.)
            holder.icon:SetDesaturated(not on and not self:InColour(bar.data))
            holder.icon:SetAlpha(on and 1 or .45)
            -- (Glow when missing: over it, unlike an aura's icon, so it goes;
            -- and never on a hand with no weapon, where nothing's missing.)
            if holder.glowHost then holder.glowHost:SetAlpha((on or bare) and 0 or 1) end
            holder.enchantLit = on
            if ids.hands then
                Which(holder, on and id, slot)
            elseif ids.joined then
                local one = on and ids.joined[id] or nil
                Which(holder, one and id, slot, one)
            end
            local parts = EnchantParts(holder)
            -- A packed bar's spot isn't scaled as its slot is, so its own size
            -- (and height: Icon height).
            local across = packed and ns.IconSize(bar.data) or holder.size or BASE
            Fit(parts, across, holder.showTimer ~= false, holder.look,
                packed and ns.IconHeight(bar.data, across) or holder.high)
            -- Warn at, on a hand entry: its countdown red from its seconds
            -- left, as an aura's is (and Colour by time left with it). (Not
            -- yet on a named enchant's: parked.)
            Style:WarnText(parts.cooldown, ids.hands and bar.warns[i] or nil, ids.hands and bar.times[i] or nil)
            if on and ends then
                parts.cooldown:SetCooldown(ends - total, total)
            else
                parts.cooldown:Clear()
            end
            -- Arcane Blast's stacks: how many, in the corner.
            parts.count:SetText(ids.stacks and on and tostring(stacks.count) or "")
        elseif holder.enchantLit ~= nil then
            holder.enchantLit = nil
            holder.icon:SetDesaturated(not self:InColour(bar.data))
            holder.icon:SetAlpha(.45)
            if holder.glowHost then holder.glowHost:SetAlpha(1) end
            if holder.enchant then
                holder.enchant.cooldown:Clear()
                holder.enchant.count:SetText("")
                Style:WarnText(holder.enchant.cooldown, nil)
            end
        end
    end
end

function F:Create(bar)
    bar.holders, bar.slotIDs, bar.applied, bar.appliedGroups, bar.groups = {}, {}, {}, {}, 0
    bar.groupParts, bar.names, bar.up, bar.spots, bar.only, bar.imbues = {}, {}, {}, {}, {}, {}
    bar.tickPaces, bar.tickShows, bar.groupTicks, bar.looks, bar.bare = {}, {}, {}, {}, {}
    bar.warns, bar.appliedWarns, bar.actives, bar.dims, bar.trinkets = {}, {}, {}, {}, {}
    bar.times = {} -- Colour by time left: each entry's colours, as kept (F:Layout)
    bar.castGlows = {} -- Glow my action bars: each entry's spell, as kept (F:Layout)
    for i = 1, ns.BUFF_SLOTS do
        local holder = CreateFrame("Frame", nil, bar)
        holder:EnableMouse(false)
        holder.icon = holder:CreateTexture(nil, "ARTWORK")
        holder.icon:SetAllPoints()
        Style:Zoom(holder.icon)
        holder.icon:SetDesaturated(true)
        holder.icon:SetAlpha(.45)
        holder.label = holder:CreateFontString(nil, "OVERLAY", Style:NameFont())
        holder.label:SetPoint("TOP", holder, "BOTTOM", 0, -3)
        holder.label:SetWordWrap(false)
        holder.decor = Style:Decor(holder, holder)
        Style:ShowDecor(holder.decor, Style:DecorFor("icon", true))
        -- Square or like Blizzard's, as laid out, its name then under Blizzard's frame.
        holder.shape = Style:ShapeKit(holder, holder.icon, nil, false, holder.label)
        holder:Hide()
        bar.holders[i] = holder
    end
    if not self:Available() then return end
    -- From now on the bar goes right out rather than hiding (Bars.lua B:Hold).
    ns.Bars:Hold(bar)
    local aura = ns.AURA_BARS[bar.key]
    local ok, err = pcall(function()
        local container = CreateFrame("AuraContainer", nil, bar, "CustomAuraContainerTemplate")
        -- One point only: packed groups resize the container around the
        -- entries that are up, and it stays on that point (the bar's centre,
        -- or the edge the bar grows from; see F:Layout).
        container:SetPoint("CENTER", bar, "CENTER")
        container:SetSize(BASE, BASE)
        container:EnableMouse(false)
        container:SetFrameLevel(bar:GetFrameLevel() + 5)
        container:SetEditModePreviewEnabled(false)
        -- (Your pet for a Pet Buffs bar: ns.AuraUnit; changed later by F:Apply.)
        bar.watching = ns.AuraUnit(bar.key) or aura.unit
        container:SetUnit(bar.watching)
        for i = 1, ns.BUFF_SLOTS do
            F.Add(container, "AddAuraSlot", "b" .. i, aura.filter, { initializeFrame = F.Guard(SlotLook(bar.holders[i], bar.key)) })
            container:SetAuraSlotEnabled("b" .. i, false)
        end
        bar.container = container
    end)
    if not ok and not F.lastError then
        F.lastError = tostring(err)
        print("|cffffd100" .. ns.TITLE .. ":|r the " .. ns.BAR_NAMES[bar.key] .. " bar couldn't start. Please report this: " .. F.lastError)
    end
    -- Warn at: each entry's edge slot, made now with the rest (never later),
    -- off until its entry warns. Where the game can't, none: the countdown
    -- still turns red. A slot the game turns down leaves the bar as it is.
    if not (ok and bar.container and CanMark()) then return end
    local made, why = pcall(function()
        for i = 1, ns.BUFF_SLOTS do
            F.Add(bar.container, "AddAuraSlot", "w" .. i, aura.filter, { initializeFrame = F.Guard(MarkLook(bar.holders[i])) })
            bar.container:SetAuraSlotEnabled("w" .. i, false)
        end
    end)
    bar.marks = made or nil
    if not made and not F.markError then F.markError = tostring(why) end
end

-- The border and shadow round each fixed spot, when chosen. They go with
-- the Debuffs bar's greyed spots while there's no enemy, so no empty boxes
-- are left behind. Only changed when something about them has.
function F:HolderDecor(bar)
    if not (bar and bar.holders) then return end
    local border, shadow = Style:DecorFor("icon", true)
    local shown = bar.enemy ~= false
    border, shadow = border and shown, shadow and shown
    local state = (border and "b" or "") .. (shadow and "s" or "")
    if bar.holderDecor == state then return end
    bar.holderDecor = state
    for _, holder in ipairs(bar.holders) do Style:ShowDecor(holder.decor, border, shadow) end
end

-- The Debuffs bar's Glow when missing: only on a living enemy you target
-- (not with nothing targeted, a friend or a corpse, kept greyed or not).
-- A secret answer counts as yes. Only FECM's own frames change, so any time
-- (your target dying: UNIT_FLAGS, Bars.lua).
-- The unit a Debuffs bar's container watches now: your target, or your
-- focus with Watch: Focus (a change in a fight waits for it to end, F:Apply,
-- so its greyed spots go by the container's, not the setting's).
function F:WatchedUnit(bar)
    return bar.watching or ns.AuraUnit(bar.key) or "target"
end

function F:TargetGlow(bar)
    if not (bar and bar.holders) then return end
    local unit = self:WatchedUnit(bar)
    local living = UnitExists(unit) and UnitCanAttack("player", unit)
    if not Open(living) then living = true end
    if living and UnitIsDeadOrGhost then
        local dead = UnitIsDeadOrGhost(unit)
        if Open(dead) and dead then living = false end
    end
    for _, holder in ipairs(bar.holders) do
        if holder.glowHost then holder.glowHost:SetAlpha(living and 1 or 0) end
    end
end

-- The Debuffs bar's greyed spots only show while you have a target you can
-- attack, or always with Keep them greyed with no target, and its icons
-- follow a new target at once. Only the addon's own textures change here,
-- so this is fine in combat, as is the refresh, which Blizzard's target
-- frame does the same way. (bar.enemy: whether the spots show, which their
-- rings and the whole-bar box follow.)
function F:UpdateTarget(bar)
    if not (bar and bar.holders and ns.AURA_BARS[bar.key].unit == "target") then return end
    local unit = self:WatchedUnit(bar)
    local hostile = UnitExists(unit) and UnitCanAttack("player", unit)
    if not Open(hostile) then hostile = true end
    -- Kept greyed: no target, a friendly or a dead one leave them up too.
    if self:KeepGreyed(bar.data) then hostile = true end
    bar.enemy = hostile and true or false
    for _, holder in ipairs(bar.holders) do
        holder.icon:SetAlpha(bar.enemy and .45 or 0)
        if holder.spotTimer then holder.spotTimer:SetAlpha(bar.enemy and 1 or 0) end -- (Show cooldowns while missing)
        if holder.spotKey then holder.spotKey:SetAlpha(bar.enemy and 1 or 0) end -- (its key, F:Keys)
        Style:Away(holder.shape, not bar.enemy) -- (Blizzard's frame round it goes too)
    end
    self:TargetGlow(bar)
    self:HolderDecor(bar)
    if bar.container then bar.container:UpdateAllAuras() end
end

-- Only show missing ------------------------------------------------------------------
-- Which of the Buffs bar's entries are on you, read out of combat only:
-- after the bar is laid out (login, a change of yours, a spell learned), as
-- your buffs change (UNIT_AURA, at most once a frame, Bars.lua) and as a
-- fight ends. Never polled: a read the game wouldn't answer is tried again
-- a moment later a few times at most, and as its restrictions change. In a
-- fight the game keeps your buffs secret (asked then, it finds none even
-- with them up), so nothing is read.

-- Whether the game lets the addon see your buffs now: out of combat, while
-- it doesn't say they're kept secret (a raid encounter, say).
local function Readable()
    if InCombatLockdown() then return false end
    local fighting = UnitAffectingCombat and UnitAffectingCombat("player")
    if not Open(fighting) or fighting then return false end
    local secrets = C_Secrets
    local ask = type(secrets) == "table" and secrets.ShouldAurasBeSecret
    if type(ask) == "function" then
        local ok, secret = pcall(ask)
        if not (ok and Open(secret) and secret == false) then return false end
    end
    return true
end
function F:Readable() return Readable() end

-- Whether a buff by one of these names is on your target, out of a fight
-- (mine: cast by you), for Light up when's Target missing this buff (Bars.lua
-- LIGHT.Off). One the game won't say counts as not there.
function F:TargetHas(names, mine)
    local auras = C_UnitAuras
    local byIndex = type(auras) == "table" and auras.GetAuraDataByIndex
    if type(byIndex) ~= "function" or not Readable() then return false end
    for i = 1, 60 do
        local ok, aura = pcall(byIndex, "target", i, mine and "HELPFUL|PLAYER" or "HELPFUL")
        if not ok or not Open(aura) or aura == nil then return false end
        local name = aura.name
        if Open(name) and name and names[name] then return true end
    end
    return false
end

-- Whether any of an entry's spells is on you: true, false, or nil when the
-- game won't say (a secret or unreadable answer). Only asks whether one is
-- there, never what's in it. The IDs are the ones its slot is given: every
-- rank, and every linked spell's for joined entries.
-- Your pet's buffs (a Pet Buffs bar), out of a fight: the game reads another
-- unit's auras only by place, so each is read once into a lookup by spell ID,
-- answering as GetPlayerAuraBySpellID does (an error where the game wouldn't
-- say). Nil when the game has no such read.
local function PetGetter()
    local auras = C_UnitAuras
    local byIndex = type(auras) == "table" and auras.GetAuraDataByIndex
    if type(byIndex) ~= "function" then return nil end
    local found, unknown = {}, false
    for i = 1, 40 do
        local ok, aura = pcall(byIndex, "pet", i, "HELPFUL")
        if not ok or not Open(aura) then
            unknown = true
            break
        end
        if aura == nil then break end
        local id = aura.spellId
        if not Open(id) then unknown = true elseif type(id) == "number" then found[id] = aura end
    end
    return function(id)
        if found[id] == nil and unknown then error("unreadable") end
        return found[id]
    end
end

-- (unit: "pet" for a Pet Buffs bar's entries, read on your pet instead.)
local function OnYou(ids, unit)
    local auras = C_UnitAuras
    local get
    if unit == "pet" then get = PetGetter() else get = type(auras) == "table" and auras.GetPlayerAuraBySpellID end
    if type(get) ~= "function" then return nil end
    local unknown = false
    for id in pairs(ids) do
        local ok, aura = pcall(get, id)
        if not ok or not Open(aura) then
            unknown = true
        elseif aura ~= nil then
            return true
        end
    end
    if unknown then return nil end
    return false
end

-- Reads which entries are on you (bar.up, by place). One the game won't say
-- about keeps what it was last (by its names: bar.upBy), and one never read
-- counts as missing, so it shows. True when any changed. Nothing is read
-- with Only show missing off and no buff ticked Only when missing, or your
-- bars off, and only the entries that show while missing are read.
-- bar.unread says the game didn't answer for one or more (your buffs still
-- secret as a fight ends, say), so the bars read again a moment later
-- (Bars.lua, Again).
function F:Check(bar)
    bar.unread = nil
    local watches = self:Watches(bar.key, bar.data) and ns.Bars:Enabled()
    local enchants = self:HasEnchants(bar)
    if not watches then
        bar.upBy = nil
        if not enchants then return false end
    end
    -- A packed bar with a weapon enchant centres its whole row (Lead), so it
    -- reads which of the game's packed icons are up too.
    local counting = enchants and self:Packed(bar.data) and ns.Bars:Enabled()
    local readable = (watches or counting) and Readable()
    local last, now, up, changed = bar.upBy or {}, {}, bar.up, false
    for i = 1, bar.count do
        local name, on = bar.names[i], nil
        -- (A weapon enchant is on your weapon, and answered from your hands;
        -- a hand with no weapon in it has nothing missing: bar.bare.)
        if bar.imbues[i] then
            local lit, _, _, _, _, bare = EnchantOn(bar.imbues[i])
            on = lit
            if (bar.bare[i] == true) ~= bare then changed = true end
            bar.bare[i] = bare or nil
        elseif counting or (watches and self:Hides(bar, i)) then
            if readable then on = OnYou(bar.slotIDs[i], ns.AuraUnit(bar.key)) end
            if on == nil then on, bar.unread = last[name], true end
            now[name] = on
        end
        on = on == true
        if (up[i] == true) ~= on then changed = true end
        up[i] = on
    end
    for i = bar.count + 1, #up do up[i] = nil end
    bar.upBy = (watches or counting) and now or nil
    return changed
end

-- Close up empty rows (Layout.lua, Layout page): whether anything on the bar
-- is in sight now, read out of a fight only. Its greyed spots (missing ones
-- greyed, or Only show missing / Only when missing while one's missing, as
-- last read) and your debuffs on yourself always count. A bar watching your
-- target counts while you have one you can attack (or Keep them greyed with
-- no target): out of a fight your debuffs on it aren't read, so its row
-- stays then. Otherwise each packed entry is asked whether it's on you (or
-- your pet), and any the game won't answer counts as lit, so a row never
-- closes over something that shows.
function F:Lit(bar)
    if not (bar and bar.holders) then return false end
    if self:SelfOn(bar) then return true end
    if (bar.count or 0) == 0 then return false end
    local data, unit = bar.data, ns.AuraUnit(bar.key)
    if ns.BAR_KIND[bar.key] == "debuff" then
        unit = self:WatchedUnit(bar)
        if self:KeepGreyed(data) then return true end
        local there = UnitExists(unit)
        if not Open(there) then return true end
        if there and self:Anyone(bar.key, data) then return true end
        local hostile = there and UnitCanAttack("player", unit)
        if not Open(hostile) then return true end
        return hostile and true or false
    end
    if self:Fixed(data) then return true end
    local readable = Readable()
    for i = 1, bar.count do
        if self:Hides(bar, i) then
            if not (bar.up and bar.up[i]) then return true end
        elseif bar.imbues and bar.imbues[i] then
            if EnchantOn(bar.imbues[i]) ~= false then return true end
        else
            local ids, on = bar.slotIDs and bar.slotIDs[i], nil
            if readable and ids then on = OnYou(ids, unit) end
            if on ~= false then return true end
        end
    end
    return false
end

-- Whether entry i has a spot on the bar now: always with missing ones
-- greyed; with Only show missing, or ticked Only when missing, while it's
-- missing, and every one while the bars are arranged (unlocked, or in Edit
-- Mode), so the bar can be placed and sized with them all. A missing one's
-- slot stays on, so a buff cast in a fight draws over its greyed spot.
local function Spot(bar, i)
    if ns.Bars:Arranging() then return true end
    -- A hand with no weapon in it, shown only while missing: it isn't.
    if bar.bare and bar.bare[i] and F:Hides(bar, i) then return false end
    -- A weapon enchant on a packed bar shows as the packed icons do: while it's on.
    if bar.imbues[i] and F:Packed(bar.data) and not F:Hides(bar, i) then return bar.up[i] == true end
    return not (F:Hides(bar, i) and bar.up[i])
end

-- Whether entry i is shown in a fixed slot and spot: every entry unless
-- packed; on a packed bar, the ones ticked Only when missing and the weapon
-- enchants (the rest are the game's packed icons).
local function Own(bar, i, packed)
    return not packed or bar.only[i] == true or bar.imbues[i] ~= nil
end

-- Show every copy on a bar with fixed spots (Squirt's ask, 22 Dec 2026: the
-- greyed buffs kept, Crusader's two Holy Strengths shown too). The entry
-- keeps its spot and gets a spare one beside it, empty, which its second
-- copy fills: the two icons are a group of the entry's own container
-- (CopyContainer, F:Apply) held by its spot. Not on a spot shown only while
-- it's missing, nor a weapon enchant's own.
local function Copies(bar, i)
    return not F:Packed(bar.data) and bar.every ~= nil and bar.every[i] == true and not F:Hides(bar, i)
        and not bar.imbues[i]
end

-- The spare spot beside entry i: the addon's own empty frame, as big as the
-- entry's spot, placed with the rest (F:Spots). Nil when it has none.
local function Spare(bar, i, shown)
    bar.spares = bar.spares or {}
    local spare = bar.spares[i]
    if not (shown and Copies(bar, i)) then
        if spare then spare:Hide() end
        return nil
    end
    if not spare then
        spare = CreateFrame("Frame", nil, bar)
        spare:EnableMouse(false)
        bar.spares[i] = spare
    end
    local holder = bar.holders[i]
    spare:SetSize(holder:GetWidth(), holder:GetHeight())
    spare.ownSize = holder.ownSize
    spare:Show()
    return spare
end

-- A packed bar's spots (Only when missing) in one row, side by side: from
-- the edge it grows from, or centred as if alone, and the game's packed
-- icons just past them (bar.leadPoint, bar.leadX: the container's point and
-- how far along from the bar's, F:Apply). With none, the icons sit as
-- before: centred, or from that edge.
local function Lead(bar, spots)
    local data = bar.data
    local side = data.grow == "left" and "RIGHT" or data.grow == "right" and "LEFT" or "CENTER"
    local n = #spots
    bar.leadPoint, bar.leadX = side, 0
    if n == 0 then return end
    local size, spacing = ns.IconSize(data), data.spacing
    local step = size + spacing
    local slots = bar.count > 0 and bar.count or 3
    local width = slots * size + (slots - 1) * spacing
    local corner = data.wrap == "up" and "BOTTOMLEFT" or "TOPLEFT"
    local from
    if data.grow == "left" then
        from = width - n * step + spacing
        bar.leadPoint, bar.leadX = "RIGHT", -n * step
    elseif data.grow == "right" then
        from = 0
        bar.leadPoint, bar.leadX = "LEFT", n * step
    else
        -- With a weapon enchant, the packed icons up beside it count, so the
        -- whole row is centred (F:Check reads them; in a fight the row stays
        -- where it was and a buff gained then adds to the right, until it ends).
        local others = 0
        if F:HasEnchants(bar) then
            for i = 1, bar.count do
                if not Own(bar, i, true) and bar.up[i] then others = others + 1 end
            end
        end
        from = (width - ((n + others) * step - spacing)) / 2
        bar.leadPoint, bar.leadX = "LEFT", from + n * step
    end
    -- Growing left, the first one on the right, as fixed spots go.
    for k, holder in ipairs(spots) do
        local at = data.grow == "left" and (n - k) or (k - 1)
        holder:ClearAllPoints()
        holder:SetPoint(corner, bar, corner, from + at * step, 0)
    end
end

-- Shows the fixed spots that show and hides the rest (on a packed bar, all
-- but those ticked Only when missing), and lists those shown in your order
-- (bar.spots) for the bar to place side by side. Out of combat only, as
-- they carry the slots.
function F:Spots(bar)
    local packed, spots = self:Packed(bar.data), {}
    -- Swapping with your form (F:Follows): the form's spots, in its order;
    -- every other form's goes out of sight, its slot (anchored to it, as
    -- the times over the cooldown icons are, IconAuras.lua) with it. The
    -- addon's own frames only, so in a fight too (F:ShowForm).
    local shown = bar.formSpots and bar.formSpots[bar.formShown]
    if shown then
        local on = {}
        for _, i in ipairs(shown) do
            on[i] = true
            spots[#spots + 1] = bar.holders[i]
        end
        for i = 1, bar.count do
            local holder = bar.holders[i]
            holder:SetShown(on[i] == true)
            if not on[i] then
                holder:ClearAllPoints()
                holder:SetPoint("CENTER", UIParent, "BOTTOMLEFT", -10000, -10000)
            end
        end
        bar.spots, bar.leadPoint, bar.leadX = spots, nil, 0
        return spots
    end
    for i = 1, ns.BUFF_SLOTS do
        local holder = bar.holders[i]
        local shown = i <= bar.count and Own(bar, i, packed) and Spot(bar, i)
        if i <= bar.count then holder:SetShown(shown) end
        if shown then spots[#spots + 1] = holder end
        -- Show every copy on fixed spots: its spare spot right after it.
        local spare = Spare(bar, i, shown)
        if spare then spots[#spots + 1] = spare end
    end
    bar.spots = spots
    if packed then
        Lead(bar, spots)
    else
        bar.leadPoint, bar.leadX = nil, 0
    end
    return spots
end

-- Swap with my form on a Debuffs bar with fixed spots, in a fight: the
-- spots of the form now showing (ns.ShownForm) in sight and placed in the
-- bar's rows, the rest out of sight, each slot following its spot. Nothing
-- is told to the game's container, and the bar keeps its size and place
-- (it has room for the most any form shows). True when done; false for a
-- packed bar, a form not set up before the fight, or one with an entry
-- that had no slot left: the bar is laid out again once the fight is over.
function F:ShowForm(bar)
    if not (bar and bar.formSpots) then return false end
    local form = ns.ShownForm(bar.key)
    if not bar.formSpots[form] or bar.formCrowded[form] then return false end
    bar.formShown = form
    local spots = self:Spots(bar)
    ns.Bars:Arrange(bar, spots, #spots, bar.data, bar.room)
    return true
end

-- Glow when missing (a player's idea: a Seal that fell off): the glow picked
-- on the Look page on a buff's greyed spot, kept inside it (clipped) and
-- under the game's icon. The addon can't tell in a fight whether the buff is
-- up, and needn't: while it's on you the game's icon covers the glow. Made
-- the first time it's wanted. (size across, high tall: Icon height.)
-- Glow when ready (a CurseForge player's idea, 22 Dec 2026: Devouring Plague
-- resisted glowed for its whole cooldown): the missing glow sits in a gate
-- that shows only while the spell is off cooldown. The game's answer (secret
-- in a fight) goes to the gate's visibility as it is, never tested here; a
-- hidden cooldown timer asks again the moment the cooldown ends.
local readyHosts = {} -- (the gated glows: Glow when ready)

local function KnownID(ids)
    if not ids then return nil end
    local best
    for _, id in ipairs(ids) do
        if IsPlayerSpell and IsPlayerSpell(id) and (not best or id > best) then best = id end
    end
    return best
end

local function ReadyGate(host)
    local gate = host.top
    local id = host.readyID
    if not id then return gate:SetAlpha(1) end
    local duration = C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(id, true)
    if not duration then return gate:SetAlpha(1) end
    host.timer:SetCooldownFromDurationObject(duration)
    if gate.SetAlphaFromBoolean then
        gate:SetAlphaFromBoolean(ns.OnCooldown(id, duration), 0, 1)
    else
        gate:SetAlpha(1)
    end
end

local function MissingGlow(holder, on, size, high, readyIDs)
    local host = holder.glowHost
    if not on then
        if host then
            ns.SetGlow(host, false)
            host.readyID, readyHosts[host] = nil, nil
        end
        return
    end
    if not host then
        host = CreateFrame("Frame", nil, holder)
        host:SetPoint("CENTER")
        host:SetClipsChildren(true)
        local gate = CreateFrame("Frame", nil, host)
        gate:SetAllPoints(host)
        local timer = CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
        timer:SetAllPoints(holder)
        timer:SetDrawSwipe(false)
        timer:SetDrawEdge(false)
        timer:SetDrawBling(false)
        timer:SetHideCountdownNumbers(true)
        timer:SetScript("OnCooldownDone", function() ReadyGate(host) end)
        host.top, host.glows, host.timer = gate, {}, timer
        holder.glowHost = host
    end
    host:SetSize(size, high or size)
    host.readyID = KnownID(readyIDs)
    readyHosts[host] = host.readyID and true or nil
    -- (Asked again as cooldowns start: the listener made the first time one is gated.)
    if host.readyID and not readyHosts.listener then
        local listener = CreateFrame("Frame")
        listener:RegisterEvent("SPELL_UPDATE_COOLDOWN")
        listener:SetScript("OnEvent", function()
            for gated in pairs(readyHosts) do
                if type(gated) == "table" and gated ~= listener and gated.readyID then ReadyGate(gated) end
            end
        end)
        readyHosts.listener = listener
    end
    ns.UseGlow(host)
    ns.SetGlow(host, true)
    ReadyGate(host)
end



-- Show cooldowns while missing (a player's idea, 31 Dec 2026: one rotation
-- bar for a bear, Primal Bite between Faerie Fire and Lacerate): on a Debuffs
-- bar with missing debuffs greyed, each greyed spot shows its spell's
-- cooldown. While the debuff is up the game's icon covers the spot and
-- shows its time instead; a spell with no debuff is always missing, so its
-- spot shows only its cooldown. The game's answer goes to the sweep as it
-- is (secret in a fight, never read here). Made the first time it's wanted.
local cooldownSpots = {} -- (the spots showing one, asked again as cooldowns change)

local function SpotCooldown(holder)
    local timer, id = holder.spotTimer, holder.spotID
    if not (timer and id) then return end
    local duration = C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(id, true)
    if duration then timer:SetCooldownFromDurationObject(duration) else timer:Clear() end
end

local function MissingCooldown(holder, ids, showTimer, face, look)
    local id = KnownID(ids)
    local timer = holder.spotTimer
    if not id then
        holder.spotID, cooldownSpots[holder] = nil, nil
        if timer then timer:Clear() end
        return
    end
    if not timer then
        timer = CreateFrame("Cooldown", nil, holder, "CooldownFrameTemplate")
        timer:SetAllPoints(holder.icon)
        timer:SetDrawBling(false)
        holder.spotTimer = timer
        if not cooldownSpots.listener then
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("SPELL_UPDATE_COOLDOWN")
            listener:SetScript("OnEvent", function()
                for spot in pairs(cooldownSpots) do
                    if spot ~= listener then SpotCooldown(spot) end
                end
            end)
            cooldownSpots.listener = listener
        end
    end
    Style:CooldownLook(timer)
    timer:SetHideCountdownNumbers(not showTimer)
    timer:SetCountdownFont(Style:Countdown(face, look))
    -- Its numbers in the colour picked beside the tick (default: the
    -- countdown colour, as the font above already has it).
    local key = ns.ColourKey("missingCooldownColour")
    local colour = key ~= "default" and (ns.HexColour(key) or ns.COUNT_COLOURS[key]) or nil
    local get = timer.GetCountdownFontString
    local numbers = type(get) == "function" and get(timer) or nil
    if numbers and colour then numbers:SetTextColor(colour[1], colour[2], colour[3]) end
    holder.spotID, cooldownSpots[holder] = id, true
    SpotCooldown(holder)
end

-- Places the holders for the bar's entries and works out each one's spell
-- IDs; joined entries count as one, with every linked spell's IDs.
function F:Layout(bar, data)
    local size, spacing = ns.IconSize(data), data.spacing
    local count, packed = 0, self:Packed(data)
    local picks, glows = ns.MissingPicks(bar.key), ns.GlowMissing(bar.key)
    -- Glow when ready (a Debuffs bar's): its glow waits for the spell's cooldown.
    local readies = ns.BAR_KIND[bar.key] == "debuff" and ns.GlowReady(bar.key) or {}
    local counts = ns.BAR_KIND[bar.key] == "debuff" and ns.CountTicks(bar.key) or {}
    -- Only when missing: the Buffs bar's, and not with Only show missing.
    local flags = self:Flagged(bar.key, data) and ns.OnlyWhenMissing(bar.key) or {}
    local warns, dims, times = ns.WarnAt(bar.key), ns.DimUntilWarn(bar.key), ns.TimeColours(bar.key)
    -- Glow while active: a Buffs or Debuffs bar's own.
    local actives = ns.AURA_BARS[bar.key] and ns.GlowActive(bar.key) or {}
    -- A packed bar's slots sit in its container, scaled with the packed
    -- icons, so their numbers are sized as those icons' are (Icon height:
    -- as tall as those, fitHigh).
    local fit = packed and BASE or size
    local fitHigh = ns.IconHeight(data, BASE)
    local weapons = ns.BAR_KIND[bar.key] == "buff"
    -- Glow my action bars: a Buffs bar's own (F:CastGlows).
    local casts = weapons and ns.CastGlows(bar.key) or {}
    -- Others only, on a hand entry: every named weapon enchant on the bar,
    -- which that entry leaves to its own (one table, filled as the bar is read),
    -- and your class's own enchants, on the bar or not (OWN_ENCHANTS).
    local others = weapons and ns.HandOthers(bar.key) or {}
    local namedOnBar = setmetatable({}, { __index = OWN_ENCHANTS })
    -- Swapping with your form, with fixed spots (F:Follows): every form's
    -- entries, each joined group once (the form showing first, so it always
    -- has room), and each one's slot noted by its names (slotOf); one with
    -- no room left is noted too (crowded). Else the list showing.
    local units, forms, slotOf, crowded = ns.Bars:Units(bar.key), nil, {}, {}
    if self:Follows(bar.key, data) then units, forms = ns.Bars:FormUnits(bar.key) end
    -- Hide with my pet and Only in instances: the buffs ticked to be left
    -- off now, as another character's are (the rest of an icon joined to
    -- one still shows), and why, so the bar is laid out again as that changes.
    local away
    away, bar.awayState = self:Away(bar.key)
    for _, group in ipairs(units) do
        local ids, entry, picked, glow, yours, only = {}, nil, nil, false, {}, false
        local active = false -- (any of yours in it ticked Glow while active)
        local dim = false -- (any of yours in it ticked Dim until Warn at)
        local cast -- (the first of yours with a spell to glow on your action bars)
        -- A trinket's entry (Spells.lua): its spot stays with no buff to
        -- watch (no trinket there, or one whose use buffs no one), missing.
        local trinket = nil
        local readyIDs -- (Glow when ready: the ticked spell's IDs, MissingGlow)
        -- Weapon enchants: every one of yours in it is one (joined with a
        -- buff, it's the buff's as before: nothing tells them apart in a fight).
        -- A hand entry is any enchant on its hand (enchants.hands).
        local enchants, allEnchants, named = {}, weapons, false
        for _, name in ipairs(group) do
            local found = ns.Spells:Find(name)
            if found and found.ids and ns.Spells:ForMe(name, bar.key) and not away[name] then
                entry = entry or found
                if picks[name] and not picked then picked = found end -- the first picked, as B:Picked
                glow = glow or glows[name] == true
                if glows[name] == true and readies[name] == true then readyIDs = found.ids end
                only = only or flags[name] == true
                active = active or actives[name] == true
                dim = dim or dims[name] == true
                cast = cast or casts[name]
                yours[#yours + 1] = name
                for _, id in ipairs(found.ids) do ids[id] = true end
                if found.trinket then trinket = trinket or found.worn or {} end
                local list = ENCHANTS[found.name]
                if found.hand and weapons then
                    enchants.hands = enchants.hands or {}
                    enchants.hands[found.hand] = true
                    if others[name] then enchants.skip = namedOnBar end
                elseif found.stacks and weapons then
                    enchants.stacks = true -- (Arcane Blast's stacks: counted, F:StackCast)
                elseif list then
                    named = true
                    enchants.joined = enchants.joined or {}
                    for _, id in ipairs(list) do
                        enchants[id], namedOnBar[id] = true, true
                        -- (Which of yours puts it on: a joined icon shows that one.)
                        enchants.joined[id] = enchants.joined[id] or found
                    end
                else
                    allEnchants = false
                end
            end
        end
        -- (Hands alone: one with no weapon in it has nothing missing.)
        if enchants.hands and not named then enchants.handsOnly = true end
        -- Its tick count: the counted debuffs' pace, and for a joined icon
        -- with others at another pace, the lengths it shows on (B:IconTicks).
        local pace, shows = ns.Bars:IconTicks(yours, counts)
        -- A joined icon shows its picked entry (on the bar's page), faded,
        -- while none is up; else its first of yours.
        entry = picked or entry
        -- (A hand entry has no spells of its own: its hand is what it watches.)
        local wanted = entry and (next(ids) or enchants.hands or trinket)
        if wanted and count >= ns.BUFF_SLOTS then crowded[table.concat(group, "+")] = true end
        if wanted and count < ns.BUFF_SLOTS then
            count = count + 1
            slotOf[table.concat(group, "+")] = count
            local holder = bar.holders[count]
            -- Its own size (settings per spell; a joined icon: the first of
            -- yours with one), on a bar whose spots are fixed: a packed bar's
            -- icons are the game's, all one size (its spots too: F:Spots).
            local own, sized = size, packed
            for _, name in ipairs(yours) do
                if not sized and ns.OwnSize(bar.key, name) then own, sized = ns.IconSizeFor(bar.key, name, size), true end
            end
            -- That wide and the bar's Icon height of it tall, its art cropped to fit.
            local ownHigh = ns.IconHeight(data, own)
            holder:SetSize(own, ownHigh)
            Style:Shape(holder.shape, own, nil, ownHigh / own)
            holder.ownSize = own ~= size and own or nil
            -- Its countdown in its entry's own look (settings per spell; a
            -- joined icon: the first of yours with one).
            local look = ns.SpellLookFor(yours)
            local fits = packed and fit or own
            holder.size, holder.high, holder.showTimer, holder.look = fits, packed and fitHigh or ownHigh, data.showTimer, look
            bar.looks[count] = look
            -- (Every set on the spot, so the other is ready too: SlotLook.)
            for _, parts in ipairs(holder.slots or {}) do Fit(parts, fits, data.showTimer, look, holder.high) end
            -- (What a hand entry shows while nothing is on it: F:PaintEnchants.)
            local text = #group > 1 and (entry.name .. " +" .. (#group - 1)) or entry.name
            holder.icon:SetTexture(entry.icon)
            holder.icon:SetDesaturated(not self:InColour(data)) -- (a weapon enchant's: F:PaintEnchants)
            holder.label:SetWidth(own + spacing)
            holder.label:SetText(text)
            holder.restIcon, holder.restName, holder.whichIcon, holder.whichName = entry.icon, text, entry.icon, text
            -- (A packed bar offers no names: its icons have no spot for one.)
            holder.label:SetShown(data.showNames and not packed)
            MissingGlow(holder, glow, own, ownHigh, readyIDs)
            MissingCooldown(holder, data.missingCooldown and data.showMissing and not packed and entry.ids or nil, data.showTimer,
                math.min(own, ownHigh), look)
            bar.slotIDs[count] = ids
            bar.names[count] = table.concat(group, "+")
            bar.tickPaces[count], bar.tickShows[count] = pace, shows
            bar.only[count] = only or nil
            -- Show every copy: any of the icon's entries ticked (F:Apply).
            local every = false
            for _, member in ipairs(group) do
                if ns.Ticked("everyCopy", bar.key, member) then every = true end
            end
            bar.every = bar.every or {}
            bar.every[count] = every or nil
            bar.imbues[count] = allEnchants and next(enchants) and enchants or nil
            bar.bare[count] = nil -- (read below: F:Check)
            bar.trinkets[count] = trinket -- (its slot as read, for /ccm debug)
            -- Glow while active: not on an icon shown only while it's missing
            -- (none while it's up), nor a weapon enchant's own spot.
            bar.actives[count] = active and not (only or self:OnlyMissing(data) or bar.imbues[count]) or nil
            -- Glow my action bars: the same way.
            bar.castGlows[count] = cast and not (only or self:OnlyMissing(data) or bar.imbues[count]) and cast or nil
            -- Warn at: the first of yours with one, unless it shows only
            -- while it's missing (it has no icon while it's up).
            -- And Colour by time left the same way: the first of yours with
            -- it (its own Warn at still wins: Style.lua S:TimerText).
            local warn, colours
            for _, name in ipairs(yours) do
                warn = warn or warns[name]
                colours = colours or times[name]
            end
            bar.warns[count] = not (only or self:OnlyMissing(data)) and warn or nil
            bar.times[count] = not (only or self:OnlyMissing(data)) and colours or nil
            -- Dim until Warn at: the icon art to dim it with (its entry's),
            -- while it warns; not on a weapon enchant's own spot (no aura's).
            bar.dims[count] = dim and bar.warns[count] and not bar.imbues[count] and entry.icon or nil
        end
    end
    for i = count + 1, ns.BUFF_SLOTS do
        bar.holders[i]:Hide()
        MissingGlow(bar.holders[i], false)
        MissingCooldown(bar.holders[i], nil)
        bar.slotIDs[i], bar.names[i], bar.tickPaces[i], bar.tickShows[i], bar.only[i] = nil, nil, nil, nil, nil
        if bar.every then bar.every[i] = nil end
        bar.looks[i], bar.holders[i].look, bar.warns[i], bar.holders[i].ownSize = nil, nil, nil, nil
        bar.imbues[i], bar.bare[i], bar.actives[i], bar.dims[i], bar.trinkets[i] = nil, nil, nil, nil, nil
        bar.times[i], bar.castGlows[i] = nil, nil
    end
    for _, parts in ipairs(bar.groupParts) do
        -- (Turned away in a battleground: that packed icon is left as it is, as in Fit.)
        if pcall(parts.cooldown.SetHideCountdownNumbers, parts.cooldown, not data.showTimer) and parts.index then
            GroupFont(parts, bar.looks[parts.index], math.min(BASE, parts.high or BASE))
        end
    end
    bar.count = count
    -- Swapping with your form: each form's spots in its order (by its list,
    -- 0 for Normal), whether any of its entries had no room left (crowded:
    -- in a fight it waits for the end then, F:ShowForm), and the most spots
    -- any form shows, which the bar keeps room for (Bars.lua LayoutAuras).
    -- And the form whose spots show now (else Normal's, 0).
    bar.formSpots, bar.formCrowded, bar.room = nil, nil, count
    if forms then
        bar.formSpots, bar.formCrowded, bar.room = {}, {}, 0
        for form, names in pairs(forms) do
            local spots = {}
            for _, name in ipairs(names) do
                if slotOf[name] then spots[#spots + 1] = slotOf[name] elseif crowded[name] then bar.formCrowded[form] = true end
            end
            bar.formSpots[form], bar.room = spots, math.max(bar.room, #spots)
        end
    end
    bar.formShown = ns.ShownForm(bar.key)
    -- Which are on you, then the spots that show. (Packed icons line up
    -- from the bar's centre, or from the edge the bar grows away from, past
    -- any spots: F:Apply. Fixed spots are placed in rows by the bar.)
    if self:HasEnchants(bar) then self:ReadEnchants() end
    self:Check(bar)
    self:Spots(bar)
    self:Apply(bar)
    self:UpdateTarget(bar)
    self:LowTime(bar)
    self:PaintEnchants(bar)
    self:CastGlows(bar)
end

local function Signature(ids)
    if not ids then return "" end
    local keys = {}
    for id in pairs(ids) do keys[#keys + 1] = id end
    table.sort(keys)
    return table.concat(keys, ",")
end

-- Debuffs you put on yourself (Weakened Soul from your own shield, Recently
-- Bandaged), when ticked, on the Buffs bar, the Debuffs bar or both. The game
-- won't let an addon pick out a debuff on you by spell ID, only by who cast
-- it, so this is one group for all of yours. Packed only: fixed spots belong
-- to entries. Up to four, well under the ten Blizzard makes for a group.
-- * The Buffs bar's container watches you, so the group goes in it, after
--   your buffs (before them when the bar grows left).
-- * The Debuffs bar's watches your target, and a container watches one unit,
--   so that bar gets a second container of its own for them, watching you
--   (SelfContainer). The game sizes a container itself and nothing may hang
--   off one, so it's anchored to the bar: just past the bar's end the way it
--   grows, or in the bar's own spot while the bar has no entries (SelfSpot).
local SELF_MAX = 4
function F:SelfOn(bar)
    return bar ~= nil and ns.AURA_BARS[bar.key] ~= nil and bar.data ~= nil and bar.data.selfDebuffs == true
        and self:Packed(bar.data)
end

-- The Debuffs bar's container for your debuffs on you, made the first time
-- they're ticked with your bars on, as the Buffs bar's group is: never in a
-- fight (F:Apply waits for it to end), on a bar already holding its own
-- container (F:Create), so the bar is never shown or hidden after and the
-- container is made in sight. Made once; if the game turns it down, that's
-- said once and not tried again.
local function SelfContainer(bar)
    if bar.selfContainer or bar.selfFailed then return bar.selfContainer end
    ns.Bars:Hold(bar)
    local ok, err = pcall(function()
        local container = CreateFrame("AuraContainer", nil, bar, "CustomAuraContainerTemplate")
        container:SetPoint("CENTER", bar, "CENTER")
        container:SetSize(BASE, BASE)
        container:EnableMouse(false)
        container:SetFrameLevel(bar:GetFrameLevel() + 5)
        container:SetEditModePreviewEnabled(false)
        container:SetUnit("player")
        bar.selfContainer = container
    end)
    if not ok then
        bar.selfFailed = true
        if not F.lastError then
            F.lastError = tostring(err)
            print("|cffffd100" .. ns.TITLE .. ":|r your debuffs on you on the " .. ns.BAR_NAMES[bar.key]
                .. " bar couldn't start. Please report this: " .. F.lastError)
        end
    end
    return bar.selfContainer
end

-- Where that container sits on the bar: its point, the bar's point, and how
-- far out (in the container's own size, as it's scaled with the icons). Past
-- the end the bar grows to, the bar's spacing from it: the right end, or the
-- left when it grows left. With no entries, where they'd start instead.
local function SelfSpot(bar, spacing)
    local grow = bar.data.grow
    if bar.count == 0 then
        local side = grow == "left" and "RIGHT" or grow == "right" and "LEFT" or "CENTER"
        return side, side, 0
    end
    if grow == "left" then return "RIGHT", "LEFT", -spacing end
    return "LEFT", "RIGHT", spacing
end

-- (tall: the icons' height in the signature, F:Apply's GroupHeight.)
function F:ApplySelf(bar, packed, spacing, scale, tall)
    -- (The bar's own container watches you, or your pet on a Pet Buffs bar,
    -- where your debuffs on you never go: that container isn't yours.)
    local unit = ns.AuraUnit(bar.key)
    local own = ns.BAR_KIND[bar.key] ~= "debuff"
    local on = packed and bar.data.selfDebuffs == true and unit ~= "pet"
    -- After the last entry, or before the first when the bar grows left (on
    -- the Debuffs bar the group is alone in its container, so it's moot).
    -- (In rows filled from the right by the game, after them: F:Flow.)
    local layout = { layoutIndex = bar.data.grow == "left" and not bar.flowLeft and 0 or ns.BUFF_SLOTS + 1, groupSpacing = spacing }
    local signature, point, to, x = "", nil, nil, nil
    if on then
        signature = layout.layoutIndex .. "|" .. spacing .. (tall or "")
        if not own then
            point, to, x = SelfSpot(bar, spacing)
            signature = signature .. "|" .. point .. "|" .. to .. "|" .. x .. "|" .. scale
        end
    end
    if bar.appliedSelf == signature then return end
    -- On the Debuffs bar, nothing is made until they're first wanted.
    local container
    if own then
        container = bar.container
    elseif on or bar.selfGroup then
        container = SelfContainer(bar)
    end
    if not container then return end
    bar.appliedSelf = signature
    if point then
        container:ClearAllPoints()
        container:SetPoint(point, bar, to, x, 0)
        container:SetScale(scale)
    end
    if on and not bar.selfGroup then
        AddGroup(container, "self", "HARMFUL|PLAYER", { initializeFrame = F.Guard(GroupLook(bar)), maxFrameCount = SELF_MAX,
            candidateFilters = { isFromPlayerOrPlayerPet = true }, layout = layout })
        bar.selfGroup = true
    elseif bar.selfGroup then
        if on then container:SetAuraGroupLayout("self", layout) end
        container:SetAuraGroupEnabled("self", on)
    end
end

-- Light up for anyone's debuffs ------------------------------------------------------
-- (A player's idea, 23 Nov 2026.) A Debuffs bar shows the debuffs you cast:
-- its slots and groups watch "HARMFUL|PLAYER", which the game fixes as each
-- is added, and only what they watch for can be changed after
-- (SetAuraSlotCandidateFilters). So with the tick on the bar uses a second
-- set of its own, watching "HARMFUL" with no "PLAYER" in it: the same 16
-- spots ("ab1".."ab16" beside "b1".."b16"), the same edge slots for Warn at
-- ("aw1"..), and the same packed groups ("ag1"..). One set is switched on
-- and the other right off, so an aura never lights two icons.
--
-- The set is made the first time the tick is on, as the Debuffs bar's
-- container for your debuffs on you is (SelfContainer) and as a cooldown
-- bar's glow slots are (IconAuras.lua): out of a fight (F:Apply waits for
-- it to end), on a bar already holding its container, so the bar is never
-- shown or hidden for it, and each icon's look given as its slot is added
-- and never after. Made once; if the game turns a set down, that's said
-- once (/ccm debug) and not tried again: with no second set the tick leaves
-- the bar as it was, and with no second edge set Warn at's ring is the one
-- thing missing while it's on (the countdown still turns red).
local function AnySlots(bar)
    if bar.anySlots ~= nil then return bar.anySlots end
    local aura = ns.AURA_BARS[bar.key]
    if not (bar.container and aura and aura.open) then return false end
    local ok, err = pcall(function()
        for i = 1, ns.BUFF_SLOTS do
            F.Add(bar.container, "AddAuraSlot", "ab" .. i, aura.open,
                { initializeFrame = F.Guard(SlotLook(bar.holders[i], bar.key, true)) })
            bar.container:SetAuraSlotEnabled("ab" .. i, false)
        end
    end)
    bar.anySlots = ok
    if not ok then
        -- Half made: every slot of it that the game did make goes off, so
        -- none is left watching every debuff on your target.
        for i = 1, ns.BUFF_SLOTS do pcall(bar.container.SetAuraSlotEnabled, bar.container, "ab" .. i, false) end
        if not F.lastError then
            F.lastError = tostring(err)
            print("|cffffd100" .. ns.TITLE .. ":|r anyone's debuffs on the " .. ns.BAR_NAMES[bar.key]
                .. " bar couldn't start. Please report this: " .. F.lastError)
        end
        return false
    end
    -- Its edge slots with them, where the bar has edge slots at all.
    if bar.marks and CanMark() then
        -- Why the game turned them down goes in F.markError with the rest,
        -- for a player's bug report (/ccm debug), as the first set's does.
        local madeMarks, whyMarks = pcall(function()
            for i = 1, ns.BUFF_SLOTS do
                F.Add(bar.container, "AddAuraSlot", "aw" .. i, aura.open,
                    { initializeFrame = F.Guard(MarkLook(bar.holders[i], true)) })
                bar.container:SetAuraSlotEnabled("aw" .. i, false)
            end
        end)
        bar.anyMarks = madeMarks
        if not madeMarks then
            for i = 1, ns.BUFF_SLOTS do pcall(bar.container.SetAuraSlotEnabled, bar.container, "aw" .. i, false) end
            if not F.markError then F.markError = "anyone's debuffs: " .. tostring(whyMarks) end
        end
    end
    return true
end

-- Which set of pieces the bar's spots use now: the anyone's one while the
-- tick is on and it was made, else the one it always had. The counts
-- (F:Ticks), Warn at (F:Warns) and Glow while active (F:Actives) go on the
-- set in use; the looks go on both (SlotLook). Only ever the set in use: a
-- piece the game never made leaves its spot with none (nil), so nothing is
-- drawn on the set that's switched off.
local function Live(bar, any)
    for _, holder in ipairs(bar.holders) do
        if any then
            holder.slot, holder.mark = holder.anySlot, holder.anyMark
        else
            holder.slot, holder.mark = holder.mineSlot, holder.mineMark
        end
    end
end

-- The tick just ticked or unticked: every slot and group of the set the bar
-- no longer uses goes right off, and what it has sent so far is let go, so
-- the set now in use is sent afresh below. True when it changed.
local function SwapSets(bar, any)
    if (bar.anyNow == true) == any then return false end -- (never used yet: as off, so nothing is sent again)
    bar.anyNow = any
    local gone = any and "" or "a" -- (the set in use until now; its slots are there)
    for i = 1, ns.BUFF_SLOTS do
        if (bar.applied[i] or "") ~= "" then bar.container:SetAuraSlotEnabled(gone .. "b" .. i, false) end
        if (bar.appliedWarns[i] or "") ~= "" then bar.container:SetAuraSlotEnabled(gone .. "w" .. i, false) end
        bar.applied[i], bar.appliedWarns[i] = nil, nil
    end
    for i = 1, math.max(bar.groups, bar.anyGroups or 0) do
        if (bar.appliedGroups[i] or "") ~= "" and i <= (any and bar.groups or bar.anyGroups or 0) then
            bar.container:SetAuraGroupEnabled(gone .. "g" .. i, false)
        end
        bar.appliedGroups[i] = nil
    end
    return true
end

-- Tells the secure container which entries go where. Never in combat; a change
-- made then waits for the fight to end. Only what changed is sent.
-- Icon height on a packed bar: its icons, the game's, are BASE across and
-- high tall in their container, then scaled with it. Made at that height
-- (GroupLook); a new one sizes each icon made so far again, its art cropped
-- and its numbers fitted, out of a fight only (F:Apply), and the game lays
-- them out again (their layout sent again, with the height in its
-- signature). An icon the game won't size stays as it was. The height as
-- it goes in a signature: nothing while square, as before.
local function GroupHeight(bar, high)
    if bar.groupHigh ~= high then
        bar.groupHigh = high
        for _, parts in ipairs(bar.groupParts) do
            if parts.high ~= high and parts.button and pcall(parts.button.SetSize, parts.button, BASE, high) then
                local look = parts.index and bar.looks[parts.index] or nil
                parts.high = high
                Fit(parts, BASE, bar.data.showTimer, look, high)
                parts.lookKey = Style:LookKey(look) .. "|" .. math.min(BASE, high)
            end
        end
    end
    return high ~= BASE and ("|" .. high) or ""
end

-- A packed bar's rows: how many icons go across and how many rows, by its
-- Icons per row and its entries (at least one across, one row).
function F:Rows(data, count)
    local across = math.max(1, math.min(tonumber(data.perRow) or count, count))
    return across, math.max(1, math.ceil(count / across))
end

-- Packed icons in rows. The game's container lays its groups out itself, in
-- a fight too; with fewer per row than entries it's told to wrap at a line
-- as wide as that many icons (in its own size: spacing is), rows going down
-- or up as the bar's do, filled from the right edge when the bar grows left
-- (bar.flowLeft: the groups then go in their own order). Sent only as it
-- changes, out of a fight (F:Apply); a bar in one row is never told
-- anything, so it's laid out as before. If the game turns it down, the bar
-- stays one row. Returns whether the icons are in rows.
function F:Flow(bar, data, packed, spacing)
    local across, rows = self:Rows(data, bar.count or 0)
    local wrapping = packed and rows > 1
    local left, up = wrapping and data.grow == "left", wrapping and data.wrap == "up"
    local width = wrapping and (across * BASE + (across - 1) * spacing + .01) or nil
    local signature = tostring(width) .. "|" .. tostring(left) .. "|" .. tostring(up)
    local container = bar.container
    if bar.appliedFlow ~= signature and (wrapping or bar.appliedFlow ~= nil)
        and type(container.SetFlowLayoutMaximumLineSize) == "function" then
        bar.appliedFlow = signature
        local ok = pcall(function()
            container:SetFlowLayoutMaximumLineSize(width)
            container:SetFlowLayoutAnchorPoint((up and "BOTTOM" or "TOP") .. (left and "RIGHT" or "LEFT"))
            container:SetFlowLayoutGrowthDirection(left and -1 or 1, up and 1 or -1)
        end)
        bar.flowOn = ok and wrapping
    end
    bar.flowLeft = bar.flowOn and left or false
    return bar.flowOn == true and wrapping
end

-- Show every copy on fixed spots (Copies): entry i's own small container
-- watching what the bar watches, one group of two icons in it, held by the
-- entry's spot and growing into its spare one. A slot shows one aura only,
-- and two slots on the same spell would both show a lone copy, so it's a
-- group. Made the first time it's wanted, out of a fight (F:Apply), on a
-- bar already holding its container (as SelfContainer). If the game turns
-- one down, none are tried again and those entries keep their one-icon slot.
local function CopyContainer(bar, i)
    bar.copies = bar.copies or {}
    if bar.copies[i] or bar.copyFailed then return bar.copies[i] end
    ns.Bars:Hold(bar)
    local ok, err = pcall(function()
        local container = CreateFrame("AuraContainer", nil, bar, "CustomAuraContainerTemplate")
        container:SetPoint("TOPLEFT", bar.holders[i], "TOPLEFT")
        container:SetSize(BASE, BASE)
        container:EnableMouse(false)
        container:SetFrameLevel(bar:GetFrameLevel() + 5)
        container:SetEditModePreviewEnabled(false)
        container:SetUnit(bar.watching or ns.AURA_BARS[bar.key].unit)
        AddGroup(container, "c", ns.AURA_BARS[bar.key].filter, { initializeFrame = F.Guard(GroupLook(bar, i)),
            maxFrameCount = 2, candidateFilters = Filters(bar, bar.slotIDs[i] or {}, false), layout = { layoutIndex = 1 } })
        container:SetAuraGroupEnabled("c", false)
        bar.copies[i] = container
    end)
    if not ok then
        bar.copyFailed = true
        if not F.lastError then F.lastError = tostring(err) end
    end
    return bar.copies[i]
end

-- Each copy container on its entry's spot, sized as that spot is (the
-- group's icons are BASE across, so the container is scaled), filling
-- toward the spare spot: right, or left when the bar grows left. Sent only
-- as it changes, out of a fight.
local function ApplyCopies(bar, wanted, tall)
    bar.appliedCopies = bar.appliedCopies or {}
    local data = bar.data
    for i, container in pairs(bar.copies or {}) do
        local ids = wanted[i] and bar.slotIDs[i] or nil
        local holder = bar.holders[i]
        local corner = data.grow == "left" and "TOPRIGHT" or "TOPLEFT"
        local scale = (holder.ownSize or ns.IconSize(data)) / BASE
        local signature = ids and (Signature(ids) .. "|" .. corner .. "|" .. scale .. "|" .. data.spacing .. tall) or ""
        if bar.appliedCopies[i] ~= signature then
            bar.appliedCopies[i] = signature
            if ids then
                container:ClearAllPoints()
                container:SetPoint(corner, holder, corner)
                container:SetScale(scale)
                pcall(function()
                    container:SetFlowLayoutAnchorPoint(corner)
                    container:SetFlowLayoutGrowthDirection(corner == "TOPRIGHT" and -1 or 1, -1)
                end)
                container:SetAuraGroupCandidateFilters("c", Filters(bar, ids, false))
                container:SetAuraGroupLayout("c", { layoutIndex = 1, elementSpacing = data.spacing / scale })
                container:SetAuraGroupEnabled("c", true)
            else
                container:SetAuraGroupEnabled("c", false)
            end
        end
    end
end

function F:Apply(bar)
    local container = bar.container
    if not container then return end
    if InCombatLockdown() then
        bar.pending = true
        return
    end
    bar.pending = nil
    local data = bar.data
    -- An extra Buffs bar set to watch your pet, or back to you (Pet Buffs),
    -- or a Debuffs bar set to your focus or your target (Watch): its
    -- container follows, out of a fight, and its greyed spots with it.
    local unit = ns.AuraUnit(bar.key)
    if unit and bar.watching ~= unit then
        bar.watching = unit
        pcall(container.SetUnit, container, unit)
        for _, copies in pairs(bar.copies or {}) do pcall(copies.SetUnit, copies, unit) end
        self:UpdateTarget(bar)
    end
    -- (An extra bar you don't have now: everything off, your debuffs on you too.)
    local on = ns.Bars:Enabled() and ns.HasBar(bar.key)
    local packed = self:Packed(data)
    local scale = packed and ns.IconSize(data) / BASE or 1
    local tall = GroupHeight(bar, ns.IconHeight(data, BASE)) -- (Icon height, for the groups' signatures)
    -- Packed icons line up from the bar's centre, or from the edge the bar
    -- grows away from; past the spots of any buffs ticked Only when missing
    -- (F:Spots), the offset in the container's own size, as it's scaled.
    local side = data.grow == "left" and "RIGHT" or data.grow == "right" and "LEFT" or "CENTER"
    local point, x = bar.leadPoint or side, bar.leadX or 0
    -- Icons per row on a packed bar (a player's report, 29 Nov 2026: 1 per
    -- row stayed one row): the game's container wraps its icons at a line
    -- as wide as that many (F:Flow), held by the bar's top, or its bottom
    -- when new rows go up.
    local rows = self:Flow(bar, data, packed, data.spacing / scale)
    if rows then
        local edge = data.wrap == "up" and "BOTTOM" or "TOP"
        point = point == "CENTER" and edge or edge .. point
    end
    local where = x == 0 and point or (point .. "|" .. x .. "|" .. scale)
    if bar.containerSide ~= where then
        bar.containerSide = where
        container:ClearAllPoints()
        if x == 0 then container:SetPoint(point, bar, point) else container:SetPoint(point, bar, point, x / scale, 0) end
    end
    -- Light up for anyone's debuffs: which set of slots and groups the bar
    -- uses, made here the first time it's on (nothing changes for a bar
    -- without it: "a" is the anyone's set's letter, "" its own).
    local any = on and self:Anyone(bar.key, data) and AnySlots(bar) or false
    local letter = any and "a" or ""
    if bar.anySlots then
        SwapSets(bar, any)
        Live(bar, any)
    end
    -- Show every copy on fixed spots: those entries' own containers, made
    -- now if new (CopyContainer); their slots go off while those show them.
    local copied = {}
    for i = 1, ns.BUFF_SLOTS do
        local ids = on and not any and Copies(bar, i) and Spot(bar, i) and bar.slotIDs[i] or nil
        copied[i] = ids and next(ids) ~= nil and CopyContainer(bar, i) ~= nil or nil
    end
    for i = 1, ns.BUFF_SLOTS do
        -- Fixed slots: every entry's, or on a packed bar those ticked Only
        -- when missing.
        local ids = on and Own(bar, i, packed) and not copied[i] and bar.slotIDs[i] or nil
        -- Only show missing or Only when missing: a buff on you has no spot,
        -- and its slot is off. So is a hand entry's: it has no spells.
        if ids and (next(ids) == nil or not Spot(bar, i)) then ids = nil end
        local signature = Signature(ids)
        if bar.applied[i] ~= signature then
            bar.applied[i] = signature
            local key = letter .. "b" .. i
            if ids then
                container:SetAuraSlotCandidateFilters(key, Filters(bar, ids, any))
                container:SetAuraSlotEnabled(key, true)
            else
                container:SetAuraSlotEnabled(key, false)
            end
        end
    end
    -- Warn at: the edge slots, on the same spells as their entry's fixed
    -- spot, for a warned entry with a spot that stays (not on a packed bar,
    -- nor one shown only while it's missing). The set in use has its own
    -- (anyMarks); where the game turned those down there's no ring while
    -- anyone's debuffs is on, as on a game without the rules at all.
    if any and bar.anyMarks or not any and bar.marks then
        for i = 1, ns.BUFF_SLOTS do
            local ids = on and not packed and bar.warns[i] and bar.holders[i].mark and not self:Hides(bar, i)
                and bar.slotIDs[i] or nil
            if ids and next(ids) == nil then ids = nil end
            local signature = Signature(ids)
            if bar.appliedWarns[i] ~= signature then
                bar.appliedWarns[i] = signature
                local key = letter .. "w" .. i
                if ids then
                    container:SetAuraSlotCandidateFilters(key, Filters(bar, ids, any))
                    container:SetAuraSlotEnabled(key, true)
                else
                    container:SetAuraSlotEnabled(key, false)
                end
            end
        end
    end
    -- Groups are made as they're first needed; the game keeps them after that.
    local spacing = data.spacing / scale
    -- Growing left, the first entry sits at the right, as fixed spots do.
    -- (In rows the game fills each from the right itself: F:Flow.)
    local function Index(i)
        return data.grow == "left" and not bar.flowLeft and ns.BUFF_SLOTS + 1 - i or i
    end
    -- (Between rows, the bar's spacing, as between icons.)
    -- (elementSpacing: between a group's own icons, Show every copy's two.)
    local function GroupLayout(i)
        return { layoutIndex = Index(i), groupSpacing = spacing, groupLineSpacing = spacing, lineSpacing = spacing,
            elementSpacing = spacing }
    end
    -- (The set in use keeps its own count of the groups made for it.)
    local made = any and (bar.anyGroups or 0) or bar.groups
    if on and packed then
        local aura = ns.AURA_BARS[bar.key]
        for i = made + 1, bar.count do
            AddGroup(container, letter .. "g" .. i, any and aura.open or aura.filter,
                { initializeFrame = F.Guard(GroupLook(bar, i)), maxFrameCount = 1,
                candidateFilters = Filters(bar, bar.slotIDs[i], any), layout = GroupLayout(i) })
            made = i
            if any then bar.anyGroups = i else bar.groups = i end
            bar.appliedGroups[i] = Signature(bar.slotIDs[i]) .. "|" .. spacing .. "|" .. Index(i) .. tall
        end
    end
    for i = 1, made do
        -- (Not one ticked Only when missing: its own slot shows it. Nor a
        -- weapon enchant: its own spot.)
        local ids = on and packed and bar.only[i] ~= true and not bar.imbues[i] and bar.slotIDs[i] or nil
        -- Show every copy: two icons (both Crusader procs), never more than
        -- the game made for the group as it was added (AddGroup).
        local copies = ids and bar.every and bar.every[i] and 2 or 1
        local signature = ids and (Signature(ids) .. "|" .. spacing .. "|" .. Index(i) .. tall .. "|" .. copies) or ""
        if bar.appliedGroups[i] ~= signature then
            bar.appliedGroups[i] = signature
            local key = letter .. "g" .. i
            if ids then
                local made = container:GetAuraGroupFrameCount(key)
                if Open(made) and type(made) == "number" and made < copies then copies = made end
                container:SetAuraGroupMaxFrameCount(key, copies)
                container:SetAuraGroupCandidateFilters(key, Filters(bar, ids, any))
                container:SetAuraGroupLayout(key, GroupLayout(i))
                container:SetAuraGroupEnabled(key, true)
            else
                container:SetAuraGroupEnabled(key, false)
            end
        end
    end
    self:ApplySelf(bar, on and packed, spacing, scale, tall)
    ApplyCopies(bar, copied, tall)
    if bar.appliedScale ~= scale then
        bar.appliedScale = scale
        container:SetScale(scale)
    end
    self:Ticks(bar)
    self:Warns(bar)
    self:Actives(bar)
    self:Keys(bar)
end

-- Count ticks: each Debuffs bar icon's count set going at its entry's pace,
-- from 0 or 1, or hidden, and placed, sized and coloured as the Debuffs page
-- says. Fixed slot i and packed group i are entry i's (a packed icon is
-- drawn at BASE, then scaled). Out of combat only (F:Apply), as the icons
-- are the game's; each is only sent as it changes, and a rule the game
-- turns down leaves the count hidden. Tucked a pixel into its corner, or
-- On the edge (a player's ask): centred on the border there, half outside.
local INSET = { TOPLEFT = { 1, -1, "LEFT" }, TOP = { 0, -1, "CENTER" }, TOPRIGHT = { -1, -1, "RIGHT" },
    BOTTOMLEFT = { 1, 1, "LEFT" }, BOTTOM = { 0, 1, "CENTER" }, BOTTOMRIGHT = { -1, 1, "RIGHT" }, CENTER = { 0, 0, "CENTER" } }

-- The count's colour by how long its aura lasts: its colour throughout, or
-- for a joined icon (shows: its debuffs' lengths in order, each counted or
-- not; B:IconTicks) see-through for the others, stepping half way between.
local function Paint(curve, colour, shows)
    curve:ClearPoints()
    local function Add(x, on) curve:AddPoint(x, CreateColor(colour[1], colour[2], colour[3], on and 1 or 0)) end
    if not shows then
        Add(0, true)
        Add(100000, true)
        return
    end
    Add(0, shows[1][2])
    for i = 1, #shows - 1 do
        local a, b = shows[i], shows[i + 1]
        if a[2] ~= b[2] then
            local half = (a[1] + b[1]) / 2
            Add(half - .01, a[2])
            Add(half + .01, b[2])
        end
    end
    Add(100000, shows[#shows][2])
end

local function Shows(shows)
    if not shows then return "" end
    local parts = {}
    for i, show in ipairs(shows) do parts[i] = show[1] .. (show[2] and "+" or "-") end
    return table.concat(parts, ",")
end

local function SetCount(ticks, seconds, shows, data, size)
    -- Telling a joined icon's debuffs apart needs the game's colour curve.
    if shows and not ticks.curve then seconds = nil end
    if seconds then
        local rule = seconds .. ":" .. data.tickFrom
        if ticks.rule ~= rule then
            local ok = pcall(function()
                ticks.formatter:ClearBreakpoints()
                ticks.formatter:AddBreakpoint(Ticking(seconds, data.tickFrom))
            end)
            ticks.rule = ok and rule or nil
            if not ok then seconds = nil end
        end
    end
    ticks.frame:SetShown(seconds ~= nil)
    if not seconds then return end
    local font = Style:Ticks(size, data.tickSize)
    local colourKey = ns.CountColourKey(data) -- a named colour, or Custom's own
    local look = data.tickAt .. "|" .. tostring(data.tickEdge) .. "|" .. font .. "|" .. colourKey .. "|" .. Shows(shows)
    if ticks.look == look then return end
    local at = INSET[data.tickAt] or INSET.TOPLEFT
    local point = INSET[data.tickAt] and data.tickAt or "TOPLEFT"
    local colour = ns.CountColour(colourKey)
    if ticks.curve and not pcall(Paint, ticks.curve, colour, shows) then
        -- Turned down: a joined icon can't tell its debuffs apart, so no count.
        ticks.look = nil
        if shows then return ticks.frame:Hide() end
    else
        ticks.look = look
    end
    local text = ticks.text
    text:SetFontObject(font)
    text:SetTextColor(colour[1], colour[2], colour[3])
    text:ClearAllPoints()
    if data.tickEdge and point ~= "CENTER" then
        text:SetPoint("CENTER", ticks.frame, point, 0, 0)
        text:SetJustifyH("CENTER")
    else
        text:SetPoint(point, at[1], at[2])
        text:SetJustifyH(at[3])
    end
end
-- (And for the Cooldowns and Utility icons' counts, with their bar's settings.)
F.SetCount = SetCount

function F:Ticks(bar)
    local data = bar.data
    for i = 1, ns.BUFF_SLOTS do
        local seconds, shows, holder = bar.tickPaces[i], bar.tickShows[i], bar.holders[i]
        -- (Sized by the icon's shorter side: Icon height.)
        local size = holder.size or BASE
        if holder.slot and holder.slot.ticks then
            SetCount(holder.slot.ticks, seconds, shows, data, math.min(size, holder.high or size))
        end
        for _, ticks in ipairs(bar.groupTicks[i] or {}) do SetCount(ticks, seconds, shows, data, math.min(BASE, bar.groupHigh or BASE)) end
    end
end

-- Warn at: each entry's countdown red from its seconds (its fixed slot's and
-- its packed group's icons), and its edge slot's rule: the edge, sized round
-- its spot, under its seconds and nothing from them (or, dimmed until then,
-- its icon darkened from them); nothing at all while it doesn't warn or has
-- no spot. Out of combat only (F:Apply); each only sent as it changes, and a
-- rule the game turns down leaves no edge. A dimmed icon the game turns down
-- (the edge alone taken) leaves the edge alone, as without it (said in
-- /ccm debug: F:WarnReport). Colour by time left goes on the same
-- countdowns with it (Style.lua S:WarnText: Warn at wins).
function F:Warns(bar)
    local packed = self:Packed(bar.data)
    for i = 1, ns.BUFF_SLOTS do
        local holder, warn = bar.holders[i], bar.warns[i]
        if holder.slot then Style:WarnText(holder.slot.cooldown, warn, bar.times[i]) end
        local mark = holder.mark
        if mark then
            local seconds = not packed and warn or nil
            -- (Round the spot as it is: its height too, Icon height.)
            local wide = holder.size or BASE
            local high = holder.high or wide
            local size, sizeHigh = math.floor(wide * MARK_SPREAD + .5), math.floor(high * MARK_SPREAD + .5)
            -- (Dimmed: the cover a pixel past the spot all round, so the
            -- game's icon is hidden even if the text sits a pixel off.)
            local across, tall = math.floor(wide + .5) + 2, math.floor(high + .5) + 2
            local cover = seconds and bar.dims and bar.dims[i] and Cover(bar.dims[i], across, tall) or nil
            local rule = seconds and (seconds .. ":" .. size .. (sizeHigh ~= size and ("x" .. sizeHigh) or "")
                .. (cover and (":dim " .. across .. (tall ~= across and ("x" .. tall) or "") .. " " .. tostring(bar.dims[i])) or "")) or ""
            if mark.rule ~= rule then
                local function Set(from)
                    return pcall(function()
                        mark.formatter:ClearBreakpoints()
                        if seconds then
                            mark.formatter:AddBreakpoint({ threshold = 0, format = Edge(size, sizeHigh) })
                            mark.formatter:AddBreakpoint({ threshold = seconds, format = from or "" })
                        else
                            mark.formatter:AddBreakpoint({ threshold = 0, format = "" })
                        end
                    end)
                end
                local ok, why = Set(cover)
                mark.dimRefused = nil
                if not ok and cover then
                    -- Turned down: the edge alone, as without the dimmed icon,
                    -- not tried again until something changes. Only the dimmed
                    -- icon's fault if the edge alone is taken (an edge turned
                    -- down on its own: rule nil, as without it).
                    ok = Set(nil)
                    if ok then
                        if not F.dimError then F.dimError = tostring(why) end
                        mark.dimRefused = true
                    end
                end
                mark.rule = ok and rule or nil -- (turned down: tried again as it next changes)
            end
        end
    end
    for _, parts in ipairs(bar.groupParts) do
        if parts.index then Style:WarnText(parts.cooldown, bar.warns[parts.index], bar.times[parts.index]) end
    end
end

-- Glow while active: each icon's glow shown for its entry or hidden (fixed
-- slot i and packed group i are entry i's: bar.actives, F:Layout), the loop
-- with it in the Proc glow style, sized round the icon (a packed icon is
-- drawn at BASE, then scaled), as big as Glow size says (spread: the loop's,
-- as a share of the icon; width: the edge's). Out of a fight only, as the
-- icons are the game's: one changed in a fight waits for it to end
-- (F:Apply). Each is only set as it changes. (high: the icon's height,
-- Icon height; square without.)
local function Lit(active, on, size, looping, spread, width, high)
    if not active then return end
    if active.on ~= on then
        active.on = on
        active.frame:SetShown(on)
    end
    if active.strips and active.width ~= width then
        active.width = width
        ns.EdgeWidth(active.strips, width)
    end
    local loop = active.loop
    if not loop then return end
    if active.looping ~= looping then
        active.looping = looping
        loop:SetShown(looping)
    end
    local across, tall = size * spread, (high or size) * spread
    if active.spread ~= across or active.spreadTall ~= tall then
        active.spread, active.spreadTall = across, tall
        loop:SetSize(across, tall)
    end
end

-- Glow size (a percent of the usual size): how far the loop spreads, as a
-- share of the icon (only its part past the icon grows or shrinks), and the
-- edge's width, never under 1. At 100% both as they always were.
local function ActiveSize(percent)
    return 1 + (ACTIVE_SPREAD - 1) * percent / 100, math.max(1, math.floor(ns.EDGE_WIDTH * percent / 100 + .5))
end

function F:Actives(bar)
    if not (bar and bar.holders and bar.actives) then return end
    if InCombatLockdown() then
        bar.pending = true
        return
    end
    local looping = ns.Get("readyGlow") ~= "edge"
    local spread, width = ActiveSize(ns.GlowActiveSize())
    for i = 1, ns.BUFF_SLOTS do
        local holder = bar.holders[i]
        if holder.slot then
            Lit(holder.slot.active, bar.actives[i] == true, holder.size or BASE, looping, spread, width, holder.high)
        end
    end
    -- A packed icon's edge is scaled with its container: kept at least 1
    -- wide on screen, as a fixed slot's is, but never past the usual width.
    local packedWidth = math.max(width, math.min(ns.EDGE_WIDTH, 1 / (bar.appliedScale or 1)))
    for _, parts in ipairs(bar.groupParts) do
        Lit(parts.active, parts.index ~= nil and bar.actives[parts.index] == true, BASE, looping, spread, packedWidth, parts.high)
    end
end

-- Glow my action bars: whether any Buffs bar you have has a buff set to
-- glow your action bars (Keybinds.lua reads your bars for it then).
function F:CastGlowsWanted()
    for _, key in ipairs(ns.BAR_KEYS) do
        if ns.BAR_KIND[key] == "buff" and next(ns.CastGlows(key)) ~= nil then return true end
    end
    return false
end

-- One glow over a bar button: a frame of the addon's own in the holder
-- (made the first time it's needed), a gold edge round the button, a touch
-- past it, above the bars. Nil if the game won't make it.
local function CastPiece(holder, i)
    local piece = holder.pieces[i]
    if piece then return piece end
    local made, frame = pcall(function()
        local glow = CreateFrame("Frame", nil, holder)
        glow:SetFrameStrata("HIGH")
        glow:EnableMouse(false)
        local edge, strips = ns.NewEdge(glow)
        ns.EdgeWidth(strips, CAST_EDGE)
        edge:Show()
        return glow
    end)
    if not made then return nil end
    holder.pieces[i] = frame
    return frame
end

-- A holder's glows over the buttons holding a spell now (none: all hidden).
-- A button not in sight (a side bar turned off) gets none.
local function PaintCast(holder, buttons)
    if not holder then return end
    local shown = 0
    for _, button in ipairs(buttons) do
        if shown >= CAST_MOST then break end
        local seen, visible = pcall(button.IsVisible, button)
        local piece = seen and visible == true and CastPiece(holder, shown + 1)
        if piece then
            local placed = pcall(function()
                piece:ClearAllPoints()
                piece:SetPoint("TOPLEFT", button, "TOPLEFT", -CAST_OUT, CAST_OUT)
                piece:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", CAST_OUT, -CAST_OUT)
            end)
            if placed then
                shown = shown + 1
                piece:Show()
            end
        end
    end
    for i = shown + 1, #holder.pieces do holder.pieces[i]:Hide() end
end

-- Each entry's glows on your action bars placed over the buttons holding its
-- spell now, in its fixed spot's icon and its packed icon (whichever the
-- game shows). Out of a fight only: one changed in a fight (your bars, the
-- page your main bar shows) waits for it to end. With your bars off or this
-- bar taken out, none.
function F:CastGlows(bar)
    if not (bar and bar.holders and bar.castGlows and ns.BAR_KIND[bar.key] == "buff") then return end
    if InCombatLockdown() then
        bar.castPending = true
        return
    end
    bar.castPending = nil
    local keys, wanted = ns.Keybinds, nil
    local on = ns.Bars:Enabled() and ns.HasBar(bar.key) and not (ns.Layout and ns.Layout:IsHidden(bar.key))
    if on and next(bar.castGlows) ~= nil then
        wanted = true
        -- Your bars not read yet (nothing else wanted them): read them now,
        -- and this comes back once they are (Keybinds.lua K:Update).
        if keys and not keys.read and not self.reading and self:CastGlowsWanted() then
            self.reading = true
            keys:Update()
            self.reading = nil
            return
        end
    end
    local function Buttons(i)
        local spell = wanted and bar.castGlows[i]
        return spell and keys and keys:ButtonsHolding(spell) or {}
    end
    for i = 1, ns.BUFF_SLOTS do
        local holder = bar.holders[i]
        for _, parts in ipairs(holder.slots or {}) do PaintCast(parts.cast, Buttons(i)) end
    end
    for _, parts in ipairs(bar.groupParts) do PaintCast(parts.cast, parts.index and Buttons(parts.index) or {}) end
end

-- Every Buffs bar's (Keybinds.lua: your action bars read again, or the
-- main bar on another page).
function F:CastGlowsAll()
    local B = ns.Bars
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        local bar = B and B:Get(key)
        if bar and ns.BAR_KIND[key] == "buff" then self:CastGlows(bar) end
    end
end

-- For /ccm debug: whether entry i glows while it's up, and whether the game
-- took the loop (else the edge alone).
function F:ActiveReport(bar, i)
    if not (bar and bar.actives and bar.actives[i]) then return "" end
    local made, looped = false, false
    local function See(active)
        if active then made, looped = true, looped or active.loop ~= nil end
    end
    local slot = bar.holders[i].slot
    See(slot and slot.active)
    for _, parts in ipairs(bar.groupParts) do
        if parts.index == i then See(parts.active) end
    end
    local how = not made and "no icon yet" or not looped and "edge only, the game took no loop"
        or ns.Get("readyGlow") == "edge" and "edge (Ready glow)" or "edge and loop"
    -- And its Glow size, when it isn't the usual one.
    local percent = ns.GlowActiveSize()
    return " | glow while active: " .. how .. (percent ~= ns.GLOW_ACTIVE_SIZE[3] and (", size " .. percent .. "%") or "")
end

-- Play a sound -----------------------------------------------------------------------
-- (A player's idea.) A ticked entry on a Buffs or
-- Debuffs bar plays one of the pulse's sounds the moment its buff lands on
-- you or its debuff on your target; with Sound on procs, a ticked proc plays
-- its style's sound (Pulse.lua). The addon can't see an aura land in a
-- fight, and needn't: each spell is registered with the game's own aura
-- sounds on the unit its bar watches, and the game plays the file itself as
-- the aura is added, in a fight too, at most once a second. One list of
-- what's wanted, from two owners: the bars' (F:BarSounds) and the procs'
-- (Pulse.lua). For a spell both want on one unit the bars' sound wins, so
-- none is registered twice. Registered only after logging in, and never in
-- a fight: a change then waits for it to end. A change lets go of all of
-- ours first, then registers what's wanted now; nothing changed, nothing is
-- asked. One the game refuses isn't asked again until something changes, or
-- a reload. All of ours are let go of as you log out or reload, and the IDs
-- the game gave are saved (Core.lua ns.SaveAuraSounds), so the next load lets
-- go of any the game still holds too. Every call through pcall.
-- Sound when the buff ends (a player's idea, 6 Dec 2026) goes the same way,
-- on the game's Removed trigger: what's wanted is keyed by trigger as well
-- as unit and spell ("unit:spellID" as it lands, "unit:spellID:removed" as
-- it goes), so one spell's two sounds never stand in for each other, and
-- letting one go keeps the other.
local SOUND_OWNERS = { "bars", "procs", "alerts" } -- the first wins a spell both want (alerts: ProcAlerts.lua)
local ENDS = ":removed" -- what a sound as the aura goes adds to its key
local auraSounds = { owners = {}, live = {}, applied = nil, pending = false, barsLate = false, ready = false, refused = 0, error = nil,
    mine = {}, held = {}, seen = {}, known = {}, played = {}, gone = {}, fresh = true }

-- Whether the game has the aura sounds.
function F:CanSound()
    local api = C_UnitAuras
    return type(api) == "table" and type(api.AddAuraSound) == "function" and type(api.RemoveAuraSound) == "function"
end

-- Whether it can also play one as an aura goes (its Removed trigger).
function F:CanEndSound()
    local triggers = Enum and Enum.UnitAuraSoundTrigger
    return self:CanSound() and type(triggers) == "table" and type(triggers.Removed) == "number"
end

-- Every one of ours let go of.
local function LetGo()
    local api = C_UnitAuras
    for _, id in pairs(auraSounds.live) do
        pcall(api.RemoveAuraSound, id)
    end
    auraSounds.live = {}
end

-- A frame of its own (the bars' driver rests while they're off): it waits
-- for a fight's end, and as you log out or reload lets go of every one of
-- ours, so none outlives the session even when the addon isn't there next
-- time (turned off, or an older version). The saved IDs stay, and the next
-- load lets go of them too, in case the game kept any.
local function Watch()
    local watch = auraSounds.watch
    if not watch then
        watch = CreateFrame("Frame")
        watch:SetScript("OnEvent", function(self, event)
            if event == "PLAYER_LOGOUT" then return LetGo() end
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            if auraSounds.barsLate then F:BarSounds() else F:ApplySounds() end
        end)
        auraSounds.watch = watch
    end
    return watch
end

-- Waits for the fight's end.
local function SoundsLater()
    Watch():RegisterEvent("PLAYER_REGEN_ENABLED")
end

-- What's wanted now ("unit:spellID" -> sound key), the first owner's for a
-- spell two want; its keys in order; the channel (Play at Master volume on
-- the Cooldown pulse page); and all of it as one line, to tell a change.
-- Never a spell a bar plays itself (Mine only, auraSounds.held): the bars'
-- wins there too, so a proc's sound for it isn't given to the game either.
local function SoundsWanted()
    local wanted, keys = {}, {}
    for _, owner in ipairs(SOUND_OWNERS) do
        for at, sound in pairs(auraSounds.owners[owner] or {}) do
            if wanted[at] == nil and not auraSounds.held[at] then wanted[at], keys[#keys + 1] = sound, at end
        end
    end
    table.sort(keys)
    local channel = ns.Get("pulseMaster") and "Master" or "SFX"
    local parts = { channel }
    for _, at in ipairs(keys) do parts[#parts + 1] = at .. "=" .. wanted[at] end
    return wanted, keys, channel, table.concat(parts, ",")
end

-- Tells the game what's wanted now, if that changed: every one of ours let
-- go, then each registered as its file (Pulse.lua P.SOUND_FILES), once a
-- second at most.
function F:ApplySounds()
    if not (auraSounds.ready and self:CanSound()) then return end
    local wanted, keys, channel, signature = SoundsWanted()
    if signature == auraSounds.applied then return end -- no change, no calls
    if InCombatLockdown() then
        auraSounds.pending = true
        SoundsLater()
        return
    end
    auraSounds.pending, auraSounds.applied = false, signature
    LetGo() -- every one of ours goes first
    auraSounds.refused, auraSounds.error = 0, nil
    local api = C_UnitAuras
    local triggers = Enum and Enum.UnitAuraSoundTrigger
    local added = triggers and triggers.Added or 0
    local removed = self:CanEndSound() and triggers.Removed or nil
    local ids = {}
    for _, at in ipairs(keys) do
        local unit, spell, ends = at:match("^(%a+):(%d+)(.*)$")
        local trigger = ends == "" and added or ends == ENDS and removed or nil
        local file = ns.Pulse and ns.Pulse.SOUND_FILES[wanted[at]]
        if unit and file and trigger then
            local ok, id = pcall(api.AddAuraSound, trigger, { unitToken = unit, spellID = tonumber(spell), soundFileID = file,
                outputChannel = channel, throttleSeconds = 1 })
            if ok and Open(id) and type(id) == "number" then
                auraSounds.live[at], ids[#ids + 1] = id, id
            else
                local why = ok and "no id" or tostring(id)
                auraSounds.refused, auraSounds.error = auraSounds.refused + 1, auraSounds.error or why
            end
        end
    end
    table.sort(ids)
    ns.SaveAuraSounds(ids)
    if #ids > 0 then Watch():RegisterEvent("PLAYER_LOGOUT") end -- let go of as you log out or reload
end

-- An owner's sounds ("unit:spellID" -> sound key), told to the game now or
-- once a fight ends.
function F:SetSounds(owner, wanted)
    auraSounds.owners[owner] = wanted
    self:ApplySounds()
end

-- Logged in: from now on the game is told (Core.lua, PLAYER_LOGIN).
function F:SoundsReady()
    auraSounds.ready = true
    self:BarSounds()
end

-- As the addon loads: the IDs saved last session (Core.lua), which the game
-- may still hold after a reload, let go before any are made.
function F:DropSavedSounds(ids)
    if type(ids) ~= "table" or not self:CanSound() then return end
    for _, id in ipairs(ids) do
        if type(id) == "number" then
            pcall(C_UnitAuras.RemoveAuraSound, id)
        end
    end
end

-- The bars' sounds: each ticked entry's spell IDs (every rank and family
-- member, as its icon watches), on the unit its bar watches. All of a bar's
-- lists count (a form's too: Swap with my form), as a change of form comes
-- in a fight, when nothing can be registered. None while Use my bars is
-- off, for a bar taken out of your layout, for a weapon enchant (no aura's),
-- or for an entry not for this character. (Bars.lua's Rebuild asks again
-- after every change.) Sound when the buff ends the same, each ID's key
-- ending in ENDS (the game's Removed trigger). A buff ticked Mine only isn't
-- given to the game, either sound: its IDs go to auraSounds.mine (id -> {
-- sound as it lands, sound as it goes }), played by the addon itself
-- (F:MineHeard), and are held back from the procs' too (SoundsWanted).
function F:BarSounds()
    if InCombatLockdown() then
        auraSounds.barsLate = true
        SoundsLater()
        return
    end
    auraSounds.barsLate = false
    local wanted, mine, held = {}, {}, {}
    if ns.Bars:Enabled() and self:CanSound() then
        local canEnd = self:CanEndSound()
        for _, key in ipairs(ns.BAR_KEYS) do
            local aura = ns.AURA_BARS[key]
            if aura and not (ns.Layout and ns.Layout:IsHidden(key)) then
                local sets, names, listed = { ns.AuraSounds(key), canEnd and ns.EndSounds(key) or {} }, {}, {}
                for _, set in ipairs(sets) do
                    for name in pairs(set) do
                        if not listed[name] then listed[name], names[#names + 1] = true, name end
                    end
                end
                table.sort(names)
                for _, name in ipairs(names) do
                    local found = ns.Spells:Find(name)
                    if found and found.ids and not (found.hand or ENCHANTS[found.name]) and ns.OnBarLists(key, name)
                        and ns.Spells:ForMe(name, key) then
                        -- (A Pet Buffs bar's sounds are for your pet: ns.AuraUnit.)
                        local unit = ns.AuraUnit(key) or aura.unit
                        local own = unit == "player" and ns.BAR_KIND[key] == "buff" and ns.Ticked("mineOnly", key, name)
                        -- (1: as it lands; 2: as it goes.)
                        for slot, set in ipairs(sets) do
                            local sound = set[name]
                            if sound then
                                for _, id in ipairs(found.ids) do
                                    local at = unit .. ":" .. id .. (slot == 2 and ENDS or "")
                                    if wanted[at] == nil and not held[at] then
                                        if own then
                                            mine[id] = mine[id] or {}
                                            mine[id][slot], held[at] = sound, true
                                        else
                                            wanted[at] = sound
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    auraSounds.mine, auraSounds.held = mine, held
    self:MineEar()
    self:SetSounds("bars", wanted)
end

-- Mine only (Oleg's ask, Squirt's yes, 27 Nov 2026) -------------------------------------
-- The game's aura sound has no caster in it (UnitAuraSoundInfo: unit, spell,
-- file, channel, throttle), so it plays for anyone's same buff on you. A buff
-- ticked Mine only is played by the addon instead: as your buffs change
-- (UNIT_AURA for you), each of its spells is read on you and, once one of
-- yours has newly landed (isFromPlayerOrPlayerPet, a new aura), its sound
-- plays, each spell at most once a second, as the game's own would. Out of a
-- fight only: in one your buffs are secret, so it stays silent, and what
-- landed meanwhile is read quietly as it ends, never played late. A spell
-- just ticked is read quietly first, so a buff already on you doesn't play.
-- Sound when the buff ends the same way: once yours is gone (none on you,
-- or only another player's), its sound plays, out of a fight only, each
-- spell at most once a second; one that went in a fight isn't played late.
-- Heard only while an entry is ticked.
local MINE_EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }

function F:MineEar()
    local ear, want = auraSounds.ear, next(auraSounds.mine) ~= nil
    -- (Spells no longer ticked are forgotten, so ticked again they start quiet.)
    for id in pairs(auraSounds.known) do
        if not auraSounds.mine[id] then
            auraSounds.known[id], auraSounds.seen[id], auraSounds.played[id], auraSounds.gone[id] = nil, nil, nil, nil
        end
    end
    if not want then
        if ear and auraSounds.hearing then
            ear:UnregisterEvent("UNIT_AURA")
            for _, event in ipairs(MINE_EVENTS) do ear:UnregisterEvent(event) end
        end
        auraSounds.hearing = false
        return
    end
    if not ear then
        ear = CreateFrame("Frame")
        ear:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then
                auraSounds.fresh = true
            else
                F:MineHeard(event == "PLAYER_REGEN_ENABLED")
            end
        end)
        auraSounds.ear = ear
    end
    if not auraSounds.hearing then
        ear:RegisterUnitEvent("UNIT_AURA", "player")
        for _, event in ipairs(MINE_EVENTS) do ear:RegisterEvent(event) end
        auraSounds.hearing, auraSounds.fresh = true, true
    end
    self:MineHeard(false)
end

-- Reads each Mine only spell on you and plays the sound of any of yours that
-- has newly landed, or the end sound of any of yours that has gone. quiet:
-- read only (a fight just ended). Nothing is read while the game keeps your
-- buffs secret; the next read is then quiet.
function F:MineHeard(quiet)
    if not Readable() then
        auraSounds.fresh = true
        return
    end
    quiet = quiet or auraSounds.fresh
    auraSounds.fresh = false
    local auras = C_UnitAuras
    local get = type(auras) == "table" and auras.GetPlayerAuraBySpellID
    if type(get) ~= "function" then return end
    local now, rung = GetTime(), {}
    for id, sounds in pairs(auraSounds.mine) do
        local ok, aura = pcall(get, id)
        if ok and Open(aura) then
            -- What's on you for it: false for none or another player's, else
            -- yours, as its aura instance (true where the game names none).
            local mark = false
            if aura ~= nil then
                local own, instance = aura.isFromPlayerOrPlayerPet, aura.auraInstanceID
                if Open(own) and own == true then mark = Open(instance) and instance ~= nil and instance or true end
            end
            local before, known = auraSounds.seen[id], auraSounds.known[id]
            auraSounds.seen[id], auraSounds.known[id] = mark, true
            -- Landed (a new one of yours), or gone (yours was there, now isn't).
            local sound, times
            if mark and mark ~= before then
                sound, times = sounds[1], auraSounds.played
            elseif not mark and before then
                sound, times = sounds[2], auraSounds.gone
            end
            local last = times and times[id]
            if sound and known and not quiet and not rung[sound] and not (last and now - last < 1) then
                rung[sound], times[id] = true, now
                if ns.Pulse then ns.Pulse:PlaySound(sound) end
            end
        end
    end
end

-- For /ccm debug: how many the game took and refused (and its first
-- error), what each owner wants, whether the game has them, whether a
-- change waits for a fight to end, the channel, and the entries ticked.
function F:SoundReport()
    local on, counts = 0, {}
    for _ in pairs(auraSounds.live) do on = on + 1 end
    for _, owner in ipairs(SOUND_OWNERS) do
        counts[owner] = 0
        for _ in pairs(auraSounds.owners[owner] or {}) do counts[owner] = counts[owner] + 1 end
    end
    local ticked = {}
    for _, key in ipairs(ns.BAR_KEYS) do
        if ns.AURA_BARS[key] then
            for name, sound in pairs(ns.AuraSounds(key)) do
                ticked[#ticked + 1] = key .. " " .. name .. " " .. sound .. (ns.Ticked("mineOnly", key, name) and " mine only" or "")
            end
            -- (Sound when the buff ends: "ends" before its sound.)
            for name, sound in pairs(ns.EndSounds(key)) do
                ticked[#ticked + 1] = key .. " " .. name .. " ends " .. sound .. (ns.Ticked("mineOnly", key, name) and " mine only" or "")
            end
        end
    end
    table.sort(ticked)
    return ("Aura sounds: %d on, %d refused%s | wanted: bars %d, procs %d | game can %s | waiting %s | channel %s | ticked: %s"):format(
        on, auraSounds.refused, auraSounds.error and (" (first error " .. auraSounds.error .. ")") or "", counts.bars, counts.procs,
        tostring(self:CanSound()), tostring(auraSounds.pending or auraSounds.barsLate), ns.Get("pulseMaster") and "Master" or "SFX",
        #ticked > 0 and table.concat(ticked, "; ") or "none")
end

-- Out of a fight, a warned buff's spot glows (the Look page's ready glow)
-- from its seconds left, over the game's icon and clear of its edge; the
-- glow on top of the bar's icons (the aura container sits 5 above the bar).
local function LowGlow(bar, holder, on)
    local host = holder.lowHost
    if not on then
        if host then ns.SetGlow(host, false) end
        return
    end
    if not host then
        host = CreateFrame("Frame", nil, holder)
        host:SetPoint("CENTER")
        host:EnableMouse(false)
        host.top, host.glows = host, {}
        holder.lowHost = host
    end
    host:SetFrameLevel(bar:GetFrameLevel() + 15)
    local size = holder.size or BASE
    host:SetSize(size, holder.high or size) -- (as tall as the spot: Icon height)
    ns.UseGlow(host)
    ns.SetGlow(host, true)
end

-- Seconds left on an entry's buff on you, out of a fight: the soonest to
-- end of its spells that are on you and run out (one that doesn't run out
-- has no countdown to warn on). unknown: the game wouldn't say for one (a
-- secret answer, or its time kept secret).
local function TimeLeft(ids, unit)
    local auras = C_UnitAuras
    local get
    if unit == "pet" then get = PetGetter() else get = type(auras) == "table" and auras.GetPlayerAuraBySpellID end
    if type(get) ~= "function" then return nil, false end
    local now, left, unknown = GetTime(), nil, false
    for id in pairs(ids or {}) do
        local ok, aura = pcall(get, id)
        if not ok or not Open(aura) then
            unknown = true
        elseif type(aura) == "table" then
            local ends = aura.expirationTime
            if not Open(ends) then
                unknown = true
            elseif type(ends) == "number" and ends > 0 then
                local this = ends - now
                if not left or this < left then left = this end
            end
        end
    end
    return left, unknown
end

-- Whether a Buffs bar (key: Buffs unless given, or Buffs 2) reads your
-- warned buffs' time left: with spots that stay (missing ones greyed), and
-- any buff warned.
function F:LowWatch(data, key)
    return data ~= nil and self:Fixed(data) and next(ns.WarnAt(key or "buff")) ~= nil
end

-- The low-time glows on the Buffs bar's warned spots, read out of a fight:
-- lit from the entry's seconds left until it's recast, ends or a fight
-- starts (fighting: all out, the game's red numbers and edge take over).
-- One with longer left sets one timer for the bar, for the soonest to cross
-- (bar.lowDue: when); a later read for another moment stands it down, one
-- for the same moment (your buffs changing often) leaves it be, so no
-- timers pile up. bar.lowUnread: the game didn't answer for one, so the
-- bars read again a moment later (Bars.lua, Again).
local LOW_LATE = .05 -- the timer's margin past the moment, so the read finds it under
function F:LowTime(bar, fighting)
    if not (bar and bar.holders and ns.BAR_KIND[bar.key] == "buff" and bar.warns) then return end
    local watch = not fighting and self:LowWatch(bar.data, bar.key) and ns.Bars:Enabled()
    local readable = watch and Readable()
    local soonest, unread = nil, false
    -- Whether left (seconds) is under warn's; else when it will be, the soonest kept.
    local function Under(left, warn)
        if left and left <= warn then return true end
        if left and (not soonest or left - warn < soonest) then soonest = left - warn end
        return false
    end
    for i = 1, ns.BUFF_SLOTS do
        local holder, warn, lit = bar.holders[i], bar.warns[i], false
        if watch and warn and i <= (bar.count or 0) and holder:IsShown() then
            local imbue = bar.imbues and bar.imbues[i]
            if imbue and imbue.hands then
                -- A hand entry's time left is your hands', read as they change.
                local on, ends = EnchantOn(imbue)
                lit = Under(on and ends and ends - GetTime() or nil, warn)
            elseif imbue then
                -- (A named weapon enchant has no aura to read: no glow, as before.)
                lit = false
            elseif readable then
                local left, unknown = TimeLeft(bar.slotIDs[i], ns.AuraUnit(bar.key))
                if unknown then unread = true end
                lit = Under(left, warn)
            else
                unread = true
            end
        end
        LowGlow(bar, holder, lit)
    end
    bar.lowUnread = unread or nil
    local due = soonest and GetTime() + soonest + LOW_LATE or nil
    if due and bar.lowDue and math.abs(bar.lowDue - due) < .1 then return end
    bar.lowTimer, bar.lowDue = (bar.lowTimer or 0) + 1, due
    if due then
        local timer = bar.lowTimer
        C_Timer.After(soonest + LOW_LATE, function()
            if bar.lowTimer ~= timer then return end
            bar.lowDue = nil
            F:LowTime(bar)
        end)
    end
end

-- For /ccm debug: entry i's warning, if it has one.
function F:WarnReport(bar, i)
    local warn = bar and bar.warns and bar.warns[i]
    if not warn then return "" end
    local holder = bar.holders[i]
    -- (With anyone's debuffs on, the ring is that set's edge slot; where the
    -- game turned those down there's none.)
    local edge = not bar.marks and "none (the game can't)" or self:Packed(bar.data) and "none (packed)"
        or bar.anyNow and not bar.anyMarks and "none (anyone's debuffs)"
        or (bar.appliedWarns[i] or "") ~= "" and ("on, rule " .. tostring(holder.mark and holder.mark.rule)) or "off"
    local glow = holder.lowHost and holder.lowHost.glow
    -- Dim until Warn at, when ticked: on, or why not.
    local dim = ""
    if bar.dims and bar.dims[i] then
        local mark = holder.mark
        dim = ", dim until then " .. (not bar.marks and "none (the game can't)" or self:Packed(bar.data) and "none (packed)"
            or mark and mark.dimRefused and ("refused: " .. tostring(F.dimError))
            or mark and type(mark.rule) == "string" and mark.rule:find(":dim ", 1, true) and "on" or "off")
    end
    return (" | warn at %ds: red numbers %s, edge %s, low glow %s%s"):format(warn,
        holder.slot and tostring(Style:Warned(holder.slot.cooldown) == warn) or "no icon yet", edge,
        ns.BAR_KIND[bar.key] ~= "buff" and "not on Debuffs" or tostring(glow ~= nil and glow:IsShown()), dim)
end
