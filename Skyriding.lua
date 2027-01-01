-- The Skyriding bar (retail only; Squirt, 1 Jan 2027: "its own section, and
-- when you do Unlock all you can move it"): a row of your Skyriding
-- abilities that shows only while you're on a Skyriding mount, with their
-- cooldowns and charges, in the order you pick on its page
-- (SkyridingPage.lua). Its own frame, not a bar of Bars.lua's: it never
-- touches Blizzard's frames. Moved and sized from its page or Unlock all
-- (Window.lua MOVERS), as the proc alerts are. On Forever there's no
-- Skyriding, and this file does nothing.
local _, ns = ...

local S = {}
ns.Skyriding = S

-- Surge Forward: its spellbook subtext ("Skyriding", in your language) marks
-- every Skyriding ability (12.1.7 tables: there's no Skyriding skill line).
local ANCHOR = 372608
-- If the game gives no subtext: the abilities themselves (12.1.7 IDs).
local FALLBACK = { 372608, 372610, 361584, 403092, 425782, 418592, 374990 }
local DEFAULT_Y = -160 -- under your character, from the middle of the screen

local holder, listener

local function Open(value)
    return not (issecretvalue and issecretvalue(value))
end

-- Whether this game has Skyriding at all.
function S:Available()
    return ns.RETAIL == true and C_PlayerInfo ~= nil and type(C_PlayerInfo.GetGlidingInfo) == "function"
end

function S:On()
    return self:Available() and ns.Get("skyriding") == true
end

-- Whether you're on a Skyriding mount where you can skyride now.
function S:Gliding()
    local ok, _, canGlide = pcall(C_PlayerInfo.GetGlidingInfo)
    return ok and Open(canGlide) and canGlide == true
end

-- Every Skyriding ability you know, in your spellbook's order: those whose
-- subtext is Surge Forward's, never a passive.
function S:Known()
    local out, seen = {}, {}
    local function Take(id)
        if type(id) == "number" and not seen[id] and IsPlayerSpell and IsPlayerSpell(id)
            and not (C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(id)) then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    local mark = C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(ANCHOR)
    local book, bank = C_SpellBook, Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    if type(mark) == "string" and mark ~= "" and book and book.GetNumSpellBookSkillLines then
        for line = 1, book.GetNumSpellBookSkillLines() or 0 do
            local info = book.GetSpellBookSkillLineInfo(line)
            if info and not info.shouldHide then
                local first = (info.itemIndexOffset or 0) + 1
                for index = first, (info.itemIndexOffset or 0) + (info.numSpellBookItems or 0) do
                    local item = book.GetSpellBookItemInfo(index, bank)
                    local id = item and (item.spellID or item.actionID)
                    if item and item.subName == mark then Take(id) end
                end
            end
        end
    end
    for _, id in ipairs(FALLBACK) do Take(id) end
    return out
end

-- The bar's abilities: the ones picked on its page, in that order, that you
-- still know; with none picked, every one you know.
function S:Spells()
    local known, set = self:Known(), {}
    for _, id in ipairs(known) do set[id] = true end
    local picked = ns.SkySpells()
    if not picked then return known end
    local out = {}
    for _, id in ipairs(picked) do
        if set[id] then out[#out + 1] = id end
    end
    return out
end

-- Its frame, made the first time it's wanted: dragged while moving, the
-- wheel sizing it, a right-click finishing.
local function Holder()
    if holder then return holder end
    holder = CreateFrame("Frame", "FECMSkyriding", UIParent)
    holder:SetSize(40, 40)
    holder:SetFrameStrata("MEDIUM")
    holder:SetFrameLevel(20)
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
        ns.SetSkySpot(math.floor(x * scale - cx + .5), math.floor(y * scale - cy + .5))
        S:Place()
    end)
    holder:SetScript("OnMouseUp", function(self, button)
        if self.moving and button == "RightButton" then S:Move(false) end
    end)
    holder:SetScript("OnMouseWheel", function(self, delta)
        if not self.moving or InCombatLockdown() then return end
        local limits = ns.SKY_SIZE
        ns.Set("skyridingSize", math.max(limits[1], math.min(limits[2], (ns.Get("skyridingSize") or 40) + (delta > 0 and 2 or -2))))
        S:Apply()
        if ns.RefreshSkyPage then ns.RefreshSkyPage() end
    end)
    -- (Off again after the handlers: the game turns the mouse on with them.)
    holder:EnableMouse(false)
    holder:EnableMouseWheel(false)
    holder.icons = {}
    local back = holder:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", -8, 8)
    back:SetPoint("BOTTOMRIGHT", 8, -8)
    back:SetColorTexture(0, 0, 0, .55)
    holder.back = back
    local hint = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOP", holder, "BOTTOM", 0, -12)
    hint:SetText("Drag to move. Scroll to resize. Right-click to finish.")
    holder.hint = hint
    local title = ns.Theme:Heading(holder, "Skyriding")
    title:SetPoint("BOTTOM", back, "TOP", 0, 6)
    holder.title = title
    return holder
end

function S:Place()
    local frame = Holder()
    local x, y = ns.SkySpot()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x or 0, y or DEFAULT_Y)
end

-- One icon: its art, the cooldown's sweep, and for a spell with charges
-- (Surge Forward, Skyward Ascent) how many are left and the recharge as an
-- edge only, as the bars show charges (Bars.lua Charges).
local function Icon(i)
    local frame = Holder()
    local icon = frame.icons[i]
    if icon then return icon end
    icon = CreateFrame("Frame", nil, frame)
    icon:EnableMouse(false)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetAllPoints()
    ns.Style:Zoom(icon.texture)
    icon.cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.cooldown:SetAllPoints(icon.texture)
    icon.cooldown:SetDrawBling(false)
    icon.recharge = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.recharge:SetAllPoints(icon.texture)
    icon.recharge:SetDrawSwipe(false)
    icon.recharge:SetDrawEdge(true)
    icon.recharge:SetDrawBling(false)
    icon.recharge:SetHideCountdownNumbers(true)
    local top = CreateFrame("Frame", nil, icon)
    top:SetAllPoints()
    top:SetFrameLevel(icon.recharge:GetFrameLevel() + 1)
    icon.count = top:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    icon.count:SetPoint("BOTTOMRIGHT", -1, 1)
    icon.decor = ns.Style:Decor(icon, icon)
    frame.icons[i] = icon
    return icon
end

-- Each icon's cooldown and charges, as the game hands them over (secret in
-- a fight: passed on as they are, never read here).
function S:Refresh()
    if not holder then return end
    for _, icon in ipairs(holder.icons) do
        local id = icon:IsShown() and icon.spellID
        if id then
            local duration = C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(id, true)
            if duration then
                icon.cooldown:SetCooldownFromDurationObject(duration)
                icon.texture:SetDesaturated(ns.OnCooldown(id, duration))
            else
                icon.cooldown:Clear()
                icon.texture:SetDesaturated(false)
            end
            local info = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(id)
            local most = info and info.maxCharges
            if Open(most) and type(most) == "number" and most > 1 then
                icon.count:SetText(info.currentCharges)
                local recharge = C_Spell.GetSpellChargeDuration and C_Spell.GetSpellChargeDuration(id)
                if recharge then icon.recharge:SetCooldownFromDurationObject(recharge) else icon.recharge:Clear() end
            else
                icon.count:SetText("")
                icon.recharge:Clear()
            end
        end
    end
end

-- Shown while on and you can skyride, or while being moved.
function S:UpdateShown()
    if not holder then return end
    holder:SetShown(self:On() and (holder.moving == true or self:Gliding()))
end

-- Lays the row out: your abilities in order, at the size and spacing picked.
function S:Apply()
    if not self:On() then
        if holder then
            if holder.moving then self:Move(false) end
            holder:Hide()
        end
        return
    end
    local frame = Holder()
    self:Place()
    local spells = self:Spells()
    local size = ns.Get("skyridingSize") or 40
    local gap = ns.Get("skyridingSpacing") or 4
    local count = math.max(1, #spells)
    -- The Look page's border and shadow, round each icon whichever way
    -- they're picked (each icon, or the whole bar), as on the Totems bar.
    local border, shadow = ns.Style:DecorFor("icon", true)
    local boxed, shaded = ns.Style:DecorFor("bar", true)
    border, shadow = border or boxed, shadow or shaded
    frame:SetSize(count * size + (count - 1) * gap, size)
    for i, id in ipairs(spells) do
        local icon = Icon(i)
        icon.spellID = id
        icon:SetSize(size, size)
        icon:ClearAllPoints()
        icon:SetPoint("LEFT", frame, "LEFT", (i - 1) * (size + gap), 0)
        icon.texture:SetTexture(C_Spell.GetSpellTexture(id))
        icon.cooldown:SetCountdownFont(ns.Style:Countdown(size))
        icon.count:SetFontObject(ns.Style:Count(size))
        ns.Style:ShowDecor(icon.decor, border, shadow)
        icon:Show()
    end
    for i = #spells + 1, #frame.icons do
        frame.icons[i].spellID = nil
        frame.icons[i]:Hide()
    end
    local moving = frame.moving == true
    frame.back:SetShown(moving)
    frame.hint:SetShown(moving)
    frame.title:SetShown(moving)
    self:Refresh()
    self:UpdateShown()
end

-- Move it (its page): shown to drag, the window out of the way, back on
-- the page after a right-click finishes, as the proc alerts' move does.
function S:Move(on)
    if InCombatLockdown() then return end
    local frame = Holder()
    local was = frame.moving
    frame.moving = on and true or nil
    frame:EnableMouse(on and true or false)
    frame:EnableMouseWheel(on and true or false)
    if frame.moveButton then frame.moveButton:SetText(on and "Done" or "Move the bar") end
    self:Apply()
    local all = ns.AllUnlocked and ns.AllUnlocked()
    if on and ns.window and not all then ns.window:Hide() end
    if was and not on and not all and ns.ShowWindow and not (ns.window and ns.window:IsShown()) then
        ns.ShowWindow()
        if ns.window and ns.window.pages and ns.window.pages.skyriding then ns.window:Select("skyriding") end
    end
end

-- Unlock all (Window.lua): out to drag with everything else while it's on.
function S:MoveAll(on)
    local moving = holder ~= nil and holder.moving == true
    if on and self:On() and not moving then
        self:Move(true)
    elseif not on and moving then
        self:Move(false)
    end
end

-- Hears what it needs only while on: cooldowns and charges, whether you can
-- skyride, and your spellbook changing.
local function Hear(on)
    if not listener then
        if not on then return end
        listener = CreateFrame("Frame")
        listener:SetScript("OnEvent", function(_, event)
            if event == "SPELL_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_CHARGES" then
                S:Refresh()
            elseif event == "SPELLS_CHANGED" then
                if not InCombatLockdown() then S:Apply() end
            else
                S:UpdateShown()
                S:Refresh()
            end
        end)
    end
    for _, event in ipairs({ "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "SPELLS_CHANGED", "PLAYER_CAN_GLIDE_CHANGED",
        "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
        if on then pcall(listener.RegisterEvent, listener, event) else listener:UnregisterEvent(event) end
    end
end

-- Turned on or off, or a setting changed (its page): heard and laid out.
function S:Changed()
    Hear(self:On())
    self:Apply()
end

-- At login (Core.lua): nothing made unless it's on.
function S:Start()
    if not self:Available() then return end
    Hear(self:On())
    if self:On() then self:Apply() end
end
