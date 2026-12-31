-- Trigger glows (a player's idea on Discord, Squirt's yes 29 Dec 2026): a
-- spell's icon glows while something calls for it. Interrupt: your
-- interrupt (Kick, Pummel, Shield Bash, Earth Shock, Counterspell, Spell
-- Lock) while your target casts something you can interrupt. Break free:
-- Will of the Forsaken and Blink while you're feared, charmed, asleep or
-- stunned. Each in its own colour, on your bars' icons and, ticked, on your
-- action bars too. The glow is the bars' own proc glow, a second one beside
-- the ready glow, so neither puts the other out. Nothing is kept on the
-- game's frames: the action bars get a glow on a frame of this file's own,
-- laid over each button.
local _, ns = ...

local G = {}
ns.TriggerGlows = G

local function Open(value)
    return not (issecretvalue and issecretvalue(value))
end

-- Each trigger's spells by their first rank, matched by name so every rank
-- counts. Silence, Feral Charge and Berserker Rage added 29 Dec 2026 (Squirt's yes).
local SPELLS = {
    interrupt = { 1766, 6552, 72, 8042, 2139, 19244, 15487, 19675 },
    breakFree = { 7744, 1953, 18499 },
    dispel = {}, -- the cures (CURES, below), for the Test button's preview
}
local SETTING = { interrupt = "triggerInterrupt", breakFree = "triggerBreak", dispel = "triggerDispel" }
local COLOUR = { interrupt = "triggerInterruptColour", breakFree = "triggerBreakColour", dispel = "triggerDispelColour" }
-- Dispel's cures (Rickety Cricket on Discord, Squirt's yes 30 Dec 2026), by
-- first rank, each with its class and the debuff types it removes.
local CURES = {
    { id = 527, class = "PRIEST", types = { Magic = true } }, -- Dispel Magic
    { id = 528, class = "PRIEST", types = { Disease = true } }, -- Cure Disease
    { id = 552, class = "PRIEST", types = { Disease = true } }, -- Abolish Disease
    { id = 2870, class = "SHAMAN", types = { Disease = true } }, -- Cure Disease
    { id = 526, class = "SHAMAN", types = { Poison = true } }, -- Cure Poison
    { id = 1152, class = "PALADIN", types = { Disease = true, Poison = true } }, -- Purify
    { id = 4987, class = "PALADIN", types = { Magic = true, Disease = true, Poison = true } }, -- Cleanse
    { id = 2782, class = "DRUID", types = { Curse = true } }, -- Remove Curse
    { id = 8946, class = "DRUID", types = { Poison = true } }, -- Cure Poison
    { id = 2893, class = "DRUID", types = { Poison = true } }, -- Abolish Poison
    { id = 475, class = "MAGE", types = { Curse = true } }, -- Remove Lesser Curse
}
-- Retail's own (audit 31 Dec 2026): every class's interrupts, ways to break
-- free, and cures, by their retail IDs; Forever's above aren't retail's
-- (Earth Shock is no interrupt there, 528 is Dispel Magic on an enemy).
if ns.RETAIL then
    SPELLS.interrupt = { 1766, 6552, 2139, 15487, 57994, 47528, 183752, 116705, 351338, 96231, 106839, 78675, 147362, 187707,
        19647, 119914, 31935 }
    SPELLS.breakFree = { 59752, 20589, 7744, 1953, 212653, 18499, 49039, 642, 45438, 1044 }
    CURES = {
        { id = 527, class = "PRIEST", types = { Magic = true, Disease = true } }, -- Purify
        { id = 213634, class = "PRIEST", types = { Disease = true } }, -- Purify Disease
        { id = 77130, class = "SHAMAN", types = { Magic = true, Curse = true } }, -- Purify Spirit
        { id = 51886, class = "SHAMAN", types = { Curse = true } }, -- Cleanse Spirit
        { id = 4987, class = "PALADIN", types = { Magic = true, Disease = true, Poison = true } }, -- Cleanse
        { id = 213644, class = "PALADIN", types = { Disease = true, Poison = true } }, -- Cleanse Toxins
        { id = 88423, class = "DRUID", types = { Magic = true, Curse = true, Poison = true } }, -- Nature's Cure
        { id = 2782, class = "DRUID", types = { Curse = true, Poison = true } }, -- Remove Corruption
        { id = 475, class = "MAGE", types = { Curse = true } }, -- Remove Curse
        { id = 115450, class = "MONK", types = { Magic = true, Poison = true, Disease = true } }, -- Detox (Mistweaver)
        { id = 218164, class = "MONK", types = { Poison = true, Disease = true } }, -- Detox
        { id = 360823, class = "EVOKER", types = { Magic = true, Poison = true } }, -- Naturalize
        { id = 365585, class = "EVOKER", types = { Poison = true } }, -- Expunge
        { id = 374251, class = "EVOKER", types = { Poison = true, Curse = true, Disease = true } }, -- Cauterizing Flame
    }
end
for _, cure in ipairs(CURES) do SPELLS.dispel[#SPELLS.dispel + 1] = cure.id end
-- What each break-free spell breaks, so it lights only for that: Will of the
-- Forsaken fear, charm and sleep; Blink stuns and roots; Berserker Rage fear
-- and incapacitates. (Forever keeps the kind secret, 29 Dec 2026: fear and stun
-- read alike, so then every one you know lights. This is for if that opens.)
local BREAKS = {
    [7744] = { FEAR = true, FEAR_MECHANIC = true, CHARM = true, SLEEP = true },
    [1953] = { STUN = true, STUN_MECHANIC = true, ROOT = true },
    [18499] = { FEAR = true, FEAR_MECHANIC = true, CONFUSE = true },
}
local LOST = {} -- every kind any of them breaks
if ns.RETAIL then
    local ALL = { STUN = true, STUN_MECHANIC = true, FEAR = true, FEAR_MECHANIC = true, CHARM = true, SLEEP = true, ROOT = true,
        CONFUSE = true }
    BREAKS[59752], BREAKS[642], BREAKS[45438] = ALL, ALL, ALL -- Every Man for Himself, Divine Shield, Ice Block
    BREAKS[20589], BREAKS[1044] = { ROOT = true }, { ROOT = true } -- Escape Artist, Blessing of Freedom
    BREAKS[212653] = BREAKS[1953] -- Shimmer, as Blink
    BREAKS[49039] = BREAKS[7744] -- Lichborne, as Will of the Forsaken
end
for _, kinds in pairs(BREAKS) do
    for kind in pairs(kinds) do LOST[kind] = true end
end
local GOLD, WHITE = { 1, .82, 0 }, { 1, 1, 1 }

local active = { interrupt = false, breakFree = false, dispel = false } -- (dispel: only the Test button's preview)
local names -- spell name: its trigger, read the first time it's asked
local breaks -- a break-free spell's name: what it breaks
local lost = {} -- the kinds of control lost just now ({ any = true }: lost, kind unknown)
local glows = setmetatable({}, { __mode = "k" })    -- an icon or overlay: its trigger glow
local overlays = setmetatable({}, { __mode = "k" }) -- an action button: the frame over it

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local name = C_Spell.GetSpellName(id)
        if Open(name) and type(name) == "string" then return name end
    end
    return nil
end

local function Names()
    if names then return names end
    names, breaks = {}, {}
    for trigger, ids in pairs(SPELLS) do
        for _, id in ipairs(ids) do
            local name = SpellName(id)
            if name then
                names[name] = trigger
                breaks[name] = BREAKS[id]
            end
        end
    end
    return names
end

-- Whether a break-free spell breaks what you've lost just now.
local function Breaks(name)
    if lost.any then return true end
    local kinds = breaks and breaks[name]
    if not kinds then return false end
    for kind in pairs(lost) do
        if kinds[kind] then return true end
    end
    return false
end

-- The trigger a spell answers to while it's on and happening now, or nil.
local function Wanted(name)
    local trigger = type(name) == "string" and Names()[name]
    if not (trigger and active[trigger] and ns.Get(SETTING[trigger]) == true) then return nil end
    if trigger == "breakFree" and not Breaks(name) then return nil end
    return trigger
end

-- A colour key's colour: gold, white, a bar colour or Custom's "#rrggbb".
function G:KeyColour(key)
    if key == "gold" then return GOLD end
    if key == "white" then return WHITE end
    return ns.Style and ns.Style:BarColour(key) or GOLD
end

-- A trigger's colour as picked.
function G:Colour(trigger)
    return self:KeyColour(ns.ColourKey(COLOUR[trigger]))
end

-- Lights a holder's trigger glow in the trigger's colour, or puts it out.
local function Light(holder, top, trigger)
    local glow = glows[holder]
    if not trigger then
        if not (glow and glow:IsShown()) then return end
        glow.looping = nil
        if glow.proc then
            glow.ProcStartAnim:Stop()
            glow.ProcLoop:Stop()
        end
        glow:Hide()
        return
    end
    if not glow then
        glow = ns.NewProc and ns.NewProc(holder, top)
        if not glow and ns.NewEdge then glow = ns.NewEdge(top) end
        if not glow then return end
        glows[holder] = glow
    end
    local colour = G:Colour(trigger)
    local plain = colour == GOLD
    for _, region in ipairs({ glow:GetRegions() }) do
        if region.SetVertexColor then
            if region.SetDesaturated then region:SetDesaturated(not plain) end
            if plain then region:SetVertexColor(1, 1, 1) else region:SetVertexColor(colour[1], colour[2], colour[3]) end
        end
    end
    if glow.proc then
        local width, height = holder:GetSize()
        glow:SetSize(width * (ns.GLOW_SPREAD or 1.4), height * (ns.GLOW_SPREAD or 1.4))
    end
    if glow:IsShown() then return end
    glow:Show()
    if glow.proc then
        glow.ProcStartAnim:Play()
        glow.looping = true
    end
end

local barCures = setmetatable({}, { __mode = "v" }) -- a cure's name: its FECM icon, as last painted

-- One of the bars' icons, as its colour and glow are read (Bars.lua).
function G:Paint(icon, id)
    if not (icon and icon.top) then return end
    local name = icon.name or (id and SpellName(id))
    if type(name) == "string" and Names()[name] == "dispel" then barCures[name] = icon end
    Light(icon, icon.top, Wanted(name))
end

-- Action bars ---------------------------------------------------------------

local BAR_NAMES = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
    "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }

local function EachButton(fn)
    for _, prefix in ipairs(BAR_NAMES) do
        for i = 1, 12 do
            local button = _G[prefix .. i]
            if type(button) == "table" and button.GetObjectType then fn(button) end
        end
    end
end

-- A frame of this file's own over a button, made out of a fight and kept.
local function Overlay(button)
    local overlay = overlays[button]
    if overlay or InCombatLockdown() then return overlay end
    overlay = CreateFrame("Frame", nil, UIParent)
    overlay:EnableMouse(false)
    overlay:SetAllPoints(button)
    overlay:SetFrameStrata(button:GetFrameStrata())
    overlay:SetFrameLevel(button:GetFrameLevel() + 10)
    overlays[button] = overlay
    return overlay
end

-- The spell on a button (a macro's spell too), by name.
local function ButtonSpell(button)
    local action = button.action
    if not (Open(action) and type(action) == "number") then return nil end
    local kind, id = GetActionInfo(action)
    if not (Open(kind) and Open(id)) then return nil end
    if kind == "macro" and GetMacroSpell then
        id = GetMacroSpell(id)
        if not Open(id) then return nil end
        kind = id and "spell"
    end
    if kind ~= "spell" or type(id) ~= "number" then return nil end
    return SpellName(id)
end

local function PaintBars()
    local wanted = ns.Get("triggerActionBars") == true
    EachButton(function(button)
        local trigger = wanted and button:IsVisible() and Wanted(ButtonSpell(button)) or nil
        local overlay = trigger and Overlay(button) or overlays[button]
        if overlay then Light(overlay, overlay, trigger) end
    end)
end

-- Dispel ----------------------------------------------------------------------
-- Your debuffs are secret in a fight, so the game decides: a slot of an aura
-- container on you for a harmful aura of the types a cure removes (the
-- game's includeDispelTypes, as Debuffs on you in ProcAlerts.lua), drawn as
-- the moving proc loop (Buffs.lua ActiveGlow) and laid over the cure's icon
-- on your bars, and on your action bars with On action bars. The game shows
-- and hides it, in a fight too; nothing about your debuffs is read.

local AWAY = -10000
local SPREAD = 1.4 -- the loop round its icon, as the game's proc glow
local cureContainer, cureError, curesPending
local cureSlots = {}

local function CureContainer()
    if cureContainer or cureError or InCombatLockdown() then return cureContainer end
    if not (CustomAuraContainerSlotDefaultOptions and ns.BuffBar and ns.BuffBar.Add and ns.BuffBar.ActiveGlow) then return nil end
    local ok, made = pcall(function()
        local frame = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
        frame:SetPoint("CENTER")
        frame:SetSize(1, 1)
        frame:EnableMouse(false)
        frame:SetFrameStrata("HIGH")
        frame:SetEditModePreviewEnabled(false)
        frame:SetUnit("player")
        return frame
    end)
    if ok then cureContainer = made else cureError = tostring(made) end
    return cureContainer
end

-- A slot's icon, made as the slot is added (never later: Buffs.lua F.Add and
-- F.Guard): over its anchor, taking no mouse, holding only the glow.
local function CureLook(slot)
    return function(button)
        button:EnableMouse(false)
        button:SetAllPoints(slot.anchor)
        slot.active = ns.BuffBar.ActiveGlow(button, button)
    end
end

-- Slot i ("c1", "c2" ...), made the first time it's wanted, off until told its cure.
local function CureSlot(i)
    if cureSlots[i] then return cureSlots[i] end
    local slot = { key = "c" .. i }
    local anchor = CreateFrame("Frame", nil, UIParent)
    anchor:EnableMouse(false)
    anchor:SetSize(1, 1)
    anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", AWAY, AWAY)
    slot.anchor = anchor
    cureSlots[i] = slot
    ns.BuffBar.Add(cureContainer, "AddAuraSlot", slot.key, "HARMFUL", { initializeFrame = ns.BuffBar.Guard(CureLook(slot)) })
    cureContainer:SetAuraSlotEnabled(slot.key, false)
    return slot
end

-- A cure's action button just now, shown, or nil.
local function ActionCure(name)
    local found
    EachButton(function(button)
        if not found and button:IsVisible() and ButtonSpell(button) == name then found = button end
    end)
    return found
end

-- The glow's look: the loop alone, round its icon's size, in Dispel's colour.
-- Out of a fight only (the icon is the game's).
local function Locked(object) return object and object.IsForbidden and object:IsForbidden() end
local function DressCure(active, target)
    if not active or InCombatLockdown() then return end
    -- In a battleground the game can lock these frames (forbidden): leave them be.
    if Locked(active.frame) or Locked(active.loop) or Locked(target) then return end
    active.frame:Show()
    for _, strip in ipairs(active.strips or {}) do strip:Hide() end
    local loop = active.loop
    if not loop then return end
    loop:Show()
    local width, height = target:GetSize()
    if width and height then loop:SetSize(width * SPREAD, height * SPREAD) end
    local colour = G:Colour("dispel")
    local plain = colour == GOLD
    for _, region in ipairs({ loop:GetRegions() }) do
        if region.SetVertexColor then
            if region.SetDesaturated then region:SetDesaturated(not plain) end
            if plain then region:SetVertexColor(1, 1, 1) else region:SetVertexColor(colour[1], colour[2], colour[3]) end
        end
    end
end

-- Each slot over its cure's icon while that's shown, else out of sight (the
-- addon's own anchors: fine in a fight).
local function PlaceCures()
    for _, slot in ipairs(cureSlots) do
        local target
        if slot.name then
            if slot.where == "bar" then target = barCures[slot.name] else target = ActionCure(slot.name) end
            if target and not target:IsVisible() then target = nil end
        end
        local anchor = slot.anchor
        if anchor.target ~= target then
            anchor.target = target
            anchor:ClearAllPoints()
            if target then
                anchor:SetAllPoints(target)
            else
                anchor:SetSize(1, 1)
                anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", AWAY, AWAY)
            end
        end
        if target then DressCure(slot.active, target) end
    end
end

local placer
-- Tells the container which cure goes where, making what's needed. Never in a
-- fight: then it waits for it to end. Only what changed is sent.
local function ApplyCures()
    if InCombatLockdown() then
        curesPending = true
        return
    end
    curesPending = nil
    local want = {}
    if ns.Get("triggerDispel") == true then
        local _, class = UnitClass("player")
        local seen = {}
        for _, cure in ipairs(CURES) do
            -- (Retail: the ones you know, as two of a name differ: a Mistweaver's
            -- Detox takes Magic, the others' doesn't.)
            local name = cure.class == class and (not ns.RETAIL or (IsPlayerSpell and IsPlayerSpell(cure.id))) and SpellName(cure.id)
            if name and not seen[name] then
                seen[name] = true
                want[#want + 1] = { name = name, types = cure.types, where = "bar" }
                if ns.Get("triggerActionBars") == true then want[#want + 1] = { name = name, types = cure.types, where = "action" } end
            end
        end
    end
    if #want == 0 and not cureContainer then return end
    if not CureContainer() then return end
    local ok, err = pcall(function()
        for i = 1, #want do CureSlot(i) end
        for i, slot in ipairs(cureSlots) do
            local wanted = want[i]
            local signature = wanted and (wanted.name .. ":" .. wanted.where) or ""
            if slot.signature ~= signature then
                slot.signature = signature
                slot.name, slot.where = wanted and wanted.name, wanted and wanted.where
                if wanted then
                    cureContainer:SetAuraSlotCandidateFilters(slot.key, { includeDispelTypes = wanted.types })
                    cureContainer:SetAuraSlotEnabled(slot.key, true)
                else
                    cureContainer:SetAuraSlotEnabled(slot.key, false)
                end
            end
        end
    end)
    if not ok then
        cureError = tostring(err)
        print("|cffffd100" .. ns.TITLE .. ":|r the dispel glow couldn't start. Please report this: " .. cureError)
        return
    end
    -- Placed again twice a second while on, for icons that move or hide.
    local on = #want > 0
    if on and not placer then
        placer = C_Timer.NewTicker(.5, PlaceCures)
    elseif not on and placer then
        placer:Cancel()
        placer = nil
    end
    PlaceCures()
end

-- Triggers ------------------------------------------------------------------

-- Your hostile target casting or channelling something you can interrupt.
-- An answer the game keeps to itself counts as one you can.
local function Interruptible()
    if ns.Get("triggerInterrupt") ~= true then return false end
    local there = UnitExists("target")
    if Open(there) and not there then return false end
    local hostile = UnitCanAttack("player", "target")
    if Open(hostile) and not hostile then return false end
    local name, _, _, _, _, _, _, locked = UnitCastingInfo("target")
    if Open(name) and not name then
        name, _, _, _, _, _, locked = UnitChannelInfo("target")
    end
    if Open(name) and not name then return false end
    if Open(locked) and locked then return false end
    return true
end

-- What you've lost control to just now, one of them breaks: the kinds as a
-- key ("" for none, "any" when the game won't say which), and the set in lost.
local function LostControl()
    lost = {}
    if ns.Get("triggerBreak") ~= true then return "" end
    local L = C_LossOfControl
    if L and L.GetActiveLossOfControlDataCount and L.GetActiveLossOfControlData then
        local count = L.GetActiveLossOfControlDataCount()
        if Open(count) and type(count) == "number" then
            local list = {}
            for i = 1, count do
                local data = L.GetActiveLossOfControlData(i)
                local kind = type(data) == "table" and data.locType
                -- (Counted but its details not filled in yet, Squirt's 30 Dec probe: lost, kind unknown.)
                if type(data) ~= "table" or not Open(kind) or type(kind) ~= "string" then
                    lost = { any = true }
                    return "any"
                end
                if LOST[kind] and not lost[kind] then
                    lost[kind] = true
                    list[#list + 1] = kind
                end
            end
            table.sort(list)
            return table.concat(list, ",")
        end
    end
    local full = HasFullControl and HasFullControl()
    if Open(full) and full == false then
        lost = { any = true }
        return "any"
    end
    return ""
end

local watcher = CreateFrame("Frame")
local since = 0

local function Check()
    local interrupt, key = Interruptible(), LostControl()
    local breakFree = key ~= "" and key or false
    -- Read again a few times a second while either is up, for an end the game doesn't announce.
    watcher:SetScript("OnUpdate", (interrupt or breakFree) and function(_, elapsed)
        since = since + elapsed
        if since < .2 then return end
        since = 0
        Check()
    end or nil)
    if interrupt == active.interrupt and breakFree == active.breakFree then return end
    active.interrupt, active.breakFree = interrupt, breakFree
    if ns.Bars and ns.Bars.Retint then ns.Bars:Retint() end
    PaintBars()
end

local TARGET_EVENTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" }
local OTHER_EVENTS = { "PLAYER_TARGET_CHANGED", "LOSS_OF_CONTROL_ADDED", "LOSS_OF_CONTROL_UPDATE", "PLAYER_CONTROL_LOST",
    "PLAYER_CONTROL_GAINED" }
local BAR_EVENTS = { ACTIONBAR_SLOT_CHANGED = true, ACTIONBAR_PAGE_CHANGED = true, UPDATE_BONUS_ACTIONBAR = true,
    PLAYER_ENTERING_WORLD = true, PLAYER_REGEN_ENABLED = true }
local listening = false

local function Listen(on)
    if on == listening then return end
    listening = on
    for _, event in ipairs(TARGET_EVENTS) do
        if on then pcall(watcher.RegisterUnitEvent, watcher, event, "target") else watcher:UnregisterEvent(event) end
    end
    for _, event in ipairs(OTHER_EVENTS) do
        if on then pcall(watcher.RegisterEvent, watcher, event) else watcher:UnregisterEvent(event) end
    end
    for event in pairs(BAR_EVENTS) do
        if on then pcall(watcher.RegisterEvent, watcher, event) else watcher:UnregisterEvent(event) end
    end
end

watcher:SetScript("OnEvent", function(_, event)
    if BAR_EVENTS[event] then
        names = nil -- a new rank learnt or the language read again: names afresh
        PaintBars()
        if curesPending or event == "PLAYER_ENTERING_WORLD" then ApplyCures() else PlaceCures() end
    end
    Check()
end)

-- After any change on the page: heard while either trigger is on, else all put out.
function G:Apply()
    Listen(ns.Get("triggerInterrupt") == true or ns.Get("triggerBreak") == true or ns.Get("triggerDispel") == true)
    names = nil
    active.interrupt, active.breakFree, active.dispel = nil, nil, false
    Check()
    ApplyCures()
end

-- What the page's test button shows: both triggers lit for a few seconds.
function G:Preview()
    active.interrupt, active.breakFree, active.dispel = true, "any", true
    lost = { any = true }
    if ns.Bars and ns.Bars.Retint then ns.Bars:Retint() end
    PaintBars()
    C_Timer.After(4, function() G:Apply() end)
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function() G:Apply() end)
