-- Proc alerts (Squirt, 23 Dec 2026): a big icon near your character while a
-- proc is up, popping in with the game's proc loop round it, its time
-- counting down and a sound as it lands. Your buffs are secret in a fight, so
-- the game does the showing: one secure aura container for your buffs, a slot
-- for each proc you ticked, told out of a fight which buff IDs to watch, as
-- the Buffs bar and Glow for more procs do (Buffs.lua, IconAuras.lua). The
-- reactive abilities (Overpower, Revenge, Riposte, Counterattack, Mongoose
-- Bite) have no buff: their alert is the addon's own frame, shown from the
-- game's answer to "usable, and off cooldown", handed to its visibility as it
-- is (secret in a fight, never tested here). Off until turned on, on the Proc
-- alerts page (ProcAlertsPage.lua), where you tick your class's procs.
local _, ns = ...

local P = {}
ns.ProcAlerts = P

local AWAY = -10000 -- out of sight, for a slot with no proc just now
local GAP = 10 -- between two alerts
local LOOP_SPREAD = 1.4 -- the proc loop round its icon, as the game's
local SOUND = "chime" -- Pulse.lua's sound names
local DEFAULT_Y = 140 -- above your character, from the middle of the screen

-- Each class's procs (Squirt's list, 23 Dec 2026), checked in Forever's data
-- (build 70425 SpellName, and Ranks.lua's passives): a buff's own IDs, and/or
-- the talent whose buffs they are (ns.PASSIVE_BUFFS), or a reactive ability
-- by name (its ranks: ns.RANKS).
P.LISTS = {
    WARRIOR = { { name = "Enrage", passive = 12317 }, { name = "Overpower", reactive = true }, { name = "Revenge", reactive = true } },
    PALADIN = { { name = "Infusion of Light", passive = 426065 } },
    HUNTER = { { name = "Quick Shots", ids = { 6150 } }, { name = "Rapid Killing", passive = 415405 },
        { name = "Counterattack", reactive = true }, { name = "Mongoose Bite", reactive = true } },
    ROGUE = { { name = "Remorseless", ids = { 14143 }, passive = 14144 }, { name = "Cutthroat", ids = { 424980, 462707, 462708, 1241810 } },
        { name = "Riposte", reactive = true } },
    PRIEST = { { name = "Searing Light", ids = { 14909 } } },
    SHAMAN = { { name = "Elemental Focus", ids = { 16246 } }, { name = "Flurry", passive = 12319 }, { name = "Maelstrom Weapon", passive = 408498 } },
    MAGE = { { name = "Clearcasting", ids = { 12536 } }, { name = "Missile Barrage", passive = 400588 }, { name = "Fingers of Frost", passive = 400647 },
        { name = "Heating Up", passive = 400624 }, { name = "Wake of Fire", ids = { 1312934 } } },
    WARLOCK = { { name = "Shadow Trance", ids = { 17941 } }, { name = "Decimation", passive = 440870 } },
}

local function Open(value)
    return not (issecretvalue and issecretvalue(value))
end

function P:Class()
    local ok, _, class = pcall(UnitClass, "player")
    return ok and class or nil
end

-- Purge on target (a CurseForge player's idea, 24 Dec 2026): an alert while
-- your target has a buff you can purge, for the classes with a spell that
-- takes one off an enemy (Purge, Dispel Magic, a felhunter's Devour Magic).
-- Your target's buffs are secret in a fight, so the game picks them: a slot
-- of a second container, on your target, for a buff the game says you can
-- purge or steal (its isStealable), as Dispel Squares in EraUI does for
-- debuffs you can remove. Its picture is your class's spell.
P.PURGE = { name = "Purge on target", purge = true }
P.PURGE_ART = { SHAMAN = 370, PRIEST = 527, WARLOCK = 19505 }

-- Debuffs on you (armrule, CurseForge, 26 Dec 2026): an alert while you have
-- a magic, curse, disease or poison debuff, for every class. Your debuffs
-- are secret in a fight, so the game picks them: a slot each of a third
-- container, on you, for a harmful aura of that type (the game's own
-- includeDispelTypes filter, Blizzard_AuraContainerUtil.lua), its edge in
-- the type's colour, which the game paints. On the page, each shows its
-- cure's picture. Never in P:List: they have a section of their own.
P.DEBUFFS = {
    { name = "Magic on you", debuff = "Magic", art = 527 },
    { name = "Curse on you", debuff = "Curse", art = 475 },
    { name = "Disease on you", debuff = "Disease", art = 528 },
    { name = "Poison on you", debuff = "Poison", art = ns.RETAIL and 2818 or 526 }, -- (Cure Poison isn't on retail: Deadly Poison)
}

-- Your class's list, with Purge on target last for a class that can purge.
function P:List()
    local class = self:Class() or ""
    local list = self.LISTS[class] or {}
    -- Retail (audit 31 Dec 2026): your spec's buffs and procs as Blizzard's
    -- Cooldown Manager tracks them, every class, instead of Forever's list
    -- (its IDs aren't retail's, and its reactive abilities would light
    -- whenever you can pay for them there).
    if ns.RETAIL and ns.Spells and ns.Spells.ViewerProcs then
        list = {}
        for _, ids in ipairs(ns.Spells:ViewerProcs()) do
            local name = C_Spell.GetSpellName and C_Spell.GetSpellName(ids[1])
            if type(name) == "string" and name ~= "" then list[#list + 1] = { name = name, ids = ids } end
        end
    end
    if not self.PURGE_ART[class] then return list end
    local all = {}
    for i, proc in ipairs(list) do all[i] = proc end
    all[#all + 1] = self.PURGE
    return all
end

-- A proc's buff IDs, as the container wants them ({ [id] = true }), and the first.
function P:IDs(proc)
    local ids, first = {}, nil
    local function Take(id)
        if type(id) == "number" and not ids[id] then
            ids[id] = true
            first = first or id
        end
    end
    for _, id in ipairs(proc.ids or {}) do Take(id) end
    for _, id in ipairs(proc.passive and ns.PASSIVE_BUFFS and ns.PASSIVE_BUFFS[proc.passive] or {}) do Take(id) end
    return ids, first
end

-- The rank of a reactive ability you know, if any.
function P:Known(name)
    local best
    for _, id in ipairs(ns.RANKS and ns.RANKS[name] or {}) do
        if IsPlayerSpell and IsPlayerSpell(id) and (not best or id > best) then best = id end
    end
    return best
end

-- A proc's picture, for its page and while moving: its buff's or ability's
-- own. An ability you haven't learned yet answers only by its ID, so its
-- first rank comes last (Squirt, 23 Dec: question marks for a warrior's
-- Overpower and Revenge before he'd learned them).
function P:Art(proc)
    if proc.debuff then
        local ok, art = pcall(C_Spell.GetSpellTexture, proc.art)
        return ok and art and Open(art) and art or 134400
    end
    if proc.purge then
        local ok, art = pcall(C_Spell.GetSpellTexture, self.PURGE_ART[self:Class() or ""] or 370)
        return ok and art and Open(art) and art or 134400
    end
    local _, first = self:IDs(proc)
    local ranks = ns.RANKS and ns.RANKS[proc.name]
    for _, ask in ipairs({ first or false, proc.reactive and self:Known(proc.name) or false, proc.name,
        type(ranks) == "table" and ranks[1] or false }) do
        if ask then
            local ok, art = pcall(C_Spell.GetSpellTexture, ask)
            if ok and art and Open(art) then return art end
        end
    end
    return 134400 -- the question mark
end

-- The ticked ones of your class's list, in its order, then the debuff types.
function P:Ticked()
    local picks, list = ns.ProcPicks(), {}
    for _, proc in ipairs(self:List()) do
        if picks[proc.name] == true then list[#list + 1] = proc end
    end
    for _, proc in ipairs(self.DEBUFFS) do
        if picks[proc.name] == true then list[#list + 1] = proc end
    end
    return list
end

function P:On()
    return ns.Get("procAlerts") == true
end

-- The alerts' glow (its page's Glow; Squirt, 23 Dec 2026): proc, edge or off.
local function GlowStyle()
    local style = ns.Get("procAlertGlow")
    return (style == "edge" or style == "off") and style or "proc"
end

-- A buff alert's glow in that style: the game's loop with its gold edge, the
-- edge alone, or nothing. Only the addon's own frames change.
local function PaintActive(active)
    if not active then return end
    local style = GlowStyle()
    active.frame:SetShown(style ~= "off")
    if active.loop then active.loop:SetShown(style == "proc") end
end

-- The holder, where you put it (Move the alerts), else a little over your character.
local holder
local function Holder()
    if holder then return holder end
    holder = CreateFrame("Frame", "FECMProcAlerts", UIParent)
    holder:SetSize(64, 64)
    holder:SetFrameStrata("MEDIUM")
    holder:SetFrameLevel(20)
    holder:EnableMouse(false)
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:RegisterForDrag("LeftButton")
    holder:SetScript("OnDragStart", function(self) if self.moving then self:StartMoving() end end)
    holder:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local cx, cy = UIParent:GetCenter()
        local scale = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
        ns.SetProcSpot(math.floor(x * scale - cx + .5), math.floor(y * scale - cy + .5))
        P:Place()
    end)
    holder:SetScript("OnMouseUp", function(self, button)
        if self.moving and button == "RightButton" then P:Move(false) end
    end)
    -- Scroll to resize while moving (Squirt, 29 Dec 2026): every alert, or
    -- with Each proc its own size ticked, the one under the mouse.
    holder:SetScript("OnMouseWheel", function(self, delta)
        if self.moving then P:Wheel(delta) end
    end)
    -- Off again after the handlers: the game turns the mouse on as a frame
    -- gets them, and the row then ate clicks with nothing showing (furiant, 25 Dec).
    -- The wheel too: on only while you move them (P:Move).
    holder:EnableMouse(false)
    holder:EnableMouseWheel(false)
    holder.anchors, holder.previews, holder.reactives = {}, {}, {}
    return holder
end

function P:Place()
    local frame = Holder()
    local x, y = ns.ProcSpot()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x or 0, y or DEFAULT_Y)
end

-- One anchor per spot in the row, the addon's own frame.
local function Anchor(i)
    local frame = Holder()
    local anchor = frame.anchors[i]
    if anchor then return anchor end
    anchor = CreateFrame("Frame", nil, frame)
    anchor:EnableMouse(false)
    anchor:SetSize(1, 1)
    anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", AWAY, AWAY)
    anchor.parts = {}
    frame.anchors[i] = anchor
    return anchor
end

-- The alert inside a container slot's icon, made as the slot is added (and
-- never later: Buffs.lua F.Add and F.Guard): the buff's own picture over the
-- anchor, its time counting down, its stacks, the game's proc loop round it,
-- and a pop as it comes up, handed to the game to play as it shows. With
-- chime (Purge on target, whose buffs can't be named for the game's aura
-- sounds), the addon's own frame inside it plays the chime as the game shows
-- it: nothing about the buff is read. With typed (Debuffs on you), an edge
-- behind the icon that the game paints in the debuff's type colour.
local quietUntil = 0 -- no chime just as the slot is set up
local function Look(anchor, chime, typed)
    return function(button)
        button:SetAllPoints(anchor)
        button:EnableMouse(false)
        -- The chime's own empty frame, its script set before the game is
        -- handed any part of the slot: once it is, the game turns away scripts
        -- on frames holding those parts (Squirt's 26 Dec error on Purge on
        -- target). A refusal costs the chime, never the slot.
        if chime then
            local bell = CreateFrame("Frame", nil, button)
            pcall(bell.SetScript, bell, "OnShow", function()
                if GetTime() < quietUntil or ns.Get("procAlertSound") ~= true or not P:On() then return end
                pcall(PlaySoundFile, ns.Pulse and ns.Pulse.SOUND_FILES[SOUND], ns.Get("pulseMaster") and "Master" or "SFX")
            end)
        end
        if typed then
            local edge = button:CreateTexture(nil, "BACKGROUND")
            edge:SetPoint("TOPLEFT", -3, 3)
            edge:SetPoint("BOTTOMRIGHT", 3, -3)
            edge:SetTexture("Interface\\Buttons\\WHITE8X8")
            local styles = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
            -- (A game that won't paint it: no plain white square left behind.)
            if not pcall(button.AddDispelTypeTexture, button, edge, { style = styles and styles.PreserveAsset or 3 }) then edge:Hide() end
        end
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexCoord(.08, .92, .08, .92)
        button:SetIcon(icon)
        local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
        cooldown:SetAllPoints(icon)
        cooldown:SetReverse(true)
        cooldown:SetDrawBling(false)
        cooldown:SetDrawEdge(false)
        button:SetDurationCooldown(cooldown)
        local top = CreateFrame("Frame", nil, button)
        top:SetAllPoints()
        top:SetFrameLevel(cooldown:GetFrameLevel() + 1)
        local count = top:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
        count:SetPoint("BOTTOMRIGHT", -2, 2)
        button:SetApplicationCount(count)
        local active = ns.BuffBar.ActiveGlow(button, top)
        -- The loop follows a frame of the addon's own round the anchor, so
        -- Fit sizes that and never the loop: a slot on your target holds
        -- secret auras, and the game then turns away any call on what's
        -- inside it (Squirt's 24 Dec screenshots: the loop stuck small).
        if active and active.loop then
            anchor.spread = anchor.spread or CreateFrame("Frame", nil, anchor)
            anchor.spread:SetPoint("CENTER")
            active.loop:ClearAllPoints()
            active.loop:SetAllPoints(anchor.spread)
        end
        PaintActive(active)
        -- The pop: from bigger and see-through to its size, as it shows.
        pcall(function()
            local pop = button:CreateAnimationGroup()
            local grow = pop:CreateAnimation("Scale")
            grow:SetScaleFrom(1.8, 1.8)
            grow:SetScaleTo(1, 1)
            grow:SetDuration(.25)
            grow:SetSmoothing("OUT")
            local fade = pop:CreateAnimation("Alpha")
            fade:SetFromAlpha(0)
            fade:SetToAlpha(1)
            fade:SetDuration(.15)
            button.AddAuraShownAnimation(button, pop)
        end)
        anchor.parts[#anchor.parts + 1] = { cooldown = cooldown, count = count, active = active }
    end
end

-- The container, made the first time it's needed: never in a fight.
local container
local slots = {} -- slot i's key, once added
local applied = {} -- slot i's buff IDs as told, to skip telling it again
local function Container()
    if container or InCombatLockdown() then return container end
    if not (CustomAuraContainerSlotDefaultOptions and ns.BuffBar and ns.BuffBar.Add) then return nil end
    local ok, made = pcall(function()
        local frame = CreateFrame("AuraContainer", nil, Holder(), "CustomAuraContainerTemplate")
        frame:SetPoint("CENTER")
        frame:SetSize(1, 1)
        frame:EnableMouse(false)
        frame:SetFrameLevel(Holder():GetFrameLevel() + 2)
        frame:SetEditModePreviewEnabled(false)
        frame:SetUnit("player")
        return frame
    end)
    if ok then container = made elseif not P.lastError then P.lastError = tostring(made) end
    return container
end

-- Purge on target's container, on your target, made the first time it's
-- ticked (never in a fight), with its one slot: a buff the game says you can
-- purge, off until then.
local purger, purgeOn
local PURGE_KEY = "p1"
local function Purger()
    if purger or InCombatLockdown() then return purger end
    if not (CustomAuraContainerSlotDefaultOptions and ns.BuffBar and ns.BuffBar.Add) then return nil end
    local ok, made = pcall(function()
        local frame = CreateFrame("AuraContainer", nil, Holder(), "CustomAuraContainerTemplate")
        frame:SetPoint("CENTER")
        frame:SetSize(1, 1)
        frame:EnableMouse(false)
        frame:SetFrameLevel(Holder():GetFrameLevel() + 2)
        frame:SetEditModePreviewEnabled(false)
        frame:SetUnit("target")
        ns.BuffBar.Add(frame, "AddAuraSlot", PURGE_KEY, "HELPFUL", { initializeFrame = ns.BuffBar.Guard(Look(Anchor("purge"), true)) })
        frame:SetAuraSlotCandidateFilters(PURGE_KEY, { isStealable = true })
        frame:SetAuraSlotEnabled(PURGE_KEY, false)
        return frame
    end)
    if ok then purger = made elseif not P.lastError then P.lastError = tostring(made) end
    return purger
end

-- (For the tests: the container, once made.)
function P:PurgeContainer()
    return purger
end

-- Debuffs on you's container, on you, made the first time one is ticked
-- (never in a fight), with a slot for each type, each off until ticked.
local watcher
local watchOn = {} -- each type's slot as last told: on or off
local function Watcher()
    if watcher or InCombatLockdown() then return watcher end
    if not (CustomAuraContainerSlotDefaultOptions and ns.BuffBar and ns.BuffBar.Add) then return nil end
    local ok, made = pcall(function()
        local frame = CreateFrame("AuraContainer", nil, Holder(), "CustomAuraContainerTemplate")
        frame:SetPoint("CENTER")
        frame:SetSize(1, 1)
        frame:EnableMouse(false)
        frame:SetFrameLevel(Holder():GetFrameLevel() + 2)
        frame:SetEditModePreviewEnabled(false)
        frame:SetUnit("player")
        for i, debuff in ipairs(P.DEBUFFS) do
            local key = "t" .. i
            ns.BuffBar.Add(frame, "AddAuraSlot", key, "HARMFUL", { initializeFrame = ns.BuffBar.Guard(Look(Anchor("debuff" .. i), true, true)) })
            frame:SetAuraSlotCandidateFilters(key, { includeDispelTypes = { [debuff.debuff] = true } })
            frame:SetAuraSlotEnabled(key, false)
        end
        return frame
    end)
    if ok then watcher = made elseif not P.lastError then P.lastError = tostring(made) end
    return watcher
end

-- (For the tests: the container, once made.)
function P:DebuffContainer()
    return watcher
end

local function Slot(i)
    if slots[i] then return slots[i] end
    local key = "a" .. i
    ns.BuffBar.Add(container, "AddAuraSlot", key, "HELPFUL", { initializeFrame = ns.BuffBar.Guard(Look(Anchor(i))) })
    container:SetAuraSlotEnabled(key, false)
    slots[i] = key
    return key
end

-- Sizes an anchor's alert: its loop (through the addon's own frame it
-- follows, Look), then its countdown, which the game can turn away.
local function Fit(anchor, size)
    anchor:SetSize(size, size)
    if anchor.spread then anchor.spread:SetSize(size * LOOP_SPREAD, size * LOOP_SPREAD) end
    for _, parts in ipairs(anchor.parts) do
        pcall(function() parts.cooldown:SetCountdownFont(ns.Style:Countdown(math.floor(size * .55))) end)
    end
end

-- A reactive ability's alert: the addon's own frame, the ability's picture,
-- the game's proc glow round it. Shown while usable (the frame) and off
-- cooldown (its inner frame), each from the game's answer as it is.
local function Reactive(i)
    local frame = Holder()
    local alert = frame.reactives[i]
    if alert then return alert end
    alert = CreateFrame("Frame", nil, frame)
    alert:EnableMouse(false)
    alert:SetSize(64, 64)
    local inner = CreateFrame("Frame", nil, alert)
    inner:SetAllPoints()
    alert.inner = inner
    alert.icon = inner:CreateTexture(nil, "ARTWORK")
    alert.icon:SetAllPoints()
    alert.icon:SetTexCoord(.08, .92, .08, .92)
    alert.top, alert.glows = inner, {}
    ns.UseGlow(alert, GlowStyle())
    alert:SetAlpha(0)
    frame.reactives[i] = alert
    return alert
end

local function Lit(alert)
    local id = alert.spellID
    if not id then return alert:SetAlpha(0) end
    local usable = C_Spell.IsSpellUsable and C_Spell.IsSpellUsable(id)
    if Open(usable) and usable == nil then return alert:SetAlpha(0) end
    if Open(usable) then
        local now = usable == true
        if now and not alert.was and ns.Get("procAlertSound") == true and P:On() then
            pcall(PlaySoundFile, ns.Pulse and ns.Pulse.SOUND_FILES[SOUND], ns.Get("pulseMaster") and "Master" or "SFX")
        end
        alert.was = now
        alert:SetAlpha(now and 1 or 0)
        if now then ns.SetGlow(alert, GlowStyle() ~= "off") end
    elseif alert.SetAlphaFromBoolean then
        alert:SetAlphaFromBoolean(usable, 1, 0)
        ns.SetGlow(alert, GlowStyle() ~= "off")
    end
    local duration = C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(id, true)
    if duration and alert.inner.SetAlphaFromBoolean then
        alert.inner:SetAlphaFromBoolean(ns.OnCooldown(id, duration), 0, 1)
    else
        alert.inner:SetAlpha(1)
    end
end

local hearing -- the reactive abilities' events, made the first time one is wanted
local function HearReactives(on)
    if not hearing then
        if not on then return end
        hearing = CreateFrame("Frame")
        hearing:SetScript("OnEvent", function()
            for _, alert in ipairs(Holder().reactives) do
                if alert.spellID then Lit(alert) end
            end
        end)
    end
    for _, event in ipairs({ "SPELL_UPDATE_USABLE", "SPELL_UPDATE_COOLDOWN", "PLAYER_TARGET_CHANGED", "ACTIONBAR_UPDATE_USABLE" }) do
        if on then hearing:RegisterEvent(event) else hearing:UnregisterEvent(event) end
    end
end

local starter -- P:Start's listener

-- Puts everything as the settings say: out of a fight only (a change asked
-- for in one waits for it to end).
function P:Apply()
    if not starter and self:On() then return self:Start() end
    if InCombatLockdown() then
        self.pending = true
        return
    end
    self.pending = nil
    local frame = Holder()
    self:Place()
    local on = self:On()
    local ticked = on and self:Ticked() or {}
    local size = ns.Get("procAlertSize") or 64
    if type(size) ~= "number" then size = 64 end
    local count = #ticked
    local spots, wide, high = self:Lay(ticked, size)
    frame:SetSize(math.max(size, wide), math.max(size, high))
    frame:SetShown(on or frame.moving == true)
    frame:EnableMouse(frame.moving == true) -- clicks only while you move it
    frame:EnableMouseWheel(frame.moving == true) -- and the wheel
    local auras, reactives, purge, debuffs, sizes = {}, {}, nil, {}, {}
    for i, proc in ipairs(ticked) do
        local x, y, own = spots[i].x, spots[i].y, spots[i].size
        if proc.debuff then
            debuffs[proc.debuff] = x
            sizes[proc.debuff] = { own, y }
        elseif proc.purge then
            purge = { proc = proc, x = x, y = y, size = own }
        elseif proc.reactive then
            reactives[#reactives + 1] = { proc = proc, x = x, y = y, size = own }
        else
            auras[#auras + 1] = { proc = proc, x = x, y = y, size = own }
        end
    end
    -- Purge on target: its slot on while ticked, in its spot in the row.
    if purge then Purger() end
    if purger then
        local anchor = Anchor("purge")
        anchor:ClearAllPoints()
        if purge then
            anchor:SetPoint("CENTER", frame, "CENTER", purge.x, purge.y)
            Fit(anchor, purge.size)
            for _, parts in ipairs(anchor.parts) do PaintActive(parts.active) end
        else
            anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", AWAY, AWAY)
        end
        if (purge ~= nil) ~= (purgeOn == true) then
            purgeOn = purge ~= nil
            quietUntil = GetTime() + 1
            purger:SetAuraSlotEnabled(PURGE_KEY, purgeOn)
        end
    end
    -- Debuffs on you: each type's slot on while ticked, in its spot in the row.
    if next(debuffs) then Watcher() end
    if watcher then
        for i, debuff in ipairs(self.DEBUFFS) do
            local anchor = Anchor("debuff" .. i)
            local x = debuffs[debuff.debuff]
            anchor:ClearAllPoints()
            if x then
                local own = sizes[debuff.debuff] or { size, 0 }
                anchor:SetPoint("CENTER", frame, "CENTER", x, own[2])
                Fit(anchor, own[1])
                for _, parts in ipairs(anchor.parts) do PaintActive(parts.active) end
            else
                anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", AWAY, AWAY)
            end
            if (x ~= nil) ~= (watchOn[i] == true) then
                watchOn[i] = x ~= nil
                quietUntil = GetTime() + 1
                watcher:SetAuraSlotEnabled("t" .. i, watchOn[i])
            end
        end
    end
    -- The buffs: a slot each, told its IDs.
    local wanted = {}
    if #auras > 0 then Container() end
    if container then
        for i, entry in ipairs(auras) do
            local key = Slot(i)
            local anchor = Anchor(i)
            anchor:ClearAllPoints()
            anchor:SetPoint("CENTER", frame, "CENTER", entry.x, entry.y)
            Fit(anchor, entry.size)
            for _, parts in ipairs(anchor.parts) do PaintActive(parts.active) end
            local ids = self:IDs(entry.proc)
            local sorted = {}
            for id in pairs(ids) do sorted[#sorted + 1] = id end
            table.sort(sorted)
            local signature = table.concat(sorted, ",")
            if applied[i] ~= signature then
                applied[i] = signature
                container:SetAuraSlotCandidateFilters(key, { includeSpellIDs = ids, isFromPlayerOrPlayerPet = true })
                container:SetAuraSlotEnabled(key, true)
            end
            if ns.Get("procAlertSound") == true then
                for _, id in ipairs(sorted) do wanted["player:" .. id] = SOUND end
            end
        end
        for i = #auras + 1, #slots do
            if applied[i] ~= "" then
                applied[i] = ""
                container:SetAuraSlotEnabled(slots[i], false)
            end
            local anchor = Anchor(i)
            anchor:ClearAllPoints()
            anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", AWAY, AWAY)
        end
    end
    if ns.BuffBar and ns.BuffBar.SetSounds then ns.BuffBar:SetSounds("alerts", wanted) end
    -- The reactive abilities: an alert each, for a rank you know.
    for i, entry in ipairs(reactives) do
        local alert = Reactive(i)
        alert:ClearAllPoints()
        alert:SetPoint("CENTER", frame, "CENTER", entry.x, entry.y)
        alert:SetSize(entry.size, entry.size)
        alert.spellID = self:Known(entry.proc.name)
        alert.icon:SetTexture(self:Art(entry.proc))
        ns.UseGlow(alert, GlowStyle())
        alert:Show()
        Lit(alert)
    end
    for i = #reactives + 1, #frame.reactives do
        frame.reactives[i].spellID = nil
        frame.reactives[i]:Hide()
    end
    HearReactives(#reactives > 0)
    self:Previews(ticked, size)
end

-- Each proc's size: its own while Each proc its own size is ticked and it
-- has one, else the alerts' Size.
function P:SizeOf(proc, size)
    if ns.Get("procAlertEach") == true then
        local own = ns.ProcSizes()[proc.name]
        if type(own) == "number" then return own end
    end
    return size
end

-- The row laid out: each proc's middle from the row's and its size, side by
-- side GAP apart, and the row's width and height. With Place and size each
-- proc on its own ticked, a proc you've dragged sits where you put it instead.
function P:Lay(list, size)
    local each = ns.Get("procAlertEach") == true and ns.ProcPlaces() or nil
    -- A proc dragged out of the row leaves it: the rest close up, and the
    -- row (the box you drag them all by) only holds them (Squirt, 30 Dec 2026).
    local spots, row, wide, high = {}, {}, 0, 0
    for i, proc in ipairs(list) do
        local own = self:SizeOf(proc, size)
        local place = each and each[proc.name]
        if place then
            spots[i] = { size = own, x = place.x, y = place.y }
        else
            spots[i] = { size = own, y = 0 }
            row[#row + 1] = spots[i]
        end
    end
    for i, spot in ipairs(row) do
        spot.x = wide + spot.size / 2
        wide = wide + spot.size + (i < #row and GAP or 0)
        high = math.max(high, spot.size)
    end
    for _, spot in ipairs(row) do spot.x = spot.x - wide / 2 end
    return spots, wide, high
end

-- Reset's question: a box of the addon's own in the middle of the screen,
-- in the /ccm window's confirm look, with Reset and Cancel.
local asker
function P:AskReset()
    local T = ns.Theme
    if not asker then
        asker = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        asker:SetSize(320, 112)
        asker:SetPoint("CENTER", 0, 120)
        asker:SetFrameStrata("FULLSCREEN_DIALOG")
        asker:EnableMouse(true)
        T:Flat(asker, T.PANEL, T.CONTROL_BORDER)
        local title = T:Text(asker, "GameFontHighlight")
        title:SetPoint("TOPLEFT", 14, -14)
        title:SetWidth(292)
        title:SetJustifyH("LEFT")
        title:SetText("Reset your proc alerts?")
        local detail = T:Text(asker, "GameFontHighlightSmall", T.MUTED)
        detail:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
        detail:SetWidth(292)
        detail:SetJustifyH("LEFT")
        detail:SetText("Every proc goes back in the row at the normal size.")
        local yes = T:Button(asker, "Reset", 90, 22)
        yes:SetPoint("BOTTOMRIGHT", -14, 14)
        yes.label:SetTextColor(T.WARN[1], T.WARN[2], T.WARN[3])
        local no = T:Button(asker, "Cancel", 90, 22)
        no:SetPoint("RIGHT", yes, "LEFT", -6, 0)
        yes:SetScript("OnClick", function()
            asker:Hide()
            P:ResetEach()
        end)
        no:SetScript("OnClick", function() asker:Hide() end)
        asker:Hide()
    end
    asker:Show()
end

-- Reset: every proc's own spot and size forgotten, all back in the row at Size.
function P:ResetEach()
    if InCombatLockdown() then return end
    for name in pairs(ns.ProcPlaces()) do ns.SetProcPlace(name, nil) end
    for name in pairs(ns.ProcSizes()) do ns.SetProcSize(name, nil) end
    self:Apply()
end

-- A proc's picture let go after a drag: its middle from the alerts' middle is its spot.
function P:Dropped(preview)
    preview:StopMovingOrSizing()
    local proc = preview.proc
    local frame = Holder()
    local x, y = preview:GetCenter()
    local cx, cy = frame:GetCenter()
    if proc and x and y and cx and cy then
        ns.SetProcPlace(proc.name, math.floor(x - cx + .5), math.floor(y - cy + .5))
    end
    self:Apply()
end

-- The mouse wheel while moving: bigger up, smaller down, 4 at a time; the
-- proc under the mouse alone with Each proc its own size ticked.
function P:Wheel(delta)
    if InCombatLockdown() then return end
    local limits, step = ns.PROC_SIZE, (delta > 0 and 4 or -4)
    local size = ns.Get("procAlertSize") or 64
    local function Within(value) return math.max(limits[1], math.min(limits[2], value)) end
    local frame = Holder()
    if ns.Get("procAlertEach") == true then
        for i, preview in ipairs(frame.previews) do
            local proc = frame.shownProcs and frame.shownProcs[i]
            if proc and preview:IsShown() and preview:IsMouseOver() then
                ns.SetProcSize(proc.name, Within(self:SizeOf(proc, size) + step))
                self:Apply()
                if ns.RefreshProcPage then ns.RefreshProcPage() end
                return
            end
        end
        return
    end
    ns.Set("procAlertSize", Within(size + step))
    self:Apply()
    if ns.RefreshProcPage then ns.RefreshProcPage() end
end

-- While moving: every ticked proc's picture in its spot, to see the row.
function P:Previews(ticked, size)
    local frame = Holder()
    local moving = frame.moving == true
    local shown = moving and ticked or {}
    if moving and #shown == 0 then
        -- (Nothing ticked yet: one stand-in, so there's something to drag.)
        shown = { self:List()[1] or { name = "?", ids = {} } }
    end
    size = type(size) == "number" and size or ns.Get("procAlertSize") or 64
    local spots = self:Lay(shown, size)
    frame.shownProcs = shown
    local each = ns.Get("procAlertEach") == true
    for i, proc in ipairs(shown) do
        local preview = frame.previews[i]
        if not preview then
            -- A frame of its own, so with Place and size each proc on its own
            -- ticked it drags by itself. It's only shown while they move.
            preview = CreateFrame("Frame", nil, frame)
            preview:SetFrameLevel(frame:GetFrameLevel() + 5)
            preview:SetMovable(true)
            preview:SetClampedToScreen(true)
            preview:RegisterForDrag("LeftButton")
            preview.tex = preview:CreateTexture(nil, "OVERLAY")
            preview.tex:SetAllPoints()
            preview.tex:SetTexCoord(.08, .92, .08, .92)
            preview:SetScript("OnDragStart", function(self) self:StartMoving() end)
            preview:SetScript("OnDragStop", function(self) P:Dropped(self) end)
            preview:SetScript("OnMouseUp", function(self, button)
                if button == "RightButton" then P:Move(false) end
            end)
            preview:SetScript("OnMouseWheel", function(_, delta) P:Wheel(delta) end)
            preview:EnableMouse(false)
            preview:EnableMouseWheel(false)
            frame.previews[i] = preview
        end
        preview.proc = proc
        preview:ClearAllPoints()
        preview:SetPoint("CENTER", frame, "CENTER", spots[i].x, spots[i].y)
        preview:SetSize(spots[i].size, spots[i].size)
        preview.tex:SetTexture(self:Art(proc))
        -- The mouse only while dragging one at a time; else the row drags whole.
        preview:EnableMouse(moving and each)
        preview:EnableMouseWheel(moving and each)
        preview:Show()
    end
    for i = #shown + 1, #frame.previews do
        frame.previews[i]:EnableMouse(false)
        frame.previews[i]:EnableMouseWheel(false)
        frame.previews[i]:Hide()
    end
    if not frame.back then
        frame.back = frame:CreateTexture(nil, "BACKGROUND")
        frame.back:SetPoint("TOPLEFT", -8, 8)
        frame.back:SetPoint("BOTTOMRIGHT", 8, -8)
        frame.back:SetColorTexture(0, 0, 0, .55)
        frame.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        frame.hint:SetPoint("TOP", frame, "BOTTOM", 0, -12)
        frame.hint:SetText("Drag to move. Scroll to resize. Right-click to finish.")
        frame.hint:SetJustifyH("CENTER")
        -- Named over it as the others are while they move (Squirt, 29 Dec 2026).
        frame.title = ns.Theme:Heading(frame, "Proc alerts")
        frame.title:SetPoint("BOTTOM", frame.back, "TOP", 0, 6)
        -- Each proc its own size, here while they move too (Squirt, 29 Dec 2026),
        -- the same setting as the page's tick. Hidden while locked: no clicks then.
        local each = ns.Theme:Check(frame, "Place and size each icon", function(self)
            ns.Set("procAlertEach", self:GetChecked())
            P:Apply()
            if ns.RefreshProcPage then ns.RefreshProcPage() end
        end)
        each:SetPoint("TOP", frame.hint, "BOTTOM", -60, -6)
        each:SetSize(18 + (each.text:GetStringWidth() or 0), 16)
        frame.each = each
        -- Reset (Squirt, 30 Dec 2026): every proc back in the row at Size.
        local reset = ns.Theme:Button(frame, "Reset", 54, 18)
        reset:SetPoint("LEFT", each, "RIGHT", 12, 0)
        -- Asked first, in a box of its own (Squirt, 30 Dec 2026).
        reset:SetScript("OnClick", function() P:AskReset() end)
        frame.reset = reset
    end
    frame.back:SetShown(moving)
    frame.hint:SetShown(moving)
    frame.title:SetShown(moving)
    frame.each:SetChecked(ns.Get("procAlertEach") == true)
    frame.each:SetShown(moving)
    frame.reset:SetShown(moving)
    if not moving and asker then asker:Hide() end
end

-- Move the alerts (its page): the row shown with its pictures, to drag. The
-- /ccm window gets out of the way (it sat over them: Squirt, 23 Dec) and
-- comes back on this page once you right-click to finish, as the DoTs list's
-- move does.
function P:Move(on)
    if InCombatLockdown() then return end
    local frame = Holder()
    local was = frame.moving
    frame.moving = on and true or nil
    frame:EnableMouse(on and true or false)
    frame:EnableMouseWheel(on and true or false)
    if frame.moveButton then frame.moveButton:SetText(on and "Done" or "Move the alerts") end
    self:Apply()
    -- With Unlock all on, the window stays the small strip it is.
    local all = ns.AllUnlocked and ns.AllUnlocked()
    if on and ns.window and not all then ns.window:Hide() end
    if was and not on and not all and ns.ShowWindow and not (ns.window and ns.window:IsShown()) then
        ns.ShowWindow()
        if ns.window and ns.window.pages and ns.window.pages.procs then ns.window:Select("procs") end
    end
end

-- Unlock all (Window.lua): the row out to drag with everything else, while
-- the alerts are on; locked again with the rest.
function P:MoveAll(on)
    local moving = holder ~= nil and holder.moving == true
    if on and self:On() and not moving then
        self:Move(true)
    elseif not on and moving then
        self:Move(false)
    end
end

-- Starts as you log in (Core.lua), and again after a fight if a change
-- waited or your spells changed: the listener made only once the alerts are on (starter, above P:Apply).
function P:Start()
    if not starter then
        if not self:On() then return end
        starter = CreateFrame("Frame")
        starter:RegisterEvent("PLAYER_REGEN_ENABLED")
        starter:RegisterEvent("SPELLS_CHANGED")
        starter:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_ENABLED" and not P.pending then return end
            P:Apply()
        end)
    end
    self:Apply()
end
