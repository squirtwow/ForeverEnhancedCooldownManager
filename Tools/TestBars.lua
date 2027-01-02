-- Run the actual bars files (Core, Style, Spells, Buffs, Bars, the window) against a
-- mock game: spellbook ranks, secret cooldowns in combat, usable and range
-- tints, showing and hiding, dragging, settings kept over a reload, and the panel.
local checks = 0
local SECRET -- the tests' own secret, made with the mock game's below
-- Also fails on a secret the addon misused since the last check (below), even
-- one its own pcall kept quiet, and on a widget method Forever lacks that the
-- addon looked for. Secrets match secrets: SECRET stands for any.
local function Equal(actual, expected, label)
    checks = checks + 1
    if SecretMisuse[1] then error(label .. ": the addon misused a secret before this check: " .. SecretMisuse[1], 2) end
    if WidgetMisses[1] then error(label .. ": the addon looked for a method Forever lacks before this check: " .. WidgetMisses[1], 2) end
    if IsSecret(actual) or IsSecret(expected) then
        assert(IsSecret(actual) and IsSecret(expected) and (rawequal(actual, expected) or rawequal(expected, SECRET)
            or rawequal(actual, SECRET)), label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
        return
    end
    assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

-- Mock frames -----------------------------------------------------------------------

local S = setmetatable({}, { __mode = "k" })
local objects = {} -- everything created, newest last
local Proto = {}
local frames = {}

-- Like the game: each kind of widget has only the methods Forever gives it,
-- and its template's (Tools/WidgetMethods.lua, made from Forever's widget
-- API docs and the templates' Lua mixins). Any other capitalised name is nil,
-- as in the game, and one an addon file looks for is noted in WidgetMisses
-- (its file and line), so a call to a method Forever lacks (a retail-only one,
-- or a typo) fails the next check, even inside the addon's own pcall or an
-- `if x.Method then`. Blizzard's frames the tests stand in for get their Lua
-- methods by name in S[frame].mixin. (Globals: this file's main chunk is at
-- Lua's 200 locals.)
do
    local list = dofile("Tools/WidgetMethods.lua")
    local function Into(set, names) for name in names:gmatch("%S+") do set[name] = true end return set end
    local kinds, templates = {}, {}
    for kind, apis in pairs(list.kinds) do
        kinds[kind] = {}
        for api in apis:gmatch("%S+") do Into(kinds[kind], assert(list.apis[api], api)) end
    end
    for name, names in pairs(list.templates) do templates[name] = Into({}, names) end
    local blizzard = {}
    for name, names in pairs(list.blizzard) do blizzard[name] = Into({}, names) end
    -- One of Blizzard's own frames a test stands in for: its Lua methods too.
    function Blizzard(frame, name)
        S[frame].mixin = assert(blizzard[name], "the mock game has no " .. name .. ": add it to Tools/GenerateWidgetMethods.mjs")
        return frame
    end
    WidgetMisses = {}
    -- Methods an addon file looks for on purpose and does without where a
    -- frame lacks them: Skin.lua's Read finds these getters of Blizzard's
    -- cooldown items on them, and none on the window's sample Tracked Bar.
    -- DotsBand.lua's are mostly keys rather than methods: the shapes
    -- Blizzard's target frame and its nameplates have had
    -- (HealthBarsContainer.healthBar, Portrait, UnitFrame), not all of which
    -- this client's own frames have. Its search tries each shape and takes
    -- whichever one the frame really has, so a frame without one answers
    -- nothing rather than being noted a miss. GetStatusBarTexture is in the
    -- list for the same reason: finding a health bar on a nameplate another
    -- addon has restyled means asking each of the plate's own children whether
    -- it is a status bar at all, and most of them are not.
    local LOOKS = { ["Skin.lua GetBaseSpellID"] = true, ["Skin.lua GetEquipSlot"] = true,
        ["DotsBand.lua HealthBarsContainer"] = true, ["DotsBand.lua Portrait"] = true,
        ["DotsBand.lua UnitFrame"] = true, ["DotsBand.lua GetStatusBarTexture"] = true }
    -- The first Lua code up the stack past WidgetHas and the widget's
    -- __index, if it's an addon file's: its file and line.
    local function Addon(key)
        for level = 4, 40 do
            local info = debug.getinfo(level, "Sl")
            if not info then return nil end
            if info.what ~= "C" and info.what ~= "J" then
                local source = info.source or ""
                if source:sub(1, 1) == "@" and not source:find("Tools", 1, true)
                    and not LOOKS[source:sub(2) .. " " .. key] then
                    return source:sub(2) .. ":" .. tostring(info.currentline)
                end
                return nil
            end
        end
    end
    function WidgetKind(kind)
        assert(kinds[kind], "the mock game has no " .. tostring(kind) .. " widgets: add them to Tools/GenerateWidgetMethods.mjs")
    end
    function WidgetTemplate(template)
        for name in tostring(template):gmatch("[^,%s]+") do
            assert(templates[name], "the mock game has no " .. name .. ": add it to Tools/GenerateWidgetMethods.mjs")
        end
    end
    -- Whether a widget has the method: its kind's, its template's or, for
    -- Blizzard's frames, their own Lua ones. A miss by an addon file is noted.
    function WidgetHas(s, key)
        if kinds[s.kind][key] or (s.mixin and s.mixin[key]) then return true end
        for name in (s.frameTemplate or ""):gmatch("[^,%s]+") do
            if templates[name][key] then return true end
        end
        local at = Addon(key)
        if at then WidgetMisses[#WidgetMisses + 1] = at .. ": Forever has no " .. s.kind .. ":" .. key end
        return false
    end
end

local function New(kind, parent)
    WidgetKind(kind)
    local obj = {}
    S[obj] = { kind = kind, parent = parent, shown = true, last = {}, scripts = {}, events = {}, points = {},
        width = 0, height = 0, alpha = 1 }
    objects[#objects + 1] = obj
    -- Each frame knows the frames inside it (not its textures and text,
    -- which have no OnShow or OnHide), so showing or hiding it reaches them.
    if parent and S[parent] and kind ~= "Texture" and kind ~= "FontString" then
        local kids = S[parent].kids
        if not kids then
            kids = {}
            S[parent].kids = kids
        end
        kids[#kids + 1] = obj
    end
    -- A method the mock doesn't model keeps its last call's arguments.
    setmetatable(obj, { __index = function(_, key)
        if type(key) ~= "string" or not key:match("^[A-Z]") or not WidgetHas(S[obj], key) then return nil end
        local method = Proto[key]
        if method then return method end
        return function(self, ...) S[self].last[key] = table.pack(...) end
    end })
    return obj
end

local function Last(obj, method, i) local call = S[obj].last[method]; return call and call[i or 1] end

local watched = setmetatable({}, { __mode = "k" })
-- Like the game: OnShow and OnHide run as a frame comes into sight or goes
-- out of it, for the frame and then every shown frame inside it, all inside
-- the code that showed or hid it. A frame shown or hidden inside a hidden
-- one changes quietly; its OnShow waits for that one to show.
local Toggled
do
    -- (The frame shown or hidden comes first; the rest stay shown
    -- themselves. One its own script just changed is left there.)
    local function Seen(self, v, first)
        local s = S[self]
        local script = s.scripts[v and "OnShow" or "OnHide"]
        if script then script(self) end
        local kids, still = s.kids, s.shown
        if first then still = s.shown == v end
        if not (kids and still) then return end
        for i = 1, #kids do
            local kid = kids[i]
            local k = S[kid]
            if k.shown and k.parent == self then Seen(kid, v) end
        end
    end
    function Toggled(self, v)
        local s = S[self]
        if watched[self] and InCombatLockdown() and s.shown ~= v then s.combatToggle = true end
        if s.shown == v then return end
        local parent = s.parent
        local inSight = parent == nil or S[parent] == nil or parent:IsVisible()
        s.shown = v
        if inSight then Seen(self, v, true) end
    end
end
-- Moved into another frame: it follows that one's showing and hiding now.
function Proto:SetParent(parent)
    local s = S[self]
    assert(not s.handed, "a region an aura icon's animation animates moved")
    s.last.SetParent = table.pack(parent)
    local old = s.parent and S[s.parent]
    if old and old.kids then
        for i = #old.kids, 1, -1 do
            if old.kids[i] == self then table.remove(old.kids, i) end
        end
    end
    s.parent = parent
    if parent and S[parent] then
        S[parent].kids = S[parent].kids or {}
        table.insert(S[parent].kids, self)
    end
end

-- The game has this and the mock did not, so anything that hangs itself off
-- a frame's parent fell back to the frame instead and the suite passed a
-- path it had never run (27 Nov 2026: the DoTs band moved off the health bar
-- because a unit frame addon sets that bar to no opacity, and the test for
-- it could not tell the difference).
function Proto:GetParent() return S[self].parent end
function Proto:Show() Toggled(self, true) end
function Proto:Hide() Toggled(self, false) end
function Proto:SetShown(v) Toggled(self, v and true or false) end
function Proto:IsShown() return S[self].shown end
function Proto:SetScript(k, fn) S[self].scripts[k] = fn end
function Proto:GetScript(k) return S[self].scripts[k] end
-- Like the game: a hook runs after the script; setting a script drops hooks.
function Proto:HookScript(k, fn)
    local old = S[self].scripts[k]
    S[self].scripts[k] = function(...)
        if old then old(...) end
        fn(...)
    end
end
-- Like the game: the combat log is shut to addons on this client (seen in
-- game, 26 Nov 2026, build 1.60.1.71139), and registering for it is itself a
-- blocked action that puts a warning box on the player's screen. So the mock
-- game refuses it outright, and any attempt to register for it fails the
-- suite there and then rather than quietly working here and warning in game.
-- (A global: this file's main chunk is at Lua's 200 locals.)
function NoCombatLog(event)
    assert(event ~= "COMBAT_LOG_EVENT_UNFILTERED",
        "the combat log is shut on this client: registering for COMBAT_LOG_EVENT_UNFILTERED is a blocked action")
end
function Proto:RegisterEvent(e) NoCombatLog(e); S[self].events[e] = true end
function Proto:RegisterUnitEvent(e) NoCombatLog(e); S[self].events[e] = true end
function Proto:GetAlpha() return S[self].alpha end
function Proto:UnregisterAllEvents() S[self].events = {} end
function Proto:UnregisterEvent(e) S[self].events[e] = nil end
function Proto:CreateTexture() return New("Texture", self) end
-- Mask textures, and the masks on each texture, in the order added.
function Proto:CreateMaskTexture() return New("MaskTexture", self) end
function Proto:AddMaskTexture(mask)
    local s = S[self]
    s.masks = s.masks or {}
    table.insert(s.masks, mask)
end
function Proto:RemoveMaskTexture(mask)
    local masks = S[self].masks or {}
    for i = #masks, 1, -1 do if masks[i] == mask then table.remove(masks, i) end end
end
-- The font it starts in, as the game does: the template's.
function Proto:CreateFontString(_, _, template)
    local text = New("FontString", self)
    S[text].template = template
    return text
end
function Proto:SetText(t) S[self].text = t end
function Proto:GetText() return S[self].text end
function Proto:SetChecked(v) S[self].checked = v and true or false end
function Proto:GetChecked() return S[self].checked end
function Proto:SetPoint(...) table.insert(S[self].points, table.pack(...)) end
function Proto:ClearAllPoints() S[self].points = {} end
-- A status bar's fill texture, sized as the game sizes it: the share of the
-- way from its least to its most that its value stands at, across it or, with
-- a vertical orientation, up it. The value may be a secret, since the game
-- works that share out itself and an addon can't; the mock game, which is the
-- game here, looks behind one (Behind, with the secrets below). So may the
-- range: the DoTs band hands over your target's sealed max health as its most
-- and the plain damage still to come as its value, the other way round from
-- the Resource fill, and the game does that division too. A bar with no
-- texture of its own yet (a slider, say) has nothing to size.
-- (A global: this file's main chunk is at Lua's 200 locals.)
function BarFill(bar)
    local s = S[bar]
    local texture = s.barTexture
    if not texture then return end
    -- Unset is 0 to 1; a secret the mock game can look behind is the number
    -- behind it; a secret with none (a test's bare SECRET) leaves the fill
    -- empty, as it did before the range could be secret at all.
    local least = s.barMin == nil and 0 or Behind(s.barMin)
    local most = s.barMax == nil and 1 or Behind(s.barMax)
    local value = Behind(s.barValue)
    local share = 0
    if type(value) == "number" and type(most) == "number" and type(least) == "number" and most > least then
        share = math.max(0, math.min(1, (value - least) / (most - least)))
    end
    local fill = S[texture]
    if s.vertical then
        fill.width, fill.height = s.width or 0, (s.height or 0) * share
    else
        fill.width, fill.height = (s.width or 0) * share, s.height or 0
    end
end
function Proto:SetSize(w, h) S[self].width, S[self].height = w, h; BarFill(self) end
function Proto:GetSize() return S[self].width, S[self].height end
function Proto:SetWidth(w) S[self].width = w; BarFill(self) end
function Proto:SetHeight(h) S[self].height = h; BarFill(self) end
-- A status bar's range, value, orientation and fill texture: each kept as the
-- last call's arguments too, as every other method is.
function Proto:SetMinMaxValues(least, most)
    local s = S[self]
    s.last.SetMinMaxValues, s.barMin, s.barMax = table.pack(least, most), least, most
    BarFill(self)
end
function Proto:SetValue(value)
    local s = S[self]
    s.last.SetValue, s.barValue = table.pack(value), value
    BarFill(self)
end
function Proto:SetOrientation(way)
    local s = S[self]
    s.last.SetOrientation, s.vertical = table.pack(way), way == "VERTICAL"
    BarFill(self)
end
function Proto:SetStatusBarTexture(texture)
    local s = S[self]
    s.last.SetStatusBarTexture = table.pack(texture)
    s.barTexture = s.barTexture or New("Texture", self)
    BarFill(self)
end
-- Like the game: the bar's own fill texture, which it sizes itself, made the
-- first time it's asked for.
function Proto:GetStatusBarTexture()
    local s = S[self]
    s.barTexture = s.barTexture or New("Texture", self)
    return s.barTexture
end
function Proto:GetWidth() return S[self].width end
function Proto:GetHeight() return S[self].height end
function Proto:GetName() return S[self].name end
-- The frames inside it, as the game gives them: its textures and its text are
-- not children (they have no OnShow of their own either, which is why the mock
-- keeps them apart), and one moved into another frame goes with it.
function Proto:GetChildren()
    local kids = S[self].kids
    if not kids then return end
    return table.unpack(kids)
end
function Proto:GetVerticalScroll() return S[self].scroll or 0 end
function Proto:SetVerticalScroll(v) S[self].scroll = v end
function Proto:GetEffectiveScale() return 1 end
function Proto:SetBackdropBorderColor(r, g, b, a) S[self].border = { r, g, b, a } end
function Proto:SetTextColor(r, g, b) S[self].colour = { r, g, b } end
function Proto:SetShadowColor(r, g, b, a) S[self].shadow = a end
-- (Like the game: a region an animation handed to an aura icon animates
-- keeps its alpha the game's.)
function Proto:SetAlpha(a)
    assert(not S[self].handed, "the alpha of a region an aura icon's animation animates")
    S[self].alpha = a
end
-- Animations, as the game makes them: a group on a frame or texture (it's
-- that one's, not a frame inside it, so it isn't shown or hidden with it),
-- and the animations in it, each on the group's own frame or texture unless
-- given a target. Each group counts its plays.
function Proto:CreateAnimationGroup()
    local group = New("AnimationGroup")
    S[group].parent, S[group].anims, S[group].plays = self, {}, 0
    return group
end
function Proto:CreateAnimation(kind)
    assert(not S[self].handed, "an animation added to a group handed to an aura icon")
    local anim = New(kind)
    S[anim].parent = self
    table.insert(S[self].anims, anim)
    return anim
end
function Proto:GetAnimations() return table.unpack(S[self].anims) end
function Proto:SetTarget(target) S[self].target = target end
function Proto:GetTarget() local s = S[self]; return s.target or S[s.parent].parent end
function Proto:Play() local s = S[self]; s.plays, s.playing = (s.plays or 0) + 1, true end
function Proto:Stop() S[self].playing = false end
function Proto:IsPlaying() return S[self].playing == true end
function Proto:GetCenter() return S[self].cx, S[self].cy end
function Proto:GetFrameLevel() return 1 end
function Proto:GetStringWidth() return 40 end
-- Wrapped text: about six units a letter, twelve a line.
function Proto:GetStringHeight()
    local s = S[self]
    return math.max(1, math.ceil(#(s.text or "") * 6 / math.max(1, s.width))) * 12
end
function Proto:GetFont() return "font", 12, "" end
function Proto:Click() S[self].scripts.OnClick(self) end
function Proto:SetTexture(t) S[self].texture = t end
function Proto:SetVertexColor(r, g, b) S[self].tint = { r, g, b } end
function Proto:SetDesaturated(v) S[self].desaturated = v end
-- Like the game: the alpha for true, then for false (1 and 0 unless given).
-- A secret answer is kept as it is; a plain one sets the alpha it picks.
function Proto:SetAlphaFromBoolean(v, ifTrue, ifFalse)
    local s = S[self]
    s.alphaFrom, s.alphaIf = v, tostring(ifTrue) .. " " .. tostring(ifFalse)
    if type(v) == "boolean" and not IsSecret(v) then s.alpha = v and (ifTrue or 1) or (ifFalse or 0) end
end
-- A cooldown's countdown numbers, made the first time they're asked for.
function Proto:GetCountdownFontString() local s = S[self]; s.numbers = s.numbers or New("FontString", self); return s.numbers end
function Proto:IsMouseOver() return S[self].mouseOver == true end
-- Like the game: shown, and so is everything it sits in.
function Proto:IsVisible()
    local s = S[self]
    if not s.shown then return false end
    local parent = s.parent
    return parent == nil or S[parent] == nil or parent:IsVisible()
end
-- What a player sees (for the tests): shown, in shown frames, and not
-- see-through (its opacity times theirs). A bar gone right out is shown but
-- not in sight. (Global: TestBars' main chunk is at Lua's 200 locals.)
function InSight(frame)
    local alpha = 1
    while frame and S[frame] do
        local s = S[frame]
        if not s.shown then return false end
        alpha = alpha * (s.alpha or 1)
        frame = s.parent
    end
    return alpha > 0
end

local function Fire(event, ...)
    for _, f in ipairs(frames) do
        if S[f].events[event] and S[f].scripts.OnEvent then S[f].scripts.OnEvent(f, event, ...) end
    end
end

-- Game environment ------------------------------------------------------------------

-- Secrets, as the game keeps them in a fight. Like the game's: when the
-- addon's own code compares one, does sums with it, indexes, calls, measures
-- or iterates it, joins it into text or turns it into text, it errors
-- ("attempt to compare a secret number value"), and type() says what it
-- stands for, so a type check alone never gets past one. Each such use is
-- also noted (SecretMisuse, with the addon's file and line), so one inside
-- the addon's own pcall still fails the next check. The mock game and the
-- tests are the game's own code here, so they may look. Lua has no hook for
-- `if secret then` or `secret == plain`, so those two can't be caught.
-- SECRET is the tests' own: the mock game hands back its typed twin
-- (SECRETS.number, .boolean or .string) for what each API returns (Typed).
do
    local rawtype, kinds = type, setmetatable({}, { __mode = "k" })
    -- The first Lua code up the stack, past the game's own C functions ("J" in fengari)
    -- (tostring, string.format): the addon's (its file and line) or not.
    local function Addon()
        for level = 3, 40 do
            local info = debug.getinfo(level, "Sl")
            if not info then return nil end
            if info.what ~= "C" and info.what ~= "J" then
                local source = info.source or ""
                if source:sub(1, 1) == "@" and not source:find("Tools", 1, true) then
                    return source:sub(2) .. ":" .. tostring(info.currentline)
                end
                return nil
            end
        end
    end
    local function Kind(a, b) return kinds[a] or kinds[b] end
    local function Boom(verb, plain)
        return function(a, b)
            local at = Addon()
            if not at then return plain(a, b) end
            local message = "attempt to " .. verb .. " a secret " .. Kind(a, b) .. " value"
            SecretMisuse[#SecretMisuse + 1] = at .. ": " .. message
            error(message, 2)
        end
    end
    local function Same(a) return a end
    local META = { __metatable = false,
        __index = Boom("index", function() return nil end), __newindex = Boom("index", function() end),
        __call = Boom("call", function() error("the tests called a secret") end),
        __eq = Boom("compare", rawequal), __lt = Boom("compare", function() return false end),
        __le = Boom("compare", function() return false end),
        __concat = Boom("concatenate", function() return "secret" end), __len = Boom("get the length of", function() return 0 end),
        __tostring = Boom("turn into text", function() return "secret" end),
        __pairs = Boom("iterate", function() return next, {}, nil end) }
    for _, op in ipairs({ "add", "sub", "mul", "div", "mod", "pow", "unm", "idiv", "band", "bor", "bxor", "shl", "shr", "bnot" }) do
        META["__" .. op] = Boom("perform arithmetic on", function(a, b) return kinds[a] and a or b end)
    end
    local function Make(kind)
        local secret = setmetatable({}, META)
        kinds[secret] = kind
        return secret
    end
    SECRET = Make("table")
    SECRETS = { number = Make("number"), boolean = Make("boolean"), string = Make("string") }
    SecretMisuse = {}
    function IsSecret(v) return rawtype(v) == "table" and kinds[v] ~= nil end
    -- A secret number with a number behind it, for the sums the game does
    -- itself: your power, which the game keeps from an addon in and out of a
    -- fight but still measures a status bar's fill against (BarFill, above).
    -- The addon can no more read one of these than any other secret.
    local behind = setmetatable({}, { __mode = "k" })
    function SecretNumber(value)
        local secret = Make("number")
        behind[secret] = value
        return secret
    end
    -- The number behind a secret for the mock game's own sums, nothing for a
    -- secret with none, and a plain value as it is.
    function Behind(v)
        if rawtype(v) == "table" and kinds[v] then return behind[v] end
        return v
    end
    -- What an API hands back for a value the test set: SECRET as the kind it returns.
    function Typed(kind, v)
        if rawequal(v, SECRET) then return SECRETS[kind] end
        return v
    end
    _G.type = function(v)
        if rawtype(v) == "table" and kinds[v] then return kinds[v] end
        return rawtype(v)
    end
end
local book, usable, noMana, range, active, target, cvars, printed
local hostile = true -- whether the target can be attacked
local cooldownCalls, lockdown, containers, containerCallsInCombat
local trinket, trinketCooldown, bagItems, itemCooldown, itemCount
local ammo, ammoCount -- the equipped ammunition and how many you carry
local bindings, cvarOn, reloads, timers
-- Your action bars: what each slot holds, the key on each binding, macros,
-- how many slots have been read, and the main bar's page and bonus bar.
local actionSlots, keyOf, macroSpells, macroItems, actionReads, actionPage, bonusIndex
local prdOn = true -- Blizzard's Personal Resource Display switched on
local clock = 100 -- the game's time in seconds, for the cast bar
-- Who is logged in: a GUID tells characters apart, even with the same name.
local character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }

local function Book(ranks)
    -- Two tabs: General (Attack), Balance (Moonfire ranks, Wrath, a passive,
    -- a future spell) and Arms (Overpower).
    book = {
        { name = "General", items = { { name = "Attack", spellID = 6603 },
            { name = "Walk on Air", subName = "Racial", spellID = 1259416, iconID = 1 } } },
        { name = "Balance", items = {
            { name = "Moonfire", subName = "Rank 1", spellID = 8921, iconID = 136096 },
            { name = "Moonfire", subName = "Rank 2", spellID = 8924, iconID = 136096 },
            { name = "Wrath", subName = "Rank 1", spellID = 5176, iconID = 136006 },
            { name = "Thorns", subName = "Rank 1", spellID = 467, iconID = 136104 },
            { name = "Thorns", subName = "Rank 2", spellID = 782, iconID = 136104 },
            { name = "Natural Weapons", spellID = 16902, isPassive = true },
            { name = "Starfire", spellID = 2912, future = true },
        } },
        { name = "Arms", items = { { name = "Overpower", subName = "Rank 1", spellID = 7384, iconID = 132223 } } },
    }
    if ranks then table.insert(book[2].items, 3, { name = "Moonfire", subName = "Rank 3", spellID = 8925, iconID = 136096 }) end
end

local function Environment(keepCVars)
    frames, printed, cooldownCalls = {}, {}, {}
    usable, noMana, range, active, target = {}, {}, {}, false, false
    lockdown, containers, containerCallsInCombat = false, {}, 0
    -- Blizzard's aura container code run inside the addon's (below), and
    -- whether its icons take shown animations (all of them, unless a test says).
    ContainerRuns, ShownAnimations = {}, nil
    bindings, cvarOn, reloads, timers = {}, true, 0, {}
    _G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    actionSlots, keyOf, macroSpells, macroItems, actionReads, actionPage, bonusIndex = {}, {}, {}, {}, 0, 1, nil
    _G.GetActionInfo = function(slot)
        actionReads = actionReads + 1
        local a = actionSlots[slot]
        if a then return a[1], a[2], a[3] end
    end
    _G.GetBindingKey = function(binding) return keyOf[binding] end
    _G.GetMacroSpell = function(i) return macroSpells[i] end
    _G.GetMacroItem = function(i) local id = macroItems[i]; if id then return "Item", "|Hitem:" .. id .. "::|h[Item]|h" end end
    _G.C_ActionBar = { GetActionBarPage = function() return actionPage end, HasBonusActionBar = function() return bonusIndex ~= nil end,
        GetBonusBarIndex = function() return bonusIndex end, HasVehicleActionBar = function() return false end,
        HasOverrideActionBar = function() return false end, HasTempShapeshiftActionBar = function() return false end }
    _G.GetCursorPosition = function() return 0, 0 end
    _G.GetCursorInfo = function() end -- nothing picked up
    _G.ClearCursor = function() end
    _G.ReloadUI = function()
        assert(not lockdown, "blocked ReloadUI in combat")
        assert(S[FECMFrame].shown, "window hidden before reload")
        reloads = reloads + 1
    end
    _G.RAID_CLASS_COLORS = { DRUID = { r = 1, g = .49, b = .04 } }
    _G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    _G.C_Texture = { GetAtlasInfo = function(atlas) if atlas == "classicon-druid" then return {} end end }
    trinket, trinketCooldown, bagItems, itemCooldown, itemCount = nil, { 0, 0, 1 }, {}, { 0, 0, 1 }, {}
    ammo, ammoCount = nil, 0
    _G.INVSLOT_AMMO = 0
    _G.GetInventoryItemID = function(_, slot)
        if slot == 0 then return ammo end
        if slot == 18 then return RangedWorn end -- (a global: this file's main chunk is at Lua's 200 locals)
        return slot == 13 and trinket or nil
    end
    _G.GetInventoryItemLink = function(_, slot)
        if slot == 0 then return "|cffffffff|Hitem:" .. tostring(ammo) .. "|h[Rough Arrow]|h|r" end
        return "|cff1eff00|Hitem:" .. tostring(trinket) .. "|h[Lucky Charm]|h|r"
    end
    _G.GetInventoryItemCount = function(_, slot) assert(slot == 0); return Typed("number", ammoCount) end
    _G.GetInventoryItemTexture = function() return 777 end
    _G.GetInventoryItemCooldown = function(_, slot)
        assert(slot == 13)
        return Typed("number", trinketCooldown[1]), Typed("number", trinketCooldown[2]), Typed("number", trinketCooldown[3])
    end
    _G.C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and #bagItems or 0 end,
        GetContainerItemInfo = function(bag, slot) return bagItems[slot] end,
    }
    _G.C_Item = {
        GetItemSpell = function(id) return ({ [118] = "Healing Potion", [117] = "Food", [2698] = "Learning" })[id] end,
        -- Rough Arrow and Light Shot: projectiles (6), worn in the ammo slot.
        GetItemInfoInstant = function(id)
            local class = ({ [118] = { 0, 1 }, [117] = { 0, 5 }, [2698] = { 9, 0 }, [2512] = { 6, 2 }, [2516] = { 6, 3 },
                [5240] = { 2, 19 }, [2504] = { 2, 2 } })[id] -- (a wand and a bow)
                or { 15, 0 }
            return id, nil, nil, class[1] == 6 and "INVTYPE_AMMO" or "", nil, class[1], class[2]
        end,
        GetItemCooldown = function()
            return Typed("number", itemCooldown[1]), Typed("number", itemCooldown[2]), Typed("number", itemCooldown[3])
        end,
        GetItemCount = function(id) return Typed("number", itemCount[id] or 0) end,
        IsUsableItem = function() return true, false end,
        GetItemIconByID = function() return 888 end,
        GetItemNameByID = function(id) return id == 118 and "Minor Healing Potion" or nil end,
    }
    if not keepCVars then cvars = {} end
    Book(false)
    _G.Enum = { SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Spell = 1, FutureSpell = 2, Flyout = 3 },
        UnitAuraSoundTrigger = { Added = 0, ApplicationsIncreased = 1, Removed = 2 } }
    _G.C_SpellBook = {
        GetNumSpellBookSkillLines = function() return #book end,
        GetSpellBookSkillLineInfo = function(line)
            local offset = 0
            for i = 1, line - 1 do offset = offset + #book[i].items end
            return { name = book[line].name, itemIndexOffset = offset, numSpellBookItems = #book[line].items }
        end,
        GetSpellBookItemType = function(index) local item = FindItem(index); return item.future and 2 or 1 end,
        GetSpellBookItemInfo = function(index) return FindItem(index) end,
    }
    function FindItem(index)
        for _, line in ipairs(book) do
            if index <= #line.items then return line.items[index] end
            index = index - #line.items
        end
    end
    local duration = { IsActive = function() return Typed("boolean", active) end }
    -- Spells the game watches for range (EnableSpellRangeCheck, which sends
    -- SPELL_RANGE_CHECK_UPDATE as one goes in or out of range): each ask
    -- counted and each let-go taken off. And spells with no range (NoRange).
    RangeChecks, NoRange = {}, {}
    -- Each spell's own text (C_Spell.GetSpellDescription below), as the game
    -- really answered it: Corruption and Curse of Agony on a warlock, Rend on
    -- a warrior, Immolate's two parts, and Serpent Sting. Corruption's twin
    -- at 1400172 is the same spell read again wearing a +46 spell damage
    -- robe, which is how it was proved the server scales these numbers.
    SpellText = {
        [172] = "Corrupts the target, causing 40 Shadow damage over 12 sec.",
        [1400172] = "Corrupts the target, causing 76 Shadow damage over 12 sec.",
        [980] = "Curses the target with agony, causing 72 Shadow damage over 24 sec. This damage is dealt slowly at first,"
            .. " and builds up as the Bane reaches its full duration.",
        [772] = "Wounds the target causing them to bleed for 15 damage over 9 sec.",
        [348] = "Burns the enemy for 11 Fire damage and then an additional 15 Fire damage over 15 sec.",
        [1978] = "Stings the target, causing 20 Nature damage over 15 sec.",
    }
    SpellNames = { [172] = "Corruption", [1400172] = "Corruption", [980] = "Curse of Agony", [772] = "Rend",
        [348] = "Immolate", [1978] = "Serpent Sting" }
    SpellTextReads, SpellTextRefuse, SpellTextSecret = 0, false, false
    _G.C_Spell = {
        EnableSpellRangeCheck = function(id, enable)
            assert(type(id) == "number" and type(enable) == "boolean", "a spell ID, and on or off")
            RangeChecks[id] = (RangeChecks[id] or 0) + (enable and 1 or -1)
            assert(RangeChecks[id] >= 0, "a range check let go that was never asked for")
        end,
        SpellHasRange = function(id) return NoRange[id] ~= true end,
        GetSpellCooldownDuration = function(id, ignoreGCD)
            assert(ignoreGCD == true, "global cooldown must be ignored")
            cooldownCalls[#cooldownCalls + 1] = id
            return duration
        end,
        IsSpellUsable = function(id)
            if usable[id] == nil then return true, false end
            return Typed("boolean", usable[id]), Typed("boolean", noMana[id])
        end,
        IsSpellInRange = function(id, unit) assert(unit == "target"); return Typed("boolean", range[id]) end,
        -- (A mage's procs with icons of their own, for the Cooldown pulse's proc rows.)
        GetSpellTexture = function(id) return ({ [12536] = 136170, [400589] = 236221, [400625] = 236218, [400670] = 236227 })[id] or 1 end,
        GetSpellName = function(id)
            return ({ [16870] = "Clearcasting", [16886] = "Nature's Grace", [1243] = "Power Word: Fortitude", [12536] = "Clearcasting",
                [400589] = "Missile Barrage", [400625] = "Heating Up", [400670] = "Fingers of Frost" })[id]
        end,
        GetSpellInfo = function() return nil end,
        -- A spell's own text, with the server's numbers already in it, which
        -- is where the DoTs part gets each spell's damage and time from
        -- (Dots.lua). The five here are what the game really answered on 26
        -- Nov 2026 (build 1.60.1.71139) on one warlock and one warrior, so
        -- the parse is tested against real game text; SpellText[id] sets
        -- another, SpellTextRefuse makes every ask error and
        -- SpellTextSecret hands the text back secret. Each ask counted
        -- (SpellTextReads).
        GetSpellDescription = function(id)
            assert(type(id) == "number", "a spell ID")
            SpellTextReads = SpellTextReads + 1
            if SpellTextRefuse then error("the game refused") end
            local text = SpellText[id]
            if text == nil then return nil end
            if SpellTextSecret then return SECRETS.string end
            return text
        end,
    }
    -- The same text through the tooltip reader, which also works on this
    -- client: name, mana cost, cast time, then the description (four lines,
    -- as measured). Nothing is ever written into the game's own tooltip.
    _G.C_TooltipInfo = {
        GetSpellByID = function(id)
            assert(type(id) == "number", "a spell ID")
            local text = SpellText[id]
            if text == nil then return nil end
            return { lines = { { leftText = SpellNames[id] or "A spell" }, { leftText = "25 Mana" },
                { leftText = "Instant" }, { leftText = text } } }
        end,
    }
    -- The combat log, shut to addons on this client: there are no tick, hit,
    -- miss or resist events, ever, so nothing may be built on one.
    _G.C_CombatLog = { IsCombatLogRestricted = function() return true end }
    _G.CombatLogGetCurrentEventInfo = nil
    _G.UnitClass = function() return "Druid", "DRUID" end
    -- Your form (Form: its ID, nil for none, or SECRET) and whether you're
    -- stealthed, as the game says; each ask counted (FormReads).
    Form, Stealthed, FormReads = nil, false, 0
    _G.GetShapeshiftFormID = function() FormReads = FormReads + 1; return Typed("number", Form) end
    _G.IsStealthed = function() return Typed("boolean", Stealthed) end
    -- A Skyborne, so Walk on Air (in the spellbook) is your own racial.
    _G.UnitRace = function(unit) assert(unit == "player"); return "Skyborne", "Skyborne", 96 end
    _G.UnitPower = function() return 0 end
    -- Health, secret on this client in a fight and out of one, with a real
    -- number behind it for the sums the game does itself (BarFill): the DoTs
    -- band hands your target's sealed max health to a status bar of ours and
    -- lets the game work the share out. A 30 health dummy, as the band was
    -- proved on in game.
    Health, HealthMax = { player = 100, target = 30 }, { player = 100, target = 30 }
    _G.UnitHealth = function(unit) return SecretNumber(Health[unit] or 0) end
    _G.UnitHealthMax = function(unit) return SecretNumber(HealthMax[unit] or 1) end
    _G.UnitCastingInfo = function() return nil end
    _G.UnitChannelInfo = function() return nil end
    _G.GetTime = function() return clock end
    _G.UnitGUID = function(unit) assert(unit == "player"); return character.guid end
    _G.UnitName = function(unit) assert(unit == "player"); return character.name end
    _G.GetRealmName = function() return character.realm end
    _G.CustomAuraContainerSlotDefaultOptions = {}
    _G.issecretvalue = IsSecret
    -- Your focus (Focus: FocusThere, FocusHostile and FocusDead, each true,
    -- false or SECRET), for a bar sitting by its nameplate. Every other unit
    -- answers as your target does.
    FocusThere, FocusHostile, FocusDead = false, true, false
    _G.UnitExists = function(unit)
        if unit == "focus" then return Typed("boolean", FocusThere) end
        return target
    end
    _G.UnitCanAttack = function(a, b)
        assert(a == "player" and (b == "target" or b == "focus"))
        return Typed("boolean", b == "focus" and FocusHostile or b == "target" and hostile)
    end
    -- Whether your target is dead (TargetDead: true, false or SECRET), which
    -- the DoTs band asks so it comes off a corpse rather than marking damage
    -- that will never land.
    TargetDead = false
    _G.UnitIsDeadOrGhost = function(unit)
        assert(type(unit) == "string" and unit ~= "", "a unit")
        if unit == "focus" then return Typed("boolean", FocusDead) end
        return Typed("boolean", TargetDead)
    end
    -- Nameplates (NamePlates[unit] = the plate frame, as NamePlateGame makes
    -- one): the band marks your target's plate as well as the target frame
    -- when that is ticked.
    NamePlates = {}
    _G.C_NamePlate = { GetNamePlateForUnit = function(unit)
        assert(type(unit) == "string" and unit ~= "", "a unit")
        return NamePlates[unit]
    end }
    _G.UnitAffectingCombat = function() return false end
    _G.InCombatLockdown = function() return lockdown end
    -- Your buffs (PlayerAuras[id] = true, or SECRET for an answer the game
    -- keeps secret), as GetPlayerAuraBySpellID finds them, each ask counted
    -- (AuraReads). As on Forever: in a fight it finds none, even with them
    -- up, and C_Secrets says auras are secret then (AurasSecret: out of one).
    PlayerAuras, AuraReads, AurasSecret = {}, 0, false
    -- The game's own aura sounds (Play a sound, Sound on procs): each call
    -- kept as a line (AuraSoundCalls: "add <unit> <spellID> <file> <channel>
    -- <throttle>", "remove <id>", " fight" after either made in one), each
    -- add given the next ID; with AuraSoundRefuse (text) every add errors,
    -- kept as "refused <unit> <spellID>" so an add asked again shows.
    AuraSoundCalls, AuraSoundRefuse, NextAuraSound = {}, nil, 0
    -- Your target's debuffs, which the DoTs part reads out of a fight to put
    -- its own list straight (Dots.lua): TargetAuras in the order the game
    -- hands them over, each a table of the fields the probe proved open on 26
    -- Nov 2026 (spellId, name, duration, expirationTime, applications,
    -- sourceUnit; points is there and empty, so nothing may lean on it). A
    -- filter holding PLAYER leaves out anyone else's, as the game does. In a
    -- fight every index answers nil, on every unit, with any filter, exactly
    -- as it did in the probe. AuraIndexRefuse makes every ask error and
    -- AuraIndexSecret hands the fields back secret; each ask counted
    -- (AuraIndexReads).
    TargetAuras, AuraIndexReads, AuraIndexRefuse, AuraIndexSecret = {}, 0, false, false
    _G.C_UnitAuras = {
        GetPlayerAuraBySpellID = function(id)
            assert(type(id) == "number", "a spell ID")
            AuraReads = AuraReads + 1
            local aura = PlayerAuras[id]
            if lockdown or not aura then return nil end
            if rawequal(aura, SECRET) then return SECRET end
            return { spellId = id }
        end,
        GetAuraDataByIndex = function(unit, index, filter)
            assert(type(unit) == "string" and unit ~= "", "a unit")
            assert(type(index) == "number" and index > 0, "an index from one")
            assert(filter == nil or type(filter) == "string", "a filter, or none")
            AuraIndexReads = AuraIndexReads + 1
            if AuraIndexRefuse then error("the game refused") end
            if lockdown then return nil end
            local mine = type(filter) == "string" and filter:find("PLAYER", 1, true) ~= nil
            local kept = {}
            for _, aura in ipairs(unit == "target" and TargetAuras or {}) do
                if not mine or aura.sourceUnit == "player" then kept[#kept + 1] = aura end
            end
            local aura = kept[index]
            if not aura then return nil end
            if AuraIndexSecret then
                return { spellId = SECRETS.number, name = SECRETS.string, duration = SECRETS.number,
                    expirationTime = SECRETS.number, applications = SECRETS.number, sourceUnit = SECRETS.string,
                    points = {} }
            end
            return aura
        end,
        -- (Added logs "add ...", Removed "ends ...": Sound when the buff ends.)
        AddAuraSound = function(trigger, info)
            assert(trigger == 0 or trigger == 2, "the Added or Removed trigger")
            assert(type(info) == "table" and type(info.unitToken) == "string" and type(info.spellID) == "number", "a unit and a spell ID")
            local throttle = info.throttleSeconds
            assert(throttle == nil or (type(throttle) == "number" and throttle >= 0 and throttle <= 5), "a throttle of 0 to 5 seconds")
            if AuraSoundRefuse then
                AuraSoundCalls[#AuraSoundCalls + 1] = ("refused %s %d%s"):format(info.unitToken, info.spellID, lockdown and " fight" or "")
                error(AuraSoundRefuse)
            end
            AuraSoundCalls[#AuraSoundCalls + 1] = ((trigger == 2 and "ends" or "add") .. " %s %d %s %s %s%s"):format(info.unitToken, info.spellID,
                tostring(info.soundFileID or info.soundFileName), tostring(info.outputChannel), tostring(throttle), lockdown and " fight" or "")
            NextAuraSound = NextAuraSound + 1
            return NextAuraSound
        end,
        RemoveAuraSound = function(id)
            AuraSoundCalls[#AuraSoundCalls + 1] = "remove " .. tostring(id) .. (lockdown and " fight" or "")
        end,
    }
    -- And whether the game keeps one spell's aura secret (SpellAurasSecret[id]:
    -- true, false or SECRET; not there is false), as /ccm debug asks of procs.
    SpellAurasSecret = {}
    _G.C_Secrets = { ShouldAurasBeSecret = function() return lockdown or Typed("boolean", AurasSecret) end,
        ShouldSpellAuraBeSecret = function(id)
            assert(type(id) == "number", "a spell ID")
            if SpellAurasSecret[id] == nil then return false end
            return Typed("boolean", SpellAurasSecret[id])
        end }
    _G.C_CVar = {
        GetCVarBool = function(name) if name == "nameplateShowSelf" then return prdOn end return cvarOn end,
        GetCVar = function(name) return cvars[name] end,
        RegisterCVar = function(name, default) if cvars[name] == nil then cvars[name] = default end end,
        SetCVar = function(name, value)
            cvars[name] = value
            if name == "cooldownViewerEnabled" then cvarOn = value == "1" end
            if name == "nameplateShowSelf" then prdOn = value == "1" end
        end,
    }
    _G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    _G.print = function(msg) printed[#printed + 1] = msg end
    _G.CreateFrame = function(kind, name, parent, template)
        local f = New(kind, parent)
        if template then
            WidgetTemplate(template)
            S[f].template, S[f].frameTemplate = template, template
        end
        if kind == "AuraContainer" then
            assert(template == "CustomAuraContainerTemplate", "secure custom aura container")
            local slots = {}
            S[f].slots = slots
            containers[#containers + 1] = f
            -- How many icons a group makes at once (the game's ten), icons
            -- made, icons made mid-update, and calls into the addon's own
            -- files while the container updates (S[f].Update below).
            S[f].batch, S[f].made, S[f].late, S[f].addonCalls = 10, 0, 0, 0
            local function Guard() if lockdown then containerCallsInCombat = containerCallsInCombat + 1 end end
            -- Like the game: every icon made runs the slot's or group's look
            -- (initializeFrame) on it, the only addon code the container
            -- ever runs. One as a slot is added, a batch as a group is added,
            -- and another batch in the middle of an update when a group shows
            -- more auras than it has icons (Blizzard_AuraContainerFrameProviders.lua
            -- AcquireFrame). Each icon keeps what its look supplied.
            local function Make(options)
                for name, value in pairs(options) do
                    assert(name == "initializeFrame" or type(value) ~= "function", "addon code handed to the container: " .. name)
                end
                local button = New("Button", f)
                S[button].frameTemplate = "CustomAuraButtonTemplate"
                local supplied = {}
                S[button].supplied = supplied
                for _, method in ipairs({ "SetIcon", "SetDurationCooldown", "SetApplicationCount" }) do
                    rawset(button, method, function(_, object) supplied[method] = object end)
                end
                -- Like the game: a texture it paints in the aura's dispel type colour.
                rawset(button, "AddDispelTypeTexture", function(_, object, options)
                    supplied.AddDispelTypeTexture, supplied.dispelOptions = object, options
                end)
                rawset(button, "SetDurationText", function(_, object, options)
                    supplied.SetDurationText, supplied.durationTextOptions = object, options
                end)
                -- Like the game: an animation group handed to the icon plays
                -- as the icon comes into sight and stops as it goes
                -- (ApplyVisibility, Blizzard_CustomAuraButton.lua). The group
                -- and each animation's target must sit inside the icon; after
                -- that the group takes no more animations and its targets'
                -- alpha is the game's (AuraContainerUtil.InitializeInboundAnimationGroup).
                -- ShownAnimations: "refuse", a game turning one down; "none",
                -- a game without them. (Kept apart from what its look supplied.)
                local shown = {}
                S[button].shownAnimations = shown
                if ShownAnimations == "none" then
                    rawset(button, "AddAuraShownAnimation", false)
                else
                    rawset(button, "AddAuraShownAnimation", function(_, group)
                        if ShownAnimations == "refuse" then error("bad object in function call") end
                        local function Inside(region)
                            local at = S[region] and S[region].parent
                            while at do
                                if at == button then return true end
                                at = S[at] and S[at].parent
                            end
                            return false
                        end
                        assert(S[group] and S[group].kind == "AnimationGroup" and Inside(group), "an animation group inside the icon")
                        local anims = { group:GetAnimations() }
                        for _, anim in ipairs(anims) do assert(Inside(anim:GetTarget()), "an animation on a region inside the icon") end
                        S[group].handed = true
                        for _, anim in ipairs(anims) do S[anim:GetTarget()].handed = true end
                        table.insert(shown, group)
                    end)
                end
                S[f].made = S[f].made + 1
                if S[f].updating then S[f].late = S[f].late + 1 end
                if options.initializeFrame then options.initializeFrame(button) end
                -- (Then out of sight until it shows an aura, as the game's
                -- first display update leaves it.)
                button:Hide()
                return button
            end
            -- Like the game: what makes it look at all your buffs afresh on
            -- its next frame (UpdateAllAuras, Blizzard_ManagedAuraContainer.lua
            -- and Blizzard_CustomAuraContainer.lua) is noted in S[f].full,
            -- which S[f].Refresh below plays out: a slot or group added,
            -- switched or told its filters, its unit, UpdateAllAuras, its
            -- own OnShow and OnHide, and what it hears while it can be
            -- seen: a full UNIT_AURA (none given, or isFullUpdate: a loading
            -- screen) and, once a slot or group is told buff IDs, UNIT_FLAGS
            -- and UNIT_FACTION for you (a fight starting or ending, a stun,
            -- your PvP flag: Blizzard_AuraContainerUtil.lua
            -- AppendCandidateFilterUnitEvents).
            local function Full() S[f].full = true end
            local function Named(filters)
                if type(filters) == "table" and (filters.includeSpellIDs or filters.excludeSpellIDs) then S[f].flags = true end
            end
            S[f].events.UNIT_AURA, S[f].events.UNIT_FLAGS, S[f].events.UNIT_FACTION = true, true, true
            S[f].scripts.OnEvent = function(_, event, unit, info)
                if not S[f].listening then return end
                if event == "UNIT_AURA" then
                    if unit == S[f].unit and (type(info) ~= "table" or info.isFullUpdate) then Full() end
                elseif unit == "player" and S[f].flags then
                    Full()
                end
            end
            rawset(f, "AddAuraSlot", function(_, key, filter, options)
                Guard()
                local button = Make(options)
                slots[key] = { filter = filter, button = button, enabled = true, supplied = S[button].supplied }
                Named(options.candidateFilters)
                Full()
                return button
            end)
            rawset(f, "SetAuraSlotEnabled", function(_, key, enabled)
                Guard(); assert(type(enabled) == "boolean"); slots[key].enabled = enabled; Full()
            end)
            rawset(f, "SetAuraSlotCandidateFilters", function(_, key, filters)
                Guard(); slots[key].filters = filters; Named(filters); Full()
            end)
            -- Like the game: its unit set, it signs up for that unit's aura
            -- events, but only while it can be seen (UpdateEventRegistrations
            -- asks IsVisible); its own OnShow and OnHide below sign it up
            -- again or off. listening: whether it hears its auras change.
            rawset(f, "SetUnit", function(_, unit)
                if S[f].unit ~= unit then
                    S[f].listening = f:IsVisible()
                    Full()
                end
                S[f].unit = unit
            end)
            rawset(f, "UpdateAllAuras", function()
                S[f].refreshes = (S[f].refreshes or 0) + 1
                Full()
            end)
            -- Like the game: the container's own OnShow and OnHide
            -- (AuraContainerPrivateMixin OnShow_Intrinsic and
            -- OnHide_Intrinsic, Blizzard_AuraContainer.lua) sign it up for
            -- its events again and mark it for a full update. They are
            -- Blizzard's code, but run inside whatever code showed or hid it
            -- or a frame it sits in (not through the secure doors its
            -- methods above go through). Each run is counted, and each one
            -- with the addon's own code on the stack is noted in
            -- ContainerRuns: "OnShow Bars.lua UpdateShown", the innermost
            -- addon function, with "in a fight" when it was.
            for _, which in ipairs({ "OnShow", "OnHide" }) do
                S[f].scripts[which] = function()
                    S[f].intrinsic = (S[f].intrinsic or 0) + 1
                    S[f].listening = f:IsVisible()
                    Full()
                    for level = 2, 60 do
                        local info = debug.getinfo(level, "Sn")
                        if not info then break end
                        local source = info.source or ""
                        if info.what ~= "C" and source:sub(1, 1) == "@" and not source:find("Tools", 1, true) then
                            ContainerRuns[#ContainerRuns + 1] = which .. " " .. source:sub(2) .. " " .. tostring(info.name)
                                .. (lockdown and " in a fight" or "")
                            break
                        end
                    end
                end
            end
            local groups = {}
            S[f].groups = groups
            rawset(f, "AddAuraGroup", function(_, key, filter, options)
                Guard()
                assert(not groups[key], "group added twice")
                local group = { filter = filter, enabled = true, frames = {}, pool = {}, active = {},
                    filters = options.candidateFilters, layout = options.layout, max = options.maxFrameCount or math.huge }
                function group.Batch()
                    for _ = 1, S[f].batch do
                        local button = Make(options)
                        group.frames[#group.frames + 1] = button
                        group.pool[#group.pool + 1] = button
                    end
                end
                group.Batch()
                group.button, group.supplied = group.frames[1], S[group.frames[1]].supplied
                groups[key] = group
                Named(options.candidateFilters)
                Full()
            end)
            rawset(f, "GetAuraGroupFrameCount", function(_, key) return groups[key] and #groups[key].frames or 0 end)
            rawset(f, "GetAuraGroupFrame", function(_, key, i) return groups[key] and groups[key].frames[i] end)
            rawset(f, "SetAuraGroupMaxFrameCount", function(_, key, count)
                Guard()
                assert(type(count) == "number" and count >= 0 and count == math.floor(count), "a whole number of icons")
                groups[key].max = count
            end)
            rawset(f, "SetAuraGroupEnabled", function(_, key, enabled)
                Guard(); assert(type(enabled) == "boolean"); groups[key].enabled = enabled; Full()
            end)
            rawset(f, "SetAuraGroupCandidateFilters", function(_, key, filters)
                Guard(); groups[key].filters = filters; Named(filters); Full()
            end)
            rawset(f, "SetAuraGroupLayout", function(_, key, layout) Guard(); groups[key].layout = layout end)
            rawset(f, "SetScale", function(_, scale) Guard(); S[f].scale = scale end)
            -- The container's own update, from its OnUpdate after UNIT_AURA or
            -- a refresh: each switched-on group takes the auras it matches, up
            -- to its most, with icons from its pool, making a batch more when
            -- the pool runs dry (Blizzard_AuraContainerGroups.lua
            -- RefreshAuraGroup). Auras are { id =, harmful =, mine =, other = }
            -- (other: another player's). The filter string's PLAYER keeps only
            -- yours; isFromPlayerOrPlayerPet means any player's. Any call into
            -- the addon's own files while it runs is counted.
            local function Matches(group, aura)
                local tokens = {}
                for token in tostring(group.filter):gmatch("[^|]+") do
                    assert(token == "HELPFUL" or token == "HARMFUL" or token == "PLAYER", "a filter the game knows: " .. token)
                    tokens[token] = true
                end
                if (tokens.HARMFUL == true) ~= (aura.harmful == true) then return false end
                if tokens.PLAYER and aura.mine ~= true then return false end
                local filters = group.filters or {}
                if filters.includeSpellIDs and not filters.includeSpellIDs[aura.id] then return false end
                local player = aura.mine == true or aura.other == true
                if filters.isFromPlayerOrPlayerPet ~= nil and filters.isFromPlayerOrPlayerPet ~= player then return false end
                return true
            end
            -- Each icon in use comes into sight and the rest go, as the
            -- game shows and hides them (running OnShow and OnHide inside
            -- them), playing an icon's shown animations as it comes into
            -- sight and stopping them as it goes.
            local function Sight(button, on)
                local was = S[button].shown
                button:SetShown(on)
                for _, group in ipairs(S[button].shownAnimations) do
                    if on and not was then group:Play() elseif not on then group:Stop() end
                end
            end
            -- (Your buffs as it last saw them are kept for Refresh.)
            S[f].Update = function(auras)
                S[f].auras = auras
                S[f].updating = true
                debug.sethook(function()
                    local info = debug.getinfo(2, "S")
                    local source = info and info.source or ""
                    if source:sub(1, 1) == "@" and not source:find("Tools", 1, true) then S[f].addonCalls = S[f].addonCalls + 1 end
                end, "c")
                local ok, err = pcall(function()
                    for _, group in pairs(groups) do
                        for _, button in ipairs(group.active) do group.pool[#group.pool + 1] = button end
                        group.active = {}
                        for _, aura in ipairs(group.enabled and auras or {}) do
                            if #group.active >= group.max then break end
                            if Matches(group, aura) then
                                if #group.pool == 0 then group.Batch() end
                                group.active[#group.active + 1] = table.remove(group.pool)
                            end
                        end
                        local using = {}
                        for _, button in ipairs(group.active) do using[button] = true end
                        for _, button in ipairs(group.frames) do Sight(button, using[button] == true) end
                    end
                    -- A slot's one icon shows the first aura it matches, if any.
                    for _, slot in pairs(slots) do
                        local lit = false
                        for _, aura in ipairs(slot.enabled and auras or {}) do
                            if Matches(slot, aura) then
                                lit = true
                                break
                            end
                        end
                        Sight(slot.button, lit)
                    end
                end)
                debug.sethook()
                S[f].updating = false
                assert(ok, err)
            end
            -- Its next frame after a full refresh was asked for (S[f].full),
            -- while it can be seen: every icon showing goes, its animations
            -- stopped, then each takes its aura again and comes into sight,
            -- playing them again (ResetFrameAssignments, then
            -- RefreshFrameAssignments). auras: your buffs now, else as it
            -- last saw them. True when it ran.
            S[f].Refresh = function(auras)
                if not (S[f].full and f:IsVisible()) then return false end
                S[f].full = false
                local now = auras or S[f].auras or {}
                S[f].Update({})
                S[f].Update(now)
                return true
            end
        end
        if template == "ActionButtonSpellAlertTemplate" then
            -- Blizzard's proc glow: its burst, then its loop (the burst's
            -- end starts it), each counting its plays. Hiding never stops the
            -- loop: Forever's template lists OnHide twice, and the second
            -- runs its OnShow method, which looks for a key nothing sets
            -- (ActionButtonSpellAlerts.xml and .lua).
            for _, key in ipairs({ "ProcStartAnim", "ProcLoop" }) do
                local anim = { plays = 0, playing = false }
                function anim:Play() self.plays = self.plays + 1; self.playing = true end
                function anim:Stop() self.playing = false end
                function anim:IsPlaying() return self.playing end
                rawset(f, key, anim)
            end
            S[f].scripts.OnHide = function(self)
                if self.animationPlaying then self.ProcLoop:Play() end
            end
        end
        frames[#frames + 1] = f
        S[f].name = name
        if name then _G[name] = f end
        return f
    end
    _G.UIParent = New("Frame")
    _G.EditModeManagerFrame = Blizzard(New("Frame"), "EditModeManagerFrame")
    S[EditModeManagerFrame].shown = false
    S[UIParent].cx, S[UIParent].cy = 500, 400
    _G.GameFontHighlight = { GetFont = function() return "font", 12, "" end }
    _G.CreateFont = function(name) local font = New("Font"); _G[name] = font; return font end
    _G.SlashCmdList = {}
    _G.StaticPopupDialogs = {}
    _G.Settings = nil
    -- Key bindings are never changed from addon code: the game then rebuilds
    -- your action bars and state inside the addon's code, which breaks on
    -- your hidden health (thousands of errors, 2026-10-06). A call is kept
    -- and stops the test.
    for _, name in ipairs({ "SetBinding", "SetBindingClick", "SetBindingItem", "SetBindingMacro", "SetBindingSpell",
        "SetOverrideBinding", "SetOverrideBindingClick", "SetOverrideBindingItem", "SetOverrideBindingMacro",
        "SetOverrideBindingSpell", "ClearOverrideBinding", "ClearOverrideBindings", "SaveBindings", "LoadBindings" }) do
        _G[name] = function() bindings[#bindings + 1] = name; error(name .. " called from addon code") end
    end
    -- The windows Escape closes: the game's own list, and its Escape hiding
    -- every one on it that's shown (UIParentPanelManager.lua CloseSpecialWindows).
    _G.UISpecialFrames = {}
    _G.CloseSpecialWindows = function()
        local found
        for _, name in pairs(UISpecialFrames) do
            local frame = _G[name]
            if frame and frame:IsShown() then
                frame:Hide()
                found = 1
            end
        end
        return found
    end
    -- The minimap: 140 across, its centre at 900, 700.
    _G.Minimap = New("Frame")
    S[Minimap].width, S[Minimap].height, S[Minimap].cx, S[Minimap].cy = 140, 140, 900, 700
    -- The tooltip keeps its lines.
    _G.GameTooltip = New("Frame")
    S[GameTooltip].shown = false
    rawset(GameTooltip, "SetOwner", function(self) S[self].lines = {} end)
    rawset(GameTooltip, "AddLine", function(self, text) table.insert(S[self].lines, text) end)
end

-- Blizzard's target frame, as measured in game on 26 Nov 2026 (build
-- 1.60.1.71139): the frame at level 500 strata LOW, its health bar at 502 and
-- 126 x 20, its portrait 58 wide. Plain widgets, not Blizzard(...), because
-- TargetFrame is not in Tools/WidgetMethods.lua's blizzard list and adding it
-- needs the generator and a wow-ui-source checkout; plain ones mean a call to
-- a method only its own Lua mixin has is noted as a miss, which is right,
-- since nothing of ours may touch it anyway. Called with nothing it takes the
-- frame back out of the game, for the tests that prove the band does nothing
-- without one. (A global: this file's main chunk is at Lua's 200 locals.)
function TargetFrameGame(there)
    _G.TargetFrame = nil
    if not there then return end
    local frame = New("Frame", UIParent)
    S[frame].width, S[frame].height = 232, 100
    local health = New("StatusBar", frame)
    S[health].width, S[health].height = 126, 20
    health:GetStatusBarTexture()
    -- Its health as the game has it: secret, with the number behind it for
    -- the game's own sums alone, so the fill texture's width is the share the
    -- game worked out and nothing of ours ever knows the number.
    health:SetMinMaxValues(0, UnitHealthMax("target"))
    health:SetValue(UnitHealth("target"))
    local portrait = New("Texture", frame)
    S[portrait].width, S[portrait].height = 58, 58
    -- The health bar's key as this client has it (the other shape the game
    -- has used is HealthBarsContainer.healthBar, which the band's own search
    -- tries first). Its level and strata are not set here: the mock game
    -- answers every GetFrameLevel with 1, and what matters is the level the
    -- band sets on its own clipping frame.
    rawset(frame, "healthbar", health)
    rawset(frame, "portrait", portrait)
    _G.TargetFrame = frame
    return frame, health, portrait
end

-- A nameplate of your target's, in the shape Blizzard's nameplates have: the
-- plate frame with a UnitFrame on it and a health bar in that. Its sizes are
-- not a measurement, unlike the target frame's above: nothing of the DoTs
-- band works a number out from them, since the band takes the health bar's
-- own width whatever it is. Plain widgets again, for the same reason. Called
-- with nothing it takes the plate away, which is what the game does as a
-- plate goes out of sight and is kept for the next unit.
-- (A global: this file's main chunk is at Lua's 200 locals.)
function NamePlateGame(there)
    NamePlates.target = nil
    if not there then return end
    local plate = New("Frame", UIParent)
    S[plate].width, S[plate].height = 110, 45
    local unitFrame = New("Frame", plate)
    local health = New("StatusBar", unitFrame)
    S[health].width, S[health].height = 110, 10
    health:GetStatusBarTexture()
    health:SetMinMaxValues(0, UnitHealthMax("target"))
    health:SetValue(UnitHealth("target"))
    rawset(unitFrame, "healthBar", health)
    rawset(plate, "UnitFrame", unitFrame)
    NamePlates.target = plate
    return plate, health, unitFrame
end

local function Load(saved, beforeLogin)
    local ns = {}
    _G.ForeverEnhancedCooldownManagerDB = saved
    for _, file in ipairs({ "Core.lua", "Style.lua", "Skin.lua", "Resource.lua", "CastBar.lua", "Ranks.lua", "Forms.lua", "Spells.lua", "Keybinds.lua", "Buffs.lua", "IconAuras.lua", "Bars.lua",
        "BarExtras.lua", "Layout.lua", "Theme.lua", "BarPage.lua", "LayoutPage.lua", "CastBarPage.lua", "ComboSetUp.lua", "ProfileMenu.lua", "Window.lua", "Tour.lua",
        "MinimapButton.lua", "Notes.lua", "Debug.lua" }) do
        assert(loadfile(file))("ForeverEnhancedCooldownManager", ns)
    end
    -- Both pages are held out of the window for the release going out now,
    -- so the checks turn them on the way the addon itself will.
    ns.FILL_PAGE_READY, ns.DOTS_PAGE_READY = true, true
    Fire("ADDON_LOADED", "ForeverEnhancedCooldownManager")
    if not beforeLogin then
        Fire("PLAYER_LOGIN")
        Fire("PLAYER_ENTERING_WORLD")
    end
    return ns
end

-- Spellbook: one entry per spell, highest rank -----------------------------------------

Environment()
local ns = Load(nil)
local B = ns.Bars
-- The next frame (for the loaded bars, or these): the icon refreshes asked
-- for since the last one happen now, once. A global, as this file's main
-- chunk has no room for another local.
function NextFrame(bars)
    local driver = (bars or ns.Bars).driver
    local run = driver and S[driver].scripts.OnUpdate
    if run then run(driver, 0) end
end
-- The next frame for the timers queued after from (the bars redrawn once
-- after a spellbook change, say): each runs now, once.
function Later(from)
    for i = from + 1, #timers do timers[i]() end
end
-- An event, then the next frame for what it queued.
function Settle(event, ...)
    local from = #timers
    Fire(event, ...)
    Later(from)
end
-- Gear changed, as the game says, and the rebuild it waits for: the timers
-- it queued run.
function GearChanged()
    local from = #timers
    Fire("PLAYER_EQUIPMENT_CHANGED")
    for i = from + 1, #timers do timers[i]() end
end
-- A click that turns your bars on, without Blizzard's Cooldown Manager going
-- off with it (checked on its own, ns.SetBars): off for the click, then back.
function KeepManager(click)
    C_CVar.SetCVar("cooldownViewerEnabled", "0")
    click()
    C_CVar.SetCVar("cooldownViewerEnabled", "1")
end
-- How often a window is on the game's list of windows Escape closes.
function EscapeListed(name)
    local count = 0
    for _, listed in ipairs(UISpecialFrames) do
        if listed == name then count = count + 1 end
    end
    return count
end
-- With your bars off (the default) nothing wants your spellbook at login, so
-- it isn't read; it's read the first time something looks in it.
Equal(#ns.Spells:List(), 0, "bars off: your spellbook and bags aren't read at login")
local list = ns.Spells:Fresh()
Equal(#list, 15, "Attack, Walk on Air, Moonfire, Wrath, Thorns, Overpower, the two hands' weapon enchants, two druid procs,"
    .. " then the healthstone and potion families, then the two trinkets' buffs; passive and future spells left out")
Equal(list[14].name .. " " .. list[15].name .. " " .. list[14].line .. " " .. list[15].kind, "Trinket 1 Trinket 2 Trinkets trinket",
    "the two trinkets' buffs last, in a Trinkets section of their own")
local moonfire = ns.Spells:Find("Moonfire")
Equal(moonfire.spellID, 8924, "Moonfire uses the highest rank")
Equal(moonfire.rankText, "Rank 2", "shows that rank")
Equal(moonfire.line, "Balance", "grouped by spellbook tab")
Equal(ns.Spells:Find("Natural Weapons"), nil, "passives left out")
Equal(table.concat(ns.Spells:Find("Thorns").ids, ","), "467,782,1075,8914,9756,9910", "every rank in the game counts for buff matching")
Equal(ns.Spells:Find("Thorns").spellID, 782, "while the icon uses your highest known rank")
Equal(table.concat(ns.Spells:Find("Walk on Air").ids, ","), "1259416,1308663", "a racial's buff matches both of its IDs")
Equal(ns.Spells:Find("Walk on Air").spellID, 1259416, "its cooldown uses the spellbook ID")
Equal(ns.Spells:Resolve("blood fury"), "Blood Fury", "any race's racial can be added by name")
local cc = ns.Spells:Find("Clearcasting")
Equal(cc and cc.kind == "proc" and cc.line, "Procs", "class procs listed under Procs")
Equal(cc.ids[1], 16870, "with their spell IDs")
Equal(list[7].name .. " " .. list[8].line .. " " .. list[10].name .. " " .. list[11].line, "Main hand enchant Weapon enchants"
    .. " Nature's Grace Items", "procs come after your spells and the hands' weapon enchants, before your items")

-- Off by default ------------------------------------------------------------------------

Equal(B:Enabled(), false, "own bars start off")
Equal(tostring(B:Get("cd")) .. " " .. tostring(B:Get("buff")) .. " " .. tostring(B.driver), "nil nil nil",
    "no bar shown while off: none is even made, nor their driver")

-- Assigning spells ---------------------------------------------------------------------

Equal(B:Assign("Moonfire", "cd"), true, "spell added")
Equal(B:Assign("Overpower", "cd"), true, "second spell added")
Equal(table.concat(ns.BarData("cd").spells, ","), "Moonfire,Overpower", "kept in order")
B:Assign("Moonfire", "util")
Equal(table.concat(ns.BarData("cd").spells, ","), "Overpower", "a spell sits on one bar at a time")
Equal(table.concat(ns.BarData("util").spells, ","), "Moonfire", "moved to Utility")
B:Assign("Moonfire", nil)
Equal(#ns.BarData("util").spells, 0, "unticking takes it off")
B:Assign("Moonfire", "cd")
B:Assign("Wrath", "cd")
B:Move("cd", 3, -1)
Equal(table.concat(ns.BarData("cd").spells, ","), "Overpower,Wrath,Moonfire", "moved up")
B:Move("cd", 1, -1)
Equal(ns.BarData("cd").spells[1], "Overpower", "the top spell can't move up")
B:Remove("cd", 2)
Equal(table.concat(ns.BarData("cd").spells, ","), "Overpower,Moonfire", "removed")
B:SetOption("cd", "size", 100)
Equal(ns.BarData("cd").size, 64, "size kept within limits")
B:SetOption("cd", "size", 36)

-- Showing -----------------------------------------------------------------------------

ns.Set("useBars", true)
B:Rebuild()
local cd, util = B:Get("cd"), B:Get("util")
Equal(S[cd].shown, true, "a bar with spells shows")
Equal(S[util].shown, false, "an empty bar stays hidden")
Equal(cd.count, 2, "two icons")
Equal(S[cd].width, 2 * 36 + 4, "bar width fits its icons")
local over, moon = cd.icons[1], cd.icons[2]
Equal(over.edge, nil, "no frame around the icon")
Equal(S[over.texture].last.SetAllPoints ~= nil, true, "the art fills the whole icon")
Equal(Last(over.texture, "SetTexCoord"), .08, "icon art zoomed past its bevel")
Equal(Last(over.cooldown, "SetCountdownFont"), "FECMFont18", "big countdown, half the icon's height")
Equal(Last(over.count, "SetFontObject"), "FECMFont13", "item counts sized to match")
B:SetOption("cd", "size", 54)
Equal(Last(over.cooldown, "SetCountdownFont"), "FECMFont27", "the numbers grow with the icon")
B:SetOption("cd", "size", 36)
Equal(over.spellID, 7384, "Overpower icon")
Equal(moon.spellID, 8924, "Moonfire icon at its highest rank")
Equal(S[over].last.EnableMouse[1], false, "icons never take the mouse")
Equal(S[over.cooldown].last.SetSwipeTexture[1], "Interface\\Buttons\\WHITE8X8", "square sweep")
local p = S[cd].points[1]
Equal(p[1] == "BOTTOM" and p[4] == 0 and p[5], 190, "starts above the action bar")

-- Icon states --------------------------------------------------------------------------

active = SECRET
B:RefreshAll()
Equal(S[moon.texture].desaturated, SECRET, "the secret cooldown state goes straight to the game")
-- Keep colour on cooldown (a player's ask): off by default, a cooldown bar's
-- only; ticked, never grey and the secret state is never tested.
Equal(tostring(ns.BarData("cd").keepColour) .. " " .. tostring(ns.BarData("buff").keepColour), "false false",
    "Keep colour on cooldown is off by default")
B:SetOption("cd", "keepColour", true)
B:RefreshAll()
Equal(S[cd.icons[2].texture].desaturated, false, "kept in colour while its secret cooldown runs")
B:SetOption("cd", "keepColour", false)
B:RefreshAll()
moon = cd.icons[2]
Equal(S[moon.texture].desaturated, SECRET, "unticked: greyed by the game again")
Equal(Last(moon.cooldown, "SetCooldownFromDurationObject") ~= nil, true, "sweep fed from the duration object")
Equal(S[moon].alpha .. " " .. ns.BarData("cd").whenReady, "1 show", "shown in full while ready unless you choose otherwise")
B:SetOption("cd", "whenReady", "hide")
moon = cd.icons[2]
Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alphaIf, "secret 1 0",
    "hide when ready also uses the secret state as it is: 1 while cooling down, 0 while ready")
-- While the bars are being arranged, every icon shows.
S[moon].alpha, S[moon].alphaFrom = nil, nil
B:SetUnlocked(true)
Equal(S[moon].alpha == 1 and S[moon].alphaFrom == nil, true, "unlocked: shown even when ready, to see while moving it")
B:SetUnlocked(false)
Equal(S[moon].alphaFrom, SECRET, "locked again: hidden when ready")
S[moon].alpha, S[moon].alphaFrom = nil, nil
EditModeManagerFrame:Show()
Equal(S[moon].alpha == 1 and S[moon].alphaFrom == nil, true, "in Edit Mode too")
EditModeManagerFrame:Hide()
Equal(S[moon].alphaFrom, SECRET, "and hidden when ready once Edit Mode closes")
-- Dim when ready: the same secret state, never read here, so the game picks
-- the alpha: in full while cooling down, 40% while ready.
S[moon].alpha, S[moon].alphaFrom = nil, nil
B:SetOption("cd", "whenReady", "dim")
Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alphaIf .. " " .. tostring(S[moon].alpha), "secret 1 0.4 nil",
    "dim when ready: the secret state goes to the game as it is, 1 while cooling down and 0.4 while ready")
Equal(ns.BarData("util").whenReady, "show", "each bar has its own choice")
active = false
B:RefreshAll()
Equal(S[moon].alpha, .4, "a ready spell dims")
active = true
B:RefreshAll()
Equal(S[moon].alpha, 1, "and is in full while it cools down")
active = false
B:SetUnlocked(true)
Equal(S[moon].alpha, 1, "unlocked: in full even when ready, to see while moving it")
B:SetUnlocked(false)
Equal(S[moon].alpha, .4, "locked again: dimmed when ready")
EditModeManagerFrame:Show()
Equal(S[moon].alpha, 1, "in Edit Mode too")
EditModeManagerFrame:Hide()
Equal(S[moon].alpha, .4, "and dimmed once Edit Mode closes")
B:SetOption("cd", "whenReady", "show")
Equal(S[moon].alpha, 1, "Show: in full again")

-- A wand shooting hands spells sitting ready a short wait each shot (a
-- player's report: hidden ready icons flashed up). While it shoots, an icon
-- keeps what it showed; its own cooldown running out still turns it ready;
-- all are read again as it stops. A bow is read as ever.
do
    B:SetOption("cd", "whenReady", "hide")
    local icon = cd.icons[2]
    active = false
    B:RefreshAll()
    Equal(S[icon].alpha, 0, "wand: hidden while ready before it shoots")
    RangedWorn = 5240
    Fire("START_AUTOREPEAT_SPELL")
    active = true -- the shot's wait
    Fire("SPELL_UPDATE_COOLDOWN")
    NextFrame()
    Equal(S[icon].alpha, 0, "wand: a shot's wait never shows a ready spell")
    Fire("STOP_AUTOREPEAT_SPELL")
    NextFrame()
    Equal(S[icon].alpha, 1, "wand stopped: read again (a spell cast to stop it shows its cooldown)")
    Fire("START_AUTOREPEAT_SPELL")
    S[icon.cooldown].scripts.OnCooldownDone(icon.cooldown)
    NextFrame()
    Equal(S[icon].alpha .. " " .. tostring(S[icon.texture].desaturated), "0 false",
        "wand: a spell's own cooldown ending while it shoots turns it ready")
    Fire("STOP_AUTOREPEAT_SPELL")
    RangedWorn = 2504
    active = false
    B:RefreshAll()
    Fire("START_AUTOREPEAT_SPELL")
    active = true
    Fire("SPELL_UPDATE_COOLDOWN")
    NextFrame()
    Equal(S[icon].alpha, 1, "a bow's Auto Shot: cooldowns read as ever")
    Fire("STOP_AUTOREPEAT_SPELL")
    RangedWorn, active = nil, false
    B:SetOption("cd", "whenReady", "show")
    Equal(S[moon].alpha, 1, "wand: Show again after")
end

-- On cooldown: the other way round, each icon in full, dimmed or hidden
-- while it cools down (the global cooldown left out, as for the grey), by
-- the same secret state handed on as it is.
Equal(ns.BarData("cd").onCooldown .. " " .. tostring(ns.BarData("cd").dimUnusable), "show false",
    "in full while cooling down, and nothing dimmed for being unusable, unless you choose otherwise")
active = SECRET
S[moon].alpha, S[moon].alphaFrom = nil, nil
B:SetOption("cd", "onCooldown", "dim")
moon = cd.icons[2]
Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alphaIf .. " " .. tostring(S[moon].alpha), "secret 0.4 1 nil",
    "On cooldown Dim: the secret state goes to the game as it is, 0.4 while cooling down and 1 while ready")
Equal(ns.BarData("util").onCooldown .. " " .. cooldownCalls[#cooldownCalls], "show 8924",
    "each bar has its own choice, and the global cooldown is still left out (the mock asks for that)")
active = true
B:RefreshAll()
Equal(S[moon].alpha, .4, "a spell cooling down dims")
active = false
B:RefreshAll()
Equal(S[moon].alpha, 1, "and is in full once it's ready")
active = true
B:SetOption("cd", "onCooldown", "hide")
Equal(S[moon].alpha .. " " .. S[moon].alphaIf, "0 0 1", "Hide: gone while it cools down, in full while ready")
B:SetUnlocked(true)
Equal(S[moon].alpha, 1, "unlocked: in full even while it cools down, to see while moving it")
B:SetUnlocked(false)
Equal(S[moon].alpha, 0, "locked again: hidden while it cools down")
EditModeManagerFrame:Show()
Equal(S[moon].alpha, 1, "in Edit Mode too")
EditModeManagerFrame:Hide()
Equal(S[moon].alpha, 0, "and hidden again once Edit Mode closes")
-- With When ready too: each state its own choice, the game picking.
B:SetOption("cd", "whenReady", "dim")
Equal(S[moon].alpha .. " " .. S[moon].alphaIf, "0 0 0.4", "Hide on cooldown, Dim when ready: gone while cooling down, dimmed while ready")
-- The same choice both ways needs no answer: set as it is.
S[moon].alphaFrom = nil
B:SetOption("cd", "onCooldown", "dim")
Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alpha, "nil 0.4", "Dim both ways: dimmed, with nothing handed to the game")
active = SECRET
B:RefreshAll()
Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alpha, "nil 0.4", "even with the cooldown secret, in a fight")
B:SetOption("cd", "whenReady", "show")
B:SetOption("cd", "onCooldown", "show")
active = false
B:RefreshAll()
Equal(S[moon].alpha, 1, "both on Show: in full again")

-- Dim when you can't cast it: an icon tinted blue, grey or red (the game's
-- open answers, read as they change) is never more than dimmed.
do
    local function State() return S[moon].alpha .. " " .. tostring(S[moon].alphaFrom) end
    usable[8924], noMana[8924] = false, false
    B:RefreshAll()
    Equal(S[moon].alpha, 1, "unticked: a spell you can't cast stays in full")
    B:SetOption("cd", "dimUnusable", true)
    moon = cd.icons[2]
    Equal(S[moon].alpha, .4, "ticked: not usable now, dimmed")
    noMana[8924] = true
    B:RefreshAll()
    Equal(S[moon].alpha, .4, "short of mana, dimmed")
    usable[8924], noMana[8924] = nil, nil
    B:RefreshAll()
    Equal(S[moon].alpha, 1, "castable again: in full")
    target, range[8924] = true, false
    B:RefreshAll()
    Equal(S[moon].alpha, .4, "out of range of your target, dimmed")
    range[8924] = true
    B:RefreshAll()
    Equal(S[moon].alpha, 1, "back in range: in full")
    -- A hidden answer counts as castable, never read.
    usable[8924], noMana[8924], range[8924] = SECRET, SECRET, SECRET
    B:RefreshAll()
    Equal(S[moon].alpha, 1, "the game hiding its answers: in full, nothing read")
    usable[8924], noMana[8924], range[8924], target = false, false, nil, false
    -- While cooling down too, and with the cooldown secret: both dimmed, set as it is.
    active = SECRET
    S[moon].alphaFrom = nil
    B:RefreshAll()
    Equal(State(), "0.4 nil", "can't cast it and the cooldown secret: dimmed either way, nothing handed to the game")
    -- Never more than dimmed: what's hidden stays hidden, what's dimmed stays dimmed.
    B:SetOption("cd", "onCooldown", "hide")
    Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alphaIf, "secret 0 0.4",
        "Hide on cooldown: still gone while cooling down, dimmed while ready")
    B:SetOption("cd", "onCooldown", "show")
    B:SetOption("cd", "whenReady", "hide")
    Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alphaIf, "secret 0.4 0",
        "Hide when ready: still gone while ready, dimmed while cooling down")
    B:SetOption("cd", "whenReady", "show")
    S[moon].alphaFrom = nil
    B:SetUnlocked(true)
    Equal(State(), "1 nil", "unlocked: in full, to see while moving it")
    B:SetUnlocked(false)
    Equal(S[moon].alpha, .4, "locked again: dimmed")
    -- /ccm debug says so: each icon last read as one you can't cast, and
    -- under each cooldown bar how it shows them.
    local report = ns.DebugReport()
    Equal(tostring(report:match("Moonfire | spell 8924 | [^\n]*")):match("usable false.*| can't cast true | short false$") ~= nil
        and tostring(report:match("Overpower | spell 7384 | [^\n]*")):match("| can't cast false | short false$") ~= nil
        and report:find("\n  when ready show, on cooldown show, dim when you can't cast it true, dimmed icons 40%, show only when I can't afford it false\nutil bar:", 1, true)
            ~= nil, true,
        "/ccm debug: Moonfire read as one you can't cast, Overpower not, and the Cooldowns bar's choices under its icons")
    -- Only the bar it's ticked on.
    B:Assign("Wrath", "util")
    local wrath = B:Get("util").icons[1]
    usable[5176] = false
    B:RefreshAll()
    Equal(S[wrath].alpha .. " " .. tostring(ns.BarData("util").dimUnusable), "1 false", "Utility, unticked: in full")
    B:Assign("Wrath", nil)
    usable[5176] = nil
    B:SetOption("cd", "dimUnusable", false)
    Equal(S[moon].alpha, 1, "unticked again: in full")
    usable[8924], noMana[8924], active = nil, nil, false
    B:RefreshAll()
end

-- Dimmed icons: how much of every dimmed icon shows (Dim when ready, Dim on
-- cooldown, one you can't cast), each bar its own; 40% unless chosen, as
-- dim as they always were.
do
    Equal(ns.BarData("cd").dimOpacity .. " " .. ns.BarData("util").dimOpacity, "40 40", "40% on every bar unless chosen")
    B:SetOption("cd", "dimOpacity", 25)
    B:SetOption("cd", "whenReady", "dim")
    moon = cd.icons[2]
    Equal(S[moon].alpha, .25, "When ready Dim: a ready icon at the bar's 25%")
    B:SetUnlocked(true)
    Equal(S[moon].alpha, 1, "unlocked: in full, to see while moving it")
    B:SetUnlocked(false)
    Equal(S[moon].alpha, .25, "locked again: at 25%")
    -- On cooldown Dim in a fight: the bar's amount handed to the game with the secret state.
    B:SetOption("cd", "whenReady", "show")
    active = SECRET
    S[moon].alphaFrom = nil
    B:SetOption("cd", "onCooldown", "dim")
    moon = cd.icons[2]
    Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alphaIf, "secret 0.25 1",
        "On cooldown Dim: 25% while cooling down and 1 while ready, the secret state handed on as it is")
    B:SetOption("cd", "dimOpacity", 90)
    Equal(S[moon].alphaIf, "0.9 1", "up to 90%")
    -- Can't cast it: never more than the bar's amount; hidden stays hidden.
    B:SetOption("cd", "dimOpacity", 10)
    B:SetOption("cd", "onCooldown", "hide")
    B:SetOption("cd", "dimUnusable", true)
    usable[8924] = false
    B:RefreshAll()
    Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alphaIf, "secret 0 0.1",
        "ticked, at 10%: gone while cooling down, at 10% while ready and not castable")
    -- Only the bar it's set on: Utility dims at its own 40%.
    B:SetOption("util", "whenReady", "dim")
    B:Assign("Wrath", "util")
    local wrath = B:Get("util").icons[1]
    active = false
    B:RefreshAll()
    Equal(S[wrath].alpha .. " " .. S[moon].alpha, "0.4 0.1", "Utility's ready icon at its own 40%, Cooldowns' at its 10%")
    B:Assign("Wrath", nil)
    B:SetOption("util", "whenReady", "show")
    -- /ccm debug says how dim.
    Equal(ns.DebugReport():find("\n  when ready show, on cooldown hide, dim when you can't cast it true, dimmed icons 10%, show only when I can't afford it false\nutil bar:",
        1, true) ~= nil, true, "/ccm debug: the Cooldowns bar's Dimmed icons with its choices")
    usable[8924] = nil
    B:SetOption("cd", "dimUnusable", false)
    B:SetOption("cd", "onCooldown", "show")
    B:SetOption("cd", "dimOpacity", 40)
    moon = cd.icons[2]
    Equal(S[moon].alpha, 1, "all back: in full")
end

-- Show only when I can't afford it (a player's idea): a cooldown bar's icons
-- hidden, each shown in full only while the game says its spell lacks the
-- mana, rage or energy (the same open answer the blue tint uses). An answer
-- the game keeps secret is handed to it as it is.
do
    local function Spots()
        local out = {}
        for i = 1, cd.count do
            local p = S[cd.icons[i]].points[1]
            out[i] = p and (tostring(p[1]) .. " " .. tostring(p[4]) .. " " .. tostring(p[5])) or "none"
        end
        return table.concat(out, " | ")
    end
    -- Off unless ticked; anything but true is off, and never on a Buffs or Debuffs bar.
    Equal(tostring(ns.BarData("cd").onlyShort) .. " " .. tostring(ns.BarData("util").onlyShort), "false false", "off unless ticked")
    ns.BarData("cd").onlyShort = "yes"
    ns.BarData("util").onlyShort = 1
    ns.BarData("buff").onlyShort = true
    ns.BarData("debuff").onlyShort = true
    Equal(table.concat({ tostring(ns.BarData("cd").onlyShort), tostring(ns.BarData("util").onlyShort),
        tostring(ns.BarData("buff").onlyShort), tostring(ns.BarData("debuff").onlyShort) }, " "), "false false false false",
        "repaired: \"yes\" and 1 are off, and a Buffs or Debuffs bar never keeps it")
    local before = Spots()
    B:SetOption("cd", "onlyShort", true)
    moon, over = cd.icons[2], cd.icons[1]
    Equal(S[moon].alpha .. " " .. S[over].alpha, "0 0", "ticked: both castable, both hidden")
    Equal(Spots(), before, "each icon keeps its spot: nothing closes up")
    usable[8924], noMana[8924] = false, true
    B:RefreshAll()
    Equal(S[moon].alpha .. " " .. S[moon.texture].tint[1] .. " " .. S[over].alpha, "1 0.5 0",
        "Moonfire short of mana: shown in full, tinted blue; Overpower still hidden")
    noMana[8924] = false
    B:RefreshAll()
    Equal(S[moon].alpha, 0, "not usable for another reason (grey): hidden")
    usable[8924], noMana[8924] = nil, nil
    target, range[8924] = true, false
    B:RefreshAll()
    Equal(S[moon].alpha, 0, "out of range with the mana: hidden")
    usable[8924], noMana[8924] = false, true
    B:RefreshAll()
    Equal(S[moon].alpha .. " " .. S[moon.texture].tint[1], "1 0.64", "short and out of range: shown, red")
    target, range[8924] = false, nil
    -- As the game says it changed, in a fight too: only the colour read.
    usable[8924], noMana[8924] = nil, nil
    Fire("SPELL_UPDATE_USABLE")
    NextFrame()
    Equal(S[moon].alpha, 0, "mana back: hidden again, as the game says so")
    usable[8924], noMana[8924] = false, true
    Fire("SPELL_UPDATE_USABLE")
    NextFrame()
    Equal(S[moon].alpha, 1, "short again: shown")
    -- The answer secret: handed to the game as it is, shown while short.
    usable[8924], noMana[8924] = false, SECRET
    S[moon].alphaFrom = nil
    Fire("SPELL_UPDATE_USABLE")
    NextFrame()
    Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alphaIf .. " " .. tostring(moon.shortSecret), "secret 1 0 true",
        "no mana kept secret: the game picks, 1 while short and 0 while not")
    S[moon].alphaFrom, S[moon].alpha = nil, nil
    active = true
    Fire("SPELL_UPDATE_COOLDOWN")
    NextFrame()
    Equal(tostring(S[moon].alphaFrom) .. " " .. tostring(S[moon].alpha), "nil nil", "a cooldown read after it sets nothing over the game's")
    Equal(tostring(ns.DebugReport():match("Moonfire | spell 8924 | [^\n]*")):match("| short false %(game's own%)$") ~= nil, true,
        "/ccm debug: the game's own answer")
    -- Open again: set from the open answer.
    usable[8924], noMana[8924], active = nil, nil, false
    Fire("SPELL_UPDATE_USABLE")
    NextFrame()
    Equal(S[moon].alpha .. " " .. tostring(moon.shortSecret), "0 nil", "the answer open again: hidden, as it says")
    -- A client that can't hand it to the game: hidden.
    usable[8924], noMana[8924] = false, SECRET
    moon.SetAlphaFromBoolean = false
    S[moon].alphaFrom = nil
    B:RefreshAll()
    Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alpha, "nil 0", "no SetAlphaFromBoolean: hidden, nothing read")
    moon.SetAlphaFromBoolean = nil
    -- The cooldown secret, short of mana: shown, nothing handed to the game.
    usable[8924], noMana[8924], active = false, true, SECRET
    S[moon].alphaFrom = nil
    B:RefreshAll()
    Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alpha .. " " .. S[over].alpha, "nil 1 0",
        "the cooldown secret: Moonfire short, shown; Overpower hidden; nothing handed to the game")
    -- Dim when you can't cast it, When ready and On cooldown do nothing here.
    B:SetOption("cd", "dimUnusable", true)
    B:SetOption("cd", "whenReady", "hide")
    B:SetOption("cd", "onCooldown", "dim")
    moon, over = cd.icons[2], cd.icons[1]
    Equal(tostring(S[moon].alphaFrom) .. " " .. S[moon].alpha .. " " .. S[over].alpha, "nil 1 0",
        "with Dim, When ready Hide and On cooldown Dim: still in full while short, hidden otherwise")
    noMana[8924] = false
    B:RefreshAll()
    Equal(S[moon].alpha, 0, "and hidden when not short")
    B:SetOption("cd", "dimUnusable", false)
    B:SetOption("cd", "whenReady", "show")
    B:SetOption("cd", "onCooldown", "show")
    -- Every icon shows while the bars are being arranged.
    B:SetUnlocked(true)
    Equal(S[moon].alpha .. " " .. S[over].alpha, "1 1", "unlocked: every icon in full, to see while moving it")
    B:SetUnlocked(false)
    Equal(S[moon].alpha .. " " .. S[over].alpha, "0 0", "locked again: hidden")
    EditModeManagerFrame:Show()
    Equal(S[moon].alpha .. " " .. S[over].alpha, "1 1", "in Edit Mode too")
    EditModeManagerFrame:Hide()
    Equal(S[moon].alpha .. " " .. S[over].alpha, "0 0", "and hidden once Edit Mode closes")
    -- /ccm debug says so.
    noMana[8924], active = true, false
    B:RefreshAll()
    local report = ns.DebugReport()
    Equal(tostring(tostring(report:match("Moonfire | spell 8924 | [^\n]*")):match("| short true$") ~= nil) .. " "
        .. tostring(report:find(", show only when I can't afford it true\nutil bar:", 1, true) ~= nil), "true true",
        "/ccm debug: Moonfire short, and the bar's tick")
    -- Only the bar it's ticked on: Utility keeps its own.
    B:Assign("Wrath", "util")
    local wrath = B:Get("util").icons[1]
    usable[5176], noMana[5176] = false, true
    B:RefreshAll()
    Equal(S[wrath].alpha .. " " .. tostring(ns.BarData("util").onlyShort), "1 false", "Utility, unticked: as ever")
    usable[5176], noMana[5176] = nil, nil
    B:RefreshAll()
    Equal(S[wrath].alpha, 1, "and in full while castable")
    B:Assign("Wrath", nil)
    -- An extra Cooldowns bar has its own.
    local _, extra = B:AddBar("cd")
    B:Assign("Wrath", extra)
    B:SetOption(extra, "onlyShort", true)
    wrath = B:Get(extra).icons[1]
    Equal(S[wrath].alpha, 0, "an extra Cooldowns bar ticked: hidden while castable")
    usable[5176], noMana[5176] = false, true
    B:RefreshAll()
    Equal(S[wrath].alpha, 1, "and shown while short")
    usable[5176], noMana[5176] = nil, nil
    B:RemoveBar(extra)
    -- A wand shooting: still shown or hidden as your mana changes (its
    -- shots' waits never mattered here).
    moon = cd.icons[2]
    usable[8924], noMana[8924], active = nil, nil, false
    B:RefreshAll()
    RangedWorn = 5240
    Fire("START_AUTOREPEAT_SPELL")
    usable[8924], noMana[8924] = false, true
    Fire("SPELL_UPDATE_USABLE")
    NextFrame()
    local shooting = S[moon].alpha
    usable[8924], noMana[8924] = nil, nil
    Fire("SPELL_UPDATE_USABLE")
    NextFrame()
    Equal(shooting .. " " .. S[moon].alpha, "1 0", "wand shooting: shown while short, hidden once the mana is back")
    Fire("STOP_AUTOREPEAT_SPELL")
    NextFrame()
    RangedWorn = nil
    -- Unticked: as ever again.
    B:SetOption("cd", "onlyShort", false)
    moon, over = cd.icons[2], cd.icons[1]
    usable[8924], noMana[8924] = nil, nil
    B:RefreshAll()
    Equal(S[moon].alpha .. " " .. S[over].alpha .. " " .. Spots(), "1 1 " .. before, "unticked: in full again, in the same spots")
end

usable[8924], noMana[8924] = false, true
B:RefreshAll()
Equal(S[moon.texture].tint[3] == 1 and S[moon.texture].tint[1], .5, "blue when low on mana")
usable[8924], noMana[8924] = false, false
B:RefreshAll()
Equal(S[moon.texture].tint[1], .4, "grey when not usable")
usable[8924] = nil
range[8924] = false
B:RefreshAll()
Equal(S[moon.texture].tint[1], 1, "range ignored with no target")
target = true
B:RefreshAll()
Equal(S[moon.texture].tint[1] == .64 and S[moon.texture].tint[2], .15, "red when out of range")
range[8924] = SECRET
B:RefreshAll()
Equal(S[moon.texture].tint[1], 1, "a hidden range answer is never read")
target = false

usable[7384] = true
B:RefreshAll()
do
local glow = over.glow
Equal(tostring(S[glow].shown) .. " " .. tostring(S[glow].template) .. " " .. glow.ProcStartAnim.plays,
    "true ActionButtonSpellAlertTemplate 1", "reactive ability ready: Blizzard's proc glow, its burst played")
Equal(tostring(S[glow].parent == over.top) .. " " .. tostring(S[over.top].parent == over) .. " " .. S[glow].points[1][1] .. " "
    .. tostring(S[glow].points[1][2] == over), "true true CENTER true",
    "over the icon and centred on it, so the icons beside it and borders never cover it (a player saw only its top)")
local width, height = over:GetSize()
Equal(string.format("%g %g %g", width, S[glow].width / width, S[glow].height / height), width .. " 1.4 1.4",
    "spreading past the icon as Blizzard sizes it on its action bars")
B:RefreshAll()
Equal(glow.ProcStartAnim.plays, 1, "still ready: no second burst")
glow:Hide()
glow.ProcLoop:Stop()
glow:Show()
Equal(tostring(glow.ProcLoop.playing), "true", "hidden with its bar and shown again: the loop plays again")
Equal(S[moon.glow].shown, false, "normal spells never glow")
usable[7384] = false
B:RefreshAll()
Equal(tostring(S[glow].shown) .. " " .. tostring(glow.ProcStartAnim.playing) .. " " .. tostring(glow.ProcLoop.playing),
    "false false false", "the glow goes when it isn't usable, burst and loop stopped (Blizzard's OnHide leaves the loop running)")
usable[7384] = true
B:RefreshAll()
Equal(tostring(S[glow].shown) .. " " .. glow.ProcStartAnim.plays .. " " .. tostring(glow.ProcLoop.playing), "true 2 false",
    "usable again: a new burst, no old loop playing over it")
-- /ccm debug: a report to copy, with the reactive icon, the game's answer and its glow.
SlashCmdList.FECM("debug")
local report = S[FECMDebugFrame.edit].text or ""
Equal(tostring(S[FECMDebugFrame].shown) .. " " .. tostring(report:find("Overpower | spell 7384 | reactive true | usable true, no mana", 1, true) ~= nil)
    .. " " .. tostring(report:find("glow true (proc, loop", 1, true) ~= nil), "true true true",
    "/ccm debug: the reactive icon, the game's usable answer and its glow, ready to copy")
Equal(tostring(report:find("ready glow proc", 1, true) ~= nil), "true", "and the ready glow picked on the Look page")
-- On the /ccm window's layer and raised, so it never opens behind it.
local debugFrame, debugEdit = FECMDebugFrame, FECMDebugFrame.edit
Equal(Last(debugFrame, "SetFrameStrata") .. " " .. tostring(Last(debugFrame, "SetToplevel")) .. " " .. tostring(S[debugFrame].last.Raise ~= nil),
    "FULLSCREEN_DIALOG true true", "the debug box on the /ccm window's layer, raised as it shows")
-- A click in the text, or coming back to it, selects it all again.
for _, script in ipairs({ "OnMouseUp", "OnEditFocusGained" }) do
    S[debugEdit].last.HighlightText = nil
    S[debugEdit].scripts[script](debugEdit)
    Equal(script .. " " .. tostring(S[debugEdit].last.HighlightText ~= nil), script .. " true", "the whole report selected again, ready to copy")
end
FECMDebugFrame:Hide()
-- Ready glow (Look page): Gold edge swaps every icon's glow at once, the one
-- lit now too, Blizzard's put out with its burst and loop stopped; Proc glow
-- brings Blizzard's back, lit with a new burst. Each is made once and kept.
Equal(ns.Get("readyGlow"), "proc", "Blizzard's proc glow by default")
ns.Set("readyGlow", "edge")
B:ApplyGlow()
local edge = over.glow
local strips = {}
for _, obj in ipairs(objects) do
    if S[obj].parent == edge and S[obj].kind == "Texture" then strips[#strips + 1] = table.concat(S[obj].last.SetColorTexture, ",") end
end
Equal(tostring(edge ~= glow) .. " " .. tostring(edge.proc) .. " " .. tostring(S[edge].template) .. " " .. tostring(S[edge].parent == over.top)
    .. " " .. tostring(S[edge].shown) .. " " .. table.concat(strips, " "), "true nil nil true true 1,0.82,0,1 1,0.82,0,1 1,0.82,0,1 1,0.82,0,1",
    "Gold edge: the lit icon's glow swapped for a plain gold edge over it, four strips, lit at once")
Equal(tostring(S[glow].shown) .. " " .. tostring(glow.ProcStartAnim.playing) .. " " .. tostring(glow.ProcLoop.playing) .. " "
    .. tostring(glow.looping), "false false false nil", "Blizzard's put out, burst and loop stopped, so it isn't left stuck")
Equal(tostring(S[moon.glow].shown) .. " " .. tostring(moon.glow == moon.glows.edge) .. " " .. tostring(moon.glows.proc ~= nil),
    "false true true", "an unlit icon swaps too, and stays out")
B:RefreshAll()
Equal(tostring(over.glow == edge) .. " " .. tostring(S[edge].shown) .. " " .. glow.ProcStartAnim.plays, "true true 2",
    "refreshed while ready: the edge stays lit, Blizzard's not played again")
usable[7384] = false
B:RefreshAll()
Equal(S[edge].shown, false, "the edge goes once it isn't usable")
usable[7384] = true
B:RefreshAll()
Equal(S[edge].shown, true, "and comes back when it is")
ns.Set("readyGlow", "proc")
B:ApplyGlow()
local size = over:GetWidth()
Equal(tostring(over.glow == glow) .. " " .. tostring(S[glow].shown) .. " " .. glow.ProcStartAnim.plays .. " " .. tostring(glow.looping)
    .. " " .. tostring(S[edge].shown) .. " " .. string.format("%g", S[glow].width / size), "true true 3 true false 1.4",
    "Proc glow again: Blizzard's own back, lit with a new burst and sized round the icon; the edge out")
B:ApplyGlow()
Equal(glow.ProcStartAnim.plays, 3, "picked again: nothing changes")
usable[7384] = false
B:RefreshAll()
end
usable[7384] = SECRET
B:RefreshAll()
Equal(S[over.glow].shown, false, "a hidden usable answer is never read")
usable[7384] = nil
-- Procs: lit whenever the game lights the spell on your action bars, any
-- spell (Moonfire here), as its own action buttons ask.
do
    local lit = {}
    _G.C_SpellActivationOverlay = { IsSpellOverlayed = function(id) return lit[id] end }
    usable[7384] = false
    lit[moon.spellID] = true
    B:RefreshAll()
    Equal(tostring(S[moon.glow].shown) .. " " .. tostring(S[over.glow].shown), "true false",
        "a spell the game lights up on your action bars glows here too, reactive or not")
    lit[moon.spellID] = SECRETS.boolean
    B:RefreshAll()
    Equal(S[moon.glow].shown, false, "a hidden answer is never read")
    lit[moon.spellID] = false
    B:RefreshAll()
    Equal(S[moon.glow].shown, false, "and it goes when the game puts it out")
    local listening = 0
    for _, f in ipairs(frames) do
        if S[f].events.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW and S[f].events.SPELL_ACTIVATION_OVERLAY_GLOW_HIDE then listening = listening + 1 end
    end
    Equal(listening, 1, "told the moment the game lights one or puts it out")
    _G.C_SpellActivationOverlay = nil
    usable[7384] = nil
end
Equal(#printed, 0, "no errors")

-- Combat-only bars and moving -----------------------------------------------------------

B:SetOption("cd", "outOfCombat", "hide")
Equal(S[cd].shown, false, "only in combat: hidden out of combat")
Fire("PLAYER_REGEN_DISABLED")
Equal(S[cd].shown, true, "shown in combat")
Fire("PLAYER_REGEN_ENABLED")
Equal(S[cd].shown, false, "hidden again after")
B:SetUnlocked(true)
Equal(S[cd].shown and S[util].shown, true, "unlocked: every bar shows, even empty ones")
Equal(S[cd.mover].shown, true, "with its mover")
Equal(S[util].width, 3 * 36 + 2 * 4, "an empty bar keeps room to drag")
S[cd].cx, S[cd].cy = 520.04, 300
S[cd.mover].scripts.OnDragStart()
S[cd.mover].scripts.OnDragStop()
Equal(ns.BarData("cd").x, 20, "position saved from the centre")
Equal(ns.BarData("cd").y, -82, "by the top edge, so new rows grow down from it")
p = S[cd].points[1]
Equal(p[1] == "TOP" and p[4] == 20 and p[5], -82, "placed where it was dropped")
B:SetOption("cd", "outOfCombat", "show")
ns.Set("useBars", false)
B:Rebuild()
Equal(B:IsUnlocked(), false, "turning the bars off locks them")
Equal(S[cd].shown, false, "and hides them")
ns.Set("useBars", true)
B:Rebuild()

-- A new rank moves the bar onto it ------------------------------------------------------

Book(true)
do
    -- Several at once (a form shift): the bars laid out once, on the next
    -- frame, your spellbook read once.
    local from, scan, scans = #timers, ns.Spells.Scan, 0
    ns.Spells.Scan = function(...) scans = scans + 1 return scan(...) end
    Fire("SPELLS_CHANGED")
    Fire("SPELLS_CHANGED")
    local before = cd.icons[2].spellID
    Later(from)
    ns.Spells.Scan = scan
    Equal(before .. " " .. cd.icons[2].spellID .. " " .. scans, "8924 8925 1",
        "trained rank 3: the bar uses it on the next frame, laid out and read once for both changes")
end
Equal(ns.BarData("cd").spells[2], "Moonfire", "saved setup unchanged")

-- Kept over a reload ----------------------------------------------------------------------
-- Everything lives in the saved settings; nothing goes into the game's own.

do
    Equal(next(cvars), nil, "no game settings written")
    local saved = ForeverEnhancedCooldownManagerDB
    Environment(true)
    ns = Load(saved)
    B = ns.Bars
    Equal(B:Enabled(), true, "bars on again after a reload")
    Equal(table.concat(ns.BarData("cd").spells, ","), "Overpower,Moonfire", "bar spells kept")
    Equal(ns.BarData("cd").x, 20, "bar position kept")
    Equal(ns.BarData("util").x, nil, "unmoved bar keeps its default spot")
    Equal(B:Get("cd").count, 2, "and drawn")
    Equal(ns.firstInstall, false, "a kept settings file isn't a first install")

    -- Anything unexpected in the saved settings is put right at load.
    Environment()
    ns = Load({ useBars = true, bars = { cd = { size = 9999, spells = { "A", 7, "", "B" }, x = "nope", y = 3, hideReady = "maybe" },
        util = { whenReady = "fade", onCooldown = "fade", dimUnusable = "yes", dimOpacity = "dim", showGCD = "yes" },
        debuff = { onCooldown = 2, dimUnusable = 1, dimOpacity = 0 / 0, showGCD = 1 }, buff = { dimOpacity = 300 }, evil = { size = 3 } } })
    local data = ns.BarData("cd")
    Equal(data.dimOpacity .. " " .. ns.BarData("util").dimOpacity .. " " .. ns.BarData("debuff").dimOpacity .. " "
        .. ns.BarData("buff").dimOpacity, "40 40 40 90", "Dimmed icons: missing or not a number, 40% as before; too much, 90%")
    Equal(data.size, 64, "bad sizes clamped")
    Equal(table.concat(data.spells, ","), "A,B", "only names kept in a list")
    Equal(data.x, nil, "bad positions dropped")
    Equal(data.whenReady .. " " .. ns.BarData("util").whenReady, "show show", "bad flags and choices off")
    Equal(data.onCooldown .. " " .. tostring(data.dimUnusable) .. " | " .. ns.BarData("util").onCooldown .. " "
        .. tostring(ns.BarData("util").dimUnusable) .. " | " .. ns.BarData("debuff").onCooldown .. " "
        .. tostring(ns.BarData("debuff").dimUnusable), "show false | show false | show false",
        "On cooldown and Dim when you can't cast it: missing or bad, in full and off, as before they were there")
    Equal(tostring(data.showGCD) .. " " .. tostring(ns.BarData("util").showGCD) .. " " .. tostring(ns.BarData("debuff").showGCD),
        "false false false", "Show the global cooldown: missing or bad, off, as before it was there")
    Equal(ns.BarData("evil"), nil, "unknown bars ignored")
    -- Chosen, they're kept over a reload.
    Environment()
    ns = Load({ useBars = true, bars = { cd = { onCooldown = "hide", dimUnusable = true, dimOpacity = 65, showGCD = true },
        util = { onCooldown = "dim", dimOpacity = 5 }, buff = { dimOpacity = 42.4 } } })
    Equal(ns.BarData("cd").onCooldown .. " " .. tostring(ns.BarData("cd").dimUnusable) .. " " .. ns.BarData("util").onCooldown .. " "
        .. tostring(ns.BarData("util").dimUnusable), "hide true dim false", "each bar's own choices kept")
    Equal(tostring(ns.BarData("cd").showGCD) .. " " .. tostring(ns.BarData("util").showGCD), "true false",
        "and each bar's Show the global cooldown")
    Equal(ns.BarData("cd").dimOpacity .. " " .. ns.BarData("util").dimOpacity .. " " .. ns.BarData("buff").dimOpacity, "65 10 42",
        "each bar's Dimmed icons kept, too little raised to 10%, a fraction rounded")

    -- Hide when ready was a tick before Dim joined it: a bar that hid its
    -- ready icons still does, and the old setting goes.
    Environment()
    ns = Load({ useBars = true, bars = { cd = { hideReady = true }, util = { hideReady = false }, buff = { whenReady = "dim", hideReady = true } } })
    Equal(ns.BarData("cd").whenReady .. " " .. ns.BarData("util").whenReady .. " " .. ns.BarData("buff").whenReady, "hide show dim",
        "hide when ready kept as Hide, off as Show, and a choice already made kept")
    Equal(rawget(ns.BarData("cd"), "hideReady"), nil, "the old setting is gone")
end

-- Reactive abilities ----------------------------------------------------------------------
-- The gold edge goes on each spell the game data gates on something happening
-- in the fight (ns.REACTIVE, from Ranks.lua): after a dodge, parry or block, a
-- kill or an Enrage, or on a wounded target, and Overpower with the combo
-- point a dodge gives. Only while the game says it's usable: never while it
-- isn't, or while the answer is hidden. A spell gated by a stance (Intercept),
-- a Seal (Judgement), a form (Tiger's Fury) or an aura you put up yourself
-- (Swiftmend, Conflagrate, Rewind Time) never gets it.

do
    local REACTIVE = {
        { "Counterattack", 19306 }, { "Divine Grace", 1277370 }, { "Enraged Regeneration", 402913 }, { "Execute", 20658 },
        { "Hammer of Wrath", 24275 }, { "Mongoose Bite", 1495 }, { "Overpower", 7384 }, { "Raging Blow", 402911 },
        { "Revenge", 6572 }, { "Riposte", 14251 }, { "Victory Rush", 402927 },
    }
    local OTHERS = { { "Intercept", 20252 }, { "Judgement", 20271 }, { "Tiger's Fury", 5217 }, { "Swiftmend", 18562 },
        { "Conflagrate", 17962 }, { "Rewind Time", 401462 } }
    local listed, expected = {}, {}
    for name, value in pairs(ns.REACTIVE) do listed[#listed + 1] = name .. (value == true and "" or "=" .. tostring(value)) end
    table.sort(listed)
    for i, spell in ipairs(REACTIVE) do expected[i] = spell[1] end
    Equal(table.concat(listed, ", "), table.concat(expected, ", "),
        "the reactive abilities from the game data: these eleven, from five classes, and nothing else")

    -- All of them in the spellbook (Execute at rank 2, with rank 1 on the bar
    -- too), with the others, every one on the Cooldowns bar.
    Environment()
    local items = { { name = "Execute", subName = "Rank 1", spellID = 5308, iconID = 1 } }
    for _, spell in ipairs(REACTIVE) do
        items[#items + 1] = { name = spell[1], subName = spell[1] == "Execute" and "Rank 2" or "", spellID = spell[2], iconID = 1 }
    end
    for _, spell in ipairs(OTHERS) do items[#items + 1] = { name = spell[1], subName = "", spellID = spell[2], iconID = 1 } end
    book = { { name = "General", items = items } }
    local rns = Load({ useBars = true })
    local RB = rns.Bars
    local keys = {}
    for _, spell in ipairs(REACTIVE) do keys[#keys + 1] = spell[1] end
    keys[#keys + 1] = "Execute@1"
    for _, spell in ipairs(OTHERS) do keys[#keys + 1] = spell[1] end
    local added = 0
    for _, key in ipairs(keys) do
        if RB:Assign(key, "cd") then added = added + 1 end
    end
    local bar = RB:Get("cd")
    Equal(added .. " " .. bar.count, "18 18", "all eighteen on the bar")
    Equal(bar.icons[12].name .. " " .. bar.icons[12].spellID, "Execute@1 5308", "Execute's rank 1 on its own")
    local function Lit()
        local names = {}
        for i = 1, bar.count do
            if S[bar.icons[i].glow].shown then names[#names + 1] = bar.icons[i].name end
        end
        return table.concat(names, ", ")
    end
    local function Set(value, which)
        for _, spell in ipairs(which) do usable[spell[2]] = value end
    end
    local all = table.concat(expected, ", ") .. ", Execute@1"
    RB:RefreshAll()
    Equal(Lit(), all, "every reactive ability usable: each has the gold edge, a lower rank too; the others never")
    Set(false, REACTIVE)
    Set(false, OTHERS)
    usable[5308] = false
    RB:RefreshAll()
    Equal(Lit(), "", "none usable: no gold edge anywhere")
    Set(SECRET, REACTIVE)
    Set(SECRET, OTHERS)
    usable[5308] = SECRET
    RB:RefreshAll()
    Equal(Lit(), "", "a hidden usable answer is never read, so no gold edge")
    -- Each icon by its own answer: every other one usable.
    local odd = {}
    for i, spell in ipairs(REACTIVE) do
        usable[spell[2]] = i % 2 == 1
        if i % 2 == 1 then odd[#odd + 1] = spell[1] end
    end
    usable[5308] = false
    Set(true, OTHERS)
    RB:RefreshAll()
    Equal(Lit(), table.concat(odd, ", "), "each lit only while it's usable itself; the stance, Seal, form and own-aura spells, usable, never")
    -- In a fight, the same: the edge comes and goes with the game's own
    -- events, as the answer changes.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    Set(true, REACTIVE)
    usable[5308] = true
    -- A cast's burst of events refreshes the icons once, on the next frame.
    cooldownCalls = {}
    for _, event in ipairs({ "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE", "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE" }) do
        Fire(event)
    end
    local waiting = #cooldownCalls
    NextFrame(RB)
    NextFrame(RB)
    Equal(waiting .. " " .. #cooldownCalls .. " " .. Lit(), "0 18 " .. all,
        "in a fight: lit as each becomes usable, four events refreshing the 18 icons once, on the next frame")
    usable[7384] = false
    Fire("SPELL_UPDATE_USABLE")
    NextFrame(RB)
    Equal(Lit():find("Overpower", 1, true), nil, "and Overpower's goes once it's used")
    -- A new target: Execute and Hammer of Wrath follow its health.
    usable[20658], usable[5308], usable[24275] = false, false, false
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    NextFrame(RB)
    Equal(Lit():find("Execute", 1, true) or Lit():find("Hammer", 1, true), nil, "a healthy new target: no edge on Execute or Hammer of Wrath")
    target = false
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(#printed, 0, "no errors from reactive abilities")
end

-- Lit in any stance (a player's idea, 23 Nov 2026): Overpower lit by the
-- dodge's combo point while the game says it's unusable (Berserker Stance).
-- Off by default; your combo points heard only while ticked with Overpower
-- on a bar; rage never refreshes anything; a secret point counts as none.
do
    Environment()
    book = { { name = "Arms", items = { { name = "Overpower", subName = "Rank 1", spellID = 7384, iconID = 1 },
        { name = "Hamstring", subName = "Rank 1", spellID = 1715, iconID = 1 } } } }
    -- As seen in game (23 Nov 2026): the point is in your combo points power,
    -- while GetComboPoints stays 0 (read only as a backup: oldPoints).
    local points, oldPoints = 0, 0
    Enum.PowerType = { ComboPoints = 4 }
    _G.UnitPower = function(unit, kind)
        if kind ~= 4 then return 0 end
        assert(unit == "player")
        return points
    end
    _G.GetComboPoints = function(unit, other)
        assert(unit == "player" and other == "target")
        return oldPoints
    end
    local sns = Load({ useBars = true })
    local SB = sns.Bars
    SB:Assign("Overpower", "cd")
    SB:Assign("Hamstring", "cd")
    local bar = SB:Get("cd")
    local driver = SB.driver
    local function Lit(i) return tostring(S[bar.icons[i].glow].shown and true or false) end
    local function Heard() return tostring(S[driver].events.UNIT_POWER_FREQUENT and true or false) end
    usable[7384], usable[1715] = false, false
    target, points = true, 1
    SB:RefreshAll()
    Equal(tostring(sns.Get("anyStance")) .. " " .. Lit(1) .. " " .. Heard() .. " " .. tostring(SB:LitInAnyStance()),
        "false false false false", "off by default: Overpower unusable in Berserker Stance stays unlit, nothing heard")
    Equal(tostring(SB:SetAnyStance(true)) .. " " .. tostring(SB:SetAnyStance(true)) .. " " .. Heard(), "true false true",
        "ticked: saved once, your combo points heard")
    NextFrame(SB)
    Equal(Lit(1) .. " " .. Lit(2), "true false", "the dodge's point lights Overpower in any stance; Hamstring never")
    points = 0
    Fire("UNIT_POWER_FREQUENT", "player", "RAGE")
    NextFrame(SB)
    Equal(Lit(1), "true", "rage ticking refreshes nothing")
    Fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    NextFrame(SB)
    Equal(Lit(1), "false", "the point used or gone: out at once")
    points = SECRET
    Fire("UNIT_POWER_FREQUENT", "player", SECRET)
    NextFrame(SB)
    Equal(Lit(1), "false", "a secret point counts as none")
    points, oldPoints = 0, 1
    Fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    NextFrame(SB)
    Equal(Lit(1), "true", "GetComboPoints' point lights it too, as a backup")
    oldPoints = 0
    points, target = 1, false
    Fire("PLAYER_TARGET_CHANGED")
    NextFrame(SB)
    Equal(Lit(1), "false", "no target: unlit")
    target = true
    usable[7384] = true
    points = 0
    Fire("SPELL_UPDATE_USABLE")
    NextFrame(SB)
    Equal(Lit(1), "true", "in Battle Stance the game's own answer still lights it")
    usable[7384] = false
    Equal(tostring(SB:SetAnyStance(false)) .. " " .. Heard() .. " " .. tostring(sns.Get("anyStance")), "true false false",
        "unticked: points no longer heard")
    points = 1
    NextFrame(SB)
    Equal(Lit(1), "false", "and the point no longer lights it")
    SB:SetAnyStance(true)
    SB:Remove("cd", 1)
    Equal(bar.icons[1].name .. " " .. Heard(), "Hamstring false", "ticked but no Overpower on a bar: nothing heard")
    _G.GetComboPoints = nil
    _G.UnitPower = function() return 0 end
    Enum.PowerType = nil
    target = false
    Equal(#printed, 0, "no errors from Lit in any stance")
end

-- A client in another language (a player's report, 23 Nov 2026): your
-- spellbook gives every spell's name in that language, so the reactive
-- abilities are found by the spell IDs of their ranks instead of by their
-- English names. Lower ranks and Lit in any stance the same way; an item
-- never counts.
do
    Environment()
    book = { { name = "Waffen", items = {
        { name = "Ueberwaeltigen", subName = "Rang 1", spellID = 7384, iconID = 1 },
        { name = "Rache", subName = "Rang 1", spellID = 6572, iconID = 1 },
        { name = "Hinrichten", subName = "Rang 2", spellID = 20658, iconID = 1 },
        { name = "Hinrichten", subName = "Rang 1", spellID = 5308, iconID = 1 },
        { name = "Kniesehne", subName = "Rang 1", spellID = 1715, iconID = 1 },
    } } }
    local gns = Load({ useBars = true })
    local GB = gns.Bars
    for _, key in ipairs({ "Ueberwaeltigen", "Rache", "Hinrichten", "Hinrichten@1", "Kniesehne" }) do
        GB:Assign(key, "cd")
    end
    local bar = GB:Get("cd")
    Equal(bar.count, 5, "all five on the bar, named in the client's language")
    local flags = {}
    for i = 1, bar.count do
        flags[i] = bar.icons[i].name .. "=" .. tostring(bar.icons[i].reactive) .. "/" .. tostring(bar.icons[i].anyStance)
    end
    Equal(table.concat(flags, " "),
        "Ueberwaeltigen=true/true Rache=true/nil Hinrichten=true/nil Hinrichten@1=true/nil Kniesehne=false/nil",
        "found by spell ID: the reactive ones and Overpower's own choice, a lower rank too; Hamstring neither")
    local function Lit()
        local names = {}
        for i = 1, bar.count do
            if S[bar.icons[i].glow].shown then names[#names + 1] = bar.icons[i].name end
        end
        return table.concat(names, ", ")
    end
    usable[7384], usable[6572], usable[20658], usable[5308], usable[1715] = true, true, true, true, true
    GB:RefreshAll()
    Equal(Lit(), "Ueberwaeltigen, Rache, Hinrichten, Hinrichten@1",
        "the gold edge still goes on each reactive ability, whatever the client's language")
    usable[7384] = false
    GB:RefreshAll()
    Equal(Lit(), "Rache, Hinrichten, Hinrichten@1", "and goes once it's used")
    Equal(tostring(GB:Reactive(nil)) .. " " .. tostring(GB:Reactive({ kind = "item", name = "Rache", itemID = 1 })),
        "false false", "nothing and an item are never reactive")
    usable[7384], usable[6572], usable[20658], usable[5308], usable[1715] = nil, nil, nil, nil, nil
    Equal(#printed, 0, "no errors on a client in another language")
end

-- Buffs bar -------------------------------------------------------------------------------

Environment()
ns = Load({ useBars = true })
B = ns.Bars
local buffs = B:Get("buff")
watched[buffs] = true
Equal(#containers, 2, "one secure aura container for each aura bar")
local box = containers[1]
Equal(S[box].unit, "player", "watching your own buffs")
local slots = S[box].slots
Equal(slots.b16 ~= nil and slots.b17 == nil, true, "sixteen buff slots")
Equal(slots.b1.filter, "HELPFUL", "helpful auras only")
Equal(slots.b1.enabled, false, "slots start switched off")
Equal(tostring(InSight(buffs)) .. " " .. tostring(S[buffs].shown), "false true",
    "an empty Buffs bar stays out of sight: gone right out, never hidden, as it holds a container")
local b1 = slots.b1
Equal(S[b1.button].last.SetAllPoints[1], buffs.holders[1], "each slot follows the addon's own holder")
Equal(S[b1.button].last.EnableMouse[1], false, "slots never take the mouse")
Equal(b1.supplied.SetIcon ~= nil and b1.supplied.SetDurationCooldown ~= nil and b1.supplied.SetApplicationCount ~= nil, true, "icon, sweep and stack count supplied")
Equal(S[b1.supplied.SetDurationCooldown].last.SetSwipeTexture[1], "Interface\\Buttons\\WHITE8X8", "square sweep")
Equal(S[b1.supplied.SetDurationCooldown].last.SetReverse[1], true, "buff sweep runs the buff way")
Equal(S[b1.supplied.SetDurationCooldown].last.SetCountdownFont[1], "FECMFont18", "big buff timers")
Equal(Last(b1.supplied.SetIcon, "SetTexCoord"), .08, "buff icons zoomed like the rest")

local anchor = S[box].points[1]
Equal(#S[box].points == 1 and anchor[1] == "CENTER" and anchor[2] == buffs and anchor[3], "CENTER", "container held by its centre, so packed buffs stay centred")

-- Packed (the default): one group per buff, in order, only active ones shown.
local groups = S[box].groups
Equal(B:SetAura("buff", "Thorns", true), true, "Thorns ticked")
local g1 = groups.g1
Equal(g1 ~= nil and g1.enabled, true, "its group switched on")
Equal(g1.filter, "HELPFUL", "helpful auras only")
Equal(g1.max, 1, "one icon per group")
Equal(g1.filters.includeSpellIDs[467] and g1.filters.includeSpellIDs[9910], true, "any rank of Thorns")
Equal(g1.layout.layoutIndex, 1, "first in line")
Equal(S[g1.button].width == 36 and S[g1.button].height, 36, "group icons drawn at the base size")
Equal(g1.supplied.SetIcon ~= nil and g1.supplied.SetDurationCooldown ~= nil, true, "with icon and sweep")
Equal(slots.b1.enabled, false, "fixed slots stay off")
Equal(InSight(buffs), true, "the bar shows")
B:SetAura("buff", "Clearcasting", true)
Equal(groups.g2.filters.includeSpellIDs[16870] and groups.g2.layout.layoutIndex, 2, "a proc next in line")
Equal(groups.g3, nil, "groups made only as needed")
B:Move("buff", 2, -1)
Equal(groups.g1.filters.includeSpellIDs[16870] and groups.g2.filters.includeSpellIDs[467], true, "reordering reorders the groups")
B:SetOption("buff", "size", 44)
Equal(S[box].scale, 44 / 36, "icon size scales the packed row")
Equal(math.abs(groups.g1.layout.groupSpacing - 4 * 36 / 44) < 1e-9, true, "spacing kept in screen units")
B:SetOption("buff", "size", 36)
local g1Timer = groups.g1.supplied.SetDurationCooldown
Equal(Last(g1Timer, "SetHideCountdownNumbers"), false, "buff countdowns shown by default")
B:SetOption("buff", "showTimer", false)
Equal(Last(g1Timer, "SetHideCountdownNumbers"), true, "and hidden when asked")
B:SetOption("buff", "showTimer", true)
B:Move("buff", 2, -1)
B:Assign("Thorns", "cd")
Equal(B:HasAura("buff", "Thorns"), true, "a spell can be on a cooldown bar and the Buffs bar")
Equal(B:Find("Thorns"), "cd", "and stays on its cooldown bar")
B:Assign("Thorns", nil)
Equal(S[buffs.holders[1]].shown, false, "no placeholders while packed")

-- Fixed, with missing buffs greyed: one slot per buff in its own spot.
B:SetOption("buff", "showMissing", true)
Equal(groups.g1.enabled or groups.g2.enabled, false, "groups switched off")
Equal(slots.b1.enabled and slots.b2.enabled, true, "slots switched on")
Equal(slots.b1.filters.includeSpellIDs[467], true, "Thorns in the first spot")
Equal(S[box].scale, 1, "fixed spots take their size from the holders")
Equal(S[buffs.holders[1]].shown and S[buffs.holders[1].icon].shown, true, "shown greyed when asked")
Equal(S[buffs.holders[1].icon].desaturated, true, "in grey")
B:SetOption("buff", "size", 54)
Equal(S[slots.b1.supplied.SetDurationCooldown].last.SetCountdownFont[1], "FECMFont27", "a fixed spot's numbers follow its size")
B:SetOption("buff", "size", 36)

-- Nothing touches the secure slots, or shows or hides the bar, in combat.
Fire("PLAYER_REGEN_DISABLED")
lockdown = true
B:SetAura("buff", "Clearcasting", false)
Equal(containerCallsInCombat, 0, "no slot or group changes in combat")
Equal(slots.b2.enabled, true, "Clearcasting's slot waits")
B:SetOption("buff", "outOfCombat", "hide")
Equal(S[buffs].alpha, 1, "only in combat: visible in a fight")
ns.Set("useBars", false)
B:Rebuild()
Equal(S[buffs].combatToggle, nil, "never shown or hidden in combat")
Equal(InSight(buffs), true, "going waits for the fight to end")
lockdown = false
Fire("PLAYER_REGEN_ENABLED")
Equal(tostring(InSight(buffs)) .. " " .. tostring(S[buffs].shown), "false true", "gone right out after the fight, never hidden")
Equal(slots.b1.enabled or slots.b2.enabled, false, "and every slot switched off")
ns.Set("useBars", true)
B:Rebuild()
Equal(slots.b1.enabled, true, "back on with the bars")
Equal(slots.b2.enabled, false, "Clearcasting's change applied")
Equal(S[buffs].alpha, 0, "only in combat: faded out of combat")
B:SetOption("buff", "showMissing", false)
Equal(groups.g1.enabled and slots.b1.enabled == false, true, "back to packed")
Equal(groups.g2.enabled, false, "Clearcasting's group off after being unticked")
Equal(#printed, 0, "no errors")

-- Hide while my pet is out and Hide outside instances (a player's idea): a
-- Buffs bar's own, off unless ticked; gone right out (never hidden), in a
-- fight too, and back while unlocked.
do
    local oldExists, oldInside = _G.UnitExists, _G.IsInInstance
    local pet, inside = false, false
    _G.UnitExists = function(unit) if unit == "pet" then return pet end return oldExists(unit) end
    _G.IsInInstance = function() return inside, inside and "party" or "none" end
    B:SetOption("buff", "outOfCombat", "show")
    Equal(tostring(ns.BarData("buff").hidePet) .. " " .. tostring(ns.BarData("buff").hideOutside)
        .. " " .. tostring(ns.BarData("debuff").hidePet), "false false false", "both off unless ticked, a Buffs bar's only")
    pet = true
    Fire("UNIT_PET", "player")
    Equal(S[buffs].alpha, 1, "unticked: a pet out changes nothing")
    B:SetOption("buff", "hidePet", true)
    Equal(tostring(S[buffs].alpha) .. " " .. tostring(S[buffs].shown), "0 true", "pet out: gone right out, never hidden")
    pet = false
    Fire("UNIT_PET", "player")
    Equal(S[buffs].alpha, 1, "pet dismissed: back")
    pet = true
    Fire("UNIT_PET", "player")
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    Equal(S[buffs].alpha, 0, "still gone in a fight")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    B:SetOption("buff", "hidePet", false)
    Equal(S[buffs].alpha, 1, "unticked: back")
    B:SetOption("buff", "hideOutside", true)
    Equal(S[buffs].alpha, 0, "outside an instance: gone")
    B:SetUnlocked(true)
    Equal(S[buffs].alpha, 1, "back while unlocked")
    B:SetUnlocked(false)
    inside = true
    Fire("PLAYER_ENTERING_WORLD")
    Equal(S[buffs].alpha, 1, "in a dungeon: shown")
    B:SetOption("buff", "hideOutside", false)
    ns.BarData("debuff").hidePet = true
    Equal(tostring(ns.BarData("debuff").hidePet), "false", "never on another kind of bar")
    _G.UnitExists, _G.IsInInstance = oldExists, oldInside
    Equal(#printed, 0, "no errors")
end

-- Hide with my pet and Only in instances, ticked buff by buff (a player's
-- idea: for single buffs, not the whole bar): a Buffs bar's own, off unless
-- ticked, kept by name in your profile. A ticked buff is left off the bar
-- while your pet is out, or while you're outside an instance, the rest
-- staying; the bar follows your pet (UNIT_PET) and the zone (a loading
-- screen, ZONE_CHANGED_NEW_AREA) at once out of a fight and right after one
-- in it, never touching the game's aura container in the fight. Taken off
-- the bar, a buff's ticks go with it.
do
    local oldExists, oldInside = _G.UnitExists, _G.IsInInstance
    local pet, inside = false, true
    _G.UnitExists = function(unit) if unit == "pet" then return pet end return oldExists(unit) end
    _G.IsInInstance = function() return inside, inside and "party" or "none" end
    B:SetAura("buff", "Clearcasting", true)
    B:SetAura("buff", "Nature's Grace", true)
    -- The buffs on the bar as laid out, in order, and its groups switched on.
    local function Shown()
        local names, on = {}, {}
        for i = 1, buffs.count do names[i] = buffs.names[i] end
        for i = 1, 3 do on[i] = groups["g" .. i] and groups["g" .. i].enabled and "on" or "off" end
        return table.concat(names, ",") .. " " .. table.concat(on, " ")
    end
    local store = ns.ProfileLists()
    -- What's kept in your profile under a field, by bar: the names ticked.
    local function Kept(field)
        local out = {}
        for key, set in pairs(type(store[field]) == "table" and store[field] or {}) do
            for name in pairs(set) do out[#out + 1] = key .. ":" .. name end
        end
        table.sort(out)
        return table.concat(out, ",")
    end
    Equal(Shown() .. " | " .. tostring(B:HidesWithPet("buff", "Thorns")) .. " " .. tostring(B:OnlyInInstances("buff", "Thorns"))
        .. " [" .. Kept("hideWithPet") .. "] [" .. Kept("onlyInInstances") .. "]",
        "Thorns,Clearcasting,Nature's Grace on on on | false false [] []",
        "all three on the bar, both off unless ticked, nothing kept for them")
    pet = true
    Fire("UNIT_PET", "player")
    Equal(Shown(), "Thorns,Clearcasting,Nature's Grace on on on", "unticked: a pet out changes nothing")
    Equal(tostring(B:SetHideWithPet("buff", "Thorns", true)) .. " " .. tostring(B:HidesWithPet("buff", "Thorns")) .. " "
        .. Kept("hideWithPet") .. " | " .. Shown(), "true true buff:Thorns | Clearcasting,Nature's Grace on on off",
        "Hide with my pet ticked with your pet out: Thorns alone left off, the rest close up")
    Equal(groups.g1.filters.includeSpellIDs[16870] ~= nil and groups.g2.filters.includeSpellIDs[16886] ~= nil, true,
        "the game's groups told Clearcasting and Nature's Grace")
    pet = false
    Fire("UNIT_PET", "player")
    Equal(Shown(), "Thorns,Clearcasting,Nature's Grace on on on", "pet dismissed: Thorns back, at once")
    -- In a fight: nothing set up until it ends, then it follows.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    local calls = containerCallsInCombat
    pet = true
    Fire("UNIT_PET", "player")
    Equal(Shown() .. " " .. tostring(containerCallsInCombat - calls), "Thorns,Clearcasting,Nature's Grace on on on 0",
        "pet summoned in a fight: the bar waits, the game's container untouched")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Shown(), "Clearcasting,Nature's Grace on on off", "and Thorns goes once the fight ends")
    pet = false
    Fire("UNIT_PET", "player")
    -- Only in instances on Nature's Grace: in the open world it goes; a
    -- dungeon (a loading screen) brings it back; a new zone counts too.
    inside = false
    Equal(tostring(B:SetOnlyInInstances("buff", "Nature's Grace", true)) .. " " .. tostring(B:OnlyInInstances("buff", "Nature's Grace"))
        .. " | " .. Shown(), "true true | Thorns,Clearcasting on on off", "Only in instances ticked outside one: Nature's Grace goes")
    inside = true
    Fire("PLAYER_ENTERING_WORLD")
    Equal(Shown(), "Thorns,Clearcasting,Nature's Grace on on on", "in a dungeon: back")
    inside = false
    Fire("ZONE_CHANGED_NEW_AREA")
    Equal(Shown(), "Thorns,Clearcasting on on off", "out in a new zone: gone again")
    -- A zone change in a fight waits for it too.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    calls = containerCallsInCombat
    inside = true
    Fire("ZONE_CHANGED_NEW_AREA")
    Equal(Shown() .. " " .. tostring(containerCallsInCombat - calls), "Thorns,Clearcasting on on off 0", "in a fight: it waits")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Shown(), "Thorns,Clearcasting,Nature's Grace on on on", "back once it ends")
    -- Both at once: each left off for its own reason. With missing buffs
    -- greyed, a buff left off has no greyed spot either.
    pet, inside = true, false
    Fire("UNIT_PET", "player")
    Equal(Shown(), "Clearcasting on off off", "pet out and outside an instance: both left off")
    B:SetOption("buff", "showMissing", true)
    Equal(buffs.count .. " " .. tostring(S[buffs.holders[1]].shown) .. " " .. tostring(S[buffs.holders[2]].shown) .. " "
        .. tostring(slots.b1.filters.includeSpellIDs[16870] ~= nil) .. " " .. tostring(slots.b2.enabled),
        "1 true false true false", "missing ones greyed: one spot, Clearcasting's, none for the two left off")
    B:SetOption("buff", "showMissing", false)
    -- Unticked, at once.
    B:SetHideWithPet("buff", "Thorns", false)
    Equal(Shown(), "Thorns,Clearcasting on on off", "Hide with my pet unticked: Thorns back with your pet out")
    -- When the game won't say, nothing is left off.
    _G.IsInInstance = nil
    B:Rebuild()
    Equal(Shown(), "Thorns,Clearcasting,Nature's Grace on on on", "no IsInInstance: nothing left off")
    _G.IsInInstance = function() return inside, inside and "party" or "none" end
    -- Hide in BGs on Clearcasting (armrule, 24 Dec 2026): outside a
    -- battleground nothing changes; in one it goes (and Nature's Grace,
    -- Only in instances, shows: a battleground is an instance); in a
    -- dungeon it's back.
    B:Rebuild()
    Equal(tostring(B:SetHideInBattlegrounds("buff", "Clearcasting", true)) .. " " .. tostring(B:HidesInBattlegrounds("buff", "Clearcasting"))
        .. " | " .. Shown(), "true true | Thorns,Clearcasting on on off", "Hide in BGs ticked outside one: nothing changes")
    local kind = "pvp"
    _G.IsInInstance = function() return inside, inside and kind or "none" end
    inside = true
    Fire("PLAYER_ENTERING_WORLD")
    Equal(Shown(), "Thorns,Nature's Grace on on off", "in a battleground: Clearcasting goes, Nature's Grace shows")
    kind = "party"
    Fire("PLAYER_ENTERING_WORLD")
    Equal(Shown(), "Thorns,Clearcasting,Nature's Grace on on on", "in a dungeon: Clearcasting back")
    Equal(tostring(B:SetHideInBattlegrounds("debuff", "Moonfire", true)), "false", "Hide in BGs only on a Buffs bar")
    B:SetHideInBattlegrounds("buff", "Clearcasting", false)
    inside = false
    _G.IsInInstance = function() return inside, inside and "party" or "none" end
    Fire("PLAYER_ENTERING_WORLD")
    -- Never on another kind of bar, nor for an entry not on the bar.
    B:SetAura("debuff", "Moonfire", true)
    Equal(tostring(B:SetHideWithPet("debuff", "Moonfire", true)) .. " " .. tostring(B:SetOnlyInInstances("debuff", "Moonfire", true)) .. " "
        .. tostring(B:SetHideWithPet("buff", "Wrath", true)) .. " " .. tostring(B:HidesWithPet("debuff", "Moonfire")) .. " "
        .. tostring(store.hideWithPet.debuff) .. " [" .. Kept("hideWithPet") .. "]", "false false false false nil []",
        "only for a buff on a Buffs bar")
    B:SetAura("debuff", "Moonfire", false)
    -- Taken off the bar, its tick goes with it; put back, it starts afresh.
    Equal(Kept("onlyInInstances"), "buff:Nature's Grace", "Only in instances kept for Nature's Grace")
    B:SetAura("buff", "Nature's Grace", false)
    Equal("[" .. Kept("onlyInInstances") .. "]", "[]", "taken off: its Only in instances goes too")
    B:SetAura("buff", "Nature's Grace", true)
    Equal(tostring(B:OnlyInInstances("buff", "Nature's Grace")) .. " " .. Shown(), "false Thorns,Clearcasting,Nature's Grace on on on",
        "put back: unticked, shown")
    B:SetAura("buff", "Clearcasting", false)
    B:SetAura("buff", "Nature's Grace", false)
    pet, inside = false, true
    _G.UnitExists, _G.IsInInstance = oldExists, oldInside
    Equal(#printed, 0, "no errors")
end
local kept = ForeverEnhancedCooldownManagerDB
Equal(tostring(kept.bars.buff.showMissing) .. " " .. tostring(kept.bars.buff.showTimer), "false true", "Buffs bar options saved")
Equal(table.concat(kept.profiles[ns.ProfileName()].buff, ","), "Thorns", "and its list, in your profile")
Equal(S[buffs.mover.label].text, "Buffs", "mover label is the bar's name")
Equal(S[buffs.mover.label].points[1][1], "CENTER", "inside the highlight")

-- Debuffs bar -------------------------------------------------------------------------------

Environment()
ns = Load({ useBars = true })
B = ns.Bars
local debuffs = B:Get("debuff")
local dbox = containers[2]
Equal(S[dbox].unit, "target", "the Debuffs bar watches your target")
Equal(S[dbox].slots.b1.filter, "HARMFUL|PLAYER", "for your harmful auras")
Equal(B:SetAura("debuff", "Moonfire", true), true, "Moonfire ticked onto Debuffs")
local dg1 = S[dbox].groups.g1
Equal(dg1.filter, "HARMFUL|PLAYER", "its icon looks at your debuffs")
Equal(dg1.filters.isFromPlayerOrPlayerPet, true, "only the ones you cast")
Equal(dg1.filters.includeSpellIDs[8921] and dg1.filters.includeSpellIDs[8924], true, "any rank of Moonfire")
Equal(S[containers[1]].groups.g1, nil, "the Buffs bar is left alone")
Equal(S[containers[1]].slots.b1.filters, nil, "and its slots too")
Equal(InSight(debuffs), true, "the bar shows")
local before = S[dbox].refreshes or 0
target, hostile = true, true
Fire("PLAYER_TARGET_CHANGED")
Equal(S[dbox].refreshes, before + 1, "a new target is looked at straight away")
B:SetOption("debuff", "showMissing", true)
Equal(S[debuffs.holders[1].icon].alpha, .45, "missing debuffs greyed while you have a target")
Equal(S[dbox].slots.b1.filters.isFromPlayerOrPlayerPet, true, "fixed spots also show only yours")
target = false
Fire("PLAYER_TARGET_CHANGED")
Equal(S[debuffs.holders[1].icon].alpha, 0, "no greyed spots without a target")
target, hostile = true, false
Fire("PLAYER_TARGET_CHANGED")
Equal(S[debuffs.holders[1].icon].alpha, 0, "nor on a friendly one")
hostile = SECRET
Fire("PLAYER_TARGET_CHANGED")
Equal(S[debuffs.holders[1].icon].alpha, .45, "a hidden answer shows them")
hostile = true
Fire("PLAYER_REGEN_DISABLED")
lockdown = true
Fire("PLAYER_TARGET_CHANGED")
Equal(containerCallsInCombat, 0, "a target change in combat sets nothing up")
lockdown = false
Fire("PLAYER_REGEN_ENABLED")
-- Keep them greyed with no target (a player's idea, the Debuffs bar's own):
-- the greyed spots stay with no target or a friendly one, a debuff still
-- lighting in its slot over its spot. Out of combat Fade or Hide still
-- apply to the whole bar. (In a closure: the main chunk is at 200 locals.)
;(function()
    local spot = debuffs.holders[1]
    local function Seen() return tostring(S[spot.icon].alpha) .. " " .. tostring(InSight(spot.icon)) end
    Equal(tostring(ns.BarData("debuff").greyedNoTarget) .. " " .. tostring(ns.BarData("buff").greyedNoTarget), "false false",
        "keep them greyed: off unless ticked")
    B:SetOption("debuff", "greyedNoTarget", true)
    target = false
    Fire("PLAYER_TARGET_CHANGED")
    local kept = Seen()
    target, hostile = true, false
    Fire("PLAYER_TARGET_CHANGED")
    kept = kept .. " | " .. Seen()
    target, hostile = true, true
    Fire("PLAYER_TARGET_CHANGED")
    kept = kept .. " | " .. Seen() .. " " .. tostring(S[dbox].slots.b1.enabled) .. " "
        .. tostring(S[dbox].slots.b1.filters.includeSpellIDs[8921] == true)
    Equal(kept, "0.45 true | 0.45 true | 0.45 true true true",
        "ticked: greyed in sight with no target and with a friendly one; with an enemy, its slot still there to light Moonfire")
    -- Out of combat Show, Fade and Hide, with nothing targeted.
    target = false
    Fire("PLAYER_TARGET_CHANGED")
    -- /ccm debug says so, under the Debuffs bar's entries.
    SlashCmdList.FECM("debug")
    local report = S[FECMDebugFrame.edit].text
    FECMDebugFrame:Hide()
    Equal(tostring(report:find("\n  missing greyed true, keep greyed with no target true, out of combat show, greyed spots up true", 1, true)
        ~= nil) .. " " .. tostring(select(2, report:gsub("keep greyed with no target", ""))), "true 1",
        "/ccm debug: the Debuffs bar's greyed spots, kept with no target and up, on its own line only")
    local seen = {}
    for _, mode in ipairs({ "show", "fade", "hide" }) do
        B:SetOption("debuff", "outOfCombat", mode)
        seen[#seen + 1] = mode .. " " .. tostring(S[debuffs].alpha) .. " " .. tostring(InSight(spot.icon))
    end
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    seen[#seen + 1] = "fight " .. tostring(S[debuffs].alpha) .. " " .. Seen()
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    target = false
    Fire("PLAYER_TARGET_CHANGED")
    seen[#seen + 1] = "cleared " .. Seen() .. " " .. containerCallsInCombat
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(table.concat(seen, ", "), "show 1 true, fade 0.3 true, hide 0 false, fight 1 0.45 true, cleared 0.45 true 0",
        "no target: Show shows them, Fade faintly, Hide not at all; in a fight they stay as you target and clear, setting nothing up")
    B:SetOption("debuff", "outOfCombat", "show")
    -- Missing debuffs greyed off: nothing to keep (packed, only those up).
    B:SetOption("debuff", "showMissing", false)
    Equal(tostring(ns.BuffBar:KeepGreyed(ns.BarData("debuff"))) .. " " .. tostring(S[spot].shown) .. " "
        .. tostring(ns.BarData("debuff").greyedNoTarget), "false false true", "missing debuffs greyed off: no spots, the tick's own choice kept")
    B:SetOption("debuff", "showMissing", true)
    Equal(Seen(), "0.45 true", "and back with it, with no target")
    B:SetOption("debuff", "greyedNoTarget", false)
    Equal(Seen(), "0 false", "unticked: gone with no target, as before")
    -- Only on the Debuffs bar: saved true on the Buffs bar, or anything but true, reads as off.
    ns.BarData("buff").greyedNoTarget = true
    ns.BarData("debuff").greyedNoTarget = "yes"
    Equal(tostring(ns.BarData("buff").greyedNoTarget) .. " " .. tostring(ns.BarData("debuff").greyedNoTarget), "false false",
        "only the Debuffs bar's, and only true or false")
end)()
-- Light up for anyone's debuffs (a player's idea, 23 Nov 2026: a warlock who
-- wants to see which curses the other warlocks in his raid already have on
-- the boss): the bar's icons light for their debuffs whoever cast them,
-- through a second set of slots and groups of its own. Off unless ticked, the
-- Debuffs bars' only. (What the sets watch and what lights them is checked in
-- Tools/TestAuraContainers.lua.)
;(function()
    local F = ns.BuffBar
    Equal(tostring(ns.BarData("debuff").anyCaster) .. " " .. tostring(ns.BarData("buff").anyCaster) .. " "
        .. tostring(ns.BarData("cd").anyCaster) .. " " .. tostring(F:Anyone("debuff", ns.BarData("debuff"))),
        "false false false false", "off unless ticked, on every bar")
    B:SetOption("debuff", "anyCaster", true)
    Equal(tostring(ns.BarData("debuff").anyCaster) .. " " .. tostring(F:Anyone("debuff", ns.BarData("debuff"))) .. " "
        .. tostring(F:Anyone("buff", { anyCaster = true })) .. " " .. tostring(F:Anyone("cd", { anyCaster = true })),
        "true true false false", "ticked on the Debuffs bar; never on a Buffs or cooldown bar, which have no filter of their own for it")
    Equal(tostring(debuffs.anySlots) .. " " .. tostring(debuffs.anyNow) .. " " .. tostring(debuffs.holders[1].anySlot ~= nil) .. " "
        .. tostring(debuffs.holders[1].slot == debuffs.holders[1].anySlot), "true true true true",
        "its second set made the first time it's on, and its spots now use it")
    B:SetOption("debuff", "anyCaster", false)
    Equal(tostring(debuffs.anyNow) .. " " .. tostring(debuffs.holders[1].slot == debuffs.holders[1].mineSlot) .. " "
        .. tostring(debuffs.anySlots), "false true true",
        "unticked: its spots use its own set again, the second one kept for next time")
    -- Only the Debuffs bars': saved true on another bar, or anything but
    -- true, reads as off.
    ns.BarData("buff").anyCaster = true
    ns.BarData("cd").anyCaster = true
    ns.BarData("debuff").anyCaster = "yes"
    Equal(tostring(ns.BarData("buff").anyCaster) .. " " .. tostring(ns.BarData("cd").anyCaster) .. " "
        .. tostring(ns.BarData("debuff").anyCaster), "false false false", "only the Debuffs bars', and only true or false")
end)()
-- Missing in colour (a player's idea): the missing spots in colour instead
-- of grey, still faded; off unless ticked. The Debuffs bar's first, then the
-- Buffs bar's (a player's ask, 24 Nov 2026), never a cooldown bar's.
;(function()
    local spot = debuffs.holders[1]
    local function Grey() return tostring(S[spot.icon].desaturated) .. " " .. tostring(S[spot.icon].alpha) end
    target, hostile = true, true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(tostring(ns.BarData("debuff").missingColour) .. " " .. Grey(), "false true 0.45", "missing in colour: off unless ticked, spots grey")
    B:SetOption("debuff", "missingColour", true)
    Equal(Grey(), "false 0.45", "ticked: the missing debuff's spot in colour, still faded")
    B:SetOption("debuff", "missingColour", false)
    Equal(Grey(), "true 0.45", "unticked: grey again")
    -- In a fight it changes at once too (a player's test, 22 Nov 2026: it
    -- waited for the fight to end), and stays right after it.
    lockdown = true
    B:SetOption("debuff", "missingColour", true)
    local fight = Grey()
    B:SetOption("debuff", "missingColour", false)
    fight = fight .. " | " .. Grey()
    B:SetOption("debuff", "missingColour", true)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fight .. " | " .. Grey(), "false 0.45 | true 0.45 | false 0.45", "in a fight: in colour and grey at once, and still right after it")
    B:SetOption("debuff", "missingColour", false)
    -- The Buffs bar's own (a player's ask, 24 Nov 2026): its missing buffs'
    -- spots in colour too, with missing buffs greyed on.
    B:SetOption("buff", "showMissing", true)
    local buffSpot = B:Get("buff").holders[1]
    local function Faded() return tostring(S[buffSpot.icon].desaturated) .. " " .. tostring(S[buffSpot.icon].alpha) end
    Equal(tostring(ns.BarData("buff").missingColour) .. " " .. Faded(), "false true 0.45",
        "a missing buff's spot: off unless ticked, grey")
    B:SetOption("buff", "missingColour", true)
    Equal(Faded(), "false 0.45", "ticked: the missing buff's spot in colour, still faded")
    -- And with Only show missing instead, which hides a buff while it's on you.
    B:SetOption("buff", "showMissing", false)
    B:SetOption("buff", "onlyMissing", true)
    buffSpot = B:Get("buff").holders[1]
    Equal(Faded(), "false 0.45", "Only show missing: the spots it leaves are in colour too")
    B:SetOption("buff", "missingColour", false)
    Equal(Faded(), "true 0.45", "unticked: grey again")
    B:SetOption("buff", "onlyMissing", false)
    -- Only an aura bar's, and only true or false.
    ns.BarData("buff").missingColour = "yes"
    ns.BarData("debuff").missingColour = "yes"
    ns.BarData("cd").missingColour = true
    Equal(tostring(ns.BarData("buff").missingColour) .. " " .. tostring(ns.BarData("debuff").missingColour) .. " "
        .. tostring(ns.BarData("cd").missingColour), "false false false",
        "missing in colour: the Buffs and Debuffs bars' only, and only true or false")
end)()
B:SetOption("debuff", "showMissing", false)
-- Show keybinds (a player's idea, the Debuffs bar's own): the key that casts
-- each debuff on its icon, packed or in a fixed spot, with the Look page's
-- keybinds on; off unless ticked, set out of a fight only; on a Buffs bar too.
;(function()
    local parts
    for _, p in ipairs(debuffs.groupParts) do if p.index == 1 then parts = p end end
    local text = parts.keyText
    local function Shows(t) return tostring(S[t or text].shown) .. " " .. tostring(S[t or text].text) end
    Equal(S[text].parent == parts.box, true, "made with Moonfire's packed icon, above its sweep")
    -- (The keys are read at once out of a fight: no timers run here, as
    -- queued ones would show What's new for this load.)
    actionSlots[1], keyOf.ACTIONBUTTON1 = { "spell", 8924 }, "1"
    ns.Set("keybinds", true)
    ns.Keybinds:Update()
    Equal(tostring(ns.BarData("debuff").debuffKeys) .. " " .. tostring(S[text].shown), "false false",
        "show keybinds: off unless ticked, even with the Look page's keybinds on")
    B:SetOption("debuff", "debuffKeys", true)
    Equal(Shows(), "true 1", "ticked: Moonfire's icon shows the key that casts it")
    B:SetOption("debuff", "showMissing", true)
    local slot = debuffs.holders[1].slot
    Equal(Shows(slot.keyText), "true 1", "and in its fixed spot with missing debuffs greyed")
    -- The greyed spot itself shows it too (Squirt's ask, 22 Nov 2026), on the
    -- addon's own spot, hidden with the spot while no enemy is targeted.
    local spot = debuffs.holders[1]
    Equal(tostring(spot.spotKey ~= nil) .. " " .. Shows(spot.spotKey) .. " " .. tostring(S[spot.spotKey].parent == spot),
        "true true 1 true", "the greyed spot shows its key too, on its own spot")
    target, hostile = false, false
    Fire("PLAYER_TARGET_CHANGED")
    local away = tostring(S[spot.spotKey].alpha)
    target, hostile = true, true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(away .. " " .. tostring(S[spot.spotKey].alpha), "0 1", "hidden with the spot with no enemy targeted, back with one")
    B:SetOption("debuff", "showMissing", false)
    ns.Set("keybinds", false)
    B:ApplyKeybinds()
    Equal(tostring(S[text].shown), "false", "the Look page's keybinds off: none")
    ns.Set("keybinds", true)
    B:ApplyKeybinds()
    Equal(Shows(), "true 1", "and back with them")
    -- Unticked in a fight: the game's icons wait for it to end.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    B:SetOption("debuff", "debuffKeys", false)
    B:ShowKeys()
    Equal(tostring(S[text].shown), "true", "in a fight: nothing set on the icon")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(tostring(S[text].shown), "false", "unticked once the fight ends")
    -- On a Buffs bar too (a player's idea, 26 Dec 2026): Thorns's key on its
    -- icon (first on the bar), ticked only.
    B:SetAura("buff", "Thorns", true)
    local buffBar = B:Get("buff")
    local buffParts
    for _, p in ipairs(buffBar.groupParts) do if p.index == 1 and p.keyText then buffParts = p end end
    actionSlots[2], keyOf.ACTIONBUTTON2 = { "spell", 782 }, "2"
    ns.Keybinds:Update()
    local before = buffParts and tostring(S[buffParts.keyText].shown) or "no key text"
    B:SetOption("buff", "debuffKeys", true)
    Equal(before .. " " .. (buffParts and Shows(buffParts.keyText) or "no key text"), "false true 2",
        "a Buffs bar: off unless ticked, then Thorns's icon shows the key that casts it")
    B:SetOption("buff", "debuffKeys", false)
    Equal(buffParts and tostring(S[buffParts.keyText].shown) or "no key text", "false", "and unticked, none")
    actionSlots[2], keyOf.ACTIONBUTTON2 = nil, nil
    B:SetAura("buff", "Thorns", false)
    ns.BarData("cd").debuffKeys = true
    ns.BarData("debuff").debuffKeys = "yes"
    Equal(tostring(ns.BarData("cd").debuffKeys) .. " " .. tostring(ns.BarData("debuff").debuffKeys), "false false",
        "show keybinds: only the Buffs and Debuffs bars', and only true or false")
    ns.Set("keybinds", false)
    actionSlots[1], keyOf.ACTIONBUTTON1 = nil, nil
    ns.Keybinds:Update()
end)()
Equal(#printed, 0, "no errors")

-- Joined entries ------------------------------------------------------------------------------

local box = containers[1]
local function Shape(key)
    local out = {}
    for _, unit in ipairs(B:Units(key)) do out[#out + 1] = table.concat(unit, "+") end
    return table.concat(out, ", ")
end
for _, name in ipairs({ "Thorns", "Clearcasting", "Nature's Grace" }) do B:SetAura("buff", name, true) end
Equal(B:SetJoined("buff", 1, true), false, "the first entry can't join anything")
Equal(B:SetJoined("buff", 2, true), true, "an entry joins the one before it")
Equal(Shape("buff"), "Thorns+Clearcasting, Nature's Grace", "shown as one icon")
local ids = S[box].groups.g1.filters.includeSpellIDs
Equal(ids[467] and ids[9910] and ids[16870], true, "which lights for either spell")
Equal(S[box].groups.g2.filters.includeSpellIDs[16886], true, "the next entry moves up")
Equal(S[box].groups.g3.enabled, false, "no third icon")
B:SetJoined("buff", 3, true)
Equal(Shape("buff"), "Thorns+Clearcasting+Nature's Grace", "a run of joined entries is one icon")
B:SetOption("buff", "showMissing", true)
local buffs = B:Get("buff")
Equal(S[buffs.holders[1].label].text, "Thorns +2", "a fixed spot names the first and counts the rest")
Equal(buffs.slotIDs[1][16886] and buffs.slotIDs[1][467], true, "and lights for any of them")
Equal(S[buffs.holders[1].icon].alpha, .45, "buff spots don't depend on a target")
B:SetOption("buff", "showMissing", false)

B:Clear("buff")
Equal(next(ns.Joins("buff")), nil, "clearing a bar clears its joins")
for _, name in ipairs({ "Walk on Air", "Thorns", "Clearcasting", "Nature's Grace" }) do B:SetAura("buff", name, true) end
B:SetJoined("buff", 3, true)
B:SetJoined("buff", 4, true)
Equal(Shape("buff"), "Walk on Air, Thorns+Clearcasting+Nature's Grace", "a group of three after another entry")
B:Remove("buff", 2)
Equal(Shape("buff"), "Walk on Air, Clearcasting+Nature's Grace", "removing the first of a group keeps the rest together, apart from the entry above")
B:SetAura("buff", "Thorns", true)
B:SetJoined("buff", 4, true)
B:SetAura("buff", "Nature's Grace", false)
Equal(Shape("buff"), "Walk on Air, Clearcasting+Thorns", "unticking one in the middle keeps the group")
B:MoveTo("buff", 3, 1)
Equal(Shape("buff"), "Thorns, Walk on Air, Clearcasting", "a dragged entry leaves its group")
B:SetJoined("buff", 3, true)
B:SetAura("buff", "Nature's Grace", true)
B:MoveTo("buff", 4, 3)
Equal(Shape("buff"), "Thorns, Walk on Air+Nature's Grace+Clearcasting", "dropped inside a group, it joins it")
B:SetAura("debuff", "Wrath", true)
B:SetJoined("debuff", 2, true)
Equal(Shape("debuff"), "Moonfire+Wrath", "the Debuffs bar joins the same way")
Equal(B:SetJoined("cd", 2, true), false, "cooldown bars don't join")

ns.CopyProfile("Joined copy")
Equal(Shape("buff"), "Thorns, Walk on Air+Nature's Grace+Clearcasting", "a copied profile keeps its joins")
kept = ForeverEnhancedCooldownManagerDB
Environment(true)
ns = Load(kept)
B = ns.Bars
Equal(Shape("buff"), "Thorns, Walk on Air+Nature's Grace+Clearcasting", "joins kept over a reload")
Equal(Shape("debuff"), "Moonfire+Wrath", "on both bars")

-- The window: the Debuffs page and the join buttons.
SlashCmdList.FECM("")
local win = FECMFrame
local barPage = win.pages.bar
local function ListRow(name)
    for _, f in ipairs(frames) do
        if f.spell == name and S[f].shown then return f end
    end
end
Equal(win.nav.debuff ~= nil and S[win.nav.debuff.count].text, 2, "Debuffs listed down the left")
win:Select("debuff")
Equal(S[barPage.options.showMissing.text].text, "Show missing debuffs greyed", "its page speaks of debuffs")
-- Its click and hover area is its whole label on either page, though it's
-- made with the shorter buffs one (a closure: the main chunk is at 200 locals).
;(function()
    local fixedWidth = Proto.GetStringWidth
    Proto.GetStringWidth = function(self) return #(S[self].text or "") * 6 end
    local widths = {}
    for _, key in ipairs({ "debuff", "buff", "debuff" }) do
        win:Select(key)
        widths[#widths + 1] = key .. " " .. S[barPage.options.showMissing].width
    end
    Proto.GetStringWidth = fixedWidth
    Equal(table.concat(widths, " | "), "debuff 180 | buff 168 | debuff 180",
        "Show missing debuffs greyed as wide as its label (18 + 27 letters), and buffs greyed as wide as its own")
end)()
Equal(ListRow("Clearcasting"), nil, "procs aren't offered for debuffs")
Equal(ListRow("Moonfire").check:GetChecked(), true, "spells on the bar are ticked")
-- Keep them greyed with no target: the Debuffs page only, under missing
-- debuffs greyed, greyed out until that's ticked. (A closure: the main
-- chunk is at 200 locals.)
;(function()
    local tick, greyed, onYou = barPage.options.keepGreyed, barPage.options.showMissing, barPage.options.showSelf
    local function Note(frame)
        local hint = frame.hint
        if type(hint) == "function" then hint = hint(frame) end
        return hint
    end
    local seen = {}
    for _, key in ipairs({ "cd", "util", "buff", "debuff" }) do
        win:Select(key)
        if tick:IsVisible() then seen[#seen + 1] = key end
    end
    local at, mat = S[tick].points[1], S[greyed].points[1]
    Equal(table.concat(seen, " ") .. " | " .. S[tick.text].text .. " | " .. table.concat(at, " ", 1, 3) .. " | "
        .. table.concat(mat, " ", 1, 3) .. " | " .. tostring(onYou:IsVisible()) .. " " .. S[onYou].points[1][2] .. " " .. S[onYou].points[1][3],
        "debuff | Keep them greyed with no target | TOPLEFT 0 -107 | TOPLEFT 0 -85 | true 320 -107",
        "on the Debuffs page only, straight under missing debuffs greyed, left of Show your debuffs on you")
    Equal(tostring(ns.BarData("debuff").showMissing) .. " " .. tostring(tick.usable) .. " " .. S[tick].alpha .. " | " .. Note(tick) .. " | "
        .. Note(greyed), "false false 0.35 | Tick Show missing debuffs greyed first: this keeps those greyed spots with no target."
        .. " | With an enemy targeted, debuffs missing from it show greyed in their spot instead of hidden.",
        "greyed out until missing debuffs greyed is ticked, saying so; that one's note says it needs an enemy targeted")
    tick:Click()
    Equal(tostring(ns.BarData("debuff").greyedNoTarget) .. " " .. tostring(tick:GetChecked()), "false false",
        "a click on it while greyed out changes nothing")
    greyed:Click()
    Equal(tostring(ns.BarData("debuff").showMissing) .. " " .. tostring(tick.usable) .. " " .. S[tick].alpha .. " | " .. Note(tick),
        "true true 1 | Keeps missing debuffs greyed with no enemy targeted. Fade or Hide out of combat still applies.",
        "usable once it's ticked, saying what it does and that Out of combat still applies, not marked experimental")
    tick:Click()
    Equal(tostring(ns.BarData("debuff").greyedNoTarget) .. " " .. tostring(tick:GetChecked()) .. " | " .. Note(greyed),
        "true true | Debuffs missing from your target show greyed in their spot, instead of hidden, with an enemy targeted or not.",
        "ticked: saved, and missing debuffs greyed's note says so")
    greyed:Click()
    Equal(tostring(ns.BarData("debuff").greyedNoTarget) .. " " .. tostring(tick:GetChecked()) .. " " .. tostring(tick.usable),
        "true true false", "missing debuffs greyed unticked: greyed out, keeping its own choice")
    greyed:Click()
    tick:Click()
    greyed:Click()
    Equal(tostring(ns.BarData("debuff").greyedNoTarget) .. " " .. tostring(ns.BarData("debuff").showMissing), "false false",
        "both unticked again")
end)()
win:Select("buff")
Equal(S[barPage.options.showMissing.text].text, "Show missing buffs greyed", "and the Buffs page of buffs")
Equal(S[barPage.icons[1].link].shown, false, "the first icon has no join button")
local link = barPage.icons[2].link
Equal(S[link].shown and S[link.label].text, "+", "the others offer to join")
link:Click()
Equal(B:Joined("buff", 2), true, "clicking joins it to the one before")
Equal(S[link.label].text, "-", "then offers to split")
Equal(S[barPage.icons[2].bridge].shown, true, "a line under the pair shows they're joined")
link:Click()
Equal(B:Joined("buff", 2), false, "clicking again splits them")
Equal(S[barPage.icons[2].bridge].shown, false, "and the line goes")
B:Assign("Moonfire", "cd")
B:Assign("Wrath", "cd")
win:Select("cd")
Equal(S[barPage.icons[2].link].shown, false, "cooldown bars have no join buttons")
-- Icons the Buffs page used and this one doesn't go with their join buttons
-- and lines, which sit on the tray, not the icon.
Equal(#barPage.icons >= 4, true, "the Buffs page drew more icons than Cooldowns has")
for n = 3, #barPage.icons do
    local icon = barPage.icons[n]
    Equal(tostring(S[icon].shown) .. " " .. tostring(S[icon.link].shown) .. " " .. tostring(S[icon.bridge].shown), "false false false",
        "an icon not in use goes with its join button and line")
end
do
    -- Taking the last of a group off with its x leaves no line or button behind.
    win:Select("buff")
    local last = barPage.icons[4]
    Equal(tostring(S[last.link].shown) .. " " .. tostring(S[last.bridge].shown), "true true", "the last Buffs icon is joined")
    last.remove:Click()
    Equal(#ns.BarData("buff").spells .. " " .. tostring(S[last.link].shown) .. " " .. tostring(S[last.bridge].shown), "3 false false",
        "taken off, its join button and line go too")
    -- A full bar: splitting a group or dragging one out of it would need
    -- another icon, so it's refused, saying why.
    ns.BUFF_SLOTS = 2
    barPage.icons[3].link:Click()
    Equal(tostring(B:Joined("buff", 3)) .. " " .. S[win.note].text, "true Buffs is full.", "a split past the bar's slots is refused")
    -- Dropped onto another icon, the two swap places and each spot stays
    -- joined or not, so a full bar needs no more room.
    S[barPage.icons[3]].scripts.OnDragStart(barPage.icons[3])
    S[barPage.icons[1]].mouseOver = true
    S[barPage.icons[3]].scripts.OnDragStop(barPage.icons[3])
    S[barPage.icons[1]].mouseOver = nil
    Equal(Shape("buff") .. " | " .. S[win.note].text, "Nature's Grace, Walk on Air+Thorns | Swapped Nature's Grace and Thorns.",
        "swapped with the icon it's dropped on, each spot keeping its join, even on a full bar")
    -- Put last, one dragged out of its group would need an icon of its own.
    S[barPage.icons[2]].scripts.OnDragStart(barPage.icons[2])
    S[barPage.tray].mouseOver = true
    S[barPage.icons[2]].scripts.OnDragStop(barPage.icons[2])
    S[barPage.tray].mouseOver = nil
    Equal(Shape("buff") .. " " .. S[win.note].text, "Nature's Grace, Walk on Air+Thorns Buffs is full.",
        "and so is dragging one out of its group")
    ns.BUFF_SLOTS = 16
    -- Closing the window mid-drag: the icon's spot comes back, nothing is
    -- left on the cursor, and a late drop takes nothing off.
    local held = barPage.icons[1]
    S[held].scripts.OnDragStart(held)
    Equal(tostring(S[held].alpha) .. " " .. tostring(S[barPage.ghost].shown), "0 true", "picked up, it follows the cursor")
    barPage:Hide()
    Equal(tostring(S[held].alpha) .. " " .. tostring(S[barPage.ghost].shown), "1 false",
        "closed mid-drag, its spot shows again and nothing is left on the cursor")
    S[held].scripts.OnDragStop(held)
    Equal(#ns.BarData("buff").spells, 3, "a late drop takes nothing off")
    barPage:Show()
end
Equal(#printed, 0, "no errors")

-- Out of combat: show, fade or hide -------------------------------------------------------

Environment()
ns = Load({ useBars = true, bars = { cd = { combatOnly = true } } })
B = ns.Bars
Equal(ns.BarData("cd").outOfCombat, "hide", "bars that were only in combat now hide out of combat")
Equal(rawget(ns.BarData("cd"), "combatOnly"), nil, "the old setting is gone")
Equal(ns.BarData("util").outOfCombat, "show", "the rest show")
B:Assign("Moonfire", "cd")
B:Assign("Wrath", "util")
B:SetAura("buff", "Thorns", true)
local cdBar, utilBar, buffBar = B:Get("cd"), B:Get("util"), B:Get("buff")
target, hostile = false, true
B:UpdateShown()
Equal(S[cdBar].shown, false, "hidden out of combat")
Fire("PLAYER_REGEN_DISABLED")
Equal(S[cdBar].shown and S[cdBar].alpha, 1, "back in full in combat")
Fire("PLAYER_REGEN_ENABLED")
Equal(S[cdBar].shown, false, "hidden again after")
target = true
Fire("PLAYER_TARGET_CHANGED")
Equal(S[cdBar].shown, true, "back with an enemy targeted")
hostile = false
Fire("PLAYER_TARGET_CHANGED")
Equal(S[cdBar].shown, false, "but not with a friend")
hostile = SECRET
Fire("PLAYER_TARGET_CHANGED")
Equal(S[cdBar].shown, true, "a hidden answer counts as an enemy")
-- Stay hidden with an enemy targeted (a player's idea): off by default; ticked,
-- the target no longer brings the bar back, but combat still does.
Equal(tostring(ns.Get("oocIgnoreTarget")), "false", "staying hidden with an enemy targeted is off by default")
hostile = true
ns.Set("oocIgnoreTarget", true)
B:UpdateShown()
Equal(S[cdBar].shown, false, "ticked: an enemy targeted keeps it hidden")
Fire("PLAYER_REGEN_DISABLED")
Equal(S[cdBar].shown and S[cdBar].alpha, 1, "still back in full in combat")
Fire("PLAYER_REGEN_ENABLED")
Equal(S[cdBar].shown, false, "and hidden again after, target or not")
ns.Set("oocIgnoreTarget", false)
B:UpdateShown()
Equal(S[cdBar].shown, true, "unticked: the enemy brings it back again")
hostile, target = true, false
Fire("PLAYER_TARGET_CHANGED")
EditModeManagerFrame:Show()
Equal(S[cdBar].shown, true, "back in Edit Mode")
EditModeManagerFrame:Hide()
Equal(S[cdBar].shown, false, "and hidden once it closes")
B:SetOption("util", "outOfCombat", "fade")
Equal(S[utilBar].shown and S[utilBar].alpha, .3, "faded to 30% out of combat")
Fire("PLAYER_REGEN_DISABLED")
Equal(S[utilBar].alpha, 1, "full in combat")
Fire("PLAYER_REGEN_ENABLED")
B:SetOption("buff", "outOfCombat", "fade")
Equal(S[buffBar].shown and S[buffBar].alpha, .3, "aura bars fade too")
B:SetOption("buff", "outOfCombat", "hide")
Equal(S[buffBar].shown and S[buffBar].alpha, 0, "and hide by fading right out, since their slots can't be hidden in a fight")
B:SetUnlocked(true)
Equal(S[cdBar].shown and S[utilBar].alpha == 1 and S[buffBar].alpha, 1, "unlocked, every bar shows in full")
B:SetUnlocked(false)
Equal(ForeverEnhancedCooldownManagerDB.bars.cd.outOfCombat, "hide", "the choice is saved")

-- The window's out-of-combat choice.
Environment()
ns = Load({ useBars = true })
B = ns.Bars
SlashCmdList.FECM("")
local choice = FECMFrame.pages.bar.options.outOfCombat
Equal(choice.selected, "show", "the page shows the bar's choice")
choice.buttons[2]:Click()
Equal(ns.BarData("cd").outOfCombat, "fade", "clicking Fade sets it")
Equal(choice.selected, "fade", "and shows it")
FECMFrame:Select("util")
Equal(choice.selected, "show", "each bar has its own")

-- Ammunition ---------------------------------------------------------------------------------

Environment()
ammo, ammoCount = 2512, 200
_G.UnitClass = function() return "Hunter", "HUNTER" end
ns = Load({ useBars = true })
B = ns.Bars
local arrows = ns.Spells:Find("ammo")
Equal(arrows and arrows.name, "Ammo: Rough Arrow", "equipped ammunition listed")
Equal(arrows.line, "Items", "with the items")
B:Assign("ammo", "util")
local quiver = B:Get("util").icons[1]
Equal(S[quiver.count].text, 200, "its count shown")
Equal(S[quiver.texture].desaturated, false, "in colour while you have some")
-- Icons are reused by place: one a spell or item left as "can't cast" is
-- cleared once it shows your ammo, so /ccm debug doesn't say so of it.
quiver.cantCast = true
B:RefreshAll()
Equal(tostring(quiver.cantCast) .. " " .. tostring(ns.DebugReport():match("| ammo [^\n]*| can't cast (%a+)")), "false false",
    "ammo in a place that held one you couldn't cast: not called can't cast, in /ccm debug either")
ammoCount = 0
B:RefreshAll()
Equal(S[quiver.texture].desaturated, true, "greyed when you run out")
-- Show only when I can't afford it: ammo costs nothing, so it stays hidden there.
B:SetOption("util", "onlyShort", true)
quiver = B:Get("util").icons[1]
Equal(S[quiver].alpha .. " " .. tostring(quiver.short), "0 false", "on a bar showing only what you can't afford: hidden")
B:SetUnlocked(true)
Equal(S[quiver].alpha, 1, "unlocked: in full, to be placed")
B:SetUnlocked(false)
B:SetOption("util", "onlyShort", false)
Equal(S[quiver].alpha, 1, "unticked: in full again")
B:SetOption("util", "showNames", true)
Equal(S[B:Get("util").icons[1].label].text, "Rough Arrow", "named by the ammo")
ammo = nil
GearChanged()
Equal(ns.Spells:Find("ammo") and ns.Spells:Find("ammo").name, "Ammo", "kept on the bar with none equipped")
Equal(S[B:Get("util").icons[1].count].text, 0, "showing none")
Equal(ns.Spells:IsItem(ns.Spells:Find("ammo")), true, "never offered for the Buffs or Debuffs bar")
Equal(#printed, 0, "no errors")
-- A gear set swapped: the game says so once for each slot, all in one frame.
-- The bars are rebuilt once for them all, on the next frame.
do
    local scan, scans, from = ns.Spells.Scan, 0, #timers
    ns.Spells.Scan = function(...)
        scans = scans + 1
        return scan(...)
    end
    for _ = 1, 16 do Fire("PLAYER_EQUIPMENT_CHANGED") end
    local waiting = scans
    for i = from + 1, #timers do timers[i]() end
    Equal(waiting .. " " .. scans, "0 1", "16 slots changed at once: one rebuild, on the next frame")
    GearChanged()
    Equal(scans, 2, "and a later change rebuilds again")
    ns.Spells.Scan = scan
end
-- Only hunters, warriors and rogues use ammo. Any other class on a profile
-- shared with a hunter passes over it, like another class's spell: not
-- listed, off its bars and its drawings of them, kept in the profile.
do
    local uses = {}
    for _, class in ipairs({ "HUNTER", "WARRIOR", "ROGUE", "WARLOCK", "MAGE", "PRIEST", "PALADIN", "SHAMAN", "DRUID" }) do
        _G.UnitClass = function() return class, class end
        uses[#uses + 1] = class .. "=" .. tostring(ns.Spells:UsesAmmo()) .. "," .. tostring(ns.Spells:ForMe("ammo", "util"))
    end
    _G.UnitClass = function() return SECRETS.string, SECRETS.string end
    uses[#uses + 1] = "secret=" .. tostring(ns.Spells:ForMe("ammo", "util"))
    Equal(table.concat(uses, " "), "HUNTER=true,true WARRIOR=true,true ROGUE=true,true WARLOCK=false,false MAGE=false,false"
        .. " PRIEST=false,false PALADIN=false,false SHAMAN=false,false DRUID=false,false secret=true",
        "ammo is for hunters, warriors and rogues; a class the game won't say keeps it")
    -- A warlock with arrows in the ammo slot (and on the shared bar).
    ammo, ammoCount = 2512, 0
    _G.UnitClass = function() return "Warlock", "WARLOCK" end
    B:Rebuild()
    local util = B:Get("util")
    Equal(tostring(ns.Spells:Find("ammo")) .. " " .. util.count .. " " .. tostring(S[util].shown) .. " " .. #(B:Mine("util")) .. " "
        .. table.concat(ns.BarData("util").spells, ","), "nil 0 false 0 ammo",
        "a warlock: ammo not listed, not on its bar or the window's drawing of it, still in the profile")
    ns.Toggle()
    FECMFrame:Select("util")
    FECMFrame.pages.bar.showItems:Click()
    Equal(tostring(ListRow("family:healing") ~= nil) .. " " .. tostring(ListRow("ammo") ~= nil) .. " " .. select(2, B:AddItem("util", 2512)),
        "true false Your class doesn't use ammo.", "nor offered in its Items list, or taken when dragged in")
    ns.Toggle()
    ammo = nil
    B:Rebuild()
    Equal(tostring(ns.Spells:Find("ammo")) .. " " .. util.count, "nil 0", "nor shown empty with none equipped")
    -- The hunter again: back, greyed at 0 while out.
    _G.UnitClass = function() return "Hunter", "HUNTER" end
    B:Rebuild()
    Equal(util.count .. " " .. S[util.icons[1].count].text .. " " .. tostring(S[util.icons[1].texture].desaturated), "1 0 true",
        "a hunter out of ammo: still on the bar, greyed at 0")
    Equal(#printed, 0, "no errors")
end
-- Soul Shards: a warlock's own icon, counting how many you carry and greyed
-- at 0, in the Items list whether you carry any or not, and taken when a
-- Soul Shard is dragged in. Any other class passes over it on a shared bar.
do
    _G.UnitClass = function() return "Warlock", "WARLOCK" end
    itemCount[6265] = 3
    B:Rebuild()
    local shards = ns.Spells:Find("shards")
    Equal(shards and (shards.name .. " " .. shards.line .. " " .. tostring(ns.Spells:IsItem(shards))), "Soul Shards Items true",
        "a warlock's Soul Shards: listed with the items, never offered for the Buffs or Debuffs bar")
    local ok, said = B:AddItem("util", 6265)
    Equal(tostring(ok) .. " " .. said, "true Added your Soul Shards to Utility. It counts how many you carry.",
        "a Soul Shard dragged in (seen in game 2026-10-21: no longer experimental)")
    Equal(select(2, B:AddItem("buff", 6265)), "Items can't go on the Buffs bar.", "but not onto the Buffs bar")
    local util = B:Get("util")
    local function Shards()
        for i = 1, util.count do
            if util.icons[i].kind == "shards" then return util.icons[i] end
        end
    end
    local icon = Shards()
    Equal(icon and (S[icon.count].text .. " " .. tostring(S[icon.texture].desaturated) .. " " .. tostring(icon.cantCast)),
        "3 false false", "its count, in colour")
    itemCount[6265] = 0
    B:RefreshAll()
    Equal(tostring(Shards() ~= nil) .. " " .. S[icon.count].text .. " " .. tostring(S[icon.texture].desaturated), "true 0 true",
        "out of shards: still on the bar, greyed at 0")
    _G.UnitClass = function() return "Mage", "MAGE" end
    B:Rebuild()
    Equal(tostring(ns.Spells:Find("shards")) .. " " .. tostring((Shards())) .. " " .. select(2, B:AddItem("util", 6265)) .. " "
        .. tostring(table.concat(ns.BarData("util").spells, ","):find("shards") ~= nil), "nil nil Only warlocks use Soul Shards. true",
        "a mage: not listed, not shown, not taken when dragged in, and kept in the profile for the warlock")
    _G.UnitClass = function() return "Hunter", "HUNTER" end
    B:Rebuild()
    Equal(#printed, 0, "no errors")
end

-- Healthstones and potions: one icon for whichever rank you carry ------------------------------

;(function()
    Environment()
    -- The names of the ranks used here, and a picture for each.
    local names = { [5512] = "Minor Healthstone", [9421] = "Major Healthstone", [19013] = "Major Healthstone",
        [118] = "Minor Healing Potion", [1710] = "Greater Healing Potion", [13446] = "Major Healing Potion" }
    _G.C_Item.GetItemNameByID = function(id) return names[id] end
    _G.C_Item.GetItemIconByID = function(id) return 100000 + id end
    -- Potions above your level can't be used; each cooldown asked for is noted.
    local unusable, asked = {}, {}
    _G.C_Item.IsUsableItem = function(id) return not unusable[id], false end
    _G.C_Item.GetItemCooldown = function(id)
        asked[#asked + 1] = id
        return itemCooldown[1], itemCooldown[2], itemCooldown[3]
    end
    bagItems = { { itemID = 118, hyperlink = "|cffffffff|Hitem:118|h[Minor Healing Potion]|h|r", iconFileID = 888 } }
    itemCount[5512], itemCount[9421] = 1, 1
    ns = Load({ useBars = true })
    B = ns.Bars
    local Spells = ns.Spells
    local stones = Spells:Find("family:healthstone")
    Equal(stones.name .. " | " .. stones.line .. " | " .. stones.rankText .. " | " .. tostring(Spells:IsItem(stones)),
        "Healthstones | Items | Best you carry | true", "Healthstones listed with your items, as one entry")
    Equal(stones.itemID .. " " .. stones.current .. " " .. stones.icon, "9421 Major Healthstone 109421",
        "showing the best one you carry: a Major over a Minor")
    Equal(tostring(Spells:Find("family:healing") ~= nil) .. " " .. tostring(Spells:Find("family:mana") ~= nil) .. " "
        .. Spells:Find("item:118").name, "true true Minor Healing Potion", "healing and mana potions too, and each potion still on its own")
    -- Every rank in one family only; Improved Healthstone's and the conjured
    -- potions in theirs, the Discolored ones left as single items.
    local seen, twice = {}, 0
    for _, family in ipairs(Spells.FAMILIES) do
        for _, id in ipairs(family.items) do
            if seen[id] then twice = twice + 1 end
            seen[id] = true
        end
    end
    Equal(twice .. " " .. Spells:Family(19013).key .. " " .. Spells:Family(268883).name .. " " .. Spells:Family(13444).name
        .. " " .. tostring(Spells:Family(247240)) .. " " .. tostring(Spells:Family(SECRETS.number)),
        "0 family:healthstone Healing Potions Mana Potions nil nil", "each rank in one family, and nothing secret looked up")

    -- On a bar: the one it shows, with its count and name.
    B:Assign("family:healthstone", "cd")
    B:SetOption("cd", "showNames", true)
    local icon = B:Get("cd").icons[1]
    Equal(icon.kind .. " " .. icon.itemID .. " " .. S[icon.texture].texture .. " " .. S[icon.count].text .. " " .. S[icon.label].text,
        "family 9421 109421 1 Major Healthstone", "on a bar: the Major Healthstone's picture, count and name")
    -- Used up: with the window shut only the bars refresh, and it moves on.
    itemCount[9421] = 0
    Fire("BAG_UPDATE_DELAYED")
    Equal(icon.itemID .. " " .. S[icon.texture].texture .. " " .. S[icon.count].text .. " " .. S[icon.label].text .. " "
        .. tostring(S[icon.texture].desaturated), "5512 105512 1 Minor Healthstone false",
        "used: the Minor one next, as soon as your bags change")
    itemCooldown = { 100, 120, 1 }
    asked = {}
    B:RefreshAll()
    Equal(asked[1] .. " " .. Last(icon.cooldown, "SetCooldown", 2) .. " " .. tostring(S[icon.texture].desaturated), "5512 120 true",
        "its cooldown, for the one it shows, greyed")
    itemCooldown = { 0, 0, 1 }
    itemCount[5512] = 0
    Fire("BAG_UPDATE_DELAYED")
    local stoneBar = B:Get("cd")
    Equal(stoneBar.count .. " " .. tostring(S[icon].shown) .. " " .. tostring(S[stoneBar].shown) .. " " .. tostring(B:Absent("family:healthstone")),
        "0 false false true", "none left: off the bar, which closes up (empty here, so hidden)")
    Equal(table.concat(ns.BarData("cd").spells, ","), "family:healthstone", "still on the bar's list")
    B:SetUnlocked(true)
    Equal(stoneBar.count .. " " .. tostring(S[icon].shown) .. " " .. icon.itemID .. " " .. S[icon.count].text .. " "
        .. tostring(S[icon.texture].desaturated) .. " " .. S[icon.label].text,
        "1 true 5512 0 true Healthstones", "unlocked: back, the last one greyed at 0 and named for them all, to be placed")
    EditModeManagerFrame:Show()
    B:SetUnlocked(false)
    Equal(stoneBar.count .. " " .. tostring(S[icon].shown), "1 true", "in Edit Mode too")
    EditModeManagerFrame:Hide()
    Equal(stoneBar.count .. " " .. tostring(S[icon].shown) .. " " .. tostring(S[stoneBar].shown), "0 false false", "and off again after")
    itemCount[19013] = 1
    Fire("BAG_UPDATE_DELAYED")
    Equal(icon.itemID .. " " .. S[icon.count].text .. " " .. S[icon.label].text, "19013 1 Major Healthstone",
        "a new one made, with Improved Healthstone: shown at once")
    itemCount[19013], itemCount[19012] = 0, 1
    Fire("BAG_UPDATE_DELAYED")
    local waiting = icon.itemID .. " " .. S[icon.label].text
    names[19012] = "Major Healthstone"
    -- Looked up again once the game says it has the name, not on every
    -- refresh, and not for other items' names.
    B:RefreshAll()
    local refreshed = S[icon.label].text
    Fire("GET_ITEM_INFO_RECEIVED", 2589, true)
    NextFrame()
    refreshed = refreshed .. " " .. S[icon.label].text
    Fire("GET_ITEM_INFO_RECEIVED", 19012, true)
    Equal(S[icon.label].text, "Healthstones", "the name looked up on the next frame")
    NextFrame()
    Equal(waiting .. " | " .. refreshed .. " | " .. S[icon.label].text,
        "19012 Healthstones | Healthstones Healthstones | Major Healthstone",
        "a name the game hasn't loaded yet: the family's until the game says it has it")
    itemCount[19013], itemCount[19012] = 1, 0
    Fire("BAG_UPDATE_DELAYED")

    -- The best you can use: a Major potion above your level waits.
    unusable[13446] = true
    itemCount[13446], itemCount[1710], itemCount[118] = 2, 3, 5
    B:Assign("family:healing", "cd")
    local potion = B:Get("cd").icons[2]
    Equal(potion.itemID .. " " .. S[potion.count].text .. " " .. S[potion.label].text, "1710 3 Greater Healing Potion",
        "the best potion you can use: Greater, while the Major is above your level")
    -- Levelled up, the Major can be used: looked for once the game says you
    -- levelled, not on every refresh.
    unusable[13446] = nil
    B:RefreshAll()
    local before = potion.itemID
    Fire("PLAYER_LEVEL_UP", 60)
    NextFrame()
    Equal(before .. " " .. potion.itemID .. " " .. S[potion.count].text .. " " .. S[potion.label].text,
        "1710 13446 2 Major Healing Potion", "levelled up: on to the Major on the next frame")
    -- Your level can still read the old one as PLAYER_LEVEL_UP fires, and on
    -- the next frame: PLAYER_LEVEL_CHANGED, with the new one, looks again.
    unusable[13446] = true
    Fire("BAG_UPDATE_DELAYED")
    before = potion.itemID
    Fire("PLAYER_LEVEL_UP", 60)
    NextFrame()
    before = before .. " " .. potion.itemID
    unusable[13446] = nil
    B:RefreshAll()
    before = before .. " " .. potion.itemID
    Fire("PLAYER_LEVEL_CHANGED", 59, 60, true)
    NextFrame()
    Equal(before .. " " .. potion.itemID .. " " .. S[potion.label].text, "1710 1710 1710 13446 Major Healing Potion",
        "the level still the old one as the game says you levelled: on to the Major once it says the level changed")
    unusable[13446], unusable[1710], unusable[118] = true, true, true
    Fire("BAG_UPDATE_DELAYED")
    Equal(potion.itemID, 13446, "none you can use: the best you carry")
    unusable[13446], unusable[1710], unusable[118] = nil, nil, nil
    Fire("BAG_UPDATE_DELAYED")
    Equal(potion.itemID .. " " .. S[potion.count].text, "13446 2", "the Major once you can use it")
    -- Bags or use hidden in a fight: each stays as it is, with no errors.
    local count, use = _G.C_Item.GetItemCount, _G.C_Item.IsUsableItem
    _G.C_Item.GetItemCount = function() return SECRETS.number end
    unusable[13446] = true -- a change it can't see yet
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    Fire("BAG_UPDATE_DELAYED")
    _G.C_Item.GetItemCount = count
    _G.C_Item.IsUsableItem = function() return SECRETS.boolean, SECRETS.boolean end
    Fire("BAG_UPDATE_DELAYED")
    Equal(potion.itemID .. " " .. icon.itemID .. " " .. S[potion.count].text .. " " .. #printed, "13446 19013 2 0",
        "counts or use hidden in a fight: nothing moves, no errors")
    _G.C_Item.IsUsableItem = use
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    NextFrame()
    Equal(potion.itemID, 1710, "and after it, the best you can use again")

    -- Any rank dragged in adds its family, never on the Buffs or Debuffs bars.
    B:TakeOff("cd", "family:healing")
    local ok, message = B:AddItem("util", 858) -- a Lesser Healing Potion, none in your bags
    Equal(tostring(ok) .. " " .. message .. " " .. table.concat(ns.BarData("util").spells, ","),
        "true Added Healing Potions to Utility. It shows the best one you carry. family:healing", "any rank dragged in adds its family")
    Equal(select(2, B:AddItem("buff", 5512)) .. " " .. select(2, B:Add("debuff", "Healthstones")) .. " " .. #ns.BarData("buff").spells
        .. " " .. #ns.BarData("debuff").spells, "Items can't go on the Buffs bar. Items can't go on the Debuffs bar. 0 0",
        "never on the Buffs or Debuffs bar, dragged or by name")
    Equal(select(2, B:Transfer("util", "buff", "family:healing")), "Items can't go on the Buffs bar.", "nor moved there")
    B:Assign("item:118", "util")
    local single = B:Get("util").icons[2]
    Equal(single.kind .. " " .. single.itemID .. " " .. S[single.count].text, "item 118 5", "a potion on its own still works beside it")
    -- Show only when I can't afford it: an item hidden, unless the game
    -- says you lack the mana for it.
    do
        B:SetOption("util", "onlyShort", true)
        single = B:Get("util").icons[2]
        local hidden = S[single].alpha
        local use = _G.C_Item.IsUsableItem
        _G.C_Item.IsUsableItem = function() return false, true end
        B:RefreshAll()
        Equal(hidden .. " " .. S[single].alpha .. " " .. tostring(single.short), "0 1 true",
            "an item on a bar showing only what you can't afford: hidden, shown while it lacks the mana")
        _G.C_Item.IsUsableItem = use
        B:SetOption("util", "onlyShort", false)
        single = B:Get("util").icons[2]
        Equal(S[single].alpha, 1, "unticked: in full again")
    end

    -- The list: with your items, where Show items puts them, saying how it
    -- works as you go to tick one.
    ns.Toggle()
    local w = FECMFrame
    local page = w.pages.bar
    page.showItems:Click()
    local row = ListRow("family:healing")
    Equal(tostring(row ~= nil) .. " " .. S[row.name].text .. " | " .. S[row.rank].text .. " | " .. tostring(row.check:GetChecked()),
        "true Healing Potions | Best you carry | false", "listed as one row, labelled as the best you carry")
    S[row.check].scripts.OnEnter(row.check)
    Equal(S[w.note].text, "Move Healing Potions here from Utility. One icon for the best one you carry, switching as your bags change.",
        "its note says how it works")
    S[row.check].scripts.OnLeave(row.check)
    S[page.showItems].scripts.OnEnter(page.showItems)
    Equal(S[w.note].text:find("Healthstones and potions are one icon each", 1, true) ~= nil, true, "as does Show items'")
    S[page.showItems].scripts.OnLeave(page.showItems)
    row.check:Click()
    Equal(table.concat(ns.BarData("cd").spells, ",") .. " | " .. table.concat(ns.BarData("util").spells, ","),
        "family:healthstone,family:healing | item:118", "ticking it moves it here from Utility")
    w:Select("buff")
    Equal(ListRow("family:healthstone") == nil and ListRow("family:healing") == nil, true, "never offered on the Buffs page")
    w:Select("debuff")
    Equal(ListRow("family:healthstone") == nil, true, "nor the Debuffs page")
    ns.Toggle()

    -- A class without mana isn't offered Mana Potions, unless they're on a
    -- bar (a profile shared with one that has mana). Kept over a reload.
    local kept = ForeverEnhancedCooldownManagerDB
    Environment(true)
    _G.UnitClass = function() return "Warrior", "WARRIOR" end
    ns = Load(kept)
    Equal(tostring(ns.Spells:Find("family:mana")) .. " " .. ns.BarData("cd").spells[1] .. " " .. ns.Spells:Find("family:healthstone").itemID,
        "nil family:healthstone 19004", "no Mana Potions for a warrior; Healthstones kept on the bar, none carried")
    ns.Bars:Assign("family:mana", "util")
    Equal(ns.Spells:Find("family:mana") and ns.Spells:Find("family:mana").name, "Mana Potions", "but kept once on a bar")
    Equal(#printed, 0, "no errors")
end)()

-- Ticking spells onto bars from their pages ------------------------------------------------

Environment()
ns = Load({ useBars = true })
B = ns.Bars
ns.Toggle()
local w = FECMFrame
local page = w.pages.bar

-- The shown list row for a spell.
local function Row(name)
    for _, f in ipairs(frames) do
        if f.spell == name and S[f].shown then return f end
    end
end
local function Other(name)
    for _, f in ipairs(frames) do
        if f.other == name and S[f].shown then return f end
    end
end
local function Search(text)
    page.search:SetText(text)
    S[page.search].scripts.OnTextChanged(page.search, true)
end

Equal(w.selected, "cd", "opens on the Cooldowns bar")
Equal(S[page].shown, true, "its page shown")
local row = Row("Moonfire")
Equal(row ~= nil, true, "Moonfire listed")
row.check:Click()
Equal(ns.BarData("cd").spells[1], "Moonfire", "ticking it adds it to Cooldowns")
w:Select("util")
row = Row("Moonfire")
Equal(row.check:GetChecked(), false, "not ticked on Utility")
Equal(S[row.where].text, "on Cooldowns", "which says where it is")
local at = S[row.where].points[1]
Equal(at[1] == "LEFT" and at[2] == row.rank and at[3] == "RIGHT" and at[4], 10, "right after its rank, on its own row")
Equal(S[Row("Attack").where].points[1][2], Row("Attack").name, "or its name, for a spell without ranks")
row.check:Click()
Equal(ns.BarData("util").spells[1], "Moonfire", "ticking it on Utility moves it")
Equal(#ns.BarData("cd").spells, 0, "off Cooldowns")
Equal(S[row.where].text, "", "and the note goes")
w:Select("buff")
Row("Moonfire").check:Click()
Equal(ns.BarData("buff").spells[1], "Moonfire", "ticked on the Buffs bar too")
Equal(ns.BarData("util").spells[1], "Moonfire", "without leaving Utility")
Equal(Row("Clearcasting") ~= nil, true, "procs listed on the Buffs bar")
w:Select("cd")
Equal(Row("Clearcasting"), nil, "but not on cooldown bars")

-- Items, added spells, names and cooldown ends ---------------------------------------------

Environment()
trinket = 11111
bagItems = {
    { itemID = 118, hyperlink = "|cffffffff|Hitem:118|h[Minor Healing Potion]|h|r", iconFileID = 888 },
    { itemID = 2589, hyperlink = "|cffffffff|Hitem:2589|h[Linen Cloth]|h|r" },
    { itemID = 117, hyperlink = "|cffffffff|Hitem:117|h[Tough Jerky]|h|r" },
    { itemID = 2698, hyperlink = "|cffffffff|Hitem:2698|h[Recipe: Cooked Crab Claw]|h|r" },
}
itemCount[118] = 3
ns = Load({ useBars = true })
B = ns.Bars
local charm = ns.Spells:Find("slot:13")
Equal(charm and charm.name, "Trinket 1: Lucky Charm", "equipped trinket listed")
Equal(charm.line, "Items", "under Items")
Equal(ns.Spells:Find("item:118") and ns.Spells:Find("item:118").name, "Minor Healing Potion", "usable bag item listed")
Equal(ns.Spells:Find("item:2589"), nil, "items without a use left out")
Equal(ns.Spells:Find("item:117"), nil, "food and drink left out: no cooldown")
Equal(ns.Spells:Find("item:2698"), nil, "recipes left out")
-- But Thistle Tea, Food & Drink with a cooldown of its own (Spells.lua
-- COOLDOWN_FOOD, checked against the game's tables by
-- Tools/TestFoodCooldowns.mjs), is listed and goes on a bar; ordinary food
-- beside it still doesn't (a player's report: it couldn't be added).
do
    local spell, instant, carried = _G.C_Item.GetItemSpell, _G.C_Item.GetItemInfoInstant, bagItems
    _G.C_Item.GetItemSpell = function(id)
        if id == 7676 then return "Restore Energy" end
        return spell(id)
    end
    _G.C_Item.GetItemInfoInstant = function(id)
        if id == 7676 then return id, nil, nil, "", nil, 0, 5 end -- Consumable, Food & Drink
        return instant(id)
    end
    bagItems = { carried[3], { itemID = 7676, hyperlink = "|cffffffff|Hitem:7676|h[Thistle Tea]|h|r" } }
    itemCount[7676] = 2
    ns.Spells:Stale()
    local tea = ns.Spells:Find("item:7676")
    Equal(tostring(tea and tea.name) .. " " .. tostring(tea and tea.line) .. " " .. tostring(ns.Spells:Find("item:117")),
        "Thistle Tea Items nil", "Thistle Tea listed under Items, the Tough Jerky beside it still left out")
    local ok, said = B:CanAddItem("util", 7676)
    local no, why = B:CanAddItem("util", 117)
    Equal(tostring(ok) .. " " .. tostring(said) .. " | " .. tostring(no) .. " " .. tostring(why),
        "true Drop to add Thistle Tea to Utility. | false That item has no cooldown to show.",
        "Thistle Tea can go on a bar; the jerky is turned away")
    ok, said = B:AddItem("util", 7676)
    Equal(tostring(ok) .. " " .. tostring(said) .. " " .. tostring((B:Find("item:7676"))), "true Added Thistle Tea to Utility. util",
        "added")
    B:Assign("item:7676", nil)
    _G.C_Item.GetItemSpell, _G.C_Item.GetItemInfoInstant, bagItems, itemCount[7676] = spell, instant, carried, nil
    ns.Spells:Stale()
    Equal(tostring((B:Find("item:7676"))) .. " " .. tostring((ns.Spells:Find("item:7676"))), "nil nil",
        "taken off again, and out of the bags")
end

Equal(ns.Spells:Resolve("thorns"), "Thorns", "names match whatever the case")
local key, ids = ns.Spells:Resolve("Power Word: Fortitude")
Equal(key, "Power Word: Fortitude", "another class's spell found in the game data")
Equal(ids[1], 10938, "remembered by its ID: its highest rank, as no one here knows one")
Equal(select(2, ns.Spells:Resolve("99999999")), "No spell has ID 99999999.", "unknown IDs explained")
Equal(ns.Spells:Resolve("16870"), "Clearcasting", "IDs of listed spells map to them")
Equal(select(2, ns.Spells:Resolve("   ")), "Type a spell name or ID first.", "empty input explained")

B:Assign("slot:13", "cd")
B:Assign("item:118", "cd")
local cdBar = B:Get("cd")
local charmIcon, potion = cdBar.icons[1], cdBar.icons[2]
Equal(charmIcon.kind, "slot", "trinket icon")
trinketCooldown = { 100, 120, 1 }
B:RefreshAll()
Equal(Last(charmIcon.cooldown, "SetCooldown", 2), 120, "trinket cooldown shown")
Equal(S[charmIcon.texture].desaturated, true, "greyed while cooling down")
B:SetOption("cd", "keepColour", true)
B:RefreshAll()
charmIcon = cdBar.icons[1]
Equal(S[charmIcon.texture].desaturated, false, "Keep colour on cooldown: the trinket stays in colour")
B:SetOption("cd", "keepColour", false)
B:RefreshAll()
charmIcon = cdBar.icons[1]
Equal(S[charmIcon.texture].desaturated, true, "unticked: greyed again")
trinketCooldown = { 0, 0, 1 }
S[charmIcon.cooldown].scripts.OnCooldownDone()
Equal(S[charmIcon.texture].desaturated, true, "a cooldown ending asks for a refresh on the next frame")
NextFrame()
Equal(S[charmIcon.texture].desaturated, false, "ungreys when the cooldown finishes")
Equal(S[potion.count].text, 3, "potion count shown")
itemCount[118] = 0
B:RefreshAll()
Equal(S[potion.texture].desaturated, true, "greyed when you've run out")
trinketCooldown = { SECRET, SECRET, 1 }
B:RefreshAll()
Equal(S[charmIcon.texture].desaturated, false, "a hidden item cooldown leaves the icon as it was")
trinketCooldown = { 0, 0, 1 }
B:SetOption("cd", "whenReady", "hide")
Equal(S[cdBar.icons[1]].alpha, 0, "ready trinket hidden when asked")
B:SetOption("cd", "whenReady", "dim")
Equal(S[cdBar.icons[1]].alpha, .4, "or dimmed")
trinketCooldown = { 100, 120, 1 }
B:RefreshAll()
Equal(S[cdBar.icons[1]].alpha, 1, "in full while it cools down")
trinketCooldown = { SECRET, SECRET, 1 }
S[cdBar.icons[1]].alpha = nil
B:RefreshAll()
Equal(S[cdBar.icons[1]].alpha, nil, "a hidden item cooldown doesn't dim or undim it")
-- (Back as the game still shows it, in full: an alpha is only set as it changes.)
S[cdBar.icons[1]].alpha = 1
trinketCooldown = { 0, 0, 1 }
B:RefreshAll()
Equal(S[cdBar.icons[1]].alpha, .4, "ready again: dimmed")
B:SetOption("cd", "whenReady", "show")
Equal(S[cdBar.icons[1]].alpha, 1, "Show: in full")
-- On cooldown for items too: dimmed or hidden while one cools down, in full
-- once it's ready; and, ticked, dimmed while it can't be used.
trinketCooldown = { 100, 120, 1 }
B:SetOption("cd", "onCooldown", "dim")
Equal(S[cdBar.icons[1]].alpha, .4, "a trinket cooling down dims when asked")
B:SetOption("cd", "dimOpacity", 70)
Equal(S[cdBar.icons[1]].alpha, .7, "to the bar's Dimmed icons")
B:SetOption("cd", "dimOpacity", 40)
B:SetOption("cd", "onCooldown", "hide")
Equal(S[cdBar.icons[1]].alpha, 0, "or hides")
trinketCooldown = { 0, 0, 1 }
B:RefreshAll()
Equal(S[cdBar.icons[1]].alpha, 1, "in full once it's ready")
B:SetOption("cd", "onCooldown", "show")
do
    local use = _G.C_Item.IsUsableItem
    _G.C_Item.IsUsableItem = function() return false, false end
    B:RefreshAll()
    Equal(S[cdBar.icons[1]].alpha, 1, "an item you can't use now stays in full, unticked")
    B:SetOption("cd", "dimUnusable", true)
    Equal(S[cdBar.icons[1]].alpha .. " " .. S[cdBar.icons[1].texture].tint[1], "0.4 0.4", "ticked: greyed, and dimmed")
    _G.C_Item.IsUsableItem = function() return SECRETS.boolean, SECRETS.boolean end
    B:RefreshAll()
    Equal(S[cdBar.icons[1]].alpha, 1, "the game hiding its answer: in full")
    _G.C_Item.IsUsableItem = use
    B:SetOption("cd", "dimUnusable", false)
end

B:Assign("Moonfire", "util")
local moonIcon = B:Get("util").icons[1]
active = true
B:RefreshAll()
Equal(S[moonIcon.texture].desaturated, true, "spell greyed on cooldown")
active = false
S[moonIcon.cooldown].scripts.OnCooldownDone()
NextFrame()
Equal(S[moonIcon.texture].desaturated, false, "and ungreyed right when its cooldown ends")

B:SetOption("cd", "showNames", true)
Equal(S[cdBar.icons[1].label].shown, true, "names shown when asked")
Equal(S[cdBar.icons[1].label].text, "Lucky Charm", "trinkets named by the item")
B:SetOption("cd", "showNames", false)
Equal(S[cdBar.icons[1].label].shown, false, "names off by default")

Equal(Last(cdBar.icons[1].cooldown, "SetHideCountdownNumbers"), false, "countdown numbers on by default")
B:SetOption("cd", "showTimer", false)
Equal(Last(cdBar.icons[1].cooldown, "SetHideCountdownNumbers"), true, "and off when asked")
Equal(ForeverEnhancedCooldownManagerDB.bars.cd.showTimer, false, "that choice saved")
B:SetOption("cd", "showTimer", true)

local found = ns.Spells:Suggest("mo", 50)
local names, firstContains = {}, nil
for i, item in ipairs(found) do
    names[item.name] = i
    if not firstContains and not item.name:lower():find("^mo") then firstContains = i end
end
Equal(names.Moonfire ~= nil and names["Mongoose Bite"] ~= nil, true, "your spells and other classes' spells both suggested")
Equal(names["Minor Healing Potion"] ~= nil, false, "only names containing the text")
local startsFirst = true
for i, item in ipairs(found) do
    if firstContains and i > firstContains and item.name:lower():find("^mo") then startsFirst = false end
end
Equal(startsFirst, true, "names starting with the text come first")
Equal(#ns.Spells:Suggest("m"), 0, "nothing suggested for a single letter")
local twoLetters = true
for _, item in ipairs(ns.Spells:Suggest("ss", 50)) do
    local lower = item.name:lower()
    if not (lower:find("^ss") or lower:find("[%s%p]ss")) then twoLetters = false end
end
Equal(twoLetters, true, "two letters only match the start of a word")
local passives = 0
for name in pairs(ns.RANKS) do if name:lower():find("passive") then passives = passives + 1 end end
Equal(passives, 0, "hidden passive helper spells left out of the game data")
Equal(#ns.Spells:Suggest("a", 8) <= 8 and #ns.Spells:Suggest("ar") <= 8, true, "at most eight")
Equal(ns.Spells:Suggest("tho")[1].name, "Thorns", "your own spell before other classes' spells")
local fire = ns.Spells:Suggest("fire", 20)
local order = {}
for i, item in ipairs(fire) do order[item.name] = i end
Equal(order.Moonfire < order["Fire Blast"], true, "your spells first, even when another class's name starts with the text")
local shield = ns.Spells:Suggest("shield", 30)
local wordStart, midWord
for i, item in ipairs(shield) do
    if item.name == "Power Word: Shield" then wordStart = i end
    if item.name:lower():find("shield", 1, true) and not item.name:lower():find("^shield") and not item.name:lower():find("[%s%p]shield") then midWord = midWord or i end
end
Equal(midWord == nil or wordStart < midWord, true, "a word starting with the text before a match mid-word")
local fort = {}
for _, item in ipairs(ns.Spells:Suggest("fortitude")) do fort[item.name] = true end
Equal(fort["Power Word: Fortitude"] and fort["Prayer of Fortitude"], true, "found by any part of the name")
Equal(ns.Spells:Suggest("minor heal")[1].name, "Minor Healing Potion", "items suggested too")
Equal(ns.Spells:Suggest("plainsrun")[1] and ns.Spells:Suggest("plainsrun")[1].name, "Plainsrunning",
    "a passive is suggested by name too (the spellbook never lists passives; Plainsrunning's buff can go on Buffs)")
Equal(tostring(ns.Spells:AddNote("Plainsrunning", "buff")), "nil", "and Plainsrunning can go on the Buffs bar")
-- A spell you don't have, from the game data, shows your class's icon for it:
-- a rogue's Poised (1328825) and a druid's (1328829) are two spells with an
-- icon each, and a rogue saw the druid's (Squirt, 6 Nov 2026). Another class
-- gets the first ID's. Still added by the name's last ID, as before.
do
    local unitClass = UnitClass
    local function Poised(class)
        UnitClass = function() return class, class end
        for _, item in ipairs(ns.Spells:Suggest("poised", 50)) do
            if item.name == "Poised" then return tostring(item.iconID) .. " " .. tostring(item.spellID) end
        end
    end
    Equal(Poised("ROGUE") .. " | " .. Poised("DRUID") .. " | " .. Poised("MAGE"), "1328825 1328829 | 1328829 1328829 | 1328825 1328829",
        "each class sees its own Poised icon")
    UnitClass = unitClass
end

ns.Toggle()
w = FECMFrame
page = w.pages.bar
Equal(Row("item:118"), nil, "items left out of the list by default")
Equal(Row("Moonfire") ~= nil, true, "spells listed")
page.showItems:Click()
Equal(ns.Get("listItems"), true, "Show items remembered")
Equal(Row("item:118") ~= nil, true, "items listed when asked")
Equal(ForeverEnhancedCooldownManagerDB.listItems, true, "and saved")

-- Searching filters the list and finds spells outside your spellbook.
Equal(#S[page.list].points, 2, "the list is pinned by two corners, so the game can place it")
page.list:SetVerticalScroll(500)
Search("thor")
Equal(Row("Thorns") ~= nil and Row("Moonfire") == nil, true, "search narrows the list")
Equal(page.list:GetVerticalScroll(), 0, "a short result scrolls back to the top, so it can be seen")
Search("16870")
w:Select("buff")
Equal(Row("Clearcasting") ~= nil, true, "your own spells found by ID too")
Search("power word: fort")
local pwfRow = Other("Power Word: Fortitude")
Equal(pwfRow ~= nil, true, "another class's spell offered under Other spells")
Equal(pwfRow.check:GetChecked(), false, "unticked")
pwfRow.check:Click()
Equal(ns.BarData("buff").spells[1], "Power Word: Fortitude", "ticking it adds it")
Equal(S[w.note].text, "Added Power Word: Fortitude to Buffs.", "and confirms")
Equal(Row("Power Word: Fortitude") ~= nil and Row("Power Word: Fortitude").check:GetChecked(), true, "now listed as your own, ticked")
local pwf = ns.Spells:Find("Power Word: Fortitude")
Equal(pwf and pwf.line, "Added", "added spells listed under Added")
local slotIDs = S[containers[1]].groups.g1.filters.includeSpellIDs
Equal(slotIDs[1243] and slotIDs[10938] and slotIDs[21564], true, "any rank, and Prayer of Fortitude, counts")
-- The other way round too (a player's report, 15 Nov 2026): a Gift of the
-- Wild icon counts Mark of the Wild, so it doesn't glow as missing under it.
do
    local buffs = ns.BarData("buff").spells
    local hadMark = ns.CustomSpells()["Mark of the Wild"]
    ns.AddCustom("Gift of the Wild", { 21849 })
    ns.AddCustom("Mark of the Wild", hadMark or { 1126 })
    table.insert(buffs, "Gift of the Wild")
    table.insert(buffs, "Mark of the Wild")
    ns.Spells:Stale()
    local gift = ns.Spells:Find("Gift of the Wild")
    local giftIDs = gift and gift.ids or {}
    local mark = ns.Spells:Find("Mark of the Wild")
    local markIDs = mark and mark.ids or {}
    table.remove(buffs)
    table.remove(buffs)
    ns.CustomSpells()["Gift of the Wild"] = nil
    ns.CustomSpells()["Mark of the Wild"] = hadMark
    ns.Spells:Stale()
    local has = {}
    for _, id in ipairs(giftIDs) do has[id] = true end
    Equal(has[21849] and has[1126] and has[9885], true, "Gift of the Wild counts Mark of the Wild, any rank")
    has = {}
    for _, id in ipairs(markIDs) do has[id] = true end
    Equal(has[1126] and has[21849] and has[21850], true, "and Mark of the Wild counts Gift of the Wild")
end
-- Another class's spell another character added to another bar (a hunter's
-- Call Pet, in a shared profile) stays off this druid's Buffs page; Fortitude,
-- on the Buffs bar, stays on it (1.8.1, the user's druid).
ns.AddCustom("Call Pet", { 883 })
table.insert(ns.BarData("cd").spells, "Call Pet")
ns.Spells:Stale()
ns.Bars:Changed()
Search("")
Equal(tostring(Row("Call Pet") == nil) .. " " .. tostring(Row("Power Word: Fortitude") ~= nil), "true true",
    "the Buffs page: another class's spell added to another bar left off, one on this bar kept")
table.remove(ns.BarData("cd").spells)
ns.PruneCustom()
ns.Spells:Stale()
ns.Bars:Changed()
Search("minor heal")
Equal(Row("item:118") == nil and Other("Minor Healing Potion") == nil, true, "items never offered on the Buffs bar")
Search("zzzz")
Equal(Row("Moonfire") == nil, true, "nothing listed when nothing matches")
-- Typing a debuff on you: the footer points to the tick, letter after letter.
Search("weak")
Equal(S[w.note].text, ns.Spells:SelfDebuffNote("Weakened Soul"), "typing Weakened Soul: the footer points to the tick")
Search("weake")
Equal(S[w.note].text, ns.Spells:SelfDebuffNote("Weakened Soul"), "and still does on the next letter")
S[page.search].scripts.OnEnter(page.search)
Equal(S[w.note].text, ns.Spells:SelfDebuffNote("Weakened Soul"), "hovering the box keeps the tip")
S[page.search].scripts.OnLeave(page.search)
Search("thor")
S[page.search].scripts.OnEnter(page.search)
Equal(S[w.note].text:find("^Find a spell") ~= nil, true, "other text: the box's own note")
S[page.search].scripts.OnLeave(page.search)
Search("")
Equal(Row("Thorns") ~= nil, true, "clearing the search lists everything again")
Equal(#printed, 0, "no errors")

kept = ForeverEnhancedCooldownManagerDB
Environment(true)
ns = Load(kept)
Equal(ns.CustomSpells()["Power Word: Fortitude"][1], 10938, "added spells kept over a reload")
Equal(ns.BarData("buff").spells[1], "Power Word: Fortitude", "with their bar")
Equal(ns.Spells:Find("item:118").name, "Minor Healing Potion", "items on a bar stay listed when your bags run out")
ns.Bars:SetAura("buff", "Power Word: Fortitude", false)
Equal(ns.CustomSpells()["Power Word: Fortitude"], nil, "forgotten once on no bar")

-- Lower ranks on their own ------------------------------------------------------------

Environment()
ns = Load({ useBars = true })
B = ns.Bars
local rank1 = ns.Spells:Find("Moonfire@1")
Equal(rank1 and rank1.spellID, 8921, "rank 1 can be tracked on its own")
Equal(rank1.name, "Moonfire (Rank 1)", "named with its rank")
Equal(ns.Spells:Find("Moonfire@2"), nil, "the highest rank is the normal row")
Equal(#ns.Spells:Find("Moonfire").lower, 1, "one lower rank known")
B:Assign("Moonfire@1", "cd")
B:Assign("Moonfire", "util")
Equal(B:Get("cd").icons[1].spellID, 8921, "the fixed-rank icon uses rank 1")
Equal(B:Get("util").icons[1].spellID, 8924, "the normal one uses the highest")
Book(true)
Settle("SPELLS_CHANGED")
Equal(B:Get("cd").icons[1].spellID, 8921, "training rank 3 leaves the fixed rank alone")
Equal(B:Get("util").icons[1].spellID, 8925, "and moves the normal one up")
Equal(#ns.Spells:Find("Moonfire").lower, 2, "rank 2 now also listed on its own")

SlashCmdList.FECM("")
w = FECMFrame
page = w.pages.bar
Equal(Row("Moonfire@1"), nil, "lower ranks hidden by default")
page.showRanks:Click()
Equal(ns.Get("listRanks"), true, "Show all ranks remembered")
local fixedRow = Row("Moonfire@1")
Equal(fixedRow ~= nil, true, "lower ranks listed when asked")
Equal(S[fixedRow.name].text, "Rank 1", "under the spell as its rank")
Equal(fixedRow.check:GetChecked(), true, "ticked where it's tracked")
Equal(S[Row("Moonfire").rank].text, "Highest (Rank 3)", "the normal row says it follows the highest")
w:Select("util")
Row("Moonfire@2").check:Click()
Equal(ns.BarData("util").spells[2], "Moonfire@2", "a lower rank ticked onto a bar")
w:Select("buff")
Equal(Row("Moonfire@1"), nil, "fixed ranks not offered on the Buffs bar")
Equal(S[page.showRanks].shown, false, "nor the ranks box")
kept = ForeverEnhancedCooldownManagerDB
Environment(true)
ns = Load(kept)
Equal(table.concat(ns.BarData("util").spells, ","), "Moonfire,Moonfire@2", "fixed ranks kept over a reload")

-- Profiles --------------------------------------------------------------------------------

-- Lists saved before profiles become the first character's own profile.
Environment()
character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
ns = Load({ useBars = true, bars = { cd = { size = 40, spells = { "Moonfire", "Wrath" } } } })
B = ns.Bars
local mine = "Zriel (Druid) - Zephras"
Equal(ns.ProfileName(), mine, "first login makes a profile named Name (Class) - Realm")
Equal(ForeverEnhancedCooldownManagerDB.chars["Player-1-0001"], mine, "kept for this character's GUID")
Equal(table.concat(ns.BarData("cd").spells, ","), "Moonfire,Wrath", "the lists saved before profiles move into it")
Equal(rawget(ForeverEnhancedCooldownManagerDB.bars.cd, "spells"), nil, "and leave the shared bar settings")
Equal(ns.BarData("cd").size, 40, "sizes stay shared")
Equal(B:Get("cd").count, 2, "the bar shows the profile's list")
Equal(#printed, 0, "no warning on a normal first login")

-- A second character gets its own empty profile; a same-named one is told apart.
local saved = ForeverEnhancedCooldownManagerDB
character = { guid = "Player-1-0002", name = "Zriel", realm = "Zephras" }
Environment(true)
ns = Load(saved)
B = ns.Bars
Equal(ns.ProfileName(), mine .. " 2", "a second character with the same name gets its own profile")
Equal(#ns.BarData("cd").spells, 0, "starting empty")
Equal(ns.BarData("cd").size, 40, "with the shared sizes")
Equal(#saved.profiles[mine].cd, 2, "the first character's lists untouched")

-- New, Copy, Rename and Delete.
B:Assign("Thorns", "util")
local ok, message = ns.NewProfile("  Healing  ")
Equal(ok and ns.ProfileName(), "Healing", "New makes a blank profile, trimmed, and switches to it")
Equal(message, "Made Healing, and switched to it.", "and says so")
Equal(#ns.BarData("util").spells, 0, "blank")
Equal(select(2, ns.NewProfile("Healing")), "Healing already exists.", "names are unique")
Equal(select(2, ns.NewProfile("   ")), "Type a profile name first.", "a name is needed")
Equal(select(2, ns.NewProfile("a|b")), "Profile names can't use the | character.", "no escape characters")
Equal(select(2, ns.NewProfile(string.rep("x", 49))), "Profile names can be up to 48 characters.", "names kept short")
ns.UseProfile(mine .. " 2")
Equal(ns.BarData("util").spells[1], "Thorns", "switching brings back that profile's lists")
Equal(B:Get("util").count, 1, "and redraws the bars")
ok = ns.CopyProfile("Thorns copy")
Equal(ok and ns.BarData("util").spells[1], "Thorns", "Copy starts with your lists")
B:Assign("Wrath", "util")
ns.UseProfile(mine .. " 2")
Equal(#ns.BarData("util").spells, 1, "a copy is its own list")
Equal(select(2, ns.UseProfile("Nope")), 'No profile is called "Nope".', "unknown names explained")

-- Sharing: renaming follows every character; a shared one can be deleted
-- too, and says how many others use it (the menu asks first).
ns.UseProfile(mine)
Equal(ns.ProfileUsers(mine), 2, "two characters can share a profile")
ok, message = ns.RenameProfile("Balance")
Equal(ok and saved.chars["Player-1-0001"], "Balance", "renaming updates every character using it")
Equal(saved.profiles[mine], nil, "the old name is gone")
do
    local can, name, others = ns.CanDeleteProfile("Balance")
    Equal(tostring(can) .. " " .. name .. " " .. others, "true Balance 1", "a profile another character uses can be deleted, counting them")
end
ok = ns.DeleteProfile("Healing")
Equal(ok and saved.profiles.Healing, nil, "an unused profile can be deleted by name")
ns.UseProfile("Thorns copy")
ok, message = ns.DeleteProfile("Thorns copy")
Equal(ok and ns.ProfileName(), mine, "deleting your own leaves you on a fresh profile named after you")
Equal(message, "Deleted Thorns copy. You're now on " .. mine .. ".", "and says so")
Equal(#ns.BarData("util").spells, 0, "empty")
lockdown = true
Equal(select(2, ns.NewProfile("War")), "Profiles can't change in combat.", "nothing changes in combat")
Equal(select(2, ns.UseProfile("Balance")), "Profiles can't change in combat.", "not even switching")
lockdown = false

-- Spells added by name stay while any profile uses them.
ns.UseProfile("Balance")
ns.AddCustom("Power Word: Fortitude", { 1243 })
B:SetAura("buff", "Power Word: Fortitude", true)
ns.UseProfile(mine .. " 2")
ns.PruneCustom()
Equal(ns.CustomSpells()["Power Word: Fortitude"] ~= nil, true, "an added spell in another profile is remembered")

-- Profiles are kept over a reload; a lost settings file is a first install -----------------

character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
Environment(true)
ns = Load(saved)
Equal(ns.ProfileName(), "Balance", "each character's profile kept over a reload")
Equal(ns.BarData("buff").spells[1], "Power Word: Fortitude", "with its lists")
Equal(ns.CustomSpells()["Power Word: Fortitude"][1], 1243, "and added spells")
Equal(ForeverEnhancedCooldownManagerDB.chars["Player-1-0002"], mine .. " 2", "who uses what, too")
Equal(tostring(ns.firstInstall) .. " " .. #printed, "false 0", "a normal reload, with nothing to say")

-- Only the saved settings count: game settings an earlier build kept are
-- never read, so a lost file starts afresh.
Environment()
cvars.FECMBackup = "accent=teal;useBars=1"
cvars.FECMBackupBars0, cvars.FECMBackupBars1 = "1", "cd.size=40;cd.spells=Moonfire"
cvars.ClassicCooldownManagerBackup = "accent=blue;classicBars=1"
ns = Load(nil)
Equal(tostring(ns.firstInstall) .. " " .. ns.Get("accent") .. " " .. tostring(ns.Get("useBars")), "true purple false",
    "a lost settings file is a first install; old backups aren't read")
Equal(#ns.BarData("cd").spells .. " " .. ns.BarData("cd").size .. " " .. ns.ProfileName(), "0 36 Zriel (Druid) - Zephras",
    "starting empty, on a profile of your own")
Equal(#printed, 0, "with nothing printed")
ns.Set("accent", "blue")
ns.SetBarColour(123, "blue")
ns.SetNotesSeen("x")
do
    local count = 0
    for _ in pairs(cvars) do count = count + 1 end
    Equal(count .. " " .. cvars.FECMBackup, "4 accent=teal;useBars=1", "and changes are never written there")
end

-- A kept file: an old login count dropped, and everything checked at load.
do
    Environment()
    ns = Load({ session = 63, accent = "pink", castHeight = 99, useBars = true, bars = { cd = { size = 9999, x = "no" } },
        layout = { on = "yes", above = { "cd", "cd", "nope" } }, custom = { [""] = { 1 }, Good = { 5 } },
        barColours = { [5] = "nope", [6] = "blue" } })
    local db = ForeverEnhancedCooldownManagerDB
    Equal(tostring(ns.firstInstall) .. " " .. tostring(db.session), "false nil", "not a first install, and the login count is gone")
    Equal(ns.Get("accent") .. " " .. ns.Get("castHeight") .. " " .. tostring(ns.Get("useBars")), "purple 18 true",
        "bad settings fall back, good ones stay")
    Equal(db.bars.cd.size .. " " .. tostring(db.bars.cd.x), "64 nil", "bar data put right at load")
    Equal(tostring(db.layout.on) .. " " .. table.concat(db.layout.above, ","), "false cd", "the layout too")
    Equal(tostring(db.custom[""]) .. " " .. tostring(db.custom.Good ~= nil), "nil true", "added spells too")
    Equal(tostring(db.barColours[5]) .. " " .. db.barColours[6], "nil blue", "and each bar's colour")
end

-- A character that logs in before its GUID is known is sorted out at login.
Environment()
local guid = character.guid
character.guid = nil
ns = Load({ useBars = true }, true)
Equal(ns.ProfileName(), nil, "no profile until the character is known")
character.guid = guid
Fire("PLAYER_LOGIN")
Equal(ns.ProfileName(), "Zriel (Druid) - Zephras", "worked out at login")

-- The /ccm window ------------------------------------------------------------------------

Environment()
ns = Load(nil)
B = ns.Bars
SlashCmdList.FECM("")
w = FECMFrame
page = w.pages.bar
Equal(S[w].shown, true, "/ccm opens the window")
Equal(w.nav.cd ~= nil and w.nav.util ~= nil and w.nav.buff ~= nil and w.nav.look ~= nil and w.nav.general ~= nil,
    true, "bars, Look and General listed down the left")
Equal(S[w.yourBars].text, "YOUR BARS", "the bars headed as your own, apart from Blizzard's")
Equal(S[w.nav.cd.fill].shown and not S[w.nav.util.fill].shown, true, "the chosen one highlighted")
Equal(EscapeListed("FECMFrame"), 1, "Escape closes the window: it's on the game's own list, once")
Equal(S[w.close.label].text, "X", "a plain X")
Equal(S[w.note].text, "Made with |TInterface\\AddOns\\ForeverEnhancedCooldownManager\\Media\\Heart.tga:0:0:0:0:32:32:0:32:0:32:176:125:240|t"
    .. " by |cffb07df0Squirt|r", "the footer's credit: the heart and Squirt in the accent")
Equal(S[w.versionText].text, "dev   Options > AddOns or /ccm to open", "the footer shows the version")
w:Refresh()
Equal(S[w.versionText].text, "dev   Options > AddOns or /ccm to open", "and keeps it")

-- Your bars off: each bar page offers to turn them on.
Equal(S[page.turnOn].shown, true, "bar page offers to turn your bars on")
KeepManager(function() page.turnOn:Click() end)
Equal(B:Enabled(), true, "and does")
Equal(S[page.turnOn].shown, false, "then the offer goes")

-- The tray: previews, removing, dragging.
B:Assign("Moonfire", "cd")
B:Assign("Wrath", "cd")
B:Assign("Overpower", "cd")
w:Refresh()
Equal(S[w.nav.cd.count].text, 3, "the list shows how many icons each bar has")
Equal(S[w.nav.cd.icons[1]].texture, 136096, "with a preview of them")
Equal(S[w.nav.cd.icons[4]].shown, false, "and no more")
Equal(page.icons[1].name == "Moonfire" and page.icons[3].name == "Overpower", true, "the tray shows the bar in order")
local third = page.icons[3]
S[third].scripts.OnDragStart(third)
Equal(S[third].alpha, 0, "picked up, its spot is empty")
-- Held over another icon: that one is outlined in the accent, and the footer
-- says the two will swap.
S[page.icons[1]].mouseOver = true
S[page.ghost].scripts.OnUpdate(page.ghost)
Equal(tostring(S[page.mark].shown) .. " " .. tostring(S[page.mark].points[1][2] == page.icons[1]) .. " " .. S[w.note].text,
    "true true Let go to swap Overpower and Moonfire.", "held over another icon, it's outlined and the footer says they'll swap")
Equal(S[page.mark].border[1] .. " " .. tostring(S[page.ghost.texture].desaturated), "0.69 false", "outlined in the accent, the held icon in colour")
S[third].scripts.OnDragStop(third)
S[page.icons[1]].mouseOver = nil
Equal(table.concat(ns.BarData("cd").spells, ",") .. " " .. S[w.note].text, "Overpower,Wrath,Moonfire Swapped Overpower and Moonfire.",
    "dropped onto another icon, the two swap places and the one between stays put")
Equal(tostring(S[page.mark].shown) .. " " .. tostring(w.dragging), "false nil", "let go, the outline and the footer's drag note go")
-- The icon next to it: they swap too.
S[page.icons[2]].scripts.OnDragStart(page.icons[2])
S[page.icons[3]].mouseOver = true
S[page.icons[2]].scripts.OnDragStop(page.icons[2])
S[page.icons[3]].mouseOver = nil
Equal(table.concat(ns.BarData("cd").spells, ","), "Overpower,Moonfire,Wrath", "swapped with the icon beside it")
S[page.icons[1]].scripts.OnDragStart(page.icons[1])
S[page.icons[1]].mouseOver = true
S[page.ghost].scripts.OnUpdate(page.ghost)
Equal(tostring(S[page.mark].shown) .. " " .. S[w.note].text, "false Let go to leave Overpower where it is.",
    "over its own spot, nothing is outlined")
S[page.icons[1]].mouseOver = nil
S[page.tray].mouseOver = true
S[page.ghost].scripts.OnUpdate(page.ghost)
Equal(tostring(S[page.mark].shown) .. " " .. S[w.note].text, "false Let go to put Overpower last.", "over the tray's empty space, it goes last")
S[page.icons[1]].scripts.OnDragStop(page.icons[1])
S[page.tray].mouseOver = nil
Equal(table.concat(ns.BarData("cd").spells, ","), "Moonfire,Wrath,Overpower", "dropping on empty tray space moves it to the end")
S[page.icons[1]].scripts.OnDragStart(page.icons[1])
S[page.ghost].scripts.OnUpdate(page.ghost)
Equal(tostring(S[page.ghost.texture].desaturated) .. " " .. S[w.note].text, "true Let go to take Moonfire off Cooldowns.",
    "off the bar, the held icon greys and the footer says it comes off")
S[page.icons[1]].scripts.OnDragStop(page.icons[1])
Equal(table.concat(ns.BarData("cd").spells, ",") .. " " .. S[w.note].text, "Wrath,Overpower Took Moonfire off Cooldowns.",
    "dragged off the tray, it comes off the bar")
B:Assign("Moonfire", "cd")
B:MoveTo("cd", 3, 1)
w:Refresh()
page.icons[2].remove:Click()
Equal(table.concat(ns.BarData("cd").spells, ","), "Moonfire,Overpower", "x takes an icon off")
Equal(S[page.icons[3]].shown, false, "and the tray closes up")

-- Options.
S[page.size].scripts.OnMouseWheel(page.size, 1)
Equal(ns.BarData("cd").size, 38, "the size slider steps by 2")
page.size:Choose(100)
Equal(ns.BarData("cd").size, 64, "and stays within its limits")
Equal(S[page.size.value].text, 64, "showing the value")
page.spacing:Choose(7)
Equal(ns.BarData("cd").spacing, 7, "spacing set")
page.options.showTimer:Click()
Equal(ns.BarData("cd").showTimer, false, "countdown numbers switched off for this bar")
Equal(Last(B:Get("cd").icons[1].cooldown, "SetHideCountdownNumbers"), true, "and hidden on its icons")
do
    local ready = page.options.whenReady
    Equal(tostring(S[ready].shown and S[ready.label].shown and not S[page.options.showMissing].shown) .. " " .. S[ready.label].text
        .. " " .. ready.selected, "true When ready show", "cooldown bars offer When ready, showing the bar's choice")
    -- Show, Dim or Hide, one at a time, under the sliders (Out of combat's
    -- old spot), with On cooldown under it.
    local labels = {}
    for _, button in ipairs(ready.buttons) do labels[#labels + 1] = S[button.label].text end
    local at = S[ready].points[1]
    Equal(table.concat(labels, " ") .. " | " .. at[1] .. " " .. at[2] .. " " .. at[3], "Show Dim Hide | TOPLEFT 100 -85",
        "three choices, under the sliders")
    -- The label and its choices as one part for the tour, from the label's
    -- start to the buttons' end and level with the buttons, top and bottom
    -- (the label alone ends above them).
    local part, lt = S[ready.part], S[ready.label].points[1]
    local pt = part.points[1]
    Equal(pt[1] .. " " .. pt[2] .. " " .. pt[3] .. " " .. tostring(pt[2] == lt[2] and pt[2] + part.width == at[2] + S[ready].width
        and pt[3] == at[3] and pt[3] - part.height == at[3] - S[ready].height and #part.points == 1),
        "TOPLEFT 0 -85 true", "one part round When ready and its choices, for the tour")
    -- Out of combat moved up to the top of the other column, where When ready was.
    local combat = page.options.outOfCombat
    Equal(table.concat(S[combat].points[1], " ", 1, 3) .. " " .. table.concat(S[combat.label].points[1], " ", 1, 3),
        "TOPLEFT 420 0 TOPLEFT 320 -4", "Out of combat at the top of the other column")
    ready.buttons[2]:Click()
    Equal(ns.BarData("cd").whenReady .. " " .. ready.selected .. " " .. S[B:Get("cd").icons[1]].alpha, "dim dim 0.4",
        "clicking Dim sets it, shows it, and a ready icon on the bar dims")
    ready.buttons[3]:Click()
    Equal(ns.BarData("cd").whenReady .. " " .. ready.selected, "hide hide", "Hide instead: one choice at a time")
    -- Each says what it does (seen working in game, so none is marked experimental).
    local notes = {}
    for _, button in ipairs(ready.buttons) do
        S[button].scripts.OnEnter(button)
        notes[#notes + 1] = S[w.note].text
        S[button].scripts.OnLeave(button)
    end
    Equal(table.concat(notes, " | "), "Each icon shows in full while it's ready. | "
        .. "Each icon dims while it's ready, so the ones cooling down stand out. | "
        .. "Each icon hides while it's ready, so only the ones cooling down show.", "each choice's note")
    -- On cooldown, right under it: the same three choices, the other way round.
    local cooling, tick = page.options.onCooldown, page.options.dimUnusable
    local cat, tat = S[cooling].points[1], S[tick].points[1]
    labels = {}
    for _, button in ipairs(cooling.buttons) do labels[#labels + 1] = S[button.label].text end
    Equal(tostring(S[cooling].shown and S[cooling.label].shown and S[tick].shown) .. " " .. S[cooling.label].text .. " | "
        .. table.concat(labels, " ") .. " | " .. cooling.selected .. " " .. cat[1] .. " " .. cat[2] .. " " .. cat[3] .. " | "
        .. S[tick.text].text .. " " .. tostring(tick:GetChecked()) .. " " .. tat[1] .. " " .. tat[2] .. " " .. tat[3],
        "true On cooldown | Show Dim Hide | show TOPLEFT 100 -107 | Dim when you can't cast it false TOPLEFT 0 -129",
        "On cooldown under When ready, at the bar's choice (Show), and its tick under it, off")
    Equal(S[page.optionsArea].height, 189, "the options taller for them, and for Show the global cooldown under them")
    -- On cooldown, its tick and Dimmed icons as one part, for the page's walkthrough.
    local cpart = S[cooling.part]
    Equal(table.concat(cpart.points[1], " ", 1, 3) .. " " .. cpart.width .. "x" .. cpart.height, "TOPLEFT 0 -107 280x64",
        "one part round On cooldown, its choices, its tick and Dimmed icons")
    ready.buttons[1]:Click()
    active = true
    cooling.buttons[2]:Click()
    Equal(ns.BarData("cd").onCooldown .. " " .. cooling.selected .. " " .. S[B:Get("cd").icons[1]].alpha, "dim dim 0.4",
        "clicking Dim sets it, shows it, and an icon cooling down on the bar dims")
    cooling.buttons[3]:Click()
    Equal(ns.BarData("cd").onCooldown .. " " .. cooling.selected .. " " .. S[B:Get("cd").icons[1]].alpha, "hide hide 0",
        "Hide instead: gone while it cools down")
    -- Each says what it does (no longer marked experimental: seen working in
    -- game, 1.6.0); Hide on both says the bar then shows nothing, on either one.
    local function Notes(pills)
        local said = {}
        for _, button in ipairs(pills.buttons) do
            S[button].scripts.OnEnter(button)
            said[#said + 1] = S[w.note].text
            S[button].scripts.OnLeave(button)
        end
        return table.concat(said, " | ")
    end
    Equal(Notes(cooling), "Every icon shows in full while it cools down. | "
        .. "Each icon dims while it cools down, so the ones ready stand out. | "
        .. "Each icon hides while it cools down, so only the ready ones show.", "each choice's note")
    ready.buttons[3]:Click()
    Equal(select(3, Notes(cooling):match("^(.-) | (.-) | (.-)$")) .. " / " .. select(3, Notes(ready):match("^(.-) | (.-) | (.-)$")),
        "Each icon hides while it cools down, so only the ready ones show. Both are on Hide, so this bar shows nothing."
        .. " / Each icon hides while it's ready, so only the ones cooling down show. Both are on Hide, so this bar shows nothing.",
        "both on Hide: each one's Hide says the bar shows nothing")
    -- Dim on both: each one's Dim says every icon is dimmed, and nothing
    -- else does (Hide's notes are back to their own).
    ready.buttons[2]:Click()
    cooling.buttons[2]:Click()
    local readyNotes, coolingNotes = Notes(ready), Notes(cooling)
    Equal(select(2, coolingNotes:match("^(.-) | (.-) | (.-)$")) .. " / " .. select(2, readyNotes:match("^(.-) | (.-) | (.-)$"))
        .. " / " .. tostring(readyNotes:find("Both are on Hide", 1, true)) .. " " .. tostring(coolingNotes:find("Both are on Hide", 1, true)),
        "Each icon dims while it cools down, so the ones ready stand out. Both are on Dim, so every icon is dimmed."
        .. " / Each icon dims while it's ready, so the ones cooling down stand out. Both are on Dim, so every icon is dimmed."
        .. " / nil nil", "both on Dim: each one's Dim says every icon is dimmed")
    -- When ready back on Show: On cooldown's notes say nothing of both, and
    -- When ready's Dim (as its Hide does for Hide) says so before it's picked.
    ready.buttons[1]:Click()
    local show, dim, hide = Notes(ready):match("^(.-) | (.-) | (.-)$")
    Equal(tostring(Notes(cooling):find("Both are", 1, true)) .. " " .. tostring(show:find("Both are", 1, true)) .. " "
        .. tostring(hide:find("Both are", 1, true)) .. " | " .. dim,
        "nil nil nil | Each icon dims while it's ready, so the ones cooling down stand out. Both are on Dim, so every icon is dimmed.",
        "When ready on Show: none of On cooldown's notes say both; When ready's Dim warns, before it's picked")
    cooling.buttons[1]:Click()
    active = false
    -- The tick: on and off, the bar's own; its note says what it does.
    S[tick].scripts.OnEnter(tick)
    Equal(S[w.note].text, "Dims an icon while you can't cast it: not enough mana, rage or energy, out of range, or not usable yet.",
        "the tick's note")
    S[tick].scripts.OnLeave(tick)
    usable[7384] = false
    tick:Click()
    Equal(tostring(ns.BarData("cd").dimUnusable) .. " " .. tostring(tick:GetChecked()) .. " " .. S[B:Get("cd").icons[2]].alpha .. " "
        .. tostring(ns.BarData("util").dimUnusable), "true true 0.4 false", "ticked: Overpower, not usable now, dims; Utility's own stays off")
    -- Each bar's page shows that bar's own: Utility's tick off and On
    -- cooldown on Show while Cooldowns' are on Hide and ticked.
    cooling.buttons[3]:Click()
    w:Select("util")
    local there = tostring(tick:GetChecked()) .. " " .. cooling.selected
    w:Select("cd")
    Equal(there .. " | " .. tostring(tick:GetChecked()) .. " " .. cooling.selected, "false show | true hide",
        "Utility's page shows Utility's own, and Cooldowns' its own again")
    cooling.buttons[1]:Click()
    tick:Click()
    Equal(tostring(ns.BarData("cd").dimUnusable) .. " " .. S[B:Get("cd").icons[2]].alpha, "false 1", "unticked: in full again")
    usable[7384] = nil
    -- Dimmed icons, under the tick: how much of a dimmed icon shows, 40% as
    -- before, each bar its own. Greyed, saying why, while nothing on the
    -- bar dims, and a click on it then does nothing.
    local dim = page.options.dimOpacity
    Equal(tostring(S[dim].shown) .. " " .. S[dim.label].text .. " " .. S[dim.value].text .. " "
        .. table.concat(S[dim].points[1], " ", 1, 3) .. " " .. tostring(dim.usable) .. " " .. S[dim].alpha,
        "true Dimmed icons 40% TOPLEFT 0 -151 false 0.35", "Dimmed icons under the tick at 40%, greyed with nothing on the bar dimming")
    S[dim].scripts.OnEnter(dim)
    Equal(S[w.note].text, "Nothing on this bar dims yet. Pick Dim on When ready or On cooldown, or tick Dim when you can't cast it.",
        "its note says why it's greyed")
    S[dim].scripts.OnLeave(dim)
    S[dim.track].scripts.OnMouseDown(dim.track)
    Equal(ns.BarData("cd").dimOpacity, 40, "a click on it does nothing")
    ready.buttons[2]:Click()
    Equal(tostring(dim.usable) .. " " .. S[dim].alpha, "true 1", "When ready on Dim: it can be used")
    S[dim].scripts.OnEnter(dim)
    Equal(S[w.note].text, "How much of a dimmed icon shows: lower is fainter. Used by Dim above and by Dim when you can't cast it.",
        "its note")
    S[dim].scripts.OnLeave(dim)
    dim:Choose(23)
    Equal(ns.BarData("cd").dimOpacity .. " " .. S[dim.value].text .. " " .. S[B:Get("cd").icons[1]].alpha, "25 25% 0.25",
        "set in steps of 5, shown as a share, and a ready icon on the bar at 25% at once")
    S[dim].scripts.OnMouseWheel(dim, 1)
    Equal(ns.BarData("cd").dimOpacity, 30, "the wheel steps by 5")
    dim:Choose(200)
    there = ns.BarData("cd").dimOpacity
    dim:Choose(0)
    Equal(there .. " " .. ns.BarData("cd").dimOpacity, "90 10", "from 10% to 90%")
    -- Each bar its own: Utility's at 40%, greyed with nothing dimming there.
    w:Select("util")
    there = S[dim.value].text .. " " .. tostring(dim.usable)
    w:Select("cd")
    Equal(there .. " | " .. S[dim.value].text .. " " .. tostring(dim.usable) .. " " .. ns.BarData("util").dimOpacity,
        "40% false | 10% true 40", "Utility's page shows Utility's own, and Cooldowns' its own again")
    -- On cooldown's Dim, or the tick, alone makes it usable too.
    ready.buttons[1]:Click()
    cooling.buttons[2]:Click()
    there = tostring(dim.usable)
    cooling.buttons[1]:Click()
    tick:Click()
    there = there .. " " .. tostring(dim.usable)
    tick:Click()
    Equal(there .. " " .. tostring(dim.usable), "true true false", "On cooldown's Dim or the tick make it usable; neither, greyed")
    B:SetOption("cd", "dimOpacity", 40)
    -- Show the global cooldown, under Dimmed icons: off unless ticked, each
    -- bar its own, not marked experimental. Ticked, that bar's spell icons get
    -- the sweep; unticked, it's cleared. (Its own function: this chunk is at
    -- Lua's 200 locals. The mock game's cooldown with the global one
    -- counted is the same answer as without.)
    ;(function()
        local gcdTick, without = page.options.showGCD, C_Spell.GetSpellCooldownDuration
        C_Spell.GetSpellCooldownDuration = function(id) return without(id, true) end
        local at = S[gcdTick].points[1]
        Equal(tostring(S[gcdTick].shown) .. " " .. S[gcdTick.text].text .. " " .. tostring(gcdTick:GetChecked()) .. " "
            .. table.concat(at, " ", 1, 3) .. " " .. tostring(ns.BarData("cd").showGCD),
            "true Show the global cooldown false TOPLEFT 0 -173 false",
            "Show the global cooldown under Dimmed icons, off, not marked experimental")
        S[gcdTick].scripts.OnEnter(gcdTick)
        Equal(S[w.note].text, "After each cast, this bar's icons show the global cooldown's swipe, like your action bars."
            .. " An icon cooling down keeps showing its own cooldown.", "its note says what it does")
        S[gcdTick].scripts.OnLeave(gcdTick)
        gcdTick:Click()
        local first = B:Get("cd").icons[1]
        Equal(tostring(ns.BarData("cd").showGCD) .. " " .. tostring(gcdTick:GetChecked()) .. " " .. tostring(rawget(first, "gcd") ~= nil)
            .. " " .. tostring(first.gcdShown) .. " " .. tostring(ns.BarData("util").showGCD), "true true true true false",
            "ticked: Cooldowns' icons get the sweep; Utility's own stays off")
        w:Select("util")
        local util = tostring(gcdTick:GetChecked())
        w:Select("cd")
        Equal(util .. " " .. tostring(gcdTick:GetChecked()), "false true", "Utility's page shows Utility's own, and Cooldowns' its own again")
        gcdTick:Click()
        Equal(tostring(ns.BarData("cd").showGCD) .. " " .. tostring(gcdTick:GetChecked()) .. " " .. tostring(first.gcdShown), "false false nil",
            "unticked: off, and the sweeps cleared")
        C_Spell.GetSpellCooldownDuration = without
    end)()
    w:Select("buff")
    Equal(S[page.options.showMissing].shown and not S[ready].shown and not S[ready.label].shown, true,
        "the Buffs bar offers missing buffs greyed there instead")
    local mat = S[page.options.showMissing].points[1]
    Equal(tostring(S[cooling].shown or S[cooling.label].shown or S[tick].shown or S[dim].shown) .. " " .. S[page.optionsArea].height
        .. " " .. table.concat(mat, " ", 1, 3), "false 134 TOPLEFT 0 -85",
        "but no On cooldown, its tick or Dimmed icons, nor their rows: missing buffs greyed in When ready's spot, under the sliders")
    Equal(tostring(S[page.options.showGCD].shown), "false", "nor Show the global cooldown: the Buffs bar shows auras, not casts")
end
Equal(page.options.showTimer:GetChecked(), true, "each bar keeps its own countdown choice")
Equal(page.size.current, 36, "and its own size")

-- Clearing a bar takes two clicks.
w:Select("cd")
Equal(S[page.clear.label].text, "Clear Cooldowns", "clear names the bar")
page.clear:Click()
Equal(#ns.BarData("cd").spells, 2, "one click only asks")
Equal(S[page.clear.label].text, "Click again to clear", "and says so")
page.clear:Click()
Equal(#ns.BarData("cd").spells, 0, "the second click clears")
Equal(S[w.note].text, "Cooldowns cleared.", "and confirms")
Equal(S[page.clear].shown, false, "nothing left to clear")
B:Assign("Moonfire", "cd")
w:Refresh()
page.clear:Click()
for _, timer in ipairs(timers) do timer() end
page.clear:Click()
Equal(#ns.BarData("cd").spells, 1, "after a pause, the next click asks again")

-- Look: the restyle, reload and accent.
w:Select("look")
Equal(S[w.pages.look].shown and not S[page].shown, true, "Look page shown")
Equal(w.look:GetChecked(), true, "restyle shown as on")
Equal(S[w.look.text].text .. "|" .. S[w.personal.text].text .. "|" .. S[w.repeatMana.text].text,
    "Apply this look to the Cooldown Manager|Apply this look to the Personal Resource Display|Tidy extra mana bar",
    "the ticks say what they apply to")
Equal(S[w.off].shown, false, "no Cooldown Manager warning while it is on")
Equal(S[w.reload].shown, false, "no reload needed yet")
w.look:Click()
Equal(ForeverEnhancedCooldownManagerDB.skin, false, "unticking saves the choice")
Equal(S[w.reload].shown, true, "reload offered after a change")
Equal(S[w.reload.label].text, "Reload to apply", "saying why")
lockdown = true
w.reload:Click()
Equal(reloads, 0, "no reload in combat")
Equal(S[w.note].text, "Finish combat first, then reload.", "explains why")
lockdown = false
w.reload:Click()
Equal(reloads, 1, "reloads straight from the click")
w.look:Click()
Equal(S[w.reload].shown, false, "changing back needs no reload")

local function Heading(text)
    for i = #objects, 1, -1 do
        if S[objects[i]] and S[objects[i]].text == text then return objects[i] end
    end
end
local accentHeading = Heading("EACH BAR")
Equal(accentHeading ~= nil, true, "headings in small capitals")
Equal(S[accentHeading].colour[1] == .69 and S[accentHeading].colour[2], .49, "headings in purple by default")
Equal(#w.swatches, 5, "five window accents")
Equal(w.swatches[1].key, "orange", "orange first")
w.swatches[3]:Click()
Equal(ns.Get("accent"), "teal", "a set colour chosen")
Equal(S[accentHeading].colour[1] == .17 and S[accentHeading].colour[2], .70, "the whole window repaints")
Equal(S[w.swatches[3]].border[1], 1, "chosen swatch outlined")
Equal(S[w.swatches[1]].border[1] < 1, true, "the others not")
w.swatches[1]:Click()
Equal(ns.Get("accent"), "orange", "back to orange")

-- A wash of the accent from the right, and a line round the Each bar box.
local function Wash(texture)
    local from, to = Last(texture, "SetGradient", 2), Last(texture, "SetGradient", 3)
    return Last(texture, "SetGradient", 1) == "HORIZONTAL" and from.a == 0 and to.r == .88 and to.a
end
Equal(Wash(w.fades.header), .30, "the title bar fades in from the right, in the accent")
Equal(Wash(w.fades.page), .18, "softer behind the pages")
Equal(Wash(w.nav.look.glow), .36, "stronger on the chosen menu item")
Equal(S[w.nav.look.glow].shown and not S[w.nav.general.glow].shown, true, "only the chosen one")
Equal(S[w.eachPanel].border[1], .88, "the Each bar box outlined in the accent")
Equal(S[page.listPanel].border[1], .88, "and each bar page's spell list")
Equal(S[page.tray].border[1] < .5, true, "the smaller box at the top keeps a plain line")
w.swatches[3]:Click()
Equal(Last(w.fades.header, "SetGradient", 3).r == .17 and S[w.eachPanel].border[1], .17, "all repainted with a new accent")
w.swatches[1]:Click()
-- The Class swatch shows your class icon, so it isn't a second orange.
Equal(Last(w.barSwatches[6].icon, "SetAtlas", 1), "classicon-druid", "class icon on the Class swatch")
Equal(w.barSwatches[1].icon, nil, "the other swatches are plain colour")

-- Tracked Bars: a design and a colour.
Equal(w.barDesign.selected, "glass", "Glass by default")
w.barDesign.buttons[3]:Click()
Equal(ns.Get("barStyle"), "outline", "Outline chosen")
Equal(w.barDesign.selected, "outline", "and shown")
Equal(#w.barSwatches, 6, "six bar colours")
Equal(w.barSwatches[6].key, "class", "your class colour last")
w.barSwatches[3]:Click()
Equal(ns.Get("barColour"), "blue", "a colour chosen")
Equal(S[w.barSwatches[3]].border[1], 1, "its swatch outlined")
Equal(S[w.barSwatches[1]].border[1] < 1, true, "the others not")
Equal(Last(w.preview.Bar, "SetStatusBarColor", 3), .88, "the preview bar shows it")
w.barDesign.buttons[1]:Click()
w.barSwatches[1]:Click()
Equal(Last(w.preview.Bar, "SetStatusBarColor", 1), 1, "and changes back")

-- Each Tracked Bar in a colour of its own, listed from Blizzard's bars.
local function Tracked(id, order)
    return { GetBaseSpellID = function() return id end, layoutIndex = order }
end
local tracked = { [Tracked(1243, 2)] = true, [Tracked(16870, 1)] = true }
_G.BuffBarCooldownViewer = { itemFramePool = { EnumerateActive = function() return pairs(tracked) end } }
w:Refresh()
local rows = w.eachRows
Equal(S[rows[1].name].text .. "," .. S[rows[2].name].text, "Clearcasting,Power Word: Fortitude", "your Tracked Bars, in Blizzard's order")
Equal(Last(rows[1].swatches[6].icon, "SetAtlas", 1), "classicon-druid", "each bar's Class swatch shows the icon too")
Equal(S[rows[1].chosen].text, "Default", "each uses the colour for all at first")
-- Round its swatch, a row says what it's for.
local function Hover(region, script) if S[region].scripts[script] then S[region].scripts[script](region) end end
Hover(rows[1], "OnEnter")
Equal(S[w.note].text .. " | " .. tostring(Last(rows[1], "EnableMouse")),
    "Clearcasting: click the swatch on the right for a colour for this bar alone. | true",
    "hovering a bar's row, its note")
Hover(rows[1], "OnLeave")
Equal(S[w.eachEmpty].shown, false, "no note while there are bars")
rows[1].swatches[4]:Click()
Equal(ns.BarColours()[16870], "green", "a colour picked for one bar")
Equal(S[rows[1].chosen].text, "Green", "and named")
Equal(S[rows[1].swatches[4]].border[1], 1, "its swatch outlined")
Equal(S[rows[2].chosen].text, "Default", "the other bar unchanged")
rows[1].swatches[4]:Click()
Equal(ns.BarColours()[16870], nil, "clicking it again goes back to the colour for all")
Equal(S[rows[1].chosen].text, "Default", "and says so")
-- Since build 70170 Blizzard shows every rank of a spell on one bar, under
-- one rank's ID: a colour picked at another rank still shows, and changing
-- it leaves the spell one colour, under the bar's own ID.
ns.BarColours()[1244] = "blue" -- Power Word: Fortitude rank 2, picked before the patch
w:Refresh()
Equal(S[rows[2].chosen].text .. " " .. S[rows[2].swatches[3]].border[1], "Blue 1", "a colour saved at rank 2 shows on the rank 1 bar")
ns.BarColours()[1243] = "green" -- and one at rank 1, the older pick
w:Refresh()
Equal(S[rows[2].chosen].text .. " " .. S[rows[2].swatches[3]].border[1], "Blue 1", "with colours at both ranks, the higher rank's")
rows[2].swatches[3]:Click()
Equal(tostring(ns.BarColours()[1244]) .. " " .. tostring(ns.BarColours()[1243]) .. " " .. S[rows[2].chosen].text,
    "nil nil Default", "clicking it again goes back to the colour for all, at every rank")
ns.BarColours()[1244] = "blue"
rows[2].swatches[5]:Click()
Equal(tostring(ns.BarColours()[1244]) .. " " .. tostring(ns.BarColours()[1243]) .. " " .. S[rows[2].chosen].text,
    "nil purple Purple", "another colour goes under the bar's own ID")
ns.SetBarColour(1243, nil)
tracked = {}
w:Refresh()
Equal(S[rows[1]].shown, false, "rows go with the bars")
Equal(S[w.eachEmpty].text:find("Tracked Bars in Blizzard's Cooldown Settings", 1, true) ~= nil, true, "and the list says where to add some")
Equal(S[w.eachFix].shown, false, "with no button: that's done in Blizzard's Cooldown Settings")
ns.loaded.skin = false
w:Refresh()
Equal(S[w.eachEmpty].text .. " " .. S[w.eachFix.label].text, "Reload first, then colour your bars one by one here. Reload",
    "just ticked: reload first, with a button for it")
ns.Set("skin", false)
w:Refresh()
Equal(S[w.eachEmpty].text .. " " .. S[w.eachFix.label].text,
    "Apply this look to the Cooldown Manager and reload to colour your bars one by one. Turn on", "with the look off, a button to turn it on")
w.eachFix:Click()
Equal(tostring(ns.Get("skin")) .. " " .. S[w.eachEmpty].text, "true Reload first, then colour your bars one by one here.",
    "which ticks it, then asks for the reload")
ns.Set("skin", true)
ns.loaded.skin = true
_G.BuffBarCooldownViewer = nil
-- The Personal Resource Display's bars, listed first while it's on.
_G.PersonalResourceDisplayFrame = {}
w:Refresh()
Equal(S[rows[1].name].text .. "," .. S[rows[2].name].text, "Personal health,Personal power", "the personal bars listed first")
rows[2].swatches[5]:Click()
Equal(ns.Get("prdPower"), "purple", "a colour for the personal power bar")
Equal(S[rows[2].chosen].text, "Purple", "and named")
rows[2].swatches[5]:Click()
Equal(ns.Get("prdPower"), "default", "clicking it again goes back to Blizzard's")
-- A druid's cat form energy and bear form rage, under them (a player's idea).
Equal(S[rows[3].name].text .. "," .. S[rows[4].name].text, "Cat form energy,Bear form rage", "a druid's two forms under them")
rows[3].swatches[5]:Click()
Equal(ns.Get("prdEnergyColour") .. " " .. ns.Get("prdPower") .. " " .. S[rows[3].chosen].text, "purple default Purple", "a colour for cat form energy only")
rows[3].swatches[5]:Click()
Equal(ns.Get("prdEnergyColour"), "default", "clicking it again goes back to Personal power's")
do
    local UnitClass0 = _G.UnitClass
    _G.UnitClass = function() return "Warrior", "WARRIOR" end
    w:Refresh()
    Equal(tostring(S[rows[3]].shown), "false", "no other class gets the two rows")
    _G.UnitClass = UnitClass0
    w:Refresh()
end
w.repeatMana:Click()
Equal(ns.Get("prdHideRepeat"), false, "the repeat mana bar can be kept")
w.repeatMana:Click()
w.personal:Click()
Equal(ns.Get("prdSkin") == false and S[w.reload].shown, true, "turning the restyle off asks for a reload")
w.personal:Click()
Equal(S[w.reload].shown, false, "and back on needs none")
_G.PersonalResourceDisplayFrame = nil

-- Joined buttons (for the pill choices): no smeared shadow on a light accent.
local pills = ns.Theme:Segmented(UIParent, { { key = "a", label = "Show" }, { key = "b", label = "Fade" } }, 120, function() end)
pills:SetSelected("a")
Equal(S[pills.buttons[1].label].shadow, 0, "dark text on a light accent has no smeared shadow")
Equal(S[pills.buttons[2].label].shadow, 1, "light text on dark keeps its shadow")

-- General: your bars and moving them.
w:Select("general")
-- No saved-settings section: More from Squirt sits under the tour and Discord,
-- which sit under Updates.
Equal(tostring(w.kept) .. " " .. tostring(Heading("SAVED SETTINGS") ~= nil), "nil false", "no saved-settings text or heading")
Equal(S[Heading("UPDATES")].points[1][3] .. " " .. S[Heading("HELP")].points[1][3] .. " " .. S[Heading("MORE FROM SQUIRT")].points[1][3],
    "-198 -278 -338", "Updates under the minimap button, then Help, then More from Squirt")
-- Stay hidden with an enemy targeted, under Your bars' two ticks.
Equal(tostring(w.oocIgnoreTarget:GetChecked()), "false", "Stay hidden with an enemy targeted starts unticked")
w.oocIgnoreTarget:Click()
Equal(tostring(ns.Get("oocIgnoreTarget")), "true", "ticking it saves the choice")
w.oocIgnoreTarget:Click()
Equal(tostring(ns.Get("oocIgnoreTarget")), "false", "and unticking it turns it off")
-- More from Squirt: EraUI, and a way to open it.
Equal(S[w.moreOpen].shown, false, "EraUI not installed: no Open button")
Equal(S[w.moreLinks[1]].shown and S[w.moreLinks[2]].shown, true, "but CurseForge and GitHub buttons")
w.moreLinks[1]:Click()
local copy = FECMCopyLink
Equal(S[copy].shown and S[copy.title].text, "ERAUI ON CURSEFORGE", "each opens a box in the window's own look")
Equal(copy.input:GetText(), "https://www.curseforge.com/wow/addons/eraui", "with its link to copy")
copy.input:SetText("typed over")
S[copy.input].scripts.OnTextChanged(copy.input)
Equal(copy.input:GetText(), "https://www.curseforge.com/wow/addons/eraui", "which can't be typed over")
Equal(S[copy.note].text:find("On CurseForge, Install opens the CurseForge app.", 1, true) ~= nil, true,
    "CurseForge's box says Install opens the app")
copy.close:Click()
Equal(S[copy].shown, false, "Close closes it")
w.moreLinks[2]:Click()
Equal(S[copy.title].text .. "|" .. copy.input:GetText(), "ERAUI ON GITHUB|https://github.com/squirtwow/EraUI", "GitHub's box")
Equal(S[copy.note].text, "Press Ctrl+C to copy, then paste it into your browser.", "says only how to copy")
copy.close:Click()
_G.C_AddOns = { IsAddOnLoaded = function(name) return name == "EraUI" end }
local eraOpened
SlashCmdList.ERAUI = function() eraOpened = true end
w:Refresh()
Equal(S[w.moreOpen].shown, true, "installed: an Open button")
Equal(S[w.moreLinks[1]].shown, false, "and no links")
w.moreOpen:Click()
Equal(eraOpened and not S[w].shown, true, "which opens EraUI and closes this window")
_G.C_AddOns, SlashCmdList.ERAUI = nil, nil
ns.ShowWindow()
w:Select("general")
Equal(w.useBars:GetChecked(), true, "own bars shown as on")
w.useBars:Click()
Equal(B:Enabled(), false, "Use my bars turns them off")
-- Unlocking lives on the Layout page.
local unlock = w.pages.layout.unlock
w:Select("layout")
unlock:Click()
Equal(S[w.note].text, "Turn your bars on first.", "can't unlock while the bars are off")
w:Select("general")
KeepManager(function() w.useBars:Click() end)
w:Select("layout")
unlock:Click()
Equal(B:IsUnlocked(), true, "unlocked")
Equal(S[unlock.label].text .. " | " .. S[w.pages.layout.status].text, "Lock bars | Unlocked: drag a bar on screen to move it.",
    "button offers to lock, and the page says so")
unlock:Click()
Equal(B:IsUnlocked(), false, "locked again")
unlock:Click()
w:Hide()
Equal(B:IsUnlocked(), false, "closing the window locks them")
ns.ShowWindow()
-- Made smaller (a player's ask, 22 Nov 2026): the - in the title bar swaps the
-- window for a small strip; the bars stay unlocked to move, the strip locks and
-- unlocks them, Open (or /ccm) brings the window back and the strip's X locks them.
;(function()
    local strip = w.small
    w:Select("layout")
    unlock:Click()
    w.smallButton:Click()
    Equal(tostring(S[w].shown) .. " " .. tostring(S[strip].shown) .. " " .. tostring(B:IsUnlocked()) .. " " .. S[strip.lock.label].text,
        "false true true Lock all", "smaller: the window goes, the strip shows, the bars stay unlocked")
    strip.lock:Click()
    local locked = tostring(B:IsUnlocked()) .. " " .. S[strip.lock.label].text
    strip.lock:Click()
    Equal(locked .. " | " .. tostring(B:IsUnlocked()), "false Unlock all | true", "the strip locks and unlocks them")
    strip.open:Click()
    Equal(tostring(S[w].shown) .. " " .. tostring(S[strip].shown) .. " " .. tostring(B:IsUnlocked()), "true false true",
        "Open: the window back, the strip gone, still unlocked")
    w.smallButton:Click()
    ns.ShowWindow()
    Equal(tostring(S[w].shown) .. " " .. tostring(S[strip].shown), "true false", "opened another way: the strip goes too")
    w.smallButton:Click()
    strip.close:Click()
    Equal(tostring(S[strip].shown) .. " " .. tostring(B:IsUnlocked()), "false false", "the strip's X locks them, as closing the window does")
    ns.ShowWindow()
    w:Select("general")
end)()

-- Escape: the game hides every window on its list, in a fight too, and the
-- addon never touches a key binding, before, during or after the fight.
Fire("PLAYER_REGEN_DISABLED")
lockdown = true
Equal(tostring(CloseSpecialWindows()) .. " " .. tostring(S[w].shown), "1 false", "Escape in a fight closes it")
lockdown = false
Fire("PLAYER_REGEN_ENABLED")
ns.ShowWindow()
Equal(tostring(CloseSpecialWindows()) .. " " .. tostring(S[w].shown), "1 false", "and out of one")
Equal(tostring(CloseSpecialWindows()), "nil", "nothing of the addon's open: Escape goes on to the game's menu")
Equal(#bindings .. " " .. EscapeListed("FECMFrame"), "0 1", "no key binding changed, the window listed once however often it opens")

-- Alt+Z hides the interface, running the window's OnHide though it's still
-- shown. Bringing it back (Alt+Z again, or Escape, which brings it back
-- first) runs its OnShow, and the game then closes every window on its
-- list, as it does its own (UIParent.lua OnShow, Game.lua
-- UI.TopLevelParentShown, CloseAllWindows). No key binding is touched.
do
    ns.ShowWindow()
    S[UIParent].shown = false
    S[w].scripts.OnHide(w)
    Equal(tostring(S[w].shown) .. " " .. #bindings, "true 0", "the interface hidden: still open, no key binding changed")
    S[UIParent].shown = true
    S[w].scripts.OnShow(w)
    CloseSpecialWindows() -- the game's CloseAllWindows as the interface comes back
    Equal(tostring(S[w].shown) .. " " .. #bindings, "false 0", "the interface back: the game closes it, no key binding changed")
    Equal(CloseSpecialWindows(), nil, "then Escape goes on to the game's menu")

    -- Closed mid-drag, nothing keeps following the cursor: the window, a
    -- slider or a list's scroll thumb.
    ns.ShowWindow()
    S[w].last.StopMovingOrSizing = nil
    w:Hide()
    Equal(S[w].last.StopMovingOrSizing ~= nil, true, "closing the window stops it moving")
    local slider = ns.Theme:Slider(UIParent, "Size", { 1, 10 }, 1, 200, function() end)
    slider:Set(5)
    S[slider.track].scripts.OnMouseDown(slider.track)
    Equal(S[slider.track].scripts.OnUpdate ~= nil, true, "a slider follows the cursor while held")
    slider.track:Hide()
    Equal(S[slider.track].scripts.OnUpdate, nil, "and stops once hidden")
    local thumb = ns.Theme:Scroll(UIParent, 100).thumb
    S[thumb].shown = true
    S[thumb].scripts.OnMouseDown(thumb)
    Equal(thumb.drag ~= nil, true, "a scroll thumb follows it while held")
    thumb:Hide()
    Equal(thumb.drag, nil, "and stops once hidden")
end

SlashCmdList.FECM("check")
Equal(S[w].shown, true, "anything after /ccm but new just opens the window")
cvarOn = false
w:Select("look")
Equal(S[w.off].shown, true, "warns when Blizzard's Cooldown Manager is off")
Equal(S[w.eachEmpty].text .. " " .. S[w.eachFix.label].text .. " " .. tostring(S[w.eachFix].shown),
    "Blizzard's Cooldown Manager is off. Turn on true", "and the list says so, with its own Turn on")
Equal(S[w.turnOnManager].shown, true, "with a way to turn it on")
Equal(S[w.reload].shown, false, "no reload asked for yet")
lockdown = true
w.turnOnManager:Click()
Equal(tostring(cvarOn) .. " " .. tostring(S[w.reload].shown) .. " " .. S[w.note].text, "false false Finish combat first.",
    "never switched in a fight, so no reload asked for")
lockdown = false
w.eachFix:Click()
Equal(cvarOn, true, "the list's button switches it on too")
-- Blizzard's own code runs at once for the setting, inside the click: a
-- reload finishes it cleanly.
Equal(tostring(S[w.reload].shown) .. " " .. S[w.note].text, "true Blizzard's Cooldown Manager is on. Reload to finish.",
    "and asks for a reload to finish, with the Reload button showing")
cvarOn = false
w:Refresh()
w.turnOnManager:Click()
Equal(cvarOn and S[w.note].text, "Blizzard's Cooldown Manager is on. Reload to finish.", "which switches it on")
Equal(S[w.off].shown or S[w.turnOnManager].shown, false, "and the warning goes")
prdOn = false
w:Refresh()
Equal(S[w.personalOff].shown and S[w.turnOnPersonal].shown, true, "a Personal Resource Display that's off is pointed out too")
lockdown = true
w.turnOnPersonal:Click()
Equal(prdOn == false and S[w.note].text, "Finish combat first.", "never switched in combat")
lockdown = false
w.turnOnPersonal:Click()
Equal(prdOn and S[w.personalOff].shown, false, "switched on, and the note goes")
Equal(tostring(S[w.reload].shown) .. " " .. S[w.note].text, "true Your Personal Resource Display is on. Reload to finish.",
    "a reload asked for too")
reloads = 0
w.reload:Click()
Equal(reloads, 1, "Reload to apply reloads")
Equal(#printed, 0, "no errors")

-- The profile menu ---------------------------------------------------------------------

Environment()
character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
ns = Load({ useBars = true })
B = ns.Bars
SlashCmdList.FECM("")
w = FECMFrame
local profile = w.profileButton
Equal(S[profile.label].text, "|cff8b8d92Profile|r   Zriel (Druid) - Zephras", "the header shows your profile")
Equal(S[w.profilePanel].shown, false, "the menu starts closed")
profile:Click()
Equal(S[w.profilePanel].shown, true, "clicking opens it")
local function MenuRow(name)
    for _, f in ipairs(frames) do
        if f.profile == name and S[f].shown then return f end
    end
end
local own = MenuRow("Zriel (Druid) - Zephras")
Equal(own ~= nil and S[own.users].text, "you", "each profile listed with who uses it")
Equal(S[own.fill].shown, true, "yours highlighted")
local input = w.profileInput
Equal(w.profileActions.delete, nil, "no Delete button to type a name for")
input:SetText("Resto")
w.profileActions.new:Click()
Equal(ns.ProfileName(), "Resto", "New from the menu")
Equal(S[w.note].text, "Made Resto, and switched to it.", "confirmed in the footer")
Equal(S[w.profilePanel].shown, false, "the menu closes once you've switched")
Equal(input:GetText(), "", "the box clears")
profile:Click()
Equal(S[MenuRow("Zriel (Druid) - Zephras").users].text, "unused", "the other profile shows as unused")
MenuRow("Zriel (Druid) - Zephras"):Click()
Equal(ns.ProfileName(), "Zriel (Druid) - Zephras", "clicking a profile switches to it")
Equal(S[w.profilePanel].shown, false, "and closes the menu")

-- Deleting: the x on a row, then a question.
profile:Click()
local confirm = w.confirm
Equal(S[confirm.shade].shown, false, "no question until asked")
MenuRow("Resto").remove:Click()
Equal(S[confirm.shade].shown, true, "x asks first")
Equal(S[confirm.dialog.title].text, 'Delete "Resto"?', "naming the profile")
Equal(S[confirm.dialog.detail].text, "This can't be undone.", "with a warning")
confirm.no:Click()
Equal(S[confirm.shade].shown, false, "Cancel closes the question")
Equal(ns.ProfileNames()[1], "Resto", "and keeps the profile")
MenuRow("Resto").remove:Click()
confirm.yes:Click()
Equal(#ns.ProfileNames(), 1, "Delete removes it")
Equal(S[w.note].text, "Deleted Resto.", "and says so")
Equal(S[w.profilePanel].shown, true, "the menu stays open, showing the shorter list")
ForeverEnhancedCooldownManagerDB.chars["Player-1-0009"] = "Zriel (Druid) - Zephras"
w:Refresh()
MenuRow("Zriel (Druid) - Zephras").remove:Click()
Equal(S[confirm.dialog.detail].text, "You're using it, so you'll move to a new, empty profile of your own. Another character uses it, "
    .. "and gets a new, empty profile of its own at its next login. This can't be undone.",
    "a profile another character uses is asked about too, saying what happens to that character")
confirm.no:Click()
ForeverEnhancedCooldownManagerDB.chars["Player-1-0009"] = nil
w:Refresh()
MenuRow("Zriel (Druid) - Zephras").remove:Click()
Equal(S[confirm.dialog.detail].text:find("new, empty profile", 1, true) ~= nil, true, "deleting your own says where you'll go")
confirm.yes:Click()
Equal(ns.ProfileName(), "Zriel (Druid) - Zephras", "a fresh profile named after you")
Equal(S[w.profilePanel].shown, false, "and the menu closes, as for any switch")
profile:Click()
MenuRow("Zriel (Druid) - Zephras").remove:Click()
w:Hide()
Equal(S[confirm.shade].shown, false, "closing the window drops the question")
ns.ShowWindow()
input:SetText("")
w.profileActions.rename:Click()
Equal(S[w.note].text, "Type a profile name first.", "problems explained in the footer")
w:Select("look")
Equal(S[w.profilePanel].shown, false, "changing page closes the menu")

-- Use on all characters: the profile you're on, for every character and new ones.
local db = ForeverEnhancedCooldownManagerDB
db.profiles["Kess (Rogue) - Zephras"] = { cd = {}, util = {}, buff = {}, debuff = {}, joins = {} }
db.chars["Player-1-0009"] = "Kess (Rogue) - Zephras"
profile:Click()
Equal(S[w.profileEveryone.label].text .. " | " .. S[MenuRow("Kess (Rogue) - Zephras").users].text,
    "Use on all characters | 1 character", "a button to put your profile on every character")
w.profileEveryone:Click()
Equal(S[confirm.dialog.title].text, 'Use "Zriel (Druid) - Zephras" on all characters?', "asked first")
Equal(S[confirm.dialog].height > 112, true, "a long name wraps and the question grows to fit")
confirm.yes:Click()
Equal(db.chars["Player-1-0009"] .. " | " .. S[w.note].text,
    "Zriel (Druid) - Zephras | All your characters use Zriel (Druid) - Zephras now, and new ones will too.", "every character moves to it")
profile:Click()
Equal(S[MenuRow("Zriel (Druid) - Zephras").users].text .. " | " .. S[w.profileEveryone.label].text .. " | "
    .. S[MenuRow("Kess (Rogue) - Zephras").users].text, "all characters | On all characters | unused", "and the menu says so")
w.profileEveryone:Click()
Equal(tostring(S[confirm.shade].shown) .. " " .. S[w.note].text, "false All your characters already use Zriel (Druid) - Zephras.",
    "nothing to ask once it's on them all")
-- A character logging in for the first time starts on it.
character = { guid = "Player-1-0042", name = "Tarn", realm = "Zephras" }
Environment(true)
ns = Load(db)
Equal(ns.ProfileName() .. " | " .. tostring(db.profiles["Tarn (Druid) - Zephras"]), "Zriel (Druid) - Zephras | nil",
    "a new character starts on it, without a profile of its own")
Equal(ns.RenameProfile("Shared") and ns.EveryoneProfile(), "Shared", "renaming it keeps it on everyone")
-- Kept over a reload.
Environment(true)
ns = Load(db)
Equal(tostring(ns.EveryoneProfile()) .. " " .. tostring(ForeverEnhancedCooldownManagerDB.chars["Player-1-0042"]), "Shared Shared",
    "kept over a reload")

-- A character's very first login, before the game knows its name: its own
-- profile waits for the name, and one already made as "Unknown" takes it.
character = { guid = "Player-1-0077", name = "Unknown", realm = "Zephras" }
Environment()
ns = Load({ useBars = true }, true)
Equal(tostring(ns.ProfileName()), "nil", "no profile made before the game knows the name")
character.name = "Dayseeker"
Fire("PLAYER_LOGIN")
Equal(ns.ProfileName(), "Dayseeker (Druid) - Zephras", "made at login, with the name")
local early = ForeverEnhancedCooldownManagerDB
early.profiles["Unknown (Druid) - Zephras"], early.profiles["Dayseeker (Druid) - Zephras"] = early.profiles["Dayseeker (Druid) - Zephras"], nil
early.chars["Player-1-0077"] = "Unknown (Druid) - Zephras"
Environment(true)
ns = Load(early)
Equal(ns.ProfileName() .. " " .. tostring(early.profiles["Unknown (Druid) - Zephras"]), "Dayseeker (Druid) - Zephras nil",
    "one made as Unknown takes the character's name")
-- Still no name at login: a profile anyway. One you named yourself keeps its name.
character = { guid = "Player-1-0078", name = "Unknown", realm = "Zephras" }
Environment()
ns = Load({ useBars = true })
Equal(ns.ProfileName(), "Unknown (Druid) - Zephras", "still no name at login: a profile anyway")
local named = ForeverEnhancedCooldownManagerDB
named.profiles["Resto"], named.profiles["Unknown (Druid) - Zephras"] = named.profiles["Unknown (Druid) - Zephras"], nil
named.chars["Player-1-0078"] = "Resto"
character.name = "Tarn"
Environment(true)
ns = Load(named)
Equal(ns.ProfileName(), "Resto", "a profile you named keeps its name")
-- Forever gives a surname apart from the first name: a new profile's name
-- has it, so two characters of one first name tell apart. Profiles made
-- before keep their names, found by the character's GUID as ever.
do
    local surname = "Gustbellow"
    local function Named() _G.UnitName = function(unit) assert(unit == "player"); return character.name, surname end end
    character = { guid = "Player-1-0005", name = "Zriel", realm = "Zephras" }
    Environment()
    Named()
    ns = Load({ useBars = true })
    local db = ForeverEnhancedCooldownManagerDB
    Equal(ns.ProfileName(), "Zriel Gustbellow (Druid) - Zephras", "a new profile has the surname too")
    surname = "Moonfeather"
    Environment(true)
    Named()
    ns = Load(db)
    Equal(ns.ProfileName(), "Zriel Gustbellow (Druid) - Zephras", "the same character later: its profile by its GUID, its name kept")
    character.guid, surname = "Player-1-0006", SECRETS.string
    Environment(true)
    Named()
    ns = Load(db)
    Equal(ns.ProfileName() .. " " .. #printed, "Zriel (Druid) - Zephras 0", "a surname the game hides: left out, no errors")
end
character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }

-- A profile other characters use, even ones since deleted, can be deleted:
-- they get a profile of their own at their next login.
do
    local function Lists() return { cd = {}, util = {}, buff = {}, debuff = {}, joins = {} } end
    Environment()
    ns = Load({ useBars = true, profiles = { Mine = Lists(), Dead = Lists(), Shared = Lists() },
        chars = { ["Player-1-0001"] = "Mine", ["Player-1-0099"] = "Dead", ["Player-1-0002"] = "Shared", ["Player-1-0003"] = "Shared" } })
    local db = ForeverEnhancedCooldownManagerDB
    local can, name, others = ns.CanDeleteProfile("Dead")
    Equal(tostring(can) .. " " .. name .. " " .. others, "true Dead 1", "a profile a deleted character used can go")
    Equal(select(3, ns.CanDeleteProfile("Mine")), 0, "your own counts no others")
    SlashCmdList.FECM("")
    w = FECMFrame
    w.profileButton:Click()
    MenuRow("Dead").remove:Click()
    Equal(tostring(S[w.confirm.shade].shown) .. " " .. S[w.confirm.dialog.detail].text,
        "true Another character uses it, and gets a new, empty profile of its own at its next login. This can't be undone.",
        "asked first, saying what happens to that character")
    w.confirm.yes:Click()
    Equal(tostring(db.profiles.Dead) .. " " .. tostring(db.chars["Player-1-0099"]) .. " " .. S[w.note].text, "nil nil Deleted Dead.",
        "deleted, and the character let go")
    MenuRow("Shared").remove:Click()
    Equal(S[w.confirm.dialog.detail].text,
        "2 other characters use it, and each gets a new, empty profile of its own at its next login. This can't be undone.",
        "several characters")
    w.confirm.no:Click()
    db.everyone = "Mine"
    MenuRow("Shared").remove:Click()
    Equal(S[w.confirm.dialog.detail].text, "2 other characters use it, and each loads Mine at its next login. This can't be undone.",
        "with a profile for every character, they load that")
    w.confirm.yes:Click()
    Equal(tostring(db.chars["Player-1-0002"]) .. " " .. tostring(db.chars["Player-1-0003"]), "nil nil", "both let go")
    -- Your own, shared: you move to a new one, and the other is let go.
    db.everyone = nil
    db.profiles.Shared = Lists()
    db.chars["Player-1-0002"] = "Mine"
    w:Refresh()
    MenuRow("Mine").remove:Click()
    Equal(S[w.confirm.dialog.detail].text, "You're using it, so you'll move to a new, empty profile of your own. Another character uses it, "
        .. "and gets a new, empty profile of its own at its next login. This can't be undone.", "your own, shared")
    w.confirm.yes:Click()
    Equal(ns.ProfileName() .. " " .. tostring(db.chars["Player-1-0002"]), "Zriel (Druid) - Zephras nil", "you move, it's let go")
    -- That character logs in and gets a profile as a new one would.
    character = { guid = "Player-1-0002", name = "Kess", realm = "Zephras" }
    Environment(true)
    ns = Load(db)
    Equal(ns.ProfileName() .. " " .. #ns.BarData("cd").spells, "Kess (Druid) - Zephras 0", "a profile of its own at its next login, empty")
    lockdown = true
    Equal(select(2, ns.CanDeleteProfile("Shared")), "Profiles can't change in combat.", "never in combat")
    lockdown = false
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }

    -- Names made for you fit the 48 characters a profile name can have, and
    -- are never cut through a letter.
    Environment()
    character = { guid = "Player-1-0001", name = "Abcdefghijkl", realm = "An Extremely Long Realm Name For Testing" }
    ns = Load({ useBars = true })
    local own = ns.ProfileName()
    Equal(own .. " " .. #own, "Abcdefghijkl (Druid) - An Extremely Long Realm N 48", "a long name cut to fit, with no space left at the end")
    local saved = ForeverEnhancedCooldownManagerDB
    character = { guid = "Player-1-0002", name = "Abcdefghijkl", realm = "An Extremely Long Realm Name For Testing" }
    Environment(true)
    ns = Load(saved)
    Equal(ns.ProfileName(), "Abcdefghijkl (Druid) - An Extremely Long Realm 2", "a numbered one fits too")
    Equal((ns.CanDeleteProfile(own)), true, "and it can be deleted")
    Environment()
    character = { guid = "Player-1-0001", name = "Zri\195\169l", realm = "R" .. string.rep("\195\169", 24) }
    ns = Load({ useBars = true })
    own = ns.ProfileName()
    Equal(tostring(#own <= ns.PROFILE_MAX) .. " " .. tostring(utf8.len(own) ~= nil), "true true", "never cut through a letter")
    -- A long name from before names were kept short can still be deleted.
    Environment()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local long = string.rep("x", 60)
    ns = Load({ useBars = true, profiles = { [long] = Lists() }, chars = { ["Player-1-0005"] = long } })
    can, name = ns.CanDeleteProfile(long)
    Equal(tostring(can) .. " " .. tostring(name == long), "true true", "a long old name can be deleted")
    Equal(tostring((ns.DeleteProfile(long))) .. " " .. tostring(ForeverEnhancedCooldownManagerDB.profiles[long]), "true nil", "and is")
    Equal(select(2, ns.CanDeleteProfile("  ")), "Type a profile name first.", "typed names are still checked")

    -- Many profiles: the list scrolls, and the name box and buttons stay
    -- under it, in reach.
    Environment()
    local profiles = {}
    for i = 1, 30 do profiles[("Profile %02d"):format(i)] = Lists() end
    ns = Load({ useBars = true, profiles = profiles, notesSeen = "dev" }) -- no What's new
    SlashCmdList.FECM("")
    w = FECMFrame
    w.profileButton:Click()
    local list = w.profileList
    local shown, inList = 0, 0
    for _, f in ipairs(frames) do
        if f.profile and S[f].shown then
            shown = shown + 1
            if S[f].parent == list.content then inList = inList + 1 end
        end
    end
    Equal(shown .. " " .. inList .. " " .. S[list.content].height, "31 31 682", "every profile listed, in a list that scrolls")
    local bottom = S[list].points[2]
    Equal(bottom[1] .. " " .. bottom[3] .. " " .. bottom[4] .. " " .. bottom[5], "BOTTOMRIGHT TOPLEFT 282 -138",
        "pinned by two corners, five rows tall (since Positions, Bar options and Other settings per profile took a row each)")
    Equal(S[w.profileInput].points[1][3], -142, "the name box right under those five")
    Equal(tostring(S[w.profilePanel].height <= 420) .. " " .. tostring(Last(w.profilePanel, "SetClampedToScreen")), "true true",
        "the menu stays short and on screen")
    for _, timer in ipairs(timers) do timer() end
    Equal(S[list].points[2][5], -138, "pinned again a moment after opening")
    -- A short list is as tall as its profiles.
    Environment()
    ns = Load({ useBars = true })
    SlashCmdList.FECM("")
    w = FECMFrame
    w.profileButton:Click()
    Equal(S[w.profileList].points[2][5] .. " " .. S[w.profileInput].points[1][3], "-50 -54", "one profile: a one-row list, the box right under it")
end

-- A profile shared across classes -------------------------------------------------------------
-- Another class's spells stay in the profile but don't show; your own class's
-- spells you haven't learned yet show greyed, in their own icon.
Environment()
ns = Load({ useBars = true })
B = ns.Bars
B:Assign("Moonfire", "cd")
local shared = ns.BarData("cd").spells
table.insert(shared, 1, "Garrote") -- a rogue's, from the same profile
table.insert(shared, "Rake") -- a druid spell not learned yet
B:Changed()
Equal(table.concat((B:Mine("cd")), ",") .. " | " .. B:Get("cd").count, "Moonfire,Rake | 1",
    "only your class's spells are yours, and only learned ones go on the bar on screen")
-- A talent your spec has no point in (terninn: Preparation in his other
-- spec) leaves the cooldown bars and stays in the profile; taken, it's back.
do
local talentsWere = ns.TalentSpells
ns.TalentSpells = function() return { Moonfire = false } end
ns.Spells:Stale()
B:Changed()
Equal(table.concat((B:Mine("cd")), ",") .. " | " .. B:Get("cd").count .. " | " .. table.concat(shared, ","),
    "Rake | 0 | Garrote,Moonfire,Rake", "a talent your spec has no point in leaves the bar, kept in the profile")
Equal(tostring(ns.Spells:ForMe("Moonfire", "cd", { 8921 })), "true", "about to be added, it still goes on")
ns.TalentSpells = function() return { Moonfire = true } end
ns.Spells:Stale()
B:Changed()
Equal(table.concat((B:Mine("cd")), ",") .. " | " .. B:Get("cd").count, "Moonfire,Rake | 1", "taken, it's back")
-- Only with talent and Hide with talent (Zero's idea, 21 Dec 2026): an
-- entry shown only while a talent is taken, or left off while it is; still
-- in the page's tray then, so its panel opens; a name not a talent refused.
ns.TalentSpells = function() return { Moonfire = true, ["Improved Succubus"] = true } end
ns.Spells:Stale()
local ruleOk, ruleSaid = B:SetTalentRule("cd", "Rake", "improved succubus")
Equal(tostring(ruleOk) .. " " .. tostring(ruleSaid) .. " | " .. tostring(ns.TalentRules("cd").Rake) .. " | "
    .. table.concat((B:Mine("cd")), ","), "true Improved Succubus | +Improved Succubus | Moonfire,Rake",
    "Only with a talent you have: shown, kept as the talent spells it")
B:SetTalentWay("cd", "Rake", "hide")
Equal(table.concat((B:Mine("cd")), ",") .. " | " .. table.concat((B:Mine("cd", true)), ",") .. " | "
    .. tostring(ns.Spells:TalentAway("Rake", "cd")) .. " " .. select(2, B:TalentRule("cd", "Rake")),
    "Moonfire | Moonfire,Rake | true hide", "Hide with it: left off the bar, still in the page's tray")
ns.TalentSpells = function() return { Moonfire = true, ["Improved Succubus"] = false } end
ns.Spells:Stale()
Equal(table.concat((B:Mine("cd")), ","), "Moonfire,Rake", "Hide with a talent you haven't got: shown")
ruleOk, ruleSaid = B:SetTalentRule("cd", "Rake", "Nope")
Equal(tostring(ruleOk) .. " " .. ruleSaid, "false None of your talents is called Nope.", "a name not one of your talents: refused")
B:SetTalentRule("cd", "Rake", "")
Equal(tostring(ns.TalentRules("cd").Rake) .. " " .. tostring(ns.ProfileLists().talentRule), "nil nil", "emptied: cleared")
ns.TalentSpells = talentsWere
ns.Spells:Stale()
B:Changed()
end
SlashCmdList.FECM("")
w = FECMFrame
w:Select("cd")
page = w.pages.bar
Equal(page.icons[1].name .. " " .. page.icons[1].index .. " " .. page.icons[2].name .. " " .. page.icons[2].index
    .. " " .. tostring(page.icons[3] == nil or not S[page.icons[3]].shown), "Moonfire 2 Rake 3 true",
    "the tray shows yours, each knowing its place in the list")
Equal(S[page.icons[2].texture].texture .. " " .. tostring(S[page.icons[2].texture].desaturated), "1 true",
    "a spell you haven't learned: its own icon, greyed, not a question mark")
local nav = w.nav.cd
Equal(S[nav.count].text .. " " .. tostring(S[nav.icons[2]].texture) .. " " .. tostring(S[nav.icons[2]].desaturated)
    .. " " .. tostring(S[nav.icons[3]].shown), "2 1 true false", "the bar list on the left shows the same: yours only, no question marks")
Equal(S[page.count].text, "2 icons, drag to reorder", "counted as yours")
S[page.icons[2]].scripts.OnDragStart(page.icons[2])
S[page.icons[1]].mouseOver = true
S[page.icons[2]].scripts.OnDragStop(page.icons[2])
S[page.icons[1]].mouseOver = nil
Equal(table.concat(ns.BarData("cd").spells, ","), "Garrote,Rake,Moonfire", "dragged in the tray, the rogue's spell stays put")
w:Select("layout")
local tiles = w.pages.layout.rows.cd.tiles
Equal(tiles[1].name .. " " .. tostring(S[tiles[1].texture].desaturated) .. " " .. tiles[2].name,
    "Rake true Moonfire", "the Layout page draws yours, the unlearned one greyed")
B:Clear("cd")
Equal(table.concat(ns.BarData("cd").spells, ","), "Garrote", "Clear takes yours off and leaves the rogue's")
-- /fecm reset asks just as the Layout page's Reset button does; Cancel changes nothing.
w:Hide()
w:Select("cd")
SlashCmdList.FECM(" Reset ")
Equal(tostring(S[w].shown) .. " " .. w.selected .. " " .. tostring(S[w.confirm.shade].shown), "true layout true",
    "/fecm reset opens the Layout page and asks first")
Equal(S[w.confirm.dialog.title].text, "Reset your layout?", "the same question as the Reset button")
w.confirm.no:Click()
Equal(S[w.confirm.shade].shown, false, "Cancel closes it, nothing reset")
-- The Buffs bar's slots are for your own buffs.
B:SetAura("buff", "Evasion", true)
B:SetAura("buff", "Sprint", true)
ns.BUFF_SLOTS = 2
Equal(tostring(B:SetAura("buff", "Thorns", true)) .. " " .. tostring(B:SetAura("buff", "Mark of the Wild", true))
    .. " " .. tostring(B:SetAura("buff", "Clearcasting", true)), "true true false", "a rogue's buffs don't use up your slots")
ns.BUFF_SLOTS = 16
-- Added by name, another class's spell would stay off your bars too, so it's
-- turned away, saying why (it used to go on hidden, with nothing left in the
-- window to take it off); a buff added by name goes on, since it can land on
-- you whoever casts it. A debuff has to be yours.
do
    local said = {}
    for _, add in ipairs({ { "util", "Sinister Strike" }, { "buff", "Blessing of Might" }, { "debuff", "Garrote" } }) do
        local ok, message = B:Add(add[1], add[2])
        said[#said + 1] = tostring(ok) .. " " .. message
    end
    Equal(table.concat(said, " | "), "false Sinister Strike can't show on the Utility bar for you. | true Added Blessing of Might"
        .. " to Buffs. | false Garrote can't show on the Debuffs bar for you.", "a rogue's spell or debuff turned away; a paladin's buff added")
end
Equal(#(B:Mine("util")) .. " " .. B:Get("util").count .. " | " .. tostring(ns.Spells:ForMe("Blessing of Might", "buff"))
    .. " " .. tostring(ns.Spells:ForMe("Garrote", "debuff")) .. " " .. B:Get("debuff").count, "0 0 | true false 0",
    "a rogue's spell or debuff added by name isn't yours; a paladin's buff is")
-- Racials: yours from your spellbook; another race's (an orc's Blood Fury in a
-- shared profile) stays off your bars. Items are everyone's; a spell no class
-- or race owns that isn't in your spellbook (another character's profession)
-- isn't yours.
Equal(tostring(ns.Spells:ForMe("Walk on Air", "cd")) .. " " .. tostring(ns.Spells:ForMe("Blood Fury", "cd"))
    .. " " .. tostring(ns.Spells:ForMe("Will of the Forsaken", "util")) .. " " .. tostring(ns.Spells:ForMe("Blood Fury", "buff"))
    .. " " .. tostring(ns.Spells:ForMe("item:118", "cd")) .. " " .. tostring(ns.Spells:ForMe("slot:14", "util"))
    .. " " .. tostring(ns.Spells:ForMe("family:mana", "cd")) .. " " .. tostring(ns.Spells:ForMe("Attack", "cd"))
    .. " " .. tostring(ns.Spells:ForMe("First Aid", "cd")), "true false false false true true true true false",
    "your racial is yours, another race's isn't, on any bar; items and your general spells are; another's profession isn't")
Equal(select(2, B:Add("cd", "Blood Fury")), "Blood Fury can't show on the Cooldowns bar for you.", "an orc's racial added: turned away")
Equal(table.concat(B:Mine("cd"), ","):find("Blood Fury", 1, true), nil, "an orc's racial in the profile doesn't show on your bar")

-- A profile shared across races ------------------------------------------------------------
-- The user's tauren hunter shares a profile with an undead warlock, whose
-- Underwater Breathing (a passive racial, so added by its ID), Cannibalize and
-- Will of the Forsaken sit next to the hunter's Serpent Sting. Each shows only
-- on the character whose race has it, and stays in the profile for the other.
do
local function Undead(book) -- the warlock's spellbook: its racials and Shoot
    table.insert(book[1].items, { name = "Cannibalize", subName = "Racial", spellID = 20577, iconID = 2 })
    table.insert(book[1].items, { name = "Will of the Forsaken", subName = "Racial", spellID = 7744, iconID = 3 })
    table.insert(book[1].items, { name = "Underwater Breathing", subName = "Racial Passive", spellID = 5227, isPassive = true })
    table.insert(book[1].items, { name = "Shoot", spellID = 5019, iconID = 4 })
end
-- Spells the game says you and your pet know, by ID; nil: the game can't say.
local known, petKnown
local function KnownSpells(ids, pets)
    known, petKnown = ids, pets or {}
    if not ids then
        C_SpellBook.IsSpellKnown = nil
        return
    end
    Enum.SpellBookSpellBank.Pet = 1
    C_SpellBook.IsSpellKnown = function(id, bank)
        assert(bank == 0 or bank == 1, "the player's or the pet's spells")
        if bank == 1 then return petKnown[id] == true end
        return known[id] == true
    end
end
local function Racials(race, class)
    _G.UnitRace = function() return race == 5 and "Undead" or "Tauren", race == 5 and "Scourge" or "Tauren", race end
    _G.UnitClass = function() return class, class end
end
local shared = { joins = { buff = {}, debuff = {} }, debuff = {}, buff = {},
    cd = { "Hunter's Mark", "Underwater Breathing", "Serpent Sting", "Cannibalize", "Will of the Forsaken", "Shoot" },
    util = { "Revive Pet" } }
local savedRaces = { useBars = true, notesSeen = "dev", profiles = { Shared = shared }, everyone = "Shared",
    custom = { ["Underwater Breathing"] = { 5227 } } }
-- The warlock first: its active racials are its own. Its passive one, added
-- by ID before passives were turned away, has nothing to track, so it shows
-- for no one, the warlock included, and stays in the profile.
Environment()
Racials(5, "WARLOCK")
Undead(book)
KnownSpells({ [5227] = true, [20577] = true, [7744] = true, [5019] = true })
ns = Load(savedRaces)
B = ns.Bars
Equal(table.concat((B:Mine("cd")), ","), "Cannibalize,Will of the Forsaken,Shoot",
    "the undead warlock's own active racials and Shoot; not its passive Underwater Breathing, nor the hunter's spells")
local onScreen = {}
for i = 1, B:Get("cd").count do onScreen[i] = B:Get("cd").icons[i].name end
Equal(table.concat(onScreen, ","), "Cannibalize,Will of the Forsaken,Shoot", "the three on its bar on screen")
Equal(tostring(ForeverEnhancedCooldownManagerDB.custom["Underwater Breathing"][1]) .. " " .. ns.BarData("cd").spells[2],
    "5227 Underwater Breathing", "the passive stays in the profile, in its place")
-- Now the tauren hunter on the same profile.
Environment()
Racials(6, "HUNTER")
KnownSpells({})
ns = Load(savedRaces)
B = ns.Bars
Equal(table.concat((B:Mine("cd")), ","), "Hunter's Mark,Serpent Sting",
    "the hunter's own spells only: no Underwater Breathing next to Serpent Sting, no Cannibalize or Will of the Forsaken")
Equal(B:Get("cd").count .. " " .. #(B:Mine("util")), "0 1", "nothing of the warlock's on the hunter's bar on screen")
Equal(table.concat(ns.BarData("cd").spells, ","), "Hunter's Mark,Underwater Breathing,Serpent Sting,Cannibalize,Will of the Forsaken,Shoot",
    "the warlock's spells stay in the profile, in their places")
Equal(ForeverEnhancedCooldownManagerDB.custom["Underwater Breathing"][1], 5227, "and its added racial stays remembered")
SlashCmdList.FECM("")
w = FECMFrame
w:Select("cd")
page = w.pages.bar
Equal(page.icons[1].name .. " " .. page.icons[2].name .. " " .. tostring(page.icons[3] == nil or not S[page.icons[3]].shown)
    .. " " .. S[w.nav.cd.count].text, "Hunter's Mark Serpent Sting true 2", "the bar's page and the list on the left show the hunter's two")
w:Select("layout")
local rowTiles = w.pages.layout.rows.cd.tiles
Equal(rowTiles[1].name .. " " .. rowTiles[2].name .. " " .. tostring(rowTiles[3].name), "Hunter's Mark Serpent Sting nil",
    "the Layout page's Cooldowns row too")
-- Swapping the hunter's two on the bar's page keeps the warlock's in their places.
Equal((B:Swap("cd", 1, 3)), true, "the hunter swaps Hunter's Mark and Serpent Sting")
Equal(table.concat(ns.BarData("cd").spells, ","), "Serpent Sting,Underwater Breathing,Hunter's Mark,Cannibalize,Will of the Forsaken,Shoot",
    "the warlock's racial keeps its place between them")
-- Moving a hidden racial to another bar isn't offered: it can't show there for the hunter.
local moved, why = B:Transfer("cd", "util", "Cannibalize")
Equal(tostring(moved) .. " " .. tostring(why), "false Cannibalize can't show on the Utility bar for you.", "another race's racial can't be moved for you")
local traded, tradeWhy = B:CanTrade("util", "Revive Pet", "cd", "Underwater Breathing")
Equal(tostring(traded) .. " " .. tostring(tradeWhy), "false Underwater Breathing is passive, so there's nothing to track.",
    "nor is a passive swapped onto another bar, which says why")
-- Another race's racial on the Buffs bar takes none of the hunter's slots.
table.insert(ns.BarData("buff").spells, "Will of the Forsaken")
B:Changed()
Equal(B:SlotsUsed("buff") .. " " .. B:Get("buff").count, "0 0", "another race's racial on the Buffs bar takes none of the hunter's slots")
-- The tauren's own racial is the hunter's, learned or not and at any rank.
Equal(tostring(ns.Spells:ForMe("War Stomp", "cd")) .. " " .. tostring(ns.Spells:ForMe("War Stomp@1", "cd")), "true true",
    "the tauren's own War Stomp is the hunter's")
-- Class spells only some races get: an undead priest's Touch of Weakness is
-- an undead priest's, not a troll priest's (whose Hex of Weakness it is), nor
-- an undead hunter's.
Racials(5, "PRIEST")
Equal(tostring(ns.Spells:ForMe("Touch of Weakness", "debuff")) .. " " .. tostring(ns.Spells:ForMe("Hex of Weakness", "debuff")),
    "true false", "an undead priest has Touch of Weakness, not a troll's Hex of Weakness")
Racials(5, "HUNTER")
Equal(tostring(ns.Spells:ForMe("Touch of Weakness", "debuff")) .. " " .. tostring(ns.Spells:ForMe("Cannibalize", "cd")),
    "false true", "an undead hunter has the undead racial, not the priest spell")
-- While the game won't say your race, another race's racial still stays off.
_G.UnitRace = function() return SECRETS.string, SECRETS.string, SECRETS.number end
Equal(tostring(ns.Spells:ForMe("Cannibalize", "cd")) .. " " .. tostring(ns.Spells:ForMe("Underwater Breathing", "cd")),
    "false false", "a hidden race keeps another race's racials off (the game says the hunter doesn't know them)")
Racials(6, "HUNTER")
-- A spell added by name or ID that no class or race owns (another
-- character's profession): yours once you know it, and while the game can't say.
ForeverEnhancedCooldownManagerDB.custom["Find Herbs"] = { 2383 }
table.insert(ns.BarData("util").spells, "Find Herbs")
B:Changed()
Equal(tostring(ns.Spells:ForMe("Find Herbs", "util")) .. " " .. #(B:Mine("util")) .. " " .. B:Get("util").count,
    "false 1 0", "the herbalist's Find Herbs isn't the hunter's")
known[2383] = true
B:Changed()
Equal(tostring(ns.Spells:ForMe("Find Herbs", "util")) .. " " .. B:Get("util").count, "true 1", "once the hunter learns it, it shows")
KnownSpells(nil)
B:Changed()
Equal(tostring(ns.Spells:ForMe("Find Herbs", "util")), "true", "while the game can't say, it shows, as before")
KnownSpells({})
-- Not in your spellbook and not added: another character's profession isn't yours.
table.insert(ns.BarData("util").spells, "Smelting")
Equal(tostring(ns.Spells:ForMe("Smelting", "util")) .. " " .. table.concat((B:Mine("util")), ","), "false Revive Pet",
    "the miner's Smelting stays in the profile, off the hunter's rows")
-- A pet's spell added by ID counts while your pet knows it.
ForeverEnhancedCooldownManagerDB.custom.Screech = { 24423 }
table.insert(ns.BarData("util").spells, "Screech")
B:Changed()
Equal(tostring(ns.Spells:ForMe("Screech", "util")), "false", "no pet with Screech: not shown")
KnownSpells({}, { [24423] = true })
B:Changed()
Equal(tostring(ns.Spells:ForMe("Screech", "util")), "true", "your pet knows it: it shows")
-- The Cooldowns page's list leaves off what's hidden for the hunter, as the
-- bar does: the warlock's Underwater Breathing isn't listed (ticked, though
-- not on the hunter's bar) or offered when searching. The pet's Screech,
-- added and known, is; Find Herbs, added and not known, isn't.
w:Select("util")
w:Select("cd")
Equal(tostring((Row("Underwater Breathing"))) .. " " .. tostring((Row("Find Herbs"))) .. " " .. tostring(Row("Screech") ~= nil)
    .. " " .. tostring(Row("Moonfire") ~= nil), "nil nil true true",
    "the hunter's Cooldowns list leaves off the warlock's racial and the herbalist's spell, as the bar does")
Search("underwater")
Equal(tostring((Row("Underwater Breathing"))) .. " " .. tostring((Other("Underwater Breathing"))), "nil nil",
    "searching neither lists it nor offers it to add again")
Search("")
-- On the Buffs bar too: the undead's added Underwater Breathing is always on,
-- with no buff of its own, so it takes no slot and leaves no greyed spot. A
-- gnome priest's Contingency Plan added by name stays: a gnome priest can
-- cast it on the hunter.
B:SetOption("buff", "showMissing", true)
ForeverEnhancedCooldownManagerDB.custom["Contingency Plan"] = { 1277462 }
table.insert(ns.BarData("buff").spells, "Underwater Breathing")
table.insert(ns.BarData("buff").spells, "Contingency Plan")
B:Changed()
Equal(tostring(ns.Spells:ForMe("Underwater Breathing", "buff")) .. " " .. tostring(ns.Spells:ForMe("Contingency Plan", "buff"))
    .. " " .. table.concat((B:Mine("buff")), ",") .. " " .. B:SlotsUsed("buff") .. " " .. B:Get("buff").count,
    "false true Contingency Plan 1 1",
    "an added always-on passive stays off the hunter's Buffs bar; a race-only buff another player casts on you stays")
w:Select("buff")
Equal(tostring((Row("Underwater Breathing"))) .. " " .. tostring(Row("Contingency Plan") ~= nil), "nil true",
    "and off the Buffs page's list")
-- On the Debuffs bar, a debuff added by ID that no class or race owns (a
-- talent's or item's effect, like an item's Armor Shatter) stays, as it
-- always did: the game never says you know it. A cooldown bar still asks.
ForeverEnhancedCooldownManagerDB.custom["Armor Shatter"] = { 16928 }
table.insert(ns.BarData("debuff").spells, "Armor Shatter")
B:SetOption("debuff", "showMissing", true)
B:Changed()
Equal(tostring(ns.Spells:ForMe("Armor Shatter", "debuff")) .. " " .. table.concat((B:Mine("debuff")), ",")
    .. " " .. B:Get("debuff").count .. " " .. tostring(ns.Spells:ForMe("Armor Shatter", "cd")),
    "true Armor Shatter 1 false",
    "an effect debuff added by ID shows on the Debuffs bar, though the game never says you know it")
w:Select("debuff")
Equal(Row("Armor Shatter") ~= nil, true, "and is listed on the Debuffs page")
-- Back on the undead warlock: its active racial is on its Buffs bar; its
-- passive one isn't, even there, and isn't listed on its own pages.
Racials(5, "WARLOCK")
B:Changed()
Equal(tostring(ns.Spells:ForMe("Underwater Breathing", "buff")) .. " " .. table.concat((B:Mine("buff")), ","),
    "false Will of the Forsaken,Contingency Plan", "the undead's active racial is on its Buffs bar, its passive one isn't")
w:Select("cd")
Equal(tostring((Row("Underwater Breathing"))) .. " " .. tostring(Row("Moonfire") ~= nil), "nil true",
    "nor is its passive listed on its own Cooldowns page")
Racials(6, "HUNTER")
w:Hide()
end

-- Passives: nothing to track ------------------------------------------------------------------
-- A passive has nothing to track on the Cooldowns or Utility bar, and on the
-- Buffs or Debuffs bar only by an aura of its own that comes and goes
-- (Plainsrunning's speed buff, a talent's proc). Which spells are passive
-- comes from the game data (ns.PASSIVES), else from the game. One is turned
-- away however it comes (dragged from the spellbook onto a bar's page or a
-- Layout row, typed, searched for, swapped or moved), and one already saved
-- shows for no one but stays in the profile.
do
local data = {}
assert(loadfile("Ranks.lua"))("ForeverEnhancedCooldownManager", data)
local function Holds(list, value)
    for _, item in ipairs(list or {}) do if item == value then return true end end
    return false
end
local function IDs(list) return list and table.concat(list, ",") or "none" end
-- From the game data: a name shared with an active spell lists only its
-- passive IDs (Frostbite's talent, not its freeze); a passive's buff
-- of its own has its name and icon (Plainsrunning's, a talent's proc, not an
-- NPC's Regeneration) and isn't hidden (not Hack and Slash's or Thick
-- Hide's, which share their talent's name and icon). Dual Wield
-- Specialization gives none either. The mage's Regeneration, a rune spell,
-- is in no table now (Forever has no runes; it comes back for the checks
-- below).
Equal(IDs(data.PASSIVES.Regeneration) .. " " .. IDs(data.RANKS.Regeneration) .. " " .. IDs(data.PASSIVE_BUFFS[20555])
    .. " " .. IDs(data.PASSIVES.Endurance) .. " " .. IDs(data.PASSIVE_BUFFS[20550]) .. " " .. IDs(data.PASSIVES.Frostbite)
    .. " " .. IDs(data.RANKS.Frostbite), "20555 none none 13742,20550 none 11071 11071,12494",
    "the troll's Regeneration and the tauren's Endurance are passive with no buff; Frostbite's freeze is active")
Equal(IDs(data.PASSIVES.Plainsrunning) .. " " .. IDs(data.PASSIVE_BUFFS[1259918]) .. " " .. IDs(data.PASSIVE_BUFFS[12319])
    .. " " .. IDs(data.PASSIVE_BUFFS[16487]) .. " " .. IDs(data.PASSIVE_BUFFS[13715]) .. " " .. IDs(data.PASSIVE_BUFFS[23584])
    .. " " .. IDs(data.PASSIVE_BUFFS[13960]) .. " " .. IDs(data.PASSIVE_BUFFS[16929]),
    "1259918 1299038 12966,16257,17687 16488,437713 none none none none",
    "Plainsrunning's speed buff, Flurry's and Blood Craze's buffs; hidden auras aren't buffs")
Equal(IDs(data.PASSIVE_DEBUFFS[11180]) .. " " .. IDs(data.PASSIVE_BUFFS[11180]) .. " " .. IDs(data.PASSIVE_DEBUFFS[1259918])
    .. " " .. tostring(data.PASSIVES["Shadow Vulnerability"]), "12579 none none nil",
    "Winter's Chill gives a debuff, Plainsrunning none; Shadow Vulnerability isn't a passive")
-- A passive with a cooldown isn't listed (Reincarnation, an hour, nor the
-- resurrection it gives, 21169, which holds that cooldown): its cooldown is
-- worth tracking (the user's call). A talent's other effects stay
-- active (Master of Elements' mana, Frostbite's freeze). One that's simply
-- always on gives no aura of its own, though an NPC's or a potion's aura has
-- its name and icon (Parry, a pet's Fire Resistance). One whose description
-- names its aura gives it, whatever its icon (Inspiration's armor buff,
-- Spirit of Redemption, Vindication's debuff).
Equal(IDs(data.PASSIVES.Reincarnation) .. " " .. IDs(data.RANKS.Reincarnation) .. " " .. IDs(data.PASSIVE_BUFFS[20608])
    .. " " .. IDs(data.PASSIVE_DEBUFFS[20608]) .. " " .. IDs(data.PASSIVE_BUFFS[21169]) .. " " .. IDs(data.PASSIVE_DEBUFFS[21169])
    .. " " .. IDs(data.PASSIVE_BUFFS[3127]) .. " " .. IDs(data.PASSIVE_BUFFS[18848])
    .. " " .. IDs(data.PASSIVE_BUFFS[23992]) .. " " .. IDs(data.PASSIVE_BUFFS[24488]),
    "none 20608,21169 none none none none none none none none",
    "Reincarnation and its resurrection aren't listed; Parry and a pet's resistances give no buff")
Equal(IDs(data.PASSIVES["Master of Elements"]) .. " " .. IDs(data.PASSIVES.Frostbite) .. " " .. IDs(data.PASSIVES["Eye for an Eye"])
    .. " " .. IDs(data.PASSIVES["Magic Absorption"]), "29074 11071 9799 29441",
    "only a passive's own resurrection goes with it: a talent's other effects stay active")
Equal(IDs(data.PASSIVE_BUFFS[14892]) .. " " .. IDs(data.PASSIVE_BUFFS[20711]) .. " " .. IDs(data.PASSIVE_DEBUFFS[9452]),
    "14893 27827 67,440667", "the auras a passive's description names, whatever their icon")
-- Build 70170 renamed the warlock's Soul Harvesting to Soul Harvest, its
-- buff's name, so the buff its description names is now its own, and added
-- the druid's Shifting Power, a Cat Form spell with a cooldown.
Equal(IDs(data.PASSIVES["Soul Harvest"]) .. " " .. IDs(data.PASSIVE_BUFFS[437032]) .. " " .. tostring(data.RANKS["Soul Harvesting"])
    .. " " .. tostring(data.SPELL_CLASSES["Shifting Power"]) .. " " .. IDs(data.RANKS["Shifting Power"])
    .. " " .. IDs(data.PASSIVES["Shifting Power"]), "437032 1242853 nil DRUID 1322605 none",
    "Soul Harvest gives its mana buff; Shifting Power is a druid's active spell")
-- The game marks a totem's buff passive (and a battle standard's, a
-- campfire's), though it comes and goes on everyone near: each is its own
-- buff. Not a hidden one (Honor Among Thieves' party aura).
Equal(IDs(data.PASSIVE_BUFFS[8076]) .. " " .. IDs(data.PASSIVE_BUFFS[25362]) .. " " .. IDs(data.PASSIVE_BUFFS[5677])
    .. " " .. IDs(data.PASSIVE_BUFFS[8836]) .. " " .. IDs(data.PASSIVE_BUFFS[1283391]) .. " " .. IDs(data.PASSIVE_DEBUFFS[8076])
    .. " " .. IDs(data.PASSIVE_BUFFS[432264]), "8076 25362 5677 8836 1283391 none none",
    "totem buffs, and a campfire's, are their own buffs; a hidden aura isn't")
-- The game's names: every spell in the data and the auras its passives give,
-- the class procs, and spells the data doesn't cover (an effect, two active
-- racials it has no IDs for, and made-up spells from a later build), and
-- the totem buffs.
local named = { [16928] = "Armor Shatter", [1229504] = "Faction Banner", [1260270] = "Rapid Regeneration",
    [16870] = "Clearcasting", [12536] = "Clearcasting", [16246] = "Clearcasting", [17941] = "Shadow Trance",
    [14143] = "Remorseless", [6150] = "Quick Shots", [1326168] = "Dark Inspiration", [1400001] = "Moonlit Path", [1400002] = "Starlit Path",
    [1400003] = "Sunlit Path", [1400004] = "Dawnlit Path", [8076] = "Strength of Earth", [25362] = "Strength of Earth",
    [8836] = "Grace of Air", [5677] = "Mana Spring", [401417] = "Regeneration",
    [1293816] = "Shadow", [426311] = "Flame" }
for _, list in ipairs({ data.RANKS, data.PASSIVES }) do
    for name, ids in pairs(list) do
        for _, id in ipairs(ids) do named[id] = named[id] or name end
    end
end
for _, links in ipairs({ data.PASSIVE_BUFFS, data.PASSIVE_DEBUFFS }) do
    for id, auras in pairs(links) do
        for _, aura in ipairs(auras) do named[aura] = named[aura] or named[id] end
    end
end
-- What's on the cursor, what the game is asked about passives and what it
-- says (true, false, a hidden answer, or "error").
local cursor, asks, says
local function Start(race, class, saved, general)
    Environment()
    if general then book[1].items = general end
    _G.UnitRace = function() return "Race", "Race", race end
    _G.UnitClass = function() return class, class end
    _G.C_Spell.GetSpellName = function(id) return named[id] end
    _G.GetCursorInfo = function() if cursor then return cursor[1], cursor[2], cursor[3], cursor[4] end end
    _G.ClearCursor = function() cursor = nil end
    asks, says = {}, {}
    _G.C_Spell.IsSpellPassive = function(id)
        asks[#asks + 1] = id
        if says[id] == "error" then error("no such spell") end
        return says[id]
    end
    ns = Load(saved or { useBars = true, notesSeen = "dev" })
    B = ns.Bars
    SlashCmdList.FECM("")
    w = FECMFrame
    page = w.pages.bar
end
local function Drop(target)
    S[target].scripts.OnReceiveDrag(target)
    return S[w.note].text
end
local function List(key) return table.concat(ns.BarData(key).spells, ",") end
-- Holds a Layout page tile over a row (and an icon in it), then lets go: the
-- footer while held, then after.
local function Held(tile, row, onto)
    local lp = w.pages.layout
    S[tile].scripts.OnDragStart(tile)
    S[row].mouseOver = true
    if onto then S[onto].mouseOver = true end
    S[lp.ghost].scripts.OnUpdate(lp.ghost)
    local seen = S[w.note].text
    S[tile].scripts.OnDragStop(tile)
    S[row].mouseOver = nil
    if onto then S[onto].mouseOver = nil end
    return seen .. " | " .. S[w.note].text
end

-- A tauren hunter: its Endurance is always on, its Plainsrunning gives a speed buff.
Start(6, "HUNTER")
-- Paladin auras, hunter aspects, stances, forms and Shadowmeld aren't
-- passive: kept or added, they stay as they were.
local held = {}
for _, name in ipairs({ "Devotion Aura", "Retribution Aura", "Aspect of the Hawk", "Aspect of the Cheetah", "Battle Stance",
    "Defensive Stance", "Bear Form", "Cat Form", "Travel Form", "Shadowform", "Shadowmeld", "Stealth", "Ghost Wolf" }) do
    if data.PASSIVES[name] or not data.RANKS[name] or ns.Spells:PassiveNote(name, "cd") or ns.Spells:AddNote(name, "buff") then
        held[#held + 1] = name
    end
end
Equal(table.concat(held, ","), "", "auras, aspects, stances, forms and Shadowmeld aren't passive")
w:Select("cd")
Search("20550")
Equal(tostring((Other("20550"))), "nil", "searching Endurance's ID on the Cooldowns page doesn't offer it")
Search("1259918")
Equal(tostring((Other("1259918"))), "nil", "nor Plainsrunning's")
Search("expans")
Equal(tostring((Other("Expansive Mind"))), "nil", "nor a passive found by name (Expansive Mind)")
-- Another race's racial wouldn't show for you, so it isn't offered either
-- (ticked, it vanished, with nothing left to untick); your own still is.
Search("blood f")
Equal(tostring((Other("Blood Fury"))), "nil", "an orc's Blood Fury isn't offered to a tauren")
Search("war st")
Equal(Other("War Stomp") ~= nil, true, "the tauren's own War Stomp, an active racial, is")
w:Select("buff")
Search("1259918")
Equal(Other("1259918") ~= nil, true, "on the Buffs page Plainsrunning is offered: it has a buff of its own")
Search("20550")
Equal(tostring((Other("20550"))), "nil", "Endurance isn't: it has none")
Search("")
w:Select("cd")
cursor = { "spell", 1, "spell", 20550 }
Equal(Drop(page.tray) .. " " .. List("cd") .. " " .. tostring(cursor ~= nil) .. " " .. tostring(ns.CustomSpells().Endurance),
    "Endurance is passive, so there's nothing to track.  true nil",
    "dragged from the spellbook onto the Cooldowns page: turned away, saying why, still on the cursor, not remembered")
w:Select("layout")
local rows = w.pages.layout.rows
Equal(Drop(rows.util) .. " " .. List("util"), "Endurance is passive, so there's nothing to track. ",
    "onto the Layout page's Utility row too")
Equal(Drop(rows.buff) .. " " .. List("buff"), "Endurance is passive, so there's nothing to track. ",
    "and the Buffs row: always on, it has no buff of its own")
cursor = { "spell", 1, "spell", 1259918 }
Equal(Drop(rows.cd) .. " " .. List("cd"), "Plainsrunning is passive. Only its buff can be tracked, on the Buffs bar. ",
    "Plainsrunning onto the Cooldowns row: turned away, saying where it goes")
Equal(Drop(rows.buff) .. " " .. List("buff") .. " " .. tostring(cursor), "Added Plainsrunning to Buffs. Plainsrunning nil",
    "onto the Buffs row it goes on")
Equal(table.concat(ns.Spells:Find("Plainsrunning").ids, ",") .. " " .. tostring(B:Get("buff").slotIDs[1][1299038])
    .. " " .. B:Get("buff").count, "1259918,1299038 true 1", "lit by its speed buff")
local ok, said = B:Add("util", "Touch of the Grave")
Equal(tostring(ok) .. " " .. said, "false Touch of the Grave is passive, so there's nothing to track.", "typed by name, turned away")
ok, said = B:Add("debuff", "1259918")
Equal(tostring(ok) .. " " .. said, "false Plainsrunning is passive. Only its buff can be tracked, on the Buffs bar.",
    "Plainsrunning has no debuff to track")
-- Swapped or moved off the Buffs row, it would show nowhere: the footer says why.
B:Assign("Moonfire", "cd")
w:Refresh()
Equal(rows.buff.tiles[1].name .. " " .. rows.cd.tiles[1].name, "Plainsrunning Moonfire", "Plainsrunning and Moonfire on the Layout page")
Equal(Held(rows.buff.tiles[1], rows.cd, rows.cd.tiles[1]), "Can't swap: Plainsrunning is passive. Only its buff can be tracked,"
    .. " on the Buffs bar. | Plainsrunning is passive. Only its buff can be tracked, on the Buffs bar.",
    "held over a Cooldowns icon, then let go: refused, saying why")
Equal(Held(rows.buff.tiles[1], rows.util), "Let go to move Plainsrunning to Utility. | Plainsrunning is passive. Only its buff"
    .. " can be tracked, on the Buffs bar.", "moved to the Utility row: refused, saying why")
Equal(List("cd") .. " | " .. List("util") .. " | " .. List("buff"), "Moonfire |  | Plainsrunning", "nothing moved")
-- Plainsrunning is a tauren's: not a troll's, sharing the profile.
_G.UnitRace = function() return "Troll", "Troll", 8 end
B:Changed()
Equal(tostring(ns.Spells:ForMe("Plainsrunning", "buff")) .. " " .. B:Get("buff").count .. " " .. List("buff"), "false 0 Plainsrunning",
    "a troll doesn't see the tauren's Plainsrunning, which stays")
w:Hide()

-- A warrior's procs and talent buffs share their passive talent's name: the
-- talent dragged onto the Buffs page tracks its buff.
Start(1, "WARRIOR")
w:Select("buff")
cursor = { "spell", 1, "spell", 12319 }
Equal(Drop(page.tray) .. " " .. List("buff") .. " " .. tostring(ns.CustomSpells().Flurry),
    "Added Flurry to Buffs. Flurry nil", "the Flurry talent onto the Buffs page puts the warrior's Flurry proc there")
Equal(ns.Spells:Find("Flurry").kind .. " " .. tostring(ns.Spells:ForMe("Flurry", "buff")), "proc true", "shown, as the proc it is")
cursor = { "spell", 1, "spell", 12317 }
Equal(Drop(page.tray) .. " " .. List("buff"), "Added Enrage to Buffs. Flurry,Enrage", "the Enrage talent too")
cursor = { "spell", 1, "spell", 16487 }
Equal(Drop(page.tray) .. " " .. List("buff"), "Added Blood Craze to Buffs. Flurry,Enrage,Blood Craze",
    "a talent's buff that isn't a listed proc (Blood Craze), by the talent's ID")
Equal(table.concat(ns.Spells:Find("Blood Craze").ids, ",") .. " " .. table.concat((B:Mine("buff")), ",") .. " " .. B:Get("buff").count,
    "16487,16488,437713 Flurry,Enrage,Blood Craze 3", "lit by its buff, all three on the Buffs bar")
w:Select("cd")
cursor = { "spell", 1, "spell", 12319 }
Equal(Drop(page.tray), "Procs only go on the Buffs bar.", "the Flurry talent onto the Cooldowns page: a proc")
cursor = { "spell", 1, "spell", 16487 }
Equal(Drop(page.tray) .. " " .. List("cd"), "Blood Craze is passive. Only its buff can be tracked, on the Buffs bar. ",
    "Blood Craze's talent onto the Cooldowns page: turned away")
-- A priest's Dark Inspiration (a talent new in build 70425): its buff is
-- listed with the procs, so it's offered on the Buffs page and goes on by
-- name, lit by the buff (never its hidden talent). The same saved table,
-- read again as a priest.
do
    _G.UnitClass = function() return "Priest", "PRIEST" end
    ns.Spells:Scan()
    local dark, tap = ns.Spells:Find("Dark Inspiration"), ns.Spells:Find("Spirit Tap")
    Equal(dark.kind .. " " .. dark.line .. " " .. table.concat(dark.ids, ",") .. " | " .. tap.kind .. " " .. table.concat(tap.ids, ","),
        "proc Procs 1326168 | proc 15271", "a priest's procs: Spirit Tap and Dark Inspiration's buff, by its own ID")
    w:Select("buff")
    Search("dark insp")
    local offered = Row("Dark Inspiration") ~= nil
    Search("")
    local ok, said = B:Add("buff", "Dark Inspiration")
    Equal(tostring(offered) .. " " .. tostring(ok) .. " " .. said .. " " .. List("buff"),
        "true true Added Dark Inspiration to Buffs. Flurry,Enrage,Blood Craze,Dark Inspiration",
        "offered on the Buffs page as you type, and added by name")
    w:Select("cd")
    Equal(select(2, B:Add("cd", "Dark Inspiration")), "Procs only go on the Buffs bar.", "not on the Cooldowns bar")
    _G.UnitClass = function() return "WARRIOR", "WARRIOR" end
    ns.Spells:Scan()
end
-- A warlock's Shadow and Flame (a player's report, 26 Nov 2026): the talent
-- names its two buffs in its own text alone, so nothing in the data leads to
-- them. Both are listed with the procs, offered on the Buffs page and added
-- by name, each lit by its own buff's ID.
do
    _G.UnitClass = function() return "Warlock", "WARLOCK" end
    ns.Spells:Scan()
    local shadow, flame = ns.Spells:Find("Shadow"), ns.Spells:Find("Flame")
    Equal(shadow.kind .. " " .. shadow.line .. " " .. table.concat(shadow.ids, ",") .. " | " .. flame.kind .. " "
        .. flame.line .. " " .. table.concat(flame.ids, ","), "proc Procs 1293816 | proc Procs 426311",
        "a warlock's Shadow and Flame: procs, each by its own buff's ID")
    w:Select("buff")
    Search("flam")
    local offered = Row("Flame") ~= nil
    Search("")
    local ok = B:Add("buff", "Flame")
    Equal(tostring(offered) .. " " .. tostring(ok) .. " " .. tostring(B:HasAura("buff", "Flame")), "true true true",
        "Flame offered on the Buffs page as you type, and added by name")
    w:Select("cd")
    Equal(select(2, B:Add("cd", "Shadow")), "Procs only go on the Buffs bar.", "not on the Cooldowns bar")
    B:SetAura("buff", "Flame", false)
    _G.UnitClass = function() return "WARRIOR", "WARRIOR" end
    ns.Spells:Scan()
end
w:Hide()

-- A debuff of its own: a mage's Winter's Chill talent goes on the Debuffs
-- bar, lit by the debuff. An effect debuff added by ID (an item's Armor
-- Shatter, which the data doesn't cover; the game says it isn't passive) stays.
Start(1, "MAGE")
w:Select("debuff")
cursor = { "spell", 1, "spell", 11180 }
Equal(Drop(page.tray) .. " " .. List("debuff") .. " " .. table.concat(ns.Spells:Find("Winter's Chill").ids, ","),
    "Added Winter's Chill to Debuffs. Winter's Chill 11180,12579", "the Winter's Chill talent onto the Debuffs page, lit by its debuff")
w:Select("buff")
cursor = { "spell", 1, "spell", 11180 }
Equal(Drop(page.tray) .. " " .. List("buff"), "Winter's Chill is passive. Only its debuff can be tracked, on the Debuffs bar. ",
    "not on the Buffs page")
says[16928] = false
ok = B:Add("debuff", "16928")
Equal(tostring(ok) .. " " .. table.concat((B:Mine("debuff")), ",") .. " " .. B:Get("debuff").count .. " " .. table.concat(asks, ","),
    "true Winter's Chill,Armor Shatter 2 16928", "Armor Shatter by ID shows on the Debuffs bar; the game was asked")
w:Hide()

-- The debuffs an audit put in ns.RANKS (2026-11-13; a review found them on
-- the cooldown bars, icons that never cool down): no one casts one, so each
-- goes on the Debuffs bar only (ns.DEBUFF_AURAS), as a passive's debuff
-- does. A warrior's Charge Stun isn't offered or added anywhere else, by
-- name or ID; a mage's Winter's Chill is its passive talent there again,
-- talent taken or not; a paladin with the Turn Evil talent puts Turn Evil on
-- the Debuffs bar (the talent leads to it); a hunter's Entrapment is its
-- passive talent, Intimidation still the talent with a cooldown; a
-- warlock's Spell Lock by name is the felhunter's spell, whichever demon is
-- out (Squirt's call, 2026-11-13; more in "A warlock's demons' abilities"
-- below). (In a function of its own: the main chunk is at 200 locals.)
;(function()
    local function Can(key, text)
        local ok, said = B:CanAdd(key, text)
        return tostring(ok) .. " " .. said
    end
    -- Whether a page's search offers the name under Other spells.
    local function Offered(key, text, name)
        w:Select(key)
        Search(text)
        local found = Other(name) ~= nil
        Search("")
        return tostring(found)
    end
    -- The spells the game says you know, by ID (your pet knows none).
    local function KnownSpells(ids)
        Enum.SpellBookSpellBank.Pet = 1
        C_SpellBook.IsSpellKnown = function(id, bank) return bank == 0 and ids[id] == true end
    end
    local DEBUFF = " is a debuff on your target. It only goes on the Debuffs bar."
    local PASSIVE = " is passive. Only its debuff can be tracked, on the Debuffs bar."
    Start(1, "WARRIOR")
    KnownSpells({})
    Equal(Offered("cd", "stun", "Charge Stun") .. " " .. Offered("cd", "stun", "Intercept Stun") .. " " .. Offered("util", "deep w", "Deep Wound")
        .. " " .. Offered("debuff", "charge st", "Charge Stun"), "false false false true",
        "a warrior's Charge Stun, Intercept Stun and Deep Wound offered on the Debuffs page only")
    Equal(table.concat({ Can("cd", "Charge Stun"), Can("util", "Intercept Stun"), Can("cd", "7922"), Can("buff", "Deep Wound"),
        Can("debuff", "Charge Stun") }, " | "), "false Charge Stun" .. DEBUFF .. " | false Intercept Stun" .. DEBUFF .. " | false Charge Stun"
        .. DEBUFF .. " | false Deep Wound" .. DEBUFF .. " | true Drop to add Charge Stun to Debuffs.",
        "and turned away on every other bar, by name or ID, saying where it goes")
    Start(1, "MAGE")
    KnownSpells({})
    local untaught = Can("cd", "Winter's Chill") .. " | " .. Offered("cd", "chill", "Winter's Chill")
    KnownSpells({ [11180] = true })
    Equal(untaught .. " | " .. Can("cd", "Winter's Chill") .. " | " .. Can("debuff", "Winter's Chill") .. " | " .. Can("cd", "Ignite")
        .. " | " .. table.concat(select(2, ns.Spells:Resolve("Winter's Chill")), ","),
        "false Winter's Chill" .. PASSIVE .. " | false | false Winter's Chill" .. PASSIVE .. " | true Drop to add Winter's Chill to Debuffs."
        .. " | false Ignite" .. DEBUFF .. " | 11180",
        "a mage's Winter's Chill is its passive talent on the Cooldowns bar, taken or not; Ignite is a debuff")
    Start(1, "PALADIN")
    KnownSpells({ [1328370] = true })
    local talented = Can("debuff", "Turn Evil") .. " " .. tostring(ns.Spells:ForMe("Turn Evil", "debuff"))
    KnownSpells({ [1328370] = true, [1328372] = true })
    Equal(talented .. " | " .. Can("debuff", "Turn Evil") .. " | " .. Can("cd", "Turn Evil") .. " | "
        .. table.concat(ns.PASSIVE_DEBUFFS[1328370] or {}, ","), "true Drop to add Turn Evil to Debuffs. true | true Drop to add Turn Evil"
        .. " to Debuffs. | false Turn Evil" .. PASSIVE .. " | 1328372,1328373,1328374",
        "a paladin with the Turn Evil talent puts Turn Evil on the Debuffs bar, whatever the game says of its turns; not on Cooldowns")
    Start(1, "HUNTER")
    KnownSpells({})
    Equal(Can("cd", "Entrapment") .. " | " .. Can("cd", "Intimidation") .. " | " .. Can("debuff", "Entrapment"),
        "false Entrapment" .. PASSIVE .. " | true Drop to add Intimidation to Cooldowns. | true Drop to add Entrapment to Debuffs.",
        "a hunter's Entrapment is its passive talent on Cooldowns; Intimidation goes by the talent with a cooldown")
    Start(1, "WARLOCK")
    KnownSpells({})
    local away = Can("cd", "Spell Lock") .. " | " .. Can("debuff", "Spell Lock") .. " | "
        .. table.concat(select(2, ns.Spells:Resolve("Spell Lock")), ",")
    _G.C_Spell.GetSpellInfo = function(text)
        if text == "Spell Lock" then return { name = "Spell Lock", spellID = 19647 } end
    end
    Equal(away .. " | " .. Can("cd", "Spell Lock") .. " | " .. table.concat(select(2, ns.Spells:Resolve("Spell Lock")), ","),
        "true Drop to add Spell Lock to Cooldowns. | true Drop to add Spell Lock to Debuffs. | 19647 | true Drop to add Spell Lock to"
        .. " Cooldowns. | 19647", "a warlock's Spell Lock by name is the felhunter's spell, never its silence, whether or not the game"
        .. " finds it (no felhunter out)")
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- A warlock's demons' abilities (Squirt's call, 2026-11-13: "only show if
-- that pet is out and it's on the bar"). The debuff audit made the
-- succubus's Seduction and the felhunter's Spell Lock warlock names (for the
-- Debuffs search), so on a cooldown bar they showed for every warlock, any
-- demon out. Now on Cooldowns and a Utility extra bar each shows only while
-- its demon is out (ns.PET_SPELLS.WARLOCK), as before the audit: the imp,
-- then the succubus, the felhunter, no pet, each told by the game (UNIT_PET)
-- and redrawn. Added with the imp out, by name or by the demon's ID, each
-- goes on, by the demon's own spell. The Debuffs page and the Layout page's
-- search still offer both debuffs to a warlock, kept with any demon. A
-- hunter's pets' abilities: the block after this one. (In a function of its
-- own: the main chunk is at 200 locals.)
;(function()
    local IMP = { [3110] = true, [7799] = true, [4511] = true } -- Firebolt ranks 1 and 2, Phase Shift
    local SUCCUBUS = { [6358] = true, [7814] = true } -- Seduction, Lash of Pain
    local FELHUNTER = { [19244] = true, [19647] = true, [19505] = true } -- Spell Lock ranks 1 and 2, Devour Magic
    named[19244], named[19647] = "Spell Lock", "Spell Lock"
    -- Your pet now and the spells it knows, as the game says (none: nil; you
    -- know none of these), and the next frame.
    local function Out(spells)
        Enum.SpellBookSpellBank.Pet = 1
        C_SpellBook.IsSpellKnown = function(id, bank)
            assert(bank == 0 or bank == 1, "the player's or the pet's spells")
            return bank == 1 and (spells or {})[id] == true
        end
        Settle("UNIT_PET", "player")
    end
    -- A bar's icons on screen, then the entries on it that are yours.
    local function Shows(key)
        local bar, out = B:Get(key), {}
        for i = 1, bar.count do out[i] = bar.icons[i].name end
        return table.concat(out, ",") .. "/" .. table.concat((B:Mine(key)), ",")
    end
    -- What Cooldowns and Utility 2 show with each demon out in turn, then none.
    local function EachDemon()
        local out = {}
        for _, demon in ipairs({ { "imp", IMP }, { "succubus", SUCCUBUS }, { "felhunter", FELHUNTER }, { "none" } }) do
            Out(demon[2])
            out[#out + 1] = demon[1] .. ": " .. Shows("cd") .. " " .. Shows("util2")
        end
        return table.concat(out, " | ")
    end
    local function Said(key, text)
        local ok, message = B:Add(key, text)
        return tostring(ok) .. " " .. message
    end
    -- Whether a page's search offers the name under Other spells.
    local function Offered(key, text, name)
        w:Select(key)
        Search(text)
        local found = Other(name) ~= nil
        Search("")
        return tostring(found)
    end
    local function Custom(name) return table.concat(ForeverEnhancedCooldownManagerDB.custom[name] or {}, ",") end
    local function Remembered(name) return table.concat(select(2, ns.Spells:Resolve(name)) or {}, ",") end
    -- Said as one goes on while its demon isn't out (Spells.lua S:PetAway).
    local AWAY = " It shows while a pet that knows it is out."

    -- Added by name on Cooldowns with the imp out: offered, taken, each by
    -- its demon's spell (Spell Lock's rank 2, never the silence 24259).
    Start(1, "WARLOCK")
    Out(IMP)
    B:AddBar("util")
    local demons = ns.PET_SPELLS.WARLOCK
    Equal(table.concat(demons.Seduction, ",") .. " " .. table.concat(demons["Spell Lock"], ",") .. " "
        .. tostring(demons.Torment) .. " " .. tostring(demons.Growl), "6358 19244,19647 nil nil",
        "the data: Seduction and Spell Lock by the demons' own spells; not the voidwalker's Torment (no class list names it), nor Growl")
    local offered = Offered("cd", "seduc", "Seduction") .. " " .. Offered("util2", "spell lo", "Spell Lock")
    Equal(offered .. " | " .. Said("cd", "Seduction") .. " | " .. Said("cd", "Spell Lock") .. " | " .. Custom("Seduction") .. " "
        .. Custom("Spell Lock") .. " " .. ns.Spells:Find("Spell Lock").spellID,
        "true true | true Added Seduction to Cooldowns." .. AWAY .. " | true Added Spell Lock to Cooldowns." .. AWAY .. " | 6358 19647 19647",
        "the imp out: Seduction and Spell Lock offered and added by name, each by its demon's own spell, saying when it shows")
    Equal(EachDemon(), "imp: / / | succubus: Seduction/Seduction / | felhunter: Spell Lock/Spell Lock / | none: / /",
        "on Cooldowns each shows only while its demon is out, and is back as it's summoned again")
    Out({ [19244] = true })
    Equal(Shows("cd") .. " " .. ns.Spells:Find("Spell Lock").spellID .. " | " .. List("cd"),
        "Spell Lock/Spell Lock 19244 | Seduction,Spell Lock", "a felhunter with rank 1 only: shown, by that rank; both kept in the profile")

    -- Added by the demons' IDs on Utility 2 with the imp out: the same.
    Start(1, "WARLOCK")
    Out(IMP)
    B:AddBar("util")
    Equal(Said("util2", "6358") .. " | " .. Said("util2", "19244") .. " | " .. Custom("Seduction") .. " " .. Custom("Spell Lock") .. " "
        .. ns.Spells:Find("Spell Lock").spellID, "true Added Seduction to Utility 2." .. AWAY .. " | true Added Spell Lock to Utility 2." .. AWAY
        .. " | 6358 19244 19244", "the imp out: both added to Utility 2 by the demons' IDs")
    Equal(EachDemon(), "imp: / / | succubus: / Seduction/Seduction | felhunter: / Spell Lock/Spell Lock | none: / /",
        "on a Utility extra bar each shows only while its demon is out")
    Equal(#printed, 0, "no errors")

    -- By name, nothing added yet: the rank your felhunter knows, else its
    -- highest. The Debuffs page and the Layout page's search offer both
    -- debuffs, the imp out; on the Debuffs bar each watches its debuff and
    -- stays, any demon or none.
    Start(1, "WARLOCK")
    Out({ [19244] = true })
    local rankOne = Remembered("Spell Lock")
    Out(IMP)
    Equal(rankOne .. " " .. Remembered("Spell Lock") .. " " .. Remembered("Seduction"), "19244 19647 6358",
        "by name: the felhunter's rank 1 while it knows no rank 2, its rank 2 with the imp out; Seduction the succubus's")
    local pages = Offered("debuff", "seduc", "Seduction") .. " " .. Offered("debuff", "spell lo", "Spell Lock")
    w:Select("layout")
    local lp = w.pages.layout
    S[lp.search].scripts.OnEditFocusGained(lp.search)
    local function First(text)
        lp.search:SetText(text)
        S[lp.search].scripts.OnTextChanged(lp.search, true)
        return tostring(S[lp.found[1]].shown and lp.found[1].spell)
    end
    local search = First("seduc") .. " " .. First("spell lock")
    S[lp.search].scripts.OnEditFocusLost(lp.search)
    local function Watches(name, id)
        for _, each in ipairs(ns.Spells:Find(name).ids) do
            if each == id then return "true" end
        end
        return "false"
    end
    Equal(pages .. " | " .. search .. " | " .. Said("debuff", "Seduction") .. " | " .. Said("debuff", "Spell Lock") .. " | "
        .. Watches("Seduction", 6358) .. " " .. Watches("Spell Lock", 24259) .. " " .. table.concat((B:Mine("debuff")), ","),
        "true true | Seduction Spell Lock | true Added Seduction to Debuffs. | true Added Spell Lock to Debuffs. | true true"
        .. " Seduction,Spell Lock", "the imp out: the Debuffs page and the Layout page's search offer both; on the Debuffs bar each"
        .. " watches its debuff")
    Out(nil)
    local none = table.concat((B:Mine("debuff")), ",")
    Out(FELHUNTER)
    Equal(none .. " | " .. table.concat((B:Mine("debuff")), ","), "Seduction,Spell Lock | Seduction,Spell Lock",
        "kept on the Debuffs bar with no pet or the felhunter, as before")

    -- A warlock's demons' abilities aren't a hunter's (his pets': below).
    Start(1, "HUNTER")
    Out(nil)
    Equal(tostring(ns.Spells:ForMe("Seduction", "cd")) .. " " .. tostring(ns.Spells:ForMe("Spell Lock", "util")), "false false",
        "a warlock's demons' abilities aren't a hunter's")
    named[19244], named[19647] = nil, nil
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- A hunter's pets' abilities (Squirt, 2026-11-13: "Yea plz same as lock").
-- An ability Beast Training teaches a pet is in the hunter's class list, so
-- on a cooldown bar it showed for every hunter, pet out or not. Now on
-- Cooldowns and a Utility extra bar each shows only while a pet that knows
-- it is out (ns.PET_SPELLS.HUNTER), as a warlock's demons' do: a wolf, a
-- boar, a cat, then no pet (dismissed, stabled), each told by the game
-- (UNIT_PET) and redrawn, all kept in the profile. Added with no pet out or
-- another pet, by name or by the pet's ID, each goes on, by the pet's own
-- spell. A druid's Growl, Claw and Dash and a warrior's Charge are theirs,
-- as before; a hunter's own spells (Intimidation, Bestial Wrath) show with
-- no pet; the Debuffs bar and the Layout page's search keep the pets'
-- debuffs with any pet or none. (In a function of its own: the main chunk
-- is at 200 locals.)
;(function()
    local WOLF = { [14921] = true, [17261] = true, [23110] = true, [24597] = true } -- Growl, Bite, Dash, Furious Howl
    local BOAR = { [14916] = true, [17255] = true, [7371] = true, [23099] = true } -- Growl and Bite rank 2, Charge rank 1, Dash
    local CAT = { [14921] = true, [17261] = true, [3009] = true, [24453] = true } -- Growl, Bite, Claw rank 8, Prowl
    local mine = {}
    -- Your pet now and the spells it knows, as the game says (none: nil),
    -- the spells you know (mine), and the next frame.
    local function Out(spells)
        Enum.SpellBookSpellBank.Pet = 1
        C_SpellBook.IsSpellKnown = function(id, bank)
            assert(bank == 0 or bank == 1, "the player's or the pet's spells")
            return (bank == 0 and mine or spells or {})[id] == true
        end
        Settle("UNIT_PET", "player")
    end
    -- A bar's icons on screen, then the entries on it that are yours.
    local function Shows(key)
        local bar, out = B:Get(key), {}
        for i = 1, bar.count do out[i] = bar.icons[i].name end
        return table.concat(out, ",") .. "/" .. table.concat((B:Mine(key)), ",")
    end
    -- What Cooldowns and Utility 2 show with each pet out in turn, then none.
    local function EachPet()
        local out = {}
        for _, pet in ipairs({ { "wolf", WOLF }, { "boar", BOAR }, { "cat", CAT }, { "none" } }) do
            Out(pet[2])
            out[#out + 1] = pet[1] .. ": " .. Shows("cd") .. " " .. Shows("util2")
        end
        return table.concat(out, " | ")
    end
    local function Said(key, text)
        local ok, message = B:Add(key, text)
        return tostring(ok) .. " " .. message
    end
    -- Whether a page's search offers the name under Other spells.
    local function Offered(key, text, name)
        w:Select(key)
        Search(text)
        local found = Other(name) ~= nil
        Search("")
        return tostring(found)
    end
    local function Custom(name) return table.concat(ForeverEnhancedCooldownManagerDB.custom[name] or {}, ",") end
    local function Names(map)
        local out = {}
        for name in pairs(map or {}) do out[#out + 1] = name end
        table.sort(out)
        return table.concat(out, ",")
    end
    -- Said as one goes on while no pet that knows it is out (Spells.lua S:PetAway).
    local AWAY = " It shows while a pet that knows it is out."

    -- The data: every pet ability Beast Training teaches, by the pets' own
    -- spells (not a druid's 6795 or a warrior's 100); not the hunter's own
    -- Intimidation, Bestial Wrath or Mend Pet, nor a bat's Sonic Blast (no
    -- class list names it: it already showed only with the bat out); no
    -- table for a druid or a warrior.
    Start(1, "HUNTER")
    mine = {}
    Out(nil)
    local hunter = ns.PET_SPELLS.HUNTER
    Equal(Names(hunter) .. " | " .. table.concat(hunter.Growl, ",") .. " | " .. table.concat(hunter.Charge, ",") .. " | "
        .. table.concat(hunter.Claw, ",") .. " | " .. tostring(hunter.Intimidation) .. " " .. tostring(hunter["Bestial Wrath"]) .. " "
        .. tostring(hunter["Mend Pet"]) .. " " .. tostring(hunter["Sonic Blast"]) .. " " .. tostring(ns.PET_SPELLS.DRUID) .. " "
        .. tostring(ns.PET_SPELLS.WARRIOR),
        "Bite,Charge,Claw,Cower,Dash,Demoralizing Screech,Dismember,Dive,Dust Cloud,Furious Howl,Growl,Harass,Lava Breath,"
        .. "Lightning Breath,Mine!,Pinch,Prowl,Savage Rend,Scorpid Poison,Shell Shield,Swipe,Tendon Rip,Thunderstomp,"
        .. "Trickster's Dance,Web | 2649,14916,14917,14918,14919,14920,14921 | 7371,26177,26178,26179,26201,27685"
        .. " | 16827,16828,16829,16830,16831,16832,3010,3009 | nil nil nil nil nil nil",
        "the data: a hunter's pets' abilities by the pets' own spells; not his own spells, nor a druid's or a warrior's")

    -- No pet out: Growl and the boar's Charge offered on Cooldowns and added
    -- by name, a cat's Claw and Bite added to Utility 2 by the pets' IDs:
    -- all taken, each by the pet's own spell (by name the highest with a
    -- cooldown); none shows yet.
    B:AddBar("util")
    local offered = Offered("cd", "growl", "Growl") .. " " .. Offered("cd", "charge", "Charge") .. " " .. Offered("util2", "claw", "Claw")
    Equal(offered .. " | " .. Said("cd", "Growl") .. " | " .. Said("cd", "Charge") .. " | " .. Said("util2", "16832") .. " | "
        .. Said("util2", "17261") .. " | " .. Custom("Growl") .. " " .. Custom("Charge") .. " " .. Custom("Claw") .. " " .. Custom("Bite")
        .. " | " .. Shows("cd") .. " " .. Shows("util2") .. " | " .. List("cd") .. " " .. List("util2"),
        "true true true | true Added Growl to Cooldowns." .. AWAY .. " | true Added Charge to Cooldowns." .. AWAY .. " | true Added Claw to"
        .. " Utility 2." .. AWAY .. " | true Added Bite to Utility 2." .. AWAY .. " | 14921 27685 16832 17261 | / / | Growl,Charge Claw,Bite",
        "no pet out: Growl and Charge by name, Claw and Bite by the pets' IDs, all taken by the pet's own spell; none shows yet, as"
        .. " each add says")
    Equal(EachPet(), "wolf: Growl/Growl Bite/Bite | boar: Growl,Charge/Growl,Charge Bite/Bite | cat: Growl/Growl Claw,Bite/Claw,Bite"
        .. " | none: / /", "on Cooldowns and Utility 2 each shows only while a pet that knows it is out, and is back as it's called again")
    -- A boar with Charge rank 1 and Growl rank 2: shown, by those ranks;
    -- dismissed or stabled (no pet): hidden, all kept in the profile.
    Out(BOAR)
    local boar = Shows("cd") .. " " .. ns.Spells:Find("Charge").spellID .. " " .. ns.Spells:Find("Growl").spellID
    Out(nil)
    Equal(boar .. " | " .. Shows("cd") .. " " .. ns.Spells:Find("Charge").spellID .. " " .. List("cd") .. " " .. List("util2"),
        "Growl,Charge/Growl,Charge 7371 14916 | / 27685 Growl,Charge Claw,Bite",
        "a boar with Charge rank 1: shown, by the ranks it knows; no pet: hidden, by the highest again, all kept")
    Equal(#printed, 0, "no errors")

    -- A fresh profile, a wolf out: the boar's Charge by its rank 1 ID on
    -- Cooldowns and the cat's Claw by its rank 8 ID on Utility 2, taken
    -- though the wolf knows neither; each shows only with its pet.
    Start(1, "HUNTER")
    Out(WOLF)
    B:AddBar("util")
    Equal(Said("cd", "7371") .. " | " .. Said("util2", "3009") .. " | " .. Custom("Charge") .. " " .. Custom("Claw") .. " "
        .. ns.Spells:Find("Charge").spellID .. " | " .. Shows("cd") .. " " .. Shows("util2"),
        "true Added Charge to Cooldowns." .. AWAY .. " | true Added Claw to Utility 2." .. AWAY .. " | 7371 3009 7371 | / /",
        "a wolf out: the boar's Charge and the cat's Claw added by their IDs, by those IDs, not shown, as each add says")
    Equal(EachPet(), "wolf: / / | boar: Charge/Charge / | cat: / Claw/Claw | none: / /",
        "each shows only while its pet is out")
    Equal(#printed, 0, "no errors")

    -- A hunter's own spells show with no pet out, as before: Intimidation
    -- (its rows are on Pet - Generic, but the talent is his) and Bestial
    -- Wrath. The Debuffs bar goes by the class list, as before: Scorpid
    -- Poison and the boar's Charge's debuff (Boar Charge) by name with no
    -- pet, kept with no pet or a wolf; the Layout page's search offers both.
    Start(1, "HUNTER")
    mine = { [19577] = true, [19574] = true }
    Out(nil)
    local own = Said("cd", "Intimidation") .. " | " .. Said("cd", "Bestial Wrath") .. " | " .. Custom("Intimidation") .. " "
        .. Custom("Bestial Wrath") .. " | " .. Shows("cd")
    Equal(own, "true Added Intimidation to Cooldowns. | true Added Bestial Wrath to Cooldowns. | 19577 19574 | Intimidation,Bestial Wrath"
        .. "/Intimidation,Bestial Wrath", "a hunter with the talents: Intimidation and Bestial Wrath show with no pet out")
    local debuffs = Said("debuff", "Scorpid Poison") .. " | " .. Said("debuff", "Boar Charge") .. " | " .. table.concat((B:Mine("debuff")), ",")
    Out(WOLF)
    debuffs = debuffs .. " | " .. table.concat((B:Mine("debuff")), ",")
    w:Select("layout")
    local lp = w.pages.layout
    S[lp.search].scripts.OnEditFocusGained(lp.search)
    local function First(text)
        lp.search:SetText(text)
        S[lp.search].scripts.OnTextChanged(lp.search, true)
        return tostring(S[lp.found[1]].shown and lp.found[1].spell)
    end
    local search = First("scorpid p") .. " | " .. First("boar ch")
    S[lp.search].scripts.OnEditFocusLost(lp.search)
    Equal(debuffs .. " | " .. search, "true Added Scorpid Poison to Debuffs. | true Added Boar Charge to Debuffs. | Scorpid Poison,Boar Charge"
        .. " | Scorpid Poison,Boar Charge | Scorpid Poison | Boar Charge",
        "on the Debuffs bar the pets' debuffs go on with no pet and stay with a wolf; the Layout page's search offers them")
    mine = {}
    Equal(#printed, 0, "no errors")

    -- A druid's Growl, Claw and Dash and a warrior's Charge are their own,
    -- as before (no pet table for them): by name each is remembered by the
    -- rank they know (Dash not learned yet: the data's highest with a
    -- cooldown, as before) and shows with no pet out or a cat.
    Start(1, "DRUID")
    mine = { [6795] = true, [9850] = true }
    Out(nil)
    B:AddBar("util")
    local druid = Said("cd", "Growl") .. " | " .. Said("cd", "Claw") .. " | " .. Said("util2", "Dash") .. " | " .. Custom("Growl") .. " "
        .. Custom("Claw") .. " " .. Custom("Dash") .. " | " .. Shows("cd") .. " " .. Shows("util2")
    Out(CAT)
    Equal(druid .. " | " .. Shows("cd") .. " " .. Shows("util2"), "true Added Growl to Cooldowns. | true Added Claw to Cooldowns. | true"
        .. " Added Dash to Utility 2. | 6795 9850 23110 | Growl,Claw/Growl,Claw Dash/Dash | Growl,Claw/Growl,Claw Dash/Dash",
        "a druid's Growl, Claw and Dash: by the ranks he knows, shown with no pet or a cat, as before")
    Start(1, "WARRIOR")
    mine = { [11578] = true }
    Out(nil)
    local warrior = Said("cd", "Charge") .. " " .. Custom("Charge") .. " " .. Shows("cd")
    Out(BOAR)
    Equal(warrior .. " | " .. Shows("cd") .. " " .. ns.Spells:Find("Charge").spellID,
        "true Added Charge to Cooldowns. 11578 Charge/Charge | Charge/Charge 11578",
        "a warrior's Charge: by the rank he knows, shown with no pet, as before; a boar's never his")
    mine = {}
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- A pet's ability dragged onto a cooldown bar (Squirt, 2026-11-13, "Yea";
-- the demon and hunter reviews' low finding). On the Layout page, moved
-- from the Buffs or Debuffs bar (B:Transfer) or swapped with a cooldown
-- bar's icon (B:CanTrade), it was turned away while no pet that knows it
-- was out ("Growl can't show on the Cooldowns bar for you."), though adding
-- it on that bar's page took it. Now it goes as it's added there: hidden
-- till a pet that knows it is out, listed with the note, by the pet's own
-- spell, the move saying when it shows. Spell Lock put on the Debuffs bar
-- by its silence (24259) takes the felhunter's spell with it, moved or typed
-- by name on Cooldowns (that was "is a debuff on your target", felhunter
-- out or not); the Debuffs bar still watches the silence. Every other
-- refusal stays: a druid moving a hunter's pet ability, a warrior's Charge
-- Stun onto Cooldowns. (In a function of its own: the main chunk is at 200
-- locals.)
;(function()
    local WOLF = { [14921] = true, [17261] = true, [23110] = true } -- Growl, Bite, Dash
    local BOAR = { [14916] = true, [7371] = true } -- Growl rank 2, Charge rank 1
    local SCORPID = { [14921] = true, [24586] = true } -- Growl, Scorpid Poison rank 3
    local IMP = { [3110] = true, [7799] = true, [4511] = true } -- Firebolt ranks 1 and 2, Phase Shift
    local SUCCUBUS = { [6358] = true, [7814] = true } -- Seduction, Lash of Pain
    local FELHUNTER = { [19244] = true, [19647] = true, [19505] = true } -- Spell Lock ranks 1 and 2, Devour Magic
    named[19244], named[19647] = "Spell Lock", "Spell Lock"
    -- Your pet now and the spells it knows, as the game says (none: nil; you
    -- know none of these), and the next frame.
    local function Out(spells)
        Enum.SpellBookSpellBank.Pet = 1
        C_SpellBook.IsSpellKnown = function(id, bank)
            assert(bank == 0 or bank == 1, "the player's or the pet's spells")
            return bank == 1 and (spells or {})[id] == true
        end
        Settle("UNIT_PET", "player")
    end
    -- A bar's icons on screen, then the entries on it that are yours.
    local function Shows(key)
        local bar, out = B:Get(key), {}
        for i = 1, bar.count do out[i] = bar.icons[i].name end
        return table.concat(out, ",") .. "/" .. table.concat((B:Mine(key)), ",")
    end
    -- What each pet out in turn, then none, shows on Cooldowns and Utility 2,
    -- and the spell each named entry then goes by.
    local function Each(pets, names)
        local out = {}
        for _, pet in ipairs(pets) do
            Out(pet[2])
            local ids = {}
            for i, name in ipairs(names) do ids[i] = ns.Spells:Find(name).spellID end
            out[#out + 1] = pet[1] .. ": " .. Shows("cd") .. " " .. Shows("util2") .. " " .. table.concat(ids, ",")
        end
        return table.concat(out, " | ")
    end
    local function Said(key, text)
        local ok, message = B:Add(key, text)
        return tostring(ok) .. " " .. message
    end
    local function Moved(from, to, name)
        local ok, message = B:Transfer(from, to, name)
        return tostring(ok) .. " " .. tostring(message)
    end
    -- Whether two icons can swap (B:CanTrade, changing nothing), then the swap.
    local function Swapped(from, name, to, other)
        local can, why = B:CanTrade(from, name, to, other)
        local ok, message = B:Trade(from, name, to, other)
        return tostring(can) .. " " .. tostring(why) .. " -> " .. tostring(ok) .. " " .. tostring(message)
    end
    local function Custom(name) return table.concat(ForeverEnhancedCooldownManagerDB.custom[name] or {}, ",") end
    -- A bar page's row for the name: ticked or not, and what it says after the name.
    local function Listed(key, name)
        w:Select(key)
        Search("")
        local row = Row(name)
        if not row then return name .. " not listed" end
        return name .. (row.check:GetChecked() and " ticked" or " unticked") .. " (" .. tostring(S[row.where].text) .. ")"
    end
    local function Watches(name, id)
        for _, each in ipairs(ns.Spells:Find(name).ids) do
            if each == id then return "true" end
        end
        return "false"
    end
    -- Whether the cooldown of these spells was asked of the game.
    local function Asked(...)
        local out = {}
        for i, id in ipairs({ ... }) do
            out[i] = "false"
            for _, call in ipairs(cooldownCalls) do
                if call == id then out[i] = "true" end
            end
        end
        return table.concat(out, " ")
    end
    -- Said as one goes on while no pet that knows it is out (Spells.lua S:PetAway).
    local AWAY = " It shows while a pet that knows it is out."
    local NOTE = "shows while a pet that knows it is out"
    local HUNTER_PETS = { { "wolf", WOLF }, { "boar", BOAR }, { "scorpid", SCORPID }, { "none" } }

    -- A hunter with no pet out moves Growl and Scorpid Poison from the
    -- Debuffs bar and the boar's Charge from the Buffs bar onto Cooldowns
    -- and Utility 2: each moves, hidden, listed with the note, kept by the
    -- pet's own spell, and shows with a pet that knows it, by the rank it
    -- knows (the boar's Charge rank 1, the scorpid's Scorpid Poison rank 3).
    Start(1, "HUNTER")
    Out(nil)
    B:AddBar("util")
    local added = Said("debuff", "Growl") .. " | " .. Said("debuff", "Scorpid Poison") .. " | " .. Said("buff", "Charge")
    Equal(added, "true Added Growl to Debuffs. | true Added Scorpid Poison to Debuffs. | true Added Charge to Buffs.",
        "a hunter, no pet out: Growl and Scorpid Poison on the Debuffs bar, the boar's Charge on the Buffs bar")
    Equal(Moved("debuff", "cd", "Growl") .. " | " .. Moved("debuff", "util2", "Scorpid Poison") .. " | " .. Moved("buff", "cd", "Charge")
        .. " | " .. List("cd") .. " " .. List("util2") .. " [" .. List("debuff") .. List("buff") .. "] | " .. Custom("Growl") .. " "
        .. Custom("Scorpid Poison") .. " " .. Custom("Charge") .. " | " .. Shows("cd") .. " " .. Shows("util2"),
        "true Moved Growl to Cooldowns." .. AWAY .. " | true Moved Scorpid Poison to Utility 2." .. AWAY .. " | true Moved Charge to"
        .. " Cooldowns." .. AWAY .. " | Growl,Charge Scorpid Poison [] | 14921 24587 27685 | / /",
        "no pet out: each moved onto Cooldowns or Utility 2, by the pet's own spell, hidden, as each move says")
    Equal(Listed("cd", "Growl") .. " | " .. Listed("cd", "Charge") .. " | " .. Listed("util2", "Scorpid Poison"),
        "Growl ticked (" .. NOTE .. ") | Charge ticked (" .. NOTE .. ") | Scorpid Poison ticked (" .. NOTE .. ")",
        "each listed on its bar's page, saying when it shows")
    Equal(Each(HUNTER_PETS, { "Growl", "Charge", "Scorpid Poison" }),
        "wolf: Growl/Growl / 14921,27685,24587 | boar: Growl,Charge/Growl,Charge / 14916,7371,24587"
        .. " | scorpid: Growl/Growl Scorpid Poison/Scorpid Poison 14921,27685,24586 | none: / / 14921,27685,24587",
        "each shows only while a pet that knows it is out (UNIT_PET), by the pet's own spell: the rank it knows, else the highest")
    Equal(#printed, 0, "no errors")

    -- The same three swapped with a cooldown bar's icon (Moonfire, Overpower
    -- and Wrath, which go to the aura bars in their places).
    Start(1, "HUNTER")
    Out(nil)
    B:AddBar("util")
    B:Assign("Moonfire", "cd")
    B:Assign("Overpower", "cd")
    B:Assign("Wrath", "util2")
    Said("debuff", "Growl")
    Said("debuff", "Scorpid Poison")
    Said("buff", "Charge")
    Equal(Swapped("debuff", "Growl", "cd", "Moonfire") .. " | " .. Swapped("buff", "Charge", "cd", "Overpower") .. " | "
        .. Swapped("debuff", "Scorpid Poison", "util2", "Wrath") .. " | " .. List("cd") .. " " .. List("util2") .. " " .. List("debuff")
        .. " " .. List("buff") .. " | " .. Shows("cd") .. " " .. Shows("util2"),
        "true nil -> true Swapped Growl and Moonfire. Growl shows while a pet that knows it is out. | true nil -> true Swapped Charge and"
        .. " Overpower. Charge shows while a pet that knows it is out. | true nil -> true Swapped Scorpid Poison and Wrath. Scorpid"
        .. " Poison shows while a pet that knows it is out. | Growl,Charge Scorpid Poison Moonfire,Wrath Overpower | / /",
        "no pet out: each swaps onto Cooldowns or Utility 2, hidden, as each swap says")
    Equal(Listed("cd", "Charge") .. " | " .. Each(HUNTER_PETS, { "Growl", "Charge", "Scorpid Poison" }),
        "Charge ticked (" .. NOTE .. ") | wolf: Growl/Growl / 14921,27685,24587 | boar: Growl,Charge/Growl,Charge / 14916,7371,24587"
        .. " | scorpid: Growl/Growl Scorpid Poison/Scorpid Poison 14921,27685,24586 | none: / / 14921,27685,24587",
        "listed, then each shows only while a pet that knows it is out, by the pet's own spell")
    Equal(#printed, 0, "no errors")

    -- Saved by none of the pet's IDs (1.5.7 remembered a druid's Growl 6795
    -- and Dash 1850): moved, or typed by name, onto Cooldowns, the pet's own
    -- spell joins them, so it goes by that there, not the druid's.
    Start(1, "HUNTER")
    Out(nil)
    ns.AddCustom("Growl", { 6795 })
    B:SetAura("debuff", "Growl", true)
    ns.AddCustom("Dash", { 1850 })
    B:SetAura("buff", "Dash", true)
    Equal(Moved("debuff", "cd", "Growl") .. " | " .. Said("cd", "Dash") .. " | " .. Custom("Growl") .. " " .. Custom("Dash") .. " | "
        .. ns.Spells:Find("Growl").spellID .. " " .. ns.Spells:Find("Dash").spellID .. " | " .. Shows("cd") .. " | " .. List("buff"),
        "true Moved Growl to Cooldowns." .. AWAY .. " | true Added Dash to Cooldowns." .. AWAY .. " | 6795,14921 1850,23110 | 14921 23110 | /"
        .. " | Dash", "saved by a druid's IDs: moved or added by name onto Cooldowns with no pet out, by the pet's own spell")
    Out(BOAR)
    Equal(Shows("cd") .. " " .. ns.Spells:Find("Growl").spellID, "Growl/Growl 14916", "a boar out: Growl shows, by the boar's rank")
    Equal(#printed, 0, "no errors")

    -- On the Layout page itself: Growl held over the Cooldowns row and let
    -- go, Scorpid Poison over Moonfire's icon there.
    Start(1, "HUNTER")
    Out(nil)
    B:Assign("Moonfire", "cd")
    Said("debuff", "Growl")
    Said("debuff", "Scorpid Poison")
    w:Select("layout")
    local rows = w.pages.layout.rows
    local function Tile(key, name)
        for _, tile in ipairs(rows[key].tiles) do
            if tile.name == name and S[tile].shown then return tile end
        end
    end
    local growl = Held(Tile("debuff", "Growl"), rows.cd)
    w:Refresh()
    Equal(growl .. " | " .. Held(Tile("debuff", "Scorpid Poison"), rows.cd, Tile("cd", "Moonfire")) .. " | " .. List("cd") .. " "
        .. List("debuff"), "Let go to move Growl to Cooldowns. | Moved Growl to Cooldowns." .. AWAY .. " | Let go to swap Scorpid Poison"
        .. " and Moonfire. | Swapped Scorpid Poison and Moonfire. Scorpid Poison shows while a pet that knows it is out. | Scorpid"
        .. " Poison,Growl Moonfire", "on the Layout page: moved, and swapped, with no pet out, each saying when it shows")
    Equal(#printed, 0, "no errors")

    -- A warlock with the imp out moves Seduction and Spell Lock (added by
    -- name: the felhunter's 19647) from the Debuffs bar onto Cooldowns: the
    -- same, each shown only with its demon.
    Start(1, "WARLOCK")
    Out(IMP)
    B:AddBar("util")
    Said("debuff", "Seduction")
    Said("debuff", "Spell Lock")
    Equal(Moved("debuff", "cd", "Seduction") .. " | " .. Moved("debuff", "cd", "Spell Lock") .. " | " .. List("cd") .. " [" .. List("debuff")
        .. "] | " .. Custom("Seduction") .. " " .. Custom("Spell Lock") .. " | " .. Listed("cd", "Seduction") .. " | " .. Listed("cd", "Spell Lock"),
        "true Moved Seduction to Cooldowns." .. AWAY .. " | true Moved Spell Lock to Cooldowns." .. AWAY .. " | Seduction,Spell Lock []"
        .. " | 6358 19647 | Seduction ticked (" .. NOTE .. ") | Spell Lock ticked (" .. NOTE .. ")",
        "a warlock, the imp out: Seduction and Spell Lock moved onto Cooldowns, hidden and listed, as each move says")
    Equal(Each({ { "imp", IMP }, { "succubus", SUCCUBUS }, { "felhunter", FELHUNTER }, { "none" } }, { "Seduction", "Spell Lock" }),
        "imp: / / 6358,19647 | succubus: Seduction/Seduction / 6358,19647 | felhunter: Spell Lock/Spell Lock / 6358,19647"
        .. " | none: / / 6358,19647", "each shows only while its demon is out, by the demon's own spell")
    Equal(#printed, 0, "no errors")

    -- Spell Lock put on the Debuffs bar by its silence (24259), then typed
    -- by name on Cooldowns: taken by the felhunter's spell, the felhunter
    -- out (no note) or the imp (the note); the Debuffs bar still watches the
    -- silence. The rank the felhunter knows when it's out.
    Start(1, "WARLOCK")
    Out(FELHUNTER)
    local silence = Said("debuff", "24259") .. " " .. Custom("Spell Lock")
    Equal(silence .. " | " .. Said("cd", "Spell Lock") .. " | " .. Custom("Spell Lock") .. " " .. ns.Spells:Find("Spell Lock").spellID .. " | "
        .. Shows("cd") .. " | " .. List("debuff") .. " " .. Watches("Spell Lock", 24259) .. " " .. table.concat((B:Mine("debuff")), ","),
        "true Added Spell Lock to Debuffs. 24259 | true Added Spell Lock to Cooldowns. | 24259,19647 19647 | Spell Lock/Spell Lock | Spell Lock"
        .. " true Spell Lock", "Spell Lock on the Debuffs bar by 24259, the felhunter out: by name onto Cooldowns too, by its spell; the"
        .. " Debuffs bar still watches the silence")
    Out(IMP)
    Equal(Shows("cd") .. " " .. table.concat((B:Mine("debuff")), ","), "/ Spell Lock", "the imp out: hidden on Cooldowns, kept on Debuffs")
    Start(1, "WARLOCK")
    Out(IMP)
    Said("debuff", "24259")
    Equal(Said("cd", "Spell Lock") .. " | " .. Custom("Spell Lock") .. " " .. ns.Spells:Find("Spell Lock").spellID .. " | " .. Shows("cd")
        .. " | " .. Listed("cd", "Spell Lock"), "true Added Spell Lock to Cooldowns." .. AWAY .. " | 24259,19647 19647 | / | Spell Lock"
        .. " ticked (" .. NOTE .. ")", "the imp out: taken by the felhunter's spell, hidden, as the add says")
    Out({ [19244] = true })
    Equal(Shows("cd") .. " " .. ns.Spells:Find("Spell Lock").spellID .. " " .. Asked(19244, 24259), "Spell Lock/Spell Lock 19244 true false",
        "a felhunter with rank 1 only: shown, by that rank, never the silence")

    -- The same Spell Lock moved, or swapped, off the Debuffs bar onto
    -- Cooldowns with the imp out: by the felhunter's spell, never the silence.
    Start(1, "WARLOCK")
    Out(IMP)
    Said("debuff", "24259")
    Equal(Moved("debuff", "cd", "Spell Lock") .. " | " .. Custom("Spell Lock") .. " " .. ns.Spells:Find("Spell Lock").spellID .. " | "
        .. List("cd") .. " [" .. List("debuff") .. "] | " .. Shows("cd"), "true Moved Spell Lock to Cooldowns." .. AWAY .. " | 24259,19647"
        .. " 19647 | Spell Lock [] | /", "moved with the imp out: by the felhunter's spell, hidden, as the move says")
    Out(FELHUNTER)
    Equal(Shows("cd") .. " " .. ns.Spells:Find("Spell Lock").spellID .. " " .. Asked(19647, 24259), "Spell Lock/Spell Lock 19647 true false",
        "the felhunter out: shown, its cooldown asked of the felhunter's spell, never the silence")
    Start(1, "WARLOCK")
    Out(IMP)
    B:Assign("Moonfire", "cd")
    Said("debuff", "24259")
    Equal(Swapped("debuff", "Spell Lock", "cd", "Moonfire") .. " | " .. Custom("Spell Lock") .. " | " .. List("cd") .. " " .. List("debuff"),
        "true nil -> true Swapped Spell Lock and Moonfire. Spell Lock shows while a pet that knows it is out. | 24259,19647 | Spell Lock"
        .. " Moonfire", "swapped with the imp out: the same")
    Out(FELHUNTER)
    Equal(Shows("cd") .. " " .. ns.Spells:Find("Spell Lock").spellID, "Spell Lock/Spell Lock 19647", "and shown with the felhunter")
    Equal(#printed, 0, "no errors")

    -- Unchanged: a druid on a hunter's profile moving the hunter's Scorpid
    -- Poison onto Cooldowns, or swapping it there, is turned away as before;
    -- so is a warrior's Charge Stun, a debuff no one casts, and a hunter's
    -- move of a bat's Sonic Blast with no bat out (no class list names it,
    -- so it isn't your class's pet ability: judged as before).
    Start(1, "HUNTER")
    Out(nil)
    B:Assign("Moonfire", "cd")
    Said("debuff", "Scorpid Poison")
    named[1264482] = "Sonic Blast"
    Equal(Said("buff", "1264482") .. " | " .. Moved("buff", "cd", "Sonic Blast") .. " | " .. List("cd") .. " " .. List("buff"),
        "true Added Sonic Blast to Buffs. | false Sonic Blast can't show on the Cooldowns bar for you. | Moonfire Sonic Blast",
        "a hunter with no bat out moving the bat's Sonic Blast onto Cooldowns: turned away, as before")
    named[1264482] = nil
    _G.UnitClass = function() return "Druid", "DRUID" end
    B:Changed()
    Equal(Moved("debuff", "cd", "Scorpid Poison") .. " | " .. Swapped("debuff", "Scorpid Poison", "cd", "Moonfire") .. " | " .. List("cd")
        .. " " .. List("debuff"), "false Scorpid Poison can't show on the Cooldowns bar for you. | false Scorpid Poison can't show on the"
        .. " Cooldowns bar for you. -> false Scorpid Poison can't show on the Cooldowns bar for you. | Moonfire Scorpid Poison",
        "a druid moving or swapping a hunter's pet ability onto Cooldowns: turned away, as before")
    Start(1, "WARRIOR")
    Out(nil)
    B:Assign("Moonfire", "cd")
    Said("debuff", "Charge Stun")
    local STUN = "Charge Stun is a debuff on your target. It only goes on the Debuffs bar."
    Equal(Moved("debuff", "cd", "Charge Stun") .. " | " .. Swapped("debuff", "Charge Stun", "cd", "Moonfire") .. " | " .. List("cd") .. " "
        .. List("debuff"), "false " .. STUN .. " | false " .. STUN .. " -> false " .. STUN .. " | Moonfire Charge Stun",
        "a warrior's Charge Stun onto Cooldowns: turned away, as before")
    named[19244], named[19647] = nil, nil
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- Show the trap I last laid (Squirt, 15 Nov 2026, in the Hunter preset
-- review: "thatll need to be enabled for the traps to swap"). A hunter's
-- traps share one cooldown, so a trap's icon on a Cooldowns or Utility bar
-- (an extra one too), ticked in its panel, shows whichever trap was laid
-- last (UNIT_SPELLCAST_SUCCEEDED for you), as a demon's abilities come and
-- go with the demon: its picture, and its name under it. Off by default;
-- only a trap's entry, only on a cooldown bar; unticked icons, any other
-- spell and a secret spell ID change nothing; the icon's cooldown stays its
-- own spell's. Your casts are heard only while one is ticked. Kept by bar
-- and entry in the profile, gone with the entry or its bar; the trap laid
-- is kept for the session only. (In a function of its own: the main chunk
-- is at 200 locals.)
;(function()
    local SPELLBOOK = {
        { name = "Freezing Trap", subName = "Rank 1", spellID = 1499, iconID = 135834 },
        { name = "Freezing Trap", subName = "Rank 2", spellID = 14310, iconID = 135834 },
        { name = "Immolation Trap", subName = "Rank 1", spellID = 13795, iconID = 135813 },
        { name = "Frost Trap", subName = "Rank 1", spellID = 13809, iconID = 135840 },
        { name = "Explosive Trap", subName = "Rank 1", spellID = 13813, iconID = 135826 },
        { name = "Arcane Shot", subName = "Rank 1", spellID = 3044, iconID = 132218 },
    }
    local saved = { useBars = true, notesSeen = "dev",
        bars = { cd = { spells = { "Freezing Trap", "Immolation Trap", "Arcane Shot" } }, util = { spells = { "Frost Trap" } } } }
    Start(1, "HUNTER", saved, SPELLBOOK)
    local function Icon(key, i) return B:Get(key).icons[i] end
    -- An icon's picture and name, as shown.
    local function Shows(key, i)
        local icon = Icon(key, i)
        return tostring(S[icon.texture].texture) .. " " .. tostring(S[icon.label].text)
    end
    local function Lay(id) Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-0-0-0", id) end
    local function Heard() return tostring(S[B.driver].events.UNIT_SPELLCAST_SUCCEEDED == true) end
    local function Kept()
        local sets, out = ns.ProfileLists().lastTrap, {}
        for _, key in ipairs(ns.ALL_BAR_KEYS) do
            local names = {}
            for name, on in pairs(type(sets) == "table" and sets[key] or {}) do names[#names + 1] = name .. "=" .. tostring(on) end
            table.sort(names)
            if #names > 0 then out[#out + 1] = key .. ":" .. table.concat(names, ",") end
        end
        return type(sets) == "table" and table.concat(out, " ") or "none"
    end

    -- Off by default: each shows its own; a trap laid changes nothing, and
    -- your casts aren't even heard.
    Equal(Shows("cd", 1) .. " | " .. Shows("cd", 2) .. " | " .. Shows("util", 1) .. " | " .. Heard() .. " " .. Kept() .. " "
        .. tostring(B:ShowsLastTrap("cd", "Freezing Trap")), "135834 Freezing Trap | 135813 Immolation Trap | 135840 Frost Trap"
        .. " | false none false", "off by default: each trap its own, your casts not heard, nothing kept")
    Lay(13809)
    Equal(Shows("cd", 1) .. " " .. tostring(B:LastLaid()), "135834 Freezing Trap nil", "a trap laid while off: nothing heard or changed")

    -- Only for a trap's entry on a cooldown bar it's on: not Arcane Shot,
    -- not a trap on another bar, not an aura bar, not a bar you don't have.
    B:SetAura("debuff", "Freezing Trap", true)
    Equal(table.concat({ tostring(B:SetLastTrap("cd", "Arcane Shot", true)), tostring(B:SetLastTrap("cd", "Frost Trap", true)),
        tostring(B:SetLastTrap("debuff", "Freezing Trap", true)), tostring(B:SetLastTrap("cd2", "Freezing Trap", true)), Kept(), Heard() }, " "),
        "false false false false none false", "turned away: a spell that isn't a trap, a trap not on that bar, the Debuffs bar, a bar you don't have")
    B:SetAura("debuff", "Freezing Trap", false)

    -- Ticked for Freezing Trap on Cooldowns: kept, your casts heard; it shows
    -- its own until a trap is laid.
    Equal(tostring(B:SetLastTrap("cd", "Freezing Trap", true)) .. " " .. Kept() .. " " .. Heard() .. " | " .. Shows("cd", 1),
        "true cd:Freezing Trap=true true | 135834 Freezing Trap", "ticked: kept by bar and entry, casts heard, its own until one is laid")
    -- Frost Trap laid: the ticked icon shows it, at once (no frame needed);
    -- Immolation Trap's (unticked) and Frost Trap's own on Utility don't
    -- change, and its spell is still Freezing Trap's own (rank 2).
    Lay(13809)
    Equal(Shows("cd", 1) .. " | " .. Shows("cd", 2) .. " | " .. Shows("util", 1) .. " | " .. tostring(B:LastLaid()) .. " "
        .. tostring(Icon("cd", 1).spellID), "135840 Frost Trap | 135813 Immolation Trap | 135840 Frost Trap | Frost Trap 14310",
        "Frost Trap laid: the ticked icon shows it, unticked ones as they were, its spell still Freezing Trap's")
    cooldownCalls = {}
    B:RefreshAll()
    Equal(table.concat(cooldownCalls, ","), "14310,13795,3044,13809", "each icon's cooldown read for its own spell")
    -- Any other spell, or a spell ID the game keeps secret: nothing changes.
    Lay(3044)
    Lay(SECRET)
    Lay(nil)
    Equal(Shows("cd", 1) .. " " .. tostring(B:LastLaid()), "135840 Frost Trap Frost Trap",
        "Arcane Shot, a secret spell ID or none: what shows stays (and no secret touched)")
    -- Another rank's ID (the data's, not in this spellbook) lays its trap.
    Lay(14317)
    Equal(Shows("cd", 1), "135826 Explosive Trap", "Explosive Trap rank 3 laid: by its rank's ID, with the trap's own picture")
    -- Its own laid: its own again.
    Lay(1499)
    Equal(Shows("cd", 1) .. " " .. tostring(B:LastLaid()), "135834 Freezing Trap Freezing Trap", "Freezing Trap laid: its own again")
    Lay(13795)
    -- Laid out again (names shown, the bars rebuilt): still the last one.
    B:SetOption("cd", "showNames", true)
    B:Rebuild()
    Equal(Shows("cd", 1) .. " " .. tostring(S[Icon("cd", 1).label].shown), "135813 Immolation Trap true",
        "laid out again, names shown: still the trap laid last")
    local lines = {}
    B:Report(function(line) lines[#lines + 1] = line end, tostring)
    Equal(table.concat(lines, "\n"):match("1%. Freezing Trap[^\n]*"):match("| shows the trap last laid: .*$"),
        "| shows the trap last laid: Immolation Trap, heard true", "/ccm debug says which trap it shows")

    -- Frost Trap on Utility ticked too: it shows the trap laid last at once.
    B:SetLastTrap("util", "Frost Trap", true)
    Equal(Shows("util", 1) .. " " .. Kept(), "135813 Immolation Trap cd:Freezing Trap=true util:Frost Trap=true",
        "Frost Trap ticked on Utility: shows the trap laid last at once")
    -- Moved to Cooldowns 2 (an extra bar): its Utility tick goes; ticked
    -- there, the same; Cooldowns 2 removed, its tick with it.
    B:AddBar("cd")
    Equal(tostring(B:Transfer("util", "cd2", "Frost Trap")) .. " " .. Kept(), "true cd:Freezing Trap=true",
        "moved to Cooldowns 2: its Utility tick gone with it")
    Equal(tostring(B:SetLastTrap("cd2", "Frost Trap", true)) .. " " .. Shows("cd2", 1) .. " " .. Kept(),
        "true 135813 Immolation Trap cd:Freezing Trap=true cd2:Frost Trap=true", "ticked on Cooldowns 2: the same there")
    B:RemoveBar("cd2")
    Equal(Kept(), "cd:Freezing Trap=true", "Cooldowns 2 removed: its tick with it")

    -- Unticked: its own again, and with none ticked your casts aren't heard.
    B:SetLastTrap("cd", "Freezing Trap", false)
    Equal(Shows("cd", 1) .. " " .. Kept() .. " " .. Heard(), "135834 Freezing Trap none false",
        "unticked: its own again, nothing kept, casts not heard")
    -- Ticked again and taken off the bar: the tick goes with it.
    B:SetLastTrap("cd", "Freezing Trap", true)
    B:TakeOff("cd", "Freezing Trap")
    Equal(Kept() .. " " .. Heard(), "none false", "taken off: its tick gone, casts not heard")

    -- Kept over a reload, a saved tick that can't be kept dropped: a name
    -- not on the bar, not true, an aura bar's, a bar the profile hasn't, not
    -- a table. The trap laid was the last session's: each shows its own again.
    B:Assign("Freezing Trap", "cd")
    B:SetLastTrap("cd", "Freezing Trap", true)
    local profile = ns.ProfileLists()
    profile.lastTrap.cd.Ghost, profile.lastTrap.cd["Immolation Trap"] = true, "yes"
    profile.lastTrap.buff, profile.lastTrap.cd3, profile.lastTrap.util = { Thorns = true }, { ["Frost Trap"] = true }, "odd"
    Start(1, "HUNTER", ForeverEnhancedCooldownManagerDB, SPELLBOOK)
    local cd, trapAt = B:Get("cd"), nil
    for i = 1, cd.count do
        if cd.icons[i].name == "Freezing Trap" then trapAt = i end
    end
    Equal(Kept() .. " | " .. Heard() .. " | " .. Shows("cd", trapAt) .. " " .. tostring(B:LastLaid()),
        "cd:Freezing Trap=true | true | 135834 Freezing Trap nil", "reloaded: the tick kept, the rest dropped; its own until one is laid")
    Lay(13809)
    Equal(Shows("cd", trapAt), "135840 Frost Trap", "and it follows the next trap laid")
    -- Heard only while a ticked trap icon shows: not for a warrior on the
    -- same profile (Use on all) nor a hunter who hasn't learned the trap
    -- yet, though the tick is kept for when it shows; once learned, heard.
    Start(1, "WARRIOR", ForeverEnhancedCooldownManagerDB, { SPELLBOOK[6] })
    Equal(Kept() .. " | " .. Heard(), "cd:Freezing Trap=true | false", "a warrior on the same profile: no trap icon, casts not heard")
    Start(1, "HUNTER", ForeverEnhancedCooldownManagerDB, { SPELLBOOK[6] })
    Equal(Kept() .. " | " .. Heard(), "cd:Freezing Trap=true | false", "a hunter without the trap yet: casts not heard")
    Start(1, "HUNTER", ForeverEnhancedCooldownManagerDB, SPELLBOOK)
    Equal(Kept() .. " | " .. Heard(), "cd:Freezing Trap=true | true", "once it's known: heard")
    -- Your bars off: nothing heard.
    ns.SetBars(false)
    B:Rebuild()
    Equal(Heard(), "false", "your bars off: casts not heard")
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- Cooldown only, kept by bar and entry (Squirt, 25 Nov 2026: he put
-- Stormstrike on a Cooldowns bar showing buff and debuff times and its icon
-- showed its debuff's 12 seconds in place of its 8 second cooldown). Ticked
-- in a spell's own panel on a Cooldowns or Utility bar (an extra one too),
-- that icon shows its cooldown and never its buff or debuff time (the slots
-- themselves are in Tools/TestAuraContainers.lua). Off by default; only for
-- an entry on one of that bar's lists, never an aura bar's or a bar you
-- haven't. Kept by bar and entry in the profile, with nothing left once it's
-- unticked; gone with the entry, with the entry moved to another bar and
-- with the bar taken out; carried by a copy of the profile; kept over a
-- reload with the ones that can't be kept dropped, and it follows a spell
-- the game renames. /ccm debug says which icon has it. (In a function of its
-- own: the main chunk is at 200 locals.)
;(function()
    local SPELLBOOK = {
        { name = "Stormstrike", subName = "Rank 1", spellID = 17364, iconID = 132314 },
        { name = "Flame Shock", subName = "Rank 1", spellID = 8050, iconID = 135813 },
        { name = "Earth Shock", subName = "Rank 1", spellID = 8042, iconID = 136026 },
        { name = "Lightning Bolt", subName = "Rank 1", spellID = 403, iconID = 136048 },
    }
    local saved = { useBars = true, notesSeen = "dev",
        bars = { cd = { spells = { "Stormstrike", "Flame Shock" }, showAuras = true }, util = { spells = { "Lightning Bolt" } } } }
    Start(1, "SHAMAN", saved, SPELLBOOK)
    -- Every bar's ticks as the profile keeps them, or none at all.
    local function Kept()
        local sets, out = ns.ProfileLists().cooldownOnly, {}
        for _, key in ipairs(ns.ALL_BAR_KEYS) do
            local names = {}
            for name, on in pairs(type(sets) == "table" and sets[key] or {}) do names[#names + 1] = name .. "=" .. tostring(on) end
            table.sort(names)
            if #names > 0 then out[#out + 1] = key .. ":" .. table.concat(names, ",") end
        end
        return type(sets) == "table" and table.concat(out, " ") or "none"
    end

    -- Off by default, nothing kept. Turned away for a spell not on that bar,
    -- for the Debuffs bar (which shows its own debuffs' times, and has no
    -- cooldowns to show instead) though Flame Shock is on it, and for a bar
    -- you haven't added.
    B:SetAura("debuff", "Flame Shock", true)
    Equal(table.concat({ tostring(B:CooldownOnly("cd", "Stormstrike")), Kept(),
        tostring(B:SetCooldownOnly("cd", "Lightning Bolt", true)), tostring(B:SetCooldownOnly("debuff", "Flame Shock", true)),
        tostring(B:SetCooldownOnly("cd2", "Stormstrike", true)), Kept() }, " "), "false none false false false none",
        "off by default with nothing kept; turned away for a spell not on that bar, the Debuffs bar and a bar you haven't")
    B:SetAura("debuff", "Flame Shock", false)
    -- Ticked for Stormstrike on Cooldowns: kept by bar and entry, and read
    -- back for that bar alone (Utility's Lightning Bolt is its own).
    Equal(tostring(B:SetCooldownOnly("cd", "Stormstrike", true)) .. " " .. tostring(B:CooldownOnly("cd", "Stormstrike")) .. " "
        .. tostring(B:CooldownOnly("util", "Stormstrike")) .. " " .. Kept(), "true true false cd:Stormstrike=true",
        "ticked: kept by bar and entry, for that bar alone")
    -- Flame Shock ticked too, then both unticked: nothing kept, not even an
    -- empty table, so a profile from before this loads as it did.
    B:SetCooldownOnly("cd", "Flame Shock", true)
    local two = Kept()
    B:SetCooldownOnly("cd", "Flame Shock", false)
    B:SetCooldownOnly("cd", "Stormstrike", false)
    Equal(two .. " | " .. Kept() .. " " .. tostring(ns.ProfileLists().cooldownOnly), "cd:Flame Shock=true,Stormstrike=true | none nil",
        "two on one bar; unticked: nothing kept and no table left")
    -- Taken off the bar: its tick goes with it.
    B:SetCooldownOnly("cd", "Stormstrike", true)
    B:TakeOff("cd", "Stormstrike")
    Equal(Kept() .. " " .. tostring(B:CooldownOnly("cd", "Stormstrike")), "none false", "taken off the bar: its tick gone with it")
    -- Moved to Utility: its Cooldowns tick goes with it (the cooldown bars
    -- keep a spell apart), and it's ticked there on its own.
    B:Assign("Stormstrike", "cd")
    B:SetCooldownOnly("cd", "Stormstrike", true)
    B:Assign("Stormstrike", "util")
    local moved = Kept()
    B:SetCooldownOnly("util", "Stormstrike", true)
    Equal(moved .. " | " .. Kept(), "none | util:Stormstrike=true", "moved to Utility: its Cooldowns tick gone, ticked there on its own")
    -- Cooldowns 2, an extra bar: the same there, and its tick goes when the
    -- bar is taken out, leaving no table behind.
    B:AddBar("cd")
    Equal(tostring(B:Transfer("util", "cd2", "Stormstrike")) .. " " .. Kept(), "true none",
        "moved to Cooldowns 2: its Utility tick gone with it")
    B:SetCooldownOnly("cd2", "Stormstrike", true)
    local extra = Kept()
    B:RemoveBar("cd2")
    Equal(extra .. " | " .. Kept() .. " " .. tostring(ns.ProfileLists().cooldownOnly), "cd2:Stormstrike=true | none nil",
        "ticked on Cooldowns 2; the bar taken out: its tick with it, and no table left")
    -- An item's entry takes it and nothing changes: an item puts no buff or
    -- debuff on anyone, so its icon never showed a time to leave out. Its
    -- panel doesn't offer the tick (Tools/TestHelp.lua), so only an edited
    -- string could set one.
    B:Assign("Stormstrike", "cd")
    B:AddItem("cd", 5512)
    Equal(tostring(B:SetCooldownOnly("cd", "family:healthstone", true)) .. " "
        .. tostring(B:CooldownOnly("cd", "family:healthstone")), "true true",
        "an item's entry takes it: nothing to leave out, so nothing changes")
    B:SetCooldownOnly("cd", "family:healthstone", false)
    B:TakeOff("cd", "family:healthstone")
    -- A copy of the profile carries it.
    B:SetCooldownOnly("cd", "Stormstrike", true)
    local own = ns.ProfileName()
    ns.CopyProfile("Raid")
    Equal(tostring(ns.ProfileName()) .. " " .. tostring(B:CooldownOnly("cd", "Stormstrike")) .. " " .. Kept(),
        "Raid true cd:Stormstrike=true", "a copy of the profile carries it")
    ns.UseProfile(own)
    -- /ccm debug: the ticked icon's line says so, and no other does.
    local lines = {}
    B:Report(function(line) lines[#lines + 1] = line end, tostring)
    local text = table.concat(lines, "\n")
    Equal(tostring(text:match("%d%. Stormstrike[^\n]*"):find(" | cooldown only", 1, true) ~= nil) .. " "
        .. tostring(text:match("%d%. Flame Shock[^\n]*"):find("cooldown only", 1, true) ~= nil), "true false",
        "/ccm debug says which icon shows its cooldown only")

    -- Kept over a reload, with a form's own list counting (Swap with my
    -- form keeps Earth Shock on Cooldowns for one form only). The ones that
    -- can't be kept are dropped as it loads: a name no list has, one that
    -- isn't true, an aura bar's, a bar the profile hasn't, and a set that
    -- isn't a table.
    local profile = ns.ProfileLists()
    profile.forms = { [1] = { cd = { "Earth Shock" } } }
    profile.cooldownOnly.cd["Earth Shock"] = true
    profile.cooldownOnly.cd.Ghost, profile.cooldownOnly.cd["Flame Shock"] = true, "yes"
    profile.cooldownOnly.buff, profile.cooldownOnly.cd3, profile.cooldownOnly.util = { Thorns = true }, { Stormstrike = true }, "odd"
    Start(1, "SHAMAN", ForeverEnhancedCooldownManagerDB, SPELLBOOK)
    Equal(Kept() .. " | " .. tostring(B:CooldownOnly("cd", "Stormstrike")), "cd:Earth Shock=true,Stormstrike=true | true",
        "reloaded: Stormstrike's kept and a form's Earth Shock with it; the rest dropped")
    -- A warrior on the same profile (Use on all) keeps it for when the bar
    -- shows that spell again.
    Start(1, "WARRIOR", ForeverEnhancedCooldownManagerDB, { SPELLBOOK[4] })
    Equal(Kept(), "cd:Earth Shock=true,Stormstrike=true", "a warrior on the same profile: kept for when it shows again")

    -- It follows a spell the game renames (Core.lua RenameSpells): saved
    -- under Elemental Mastery with your spellbook showing Lightning
    -- Mastery, the entry and its tick both move to the new name.
    local was = named[16166]
    named[16166] = "Lightning Mastery"
    Start(1, "SHAMAN", { useBars = true, notesSeen = "dev", everyone = "Mine", profiles = { Mine = { joins = { buff = {}, debuff = {} },
        cd = { "Elemental Mastery" }, util = {}, buff = {}, debuff = {},
        cooldownOnly = { cd = { ["Elemental Mastery"] = true } } } } },
        { { name = "Lightning Mastery", subName = "Rank 1", spellID = 16166, iconID = 1 } })
    Equal(List("cd") .. " " .. Kept() .. " " .. tostring(B:CooldownOnly("cd", "Lightning Mastery")),
        "Lightning Mastery cd:Lightning Mastery=true true", "a spell the game renamed: its entry and its tick both move to the new name")
    named[16166] = was
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- Regeneration: a mage's active spell, and a troll's passive racial. A troll
-- warrior added its own (and a tauren's Endurance) before passives were
-- turned away: neither shows, on any bar, and both stay in the profile.
-- The mage's is a rune spell, gone from the data (Forever has no runes), so
-- here each load of Ranks.lua puts it back as it was (a mage's, 401417), to
-- keep a racial passive's name shared with a class's active spell covered.
local realLoadfile = loadfile
_G.loadfile = function(file, ...)
    local chunk, problem = realLoadfile(file, ...)
    if file ~= "Ranks.lua" or not chunk then return chunk, problem end
    return function(name, data)
        chunk(name, data)
        data.RANKS.Regeneration, data.SPELL_CLASSES.Regeneration = { 401417 }, "MAGE"
    end
end
local regen = { joins = { buff = {}, debuff = {} }, cd = { "Regeneration", "Endurance" }, util = {},
    buff = { "Regeneration", "Endurance" }, debuff = {} }
local savedRegen = { useBars = true, notesSeen = "dev", profiles = { Shared = regen }, everyone = "Shared",
    custom = { Regeneration = { 20555 }, Endurance = { 20550 } } }
Start(8, "WARRIOR", savedRegen)
Equal(table.concat((B:Mine("cd")), ",") .. "|" .. table.concat((B:Mine("buff")), ",") .. "|" .. B:Get("cd").count .. "|" .. B:Get("buff").count,
    "||0|0", "the troll's passive Regeneration and the tauren's Endurance show on no bar")
Equal(List("cd") .. " " .. List("buff") .. " " .. ForeverEnhancedCooldownManagerDB.custom.Regeneration[1] .. " "
    .. ForeverEnhancedCooldownManagerDB.custom.Endurance[1], "Regeneration,Endurance Regeneration,Endurance 20555 20550",
    "and stay in the profile")
w:Select("cd")
Equal(tostring((Row("Regeneration"))) .. " " .. tostring((Row("Endurance"))), "nil nil", "nor are they listed")
w:Hide()
-- A human mage on the same profile: Regeneration is its own active spell.
Start(1, "MAGE", savedRegen, { { name = "Regeneration", spellID = 401417, iconID = 5 } })
Equal(table.concat((B:Mine("cd")), ",") .. " " .. B:Get("cd").count .. " " .. B:Get("cd").icons[1].spellID,
    "Regeneration 1 401417", "the mage's own Regeneration shows; the tauren's Endurance doesn't")
-- The troll's passive Regeneration dragged in is turned away, though the
-- mage's Regeneration is in the spellbook; the mage's own goes on.
w:Select("util")
cursor = { "spell", 1, "spell", 20555 }
Equal(Drop(page.tray) .. " " .. List("util"), "Regeneration is passive, so there's nothing to track. ",
    "the troll's Regeneration, turned away by its own ID")
cursor = { "spell", 1, "spell", 401417 }
Equal(Drop(page.tray) .. " " .. List("util"), "Added Regeneration to Utility. Regeneration", "the mage's own Regeneration goes on")
w:Hide()

-- A priest where a troll saved its passive Regeneration: the mage's
-- Regeneration (a heal over time a mage can put on you), by its ID, is
-- judged by that ID. The Buffs page's search offers it and it goes on,
-- remembered with the troll's, so it shows, lit by the mage's, and stays off
-- the priest's Cooldowns bar (a mage's spell). Already on the Buffs bar, it
-- shows at once; a full bar leaves what was remembered as it was.
do
local function SharedRegen(buff, util)
    return { useBars = true, notesSeen = "dev", everyone = "Shared", custom = { Regeneration = { 20555 } },
        profiles = { Shared = { joins = { buff = {}, debuff = {} }, cd = { "Regeneration" }, util = util or {},
            buff = buff or {}, debuff = {} } } }
end
Start(1, "PRIEST", SharedRegen())
w:Select("buff")
Search("20555")
Equal(tostring((Other("20555"))), "nil", "the troll's Regeneration isn't offered by its ID")
Search("401417")
Equal(Other("401417") ~= nil, true, "the mage's is")
Other("401417").check:Click()
Equal(S[w.note].text .. " " .. table.concat(ForeverEnhancedCooldownManagerDB.custom.Regeneration, ",") .. " "
    .. table.concat((B:Mine("buff")), ",") .. " " .. tostring((B:Get("buff").slotIDs[1] or {})[401417]) .. " "
    .. table.concat((B:Mine("cd")), ","), "Added Regeneration to Buffs. 20555,401417 Regeneration true ",
    "added, remembered with the troll's, shown and lit by the mage's; not on the priest's Cooldowns bar")
Search("")
w:Hide()
Start(1, "PRIEST", SharedRegen({ "Regeneration" }))
Equal(table.concat((B:Mine("buff")), ","), "", "the troll's alone on the Buffs bar doesn't show")
-- Held over the bar first, the footer says it goes on (it shows now), not
-- that it's there already.
ok, said = B:CanAdd("buff", "401417")
Equal(tostring(ok) .. " " .. said .. " " .. table.concat(ForeverEnhancedCooldownManagerDB.custom.Regeneration, ","),
    "true Drop to add Regeneration to Buffs. 20555", "held over the Buffs bar: it goes on, and nothing is remembered yet")
ok, said = B:Add("buff", "401417")
Equal(tostring(ok) .. " " .. said .. " " .. table.concat((B:Mine("buff")), ",") .. " " .. B:Get("buff").count,
    "true Added Regeneration to Buffs. Regeneration 1", "given the mage's ID, it shows at once")
w:Hide()
local filler = {}
for i = 1, 40 do filler[i] = "Filler " .. i end
Start(1, "PRIEST", SharedRegen(nil, filler))
ok = B:Add("util", "401417")
Equal(tostring(ok) .. " " .. table.concat(ForeverEnhancedCooldownManagerDB.custom.Regeneration, ","), "false 20555",
    "a full bar: nothing remembered")
w:Hide()
end
_G.loadfile = realLoadfile

-- Totem buffs: the game marks them passive, but they come and go on everyone
-- near the totem. By its ID one goes on the Buffs bar, lit by itself and its
-- other ranks (one aura in several IDs, ns.AURA_FAMILIES), and the game data
-- decides (the game isn't asked). The Cooldowns bar says where it goes.
-- Saved ones show.
Start(2, "WARRIOR")
says[25362], says[8836], says[5677] = false, false, false
w:Select("buff")
Search("25362")
Equal(Other("25362") ~= nil, true, "the Buffs page's search offers Strength of Earth by its buff's ID")
w:Select("cd")
Search("25362")
Equal(tostring((Other("25362"))), "nil", "the Cooldowns page's doesn't")
Search("")
ok, said = B:Add("buff", "25362")
Equal(tostring(ok) .. " " .. said .. " " .. table.concat(ns.Spells:Find("Strength of Earth").ids, ",") .. " "
    .. tostring((B:Get("buff").slotIDs[1] or {})[25362]) .. " " .. #asks,
    "true Added Strength of Earth to Buffs. 25362,8076,8162,8163,10441 true 0", "on the Buffs bar, lit by itself and its other ranks")
ok, said = B:Add("cd", "8836")
Equal(tostring(ok) .. " " .. said, "false Grace of Air is passive. Only its buff can be tracked, on the Buffs bar.",
    "not on the Cooldowns bar")
w:Hide()
Start(2, "WARRIOR", { useBars = true, notesSeen = "dev", everyone = "Shared",
    custom = { ["Strength of Earth"] = { 25362 }, ["Mana Spring"] = { 5677 } },
    profiles = { Shared = { joins = { buff = {}, debuff = {} }, cd = {}, util = {},
        buff = { "Strength of Earth", "Mana Spring" }, debuff = {} } } })
says[25362], says[5677] = false, false
B:Changed()
Equal(table.concat((B:Mine("buff")), ",") .. " " .. B:Get("buff").count .. " " .. tostring((B:Get("buff").slotIDs[1] or {})[25362])
    .. " " .. tostring((B:Get("buff").slotIDs[2] or {})[5677]) .. " " .. #asks, "Strength of Earth,Mana Spring 2 true true 0",
    "saved totem buffs show")
w:Hide()

-- A totem's buff lights its totem's icon on the Buffs bar (a player's report),
-- and a weapon enchant sits on the weapon, so the addon reads your hands and
-- draws its spot itself.
;(function()
    Start(2, "SHAMAN", { useBars = true, notesSeen = "dev", everyone = "Shared",
        custom = { ["Strength of Earth Totem"] = { 8075 }, ["Rockbiter Weapon"] = { 8017 }, ["Searing Totem"] = { 3599 } },
        profiles = { Shared = { joins = { buff = {}, debuff = {} }, cd = {}, util = {},
            buff = { "Strength of Earth Totem", "Rockbiter Weapon", "Searing Totem" }, debuff = {} } } })
    B:Changed()
    local buff = B:Get("buff")
    local Sorted = function(set)
        local keys = {}
        for id in pairs(set) do keys[#keys + 1] = id end
        table.sort(keys)
        return table.concat(keys, ",")
    end
    Equal(Sorted(buff.slotIDs[1]), "8075,8076,8160,8161,8162,8163,10441,10442,25361,25362",
        "a totem's icon lights for its buff, every rank")
    Equal(Sorted(buff.slotIDs[3]), "3599,6363,6364,6365,10437,10438", "a totem that gives no buff has only its own")
    Equal(tostring(buff.imbues[1]) .. " " .. tostring(buff.imbues[2] ~= nil) .. " " .. tostring(buff.imbues[2] and buff.imbues[2][1663]),
        "nil true true", "only the weapon enchant is one, with every rank's enchant")

    -- Nothing on the weapon: a packed bar has no spot for it.
    local onHand, left = nil, 1800000
    _G.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
        if slot == 16 and onHand then return { enchantID = onHand, remainingTimeMs = left, hasExpirationTime = true } end
        return nil
    end }
    local item = _G.C_Item
    _G.C_Item = nil
    local holder = buff.holders[2]
    local Change = function()
        Fire("UNIT_INVENTORY_CHANGED", "player")
        NextFrame(B)
    end
    Change()
    Equal(tostring(holder:IsShown()) .. " " .. tostring(buff.up[2]), "false false", "packed and off the weapon: no spot")

    -- Rockbiter goes on: its spot shows lit, with its time left.
    onHand = 29
    Change()
    Equal(tostring(holder:IsShown()) .. " " .. tostring(buff.up[2]) .. " " .. tostring(holder.enchantLit), "true true true", "on the weapon: its spot shows")
    Equal(tostring(S[holder.icon].desaturated), "false", "lit, not greyed")
    Equal(Last(holder.enchant.cooldown, "SetCooldown", 2), 1800, "its time left on the sweep")

    -- The whole row is centred, with the packed icons up beside it counted:
    -- a buff coming up moves the row half a step left, and going, back.
    local alone, step = buff.leadX, ns.IconSize(buff.data) + buff.data.spacing
    PlayerAuras[25362] = true
    Fire("UNIT_AURA", "player")
    NextFrame(B)
    Equal(tostring(buff.up[1]) .. " " .. (alone - buff.leadX), "true " .. (step / 2), "centred with the totem's buff up")
    PlayerAuras[25362] = nil
    Fire("UNIT_AURA", "player")
    NextFrame(B)
    Equal(tostring(buff.up[1]) .. " " .. tostring(buff.leadX == alone), "false true", "and back as it goes")

    -- Another shaman's enchant isn't this one.
    onHand = 5
    Change()
    Equal(tostring(holder:IsShown()), "false", "Flametongue on the weapon doesn't light Rockbiter")

    -- A secret answer in a fight keeps what was read: the time runs on.
    onHand = 29
    Change()
    Equal(tostring(holder.enchantLit), "true", "back on")
    local answer = C_PaperDollInfo.GetTemporaryEnchantmentInfo
    C_PaperDollInfo.GetTemporaryEnchantmentInfo = function() return SECRET end
    Change()
    Equal(tostring(holder.enchantLit), "true", "the game won't say: still as last read")
    C_PaperDollInfo.GetTemporaryEnchantmentInfo = answer

    -- Off again: its spot goes, and the slot it held isn't left lit.
    onHand = nil
    Change()
    Equal(tostring(holder:IsShown()) .. " " .. tostring(holder.enchantLit), "false false", "gone with the enchant")

    -- The older call answers where the others are gone.
    _G.C_PaperDollInfo = nil
    local oldCall = _G.GetWeaponEnchantInfo
    _G.GetWeaponEnchantInfo = function() return true, 600000, 0, 283, false, 0, 0, 0 end
    Change()
    Equal(tostring(buff.up[2]), "false", "Windfury isn't Rockbiter, by the older call too")
    _G.GetWeaponEnchantInfo = function() return true, 600000, 0, 29, false, 0, 0, 0 end
    Change()
    Equal(tostring(buff.up[2]) .. " " .. tostring(holder:IsShown()), "true true", "the older call lights it")
    _G.GetWeaponEnchantInfo = oldCall
    _G.C_Item = item
    Equal(#printed, 0, "no errors from weapon enchants")
end)()

-- Two weapon enchants joined into one icon show the one that's on (a
-- player's report, 2 Jan 2027: Flametongue joined with Rockbiter showed
-- Flametongue's icon with Rockbiter on, and the other way round), and the
-- first's again with neither on.
;(function()
    local onHand
    local doll = { GetTemporaryEnchantmentInfo = function(slot)
        if slot == 16 and onHand then return { enchantID = onHand, remainingTimeMs = 1800000, hasExpirationTime = true } end
        return nil
    end }
    for _, order in ipairs({ { "Flametongue Weapon", "Rockbiter Weapon" }, { "Rockbiter Weapon", "Flametongue Weapon" } }) do
        onHand = nil
        Start(2, "SHAMAN", { useBars = true, notesSeen = "dev", everyone = "Shared",
            profiles = { Shared = { joins = { buff = { [order[2]] = true }, debuff = {} }, cd = {}, util = {},
                buff = order, debuff = {} } } }, {
            { name = "Rockbiter Weapon", spellID = 8017, iconID = 136086 },
            { name = "Flametongue Weapon", spellID = 8024, iconID = 135814 },
        })
        B:Changed()
        local held, heldItem = _G.C_PaperDollInfo, _G.C_Item
        _G.C_PaperDollInfo, _G.C_Item = doll, nil
        local buff = B:Get("buff")
        local holder = buff.holders[1]
        local Icon = function(name) return ns.Spells:Find(name).icon end
        Equal(buff.count .. " " .. tostring(Icon("Flametongue Weapon") ~= Icon("Rockbiter Weapon")), "1 true",
            "joined: one icon, and the two spells' own differ")
        for _, each in ipairs({ { 29, "Rockbiter Weapon" }, { 5, "Flametongue Weapon" }, { 503, "Rockbiter Weapon" } }) do
            onHand = each[1]
            Fire("UNIT_INVENTORY_CHANGED", "player")
            NextFrame(B)
            Equal(tostring(holder.enchantLit) .. " " .. tostring(S[holder.icon].texture) .. " " .. tostring(S[holder.label].text),
                "true " .. tostring(Icon(each[2])) .. " " .. each[2], each[2] .. " on, " .. order[1] .. " first: its own icon and name")
        end
        onHand = nil
        Fire("UNIT_INVENTORY_CHANGED", "player")
        NextFrame(B)
        Equal(tostring(holder.enchantLit) .. " " .. tostring(S[holder.icon].texture), "false " .. tostring(Icon(order[1])),
            "neither on: the first's icon again")
        _G.C_PaperDollInfo, _G.C_Item = held, heldItem
    end
    Equal(#printed, 0, "no errors from joined weapon enchants")
end)()

-- Your bars or Blizzard's, not both: Blizzard's Cooldown Manager goes off as
-- your bars are turned on, and back on as they're turned off if that's what
-- turned it off. Only at that click.
;(function()
    local Manager = function() return C_CVar.GetCVarBool("cooldownViewerEnabled") end
    Start(2, "WARRIOR", { notesSeen = "dev" })
    C_CVar.SetCVar("cooldownViewerEnabled", "1")
    Equal(tostring(B:Enabled()) .. " " .. tostring(Manager()), "false true", "bars off, Blizzard's on: nothing changed at login")
    Equal(ns.SetBars(true), "Your bars are on and Blizzard's Cooldown Manager is off. Reload to finish (Look page, or /reload).", "it says so")
    Equal(tostring(B:Enabled()) .. " " .. tostring(Manager()) .. " " .. tostring(ns.NeedsReload()), "true false true", "bars on, Blizzard's off, a reload asked for")
    Equal(ns.SetBars(false), "Your bars are off and Blizzard's Cooldown Manager is back on. Reload to finish (Look page, or /reload).", "untick says so")
    Equal(tostring(B:Enabled()) .. " " .. tostring(Manager()), "false true", "bars off, Blizzard's back")
    -- Off by your own hand already: left off, and not turned on by you unticking.
    C_CVar.SetCVar("cooldownViewerEnabled", "0")
    Equal(tostring(ns.SetBars(true)) .. " " .. tostring(ns.SetBars(false)) .. " " .. tostring(Manager()), "nil nil false", "yours to keep off")
    -- A fight: the game's settings aren't touched, and it says where to go.
    C_CVar.SetCVar("cooldownViewerEnabled", "1")
    local fight = _G.InCombatLockdown
    _G.InCombatLockdown = function() return true end
    Equal(ns.SetBars(true), "Your bars are on. Blizzard's Cooldown Manager is still on: Options > Gameplay > Advanced Options turns it off.", "in a fight it stays")
    Equal(tostring(Manager()), "true", "still on")
    _G.InCombatLockdown = fight
    w:Hide()
    -- Bars already on at login: nothing's changed behind your back.
    Start(2, "WARRIOR", { useBars = true, notesSeen = "dev" })
    C_CVar.SetCVar("cooldownViewerEnabled", "1")
    B:Changed()
    Equal(tostring(B:Enabled()) .. " " .. tostring(Manager()), "true true", "already on: left as they are")
    w:Hide()
end)()

-- A shaman's totems and weapon enchants are sections of their own on the
-- lists, after the spellbook's lines, each in the order it came.
;(function()
    Start(2, "SHAMAN", nil, {
        { name = "Grounding Totem", spellID = 8177, iconID = 1 },
        { name = "Lightning Shield", spellID = 324, iconID = 2 },
        { name = "Rockbiter Weapon", spellID = 8017, iconID = 3 },
        { name = "Searing Totem", spellID = 3599, iconID = 4 },
        { name = "Totemic Recall", spellID = 36936, iconID = 5 },
        { name = "Windfury Weapon", spellID = 8232, iconID = 6 },
    })
    local order = {}
    for _, entry in ipairs(ns.Spells:Fresh()) do
        if ({ ["Grounding Totem"] = 1, ["Lightning Shield"] = 1, ["Rockbiter Weapon"] = 1, ["Searing Totem"] = 1,
            ["Totemic Recall"] = 1, ["Windfury Weapon"] = 1 })[entry.name] then
            order[#order + 1] = entry.name .. ":" .. entry.line
        end
    end
    local general = ns.Spells:Find("Lightning Shield").line
    Equal(table.concat(order, ", "), "Lightning Shield:" .. general .. ", Totemic Recall:" .. general
        .. ", Grounding Totem:Totems, Searing Totem:Totems, Rockbiter Weapon:Weapon enchants, Windfury Weapon:Weapon enchants",
        "totems together, then weapon enchants, after the spellbook's own")
    w:Hide()
end)()

-- Forever's weapon enchants from build 70790's data: the warlock's stones
-- and the scrolls' imbues, each imbue with its own spell (found by name:
-- Spells.lua). The poisons whose maker has a numeral (Wound Poison II) count
-- as the family too, though what it puts on goes by the plain name.
;(function()
    local enchants = ns.WEAPON_ENCHANTS
    local function IDs(name) return enchants[name] and table.concat(enchants[name], ",") or "none" end
    Equal(IDs("Firestone") .. " | " .. IDs("Spellstone") .. " | " .. IDs("Imbue Flame") .. " | " .. IDs("Imbue Chillknife")
        .. " | " .. IDs("Imbue Striking") .. " | " .. IDs("Wound Poison") .. " | " .. IDs("Wound Poison IV") .. " | "
        .. IDs("Crippling Poison II") .. " | " .. IDs("Tyler Test Imbue") .. " | " .. IDs("Instant Toxin"),
        "1803,1823,1824,1825 | 8059,8060,8061 | 8713 | 8698 | 8708 | 703,704,705,706 | 703,704,705,706 | 22,603 | none | none",
        "every stone's enchant, each imbue's, every rank's poison; no test imbue, no NPC's")
    Equal(tostring(rawequal(enchants["Wound Poison"], enchants["Wound Poison III"])) .. " "
        .. tostring(rawequal(enchants["Crippling Poison"], enchants["Crippling Poison II"])) .. " " .. IDs("Wound Poison V"),
        "true true none", "one family per poison, and no rank past its last")
    local imbues, spells = 0, 0
    for name in pairs(enchants) do
        if name:find("^Imbue ") then imbues = imbues + 1 end
    end
    for name in pairs(ns.IMBUE_SPELLS) do
        if enchants[name] then spells = spells + 1 end
    end
    Equal(imbues .. " " .. spells .. " " .. ns.IMBUE_SPELLS["Imbue Flame"] .. " " .. ns.IMBUE_SPELLS["Imbue Lesser Flame"] .. " "
        .. ns.IMBUE_SPELLS["Imbue Chillknife"] .. " " .. tostring(ns.IMBUE_SPELLS["Tyler Test Imbue"]),
        "15 15 1302304 1295720 1296225 nil", "all 15 imbues, each with its spell")
end)()

-- Arcane Blast's stacks (furiant, 31 Dec 2026): a debuff on you the game won't
-- let an addon pick out by ID, so counted from your casts: an entry for a
-- mage who knows any rank, Buffs bar only, lit with the count and 15 seconds
-- from the first cast, at most 4.
;(function()
    Start(40, "MAGE", nil, {
        { name = "Arcane Blast", subName = "Rank 5", spellID = 1239700, iconID = 135735 },
        { name = "Frostbolt", subName = "Rank 1", spellID = 116, iconID = 135846 },
    })
    local entry = ns.Spells:Find("Arcane Blast's stacks")
    Equal(tostring(entry and entry.kind) .. " " .. tostring(entry and entry.stacks) .. " " .. tostring(entry and entry.line == ns.Spells:Find("Arcane Blast").line),
        "enchant true true", "an entry once Arcane Blast is known, listed with it")
    w:Select("cd")
    Equal(tostring(Row("Arcane Blast's stacks") ~= nil) .. " " .. tostring((B:Add("cd", "Arcane Blast's stacks"))), "false false", "not on Cooldowns")
    w:Select("buff")
    local row = Row("Arcane Blast's stacks")
    Equal(tostring(row ~= nil), "true", "listed on Buffs")
    row.check:Click()
    w:Hide()
    B:Changed()
    local buff = B:Get("buff")
    Equal(tostring(buff.imbues[1] and buff.imbues[1].stacks), "true", "its spot counts the stacks")
    local function Cast(id)
        Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-0-0-0", id)
        NextFrame(B)
    end
    local holder = buff.holders[1]
    Equal(tostring(holder.enchantLit), "false", "dark before a cast")
    local start = clock
    Cast(1239700)
    Equal(tostring(holder.enchantLit) .. " " .. tostring(S[holder.enchant.count].text) .. " " .. tostring(Last(holder.enchant.cooldown, "SetCooldown", 2)),
        "true 1 15", "one cast: lit, 1, 15 seconds")
    Cast(116)
    Equal(S[holder.enchant.count].text, "1", "Frostbolt doesn't count")
    clock = start + 5
    for _ = 1, 5 do Cast(1239700) end
    Equal(tostring(S[holder.enchant.count].text) .. " " .. tostring(Last(holder.enchant.cooldown, "SetCooldown", 1)),
        "4 " .. tostring(start), "at most 4, timed from the first cast")
    clock = start + 16
    B:EnchantsChanged()
    Equal(tostring(holder.enchantLit) .. " " .. tostring(S[holder.enchant.count].text), "false ", "run out: dark, no count")
    Cast(1239700)
    Equal(S[holder.enchant.count].text, "1", "a cast after: 1 again")
    clock = start
end)()

-- A warlock's Firestone and Spellstone go on the weapon from the bag: each
-- is an entry in the Weapon enchants section once any rank of the spell
-- that makes it is known, for the Buffs bar only, lit by any of its stones.
;(function()
    Start(2, "WARLOCK", nil, {
        { name = "Create Firestone", subName = "Rank 2", spellID = 17951, iconID = 134085 },
        { name = "Shadow Bolt", subName = "Rank 1", spellID = 686, iconID = 7 },
    })
    local function Order()
        local order = {}
        for _, entry in ipairs(ns.Spells:Fresh()) do
            if ({ ["Create Firestone"] = 1, ["Create Spellstone"] = 1, ["Shadow Bolt"] = 1, Firestone = 1, Spellstone = 1 })[entry.name] then
                order[#order + 1] = entry.name .. ":" .. entry.line
            end
        end
        return table.concat(order, ", ")
    end
    local general = ns.Spells:Find("Shadow Bolt").line
    Equal(Order(), "Create Firestone:" .. general .. ", Shadow Bolt:" .. general .. ", Firestone:Weapon enchants",
        "Firestone under Weapon enchants with a rank of Create Firestone known; no Spellstone without its spell")
    local stone = ns.Spells:Find("Firestone")
    Equal(stone.kind .. " " .. stone.icon .. " " .. stone.spellID .. " " .. table.concat(stone.ids, ",") .. " " .. #stone.lower,
        "enchant 134085 17945 758,17945,17947,17949 0", "the stones' icon, the known rank's stone, every stone's spell, no ranks")
    Equal(tostring(ns.Spells:ForMe("Firestone", "buff")) .. " " .. tostring(ns.Spells:KnowsID(758)), "true false",
        "yours, though the stone's spell isn't in your spellbook")
    -- Only on the Buffs bar: not listed, nor taken, on a cooldown bar or Debuffs.
    w:Select("cd")
    Equal(tostring(Row("Firestone") ~= nil), "false", "not listed on Cooldowns")
    local ok, said = B:Add("cd", "Firestone")
    Equal(tostring(ok) .. " " .. tostring(said), "false Firestone only goes on the Buffs bar, where it lights while it's on your weapon.",
        "nor taken there")
    w:Select("debuff")
    Equal(tostring(Row("Firestone") ~= nil) .. " " .. tostring((B:Add("debuff", "Firestone"))), "false false", "nor on Debuffs")
    w:Select("buff")
    local row = Row("Firestone")
    Equal(tostring(row ~= nil), "true", "listed on Buffs")
    row.check:Click()
    Equal(List("buff") .. " " .. tostring(ns.CustomSpells().Firestone), "Firestone nil", "ticked onto Buffs, by its name alone")
    w:Hide()
    B:Changed()
    local buff = B:Get("buff")
    Equal(tostring(buff.imbues[1] and buff.imbues[1][1803]) .. " " .. tostring(buff.imbues[1] and buff.imbues[1][1825])
        .. " " .. tostring(buff.imbues[1] and buff.imbues[1][8059]), "true true nil", "lit by any Firestone, not a Spellstone")
    local onHand
    _G.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
        if slot == 16 and onHand then return { enchantID = onHand, remainingTimeMs = 3600000, hasExpirationTime = true } end
        return nil
    end }
    local function Change()
        Fire("UNIT_INVENTORY_CHANGED", "player")
        NextFrame(B)
    end
    onHand = 1824
    Change()
    local holder = buff.holders[1]
    Equal(tostring(holder:IsShown()) .. " " .. tostring(buff.up[1]) .. " " .. tostring(holder.enchantLit), "true true true",
        "a Greater Firestone on the weapon lights it")
    Equal(Last(holder.enchant.cooldown, "SetCooldown", 2), 3600, "with its time left")
    onHand = 8059
    Change()
    Equal(tostring(holder:IsShown()) .. " " .. tostring(holder.enchantLit), "false false", "a Spellstone on it doesn't")
    _G.C_PaperDollInfo = nil
    Equal(#printed, 0, "no errors")

    -- Create Spellstone known too: Spellstone after Firestone, at its own rank.
    Start(2, "WARLOCK", nil, {
        { name = "Create Firestone", subName = "Rank 1", spellID = 6366, iconID = 134085 },
        { name = "Create Spellstone", subName = "Rank 3", spellID = 17728, iconID = 134131 },
        { name = "Shadow Bolt", subName = "Rank 1", spellID = 686, iconID = 7 },
    })
    Equal(Order(), "Create Firestone:" .. general .. ", Create Spellstone:" .. general .. ", Shadow Bolt:" .. general
        .. ", Firestone:Weapon enchants, Spellstone:Weapon enchants", "both stones, each once its maker is known")
    stone = ns.Spells:Find("Spellstone")
    Equal(stone.icon .. " " .. stone.spellID .. " " .. ns.Spells:Find("Firestone").spellID, "134131 1237159 758",
        "each at the rank of its maker you know")
    w:Hide()

    -- Another class on the profile passes over the stone, which stays for the warlock.
    Start(2, "ROGUE", { useBars = true, notesSeen = "dev", everyone = "Shared",
        profiles = { Shared = { joins = { buff = {}, debuff = {} }, cd = {}, util = {}, buff = { "Firestone" }, debuff = {} } } })
    B:Changed()
    Equal(tostring(ns.Spells:Find("Firestone")) .. " " .. table.concat((B:Mine("buff")), ",") .. "|" .. List("buff"), "nil |Firestone",
        "a rogue has no Firestone; it stays in the profile")
    w:Hide()
end)()

-- A scroll's imbue goes on the Buffs bar by its name, searched or typed in
-- any case (the game only finds names you know, so the addon knows these),
-- or by its ID, and lights by its own enchant beside a rogue's poison. It's
-- the Buffs bar's alone, like a stone: not offered nor taken on Cooldowns or
-- Debuffs, by name or ID, nor moved there once on.
;(function()
    Start(2, "ROGUE", nil, {
        { name = "Instant Poison", spellID = 8681, iconID = 132273 },
        { name = "Sinister Strike", subName = "Rank 1", spellID = 1752, iconID = 8 },
    })
    named[1302304], named[1302307] = "Imbue Flame", "Imbue Quickening"
    local offered = 0
    for _, item in ipairs(ns.Spells:Suggest("imbue", 50)) do
        if item.name:find("^Imbue ") then offered = offered + 1 end
    end
    local first = ns.Spells:Suggest("imbue fl")[1]
    Equal(offered .. " " .. tostring(first and first.name) .. " " .. tostring(first and first.spellID), "15 Imbue Flame 1302304",
        "every imbue suggested by name, with its spell")
    local name, ids = ns.Spells:Resolve("imbue FLAME")
    Equal(tostring(name) .. " " .. table.concat(ids or {}, ","), "Imbue Flame 1302304", "typed in any case, found by its spell")
    w:Select("cd")
    Search("imbue")
    Equal(tostring(Other("Imbue Flame") ~= nil) .. " " .. tostring(B:WouldShow("cd", "Imbue Flame")), "false false",
        "not offered on Cooldowns")
    Search("")
    local ok, said = B:Add("cd", "Imbue Flame")
    Equal(tostring(ok) .. " " .. tostring(said), "false Imbue Flame only goes on the Buffs bar, where it lights while it's on your weapon.",
        "nor taken there by name")
    Equal(tostring((B:Add("cd", "1302304"))) .. " " .. tostring((B:Add("debuff", "Imbue Flame"))) .. " "
        .. tostring(List("cd"):find("Imbue") ~= nil or List("debuff"):find("Imbue") ~= nil), "false false false",
        "nor by its ID, nor on Debuffs")
    w:Select("buff")
    Search("imbue")
    local other = Other("Imbue Flame")
    Equal(tostring(other ~= nil), "true", "offered on Buffs")
    other.check:Click()
    Equal(List("buff") .. " | " .. table.concat(ns.CustomSpells()["Imbue Flame"] or {}, ",") .. " | " .. S[w.note].text,
        "Imbue Flame | 1302304 | Added Imbue Flame to Buffs.", "ticked: on Buffs, remembered by its spell")
    Search("")
    ok, said = B:Add("buff", "1302307")
    Equal(tostring(ok) .. " " .. tostring(said) .. " | " .. List("buff"), "true Added Imbue Quickening to Buffs. | Imbue Flame,Imbue Quickening",
        "or by its ID")
    local added = ns.Spells:Find("Imbue Flame")
    Equal(added.kind .. " " .. added.line, "enchant Added", "listed under Added, the Buffs bar's alone")
    w:Select("cd")
    Equal(tostring(Row("Imbue Flame") ~= nil), "false", "so not listed on Cooldowns once added")
    ok, said = B:Transfer("buff", "cd", "Imbue Flame")
    Equal(tostring(ok) .. " " .. tostring(said) .. " | " .. List("buff"),
        "false Imbue Flame only goes on the Buffs bar, where it lights while it's on your weapon. | Imbue Flame,Imbue Quickening",
        "nor moved there")
    w:Select("buff")
    Equal(B:Add("buff", "Instant Poison"), true, "a rogue's poison beside them")
    w:Hide()
    B:Changed()
    local buff = B:Get("buff")
    Equal(tostring(buff.imbues[1] and buff.imbues[1][8713]) .. " " .. tostring(buff.imbues[2] and buff.imbues[2][8712]) .. " "
        .. tostring(buff.imbues[3] and buff.imbues[3][325]), "true true true", "each lit by its own enchant")
    local onHand
    _G.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
        if slot == 17 and onHand then return { enchantID = onHand, remainingTimeMs = 1800000, hasExpirationTime = true } end
        return nil
    end }
    onHand = 8713
    Fire("UNIT_INVENTORY_CHANGED", "player")
    NextFrame(B)
    Equal(tostring(buff.holders[1].enchantLit) .. " " .. tostring(buff.holders[2].enchantLit) .. " " .. tostring(buff.holders[3].enchantLit),
        "true false false", "Imbue Flame on the off hand lights its own icon only")
    onHand = 325
    Fire("UNIT_INVENTORY_CHANGED", "player")
    NextFrame(B)
    Equal(tostring(buff.holders[1].enchantLit) .. " " .. tostring(buff.holders[3].enchantLit), "false true", "and Instant Poison III the poison")
    _G.C_PaperDollInfo = nil
    named[1302304], named[1302307] = nil, nil
    Equal(#printed, 0, "no errors")
end)()

-- The buff a consumable puts on you goes on the Buffs bar by its name (a
-- player's ask, 25 Nov 2026: typing "elixir" or "mongoose" in the add box
-- found nothing, only the ID did). Nobody casts one, and the game finds no
-- name for a buff that isn't on you, so the names come from the game data
-- (ns.ITEM_BUFFS): offered while typing, after your own spells of a like
-- name, each with the icon of the buff it puts on. Typed or searched in any
-- case, or by its ID, it lands on the one entry. It's the Buffs bar's alone,
-- like a scroll's imbue: not offered nor taken on Cooldowns, Utility or
-- Debuffs, by name or by ID.
;(function()
    Start(2, "HUNTER", nil, {
        { name = "Mongoose Bite", subName = "Rank 1", spellID = 1495, iconID = 132206 },
        { name = "Aimed Shot", subName = "Rank 1", spellID = 19434, iconID = 135130 },
    })
    named[17538] = "Elixir of the Mongoose"
    -- The data: each name with one spell ID, and no name the spells, the
    -- passives or the weapon enchants have, so none is offered twice. A use
    -- that leaves no buff on you (a potion that only heals) isn't in it.
    local count, numbers, clash = 0, 0, {}
    for name, id in pairs(ns.ITEM_BUFFS) do
        count = count + 1
        if type(id) == "number" then numbers = numbers + 1 end
        if ns.RANKS[name] or ns.PASSIVES[name] or ns.IMBUE_SPELLS[name] or ns.WEAPON_ENCHANTS[name] then
            clash[#clash + 1] = name
        end
    end
    Equal(count .. " " .. numbers .. " " .. (#clash > 0 and table.concat(clash, ",") or "none") .. " "
        .. ns.ITEM_BUFFS["Elixir of the Mongoose"] .. " " .. ns.ITEM_BUFFS["Flask of the Titans"] .. " "
        .. tostring(ns.ITEM_BUFFS["Healing Potion"]), "235 235 none 17538 17626 nil",
        "235 consumable buffs, a spell ID each, no name of a spell, a passive or a weapon enchant; no plain healing potion")
    -- Where several consumables give a buff of one name, the rest join the ID
    -- it's kept under (ns.NAME_AURAS), so one icon lights whichever you used:
    -- the greater potion's Fire Protection as well as the potion's, every
    -- soulstone's. Left out of the names: one a pet gives under that name
    -- (the imp's Fire Shield, the succubus's Lesser Invisibility, which the
    -- pet's own lists offer), and one the game marks as a debuff (Dreamless
    -- Sleep stuns you while it heals; the Buffs bar reads helpful auras only,
    -- so it could never light for it). Each is an aura no one learns as well
    -- (ns.AURA_ONLY), so Clear takes one a profile ticked on a cooldown bar
    -- before this.
    Equal(ns.ITEM_BUFFS["Fire Protection"] .. " " .. table.concat(ns.NAME_AURAS["Fire Protection"] or {}, ",") .. " | "
        .. table.concat(ns.NAME_AURAS["Soulstone Resurrection"] or {}, ",") .. " | "
        .. tostring(ns.ITEM_BUFFS["Fire Shield"]) .. " " .. tostring(ns.ITEM_BUFFS["Lesser Invisibility"]) .. " "
        .. tostring(ns.ITEM_BUFFS["Dreamless Sleep"]) .. " " .. tostring(ns.ITEM_BUFFS["Poison Mushroom"]) .. " | "
        .. tostring(ns.AURA_ONLY[17538]),
        "7233 17543 | 20762,20763,20764,20765 | nil nil nil nil | true",
        "both fire protection potions under the one name, every soulstone's; no pet's buff, no sleep potion and no"
            .. " poisoning; an aura no one learns")
    local hit = ns.Spells:Suggest("mongoose", 50)
    Equal(#hit .. " | " .. hit[1].name .. " " .. hit[1].tier .. " | " .. hit[2].name .. " " .. hit[2].spellID .. " " .. hit[2].tier,
        "2 | Mongoose Bite 1 | Elixir of the Mongoose 17538 5",
        "your own Mongoose Bite first, then the elixir, by the ID of the buff it puts on")
    local flasks = {}
    for _, item in ipairs(ns.Spells:Suggest("flask", 50)) do flasks[#flasks + 1] = item.name .. " " .. item.spellID end
    Equal(table.concat(flasks, ", "), "Flask of Natural Accuracy 1293740, Flask of Natural Aggression 1293741, "
        .. "Flask of Natural Precision 1293742, Flask of the Titans 17626", "every flask by name, each with its own buff")
    local elixirs = {}
    for _, item in ipairs(ns.Spells:Suggest("elixir", 8)) do elixirs[#elixirs + 1] = item.name end
    Equal(#elixirs .. " " .. elixirs[1] .. " to " .. elixirs[8], "8 Elixir of Brute Force to Elixir of Endless Mana",
        "elixir offers the eight that start with it, alphabetically, so a few more letters finds the one you want")
    local name, ids, given = ns.Spells:Resolve("elixir of THE mongoose", "buff")
    Equal(tostring(name) .. " " .. table.concat(ids or {}, ",") .. " " .. tostring(given), "Elixir of the Mongoose 17538 nil",
        "typed in any case, found by the buff's ID from the data")
    name, ids, given = ns.Spells:Resolve("17538", "buff")
    Equal(tostring(name) .. " " .. table.concat(ids or {}, ",") .. " " .. tostring(given), "Elixir of the Mongoose 17538 17538",
        "and its ID gives the same name and the same ID, so both ways go on one entry")
    Equal(tostring(B:WouldShow("buff", "Elixir of the Mongoose")) .. " " .. tostring(B:WouldShow("cd", "Elixir of the Mongoose"))
        .. " " .. tostring(B:WouldShow("util", "Elixir of the Mongoose")) .. " "
        .. tostring(B:WouldShow("debuff", "Elixir of the Mongoose")), "true false false false",
        "it could show on Buffs, and on no other bar")
    local ok, said = B:Add("cd", "Elixir of the Mongoose")
    Equal(tostring(ok) .. " " .. tostring(said),
        "false Elixir of the Mongoose only goes on the Buffs bar, where it lights while it's on you.",
        "nor taken on Cooldowns by name")
    Equal(tostring((B:Add("cd", "17538"))) .. " " .. tostring((B:Add("util", "Elixir of the Mongoose"))) .. " "
        .. tostring((B:Add("debuff", "Elixir of the Mongoose"))) .. " | " .. List("cd") .. List("util") .. List("debuff"),
        "false false false | ", "nor by its ID, nor on Utility or Debuffs")
    w:Select("cd")
    Search("mongoose")
    Equal(tostring(Other("Elixir of the Mongoose") ~= nil) .. " " .. tostring(Row("Mongoose Bite") ~= nil), "false true",
        "not offered on the Cooldowns page, where your own Mongoose Bite is listed as ever")
    w:Select("debuff")
    Search("mongoose")
    Equal(tostring(Other("Elixir of the Mongoose") ~= nil), "false", "nor on the Debuffs page")
    -- What one keystroke reads. The page sends the bar with the text, so a
    -- Cooldowns page is never offered a consumable buff and never looks one
    -- up: searching "eli" there reads nothing at all, where every elixir in
    -- the pool would have been read and turned away one by one. A Buffs page
    -- reads no further than the eight it can show. Neither asks the game to
    -- name one: they come named in the data.
    local function Cost(bar, text)
        w:Select(bar)
        local read, names = 0, 0
        local would, naming = B.WouldShow, C_Spell.GetSpellName
        B.WouldShow = function(self, ...) read = read + 1 return would(self, ...) end
        _G.C_Spell.GetSpellName = function(...) names = names + 1 return naming(...) end
        Search(text)
        B.WouldShow, _G.C_Spell.GetSpellName = would, naming
        local shown = 0
        for _, f in ipairs(frames) do
            if f.other and S[f].shown then shown = shown + 1 end
        end
        Search("")
        return read .. " read, " .. shown .. " offered, " .. names .. " named"
    end
    Equal(Cost("buff", "eli"), "8 read, 8 offered, 0 named", "the Buffs page stops at the eighth name it can show")
    Equal(Cost("cd", "eli") .. " | " .. Cost("cd", "str"), "0 read, 0 offered, 0 named | 19 read, 3 offered, 0 named",
        "a Cooldowns page reads no elixir, and still offers its own spells")
    -- And the reason the bar goes with the text: two dozen names of every
    -- kind would be elixirs before Distracting Shot, which this page can
    -- show.
    local function WouldOffer(bar)
        local out = {}
        for _, found in ipairs(ns.Spells:Suggest("str", 24, bar)) do
            if #out < 8 and not ns.Spells:AddNote(found.name, "cd") and B:WouldShow("cd", found.name) then
                out[#out + 1] = found.name
            end
        end
        return table.concat(out, ", ")
    end
    Equal(WouldOffer("cd") .. " | " .. WouldOffer(nil), "Strider Kick, Raptor Strike, Distracting Shot | Strider Kick, Raptor Strike",
        "the Cooldowns page keeps all three; asked for every name, two dozen of them push Distracting Shot off the end")
    w:Select("buff")
    local texture = C_Spell.GetSpellTexture
    _G.C_Spell.GetSpellTexture = function(id) return id == 17538 and 134821 or texture(id) end
    Search("mongoose")
    local row = Other("Elixir of the Mongoose")
    Equal(tostring(row ~= nil) .. " " .. tostring(row and S[row.name].text) .. " " .. tostring(row and S[row.icon].texture),
        "true Elixir of the Mongoose 134821", "offered on the Buffs page, with the icon of the buff it puts on")
    _G.C_Spell.GetSpellTexture = texture
    row.check:Click()
    Equal(List("buff") .. " | " .. table.concat(ns.CustomSpells()["Elixir of the Mongoose"] or {}, ",") .. " | " .. S[w.note].text,
        "Elixir of the Mongoose | 17538 | Added Elixir of the Mongoose to Buffs.",
        "ticked: on Buffs, remembered by that buff's ID")
    local added = ns.Spells:Find("Elixir of the Mongoose")
    Equal(added.kind .. " " .. added.line .. " " .. added.spellID .. " " .. table.concat(added.ids, ","), "spell Added 17538 17538",
        "listed under Added, watching the one buff")
    -- A name two consumables share: the entry goes by the ID it's kept under
    -- and watches the other's buff too, so the icon lights for the greater
    -- potion as well as the potion.
    named[7233], named[17543] = "Fire Protection", "Fire Protection"
    local took = B:Add("buff", "fire protection")
    local potion = ns.Spells:Find("Fire Protection")
    Equal(tostring(took) .. " " .. tostring(potion and potion.spellID) .. " " .. table.concat(potion and potion.ids or {}, ","),
        "true 7233 7233,17543", "added by name, watching both potions' buffs")
    named[7233], named[17543] = nil, nil
    w:Hide()
    named[17538] = nil
    Equal(#printed, 0, "no errors")
end)()

-- An item that puts a weapon enchant on (a poison, a stone, a scroll), held
-- over or dropped on the Buffs bar, goes on as what it casts: the entry of
-- that name in your lists (a rogue's Instant Poison, a warlock's Firestone),
-- else that spell by its ID (a Scroll of Imbue Flame's). Any rank of it on
-- the bar already is what it's told it is, so no second icon: Instant Poison
-- VI there, for an Instant Poison V. Any other item still can't go there,
-- and the cooldown bars take a poison as the item it is.
;(function()
    Start(2, "ROGUE", nil, {
        { name = "Instant Poison", spellID = 8681, iconID = 132273 },
        { name = "Instant Poison V", spellID = 11342, iconID = 132273 },
        { name = "Instant Poison VI", spellID = 11343, iconID = 132273 },
        { name = "Sinister Strike", subName = "Rank 1", spellID = 1752, iconID = 8 },
    })
    named[1302304] = "Imbue Flame"
    -- Build 70790's items: each one's spell (ItemXItemEffect, ItemEffect, SpellName).
    local itemSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id)
        if id == 6947 then return "Instant Poison", 8679 end
        if id == 8927 then return "Instant Poison V", 11339 end
        if id == 277497 then return "Imbue Flame", 1302304 end
        return itemSpell(id)
    end
    Equal(ns.Spells:Find("Instant Poison").line .. " | " .. ns.Spells:Find("Instant Poison VI").line,
        "Weapon enchants | Weapon enchants", "the rogue's poisons are weapon enchants")
    w:Select("buff")
    Equal(select(2, B:CanAddItem("buff", 6947)), "Drop to add Instant Poison to Buffs.", "held over Buffs: it says what dropping does")
    cursor = { "item", 6947 }
    Equal(Drop(page.tray) .. " | " .. List("buff") .. " | " .. tostring(cursor) .. " | " .. tostring(ns.CustomSpells()["Instant Poison"]),
        "Added Instant Poison to Buffs. | Instant Poison | nil | nil", "the poison dropped on Buffs puts your Instant Poison there")
    cursor = { "item", 6947 }
    Equal(Drop(page.tray) .. " | " .. List("buff"), "Instant Poison is already on Buffs. | Instant Poison", "once only")
    -- A lower rank's poison over a higher rank already on: that one, which lights for every rank's.
    B:TakeOff("buff", "Instant Poison")
    Equal(B:Add("buff", "Instant Poison VI"), true, "Instant Poison VI on Buffs instead")
    cursor = { "item", 8927 }
    Equal(select(2, B:CanAddItem("buff", 8927)) .. " | " .. Drop(page.tray) .. " | " .. List("buff") .. " | " .. tostring(cursor),
        "Instant Poison VI is already on Buffs. | Instant Poison VI is already on Buffs. | Instant Poison VI | nil",
        "an Instant Poison V held over it, then dropped: already on, no second icon")
    cursor = { "item", 6947 }
    Equal(Drop(page.tray) .. " | " .. List("buff"), "Instant Poison VI is already on Buffs. | Instant Poison VI",
        "nor for rank 1's")
    cursor = { "item", 277497 }
    Equal(Drop(page.tray) .. " | " .. List("buff") .. " | " .. table.concat(ns.CustomSpells()["Imbue Flame"] or {}, ","),
        "Added Imbue Flame to Buffs. | Instant Poison VI,Imbue Flame | 1302304", "a Scroll of Imbue Flame puts its imbue on, by its spell")
    cursor = { "item", 277497 }
    Equal(Drop(page.tray) .. " | " .. List("buff"), "Imbue Flame is already on Buffs. | Instant Poison VI,Imbue Flame", "once only too")
    cursor = { "item", 118 }
    Equal(Drop(page.tray) .. " | " .. List("buff") .. " | " .. tostring(cursor ~= nil),
        "Items can't go on the Buffs bar. | Instant Poison VI,Imbue Flame | true", "a potion still can't, and stays held")
    cursor = nil
    Equal(tostring((B:CanAddItem("debuff", 6947))) .. " " .. tostring((B:CanAddItem("cd", 277497))) .. " "
        .. tostring((B:AddItem("cd", 6947))) .. " " .. tostring(List("cd"):find("Poison") ~= nil), "false false false false",
        "not on Debuffs, and the cooldown bars take the item itself (which has none to show)")
    w:Hide()
    B:Changed()
    local buff = B:Get("buff")
    Equal(tostring(buff.imbues[1] and buff.imbues[1][325]) .. " " .. tostring(buff.imbues[1] and buff.imbues[1][624]) .. " "
        .. tostring(buff.imbues[2] and buff.imbues[2][8713]), "true true true",
        "each lit by its own enchant: any Instant Poison's, the imbue's")
    local onHand
    _G.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
        if slot == 17 and onHand then return { enchantID = onHand, remainingTimeMs = 1800000, hasExpirationTime = true } end
        return nil
    end }
    onHand = 624
    Fire("UNIT_INVENTORY_CHANGED", "player")
    NextFrame(B)
    Equal(tostring(buff.holders[1].enchantLit) .. " " .. tostring(buff.holders[2].enchantLit), "true false",
        "Instant Poison V on the off hand lights Instant Poison VI, not the imbue")
    onHand = 8713
    Fire("UNIT_INVENTORY_CHANGED", "player")
    NextFrame(B)
    Equal(tostring(buff.holders[1].enchantLit) .. " " .. tostring(buff.holders[2].enchantLit), "false true", "and the imbue its own")
    -- In colour (a player's ask, 24 Nov 2026): a weapon enchant's own spot
    -- takes it too, so a missing Windfury or poison spot isn't grey; lit, it
    -- is in full colour as ever.
    local spot = buff.holders[1].icon
    local off = tostring(S[spot].desaturated) .. " " .. tostring(S[spot].alpha)
    B:SetOption("buff", "missingColour", true)
    local painted = tostring(S[spot].desaturated) .. " " .. tostring(S[spot].alpha)
    onHand = 624
    Fire("UNIT_INVENTORY_CHANGED", "player")
    NextFrame(B)
    local lit = tostring(S[spot].desaturated) .. " " .. tostring(S[spot].alpha)
    B:SetOption("buff", "missingColour", false)
    Equal(off .. " | " .. painted .. " | " .. lit, "true 0.45 | false 0.45 | false 1",
        "a missing poison's spot: grey, in colour as it's ticked, and in full colour while the poison is on")
    _G.C_PaperDollInfo = nil
    named[1302304] = nil
    C_Item.GetItemSpell = itemSpell
    Equal(#printed, 0, "no errors")

    -- A warlock's Lesser Firestone from the bag: his Firestone entry, by its name alone.
    -- His Spellstone (item 5522 casts "Spellstone", 1237152 in build 70790) the same.
    Start(2, "WARLOCK", nil, {
        { name = "Create Firestone", subName = "Rank 1", spellID = 6366, iconID = 134085 },
        { name = "Create Spellstone", subName = "Rank 1", spellID = 2362, iconID = 134131 },
        { name = "Shadow Bolt", subName = "Rank 1", spellID = 686, iconID = 7 },
    })
    itemSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id)
        if id == 1254 then return "Firestone", 758 end
        if id == 5522 then return "Spellstone", 1237152 end
        return itemSpell(id)
    end
    w:Select("buff")
    cursor = { "item", 1254 }
    Equal(Drop(page.tray) .. " | " .. List("buff") .. " | " .. tostring(ns.CustomSpells().Firestone),
        "Added Firestone to Buffs. | Firestone | nil", "a Lesser Firestone dropped on Buffs puts his Firestone there")
    cursor = { "item", 1254 }
    Equal(tostring((B:CanAddItem("cd", 1254))) .. " " .. tostring(List("cd"):find("Firestone") ~= nil), "false false",
        "not on Cooldowns")
    cursor = { "item", 5522 }
    Equal(Drop(page.tray) .. " | " .. List("buff") .. " | " .. tostring(ns.CustomSpells().Spellstone),
        "Added Spellstone to Buffs. | Firestone,Spellstone | nil", "a Spellstone dropped on Buffs puts his Spellstone there")
    cursor = { "item", 5522 }
    Drop(page.tray)
    Equal(List("buff"), "Firestone,Spellstone", "once only")
    cursor = nil
    w:Hide()
    C_Item.GetItemSpell = itemSpell
    Equal(#printed, 0, "no errors")
end)()

-- The poisons whose maker has a numeral (Wound Poison II, Crippling Poison
-- II: spells 13228 and 3421) are weapon enchants like the rest: listed there,
-- ticked onto Buffs, and lit by what they put on (which goes by the plain
-- name). Each poison's item casts the plain name's spell, so one dropped on
-- the bar is the entry of that family already on it.
;(function()
    Start(2, "ROGUE", nil, {
        { name = "Wound Poison II", spellID = 13228, iconID = 132274 },
        { name = "Crippling Poison II", spellID = 3421, iconID = 132274 },
        { name = "Sinister Strike", subName = "Rank 1", spellID = 1752, iconID = 8 },
    })
    Equal(ns.Spells:Find("Wound Poison II").line .. " | " .. ns.Spells:Find("Crippling Poison II").line,
        "Weapon enchants | Weapon enchants", "both under Weapon enchants")
    w:Select("buff")
    Row("Wound Poison II").check:Click()
    Row("Crippling Poison II").check:Click()
    Equal(List("buff"), "Wound Poison II,Crippling Poison II", "both ticked onto Buffs")
    local itemSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id)
        if id == 10920 then return "Wound Poison", 13225 end
        if id == 3776 then return "Crippling Poison", 11202 end
        return itemSpell(id)
    end
    cursor = { "item", 10920 }
    local wound = Drop(page.tray)
    cursor = { "item", 3776 }
    Equal(wound .. " | " .. Drop(page.tray) .. " | " .. List("buff"),
        "Wound Poison II is already on Buffs. | Crippling Poison II is already on Buffs. | Wound Poison II,Crippling Poison II",
        "their items dropped on the bar: already on")
    cursor = nil
    C_Item.GetItemSpell = itemSpell
    w:Hide()
    B:Changed()
    local buff = B:Get("buff")
    Equal(tostring(buff.imbues[1] and buff.imbues[1][704]) .. " " .. tostring(buff.imbues[2] and buff.imbues[2][603]) .. " "
        .. tostring(buff.imbues[1] and buff.imbues[1][603]), "true true nil", "each lit by its own family's enchants")
    local onHand = {}
    _G.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
        if onHand[slot] then return { enchantID = onHand[slot], remainingTimeMs = 1800000, hasExpirationTime = true } end
        return nil
    end }
    local function Change()
        Fire("UNIT_INVENTORY_CHANGED", "player")
        NextFrame(B)
    end
    Change()
    Equal(tostring(buff.holders[1].enchantLit) .. " " .. tostring(buff.holders[2].enchantLit), "false false", "neither on: neither lit")
    onHand[16] = 704
    Change()
    Equal(tostring(buff.holders[1].enchantLit) .. " " .. tostring(buff.holders[2].enchantLit), "true false",
        "Wound Poison II on the main hand lights Wound Poison II")
    onHand[17] = 603
    Change()
    Equal(tostring(buff.holders[1].enchantLit) .. " " .. tostring(buff.holders[2].enchantLit), "true true",
        "and Crippling Poison II on the off hand lights Crippling Poison II")
    _G.C_PaperDollInfo = nil
    Equal(#printed, 0, "no errors")

    -- Only the numbered one in his lists, and none of it on the bar: the
    -- item (which casts the plain name) puts that one on, not one of its own.
    Start(2, "ROGUE", nil, {
        { name = "Crippling Poison II", spellID = 3421, iconID = 132274 },
        { name = "Sinister Strike", subName = "Rank 1", spellID = 1752, iconID = 8 },
    })
    itemSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id)
        if id == 3776 then return "Crippling Poison", 11202 end
        return itemSpell(id)
    end
    w:Select("buff")
    cursor = { "item", 3776 }
    Equal(select(2, B:CanAddItem("buff", 3776)) .. " | " .. Drop(page.tray) .. " | " .. List("buff") .. " | "
        .. tostring(ns.CustomSpells()["Crippling Poison"]) .. " " .. tostring(ns.Spells:Find("Crippling Poison")),
        "Drop to add Crippling Poison II to Buffs. | Added Crippling Poison II to Buffs. | Crippling Poison II | nil nil",
        "a Crippling Poison dropped with only Crippling Poison II listed: that one goes on, nothing added of its own")
    cursor = nil
    C_Item.GetItemSpell = itemSpell
    w:Hide()
    Equal(#printed, 0, "no errors")
end)()

-- Main hand enchant and Off hand enchant: an entry for each hand, for every
-- class, first under Weapon enchants and only for the Buffs bar, not marked
-- experimental. Each lights while anything at all is on its hand for a time
-- (an oil, a stone, a poison, one the addon doesn't know), with its time
-- left, and shows which: that enchant's icon and name (the weapon's own
-- icon and "Weapon enchant" for one it doesn't know), its own while none
-- is. A hand with no weapon in it (nothing, a shield) has nothing missing:
-- no glow, and no spot with Only show missing or Only when missing. Beside
-- a poison's own entry, each lights on its own.
;(function()
    for _, class in ipairs({ "ROGUE", "WARLOCK", "WARRIOR", "PRIEST", "SHAMAN" }) do
        Start(2, class)
        local main, off = ns.Spells:Find("hand:main"), ns.Spells:Find("hand:off")
        Equal(tostring(main and main.name) .. " | " .. tostring(off and off.name) .. " | " .. tostring(main and main.line) .. " "
            .. tostring(off and off.line) .. " | " .. tostring(main and main.kind) .. " " .. tostring(off and off.kind) .. " | "
            .. tostring(main and main.hand) .. " " .. tostring(off and off.hand) .. " | " .. tostring(main and main.icon) .. " | "
            .. tostring(off and off.icon) .. " | " .. tostring(ns.Spells:ForMe("hand:main", "buff")) .. " "
            .. tostring(ns.Spells:ForMe("hand:off", "buff")),
            "Main hand enchant | Off hand enchant | Weapon enchants Weapon enchants | enchant enchant | 16 17 | "
            .. "Interface\\Paperdoll\\UI-PaperDoll-Slot-MainHand | Interface\\Paperdoll\\UI-PaperDoll-Slot-SecondaryHand | true true",
            class .. ": both hands listed under Weapon enchants, each resting on its slot's picture")
        w:Hide()
    end

    -- A rogue: first in the section, before his poisons; the Buffs bar's alone.
    Start(2, "ROGUE", nil, {
        { name = "Instant Poison", spellID = 8681, iconID = 132273 },
        { name = "Sinister Strike", subName = "Rank 1", spellID = 1752, iconID = 8 },
    })
    local order = {}
    for _, entry in ipairs(ns.Spells:Fresh()) do
        if entry.line == "Weapon enchants" then order[#order + 1] = entry.name end
    end
    Equal(table.concat(order, ", "), "Main hand enchant, Off hand enchant, Instant Poison", "the two hands first, then his poison")
    w:Select("cd")
    Equal(tostring(Row("hand:main") ~= nil) .. " " .. tostring(Row("hand:off") ~= nil), "false false", "not listed on Cooldowns")
    local ok, said = B:Add("cd", "Main hand enchant")
    Equal(tostring(ok) .. " " .. tostring(said), "false Main hand enchant only goes on the Buffs bar, where it lights while it's on your weapon.",
        "nor taken there, by its name")
    Equal(tostring((B:Add("util", "Off hand enchant"))) .. " " .. tostring(List("cd") .. List("util")), "false ", "nor on Utility")
    w:Select("debuff")
    Equal(tostring(Row("hand:main") ~= nil) .. " " .. tostring((B:Add("debuff", "Main hand enchant"))) .. " " .. List("debuff"),
        "false false ", "nor on Debuffs")
    w:Select("buff")
    local row = Row("hand:main")
    Equal(tostring(row ~= nil) .. " | " .. tostring(row and S[row.rank].text) .. " | " .. tostring(row and row.check.hint(row.check)),
        "true |  | Put Main hand enchant on Buffs. It lights while that hand has an oil, stone, poison or imbue on,"
        .. " and shows which.", "listed on Buffs, not marked experimental, saying what it does")
    row.check:Click()
    Row("hand:off").check:Click()
    Equal(List("buff") .. " | " .. tostring(ns.CustomSpells()["Main hand enchant"]), "hand:main,hand:off | nil",
        "both ticked onto Buffs, kept by their keys, nothing remembered")
    Equal(tostring(B:Add("buff", "Instant Poison")) .. " " .. List("buff"), "true hand:main,hand:off,Instant Poison", "his poison beside them")
    ok, said = B:Transfer("buff", "cd", "hand:main")
    Equal(tostring(ok) .. " " .. tostring(said), "false Main hand enchant only goes on the Buffs bar, where it lights while it's on your weapon.",
        "nor moved to Cooldowns once on")

    -- Two daggers held; what's on each hand as the game says (SECRET: it won't).
    local onHand, ends, held = {}, {}, { [16] = 2092, [17] = 2092 }
    local inventory, instant = _G.GetInventoryItemID, C_Item.GetItemInfoInstant
    _G.GetInventoryItemID = function(unit, slot)
        if slot == 16 or slot == 17 then return held[slot] end
        return inventory(unit, slot)
    end
    -- A dagger and a fishing pole are weapons (class 2); a shield (2129) and an off-hand book (5109) are armour (4).
    C_Item.GetItemInfoInstant = function(id)
        local class = ({ [2092] = 2, [6256] = 2, [2129] = 4, [5109] = 4 })[id]
        if class then return id, nil, nil, "", nil, class, 0 end
        return instant(id)
    end
    _G.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
        local id = onHand[slot]
        if rawequal(id, SECRET) then return SECRET end
        if id then return { enchantID = id, remainingTimeMs = ((ends[slot] or clock + 1800) - clock) * 1000, hasExpirationTime = true } end
        return nil
    end }
    local function Change()
        Fire("UNIT_INVENTORY_CHANGED", "player")
        NextFrame(B)
    end
    w:Hide()
    B:SetOption("buff", "showMissing", true)
    B:SetGlowMissing("buff", "hand:main", true)
    B:SetGlowMissing("buff", "hand:off", true)
    Change()
    local buff = B:Get("buff")
    local main, off, poison = buff.holders[1], buff.holders[2], buff.holders[3]
    local slots = S[buff.container].slots
    Equal(tostring(buff.imbues[1] and buff.imbues[1].hands[16]) .. " " .. tostring(buff.imbues[1] and buff.imbues[1].handsOnly) .. " "
        .. tostring(buff.imbues[2] and buff.imbues[2].hands[17]) .. " " .. tostring(buff.imbues[1] and buff.imbues[1].hands[17]) .. " "
        .. tostring(next(buff.slotIDs[1])) .. " " .. tostring(slots.b1.enabled) .. " " .. tostring(slots.b2.enabled) .. " "
        .. tostring(slots.b3.enabled), "true true true nil nil false false true",
        "each its own hand's, with no spells: its aura slot stays off (the poison's is on)")
    local function Glows(holder)
        local host = holder.glowHost
        return tostring(host ~= nil and host.glow ~= nil and S[host.glow].shown == true and S[host].alpha ~= 0)
    end
    local function Shows(holder)
        return table.concat({ tostring(holder:IsShown()), tostring(holder.enchantLit), tostring(S[holder.icon].desaturated),
            tostring(S[holder.icon].texture), tostring(S[holder.label].text), Glows(holder) }, " ")
    end
    Equal(Shows(main) .. " | " .. Shows(off), "true false true Interface\\Paperdoll\\UI-PaperDoll-Slot-MainHand Main hand enchant true"
        .. " | true false true Interface\\Paperdoll\\UI-PaperDoll-Slot-SecondaryHand Off hand enchant true",
        "nothing on either dagger: both greyed on their own pictures, glowing (Glow when missing)")

    -- Instant Poison II on the main hand: it lights with that poison's icon,
    -- name and time left, and so does the poison's own entry.
    onHand[16] = 324
    Change()
    Equal(Shows(main) .. " | " .. ("%d"):format(Last(main.enchant.cooldown, "SetCooldown", 2) or -1) .. " | " .. Shows(off) .. " | "
        .. tostring(poison.enchantLit), "true true false 132273 Instant Poison II false | 1800 | true false true"
        .. " Interface\\Paperdoll\\UI-PaperDoll-Slot-SecondaryHand Off hand enchant true | true",
        "Instant Poison II on: the main hand lit as it, with its time left; the off hand still missing; the poison's entry lit too")
    -- A wizard oil on the off hand, then one the addon doesn't know: the weapon's own icon.
    onHand[17] = 2623
    Change()
    Equal(Shows(off), "true true false 134711 Minor Wizard Oil false", "a Minor Wizard Oil on the off hand lights it, as the oil")
    onHand[17] = 9999
    Change()
    Equal(Shows(off) .. " | " .. tostring(poison.enchantLit), "true true false 777 Weapon enchant false | true",
        "one it doesn't know still lights it, with the weapon's own icon")
    -- The weapon's icon a secret (in a fight): the question mark instead.
    local texture = _G.GetInventoryItemTexture
    _G.GetInventoryItemTexture = function(unit, slot)
        if slot == 17 then return SECRET end
        return texture(unit, slot)
    end
    onHand[17] = 9998
    Change()
    Equal(Shows(off), "true true false 134400 Weapon enchant false", "the weapon's icon a secret: lit with the question mark")
    _G.GetInventoryItemTexture = texture
    -- A Firestone, a Spellstone, a sharpening stone, Rockbiter and Instant Poison, each by its own.
    local seen = {}
    for _, id in ipairs({ 1803, 8059, 40, 29, 323 }) do
        onHand[17] = id
        Change()
        seen[#seen + 1] = S[off.icon].texture .. " " .. S[off.label].text
    end
    Equal(table.concat(seen, ", "), "134085 Lesser Firestone, 134131 Spellstone, 135248 Rough Sharpening Stone, 136086 Rockbiter Weapon,"
        .. " 132273 Instant Poison", "each enchant by its own icon and name")
    -- Off again: back to its own picture and name, greyed and glowing.
    onHand[17] = nil
    Change()
    Equal(Shows(off), "true false true Interface\\Paperdoll\\UI-PaperDoll-Slot-SecondaryHand Off hand enchant true",
        "off again: its own picture, greyed, glowing")

    -- A shield in the off hand, or nothing there: nothing missing, so no glow
    -- (greyed in its spot, as the bar keeps spots).
    held[17] = 2129
    Change()
    Equal(Shows(off) .. " | " .. tostring(buff.bare[2]) .. " " .. tostring(buff.bare[1]) .. " | " .. ns.BuffBar:EnchantReport(buff, 2),
        "true false true Interface\\Paperdoll\\UI-PaperDoll-Slot-SecondaryHand Off hand enchant false | true nil"
        .. " |  | weapon enchant none, no weapon", "a shield in the off hand: no glow, nothing missing")
    held[17] = 5109
    Change()
    Equal(Glows(off) .. " " .. tostring(buff.bare[2]), "false true", "nor with a book held in the off hand")
    held[17] = nil
    Change()
    Equal(Glows(off) .. " " .. tostring(buff.bare[2]) .. " " .. Glows(main), "false true false", "nor with nothing there")
    -- The game won't say what's held: as last read.
    held[17] = SECRET
    Change()
    Equal(Glows(off) .. " " .. tostring(buff.bare[2]), "false true", "the game won't say what's held: still nothing there")
    -- A weapon in it again: missing, glowing.
    held[17] = 6256
    Change()
    Equal(Glows(off) .. " " .. tostring(buff.bare[2]), "true nil", "a fishing pole in it (a weapon): missing again, glowing")
    -- The main hand empty: the same; the poison's entry is still missing.
    onHand[16], held[16] = nil, nil
    Change()
    Equal(Glows(main) .. " " .. tostring(buff.bare[1]) .. " " .. tostring(poison.enchantLit), "false true false",
        "nothing in the main hand: no glow there either")
    held[16] = 2092

    -- A secret answer in a fight keeps what was read: lit as it was.
    onHand[16] = 2628
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit), "Brilliant Wizard Oil true", "a Brilliant Wizard Oil on")
    onHand[16] = SECRET
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. S[main.icon].texture, "Brilliant Wizard Oil true 134727",
        "the game won't say: still as last read")
    -- In a fight: what's on follows at once (the addon's own frames), with
    -- nothing asked of the aura container.
    local calls = containerCallsInCombat
    lockdown = true
    Fire("PLAYER_REGEN_DISABLED")
    onHand[16] = 2629
    Change()
    local fought = S[main.label].text .. " " .. S[main.icon].texture .. " " .. tostring(main.enchantLit) .. " " .. Glows(main)
    onHand[16] = nil
    Change()
    fought = fought .. " | " .. S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. Glows(main) .. " | "
        .. (containerCallsInCombat - calls)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fought, "Brilliant Mana Oil 134722 true false | Main hand enchant false true | 0",
        "in a fight: a new oil shows at once, and its end too, glowing; the container untouched")

    -- Warn at: the countdown red from its seconds; out of a fight its spot
    -- glows from them, the moment found from the hand's time left.
    local was = clock
    onHand[16], ends[16] = 2628, clock + 1800
    Change()
    local from = #timers
    B:SetWarnAt("buff", "hand:main", 600)
    local function Low() return tostring(main.lowHost ~= nil and main.lowHost.glow ~= nil and main.lowHost.glow:IsShown()) end
    Equal(tostring(ns.Style:Warned(main.enchant.cooldown)) .. " " .. Low(), "600 false",
        "warned at 10 minutes: its countdown red from then; 30 minutes left, not lit")
    clock = clock + 1250
    Later(from)
    Equal(Low(), "true", "under 10 minutes: its spot glows")
    onHand[16], ends[16] = nil, nil
    Change()
    Equal(Low() .. " " .. tostring(main.enchantLit), "false false", "gone: no low-time glow")
    B:SetWarnAt("buff", "hand:main", 0)
    Equal(tostring(ns.Style:Warned(main.enchant.cooldown)), "nil", "no warning: its countdown as it was")
    -- Colour by time left (a player's idea), where Warn at is: on the hand
    -- entry's countdown too, in its colours; unticked, as it was.
    onHand[16], ends[16] = 2628, clock + 1800
    Change()
    B:SetTimeColours("buff", "hand:main", { 10, 5, "green", "yellow", "red" })
    local coloured = tostring(ns.Style:Coloured(main.enchant.cooldown))
    B:SetTimeColours("buff", "hand:main", nil)
    Equal(coloured .. " " .. tostring(ns.Style:Coloured(main.enchant.cooldown)), "10/5/|cffff4033|cffffeb40|cff59e659 nil",
        "Colour by time left on Main hand enchant: its countdown in its colours (red, yellow, green up); unticked, as it was")
    onHand[16], ends[16] = nil, nil
    Change()
    clock = was
    -- Not (yet) on a named enchant's own entry, Instant Poison: its countdown
    -- and spot as before, the time left under its warning or not.
    onHand[16], ends[16] = 323, clock + 1800
    Change()
    from = #timers
    B:SetWarnAt("buff", "Instant Poison", 600)
    B:SetTimeColours("buff", "Instant Poison", { 10, 5, "green", "yellow", "red" })
    local function PoisonLow() return tostring(poison.lowHost ~= nil and poison.lowHost.glow ~= nil and poison.lowHost.glow:IsShown()) end
    local before = tostring(ns.Style:Warned(poison.enchant.cooldown)) .. " " .. tostring(ns.Style:Coloured(poison.enchant.cooldown)) .. " "
        .. PoisonLow()
    clock = clock + 1250
    Later(from)
    Equal(before .. " | " .. PoisonLow() .. " " .. tostring(poison.enchantLit), "nil nil false | false true",
        "Warn at and Colour by time left on Instant Poison's own entry: no red countdown or colours, no glow, with 30 minutes or 9 left")
    B:SetWarnAt("buff", "Instant Poison", 0)
    B:SetTimeColours("buff", "Instant Poison", nil)
    onHand[16], ends[16] = nil, nil
    Change()
    clock = was

    -- Only show missing: a hand with something on, or with no weapon, has no spot.
    held[17] = nil
    onHand[16] = 323
    B:SetOption("buff", "onlyMissing", true)
    Change()
    Equal(tostring(main:IsShown()) .. " " .. tostring(off:IsShown()) .. " " .. tostring(poison:IsShown()), "false false false",
        "Only show missing: the lit main hand, the empty off hand and the lit poison all off the bar")
    held[17] = 2092
    Change()
    Equal(tostring(off:IsShown()) .. " " .. Glows(off), "true true", "a dagger in the off hand: missing, so it shows, glowing")
    -- Only when missing, ticked for the off hand alone on a packed bar.
    B:SetOption("buff", "onlyMissing", false)
    B:SetOption("buff", "showMissing", false)
    B:SetOnlyWhenMissing("buff", "hand:off", true)
    Change()
    Equal(tostring(main:IsShown()) .. " " .. tostring(off:IsShown()), "true true", "packed: the lit main hand shows; the missing off hand too")
    held[17] = 2129
    Change()
    Equal(tostring(off:IsShown()), "false", "a shield: nothing missing, no spot")
    onHand[17] = 7602
    Change()
    Equal(tostring(off:IsShown()) .. " " .. tostring(off.enchantLit), "false true", "a shield's coating on: lit, so not missing either")
    B:SetOnlyWhenMissing("buff", "hand:off", false)
    Change()
    Equal(tostring(off:IsShown()) .. " " .. S[off.label].text, "true Conductive Shield Coating", "packed, unticked: shown while it's on")
    onHand[16] = nil
    Change()
    Equal(tostring(main:IsShown()), "false", "packed: the main hand with nothing on has no spot")
    Equal(#printed, 0, "no errors")

    -- A joined pair (both hands as one icon) lights for either.
    B:SetOption("buff", "showMissing", true)
    ns.Joins("buff")["hand:off"] = true
    B:Changed()
    buff = B:Get("buff")
    Equal(tostring(buff.imbues[1] and buff.imbues[1].hands[16]) .. " " .. tostring(buff.imbues[1] and buff.imbues[1].hands[17]) .. " "
        .. tostring(buff.holders[1].enchantLit) .. " " .. tostring(S[buff.holders[1].label].text),
        "true true true Conductive Shield Coating", "joined: one icon for both hands, lit by the off hand's")
    ns.Joins("buff")["hand:off"] = nil
    B:Changed()

    -- (A player's report.) On Forever a weapon holds two at once, a stone or
    -- poison and an oil: the first way of asking names only one, the second
    -- lists both, and each is read. Others only on a hand entry leaves an
    -- enchant with its own entry on the bar (the poison) to that entry, so a
    -- missing oil shows missing.
    buff = B:Get("buff")
    main, poison = buff.holders[1], buff.holders[3]
    local listed = {}
    local enchantInfo = C_Item.GetWeaponEnchantInfo
    C_Item.GetWeaponEnchantInfo = function(hand)
        local list = {}
        for _, id in ipairs(hand == 0 and listed or {}) do
            list[#list + 1] = { hasEnchant = true, enchantType = 2, enchantID = id, timeLeft = (id == 2628 and 600 or 1800) * 1000 }
        end
        return list
    end
    onHand[16], onHand[17], held[17] = 323, nil, 2092
    listed = { 323, 2628 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. tostring(poison.enchantLit) .. " "
        .. ("%d"):format(Last(main.enchant.cooldown, "SetCooldown", 2) or -1), "Brilliant Wizard Oil true true 600",
        "both read: the main hand shows the oil (the sooner to end), the poison's entry lit too")
    Equal(tostring(B:SetHandOthers("buff", "Instant Poison", true)) .. " " .. tostring(B:SetHandOthers("debuff", "hand:main", true)) .. " "
        .. tostring(B:HandOthers("buff", "hand:main")), "false false false", "Others only: a hand entry's on a Buffs bar alone, off at first")
    listed = { 323 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. Glows(main), "Instant Poison true false",
        "unticked, as before: the poison alone lights the main hand")
    Equal(tostring(B:SetHandOthers("buff", "hand:main", true)) .. " " .. tostring(ns.HandOthers("buff")["hand:main"]), "true true",
        "ticked, kept in the profile")
    main = B:Get("buff").holders[1]
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. Glows(main) .. " " .. tostring(poison.enchantLit),
        "Main hand enchant false true true", "ticked: the poison has its own entry, so the main hand is missing, glowing")
    listed = { 323, 2628 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. Glows(main), "Brilliant Wizard Oil true false",
        "the oil on as well: lit as the oil")
    -- Read by the second way alone, the same.
    local paperDoll = _G.C_PaperDollInfo
    _G.C_PaperDollInfo = nil
    listed = { 2628, 323 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. tostring(poison.enchantLit), "Brilliant Wizard Oil true true",
        "the second way alone: both read")
    _G.C_PaperDollInfo = paperDoll
    -- Unticked: as before.
    B:SetHandOthers("buff", "hand:main", false)
    listed = { 323 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. tostring(ns.HandOthers("buff")["hand:main"]),
        "Instant Poison true nil", "unticked again: as before")
    -- (A player's report, a Spellstone and an oil.) The second way alone: an
    -- imbue with no timer (0 left) is on, not run out; one the game won't say
    -- about keeps what it was and no longer loses the oil with it.
    local hidden, plain, stoneLeft = {}, issecretvalue, 0
    _G.issecretvalue = function(v) return rawequal(v, hidden) or plain(v) end
    C_Item.GetWeaponEnchantInfo = function(hand)
        local list = {}
        for _, id in ipairs(hand == 0 and listed or {}) do
            local stone = id == 8061 or id == hidden
            list[#list + 1] = { hasEnchant = true, enchantType = stone and 3 or 2, enchantID = id,
                timeLeft = stone and stoneLeft or 600 * 1000 }
        end
        return list
    end
    _G.C_PaperDollInfo = nil
    onHand[16] = nil
    listed = { 8061 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit), "Major Spellstone true", "an imbue read with 0 left: on, with no timer")
    stoneLeft = 300 * 1000
    Change()
    listed = { hidden, 2628 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. ("%d"):format(ns.BuffBar:NextEnchantEnd() or -1),
        "Major Spellstone true 300", "the stone held back: kept (still the sooner), the oil read beside it")
    listed = { 8061, 2628 }
    stoneLeft = 900 * 1000
    Change()
    Equal(S[main.label].text .. " " .. ("%d"):format(ns.BuffBar:NextEnchantEnd() or -1), "Brilliant Wizard Oil 600",
        "both told again: the oil the sooner")
    -- (The same player: still hidden.) Others only also leaves your class's
    -- own enchants out with no entry of theirs on the bar, so a Spellstone
    -- alone shows the oil missing; a scroll's imbue still lights it.
    B:SetHandOthers("buff", "hand:main", true)
    main = B:Get("buff").holders[1]
    listed = { 8061 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. Glows(main), "Main hand enchant false true",
        "ticked, the Spellstone not on the bar: it doesn't light the main hand, missing, glowing")
    listed = { 8061, 2628 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit) .. " " .. Glows(main), "Brilliant Wizard Oil true false",
        "the oil on too: lit as the oil")
    listed = { 8061, 8713 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit), "Imbue Flame true", "a scroll's imbue still counts")
    B:SetHandOthers("buff", "hand:main", false)
    main = B:Get("buff").holders[1]
    listed = { 8061 }
    Change()
    Equal(S[main.label].text .. " " .. tostring(main.enchantLit), "Major Spellstone true", "unticked: the Spellstone lights it, as before")
    _G.issecretvalue = plain
    _G.C_PaperDollInfo = paperDoll
    C_Item.GetWeaponEnchantInfo = enchantInfo
    onHand[16] = nil
    Change()
    _G.C_PaperDollInfo = nil
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- An older version keeps a key it doesn't know (as one before the hands
-- keeps "hand:main") on the bar for whoever knows it, showing nothing.
;(function()
    Start(2, "ROGUE", { useBars = true, notesSeen = "dev", everyone = "Shared",
        profiles = { Shared = { joins = { buff = {}, debuff = {} }, cd = {}, util = {}, buff = { "hand:main", "hand:ranged" }, debuff = {} } } })
    B:Changed()
    Equal(table.concat((B:Mine("buff")), ",") .. " | " .. List("buff") .. " | " .. B:Get("buff").count, "hand:main | hand:main,hand:ranged | 1",
        "a key this version doesn't know stays in the profile and shows nothing")
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- A hand's key on a cooldown bar (only an edited profile could put it
-- there): no icon for it, which would be a spell icon with no spell.
;(function()
    Start(2, "ROGUE", { useBars = true, notesSeen = "dev", everyone = "Shared",
        profiles = { Shared = { joins = { buff = {}, debuff = {} }, cd = { "hand:main", "Sinister Strike" }, util = { "hand:off" },
            buff = {}, debuff = {} } } }, { { name = "Sinister Strike", subName = "Rank 1", spellID = 1752, iconID = 8 } })
    B:Changed()
    NextFrame(B)
    local cd = B:Get("cd")
    Equal(cd.count .. " " .. tostring(cd.icons[1] and cd.icons[1].name) .. " " .. B:Get("util").count, "1 Sinister Strike 0",
        "a hand on Cooldowns or Utility: no icon there")
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- Trinket 1 and Trinket 2 (a player's report): an entry for each trinket
-- slot, for every class, in a Trinkets section of the Buffs page alone
-- (seen working in game, so not marked experimental). Each watches the buff its trinket's use puts
-- on you: the use spell's own (Earthstrike), or for one whose use casts
-- another spell that buffs you, that one (Parachute-Priest Pager). Its aura
-- slot is told those IDs, so the game lights it with its time left, as any
-- buff's. No trinket, one with no use (or a passive), one whose use buffs no
-- one (Gri'lek's Charm of Might) or one the game hasn't loaded yet: no
-- spells, so it shows missing, its hint saying why; once loaded, read
-- again. Your gear is read out of a fight only: changed in one, as it ends.
;(function()
    for _, class in ipairs({ "ROGUE", "WARLOCK", "PRIEST", "DRUID" }) do
        Start(2, class)
        local one, two = ns.Spells:Find("trinket:1"), ns.Spells:Find("trinket:2")
        Equal(tostring(one and one.name) .. " " .. tostring(two and two.name) .. " | " .. tostring(one and one.line) .. " "
            .. tostring(two and two.kind) .. " | " .. tostring(one and one.trinket) .. " " .. tostring(two and two.trinket) .. " | "
            .. tostring(one and one.icon) .. " | " .. tostring(one and #one.ids) .. " " .. tostring(one and one.worn.why) .. " "
            .. tostring(two and two.worn.why) .. " | " .. tostring(ns.Spells:ForMe("trinket:1", "buff")) .. " "
            .. tostring(ns.Spells:ForMe("trinket:2", "buff")),
            "Trinket 1 Trinket 2 | Trinkets trinket | 13 14 | Interface\\Paperdoll\\UI-PaperDoll-Slot-Trinket | 0 empty empty | true true",
            class .. ": both trinket slots listed under Trinkets, no trinket worn, each resting on the slot's picture")
        w:Hide()
    end

    -- The Buffs bar's alone, not taken or listed anywhere else.
    Start(2, "ROGUE")
    w:Select("cd")
    Equal(tostring(Row("trinket:1") ~= nil) .. " " .. tostring(Row("trinket:2") ~= nil), "false false", "not listed on Cooldowns")
    local ok, said = B:Add("cd", "Trinket 1")
    local only = "false Trinket 1 only goes on the Buffs bar, where it lights while your trinket's buff is on you."
    Equal(tostring(ok) .. " " .. tostring(said), only, "nor taken there, by its name")
    Equal(tostring((B:Add("util", "Trinket 2"))) .. " " .. List("cd") .. List("util"), "false ", "nor on Utility")
    w:Select("debuff")
    Equal(tostring(Row("trinket:1") ~= nil) .. " " .. tostring((B:Add("debuff", "Trinket 1"))) .. " " .. List("debuff"),
        "false false ", "nor on Debuffs")
    w:Select("buff")
    local row = Row("trinket:1")
    Equal(tostring(row ~= nil) .. " | " .. tostring(row and S[row.rank].text) .. " | " .. tostring(row and row.check.hint(row.check)),
        "true |  | Put Trinket 1 on Buffs. No trinket is in that slot, so it shows as missing.",
        "listed on Buffs, saying why it would show missing")
    row.check:Click()
    Row("trinket:2").check:Click()
    Equal(List("buff") .. " | " .. tostring(ns.CustomSpells()["Trinket 1"]), "trinket:1,trinket:2 | nil",
        "both ticked onto Buffs, kept by their keys, nothing remembered")
    row = Row("trinket:1")
    Equal(row.check.hint(row.check), "Take Trinket 1 off Buffs. No trinket is in that slot, so it shows as missing.",
        "ticked, its hint still says why it's missing")
    ok, said = B:Transfer("buff", "cd", "trinket:1")
    Equal(tostring(ok) .. " " .. tostring(said), only, "nor moved to Cooldowns once on")
    w:Hide()

    -- Trinkets and what each one's use casts, as the game says: Earthstrike
    -- buffs you itself; Gri'lek's Charm of Might gives rage (no buff); the
    -- Pager casts another spell that buffs you; Darkmoon Card: Heroism has
    -- only an equip (if the game named it, a passive).
    local uses = { [21180] = { "Earthstrike", 25891 }, [19951] = { "Blood Fury", 24571 },
        [274761] = { "Parachute-Priest Pager", 1295272 }, [19287] = { "Heroism", 23689 } }
    local itemSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id)
        local use = uses[id]
        if use then return use[1], use[2] end
        return itemSpell(id)
    end
    local function IDs(set)
        local list = {}
        for id in pairs(set or {}) do list[#list + 1] = id end
        table.sort(list)
        return table.concat(list, ",")
    end
    local function Glows(holder)
        local host = holder.glowHost
        return tostring(host ~= nil and host.glow ~= nil and S[host.glow].shown == true and S[host].alpha ~= 0)
    end
    local function Shows(holder)
        return table.concat({ tostring(holder:IsShown()), tostring(S[holder.icon].texture), tostring(S[holder.label].text), Glows(holder) }, " ")
    end
    local function Note() return ns.Spells:TrinketNote(ns.Spells:Find("trinket:1")) end
    B:SetOption("buff", "showMissing", true)
    B:SetGlowMissing("buff", "trinket:1", true)
    trinket = 21180
    GearChanged()
    local buff = B:Get("buff")
    local slots = S[buff.container].slots
    local function Sent(i)
        local slot = slots["b" .. i]
        return IDs(buff.slotIDs[i]) .. " " .. tostring(slot.enabled) .. " " .. IDs(slot.enabled and slot.filters and slot.filters.includeSpellIDs)
    end
    Equal(Sent(1) .. " | " .. Shows(buff.holders[1]) .. " | " .. Sent(2) .. " | " .. Shows(buff.holders[2]),
        "25891 true 25891 | true 777 Trinket 1 true |  false  | true Interface\\Paperdoll\\UI-PaperDoll-Slot-Trinket Trinket 2 false",
        "Earthstrike worn: Trinket 1's slot told its buff, resting on the trinket's picture (glowing until it's up); Trinket 2: none")
    Equal(Note() .. " |" .. ns.BuffBar:TrinketReport(buff, 1) .. " |" .. ns.BuffBar:TrinketReport(buff, 2),
        "It lights while the buff from using Lucky Charm is on you, with its time left. | | trinket buff, item 21180, use 25891 |"
        .. " | trinket empty", "its hint says what it lights for; /ccm debug says what was read")
    -- A buff like any other: Warn at, Glow while active and Dim until Warn
    -- at go on it (its edge slot: Tools/TestAuraContainers.lua).
    B:SetWarnAt("buff", "trinket:1", 3)
    B:SetGlowActive("buff", "trinket:1", true)
    buff = B:Get("buff")
    Equal(tostring(B:ActiveUsable("buff", "trinket:1")) .. " " .. tostring(B:DimUsable("buff", "trinket:1")) .. " | "
        .. tostring(buff.warns[1]) .. " " .. tostring(buff.actives[1]), "true true | 3 true",
        "Warn at and Glow while active on it, Dim until Warn at usable")
    B:SetWarnAt("buff", "trinket:1", 0)
    B:SetGlowActive("buff", "trinket:1", false)

    -- Gri'lek's Charm of Might: its use buffs no one. Missing, glowing, saying why.
    trinket = 19951
    GearChanged()
    buff = B:Get("buff")
    Equal(Sent(1) .. " | " .. Shows(buff.holders[1]) .. " | " .. Note() .. " |" .. ns.BuffBar:TrinketReport(buff, 1),
        " false  | true 777 Trinket 1 true | Using Lucky Charm puts no buff on you, so it shows as missing. | | trinket nobuff,"
        .. " item 19951, use 24571", "a use that buffs no one: no spells, missing and glowing, its hint saying why")
    -- No use at all; and a passive, had the game named its equip.
    trinket = 11815
    GearChanged()
    local nouse = Sent(1) .. " | " .. Note()
    trinket = 19287
    says[23689] = true
    GearChanged()
    Equal(nouse .. " | " .. Sent(1) .. " | " .. Note() .. " | " .. ns.BuffBar:TrinketReport(B:Get("buff"), 1),
        " false  | Lucky Charm has no use, so it shows as missing. |  false  | Lucky Charm has no use, so it shows as missing. |"
        .. "  | trinket nouse, item 19287, use 23689", "no use, or only a passive one: missing, saying so")
    -- The Pager: its buff is the spell its use casts.
    trinket = 274761
    GearChanged()
    Equal(Sent(1), "1295661 true 1295661", "the Pager: its slot told the buff its use casts (1295661), not the use (1295272)")
    -- Lifegiving Gem: its use (23725) is a dummy whose script casts the buff
    -- (23782, more max health for 20 s), which the game's tables don't link.
    uses[19341] = { "Gift of Life", 23725 }
    trinket = 19341
    GearChanged()
    buff = B:Get("buff")
    Equal(Sent(1) .. " | " .. Note() .. " |" .. ns.BuffBar:TrinketReport(buff, 1),
        "23782 true 23782 | It lights while the buff from using Lucky Charm is on you, with its time left. | | trinket buff,"
        .. " item 19341, use 23725", "Lifegiving Gem: its slot told the buff its use's script casts (23782), not \"puts no buff on you\"")

    -- Not loaded yet: asked for, missing meanwhile, saying so; read again as
    -- it arrives (another item arriving changes nothing).
    local loaded, asked = {}, {}
    C_Item.IsItemDataCachedByID = function(id) return loaded[id] == true end
    C_Item.RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end
    trinket = 21670
    GearChanged()
    local waiting = Sent(1) .. " | " .. Note() .. " | " .. table.concat(asked, ",") .. " " .. tostring(ns.Spells:TrinketWaiting(21670))
        .. " " .. tostring(ns.Spells:TrinketWaiting(118))
    loaded[21670], uses[21670] = true, { "Badge of the Swarmguard", 26480 }
    Settle("GET_ITEM_INFO_RECEIVED", 118)
    local other = Sent(1)
    Settle("GET_ITEM_INFO_RECEIVED", 21670)
    Equal(waiting .. " | " .. other .. " | " .. Sent(1), " false  | The game hasn't loaded Lucky Charm yet. It's read again once it has."
        .. " | 21670 true false |  false  | 26480 true 26480", "not loaded: asked for, missing, saying so; once it arrives, its buff")
    C_Item.IsItemDataCachedByID, C_Item.RequestLoadItemDataByID = nil, nil

    -- The game won't say what's worn: as last read.
    local inventory = _G.GetInventoryItemID
    _G.GetInventoryItemID = function(unit, slot)
        if slot == 13 then return SECRET end
        return inventory(unit, slot)
    end
    GearChanged()
    Equal(Sent(1) .. " " .. tostring(ns.Spells:Find("trinket:1").worn.item), "26480 true 26480 21670",
        "the game won't say what's worn: still as last read")
    _G.GetInventoryItemID = inventory

    -- Changed in a fight: nothing read or sent to the container then; read
    -- and sent as it ends.
    trinket = 21180
    GearChanged()
    local calls = containerCallsInCombat
    lockdown = true
    Fire("PLAYER_REGEN_DISABLED")
    trinket = 19951
    GearChanged()
    local fought = Sent(1) .. " " .. tostring(ns.Spells:Find("trinket:1").worn.item) .. " " .. tostring(ns.Spells:TrinketsHeld()) .. " "
        .. (containerCallsInCombat - calls)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fought .. " | " .. Sent(1) .. " " .. tostring(ns.Spells:Find("trinket:1").worn.item) .. " " .. tostring(ns.Spells:TrinketsHeld()),
        "25891 true 25891 21180 true 0 |  false  19951 false",
        "changed in a fight: still Earthstrike's, nothing read or sent; as it ends, read and sent (no buff now)")

    -- Only when missing, on a packed bar: shown while its buff isn't on you.
    trinket = 21180
    B:SetOption("buff", "showMissing", false)
    B:SetOnlyWhenMissing("buff", "trinket:1", true)
    GearChanged()
    buff = B:Get("buff")
    local missing = tostring(buff.holders[1]:IsShown()) .. " " .. Sent(1)
    PlayerAuras[25891] = true
    Fire("UNIT_AURA", "player")
    NextFrame(B)
    Equal(missing .. " | " .. tostring(buff.holders[1]:IsShown()) .. " " .. tostring(slots.b1.enabled), "true 25891 true 25891 | false false",
        "Only when missing: shown while Earthstrike's buff is off you, gone once it's on")
    PlayerAuras[25891] = nil
    B:SetOnlyWhenMissing("buff", "trinket:1", false)
    C_Item.GetItemSpell = itemSpell
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- A trinket's key on a cooldown bar (only an edited profile could put it
-- there): no icon for it, which would be a spell icon with no spell.
;(function()
    Start(2, "ROGUE", { useBars = true, notesSeen = "dev", everyone = "Shared",
        profiles = { Shared = { joins = { buff = {}, debuff = {} }, cd = { "trinket:1", "Sinister Strike" }, util = { "trinket:2" },
            buff = {}, debuff = {} } } }, { { name = "Sinister Strike", subName = "Rank 1", spellID = 1752, iconID = 8 } })
    B:Changed()
    NextFrame(B)
    local cd = B:Get("cd")
    Equal(cd.count .. " " .. tostring(cd.icons[1] and cd.icons[1].name) .. " " .. B:Get("util").count, "1 Sinister Strike 0",
        "a trinket's buff on Cooldowns or Utility: no icon there")
    Equal(#printed, 0, "no errors")
    w:Hide()
end)()

-- Reincarnation is passive, but its hour's cooldown shows whether a shaman
-- can come back, so it goes on the cooldown bars like an active spell
-- (the user's call): searched for, typed, by its ID, dragged or saved.
Start(8, "SHAMAN")
w:Select("cd")
Search("reinc")
Equal(tostring((Other("Reincarnation")) ~= nil), "true", "searching by name offers it")
Search("")
ok, said = B:Add("cd", "Reincarnation")
Equal(tostring(ok) .. " " .. tostring(List("cd"):find("Reincarnation", 1, true) ~= nil), "true true", "typed by name: on Cooldowns")
Equal(said:find("is passive", 1, true) == nil, true, "with no passive note")
w:Hide()
Start(8, "SHAMAN")
ok, said = B:Add("util", "20608")
Equal(tostring(ok) .. " " .. tostring(List("util"):find("Reincarnation", 1, true) ~= nil), "true true", "by its ID on Utility")
w:Hide()
Start(8, "SHAMAN")
w:Select("util")
cursor = { "spell", 1, "spell", 20608 }
Drop(page.tray)
Equal(tostring(List("util"):find("Reincarnation", 1, true) ~= nil) .. " " .. tostring(cursor == nil), "true true",
    "dragged from the spellbook: on the bar, off the cursor")
cursor = nil
w:Hide()
Start(8, "SHAMAN", { useBars = true, notesSeen = "dev", everyone = "Shared", custom = { Reincarnation = { 20608 } },
    profiles = { Shared = { joins = { buff = {}, debuff = {} }, cd = { "Reincarnation" }, util = {}, buff = {}, debuff = {} } } })
Equal(table.concat((B:Mine("cd")), ",") .. "|" .. B:Get("cd").count, "Reincarnation|1", "saved, it shows on the shaman's bar")
w:Hide()
Start(8, "SHAMAN", { useBars = true, notesSeen = "dev", everyone = "Shared", custom = { Reincarnation = { 21169 } },
    profiles = { Shared = { joins = { buff = {}, debuff = {} }, cd = {}, util = { "Reincarnation" }, buff = {}, debuff = {} } } })
Equal(table.concat((B:Mine("util")), ",") .. "|" .. B:Get("util").count, "Reincarnation|1", "saved by its resurrection's ID: shows too")
w:Hide()

-- Parry is simply always on: an NPC's Parry buff, with its name and icon,
-- isn't its. Turned away from the Buffs bar; saved, hidden but kept.
Start(1, "WARRIOR")
ok, said = B:Add("buff", "3127")
Equal(tostring(ok) .. " " .. said .. " " .. List("buff"), "false Parry is passive, so there's nothing to track. ",
    "Parry turned away from the Buffs bar")
w:Hide()
Start(1, "WARRIOR", { useBars = true, notesSeen = "dev", everyone = "Shared", custom = { Parry = { 3127 } },
    profiles = { Shared = { joins = { buff = {}, debuff = {} }, cd = {}, util = {}, buff = { "Parry" }, debuff = {} } } })
Equal(table.concat((B:Mine("buff")), ",") .. "|" .. B:Get("buff").count .. "|" .. List("buff"), "|0|Parry",
    "saved, it shows for no one and stays")
w:Hide()

-- Inspiration's talent names its armor buff, which has another icon: on the
-- Buffs bar it's lit by that buff.
Start(1, "PRIEST")
w:Select("buff")
cursor = { "spell", 1, "spell", 14892 }
Equal(Drop(page.tray) .. " " .. List("buff") .. " " .. table.concat(ns.Spells:Find("Inspiration").ids, ","),
    "Added Inspiration to Buffs. Inspiration 14892,14893", "the Inspiration talent onto the Buffs page, lit by its buff")
w:Select("cd")
cursor = { "spell", 1, "spell", 14892 }
Equal(Drop(page.tray) .. " " .. List("cd"), "Inspiration is passive. Only its buff can be tracked, on the Buffs bar. ",
    "not onto the Cooldowns page")
w:Hide()

-- The game data decides for what it covers, whatever the game says, and
-- the game isn't asked. A spell it doesn't cover (one from a later build):
-- the game says, once; a hidden answer, an error or no way to ask leaves
-- it as any other spell.
Start(6, "HUNTER")
says[5227], says[8921] = false, true
ok, said = B:Add("cd", "5227")
Equal(tostring(ok) .. " " .. said .. " " .. #asks, "false Underwater Breathing is passive, so there's nothing to track. 0",
    "Underwater Breathing is passive by the data, though the game says otherwise, and it isn't asked")
ok = B:Add("cd", "8921")
Equal(tostring(ok) .. " " .. List("cd") .. " " .. #asks, "true Moonfire 0", "Moonfire is active by the data, though the game says otherwise")
says[1400001], says[1400002], says[1400003] = true, SECRETS.boolean, "error"
ok, said = B:Add("util", "1400001")
Equal(tostring(ok) .. " " .. said .. " " .. table.concat(asks, ","), "false Moonlit Path is passive, so there's nothing to track. 1400001",
    "a spell the data doesn't cover, passive by the game")
B:Add("util", "1400001")
Equal(table.concat(asks, ","), "1400001", "asked once")
Equal(tostring((B:Add("util", "1400002"))) .. " " .. tostring((B:Add("util", "1400003"))), "true true",
    "a hidden answer or an error: it goes on")
_G.C_Spell.IsSpellPassive = nil
Equal(tostring((B:Add("util", "1400004"))) .. " " .. List("util"), "true Starlit Path,Sunlit Path,Dawnlit Path",
    "no way to ask: it goes on")
-- One the game called passive, saved before passives were turned away, shows for no one.
ForeverEnhancedCooldownManagerDB.custom["Moonlit Path"] = { 1400001 }
table.insert(ns.BarData("util").spells, "Moonlit Path")
B:Changed()
Equal(table.concat((B:Mine("util")), ",") .. " " .. B:Get("util").count, "Starlit Path,Sunlit Path,Dawnlit Path 3",
    "a saved spell the game called passive stays off")
-- A passive saved by its name alone, with no IDs remembered for it, is
-- judged by the game data's IDs for that name: a night elf's Quickness.
_G.UnitRace = function() return "Race", "Race", 4 end
table.insert(ns.BarData("util").spells, "Quickness")
B:Changed()
Equal(tostring(ns.Spells:Find("Quickness")) .. " " .. tostring(ns.Spells:ForMe("Quickness", "util")) .. " "
    .. table.concat((B:Mine("util")), ","), "nil false Starlit Path,Sunlit Path,Dawnlit Path",
    "a night elf's Quickness saved by name alone stays off too")
-- A hunter's Frost Resistance is his pet's, a passive: the Beast Training
-- spell that teaches it no longer stands for it in the data, and had
-- nothing to track either.
table.insert(ns.BarData("util").spells, "Frost Resistance")
B:Changed()
Equal(tostring(ns.Spells:ForMe("Frost Resistance", "util")), "false", "a hunter's Frost Resistance, his pet's passive, stays off")
-- A name the data has active IDs for as well isn't taken for passive: a
-- mage's Frostbite (the talent, and the freeze it gives) saved by name.
_G.UnitClass = function() return "Mage", "MAGE" end
table.insert(ns.BarData("util").spells, "Frostbite")
B:Changed()
Equal(tostring(ns.Spells:ForMe("Frostbite", "util")), "true", "a mage's Frostbite, passive and active IDs, stays")
w:Hide()

-- Every race-limited spell in the game data, for every race and class: an
-- active one shows on the Cooldowns and Utility bars only for its race (and
-- class, where only some classes get it), and on the Debuffs bar the same; a
-- passive never does. On the Buffs bar an active racial shows for its race,
-- and a race-only class spell (one a player of that race can cast on you)
-- for anyone; a passive only with a buff of its own (Plainsrunning, for a
-- tauren). Each added as by name: its first ID in the data, or the game's ID
-- for the two active ones the data has no IDs for.
local unlisted = { ["Faction Banner"] = 1229504, ["Rapid Regeneration"] = 1260270 }
local names, first, custom, missing = {}, {}, {}, {}
for name in pairs(data.SPELL_RACES) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
    local ids = data.RANKS[name] or data.PASSIVES[name]
    if not ids then missing[#missing + 1] = name end
    first[name] = ids and ids[1] or unlisted[name]
    custom[name] = { first[name] }
end
Equal(table.concat(missing, ","), "Faction Banner,Rapid Regeneration", "the only two the data has no IDs for")
local passives, buffed = {}, {}
for _, name in ipairs(names) do
    if Holds(data.PASSIVES[name], first[name]) then
        passives[#passives + 1] = name
        if data.PASSIVE_BUFFS[first[name]] then buffed[#buffed + 1] = name end
    end
end
-- Build 70425 renamed the weapon specializations: Axe to Savage, Mace to
-- Earth Fury, Sword to Ruthless. Build 70753 renamed Earth Fury to Artisan's
-- Precision, and an orc's Command took Savage's place.
Equal(table.concat(passives, ","), "Artisan's Precision,Beast Slaying,Big Game Hunter,Command,Elemental Insight,"
    .. "Engineering Specialization,Expansive Mind,Galestrider Riding,Gnomish,Hardiness,Horse Riding,Kodo Riding,"
    .. "Mechanostrider Piloting,Plainsrunning,Quickness,Quickness Passive,Ram Riding,Raptor Riding,Ruthless,"
    .. "The Human Spirit,Tiger Riding,Touch of the Grave,Undead Horsemanship,Underwater Breathing,"
    .. "Wind Blessed,Wisp Spirit,Wolf Riding", "the race-limited passives in the game data")
Equal(table.concat(buffed, ","), "Plainsrunning", "of which only Plainsrunning gives a buff of its own")
-- A bar holds 40, so the first 40 go on Cooldowns and Buffs, the rest on
-- Utility and the last 40 on Debuffs: each is on a bar, so each is an entry.
local profile = { joins = { buff = {}, debuff = {} }, cd = {}, util = {}, buff = {}, debuff = {} }
for i, name in ipairs(names) do
    table.insert(i <= 40 and profile.cd or profile.util, name)
    if i <= 40 then table.insert(profile.buff, name) end
    if i > #names - 40 then table.insert(profile.debuff, name) end
end
Start(6, "HUNTER", { useBars = true, notesSeen = "dev", profiles = { Shared = profile }, everyone = "Shared", custom = custom },
    { { name = "Attack", spellID = 6603 } })
for _, id in pairs(unlisted) do says[id] = false end
local everyone = {}
for _, list in pairs(data.SPELL_RACES) do
    for race in list:gmatch("%d+") do everyone[tonumber(race)] = true end
end
local races = {}
for race in pairs(everyone) do races[#races + 1] = race end
table.sort(races)
Equal(everyone[1] and everyone[2] and everyone[3] and everyone[4] and everyone[5] and everyone[6] and everyone[7]
    and everyone[8] and everyone[95] and everyone[96], true, "every Forever race among them")
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local function In(list, value) return list ~= nil and (" " .. list .. " "):find(" " .. value .. " ", 1, true) ~= nil end
local function Expected(name, race, class)
    local id, classes = first[name], data.SPELL_CLASSES[name]
    local passive = Holds(data.PASSIVES[name], id)
    local yours = In(data.SPELL_RACES[name], race) and (classes == nil or In(classes, class))
    return {
        cd = not passive and yours,
        util = not passive and yours,
        buff = (not passive or data.PASSIVE_BUFFS[id] ~= nil) and (classes ~= nil or In(data.SPELL_RACES[name], race)),
        debuff = (not passive or data.PASSIVE_DEBUFFS[id] ~= nil) and yours,
    }
end
local BARS = { "cd", "util", "buff", "debuff" }
for _, name in ipairs(names) do
    local wrong = {}
    for _, race in ipairs(races) do
        _G.UnitRace = function() return "Race", "Race", race end
        for _, class in ipairs(CLASSES) do
            _G.UnitClass = function() return class, class end
            local want = Expected(name, race, class)
            for _, bar in ipairs(BARS) do
                local got = ns.Spells:ForMe(name, bar)
                if got ~= want[bar] then wrong[#wrong + 1] = race .. " " .. class .. " " .. bar .. " " .. tostring(got) end
            end
        end
    end
    Equal(table.concat(wrong, "; "), "", name .. ", for every race and class")
end
Equal(#ns.BarData("cd").spells + #ns.BarData("util").spells .. " " .. #ns.BarData("buff").spells .. " "
    .. #ns.BarData("debuff").spells, #names .. " 40 40", "every one on a bar")
-- On screen, for a few: the bars show just what's theirs.
for _, who in ipairs({ { 6, "HUNTER" }, { 5, "WARLOCK" }, { 7, "PRIEST" }, { 8, "MAGE" }, { 96, "DRUID" } }) do
    _G.UnitRace = function() return "Race", "Race", who[1] end
    _G.UnitClass = function() return who[2], who[2] end
    B:Changed()
    for _, bar in ipairs(BARS) do
        local want = {}
        for _, name in ipairs(ns.BarData(bar).spells) do
            if Expected(name, who[1], who[2])[bar] then want[#want + 1] = name end
        end
        Equal(table.concat((B:Mine(bar)), ",") .. " " .. B:Get(bar).count,
            table.concat(want, ",") .. " " .. math.min(#want, ns.AURA_BARS[bar] and ns.BUFF_SLOTS or #want),
            "a race " .. who[1] .. " " .. who[2] .. "'s " .. bar .. " bar")
    end
end
_G.UnitRace = function() return "Race", "Race", 6 end
_G.UnitClass = function() return "HUNTER", "HUNTER" end
Equal(tostring(Holds((B:Mine("buff")), "Plainsrunning")) .. " " .. tostring(Holds((B:Mine("cd")), "Plainsrunning")), "true false",
    "the tauren hunter's Plainsrunning is on its Buffs bar only")
w:Hide()
end

-- What's new -------------------------------------------------------------------------------

-- A first install has nothing new: the welcome shows instead, and the
-- version is noted as it does (Tools/TestLifecycle.lua reloads before then).
Environment()
ns = Load(nil)
Equal(tostring(ns.NotesSeen()), "nil", "a first install notes nothing before the welcome shows")
for _, timer in ipairs(timers) do timer() end
Equal(FECMNotes == nil or not S[FECMNotes].shown, true, "without showing What's new")
Equal(ns.NotesSeen(), "dev", "the version noted as the welcome shows")

-- After an update it shows once, a moment after login, never in combat.
Environment()
ns = Load({ useBars = true })
Equal(tostring(ns.NotesSeen()), "nil", "an update notes the new version only as What's new shows")
Equal(FECMNotes, nil, "and waits a moment to show What's new")
lockdown = true
for _, timer in ipairs(timers) do timer() end
Equal(FECMNotes == nil and tostring(ns.NotesSeen()), "nil", "not in combat, and not noted yet")
lockdown = false
Fire("PLAYER_REGEN_ENABLED")
local notes = FECMNotes
Equal(notes ~= nil and S[notes].shown and ns.NotesSeen(), "dev", "but once the fight is over, noted as it shows")
Equal(EscapeListed("FECMNotes"), 1, "Escape closes it: it's on the game's own list")
-- (Notes still waiting for their number say "Unreleased" on their own.)
Equal(S[notes.version].text, (ns.NOTES[1].version:match("^%d") and "Version " or "") .. ns.NOTES[1].version,
    "headed with the newest notes' version")
Equal(S[notes.close.label].text, "X", "under the window's title bar")
-- Every heading and bullet, top to bottom, none overlapping.
local texts, expected = {}, 0
for _, row in ipairs(notes.flow) do
    if row.text then texts[#texts + 1] = row end
end
-- A copy from the source shows the newest release's notes and the two before
-- it (Notes.lua HISTORY = 3), newest first.
for index, entry in ipairs(ns.NOTES) do
    if index > 3 then break end
    if index > 1 then expected = expected + 1 end -- an older release's version line
    for _, section in ipairs(entry.sections) do expected = expected + 1 + #section[2] end
end
Equal(#texts, expected, "every heading and bullet listed")
Equal(S[texts[1].text].text, ns.NOTES[1].sections[1][1]:upper(), "headings in capitals")
local above
for _, row in ipairs(texts) do
    local y = -S[row.text].points[1][3]
    if above then
        Equal(y >= -S[above.text].points[1][3] + above.text:GetStringHeight(), true, "no row overlaps the one above")
    end
    if row.dot then
        local dot = -S[row.dot].points[1][3]
        Equal(dot > y and dot < y + 12, true, "each bullet's square sits beside its first line")
    end
    above = row
end
Equal(S[notes.scroll.content].height > 200, true, "the notes take their full height")
UIParent:SetHeight(800)
Fire("DISPLAY_SIZE_CHANGED")
-- Tall enough for every note, or stopped at its 620 limit (short notes fit below it).
Equal(S[notes].height <= 620 and (S[notes].height == 620 or S[notes].height > S[notes.scroll.content].height), true,
    "the window grows to fit, up to its limit")
UIParent:SetHeight(300)
Fire("UI_SCALE_CHANGED")
Equal(S[notes].height, 260, "and stays on a small screen, the notes scrolling")
S[notes].last.StopMovingOrSizing = nil
CloseSpecialWindows()
Equal(S[notes].shown, false, "Escape closes What's new")
Equal(S[notes].last.StopMovingOrSizing ~= nil, true, "stopping it moving, if it was dragged")
Equal(#bindings, 0, "no key binding changed")

-- Once per version.
local saved = ForeverEnhancedCooldownManagerDB
Environment(true)
ns = Load(saved)
for _, timer in ipairs(timers) do timer() end
Equal(FECMNotes == notes and not S[notes].shown, true, "shown once per version")

-- Any time: /ccm new, or What's new in the window.
SlashCmdList.FECM("new")
notes = FECMNotes
Equal(S[notes].shown, true, "/ccm new shows it again")
notes.done:Click()
Equal(S[notes].shown, false, "Got it closes it")
SlashCmdList.FECM("")
w = FECMFrame
Equal(S[w.news.label].text, "What's new", "What's new at the foot of the window's list")
w.news:Click()
Equal(S[notes].shown and S[w].shown, true, "opens it over the window")
CloseSpecialWindows()
Equal(tostring(S[notes].shown) .. " " .. tostring(S[w].shown), "false false", "Escape closes What's new and the window at once")
Equal(EscapeListed("FECMNotes") .. " " .. EscapeListed("FECMFrame"), "1 1", "each listed once, however often they open")

-- A released version: its own notes, then the ones before it.
_G.C_AddOns = { GetAddOnMetadata = function(_, field) assert(field == "Version"); return "@project-version@" end }
Equal(ns.Version(), "dev", "a copy straight from the source is dev")
_G.C_AddOns.GetAddOnMetadata = function() return "1.1.0" end
Environment()
ns = Load({ useBars = true, notesSeen = "1.0.0" })
Equal(ns.Version(), "1.1.0", "a release has its version from the TOC")
ns.NOTES = {
    { version = "1.2.0", sections = { { "Added", { "Later." } } } },
    { version = "1.1.0", sections = { { "Added", { "This one." } }, { "Fixed", { "A bug." } } } },
    { version = "1.0.0", sections = { { "Added", { "The first." } } } },
}
for _, timer in ipairs(timers) do timer() end
notes = FECMNotes
Equal(S[notes].shown and S[notes.version].text, "Version 1.1.0", "an update to it shows its own notes")
local rows = {}
for _, row in ipairs(notes.flow) do rows[#rows + 1] = row.rule and "--" or S[row.text].text end
Equal(table.concat(rows, "|"), "ADDED|This one.|FIXED|A bug.|--|Version 1.0.0|ADDED|The first.",
    "then the release before, under a line")
Equal(S[notes.hint].text, "See it again in the settings.", "the way back to it: the settings, not a typed command")
SlashCmdList.FECM("")
local footerVersion
for _, f in ipairs(objects) do
    if S[f].text == "v1.1.0   Options > AddOns or /ccm to open" then footerVersion = f end
end
Equal(footerVersion ~= nil, true, "the window's footer shows the version too")
_G.C_AddOns = nil

-- Rows and which way a bar grows ---------------------------------------------------------

local function At(frame)
    local p = S[frame].points[1]
    return string.format("%s %g %g", p[1], p[4], p[5])
end
Environment()
ns = Load({ useBars = true })
B = ns.Bars
local rowBar = B:Get("cd")
for _, name in ipairs({ "Moonfire", "Wrath", "Overpower", "Attack", "Thorns" }) do B:Assign(name, "cd") end
Equal(ns.BarData("cd").perRow .. " " .. At(rowBar.icons[5]), "20 TOPLEFT 160 0", "one row until told otherwise")
B:SetOption("cd", "perRow", 2)
Equal(At(rowBar.icons[1]) .. "|" .. At(rowBar.icons[2]) .. "|" .. At(rowBar.icons[5]),
    "TOPLEFT 0 0|TOPLEFT 40 0|TOPLEFT 20 -80", "two across: rows of two, the last one centred")
Equal(string.format("%gx%g", S[rowBar].width, S[rowBar].height), "76x116", "the bar fits its rows")
B:SetOption("cd", "grow", "left")
Equal(At(rowBar.icons[1]) .. "|" .. At(rowBar.icons[2]) .. "|" .. At(rowBar.icons[5]),
    "TOPLEFT 40 0|TOPLEFT 0 0|TOPLEFT 40 -80", "growing left: the first icon on the right")
B:SetOption("cd", "grow", "right")
Equal(At(rowBar.icons[5]), "TOPLEFT 0 -80", "growing right: rows start on the left")
Equal(At(rowBar), "BOTTOMLEFT -38 190", "above the action bar, it grows right from where it was")
B:SetOption("cd", "wrap", "up")
Equal(At(rowBar.icons[1]) .. "|" .. At(rowBar.icons[3]), "BOTTOMLEFT 0 0|BOTTOMLEFT 0 40", "new rows above")
B:SetOption("cd", "showNames", true)
Equal(At(rowBar.icons[3]), "BOTTOMLEFT 0 54", "with room for names between rows")
B:SetOption("cd", "showNames", false)
-- Positions saved before rows were from the centre: the bar doesn't shift.
local cdData = ns.BarData("cd")
cdData.perRow, cdData.grow, cdData.wrap = 20, "centre", "down"
cdData.x, cdData.y, cdData.point = 10, 20, nil
B:Rebuild()
Equal(At(rowBar) .. " " .. cdData.point, "TOP 10 38 TOP", "an old position kept by the top edge instead")
B:SetOption("cd", "grow", "left")
Equal(At(rowBar), "TOPRIGHT 108 38", "and by the right edge when it grows left, still in the same place")
B:SetOption("cd", "grow", "centre")
Equal(At(rowBar), "TOP 10 38", "and back")

-- The Buffs bar: fixed spots in rows, packed icons from the bar's edge.
for _, name in ipairs({ "Thorns", "Clearcasting", "Nature's Grace" }) do B:SetAura("buff", name, true) end
local buffRows = B:Get("buff")
B:SetOption("buff", "showMissing", true)
B:SetOption("buff", "perRow", 2)
Equal(At(buffRows.holders[3]), "TOPLEFT 20 -40", "fixed buff spots go in rows too")
B:SetOption("buff", "showMissing", false)
B:SetOption("buff", "grow", "left")
-- (Packed in rows of Icons per row too since 29 Nov 2026, a player's report:
-- the game's container wraps them, filling each row from the right itself.)
Equal(S[buffRows.container].points[1][1], "TOPRIGHT", "packed buffs line up from the edge the bar grows away from, by its top")
Equal(S[buffRows.container].groups.g1.layout.layoutIndex, 1, "the first one on the right: the game fills rows from there")
Equal(string.format("%gx%g", S[buffRows].width, S[buffRows].height), "76x76", "in rows of 2: the game lays those out")
B:SetOption("buff", "perRow", 12)
Equal(S[buffRows.container].points[1][1] .. " " .. S[buffRows.container].groups.g1.layout.layoutIndex .. " "
    .. string.format("%gx%g", S[buffRows].width, S[buffRows].height), "RIGHT " .. ns.BUFF_SLOTS .. " 116x36",
    "in one row as before: from the right edge, the first one on the right")
B:SetOption("buff", "perRow", 2)

-- Kept over a reload with everything else.
cdData.perRow, cdData.grow, cdData.wrap = 3, "right", "up"
saved = ForeverEnhancedCooldownManagerDB
Environment(true)
ns = Load(saved)
cdData = ns.BarData("cd")
Equal(cdData.perRow .. " " .. cdData.grow .. " " .. cdData.wrap .. " " .. tostring(cdData.point), "3 right up BOTTOMLEFT",
    "rows and grow kept over a reload, the position held by the edge it grows from")

-- Layouts around the Personal Resource Display --------------------------------------------

function Proto:GetRect()
    local r = S[self].rect
    if r then return r[1], r[2], r[3], r[4] end
end
local prd
local function Display()
    prd = Blizzard(New("Frame"), "PersonalResourceDisplayFrame")
    S[prd].rect = { 400, 300, 200, 20 } -- its middle 90 below the middle of the screen
    rawset(prd, "HealthBarsContainer", New("Frame", prd))
    S[prd.HealthBarsContainer].rect = { 400, 305, 200, 15 }
    rawset(prd, "PowerBar", New("StatusBar", prd))
    S[prd.PowerBar].rect = { 400, 300, 200, 5 }
    -- Beside its fill: what a cast will cost, and the flash of power just spent.
    rawset(prd.PowerBar, "ManaCostPredictionBar", New("Texture", prd.PowerBar))
    rawset(prd.PowerBar, "FeedbackFrame", New("Frame", prd.PowerBar))
    rawset(prd.PowerBar.FeedbackFrame, "BarTexture", New("Texture", prd.PowerBar.FeedbackFrame))
    rawset(prd.PowerBar.FeedbackFrame, "LossGlowTexture", New("Texture", prd.PowerBar.FeedbackFrame)) -- its glow, as in game
    rawset(prd, "AlternatePowerBar", false)
    rawset(prd, "ClassFrameContainer", false)
    rawset(prd, "defaultBarWidth", 200)
    rawset(prd, "barWidthPercent", 100)
    -- Blizzard's own Bar Width setting.
    rawset(prd, "UpdateBarWidth", function(self)
        local width = self.defaultBarWidth * self.barWidthPercent / 100
        for _, part in ipairs({ self, self.HealthBarsContainer, self.PowerBar }) do part:SetWidth(width) end
    end)
    -- Blizzard's: the addon only reads its keys, never writes one.
    getmetatable(prd).__newindex = function(_, key) error("wrote key " .. tostring(key) .. " on Blizzard's display", 2) end
    _G.PersonalResourceDisplayFrame = prd
end
Environment()
_G.hooksecurefunc = function(t, key, hook)
    local original = t[key]
    rawset(t, key, function(...)
        if original then original(...) end
        hook(...)
    end)
end
Display()
ns = Load({ useBars = true, prdSkin = false })
B = ns.Bars
local L = ns.Layout
Equal(L:Active(), false, "no layout until one is picked")
for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
B:Assign("Attack", "util")
local ok, message = L:Apply("pyramid")
Equal(ok and message, "Pyramid is set up. Tick spells for each bar, then size them to taste.", "a preset in one click")
local cd, util = ns.BarData("cd"), ns.BarData("util")
Equal(cd.perRow .. " " .. cd.size .. " " .. util.perRow .. " " .. util.size .. " " .. cd.spacing, "6 36 5 36 0",
    "each bar's icons across, its own icon size kept, and the icons flush")
Equal(At(B:Get("cd")), "BOTTOM 0 -80", "Cooldowns right on top of the display")
Equal(At(B:Get("util")), "TOP 0 -100", "Utility right under it")
Equal(At(B:Get("buff")) .. " " .. At(B:Get("debuff")), "TOP 0 -136 TOP 0 -136", "empty bars take no room")
Equal(string.format("%g %g", S[prd].width, S[prd.PowerBar].width), "216 216", "the display as wide as the widest row")
B:AddBar("buff")
L:Stack()
Equal(string.format("%g %g %g", S[prd].width, S[prd.PowerBar].width, ns.BarData("buff2").perRow), "216 216 " .. ns.BarData("buff").perRow,
    "a new, empty Buffs 2 doesn't stretch the display, and starts with Buffs' icons across")
B:RemoveBar("buff2")
L:Stack()
-- The rows touch unless you give them room.
L:SetGap(6)
Equal(At(B:Get("cd")) .. " " .. At(B:Get("util")) .. " " .. ns.LayoutData().gap, "BOTTOM 0 -74 TOP 0 -106 6",
    "room between the rows and the display when asked for")
L:SetGap(99)
Equal(ns.LayoutData().gap, 20, "up to 20")
L:SetGap(0)
Equal(At(B:Get("cd")), "BOTTOM 0 -80", "and touching again")
B:SetUnlocked(true)
Equal(At(B:Get("debuff")), "TOP 0 -172", "unlocked, empty bars show, so they get room")
B:SetUnlocked(false)
-- More spells than fit across: the row wraps, and the rows below move down.
B:Assign("Thorns", "util")
B:SetOption("util", "perRow", 1)
Equal(string.format("%g", S[B:Get("util")].height), "72", "Utility wraps onto a second row")
B:SetAura("buff", "Thorns", true)
Equal(At(B:Get("buff")), "TOP 0 -172", "the bar under it moves down")

-- Blizzard setting its own width puts the match back.
prd:UpdateBarWidth()
Equal(S[prd].width, 216, "the match comes back after Blizzard's Bar Width")
-- The display moved in Edit Mode: the bars follow once it closes.
S[prd].rect, S[prd.HealthBarsContainer].rect, S[prd.PowerBar].rect = { 400, 200, 200, 20 }, { 400, 205, 200, 15 }, { 400, 200, 200, 5 }
EditModeManagerFrame:Show()
EditModeManagerFrame:Hide()
Equal(At(B:Get("cd")), "BOTTOM 0 -180", "the bars follow the display")
-- Hidden until combat, the game can't say where it is: where it was last seen.
S[prd].rect, S[prd.HealthBarsContainer].rect, S[prd.PowerBar].rect = nil, nil, nil
L:Stack()
Equal(At(B:Get("cd")), "BOTTOM 0 -180", "a hidden display: where it was last seen")
-- As it shows, the bars are stacked around it again.
S[prd].rect, S[prd.HealthBarsContainer].rect, S[prd.PowerBar].rect = { 400, 250, 200, 20 }, { 400, 255, 200, 15 }, { 400, 250, 200, 5 }
prd:Hide()
prd:Show()
Equal(At(B:Get("cd")), "BOTTOM 0 -130", "stacked again as it shows")
-- Something going wrong placing the rows as it shows or hides: told once,
-- and never handed back to Blizzard's code.
do
    local Stack, before = L.Stack, #printed
    L.Stack = function() error("a fault placing the rows") end
    local fine = pcall(prd.Hide, prd) and pcall(prd.Show, prd) and pcall(prd.Hide, prd) and pcall(prd.Show, prd)
    L.Stack, L.lastError = Stack, nil
    Equal(tostring(fine) .. " " .. (#printed - before) .. " " .. tostring(tostring(printed[#printed]):match(
        "couldn't place your bars round the Personal Resource Display%. Please report this: .*a fault placing the rows") ~= nil),
        "true 1 true", "a fault placing the rows as the display shows or hides: told once, nothing handed back")
    for i = #printed, before + 1, -1 do printed[i] = nil end
end
S[prd].rect, S[prd.HealthBarsContainer].rect, S[prd.PowerBar].rect = { 400, 200, 200, 20 }, { 400, 205, 200, 15 }, { 400, 200, 200, 5 }
L:Stack()
-- Edit Mode's Hide Health Bar hides the container, not the health bar in
-- it: the rows then sit flush on the power bar.
do
    local health = New("StatusBar", prd.HealthBarsContainer)
    S[health].rect = { 400, 205, 200, 15 }
    rawset(prd.HealthBarsContainer, "healthBar", health)
    L:Stack()
    Equal(At(B:Get("cd")) .. " " .. At(B:Get("util")), "BOTTOM 0 -180 TOP 0 -200", "the health bar counts while it shows")
    prd.HealthBarsContainer:Hide()
    L:Stack()
    Equal(At(B:Get("cd")) .. " " .. At(B:Get("util")), "BOTTOM 0 -195 TOP 0 -200", "Hide Health Bar: flush on the power bar")
    prd.HealthBarsContainer:Show()
    rawset(prd.HealthBarsContainer, "healthBar", nil)
    L:Stack()
    Equal(At(B:Get("cd")), "BOTTOM 0 -180", "and on the health bar again once it shows")
end

-- Undo puts back what the preset changed.
ok, message = L:Undo()
Equal(message .. " " .. ns.BarData("cd").perRow .. " " .. tostring(L:Active()), "Put back as it was. 20 false", "Undo")
Equal(S[prd].width, 200, "and the display gets Blizzard's width back")
Equal(L.undo, nil, "once")
Equal(tostring(ns.LayoutData().preset), "nil", "from no layout, no preset is left marked")
-- Undo back to your own layout: no preset marked, and icon sizes you set
-- after picking one stay, since a layout never changes them.
L:Apply("pyramid")
L:SetAcross("cd", 7)
L:Apply("wide")
B:SetOption("cd", "size", 48)
L:Undo()
Equal(tostring(ns.LayoutData().preset) .. " " .. ns.BarData("cd").size .. " " .. ns.BarData("cd").perRow, "nil 48 7",
    "Undo puts your own layout back, keeping the size you set")
B:SetOption("cd", "size", 36)

-- Dragging a bar leaves the layout; Line up stacks them again.
L:Apply("pyramid")
B:SetUnlocked(true)
S[B:Get("util")].cx, S[B:Get("util")].cy = 300, 300
S[B:Get("util").mover].scripts.OnDragStart()
S[B:Get("util").mover].scripts.OnDragStop()
Equal(tostring(L:Active()) .. " " .. tostring(L.moved), "false true", "a bar dragged by hand leaves the layout")
Equal(S[prd].width, 200, "the display's own width again")
B:SetUnlocked(false)
ok, message = L:LineUp()
Equal(tostring(L:Active()) .. " " .. message, "true Your bars are stacked again.", "lined up again")
Equal(At(B:Get("util")), "TOP 0 -200", "back under the display")

-- Changing rows: how many fit across, swapping bars, and moving the display.
L:SetAcross("cd", 7)
Equal(ns.BarData("cd").perRow .. " " .. tostring(ns.LayoutData().preset), "7 nil", "one more across, as your own layout")
Equal(S[prd].width, 7 * 36, "the display follows the widest row")
Equal(L:CanSwap("cd", -1), false, "the top row can't go higher")
L:Swap("util", -1)
local layout = ns.LayoutData()
Equal(table.concat(layout.above, ",") .. "|" .. table.concat(layout.below, ","), "util|cd,buff,debuff",
    "Utility swapped into the top row, Cooldowns into its place")
cd, util = ns.BarData("cd"), ns.BarData("util")
Equal(util.perRow .. " " .. util.size .. " " .. cd.perRow .. " " .. cd.size, "7 36 5 36", "the rows keep how many fit across; each bar keeps its size")
Equal(util.wrap .. " " .. At(B:Get("util")), "up BOTTOM 0 -180", "Utility sits on the display, growing up")
L:Swap("util", 1)
Equal(table.concat(layout.above, ",") .. " " .. ns.BarData("cd").perRow, "cd 7", "and back")
Equal(tostring(L:CanMoveDisplay(-1)) .. " " .. tostring(L:CanMoveDisplay(1)), "true true", "the display can move either way")
L:MoveDisplay(1)
Equal(table.concat(layout.above, ",") .. "|" .. table.concat(layout.below, ","), "cd,util|buff,debuff",
    "moving the display down puts the row under it above it")
Equal(At(B:Get("util")) .. " " .. At(B:Get("cd")), "BOTTOM 0 -180 BOTTOM 0 -144", "flush on top of it, the row above making room")
L:MoveDisplay(-1)
Equal(table.concat(layout.below, ","), "util,buff,debuff", "and back up")

-- Beside the display.
L:Apply("sides")
Equal(At(B:Get("buff")) .. " " .. ns.BarData("buff").grow, "TOPRIGHT -100 -172 left", "Buffs left of the display, growing left")
Equal(At(B:Get("debuff")) .. " " .. ns.BarData("debuff").grow, "TOPLEFT 100 -172 right", "Debuffs right of it, growing right")
Equal(table.concat(L:Rows(), ","), "cd,buff,debuff,util", "in order, the ones beside the display in the middle")
L:Swap("buff", -1)
Equal(ns.LayoutData().left .. " " .. ns.LayoutData().above[1] .. " " .. ns.BarData("buff").perRow, "cd buff 8",
    "a bar beside the display swaps with the row above, taking its shape")

-- A row of your own pick for the display to match (a player's idea): its
-- bar's row, wherever that is; your widest while that bar has none.
do
    local function Rows()
        local names = {}
        for _, row in ipairs(L:MatchRows()) do names[#names + 1] = table.concat(row.line, "+") .. " " .. row.width end
        return table.concat(names, ", ")
    end
    L:Apply("pyramid")
    Equal(Rows(), "cd 216, util 180, buff 144", "the rows to pick from, top to bottom: empty ones aren't offered")
    Equal(ns.Get("prdMatchRow") .. " " .. tostring(L:MatchRow()) .. string.format(" %g", S[prd].width), "widest nil 216", "your widest at first")
    ns.Set("prdMatchRow", "util")
    L:Stack()
    Equal(string.format("%g %g", S[prd].width, S[prd.PowerBar].width), "180 180", "Utility picked: as wide as its row, though Cooldowns is wider")
    L:SetAcross("util", 4)
    Equal(S[prd].width, 4 * 36, "it follows that row as it changes")
    L:Swap("util", -1)
    Equal(string.format("%g %g", L:MatchRow().width, S[prd].width), string.format("%g %g", L:RowsWidth(), L:RowsWidth()), "and the bar, when it changes rows")
    L:TakeOut("util")
    Equal(tostring(L:MatchRow()) .. " " .. tostring(S[prd].width == L:WidestRow()) .. " " .. ns.Get("prdMatchRow"), "nil true util",
        "taken out: your widest row, the pick kept")
    L:PutBack("util")
    Equal(tostring(S[prd].width == L:MatchRow().width), "true", "put back: its row again")
    ns.Set("prdMatchRow", "buff3")
    Equal(tostring(L:MatchRow()) .. " " .. tostring(L:RowsWidth() == L:WidestRow()), "nil true", "a bar you don't have: your widest")
    ns.Set("prdMatchRow", "widest")
    Equal(tostring(ns.Valid("prdMatchRow", "totems")) .. " " .. tostring(ns.Valid("prdMatchRow", "debuff2")) .. " "
        .. tostring(ns.Valid("prdMatchRow", "soup")), "true true false", "only a row there can be")
    local went = {}
    for i = 1, #L:MatchRows() + 1 do
        L:NextMatchRow()
        went[i] = ns.Get("prdMatchRow")
    end
    Equal(went[#went] .. " " .. #went .. " " .. tostring(went[1] == L:MatchRows()[1].line[1]), "widest 4 true", "each click the next, then round again")
    L:Apply("sides")
    L:Swap("buff", -1)
end

-- Match off: Blizzard's width.
ns.Set("prdMatch", false)
L:Stack()
Equal(S[prd].width, 200, "matching off gives Blizzard's width back")
ns.Set("prdMatch", true)
L:Stack()

-- Never in combat.
lockdown = true
ok, message = L:Apply("wide")
Equal(tostring(ok) .. " " .. message, "false Finish combat first.", "presets wait for the fight to end")
Equal(select(2, L:SetAcross("cd", 3)), "Finish combat first.", "so do row changes")
L:Stack()
Equal(B:Get("buff").pendingLayout, true, "the Buffs bar moves after the fight")
lockdown = false
Fire("PLAYER_REGEN_ENABLED")
Equal(L.pending, nil, "and it's stacked again then")

-- Reset positions ends the layout; it's kept over a reload.
L:Apply("funnel")
Equal(table.concat(ns.LayoutData().above, ","), "debuff,buff,util,cd", "everything above the display")
saved = ForeverEnhancedCooldownManagerDB
Environment(true)
Display()
ns = Load(saved)
Equal(tostring(ns.LayoutData().on) .. " " .. ns.LayoutData().preset .. " " .. table.concat(ns.LayoutData().above, ","),
    "true funnel debuff,buff,util,cd", "the layout kept over a reload")
ns.Bars:ResetPositions()
Equal(ns.Layout:Active(), false, "Reset positions ends the layout")

-- Move the stack on its own (a Discord player who plays with the display off) -------------------
-- Off by default. Ticked, the stack sits where it always has until its
-- handle is dragged: a gold box of the addon's own, over the stack's middle,
-- while the bars are unlocked. Let go, the rows stack round that spot, the
-- display no part of it (wherever it is). Through Snap to grid like a bar,
-- its own bars left out of the lines; never in a fight; Reset positions puts
-- it back; unticked, the rows follow the display again and the spot is kept.
;(function()
Environment()
Display()
ns = Load({ useBars = true, prdSkin = false })
B, L = ns.Bars, ns.Layout
local before = #printed
for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
B:Assign("Attack", "util")
L:Apply("pyramid")
local layout = ns.LayoutData()
local function Spots() return At(B:Get("cd")) .. " | " .. At(B:Get("util")) end
Equal(tostring(layout.freeStack) .. " " .. tostring(layout.closeRows) .. " " .. tostring(layout.stackX) .. " " .. Spots(),
    "false false nil BOTTOM 0 -80 | TOP 0 -100", "both off by default, no spot of its own: round the display as ever")
local ok, message = L:SetFreeStack(true)
Equal(tostring(ok) .. " " .. message .. " " .. Spots() .. " " .. tostring(L.handle),
    "true Unlock bars and drag the purple stack handle to move your rows. BOTTOM 0 -80 | TOP 0 -100 nil",
    "ticked: nothing moves until the handle is dragged, and no handle made while the bars are locked")
B:SetUnlocked(true)
local handle = L.handle
Equal(tostring(S[handle].shown) .. " " .. At(handle) .. " " .. S[handle.label].text .. " " .. tostring(S[handle].parent == UIParent),
    "true CENTER 0 -90 Drag to move stack true", "unlocked: the handle shows over the stack's middle, the display's, a frame of the addon's own")
-- Dragged through Snap to grid, the stack's own bars left out of its lines
-- (Snap.lua stood in for here: Tools/TestSnap.lua checks it).
local seen, apart, finished = nil, nil, nil
ns.Snap = { Begin = function(_, frame, set) seen, apart = frame, set end, Finish = function(_, frame) finished = frame end }
S[handle].cx, S[handle].cy = 600, 250
S[handle].scripts.OnDragStart(handle)
S[handle].scripts.OnDragStop(handle)
ns.Snap = nil
Equal(tostring(seen == handle) .. " " .. tostring(finished == handle) .. " " .. tostring(apart[B:Get("cd")]) .. " "
    .. tostring(apart[B:Get("util")]) .. " " .. tostring(apart[handle]), "true true true true nil",
    "dragged like a bar's mover, through Snap to grid, its own bars left out of the lines")
Equal(layout.stackX .. " " .. layout.stackY .. " | " .. Spots() .. " | " .. At(handle),
    "100 -150 | BOTTOM 100 -150 | TOP 100 -150 | CENTER 100 -150",
    "let go: its spot kept, the rows round it, touching with no room for the display, the handle over their middle")
-- The display moving (or not there) changes nothing now.
S[prd].rect, S[prd.HealthBarsContainer].rect, S[prd.PowerBar].rect = { 400, 200, 200, 20 }, { 400, 205, 200, 15 }, { 400, 200, 200, 5 }
L:Stack()
Equal(Spots(), "BOTTOM 100 -150 | TOP 100 -150", "the display moved: the stack stays where you put it")
-- Never in a fight; one started mid-drag lets go where it is.
lockdown = true
S[handle].scripts.OnDragStart(handle)
Equal(tostring(handle.dragging), "nil", "in a fight it can't be picked up")
lockdown = false
S[handle].scripts.OnDragStart(handle)
S[handle].cx, S[handle].cy = 500, 300
Fire("PLAYER_REGEN_DISABLED")
Equal(tostring(handle.dragging) .. " " .. layout.stackX .. " " .. layout.stackY .. " " .. Spots(), "nil 0 -100 BOTTOM 0 -100 | TOP 0 -100",
    "a fight starting mid-drag lets go where it is, before the game locks the bars")
Fire("PLAYER_REGEN_ENABLED")
-- Locked: the handle goes.
B:SetUnlocked(false)
Equal(tostring(S[handle].shown), "false", "locked: no handle")
-- Unticked: the display again, the spot kept for next time.
L:SetFreeStack(false)
Equal(Spots() .. " " .. tostring(layout.stackX), "BOTTOM 0 -180 | TOP 0 -200 0", "unticked: round the display again, the spot kept")
L:SetFreeStack(true)
Equal(Spots(), "BOTTOM 0 -100 | TOP 0 -100", "ticked again: back where you put it")
-- Kept over a reload, with the layout.
saved = ForeverEnhancedCooldownManagerDB
Environment(true)
Display()
ns = Load(saved)
B, L = ns.Bars, ns.Layout
layout = ns.LayoutData()
Equal(tostring(layout.freeStack) .. " " .. layout.stackX .. " " .. layout.stackY .. " " .. Spots(), "true 0 -100 BOTTOM 0 -100 | TOP 0 -100",
    "kept over a reload")
-- Reset positions puts the stack's spot back too.
B:ResetPositions()
Equal(tostring(layout.stackX) .. " " .. tostring(layout.freeStack), "nil true", "Reset positions: the stack's spot goes, the tick stays")
L:LineUp()
Equal(Spots(), "BOTTOM 0 -80 | TOP 0 -100", "lined up again: where the display is, until the handle is dragged")
-- Never in a fight: the tick waits.
lockdown = true
Equal(select(2, L:SetFreeStack(false)) .. " " .. tostring(layout.freeStack), "Finish combat first. true", "the tick waits for the fight to end")
lockdown = false
L:SetFreeStack(false)
Equal(#printed - before, 0, "no errors")
end)()

-- Close up empty rows (Squirt, 6 Dec 2026) ---------------------------------------------------------
-- Off by default. Ticked, out of a fight a row whose bar shows nothing right
-- now takes no room and the rows past it move up, again as bars come and go.
-- A fight puts every row back in its place as it starts (the aura bars can't
-- move in one); should the game lock first, nothing moves till it ends.
-- Never while unlocked; a shared row closes only while both bars are empty.
;(function()
Environment()
Display()
ns = Load({ useBars = true, prdSkin = false })
B, L = ns.Bars, ns.Layout
local before = #printed
for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
B:Assign("Attack", "util")
L:Apply("pyramid")
B:AddBar("util")
B:Assign("Thorns", "util2")
local layout = ns.LayoutData()
local util2 = B:Get("util2")
Equal(table.concat(layout.below, ",") .. " " .. At(util2), "util,util2,buff,debuff TOP 0 -136", "Utility 2 under Utility")
-- Utility hidden out of combat: off, its row stays, a gap.
B:SetOption("util", "outOfCombat", "hide")
Equal(tostring(S[B:Get("util")].shown) .. " " .. At(util2), "false TOP 0 -136", "Utility hidden out of combat leaves a gap")
local ok, message = L:SetCloseRows(true)
Equal(tostring(ok) .. " " .. message .. " " .. At(util2) .. " " .. tostring(L:Closed("util")) .. " " .. tostring(L:Closed("util2")),
    "true Empty rows close up out of combat. In a fight every row is back in its place. TOP 0 -100 true false",
    "ticked: Utility's row closes and Utility 2 moves up")
-- A fight: every row back in place as it starts, before the game locks the bars.
Fire("PLAYER_REGEN_DISABLED")
Equal(tostring(S[B:Get("util")].shown) .. " " .. At(util2) .. " " .. tostring(L:Closed("util")), "true TOP 0 -136 false",
    "a fight: Utility shows and has its row, Utility 2 back under it")
lockdown = true
L:Stack()
B:UpdateShown()
Equal(At(util2), "TOP 0 -136", "nothing moves in the fight")
lockdown = false
Fire("PLAYER_REGEN_ENABLED")
Equal(tostring(S[B:Get("util")].shown) .. " " .. At(util2), "false TOP 0 -100", "the fight over: closed up again")
-- Locked by the game before the rows went back: they stay as they were.
lockdown = true
L:Stack()
B:UpdateShown()
Equal(At(util2) .. " " .. tostring(L:Closed("util")), "TOP 0 -100 true", "locked first: nothing moves half way")
lockdown = false
Fire("PLAYER_REGEN_ENABLED")
-- An enemy targeted brings Utility back out of combat: its row opens.
hostile, target = true, true
Fire("PLAYER_TARGET_CHANGED")
Equal(tostring(S[B:Get("util")].shown) .. " " .. At(util2), "true TOP 0 -136", "an enemy targeted: Utility shows, its row opens")
hostile, target = false, false
Fire("PLAYER_TARGET_CHANGED")
Equal(At(util2), "TOP 0 -100", "and closes as it goes")
-- Unlocked, every row shows to be arranged.
B:SetUnlocked(true)
Equal(At(util2), "TOP 0 -136", "unlocked: every row in its place")
B:SetUnlocked(false)
Equal(At(util2), "TOP 0 -100", "locked: closed up again")
-- A shared row closes only while both its bars show nothing.
L:Pair("util2")
Equal(At(util2) .. " " .. ns.BarData("util").grow .. " " .. tostring(L.closedKey), "TOPLEFT 0 -100 left util buff debuff",
    "Utility 2 sharing Utility's row: the row stays, laid out as a pair")
L:Pair("util2")
-- A Buffs bar with nothing on you: its row closes; a buff on you opens it.
B:SetOption("util", "outOfCombat", "show")
B:SetAura("buff", "Thorns", true)
table.remove(layout.below, 3)
table.insert(layout.below, 2, "buff")
L:Stack()
Equal(table.concat(layout.below, ",") .. " " .. At(B:Get("buff")) .. " " .. At(util2) .. " " .. tostring(L:Closed("buff")) .. " "
    .. tostring(S[B.driver].events.UNIT_AURA == true), "util,buff,util2,debuff TOP 0 -136 TOP 0 -136 true true",
    "Buffs with nothing on you: closed, Utility 2 up under Utility; your buffs heard for it")
PlayerAuras[467] = true
Fire("UNIT_AURA", "player")
S[B.driver].scripts.OnUpdate(B.driver, 0)
Equal(At(util2) .. " " .. tostring(L:Closed("buff")), "TOP 0 -172 false", "Thorns on you: Buffs' row opens")
PlayerAuras[467] = nil
Fire("UNIT_AURA", "player")
S[B.driver].scripts.OnUpdate(B.driver, 0)
Equal(At(util2), "TOP 0 -136", "and closes as it goes")
-- The game not saying: the row stays.
PlayerAuras[467] = SECRET
Fire("UNIT_AURA", "player")
S[B.driver].scripts.OnUpdate(B.driver, 0)
Equal(At(util2), "TOP 0 -172", "an answer the game keeps secret: the row stays open")
PlayerAuras[467] = nil
Fire("UNIT_AURA", "player")
S[B.driver].scripts.OnUpdate(B.driver, 0)
-- Unticked: every row keeps its place again, your buffs no longer heard for it.
ok, message = L:SetCloseRows(false)
Equal(message .. " " .. At(util2) .. " " .. tostring(S[B.driver].events.UNIT_AURA == true), "Every row keeps its place again. TOP 0 -172 false",
    "unticked: every row in its place")
lockdown = true
Equal(select(2, L:SetCloseRows(true)) .. " " .. tostring(layout.closeRows), "Finish combat first. false", "the tick waits for the fight to end")
lockdown = false
Equal(#printed - before, 0, "no errors")
end)()

-- A width of your own for the display (Layout page, a player's idea) -------------------------------
-- Off by default. On, the display's bars are that wide, with or without a
-- layout, in the same units as your icons at any scale; Match wins while it's
-- in charge (a layout, the tick, a row with spells). Never in a fight: it
-- waits. Edit Mode's Bar Width puts yours back, and the cast bar takes the
-- display's new width in the same pass.

;(function()
Environment()
Display()
-- The display's bars where the game would draw them: centred where they are,
-- as wide as they're set.
for _, part in ipairs({ prd, prd.HealthBarsContainer, prd.PowerBar }) do
    rawset(part, "GetRect", function(self)
        local r = S[self].rect
        if not r then return nil end
        local width = S[self].width or r[3]
        return r[1] + r[3] / 2 - width / 2, r[2], width, r[4]
    end)
end
ns = Load({ useBars = true, prdSkin = false })
B, L = ns.Bars, ns.Layout
prd:UpdateBarWidth()
local function Widths() return string.format("%g %g %g", S[prd].width, S[prd.HealthBarsContainer].width, S[prd.PowerBar].width) end
Equal(tostring(ns.Get("prdOwnWidth")) .. " " .. ns.Get("prdWidth") .. " " .. Widths(), "false 200 200 200 200",
    "off by default, 200 kept for it; without a layout the display keeps Blizzard's width")
ns.Set("prdOwnWidth", true)
ns.Set("prdWidth", 260)
L:Stack()
Equal(Widths(), "260 260 260", "ticked, 260: the display and its bars that wide, with no layout")
rawset(prd, "GetEffectiveScale", function() return .8 end)
L:Stack()
local scaled = Widths()
rawset(prd, "GetEffectiveScale", nil)
L:Stack()
Equal(scaled .. " | " .. Widths(), "325 325 325 | 260 260 260", "Edit Mode's Size at 80%: set wider, so it's as wide on screen")
ns.Set("prdOwnWidth", false)
L:Stack()
Equal(Widths(), "200 200 200", "unticked: Blizzard's width back")
ns.Set("prdOwnWidth", true)
-- With a layout: Match wins while it's in charge.
for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
L:Apply("pyramid")
local matching = Widths()
ns.Set("prdMatch", false)
L:Stack()
local unmatched = Widths()
ns.Set("prdMatch", true)
for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:TakeOff("cd", name) end
L:Stack()
local empty = tostring(L:WidestRow()) .. " " .. Widths()
for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
L:Stack()
L:TurnOff()
Equal(matching .. " | " .. unmatched .. " | " .. empty .. " | " .. Widths(), "216 216 216 | 260 260 260 | nil 260 260 260 | 260 260 260",
    "Match wins with a row of spells; Match unticked, every spell off or the layout turned off: your own width")
-- In a fight: nothing until it ends.
ns.Set("castBar", true)
ns.CastBar:Apply()
lockdown = true
ns.Set("prdWidth", 280)
L:Stack()
local during = Widths() .. " " .. tostring(ns.Resource.pendingMatch)
lockdown = false
Fire("PLAYER_REGEN_ENABLED")
Equal(during .. " | " .. Widths() .. string.format(" %g", S[ns.CastBar.row].width) .. " " .. tostring(ns.Resource.pendingMatch),
    "260 260 260 true | 280 280 280 280 nil", "in a fight it waits, then the display and your cast bar change as it ends")
-- Edit Mode's Bar Width: yours back at once, and the cast bar as wide.
ns.Set("prdWidth", 300)
prd:UpdateBarWidth()
Equal(Widths() .. string.format(" %g", S[ns.CastBar.row].width), "300 300 300 300",
    "after Blizzard sets its own width: yours again, the cast bar taking it in the same pass")
-- Kept over a reload; anything odd saved reads as 200.
saved = ForeverEnhancedCooldownManagerDB
Environment(true)
Display()
ns = Load(saved)
local kept = tostring(ns.Get("prdOwnWidth")) .. " " .. ns.Get("prdWidth")
local odd = {}
for _, bad in ipairs({ 99, 401, "wide" }) do
    ForeverEnhancedCooldownManagerDB.prdWidth = bad
    odd[#odd + 1] = tostring(ns.Get("prdWidth"))
end
Equal(kept .. " | " .. table.concat(odd, " ") .. " " .. #printed, "true 300 | 200 200 200 0", "kept over a reload; 99, 401 and \"wide\" read as 200")
ForeverEnhancedCooldownManagerDB.prdWidth, ForeverEnhancedCooldownManagerDB.prdOwnWidth = nil, nil
end)()

-- The Layout page ----------------------------------------------------------------------------

Environment()
Display()
ns = Load({ useBars = true, prdSkin = false })
B, L = ns.Bars, ns.Layout
for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
SlashCmdList.FECM("")
w = FECMFrame
Equal(w.nav.layout ~= nil, true, "Layout in the window's list")
w:Select("layout")
local lp = w.pages.layout
Equal(S[lp].shown and #lp.cards, 7, "seven layouts to pick from")
Equal(S[lp.status].text, "Pick a layout to stack your bars around the display.", "says what it's for")
lp.cards[2]:Click()
Equal(ns.BarData("cd").perRow .. " " .. S[w.note].text, "12 Wide is set up. Tick spells for each bar, then size them to taste.",
    "clicking one sets it up")
Equal(S[lp.cards[2]].border[1], .69, "outlined in the accent while it's in use")
Equal(S[lp.status].text, "Your bars follow your resource display.", "and says the bars follow the display")
local row = lp.rows.cd
local tiles = 0
for _, tile in ipairs(row.tiles) do if S[tile].shown then tiles = tiles + 1 end end
Equal(tiles, 12, "a tile for every icon across")
Equal(S[row.tiles[1].texture].texture ~= nil and S[row.tiles[4].texture].texture == nil, true, "your icons first, then empty spots")
Equal(S[row.across].text, "12 across", "and how many")
Equal(S[row.buttons].shown, false, "buttons out of the way")
S[row].mouseOver = true
S[row].scripts.OnEnter(row)
Equal(S[row.buttons].shown and S[w.note].text:find("the arrows swap rows", 1, true) ~= nil, true, "hovering a row shows its buttons")
row.wider:Click()
Equal(ns.BarData("cd").perRow, 13, "+ fits one more across")
row.fewer:Click()
row.fewer:Click()
Equal(ns.BarData("cd").perRow .. " " .. S[lp.rows.cd.across].text, "11 11 across", "- one fewer")
Equal(S[lp.cards[2]].border[1] == .88, false, "changed, it's your own layout")
S[row].mouseOver = nil
lp.rows.util.up:Click()
Equal(ns.LayoutData().above[#ns.LayoutData().above], "util", "an arrow swaps a row with the one above")
Equal(S[lp.rows.util].points[1][5] > S[lp.display].points[1][5], true, "drawn above it")
-- The display's own arrows move it up or down the stack.
Equal(S[lp.display.buttons].shown, false, "the display's arrows out of the way")
S[lp.display].mouseOver = true
S[lp.display].scripts.OnEnter(lp.display)
Equal(S[lp.display.buttons].shown and S[w.note].text:find("move it up or down the stack", 1, true) ~= nil, true,
    "hovering the display shows its arrows")
S[lp.display].mouseOver = nil
lp.display.down:Click()
Equal(table.concat(ns.LayoutData().above, ",") .. "|" .. table.concat(ns.LayoutData().below, ","), "util,cd|buff,debuff",
    "moved down past a row")
Equal(S[lp.rows.cd].points[1][5] > S[lp.display].points[1][5], true, "drawn that way too")
-- Icons dragged to another row move there; dragged off, they come off.
local first = lp.rows.cd.tiles[1]
local moving = first.name
S[first].scripts.OnDragStart(first)
S[lp.rows.util].mouseOver = true
S[first].scripts.OnDragStop(first)
S[lp.rows.util].mouseOver = nil
Equal(ns.BarData("util").spells[#ns.BarData("util").spells] .. " " .. S[w.note].text, moving .. " Moved " .. moving .. " to Utility.",
    "an icon dragged onto another row moves to that bar")
local last = lp.rows.util.tiles[#ns.BarData("util").spells]
S[last].scripts.OnDragStart(last)
S[last].scripts.OnDragStop(last)
Equal(tostring((B:Find(moving))) .. " " .. S[w.note].text, "nil Took " .. moving .. " off Utility.", "dragged off, it comes off")
lp.undo:Click()
Equal(ns.BarData("cd").perRow, 20, "Undo")
-- Escape mid-drag closes the window: the spell stays where it was, and no
-- icon is left on the cursor for next time.
do
    local tile = lp.rows.cd.tiles[1]
    local name = tile.name
    S[tile].scripts.OnDragStart(tile)
    Equal(S[lp.ghost].shown, true, "a picked-up icon follows the cursor")
    w:Hide()
    S[tile].scripts.OnDragStop(tile)
    Equal(tostring(B:Find(name) ~= nil) .. " " .. tostring(S[lp.ghost].shown), "true false", "closed mid-drag, the spell stays on its bar")
    w:Show()
    w:Select("layout")
    S[tile].scripts.OnDragStart(tile)
    lp:Hide()
    Equal(S[lp.ghost].shown, false, "the page closing lets go of what was held")
    lp:Show()
    w:Select("layout")
    -- A drag that never landed can't be dropped by a later one.
    S[tile].scripts.OnDragStart(tile)
    local spare = lp.rows.cd.tiles[6]
    Equal(spare.name, nil, "an empty spot")
    S[spare].scripts.OnDragStart(spare)
    S[spare].scripts.OnDragStop(spare)
    Equal(tostring(B:Find(name) ~= nil) .. " " .. tostring(S[lp.ghost].shown), "true false", "nothing taken off by a drag from an empty spot")
end
lp.cards[1]:Click()
Equal(S[lp.toggle.label].text, "Turn off", "a way to stop")
lp.toggle:Click()
Equal(tostring(L:Active()) .. " " .. S[lp.status].text, "false Your bars stay where you put them.", "stopped")
lp.toggle:Click()
Equal(L:Active(), true, "and Line up starts again")
-- Reset positions, now on this page: back above the action bar, out of the layout.
lp.home:Click()
Equal(tostring(L:Active()) .. " " .. tostring(ns.BarData("cd").point) .. " " .. S[w.note].text .. " " .. S[lp.toggle.label].text,
    "false nil Bars moved back above your action bar. Line up stacks them again. Line up", "Reset positions")
lp.toggle:Click()
Equal(L:Active(), true, "and Line up stacks them again")
lp.match:Click()
Equal(tostring(ns.Get("prdMatch")) .. string.format(" %g", S[prd].width), "false 200", "the match can be turned off")
lp.match:Click()
Equal(S[prd].width, 6 * 36, "and on")
-- Own display width (a player's idea): its slider hidden until it's ticked,
-- greyed while Match sets the width, each saying what it does.
do
    local own, slider = lp.ownWidth, lp.displayWidth
    local function Hover(control)
        S[control].scripts.OnEnter(control)
        local text = S[w.note].text
        S[control].scripts.OnLeave(control)
        return text
    end
    Equal(tostring(own:GetChecked()) .. " " .. tostring(S[slider].shown) .. " | " .. S[own.text].text .. " | " .. Hover(own),
        "false false | Own display width | Off, the display keeps Edit Mode's Bar Width. On, it's as wide as you pick. Match the"
        .. " display to my rows still wins while your bars are stacked.", "off by default, its slider hidden, and what it does")
    Equal(Hover(lp.match), "While your bars are stacked, the display is as wide as your widest row, or the row you pick beside this."
        .. " Off, it keeps Edit Mode's Bar Width, or your own width above.", "Match's hover names your own width")
    own:Click()
    Equal(tostring(ns.Get("prdOwnWidth")) .. " " .. tostring(S[slider].shown) .. " " .. tostring(slider.usable) .. " " .. S[slider.value].text
        .. string.format(" %g", S[prd].width) .. " | " .. Hover(slider), "true true false 200 216 | Match the display to my rows"
        .. " sets the width while your bars are stacked. Untick it to use yours.", "ticked: the slider shows, greyed while Match is in charge")
    lp.match:Click()
    Equal(tostring(slider.usable) .. string.format(" %g", S[prd].width) .. " | " .. Hover(slider), "true 200 | How wide the display's bars"
        .. " are, in icon units: 6 icons of 40 is 240.", "Match unticked: usable, your 200")
    S[slider].scripts.OnMouseWheel(slider, 1)
    Equal(ns.Get("prdWidth") .. string.format(" %g", S[prd].width) .. " " .. S[slider.value].text, "201 201 201", "the wheel: one at a time")
    lockdown = true
    slider:Choose(250)
    Equal(ns.Get("prdWidth") .. string.format(" %g", S[prd].width) .. " | " .. S[w.note].text, "250 201 | The display's width changes once"
        .. " the fight ends.", "in a fight: kept, and the display waits, saying so")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(S[prd].width, 250, "then changes as it ends")
    w:Refresh()
    Equal(tostring(own:GetChecked()) .. " " .. S[slider.value].text, "true 250", "the page shows what's kept")
    own:Click()
    lp.match:Click()
    Equal(tostring(ns.Get("prdOwnWidth")) .. " " .. tostring(S[slider].shown) .. " " .. ns.Get("prdWidth") .. string.format(" %g", S[prd].width),
        "false false 250 216", "unticked: hidden, its width kept for next time, Match back on")
end
-- Room between the icons in every row, flush unless you ask.
Equal(S[lp.iconSpacing.value].text, 0, "icons flush to start with")
lp.iconSpacing:Choose(3)
Equal(ns.BarData("cd").spacing .. " " .. ns.BarData("debuff").spacing .. " " .. ns.LayoutData().spacing, "3 3 3",
    "Icon spacing gives every row the same room")
lp.iconSpacing:Choose(0)
-- The row buttons are drawn in the accent, so they stand out.
Equal(S[lp.rows.cd.up.art].tint[1] .. " " .. S[lp.rows.cd.fewer.label].colour[1], "0.69 0.69", "arrows, - and + in the accent")
-- Picked up, an icon's spot shows empty until it lands.
local held = lp.rows.cd.tiles[1]
local before = table.concat(ns.BarData("cd").spells, ",")
S[held].scripts.OnDragStart(held)
Equal(Last(held.texture, "SetColorTexture"), ns.Theme.CONTROL_BORDER[1], "its spot empty while it's held")
S[lp.rows.cd].mouseOver = true
S[held].scripts.OnDragStop(held)
S[lp.rows.cd].mouseOver = nil
Equal(table.concat(ns.BarData("cd").spells, ","), before, "dropped back on its own row, nothing changes")
-- The display switched off and on from here, or your bars off.
Equal(tostring(lp.shown:GetChecked()) .. " " .. tostring(ns.NeedsReload()), "true false", "the display shown, no reload needed yet")
lp.shown:Click()
Equal(tostring(prdOn) .. " " .. S[lp.status].text, "false Your rows close up where the display would be.",
    "unticked, Blizzard's display goes off and the rows close up")
Equal(At(B:Get("cd")) .. " " .. At(B:Get("util")), "BOTTOM 0 -90 TOP 0 -90", "where it was")
Equal(tostring(ns.NeedsReload()) .. " " .. S[w.note].text,
    "true Your Personal Resource Display is off. Reload to finish (Look page, or /reload).",
    "a reload asked for to finish, pointing at the Look page's Reload button")
lp.shown:Click()
Equal(tostring(prdOn) .. " " .. At(B:Get("util")), "true TOP 0 -100", "and back on")
Equal(S[w.note].text, "Your Personal Resource Display is on. Reload to finish (Look page, or /reload).", "a reload asked for again")
-- Switched off in Blizzard's Options instead: the rows close up too.
prdOn = false
Fire("CVAR_UPDATE", "nameplateShowSelf", "0")
Equal(At(B:Get("cd")) .. " " .. At(B:Get("util")), "BOTTOM 0 -90 TOP 0 -90", "switched off in Options, the rows close up")
prdOn = true
Fire("CVAR_UPDATE", "nameplateShowSelf", "1")
Equal(At(B:Get("util")), "TOP 0 -100", "and part again when it's back")
prdOn = false
Fire("CVAR_UPDATE", "cooldownViewerEnabled", "1")
Equal(At(B:Get("util")), "TOP 0 -100", "other game settings don't restack")
prd:Hide()
Equal(At(B:Get("util")), "TOP 0 -90", "the display hiding closes them up too")
prdOn = true
prd:Show()
Equal(At(B:Get("util")), "TOP 0 -100", "and showing again parts them")
-- Edit Mode's Visibility set to Hidden: no room for it either, with the
-- Options switch still on. In Combat and Always keep its space.
do
    Enum.PersonalResourceDisplayVisibleSetting = { Always = 0, InCombat = 1, Hidden = 2 }
    rawset(prd, "visibleSetting", 2)
    prd:Hide()
    w:Refresh()
    local display = L:Display()
    Equal(tostring(display.off) .. " " .. display.height .. " " .. At(B:Get("util")) .. " " .. S[lp.display].alpha .. " "
        .. S[lp.status].text, "true 0 TOP 0 -90 0.3 Your rows close up where the display would be.",
        "Hidden in Edit Mode: it takes no room, the rows close up, and the page says so")
    Equal(rawget(prd, "visibleSetting"), 2, "its Visibility read, never changed")
    rawset(prd, "visibleSetting", 1)
    L:Stack()
    Equal(tostring(L:Display().off) .. " " .. At(B:Get("util")), "nil TOP 0 -100", "In Combat: hidden out of a fight, its space kept")
    Equal(rawget(prd, "visibleSetting"), 1, "In Combat read, never changed")
    -- A setting the game hides: never compared (comparing one errors in the
    -- game, as it does here), its space kept.
    local Secret = { __eq = function() error("compared a secret value") end }
    local hidden, secret = setmetatable({}, Secret), setmetatable({}, Secret)
    _G.issecretvalue = function(value) return rawequal(value, secret) or IsSecret(value) end
    Enum.PersonalResourceDisplayVisibleSetting.Hidden = hidden
    rawset(prd, "visibleSetting", secret)
    L:Stack()
    Equal(At(B:Get("util")) .. " " .. #printed, "TOP 0 -100 0", "a setting the game hides: never compared, its space kept, no errors")
    Equal(rawequal(rawget(prd, "visibleSetting"), secret), true, "a hidden setting left as it was")
    _G.issecretvalue = IsSecret
    Enum.PersonalResourceDisplayVisibleSetting.Hidden = 2
    rawset(prd, "visibleSetting", 0)
    prd:Show()
    w:Refresh()
    Equal(At(B:Get("util")) .. " " .. S[lp.display].alpha .. " " .. S[lp.status].text,
        "TOP 0 -100 1 Your bars follow your resource display.", "Always: as before")
    Equal(rawget(prd, "visibleSetting"), 0, "Always read, never changed")
    rawset(prd, "visibleSetting", nil)
    Enum.PersonalResourceDisplayVisibleSetting = nil
end
lockdown = true
lp.shown:Click()
Equal(tostring(prdOn) .. " " .. S[w.note].text, "true Finish combat first.", "never in combat")
lockdown = false
w:Refresh()
ns.Set("useBars", false)
w:Refresh()
Equal(S[lp.status].text .. " " .. tostring(S[lp.toggle].shown), "Your bars are off. false", "and your bars")
lp.turnOn:Click()
Equal(B:Enabled(), true, "turned on from here")
Equal(lp.drawError, nil, "the page drew without errors")

-- A bar's page: icons per row, and which way it grows.
w:Select("cd")
local bp = w.pages.bar
Equal(bp.across.current, 6, "Icons per row on the bar's page")
bp.across:Choose(4)
Equal(ns.BarData("cd").perRow, 4, "set there too")
bp.options.grow.buttons[2]:Click()
Equal(ns.BarData("cd").grow .. " " .. S[w.note].text, "centre Your layout sets this. Change it on the Layout page.",
    "a layout decides which way its bars grow")
L:TurnOff()
w:Refresh()
bp.options.grow.buttons[2]:Click()
Equal(ns.BarData("cd").grow, "left", "otherwise it's yours to pick")
bp.options.wrap.buttons[2]:Click()
Equal(ns.BarData("cd").wrap, "up", "and where new rows go")
w:Select("buff")
do
    -- Packed buffs wrap into rows too (Buffs.lua F:Rows, 29 Nov 2026), so
    -- Icons per row and New rows stay shown and usable there: a click on New
    -- rows changes it. (Greyed for a day on 28 Nov, wrongly.)
    local before = ns.BarData("buff").wrap
    bp.options.wrap.buttons[before == "up" and 1 or 2]:Click()
    Equal(tostring(S[bp.across].shown) .. " " .. tostring(bp.options.wrap.held and true or false) .. " " .. tostring(ns.BarData("buff").wrap ~= before),
        "true false true", "packed buffs: Icons per row and New rows shown and usable, and New rows changes")
    bp.options.wrap.buttons[before == "up" and 2 or 1]:Click()
end
bp.options.showMissing:Click()
Equal(S[bp.across].shown and S[bp.options.wrap].shown, true, "fixed spots can have rows")
Equal(bp.listError, nil, "the bar page drew without errors")

-- Items you carry none of: off your bars, which close up -----------------------------------

;(function()
    Environment()
    Display()
    local worn = {}
    _G.C_Item.IsEquippedItem = function(id) return worn[id] == true end
    -- A profile shared with a character who had potions: this one carries none.
    ns = Load({ useBars = true, prdSkin = false })
    B, L = ns.Bars, ns.Layout
    for _, name in ipairs({ "Moonfire", "family:healing", "item:118", "Wrath" }) do B:Assign(name, "cd") end
    B:Assign("family:mana", "util")
    B:SetAura("buff", "Thorns", true)
    local cdBar, utilBar = B:Get("cd"), B:Get("util")
    local function Names(bar)
        local out = {}
        for i = 1, bar.count do out[i] = bar.icons[i].name end
        return table.concat(out, ",")
    end
    local data = ns.BarData("cd")
    Equal(Names(cdBar) .. " | " .. utilBar.count .. " " .. tostring(S[utilBar].shown), "Moonfire,Wrath | 0 false",
        "potions you carry none of are left off: Cooldowns closes up, and Utility, with only Mana Potions, hides")
    Equal(S[cdBar].width, 2 * ns.IconSize(data) + data.spacing, "two icons wide")
    Equal(table.concat(data.spells, ",") .. " " .. B:Find("family:healing") .. " " .. B:Find("item:118"),
        "Moonfire,family:healing,item:118,Wrath cd cd", "still on the bar, for the characters that carry them")
    -- Stacked round the display: the empty Utility row takes no room, and the
    -- display keeps the width of your widest row as set up.
    L:Apply("pyramid")
    Equal(At(B:Get("buff")) .. " " .. string.format("%g", S[prd].width), "TOP 0 -100 216",
        "Buffs moves up under the display; its width, and the cast bar's, stay as set up")
    -- The window still shows them, ticked, to be placed.
    ns.Toggle()
    local w = FECMFrame
    w:Select("cd")
    w.pages.bar.showItems:Click()
    Equal(tostring(ListRow("family:healing").check:GetChecked()) .. " " .. tostring(ListRow("item:118").check:GetChecked()),
        "true true", "ticked in the Items list")
    -- Going to put on one you carry none of, the note says why it won't show yet.
    local function Note(name)
        local row = ListRow(name)
        S[row.check].scripts.OnEnter(row.check)
        local text = S[w.note].text
        S[row.check].scripts.OnLeave(row.check)
        return text
    end
    local NONE = " You carry none, so it shows once you do."
    local STONES = "Put Healthstones on Cooldowns. One icon for the best one you carry, switching as your bags change."
    Equal(Note("family:healthstone"), STONES .. NONE, "a family you carry none of: the tick's note says it shows once you carry one")
    local open = _G.C_Item.GetItemCount
    _G.C_Item.GetItemCount = function() return SECRETS.number end
    Equal(Note("family:healthstone") .. " " .. #printed, STONES .. " 0", "counts hidden: no guess, no errors")
    _G.C_Item.GetItemCount = open
    w:Select("util")
    Equal(Note("family:healing") .. " | " .. Note("item:118"), "Move Healing Potions here from Cooldowns. One icon for the best one you carry,"
        .. " switching as your bags change." .. NONE .. " | Move " .. ListRow("item:118").label .. " here from Cooldowns." .. NONE,
        "and moving one, or an item, to another bar")
    w:Select("cd")
    -- Dragged in or added by name: told the same.
    local _, dragged = B:AddItem("util", 5512)
    B:TakeOff("util", "family:healthstone")
    local _, typed = B:Add("util", "Healthstones")
    B:TakeOff("util", "family:healthstone")
    Equal(dragged .. " | " .. typed, "Added Healthstones to Utility. It shows the best one you carry." .. NONE
        .. " | Added Healthstones to Utility." .. NONE, "dragged in or typed, while you carry none: told it shows once you carry one")
    Equal(utilBar.count .. " " .. tostring(ns.BarData("util").spells[2]), "0 nil", "taken off again")
    w:Select("layout")
    local tiles = w.pages.layout.rows.cd.tiles
    Equal(tiles[2].name .. " " .. tiles[3].name, "family:healing item:118", "drawn on the Layout page in their places")
    ns.Toggle()
    -- Unlocked or in Edit Mode, they show (greyed, none carried) to be placed.
    B:SetUnlocked(true)
    Equal(Names(cdBar) .. " " .. S[cdBar.icons[2].count].text .. " " .. tostring(S[cdBar.icons[2].texture].desaturated) .. " "
        .. At(B:Get("buff")), "Moonfire,family:healing,item:118,Wrath 0 true TOP 0 -136",
        "unlocked: back in place, greyed at 0, and the rows make room for them")
    B:SetUnlocked(false)
    Equal(Names(cdBar) .. " " .. At(B:Get("buff")), "Moonfire,Wrath TOP 0 -100", "locked: off again")
    -- Edit Mode opened while locked: shown to be placed, and the rows make room.
    EditModeManagerFrame:Show()
    Equal(Names(cdBar) .. " " .. At(B:Get("buff")), "Moonfire,family:healing,item:118,Wrath TOP 0 -136",
        "Edit Mode: back in place to be arranged, and the rows make room")
    EditModeManagerFrame:Hide()
    Equal(Names(cdBar) .. " " .. At(B:Get("buff")), "Moonfire,Wrath TOP 0 -100", "Edit Mode closed: off again")
    -- Carrying one again: back as your bags change, in its place.
    itemCount[118] = 2
    Fire("BAG_UPDATE_DELAYED")
    Equal(Names(cdBar), "Moonfire,family:healing,item:118,Wrath", "a potion in your bags: both back, in their places")
    Equal(cdBar.icons[2].itemID .. " " .. S[cdBar.icons[2].count].text .. " " .. tostring(S[cdBar.icons[2].texture].desaturated),
        "118 2 false", "the family on the one you carry, in colour, with its count")
    -- A Mana Potion picked up: Utility comes back and the rows below make room.
    local function Util()
        return utilBar.count .. " " .. tostring(S[utilBar].shown) .. " " .. At(B:Get("buff"))
    end
    itemCount[2455] = 1
    Fire("BAG_UPDATE_DELAYED")
    Equal(Util(), "1 true TOP 0 -136", "a Mana Potion picked up: Utility back, and the rows make room for it")
    -- Used up in a fight: Utility stays till it's over, then goes, and the rows close up.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    itemCount[2455] = 0
    Fire("BAG_UPDATE_DELAYED")
    Equal(Util(), "1 true TOP 0 -136", "used up in a fight: nothing moves")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Util(), "0 false TOP 0 -100", "after the fight: Utility goes, and the rows close up")
    -- Picked up in a fight: on once it's over, with its count, and the rows make room.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    itemCount[2455] = 3
    Fire("BAG_UPDATE_DELAYED")
    Equal(Util(), "0 false TOP 0 -100", "picked up in a fight: waits for it to end")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Util() .. " " .. S[utilBar.icons[1].count].text .. " " .. tostring(S[utilBar.icons[1].texture].desaturated),
        "1 true TOP 0 -136 3 false", "after the fight: on, in colour with its count, and the rows make room")
    itemCount[2455] = 0
    Fire("BAG_UPDATE_DELAYED")
    Equal(Util(), "0 false TOP 0 -100", "used up out of a fight: off at once")
    -- Counts hidden while you carry them: kept on, not taken off.
    local open = _G.C_Item.GetItemCount
    _G.C_Item.GetItemCount = function() return SECRETS.number end
    Fire("BAG_UPDATE_DELAYED")
    Equal(Names(cdBar) .. " " .. #printed, "Moonfire,family:healing,item:118,Wrath 0", "hidden counts while carried: kept on")
    _G.C_Item.GetItemCount = open
    -- Used up in a fight: nothing jumps about; it stays, greyed at 0, until it's over.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    itemCount[118] = 0
    Fire("BAG_UPDATE_DELAYED")
    local potion = cdBar.icons[3]
    Equal(Names(cdBar) .. " " .. S[potion.count].text .. " " .. tostring(S[potion.texture].desaturated),
        "Moonfire,family:healing,item:118,Wrath 0 true", "used up in a fight: stays put, greyed at 0")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Names(cdBar), "Moonfire,Wrath", "off once the fight is over")
    Equal(tostring(S[cdBar.icons[2].texture].desaturated), "false",
        "Wrath, moved into the greyed potion's place, is drawn again, not left greyed")
    -- Counts the game won't give keep what was known.
    local count = _G.C_Item.GetItemCount
    _G.C_Item.GetItemCount = function() return SECRETS.number end
    itemCount[118] = 1
    Fire("BAG_UPDATE_DELAYED")
    Equal(Names(cdBar) .. " " .. #printed, "Moonfire,Wrath 0", "hidden counts: kept as they were, no errors")
    _G.C_Item.GetItemCount = count
    itemCount[118] = 0
    -- An item with a use that you wear still counts.
    B:Assign("item:4000", "util")
    Equal(Names(utilBar), "", "an item you carry none of and don't wear: off")
    local _, moved = B:AddItem("cd", 4000)
    B:AddItem("util", 4000)
    Equal(moved .. " " .. B:Find("item:4000"), "Added " .. ns.Spells:Find("item:4000").name .. " to Cooldowns." .. NONE .. " util",
        "dragged to another bar: told it shows once you carry one")
    -- Whether it's worn, hidden by the game: kept off as it was, no errors.
    local isWorn = _G.C_Item.IsEquippedItem
    _G.C_Item.IsEquippedItem = function() return SECRETS.boolean end
    GearChanged()
    Equal(Names(utilBar) .. " " .. #printed, " 0", "whether it's worn hidden: kept off as it was, no errors")
    _G.C_Item.IsEquippedItem = isWorn
    worn[4000] = true
    GearChanged()
    Equal(Names(utilBar), "item:4000", "an item you wear counts as carried")
    -- Ammo on the shared bar: a class that never uses it (this druid, or a
    -- warlock) doesn't show it; a hunter out of ammo sees it greyed at 0.
    B:Assign("ammo", "util")
    Equal(Names(utilBar) .. " " .. B:Find("ammo"), "item:4000 util", "ammo: off a druid's bar, kept in the profile")
    _G.UnitClass = function() return "Hunter", "HUNTER" end
    B:Rebuild()
    Equal(Names(utilBar) .. " " .. S[utilBar.icons[2].count].text .. " " .. tostring(S[utilBar.icons[2].texture].desaturated),
        "item:4000,ammo 0 true", "a hunter's: stays, greyed at 0, when out")
    _G.UnitClass = function() return "Druid", "DRUID" end
    -- Keys only go on the icons you see.
    B:ShowKeys()
    Equal(#printed, 0, "no errors")
end)()

-- Dragging in from any spellbook, an action bar or your bags -------------------------------

Environment()
Display()
trinket = 11111
bagItems = { { itemID = 118, hyperlink = "|cffffffff|Hitem:118|h[Minor Healing Potion]|h|r", iconFileID = 888 } }
itemCount[118] = 1 -- the potion in your bags, dragged out below
local cursor
_G.GetCursorInfo = function()
    if cursor then return cursor[1], cursor[2], cursor[3], cursor[4] end
end
_G.ClearCursor = function() cursor = nil end
local spellNames = { [5176] = "Wrath", [467] = "Thorns", [8921] = "Moonfire", [1243] = "Power Word: Fortitude",
    [16870] = "Clearcasting", [16886] = "Nature's Grace" }
_G.C_Spell.GetSpellName = function(id) return spellNames[id] end
ns = Load({ useBars = true, prdSkin = false })
B, L = ns.Bars, ns.Layout
SlashCmdList.FECM("")
w = FECMFrame
w:Select("layout")
lp = w.pages.layout
Equal(S[lp.dragHint].text, "Drag spells onto a row. Hover it to change it.",
    "the Layout page says spells can be dragged in")
cursor = { "spell", 12, "spell", 5176 }
S[lp.rows.util].scripts.OnReceiveDrag(lp.rows.util)
Equal(table.concat(ns.BarData("util").spells, ",") .. " " .. S[w.note].text, "Wrath Added Wrath to Utility.",
    "a spell dropped on a row joins that bar")
Equal(cursor, nil, "and is let go of")
cursor = { "spell", 3, "spell", 467 }
lp.rows.buff:Click()
Equal(table.concat(ns.BarData("buff").spells, ","), "Thorns", "clicking a row while holding a spell works too")
cursor = { "spell", 1, "spell", 1243 }
S[lp.rows.buff].scripts.OnReceiveDrag(lp.rows.buff)
Equal(table.concat(ns.BarData("buff").spells, ",") .. " " .. tostring(ns.CustomSpells()["Power Word: Fortitude"] ~= nil),
    "Thorns,Power Word: Fortitude true", "a spell from outside your spellbook, like another class's buff")
cursor = { "item", 118 }
S[lp.rows.cd].scripts.OnReceiveDrag(lp.rows.cd)
Equal(ns.BarData("cd").spells[1] .. " " .. S[w.note].text,
    "family:healing Added Healing Potions to Cooldowns. It shows the best one you carry.",
    "a healing potion from your bags: one icon for whichever rank you carry")
cursor = { "item", 11111 }
S[lp.rows.cd].scripts.OnReceiveDrag(lp.rows.cd)
Equal(ns.BarData("cd").spells[2], "slot:13", "an equipped trinket follows its slot")
do
    -- A class that never uses ammo (this druid) is told so, and keeps it on the cursor.
    cursor = { "item", 2516, "|Hitem:2516|h[Light Shot]|h" }
    S[lp.rows.util].scripts.OnReceiveDrag(lp.rows.util)
    Equal(table.concat(ns.BarData("util").spells, ",") .. " " .. tostring(cursor and cursor[2]) .. " " .. S[w.note].text,
        "Wrath 2516 Your class doesn't use ammo.", "ammo dragged in by a class that never uses it: turned away, still on the cursor")
    -- Ammunition of any kind, equipped or not, is a hunter's ammo: the one
    -- entry that counts whatever ammo you have equipped.
    _G.UnitClass = function() return "Hunter", "HUNTER" end
    S[lp.rows.util].scripts.OnReceiveDrag(lp.rows.util)
    Equal(table.concat(ns.BarData("util").spells, ",") .. " " .. tostring(cursor) .. " " .. S[w.note].text,
        "Wrath,ammo nil Added your ammo to Utility. It counts whatever ammo you have equipped.",
        "ammo from your bags with none equipped: your ammo joins the bar, and is let go of")
    local shot = B:Get("util").icons[2]
    Equal(shot.kind .. " " .. shot.slot .. " " .. tostring(S[shot].shown) .. " " .. S[shot.count].text, "ammo 0 true 0",
        "drawn as your ammo, showing none equipped")
    ammo, ammoCount = 2512, 200
    cursor = { "item", 2516 }
    S[lp.rows.cd].scripts.OnReceiveDrag(lp.rows.cd)
    local arrows = B:Get("cd").icons[3]
    Equal(table.concat(ns.BarData("cd").spells, ",") .. " | " .. table.concat(ns.BarData("util").spells, ",") .. " | "
        .. arrows.kind .. " " .. S[arrows.count].text, "family:healing,slot:13,ammo | Wrath | ammo 200",
        "another kind than the Rough Arrows equipped: still your ammo, moved to Cooldowns, counting the arrows")
    cursor = { "item", 2512 }
    S[lp.rows.cd.tiles[1]].scripts.OnReceiveDrag(lp.rows.cd.tiles[1])
    Equal(table.concat(ns.BarData("cd").spells, ",") .. " " .. tostring(cursor), "family:healing,slot:13,ammo nil",
        "the equipped arrows, from your character panel onto an icon: already there, never twice")
    cursor = { "item", 2512 }
    S[lp.rows.buff].scripts.OnReceiveDrag(lp.rows.buff)
    Equal(S[w.note].text .. " " .. tostring(cursor and cursor[2]) .. " " .. #ns.BarData("buff").spells,
        "Items can't go on the Buffs bar. 2512 2", "ammo on the Buffs bar: turned away, and still on the cursor")
    cursor = { "item", 117 }
    S[lp.rows.util].scripts.OnReceiveDrag(lp.rows.util)
    Equal(S[w.note].text .. " " .. tostring(cursor and cursor[2]) .. " " .. table.concat(ns.BarData("util").spells, ","),
        "That item has no cooldown to show. 117 Wrath", "food: turned away, still on the cursor, the bar as it was")
    -- Anything the game won't say is turned away, never guessed at.
    local instant = _G.C_Item.GetItemInfoInstant
    _G.C_Item.GetItemInfoInstant = function(id)
        if id == 3030 then return id, nil, nil, SECRETS.string, nil, 6, 2 end -- Razor Arrow, where it's worn kept secret
        if id == 3033 then return id, nil, nil, "INVTYPE_AMMO", nil, SECRETS.number, SECRETS.number end -- Solid Shot, its class secret
        if id == 3034 then return id, nil, nil, SECRETS.string, nil, SECRETS.number, SECRETS.number end
        return instant(id)
    end
    local Spells = ns.Spells
    Equal(table.concat({ tostring(Spells:IsAmmo(3030)), tostring(Spells:IsAmmo(3033)), tostring(Spells:IsAmmo(3034)),
        tostring(Spells:IsAmmo(SECRETS.number)), tostring(Spells:IsAmmo(118)), tostring(Spells:IsAmmo(nil)) }, " "),
        "true true false false false false", "ammo by its class or where it's worn; nothing secret or unknown counts")
    _G.C_Item.GetItemInfoInstant = instant
    for _, held in ipairs({ { "item", SECRETS.number }, { SECRETS.string, 118 }, { "spell", 1, "spell", SECRETS.number } }) do
        cursor = held
        S[lp.rows.cd].scripts.OnReceiveDrag(lp.rows.cd)
        Equal(S[w.note].text .. " " .. tostring(cursor == held) .. " " .. #ns.BarData("cd").spells,
            "Only spells and items can go on a bar. true 3", "a secret on the cursor: turned away and left there")
    end
    Equal(#printed, 0, "no errors from secrets on the cursor")
    _G.UnitClass = function() return "Druid", "DRUID" end
end
cursor = nil
B:TakeOff("cd", "ammo")
ammo, ammoCount = nil, 0
cursor = { "item", 118 }
S[lp.rows.buff].scripts.OnReceiveDrag(lp.rows.buff)
Equal(S[w.note].text .. " " .. tostring(cursor and cursor[2]), "Items can't go on the Buffs bar. 118",
    "no items on the Buffs bar: it stays on the cursor")
lp.rows.buff:Click()
Equal(tostring(cursor and cursor[2]) .. " " .. #ns.BarData("buff").spells, "118 2", "a click tries it again, with the same answer")
cursor = { "macro", 4 }
S[lp.rows.util].scripts.OnReceiveDrag(lp.rows.util)
Equal(S[w.note].text .. " " .. tostring(cursor and cursor[1]), "Only spells and items can go on a bar. macro",
    "anything else is turned away, left on the cursor")
cursor = nil -- put away
lp.rows.util:Click()
Equal(S[lp.rows.util.buttons].shown, true, "with nothing held, a click just keeps the row's buttons up")
-- A bar's icons, and the bars on screen while unlocked, take drops too.
w:Select("util")
cursor = { "spell", 9, "spell", 8921 }
S[w.pages.bar.tray].scripts.OnReceiveDrag(w.pages.bar.tray)
Equal(ns.BarData("util").spells[2], "Moonfire", "dropped on a bar's icons")
B:SetUnlocked(true)
cursor = { "spell", 12, "spell", 5176 }
S[B:Get("cd").mover].scripts.OnReceiveDrag(B:Get("cd").mover)
Equal(ns.BarData("cd").spells[3] .. " " .. #ns.BarData("util").spells, "Wrath 1", "dropped on a bar on screen, it moves there")
S[B:Get("cd").mover].scripts.OnMouseUp(B:Get("cd").mover)
Equal(#ns.BarData("cd").spells, 3, "a click with nothing held adds nothing")
Equal(lp.drawError, nil, "the Layout page drew without errors")

-- Countdown numbers in the game's own font: a heavy outline on big numbers, no shadow.
Equal(Last(FECMFont18, "SetFont", 1) .. " " .. Last(FECMFont18, "SetFont", 3) .. " " .. Last(FECMFont13, "SetFont", 3),
    "Fonts\\FRIZQT__.TTF THICKOUTLINE OUTLINE", "Friz Quadrata, thick outline from 16 up")
Equal(Last(FECMFont18, "SetShadowOffset", 1), 0, "no drop shadow")

-- Font and bar texture, picked on the Look page -------------------------------------------

-- In a function of its own: the main chunk is near Lua's limit of 200 locals.
;(function()
    -- No resource display: its bars are TestSkin's, and each load would hook
    -- them again. Put back at the end.
    local display = _G.PersonalResourceDisplayFrame
    _G.PersonalResourceDisplayFrame = nil
    local FRIZ, ARIAL, SKURRI = "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF", "Fonts\\skurri.ttf"
    local FLAT, CLASSIC = "Interface\\Buttons\\WHITE8X8", "Interface\\TargetingFrame\\UI-StatusBar"
    local RAID = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill"
    local function Fresh(saved)
        Environment(saved ~= nil)
        _G.GameFontHighlightSmall = New("Font") -- the game's small text: "font", 12, "" (Proto:GetFont)
        _G.FECMFrame, _G.FECMTour, _G.FECMNotes = nil, nil, nil
        ns = Load(saved or { useBars = true, notesSeen = "dev" })
        for _, timer in ipairs(timers) do timer() end
    end
    Fresh()
    local B = ns.Bars
    B:Assign("Moonfire", "cd")
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("look")
    local font, fills = w.fontChoice, w.fills
    local cdBar, buffBar, castBar = B:Get("cd"), B:Get("buff"), ns.CastBar.row.bar

    -- Four of the game's own fonts and Game font (1.8.0: the rest of the
    -- game's, in its language), then the three free fonts shipped with the
    -- addon, in one box's list (its rows: font.buttons), each name in its own
    -- face, each row wide enough for its name (about 6.5 units a letter in
    -- the small font); Friz Quadrata and flat, as before, until you pick
    -- another. The list open, so its rows can be hovered.
    font:Click()
    local labels, cramped = {}, {}
    for i, button in ipairs(font.buttons) do
        labels[i] = S[button.label].text .. ":" .. Last(button.label, "SetFontObject")
        if #S[button.label].text * 6.5 + 16 > S[button].width then cramped[#cramped + 1] = S[button.label].text end
    end
    Equal(table.concat(labels, " ") .. " | " .. table.concat(cramped, ", "), "Friz Quadrata:FECMSamplefriz Arial Narrow:FECMSamplearial"
        .. " Morpheus:FECMSamplemorpheus Skurri:FECMSampleskurri Game font:FECMSamplegame Barlow Semi Condensed:FECMSamplebarlow"
        .. " Saira Semi Condensed:FECMSamplesaira Fira Sans Condensed:FECMSamplefira"
        .. " Accidental Presidency:FECMSampleaccidental | ",
        "four of the game's fonts, Game font and the four shipped with the addon, each name in its own face and inside its row")
    Equal(tostring(font.popup:IsShown()) .. " " .. S[font.label].text .. " " .. Last(font.label, "SetFontObject") .. " "
        .. Last(FECMSamplebarlow, "SetFont", 1) .. " " .. Last(FECMSamplefira, "SetFont", 1),
        "true Friz Quadrata FECMSamplefriz Interface\\AddOns\\ForeverEnhancedCooldownManager\\Media\\Fonts\\BarlowSemiCondensed-SemiBold.ttf"
        .. " Interface\\AddOns\\ForeverEnhancedCooldownManager\\Media\\Fonts\\FiraSansCondensed-SemiBold.ttf",
        "the list open under its box, which shows the font in use in its face; the shipped ones from the addon's own folder")
    Hover(font.buttons[6], "OnEnter")
    Equal(S[w.note].text, "Barlow Semi Condensed, narrow like road signs, for countdowns, counts, keys and names on icons, and the text"
        .. " on your cast bar and Tracked Bars.", "a shipped font says what it is, not marked experimental")
    Hover(font.buttons[6], "OnLeave")
    Hover(font.buttons[5], "OnEnter")
    Equal(S[w.note].text, "Game font, your game's own, for names in any language, for countdowns, counts, keys and names on icons, and the"
        .. " text on your cast bar and Tracked Bars.", "Game font says what it's for, not marked experimental")
    Hover(font.buttons[5], "OnLeave")
    -- Every font's and texture's note fits the footer's two lines (about 6.5
    -- units a letter in the small font).
    local long = {}
    for _, control in ipairs(font.buttons) do
        Hover(control, "OnEnter")
        if #S[w.note].text * 6.5 > 2 * S[w.note].width then long[#long + 1] = S[control.label].text end
        Hover(control, "OnLeave")
    end
    for _, control in ipairs(fills) do
        Hover(control, "OnEnter")
        if #S[w.note].text * 6.5 > 2 * S[w.note].width then long[#long + 1] = control.key end
        Hover(control, "OnLeave")
    end
    Equal(table.concat(long, ", "), "", "each font's and texture's note fits the footer's two lines")
    Equal(Last(FECMSamplearial, "SetFont", 1) .. " " .. Last(FECMSamplemorpheus, "SetFont", 1) .. " " .. Last(FECMSampleskurri, "SetFont", 1),
        ARIAL .. " Fonts\\MORPHEUS.ttf " .. SKURRI, "from the game's own files")
    Equal(font.selected .. " " .. ns.Get("font") .. " " .. Last(FECMFont18, "SetFont", 1) .. " " .. S[cdBar.icons[1].label].template .. " "
        .. S[buffBar.holders[1].label].template, "friz friz " .. FRIZ .. " GameFontHighlightSmall GameFontHighlightSmall",
        "Friz Quadrata by default, the names in the game's own small text as before")
    local keys = {}
    for i, swatch in ipairs(fills) do keys[i] = swatch.key .. ":" .. S[swatch.fill].texture end
    Equal(table.concat(keys, " "), "flat:" .. FLAT .. " classic:" .. CLASSIC .. " raid:" .. RAID
        .. " skills:Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar", "four of the game's bar textures, flat first")
    Equal(S[w.fillChosen].text .. " " .. S[fills[1]].border[1] .. " " .. tostring(S[fills[2]].border[1] < 1), "Flat 1 true",
        "Flat by default, its swatch outlined")
    Equal(table.concat(S[fills[3].fill].tint, ","), "1,0.5,0.25", "each a short bar in the colour for all bars")
    Equal(Last(w.preview.Bar, "SetStatusBarTexture") .. " " .. Last(castBar, "SetStatusBarTexture"), FLAT .. " " .. FLAT,
        "the preview and your cast bar flat, as before")

    -- In the right-hand column under the keybinds, level with Shadow and the
    -- first tick, inside the Look page's choices.
    local function Rect(region) -- left, top, right, bottom within the choices
        local p = S[region].points[1]
        return p[2], p[3], p[2] + S[region].width, p[3] - S[region].height
    end
    local fl, ft, fr, fb = Rect(font)
    local tl, tt = Rect(fills[1])
    local _, _, tr, tb = Rect(fills[#fills])
    local _, _, _, sizeBottom = Rect(w.keySize)
    local options = S[w.lookOptions]
    Equal(table.concat({ fl, ft, fr, fb, tl, tt, tr, tb }, " "), "382 -88 606 -108 382 -116 544 -136", "the font's four choices, then the textures")
    Equal(tostring(ft == S[w.iconShadow].points[1][3] and tt == S[w.look].points[1][3]) .. " "
        .. tostring(ft < sizeBottom and fl > S[w.keybinds].points[1][2] and fr <= options.width and tb >= -options.height)
        .. " " .. tostring(S[w.fillChosen].points[1][2] + 40 <= options.width),
        "true true true", "level with Shadow and the first tick, under the keybinds' Size, inside the choices, the name clear of the edge")
    local fp = S[w.faces].points[1]
    Equal(tostring(fp[2] < fl and fp[3] == ft and fp[2] + S[w.faces].width == fr and fp[3] - S[w.faces].height == tb),
        "true", "one part round both rows and their labels, for the tour")

    -- Each says what it's for on hover; none is marked experimental.
    Hover(font.buttons[2], "OnEnter")
    Equal(S[w.note].text, "Arial Narrow, plain and narrow, for countdowns, counts, keys and names on icons, and the text on your cast bar"
        .. " and Tracked Bars.", "each font says what it's for")
    Hover(font.buttons[2], "OnLeave")
    Hover(font.buttons[1], "OnEnter")
    Equal(tostring(S[w.note].text:find("Friz Quadrata, the game's own font", 1, true) == 1)
        .. " " .. tostring(S[w.note].text:find("experimental", 1, true) or S[w.note].text:find("testing", 1, true)), "true nil",
        "Friz Quadrata, the look as it was, isn't marked experimental")
    Hover(font.buttons[1], "OnLeave")
    Hover(fills[2], "OnEnter")
    Equal(S[w.note].text, "The game's classic unit frame bar on your cast bar, swing timer and combo points, and the restyled Tracked Bars"
        .. " and resource display.", "each texture says where it goes")
    Hover(fills[2], "OnLeave")

    -- A font picked: every font made so far takes it at once, so the text in
    -- them changes with no reload, and the names under icons follow.
    font.buttons[2]:Click()
    Equal(ns.Get("font") .. " " .. font.selected, "arial arial", "Arial Narrow picked")
    Equal(Last(FECMFont18, "SetFont", 1) .. " " .. Last(FECMFont18, "SetFont", 3) .. " " .. Last(FECMFont13, "SetFont", 1) .. " "
        .. Last(FECMFont13, "SetFont", 3), ARIAL .. " THICKOUTLINE " .. ARIAL .. " OUTLINE",
        "every font made so far takes it at once, its outline as before")
    Equal(Last(FECMFont15, "SetFont", 1) .. " " .. Last(FECMFont10, "SetFont", 1) .. " " .. Last(w.preview.Bar.Duration, "SetFontObject"),
        ARIAL .. " " .. ARIAL .. " FECMFont15", "the preview's Tracked Bar and your cast bar too, keeping their fonts")
    Equal(tostring(Last(cdBar.icons[1].label, "SetFontObject")) .. " " .. tostring(Last(buffBar.holders[1].label, "SetFontObject")),
        "FECMNames FECMNames", "the names under icons, on every bar")
    Equal(tostring(Last(FECMNames, "CopyFontObject") == GameFontHighlightSmall) .. " " .. Last(FECMNames, "SetFont", 1) .. " "
        .. Last(FECMNames, "SetFont", 2), "true " .. ARIAL .. " 12", "a copy of the game's small text, in Arial Narrow at its size")
    B:SetOption("cd", "size", 60)
    Equal(Last(FECMFont30, "SetFont", 1) .. " " .. tostring(Last(cdBar.icons[1].label, "SetFontObject")), ARIAL .. " FECMNames",
        "fonts made later, for a bigger icon, start in it, and the names keep it")
    B:SetOption("cd", "size", 36)

    -- A texture picked: the preview, your cast bar and its page's previews at once.
    fills[2]:Click()
    Equal(ns.Get("barTexture") .. " " .. S[w.fillChosen].text .. " " .. S[fills[2]].border[1] .. " " .. tostring(S[fills[1]].border[1] < 1),
        "classic Classic 1 true", "Classic picked, its swatch outlined")
    Equal(Last(w.preview.Bar, "SetStatusBarTexture") .. " " .. Last(castBar, "SetStatusBarTexture"), CLASSIC .. " " .. CLASSIC,
        "the preview and your cast bar take it at once")
    local set = 0
    rawset(castBar, "SetStatusBarTexture", function(self, texture)
        set = set + 1
        S[self].last.SetStatusBarTexture = table.pack(texture)
    end)
    ns.CastBar:Apply()
    ns.CastBar:Apply()
    Equal(set, 0, "the cast bar, dressed for every cast, only sets it when it changes")
    w:Select("cast")
    local cp = w.pages.cast
    Equal(Last(cp.sample.bar, "SetStatusBarTexture") .. " " .. Last(cp.swingSample.bar, "SetStatusBarTexture"), CLASSIC .. " " .. CLASSIC,
        "and the Cast bar page's previews")
    w:Select("look")
    w.barSwatches[3]:Click()
    Equal(S[fills[1].fill].tint[3], .88, "the textures follow the colour for all bars")
    w.barSwatches[1]:Click()

    -- Back to today's look: Friz Quadrata, the game's own small text for
    -- names, and flat bars.
    font.buttons[1]:Click()
    fills[1]:Click()
    Equal(Last(FECMFont18, "SetFont", 1) .. " " .. tostring(Last(cdBar.icons[1].label, "SetFontObject")) .. " "
        .. Last(w.preview.Bar, "SetStatusBarTexture") .. " " .. Last(castBar, "SetStatusBarTexture") .. " " .. set,
        FRIZ .. " GameFontHighlightSmall " .. FLAT .. " " .. FLAT .. " 1", "back as it was, in one click each")

    -- A font the game won't take: Friz Quadrata stands in, and nothing breaks.
    rawset(FECMFont18, "SetFont", function(self, file, size, flags)
        if file ~= FRIZ then error("not a font the game has") end
        S[self].last.SetFont = table.pack(file, size, flags)
    end)
    font.buttons[3]:Click()
    Equal(Last(FECMFont18, "SetFont", 1) .. " " .. Last(FECMFont13, "SetFont", 1) .. " " .. #printed, FRIZ .. " Fonts\\MORPHEUS.ttf 0",
        "a font the game refuses: Friz Quadrata instead, with no error")

    -- Kept over a reload: the fonts and bars start in them. Anything else
    -- saved is ignored.
    font.buttons[4]:Click()
    fills[3]:Click()
    local saved = ForeverEnhancedCooldownManagerDB
    Fresh(saved)
    Equal(ns.Get("font") .. " " .. ns.Get("barTexture") .. " " .. Last(FECMFont18, "SetFont", 1) .. " "
        .. Last(ns.CastBar.row.bar, "SetStatusBarTexture"), "skurri raid " .. SKURRI .. " " .. RAID,
        "kept over a reload: the fonts made in Skurri and the bars in Raid from the start")
    Equal(S[ns.Bars:Get("cd").icons[1].label].template .. " " .. S[ns.Bars:Get("buff").holders[1].label].template .. " "
        .. Last(FECMNames, "SetFont", 1), "FECMNames FECMNames " .. SKURRI, "the names made in it too")
    saved.font, saved.barTexture = "comic", 7
    Fresh(saved)
    Equal(ns.Get("font") .. " " .. ns.Get("barTexture") .. " " .. Last(FECMFont18, "SetFont", 1), "friz flat " .. FRIZ,
        "anything else saved is ignored")
    Equal(#printed, 0, "no errors from the font or texture")
    _G.PersonalResourceDisplayFrame = display
end)()

-- Darkness and thick edges ----------------------------------------------------------------------
-- On the Look page, both off by default: the empty part of your bars from
-- today's track to solid black, with Glass's shine kept to the fill, and a
-- second pixel inside each bar's 1px edge, so nothing moves or resizes.

-- In a function of its own: the main chunk is near Lua's limit of 200 locals.
;(function()
    local display = _G.PersonalResourceDisplayFrame
    _G.PersonalResourceDisplayFrame = nil
    local function Fresh(saved)
        Environment(saved ~= nil)
        _G.GameFontHighlightSmall = New("Font")
        _G.FECMFrame, _G.FECMTour, _G.FECMNotes = nil, nil, nil
        ns = Load(saved or { useBars = true, notesSeen = "dev", castBar = true })
        for _, timer in ipairs(timers) do timer() end
    end
    Fresh()
    local C = ns.CastBar
    local cb = C.row
    local bar, sheen = cb.bar, cb.bar.sheen
    -- Where the game's fill ends: the tests' bars have none until given one.
    local fill = New("Texture", bar)
    rawset(bar, "GetStatusBarTexture", function() return fill end)
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("look")
    local darkness, thick, preview = w.darkness, w.thickEdges, w.preview.Bar
    -- A colour as text, to four places (fengari's %g doesn't round).
    local function Colour(region)
        local c, out = S[region].last.SetColorTexture, {}
        for i = 1, 4 do out[i] = string.format("%g", math.floor(c[i] * 10000 + .5) / 10000) end
        return table.concat(out, " ")
    end
    -- An anchor as text; one with no frame named is on the bar it's in.
    local function At(region, i)
        local p = S[region].points[i]
        local rel = (p[2] == nil or p[2] == bar) and "bar" or p[2] == fill and "fill" or tostring(p[2])
        return p[1] .. " " .. rel .. " " .. (p[3] or p[1])
    end
    -- Each strip of a ring shown or not, or none made yet.
    local function Shown(ring)
        local list = {}
        for i, strip in ipairs(ring) do list[i] = tostring(S[strip].shown) end
        return #list > 0 and table.concat(list, " ") or "none"
    end
    -- No strip of it showing, or none made.
    local function Hidden(ring)
        for _, strip in ipairs(ring) do
            if S[strip].shown then return false end
        end
        return true
    end
    local function Look()
        return Colour(bar.background) .. " | " .. At(sheen.over, 1) .. ", " .. At(sheen.over, 2) .. " " .. tostring(S[sheen.over].shown)
            .. " " .. tostring(sheen.rest ~= nil and S[sheen.rest].shown) .. " | " .. tostring(Hidden(bar.inner)) .. " " .. tostring(Hidden(cb.iconInner))
    end
    local TODAY = "0.08 0.08 0.09 0.85 | TOPLEFT bar TOPLEFT, BOTTOMRIGHT bar RIGHT true false | true true"

    Equal(ns.Get("barDarkness") .. " " .. tostring(ns.Get("thickEdges")) .. " | " .. S[darkness.label].text .. " " .. S[darkness.value].text
        .. " | " .. S[thick.text].text .. " " .. tostring(thick:GetChecked()), "0 false | Darkness 0 | Thick edges false",
        "on the Look page, both off by default")
    local p, q = S[darkness].points[1], S[thick].points[1]
    Equal(table.concat({ p[1], p[2], p[3], S[darkness].width, q[1], q[2], q[3] }, " "), "TOPLEFT 382 -136 224 TOPLEFT 448 -160",
        "Darkness under the textures, its track in line with the keybinds' Size; Thick edges under its track")
    Equal(Look() .. " || " .. Colour(preview.BarBG), TODAY .. " || 0.08 0.08 0.09 0.85",
        "your cast bar as it was: today's track, the shine over the whole top half, 1px edges; the preview's track too")
    Equal(tostring(sheen.rest) .. " " .. Shown(bar.inner) .. " " .. Shown(cb.iconInner), "nil none none",
        "and nothing more made while both are off")
    -- Each says what it does; both seen working in game, so no Needs testing.
    S[darkness.track].scripts.OnEnter(darkness.track)
    local darkNote = S[w.note].text
    S[thick].scripts.OnEnter(thick)
    Equal(darkNote .. " | " .. S[w.note].text, "How dark the empty part of all your bars is. 0 is the default, 100 is solid black."
        .. " | A 2px black edge round your bars instead of 1px (in their own colour for Outline). Your cast bar, swing timer, combo"
        .. " points, resource display and Tracked Bars, and the icons beside them.", "each says what it does on hover, with no Needs testing")
    S[thick].scripts.OnLeave(thick)

    -- Dragged: your cast bar and the preview change at once.
    darkness:Choose(50)
    Equal(ns.Get("barDarkness") .. " " .. S[darkness.value].text .. " | " .. Colour(bar.background) .. " | " .. Colour(preview.BarBG)
        .. " | " .. At(sheen.over, 2) .. " | " .. At(sheen.rest, 1) .. ", " .. At(sheen.rest, 2) .. " " .. tostring(S[sheen.rest].shown)
        .. string.format(" %g", S[sheen.rest].last.SetColorTexture[4]),
        "50 50 | 0.04 0.04 0.045 0.925 | 0.04 0.04 0.045 0.925 | BOTTOMRIGHT fill RIGHT | TOPLEFT fill TOPRIGHT, BOTTOMRIGHT bar RIGHT true 0.08",
        "dragged to 50: your cast bar and the preview halfway to black, the shine split where the fill ends")
    darkness:Choose(100)
    Equal(Colour(bar.background) .. string.format(" | %g %g", S[sheen.over].last.SetColorTexture[4], S[sheen.rest].last.SetColorTexture[4])
        .. " | " .. Colour(preview.BarBG), "0 0 0 1 | 0.16 0 | 0 0 0 1", "100: solid black, the fill's shine kept, the empty part's gone")
    w:Select("cast")
    local cp = w.pages.cast
    Equal(Colour(cp.sample.bar.background) .. " | " .. Colour(cp.swingSample.bar.background), "0 0 0 1 | 0 0 0 1",
        "the Cast bar page's previews too")
    w:Select("look")

    -- Thick edges: a black pixel inside the bar's edge and its icon's.
    local width, place = S[cb].width, table.concat(S[bar].points[1], " ")
    thick:Click()
    Equal(tostring(ns.Get("thickEdges")) .. " " .. tostring(thick:GetChecked()) .. " | " .. Shown(bar.inner) .. " | " .. Shown(cb.iconInner)
        .. " | " .. Colour(bar.inner[1]) .. " | " .. Colour(cb.iconInner[1]),
        "true true | true true true true | true true true true | 0 0 0 1 | 0 0 0 1", "ticked: your cast bar and its icon, in black")
    local top, left = S[bar.inner[1]].points[1], S[cb.iconInner[3]].points[1]
    Equal(table.concat({ top[1], tostring(top[2] == bar), top[3], top[4], top[5], S[bar.inner[1]].height, left[1], tostring(left[2] == cb.icon),
        left[3], left[4], left[5], S[cb.iconInner[3]].width }, " "), "BOTTOMLEFT true TOPLEFT 0 -1 1 TOPRIGHT true TOPLEFT 1 -1 1",
        "a pixel inside each edge, not outside it")
    Equal(S[cb].height .. " " .. tostring(S[cb].width == width) .. " " .. table.concat(S[bar].points[1], " "), "18 true " .. place,
        "nothing moved or resized")
    -- Outline: the bar's in its colour, like its edge; the icon's edge, and so its pixel, stay black.
    w.barDesign.buttons[3]:Click()
    C:Apply()
    Equal(Colour(bar.inner[1]) .. " | " .. Colour(cb.iconInner[1]) .. " | " .. tostring(S[sheen.over].shown) .. " " .. tostring(S[sheen.rest].shown),
        "1 0.7 0 1 | 0 0 0 1 | false false", "Outline: Blizzard's gold inside the bar's gold edge, the icon's black, no shine")
    w.barDesign.buttons[1]:Click()
    ns.Set("castIcon", false)
    C:Apply()
    Equal(Shown(cb.iconInner) .. " | " .. Shown(bar.inner), "false false false false | true true true true", "no icon: no pixel where it was")
    ns.Set("castIcon", true)

    -- Both off again: today's look.
    thick:Click()
    darkness:Choose(0)
    Equal(Look() .. " || " .. Colour(preview.BarBG), TODAY .. " || 0.08 0.08 0.09 0.85", "both off: your cast bar and the preview as they were")

    -- Each kept within its limits, and over a reload.
    Equal(table.concat({ tostring(ns.Valid("barDarkness", 55)), tostring(ns.Valid("barDarkness", 101)), tostring(ns.Valid("barDarkness", -5)),
        tostring(ns.Valid("barDarkness", "50")), tostring(ns.Valid("thickEdges", true)), tostring(ns.Valid("thickEdges", 1)) }, " "),
        "true false false false true false", "darkness from 0 to 100, thick edges on or off")
    darkness:Choose(35)
    thick:Click()
    local saved = ForeverEnhancedCooldownManagerDB
    Fresh(saved)
    Equal(ns.Get("barDarkness") .. " " .. tostring(ns.Get("thickEdges")) .. " | " .. Colour(ns.CastBar.row.bar.background) .. " "
        .. tostring(S[ns.CastBar.row.bar.inner[1]].shown), "35 true | 0.052 0.052 0.0585 0.9025 true",
        "kept over a reload: your cast bar drawn so from the start")
    -- The Look page shows what's saved, so one click turns thick edges off.
    SlashCmdList.FECM("")
    FECMFrame:Select("look")
    Equal(tostring(S[FECMFrame.darkness.value].text) .. " " .. tostring(FECMFrame.thickEdges:GetChecked()), "35 true",
        "and the Look page shows them so after the reload")
    saved.barDarkness, saved.thickEdges = 150, "yes"
    Fresh(saved)
    Equal(ns.Get("barDarkness") .. " " .. tostring(ns.Get("thickEdges")), "0 false", "anything else saved is ignored")
    Equal(#printed, 0, "no errors from the darkness or edges")
    _G.PersonalResourceDisplayFrame = display
end)()

-- Flush against the bars you can see ------------------------------------------------------

Environment()
local power = 0 -- the main bar's power: 0 mana (caster form), 1 rage (bear form)
_G.UnitPowerType = function() return power end
Display()
S[prd].rect = { 400, 280, 200, 60 } -- Blizzard's frame keeps a minimum height
local extra = New("StatusBar", prd)
rawset(extra, "powerName", "MANA")
S[extra].rect = { 400, 294, 200, 6 }
rawset(prd, "AlternatePowerBar", extra)
rawset(prd, "UpdatePowerBar", function() end)
ns = Load({ useBars = true, prdSkin = false, prdCombo = true })
B, L = ns.Bars, ns.Layout
B:Assign("Moonfire", "cd")
B:Assign("Attack", "util")
L:Apply("pyramid")
Equal(At(B:Get("cd")) .. " " .. At(B:Get("util")), "BOTTOM 0 -80 TOP 0 -100",
    "flush against the health and mana bars, not the frame around them or the tucked-away extra mana bar")
power = 1
prd:UpdatePowerBar()
Equal(At(B:Get("cd")) .. " " .. At(B:Get("util")), "BOTTOM 0 -80 TOP 0 -106", "in bear form the extra mana bar shows, and Utility sits under it")
Equal(ns.Resource:ComboRow(), nil, "no combo points in bear form")
-- Cat form: the addon's combo points under the extra mana bar, and Utility under them.
power = 3
prd:UpdatePowerBar()
local comboRow = ns.Resource:ComboRow()
Equal(comboRow ~= nil and S[comboRow].shown and S[comboRow].points[1][2] == extra, true, "cat form: combo points under the lowest bar")
S[comboRow].rect = { 400, 280, 200, 8 }
L:Stack()
Equal(At(B:Get("util")), "TOP 0 -120", "and Utility under the combo points while they show")
-- Their height and spot (a player's idea, the Look page's Set up): as before
-- by default; a height of your own; over the display, with the rows and the
-- cast bar moving so nothing overlaps; a change moves the rows without the
-- row showing or hiding, and in a fight the row moves at once while the
-- rows wait. The energy bar stays under the display, half as tall.
;(function()
    local R = ns.Resource
    local before = S[comboRow].points[1][1] .. " " .. S[comboRow].height
    ns.Set("prdComboHeight", 14)
    R:Apply()
    local tall = S[comboRow].height
    ns.Set("prdComboHeight", 2)
    R:Apply()
    local low = S[comboRow].height
    ForeverEnhancedCooldownManagerDB.prdComboHeight = 31
    local repaired = ns.Get("prdComboHeight")
    ns.Set("prdComboHeight", 0)
    Equal(table.concat({ before, tall, low, repaired, ns.Get("prdComboAt"), tostring(ns.Valid("prdComboAt", "middle")) }, " "),
        "TOPLEFT 8 14 8 0 below false", "as tall as the power bar by default, 14 when set; a saved 2 counts as 0; 31 reads as 0")
    -- Over the display: on the health bar, Blizzard's padding apart; over the power bar with Hide Health Bar.
    ns.Set("prdComboAt", "above")
    R:Apply()
    local p1, p2 = S[comboRow].points[1], S[comboRow].points[2]
    local over = table.concat({ p1[1], tostring(p1[2] == prd.HealthBarsContainer), p1[3], p1[4], p1[5], p2[1],
        tostring(p2[2] == prd.HealthBarsContainer), p2[3], p2[5], #S[comboRow].points }, " ")
    prd.HealthBarsContainer:Hide()
    R:Apply()
    local noHealth = tostring(S[comboRow].points[1][2] == prd.PowerBar)
    prd.HealthBarsContainer:Show()
    R:Apply()
    Equal(over .. " | " .. noHealth, "BOTTOMLEFT true TOPLEFT 0 4 BOTTOMRIGHT true TOPRIGHT 4 2 | true",
        "Above: over the health bar, Blizzard's padding apart; with Hide Health Bar, over the power bar")
    -- Drawn over the display: the rows above start over it, the ones below
    -- right under the lowest bar; your cast bar over it when that's above
    -- too, else straight under the lowest bar.
    S[comboRow].rect = { 400, 324, 200, 14 }
    L:Stack()
    local rows = At(B:Get("cd")) .. " " .. At(B:Get("util"))
    ns.Set("castBar", true)
    ns.Set("castAbove", true)
    ns.CastBar:Apply()
    L:Stack()
    local castOver = At(ns.CastBar.row) .. " " .. At(B:Get("cd"))
    ns.Set("castAbove", false)
    ns.CastBar:Apply()
    L:Stack()
    local castUnder = At(ns.CastBar.row) .. " " .. At(B:Get("util"))
    ns.Set("castBar", false)
    ns.CastBar:Apply()
    L:Stack()
    Equal(rows .. " | " .. castOver .. " | " .. castUnder, "BOTTOM 0 -62 TOP 0 -106 | BOTTOM 0 -58 BOTTOM 0 -40 | TOP 0 -110 TOP 0 -128",
        "rows above over the combo points, Utility under the lowest bar; the cast bar over them when above, else under the lowest bar")
    -- A height or spot change re-stacks without the row showing or hiding;
    -- in a fight the row moves at once and the rows wait.
    local stacks, Stack0 = 0, L.Stack
    L.Stack = function(self, ...)
        stacks = stacks + 1
        return Stack0(self, ...)
    end
    R:Apply()
    local same = stacks
    ns.Set("prdComboHeight", 10)
    R:Apply()
    local moved = stacks - same
    lockdown = true
    ns.Set("prdComboAt", "below")
    R:Apply()
    local inFight = S[comboRow].points[1][1] .. " " .. S[comboRow].height .. " " .. tostring(L.pending)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    L.Stack = Stack0
    Equal(same .. " " .. moved .. " | " .. inFight .. " " .. tostring(L.pending), "0 1 | TOPLEFT 10 true nil",
        "nothing new: no re-stack; a new height: one; in a fight the row moves at once, the rows after it ends")
    ns.Set("prdComboHeight", 0)
    R:Apply()
    S[comboRow].rect = { 400, 280, 200, 8 }
    L:Stack()
    Equal(At(B:Get("util")) .. " " .. S[comboRow].height, "TOP 0 -120 8", "back as before")
    -- The pop-up: under Set up, the height in use, each choice saved at once, Reset, closed by a second click or Escape.
    SlashCmdList.FECM("")
    local win = FECMFrame
    win:Select("look")
    local button = win.comboSetUpButton
    button:Click()
    local pop = win.comboSetUp
    local at = S[pop].points[1]
    Equal(table.concat({ tostring(S[pop].shown), at[1], tostring(at[2] == button), at[3], at[4], at[5], S[pop.height.value].text,
        tostring(pop.spot.selected) }, " "), "true TOPLEFT true BOTTOMLEFT 0 -4 8 below",
        "Set up opens it under the button, showing the power bar's height and Below")
    pop.height:Choose(14)
    local height = ns.Get("prdComboHeight") .. " " .. S[comboRow].height
    pop.spot.buttons[2]:Click()
    local spot = ns.Get("prdComboAt") .. " " .. S[comboRow].points[1][1] .. " " .. tostring(pop.spot.selected)
    pop.reset:Click()
    Equal(height .. " | " .. spot .. " | " .. table.concat({ ns.Get("prdComboHeight"), ns.Get("prdComboAt"), S[comboRow].height,
        S[pop.height.value].text, pop.spot.selected, S[comboRow].points[1][1] }, " "), "14 14 | above BOTTOMLEFT above | 0 below 8 8 below TOPLEFT",
        "the height and spot saved and shown at once; Reset: the power bar's height, under the display")
    button:Click()
    local closed = tostring(S[pop].shown)
    button:Click()
    local reopened = tostring(S[pop].shown)
    _G.FECMFrame:Hide() -- the game's Escape: the window's name stands for the pop-up while it's up
    Equal(table.concat({ closed, reopened, tostring(S[pop].shown), tostring(S[win].shown), tostring(_G.FECMFrame == win) }, " "),
        "false true false true true", "a second click closes it; Escape closes it alone")
    win:Hide()
    -- The energy bar in other forms: still under the display, half as tall, with the combo points set above.
    ns.Set("prdComboAt", "above")
    ns.Set("prdEnergy", true)
    local PowerMax0 = _G.UnitPowerMax
    _G.UnitPowerMax = function() return 100 end
    power = 0
    prd:UpdatePowerBar()
    local energyRow = R:ComboRow()
    Equal(table.concat({ tostring(energyRow ~= nil and energyRow ~= comboRow), energyRow and S[energyRow].points[1][1] or "none",
        tostring(energyRow and S[energyRow].points[1][2] == prd.PowerBar), energyRow and S[energyRow].height or "none", #printed }, " "),
        "true TOPLEFT true 4 0", "the energy bar: under the lowest bar, half as tall, whatever the combo points' spot")
    ns.Set("prdEnergy", false)
    ns.Set("prdComboAt", "below")
    power = 3
    prd:UpdatePowerBar()
    _G.UnitPowerMax = PowerMax0
    S[comboRow].rect = { 400, 280, 200, 8 }
    L:Stack()
end)()
power = 0
prd:UpdatePowerBar()
Equal(tostring(ns.Resource:ComboRow()) .. " " .. tostring(S[comboRow].shown), "nil false", "gone in caster form")
Equal(At(B:Get("util")), "TOP 0 -100", "back up against the mana bar in caster form")
-- A form change in a fight: the cooldown bars follow at once, the Buffs bar after.
B:SetAura("buff", "Thorns", true)
lockdown = true
power = 1
prd:UpdatePowerBar()
Equal(At(B:Get("util")) .. " " .. tostring(B:Get("buff").pendingLayout), "TOP 0 -106 true",
    "in a fight Utility moves at once; the Buffs bar waits")
lockdown = false
Fire("PLAYER_REGEN_ENABLED")
Equal(At(B:Get("buff")), "TOP 0 -142", "and catches up once it's over")
power = 0
prd:UpdatePowerBar()
-- The display switched off: the rows close up where it was.
prdOn = false
L:Stack()
Equal(At(B:Get("cd")) .. " " .. At(B:Get("util")), "BOTTOM 0 -90 TOP 0 -90", "with the display off, the rows meet where it was")
prdOn = true
L:Stack()
Equal(At(B:Get("util")), "TOP 0 -100", "and part again when it's back")

-- Your cast bar ------------------------------------------------------------------------------

Environment()
Display()
_G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
local native = PlayerCastingBarFrame
ns = Load({ useBars = true, prdSkin = false })
B, L = ns.Bars, ns.Layout
local C = ns.CastBar
local cb = C.row
B:Assign("Moonfire", "cd")
B:Assign("Attack", "util")
L:Apply("pyramid")
Equal(tostring(C:Room()) .. " " .. tostring(S[cb].shown) .. " " .. S[native].alpha .. " " .. At(B:Get("util")),
    "nil false 1 TOP 0 -100", "off by default: no room, and Blizzard's cast bar left alone")
ns.Set("castBar", true)
C:Apply()
Equal(At(cb) .. string.format(" %g ", S[cb].width) .. At(B:Get("util")), "TOP 0 -104 200 TOP 0 -122",
    "on: under the display, as wide, and Utility moves down to make room")
Equal(S[cb].shown and S[cb].alpha .. " " .. S[native].alpha, "0 0", "nothing showing between casts, and Blizzard's hidden")
native:SetAlpha(1)
Equal(S[native].alpha, 0, "and it stays hidden when Blizzard shows it for a cast")
-- A cast: its name, icon and length, filling with the time left.
clock = 100
local casting = { "Wrath", "Wrath", 136006, 100000, 101500, false, "cast-1" }
_G.UnitCastingInfo = function(unit) assert(unit == "player"); return table.unpack(casting) end
Fire("UNIT_SPELLCAST_START", "player", "cast-1", 5176)
Equal(S[cb].alpha .. " " .. S[cb.bar.name].text .. " " .. S[cb.icon].texture .. " " .. Last(cb.bar, "SetMinMaxValues", 2), "1 Wrath 136006 1.5",
    "a cast shows its name and icon, as long as the cast")
Equal(Last(cb.bar, "SetStatusBarColor", 1) .. " " .. Last(cb.bar, "SetStatusBarColor", 2), "1 0.7", "in Blizzard's gold")
clock = 100.5
S[cb].scripts.OnUpdate(cb, .5)
Equal(string.format("%g %g", Last(cb.bar, "SetValue", 1), Last(cb.bar.time, "SetFormattedText", 2)), "0.5 1", "filling, with the time left")
Fire("UNIT_SPELLCAST_FAILED", "player", "cast-2", 1)
Equal(S[cb.bar.name].text, "Wrath", "another spell failing doesn't touch it")
Fire("UNIT_SPELLCAST_STOP", "player", "cast-1", 5176)
Equal(string.format("%g", Last(cb.bar, "SetValue", 1)), "1.5", "finished: full")
clock = 101
S[cb].scripts.OnUpdate(cb, .5)
Equal(string.format("%.2f", S[cb].alpha), "0.67", "then it fades")
clock = 101.3
S[cb].scripts.OnUpdate(cb, .3)
Equal(tostring(S[cb].alpha) .. " " .. tostring(S[cb].scripts.OnUpdate), "0 nil", "and it's gone")
-- Interrupted: red, saying so.
casting[7] = "cast-3"
Fire("UNIT_SPELLCAST_START", "player", "cast-3", 5176)
Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "cast-3", 5176)
Equal(S[cb.bar.name].text .. " " .. Last(cb.bar, "SetStatusBarColor", 1), "Interrupted 0.85", "interrupted: red, saying so")
-- A channel: green, draining.
_G.UnitChannelInfo = function() return "Tranquility", "Tranquility", 136107, 102000, 110000, false, false, 740 end
clock = 102
Fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 740)
clock = 104
S[cb].scripts.OnUpdate(cb, 2)
Equal(Last(cb.bar, "SetStatusBarColor", 2) .. " " .. string.format("%g", Last(cb.bar, "SetValue", 1)), "0.8 6",
    "a channel: green, draining as it goes")
Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", nil, 740, "Creature-0-1")
Equal(S[cb.bar.name].text, "Interrupted", "a channel cut short says so too")
-- Tick marks (off by default): a mark between each of a channel's ticks, from
-- the game's data by spell ID; and a channel's own name, not the game's
-- "Channeling".
do
    ns.Set("castTicks", true)
    cb.bar:SetWidth(200) -- the game works it out from the bar's anchors
    local channel = { "Drain Life", "Channeling", 136169, 106000, 111000, false, false, 689 }
    _G.UnitChannelInfo = function() return table.unpack(channel) end
    local function Marks()
        local shown = 0
        for _, mark in ipairs(cb.bar.marks or {}) do
            if S[mark.top].shown and S[mark.bottom].shown then shown = shown + 1 end
        end
        return shown
    end
    cb.bar.GetLeft = function() return 100.3 end -- a bar that starts between two screen pixels
    Fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 689)
    Equal(S[cb.bar.name].text .. " " .. Marks(), "Drain Life 4", "a channel says its own name, with a mark between each of its 5 ticks")
    local edges = {}
    for i = 1, 4 do
        local edge = 100.3 + S[cb.bar.marks[i].top].points[1][4] - S[cb.bar.marks[i].top].width / 2
        edges[i] = string.format("%.3f", edge - math.floor(edge + .5))
    end
    Equal(table.concat(edges, " "), "0.100 0.100 0.100 0.100",
        "each tick a tenth of a pixel inside whole screen pixels, so the game's rounding can't make one wider")
    cb.bar.GetLeft = nil
    channel[5] = 109000 -- pushed back: two seconds gone from its end
    Fire("UNIT_SPELLCAST_CHANNEL_UPDATE", "player", nil, 689)
    Equal(Marks(), 2, "pushed back, the ticks keep their moments and those past its new end go")
    Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", nil, 689)
    Equal(Marks(), 0, "and the marks go with the channel")
    ns.Set("castTicks", false)
end
-- Tick sound (None by default): one of the pulse's sounds as each tick of a
-- channel lands, at the tick marks' moments, with your own cast bar off too.
-- A tick heard too late is skipped, a pushback drops the ticks past the new
-- end, and a channel cut short makes no more sound.
do
    local played, savedPlay, savedPulse = {}, _G.PlaySound, ns.Pulse
    _G.PlaySound = function(kit, channel) played[#played + 1] = kit .. " " .. tostring(channel) end
    ns.Pulse = savedPulse or { SOUNDS = { chime = 316447 } }
    local ear = C.ear
    local channel = { "Drain Soul", "Channeling", 136163, 300000, 315000, false, false, 1120 }
    _G.UnitChannelInfo = function() return table.unpack(channel) end
    local function Step(at)
        clock = at
        if S[ear].scripts.OnUpdate then S[ear].scripts.OnUpdate(ear, 0) end
    end
    ns.Set("castBar", false)
    clock = 300
    Fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 1120)
    Equal(#played .. " " .. tostring(S[ear].scripts.OnUpdate), "0 nil", "None by default: nothing heard, nothing listening")
    ns.Set("castTickSound", "chime")
    Fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 1120)
    Step(302.9)
    Equal(#played, 0, "Drain Soul's 5 ticks over 15 seconds: none before the first")
    Step(303)
    Equal(table.concat(played, ","), "316447 SFX", "the first tick, with Sound Effects, with the cast bar off")
    Step(306.1)
    Equal(#played, 2, "then the next")
    Step(309.5)
    Equal(#played, 2, "one heard too late is skipped, not played late")
    channel[5] = 310000 -- pushed back: its end now before the fourth tick
    Fire("UNIT_SPELLCAST_CHANNEL_UPDATE", "player", nil, 1120)
    Step(312.1)
    Equal(#played .. " " .. tostring(S[ear].scripts.OnUpdate), "2 nil", "pushed back: the ticks past the new end never sound")
    -- Mind Flay, run to its end: the last tick as the channel stops.
    played = {}
    channel = { "Mind Flay", "Channeling", 136208, 500000, 503000, false, false, 15407 }
    clock = 500
    Fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 15407)
    Step(501)
    Step(502)
    clock = 502.95
    Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", nil, 15407)
    Equal(#played .. " " .. tostring(S[ear].scripts.OnUpdate), "3 nil", "run to its end: all three, the last as it stops")
    -- Drain Life broken off: no more.
    played = {}
    channel = { "Drain Life", "Channeling", 136169, 600000, 605000, false, false, 689 }
    clock = 600
    Fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 689)
    Step(601)
    clock = 601.9
    Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", nil, 689, "Creature-0-1")
    Step(602)
    Equal(#played .. " " .. tostring(S[ear].scripts.OnUpdate), "1 nil", "broken off: no more ticks")
    -- Cut short by you (moving, another spell): the game names no one, as at
    -- a channel's end, but a tick still to come isn't heard.
    played = {}
    channel = { "Drain Life", "Channeling", 136169, 650000, 655000, false, false, 689 }
    clock = 650
    Fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 689)
    Step(651)
    clock = 651.9
    Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", nil, 689)
    Equal(#played .. " " .. tostring(S[ear].scripts.OnUpdate), "1 nil", "cut short just before a tick: that tick isn't heard")
    -- A sound picked partway through a channel, which is then pushed back:
    -- silent until the next one, never ticking at guessed moments.
    played = {}
    ns.Set("castTickSound", "none")
    channel = { "Drain Life", "Channeling", 136169, 900000, 905000, false, false, 689 }
    clock = 900
    Fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 689)
    ns.Set("castTickSound", "chime")
    clock = 901.5
    channel[5] = 903750
    Fire("UNIT_SPELLCAST_CHANNEL_UPDATE", "player", nil, 689)
    for _, at in ipairs({ 902, 903, 903.75 }) do Step(at) end
    clock = 903.75
    Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", nil, 689)
    Equal(#played .. " " .. tostring(S[ear].scripts.OnUpdate), "0 nil", "picked partway through, then pushed back: silent")
    -- A channel with no tick data: not listened to.
    channel = { "Fishing", "Channeling", 136245, 700000, 721000, false, false, 7620 }
    Fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 7620)
    Equal(tostring(S[ear].scripts.OnUpdate), "nil", "a channel without ticks isn't listened to")
    ns.Set("castTickSound", "none")
    ns.Set("castBar", true)
    _G.UnitChannelInfo = function() return nil end
    _G.PlaySound, ns.Pulse = savedPlay, savedPulse
    Equal(#printed, 0, "no errors")
end
-- Latency (off by default): a zone at the end of a cast, timed from your
-- press to the cast starting, with its ms; and the time as left / the whole cast.
do
    ns.Set("castLatency", true)
    ns.Set("castTimeFormat", "total")
    local saved = _G.UnitCastingInfo
    local wrath = { "Wrath", "Wrath", 136006, 200000, 202000, false, "cast-9" }
    _G.UnitCastingInfo = function() return table.unpack(wrath) end
    clock = 199.82
    Fire("UNIT_SPELLCAST_SENT", "player", "target", "cast-9", 5176)
    clock = 200
    Fire("UNIT_SPELLCAST_START", "player", "cast-9", 5176)
    Equal(tostring(S[cb.bar.lag].shown) .. " " .. string.format("%.1f", S[cb.bar.lag].width) .. " " .. S[cb.bar.lag].points[1][1] .. " "
        .. Last(cb.bar.ms, "SetFormattedText", 2) .. " " .. tostring(S[cb.bar.ms].shown), "true 18.0 TOPRIGHT 180 true",
        "latency: a zone at the cast's end, from your press to it starting (0.18s of 2s), with its ms")
    clock = 200.5
    S[cb].scripts.OnUpdate(cb, .5)
    Equal(Last(cb.bar.time, "SetFormattedText", 1) .. " " .. string.format("%g %g", Last(cb.bar.time, "SetFormattedText", 2),
        Last(cb.bar.time, "SetFormattedText", 3)), "%.1f / %.1f 1.5 2", "the time as left / the whole cast")
    Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "cast-9", 5176)
    Equal(tostring(S[cb.bar.lag].shown) .. " " .. tostring(S[cb.bar.ms].shown), "false false", "broken off, the zone goes")
    _G.UnitCastingInfo = saved
    ns.Set("castLatency", false)
    ns.Set("castTimeFormat", "left")
end
_G.UnitChannelInfo = function() return nil end
-- Times the game keeps secret: Blizzard's own bar shows that cast.
casting = { "Wrath", "Wrath", 136006, SECRETS.number, SECRETS.number, false, "cast-4" }
Fire("UNIT_SPELLCAST_START", "player", "cast-4", 5176)
native:SetAlpha(1) -- Blizzard's own bar starting the same cast
Equal(S[cb].alpha .. " " .. S[native].alpha, "0 1", "a cast with secret times: Blizzard's bar shows it")
casting = { "Wrath", "Wrath", 136006, 105000, 106500, false, "cast-5" }
Fire("UNIT_SPELLCAST_START", "player", "cast-5", 5176)
Equal(S[cb].alpha .. " " .. S[native].alpha, "1 0", "and yours takes over again at the next")
Fire("UNIT_SPELLCAST_STOP", "player", "cast-9", 1)
clock = 105.5
S[cb].scripts.OnUpdate(cb, .5)
Equal(string.format("%g", Last(cb.bar, "SetValue", 1)), "0.5", "another spell stopping doesn't end it")
-- Choices: icon, height and colour.
ns.Set("castIcon", false)
ns.Set("castHeight", 24)
ns.Set("castColour", "blue")
C:Apply()
Equal(tostring(S[cb.icon].shown) .. " " .. S[cb].height .. " " .. At(B:Get("util")) .. " " .. Last(cb.bar, "SetStatusBarColor", 1),
    "false 24 TOP 0 -128 " .. ns.Style:BarColour("blue")[1], "no icon, taller (the rows move again), in your colour")
-- The display switched off: the bar sits where it was, between the rows.
prdOn = false
L:Stack()
Equal(At(cb) .. " " .. At(B:Get("util")), "TOP 0 -90 TOP 0 -114", "with the display off, it sits where the display was")
prdOn = true
-- Without a layout it still goes under the display.
L:TurnOff()
ns.Bars:ResetPositions()
L:Stack()
Equal(At(cb), "TOP 0 -104", "without a layout, under the display")
-- Off again, even mid-cast: no room, Blizzard's bar back.
casting[7] = "cast-6"
Fire("UNIT_SPELLCAST_START", "player", "cast-6", 5176)
rawset(native, "casting", true) -- Blizzard's own bar has the cast too
ns.Set("castBar", false)
C:Apply()
L:LineUp()
Equal(tostring(S[cb].shown) .. " " .. S[native].alpha .. " " .. At(B:Get("util")) .. " " .. tostring(S[cb].scripts.OnUpdate),
    "false 1 TOP 0 -100 nil", "off: the rows close up, Blizzard's bar is back mid-cast, and yours drops the cast")
rawset(native, "casting", nil)
-- The Cast bar page: a live preview, and the Layout page draws it.
ns.Set("castBar", true)
C:Apply()
SlashCmdList.FECM("")
w = FECMFrame
w:Select("cast")
local cp = w.pages.cast
Equal(S[cp].shown and S[cp.status].text, "Under your Personal Resource Display. Blizzard's cast bar is hidden.", "its own page")
Equal(S[cp.sample.bar.name].text .. " " .. tostring(S[cp.sample.icon].shown) .. " " .. S[cp.sample].height, "Hearthstone false 24",
    "the preview follows your choices")
-- Set my own width: off to begin with, its slider only while it's on.
Equal(tostring(ns.Get("castOwnWidth")) .. " " .. tostring(S[cp.barWidth].shown), "false false", "own width starts off, no slider")
cp.ownWidth:Click()
Equal(tostring(ns.Get("castOwnWidth")) .. " " .. tostring(S[cp.barWidth].shown), "true true", "ticked: its slider shows")
cp.ownWidth:Click()
Equal(tostring(ns.Get("castOwnWidth")) .. " " .. tostring(S[cp.barWidth].shown), "false false", "unticked: gone again")
S[cp.sample].scripts.OnUpdate(cp.sample, 1)
Equal(string.format("%g", Last(cp.sample.bar, "SetValue", 1)), "1", "and fills as you watch")
cp.swatches[3]:Click()
Equal(S[cp.chosen].text, "Blizzard's gold", "clicking your colour again goes back to Blizzard's")
cp.icon:Click()
Equal(tostring(ns.Get("castIcon")) .. " " .. tostring(S[cp.sample.icon].shown), "true true", "the icon comes back, in the preview too")
-- The tick sound's picker: None to start; an arrow steps to the next sound
-- and plays it; its note fits the footer's two lines (about 6.5 units a
-- letter in the small font).
do
    local played, savedPlay, savedPulse = {}, _G.PlaySound, ns.Pulse
    _G.PlaySound = function(kit) played[#played + 1] = kit end
    ns.Pulse = savedPulse or { SOUNDS = { chime = 316447, anvil = 316528 } }
    local sound = cp.tickSound
    Equal(S[sound.name].text, "None", "the tick sound starts at None")
    sound.next:Click()
    Equal(ns.Get("castTickSound") .. " " .. S[sound.name].text .. " " .. table.concat(played, ","), "chime Chime 316447",
        "an arrow steps to the next sound and plays it")
    Hover(sound.next, "OnEnter")
    Equal(tostring(#S[w.note].text * 6.5 <= 2 * S[w.note].width) .. " " .. tostring(S[w.note].text:find("(experimental)", 1, true) ~= nil),
        "true false", "its note fits the footer's two lines (seen in game 2026-10-21: no longer experimental)")
    Hover(sound.next, "OnLeave")
    sound.back:Click()
    sound.back:Click()
    Equal(ns.Get("castTickSound"), "wolfHowl", "back from None goes round to the very last sound (the arrows step through every sound)")
    sound.next:Click()
    Equal(ns.Get("castTickSound"), "none", "and on again to None, off")
    _G.PlaySound, ns.Pulse = savedPlay, savedPulse
end
w:Select("layout")
Equal(S[w.pages.layout.castStrip].shown, true, "the Layout page draws it under the display")
Equal(w.pages.layout.drawError, nil, "the Layout page drew without errors")
cp.shown:Click()
Equal(tostring(ns.Get("castBar")) .. " " .. tostring(S[w.pages.layout.castStrip].shown), "false false", "switched off from its page")
Equal(#printed, 0, "no errors from the cast bar")
-- Its height is kept over a reload, within its limits.
saved = ForeverEnhancedCooldownManagerDB
Environment(true)
ns = Load(saved)
Equal(ns.Get("castHeight"), 24, "the height kept over a reload")
saved.castHeight = 99
Environment(true)
ns = Load(saved)
Equal(ns.Get("castHeight"), 18, "one out of range is ignored")

-- Text size: 100% is what the height gives, kept over a reload, within its limits.
;(function()
    Equal(ns.Get("castTextSize"), 100, "Text size starts at the usual size")
    ns.Set("castBar", true)
    ns.CastBar:Apply()
    local frame = ns.CastBar.row
    local function Fonts()
        ns.CastBar:Look(frame, false)
        return Last(frame.bar.name, "SetFontObject") .. " " .. Last(frame.bar.ms, "SetFontObject")
    end
    ns.Set("castHeight", 20)
    Equal(Fonts(), "FECMFont11 FECMFont8", "100%: what the height gives, as before")
    ns.Set("castTextSize", 160)
    Equal(Fonts(), "FECMFont18 FECMFont13", "160%: bigger, the name and time and the ms")
    ns.Set("castTextSize", 60)
    Equal(Fonts(), "FECMFont8 FECMFont8", "60%: smaller, never under 8")
    ns.Set("castHeight", 18)
    ns.Set("castTextSize", 130)
    local kept = ForeverEnhancedCooldownManagerDB
    Environment(true)
    ns = Load(kept)
    Equal(ns.Get("castTextSize"), 130, "kept over a reload")
    kept.castTextSize = 400
    Environment(true)
    ns = Load(kept)
    Equal(ns.Get("castTextSize"), 100, "one out of range is ignored")
end)()

-- The swing timer in the cast bar's spot ---------------------------------------------------------

-- In a function of its own: the main chunk is near Lua's limit of 200 locals.
;(function()
    Environment()
    Display()
    _G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
    local native = PlayerCastingBarFrame
    -- Forever's own swing timers: the addon never touches them.
    local forever = {}
    for _, name in ipairs({ "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame" }) do
        _G[name] = New("Frame")
        forever[#forever + 1] = _G[name]
    end
    -- A sword in the main hand and a bow in the ranged slot.
    local weapons = { [16] = 135274, [18] = 135490 }
    _G.GetInventoryItemTexture = function(unit, slot) assert(unit == "player"); return weapons[slot] end
    local class = "DRUID"
    _G.UnitClass = function() return class:sub(1, 1) .. class:sub(2):lower(), class end
    ns = Load({ useBars = true, prdSkin = false })
    local B, L, C = ns.Bars, ns.Layout, ns.CastBar
    local sw = C.row
    B:Assign("Moonfire", "cd")
    B:Assign("Attack", "util")
    L:Apply("pyramid")
    local function Gone() return S[sw].alpha .. " " .. tostring(S[sw].scripts.OnUpdate) end
    local function Time() return Last(sw.bar.time, "SetFormattedText", 2) end
    Equal(tostring(ns.Get("swingTimer")) .. " " .. ns.Get("swingColour") .. " " .. tostring(C:Room()) .. " " .. tostring(S[sw].shown),
        "false default nil false", "off by default: no room, nothing shown")
    class = "HUNTER"
    clock = 200
    Fire("PLAYER_SWING", 2.5, 2)
    Equal(Gone(), "0 nil", "off, a swing does nothing")
    ns.Set("swingTimer", true)
    C:Apply()
    Equal(At(sw) .. string.format(" %g ", S[sw].width) .. At(B:Get("util")) .. " " .. Gone(), "TOP 0 -104 200 TOP 0 -122 0 nil",
        "on: the cast bar's spot under the display, Utility under it, and nothing ticking until you swing")
    native:SetAlpha(.5)
    Equal(tostring(C:Room()) .. " " .. S[native].alpha, "18 0.5", "its room kept, and Blizzard's cast bar left alone")
    native:SetAlpha(1)
    -- Auto Shot: the bow's icon, filling from empty, in silver.
    Fire("PLAYER_SWING", 2.5, 2)
    Equal(S[sw].alpha .. " " .. S[sw.bar.name].text .. " " .. S[sw.icon].texture .. " " .. Last(sw.bar, "SetMinMaxValues", 2),
        "1 Auto Shot 135490 2.5", "Auto Shot for a hunter: the ranged weapon's icon, as long as the swing")
    Equal(string.format("%g %g %g", Last(sw.bar, "SetStatusBarColor", 1), Last(sw.bar, "SetStatusBarColor", 3), Last(sw.bar, "SetValue", 1)),
        "0.66 0.72 0", "in silver, starting empty")
    clock = 201
    S[sw].scripts.OnUpdate(sw, 1)
    Equal(string.format("%g %g", Last(sw.bar, "SetValue", 1), Time()), "1 1.5", "filling, with the seconds left")
    -- The off hand, and swings the game keeps secret, are skipped.
    Fire("PLAYER_SWING", 1.8, 1)
    Fire("PLAYER_SWING", SECRETS.number, 2)
    Fire("PLAYER_SWING", 1.2, SECRETS.number)
    Fire("PLAYER_SWING", SECRETS.number, SECRETS.number)
    -- Secret numbers too: the game says so, whatever they'd read as.
    local plain = issecretvalue
    _G.issecretvalue = function(v) return v == 1.7 or plain(v) end
    Fire("PLAYER_SWING", 1.7, 2)
    _G.issecretvalue = function(v) return v == 2 or plain(v) end
    Fire("PLAYER_SWING", 1.9, 2)
    _G.issecretvalue = plain
    for _, odd in ipairs({ 0, -1, 0 / 0, math.huge, "2" }) do Fire("PLAYER_SWING", odd, 0) end
    Fire("PLAYER_SWING", nil, 0)
    Fire("PLAYER_SWING", 2, nil)
    clock = 201.5
    S[sw].scripts.OnUpdate(sw, .5)
    Equal(string.format("%s %g %g", S[sw.bar.name].text, Last(sw.bar, "SetMinMaxValues", 2), Last(sw.bar, "SetValue", 1)),
        "Auto Shot 2.5 1.5", "the off hand, secret swings and odd times are skipped, never guessed at")
    -- Shot after shot: held full as each runs out, so the bar never blinks.
    local lowest = 1
    rawset(sw, "SetAlpha", function(self, alpha)
        lowest = math.min(lowest, alpha)
        S[self].alpha = alpha
    end)
    clock = 202.6 -- ran out at 202.5
    S[sw].scripts.OnUpdate(sw, 1.1)
    Equal(string.format("%g %g %g", Last(sw.bar, "SetValue", 1), Time(), S[sw].alpha), "2.5 0 1", "run out: full, and held")
    clock = 202.8
    S[sw].scripts.OnUpdate(sw, .2)
    Fire("PLAYER_SWING", 2.5, 2)
    Equal(string.format("%g %g", lowest, Last(sw.bar, "SetValue", 1)), "1 0", "the next shot starts it again, with no blink between")
    rawset(sw, "SetAlpha", nil)
    clock = 205.8 -- ran out at 205.3
    S[sw].scripts.OnUpdate(sw, 3)
    Equal(string.format("%.2f", S[sw].alpha), "0.67", "no next shot: it fades like a finished cast")
    clock = 206.1
    S[sw].scripts.OnUpdate(sw, .3)
    Equal(Gone(), "0 nil", "and it's gone, with nothing left ticking")
    -- The main hand, and other classes' ranged swings.
    Fire("PLAYER_SWING", 3.2, 0)
    Equal(S[sw.bar.name].text .. " " .. S[sw.icon].texture .. " " .. Last(sw.bar, "SetMinMaxValues", 2) .. " " .. S[sw].alpha,
        "Main hand 135274 3.2 1", "a melee swing: Main hand, with the main hand weapon's icon")
    class = "DRUID"
    Fire("PLAYER_SWING", 2, 2)
    Equal(S[sw.bar.name].text, "Ranged", "a ranged swing for any other class")
    weapons[16], weapons[18] = nil, SECRETS.number
    Fire("PLAYER_SWING", 3.2, 0)
    local sword = S[sw.icon].texture
    Fire("PLAYER_SWING", 2, 2)
    Equal(sword .. " " .. S[sw.icon].texture, "Interface\\Icons\\INV_Sword_04 Interface\\Icons\\INV_Weapon_Bow_05",
        "no weapon icon to hand, or a secret one: a sword or a bow")
    weapons[16], weapons[18] = 135274, 135490
    class = "HUNTER"
    -- The height and parts are the cast bar's.
    ns.Set("castHeight", 24)
    ns.Set("castIcon", false)
    C:Apply()
    Equal(S[sw].height .. " " .. tostring(S[sw.icon].shown) .. " " .. At(B:Get("util")) .. " " .. Last(sw.bar, "SetStatusBarColor", 1),
        "24 false TOP 0 -128 0.66", "the swing timer follows the height and parts, and keeps its colour")
    ns.Set("castHeight", 18)
    ns.Set("castIcon", true)
    C:Apply()
    -- A new weapon or a loading screen clears it.
    Fire("WEAPON_SLOT_CHANGED")
    Equal(Gone(), "0 nil", "a weapon change clears it")
    Fire("PLAYER_SWING", 2.5, 2)
    Fire("PLAYER_ENTERING_WORLD")
    Equal(Gone(), "0 nil", "and so does a loading screen")
    -- The cast bar off: casts stay on Blizzard's bar, and the swing keeps the spot.
    clock = 207
    Fire("PLAYER_SWING", 2.5, 2)
    local casting = { "Wrath", "Wrath", 136006, 207000, 208500, false, "cast-1" }
    _G.UnitCastingInfo = function() return table.unpack(casting) end
    Fire("UNIT_SPELLCAST_START", "player", "cast-1", 5176)
    Equal(S[sw.bar.name].text .. " " .. S[native].alpha, "Auto Shot 1",
        "with the cast bar off, casts are left to Blizzard's bar and the swing timer keeps the spot")
    -- Both on: one spot, and a cast takes it while it lasts.
    ns.Set("castBar", true)
    C:Apply()
    Equal(tostring(C:Room()) .. " " .. At(B:Get("util")) .. " " .. S[native].alpha .. " " .. S[sw.bar.name].text,
        "18 TOP 0 -122 0 Auto Shot", "both on: one spot, Blizzard's cast bar hidden, the swing still showing")
    clock = 210
    Fire("PLAYER_SWING", 3, 0)
    casting = { "Wrath", "Wrath", 136006, 210500, 212000, false, "cast-2" }
    clock = 210.5
    Fire("UNIT_SPELLCAST_START", "player", "cast-2", 5176)
    Equal(S[sw.bar.name].text .. " " .. Last(sw.bar, "SetStatusBarColor", 1), "Wrath 1", "a cast takes the spot, in gold")
    clock = 211
    Fire("PLAYER_SWING", 3, 0)
    S[sw].scripts.OnUpdate(sw, .5)
    Equal(S[sw.bar.name].text .. " " .. string.format("%g", Last(sw.bar, "SetValue", 1)), "Wrath 0.5", "a swing meanwhile waits its turn")
    clock = 212
    Fire("UNIT_SPELLCAST_STOP", "player", "cast-2", 5176)
    clock = 212.5
    S[sw].scripts.OnUpdate(sw, .5)
    Equal(S[sw.bar.name].text .. string.format(" %.2f", S[sw].alpha), "Wrath 0.67", "the finished cast holds and fades as before")
    clock = 212.8
    S[sw].scripts.OnUpdate(sw, .3)
    Equal(string.format("%s %g %g %.1f", S[sw.bar.name].text, S[sw].alpha, Last(sw.bar, "SetStatusBarColor", 1), Last(sw.bar, "SetValue", 1)),
        "Main hand 1 0.66 1.8", "then the swing timer comes back, in its own colour, where it's got to")
    -- A swing that runs out during a cast doesn't come back just to fade.
    clock = 215
    Fire("PLAYER_SWING", 2.5, 0) -- runs out at 217.5, just before the cast has faded
    casting = { "Wrath", "Wrath", 136006, 215000, 218000, false, "cast-3" }
    Fire("UNIT_SPELLCAST_START", "player", "cast-3", 5176)
    clock = 217
    S[sw].scripts.OnUpdate(sw, 2)
    Fire("UNIT_SPELLCAST_STOP", "player", "cast-3", 5176)
    clock = 217.8
    S[sw].scripts.OnUpdate(sw, .8)
    Equal(Gone(), "0 nil", "a swing that ran out during the cast stays gone")
    -- Broken off: red, then the swing timer again.
    clock = 220
    Fire("PLAYER_SWING", 3, 0)
    casting = { "Wrath", "Wrath", 136006, 220000, 222000, false, "cast-4" }
    Fire("UNIT_SPELLCAST_START", "player", "cast-4", 5176)
    Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "cast-4", 5176)
    Equal(S[sw.bar.name].text .. " " .. Last(sw.bar, "SetStatusBarColor", 1), "Interrupted 0.85", "an interrupted cast shows red as before")
    clock = 220.8
    S[sw].scripts.OnUpdate(sw, .8)
    Equal(S[sw.bar.name].text .. " " .. S[sw].alpha, "Main hand 1", "and the swing timer comes back after")
    -- Auto-attack switched off (the target died): the swing stops where it is
    -- and fades instead of filling on. Auto Shot stopping leaves a melee swing
    -- alone, and the other way round.
    clock = 225
    Fire("PLAYER_SWING", 3, 0)
    clock = 226
    S[sw].scripts.OnUpdate(sw, 1)
    Fire("STOP_AUTOREPEAT_SPELL")
    clock = 226.5
    S[sw].scripts.OnUpdate(sw, .5)
    Equal(string.format("%s %g %g", S[sw.bar.name].text, Last(sw.bar, "SetValue", 1), S[sw].alpha), "Main hand 1.5 1",
        "Auto Shot stopping leaves a melee swing filling")
    Fire("PLAYER_LEAVE_COMBAT")
    clock = 227
    S[sw].scripts.OnUpdate(sw, .5)
    Equal(string.format("%g [%s] %.2f", Last(sw.bar, "SetValue", 1), S[sw.bar.time].text, S[sw].alpha), "1.5 [] 0.67",
        "the mob died: it stops where it was, its time cleared, and fades")
    clock = 227.3
    S[sw].scripts.OnUpdate(sw, .3)
    Equal(Gone(), "0 nil", "then it's gone, not filling on")
    clock = 230
    Fire("PLAYER_SWING", 2.5, 2)
    Fire("PLAYER_LEAVE_COMBAT")
    clock = 230.2
    S[sw].scripts.OnUpdate(sw, .2)
    Equal(string.format("%s %.1f %g", S[sw.bar.name].text, Last(sw.bar, "SetValue", 1), S[sw].alpha), "Auto Shot 0.2 1",
        "melee stopping leaves Auto Shot filling")
    Fire("STOP_AUTOREPEAT_SPELL")
    clock = 231
    S[sw].scripts.OnUpdate(sw, .8)
    Equal(Gone(), "0 nil", "Auto Shot switched off: that swing stops and goes too")
    -- Stopped during a cast: it doesn't come back after the cast.
    clock = 232
    Fire("PLAYER_SWING", 3, 0)
    casting = { "Wrath", "Wrath", 136006, 232000, 233000, false, "cast-5" }
    Fire("UNIT_SPELLCAST_START", "player", "cast-5", 5176)
    Fire("PLAYER_LEAVE_COMBAT")
    clock = 233
    Fire("UNIT_SPELLCAST_STOP", "player", "cast-5", 5176)
    clock = 233.8
    S[sw].scripts.OnUpdate(sw, .8)
    Equal(Gone(), "0 nil", "a swing stopped during a cast stays gone after it")
    -- The Layout page draws the spot while either is on.
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("layout")
    local strip = w.pages.layout.castStrip
    Equal(tostring(S[strip].shown) .. " " .. Last(strip, "SetColorTexture", 1), "true 1", "the Layout page draws the spot, in the cast bar's colour")
    w:Select("cast")
    local cp = w.pages.cast
    Equal(S[cp.status].text, "Cast bar and swing timer under your resource display. Blizzard's cast bar is hidden.", "the page says both are on")
    cp.shown:Click()
    native:SetAlpha(1) -- Blizzard's own bar starting a cast
    w:Select("layout")
    Equal(tostring(S[strip].shown) .. " " .. Last(strip, "SetColorTexture", 1) .. " " .. tostring(C:Room()) .. " " .. S[native].alpha,
        "true 0.66 18 1", "only the swing timer: the spot in its silver, and Blizzard's cast bar back")
    w:Select("cast")
    cp.swing:Click()
    w:Select("layout")
    Equal(tostring(S[strip].shown) .. " " .. tostring(C:Room()) .. " " .. At(B:Get("util")) .. " " .. tostring(S[sw].shown) .. " " .. Gone(),
        "false nil TOP 0 -100 false 0 nil", "both off from the page: no spot, the rows close up, nothing ticking")
    -- The Cast bar page: a tick, a colour and a preview for the swing timer.
    w:Select("cast")
    Equal(S[cp.swing.text].text .. "|" .. S[cp.icon.text].text .. "|" .. S[cp.name.text].text .. "|" .. S[cp.timer.text].text,
        "Swing timer in this spot|Icon|Name|Time left", "the ticks read right for both")
    Equal(tostring(cp.swing:GetChecked()) .. " " .. S[cp.sample].alpha .. " " .. S[cp.swingSample].alpha, "false 0.35 0.35",
        "both off: both preview bars dimmed")
    Equal(S[cp.swingSample.bar.name].text .. " " .. S[cp.swingSample.icon].texture, "Auto Shot Interface\\Icons\\INV_Weapon_Bow_05",
        "a hunter's preview swings Auto Shot, with a bow")
    cp.swing:Click()
    Equal(tostring(ns.Get("swingTimer")) .. " " .. S[cp.swingSample].alpha .. " " .. S[cp.sample].alpha .. " " .. S[cp.status].text,
        "true 1 0.35 Swing timer under your resource display. Casts show on Blizzard's cast bar.", "ticked: its preview lights up")
    Equal(tostring(C:Room()) .. " " .. tostring(S[sw].shown), "18 true", "and the spot is back")
    S[cp.swing].scripts.OnEnter(cp.swing)
    local note = S[w.note].text
    Equal(note:find("Main hand and ranged swings: Auto Shot for hunters, Ranged for other classes.", 1, true) ~= nil
        and note:find("A cast takes the spot", 1, true) ~= nil and note:find("EraUI", 1, true) ~= nil, true,
        "its note: main hand and ranged, as shown above, casts first, and the other swing timers")
    S[cp.swing].scripts.OnLeave(cp.swing)
    -- The Name tick names all three a swing can be called.
    S[cp.name].scripts.OnEnter(cp.name)
    note = S[w.note].text
    Equal(note:find("Main hand, Auto Shot or Ranged for the swing timer", 1, true) ~= nil, true, "the Name tick's note lists Ranged too")
    S[cp.name].scripts.OnLeave(cp.name)
    -- What's new for 1.0.0 says what it does: the main hand for everyone, hunters
    -- too, and ranged swings, called Auto Shot for hunters.
    local bullet, first
    for _, entry in ipairs(ns.NOTES) do
        if entry.version == "1.0.0" then first = entry end
    end
    for _, section in ipairs(first.sections) do
        for _, item in ipairs(section[2]) do
            if item:find("^Swing timer") then bullet = item end
        end
    end
    Equal(bullet:find("your main hand and ranged swings (Auto Shot for hunters)", 1, true) ~= nil
        and bullet:find("everyone else", 1, true) == nil, true, "What's new: main hand and ranged, not Auto Shot only for hunters")
    cp.swingSwatches[3]:Click()
    Equal(ns.Get("swingColour") .. " " .. S[cp.swingChosen].text .. " " .. Last(cp.swingSample.bar, "SetStatusBarColor", 1) .. " " .. ns.Get("castColour"),
        "blue Blue " .. ns.Style:BarColour("blue")[1] .. " default", "a colour of its own, in the preview, leaving the cast bar's")
    Fire("PLAYER_SWING", 2.5, 2)
    Equal(Last(sw.bar, "SetStatusBarColor", 1), ns.Style:BarColour("blue")[1], "and on the real one")
    cp.swingSwatches[3]:Click()
    Equal(ns.Get("swingColour") .. " " .. S[cp.swingChosen].text, "default Silver", "clicking it again goes back to silver")
    S[cp.swingSample].scripts.OnUpdate(cp.swingSample, 1)
    Equal(string.format("%g %.1f", Last(cp.swingSample.bar, "SetValue", 1), Last(cp.swingSample.bar.time, "SetFormattedText", 2)), "1 1.8",
        "the preview swings as you watch")
    S[cp.swingSample].scripts.OnUpdate(cp.swingSample, 2)
    Equal(string.format("%.1f", Last(cp.swingSample.bar, "SetValue", 1)), "0.2", "over and over")
    class = "DRUID"
    w:Refresh()
    Equal(S[cp.swingSample.bar.name].text .. " " .. S[cp.swingSample.icon].texture, "Main hand Interface\\Icons\\INV_Sword_04",
        "anyone else's preview swings the main hand, with a sword")
    class = "HUNTER"
    -- Everything fits the page, top to bottom, none overlapping.
    local tray = S[cp.options].points[1][2]
    local top = -S[tray].points[1][3] + S[tray].height - S[cp.options].points[1][5]
    local rows = { cp.shown, cp.swing, cp.colour, cp.swingColour, cp.height, cp.icon, cp.name, cp.timer }
    local bottom, clear = 0, true
    for _, row in ipairs(rows) do
        local y = -S[row].points[1][3]
        if y < bottom + 4 then clear = false end
        bottom = y + S[row].height
    end
    local aboutTop = -S[cp.about].points[1][3]
    local last = aboutTop + cp.about:GetStringHeight()
    Equal(tostring(clear and aboutTop >= bottom + 4) .. " " .. tostring(top + last <= 489), "true true", "the page's rows don't overlap and fit the window")
    Equal(S[tray].height / 2 >= 3 + ns.CAST_HEIGHT[2] + 5 and S[cp.sample].points[1][1] .. " " .. S[cp.swingSample].points[1][1],
        "BOTTOMLEFT TOPLEFT", "both preview bars fit the tray at the tallest height, one above the middle and one below")
    -- Forever's own swing timers are never touched.
    local untouched = true
    for _, frame in ipairs(forever) do
        if next(S[frame].last) ~= nil or S[frame].alpha ~= 1 or not S[frame].shown then untouched = false end
    end
    Equal(untouched, true, "Forever's own swing timers untouched")
    Equal(#printed, 0, "no errors from the swing timer")
    -- Kept over a reload; anything else is ignored.
    ns.Set("swingColour", "purple")
    local kept = ForeverEnhancedCooldownManagerDB
    Environment(true)
    ns = Load(kept)
    Equal(tostring(ns.Get("swingTimer")) .. " " .. ns.Get("swingColour"), "true purple", "kept over a reload")
    kept.swingTimer, kept.swingColour = "yes", "pink"
    Environment(true)
    ns = Load(kept)
    Equal(tostring(ns.Get("swingTimer")) .. " " .. ns.Get("swingColour") .. " " .. tostring(ns.Valid("swingColour", "class"))
        .. " " .. tostring(ns.Valid("swingColour", "default")) .. " " .. tostring(ns.Valid("swingColour", 3)),
        "false default true true false", "anything else is ignored: off, and silver")
    Environment()
    ns = Load(nil)
    Equal(tostring(ns.Get("swingTimer")) .. " " .. tostring(S[ns.CastBar.row].shown), "false false", "a new install: off")
    for _, name in ipairs({ "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame", "PlayerCastingBarFrame" }) do
        _G[name] = nil
    end
end)()

-- Always show: the swing timer stays up, empty, between swings ----------------------------------

;(function()
    Environment()
    Display()
    _G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
    local weapons = { [16] = 135274, [18] = 135490 }
    _G.GetInventoryItemTexture = function(_, slot) return weapons[slot] end
    _G.UnitClass = function() return "Warrior", "WARRIOR" end
    ns = Load({ useBars = true, prdSkin = false, swingTimer = true })
    local C = ns.CastBar
    local sw = C.row
    Equal(tostring(ns.Get("swingAlways")) .. " " .. S[sw].alpha .. " " .. tostring(S[sw].scripts.OnUpdate), "false 0 nil",
        "off by default: nothing shows before a swing")
    ns.Set("swingAlways", true)
    C:Apply()
    Equal(string.format("%g %s %g %s %s", S[sw].alpha, S[sw.bar.name].text, Last(sw.bar, "SetValue", 1), S[sw.bar.time].text,
        tostring(S[sw].scripts.OnUpdate)), "1 Main hand 0  nil", "on: up straight away, empty, in silver, nothing ticking")
    Equal(S[sw.icon].texture .. " " .. string.format("%g", Last(sw.bar, "SetStatusBarColor", 1)), "135274 0.66", "with the main hand weapon")
    clock = 300
    Fire("PLAYER_SWING", 2, 0)
    clock = 301
    S[sw].scripts.OnUpdate(sw, 1)
    Equal(string.format("%g %g", Last(sw.bar, "SetValue", 1), S[sw].alpha), "1 1", "a swing fills it as before")
    clock = 302.2 -- ran out at 302
    S[sw].scripts.OnUpdate(sw, 1.2)
    Equal(string.format("%g %g", Last(sw.bar, "SetValue", 1), S[sw].alpha), "2 1", "run out: held full")
    local lowest = 1
    rawset(sw, "SetAlpha", function(self, alpha)
        lowest = math.min(lowest, alpha)
        S[self].alpha = alpha
    end)
    clock = 302.5
    S[sw].scripts.OnUpdate(sw, .3)
    rawset(sw, "SetAlpha", nil)
    Equal(string.format("%g %g %g %s", lowest, S[sw].alpha, Last(sw.bar, "SetValue", 1), tostring(S[sw].scripts.OnUpdate)), "1 1 0 nil",
        "no next swing: it empties without fading, and stops ticking")
    -- Auto-attack switched off, and a loading screen: still up, empty.
    Fire("PLAYER_SWING", 2, 0)
    Fire("PLAYER_LEAVE_COMBAT")
    clock = 303
    S[sw].scripts.OnUpdate(sw, .5)
    Equal(string.format("%g %g", S[sw].alpha, Last(sw.bar, "SetValue", 1)), "1 0", "auto-attack off: it empties and stays")
    Fire("PLAYER_ENTERING_WORLD")
    Equal(string.format("%g %s", S[sw].alpha, S[sw.bar.name].text), "1 Main hand", "a loading screen: still up")
    -- The last hand that swung.
    Fire("PLAYER_SWING", 2, 2)
    clock = 306
    S[sw].scripts.OnUpdate(sw, 3)
    Equal(S[sw.bar.name].text .. " " .. S[sw.icon].texture .. " " .. S[sw].alpha, "Ranged 135490 1", "a ranged swing last: its weapon")
    -- Switched off again: gone, as before.
    ns.Set("swingAlways", false)
    C:Apply()
    Equal(S[sw].alpha .. " " .. tostring(S[sw].scripts.OnUpdate), "0 nil", "switched off: gone between swings again")
    -- On, but with the swing timer off: nothing.
    ns.Set("swingAlways", true)
    ns.Set("swingTimer", false)
    C:Apply()
    Equal(tostring(S[sw].shown) .. " " .. S[sw].alpha, "false 0", "with the swing timer off it does nothing")
    _G.PlayerCastingBarFrame = nil
end)()

-- Melee and Auto Shot together (a player's idea, 9 Dec 2026: melee weaving) ----------------------
-- Off by default: one swing at a time on the cast bar, as before. Ticked: a
-- bar of its own in place of the swing timer, under the cast bar (the rows
-- making room), split in two: Auto Shot on the top half with its last half
-- second red, melee on the bottom, each filling to its own next swing; one
-- stopping empties only its half; a cast shows on the cast bar while the
-- weaving bar carries on; unticked, swings back on the cast bar.

;(function()
    Environment()
    Display()
    _G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
    _G.UnitClass = function() return "Hunter", "HUNTER" end
    ns = Load({ useBars = true, prdSkin = false, swingTimer = true, castBar = true })
    local C = ns.CastBar
    local sw, wv = C.row, C.weave
    local height = ns.Get("castHeight")
    clock = 400
    Fire("PLAYER_SWING", 3, 2)
    local off = tostring(ns.Get("swingBoth")) .. " " .. tostring(C.pair) .. " " .. S[sw.bar.name].text .. " "
        .. tostring(S[wv].shown) .. " " .. tostring(C:Room() == height)
    ns.Set("swingBoth", true)
    C:Apply()
    local p = C.pair
    S[p].width = 200
    Fire("PLAYER_SWING", 2, 0) -- a Raptor Strike: melee in 2
    clock = 401.5
    S[wv].scripts.OnUpdate(wv, 1.5)
    local function Halves()
        return string.format("%.1f/%g %.1f/%g", Last(p.ranged, "SetValue", 1), Last(p.ranged, "SetMinMaxValues", 2),
            Last(p.melee, "SetValue", 1), Last(p.melee, "SetMinMaxValues", 2))
    end
    local under = S[wv].points[1]
    local split = tostring(S[p].shown) .. " " .. Halves() .. " " .. S[wv].alpha .. " " .. S[sw].alpha .. " "
        .. string.format("%.2f %s", S[p.windup].width, tostring(S[p.windup].shown)) .. " " .. tostring(C:Room() == 2 * height + 4)
        .. " " .. under[1] .. " " .. tostring(under[2] == sw) .. " " .. under[3]
    -- Auto Shot stops (moved too far, or Auto Shot off): its half empties, melee carries on.
    Fire("STOP_AUTOREPEAT_SPELL")
    clock = 401.6
    S[wv].scripts.OnUpdate(wv, .1)
    local stopped = Halves()
    -- A cast shows on the cast bar; the weaving bar carries on.
    Fire("PLAYER_SWING", 3, 2)
    _G.UnitCastingInfo = function() return "Aimed Shot", "Aimed Shot", 135130, 401600, 404600, false, 77, false, 19434 end
    Fire("UNIT_SPELLCAST_START", "player", 77, 19434)
    local casting = tostring(S[p].shown) .. " " .. S[sw.bar.name].text .. " " .. S[sw].alpha .. " " .. S[wv].alpha
    _G.UnitCastingInfo = function() end
    Fire("UNIT_SPELLCAST_STOP", "player", 77, 19434)
    clock = 402.5
    S[wv].scripts.OnUpdate(wv, .9)
    S[sw].scripts.OnUpdate(sw, .9)
    local back = tostring(S[p].shown) .. " " .. Halves() .. " " .. S[sw].alpha
    -- Nothing swinging any more: held a moment, then gone.
    clock = 406
    S[wv].scripts.OnUpdate(wv, 3.5)
    local gone = tostring(S[p].shown) .. " " .. S[wv].alpha .. " " .. tostring(S[wv].scripts.OnUpdate)
    -- Unticked: the weaving bar gone, swings on the cast bar again.
    ns.Set("swingBoth", false)
    C:Apply()
    Fire("PLAYER_SWING", 3, 2)
    clock = 407
    S[sw].scripts.OnUpdate(sw, 1)
    local single = tostring(S[wv].shown) .. " " .. S[sw.bar.name].text .. " " .. Last(sw.bar, "SetValue", 1) .. " "
        .. tostring(C:Room() == height)
    Equal(table.concat({ off, split, stopped, casting, back, gone, single }, " | "), "false nil Auto Shot false true | true 1.5/3"
        .. " 1.5/2 1 0 33.33 true true TOPLEFT true BOTTOMLEFT | 0.0/1 1.6/2 | true Aimed Shot 1 1 | true 0.9/3 0.0/1 0 | false 0"
        .. " nil | false Auto Shot 1 true", "off: one bar, nothing made, room for one; ticked: its own bar under the cast bar,"
        .. " room for both, Auto Shot 1.5 of 3 on top, melee 1.5 of 2 below, the wind-up half a second of 3 at the end (33 of"
        .. " 200), the cast bar empty; Auto Shot stopped: its half empty, melee on; a cast on the cast bar, the weaving bar"
        .. " still up; nothing swinging: gone; unticked: swings on the cast bar again")
    _G.PlayerCastingBarFrame, _G.UnitCastingInfo = nil, nil
end)()

-- The cast bar exactly as wide as the display ------------------------------------------------------

;(function()
    -- How big one of a region's own units is on screen: its own size, or what it sits in.
    local function Scale(region)
        while region do
            local own = rawget(region, "GetEffectiveScale")
            if own then return own(region) end
            region = S[region] and S[region].parent
        end
        return 1
    end
    -- Where a region's left and right edges end up across the screen, from its
    -- anchors and width as the game lays them out; Blizzard's bars from their rects.
    local function Across(region)
        if region == UIParent then return S[UIParent].cx, S[UIParent].cx end
        local s = S[region]
        if s.rect and #s.points == 0 then
            local scale = Scale(region)
            return s.rect[1] * scale, (s.rect[1] + s.rect[3]) * scale
        end
        local left, right, middle
        for _, p in ipairs(s.points) do
            local point, relative, relativePoint, x = p[1], p[2], p[3], p[4]
            if type(relative) ~= "table" then relative, relativePoint, x = s.parent, point, relative end
            local l, r = Across(relative)
            local at = relativePoint:find("LEFT") and l or relativePoint:find("RIGHT") and r or (l + r) / 2
            at = at + (x or 0) * Scale(region)
            if point:find("LEFT") then left = at elseif point:find("RIGHT") then right = at else middle = at end
        end
        local width = s.width * Scale(region)
        if middle then left, right = middle - width / 2, middle + width / 2 end
        return left or right - width, right or left + width
    end
    -- The whole cast bar you see: its edge, and its icon's while that shows.
    local function Seen(cb)
        local left, right = Across(cb.bar.edge)
        if S[cb.iconEdge].shown then left = math.min(left, (Across(cb.iconEdge))) end
        return string.format("%.2f %.2f", left, right)
    end
    -- The display you see: the restyle's edge round its power bar (its top
    -- left out past the bar's; Thick edges' strips sit inside the bar).
    local function Restyled()
        local edge
        for _, obj in ipairs(objects) do
            local p = S[obj].parent == prd.PowerBar and S[obj].kind == "Texture" and S[obj].points[1]
            if p and p[1] == "TOPLEFT" and p[3] == "TOPLEFT" and p[4] < 0 then edge = obj end
        end
        return edge and string.format("%.2f %.2f", Across(edge))
    end

    Environment()
    Display()
    prdOn = true
    _G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
    ns = Load({ useBars = true, castBar = true, castIcon = true })
    local B, L, C = ns.Bars, ns.Layout, ns.CastBar
    local cb = C.row
    B:Assign("Moonfire", "cd")
    B:Assign("Attack", "util")
    L:Apply("pyramid")
    -- The display's bars run from 400 to 600; the restyle's 1px edge goes round them.
    Equal(Restyled() .. string.format(" %g %g", L:Display().width, L:Display().edge), "399.00 601.00 202 1",
        "the restyled display: its bars and 1px edges")
    Equal(Seen(cb) .. " " .. string.format("%.2f %.2f", Across(cb.icon)), "399.00 601.00 400.00 418.00",
        "the cast bar, icon to bar end, edge to edge with the display, the icon on its bars' line")
    ns.Set("castIcon", false)
    C:Apply()
    Equal(Seen(cb) .. " " .. string.format("%.2f", (Across(cb.bar))), "399.00 601.00 400.00",
        "no icon: the bar's own edge takes its place")
    ns.Set("castIcon", true)
    ns.Set("castBar", false)
    ns.Set("swingTimer", true)
    C:Apply()
    Equal(Seen(cb) .. " " .. tostring(S[cb].shown), "399.00 601.00 true", "the swing timer in the same spot, just as wide")
    -- Switched off, it sits where the display was, still no wider.
    prdOn = false
    L:Stack()
    Equal(Seen(cb) .. " " .. At(cb), "399.00 601.00 TOP 0 -90", "with the display switched off, exactly where its edges were")
    prdOn = true
    L:Stack()
    -- A display last seen before the edge was kept: the restyle's 1px.
    local seen = ns.LayoutData().display
    seen.edge = nil
    _G.PersonalResourceDisplayFrame = nil
    L:Stack()
    Equal(Seen(cb) .. " " .. tostring(seen.edge), "399.00 601.00 1", "a display remembered from before still lines up")
    _G.PersonalResourceDisplayFrame = prd
    -- Edit Mode's Size makes the display and its 1px edges bigger or smaller;
    -- the cast bar follows its edges exactly.
    for _, size in ipairs({ 1.5, .7 }) do
        for _, part in ipairs({ prd, prd.HealthBarsContainer, prd.PowerBar }) do
            rawset(part, "GetEffectiveScale", function() return size end)
        end
        L:Stack()
        Equal(Seen(cb), Restyled(), string.format("at %g%% Size, still edge to edge with the display", size * 100))
    end
    for _, part in ipairs({ prd, prd.HealthBarsContainer, prd.PowerBar }) do rawset(part, "GetEffectiveScale", nil) end
    Equal(#printed, 0, "no errors lining it up")

    -- A width of your own: the whole bar you see, centred; off, the display's again.
    ns.Set("castOwnWidth", true)
    ns.Set("castWidth", 150)
    C:Apply()
    Equal(Seen(cb), "425.00 575.00", "own width: exactly that wide, centred under the display")
    ns.Set("castWidth", 320)
    C:Apply()
    Equal(Seen(cb), "340.00 660.00", "wider than the display too")
    ns.Set("castOwnWidth", false)
    C:Apply()
    Equal(Seen(cb), "399.00 601.00", "off: as wide as the display again")

    -- Over the display instead of under it: off to begin with; on, the rows
    -- above make room and the rows below close up, and off puts it all back.
    do
        local function Y(frame) return S[frame].points[1][5] end
        local layout = ns.LayoutData()
        local up, down = B:Get(layout.above[#layout.above]), B:Get(layout.below[1])
        local shown, upY, downY = L:Display(), Y(up), Y(down)
        local under = At(cb)
        Equal(ns.Get("castAbove"), false, "above the display starts off")
        Equal(under:sub(1, 4), "TOP ", "off: hung under the display")
        SlashCmdList.FECM("")
        local w = FECMFrame
        w:Select("cast")
        local cp = w.pages.cast
        cp.above:Click()
        Equal(ns.Get("castAbove"), true, "ticked on the Cast bar page")
        Equal(At(cb), string.format("BOTTOM %g %g", shown.x, shown.y + shown.height / 2 + 4), "on: just over the display")
        Equal(Seen(cb), "399.00 601.00", "over the display, still edge to edge with it")
        Equal(Y(up) - upY, 22, "the row above goes over the bar: its height and the gap")
        Equal(Y(down) - downY, 22, "the row below closes up under the display")
        Equal(S[cp.status].text, "Swing timer above your resource display. Casts show on Blizzard's cast bar.", "the page says where it is")
        w:Select("layout")
        local strip = w.pages.layout.castStrip
        Equal(S[strip].points[1][1] .. " " .. S[strip].points[1][3], "BOTTOM TOP", "the Layout page draws it over the display")
        w:Select("cast")
        cp.above:Click()
        Equal(At(cb) .. " " .. Y(up) .. " " .. Y(down), under .. " " .. upY .. " " .. downY, "unticked: everything back where it was")
        w:Select("layout")
        Equal(S[strip].points[1][1] .. " " .. S[strip].points[1][3], "TOP BOTTOM", "and the Layout page draws it under again")
        w:Hide()
    end

    -- Dragged anywhere: off to begin with and nothing made for it; ticked, it
    -- starts where it is, the rows close up, and it stays where it's dropped,
    -- with the display gone too. Unticked, everything's back.
    do
        local function Y(frame) return S[frame].points[1][5] end
        local layout = ns.LayoutData()
        local down = B:Get(layout.below[1])
        local under, downY = At(cb), Y(down)
        Equal(tostring(ns.Get("castFree")) .. " " .. tostring(C.mover), "false nil", "dragging it starts off, with no box made")
        S[cb].cx, S[cb].cy = UIParent:GetCenter()
        S[cb].cx, S[cb].cy = S[cb].cx + 12, S[cb].cy - 90
        SlashCmdList.FECM("")
        local w = FECMFrame
        w:Select("cast")
        local cp = w.pages.cast
        cp.free:Click()
        Equal(ns.Get("castFree"), true, "ticked on the Cast bar page")
        Equal(At(cb), "CENTER 12 -90", "starts where it was, so nothing jumps")
        Equal(Y(down) - downY, 22, "the row below closes up: it takes no room now")
        Equal(S[C.mover].shown, true, "the box shows while the page is open")
        Equal(S[cp.status].text, "Swing timer where you dragged it. Casts show on Blizzard's cast bar.", "the page says where it is")
        S[C.mover].scripts.OnDragStart()
        Equal(cb.dragging, true, "the box drags the bar")
        L:Stack()
        Equal(At(cb), "CENTER 12 -90", "a layout while it's held leaves it to the mouse")
        S[cb].cx, S[cb].cy = S[cb].cx - 300, S[cb].cy + 40
        S[C.mover].scripts.OnDragStop()
        Equal(tostring(cb.dragging) .. " " .. ns.Get("castX") .. " " .. ns.Get("castY") .. " " .. At(cb), "nil -288 -50 CENTER -288 -50", "stays where it's dropped")
        prdOn = false
        L:Stack()
        Equal(At(cb), "CENTER -288 -50", "the display switched off doesn't move it")
        prdOn = true
        L:Stack()
        w:Select("layout")
        Equal(S[w.pages.layout.castStrip].shown, false, "the Layout page leaves it out of the stack")
        w:Select("cast")
        w:Hide()
        Equal(S[C.mover].shown, false, "the page closed: the box goes")
        B:SetUnlocked(true)
        Equal(S[C.mover].shown, true, "unlocking the bars brings it back")
        B:SetUnlocked(false)
        Equal(S[C.mover].shown, false, "locking them takes it away")
        C:SetFree(false)
        C:Apply()
        Equal(At(cb) .. " " .. Y(down), under .. " " .. downY, "unticked: back under the display, the rows too")
    end
    -- At Blizzard's spot: off to begin with; on, it's where Blizzard's bar is
    -- (only read), at its scale too, follows Edit Mode from the next cast, and
    -- the rows close up. Dragging and this are one or the other.
    do
        local function Y(frame) return S[frame].points[1][5] end
        local down = B:Get(ns.LayoutData().below[1])
        local under, downY = At(cb), Y(down)
        local native = PlayerCastingBarFrame
        local cx, cy = UIParent:GetCenter()
        S[native].cx, S[native].cy = cx - 100, cy - 200
        local nativePoints = #(S[native].points or {})
        Equal(ns.Get("castNative"), false, "Blizzard's spot starts off")
        SlashCmdList.FECM("")
        local w = FECMFrame
        w:Select("cast")
        local cp = w.pages.cast
        cp.atNative:Click()
        Equal(ns.Get("castNative"), true, "ticked on the Cast bar page")
        Equal(At(cb), "CENTER -100 -200", "sits where Blizzard's bar is")
        Equal(Y(down) - downY, 22, "the rows close up: it takes no room now")
        Equal(#(S[native].points or {}), nativePoints, "Blizzard's bar isn't moved")
        cp.free:Click()
        Equal(tostring(ns.Get("castFree")) .. " " .. tostring(ns.Get("castNative")), "true false", "dragging turns it off")
        cp.atNative:Click()
        Equal(tostring(ns.Get("castFree")) .. " " .. tostring(ns.Get("castNative")), "false true", "and it turns dragging off")
        Equal(S[C.mover].shown, false, "no box to drag it by")
        -- Moved in Edit Mode: the next cast goes there.
        S[native].cx, S[native].cy = cx + 40, cy - 60
        local realCasting = _G.UnitCastingInfo
        ns.Set("castBar", true)
        C:Event("PLAYER_ENTERING_WORLD")
        _G.UnitCastingInfo = function() return "Fireball", "Fireball", "icon", 1000, 3000, false, 77 end
        C:Event("UNIT_SPELLCAST_START", 77)
        Equal(At(cb), "CENTER 40 -60", "the next cast follows Edit Mode")
        _G.UnitCastingInfo = realCasting
        C:Event("UNIT_SPELLCAST_STOP", 77)
        ns.Set("castBar", false)
        -- The game can't say: where it was last read.
        S[native].cx, S[native].cy = nil, nil
        C:Apply()
        Equal(At(cb), "CENTER 40 -60", "can't be read: stays where it was last read")
        -- Blizzard's bar at another scale.
        S[native].cx, S[native].cy = (cx + 40) / 2, (cy - 60) / 2
        rawset(native, "GetEffectiveScale", function() return 2 end)
        C:Apply()
        Equal(At(cb), "CENTER 40 -60", "a scaled bar is measured in the screen's units")
        rawset(native, "GetEffectiveScale", nil)
        cp.atNative:Click()
        Equal(At(cb) .. " " .. Y(down), under .. " " .. downY, "unticked: back under the display, the rows too")
        w:Hide()
        Equal(#printed, 0, "no errors at Blizzard's spot")
    end
    Equal(ns.Valid("castX", 9999), false, "a dragged spot out of range is ignored")
    local kept = ForeverEnhancedCooldownManagerDB
    kept.castWidth = 9999
    Environment(true)
    Equal(Load(kept).Get("castWidth"), 200, "a width out of range is ignored")

    -- Without the restyle: its icon and bar span the display's bars exactly,
    -- its own edges just outside them, where the restyle's would be.
    Environment()
    Display()
    _G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
    ns = Load({ useBars = true, prdSkin = false, castBar = true })
    B, L, C = ns.Bars, ns.Layout, ns.CastBar
    cb = C.row
    B:Assign("Moonfire", "cd")
    L:Apply("pyramid")
    Equal(string.format("%.2f %.2f ", (Across(cb.icon)), select(2, Across(cb.bar))) .. Seen(cb), "400.00 600.00 399.00 601.00",
        "without the restyle: icon and bar span the display's bars, its edges where the restyle's go")
    prdOn = false
    L:Stack()
    Equal(Seen(cb), "399.00 601.00", "and the same with the display switched off")
    prdOn = true

    -- Its shadow reaches as far out as your rows' does, whatever borders go under theirs.
    local function Reach(ring) return 1 - S[ring[3]].points[1][4] end -- past the edge it's round
    local function Shown(ring) return tostring(ring ~= nil and S[ring[1]].shown == true) end -- rings not made yet: not shown
    local cd = B:Get("cd")
    local reaches = {}
    for _, pair in ipairs({ { "off", "bar" }, { "bar", "bar" }, { "icon", "bar" }, { "off", "icon" }, { "icon", "icon" }, { "bar", "icon" } }) do
        ns.Set("iconBorder", pair[1])
        ns.Set("iconShadow", pair[2])
        B:ApplyDecor()
        C:Apply()
        local rows = pair[2] == "bar" and cd.decor or cd.icons[1].decor
        reaches[#reaches + 1] = pair[1] .. "/" .. pair[2] .. " " .. Reach(rows.shadow[4]) .. " " .. Reach(cb.decor.shadow[4])
            .. " " .. Shown(cb.decor.shadow[4]) .. " " .. Shown(cb.decor.border)
    end
    Equal(table.concat(reaches, ", "), "off/bar 4 4 true false, bar/bar 5 5 true false, icon/bar 4 4 true false, "
        .. "off/icon 4 4 true false, icon/icon 5 5 true false, bar/icon 4 4 true false",
        "the cast bar's shadow fades out just where the rows' does, and it never gets a second border")
    ns.Set("iconBorder", "off")
    ns.Set("iconShadow", "bar")
    C:Apply()
    Equal(Reach(cb.decor.shadow[1]), 1, "with no border, its shadow's darkest ring sits under its own 1px edge, as a row's sits on its icons")
    Equal(#printed, 0, "no errors from its shadow")
    _G.PlayerCastingBarFrame = nil
    Display()
end)()

-- Gap: how far the cast bar sits from the display (a player's idea, 15 Dec 2026) -------------------
-- On the Cast bar page beside Icon: 4 by default, where it has always sat,
-- 0 to 20. Under the display or over it, the rows make room or close up as
-- it changes. At 0 its 1px edge goes on the restyle's edge round the
-- display, one line between them, or just outside the display's bars
-- without the restyle. Its shadow's side towards the display stays off the
-- display's bars, the ends of each ring stopping short of them too. The
-- weaving bar keeps its own 4 under the cast bar. The Layout page draws it
-- touching. Shared with the look, kept within its limits.

;(function()
    local function Y(frame) return S[frame].points[1][5] end
    local function Moved(frame, from) return string.format("%g", Y(frame) - from) end
    -- The shadow's side facing the display (top: the bar's under it), ring
    -- by ring, shown or not; and how far each ring's ends reach past the
    -- bar's edge that way (its left strip's corner on that side).
    local function Facing(frame, top)
        local shown, reach = {}, {}
        for i, ring in ipairs(frame.decor.shadow) do
            shown[i] = tostring(S[ring[top and 1 or 2]].shown == true)
            local p = S[ring[3]].points[top and 1 or 2]
            reach[i] = string.format("%g", top and p[5] or -p[5])
        end
        return table.concat(shown, " ") .. " | " .. table.concat(reach, " ")
    end
    local ALL_ROUND = "true true true true | 0 1 2 3"
    Environment()
    Display()
    prdOn = true
    _G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
    ns = Load({ useBars = true, castBar = true, iconBorder = "off", iconShadow = "bar" })
    local B, L, C = ns.Bars, ns.Layout, ns.CastBar
    local cb = C.row
    B:Assign("Moonfire", "cd")
    B:Assign("Attack", "util")
    L:Apply("pyramid")
    local layout = ns.LayoutData()
    local up, down = B:Get(layout.above[#layout.above]), B:Get(layout.below[1])
    local shown = L:Display()
    local top, bottom = shown.y + shown.height / 2, shown.y - shown.height / 2
    local upY, downY = Y(up), Y(down)
    local function Under(gap) return string.format("TOP %g %g", shown.x, bottom - gap) end
    Equal(ns.Get("castGap") .. " " .. table.concat(ns.CAST_GAP, " ") .. " " .. At(cb), "4 0 20 4 " .. Under(4),
        "4 by default, 0 to 20: just where it has always sat")
    Equal(Facing(cb, true), ALL_ROUND, "its shadow all the way round at the usual gap")
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("cast")
    local cp = w.pages.cast
    Equal(S[cp.gap.label].text .. " " .. tostring(S[cp.gap.value].text) .. " | " .. tostring(cp.gap.hint), "Gap 4 | The space between"
        .. " your cast bar and your resource display, under it or over it. 0 puts them right together.",
        "on the Cast bar page, with its note")
    -- 0: right against the display, the rows below closing up.
    cp.gap:Choose(0)
    Equal(ns.Get("castGap") .. " " .. At(cb) .. " " .. Moved(down, downY), "0 " .. Under(0) .. " 4",
        "0: its edge on the display's, the rows below 4 closer")
    Equal(Facing(cb, true) .. " / " .. Facing(cb, false), "true false false false | 0 1 1 1 / " .. ALL_ROUND,
        "its shadow kept off the display: on that side only the ring under its own edge, the ends stopping there; all round below")
    -- Wider: further off, the rows below going down with it.
    cp.gap:Choose(10)
    Equal(At(cb) .. " " .. Moved(down, downY) .. " | " .. Facing(cb, true), Under(10) .. " -6 | " .. ALL_ROUND,
        "10: further off, the rows below further down, its shadow all round")
    -- Over the display: the same, the rows above making room.
    ns.Set("castAbove", true)
    cp.gap:Choose(0)
    Equal(At(cb) .. " " .. Moved(up, upY), string.format("BOTTOM %g %g", shown.x, top) .. " 18",
        "over the display at 0: on its top edge, the rows above going up just its height")
    Equal(Facing(cb, false) .. " / " .. Facing(cb, true), "true false false false | 0 1 1 1 / " .. ALL_ROUND,
        "its shadow kept off the display under it now")
    w:Select("layout")
    local strip = w.pages.layout.castStrip
    local p = S[strip].points[1]
    Equal(p[1] .. " " .. p[3] .. " " .. p[5], "BOTTOM TOP 0", "the Layout page draws it touching the display")
    w:Select("cast")
    ns.Set("castAbove", false)
    cp.gap:Choose(4)
    Equal(At(cb) .. " " .. Moved(up, upY) .. " " .. Moved(down, downY) .. " | " .. Facing(cb, true), Under(4) .. " 0 0 | " .. ALL_ROUND,
        "back to 4: everything where it was")
    w:Select("layout")
    p = S[strip].points[1]
    Equal(p[1] .. " " .. tostring(p[5] < 0), "TOP true", "and the Layout page draws it apart again")
    w:Hide()
    -- With the display switched off there's nothing to keep clear of: it
    -- sits where the display was, as before, its shadow all round.
    ns.Set("castGap", 0)
    prdOn = false
    L:Stack()
    Equal(At(cb) .. " | " .. Facing(cb, true), "TOP 0 -90 | " .. ALL_ROUND, "display off: where it was, its shadow all round")
    prdOn = true
    L:Stack()
    -- Melee weaving: its own bar still 4 under the cast bar, its shadow all
    -- round; in the cast bar's spot while that's off, kept off the display.
    ns.Set("swingTimer", true)
    ns.Set("swingBoth", true)
    C:Apply()
    local weave = C.weave
    Equal(At(cb) .. " " .. S[weave].points[1][1] .. " " .. S[weave].points[1][5] .. " | " .. Facing(weave, true),
        Under(0) .. " TOPLEFT -4 | " .. ALL_ROUND, "the weaving bar 4 under the cast bar as before, its shadow all round")
    ns.Set("castBar", false)
    C:Apply()
    Equal(Facing(weave, true), "true false false false | 0 1 1 1", "in the cast bar's spot: its shadow kept off the display too")
    ns.Set("castBar", true)
    ns.Set("swingTimer", false)
    ns.Set("swingBoth", false)
    C:Apply()
    -- Within its limits, and shared with the look.
    local sharedGap = false
    for _, key in ipairs(ns.SHARE_LOOK) do sharedGap = sharedGap or key == "castGap" end
    Equal(tostring(ns.Valid("castGap", 21)) .. " " .. tostring(ns.Valid("castGap", -1)) .. " " .. tostring(ns.Valid("castGap", 0))
        .. " " .. tostring(sharedGap), "false false true true", "0 to 20 only, and shared with the look")
    Equal(#printed, 0, "no errors with a gap")

    -- Without the restyle: at 0 its edge sits just outside the display's
    -- bars, never on them, and its shadow (past its edge) stays off them.
    Environment()
    Display()
    _G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
    ns = Load({ useBars = true, prdSkin = false, castBar = true, castGap = 0, iconBorder = "bar", iconShadow = "bar" })
    B, L, C = ns.Bars, ns.Layout, ns.CastBar
    B:Assign("Moonfire", "cd")
    L:Apply("pyramid")
    shown = L:Display()
    Equal(tostring(shown.edge) .. " " .. At(C.row) .. " | " .. Facing(C.row, true), string.format("0 TOP %g %g", shown.x,
        shown.y - shown.height / 2 - 1) .. " | false false false false | 1 1 1 1",
        "no restyle at 0: its edge just under the display's bars, none of its shadow on them")
    Equal(#printed, 0, "no errors without the restyle")
    _G.PlayerCastingBarFrame = nil
    Display()
end)()

-- The cast bar's row in your layout (a player's idea, 15 Dec 2026) ---------------------------------
-- While it's on and hangs off the display, the cast bar (or the swing timer)
-- is a row of your layout: its arrows on the Layout page move it up or down
-- among your rows like any row, and the display's arrows move the display
-- past it. Right against the display it keeps its Gap from it; further out
-- it has Row spacing on both sides. Its side is Above the resource display's:
-- the arrows taking it past the display tick or untick that, and that tick
-- puts it right against the display again. Nothing is kept for it while it's
-- right against the display, so a layout from before has it where it was.
-- Dragged anywhere, at Blizzard's spot or off, it has no row but keeps its
-- spot; with no layout it hangs off the display as ever. Never beside the
-- display, never sharing a row, never a row for the display to match. Kept
-- over a reload and in My layouts; moved out of a fight only.

;(function()
    Environment()
    Display()
    prdOn = true
    _G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
    ns = Load({ useBars = true, prdSkin = false, castBar = true })
    local CAST = ns.CAST_ROW
    local B, L, C = ns.Bars, ns.Layout, ns.CastBar
    local cb = C.row
    B:Assign("Moonfire", "cd")
    B:Assign("Attack", "util")
    L:Apply("pyramid")
    local function Rows() return table.concat(L:Rows(), ",") end
    local function Lists()
        local layout = ns.LayoutData()
        return table.concat(layout.above, ",") .. "|" .. table.concat(layout.below, ",")
    end
    local function Where() return At(cb) .. " " .. tostring(ns.Get("castAbove")) end
    -- The display runs from -80 to -100 here; the cast bar is 18 tall, 4 from it.
    Equal(tostring(CAST) .. " " .. L:Name(CAST) .. " | " .. Rows() .. " | " .. Lists() .. " | " .. Where() .. " " .. At(B:Get("util")),
        "cast Cast bar | cd,cast,util,buff,debuff | cd|util,buff,debuff | TOP 0 -104 false TOP 0 -122",
        "a row of your layout, right under the display where it always was, with nothing kept for it there")

    -- Down one: under Utility, its spot kept in the layout.
    local ok, message = L:Swap(CAST, 1)
    Equal(tostring(ok) .. " " .. message .. " | " .. Rows() .. " | " .. Lists() .. " | " .. At(B:Get("util")) .. " " .. Where(),
        "true Cast bar and Utility swapped rows. | cd,util,cast,buff,debuff | cd|util,cast,buff,debuff | TOP 0 -100 TOP 0 -136 false",
        "down one: Utility right under the display, the cast bar under it")
    -- Away from the display: Row spacing on both sides, its Gap not used, its
    -- shadow all round even at 0.
    L:SetGap(6)
    Equal(At(B:Get("util")) .. " " .. At(cb) .. " " .. At(B:Get("buff")), "TOP 0 -106 TOP 0 -148 TOP 0 -172",
        "Row spacing between it and the rows on each side")
    L:SetGap(0)
    ns.Set("castGap", 0)
    L:Stack()
    Equal(At(cb) .. " " .. tostring(cb.decor.flat), "TOP 0 -136 nil", "its Gap only counts right against the display")
    ns.Set("castGap", 4)
    L:Stack()
    -- Back up: right under the display, nothing kept for it again.
    ok, message = L:Swap(CAST, -1)
    Equal(message .. " | " .. Lists() .. " | " .. Where(), "Cast bar and Utility swapped rows. | cd|util,buff,debuff | TOP 0 -104 false",
        "back up: right under the display, nothing kept")

    -- Up past the display, swapping with Cooldowns as any row would: Above
    -- the resource display ticked for it.
    ok, message = L:Swap(CAST, -1)
    Equal(message .. " | " .. Rows() .. " | " .. Lists() .. " | " .. Where() .. " " .. At(B:Get("cd")),
        "Cast bar and Cooldowns swapped rows. | cast,cd,util,buff,debuff | |cd,util,buff,debuff | BOTTOM 0 -76 true TOP 0 -100",
        "up past the display: just over it, its Gap from it, Above the resource display ticked")
    L:Swap(CAST, 1)
    Equal(Lists() .. " | " .. Where(), "cd|util,buff,debuff | TOP 0 -104 false", "and back")

    -- The display's own arrows move it past the cast bar, which changes sides.
    L:MoveDisplay(1)
    Equal(Lists() .. " | " .. Where() .. " " .. At(B:Get("cd")) .. " " .. At(B:Get("util")),
        "cd|util,buff,debuff | BOTTOM 0 -76 true BOTTOM 0 -58 TOP 0 -100", "the display down past it: the cast bar over the display now")
    L:MoveDisplay(-1)
    Equal(Lists() .. " | " .. Where(), "cd|util,buff,debuff | TOP 0 -104 false", "and back up past it")

    -- Above the resource display (Cast bar page) puts it right against the
    -- display on that side, wherever it was.
    L:Swap(CAST, 1)
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("cast")
    local cp = w.pages.cast
    cp.above:Click()
    Equal(Lists() .. " | " .. Where(), "cd|util,buff,debuff | BOTTOM 0 -76 true", "ticked: right over the display")
    cp.above:Click()
    Equal(Lists() .. " | " .. Where(), "cd|util,buff,debuff | TOP 0 -104 false", "unticked: right under it")
    Equal(tostring(cp.above.hint):find("Layout page", 1, true) ~= nil, true, "its note points to the Layout page for the rest")
    w:Hide()

    -- An empty row between it and the display takes no room: right against
    -- the display again, its Gap from it.
    ns.LayoutData().below = { "buff", CAST, "util", "debuff" }
    L:Stack()
    Equal(At(cb) .. " " .. At(B:Get("util")), "TOP 0 -104 TOP 0 -122", "an empty row between them: its Gap from the display")
    L:Apply("pyramid")

    -- Dragged anywhere, at Blizzard's spot, or off: no row, its spot kept.
    L:Swap(CAST, 1)
    C:SetFree(true)
    C:Apply()
    Equal(Rows() .. " | " .. Lists() .. " | " .. At(B:Get("util")) .. " " .. tostring(L:CanSwap(CAST, 1)), "cd,util,buff,debuff | cd|util,cast,buff,debuff"
        .. " | TOP 0 -100 false", "dragged anywhere: no row, its spot kept")
    C:SetFree(false)
    C:SetNative(true)
    C:Apply()
    Equal(Rows() .. " | " .. Lists(), "cd,util,buff,debuff | cd|util,cast,buff,debuff", "at Blizzard's spot: the same")
    C:SetNative(false)
    ns.Set("castBar", false)
    C:Apply()
    Equal(Rows() .. " | " .. Lists(), "cd,util,buff,debuff | cd|util,cast,buff,debuff", "off: the same")
    ns.Set("swingTimer", true)
    C:Apply()
    Equal(Rows() .. " | " .. L:Name(CAST) .. " | " .. At(cb) .. " | " .. select(2, L:CanPair("buff")),
        "cd,util,cast,buff,debuff | Swing timer | TOP 0 -136 | The swing timer keeps its row to itself.",
        "the swing timer alone takes the row, in its spot, and keeps it to itself")
    ns.Set("castBar", true)
    ns.Set("swingTimer", false)
    C:Apply()
    Equal(Where() .. " | " .. select(2, L:CanPair("buff")), "TOP 0 -136 false | The cast bar keeps its row to itself.", "on again: back in its spot")

    -- No layout: it hangs off the display as ever; lined up, back in its spot.
    L:TurnOff()
    Equal(Where(), "TOP 0 -104 false", "the layout off: right under the display")
    L:LineUp()
    Equal(Where(), "TOP 0 -136 false", "lined up again: back under Utility")

    -- Never a row for the display to match, nor beside it.
    local offered = {}
    for _, row in ipairs(L:MatchRows()) do offered[#offered + 1] = table.concat(row.line, "+") end
    Equal(table.concat(offered, ",") .. " " .. string.format("%g", L:WidestRow()), "cd,util 216", "never a row for the display to match")
    L:Apply("sides")
    Equal(Rows() .. " | " .. tostring(ns.LayoutData().left) .. " " .. tostring(ns.LayoutData().right),
        "cd,buff,debuff,cast,util | buff debuff", "Sides: under the display, after the bars beside it")
    ok, message = L:Swap(CAST, -1)
    Equal(message .. " | " .. Rows() .. " | " .. Where() .. " | " .. tostring(ns.LayoutData().left) .. " " .. tostring(ns.LayoutData().right),
        "Cast bar moved up past the display. | cd,cast,buff,debuff,util | BOTTOM 0 -76 true | buff debuff",
        "next to a bar beside the display: past the display instead, those staying")
    L:Swap(CAST, 1)
    Equal(Where(), "TOP 0 -104 false", "and back down past it")
    L:Apply("pyramid")

    -- Kept once, above or below only: never beside the display or sharing a row.
    local layout = ns.LayoutData()
    layout.above, layout.below, layout.left = { CAST, "cd", CAST }, { "util", CAST }, CAST
    layout.beside = { cd = true }
    layout = ns.LayoutData()
    Equal(Lists() .. " " .. tostring(layout.left) .. " " .. tostring(next(layout.beside)), "cast,cd|util,buff,debuff nil nil",
        "kept once, above or below only, never beside the display or sharing a row")
    L:Apply("pyramid")

    -- Kept over a reload.
    L:Swap(CAST, 1)
    local saved = ForeverEnhancedCooldownManagerDB
    Environment(true)
    Display()
    prdOn = true
    _G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
    ns = Load(saved)
    B, L, C = ns.Bars, ns.Layout, ns.CastBar
    cb = C.row
    L:Stack()
    Equal(Lists() .. " | " .. Where(), "cd|util,cast,buff,debuff | TOP 0 -136 false", "kept over a reload")

    -- My layouts: its row where it was, and its side.
    L:Save("Casting")
    L:Swap(CAST, -1)
    L:UseSaved("Casting")
    Equal(Lists() .. " | " .. Where(), "cd|util,cast,buff,debuff | TOP 0 -136 false", "set up again: back under Utility")
    L:Swap(CAST, -1)
    L:Swap(CAST, -1)
    L:Save("Over")
    ns.Set("castAbove", false)
    L:CastHome()
    L:Stack()
    Equal(Where(), "TOP 0 -104 false", "Above unticked: under the display")
    L:UseSaved("Over")
    Equal(Lists() .. " | " .. Where(), "|cd,util,buff,debuff | BOTTOM 0 -76 true", "set up again: over the display, Above ticked again")
    ok, message = L:Undo()
    Equal(tostring(ok) .. " " .. message .. " | " .. Lists() .. " | " .. Where(), "true Put back as it was. | |cd,util,buff,debuff | TOP 0 -104 false",
        "Undo: Above unticked again, under the display as before")
    L:UseSaved("Over")

    -- A bar sharing a row takes the other bar with it past the cast bar's
    -- row, either way: the row stays shared.
    ns.Set("castAbove", false)
    L:CastHome()
    L:Apply("pyramid")
    L:Pair("buff")
    ok, message = L:Swap("util", -1)
    Equal(message .. " | " .. Lists() .. " | " .. tostring((L:Partner("buff"))) .. " | " .. Where(),
        "Utility and Cast bar swapped rows. | cd|util,buff,cast,debuff | util | TOP 0 -136 false", "up past it: still sharing")
    ok, message = L:Swap("buff", 1)
    Equal(message .. " | " .. Lists() .. " | " .. tostring((L:Partner("buff"))) .. " | " .. Where(),
        "Buffs and Cast bar swapped rows. | cd|util,buff,debuff | util | TOP 0 -104 false", "and down past it again: still sharing")
    ns.Set("castAbove", true)
    L:CastHome()
    L:Apply("pyramid")
    layout = ns.LayoutData()
    layout.above, layout.below = { "buff", "cd" }, { "util", "debuff" }
    layout.beside = { cd = true }
    L:Stack()
    ok, message = L:Swap("cd", 1)
    Equal(message .. " | " .. Lists() .. " | " .. tostring((L:Partner("cd"))) .. " | " .. tostring(ns.Get("castAbove")),
        "Cooldowns and Cast bar swapped rows. | cast,buff,cd|util,debuff | buff | true", "over the display too")
    L:UseSaved("Over")

    -- Moved out of a fight only.
    lockdown = true
    Equal(select(2, L:Swap(CAST, 1)) .. " " .. select(2, L:MoveDisplay(1)), "Finish combat first. Finish combat first.", "never in a fight")
    lockdown = false
    L:Swap(CAST, 1)
    Equal(Where(), "TOP 0 -104 false", "after it, it moves")
    Equal(#printed, 0, "no errors with the cast bar's row")
    _G.PlayerCastingBarFrame = nil
    Display()
end)()

-- The cast bar's row on the Layout page --------------------------------------------------------------
-- Drawn with its arrows, like the Totems bar's: right against the display it
-- hangs off it (its Gap from it); further out it's a row of its own. Hovered,
-- its arrows show, each saying what it does; the display's arrows name it.
-- Not drawn while it has no row. The page's ? walks through it while it shows.

;(function()
    Environment()
    Display()
    prdOn = true
    _G.PlayerCastingBarFrame = Blizzard(New("Frame"), "PlayerCastingBarFrame")
    ns = Load({ useBars = true, prdSkin = false, castBar = true })
    local B, L, C = ns.Bars, ns.Layout, ns.CastBar
    B:Assign("Moonfire", "cd")
    B:Assign("Attack", "util")
    L:Apply("pyramid")
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("layout")
    local lp = w.pages.layout
    local row, strip = lp.castRow, lp.castStrip
    local function Note(control) return type(control.hint) == "function" and control.hint(control) or tostring(control.hint) end
    local function Y(frame) return S[frame].points[1][5] end
    Equal(tostring(row ~= nil) .. " " .. tostring(row and S[row].shown) .. " " .. tostring(S[strip].shown) .. " " .. S[strip].points[1][1]
        .. " " .. S[strip].points[1][3] .. " " .. tostring(S[strip].points[1][2] == lp.display),
        "true true true TOP BOTTOM true", "drawn right under the display, hanging off it")
    Equal(Note(row), "Your cast bar. The arrows move it up or down among your rows, past the display too. The Cast bar page has the rest.",
        "it says what it is and what the arrows do")
    Equal(Note(row.up) .. " | " .. Note(row.down), "Move Cast bar up the stack, past the display, swapping places with Cooldowns."
        .. " | Move Cast bar down the stack, swapping places with Utility.", "each arrow says where it goes")
    Equal(Note(lp.display.down), "Move your resource display down the stack, past Cast bar.", "the display's arrow names it")
    Equal(S[row.buttons].shown, false, "its arrows out of the way")
    S[row].mouseOver = true
    S[row].scripts.OnEnter(row)
    Equal(S[row.buttons].shown, true, "hovered: its arrows show")
    S[row].mouseOver = nil
    S[row].scripts.OnLeave(row)
    -- An icon held over it and let go: it takes no spells, so the icon stays on its bar.
    local held = lp.rows.util.tiles[1]
    S[held].scripts.OnDragStart(held)
    S[row].mouseOver = true
    S[lp.ghost].scripts.OnUpdate(lp.ghost)
    local footer = S[w.note].text .. " " .. tostring(S[lp.ghost.texture].desaturated) .. " " .. tostring(S[lp.mark].shown == true)
    S[held].scripts.OnDragStop(held)
    S[row].mouseOver = nil
    Equal(footer .. " | " .. table.concat(ns.BarData("util").spells, ","), "The cast bar takes no spells. Let go to leave Attack"
        .. " where it is. true false | Attack", "an icon let go over it: greyed, nothing outlined, and it stays on Utility")
    row.down:Click()
    Equal(table.concat(ns.LayoutData().below, ",") .. " | " .. S[w.note].text, "util,cast,buff,debuff | Cast bar and Utility swapped rows.",
        "its down arrow: under Utility")
    Equal(S[strip].points[1][1] .. " " .. tostring(S[strip].points[1][2] == row) .. " " .. tostring(Y(row) < Y(lp.rows.util))
        .. " " .. tostring(Y(lp.rows.util) < Y(lp.display)), "CENTER true true true", "drawn as a row of its own, under Utility's")
    Equal(Note(row.up), "Move Cast bar up the stack, swapping places with Utility.", "its up arrow now")
    row.up:Click()
    row.up:Click()
    Equal(tostring(ns.Get("castAbove")) .. " " .. S[strip].points[1][1] .. " " .. S[strip].points[1][3] .. " " .. tostring(Y(row) > Y(lp.display)),
        "true BOTTOM TOP true", "up past the display: drawn just over it")
    -- The page's ? has a step for it while it shows.
    local function Titles()
        ns.Tour:StartPage("layout")
        local titles = {}
        for _, step in ipairs(ns.Tour:Page("layout")) do titles[#titles + 1] = tostring(step.title) end
        if FECMTour and FECMTour.skip then FECMTour.skip:Click() end
        return table.concat(titles, ", ")
    end
    Equal(tostring(Titles():find("Your cast bar's row", 1, true) ~= nil), "true", "the page's walkthrough has a step for it")
    -- No row: not drawn, and no step.
    C:SetFree(true)
    C:Apply()
    w:Refresh()
    Equal(tostring(S[row].shown) .. " " .. tostring(S[strip].shown) .. " " .. tostring(Titles():find("Your cast bar's row", 1, true) ~= nil),
        "false false false", "dragged anywhere: not drawn, no step for it")
    C:SetFree(false)
    C:Apply()
    Equal(lp.drawError, nil, "the page drew without errors")
    w:Hide()
    Equal(#printed, 0, "no errors drawing the cast bar's row")
    _G.PlayerCastingBarFrame = nil
    Display()
end)()

-- Borders and shadows on your bars -------------------------------------------------------------

Environment()
ns = Load({ useBars = true })
B = ns.Bars
B:Assign("Moonfire", "cd")
B:SetAura("buff", "Thorns", true)
local cdBar, buffBar = B:Get("cd"), B:Get("buff")
local function Shown(ring) return tostring(ring ~= nil and S[ring[1]].shown == true) end -- rings not made yet: not shown
Equal(tostring(cdBar.icons[1].decor.border) .. " " .. tostring(cdBar.decor.shadow) .. " " .. tostring(buffBar.holders[1].decor.border),
    "nil nil nil", "none to start with: both off, so not even made (20 textures an icon or bar)")
SlashCmdList.FECM("")
w = FECMFrame
w:Select("look")
w.iconBorder.buttons[2]:Click()
w.iconShadow.buttons[3]:Click()
Equal(ns.Get("iconBorder") .. " " .. ns.Get("iconShadow"), "icon bar", "picked on the Look page")
Equal(Shown(cdBar.icons[1].decor.border) .. " " .. Shown((cdBar.decor.shadow or {})[1]) .. " " .. Shown(cdBar.decor.border),
    "true true false", "a border round each icon and a shadow round each bar")
Equal(Shown(buffBar.holders[1].decor.border), "true", "the Buffs bar's icons too")
Equal(Shown(w.sampleIcons.icons[1].decor.border) .. " " .. Shown((w.sampleIcons.decor.shadow or {})[1]), "true true",
    "shown in the Look page's preview")
Equal(Shown((ns.CastBar.row.decor.shadow or {})[1]) .. " " .. Shown(ns.CastBar.row.decor.border), "true false",
    "your cast bar gets the shadow, keeping its own edges")
B:Assign("Wrath", "cd")
Equal(Shown(cdBar.icons[2].decor.border), "true", "new icons get it as they're made")
w.iconBorder.buttons[1]:Click()
w.iconShadow.buttons[1]:Click()
Equal(Shown(cdBar.icons[1].decor.border) .. " " .. Shown((cdBar.decor.shadow or {})[1]) .. " " .. Shown((ns.CastBar.row.decor.shadow or {})[1]),
    "false false false", "and Off takes them away")
Equal(#printed, 0, "no errors from borders and shadows")

-- A whole-bar box only goes round icons that stay put: not packed Buffs or
-- Debuffs, a bar hiding its ready icons, or greyed Debuffs spots with no enemy.
do
    Environment()
    ns = Load({ useBars = true })
    B = ns.Bars
    B:Assign("Moonfire", "cd")
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    ns.Set("iconBorder", "bar")
    ns.Set("iconShadow", "bar")
    B:ApplyDecor()
    local cd, buff, debuff = B:Get("cd"), B:Get("buff"), B:Get("debuff")
    Equal(Shown(cd.decor.border) .. " " .. Shown((cd.decor.shadow or {})[1]), "true true", "a cooldown bar gets the whole-bar box")
    Equal(Shown(buff.decor.border) .. " " .. Shown((buff.decor.shadow or {})[1]) .. " " .. Shown(debuff.decor.border), "false false false",
        "packed Buffs and Debuffs don't: their icons come and go")
    B:SetOption("cd", "whenReady", "hide")
    Equal(Shown(cd.decor.border), "false", "nor a bar that hides its ready icons")
    B:SetUnlocked(true)
    Equal(Shown(cd.decor.border), "true", "unless every icon shows, unlocked")
    B:SetUnlocked(false)
    Equal(Shown(cd.decor.border), "false", "locked again, it goes")
    B:SetOption("cd", "whenReady", "dim")
    Equal(Shown(cd.decor.border) .. " " .. Shown((cd.decor.shadow or {})[1]), "true true", "a bar that dims them keeps them in place, and its box")
    B:SetOption("cd", "whenReady", "show")
    Equal(Shown(cd.decor.border), "true", "and it's back with Hide when ready off")
    -- On cooldown the same: hiding them as they cool down, they come and go.
    B:SetOption("cd", "onCooldown", "hide")
    Equal(Shown(cd.decor.border) .. " " .. Shown((cd.decor.shadow or {})[1]), "false false",
        "nor a bar that hides its icons while they cool down")
    Equal(table.concat({ tostring(select(1, B:BarDecorFor("cd"))), tostring(select(2, B:BarDecorFor("cd"))) }, " "), "false false",
        "nor the Layout page's drawing of it")
    B:SetUnlocked(true)
    Equal(Shown(cd.decor.border), "true", "unless every icon shows, unlocked")
    B:SetUnlocked(false)
    B:SetOption("cd", "onCooldown", "dim")
    Equal(Shown(cd.decor.border), "true", "dimming them while they cool down keeps them in place, and its box")
    B:SetOption("cd", "dimUnusable", true)
    Equal(Shown(cd.decor.border), "true", "and so does dimming the ones you can't cast: it never hides one")
    B:SetOption("cd", "onCooldown", "show")
    B:SetOption("cd", "dimUnusable", false)
    -- Show only when I can't afford it: its icons come and go.
    B:SetOption("cd", "onlyShort", true)
    Equal(Shown(cd.decor.border) .. " " .. tostring(select(1, B:BarDecorFor("cd"))), "false false",
        "nor a bar showing only what you can't afford, nor the Layout page's drawing of it")
    B:SetOption("cd", "onlyShort", false)
    Equal(Shown(cd.decor.border), "true", "unticked, it's back")
    B:SetOption("buff", "showMissing", true)
    Equal(Shown(buff.decor.border), "true", "fixed Buffs spots always show, so they get it")
    target, hostile = false, true
    B:SetOption("debuff", "showMissing", true)
    Fire("PLAYER_TARGET_CHANGED")
    Equal(Shown(debuff.decor.border) .. " " .. tostring(debuff.enemy), "false false", "fixed Debuffs spots with no enemy don't")
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(Shown(debuff.decor.border), "true", "until you target one")
    -- Each icon: a greyed Debuffs spot's rings go with it.
    ns.Set("iconBorder", "icon")
    ns.Set("iconShadow", "icon")
    B:ApplyDecor()
    local spot = debuff.holders[1]
    Equal(Shown(spot.decor.border) .. " " .. Shown((spot.decor.shadow or {})[1]) .. " " .. Shown(debuff.decor.border), "true true false",
        "each icon: the spots ringed while there's an enemy")
    target = false
    Fire("PLAYER_TARGET_CHANGED")
    Equal(Shown(spot.decor.border) .. " " .. tostring(S[spot.icon].alpha), "false 0", "no enemy: the greyed spot goes, rings and all")
    B:ApplyDecor()
    Equal(Shown(spot.decor.border) .. " " .. Shown(buff.holders[1].decor.border), "false true",
        "the Look page doesn't bring them back, and Buffs spots keep theirs")
    hostile, target = SECRET, true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(Shown(spot.decor.border), "true", "a hidden answer counts as an enemy")
    hostile = true
    -- Kept greyed with no target: the spots keep their rings with no enemy,
    -- and the bar its whole-bar box. (A closure: no more main-chunk locals.)
    ;(function()
        B:SetOption("debuff", "greyedNoTarget", true)
        target = false
        Fire("PLAYER_TARGET_CHANGED")
        local ringed = Shown(spot.decor.border) .. " " .. Shown((spot.decor.shadow or {})[1]) .. " " .. tostring(debuff.enemy)
        ns.Set("iconBorder", "bar")
        ns.Set("iconShadow", "bar")
        B:ApplyDecor()
        ringed = ringed .. " | " .. Shown(debuff.decor.border) .. " " .. Shown((debuff.decor.shadow or {})[1])
        target, hostile = true, false
        Fire("PLAYER_TARGET_CHANGED")
        ringed = ringed .. " " .. Shown(debuff.decor.border) .. " " .. tostring(select(1, B:BarDecorFor("debuff")))
        Equal(ringed, "true true true | true true true true",
            "kept greyed: with no enemy the spots keep their rings and the bar its box, with a friend targeted too")
        hostile = true
        target = false
        B:SetOption("debuff", "greyedNoTarget", false)
        Equal(Shown(debuff.decor.border) .. " " .. tostring(debuff.enemy), "false false", "unticked: the box goes with no enemy, as before")
        target = true
        ns.Set("iconBorder", "icon")
        ns.Set("iconShadow", "icon")
        B:ApplyDecor()
    end)()
    Equal(#printed, 0, "no errors from whole-bar boxes")

    -- A last row short of the rest (the user's Utility: 5 icons, 4 across)
    -- is boxed round its own icons, not left in an empty box the width of the
    -- bar: the full rows get one box, the short row another.
    ;(function()
    Environment()
    ns = Load({ useBars = true })
    B = ns.Bars
    for _, name in ipairs({ "Attack", "Moonfire", "Wrath", "Thorns", "Overpower" }) do B:Assign(name, "util") end
    B:SetOption("util", "perRow", 4)
    ns.Set("iconShadow", "bar")
    B:ApplyDecor()
    local util = B:Get("util")
    local size = ns.IconSize(ns.BarData("util"))
    local function Anchor(region, i)
        local p = S[region].points[i]
        if not p then return "-" end
        local to = p[2] == util and "bar" or "?"
        for n, icon in ipairs(util.icons) do if p[2] == icon then to = "icon" .. n end end
        return p[1] .. ">" .. to .. "." .. p[3] .. "(" .. (p[4] or 0) .. "," .. (p[5] or 0) .. ")"
    end
    local function Box(region) return Anchor(region, 1) .. " " .. Anchor(region, 2) end
    Equal(ns.BarData("util").wrap .. " " .. ns.BarData("util").grow .. " " .. util.count, "down centre 5", "five icons, a row of four and one under it")
    Equal(Box(util.block), "TOPLEFT>bar.TOPLEFT(0,0) BOTTOMRIGHT>bar.TOPRIGHT(0," .. -size .. ")", "the bar's box goes round the full row only")
    Equal(Box(util.tail), "TOPLEFT>icon5.TOPLEFT(0,0) BOTTOMRIGHT>icon5.BOTTOMRIGHT(0,0)", "the short row's box round its one icon")
    Equal(Shown((util.decor.shadow or {})[1]) .. " " .. Shown((util.tailDecor.shadow or {})[1]) .. " " .. Shown(util.tailDecor.border),
        "true true false", "both shadowed, as chosen (no border)")
    Equal(tostring(S[util.decor.shadow[1][1]].points[1][2] == util.block) .. " " .. tostring(S[util.tailDecor.shadow[1][1]].points[1][2] == util.tail),
        "true true", "each ring follows its box")
    -- A full last row: one box round the bar, as before.
    B:Assign("Overpower", nil)
    Equal(#S[util.block].points .. " " .. tostring(Last(util.block, "SetAllPoints") == util) .. " " .. Shown((util.tailDecor.shadow or {})[1])
        .. " " .. Shown((util.decor.shadow or {})[1]), "0 true false true", "four icons, four across: the whole bar, no second box")
    -- Growing up (above the display) and from the right: the short row is on
    -- top, its first icon on the right.
    B:Assign("Overpower", "util")
    B:Assign("Walk on Air", "util")
    ns.BarData("util").wrap, ns.BarData("util").grow = "up", "left"
    B:Relayout("util")
    Equal(Box(util.block) .. " | " .. Box(util.tail), "BOTTOMLEFT>bar.BOTTOMLEFT(0,0) TOPRIGHT>bar.BOTTOMRIGHT(0," .. size .. ") | "
        .. "TOPLEFT>icon6.TOPLEFT(0,0) BOTTOMRIGHT>icon5.BOTTOMRIGHT(0,0)", "the full row at the bottom, the short one above it")
    -- Laid out again on its own (as when a potion runs out, even in a fight),
    -- a row that fills up loses its second box at once.
    local utilSpells = ns.BarData("util").spells
    local held = { table.remove(utilSpells), table.remove(utilSpells) }
    B:Relayout("util")
    Equal(util.count .. " " .. Shown((util.tailDecor.shadow or {})[1]) .. " " .. Shown((util.decor.shadow or {})[1]), "4 false true",
        "four left: one box again")
    utilSpells[#utilSpells + 1], utilSpells[#utilSpells + 2] = held[2], held[1]
    B:Relayout("util")
    Equal(util.count .. " " .. Shown((util.tailDecor.shadow or {})[1]), "6 true", "six again: the short row's box is back")
    -- One short of a full row is short too: five in rows of three.
    B:Assign("Walk on Air", nil)
    B:SetOption("util", "perRow", 3)
    Equal(util.count .. " " .. Shown((util.tailDecor.shadow or {})[1]) .. " " .. Box(util.tail), "5 true "
        .. "TOPLEFT>icon5.TOPLEFT(0,0) BOTTOMRIGHT>icon4.BOTTOMRIGHT(0,0)", "three and two: the two boxed on their own")
    -- Hiding ready icons: no box at all, short row or not.
    B:SetOption("util", "whenReady", "hide")
    Equal(Shown((util.decor.shadow or {})[1]) .. " " .. Shown((util.tailDecor.shadow or {})[1]), "false false", "a bar that hides its ready icons gets neither")
    B:SetOption("util", "whenReady", "show")
    Equal(Shown((util.decor.shadow or {})[1]) .. " " .. Shown((util.tailDecor.shadow or {})[1]), "true true", "both back")
    -- Fixed Buffs spots work the same; packed ones never get a box.
    for _, name in ipairs({ "Thorns", "Moonfire", "Wrath", "Walk on Air", "Clearcasting" }) do B:SetAura("buff", name, true) end
    B:SetOption("buff", "perRow", 4)
    B:SetOption("buff", "showMissing", true)
    local buff = B:Get("buff")
    local tailTo = S[buff.tail].points[1]
    Equal(tostring(tailTo and tailTo[2] == buff.holders[5]) .. " " .. Shown((buff.tailDecor.shadow or {})[1]), "true true",
        "five fixed Buffs spots, four across: the fifth boxed on its own")
    B:SetOption("buff", "showMissing", false)
    Equal(tostring(buff.short) .. " " .. Shown((buff.tailDecor.shadow or {})[1]) .. " " .. Shown((buff.decor.shadow or {})[1]), "false false false",
        "packed: no box, and no short row")
    Equal(#printed, 0, "no errors from short rows")
    end)()

    -- Blizzard's packed icons can't be used while auras are secret, so the
    -- Look page changes theirs once the fight is over; yours change at once.
    Environment()
    ns = Load({ useBars = true })
    B = ns.Bars
    B:Assign("Moonfire", "cd")
    B:SetAura("buff", "Thorns", true)
    local packed = B:Get("buff").groupParts
    -- One packed entry: the ten icons Blizzard makes for its group as it's added.
    Equal(#packed .. " " .. Shown(packed[1].decor.border), "10 false", "a packed entry's icons, no border yet")
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    ns.Set("iconBorder", "icon")
    B:ApplyDecor()
    Equal(Shown(B:Get("cd").icons[1].decor.border) .. " " .. Shown(packed[1].decor.border) .. " " .. tostring(B:Get("buff").pendingDecor),
        "true false true", "in a fight your icons change at once; Blizzard's packed ones wait")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Shown(packed[1].decor.border) .. " " .. tostring(B:Get("buff").pendingDecor), "true nil", "and change once it's over")
    Equal(#printed, 0, "no errors from redrawing in a fight")
end

-- Joined entries take one slot between them ------------------------------------------------

do
    Environment()
    ns = Load({ useBars = true })
    B = ns.Bars
    ns.BUFF_SLOTS = 2
    B:SetAura("buff", "Thorns", true)
    B:SetAura("buff", "Clearcasting", true)
    B:SetJoined("buff", 2, true)
    Equal(B:SlotsUsed("buff"), 1, "a joined pair takes one slot")
    Equal(B:SetAura("buff", "Nature's Grace", true), true, "so a second icon still fits")
    Equal(B:SetAura("buff", "Walk on Air", true), false, "but not a third")
    local ok, why = B:SetJoined("buff", 2, false)
    Equal(tostring(ok) .. " " .. tostring(why) .. " " .. tostring(B:Joined("buff", 2)), "false Buffs is full. true",
        "splitting past the slots is refused")
    ok, why = B:MoveTo("buff", 2, 3)
    Equal(tostring(ok) .. " " .. tostring(why) .. " | " .. Shape("buff"), "false Buffs is full. | Thorns+Clearcasting, Nature's Grace",
        "so is dragging one out of its group, which puts everything back")
    Equal(B:MoveTo("buff", 3, 1), true, "a move that needs no more icons is fine")
    Equal(Shape("buff"), "Nature's Grace, Thorns+Clearcasting", "and happens")
    ns.BUFF_SLOTS = 16
    Equal(B:SetJoined("buff", 3, false), true, "with room, a split goes through")
    Equal(Shape("buff"), "Nature's Grace, Thorns, Clearcasting", "split")
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "cd")
    Equal(B:MoveTo("cd", 1, 2), true, "cooldown bars move as before")
    Equal(table.concat(ns.BarData("cd").spells, ","), "Wrath,Moonfire", "moved")
    Equal(#printed, 0, "no errors from slots")
end

-- Only what a bar can show goes on it -------------------------------------------------------

do
    Environment()
    Book(true)
    ns = Load({ useBars = true })
    B = ns.Bars
    B:Assign("Moonfire@1", "cd")
    local ok, why = B:Transfer("cd", "buff", "Moonfire@1")
    Equal(tostring(ok) .. " " .. tostring(why), "false Fixed ranks can't go on the Buffs bar, which counts every rank already.",
        "a fixed rank can't be dragged onto Buffs")
    Equal(table.concat(ns.BarData("cd").spells, ","), "Moonfire@1", "and stays on Cooldowns")
    Equal(B:Transfer("cd", "debuff", "Moonfire@1"), false, "nor onto Debuffs")
    Equal(B:Transfer("cd", "util", "Moonfire@1"), true, "Utility is fine")
    B:SetAura("buff", "Clearcasting", true)
    ok, why = B:Transfer("buff", "cd", "Clearcasting")
    Equal(tostring(ok) .. " " .. tostring(why), "false Procs only go on the Buffs bar.", "a proc can't go onto Cooldowns")
    Equal(tostring(B:Transfer("buff", "debuff", "Clearcasting")) .. " " .. tostring(B:HasAura("buff", "Clearcasting")), "false true",
        "nor Debuffs, and it stays on Buffs")
    ok, why = B:Add("debuff", "Clearcasting")
    Equal(tostring(ok) .. " " .. tostring(why), "false Procs only go on the Buffs bar.", "added by name, it says why")
    Equal((B:Add("buff", "Moonfire (Rank 1)")), false, "a fixed rank added to Buffs by name is refused")
    Equal((B:Add("util", "Moonfire (Rank 2)")), true, "but it's fine on a cooldown bar")
    Equal((B:Add("buff", "Thorns")), true, "a buff on Buffs is fine")
    Equal(B:Transfer("buff", "debuff", "Thorns"), true, "and plain spells move between aura bars as before")
    Equal(#printed, 0, "no errors from what fits")

    -- On the Layout page: refused, the spell stays and the footer says why.
    Environment()
    Book(true)
    Display()
    ns = Load({ useBars = true, prdSkin = false })
    B = ns.Bars
    B:Assign("Moonfire@1", "cd")
    B:SetAura("buff", "Thorns", true)
    SlashCmdList.FECM("")
    w = FECMFrame
    w:Select("layout")
    local lp = w.pages.layout
    local tile = lp.rows.cd.tiles[1]
    S[tile].scripts.OnDragStart(tile)
    S[lp.rows.buff].mouseOver = true
    S[tile].scripts.OnDragStop(tile)
    S[lp.rows.buff].mouseOver = nil
    Equal(table.concat(ns.BarData("cd").spells, ",") .. " " .. S[w.note].text,
        "Moonfire@1 Fixed ranks can't go on the Buffs bar, which counts every rank already.", "dragged onto the Buffs row, it stays")
end

-- Swapping: an icon dropped onto another trades places with it ------------------------------

do
    Environment()
    Book(true)
    Display()
    ns = Load({ useBars = true, prdSkin = false })
    B = ns.Bars
    local function List(key) return table.concat(ns.BarData(key).spells, ",") end
    local function Lists() return List("cd") .. " | " .. List("util") .. " | " .. List("buff") .. " | " .. List("debuff") end
    -- On one bar, by place in its list: just the two move.
    for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
    local ok, said = B:Swap("cd", 1, 3)
    Equal(tostring(ok) .. " " .. said .. " " .. List("cd"), "true Swapped Moonfire and Overpower. Overpower,Wrath,Moonfire",
        "two entries on a bar swap places, the one between staying put")
    Equal(tostring(B:Swap("cd", 2, 2)) .. " " .. tostring(B:Swap("cd", 1, 9)) .. " " .. List("cd"), "false false Overpower,Wrath,Moonfire",
        "not with itself or with nothing")

    -- The Layout page: the icons as drawn in each row.
    SlashCmdList.FECM("")
    w = FECMFrame
    w:Select("layout")
    local lp = w.pages.layout
    local rows = lp.rows
    -- Holds a tile over another tile (in its row, as in the game) or just a
    -- row, then lets go. Gives the footer while it was held and what was
    -- outlined: the icon under it, the row, or nothing.
    local function Drag(tile, onto, row)
        S[tile].scripts.OnDragStart(tile)
        if row then S[row].mouseOver = true end
        if onto then S[onto].mouseOver = true end
        S[lp.ghost].scripts.OnUpdate(lp.ghost)
        local mark = S[lp.mark]
        local at = mark.shown and mark.points[1] and mark.points[1][2]
        local where = not mark.shown and "none" or at == onto and "icon" or row and at == row.strip and "row" or "elsewhere"
        local seen = S[w.note].text .. " | " .. where
        S[tile].scripts.OnDragStop(tile)
        if row then S[row].mouseOver = nil end
        if onto then S[onto].mouseOver = nil end
        return seen
    end
    local cd, util, buff = rows.cd, rows.util, rows.buff
    -- The reported case: two icons on the same bar, one dropped on the other.
    Equal(Drag(cd.tiles[3], cd.tiles[1], cd), "Let go to swap Moonfire and Overpower. | icon",
        "held over an icon in its own row: that one outlined, and the footer says they'll swap")
    Equal(S[lp.mark].border[1], .69, "outlined in the accent")
    Equal(tostring(S[lp.ghost.texture].desaturated), "false", "the held icon in full colour")
    Equal(List("cd") .. " | " .. S[w.note].text, "Moonfire,Wrath,Overpower | Swapped Moonfire and Overpower.",
        "dropped on it, the two swap places in the row")
    Equal(cd.tiles[1].name .. " " .. cd.tiles[3].name .. " " .. tostring(S[lp.mark].shown) .. " " .. tostring(w.dragging),
        "Moonfire Overpower false nil", "drawn that way, the outline and the drag note gone")
    -- An empty spot in its own row, or its own spot: nothing changes.
    Equal(cd.tiles[6].name, nil, "an empty spot")
    Equal(Drag(cd.tiles[1], cd.tiles[6], cd), "Let go to leave Moonfire where it is. | none", "over an empty spot in its own row, nothing outlined")
    Equal(Drag(cd.tiles[1], cd.tiles[1], cd), "Let go to leave Moonfire where it is. | none", "nor over its own spot")
    Equal(List("cd"), "Moonfire,Wrath,Overpower", "and letting go there changes nothing")
    -- Another class's spell (a shared profile) isn't drawn, and stays put.
    table.insert(ns.BarData("cd").spells, 2, "Garrote")
    w:Refresh()
    Equal(cd.tiles[2].name, "Wrath", "another class's spell isn't drawn")
    Drag(cd.tiles[1], cd.tiles[2], cd)
    Equal(List("cd"), "Wrath,Garrote,Moonfire,Overpower", "swapped round it, it stays where it was")
    table.remove(ns.BarData("cd").spells, 2)

    -- Between two rows: each takes the other's place on the other's bar.
    B:Assign("Walk on Air", "util")
    B:Assign("Attack", "util")
    w:Refresh()
    Equal(Drag(util.tiles[1], cd.tiles[2], cd), "Let go to swap Walk on Air and Moonfire. | icon",
        "held over an icon in another row: outlined, and the footer says they'll swap")
    Equal(Lists() .. " | " .. S[w.note].text, "Wrath,Walk on Air,Overpower | Moonfire,Attack |  |  | Swapped Walk on Air and Moonfire.",
        "the two swap bars, each in the other's place")
    -- An empty spot in another row still moves it there, at the end.
    Equal(Drag(cd.tiles[1], util.tiles[5], util), "Let go to move Wrath to Utility. | row",
        "held over another row's empty spot: that row outlined, and the footer says it moves there")
    Equal(Lists() .. " | " .. S[w.note].text, "Walk on Air,Overpower | Moonfire,Attack,Wrath |  |  | Moved Wrath to Utility.",
        "and letting go moves it to the end of that bar")
    -- Between a cooldown bar and the Buffs bar.
    B:SetAura("buff", "Thorns", true)
    w:Refresh()
    Equal(Drag(buff.tiles[1], cd.tiles[1], cd), "Let go to swap Thorns and Walk on Air. | icon", "held over Walk on Air")
    Equal(Lists() .. " | " .. S[w.note].text, "Thorns,Overpower | Moonfire,Attack,Wrath | Walk on Air |  | Swapped Thorns and Walk on Air.",
        "Buffs and Cooldowns swap too")
    B:Assign("Thorns", nil)
    B:Assign("Walk on Air", "cd")
    B:SetAura("buff", "Walk on Air", false)
    Equal(Lists(), "Overpower,Walk on Air | Moonfire,Attack,Wrath |  | ", "set up again")

    -- Only what each bar can show, once: otherwise nothing moves and the
    -- footer says why.
    B:SetAura("buff", "Thorns", true)
    B:Assign("Moonfire@1", "cd")
    w:Refresh()
    local before = Lists()
    -- Held over an icon it can't swap with, the footer already says why:
    -- nothing outlined, the held icon greyed.
    Equal(Drag(cd.tiles[3], buff.tiles[1], buff),
        "Can't swap: Fixed ranks can't go on the Buffs bar, which counts every rank already. | none",
        "held over an icon it can't swap with: the footer says why before letting go, nothing outlined")
    Equal(tostring(S[lp.ghost.texture].desaturated), "true", "and the held icon greyed")
    Equal(Lists() .. " | " .. S[w.note].text, before .. " | Fixed ranks can't go on the Buffs bar, which counts every rank already.",
        "a fixed rank can't swap onto Buffs")
    B:SetAura("buff", "Clearcasting", true)
    ok, said = B:Trade("buff", "Clearcasting", "cd", "Overpower")
    Equal(tostring(ok) .. " " .. tostring(said), "false Procs only go on the Buffs bar.", "a proc can't swap onto Cooldowns")
    B:Assign("family:healing", "util")
    ok, said = B:Trade("util", "family:healing", "buff", "Thorns")
    Equal(tostring(ok) .. " " .. tostring(said), "false Items can't go on the Buffs bar.", "nor an item onto Buffs")
    B:Assign("Thorns", "util")
    ok, said = B:Trade("buff", "Thorns", "cd", "Overpower")
    Equal(tostring(ok) .. " " .. tostring(said), "false Thorns is already on Utility.", "nor onto one cooldown bar while it's on the other")
    B:SetAura("debuff", "Moonfire", true)
    B:SetAura("debuff", "Wrath", true)
    ok, said = B:Trade("debuff", "Moonfire", "util", "Attack")
    Equal(tostring(ok) .. " " .. tostring(said), "false Moonfire is already on Utility.", "nor onto a cooldown bar it's already on")
    ok, said = B:Trade("util", "Moonfire", "debuff", "Wrath")
    Equal(tostring(ok) .. " " .. tostring(said), "false Moonfire is already on Debuffs.", "nor onto an aura bar it's already on")
    B:SetAura("buff", "Clearcasting", false)
    Equal(Lists(), "Overpower,Walk on Air,Moonfire@1 | Moonfire,Attack,Wrath,family:healing,Thorns | Thorns | Moonfire,Wrath",
        "nothing moved")
    -- A paladin's buff added by name shows on your Buffs bar only: it doesn't
    -- swap or move onto a cooldown bar, where it would be hidden with no icon
    -- left to drag it back.
    B:Add("buff", "Blessing of Might")
    w:Refresh()
    before = Lists()
    Equal(buff.tiles[2].name, "Blessing of Might", "a paladin's buff on the Buffs row")
    Equal(Drag(buff.tiles[2], cd.tiles[1], cd), "Can't swap: Blessing of Might can't show on the Cooldowns bar for you. | none",
        "held over a Cooldowns icon: the footer says why")
    Equal(Lists() .. " | " .. S[w.note].text, before .. " | Blessing of Might can't show on the Cooldowns bar for you.",
        "and letting go there leaves both where they were")
    ok, said = B:Trade("cd", "Overpower", "buff", "Blessing of Might")
    Equal(tostring(ok) .. " " .. tostring(said), "false Blessing of Might can't show on the Cooldowns bar for you.",
        "nor does a Cooldowns icon swap with it")
    ok, said = B:Transfer("buff", "util", "Blessing of Might")
    Equal(tostring(ok) .. " " .. tostring(said) .. " | " .. Lists(),
        "false Blessing of Might can't show on the Utility bar for you. | " .. before, "nor is it moved to another row")
    B:SetAura("buff", "Blessing of Might", false)

    -- The Buffs row: a joined group moves whole, and stays on its bar.
    B:SetAura("buff", "Nature's Grace", true)
    B:SetJoined("buff", 2, true)
    B:SetAura("buff", "Walk on Air", true)
    w:Refresh()
    Equal(Shape("buff") .. " | " .. buff.tiles[1].name .. " " .. buff.tiles[2].name, "Thorns+Nature's Grace, Walk on Air | Thorns Walk on Air",
        "a joined pair is one icon on the Layout page")
    Equal(Drag(buff.tiles[2], buff.tiles[1], buff), "Let go to swap Walk on Air and Thorns. | icon", "held over the pair")
    Equal(Shape("buff") .. " | " .. S[w.note].text, "Walk on Air, Thorns+Nature's Grace | Swapped Walk on Air and Thorns.",
        "the pair and the icon swap, the pair still joined")
    Equal(B:Trade("buff", "Thorns", "buff", "Nature's Grace"), false, "a group doesn't swap with itself")
    ok, said = B:Trade("buff", "Thorns", "cd", "Overpower")
    Equal(tostring(ok) .. " " .. tostring(said) .. " | " .. Shape("buff") .. " | " .. List("cd"),
        "false Joined icons only swap on their own bar. | Walk on Air, Thorns+Nature's Grace | Overpower,Walk on Air,Moonfire@1",
        "a joined icon doesn't swap onto another bar")
    ok, said = B:Trade("cd", "Overpower", "buff", "Thorns")
    Equal(tostring(ok) .. " " .. tostring(said), "false Joined icons only swap on their own bar.", "nor does another bar's icon swap into one")

    -- In a fight: swapped as moving is, the Buffs bar catching up once it's over.
    lockdown = true
    containerCallsInCombat = 0
    ok = B:Trade("buff", "Walk on Air", "buff", "Thorns")
    Equal(tostring(ok) .. " " .. Shape("buff") .. " " .. tostring(B:Get("buff").pendingLayout) .. " " .. containerCallsInCombat,
        "true Thorns+Nature's Grace, Walk on Air true 0", "saved at once, the Buffs bar untouched till the fight ends")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(B:Get("buff").pendingLayout, nil, "and redrawn after it")
    -- A join an old profile kept for the entry arriving doesn't join it to
    -- the icon before its new place.
    B:Assign("Walk on Air", nil)
    ns.Joins("buff").Attack = true
    ok = B:Trade("util", "Attack", "buff", "Walk on Air")
    Equal(tostring(ok) .. " " .. Shape("buff") .. " | " .. List("util"),
        "true Thorns+Nature's Grace, Attack | Moonfire,Walk on Air,Wrath,family:healing,Thorns", "it arrives on its own")
    B:Assign("Walk on Air", "cd")
    B:Swap("cd", 2, 3)
    w:Refresh()
    -- Dragged off still takes it off.
    Equal(Drag(cd.tiles[1]), "Let go to take Overpower off Cooldowns. | none", "held off the rows: the footer says it comes off")
    Equal(tostring(S[lp.ghost.texture].desaturated), "true", "and the held icon greyed")
    Equal(List("cd") .. " | " .. S[w.note].text, "Walk on Air,Moonfire@1 | Took Overpower off Cooldowns.", "and it does")
    -- In a profile shared with a rogue, a Buffs icon joined only to the
    -- rogue's buff (hidden for you) looks like one on its own: the footer
    -- says why it stays on its bar. In its own row it still swaps.
    B:SetAura("buff", "Evasion", true)
    B:SetJoined("buff", 4, true)
    w:Refresh()
    Equal(Shape("buff") .. " | " .. buff.tiles[2].name, "Thorns+Nature's Grace, Attack+Evasion | Attack",
        "Attack joined to the rogue's Evasion, drawn on its own")
    local hidden = "Attack is joined to another character's spell, so it only swaps on Buffs."
    Equal(Drag(buff.tiles[2], cd.tiles[1], cd), "Can't swap: " .. hidden .. " | none", "held over another row's icon: the footer says why")
    ok, said = B:Trade("cd", "Walk on Air", "buff", "Attack")
    Equal(tostring(ok) .. " " .. tostring(said) .. " | " .. List("cd"), "false " .. hidden .. " | Walk on Air,Moonfire@1",
        "nor does another row's icon swap into it")
    Equal(Drag(buff.tiles[2], buff.tiles[1], buff), "Let go to swap Attack and Thorns. | icon", "in its own row it swaps")
    Equal(Shape("buff"), "Attack+Evasion, Thorns+Nature's Grace", "the rogue's buff going with it")
    Equal(#printed, 0, "no errors from swapping")
end

-- A Buffs or Debuffs bar dragged as a fight starts is let go first ---------------------------

do
    Environment()
    ns = Load({ useBars = true })
    B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetUnlocked(true)
    local bar = B:Get("buff")
    S[bar.mover].scripts.OnDragStart(bar.mover)
    Equal(bar.dragging, true, "dragging")
    S[bar].cx, S[bar].cy = 620, 450
    Fire("PLAYER_REGEN_DISABLED")
    Equal(tostring(bar.dragging) .. " " .. tostring(S[bar].last.StopMovingOrSizing ~= nil), "nil true",
        "let go as the fight starts, before it's locked")
    Equal(ns.BarData("buff").x, 120, "and placed where it was")
    lockdown = true
    local points = #S[bar].points
    S[bar].last.StopMovingOrSizing = nil
    S[bar.mover].scripts.OnDragStop(bar.mover)
    Equal(tostring(S[bar].last.StopMovingOrSizing) .. " " .. #S[bar].points, "nil " .. points, "the late drag stop moves nothing in the fight")
    S[bar.mover].scripts.OnDragStart(bar.mover)
    Equal(bar.dragging, nil, "and no drag starts in one")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(#printed, 0, "no errors from dragging into a fight")
end

-- Each class's debuffs, from Blizzard's own spell data -------------------------------------

local function Has(list, name)
    for _, item in ipairs(list) do if item == name then return true end end
    return false
end
local druid = ns.DEBUFFS.DRUID
Equal(tostring(Has(druid, "Moonfire")) .. " " .. tostring(Has(druid, "Faerie Fire")) .. " " .. tostring(Has(druid, "Rake")),
    "true true true", "a druid's debuffs: Moonfire, Faerie Fire, Rake")
Equal(tostring(Has(druid, "Wrath")) .. " " .. tostring(Has(druid, "Thorns")), "false false", "not a plain nuke or a buff")
Equal(tostring(Has(ns.DEBUFFS.ROGUE, "Rupture")) .. " " .. tostring(Has(ns.DEBUFFS.WARRIOR, "Sunder Armor")), "true true",
    "every class has its own")
-- A talent's debuff with a name of its own and no row (a player missed it):
-- Improved Shadow Bolt's Shadow Vulnerability, a warlock's, as the mage's
-- Fire Vulnerability is a mage's.
Equal(tostring(Has(ns.DEBUFFS.WARLOCK, "Shadow Vulnerability")) .. " " .. tostring(ns.SPELL_CLASSES["Shadow Vulnerability"])
    .. " " .. tostring(ns.RANKS["Shadow Vulnerability"] and ns.RANKS["Shadow Vulnerability"][1])
    .. " " .. tostring(Has(ns.DEBUFFS.MAGE, "Shadow Vulnerability")) .. " " .. tostring(Has(ns.DEBUFFS.MAGE, "Fire Vulnerability")),
    "true WARLOCK 17794 false true", "a warlock's Debuffs search offers Shadow Vulnerability")
-- The rest an audit of every class found after that (2026-11-13): at least
-- one per class, each in its own class's list only, and the class it belongs
-- to; a tauren's War Stomp in every list (the search keeps it to tauren).
do
    local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
    local function Lists(name)
        local found = {}
        for _, class in ipairs(CLASS_ORDER) do
            if Has(ns.DEBUFFS[class], name) then found[#found + 1] = class end
        end
        return table.concat(found, " ")
    end
    local out = {}
    for _, name in ipairs({ "Charge Stun", "Deep Wound", "Stun", "Consecration", "Freezing Trap", "Frost Trap", "Explosive Trap",
        "Intimidation", "Deadly Poison", "Wound Poison", "Blackout", "Penance", "Frostbrand Attack", "Ignite", "Winter's Chill",
        "Spell Lock", "Seduction", "Hurricane", "Starfire Stun" }) do
        out[#out + 1] = name .. "=" .. Lists(name) .. "/" .. tostring(ns.SPELL_CLASSES[name])
    end
    Equal(table.concat(out, ", "), "Charge Stun=WARRIOR/WARRIOR, Deep Wound=WARRIOR/WARRIOR, Stun=PALADIN/PALADIN,"
        .. " Consecration=PALADIN/PALADIN, Freezing Trap=HUNTER/HUNTER, Frost Trap=HUNTER/HUNTER, Explosive Trap=HUNTER/HUNTER,"
        .. " Intimidation=HUNTER/HUNTER, Deadly Poison=ROGUE/ROGUE, Wound Poison=ROGUE/ROGUE, Blackout=PRIEST/PRIEST,"
        .. " Penance=PRIEST/PRIEST, Frostbrand Attack=SHAMAN/SHAMAN, Ignite=MAGE/MAGE, Winter's Chill=MAGE/MAGE,"
        .. " Spell Lock=WARLOCK/WARLOCK, Seduction=WARLOCK/WARLOCK, Hurricane=DRUID/DRUID, Starfire Stun=DRUID/DRUID",
        "the debuffs the search missed, each in its own class's list only")
    Equal(Lists("War Stomp") .. " " .. tostring(ns.SPELL_CLASSES["War Stomp"]) .. " " .. ns.SPELL_RACES["War Stomp"],
        "WARRIOR PALADIN HUNTER ROGUE PRIEST SHAMAN MAGE WARLOCK DRUID nil 6", "War Stomp in every class's list, a tauren's alone")
    -- Each lit by its own debuff's ID: a poison's on the target (not the
    -- craft alone), a trap's on whatever springs it, Turn Evil's (the talent
    -- turns Turn Undead into it, 30 sec), and the IDs two listed names lacked:
    -- Frost and Ice Armor's Chilled, Nature's Grasp's Entangling Roots.
    local function Holds(name, ...)
        local seen, out = {}, {}
        for _, id in ipairs(ns.RANKS[name] or {}) do seen[id] = true end
        for _, id in ipairs({ ... }) do out[#out + 1] = tostring(seen[id] == true) end
        return table.concat(out, " ")
    end
    Equal(Holds("Deadly Poison", 2818, 2835) .. " " .. tostring(ns.AURA_ONLY[2818]) .. " | " .. Holds("Freezing Trap", 3355, 14308, 14309)
        .. " " .. Holds("Frost Trap", 13810) .. " | " .. Holds("Turn Evil", 1328374, 1328373, 1328372) .. " " .. ns.COOLDOWNS[1328372]
        .. " " .. tostring(Has(ns.DEBUFFS.PALADIN, "Turn Evil")) .. " | " .. Holds("Chilled", 12484, 6136, 7321)
        .. " | " .. Holds("Entangling Roots", 339, 19975, 19974, 19973, 19972, 19971, 19970),
        "true true nil | true true true true | true true true 30 true | true true true | true true true true true true true",
        "each by its own debuff's ID: Deadly Poison's, a trap's, Turn Evil's, Chilled's and Entangling Roots' other ones")
    -- Those debuff IDs, and the stun and root a pet and a trap give a
    -- hunter's Intimidation and Entrapment, are listed as no one's cast
    -- (ns.DEBUFF_AURAS), so no cooldown bar goes by one; the spells and
    -- talents beside them aren't.
    local aura = ns.DEBUFF_AURAS or {}
    Equal(tostring(aura[7922]) .. " " .. tostring(aura[12579]) .. " " .. tostring(aura[2818]) .. " " .. tostring(aura[1328372]) .. " "
        .. tostring(aura[24394]) .. " " .. tostring(aura[19185]) .. " | " .. tostring(aura[19577]) .. " " .. tostring(aura[19184]) .. " "
        .. tostring(aura[11180]) .. " " .. tostring(aura[2835]) .. " " .. tostring(aura[13809]) .. " " .. tostring(aura[1328370]),
        "true true true true true true | nil nil nil nil nil nil", "debuffs no one casts listed; the spells and talents beside them not")
    -- Two no one can give are gone: Long Daze (Improved Pummel is in no
    -- warrior's tree) and Curse of Idiocy (nothing teaches it); and Enchanted
    -- Flare, a Season of Discovery tome's (Forever has no runes).
    Equal(tostring(Has(ns.DEBUFFS.WARRIOR, "Long Daze")) .. " " .. tostring(ns.RANKS["Long Daze"]) .. " "
        .. tostring(ns.SPELL_CLASSES["Long Daze"]) .. " | " .. tostring(Has(ns.DEBUFFS.WARLOCK, "Curse of Idiocy")) .. " "
        .. tostring(ns.RANKS["Curse of Idiocy"]) .. " " .. tostring(ns.SPELL_CLASSES["Curse of Idiocy"]) .. " | "
        .. tostring(Lists("Enchanted Flare")) .. tostring(ns.RANKS["Enchanted Flare"]),
        "false nil nil | false nil nil | nil", "Long Daze, Curse of Idiocy and Enchanted Flare are offered to no one")
end
Equal(ns.RANKS["Jeff Dummy 1"], nil, "no test dummies")
-- Each race's spells, by race ID, from the same data: racials, passive ones
-- too, and class spells only some races get. Spells any race can have
-- aren't listed.
do
local races = ns.SPELL_RACES
Equal(races["Underwater Breathing"] .. " " .. races.Cannibalize .. " " .. races["Will of the Forsaken"] .. " " .. races["War Stomp"]
    .. " " .. races["Blood Fury"] .. " " .. races["Walk on Air"], "5 5 5 6 2 95 96",
    "the undead's racials (the passive one too), the tauren's, the orc's and the Skyborne's")
Equal(races["Touch of Weakness"] .. " " .. races["Hex of Weakness"] .. " " .. tostring(races["Holy Light"]) .. " " .. tostring(races["Serpent Sting"])
    .. " " .. tostring(races["Find Herbs"]), "5 8 nil nil nil", "a race's priest spells; class and profession spells any race can have aren't listed")
end

-- Taking a bar out, putting it back, and Reset ----------------------------------------------

Environment()
Display()
ns = Load({ useBars = true, prdSkin = false })
B, L = ns.Bars, ns.Layout
B:Assign("Moonfire", "cd")
B:Assign("Attack", "util")
B:SetAura("buff", "Thorns", true)
B:SetAura("debuff", "Moonfire", true)
L:Apply("pyramid")
SlashCmdList.FECM("")
w = FECMFrame
w:Select("layout")
lp = w.pages.layout
local confirm = w.confirm
lp.rows.debuff.out:Click()
Equal(S[confirm.shade].shown and S[confirm.dialog.title].text, "Take Debuffs out of your layout?", "the x asks first")
confirm.no:Click()
Equal(L:IsHidden("debuff"), false, "Cancel leaves it in")
lp.rows.debuff.out:Click()
confirm.yes:Click()
Equal(tostring(L:IsHidden("debuff")) .. " " .. tostring(InSight(B:Get("debuff"))), "true false",
    "taken out: it doesn't show, even with a debuff on it")
Equal(tostring(S[lp.rows.debuff].shown) .. " " .. tostring(S[lp.outButtons.debuff].shown), "false true",
    "its row is gone from the drawing, with a button to put it back")
Equal(table.concat(L:Rows(), ","), "cd,util,buff", "and from the rows you can swap")
Equal(table.concat(ns.BarData("debuff").spells, ","), "Moonfire", "its spells stay")
w:Select("debuff")
Equal(S[w.pages.bar.putBack].shown, true, "its own page says it's out, with Put back")
w:Select("layout")
-- Kept over a reload.
saved = ForeverEnhancedCooldownManagerDB
Environment(true)
Display()
ns = Load(saved)
Equal(tostring(ns.Layout:IsHidden("debuff")) .. " " .. ns.LayoutData().base, "true pyramid", "still out after a reload")
B, L = ns.Bars, ns.Layout
SlashCmdList.FECM("")
w = FECMFrame
w:Select("layout")
lp = w.pages.layout
confirm = w.confirm
lp.outButtons.debuff:Click()
Equal(tostring(L:IsHidden("debuff")) .. " " .. tostring(InSight(B:Get("debuff"))), "false true", "put back, it shows again")
-- All four out: after Live preview, two to a line, clear of Unlock bars and Reset positions.
for _, key in ipairs(ns.BAR_KEYS) do L:TakeOut(key) end
w:Refresh()
local wrapped = {}
for _, key in ipairs(ns.BAR_KEYS) do
    local q = S[lp.outButtons[key]].points[1]
    wrapped[#wrapped + 1] = q[4] .. " " .. q[5]
end
Equal(table.concat(wrapped, ", "), "204 9, 294 9, 204 31, 294 31", "the last two wrap to a second line")
for _, key in ipairs(ns.BAR_KEYS) do L:PutBack(key) end
w:Refresh()
-- Reset: the preset as first set up, asked first.
L:SetGap(4)
L:SetSpacing(3)
L:SetAcross("cd", 9)
lp.reset:Click()
Equal(S[confirm.dialog.title].text, "Reset your layout?", "Reset asks first")
confirm.yes:Click()
local reset = ns.LayoutData()
Equal(reset.gap .. " " .. reset.spacing .. " " .. ns.BarData("cd").perRow .. " " .. tostring(reset.preset) .. " " .. S[w.note].text,
    "0 0 6 pyramid Pyramid is back as it was first set up.", "the preset back as it was, rows and icons flush")
L:Undo()
Equal(ns.BarData("cd").perRow .. " " .. ns.LayoutData().gap, "9 4", "and Undo puts your changes back")

-- Finding a debuff and picking its spot ------------------------------------------------------

L:Reset()
w:Refresh()
local search = lp.search
S[search].scripts.OnEditFocusGained(search)
Equal(S[lp.results].shown and lp.found[1].spell, "Moonfire", "your class's debuffs, the ones you know first")
search:SetText("fae")
S[search].scripts.OnTextChanged(search, true)
Equal(lp.found[1].spell .. " " .. tostring(S[lp.found[2]].shown), "Faerie Fire false", "narrowed as you type")
Equal(S[lp.found[1].name].colour[1], ns.Theme.MUTED[1], "greyed while you haven't learned it")
lp.found[1]:Click()
Equal(S[lp.dragHint].text .. " " .. tostring(S[lp.cancel].shown) .. " " .. tostring(S[lp.rows.debuff.target].shown),
    "Click a spot in the Debuffs row for Faerie Fire. true true", "then it asks for a spot in the Debuffs row")
lp.rows.cd.tiles[1]:Click()
Equal(S[w.note].text .. " " .. #ns.BarData("debuff").spells, "Debuffs go in the Debuffs row. 1", "only there")
lp.rows.debuff.tiles[1]:Click()
Equal(table.concat(ns.BarData("debuff").spells, ",") .. " " .. S[w.note].text, "Faerie Fire,Moonfire Added Faerie Fire to Debuffs.",
    "put in the spot you picked")
Equal(S[lp.dragHint].text .. " " .. tostring(S[lp.cancel].shown), "Drag spells onto a row. Hover it to change it. false",
    "and back to normal")
-- Changed your mind: Cancel.
search:SetText("demoral")
S[search].scripts.OnTextChanged(search, true)
lp.found[1]:Click()
Equal(S[lp.dragHint].text, "Click a spot in the Debuffs row for Demoralizing Roar.", "another debuff picked")
lp.cancel:Click()
Equal(tostring(S[lp.cancel].shown) .. " " .. tostring(S[lp.rows.debuff.target].shown), "false false", "Cancel puts things back")
lp.rows.debuff.tiles[1]:Click()
Equal(table.concat(ns.BarData("debuff").spells, ","), "Faerie Fire,Moonfire", "and nothing is added")
Equal(lp.drawError, nil, "the Layout page drew without errors")
-- An undead priest finds the undead priest's Touch of Weakness, not the troll
-- priest's Hex of Weakness, which would never show for it.
_G.UnitClass = function() return "Priest", "PRIEST" end
_G.UnitRace = function() return "Undead", "Scourge", 5 end
search:SetText("weakness")
S[search].scripts.OnTextChanged(search, true)
Equal(lp.found[1].spell .. " " .. tostring(S[lp.found[2]].shown), "Touch of Weakness false", "your race's debuffs only")
-- The debuffs an audit found (2026-11-13). War Stomp is in every class's
-- list: a tauren warrior finds it, an orc warrior doesn't. A warrior finds
-- Deep Wound, a mage doesn't. And each lights for its other IDs on the
-- Debuffs bar: a paladin's Turn Undead for Turn Evil's (the talent turns one
-- into the other), a druid's Entangling Roots for Nature's Grasp's roots, a
-- mage's Chilled for Frost and Ice Armor's chill.
do
    local function First(text)
        search:SetText(text)
        S[search].scripts.OnTextChanged(search, true)
        return tostring(S[lp.found[1]].shown and lp.found[1].spell)
    end
    _G.UnitClass = function() return "Warrior", "WARRIOR" end
    _G.UnitRace = function() return "Tauren", "Tauren", 6 end
    local tauren = First("stomp")
    _G.UnitRace = function() return "Orc", "Orc", 2 end
    local orc, warrior = First("stomp"), First("deep wound")
    _G.UnitClass = function() return "Mage", "MAGE" end
    Equal(tauren .. " " .. orc .. " | " .. warrior .. " " .. First("deep wound"), "War Stomp false | Deep Wound false",
        "War Stomp for a tauren only; Deep Wound for a warrior only")
    local function Watches(name, ...)
        local entry, seen, out = ns.Spells:Find(name), {}, {}
        for _, id in ipairs(entry and entry.ids or {}) do seen[id] = true end
        for _, id in ipairs({ ... }) do out[#out + 1] = tostring(seen[id] == true) end
        return table.concat(out, " ")
    end
    local chilled = tostring(B:Add("debuff", "Chilled")) .. " " .. Watches("Chilled", 12484, 6136, 7321)
    _G.UnitClass = function() return "Paladin", "PALADIN" end
    local turn = tostring(B:Add("debuff", "Turn Undead")) .. " " .. Watches("Turn Undead", 2878, 10326, 1328374, 1328373, 1328372)
    _G.UnitClass = function() return "Druid", "DRUID" end
    Equal(turn .. " | " .. tostring(B:Add("debuff", "Entangling Roots")) .. " " .. Watches("Entangling Roots", 339, 19975, 19970)
        .. " | " .. chilled, "true true true true true true | true true true true | true true true true",
        "Turn Undead lit by Turn Evil's turn, Entangling Roots by Nature's Grasp's roots, Chilled by Frost and Ice Armor's")
    -- Demonic Sacrifice (a player's report: it glowed as missing while up):
    -- the buff is the sacrificed demon's own spell, one per demon.
    _G.UnitClass = function() return "Warlock", "WARLOCK" end
    B:Add("buff", "Demonic Sacrifice")
    Equal(Watches("Demonic Sacrifice", 18788, 18789, 18790, 18791, 18792), "true true true true true",
        "Demonic Sacrifice lit by each demon's buff (imp, voidwalker, succubus, felhunter)")
end
search:SetText("")
S[search].scripts.OnEditFocusLost(search)
_G.UnitClass = function() return "Druid", "DRUID" end
_G.UnitRace = function() return "Skyborne", "Skyborne", 96 end

-- A first install: the window and a welcome ------------------------------------------

-- Nothing new to show: the window opens instead, a moment after login and
-- never in combat, offering the tour.
do
    Environment()
    _G.FECMFrame, _G.FECMTour, _G.FECMNotes = nil, nil, nil
    ns = Load(nil)
    Equal(FECMFrame, nil, "a first install waits a moment to open the window")
    lockdown = true
    for _, timer in ipairs(timers) do timer() end
    Equal(FECMFrame, nil, "not in combat")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    local tw, box = FECMFrame, FECMTour
    Equal(tw ~= nil and S[tw].shown, true, "then the window opens")
    Equal(S[box].shown and S[box.title].text, "WELCOME", "with a welcome")
    Equal(S[box.next.label].text .. "|" .. S[box.skip.label].text .. "|" .. tostring(S[box.back].shown),
        "Take the tour|Skip|false", "offering the tour, or Skip")
    Equal(FECMNotes == nil or not S[FECMNotes].shown, true, "and no What's new")
    box.skip:Click()
    Equal(S[box].shown, false, "Skip closes the welcome")
    Equal(S[tw].shown and S[tw.note].text, "Take the tour any time from the General page, or with /ccm tour.",
        "leaving the window open, and saying where the tour is")
    -- Once only.
    local saved = ForeverEnhancedCooldownManagerDB
    Environment(true)
    _G.FECMFrame, _G.FECMTour = nil, nil
    ns = Load(saved)
    for _, timer in ipairs(timers) do timer() end
    Equal(FECMFrame == nil and FECMTour == nil, true, "the welcome only comes once")
end

-- The tour --------------------------------------------------------------------------------

-- In a function of its own: the main chunk is near Lua's limit of 200 locals.
;(function()
    Environment()
    _G.FECMFrame, _G.FECMTour = nil, nil
    ns = Load({ useBars = false })
    -- Ticks as wide as their labels while the window is made, so the Cast bar
    -- step's two ticks differ.
    local fixedWidth = Proto.GetStringWidth
    Proto.GetStringWidth = function(self) return #(S[self].text or "") * 6 end
    SlashCmdList.FECM("tour")
    Proto.GetStringWidth = fixedWidth
    local tw, box = FECMFrame, FECMTour
    local function Outlined() return S[box.outline].points[1][2] end
    local function Anchor() local p = S[box].points[1]; return p[1] .. " " .. p[3] end
    Equal(S[tw].shown and S[box].shown, true, "/ccm tour opens the window with the tour")
    Equal(S[box.count].text .. " " .. S[box.title].text, "1 of 9 THE MENU", "nine steps, the menu first")
    Equal(Outlined() == tw.navFrame and S[box.outline].shown, true, "outlining the menu")
    Equal(Anchor(), "TOPLEFT TOPRIGHT", "its box beside it")
    Equal(S[box.back].shown, false, "no Back on the first step")
    box.next:Click()
    Equal(tw.selected .. " " .. S[box.title].text, "general SWITCH YOUR BARS ON", "Next opens the General page")
    Equal(Outlined(), tw.useBars, "outlining Use my bars")
    Equal(S[box.text].text:find("Try it: tick it.", 1, true) ~= nil, true, "asking you to try it")
    S[box].scripts.OnUpdate(box, .3)
    Equal(S[box.title].text, "SWITCH YOUR BARS ON", "waiting until you do")
    KeepManager(function() tw.useBars:Click() end)
    S[box].scripts.OnUpdate(box, .1)
    Equal(S[box.title].text, "SWITCH YOUR BARS ON", "looking a few times a second, not every frame")
    S[box].scripts.OnUpdate(box, .2)
    Equal(tw.selected .. " " .. S[box.title].text, "cd ADD SPELLS", "ticking it moves the tour on by itself")
    Equal(Outlined() == tw.pages.bar.listPanel and Anchor() == "BOTTOMLEFT TOPLEFT", true, "the spell list, the box above it")
    ns.Bars:Assign("Moonfire", "cd")
    S[box].scripts.OnUpdate(box, .3)
    Equal(S[box.title].text, "THIS BAR'S OPTIONS", "adding a spell moves it on")
    Equal(Outlined(), tw.pages.bar.optionsArea, "outlining the bar's options")
    box.back:Click()
    Equal(S[box.title].text, "ADD SPELLS", "Back goes back a step")
    S[box].scripts.OnUpdate(box, .3)
    Equal(S[box.title].text, "ADD SPELLS", "a step done before doesn't skip itself")
    box.next:Click()
    tw:Select("look")
    Equal(S[box].shown and not S[box.outline].shown, true, "on another page the outline hides, the box stays")
    tw:Select("util")
    Equal(S[box.outline].shown, true, "any bar's page counts as the bar page")
    box.next:Click()
    Equal(tw.selected .. " " .. S[box.title].text, "layout LAYOUTS", "Layouts next")
    local cards = tw.pages.layout.cards
    Equal(Outlined() == cards[1] and S[box.outline].points[2][2] == cards[#cards], true, "outlining every preset")
    box.next:Click()
    Equal(tw.selected .. " " .. S[box.title].text, "look THE LOOK", "then the Look page")
    Equal(Outlined(), tw.lookOptions, "its choices")
    Equal(S[box.text].text:find("already has the new look", 1, true) ~= nil, true, "the look on: the Cooldown Manager has it")
    -- Only said when it's true: ticked but not reloaded yet, unticked, or
    -- unticked since login, the step says what happens.
    local function Again()
        box.back:Click()
        box.next:Click()
        return S[box.text].text
    end
    ns.loaded.skin = false
    Equal(Again():find("Reload to apply, and Blizzard's Cooldown Manager gets the new look.", 1, true), 1,
        "ticked but not reloaded: reload to apply")
    ns.Set("skin", false)
    Equal(Again():find("Tick Apply this look to the Cooldown Manager, then reload", 1, true), 1, "unticked: tick it, then reload")
    ns.loaded.skin = true
    local text = Again()
    Equal(tostring(text:find("gets its own look back after a reload", 1, true) ~= nil) .. " " .. tostring(text:find("already has", 1, true)),
        "true nil", "unticked since login: it goes back to its own look at the next reload")
    ns.Set("skin", true)
    Equal(Again():find("already has the new look", 1, true) ~= nil and tw.selected .. " " .. S[box.title].text, "look THE LOOK",
        "ticked again: as before")
    -- Blizzard's off because your bars came on: nothing's wrong, and its Turn
    -- on isn't what the step points at.
    C_CVar.SetCVar("cooldownViewerEnabled", "0")
    Equal(Again():find("Your bars replaced Blizzard's Cooldown Manager", 1, true) ~= nil and Outlined() == tw.lookOptions, true,
        "bars on and Blizzard's off: the step says why, and points at the look")
    C_CVar.SetCVar("cooldownViewerEnabled", "1")
    Again()
    box.next:Click()
    Equal(tw.selected .. " " .. S[box.title].text, "cast CAST BAR", "the Cast bar page")
    -- Both its ticks outlined as one part, with the box and its arrow under
    -- the swing timer's tick, never over it.
    local cp = tw.pages.cast
    local ticks = S[cp.ticks]
    Equal(Outlined() == cp.ticks and S[box.outline].points[2][2] == cp.ticks, true, "outlining both ticks")
    Equal(ticks.points[1][1] .. " " .. tostring(ticks.points[1][2] == cp.shown) .. " " .. ticks.points[2][1] .. " "
        .. tostring(ticks.points[2][2] == cp.swing) .. " " .. ticks.points[2][3] .. " " .. tostring(ticks.shown),
        "TOPLEFT true BOTTOMLEFT true BOTTOMLEFT true", "from the top of the cast bar's tick to the bottom of the swing timer's")
    Equal(S[cp.shown].width ~= S[cp.swing].width and ticks.width == math.max(S[cp.shown].width, S[cp.swing].width), true,
        "as wide as the wider tick")
    local swingBottom = S[cp.swing].points[1][3] - S[cp.swing].height
    local p = S[box].points[1]
    Equal(p[1] .. " " .. tostring(p[2] == cp.ticks) .. " " .. p[3] .. " " .. tostring(swingBottom + p[5] + 9 < swingBottom),
        "TOPLEFT true BOTTOMLEFT true", "the box and its arrow sit under the swing timer's tick")
    Equal(S[box.text].text:find("The second adds a swing timer", 1, true) ~= nil, true, "saying what the second tick is")
    box.next:Click()
    Equal(S[box.title].text .. " " .. Anchor(), "PROFILES TOPRIGHT BOTTOMRIGHT", "Profiles, the box lined up with its right end")
    Equal(Outlined(), tw.profileButton, "outlining the profile menu")
    -- Opened, the menu isn't covered: the box moves to its left, pointing at it.
    tw.profileButton:Click()
    Equal(tostring(S[tw.profilePanel].shown) .. " " .. Anchor() .. " " .. tostring(S[box].points[1][2] == tw.profilePanel)
        .. " " .. tostring(Outlined() == tw.profilePanel), "true TOPRIGHT TOPLEFT true true", "the menu open: the box beside it, outlining it")
    local arrow = S[box.arrow]
    Equal(tostring(arrow.shown) .. " " .. arrow.points[1][1] .. " " .. arrow.points[1][3] .. " "
        .. table.concat({ table.unpack(arrow.last.SetTexCoord, 1, 8) }, ","), "true LEFT TOPRIGHT 1,1,0,1,1,0,0,0",
        "its arrow on the right, facing the menu")
    tw.profileButton:Click()
    Equal(tostring(S[tw.profilePanel].shown) .. " " .. Anchor() .. " " .. tostring(Outlined() == tw.profileButton),
        "false TOPRIGHT BOTTOMRIGHT true", "closed again, the box goes back under the button")
    -- The menu already open as the step starts: beside it from the start.
    box.back:Click()
    tw.profileButton:Click()
    Equal(S[box.title].text .. " " .. Anchor(), "CAST BAR TOPLEFT BOTTOMLEFT", "other steps don't move for the menu")
    box.next:Click()
    Equal(S[box.title].text .. " " .. Anchor(), "PROFILES TOPRIGHT TOPLEFT", "the Profiles step starts beside the open menu")
    tw.profileButton:Click()
    Equal(Anchor(), "TOPRIGHT BOTTOMRIGHT", "and moves back as it closes")
    box.next:Click()
    Equal(S[box.count].text .. " " .. S[box.title].text, "9 of 9 THAT'S THE BASICS", "the last step")
    Equal(Outlined(), FECMMinimapButton, "pointing at the minimap button")
    Equal(S[box.text].text:find("with this button or /ccm", 1, true) ~= nil, true, "which opens these settings")
    Equal(S[box.next.label].text, "Done", "Done instead of Next")
    box.next:Click()
    Equal(S[box].shown, false, "Done ends the tour")
    Equal(S[tw].shown and S[tw.note].text, "That's the tour. Take the tour any time from the General page, or with /ccm tour.",
        "leaving the window open")
    Equal(ns.Get("useBars") and #ns.BarData("cd").spells, 1, "the tour only changed what you did yourself")

    -- Escape closes the window, ending the tour with it.
    tw:Select("general")
    tw.tour:Click()
    Equal(S[box].shown and S[box.title].text, "THE MENU", "Take the tour on the General page starts it again")
    CloseSpecialWindows()
    Equal(tostring(S[box].shown) .. " " .. tostring(S[tw].shown) .. " " .. tostring(ns.Tour:Active()), "false false false",
        "Escape closes the window and ends the tour")
    -- Closing the window ends it too.
    SlashCmdList.FECM("tour")
    tw.close:Click()
    SlashCmdList.FECM("")
    Equal(S[tw].shown and not S[box].shown, true, "closing the window ends the tour")

    -- With your bars already on, that step says so and waits for Next.
    SlashCmdList.FECM("tour")
    box.next:Click()
    Equal(S[box.text].text:find("They're already on.", 1, true) ~= nil, true, "a step already done says so")
    S[box].scripts.OnUpdate(box, 1)
    Equal(S[box.title].text, "SWITCH YOUR BARS ON", "and waits for Next")
    box.skip:Click()
    Equal(S[box].shown, false, "Skip tour ends it")

    -- Without the minimap button, the last step points at /ccm in the footer.
    tw:Select("general")
    tw.minimap:Click()
    Equal(ns.Get("minimap") == false and S[FECMMinimapButton].shown == false, true, "the General tick hides the minimap button")
    SlashCmdList.FECM("tour")
    for _ = 1, 8 do box.next:Click() end
    Equal(Outlined() == tw.versionText and Anchor() == "BOTTOMLEFT TOPLEFT", true, "without it, the last step points at the footer: Options > AddOns or /ccm")
    Equal(S[box.text].text:find("any time from Options > AddOns, or with /ccm.", 1, true) ~= nil, true, "and says so")
    box.next:Click()
    tw.minimap:Click()
    Equal(S[FECMMinimapButton].shown, true, "ticking it brings the button back")
end)()

-- What's new's tour: the steps an update added ------------------------------------------

-- In a function of its own: the main chunk is near Lua's limit of 200 locals.
;(function()
    -- No resource display here: each load would hook its bars' colours again,
    -- on top of every earlier load's, slowing every section after this one.
    -- Put back at the end.
    local display = _G.PersonalResourceDisplayFrame
    _G.PersonalResourceDisplayFrame = nil
    -- The version running: a release's from the TOC, or nil for a copy
    -- straight from the source ("dev").
    local function Running(version)
        _G.C_AddOns = version and { GetAddOnMetadata = function() return version end } or nil
    end
    local function Fresh(saved)
        Environment()
        _G.FECMFrame, _G.FECMTour, _G.FECMNotes = nil, nil, nil
        ns = Load(saved)
        for _, timer in ipairs(timers) do timer() end
    end
    local function Titles(list)
        local titles = {}
        for _, step in ipairs(list) do titles[#titles + 1] = step.title end
        return table.concat(titles, ", ")
    end
    local BASICS = "The menu, Switch your bars on, Add spells, This bar's options, Layouts, The look, Cast bar, Profiles, That's the basics"
    local NEW = "Keybinds on icons, Live preview, All bars"

    -- Versions, compared part by part as numbers.
    Running(nil)
    Fresh({ useBars = true, notesSeen = "dev" })
    local U = ns.UNRELEASED
    local function C(a, b) return tostring(ns.CompareVersions(a, b)) end
    Equal(table.concat({ C("1.0.0", "1.0.0"), C("1.1", "1.1.0"), C("1.10.0", "1.9.0"), C("1.0.1", "1.0.0"), C("1.9.9", "2.0"),
        C("v1.2.0", "1.2"), C("1.1.0-beta", "1.1.0"), C("2", "10") }, " "), "0 0 1 1 -1 0 0 -1",
        "versions compare part by part as numbers: 1.10 after 1.9, and a missing part is 0")
    Equal(U .. " " .. C(U, "1.0.0") .. " " .. C(U, "999.99.99") .. " " .. C("2.0.0", U) .. " " .. C(U, U), "Unreleased 1 1 -1 0",
        "the next update's placeholder comes after any release")
    Equal(C("dev", U) .. " " .. C("dev", "999.0") .. " " .. C("dev", "dev") .. " " .. C("1.0.0", "dev"), "1 1 0 -1",
        "and a copy straight from the source after that")
    Equal(table.concat({ C(nil, "1.0.0"), C("1.0.0", nil), C("", "1.0.0"), C("x", "1.0.0"), C(5, "1.0.0"), C({}, "dev"),
        C("Dev", "1.0.0") }, " "), "nil nil nil nil nil nil nil", "anything else isn't a version")

    -- Which steps: newer than the version seen, up to the one running.
    local Tour = ns.Tour
    -- 1.2.0's steps: after 1.1.0's in a copy from the source.
    local nextSteps = Tour:News("1.1.0")
    local NEXT = Titles(nextSteps)
    local TOTAL = 3 + #nextSteps -- from 1.0.0: 1.1.0's three, then the next update's
    Equal(NEXT:find("Healthstones and potions", 1, true) ~= nil and NEXT:find("Dim when ready", 1, true) ~= nil
        and nextSteps[1].version == "1.2.0", true,
        "1.2.0's steps, Healthstones and potions and Dim when ready among them")
    Equal(Titles(Tour:News("1.0.0")), NEW .. ", " .. NEXT, "from 1.0.0 to this copy: the three new steps, then the next update's")
    -- The newest steps there are: 1.9.0's five. 1.8.1's three before them, and 1.6.0's before
    -- those: here only Dim on cooldown, on the Cooldowns page: this druid knows no form, so Swap
    -- your icons stays out (Tools/TestForms.lua and Tools/TestPulse.lua tour it). 1.5.0's before
    -- those: here only Ready glow, as the Cooldown pulse's page isn't loaded (Tools/TestPulse.lua
    -- tours its steps).
    local latest, nine, eight, six, pulse, newest, waiting, unreleased = {}, {}, {}, {}, {}, {}, {}, {}
    released = {} -- (a global: this file's main chunk is at Lua's 200 locals)
    for _, step in ipairs(nextSteps) do
        -- (The newest update's come last: 1.11.0's, or the next update's while
        -- they wait for their number.)
        if step.version == ns.UNRELEASED or step.version == "1.11.0" or step.version == "1.13.0" or step.version == "1.14.1"
            or step.version == "1.14.2" or step.version == "1.14.4" or step.version == "1.14.5" or step.version == "1.14.6"
            or step.version == "1.14.7" or step.version == "1.14.8" then
            waiting[#waiting + 1] = step
        end
        -- (1.14.7's are the newest: Unlock all, 29 Dec 2026; Trigger glows waits for its page.)
        -- (The next update's own once it has one.)
        if step.version == ns.UNRELEASED then unreleased[#unreleased + 1] = step end
        -- (And the newest release's, while none wait: 1.14.8's, 31 Dec 2026.)
        if step.version == "1.14.8" then released[#released + 1] = step end
        if step.version == "1.9.0" then latest[#latest + 1] = step end
        if step.version == "1.9.1" then nine[#nine + 1] = step end
        if step.version == "1.10.0" then newest[#newest + 1] = step end
        if step.version == "1.8.1" then eight[#eight + 1] = step end
        if step.version == "1.6.0" then six[#six + 1] = step end
        if step.version == "1.5.0" then pulse[#pulse + 1] = step end
    end
    local LATEST, NINE, EIGHT, NEWEST = Titles(latest), Titles(nine), Titles(eight), Titles(newest)
    local BEFORE = "Ready glow, Dim on cooldown, " .. EIGHT .. ", "
    local LAST = LATEST .. ", " .. NINE .. ", " .. NEWEST .. (#waiting > 0 and (", " .. Titles(waiting)) or "")
    local TAIL = BEFORE .. LAST
    local NEWS_NOW = #unreleased > 0 and Titles(unreleased) or #released > 0 and Titles(released) or #waiting > 0 and Titles(waiting) or NEWEST
    Equal(tostring(#ns.KnownForms()) .. " " .. LATEST .. " | " .. EIGHT .. " | " .. Titles(six) .. " | " .. Titles(pulse) .. " | "
        .. NINE .. " | " .. NEWEST .. " | " .. tostring(NEXT:sub(-#TAIL) == TAIL),
        "0 Only when missing, Colour swatch, Icon details, Block design, Colour fade | One icon each, Glow when missing, Count ticks"
        .. " | Dim on cooldown | Ready glow | Tick sound | An icon's own settings, Extra bars | true",
        "1.10.0's two last, after 1.9.1's Tick sound (its Soul Shards are a warlock's), 1.9.0's five, straight after 1.8.1's three,"
        .. " 1.6.0's Dim on cooldown and 1.5.0's Ready glow (no form known here)")
    Equal(Titles(Tour:News(nil)) .. "|" .. Titles(Tour:News("nonsense")) .. "|" .. Titles(Tour:News("1.8.2")) .. "|"
        .. Titles(Tour:News("1.6.0")) .. "|" .. Titles(Tour:News("1.5.9")) .. "|" .. Titles(Tour:News("1.4.4")),
        -- (The newest there are: the next update's while they wait for their
        -- number, else 1.11.0's.)
        NEWS_NOW .. "|" .. NEWS_NOW .. "|" .. LAST .. "|"
        .. EIGHT .. ", " .. LAST
        .. "|Dim on cooldown, " .. EIGHT .. ", " .. LAST .. "|" .. TAIL,
        "no version seen, or one that isn't: the latest update's, the newest steps there are; after 1.8.2 1.9.0's too;"
        .. " after 1.6.0 1.8.1's too, after 1.5.9 1.6.0's too, after 1.4.4 1.5.0's too")
    Equal(Titles(Tour:News("0.9.0")), BASICS .. ", " .. NEW .. ", " .. NEXT,
        "versions skipped come together: the basics from 1.0.0, then the new ones")
    Equal(Titles(Tour:News("dev")) .. "|" .. Titles(Tour:News(U)), "|", "nothing when nothing is newer than what was seen")
    -- Short and plain: no em dashes, and the new steps no longer than the basics'.
    local plain, basics, longest = true, 0, 0
    for _, step in ipairs(Tour:News("0.9.0")) do
        local text = type(step.text) == "function" and step.text() or step.text
        local already = type(step.alreadyText) == "function" and step.alreadyText() or step.alreadyText
        local all = text .. " " .. step.title .. " " .. (step.try or "") .. " " .. (already or "")
        if all:find("\226\128\148", 1, true) then plain = false end
        if step.version ~= "1.0.0" then longest = math.max(longest, #text) else basics = math.max(basics, #text) end
    end
    Equal(tostring(plain) .. " " .. tostring(longest > 0 and longest <= basics), "true true", "the steps are plain, the new ones short")
    Equal(Tour:News("0.9.0")[1].text(), "Everything is in this list: Presets at the top, then your four bars, Look, Layout, Cast bar and General.",
        "the menu step without a Raid Timers page (a full restart after updating) doesn't name it")
    local keybinds = ns.Keybinds
    ns.Keybinds = nil
    Equal(Titles(Tour:News("1.0.0")), "Live preview, All bars, " .. NEXT, "the keybinds step waits for its file (a full restart after updating)")
    ns.Keybinds = keybinds
    Running("1.0.0")
    Equal(Titles(Tour:News("0.9.0")) .. "|" .. Titles(Tour:News(nil)), BASICS .. "|" .. BASICS,
        "a release takes in steps up to itself; by hand, its own (so all nine are 1.0.0's)")
    Running("1.1.0")
    Equal(Titles(Tour:News("1.0.0")) .. "|" .. Titles(Tour:News(nil)), NEW .. "|" .. NEW,
        "1.1.0 numbered its steps: from 1.0.0 they show, and by hand too")
    -- An update after a release that adds no steps still offers the
    -- release's by hand, as the tour's Done and Skip say. The next update's,
    -- still waiting for their number, are in no release.
    Running("1.1.1")
    Equal(Titles(Tour:News(nil)) .. "|" .. Titles(Tour:News("1.0.0")) .. "|" .. Titles(Tour:News("1.1.0")), NEW .. "|" .. NEW .. "|",
        "1.1.1 with steps from 1.1.0: by hand those, from 1.0.0 those, from 1.1.0 nothing new")
    Running("1.1.0")
    local own = Titles(Tour:News(nil))
    Running("1.0.9")
    Equal(own .. "|" .. Titles(Tour:News(nil)), NEW .. "|" .. BASICS, "1.1.0 by hand its own; a release before it never a later one's")
    -- 1.6.0's steps, numbered before their release: from the source, after
    -- 1.5.9, just them; 1.5.9 itself (or any release before 1.6.0) never
    -- shows them; 1.6.0, once released, does, after 1.5.9 and by hand.
    local SIXTH = Titles(six)
    Running(nil)
    local fromSource = Titles(Tour:News("1.5.9"))
    Running("1.5.9")
    local before = Titles(Tour:News("1.5.8")) .. "|" .. Titles(Tour:News(nil)) .. "|" .. Titles(Tour:News("1.4.4"))
    Running("1.6.0")
    Equal(fromSource .. "|" .. before .. "|" .. Titles(Tour:News("1.5.9")) .. "|" .. Titles(Tour:News(nil)),
        SIXTH .. ", " .. EIGHT .. ", " .. LAST .. "||Ready glow|Ready glow|" .. SIXTH .. "|" .. SIXTH,
        "after 1.5.9: 1.6.0's steps and the later ones from the source; 1.5.9 never shows them (by hand its last, 1.5.0's);"
        .. " 1.6.0 shows its own, by hand too")
    Equal(Titles(Tour:News("1.4.4")) .. "|" .. Titles(Tour:News("0.9.0")):sub(-#SIXTH - 12), "Ready glow, " .. SIXTH .. "|Ready glow, " .. SIXTH,
        "1.6.0 after an older version: 1.5.0's then 1.6.0's, the same at the end of everything")
    Running("1.6.1")
    Equal(Titles(Tour:News("1.6.0")) .. "|" .. Titles(Tour:News(nil)), "|" .. SIXTH, "1.6.1 after 1.6.0: nothing new; by hand 1.6.0's")
    -- 1.8.1's, numbered before their release: 1.8.0 never shows them; 1.8.1 does.
    Running("1.8.0")
    local older = Titles(Tour:News("1.6.0")) .. "|" .. Titles(Tour:News(nil))
    Running("1.8.1")
    Equal(older .. "|" .. Titles(Tour:News("1.8.0")) .. "|" .. Titles(Tour:News(nil)), "|" .. SIXTH .. "|" .. EIGHT .. "|" .. EIGHT,
        "1.8.0 never shows 1.8.1's (by hand 1.6.0's); 1.8.1 after 1.8.0 shows its three, by hand too")
    -- 1.9.0's, numbered before their release: 1.8.2 (which added none) never
    -- shows them, by hand 1.8.1's; 1.9.0 does.
    Running("1.8.2")
    local before190 = Titles(Tour:News("1.8.1")) .. "|" .. Titles(Tour:News(nil))
    Running("1.9.0")
    Equal(before190 .. "|" .. Titles(Tour:News("1.8.2")) .. "|" .. Titles(Tour:News(nil)), "|" .. EIGHT .. "|" .. LATEST .. "|" .. LATEST,
        "1.8.2 never shows 1.9.0's (by hand 1.8.1's); 1.9.0 after 1.8.2 shows its five, by hand too")
    -- 1.9.1's, numbered before their release: 1.9.0 never shows them (by
    -- hand its own five); 1.9.1 does, after 1.9.0 and by hand.
    local before191 = Titles(Tour:News("1.9.0")) .. "|" .. Titles(Tour:News(nil))
    Running("1.9.1")
    Equal(before191 .. "|" .. Titles(Tour:News("1.9.0")) .. "|" .. Titles(Tour:News(nil)), "|" .. LATEST .. "|" .. NINE .. "|" .. NINE,
        "1.9.0 never shows 1.9.1's (by hand its five); 1.9.1 after 1.9.0 shows its Tick sound, by hand too")
    -- 1.10.0's: 1.9.1 never shows them (by hand its own); 1.10.0 does, after
    -- 1.9.1 and by hand (a version compared as numbers: 1.10 after 1.9).
    local before110 = Titles(Tour:News("1.9.1")) .. "|" .. Titles(Tour:News(nil))
    Running("1.10.0")
    Equal(before110 .. "|" .. Titles(Tour:News("1.9.1")) .. "|" .. Titles(Tour:News(nil)), "|" .. NINE .. "|" .. NEWEST .. "|" .. NEWEST,
        "1.9.1 never shows 1.10.0's (by hand its own); 1.10.0 after 1.9.1 shows its two, by hand too")
    Running(nil)

    -- After an update that added steps: What's new by itself, and Got it goes
    -- on into their tour (the user: show me what's new by itself), so Show me
    -- what's new isn't beside it.
    Fresh({ useBars = true, notesSeen = "1.0.0" })
    local notes = FECMNotes
    Equal(ns.NotesSeen() .. " " .. tostring(S[notes].shown) .. " " .. tostring(notes.seen), "dev true 1.0.0",
        "What's new after an update, knowing the version seen before it")
    Equal(tostring(S[notes.tour].shown) .. " " .. tostring(notes.autoTour) .. " " .. tostring(S[notes.discord].points[1][2] == notes.done),
        "false true true", "Got it tours what's new, so no Show me what's new beside it: the Discord button beside Got it")
    notes.done:Click()
    Equal(tostring(S[notes].shown) .. " " .. tostring(S[FECMTour].shown) .. " " .. S[FECMTour.count].text, "false true 1 of " .. TOTAL,
        "Got it closes What's new and starts the tour of every step since")
    FECMTour.skip:Click()
    -- Shown again (by hand, or a test of the old way): Show me what's new
    -- beside Got it, which then only closes it.
    ns.ShowNotes("1.0.0")
    Equal(tostring(S[notes.tour].shown) .. " " .. S[notes.tour.label].text, "true Show me what's new", "offering Show me what's new")
    Equal(S[notes.tour].points[1][1] .. " " .. S[notes.tour].points[1][3] .. " " .. S[notes.tour].points[1][4] .. " | "
        .. S[notes.discord].points[1][1] .. " " .. tostring(S[notes.discord].points[1][2] == notes.tour) .. " "
        .. S[notes.discord].points[1][4], "RIGHT LEFT -8 | RIGHT true -8", "beside Got it, the Discord button moving along for it")
    Equal(16 + S[notes.done].width + 8 + S[notes.tour].width + 8 + S[notes.discord].width, 332,
        "the three buttons leave the left 188 of the 520 for the two lines there")
    S[notes.tour].scripts.OnEnter(notes.tour)
    local tip = ns.Theme.tip
    Equal(tip and (S[tip.title].text .. "|" .. S[tip.text].text .. "|" .. tostring(S[tip].shown)),
        "SHOW ME WHAT'S NEW|A quick tour of what's new, a page at a time.|true",
        "its tooltip says what it does, in the window's own look")
    Equal(tostring(S[GameTooltip].shown), "false", "not Blizzard's tooltip")
    S[notes.tour].scripts.OnLeave(notes.tour)
    Equal(S[tip].shown, false, "gone as the mouse leaves")

    -- The tour: What's new closes, and the window opens on the first step.
    notes.tour:Click()
    local tw, box = FECMFrame, FECMTour
    Equal(tostring(S[notes].shown) .. " " .. tostring(S[tw].shown) .. " " .. tostring(S[box].shown), "false true true",
        "it closes What's new and opens the settings with the tour")
    Equal(S[box.count].text .. " " .. tw.selected .. " " .. S[box.title].text, "1 of " .. TOTAL .. " look KEYBINDS ON ICONS",
        "1.1.0's three steps and the next update's, the Look page's keybinds first")
    local outline = S[box.outline].points
    Equal(tostring(outline[1][2] == tw.keybinds) .. " " .. tostring(outline[2][2] == tw.keySize), "true true",
        "outlining from the Keybinds on icons tick down to the Size slider")
    -- The position pills sit inside that, and the box under it at its right end.
    local function Rect(frame)
        local p = S[frame].points[1]
        return p[2], p[3], p[2] + S[frame].width, p[3] - S[frame].height
    end
    local left, top = Rect(tw.keybinds)
    local _, _, right, bottom = Rect(tw.keySize)
    local l, t, r, b = Rect(tw.keyPlace)
    Equal(l >= left and t <= top and r <= right and b >= bottom and S[tw.keyPlace].parent == S[tw.keySize].parent, true,
        "the position pills inside it")
    local p = S[box].points[1]
    Equal(p[1] .. " " .. tostring(p[2] == tw.keySize) .. " " .. p[3] .. " " .. S[box.arrow].points[1][3], "TOPRIGHT true BOTTOMRIGHT TOPRIGHT",
        "the box under the Size slider at its right end, its arrow at that end")
    Equal(S[box.text].text:find("Try it: tick it.", 1, true) ~= nil and not S[box.back].shown, true,
        "asking you to tick it, with no Back on the first step")
    Equal(tostring(tw.keySize.usable) .. " " .. S[tw.keyPlace].alpha, "false 0.35", "the position and size greyed until it's ticked")
    tw.keybinds:Click()
    S[box].scripts.OnUpdate(box, 1)
    Equal(tostring(ns.Get("keybinds")) .. " " .. tw.selected .. " " .. S[box.title].text, "true look KEYBINDS ON ICONS",
        "ticked, the step stays for the position and size it asks you to pick")
    tw.keySize:Choose(120)
    S[box].scripts.OnUpdate(box, 1)
    Equal(tostring(tw.keySize.usable) .. " " .. S[tw.keyPlace].alpha .. " " .. ns.Get("keybindSize") .. " " .. S[box.title].text,
        "true 1 120 KEYBINDS ON ICONS", "which now work, and can be picked while it shows")
    tw.keySize:Choose(100)
    box.next:Click()
    local lp = tw.pages.layout
    Equal(tw.selected .. " " .. S[box.count].text .. " " .. S[box.title].text, "layout 2 of " .. TOTAL .. " LIVE PREVIEW",
        "Next moves on, to the Layout page's Live preview")
    p = S[box].points[1]
    local arrow = S[box.arrow].points[1]
    Equal(tostring(S[box.outline].points[1][2] == lp.live) .. " " .. p[1] .. " " .. tostring(p[2] == lp.live) .. " " .. p[3] .. " "
        .. p[4] .. " " .. p[5] .. " | " .. arrow[1] .. " " .. arrow[3] .. " " .. arrow[4],
        "true BOTTOMLEFT true TOPLEFT 0 14 | TOP BOTTOMLEFT 24",
        "outlining its tick, the box above it, the arrow down at it")
    -- The tick sits in the drawing's box, 12 in from its bottom left corner
    -- (the box starts 16 into the 638 page, 86 up from its foot): the box
    -- (290 across) over the drawing's foot, inside the page, and well above
    -- All bars under the drawing.
    local liveLeft = 16 + S[lp.live].points[1][2]
    local liveTop = 86 + S[lp.live].points[1][3] + S[lp.live].height
    Equal(tostring(S[lp.live].parent == lp.box) .. " " .. tostring(liveLeft + S[box].width <= 638 - 16) .. " "
        .. tostring(liveTop + 14 > 56 + S[lp.allBars].height), "true true true", "the box inside the page, clear above All bars")
    box.back:Click()
    Equal(tw.selected .. " " .. S[box.title].text, "look KEYBINDS ON ICONS", "Back goes back to the Look page")
    Equal(S[box.text].text:find("They're already on.", 1, true) ~= nil, true, "which now says they're on")
    S[box].scripts.OnUpdate(box, 1)
    Equal(S[box.title].text, "KEYBINDS ON ICONS", "and waits for Next")
    box.next:Click()
    box.next:Click()
    p = S[box].points[1]
    Equal(tw.selected .. " " .. S[box.count].text .. " " .. S[box.title].text .. " " .. S[box.next.label].text,
        "layout 3 of " .. TOTAL .. " ALL BARS Next", "then All bars, the last of 1.1.0's")
    Equal(tostring(S[box.outline].points[1][2] == lp.allBars) .. " " .. p[1] .. " " .. tostring(p[2] == lp.allBars) .. " " .. p[3],
        "true BOTTOMLEFT true TOPLEFT", "outlining the slider, the box above it")
    tw:Select("look")
    Equal(S[box].shown and not S[box.outline].shown, true, "on another page the outline hides, the box stays")
    -- Then the next update's steps, to Done. Healthstones and potions: the
    -- Cooldowns page's Show items tick, the box above it, clear of the list.
    local ahead = {}
    for _ = 4, TOTAL do
        box.next:Click()
        ahead[#ahead + 1] = S[box.title].text
        if S[box.title].text == "HEALTHSTONES AND POTIONS" then
            local bp = tw.pages.bar
            p = S[box].points[1]
            Equal(tw.selected .. " " .. tostring(S[box.outline].points[1][2] == bp.showItems) .. " " .. p[1] .. " "
                .. tostring(p[2] == bp.showItems) .. " " .. p[3] .. " " .. tostring(S[box.text].text:find("Try it: tick Show items.", 1, true) ~= nil),
                "cd true BOTTOMLEFT true TOPLEFT true", "Healthstones and potions: outlining Show items, the box above it, asking you to tick it")
            bp.showItems:Click()
            S[box].scripts.OnUpdate(box, 1)
            Equal(tostring(ns.Get("listItems")) .. " " .. S[box.title].text .. " " .. tostring(Row("family:healthstone") ~= nil),
                "true HEALTHSTONES AND POTIONS true", "ticked: Healthstones listed, the step staying so they can be seen")
        end
        -- Dim when ready: the Cooldowns page's When ready and its three
        -- choices as one part, the box under the buttons (not the shorter
        -- label), inside the page's right edge.
        if S[box.title].text == "DIM WHEN READY" then
            local ready = tw.pages.bar.options.whenReady
            local o = S[box.outline].points
            p = S[box].points[1]
            Equal(tw.selected .. " " .. tostring(o[1][2] == ready.part and o[2][2] == ready.part) .. " " .. p[1] .. " "
                .. tostring(p[2] == ready.part) .. " " .. p[3] .. " " .. tostring(S[box.text].text:find("Try it: pick Dim.", 1, true) ~= nil),
                "cd true TOPLEFT true BOTTOMLEFT true", "Dim when ready: outlining When ready and its choices, the box under them, asking you to pick Dim")
            -- The box hangs from the bottom the outline goes round, so its
            -- arrow's tip stops under the outline, as on the other steps.
            Equal(tostring(p[5] + S[box.arrow].height < o[2][5]) .. " " .. p[5] .. " " .. S[box.arrow].height .. " " .. o[2][5],
                "true -14 9 -4", "its arrow stops just under the outline, clear of it and the buttons")
            Equal(16 + S[ready.part].points[1][2] + S[box].width <= 638 - 8, true, "the box inside the page's right edge")
            ready.buttons[2]:Click()
            S[box].scripts.OnUpdate(box, 1)
            Equal(ns.BarData("cd").whenReady .. " " .. S[box.title].text, "dim DIM WHEN READY", "picked: the step stays so the bar can be seen dimming")
            ready.buttons[1]:Click()
        end
        -- Dim on cooldown (1.6.0): On cooldown, its tick and Dimmed icons as
        -- one part on the Cooldowns page, the box under them, inside the page.
        if S[box.title].text == "DIM ON COOLDOWN" then
            local cooling = tw.pages.bar.options.onCooldown
            local o = S[box.outline].points
            p = S[box].points[1]
            Equal(tw.selected .. " " .. tostring(o[1][2] == cooling.part and o[2][2] == cooling.part) .. " " .. p[1] .. " "
                .. tostring(p[2] == cooling.part) .. " " .. p[3] .. " " .. tostring(S[box.text].text:find("Try it: pick Dim.", 1, true) ~= nil)
                .. " " .. tostring(S[box.text].text:find("Dimmed icons sets how dim.", 1, true) ~= nil),
                "cd true TOPLEFT true BOTTOMLEFT true true",
                "Dim on cooldown: outlining On cooldown, its tick and Dimmed icons, the box under them, asking you to pick Dim")
            Equal(16 + S[cooling.part].points[1][2] + S[box].width <= 638 - 8, true, "the box inside the page's right edge")
            cooling.buttons[2]:Click()
            S[box].scripts.OnUpdate(box, 1)
            Equal(ns.BarData("cd").onCooldown .. " " .. S[box.title].text, "dim DIM ON COOLDOWN", "picked: the step stays so the bar can be seen dimming")
            box.back:Click()
            box.next:Click()
            Equal(tostring(S[box.text].text:find("Cooldowns already dims its icons on cooldown.", 1, true) ~= nil) .. " "
                .. tostring(S[box.text].text:find("Try it", 1, true)), "true nil", "back to it: it says the bar already dims them")
            cooling.buttons[1]:Click()
        end
        -- Font and bar texture: both rows on the Look page as one part, the
        -- box under them at their right end, inside the page and below the
        -- preview at the top.
        if S[box.title].text == "FONT AND BAR TEXTURE" then
            local faces = tw.faces
            local o = S[box.outline].points
            p = S[box].points[1]
            Equal(tw.selected .. " " .. tostring(o[1][2] == faces and o[2][2] == faces) .. " " .. p[1] .. " " .. tostring(p[2] == faces)
                .. " " .. p[3] .. " " .. S[box.arrow].points[1][3] .. " "
                .. tostring(S[box.text].text:find("Try it: pick a font or a texture.", 1, true) ~= nil),
                "look true TOPRIGHT true BOTTOMRIGHT TOPRIGHT true",
                "Font and bar texture: outlining both rows, the box under them at their right end, asking you to pick one")
            local at = S[faces].points[1]
            Equal(tostring(16 + at[2] + S[faces].width <= 638 - 16 and 16 + at[2] + S[faces].width - S[box].width >= 16), "true",
                "the box inside the page, lined up with the Look page's right edge")
            tw.fontChoice.buttons[4]:Click()
            tw.fills[2]:Click()
            S[box].scripts.OnUpdate(box, 1)
            Equal(ns.Get("font") .. " " .. ns.Get("barTexture") .. " " .. S[box.title].text, "skurri classic FONT AND BAR TEXTURE",
                "picked: the step stays so others can be tried")
            tw.fontChoice.buttons[1]:Click()
            tw.fills[1]:Click()
        end
        -- Grow arrows: the Layout page's tick, the box above it, clear of
        -- Unlock bars, which it asks you to click next.
        if S[box.title].text == "GROW ARROWS" then
            local tick = lp.growArrows
            p = S[box].points[1]
            Equal(tw.selected .. " " .. tostring(S[box.outline].points[1][2] == tick) .. " " .. p[1] .. " " .. tostring(p[2] == tick)
                .. " " .. p[3] .. " " .. tostring(S[box.text].text:find("Try it: tick it, then Unlock bars.", 1, true) ~= nil),
                "layout true BOTTOMLEFT true TOPLEFT true", "Grow arrows: outlining its tick, the box above it, asking you to tick it and unlock")
            local unlockLeft = 638 - 16 - 12 - S[lp.home].width - 6 - S[lp.unlock].width
            Equal(S[tick].points[1][2] + S[box].width <= unlockLeft - 8, true, "the box clear of Unlock bars")
            tick:Click()
            lp.unlock:Click()
            S[box].scripts.OnUpdate(box, 1)
            Equal(tostring(ns.Get("growArrows")) .. " " .. tostring(ns.Bars:Get("cd").arrows:IsVisible()) .. " " .. S[box.title].text,
                "true true GROW ARROWS", "ticked and unlocked: arrows on your bars, the step staying so they can be seen")
            lp.unlock:Click()
            tick:Click()
        end
        -- Ready glow: the Look page's foot, its label and choices as one
        -- part, the box above them at their right end, inside the page.
        if S[box.title].text == "READY GLOW" then
            local glow = tw.readyGlow
            local o = S[box.outline].points
            p = S[box].points[1]
            Equal(tw.selected .. " " .. tostring(o[1][2] == glow.part and o[2][2] == glow.part) .. " " .. p[1] .. " "
                .. tostring(p[2] == glow.part) .. " " .. p[3] .. " " .. S[box.arrow].points[1][3] .. " "
                .. tostring(S[box.text].text:find("Try it: pick Gold edge.", 1, true) ~= nil),
                "look true BOTTOMRIGHT true TOPRIGHT BOTTOMRIGHT true",
                "Ready glow: outlining its label and choices, the box above them at their right end, asking you to pick Gold edge")
            local part = S[glow.part].points[1]
            local right, bottom = 638 + part[2], -part[3]
            Equal(tostring(right - S[box].width >= 16) .. " " .. tostring(right <= 638 - 16) .. " " .. tostring(bottom + S[glow.part].height
                + p[5] + S[box].height <= 489), "true true true", "the box inside the page, above the foot")
            glow.buttons[2]:Click()
            S[box].scripts.OnUpdate(box, 1)
            Equal(ns.Get("readyGlow") .. " " .. S[box.title].text, "edge READY GLOW", "picked: the step stays so it can be seen")
            glow.buttons[1]:Click()
        end
    end
    Equal(table.concat(ahead, ", ") .. " " .. S[box.next.label].text, NEXT:upper() .. " Done", "then the next update's steps, the last one Done")
    box.next:Click()
    Equal(tostring(S[box].shown) .. " " .. tostring(S[tw].shown) .. " " .. S[tw.note].text,
        "false true That's what's new. See it again any time from What's new, or with /ccm new.",
        "Done ends it, leaving the window open and saying where it is")
    Equal(ns.Get("barScale") .. " " .. tostring(ns.Get("layoutPreview")) .. " " .. tostring(ns.Get("keybinds")), "100 true true",
        "the tour only changed what you did yourself")

    -- Opened by hand: the latest update's steps. Escape closes What's new
    -- and the window at once, ending the tour.
    SlashCmdList.FECM("new")
    Equal(tostring(S[notes].shown) .. " " .. tostring(notes.seen) .. " " .. tostring(S[notes.tour].shown), "true nil true",
        "/ccm new offers it too")
    notes.tour:Click()
    -- (The newest there are: the next update's while they wait for their number, else 1.11.0's, else 1.10.0's.)
    local newestThere = #unreleased > 0 and unreleased or #released > 0 and released or #waiting > 0 and waiting or newest
    Equal(S[box.count].text .. " " .. S[box.title].text, "1 of " .. #newestThere .. " " .. newestThere[1].title:upper(),
        "the next update's steps, the newest there are")
    tw.news:Click()
    Equal(tostring(S[notes].shown) .. " " .. tostring(S[box].shown), "true true", "What's new opened over the tour")
    CloseSpecialWindows()
    Equal(tostring(S[notes].shown) .. " " .. tostring(S[box].shown) .. " " .. tostring(S[tw].shown) .. " " .. tostring(ns.Tour:Active()),
        "false false false false", "Escape closes What's new and the window, ending the tour")
    -- Skip tour ends it too, and says where it is.
    tw.news:Click()
    notes.tour:Click()
    if #newestThere > 1 then box.next:Click() end -- a step past the first, where there is one
    box.skip:Click()
    Equal(tostring(S[box].shown) .. " " .. S[tw.note].text, "false See it again any time from What's new, or with /ccm new.",
        "Skip tour ends it, saying where to see it again")
    -- The full tour is still the basics, and says its own.
    SlashCmdList.FECM("tour")
    Equal(S[box.count].text .. " " .. S[box.title].text, "1 of 9 THE MENU", "the full tour is still the nine basics")
    box.skip:Click()
    Equal(S[tw.note].text, "Take the tour any time from the General page, or with /ccm tour.", "and Skip tour says where it is")
    SlashCmdList.FECM("tour")
    for _ = 1, 9 do box.next:Click() end
    Equal(S[tw.note].text, "That's the tour. Take the tour any time from the General page, or with /ccm tour.", "as Done does")

    -- Versions skipped: every newer step in one tour.
    Fresh({ useBars = true, notesSeen = "0.9.0" })
    FECMNotes.tour:Click()
    box = FECMTour
    local titles = { S[box.title].text }
    for _ = 2, 9 + TOTAL do
        FECMTour.next:Click()
        titles[#titles + 1] = S[box.title].text
    end
    Equal(S[box.count].text .. " " .. table.concat(titles, ", "),
        (9 + TOTAL) .. " of " .. (9 + TOTAL) .. " " .. BASICS:upper() .. ", " .. NEW:upper() .. ", " .. NEXT:upper(),
        "from 0.9.0: the basics, then what's new since, in one tour")

    -- An update with no new steps: no button, Discord back beside Got it,
    -- and nothing to start. Opened by hand, it still offers the last ones.
    Running("1.1.1")
    Fresh({ useBars = true, notesSeen = "1.1.0" })
    notes = FECMNotes
    Equal(tostring(S[notes].shown) .. " " .. tostring(S[notes.tour].shown) .. " " .. tostring(S[notes.discord].points[1][2] == notes.done),
        "true false true", "an update with no new steps: What's new without the button, Discord beside Got it")
    notes:Hide()
    ns.Tour:StartNews("1.1.0")
    Equal(FECMFrame == nil and FECMTour == nil, true, "and no tour starts: the settings don't even open")
    SlashCmdList.FECM("new")
    Equal(tostring(S[notes.tour].shown) .. " " .. tostring(S[notes.discord].points[1][2] == notes.tour), "true true",
        "opened by hand, the last update's steps are still offered, as the tour's Done and Skip say")
    notes.tour:Click()
    Equal(S[FECMTour.count].text .. " " .. S[FECMTour.title].text, "1 of 3 KEYBINDS ON ICONS", "here 1.1.0's, the three new ones")
    FECMTour.skip:Click()
    Running(nil)

    -- A first install still has the welcome and the full tour, and no What's new.
    Fresh(nil)
    box = FECMTour
    Equal(S[box.title].text .. " " .. tostring(FECMNotes == nil), "WELCOME true", "a first install: the welcome, no What's new")
    box.next:Click()
    titles = { S[box.title].text }
    while S[box.next.label].text ~= "Done" and #titles < 20 do
        box.next:Click()
        titles[#titles + 1] = S[box.title].text
    end
    Equal(S[box.count].text .. " " .. table.concat(titles, ", "), "9 of 9 " .. BASICS:upper(), "Take the tour: the nine basics, unchanged")
    Equal(#printed, 0, "no errors")
    _G.PersonalResourceDisplayFrame = display
end)()

-- The minimap button --------------------------------------------------------------------

do
    Environment()
    _G.FECMFrame = nil
    ns = Load({ useBars = true })
    local mm = FECMMinimapButton
    local function At() local p = S[mm].points[1]; return string.format("%s %.1f %.1f", p[1], p[4], p[5]) end
    Equal(S[mm].shown and S[mm].parent == Minimap, true, "a minimap button, on by default")
    Equal(At(), "CENTER -68.6 -27.7", "at the minimap's left, a little below the middle, just outside its edge (202 degrees)")
    Equal(ForeverEnhancedCooldownManagerDB.minimapAngle, nil, "the default isn't saved, so a button never dragged follows a new default")
    S[GameTooltip].lines = nil
    S[mm].scripts.OnEnter(mm)
    local tip = ns.Theme.tip
    Equal(S[tip.title].text .. "|" .. S[tip.text].text .. "|" .. tostring(S[tip].shown) .. "|" .. S[tip].points[1][1] .. " "
        .. tostring(S[tip].points[1][2] == mm) .. " " .. S[tip].points[1][3],
        ns.TITLE:upper() .. "|Click: settings\nRight-click: What's new\nDrag: move it round the minimap|true|TOPRIGHT true BOTTOMRIGHT",
        "its tooltip says what it does, the addon's own, under the button")
    -- Never the game's tooltip: an addon writing into it taints it, and in
    -- Forever it then breaks on your hidden health every frame (thousands
    -- of errors, 2026-10-06).
    Equal(tostring(S[GameTooltip].lines) .. " " .. tostring(S[GameTooltip].shown), "nil false", "Blizzard's tooltip untouched")
    S[mm].scripts.OnLeave(mm)
    Equal(S[tip].shown, false, "gone as the mouse leaves")
    S[mm].scripts.OnClick(mm, "LeftButton")
    Equal(FECMFrame ~= nil and S[FECMFrame].shown, true, "click: the settings")
    S[mm].scripts.OnClick(mm, "LeftButton")
    Equal(S[FECMFrame].shown, false, "and again to close them")
    S[mm].scripts.OnClick(mm, "RightButton")
    Equal(FECMNotes ~= nil and S[FECMNotes].shown, true, "right-click: What's new")
    FECMNotes:Hide()
    -- Dragging: it follows the cursor round the edge, saved where it's let go.
    S[mm].scripts.OnDragStart(mm)
    Equal(mm.isMoving, true, "flagged while it's dragged, so a minimap tidier (EraUI's) doesn't fade it")
    _G.GetCursorPosition = function() return 900, 800 end
    S[mm].scripts.OnUpdate(mm, .01)
    Equal(At() .. " " .. ns.Get("minimapAngle"), "CENTER 0.0 74.0 202", "following the cursor")
    S[mm].scripts.OnDragStop(mm)
    Equal(ns.Get("minimapAngle") .. " " .. At() .. " " .. tostring(mm.isMoving), "90 CENTER 0.0 74.0 nil", "saved where it's let go")
    Equal(ForeverEnhancedCooldownManagerDB.minimapAngle, 90, "in the saved settings")
    S[mm].scripts.OnClick(mm, "LeftButton")
    Equal(S[FECMFrame].shown, false, "letting go isn't a click")
    clock = clock + 1
    S[mm].scripts.OnClick(mm, "LeftButton")
    Equal(S[FECMFrame].shown, true, "a click after that is")
    S[Minimap].width = 200
    S[Minimap].scripts.OnSizeChanged(Minimap)
    Equal(At(), "CENTER 0.0 104.0", "a bigger minimap: still on its edge")
    Equal(ns.Valid("minimapAngle", 360), false, "angles stay within a turn")
    -- Hidden mid-drag, it's let go there and doesn't trail the cursor later.
    S[mm].scripts.OnDragStart(mm)
    _G.GetCursorPosition = function() return 800, 700 end
    S[mm].scripts.OnUpdate(mm, .01)
    mm:Hide()
    Equal(ns.Get("minimapAngle") .. " " .. tostring(S[mm].scripts.OnUpdate) .. " " .. tostring(mm.isMoving), "180 nil nil",
        "hidden mid-drag, it's let go where it was")
    mm:Show()
    S[mm].scripts.OnDragStart(mm)
    _G.GetCursorPosition = function() return 900, 800 end
    S[mm].scripts.OnUpdate(mm, .01)
    S[mm].scripts.OnDragStop(mm)
    local saved = ForeverEnhancedCooldownManagerDB
    Environment(true)
    ns = Load(saved)
    local p = S[FECMMinimapButton].points[1]
    Equal(string.format("%.1f %.1f", p[4], p[5]), "0.0 74.0", "where you left it after a reload")
    -- The default moved from 225 (the bottom left) to 202 on 2026-10-16, to
    -- clear our other addons' buttons. A spot you dragged it to stays, even
    -- the old default's: only a button never dragged takes the new spot. (No
    -- extra Load here: TestBars is near its heap limit, and two more made it
    -- run past the runner's 30 minutes.)
    ForeverEnhancedCooldownManagerDB.minimapAngle = 225
    ns.MinimapButton:Place()
    p = S[FECMMinimapButton].points[1]
    Equal(string.format("%.1f %.1f", p[4], p[5]) .. " " .. ns.Get("minimapAngle"), "-52.3 -52.3 225",
        "dragged to the old default's spot: it stays there")
end

-- Free-floating (the General page): anywhere on the screen, held by the
-- screen itself so it shows with the minimap hidden, kept where it's dropped.
do
    Environment()
    _G.FECMFrame = nil
    ns = Load({ useBars = true })
    local mm = FECMMinimapButton
    local function At()
        local p = S[mm].points[1]
        local to = p[2] == UIParent and "screen" or p[2] == Minimap and "minimap" or "?"
        return string.format("%s %s %.1f %.1f", p[1], to, p[4], p[5])
    end
    Equal(tostring(ns.Get("minimapFree")) .. " " .. tostring(Last(mm, "SetParent") == Minimap), "false true",
        "on the minimap by default")
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("general")
    Equal(w.minimapFree:GetChecked(), false, "the General tick, off by default")
    S[mm].cx, S[mm].cy = 847.7, 647.7 -- where it is on the minimap now
    w.minimapFree:Click()
    Equal(tostring(ns.Get("minimapFree")) .. " " .. tostring(Last(mm, "SetParent") == UIParent) .. " " .. At(),
        "true true CENTER screen 348.0 248.0", "ticked: held by the screen, just where it was")
    Equal(w.minimapFree:GetChecked(), true, "the tick shows it")
    S[mm].scripts.OnEnter(mm)
    Equal(S[ns.Theme.tip.text].text, "Click: settings\nRight-click: What's new\nDrag: move it anywhere", "its tooltip says so")
    S[mm].scripts.OnLeave(mm)
    S[mm].scripts.OnDragStart(mm)
    _G.GetCursorPosition = function() return 600, 450 end
    S[mm].scripts.OnUpdate(mm, .01)
    Equal(At(), "CENTER screen 100.0 50.0", "dragged anywhere, following the cursor")
    S[mm].scripts.OnDragStop(mm)
    local db = ForeverEnhancedCooldownManagerDB
    Equal(db.minimapX .. " " .. db.minimapY .. " " .. ns.Get("minimapAngle"), "100 50 202",
        "saved where it's dropped, its minimap spot kept")
    S[Minimap].scripts.OnSizeChanged(Minimap)
    Equal(At(), "CENTER screen 100.0 50.0", "a minimap resize leaves it be")
    Equal(tostring(ns.Valid("minimapX", 5000)) .. " " .. tostring(ns.Valid("minimapY", -12)), "false true", "places stay sensible")
    -- Unticked: back on the minimap's edge, where it was before; ticked again,
    -- it stays where it is.
    w.minimapFree:Click()
    Equal(tostring(ns.Get("minimapFree")) .. " " .. tostring(Last(mm, "SetParent") == Minimap) .. " " .. At(),
        "false true CENTER minimap -68.6 -27.7", "unticked: back on the minimap, where it was")
    S[mm].cx, S[mm].cy = 431.4, 372.3
    w.minimapFree:Click()
    Equal(At(), "CENTER screen -69.0 -28.0", "ticked again: from where it sits now")
    -- As it loads with the choice saved: held by the screen, where it was left.
    S[mm].last.SetParent = nil
    ns.MinimapButton:Apply()
    Equal(tostring(Last(mm, "SetParent") == UIParent) .. " " .. At(), "true CENTER screen -69.0 -28.0", "loaded free-floating")
end

-- The Discord: found a bug or have an idea ---------------------------------------------

do
    Environment()
    _G.FECMFrame, _G.FECMCopyLink = nil, nil
    ns = Load({ useBars = true })
    SlashCmdList.FECM("")
    local tw = FECMFrame
    tw:Select("general")
    tw.discord:Click()
    local box = FECMCopyLink
    Equal(S[box].shown and S[box.title].text .. " " .. S[box.input].text, "JOIN THE DISCORD https://discord.gg/FVfcDWJncr",
        "the General page gives the Discord invite, ready to copy")
    Equal(S[box.note].text:find("Found a bug or have an idea?", 1, true) ~= nil, true, "saying what it is for")
    box.close:Click()
    SlashCmdList.FECM("discord")
    Equal(S[box].shown, true, "/ccm discord does too")
    box.close:Click()
    SlashCmdList.FECM("new")
    local notes = FECMNotes
    Equal(S[notes.ask].text, "Found a bug or have an idea?", "What's new asks")
    Equal(tostring(S[notes.discord].points[1][2] == notes.tour) .. " " .. tostring(S[notes.tour].points[1][2] == notes.done),
        "true true", "with a Discord button by Got it, past Show me what's new")
    notes.discord:Click()
    Equal(S[box].shown, true, "which gives the invite")
    box.close:Click()
    notes:Hide()

    -- Presets: the website's setups, first in the list. (In this block, with
    -- no Load of its own: every Load hooks the display's bars again, which
    -- slows every test after it. More of it, its look and fit, in
    -- Tools/TestHelp.lua.)
    tw:Hide()
    SlashCmdList.FECM("presets")
    local page, item = tw.pages.presets, tw.nav.presets
    Equal(tostring(S[tw].shown) .. " " .. tw.selected .. " " .. tostring(S[page].shown) .. " " .. S[item.label].text .. " "
        .. table.concat(S[item.label].colour, ",") .. " " .. tostring(S[item].points[1][3] > S[tw.yourBars].points[1][3]),
        "true presets true Presets 0.914,0.706,0.298 true", "/ccm presets opens the window on Presets, in gold, over Your bars")
    page.official.link:Click()
    Equal(tostring(S[box].shown) .. " " .. S[box.title].text .. " " .. box.input:GetText(), "true OFFICIAL PRESETS www.squirtsaddons.com",
        "the official presets' Get the link: their link to copy")
    box.input:SetText("typed over")
    S[box.input].scripts.OnTextChanged(box.input)
    Equal(box.input:GetText(), "www.squirtsaddons.com", "which can't be typed over")
    box.close:Click()
    page.community.link:Click()
    Equal(S[box.title].text .. " " .. box.input:GetText() .. " | " .. S[box.note].text,
        "COMMUNITY SETUPS www.squirtsaddons.com | Press Ctrl+C to copy, then paste it into your browser.",
        "the players' setups' Get the link: theirs, saying how to copy it")
    box.close:Click()
    tw:Select("general")
    tw.profileButton:Click()
    tw.profileFind:Click()
    Equal(tw.selected .. " " .. tostring(S[page].shown) .. " " .. tostring(S[tw.profilePanel].shown), "presets true false",
        "the profile menu's Find presets opens it, the menu put away")
end

-- Keybinds on your icons ------------------------------------------------------------------

-- In a function of its own: the main chunk is near Lua's limit of 200 locals.
(function()
    -- The spells and items the action bars below hold.
    local function Names()
        local spellName, itemSpell = C_Spell.GetSpellName, C_Item.GetItemSpell
        local extra = { [8921] = "Moonfire", [8924] = "Moonfire", [5176] = "Wrath", [7384] = "Overpower" }
        C_Spell.GetSpellName = function(id) return extra[id] or spellName(id) end
        C_Item.GetItemSpell = function(id)
            if id == 118 then return "Healing Potion", 441 end
            return itemSpell(id)
        end
    end
    -- Runs every timer queued so far, and any they queue.
    local function Flush()
        for _ = 1, 5 do
            local list = timers
            timers = {}
            for _, timer in ipairs(list) do timer() end
            if #timers == 0 then return end
        end
    end
    local function At(region)
        local p = S[region].points[1]
        return p[1] .. " " .. p[3] .. " " .. p[4] .. " " .. p[5]
    end

    Environment()
    local K = ns.Keybinds
    -- The keys as action bars show them, from the raw key.
    local shown = {}
    for _, raw in ipairs({ "1", "SHIFT-2", "CTRL-3", "ALT-4", "BUTTON4", "SHIFT-BUTTON5", "ALT-CTRL-SHIFT-Q",
        "CTRL-MOUSEWHEELDOWN", "NUMPAD5", "NUMPADPLUS", "SPACE", "SHIFT--" }) do
        shown[#shown + 1] = K:Format(raw)
    end
    Equal(table.concat(shown, " "), "1 S2 C3 A4 M4 SM5 ACSQ CWD N5 N+ Sp S-", "keys shortened as action bars show them")
    Equal(tostring(K:Format(nil)) .. " " .. tostring(K:Format("PADLTRIGGER")) .. " " .. tostring(K:Format(SECRETS.string)), "nil nil nil",
        "nothing for no key, a gamepad button or a secret")

    -- Off by default: nothing is read and no timer is queued.
    Names()
    actionSlots[1], keyOf.ACTIONBUTTON1 = { "spell", 8924 }, "1"
    ns = Load({ useBars = true, notesSeen = "dev" })
    B, K = ns.Bars, ns.Keybinds
    B:Assign("Moonfire", "cd")
    Flush()
    Fire("ACTIONBAR_SLOT_CHANGED", 1)
    Fire("UPDATE_BINDINGS")
    local queued = #timers
    Flush()
    Equal(actionReads .. " " .. queued, "0 0", "off by default: no action bar read, no timer queued")
    Equal(S[B:Get("cd").icons[1].key].shown, false, "and no key on the icon")

    -- On: read once the action bars settle after login.
    Environment()
    Names()
    actionSlots[1], keyOf.ACTIONBUTTON1 = { "spell", 8924 }, "1"
    ns = Load({ useBars = true, keybinds = true, notesSeen = "dev" })
    B, K = ns.Bars, ns.Keybinds
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "cd")
    B:Assign("Overpower", "cd")
    local moon, wrath, over = B:Get("cd").icons[1], B:Get("cd").icons[2], B:Get("cd").icons[3]
    local key = moon.key
    Equal(tostring(S[key].shown) .. " " .. actionReads, "false 0", "on: nothing read until the action bars settle")
    Flush()
    Equal(actionReads, K.SLOTS, "then every slot read once")
    Equal(S[key].text .. " " .. tostring(S[key].shown), "1 true", "Moonfire shows the key that casts it")
    Equal(At(key) .. " " .. tostring(S[key].points[1][2] == moon), "BOTTOM BOTTOM 0 2 true", "along the bottom of the icon")
    Equal(Last(key, "SetFontObject") .. " " .. S[key].width .. " " .. Last(key, "SetJustifyH") .. " " .. S[key].colour[1],
        "FECMFont11 32 CENTER 0.9", "sized to the icon, one line across its art, near white")
    Equal(S[key].parent == moon.top, true, "above the sweep, with the count")

    -- Ranks: any rank in the slot counts for the spell; a fixed rank only its own.
    actionSlots[1] = { "spell", 8921 }
    K:Update()
    Equal(S[key].text, "1", "rank 1 in the slot still counts for Moonfire")
    ns.Set("listRanks", true)
    B:Assign("Moonfire@1", "util")
    local fixed = B:Get("util").icons[1]
    Equal(S[fixed.key].text .. " " .. tostring(S[fixed.key].shown), "1 true", "a fixed rank shows the key for that rank")
    actionSlots[1] = { "spell", 8924 }
    K:Update()
    Equal(tostring(S[fixed.key].shown) .. " " .. S[key].text, "false 1", "but not the key for another rank")

    -- A spell in several slots: the main bar first, a macro last.
    actionSlots[61], keyOf.MULTIACTIONBAR1BUTTON1 = { "spell", 8924 }, "SHIFT-1"
    K:Update()
    Equal(S[key].text, "1", "in two slots: the main bar's key")
    actionSlots[1] = nil
    K:Update()
    Equal(S[key].text, "S1", "and the side bar's once it's gone from there")
    actionSlots[62], keyOf.MULTIACTIONBAR1BUTTON2 = { "macro", 5176, "spell" }, "SHIFT-2"
    K:Update()
    Equal(S[wrath.key].text, "S2", "a macro showing a spell gives it its key")
    actionSlots[50], keyOf.MULTIACTIONBAR2BUTTON2 = { "spell", 5176 }, "CTRL-2"
    K:Update()
    Equal(S[wrath.key].text, "C2", "but the spell placed directly wins, even on a later bar")

    -- A form change in a fight: the main bar's keys press its form page at once.
    actionSlots[1], actionSlots[61], actionSlots[85] = { "spell", 8924 }, nil, { "spell", 5176 }
    K:Update()
    Equal(S[key].text .. " " .. S[wrath.key].text, "1 C2", "the main bar's first page to start with")
    local reads = actionReads
    lockdown = true
    bonusIndex = 8
    Settle("UPDATE_BONUS_ACTIONBAR")
    Equal(S[wrath.key].text .. " " .. tostring(S[key].shown), "1 false", "in a fight, a form's page: its keys on the next frame")
    Equal(actionReads, reads, "from what was read before the fight")
    bonusIndex = nil
    Settle("UPDATE_BONUS_ACTIONBAR")
    Equal(S[key].text .. " " .. S[wrath.key].text, "1 C2", "and back")

    -- A slot changed in a fight is read once it's over.
    actionSlots[2], keyOf.ACTIONBUTTON2 = { "spell", 7384 }, "2"
    Fire("ACTIONBAR_SLOT_CHANGED", 2)
    Equal(tostring(K.pending) .. " " .. tostring(S[over.key].shown) .. " " .. actionReads, "true false " .. reads,
        "a slot changed in a fight waits")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(S[over.key].text .. " " .. tostring(S[over.key].shown) .. " " .. tostring(K.pending), "2 true nil", "and shows once it's over")

    -- A bar addon turns its own pages by stance while Blizzard's page stands
    -- still: the keys go by what its button holds now.
    do
        local state = "1"
        local function OwnButton(name, attributes)
            return { GetName = function() return name end,
                GetAttribute = function(_, what) if what == "state" then return state end return attributes[what] end }
        end
        local slot2 = actionSlots[2]
        actionSlots[2], actionSlots[13], actionSlots[85] = nil, { "spell", 7384 }, { "spell", 5176 }
        keyOf["CLICK BT4Button13:Keybind"] = "F"
        _G.BT4Button1 = OwnButton("BT4Button1", { ["labtype-1"] = "action", ["labaction-1"] = 1, ["labtype-8"] = "action", ["labaction-8"] = 85 })
        _G.BT4Button13 = OwnButton("BT4Button13", { ["labtype-1"] = "action", ["labaction-1"] = 13, ["labtype-8"] = "action", ["labaction-8"] = 13 })
        K:Update()
        Equal(S[key].text .. " " .. S[over.key].text .. " " .. S[wrath.key].text, "1 F C2",
            "a bar addon's buttons: the page it's on, and a key bound to the button itself")
        lockdown = true
        state = "8"
        local before = actionReads
        Settle("UPDATE_SHAPESHIFT_FORM")
        Equal(S[wrath.key].text .. " " .. S[key].text .. " " .. actionReads - before, "1 1 0",
            "in a fight its stance page's spell takes the key, the one left behind keeps it, nothing read")
        lockdown = false
        state = "9"
        _G.BT4Button1.GetAttribute = function(_, what)
            if what == "state" then return state end
            if what == "labtype-9" then return "custom" end
        end
        Settle("UPDATE_SHAPESHIFT_FORM")
        Equal(S[wrath.key].text, "C2", "a page without an action slot presses nothing, so a key that casts it wins over a spare page's")
        _G.BT4Button1, _G.BT4Button13, keyOf["CLICK BT4Button13:Keybind"] = nil, nil, nil
        -- The other kind: an action attribute and the binding it answers.
        local button = OwnButton("ActionButton1", { action = 85, commandName = "ACTIONBUTTON1" })
        button.GetAttribute = function(_, what) if what == "action" then return 85 elseif what == "commandName" then return "ACTIONBUTTON1" end end
        _G.Dominos = { ActionButtons = { buttons = { [button] = 1 } } }
        K:Update()
        Equal(S[wrath.key].text .. " " .. S[key].text, "1 1", "a button with an action attribute: the slot it holds, page 1 kept as a spare")
        _G.Dominos = nil
        actionSlots[2], actionSlots[13], actionSlots[85] = slot2, nil, { "spell", 5176 }
        K:Update()
        Equal(S[key].text .. " " .. S[wrath.key].text, "1 C2", "and with the bar addon gone, Blizzard's bars as before")
    end

    -- A burst of changes is read once.
    queued, reads = #timers, actionReads
    for _ = 1, 5 do Fire("ACTIONBAR_SLOT_CHANGED", 3) end
    Equal(#timers - queued, 1, "five slot changes queue one read")
    Flush()
    Equal(actionReads - reads, K.SLOTS, "which reads every slot once")

    -- Unbound: no key.
    keyOf.ACTIONBUTTON2 = nil
    Fire("UPDATE_BINDINGS")
    Flush()
    Equal(tostring(S[over.key].shown) .. " [" .. S[over.key].text .. "]", "false []", "a key unbound: none shown")

    -- Items: a potion, by itself or in a macro; a trinket by what's equipped.
    local function Icon(name)
        for _, icon in ipairs(B:Get("cd").icons) do
            if icon.name == name and S[icon].shown then return icon end
        end
    end
    bagItems = { { itemID = 118, hyperlink = "|cffffffff|Hitem:118|h[Minor Healing Potion]|h|r", iconFileID = 888 } }
    trinket, ammo, ammoCount = 5079, 2512, 200
    itemCount[118] = 3
    -- Ammo shows for a class that uses it; the druid's proc is kept to ask about.
    local clearcasting = ns.Spells:Find("Clearcasting")
    _G.UnitClass = function() return "Hunter", "HUNTER" end
    B:Rebuild()
    B:Assign("item:118", "cd") -- the potion on its own, ticked in the list
    B:AddItem("cd", 5079)
    B:Assign("ammo", "cd")
    actionSlots[3], keyOf.ACTIONBUTTON3 = { "item", 118 }, "3"
    actionSlots[5], keyOf.ACTIONBUTTON5 = { "item", 5079 }, "5"
    actionSlots[6], keyOf.ACTIONBUTTON6 = { "spell", 16870 }, "6"
    actionSlots[7], keyOf.ACTIONBUTTON7 = { "item", 2512 }, "7"
    K:Update()
    Equal(S[Icon("item:118").key].text, "3", "a bag item shows its slot's key")
    Equal(K:ForSpell(441), "3", "and Blizzard's icon for it finds it by its use spell")
    actionSlots[3], macroItems[7] = { "macro", 7, "" }, 118
    K:Update()
    Equal(S[Icon("item:118").key].text .. " " .. tostring(S[Icon("item:118").key].shown), "3 true", "as does a macro that uses it")
    Equal(S[Icon("slot:13").key].text, "5", "a trinket shows the key for what's equipped")
    Equal(tostring(K:ForEntry(ns.Spells:Find("ammo"))) .. " " .. tostring(clearcasting and clearcasting.kind) .. " "
        .. tostring(K:ForEntry(clearcasting)) .. " " .. tostring(S[Icon("ammo").key].shown), "nil proc nil false",
        "ammunition and procs have nothing to press")
    -- A key along the bottom only moves the count up on an icon that shows one.
    local potion, quiver = Icon("item:118"), Icon("ammo")
    Equal(At(potion.count) .. " | " .. At(quiver.count), "TOPRIGHT TOPRIGHT -1 -1 | BOTTOMRIGHT BOTTOMRIGHT -1 1",
        "the potion's count moves up clear of its key; the ammo's, with no key, stays at the bottom")
    keyOf.ACTIONBUTTON3 = nil
    Fire("UPDATE_BINDINGS")
    Flush()
    Equal(tostring(S[potion.key].shown) .. " " .. At(potion.count), "false BOTTOMRIGHT BOTTOMRIGHT -1 1",
        "its key unbound: the potion's count comes back down at once")
    keyOf.ACTIONBUTTON3 = "3"
    Fire("UPDATE_BINDINGS")
    Flush()
    Equal(S[potion.key].text .. " " .. At(potion.count) .. " | " .. At(quiver.count),
        "3 TOPRIGHT TOPRIGHT -1 -1 | BOTTOMRIGHT BOTTOMRIGHT -1 1", "bound again: up again, and the ammo's stays put")
    _G.UnitClass = function() return "Druid", "DRUID" end
    -- A healthstone family: the key for the one it shows, else for any rank
    -- on your bars, the best first; a new key as soon as it moves on.
    actionSlots[8], keyOf.ACTIONBUTTON8 = { "item", 9421 }, "8"
    actionSlots[10], keyOf.ACTIONBUTTON10 = { "item", 5511 }, "0"
    K:Update()
    itemCount[19004] = 1
    B:Assign("family:healthstone", "cd")
    local stone = Icon("family:healthstone")
    Equal(stone.itemID .. " " .. S[stone.key].text .. " " .. tostring(S[stone.key].shown), "19004 8 true",
        "one with no key of its own: the Major Healthstone's key, the best rank on your bars")
    actionSlots[9], keyOf.ACTIONBUTTON9 = { "item", 5512 }, "9"
    K:Update()
    itemCount[5512] = 1
    Fire("BAG_UPDATE_DELAYED")
    Equal(stone.itemID .. " " .. S[stone.key].text, "5512 9", "a Minor one made: its own key, as soon as your bags change")
    itemCount[5512], itemCount[19004] = 0, 0
    B:TakeOff("cd", "family:healthstone")
    actionSlots[8], actionSlots[9], actionSlots[10] = nil, nil, nil
    K:Update()
    -- The main bar paged in a fight: text and the addon's own anchors only.
    lockdown = true
    bonusIndex = 8
    Settle("UPDATE_BONUS_ACTIONBAR")
    Equal(tostring(S[potion.key].shown) .. " " .. At(potion.count), "false BOTTOMRIGHT BOTTOMRIGHT -1 1",
        "a form's page in a fight takes the potion's key away: its count follows on the next frame")
    bonusIndex = nil
    Settle("UPDATE_BONUS_ACTIONBAR")
    lockdown = false
    Equal(At(potion.count), "TOPRIGHT TOPRIGHT -1 -1", "and back")
    B:SetAura("buff", "Thorns", true)
    Equal(B:Get("buff").holders[1].key, nil, "the Buffs bar's icons show auras, so get no key")

    -- Room for the key on your icon at 36: the count and countdown move clear.
    B:Clear("cd")
    B:Assign("Moonfire", "cd")
    moon = B:Get("cd").icons[1]
    key = moon.key
    local numbers = S[moon.cooldown].numbers
    Equal(At(moon.count) .. " | " .. At(numbers), "TOPRIGHT TOPRIGHT -1 -1 | CENTER CENTER 0 0",
        "a key along the bottom: the count goes top right, the countdown stays")
    Equal(S[moon.count].points[1][2] == moon and S[numbers].points[1][2] == moon.cooldown, true, "on the icon and its sweep")
    ns.Set("keybindPosition", "TOPRIGHT")
    ns.Set("keybindSize", 150)
    B:ApplyKeybinds()
    Equal(Last(key, "SetFontObject") .. " " .. At(key) .. " " .. Last(key, "SetJustifyH"), "FECMFont16 TOPRIGHT TOPRIGHT -2 -2 RIGHT",
        "top right, half as big again")
    Equal(At(moon.count) .. " | " .. At(numbers), "BOTTOMRIGHT BOTTOMRIGHT -1 1 | CENTER CENTER 0 -4",
        "the count back home, the countdown moved down clear of the key")
    ns.Set("keybindPosition", "BOTTOM")
    ns.Set("keybindSize", 100)
    B:SetOption("cd", "size", 20)
    Equal(At(numbers), "CENTER CENTER 0 4", "a small icon: the countdown moves up clear of a key along the bottom")
    -- Only on an icon that shows a key: with keybinds on, one with no key
    -- keeps its countdown in its middle (a player saw them all lifted).
    local bound = keyOf.ACTIONBUTTON1
    keyOf.ACTIONBUTTON1 = nil
    Fire("UPDATE_BINDINGS")
    Flush()
    local unbound = tostring(S[key].shown) .. " " .. At(numbers)
    keyOf.ACTIONBUTTON1 = bound
    Fire("UPDATE_BINDINGS")
    Flush()
    Equal(unbound .. " | " .. tostring(S[key].shown) .. " " .. At(numbers), "false CENTER CENTER 0 0 | true CENTER CENTER 0 4",
        "no key on it: its countdown in the middle, keybinds still on; bound again, up clear of it")
    -- Its own countdown size (settings per spell): bigger numbers, moved
    -- further up, clear of the key; back to Icon details' size, back down.
    B:SetSpellLook("Moonfire", "size", 150)
    local _, lift = ns.Style:KeyFit(20, ns.Style:CountdownSize(20, 150), "BOTTOM", 100)
    local own = At(numbers) .. " " .. Last(moon.cooldown, "SetCountdownFont")
    B:SetSpellLook("Moonfire", "size", nil)
    Equal(tostring(lift > 4) .. " " .. own .. " | " .. At(numbers), "true CENTER CENTER 0 " .. lift .. " FECMFont17 | CENTER CENTER 0 4",
        "its own size at 150%: the countdown bigger and further up, clear of the key; back to the Look page's: as it was")
    ns.Set("keybinds", false)
    B:ApplyKeybinds()
    Equal(At(moon.count) .. " | " .. At(numbers) .. " " .. tostring(S[key].shown), "BOTTOMRIGHT BOTTOMRIGHT -1 1 | CENTER CENTER 0 0 false",
        "off: no key, and the count and countdown back home")
    Equal(#printed, 0, "no errors from keybinds")

    -- Every icon size, position and key size: the key fits the icon and clears
    -- the countdown, which stays inside it.
    local Style, bad, cases = ns.Style, {}, { { 46, 25 }, { 26, 15 }, { 26, 13 } }
    for size = 20, 64 do cases[#cases + 1] = { size, Style:CountdownSize(size) } end
    for _, case in ipairs(cases) do
        local art, c = case[1], case[2]
        for _, position in ipairs(ns.KEYBIND_POSITIONS) do
            for scale = 50, 150, 10 do
                local size, lift = Style:KeyFit(art, c, position, scale)
                local up = math.abs(lift)
                local fits = size >= 8 and 2 + .75 * size <= art and 2 + .75 * size + 1 <= art / 2 - .75 * c / 2 + up
                    and art / 2 + .75 * c / 2 + up <= art and (lift == 0 or (position == "BOTTOM") == (lift > 0))
                if not fits then bad[#bad + 1] = art .. "/" .. c .. "/" .. position .. "/" .. scale .. " " end
            end
        end
    end
    for art = 36, 64 do
        local _, lift = Style:KeyFit(art, Style:CountdownSize(art), "BOTTOM", 100)
        if lift ~= 0 then bad[#bad + 1] = "moved at " .. art .. " " end
    end
    Equal(table.concat(bad), "", "every key fits its icon, clear of the countdown; from 36 up nothing moves")
    local function Fit(...)
        local size, lift = Style:KeyFit(...)
        return size .. "," .. lift
    end
    Equal(table.concat({ Fit(36, 18, "BOTTOM", 100), Fit(36, 18, "TOPRIGHT", 150), Fit(20, 11, "BOTTOM", 100),
        Fit(64, 32, "BOTTOM", 150), Fit(46, 25, "BOTTOM", 100), Fit(26, 15, "BOTTOM", 100) }, " "),
        "11,0 16,-4 8,4 29,5 14,0 8,2", "your icons and Blizzard's Essential and Utility rows")
    Equal((Style:KeyFit(26, 13, "TOP", 100)) .. " " .. (Style:KeyFit(26, 13, "TOPLEFT", 150)), "8 12", "and the Look page's preview")

    -- The Look page: a tick, where on the icon and how big, shown live.
    Environment()
    Names()
    actionSlots[1], keyOf.ACTIONBUTTON1 = { "spell", 8924 }, "1"
    _G.FECMFrame = nil
    ns = Load({ useBars = true, notesSeen = "dev" })
    B, K = ns.Bars, ns.Keybinds
    B:Assign("Moonfire", "cd")
    local icon = B:Get("cd").icons[1]
    SlashCmdList.FECM("")
    local lw = FECMFrame
    lw:Select("look")
    local samples = lw.sampleIcons.icons
    local function Keys()
        local list = {}
        for i, sample in ipairs(samples) do list[i] = S[sample.key].shown and S[sample.key].text or "-" end
        return table.concat(list, " ")
    end
    Equal(S[lw.keybinds.text].text .. " " .. tostring(lw.keybinds:GetChecked()), "Keybinds on icons false",
        "a tick on the Look page, off to start with")
    Equal(S[lw.keyPlace].alpha .. " " .. S[lw.keySize].alpha .. " " .. Keys(), "0.35 0.35 - - - -", "its choices greyed, and no keys on the preview")
    -- Greyed, both still say why on hover, and the slider ignores clicks.
    local keyTrack, pill = lw.keySize.track, lw.keyPlace.buttons[1]
    S[pill].scripts.OnEnter(pill)
    local pillNote = S[lw.note].text
    S[keyTrack].scripts.OnEnter(keyTrack)
    Equal(pillNote .. " | " .. S[lw.note].text .. " | " .. tostring(Last(keyTrack, "EnableMouse")),
        "Tick Keybinds on icons first. | Tick Keybinds on icons first. | true", "the greyed pills and slider both say why on hover")
    S[keyTrack].scripts.OnMouseDown(keyTrack)
    Equal(ns.Get("keybindSize") .. " " .. tostring(S[keyTrack].scripts.OnUpdate) .. " " .. tostring(Last(lw.keySize, "EnableMouseWheel")),
        "100 nil false", "a click on the greyed slider changes nothing, nor does the wheel")
    local rebuilds, rebuild = 0, B.Rebuild
    B.Rebuild = function(...)
        rebuilds = rebuilds + 1
        return rebuild(...)
    end
    lw.keybinds:Click()
    Equal(tostring(ns.Get("keybinds")) .. " " .. S[lw.keyPlace].alpha .. " " .. S[lw.keySize].alpha, "true 1 1", "ticked: on, and its choices usable")
    S[pill].scripts.OnEnter(pill)
    pillNote = S[lw.note].text
    S[keyTrack].scripts.OnEnter(keyTrack)
    Equal(pillNote .. " | " .. S[lw.note].text:sub(1, 17) .. " | " .. tostring(Last(lw.keySize, "EnableMouseWheel")),
        "Where the key sits on each icon. At the bottom, the count or charges on an icon with a key move to the top right. | The key's size: 1 | true",
        "usable: each explains itself, counts and charges alike, and the wheel works")
    Equal(Keys(), "1 S2 M4 C3", "the preview shows keys at once")
    local first = samples[1].key
    Equal(At(first) .. " " .. Last(first, "SetFontObject"), "BOTTOM BOTTOM 0 2 FECMFont8", "along the bottom, sized to the preview's icons")
    Equal(S[icon.key].text .. " " .. tostring(S[icon.key].shown), "1 true", "and your bar shows its real key")
    lw.keyPlace.buttons[4]:Click()
    Equal(ns.Get("keybindPosition") .. " " .. At(first) .. " | " .. At(icon.key) .. " " .. rebuilds,
        "TOPRIGHT TOPRIGHT TOPRIGHT -2 -2 | TOPRIGHT TOPRIGHT -2 -2 0", "Top right: the preview and your bars move there, with no rebuild")
    lw.keySize:Choose(150)
    Equal(ns.Get("keybindSize") .. " " .. Last(first, "SetFontObject") .. " " .. Last(icon.key, "SetFontObject"), "150 FECMFont12 FECMFont16",
        "bigger keys, each sized to its own icon")
    lw.keybinds:Click()
    local anyShown = S[icon.key].shown
    for _, sample in ipairs(samples) do anyShown = anyShown or S[sample.key].shown end
    Equal(tostring(ns.Get("keybinds")) .. " " .. tostring(anyShown), "false false", "unticked: every key hidden")
    -- The same path as the preview: a bar icon its size draws the key the same way.
    lw.keybinds:Click()
    B:SetOption("cd", "size", 26)
    Equal(Last(icon.key, "SetFontObject") .. " " .. At(icon.key) .. " " .. S[icon.key].width .. " " .. Last(icon.key, "SetJustifyH"),
        Last(first, "SetFontObject") .. " " .. At(first) .. " " .. S[first].width .. " " .. Last(first, "SetJustifyH"),
        "a bar icon as big as the preview's draws its key exactly the same way")
    B.Rebuild = rebuild
    Equal(#printed, 0, "no errors from the Look page's keybinds")

    -- Kept over a reload; anything else reads as the defaults.
    local saved = ForeverEnhancedCooldownManagerDB
    Environment(true)
    ns = Load(saved)
    Equal(tostring(ns.Get("keybinds")) .. " " .. ns.Get("keybindPosition") .. " " .. ns.Get("keybindSize"), "true TOPRIGHT 150", "kept over a reload")
    saved.keybinds, saved.keybindPosition, saved.keybindSize = "yes", "MIDDLE", 400
    Equal(tostring(ns.Get("keybinds")) .. " " .. ns.Get("keybindPosition") .. " " .. ns.Get("keybindSize"), "false BOTTOM 100",
        "anything else reads as off, at the bottom, at 100")
    Equal(#printed, 0, "no errors")
end)()

-- The Layout page's drawing: your look and keys ----------------------------------------------

-- In a function of its own: the main chunk is near Lua's limit of 200 locals.
;(function()
    local function Flush()
        for _ = 1, 5 do
            local list = timers
            timers = {}
            for _, timer in ipairs(list) do timer() end
            if #timers == 0 then return end
        end
    end
    local function At(region)
        local p = S[region].points[1]
        return p[1] .. " " .. p[3] .. " " .. p[4] .. " " .. p[5]
    end
    local function On(ring) return ring ~= nil and S[ring[1]].shown == true end -- rings not made yet: off

    Environment()
    Display()
    local spellName = C_Spell.GetSpellName
    local extra = { [8921] = "Moonfire", [8924] = "Moonfire", [5176] = "Wrath", [7384] = "Overpower", [782] = "Thorns" }
    C_Spell.GetSpellName = function(id) return extra[id] or spellName(id) end
    actionSlots[1], keyOf.ACTIONBUTTON1 = { "spell", 8924 }, "1"
    actionSlots[2], keyOf.ACTIONBUTTON2 = { "spell", 5176 }, "SHIFT-2"
    actionSlots[3], keyOf.ACTIONBUTTON3 = { "spell", 782 }, "3"
    _G.FECMFrame = nil
    ns = Load({ useBars = true, prdSkin = false, keybinds = true, notesSeen = "dev" })
    local Bars, Layout = ns.Bars, ns.Layout
    for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do Bars:Assign(name, "cd") end
    Bars:Assign("Thorns", "util")
    Bars:SetAura("buff", "Thorns", true)
    Layout:Apply("pyramid")
    Flush()
    -- Ticks as wide as their labels while the window is made, to check the new
    -- one's room.
    local fixedWidth = Proto.GetStringWidth
    Proto.GetStringWidth = function(self) return #(S[self].text or "") * 6 end
    SlashCmdList.FECM("")
    Proto.GetStringWidth = fixedWidth
    local lw = FECMFrame
    lw:Select("layout")
    local page = lw.pages.layout
    -- What each tile in a row shows: its key or -, then b and s for its own
    -- border and shadow.
    local function Look(tile)
        return (S[tile.key].shown and S[tile.key].text or "-") .. (On(tile.decor.border) and "b" or "")
            .. (On((tile.decor.shadow or {})[1]) and "s" or "")
    end
    local function Row(key)
        local list = {}
        for _, tile in ipairs(page.rows[key].tiles) do
            if S[tile].shown then list[#list + 1] = Look(tile) end
        end
        return table.concat(list, " ")
    end
    local function Boxed(key)
        local decor = page.rows[key].decor
        return (On(decor.border) and "b" or "") .. (On((decor.shadow or {})[1]) and "s" or "")
    end

    -- The tick: on to start with, beside the display's, clear of the sliders.
    Equal(S[page.live.text].text .. " " .. tostring(page.live:GetChecked()) .. " " .. tostring(ns.Get("layoutPreview")),
        "Live preview true true", "a Live preview tick on the Layout page, on to start with")
    local p = S[page.live].points[1]
    Equal(p[1] .. " " .. p[2] .. " " .. p[3] .. " " .. tostring(S[page.live].parent == page.box), "BOTTOMLEFT 12 10 true",
        "in the drawing's bottom left corner, level with Unlock bars (its label ran into Row spacing beside the display's tick)")
    local function Point(region)
        local q = S[region].points[1]
        return table.concat({ table.unpack(q, 1, q.n) }, " ")
    end
    Equal(Point(page.shown) .. " | " .. Point(page.match) .. " | " .. Point(page.spacing) .. " | " .. Point(page.iconSpacing),
        "BOTTOMLEFT 16 36 | BOTTOMLEFT 16 14 | BOTTOMRIGHT -16 34 | BOTTOMRIGHT -16 12",
        "the page's other controls where they were")

    -- Keys on your Cooldowns and Utility icons, as on your bars; none on an
    -- unbound spell, an empty spot or the Buffs row.
    Equal(Row("cd") .. " | " .. Row("util") .. " | " .. Row("buff"), "1 S2 - - - - | 3 - - - - | - - - -",
        "each icon's real key, nothing on an unbound spell, an empty spot or Buffs")
    local moon = page.rows.cd.tiles[1]
    Equal(At(moon.key) .. " " .. tostring(S[moon.key].points[1][2] == moon) .. " " .. Last(moon.key, "SetFontObject") .. " "
        .. S[moon.key].width .. " " .. Last(moon.key, "SetJustifyH") .. " " .. S[moon.key].colour[1],
        "BOTTOM BOTTOM 0 2 true FECMFont8 21 CENTER 0.9", "placed and sized as on an icon the tile's size (25)")
    Equal(tostring(S[moon.key].parent == moon) .. " " .. tostring(moon.decor.border), "true nil",
        "the tile's own text; no rings made while border and shadow are off")

    -- The border and shadow from the Look page, live.
    ns.Set("iconBorder", "icon")
    Equal(Row("cd") .. " | " .. Row("buff") .. " | " .. Boxed("cd"), "1b S2b -b - - - | -b - - - | ",
        "a border round each icon, the Buffs row's too; empty spots stay plain")
    Equal(S[moon.decor.border[1]].parent == moon, true, "the tile's own rings, made as one is chosen")
    ns.Set("iconShadow", "icon")
    Equal(Row("cd"), "1bs S2bs -bs - - -", "and a shadow")
    ns.Set("iconBorder", "bar")
    ns.Set("iconShadow", "bar")
    local cdRow = page.rows.cd
    Equal(Row("cd") .. " | " .. Boxed("cd") .. " " .. Boxed("util") .. " [" .. Boxed("buff") .. "] [" .. Boxed("debuff") .. "]",
        "1 S2 - - - - | bs bs [] []", "round whole bars: not packed Buffs, nor an empty row")
    local span = S[cdRow.span]
    Equal(tostring(span.points[1][2] == cdRow.tiles[1]) .. " " .. span.points[1][1] .. " " .. tostring(span.points[2][2] == cdRow.tiles[3])
        .. " " .. span.points[2][1] .. " " .. tostring(S[cdRow.decor.border[1]].points[1][2] == cdRow.span),
        "true TOPLEFT true BOTTOMRIGHT true", "round your three icons, not the empty spots")
    Bars:SetOption("buff", "showMissing", true)
    Bars:SetOption("cd", "whenReady", "hide")
    lw:Refresh()
    Equal(Boxed("buff") .. " [" .. Boxed("cd") .. "]", "bs []", "as on your bars: fixed Buffs spots get it, a bar hiding ready icons doesn't")
    Bars:SetOption("cd", "whenReady", "dim")
    lw:Refresh()
    Equal(Boxed("cd"), "bs", "one dimming them does")
    Bars:SetOption("cd", "whenReady", "show")
    Layout:SetAcross("cd", 2)
    lw:Refresh()
    Equal(Row("cd") .. " " .. tostring(S[cdRow.span].points[2][2] == cdRow.tiles[2]) .. " " .. S[cdRow.more].text, "1 S2 true +1",
        "fewer across: round the icons that fit")
    Layout:SetAcross("cd", 6)
    -- A row beside the display fills from the display outwards.
    Layout:Apply("sides")
    Bars:SetAura("buff", "Clearcasting", true)
    lw:Refresh()
    local buffRow = page.rows.buff
    Equal(buffRow.place .. " " .. tostring(S[buffRow.span].points[1][2] == buffRow.tiles[2]) .. " "
        .. tostring(S[buffRow.span].points[2][2] == buffRow.tiles[1]) .. " " .. Boxed("buff"), "left true true bs",
        "beside the display on the left, round both its icons")
    Layout:Apply("pyramid")
    ns.Set("iconBorder", "icon")
    ns.Set("iconShadow", "off")

    -- Keybind settings, live.
    ns.Set("keybindPosition", "TOPRIGHT")
    Equal(At(moon.key) .. " " .. Last(moon.key, "SetJustifyH"), "TOPRIGHT TOPRIGHT -2 -2 RIGHT", "Top right")
    ns.Set("keybindSize", 150)
    Equal(Last(moon.key, "SetFontObject"), "FECMFont11", "half as big again, on the tile")
    ns.Set("keybindPosition", "BOTTOM")
    -- The size chosen only resizes the keys: smaller ones stay at the smallest
    -- readable text, as on your bars, and never drop off the drawing.
    local barKey = Bars:Get("cd").icons[1].key
    local sizes = {}
    for _, scale in ipairs({ 50, 90, 100 }) do
        ns.Set("keybindSize", scale)
        sizes[#sizes + 1] = scale .. ":" .. Row("cd") .. ":" .. Last(moon.key, "SetFontObject")
    end
    Equal(table.concat(sizes, " ") .. " | " .. tostring(S[barKey].shown),
        "50:1b S2b -b - - -:FECMFont8 90:1b S2b -b - - -:FECMFont8 100:1b S2b -b - - -:FECMFont8 | true",
        "smaller keys on the default tiles (25): still shown, at the smallest readable size")
    ns.Set("keybindSize", 100)
    -- Only the tile decides: a key on every tile at least as big as the
    -- smallest icon your bars can have (20), at any size chosen; none below.
    local wrongTiles = {}
    for bar = 20, 40 do
        Bars:SetOption("cd", "size", bar)
        for scale = 50, 150, 10 do
            ns.Set("keybindSize", scale)
            local tile = S[moon].width
            if S[moon.key].shown ~= (tile >= ns.BAR_LIMITS.size[1]) then
                wrongTiles[#wrongTiles + 1] = bar .. "@" .. scale .. "=" .. tile .. " "
            end
        end
    end
    ns.Set("keybindSize", 100)
    Equal(table.concat(wrongTiles), "", "a key on each tile from 20 up, whatever size is chosen")
    Bars:SetOption("cd", "size", 20)
    lw:Refresh()
    Equal(Row("cd") .. " | " .. Row("util") .. " | " .. S[moon].width, "-b -b -b - - - | 3b - - - - | 14",
        "a small bar's tiles too small for a key; a bigger one's keep theirs")
    Bars:SetOption("cd", "size", 36)
    lw:Refresh()
    ns.Set("keybinds", false)
    Equal(Row("cd") .. " | " .. Row("util"), "-b -b -b - - - | -b - - - -", "keybinds unticked: none")
    ns.Set("keybinds", true)
    Equal(Row("cd"), "1b S2b -b - - -", "and back")

    -- Your bindings and action bars, live, with nothing redrawn: in a fight too.
    local draws, refresh = 0, page.Refresh
    page.Refresh = function(...)
        draws = draws + 1
        return refresh(...)
    end
    keyOf.ACTIONBUTTON1 = "CTRL-1"
    Fire("UPDATE_BINDINGS")
    Flush()
    actionSlots[4], keyOf.ACTIONBUTTON4 = { "spell", 7384 }, "4"
    Fire("ACTIONBAR_SLOT_CHANGED", 4)
    Flush()
    Equal(Row("cd") .. " " .. draws, "C1b S2b 4b - - - 0", "a key rebound and a spell placed: shown at once, nothing redrawn")
    actionSlots[85] = { "spell", 7384 }
    ns.Keybinds:Update()
    lockdown = true
    bonusIndex = 8
    Settle("UPDATE_BONUS_ACTIONBAR")
    Equal(Row("cd") .. " " .. draws, "-b -b C1b - - - 0", "a form's page in a fight: its keys on the next frame")
    bonusIndex = nil
    Settle("UPDATE_BONUS_ACTIONBAR")
    lockdown = false
    Equal(Row("cd"), "C1b S2b 4b - - -", "and back")
    page.Refresh = refresh

    -- Dragged to another row or off: the look and key go with the spell.
    S[moon].scripts.OnDragStart(moon)
    Equal(Look(moon), "-", "picked up, its spot is plain")
    keyOf.ACTIONBUTTON2 = "SHIFT-3"
    Fire("UPDATE_BINDINGS")
    Flush()
    Equal(Look(moon) .. " " .. Look(cdRow.tiles[2]), "- S3b", "a key change meanwhile leaves it plain")
    S[page.rows.util].mouseOver = true
    S[moon].scripts.OnDragStop(moon)
    S[page.rows.util].mouseOver = nil
    Equal(Row("cd") .. " | " .. Row("util"), "S3b 4b - - - - | 3b C1b - - -", "moved to Utility: its key and border there, the tiles behind it following")
    local off = page.rows.util.tiles[2]
    S[off].scripts.OnDragStart(off)
    S[off].scripts.OnDragStop(off)
    Equal(tostring(off.name) .. " " .. Row("util"), "nil 3b - - - -", "dragged off: its spot plain again")

    -- Nothing takes the mouse: only textures and text on the tiles and rows.
    local wrong, strips, tiles = {}, {}, {}
    for _, row in pairs(page.rows) do
        strips[row.strip] = true
        local parts = { { row.span, "Texture", row.strip } }
        for _, ring in ipairs({ row.decor.border or {}, table.unpack(row.decor.shadow or {}) }) do -- rings not made yet: none
            for _, strip in ipairs(ring) do parts[#parts + 1] = { strip, "Texture", row.strip } end
        end
        for _, tile in ipairs(row.tiles) do
            tiles[tile] = true
            parts[#parts + 1] = { tile.key, "FontString", tile }
            for _, ring in ipairs({ tile.decor.border or {}, table.unpack(tile.decor.shadow or {}) }) do
                for _, strip in ipairs(ring) do parts[#parts + 1] = { strip, "Texture", tile } end
            end
        end
        for _, part in ipairs(parts) do
            if S[part[1]].kind ~= part[2] or S[part[1]].parent ~= part[3] then wrong[#wrong + 1] = row.key end
        end
    end
    -- And nothing else sits on a row's strip (its tiles aside) or on a tile.
    for _, obj in ipairs(objects) do
        local s = S[obj]
        if s and strips[s.parent] and s.kind ~= "Texture" and s.kind ~= "Button" then wrong[#wrong + 1] = s.kind end
        if s and tiles[s.parent] and s.kind ~= "Texture" and s.kind ~= "FontString" then wrong[#wrong + 1] = s.kind end
    end
    Equal(table.concat(wrong, " "), "", "the border, shadow and key are textures and text on the tile or row, which take no mouse")

    -- Off: drawn as before, plain icons and grey spots.
    ns.Set("iconShadow", "bar")
    page.live:Click()
    local empty = cdRow.tiles[3]
    Equal(tostring(ns.Get("layoutPreview")) .. " " .. Row("cd") .. " | " .. Row("util") .. " [" .. Boxed("cd") .. "]",
        "false - - - - - - | - - - - - []", "unticked: no border, shadow or keys")
    Equal(tostring(S[cdRow.tiles[1].texture].texture ~= nil) .. " " .. Last(empty.texture, "SetColorTexture"), "true " .. ns.Theme.CONTROL_BORDER[1],
        "your icons, then grey spots, as before")
    -- The Look page's preview keeps its own.
    lw:Select("look")
    local samples = lw.sampleIcons.icons
    Equal(tostring(S[samples[1].key].shown) .. " " .. S[samples[1].key].text .. " " .. tostring(On(samples[1].decor.border)), "true 1 true",
        "the Look page's preview isn't affected")
    lw:Select("layout")
    page.live:Click()
    Equal(tostring(ns.Get("layoutPreview")) .. " " .. Row("cd") .. " [" .. Boxed("cd") .. "]", "true S3b 4b - - - - [s]", "ticked again: back at once")

    -- Kept over a reload; anything else reads as on.
    ns.Set("layoutPreview", false)
    Equal(#printed .. " " .. tostring(page.drawError), "0 nil", "no errors from the Layout page's drawing")
    local saved = ForeverEnhancedCooldownManagerDB
    Environment(true)
    ns = Load(saved)
    Equal(ns.Get("layoutPreview"), false, "kept over a reload")
    saved.layoutPreview = "yes"
    Equal(ns.Get("layoutPreview"), true, "anything else reads as on")
end)()

-- All bars: every bar's size together -------------------------------------------------------

-- In a function of its own: the main chunk is near Lua's limit of 200 locals.
;(function()
    local function Spot(frame)
        local p = S[frame].points[1]
        return string.format("%s %g %g", p[1], p[4], p[5])
    end
    local function Point(region, i)
        local q = S[region].points[i or 1]
        return table.concat({ table.unpack(q, 1, q.n) }, " ")
    end
    local function Width(frame) return string.format("%g", S[frame].width) end

    Environment()
    Display()
    _G.FECMFrame = nil
    ns = Load({ useBars = true, prdSkin = false, keybinds = true, notesSeen = "dev" })
    local Bars, Layout = ns.Bars, ns.Layout
    for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do Bars:Assign(name, "cd") end
    Bars:Assign("Attack", "util")
    Bars:SetAura("buff", "Thorns", true)
    Layout:Apply("pyramid")
    Bars:SetOption("cd", "size", 48) -- Cooldowns bigger than the rest
    local cd, util, buff = Bars:Get("cd"), Bars:Get("util"), Bars:Get("buff")
    local buffBox = buff.container
    -- The bars as drawn: Cooldowns' and Utility's icons, the packed Buffs
    -- row's scale, each bar's width (and Cooldowns' height), where the three
    -- bars are, and how wide the display is.
    local function Shape()
        return table.concat({ Width(cd.icons[1]), Width(util.icons[1]), string.format("%g", S[buffBox].scale), Width(cd),
            string.format("%g", S[cd].height), Width(buff), Spot(cd), Spot(util), Spot(buff), Width(prd) }, " ")
    end

    -- 100 to start with: every bar exactly its own size.
    Equal(ns.Get("barScale"), 100, "All bars starts at 100")
    local own = {}
    for size = ns.BAR_LIMITS.size[1], ns.BAR_LIMITS.size[2] do
        if ns.IconSize({ size = size }) ~= size then own[#own + 1] = size end
    end
    Equal(table.concat(own, " "), "", "at 100 every bar is its own size")
    local before = Shape()
    Equal(before, "48 36 1 144 48 36 BOTTOM 0 -80 TOP 0 -100 TOP 0 -136 288",
        "Cooldowns at 48, the rest at 36, stacked round the display as wide as the widest row")

    -- Bigger together: each keeps its size next to the others.
    Bars:SetScale(150)
    Equal(Shape(), "72 54 1.5 216 72 54 BOTTOM 0 -80 TOP 0 -100 TOP 0 -154 432",
        "at 150 every bar is half as big again, the rows below move down and the display widens")
    Equal(S[cd.icons[1]].width * 36 == S[util.icons[1]].width * 48, true, "Cooldowns still bigger than Utility, by as much")
    Equal(Last(cd.icons[1].cooldown, "SetCountdownFont") .. " " .. Last(util.icons[1].cooldown, "SetCountdownFont"),
        "FECMFont36 FECMFont27", "the numbers grow with the icons")
    Equal(ns.BarData("cd").size .. " " .. ns.BarData("util").size, "48 36", "each bar's own size stays as you set it")
    Bars:SetScale(100)
    Equal(Shape(), before, "back at 100, exactly as before")

    -- Fixed Buffs spots follow it too.
    Bars:SetScale(125)
    Bars:SetOption("buff", "showMissing", true)
    Equal(Width(buff.holders[1]) .. " " .. Width(buff) .. " " .. S[S[buffBox].slots.b1.supplied.SetDurationCooldown].last.SetCountdownFont[1],
        "45 45 FECMFont23", "fixed Buffs spots at 125: 45, their numbers to match")
    Bars:SetOption("buff", "showMissing", false)

    -- Each bar's own Icon size still fine-tunes it.
    Bars:SetScale(150)
    SlashCmdList.FECM("")
    local lw = FECMFrame
    lw:Select("cd")
    local bp = lw.pages.bar
    Equal(bp.size.current, 48, "a bar's own Icon size slider shows its own size")
    -- Its note says the size on screen, while All bars isn't 100.
    local function SizeNote()
        S[bp.size.track].scripts.OnEnter(bp.size.track)
        local text = S[lw.note].text
        S[bp.size.track].scripts.OnLeave(bp.size.track)
        return text
    end
    Equal(SizeNote(), "This bar's own size. All bars on the Layout page is at 150, so its icons show at 72.",
        "hovering Icon size says All bars makes Cooldowns' 48 show at 72")
    Equal(S[lw.note].text, lw.lastNote, "the note going back after")
    bp.size:Choose(40)
    Equal(ns.BarData("cd").size .. " " .. Width(cd.icons[1]) .. " " .. Width(util.icons[1]), "40 60 54",
        "and still fine-tunes that bar: 40 at 150 is 60, the others untouched")
    bp.size:Choose(48)

    -- Keybinds sized to the icon on screen, when the Look page changes them too.
    ns.Set("keybindPosition", "TOP")
    Bars:ApplyKeybinds()
    Equal(Last(cd.icons[1].key, "SetFontObject") .. " " .. Width(cd.icons[1].key), "FECMFont22 68",
        "keybinds follow the icon on screen (72), not the bar's own 48")
    ns.Set("keybindPosition", "BOTTOM")
    -- Icons can be up to 96 now: a key still fits, clear of the countdown.
    local Style, bad = ns.Style, {}
    for art = ns.BAR_LIMITS.size[2] + 1, ns.BAR_LIMITS.size[2] * ns.BAR_SCALE[2] / 100 do
        local c = Style:CountdownSize(art)
        for _, position in ipairs(ns.KEYBIND_POSITIONS) do
            for scale = 50, 150, 10 do
                local size, lift = Style:KeyFit(art, c, position, scale)
                local up = math.abs(lift)
                local fits = size >= 8 and 2 + .75 * size <= art and 2 + .75 * size + 1 <= art / 2 - .75 * c / 2 + up
                    and art / 2 + .75 * c / 2 + up <= art
                if not fits then bad[#bad + 1] = art .. "/" .. position .. "/" .. scale .. " " end
            end
        end
    end
    Equal(table.concat(bad), "", "a key fits every icon up to 96, clear of the countdown")

    -- Kept within 50 to 150, and an icon never under 20.
    Bars:SetScale(400)
    local high = ns.Get("barScale")
    Bars:SetScale(10)
    Equal(high .. " " .. ns.Get("barScale"), "150 50", "All bars goes from 50 to 150")
    Equal(Width(cd.icons[1]) .. " " .. Width(util.icons[1]), "24 20", "at 50: 48 is 24, and 36 stops at 20, the smallest a bar can have")
    lw:Select("util")
    local small = SizeNote()
    lw:Select("cd")
    Equal(small .. "|" .. SizeNote(), "This bar's own size. All bars on the Layout page is at 50, so its icons show at 20, the smallest they go."
        .. "|This bar's own size. All bars on the Layout page is at 50, so its icons show at 24.", "the note says when a bar stops at 20")
    local wrong = {}
    for percent = ns.BAR_SCALE[1], ns.BAR_SCALE[2], 5 do
        ns.Set("barScale", percent)
        local last = 0
        for size = ns.BAR_LIMITS.size[1], ns.BAR_LIMITS.size[2] do
            local got, exact = ns.IconSize({ size = size }), size * percent / 100
            -- Never under 20 or over 96; a bigger bar never smaller; to the
            -- nearest whole size unless that's under 20.
            if got < 20 or got > 96 or got < last or (exact >= 20 and math.abs(got - exact) > .5) then
                wrong[#wrong + 1] = size .. "@" .. percent .. "=" .. got .. " "
            end
            last = got
        end
    end
    Equal(table.concat(wrong), "", "every size at every step: from 20 to 96, in order, rounded")
    ns.Set("barScale", 999)
    local odd = ns.Get("barScale")
    ns.Set("barScale", "big")
    Equal(odd .. " " .. ns.Get("barScale"), "100 100", "a saved value out of range, or not a number, reads as 100")
    Bars:SetScale(100)
    Equal(SizeNote(), "This bar's icon size. All bars on the Layout page sizes every bar together.", "at 100 it just says what it is")

    -- Beside the display, a bar sits level with its middle at its size on screen.
    Layout:Apply("sides")
    Bars:SetScale(150)
    Equal(Spot(buff) .. " " .. Spot(Bars:Get("debuff")), "TOPRIGHT -100 -63 TOPLEFT 100 -63",
        "Buffs and Debuffs beside the display, level with its middle at 54")
    Bars:SetScale(100)
    Layout:Apply("pyramid")

    -- The Layout page: the slider, above the spacing sliders.
    Bars:SetScale(150)
    lw:Select("layout")
    local page = lw.pages.layout
    local all = page.allBars
    Equal(S[all.label].text .. " " .. all.current, "All bars 150", "an All bars slider on the Layout page, showing where it is")
    Equal(Point(all) .. " " .. Width(all) .. " | " .. Point(all.track) .. " | " .. Point(page.spacing.track),
        "BOTTOMRIGHT -16 56 330 | LEFT 190 0 | LEFT 100 0", "above Row spacing, with room for its longer label")
    -- The page is 638 across.
    Equal(638 - 16 - S[all].width + S[all.track].points[1][2], 638 - 16 - S[page.spacing].width + S[page.spacing.track].points[1][2],
        "its track lined up with the spacing sliders'")
    Equal(tostring(#S[all.label].text * 6 <= S[all.track].points[1][2] - 8), "true", "its label clear of its track (six units a letter)")
    -- (Grid size, for Snap to grid, a row over Display width: 4 Dec 2026.)
    Equal(Point(page.box, 2) .. " | " .. Point(page.snapSize) .. " | " .. Point(page.displayWidth) .. " | "
        .. (130 - 100 - S[page.snapSize].height) .. " " .. (100 - 78 - S[page.displayWidth].height) .. " "
        .. (78 - 56 - S[all].height) .. " " .. (56 - 34 - S[page.spacing].height) .. " " .. (34 - 12 - S[page.iconSpacing].height),
        "BOTTOMRIGHT -16 130 | BOTTOMRIGHT -16 100 | BOTTOMRIGHT -16 78 | 10 2 2 2 2",
        "the box ends 22 higher for each: Grid size 10 under the box, then Display width, All bars and the spacing, 2 apart")
    Equal(Point(page.shown) .. " " .. tostring(56 > S[page.shown].points[1][3] + S[page.shown].height), "BOTTOMLEFT 16 36 true",
        "above the ticks on the left, clear of them")
    -- Its note, on hover.
    S[all.track].scripts.OnEnter(all.track)
    local note = S[lw.note].text
    S[all.track].scripts.OnLeave(all.track)
    Equal(note, "Sizes all your bars together, in proportion. 100 is each bar's own Icon size. Icons never go under 20.",
        "hovering it explains it in the note line")
    Equal(S[lw.note].text, lw.lastNote, "and the note goes back after")
    -- Dragged: the bars and the drawing change at once.
    Equal(Width(page.rows.cd.tiles[1]), "50", "the drawing at 150: Cooldowns' 72 at .7")
    all:Choose(125)
    Equal(ns.Get("barScale") .. " " .. Width(cd.icons[1]) .. " " .. Width(page.rows.cd.tiles[1]), "125 60 42",
        "dragged to 125: your bars at once, and the drawing with them")
    S[all].scripts.OnMouseWheel(all, 1)
    Equal(ns.Get("barScale") .. " " .. all.current, "130 130", "the wheel steps by 5")
    Bars:SetScale(100)
    Equal(all.current, 100, "and it shows a change made anywhere else")

    -- Big icons: the drawing fits down the box as well as across, clear of
    -- its hint and buttons.
    for _, key in ipairs(ns.BAR_KEYS) do
        Bars:SetOption(key, "size", 64)
        Layout:SetAcross(key, 2)
    end
    Bars:SetScale(150)
    lw:Refresh()
    local lowest, highest = 0, math.huge
    for _, row in pairs(page.rows) do
        if S[row].shown then
            lowest = math.max(lowest, -S[row].points[1][5] + S[row].height)
            highest = math.min(highest, -S[row].points[1][5])
        end
    end
    -- The box is 243 tall: the page's 489 less 116 above it and 130 under it
    -- (22 less since Display width's row, 22 more since Snap to grid's), so
    -- the drawing scales down to fit.
    Equal(tostring(highest >= 28) .. " " .. tostring(lowest <= 243 - 28) .. " " .. Width(page.rows.cd.tiles[1]), "true true 44",
        "every row of 96 inside the box, drawn at 44")
    for _, key in ipairs(ns.BAR_KEYS) do Bars:SetOption(key, "size", 36) end
    Bars:SetOption("cd", "size", 48)
    Layout:Apply("pyramid")
    Bars:SetScale(100)
    Equal(Shape(), before, "back as it was")

    -- In a fight: your Cooldowns and Utility bars at once, the rest after.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    local calls = containerCallsInCombat
    all:Choose(125)
    Equal(Width(cd.icons[1]) .. " " .. Width(util.icons[1]), "60 45", "in a fight, your Cooldowns and Utility bars resize at once")
    Equal(tostring(buff.pendingLayout) .. string.format(" %g ", S[buffBox].scale) .. Width(buff) .. " " .. (containerCallsInCombat - calls),
        "true 1 36 0", "the Buffs bar waits, its secure icons untouched")
    Equal(tostring(Layout.pending) .. " " .. tostring(ns.Resource.pendingMatch) .. " " .. Width(prd), "true true 288",
        "and the stack and the display's width wait too")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(string.format("%g ", S[buffBox].scale) .. Width(buff) .. " " .. Spot(buff) .. " " .. Width(prd) .. " " .. tostring(Layout.pending),
        "1.25 45 TOP 0 -145 360 nil", "once it's over the Buffs bar catches up under Utility, and the display widens")

    -- Shared by every profile, like the bars' own sizes; Reset keeps it too.
    local mine = ns.ProfileName()
    ns.NewProfile("Raid")
    local there = ns.Get("barScale")
    ns.UseProfile(mine)
    Equal(there .. " " .. ns.Get("barScale"), "125 125", "the same in every profile")
    Layout:Reset()
    Equal(ns.Get("barScale") .. " " .. Width(cd.icons[1]), "125 60", "Reset keeps it, as it keeps your icon sizes")
    Equal(#printed .. " " .. tostring(page.drawError) .. " " .. tostring(bp.listError), "0 nil nil", "no errors")

    -- Kept over a reload, the bars drawn at it from the start.
    local saved = ForeverEnhancedCooldownManagerDB
    Environment(true)
    Display()
    ns = Load(saved)
    Equal(ns.Get("barScale") .. " " .. Width(ns.Bars:Get("cd").icons[1]), "125 60", "kept over a reload")

    -- Bars in no layout and never moved sit in their own spots above the
    -- action bar, each growing up from there: All bars spreads the spots out
    -- with the bars (or closes them up), so they never overlap.
    Bars = ns.Bars
    Bars:SetOption("cd", "size", 36)
    Bars:ResetPositions()
    local order = { "util", "cd", "buff", "debuff" }
    local function Spots()
        local spots = {}
        for _, key in ipairs(order) do
            local p = S[Bars:Get(key)].points[1]
            spots[#spots + 1] = p[1] .. " " .. p[5] .. "-" .. (p[5] + S[Bars:Get(key)].height)
        end
        return table.concat(spots, " ")
    end
    Bars:SetScale(100)
    Equal(Spots(), "BOTTOM 146-182 BOTTOM 190-226 BOTTOM 234-270 BOTTOM 278-314", "at 100 where they always were")
    Bars:SetScale(150)
    Equal(Spots(), "BOTTOM 146-200 BOTTOM 212-266 BOTTOM 278-332 BOTTOM 344-398", "at 150 spread out with the bars, the same 8 apart at 100 now 12")
    local overlaps = {}
    for percent = ns.BAR_SCALE[1], ns.BAR_SCALE[2], 5 do
        Bars:SetScale(percent)
        local below
        for _, key in ipairs(order) do
            local bottom = S[Bars:Get(key)].points[1][5]
            if below and bottom < below then overlaps[#overlaps + 1] = key .. "@" .. percent .. " " end
            below = bottom + S[Bars:Get(key)].height
        end
    end
    Equal(table.concat(overlaps), "", "at every step each bar clears the one under it")
    Bars:SetScale(100)
    Equal(#printed, 0, "no errors")
end)()

-- Grow arrows while you arrange your bars -------------------------------------------------

-- In a function of its own: the main chunk is near Lua's limit of 200 locals.
;(function()
    Environment()
    local ns = Load({ useBars = true })
    local B, L, T = ns.Bars, ns.Layout, ns.Theme
    for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
    local cd, buff, debuff = B:Get("cd"), B:Get("buff"), B:Get("debuff")
    local arrows = cd.arrows
    -- Which way the art faces, from how it's turned.
    local function Way(texture)
        local c = S[texture].last.SetTexCoord
        if c.n == 8 then return c[1] == 1 and c[2] == 0 and "left" or "right" end
        return c[3] == 0 and "up" or "down"
    end
    -- The arrows that can be seen on a bar, each by the way it points (the
    -- row's with the edge it sits on), or "none". Each black edge must go
    -- with its arrow.
    local function Seen(bar)
        local a = bar.arrows
        if not a:IsVisible() then return "none" end
        local list = {}
        for _, arrow in ipairs({ a.left, a.right, a.row }) do
            if S[arrow].shown ~= S[arrow.edge].shown or Way(arrow) ~= Way(arrow.edge) then list[#list + 1] = "(edge?)" end
            if S[arrow].shown then list[#list + 1] = Way(arrow) .. (arrow == a.row and ("@" .. S[arrow].points[1][1]) or "") end
        end
        return table.concat(list, " ")
    end

    -- Off to start with: unlocked, just the movers.
    B:SetUnlocked(true)
    Equal(tostring(ns.Get("growArrows")) .. " " .. tostring(S[cd.mover].shown) .. " " .. Seen(cd), "false true none",
        "grow arrows start off: unlocked, a bar has its mover and no arrows")
    -- Never in the way: on the bar, above its mover, taking no mouse.
    Equal(tostring(Last(arrows, "EnableMouse")) .. " " .. tostring(S[arrows].parent == cd) .. " "
        .. tostring(Last(arrows, "SetFrameLevel") > Last(cd.mover, "SetFrameLevel")), "false true true",
        "the arrows never take the mouse, and sit on the bar above its mover")

    -- Ticked: from the centre, out both ways, and new rows below.
    ns.Set("growArrows", true)
    B:ApplyArrows()
    Equal(Seen(cd), "left right down@BOTTOM", "ticked: growing from the centre, an arrow out each side, and one down for new rows")
    local function At(region)
        local p = S[region].points[1]
        return table.concat({ p[1], tostring(p[2] == cd), p[3], p[4], p[5], S[region].width .. "x" .. S[region].height }, " ")
    end
    Equal(At(arrows.left) .. " | " .. At(arrows.right) .. " | " .. At(arrows.row),
        "LEFT true LEFT -3 0 7x12 | RIGHT true RIGHT 3 0 7x12 | BOTTOM true BOTTOM 0 -3 12x7",
        "small, on the bar's edges, their tips just outside, inside the mover's margin")
    local edge = arrows.left.edge
    Equal(S[edge].width .. "x" .. S[edge].height .. " " .. table.concat(S[edge].tint, " ") .. " " .. tostring(S[edge].points[1][2] == arrows.left),
        "9x14 0 0 0 true", "each over a black copy a little bigger, so it reads over any icon")
    Equal(table.concat(S[arrows.left].tint, " ") .. " " .. S[arrows.left].texture,
        table.concat(T:Accent(), " ") .. " " .. ns.MEDIA .. "TourArrow.tga", "the tour's arrow, in the accent")
    ForeverEnhancedCooldownManagerDB.accent = "blue"
    T:Repaint()
    Equal(table.concat(S[arrows.row].tint, " "), table.concat(T.ACCENTS.blue.colour, " "), "a new accent repaints them")
    ForeverEnhancedCooldownManagerDB.accent = "orange"
    T:Repaint()

    -- Growing from an edge: one arrow, away from it. New rows above: the
    -- row's arrow up, at the top.
    B:SetOption("cd", "grow", "left")
    local left = Seen(cd)
    B:SetOption("cd", "grow", "right")
    local right = Seen(cd)
    B:SetOption("cd", "wrap", "up")
    Equal(left .. " | " .. right .. " | " .. Seen(cd) .. " " .. S[arrows.row].points[1][5],
        "left down@BOTTOM | right down@BOTTOM | right up@TOP 3",
        "growing left or right, the one arrow that way; new rows above, the row's arrow up at the top")
    B:SetOption("cd", "grow", "centre")
    B:SetOption("cd", "wrap", "down")

    -- Only while the bars are being arranged.
    B:SetUnlocked(false)
    Equal(tostring(S[arrows].shown) .. " " .. Seen(cd), "false none", "locked: gone")
    EditModeManagerFrame:Show()
    Equal(Seen(cd) .. " " .. tostring(S[cd.mover].shown), "left right down@BOTTOM false", "in Edit Mode on your bars, with no mover")
    EditModeManagerFrame:Hide()
    Equal(Seen(cd), "none", "and gone once it closes")
    B:SetUnlocked(true)
    ns.Set("growArrows", false)
    B:ApplyArrows()
    Equal(Seen(cd), "none", "unticked while unlocked: gone at once")
    ns.Set("growArrows", true)
    B:ApplyArrows()

    -- Packed Buffs and Debuffs are one row: only which way they grow. Fixed
    -- spots go in rows like icons.
    B:SetAura("buff", "Thorns", true)
    Equal(Seen(buff) .. " | " .. Seen(debuff), "left right | left right", "packed Buffs, and an empty Debuffs shown while unlocked: no new rows")
    B:SetOption("buff", "showMissing", true)
    Equal(Seen(buff), "left right down@BOTTOM", "fixed spots: new rows too")
    -- In a fight the Buffs bar keeps its shape, and its arrows, until it's over.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    B:SetOption("buff", "grow", "right")
    local during = Seen(buff)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(during .. " | " .. Seen(buff), "left right down@BOTTOM | right down@BOTTOM",
        "a fight holds the Buffs bar's arrows with its shape; they follow it after")
    B:SetOption("buff", "showMissing", false)
    B:SetOption("buff", "grow", "centre")

    -- A layout sets which way its bars grow; the arrows follow.
    L:Apply("sides")
    Equal(Seen(cd) .. " | " .. Seen(buff) .. " | " .. Seen(debuff) .. " | " .. Seen(B:Get("util")),
        "left right up@TOP | left | right | left right down@BOTTOM",
        "Sides: Cooldowns above growing up, Buffs growing left, Debuffs right, Utility below growing down")
    L:TurnOff()
    B:SetUnlocked(false)

    -- The Layout page's tick, level with All bars on its left.
    ns.Set("growArrows", false)
    B:ApplyArrows()
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("layout")
    local lp = w.pages.layout
    local tick = lp.growArrows
    local p, all = S[tick].points[1], S[lp.allBars].points[1]
    Equal(S[tick.text].text .. " " .. tostring(tick:GetChecked()) .. " " .. p[1] .. " " .. p[2] .. " " .. p[3],
        "Show grow arrows false BOTTOMLEFT 16 58", "a Show grow arrows tick on the Layout page, off, bottom left")
    Equal(tostring(p[3] + S[tick].height / 2 == all[3] + S[lp.allBars].height / 2) .. " "
        .. tostring(16 + 18 + #S[tick.text].text * 6 <= 638 - 16 - S[lp.allBars].width - 8) .. " "
        .. tostring(p[3] + S[tick].height <= S[lp.box].points[2][3] - 8), "true true true",
        "level with All bars and clear of it (six units a letter), under the drawing's box")
    Equal(tick.hint, "While your bars are unlocked, or in Edit Mode, an arrow on each shows which way it grows as icons come and go,"
        .. " and where a new row goes.", "its note says when they show and what they mean")
    tick:Click()
    lp.unlock:Click()
    Equal(tostring(ns.Get("growArrows")) .. " " .. tostring(tick:GetChecked()) .. " " .. Seen(cd), "true true left right up@TOP",
        "ticked and unlocked: the arrows on your bars")
    w:Hide()
    Equal(tostring(B:IsUnlocked()) .. " " .. Seen(cd), "false none", "closing the window locks the bars, and the arrows go")
    Equal(#printed, 0, "no errors")

    -- Kept over a reload; anything else reads as off.
    local saved = ForeverEnhancedCooldownManagerDB
    Environment(true)
    ns = Load(saved)
    Equal(ns.Get("growArrows"), true, "kept over a reload")
    saved.growArrows = "yes"
    Equal(ns.Get("growArrows"), false, "anything else reads as off")
end)()

-- The footer: who made the addon, and every control's note -------------------------------

;(function()
    Environment()
    Display()
    local ns = Load({ useBars = true, prdSkin = false })
    local B, L, T = ns.Bars, ns.Layout, ns.Theme
    for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
    L:Apply("pyramid")
    SlashCmdList.FECM("")
    local w = FECMFrame
    local note = w.note
    local function Text() return S[note].text end
    local CREDIT = "Made with |TInterface\\AddOns\\ForeverEnhancedCooldownManager\\Media\\Heart.tga:0:0:0:0:32:32:0:32:0:32:%d:%d:%d|t"
        .. " by |cff%sSquirt|r"
    local ORANGE = CREDIT:format(224, 120, 41, "e07829")
    local function Enter(control) S[control].scripts.OnEnter(control) end
    local function Leave(control) S[control].scripts.OnLeave(control) end
    -- The mouse over these, or (nil) off them.
    local function Over(on, ...)
        for _, region in ipairs({ ... }) do S[region].mouseOver = on end
    end
    -- A control's note as the mouse passes over it; areas are what it sits
    -- in, which the mouse is over too.
    local function NoteOf(control, ...)
        Over(true, control, ...)
        Enter(control)
        local text = Text()
        Over(nil, control, ...)
        Leave(control)
        return text
    end
    -- Every text the footer shows from here on, in order.
    local shown = {}
    rawset(note, "SetText", function(self, text)
        shown[#shown + 1] = text
        S[self].text = text
    end)
    local function Seen()
        local list = shown
        shown = {}
        return list
    end
    local function Rested(list)
        for _, text in ipairs(list) do
            if type(text) == "string" and text:find("^Made with") then return true end
        end
        return false
    end
    local function Point(region, i)
        local p = S[region].points[i or 1]
        return p[1] .. " " .. p[p.n - 1] .. " " .. p[p.n]
    end
    -- Whether a region sits somewhere inside root.
    local function Under(region, root)
        local parent = S[region] and S[region].parent
        while parent do
            if parent == root then return true end
            parent = S[parent] and S[parent].parent
        end
        return false
    end

    -- Made with a heart by Squirt, the heart and name in the accent.
    Equal(Text(), CREDIT:format(176, 125, 240, "b07df0"), "at rest the footer says who made the addon, the heart and Squirt in purple, the default accent")
    Equal(table.concat(S[note].colour, " "), table.concat(T.MUTED, " "), "the rest of the line in the footer's muted grey")
    Equal(Text():find("highest rank", 1, true), nil, "the rank line is no longer the footer's")
    w:Select("look")
    w.swatches[3]:Click()
    Equal(Text(), CREDIT:format(43, 179, 163, "2bb3a3"), "a new accent: the heart and name in teal at once")
    -- The repaint alone does it: the setting changed without a refresh.
    ForeverEnhancedCooldownManagerDB.accent = "purple"
    T:Repaint()
    Equal(Text(), CREDIT:format(176, 125, 240, "b07df0"), "repainted with the window, before any refresh: purple")
    Over(true, w.swatches[2])
    Enter(w.swatches[2])
    T:Repaint()
    Equal(Text(), "Blue for this window's headings, ticks, sliders and highlights.", "a repaint leaves a hovered control's note up")
    Over(nil, w.swatches[2])
    Leave(w.swatches[2])
    Equal(Text(), CREDIT:format(176, 125, 240, "b07df0"), "and the credit comes back in the accent")
    w.swatches[1]:Click()
    Equal(Text(), ORANGE, "back to orange")

    -- A note takes the credit's place while the mouse is over its control.
    Equal(NoteOf(w.news), "What changed in this version. /ccm new shows it too.", "hovering What's new, its note")
    Equal(Text(), ORANGE, "and the credit back as the mouse leaves")
    w:Say("Done that.")
    w:Refresh()
    local over = NoteOf(w.news)
    Equal(over .. " | " .. Text() .. " | " .. w.lastNote, "What changed in this version. /ccm new shows it too. | Done that. | Done that.",
        "over a message, a note, then the message back")
    w:Refresh()
    Equal(Text(), ORANGE, "the next refresh rests on the credit again")
    -- Straight from one control to the next, whichever the game tells first,
    -- the next one's note: only the control whose note is up can take it down.
    local look, layout = w.nav.look, w.nav.layout
    Over(true, look)
    Enter(look)
    Over(nil, look)
    Over(true, layout)
    Enter(layout)
    Leave(look)
    local next = Text()
    Over(nil, layout)
    Over(true, look)
    Enter(look)
    Leave(layout)
    Equal(next .. " | " .. Text(), "One-click layouts that stack your bars around your Personal Resource Display. | "
        .. "Restyle Blizzard's Cooldown Manager and your resource display: designs, borders, fonts, text and glows.",
        "entered before the last one is left, each keeps its note")
    Over(nil, look)
    Leave(look)
    Equal(Text(), ORANGE, "and off both, the credit")

    -- Clicking a control keeps its note up, as it now reads; a message from
    -- the click takes the footer instead, and stays as the mouse leaves.
    w:Select("cd")
    local bp = w.pages.bar
    Over(true, bp.clear)
    Enter(bp.clear)
    Equal(Text(), "Take every icon off Cooldowns. It asks for a second click.", "Clear says what it does")
    bp.clear:Click()
    Equal(Text(), "Click again to take every icon off Cooldowns.", "clicked once, its note stays up and says what the next click does")
    bp.clear:Click()
    Equal(Text(), "Cooldowns cleared.", "the message takes the footer from the control clicked")
    Over(nil, bp.clear)
    Leave(bp.clear)
    Equal(Text(), "Cooldowns cleared.", "and stays as the mouse leaves")
    for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
    w:Refresh()
    -- Dragged, a slider's note stays up, not the credit, with each step.
    Over(true, bp.size.track)
    Enter(bp.size.track)
    bp.size:Choose(40)
    Equal(Text(), "This bar's icon size. All bars on the Layout page sizes every bar together.", "a slider's note stays up as it's dragged")
    Over(nil, bp.size.track)
    Leave(bp.size.track)
    bp.size:Choose(36)
    -- A button its own click hides leaves the credit behind, not its note.
    ns.Set("useBars", false)
    B:Rebuild()
    w:Refresh()
    Over(true, bp.turnOn)
    Enter(bp.turnOn)
    Equal(Text(), "Turn your bars on.", "Turn on says what it does")
    KeepManager(function() bp.turnOn:Click() end)
    Equal(tostring(S[bp.turnOn].shown) .. " " .. Text(), "false " .. ORANGE, "clicked, it goes, and so does its note")
    Over(nil, bp.turnOn)
    Leave(bp.turnOn)
    -- Closed from a control (its X, or Escape), opened again: the credit.
    Enter(w.close)
    w.close:Click()
    ns.ShowWindow()
    Equal(Text(), ORANGE, "the window opened again rests on the credit, not the X's note")

    -- The rank line: on the bar pages, under the search, clear of the list.
    local ranks = bp.ranks
    Equal(S[ranks].text .. " | " .. tostring(S[ranks].shown) .. " | " .. table.concat(S[ranks].colour, " "),
        "Each spell shows once, at your highest rank. | true | " .. table.concat(T.MUTED, " "), "the rank line on the bar page, muted")
    Equal(Point(ranks) .. " | " .. Point(bp.search) .. " " .. S[bp.search].height .. " | " .. Point(bp.list),
        "TOPLEFT 10 -34 | TOPLEFT 8 -8 20 | TOPLEFT 8 -50", "under the search box, and the list under it")
    Equal(tostring(#S[ranks].text * 6 <= S[ranks].width) .. " " .. tostring(-34 - ranks:GetStringHeight() >= -50), "true true",
        "on one line (six units a letter), clear of the list")
    bp.showRanks:Click()
    Equal(S[ranks].text, "Each spell at your highest rank, with the lower ranks you know under it.", "Show all ranks: the line says so")
    bp.showRanks:Click()
    w:Select("buff")
    Equal(S[ranks].text, "Each spell shows once, and counts every rank.", "an aura bar counts every rank")
    w:Select("cd")

    -- The Layout page: each of a row's buttons says what it does.
    w:Select("layout")
    local lp = w.pages.layout
    local rows, display = lp.rows, lp.display
    local cd, util = rows.cd, rows.util
    local function RowNote(row, button) return NoteOf(button, row, row.buttons) end
    Equal(RowNote(cd, cd.fewer) .. " | " .. RowNote(cd, cd.wider), "One fewer icon across (6 now). | One more icon across (6 now).",
        "- and +, and how many across now")
    Equal(RowNote(cd, cd.up), "Cooldowns is already at the top.", "greyed, the top row's up arrow says why")
    Equal(tostring(cd.up.usable) .. " " .. tostring(Last(cd.up, "SetMotionScriptsWhileDisabled")), "false true",
        "greyed buttons still hear the mouse")
    -- Rows keep their width (a preset's shape), so each note says how many
    -- would then fit across each bar.
    Equal(RowNote(cd, cd.down), "Move Cooldowns down the stack, past the display, swapping places with Utility."
        .. " Rows keep their width, so Cooldowns would be 5 across and Utility 6.", "down, past the display")
    Equal(RowNote(util, util.up), "Move Utility up the stack, past the display, swapping places with Cooldowns."
        .. " Rows keep their width, so Utility would be 6 across and Cooldowns 5.", "up, past the display")
    Equal(RowNote(util, util.down), "Move Utility down the stack, swapping places with Buffs."
        .. " Rows keep their width, so Utility would be 4 across and Buffs 5.", "down, the same side")
    Equal(RowNote(rows.debuff, rows.debuff.down), "Debuffs is already at the bottom.", "the bottom row's down arrow says why")
    Equal(RowNote(util, util.out), "Take Utility out of your layout. It asks first, and its spells stay.", "x")
    Equal(NoteOf(display.up, display.buttons) .. " | " .. NoteOf(display.down, display.buttons),
        "Move your resource display up the stack, past Cooldowns. | Move your resource display down the stack, past Utility.",
        "the display's arrows name the row they move it past")
    -- Greyed, lit on hover no more; usable, lit.
    local lit = Last(cd.up, "SetBackdropColor")
    Enter(cd.up)
    Equal(Last(cd.up, "SetBackdropColor") == lit, true, "a greyed button isn't lit on hover")
    Leave(cd.up)
    Over(true, cd, cd.buttons, cd.wider)
    Enter(cd.wider)
    Equal(Last(cd.wider, "SetBackdropColor"), T.HOVER[1], "a usable one is")
    cd.wider:Click()
    Equal(Text(), "One more icon across (7 now).", "clicked, + still says what it does, now at 7")
    -- A click's message takes the footer for that click only: the next
    -- click, the mouse still on +, has its note back.
    lockdown = true
    cd.wider:Click()
    local said = Text()
    lockdown = false
    cd.wider:Click()
    Equal(said .. " | " .. Text(), "Finish combat first. | One more icon across (8 now).",
        "in combat the message, then after it the next click without moving: + says what it does again")
    Over(nil, cd, cd.buttons, cd.wider)
    Leave(cd.wider)
    Equal(tostring(S[cd.buttons].shown) .. " " .. Text(), "true " .. ORANGE,
        "off the row the credit comes back (clicked, its buttons stay up)")
    L:SetAcross("cd", 1)
    lp:Refresh()
    Equal(RowNote(cd, cd.fewer) .. " " .. tostring(cd.fewer.usable), "Cooldowns is down to 1 across, the fewest. false", "at 1, - says so")
    L:SetAcross("cd", 20)
    lp:Refresh()
    Equal(RowNote(cd, cd.wider), "Cooldowns is at the most across, 20.", "at 20, + says so")
    -- Beside the display.
    L:Apply("sides")
    lp:Refresh()
    Equal(RowNote(cd, cd.down), "Move Cooldowns down, to the left of the display, swapping places with Buffs."
        .. " Rows keep their width, so Cooldowns would be 4 across and Buffs 8.", "down beside the display")
    Equal(RowNote(rows.buff, rows.buff.up), "Move Buffs up, above the display, swapping places with Cooldowns."
        .. " Rows keep their width, so Buffs would be 8 across and Cooldowns 4.", "up above it")
    Equal(RowNote(rows.buff, rows.buff.down), "Move Buffs down, to the right of the display, swapping places with Debuffs.",
        "across it (both 4 across, so nothing to say about widths)")
    Equal(RowNote(rows.debuff, rows.debuff.down), "Move Debuffs down, below the display, swapping places with Utility."
        .. " Rows keep their width, so Debuffs would be 6 across and Utility 4.", "down below it")
    -- Clicked, the footer says what changed, widths and all.
    rows.debuff.down:Click()
    Equal(Text() .. " " .. ns.BarData("debuff").perRow .. " " .. ns.BarData("util").perRow,
        "Debuffs and Utility swapped rows. Rows keep their width, so Debuffs is now 6 across and Utility 4. 6 4",
        "swapped: the footer says each bar's new width")
    Leave(rows.debuff.down)
    w:Refresh() -- the next refresh puts the footer back to resting on the credit
    -- The display skips rows taken out, and says when it can't move.
    L:Apply("pyramid")
    L:TakeOut("cd")
    lp:Refresh()
    Equal(NoteOf(display.up, display.buttons), "Your resource display is already at the top.", "nothing above it in the layout")
    L:PutBack("cd")
    L:Apply("funnel")
    lp:Refresh()
    Equal(NoteOf(display.down, display.buttons), "Your resource display is already at the bottom.", "nothing below it")
    L:Apply("pyramid")
    lp:Refresh()

    -- The game moves the mouse off one control and onto the next in one
    -- frame: it leaves the first and enters the next, in either order, and
    -- only then draws. So what's seen is the footer after both; a resting
    -- line set in between is never drawn. Entered first, it isn't even set.
    local function Move(from, to, enterFirst)
        Seen()
        if enterFirst then Enter(to); Leave(from) else Leave(from); Enter(to) end
        return Text(), Rested(Seen())
    end
    -- From a row onto each of its buttons and back, the footer never drops
    -- to the credit: the row's note, the button's, the row's again.
    local function Path(row, button, enterFirst)
        Over(true, row)
        Enter(row)
        Over(true, row.buttons, button)
        local on, restedOn = Move(row, button, enterFirst)
        local buttons = S[row.buttons].shown
        Over(nil, row.buttons, button)
        local back, restedBack = Move(button, row, enterFirst)
        Over(nil, row)
        Leave(row)
        return on, back, enterFirst and (restedOn or restedBack), buttons
    end
    local HINT = "- and + change how many fit across; the arrows swap rows. Drag an icon onto another to swap them, to another row, or off to remove it."
    local flashes = {}
    for _, key in ipairs({ "cd", "util" }) do
        local row = rows[key]
        for _, part in ipairs({ "fewer", "wider", "up", "down", "out" }) do
            local button = row[part]
            local want = type(button.hint) == "function" and button.hint(button) or button.hint
            for _, enterFirst in ipairs({ false, true }) do
                local on, back, rested, buttons = Path(row, button, enterFirst)
                if rested or not buttons or back ~= HINT or on ~= want or not want:find("%a") then
                    flashes[#flashes + 1] = key .. "." .. part .. (enterFirst and " (enter first)" or "") .. ": " .. tostring(on) .. " "
                end
            end
        end
    end
    Equal(table.concat(flashes), "", "row to each button and back: the button's note, then the row's, and the credit never seen")
    Equal(Text(), ORANGE, "off the row altogether, the credit")
    -- A row's icons too.
    local tile = cd.tiles[1]
    Over(true, cd)
    Enter(cd)
    Over(true, tile)
    local onTile = Move(cd, tile)
    Over(nil, tile)
    local tileBack = Move(tile, cd)
    Equal(onTile .. " | " .. tileBack, "Moonfire. Click to change its size. Drag it onto another icon to swap them, to another row, or off"
        .. " to remove it. | " .. HINT, "row to an icon and back: the icon's note, then the row's")
    Over(nil, cd)
    Leave(cd)

    -- Clicked, a row's x asks first, and the "Are you sure?" dialog's shade
    -- takes the mouse: the game leaves the x, though it and its row are still
    -- under the mouse, covered. The footer rests, not on the covered row's
    -- note, and stays so after Cancel with the mouse on nothing with a note.
    local confirm = w.confirm
    Over(true, cd, cd.buttons, cd.out)
    Enter(cd)
    Move(cd, cd.out)
    cd.out:Click()
    Leave(cd.out)
    local covered = Text()
    confirm.no:Click()
    Equal(tostring(S[confirm.shade].shown) .. " | " .. covered .. " | " .. Text(), "false | " .. ORANGE .. " | " .. ORANGE,
        "the x's dialog up, then Cancel: the credit, never the covered row's note")
    Over(nil, cd, cd.buttons, cd.out)
    Leave(cd)
    Equal(Text(), ORANGE, "and the row, left after, changes nothing")

    -- While a found debuff waits for its spot, a row's and an icon's notes
    -- say what a click does with it.
    B:SetAura("debuff", "Moonfire", true)
    S[lp.search].scripts.OnEditFocusGained(lp.search)
    lp.search:SetText("fae")
    S[lp.search].scripts.OnTextChanged(lp.search, true)
    lp.found[1]:Click()
    local debuffs = rows.debuff
    Equal(table.concat({ NoteOf(debuffs.tiles[1], debuffs), NoteOf(debuffs.tiles[2], debuffs), NoteOf(debuffs) }, " | "),
        "Click to put Faerie Fire here, before Moonfire. | Click to put Faerie Fire here. | "
        .. "Click to put Faerie Fire at the end, or click an icon to put it in that spot.",
        "placing: the Debuffs row's icons take its spot, anywhere else there the end")
    Equal(NoteOf(cd.tiles[1], cd) .. " | " .. NoteOf(cd), "Debuffs go in the Debuffs row. | Debuffs go in the Debuffs row.",
        "and another row's icons and the row itself say it can't go there")
    lp.cancel:Click()
    Equal(NoteOf(cd.tiles[1], cd) .. " | " .. NoteOf(cd), "Moonfire. Click to change its size. Drag it onto another icon to swap them,"
        .. " to another row, or off to remove it. | " .. HINT, "cancelled, their usual notes")
    B:SetAura("debuff", "Moonfire", false)
    lp:Refresh()
    -- The display's arrows sit 8 to its right: the strip under them spans
    -- the gap, so crossing it keeps them up and a note in the footer.
    Equal(Point(display.buttons) .. " " .. S[display.buttons].width .. " | " .. Point(display.up) .. " | " .. Point(display.down),
        "LEFT 0 0 48 | LEFT 8 0 | LEFT 30 0", "the arrows where they were, the strip reaching back to the display")
    Equal(tostring(Last(display.buttons, "EnableMouse")) .. " " .. tostring(Last(cd.buttons, "EnableMouse")), "true nil",
        "that strip takes the mouse; a row's, inside the row, doesn't need to")
    -- Its mouse area reaches past the thin bar (up to 6 above and below, short
    -- of any row, and across the box with nothing beside it), and the hover
    -- check uses that same reach.
    local reach = display.reach
    Equal(table.concat({ Last(display, "SetHitRectInsets", 1), Last(display, "SetHitRectInsets", 2),
        Last(display, "SetHitRectInsets", 3), Last(display, "SetHitRectInsets", 4) }, " ") .. " | "
        .. tostring(reach[1] >= 0 and reach[1] <= 6 and reach[2] <= 0 and reach[2] >= -6 and reach[4] > 0),
        table.concat({ reach[3], -reach[4], -reach[1], reach[2] }, " ") .. " | true",
        "the display's mouse area and its hover reach agree, within 6 above and below")
    local DISPLAY ="Your Personal Resource Display. The arrows move it up or down the stack. Move it on screen in Edit Mode."
    Over(true, display)
    Enter(display)
    Over(nil, display)
    Over(true, display.buttons)
    local gap = Move(display, display.buttons)
    local kept = S[display.buttons].shown
    Over(true, display.up)
    local onArrow = Move(display.buttons, display.up)
    Over(nil, display.up)
    local gapBack = Move(display.up, display.buttons)
    Over(nil, display.buttons)
    Over(true, display)
    local displayBack = Move(display.buttons, display)
    Equal(table.concat({ gap, tostring(kept), onArrow, gapBack, displayBack }, " | "),
        table.concat({ DISPLAY, "true", "Move your resource display up the stack, past Cooldowns.", DISPLAY, DISPLAY }, " | "),
        "display to its arrow and back: its arrows stay up across the gap, and a note all the way")
    Over(nil, display)
    Leave(display)

    -- A bar page's icons: the tray, an icon, its x, and back.
    w:Select("cd")
    local icon = bp.icons[1]
    local TRAY = "Drop a spell or item here from your spellbook, bags or action bars. Drag an icon onto another to swap them."
    Over(true, bp.tray)
    Enter(bp.tray)
    local onTray = Text()
    Over(true, icon)
    local onIcon = Move(bp.tray, icon)
    Over(true, icon.remove)
    local onRemove = Move(icon, icon.remove)
    Over(nil, icon.remove)
    local iconBack = Move(icon.remove, icon)
    Over(nil, icon)
    local trayBack = Move(icon, bp.tray)
    Equal(table.concat({ onTray, onIcon, onRemove, iconBack, trayBack }, " | "), table.concat({ TRAY,
        "Moonfire. Click: its own settings. Drag it onto another icon to swap them, or off the bar to take it off.",
        "Take Moonfire off Cooldowns.",
        "Moonfire. Click: its own settings. Drag it onto another icon to swap them, or off the bar to take it off.", TRAY }, " | "),
        "tray, icon, its x, the icon, the tray: each its own note")
    -- Off the x past the icon's edge, straight onto the tray: the tray's note.
    Over(true, icon, icon.remove)
    Enter(icon.remove)
    Over(nil, icon, icon.remove)
    Equal(Move(icon.remove, bp.tray), TRAY, "off an icon's x onto the tray: the tray's note")
    Over(nil, bp.tray)
    Leave(bp.tray)
    Equal(Text(), ORANGE, "off the tray, the credit")
    -- The profile menu over the tray: off an icon or the tray onto the menu,
    -- the game leaves them, though they're still under the mouse, covered.
    -- The footer rests, not on the tray's note under the menu.
    w.profileButton:Click()
    Over(true, bp.tray, icon)
    Enter(icon)
    Leave(icon)
    local offIcon = Text()
    Over(nil, icon)
    Enter(bp.tray)
    Over(true, icon) -- an icon under the menu, where the mouse now is
    Leave(bp.tray)
    Equal(offIcon .. " | " .. Text(), ORANGE .. " | " .. ORANGE, "onto the profile menu off an icon, or off the tray over an icon: the credit")
    Over(nil, bp.tray, icon)
    w.profileButton:Click()

    -- The spell list's ticks say what ticking does.
    local function ListRow(name)
        for _, f in ipairs(frames) do
            if f.spell == name and S[f].shown then return f end
        end
    end
    Equal(NoteOf(ListRow("Moonfire").check), "Take Moonfire off Cooldowns.", "a ticked spell: untick to take it off")
    -- The tick's click area is its whole row: the spell's icon, name and
    -- rank say what ticking does too, and click it.
    local listRow = ListRow("Moonfire")
    local check, inset = listRow.check, function(i) return Last(listRow.check, "SetHitRectInsets", i) or 0 end
    local left = S[check].points[1][2]
    Equal(left + inset(1) == 0 and left + S[check].width - inset(2) == S[listRow].width
        and S[check].height - inset(3) - inset(4) == S[listRow].height and inset(3) == inset(4), true,
        "a spell's tick reaches across its whole row, and all the way down")
    -- A slider's note is on all of it, its label and value too.
    Equal(NoteOf(bp.spacing) .. " | " .. tostring(Last(bp.spacing, "EnableMouse")), "The room between this bar's icons. | true",
        "hovering a slider's label or value, its note")
    Equal(NoteOf(ListRow("Thorns").check), "Put Thorns on Cooldowns.", "an unticked one: tick to put it on")
    B:Assign("Thorns", "util")
    w:Refresh()
    Equal(NoteOf(ListRow("Thorns").check), "Move Thorns here from Utility.", "one on the other bar: ticking moves it")
    B:Assign("Thorns", nil)

    -- The profile menu: a row, its x, and back.
    w.profileButton:Click()
    local profileRow
    for _, f in ipairs(objects) do
        if rawget(f, "profile") and rawget(f, "remove") and Under(f, w) and f:IsVisible() then profileRow = f end
    end
    Over(true, profileRow)
    Enter(profileRow)
    local onRow = Text()
    Over(true, profileRow.remove)
    local onX = Move(profileRow, profileRow.remove)
    Over(nil, profileRow.remove)
    local rowBack = Move(profileRow.remove, profileRow)
    Equal(onRow .. " | " .. onX .. " | " .. rowBack, "The profile you're on. | Delete " .. profileRow.profile .. ". It asks first. | The profile you're on.",
        "a profile, its x, and back")
    -- Its x asks first: under the dialog's shade the footer rests, not on
    -- the covered profile's note, and stays so after Cancel.
    Over(true, profileRow.remove)
    Move(profileRow, profileRow.remove)
    profileRow.remove:Click()
    Leave(profileRow.remove)
    local asked = Text()
    w.confirm.no:Click()
    Equal(asked .. " | " .. Text(), ORANGE .. " | " .. ORANGE, "a profile's x, then Cancel: the credit, never the covered profile's note")
    Over(nil, profileRow, profileRow.remove)
    Leave(profileRow)

    -- The Look page's Turn on under an empty list says what it does too.
    w:Select("look")
    ns.loaded.skin = false
    w:Refresh()
    Equal(NoteOf(w.eachFix), "Reload your interface so the look takes effect.", "the list's Reload says what it does")
    ns.Set("skin", false)
    w:Refresh()
    Equal(NoteOf(w.eachFix), "Tick Apply this look to the Cooldown Manager above, then reload.", "and its Turn on")
    ns.Set("skin", true)
    ns.loaded.skin = true
    w:Refresh()

    -- Every button, text box, slider and anything else that takes the mouse
    -- in the window has a note (the "Are you sure?" dialog and the tour's box
    -- say everything themselves; the window, the profile menu and the
    -- dialog's shade are only the ground under the rest, as is the ?'s
    -- first-time note under its x; the ? has a tooltip of its own instead,
    -- Tools/TestHelp.lua), and on every page each one showing shows its note
    -- on hover and gives the footer back after.
    S[lp.search].scripts.OnEditFocusGained(lp.search) -- its results, made as they show
    S[lp.search].scripts.OnEditFocusLost(lp.search)
    local ground = { [w.profilePanel] = true, [w.confirm.shade] = true, [w.help] = true, [w.helpNudge] = true }
    if _G.FECMTour then ground[FECMTour] = true end
    local function Control(region)
        local s = S[region]
        if not s or ground[region] then return false end
        return s.kind == "Button" or s.kind == "EditBox" or rawget(region, "track") ~= nil
            or (s.parent and rawget(s.parent, "track") == region) or Last(region, "EnableMouse") == true
    end
    local controls, missing = {}, {}
    for _, region in ipairs(objects) do
        if Under(region, w) and Control(region) and not Under(region, w.confirm.shade)
            and not (_G.FECMTour and Under(region, FECMTour)) then
            controls[#controls + 1] = region
            if rawget(region, "hint") == nil then
                missing[#missing + 1] = S[region].kind .. ":" .. tostring(S[region].text or (region.label and S[region.label].text)) .. " "
            end
        end
    end
    Equal(table.concat(missing), "", "every button, text box, slider, list thumb and anything else taking the mouse in the window has a note")
    Equal(#controls > 150, true, "all of them checked (" .. #controls .. ")")
    local quiet, tried = {}, {}
    for _, key in ipairs({ "cd", "util", "buff", "debuff", "look", "layout", "cast", "general" }) do
        w:Select(key)
        w.profileButton:Click() -- the profile menu over each page, as it can be
        for _, control in ipairs(controls) do
            local areas, parent = {}, S[control].parent
            while parent and parent ~= w do
                areas[#areas + 1] = parent
                parent = S[parent].parent
            end
            Over(true, table.unpack(areas))
            Over(true, control)
            Enter(control)
            if control:IsVisible() then
                tried[control] = true
                local text = Text()
                if type(text) ~= "string" or text == "" or text:find("^Made with") then
                    quiet[#quiet + 1] = key .. ":" .. S[control].kind .. ":" .. tostring(text) .. " "
                end
            end
            Over(nil, control)
            Over(nil, table.unpack(areas))
            Leave(control)
            if Text() ~= ORANGE then quiet[#quiet + 1] = key .. " left on: " .. tostring(Text()) .. " " end
        end
        w.profileButton:Click()
    end
    local count = 0
    for _ in pairs(tried) do count = count + 1 end
    Equal(table.concat(quiet), "", "on every page, each control showing has its note on hover and gives the footer back")
    Equal(count > 120, true, "most of them showing on one page or another (" .. count .. ")")
    Equal(#printed, 0, "no errors")
end)()

-- Held over a bar from the spellbook or your bags -----------------------------------------
-- A spell or item on the game cursor, over a bar's drop target (a Layout row
-- or its icons, a bar page's tray or icons, a bar on screen while unlocked):
-- the footer says what dropping it there does, worked out without changing
-- anything, in the drop's own words. A drop turned away keeps saying why
-- while it's still held, wherever the mouse goes (a passive, Dodge, dragged
-- onto the Cooldowns row: the row's own note took the footer straight
-- back). Putting it away, picking up something else or closing the window
-- gives the footer back.
;(function()
    Environment()
    Display()
    local cursor, clears = nil, 0
    _G.GetCursorInfo = function() if cursor then return cursor[1], cursor[2], cursor[3], cursor[4] end end
    _G.ClearCursor = function() cursor, clears = nil, clears + 1 end
    bagItems = { { itemID = 118, hyperlink = "|cffffffff|Hitem:118|h[Minor Healing Potion]|h|r", iconFileID = 888 } }
    itemCount[118] = 1
    local ns = Load({ useBars = true, notesSeen = "dev", prdSkin = false })
    local names = { [81] = "Dodge", [5176] = "Wrath", [8921] = "Moonfire", [467] = "Thorns", [16870] = "Clearcasting",
        [1243] = "Power Word: Fortitude" }
    _G.C_Spell.GetSpellName = function(id) return names[id] end
    local B = ns.Bars
    B:Assign("Moonfire", "cd")
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("layout")
    local lp = w.pages.layout
    local rows = lp.rows
    local function Footer() return S[w.note].text end
    local function Enter(control) S[control].scripts.OnEnter(control) end
    local function Leave(control) S[control].scripts.OnLeave(control) end
    local function Own(control)
        local hint = rawget(control, "hint")
        if type(hint) == "function" then hint = hint(control) end
        return hint
    end
    -- Every bar's list and what's remembered, to show nothing changed.
    local function State()
        local parts = {}
        for _, key in ipairs(ns.BAR_KEYS) do parts[#parts + 1] = key .. "=" .. table.concat(ns.BarData(key).spells, ",") end
        local custom = {}
        for name, ids in pairs(ns.CustomSpells()) do custom[#custom + 1] = name .. ":" .. table.concat(ids, ",") end
        table.sort(custom)
        return table.concat(parts, " ") .. " | " .. table.concat(custom, " ")
    end
    -- Held over a control: what the footer says. Nothing changes, and it
    -- stays on the cursor.
    local function Over(control, held)
        cursor = held
        local before, cleared = State(), clears
        S[control].mouseOver = true
        Enter(control)
        local text = Footer()
        S[control].mouseOver = nil
        Leave(control)
        Equal(State() .. " " .. clears .. " " .. tostring(cursor == held), before .. " " .. cleared .. " true",
            "held over it, nothing changes and it stays on the cursor (" .. tostring(text) .. ")")
        return text
    end
    local DODGE, WRATH, MOONFIRE, THORNS = { "spell", 1, "spell", 81 }, { "spell", 2, "spell", 5176 },
        { "spell", 3, "spell", 8921 }, { "spell", 4, "spell", 467 }
    local PASSIVE = "Dodge is passive, so there's nothing to track."
    local HINT = Own(rows.cd)

    -- The Layout page's rows and their icons.
    Equal(rows.cd:IsVisible() and rows.cd.tiles[1]:IsVisible() and rows.util:IsVisible() and rows.buff:IsVisible(), true,
        "the Layout page's rows showing")
    Equal(Over(rows.cd, DODGE), PASSIVE, "a passive held over the Cooldowns row: the footer says why it can't go there")
    Equal(Over(rows.cd.tiles[1], DODGE), PASSIVE, "over an icon in the row too")
    Equal(Over(rows.buff, { "item", 118 }), "Items can't go on the Buffs bar.", "an item held over the Buffs row")
    Equal(Over(rows.util, WRATH), "Drop to add Wrath to Utility.", "a spell held over the Utility row: what dropping does")
    Equal(Over(rows.cd.tiles[1], WRATH), "Drop to add Wrath to Cooldowns.", "over a Cooldowns icon: added to that bar")
    Equal(Over(rows.cd, MOONFIRE), "Moonfire is already on Cooldowns.", "one already on that bar")
    Equal(Over(rows.util, MOONFIRE), "Drop to move Moonfire from Cooldowns to Utility.", "one on the other cooldown bar moves")
    Equal(Over(rows.buff, THORNS), "Drop to add Thorns to Buffs.", "a buff over the Buffs row")
    Equal(Over(rows.cd, { "item", 118 }), "Drop to add Healing Potions to Cooldowns.", "a potion from your bags")
    Equal(Over(rows.cd, { "macro", 4 }), "Only spells and items can go on a bar.", "anything else")
    Equal(Over(rows.cd, { "spell", 1, "spell", SECRETS.number }) .. " " .. Over(rows.cd, { SECRETS.string, 118 }),
        "Only spells and items can go on a bar. Only spells and items can go on a bar.", "what the game won't say")
    Equal(Over(rows.cd, nil) .. " | " .. Over(rows.cd.tiles[1], nil), HINT .. " | " .. Own(rows.cd.tiles[1]),
        "with nothing held, the row's and the icon's own notes")
    -- Full: the Utility bar's list, then the Buffs bar's slots for your own icons.
    local util = ns.BarData("util").spells
    for i = 1, ns.BAR_MAX_SPELLS do util[i] = "Filler " .. i end
    B:Changed()
    w:Refresh()
    Equal(Over(rows.util, WRATH), "Utility is full.", "a full bar says so")
    cursor = WRATH
    S[rows.util].scripts.OnReceiveDrag(rows.util)
    Equal(Footer() .. " " .. tostring(cursor == WRATH), "Utility is full. true", "and so does the drop, leaving it on the cursor")
    for i = #util, 1, -1 do util[i] = nil end
    local buff, custom = ns.BarData("buff").spells, ns.CustomSpells()
    for i = 1, ns.BUFF_SLOTS do
        buff[i] = "Filler " .. i
        custom["Filler " .. i] = { 900000 + i }
    end
    B:Changed()
    w:Refresh()
    Equal(B:SlotsUsed("buff") .. " " .. #buff, ns.BUFF_SLOTS .. " " .. ns.BUFF_SLOTS, "every Buffs slot taken, the list has room")
    Equal(Over(rows.buff, THORNS), "Buffs is full.", "a Buffs bar with every slot taken says so")
    cursor = THORNS
    S[rows.buff].scripts.OnReceiveDrag(rows.buff)
    Equal(Footer() .. " " .. tostring(cursor == THORNS) .. " " .. #buff, "Buffs is full. true " .. ns.BUFF_SLOTS, "and so does the drop")
    for i = #buff, 1, -1 do buff[i] = nil end
    B:Changed()
    w:Refresh()
    cursor = nil

    -- Dropped and turned away, it stays on the cursor, and so does why, as
    -- the mouse moves between the row, its icons and its buttons, and
    -- anywhere else in the window; a click there tries again.
    cursor = DODGE
    S[rows.cd].mouseOver = true
    Enter(rows.cd)
    S[rows.cd].scripts.OnReceiveDrag(rows.cd)
    Equal(Footer() .. " " .. tostring(cursor == DODGE) .. " " .. clears, PASSIVE .. " true 0",
        "dropped on the Cooldowns row: turned away, saying why, still on the cursor")
    local trail = {}
    for _, control in ipairs({ rows.cd.tiles[1], rows.cd, rows.cd.wider, rows.cd.up, rows.cd.out, rows.cd.tiles[1], lp.unlock }) do
        Enter(control)
        trail[#trail + 1] = Footer()
        Leave(control)
        trail[#trail + 1] = Footer()
    end
    local kept = true
    for _, text in ipairs(trail) do kept = kept and text == PASSIVE end
    Equal(kept, true, "why stays in the footer over its icons, the row, its buttons and elsewhere (" .. table.concat(trail, " / ") .. ")")
    Equal(rows.cd.wider:IsVisible(), true, "the row's buttons were up")
    rows.cd:Click()
    Equal(Footer() .. " " .. tostring(cursor == DODGE), PASSIVE .. " true", "clicked to drop it in: the same answer")
    Enter(rows.cd.tiles[1])
    Equal(Footer(), PASSIVE, "and over the icon after")
    Leave(rows.cd.tiles[1])
    -- Put away: the footer goes back at once, wherever the mouse is.
    Enter(rows.cd.wider)
    Equal(Footer(), PASSIVE, "held over the + button: why it was turned away")
    cursor = nil
    Fire("CURSOR_CHANGED", true, 0, 4, 0)
    Equal(Footer(), Own(rows.cd.wider), "put away: the + button's own note, at once")
    Leave(rows.cd.wider)
    Enter(rows.cd)
    Equal(Footer(), HINT, "and the row's over the row")
    -- Picked up again, nothing has been turned away yet: the button's note.
    Enter(rows.cd.wider)
    cursor = DODGE
    Fire("CURSOR_CHANGED", false, 4, 0, 0)
    Equal(Footer(), Own(rows.cd.wider), "Dodge picked up again: the + button keeps its own note")
    Leave(rows.cd.wider)
    -- Turned away, then something else picked up: that's held now.
    Enter(rows.cd)
    S[rows.cd].scripts.OnReceiveDrag(rows.cd)
    Equal(Footer(), PASSIVE, "turned away again")
    cursor = WRATH
    Fire("CURSOR_CHANGED", false, 4, 4, 0)
    Equal(Footer(), "Drop to add Wrath to Cooldowns.", "Wrath picked up instead, over the row: what dropping it does")
    Enter(rows.cd.wider)
    Equal(Footer(), Own(rows.cd.wider), "and the + button's own note: Dodge's answer is gone with it")
    Leave(rows.cd.wider)
    -- Closing the window lets go of why, though Dodge is still held.
    cursor = DODGE
    Enter(rows.cd)
    S[rows.cd].scripts.OnReceiveDrag(rows.cd)
    Leave(rows.cd)
    Equal(Footer(), PASSIVE, "turned away, off the row")
    w:Hide()
    w:Show()
    w:Select("layout")
    Enter(rows.cd.wider)
    Equal(Footer(), Own(rows.cd.wider), "the window closed and opened again: the + button's own note")
    Leave(rows.cd.wider)
    S[rows.cd].mouseOver = nil
    Leave(rows.cd)
    Equal(S[w.cursorWatch].events.CURSOR_CHANGED, true, "the footer hears the cursor change")
    -- Already on that bar: put away as before, saying so.
    cursor = MOONFIRE
    S[rows.cd].scripts.OnReceiveDrag(rows.cd)
    Equal(Footer() .. " " .. tostring(cursor) .. " " .. table.concat(ns.BarData("cd").spells, ","),
        "Moonfire is already on Cooldowns. nil Moonfire", "Moonfire dropped on Cooldowns again: already there, and let go of")
    Equal(select(2, B:Add("cd", "Moonfire")), "Moonfire is already on Cooldowns.", "typed too")
    -- Put away with the mouse never moving onto anything new (still on the
    -- row it was dropped on, or out over empty space): why goes with it,
    -- rather than staying on as the last message.
    cursor = DODGE
    S[rows.cd].mouseOver = true
    Enter(rows.cd)
    S[rows.cd].scripts.OnReceiveDrag(rows.cd)
    Equal(Footer(), PASSIVE, "Dodge dropped on the row and turned away")
    cursor = nil
    Fire("CURSOR_CHANGED", true, 0, 4, 0)
    Equal(Footer(), HINT, "put away, the mouse still on the row: the row's own note, not why")
    S[rows.cd].mouseOver = nil
    Leave(rows.cd)
    Equal(Footer():find("^Made with") ~= nil, true, "then off the row: the footer rests, why gone with it (" .. tostring(Footer()) .. ")")
    cursor = DODGE
    S[rows.cd].mouseOver = true
    Enter(rows.cd)
    rows.cd:Click()
    Equal(Footer(), PASSIVE, "clicked in: turned away again")
    S[rows.cd].mouseOver = nil
    Leave(rows.cd)
    Equal(Footer(), PASSIVE, "off the row onto empty space, still held: why")
    cursor = nil
    Fire("CURSOR_CHANGED", true, 0, 4, 0)
    Equal(Footer():find("^Made with") ~= nil and Footer() == w.lastNote, true,
        "put away there: the footer rests on the credit, why gone with it (" .. tostring(Footer()) .. ")")
    -- The game says the cursor changed as a drop lets go of it, before the
    -- drop says what it did: that's what the footer shows.
    local clear = _G.ClearCursor
    _G.ClearCursor = function()
        clear()
        Fire("CURSOR_CHANGED", true, 0, 4, 0)
    end
    cursor = WRATH
    S[rows.util].mouseOver = true
    Enter(rows.util)
    S[rows.util].scripts.OnReceiveDrag(rows.util)
    Equal(Footer() .. " " .. tostring(cursor), "Added Wrath to Utility. nil", "Wrath dropped on Utility: added, and said")
    S[rows.util].mouseOver = nil
    Leave(rows.util)
    Equal(Footer(), "Added Wrath to Utility.", "and still said off the row")
    _G.ClearCursor = clear
    B:Assign("Wrath", nil)
    w:Refresh()

    -- A bar's page: its tray and icons.
    w:Select("cd")
    local page = w.pages.bar
    Equal(Over(page.tray, DODGE), PASSIVE, "the Cooldowns page's tray")
    Equal(Over(page.tray, WRATH), "Drop to add Wrath to Cooldowns.", "a spell held over it")
    Equal(page.icons[1]:IsVisible(), true, "Moonfire's icon showing")
    Equal(Over(page.icons[1], WRATH), "Drop to add Wrath to Cooldowns.", "and over its icons")
    cursor = DODGE
    S[page.tray].scripts.OnReceiveDrag(page.tray)
    Enter(page.icons[1])
    Equal(Footer(), PASSIVE, "dropped on the tray and turned away, why stays over its icons")
    Leave(page.icons[1])
    Enter(page.icons[1].remove)
    Equal(Footer(), PASSIVE, "and over an icon's x")
    Leave(page.icons[1].remove)
    -- Clicked onto an icon, as onto the tray round it: dropped there.
    page.icons[1]:Click()
    Equal(Footer() .. " " .. tostring(cursor == DODGE) .. " " .. table.concat(ns.BarData("cd").spells, ","),
        PASSIVE .. " true Moonfire", "Dodge clicked onto an icon: turned away, still held")
    cursor = WRATH
    page.icons[1]:Click()
    Equal(Footer() .. " " .. tostring(cursor) .. " " .. table.concat(ns.BarData("cd").spells, ","),
        "Added Wrath to Cooldowns. nil Moonfire,Wrath", "Wrath clicked onto an icon: added, and let go of")
    B:Assign("Wrath", nil)
    w:Refresh()
    page.icons[1]:Click()
    Equal(table.concat(ns.BarData("cd").spells, ",") .. " " .. tostring(cursor), "Moonfire nil",
        "an icon clicked with nothing held: nothing changes")
    cursor = nil
    Fire("CURSOR_CHANGED", true, 0, 4, 0)
    w:Select("buff")
    Equal(Over(page.tray, { "item", 118 }), "Items can't go on the Buffs bar.", "the Buffs page: no items")
    Equal(Over(page.tray, nil), Own(page.tray), "nothing held: the tray's own note")
    -- A bar on screen while unlocked.
    w:Select("layout")
    lp.unlock:Click()
    local mover = B:Get("cd").mover
    Equal(mover:IsVisible(), true, "the Cooldowns bar unlocked")
    Equal(Over(mover, WRATH), "Drop to add Wrath to Cooldowns.", "a spell held over a bar on screen")
    Equal(Over(mover, DODGE), PASSIVE, "a passive")
    lp.unlock:Click()
    -- In a fight: the same answers, and nothing touched.
    lockdown = true
    local calls = containerCallsInCombat
    Equal(Over(rows.buff, THORNS) .. " " .. Over(rows.cd, DODGE), "Drop to add Thorns to Buffs. " .. PASSIVE, "in a fight too")
    Equal(containerCallsInCombat, calls, "nothing on the Buffs bar touched in the fight")
    lockdown = false
    cursor = nil

    -- An item already on that bar says so too, held and dropped.
    B:Assign("family:healing", "cd")
    Equal(Over(rows.cd, { "item", 118 }), "Healing Potions is already on Cooldowns.", "a potion already on that bar")
    cursor = { "item", 118 }
    S[rows.cd].scripts.OnReceiveDrag(rows.cd)
    Equal(Footer() .. " " .. tostring(cursor) .. " " .. table.concat(ns.BarData("cd").spells, ","),
        "Healing Potions is already on Cooldowns. nil Moonfire,family:healing", "dropped: already there, and let go of")
    -- A name kept without IDs (another character's), given one: for a
    -- priest it goes on with that ID, not "already there". A druid is told
    -- it can't show for him: once on, it would be hidden.
    local util = ns.BarData("util").spells
    util[1] = "Power Word: Fortitude"
    B:Changed()
    Equal(Over(rows.util, { "spell", 6, "spell", 1243 }), "Power Word: Fortitude can't show on the Utility bar for you.",
        "a druid given a priest's spell for the Utility bar: turned away, saying why")
    _G.UnitClass = function() return "Priest", "PRIEST" end
    Equal(Over(rows.util, { "spell", 6, "spell", 1243 }), "Drop to add Power Word: Fortitude to Utility.",
        "a name on the bar with nothing to show it by, given its ID: added")
    _G.UnitClass = function() return "Druid", "DRUID" end
    util[1] = nil
    B:Changed()

    -- What the footer says before a drop is what the drop does, for every bar
    -- and anything held: turned away with the same words, or put on (or
    -- already there) as said.
    local function Save()
        local saved = { custom = {} }
        for _, key in ipairs(ns.BAR_KEYS) do saved[key] = { table.unpack(ns.BarData(key).spells) } end
        for name, ids in pairs(ns.CustomSpells()) do saved.custom[name] = { table.unpack(ids) } end
        return saved
    end
    local function Restore(saved)
        for _, key in ipairs(ns.BAR_KEYS) do
            local spells = ns.BarData(key).spells
            for i = #spells, 1, -1 do spells[i] = nil end
            for i, name in ipairs(saved[key]) do spells[i] = name end
        end
        local now = ns.CustomSpells()
        for name in pairs(now) do now[name] = nil end
        for name, ids in pairs(saved.custom) do now[name] = { table.unpack(ids) } end
        B:Changed()
    end
    -- The drop's own words for what was said before it.
    local function Done(said)
        local name, bar = said:match("^Drop to add (.+) to (%a+)%.$")
        if not name then name, bar = said:match("^Drop to move (.+) from %a+ to (%a+)%.$") end
        return name and ("Added " .. name .. " to " .. bar .. ".") or said
    end
    local held = { DODGE, WRATH, MOONFIRE, THORNS, { "spell", 5, "spell", 16870 }, { "spell", 6, "spell", 1243 },
        { "spell", 7, "spell", 99999 }, { "item", 118 }, { "item", 117 }, { "item", 2516 }, { "item", 11111 },
        { "macro", 4 }, { "spell", 1, "spell", SECRETS.number }, { SECRETS.string, 118 } }
    local base = Save()
    local before = State()
    local differ, kinds = {}, {}
    for _, key in ipairs(ns.BAR_KEYS) do
        for _, thing in ipairs(held) do
            cursor = thing
            local can, said = B:CursorNote(key)
            local unchanged = State() == before and cursor == thing
            local ok, message = B:AddFromCursor(key)
            local expected = can and Done(said) or said
            local agree = can == ok and type(message) == "string" and message:sub(1, #expected) == expected
                and (ok or message == said) and unchanged and (ok == (cursor == nil))
            if not agree then
                differ[#differ + 1] = key .. " " .. tostring(thing[4] or thing[2]) .. ": " .. tostring(said) .. " / " .. tostring(message)
            end
            kinds[(can and (said:find("^Drop to") and "drop" or "already")) or "refused"] = true
            Restore(base)
        end
    end
    Equal(table.concat(differ, "; "), "", "on every bar, what's said before a drop is what the drop does")
    Equal(tostring(kinds.drop) .. " " .. tostring(kinds.already) .. " " .. tostring(kinds.refused), "true true true",
        "added, already there and turned away all tried")
    cursor = nil
    Equal(B:CursorNote("cd"), nil, "nothing held: nothing to say")
    Equal(#printed, 0, "no errors")
end)()

-- Buff and debuff times on the cooldown icons, as Blizzard's Cooldown Manager
-- shows them (a player: "not able to track Shadow Word: Pain duration like in
-- the baseline cooldown manager"), and debuffs on you on the Buffs bar ("not
-- able to track the Weakened Soul Debuff"). ---------------------------------------
;(function()
    Environment()
    ns = Load({ useBars = true })
    B = ns.Bars
    B:Assign("Moonfire", "cd")
    B:AddItem("cd", 5512)
    local cd = B:Get("cd")
    Equal(tostring(cd.auraContainers) .. " " .. tostring(ns.BarData("cd").showAuras), "nil false", "off at first: nothing made")
    B:SetOption("cd", "showAuras", true)
    local made = cd.auraContainers
    Equal(made and (S[made.p].unit .. " " .. S[made.t].unit), "player target", "ticked: one container for you, one for your target")
    local p1, t1 = S[made.p].slots.p1, S[made.t].slots.t1
    Equal(p1.filter .. " " .. t1.filter, "HELPFUL HARMFUL|PLAYER", "a buff on you, your debuff on your target")
    Equal(tostring(t1.enabled) .. " " .. tostring(t1.filters.includeSpellIDs[8921] and t1.filters.includeSpellIDs[8924])
        .. " " .. tostring(t1.filters.isFromPlayerOrPlayerPet), "true true true", "every rank of Moonfire, only yours")
    Equal(t1.supplied.SetIcon ~= nil and t1.supplied.SetDurationCooldown ~= nil and t1.supplied.SetApplicationCount ~= nil, true,
        "with its icon, time and stacks")
    Equal(Last(cd.auraAnchors[1], "SetAllPoints") == cd.icons[1], true, "laid over Moonfire's icon")
    local item = S[made.t].slots.t2
    Equal(item == nil or item.enabled == false, true, "an item puts no aura on anyone: no time over it")
    Equal(containerCallsInCombat, 0, "nothing set up in a fight")
    -- An icon moving in a fight takes its time with it, by name.
    B:SetOption("cd", "showAuras", false)
    Equal(tostring(S[made.p].slots.p1.enabled) .. " " .. tostring(S[made.t].slots.t1.enabled), "false false",
        "unticked: both switched off")
    lockdown = true
    B:SetOption("cd", "showAuras", true)
    Equal(tostring(containerCallsInCombat) .. " " .. tostring(cd.auraPending), "0 true", "ticked in a fight: waits for it to end")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(tostring(S[made.t].slots.t1.enabled) .. " " .. tostring(cd.auraPending), "true nil", "and switches on once it's over")
    -- First ticked in a fight on a bar with none made yet: made as it ends.
    B:Assign("Wrath", "util")
    local util = B:Get("util")
    lockdown = true
    B:SetOption("util", "showAuras", true)
    Equal(tostring(util.auraContainers) .. " " .. tostring(util.auraPending), "nil true", "nothing made in a fight")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(util.auraContainers ~= nil and S[util.auraContainers.t].slots.t1.enabled, true, "made once it's over")
    -- A new target: the debuff side looks again at once.
    local refreshes = S[made.t].refreshes or 0
    Fire("PLAYER_TARGET_CHANGED")
    Equal((S[made.t].refreshes or 0) - refreshes, 1, "a new target is looked at again")
    Equal(#printed, 0, "no errors from buff and debuff times")

    -- Debuffs you put on yourself on the Buffs bar: the game won't let an
    -- addon pick out a debuff on you by spell ID, only by who cast it, so it's
    -- one group for all of yours, after your buffs.
    B:SetAura("buff", "Thorns", true)
    local buff = B:Get("buff")
    local groups = S[buff.container].groups
    Equal(tostring(groups.self) .. " " .. tostring(ns.BarData("buff").selfDebuffs), "nil false", "off at first: no group")
    B:SetOption("buff", "selfDebuffs", true)
    local own = groups.self
    Equal(own and (own.filter .. " " .. tostring(own.enabled) .. " " .. tostring(own.filters.isFromPlayerOrPlayerPet)
        .. " " .. tostring(own.filters.includeSpellIDs)), "HARMFUL|PLAYER true true nil", "ticked: your debuffs on you, by who cast them, no spell IDs")
    Equal(own.layout.layoutIndex > groups.g1.layout.layoutIndex, true, "after your buffs")
    B:SetOption("buff", "grow", "left")
    Equal(groups.self.layout.layoutIndex < groups.g1.layout.layoutIndex, true, "growing left: before them, at the far end")
    B:SetOption("buff", "grow", "centre")
    B:SetOption("buff", "showMissing", true)
    Equal(groups.self.enabled, false, "fixed spots: off, they belong to entries")
    B:SetOption("buff", "showMissing", false)
    Equal(groups.self.enabled, true, "packed again: back on")
    -- With nothing else on the Buffs bar, it still shows for them.
    B:SetAura("buff", "Thorns", false)
    Equal(tostring(InSight(buff)) .. " " .. tostring(groups.self.enabled), "true true", "an empty Buffs bar still shows your debuffs")
    lockdown = true
    B:SetOption("buff", "selfDebuffs", false)
    Equal(tostring(containerCallsInCombat) .. " " .. tostring(groups.self.enabled), "0 true", "unticked in a fight: waits")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(groups.self.enabled, false, "and goes once it's over")
    -- Added by name or ID (a player added Weakened Soul and it never showed):
    -- turned away, pointing to the tick.
    local note = ns.Spells:SelfDebuffNote("Weakened Soul")
    Equal(note ~= nil and note:find("Show your debuffs on you", 1, true) ~= nil, true, "Weakened Soul points to the tick")
    Equal(ns.Spells:SelfDebuffNote(" weakened soul ") == note and ns.Spells:SelfDebuffNote("6788") == note
        and ns.Spells:SelfDebuffNote(6788) == note, true, "by any case, by ID, as a number")
    Equal(ns.Spells:SelfDebuffNote("Recently Bandaged") ~= nil and ns.Spells:SelfDebuffNote("25771") ~= nil, true,
        "Recently Bandaged and Forbearance too")
    Equal(ns.Spells:SelfDebuffNote("Power Word: Shield") == nil and ns.Spells:SelfDebuffNote("Thorns") == nil, true,
        "a buff is no debuff on you")
    for _, bar in ipairs({ "buff", "debuff", "cd" }) do
        local ok, said = B:Add(bar, "Weakened Soul")
        Equal(tostring(ok) .. " " .. tostring(said == note), "false true", "not added to " .. bar .. ": told where it shows")
    end
    Equal(B:CanAdd("buff", "6788"), false, "held over a bar: the same")
    Equal(ns.Spells:SelfDebuffMatch("weak") == note and ns.Spells:SelfDebuffMatch("we") == nil
        and ns.Spells:SelfDebuffMatch("moon") == nil, true, "typing: from three letters")
    -- Arcane Blast's stacks (a player's 400573): by that ID on any bar, by the
    -- spell's name only on the aura bars, as the spell goes on a cooldown bar.
    local stacks = ns.Spells:SelfDebuffNote("400573")
    Equal(stacks ~= nil and stacks:find("Buffs bar's list", 1, true) ~= nil and #stacks <= 94, true, "400573 points to the Buffs bar's entry, in one line")
    local blast = {}
    for _, bar in ipairs({ "buff", "debuff", "cd" }) do
        blast[#blast + 1] = tostring(ns.Spells:SelfDebuffNote("Arcane Blast", bar) == stacks) .. tostring(select(2, B:Add(bar, "400573")) == stacks)
    end
    Equal(table.concat(blast, " "), "truetrue truetrue falsetrue", "its name points there on the Buffs and Debuffs bars, not on Cooldowns")
    Equal(ns.Spells:SelfDebuffMatch("arcane", "debuff") == nil and ns.Spells:SelfDebuffMatch("arcane blast", "debuff") == stacks, true,
        "typing: once it's the whole name")
    Equal(#printed, 0, "no errors from debuffs on you")
end)()

-- Blizzard's aura containers never run the addon's code while they update
-- (thousands of errors, 2026-10-06; a look run in the middle of an update was
-- suspected). The only addon code a container runs is a look
-- (initializeFrame), on each icon it makes: here they're all made as their
-- slot or group is added, a group never shows more than were made then, and a
-- look called at any other time does nothing. ----------------------------------
;(function()
    local function Count(field)
        local total = 0
        for _, container in ipairs(containers) do total = total + S[container][field] end
        return total
    end
    -- The mock game makes icons mid-update like the game: a group shown more
    -- auras than its ten makes ten more then, running its look, here a
    -- guarded one of the addon's. Called outside an add, it does nothing.
    Environment()
    ns = Load({ useBars = true })
    local box = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    local looks = 0
    box:AddAuraGroup("x", "HELPFUL", { maxFrameCount = 12, initializeFrame = ns.BuffBar.Guard(function() looks = looks + 1 end) })
    local twelve = {}
    for i = 1, 12 do twelve[i] = { id = i } end
    S[box].Update(twelve)
    Equal(S[box].late .. " " .. tostring(S[box].addonCalls > 0) .. " " .. looks, "10 true 0",
        "a group past its ten makes more mid-update, and the addon's code runs then; a guarded look does nothing")

    -- Every aura feature on: the Buffs bar packed, with your debuffs on you,
    -- the Debuffs bar, and buff and debuff times on the Cooldowns bar.
    Environment()
    ns = Load({ useBars = true })
    B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetAura("buff", "Clearcasting", true)
    B:SetOption("buff", "selfDebuffs", true)
    B:SetAura("debuff", "Moonfire", true)
    B:Assign("Moonfire", "cd")
    B:SetOption("cd", "showAuras", true)
    local buff = B:Get("buff")
    local groups = S[buff.container].groups
    Equal(groups.g1.max .. " " .. groups.g2.max .. " " .. groups.self.max .. " " .. #groups.self.frames, "1 1 4 10",
        "each group shows at most what was made as it was added")
    local bare = 0
    for _, container in ipairs(containers) do
        for _, slot in pairs(S[container].slots) do if not slot.supplied.SetIcon then bare = bare + 1 end end
        for _, group in pairs(S[container].groups) do
            for _, button in ipairs(group.frames) do if not S[button].supplied.SetIcon then bare = bare + 1 end end
        end
    end
    Equal(Count("made") > 40 and bare, 0, "every icon made has its look, given as its slot or group was added")
    -- Lots of auras, changing each time, in and out of a fight and across
    -- target changes: your buffs, Moonfire on the target, and twenty debuffs
    -- of yours on you.
    local made = Count("made")
    local auras = { { id = 467 }, { id = 16870 }, { id = 8921, harmful = true, mine = true } }
    for i = 1, 20 do auras[#auras + 1] = { id = 90000 + i, harmful = true, mine = true } end
    for round = 1, 6 do
        if round == 3 then Fire("PLAYER_REGEN_DISABLED"); lockdown = true end
        if round == 5 then lockdown = false; Fire("PLAYER_REGEN_ENABLED") end
        target, hostile = round % 2 == 0, true
        Fire("PLAYER_TARGET_CHANGED")
        for _, container in ipairs(containers) do S[container].Update(auras) end
        table.remove(auras)
    end
    Equal(#groups.self.active .. " " .. #groups.g1.active .. " " .. #S[B:Get("debuff").container].groups.g1.active, "4 1 1",
        "the groups show what they match")
    Equal(Count("late") .. " " .. Count("addonCalls") .. " " .. (Count("made") - made), "0 0 0",
        "no icon made, and none of the addon's code run, while the containers update")
    -- Only yours: another player's Moonfire on your target, or a debuff
    -- another player put on you, lights nothing; yours (or your pet's) does.
    local moonfire = S[B:Get("debuff").container].groups.g1
    local others = { { id = 8921, harmful = true, other = true }, { id = 90001, harmful = true, other = true } }
    for _, container in ipairs(containers) do S[container].Update(others) end
    Equal(#moonfire.active .. " " .. #groups.self.active, "0 0", "another player's same debuff lights nothing")
    local yours = { { id = 8921, harmful = true, mine = true }, { id = 90001, harmful = true, mine = true } }
    for _, container in ipairs(containers) do S[container].Update(yours) end
    Equal(#moonfire.active .. " " .. #groups.self.active, "1 2", "yours (or your pet's) lights: Moonfire on Debuffs, both in your debuffs on you")

    -- A game making fewer icons up front: a group is held to the ones made.
    Environment()
    ns = Load({ useBars = true })
    B = ns.Bars
    buff = B:Get("buff")
    local container = buff.container
    S[container].batch = 2
    B:SetAura("buff", "Thorns", true)
    B:SetOption("buff", "selfDebuffs", true)
    local own = S[container].groups.self
    Equal(own.max .. " " .. #own.frames .. " " .. S[container].groups.g1.max .. " " .. #buff.groupParts, "2 2 1 4",
        "held to the two made, each with its look")
    local mine = {}
    for i = 1, 6 do mine[i] = { id = 90000 + i, harmful = true, mine = true } end
    S[container].Update(mine)
    Equal(S[container].late .. " " .. S[container].addonCalls .. " " .. #own.active, "0 0 2", "nothing made or run mid-update")
    -- Unheld, the game would make more mid-update and call the look then: it
    -- does nothing, so those icons go without it.
    local parts = #buff.groupParts
    container:SetAuraGroupMaxFrameCount("self", 4)
    S[container].Update(mine)
    Equal(S[container].late .. " " .. tostring(S[container].addonCalls > 0) .. " " .. (#buff.groupParts - parts) .. " "
        .. tostring(next(S[own.frames[#own.frames]].supplied)), "2 true 0 nil", "a look called mid-update does nothing")
    -- An add that fails still shuts the looks off after it.
    local ok = pcall(ns.BuffBar.Add, container, "AddAuraGroup", "self", "HARMFUL", { maxFrameCount = 1 })
    local ran = false
    ns.BuffBar.Guard(function() ran = true end)(UIParent)
    Equal(tostring(ok) .. " " .. tostring(ran), "false false", "a failed add leaves looks shut off")
    Equal(#printed, 0, "no errors from the aura containers")
end)()

-- Icons drawn like Blizzard's Cooldown Manager ----------------------------------------------------
-- (A player's idea: Blizzard's look, with Swap with my form.) Icon details'
-- Icons: Square as always, or Blizzard: your icons in the game's own art on
-- the addon's own frames. The whole art masked by Blizzard's mask, filling
-- the icon (size N is Blizzard's own size-N icon), in Blizzard's frame (as
-- far past the art as Blizzard's own at 50, 40 and 30), its swipe on every
-- sweep of the icon (the global cooldown's too), its shadow only while out
-- of range, the count 2 in from the corner as on Blizzard's, and no border
-- or shadow on your icons or bars (Blizzard's restyled icons keep theirs).
-- Names go under Blizzard's frame, with that much more room under each row
-- (and under the bar in a layout). Each size follows (a bar's, a spell's
-- own), new icons come drawn, and relayouts set nothing again. Square puts
-- every piece back exactly. The
-- previews follow: Icon details' tray, a spell's own panel, and the Layout
-- page's tiles where big enough (Live preview on); Presets' tray in
-- Tools/TestHelp.lua (this file loads no profile sharing).

;(function()
    local function Flush()
        for _ = 1, 5 do
            local list = timers
            timers = {}
            for _, timer in ipairs(list) do timer() end
            if #timers == 0 then return end
        end
    end
    local function Points(region)
        local out = {}
        for _, p in ipairs(S[region].points) do
            out[#out + 1] = p[1] .. " " .. tostring(p[4]) .. "," .. tostring(p[5])
        end
        return #out > 0 and table.concat(out, " ") or "all"
    end
    local function Ringed(decor) return tostring(decor.border ~= nil and S[decor.border[1]].shown == true) end
    local function Shaded(decor) return tostring(decor.shadow ~= nil and S[decor.shadow[1][1]].shown == true) end
    -- One icon as drawn: masks on its art, the art's coordinates and points,
    -- its frame (shown, and where), its range shadow, its sweep's art and
    -- colour, where its count sits, and its border.
    local function Drawn(icon)
        local kit, Style = icon.shape, ns.Style
        local swipe, colour = Last(icon.cooldown, "SetSwipeTexture"), S[icon.cooldown].last.SetSwipeColor
        local count = S[icon.count].points[1]
        return table.concat({ #(S[kit.art].masks or {}), tostring(Last(kit.art, "SetTexCoord")), Points(kit.art),
            kit.frame and S[kit.frame].shown and ("frame " .. Points(kit.frame)) or "no frame",
            tostring(kit.range ~= nil and S[kit.range].shown), swipe == Style.FLAT and "flat" or swipe == Style.BLIZZARD_SWIPE and "blizzard" or tostring(swipe),
            ("%g,%g,%g,%g"):format(colour[1], colour[2], colour[3], colour[4]), count[4] .. "," .. count[5], Ringed(icon.decor) }, " | ")
    end

    Environment()
    Display()
    _G.FECMFrame = nil
    ns = Load({ useBars = true, prdSkin = false, notesSeen = "dev", helpSeen = true, iconBorder = "icon", iconShadow = "bar" })
    local Bars, Style = ns.Bars, ns.Style
    Bars:Assign("Overpower", "cd")
    Bars:Assign("Moonfire", "cd")
    Flush()
    local bar = Bars:Get("cd")
    local first, moon = bar.icons[1], bar.icons[2]
    local SQUARE = "0 | 0.08 | all | no frame | false | flat | 0,0,0,0.7 | -1,1 | true"
    Equal(Drawn(first) .. " || " .. tostring(first.shape.mask) .. " " .. tostring(first.shape.frame) .. " " .. Shaded(bar.decor) .. " "
        .. ns.Get("iconStyle"), SQUARE .. " || nil nil true square", "Square to start with: as always, its border, the bar's shadow,"
        .. " and none of Blizzard's pieces made")
    Equal(table.concat({ Style:FrameOut(50) }, ",") .. " " .. table.concat({ Style:FrameOut(40) }, ",") .. " "
        .. table.concat({ Style:FrameOut(30) }, ",") .. " " .. table.concat({ Style:FrameOut(38) }, ","), "9,8 8,7 6,5 7,6",
        "Blizzard's frame as far past the art as its own icons' at 50, 40 and 30, and in step between")

    -- Blizzard, as Icon details sets it.
    ns.Set("iconStyle", "blizzard")
    Style:ApplyDetails()
    local BLIZZARD = "1 | 0 | TOPLEFT 0,0 BOTTOMRIGHT 0,0 | frame TOPLEFT -7,6 BOTTOMRIGHT 7,-6 | false | blizzard | 0,0,0,0.7 | -2,2 | false"
    local kit = first.shape
    Equal(Drawn(first) .. " || " .. Drawn(moon), BLIZZARD .. " || " .. BLIZZARD, "Blizzard: each icon's whole art masked, filling"
        .. " the icon at 36, in Blizzard's frame 7 and 6 past it, Blizzard's swipe in Icon details' colour, the count 2 in from the"
        .. " art's corner, no border")
    Equal(tostring(Last(kit.mask, "SetAtlas")) .. " " .. tostring(Last(kit.mask, "SetAllPoints") == kit.art) .. " " .. tostring(S[kit.mask].parent == first)
        .. " " .. tostring(S[kit.art].masks[1] == kit.mask) .. " | " .. tostring(Last(kit.frame, "SetAtlas")) .. " " .. tostring(S[kit.frame].parent == first)
        .. " | " .. tostring(Last(kit.range, "SetAtlas")) .. " " .. table.concat(S[kit.range].tint, ",") .. " "
        .. tostring(Last(kit.range, "SetAllPoints") == kit.art) .. " | " .. Shaded(bar.decor),
        "UI-HUD-CoolDownManager-Mask true true true | UI-HUD-CoolDownManager-IconOverlay true | UI-CooldownManager-OORshadow 1,1,1 true | false",
        "Blizzard's own mask, frame and range shadow, on the addon's own icon, over its art; no shadow round the bar either")
    Equal(tostring(S[kit.art].points[1][2] == first) .. " " .. tostring(S[kit.frame].points[1][2] == kit.art) .. " "
        .. tostring(Last(first.cooldown, "SetAllPoints") == kit.art), "true true true", "the art on the icon, the frame and the sweep on the art")
    Equal(ns.DebugReport():match("Look: [^\n]*"), "Look: icon border icon, shadow bar, ready glow proc, icons blizzard", "/ccm debug says which")

    -- Out of range: the red tint, and Blizzard's shadow over it while it lasts.
    target, range[8924] = true, false
    Bars:RefreshAll()
    local far = S[moon.texture].tint[1] .. " " .. tostring(S[moon.shape.range].shown) .. " " .. tostring(S[kit.range].shown)
    range[8924] = true
    Bars:RefreshAll()
    Equal(far .. " | " .. S[moon.texture].tint[1] .. " " .. tostring(S[moon.shape.range].shown), "0.64 true false | 1 false",
        "out of range: red under Blizzard's shadow, on that icon only; back in range, gone")
    range[8924], target = nil, false

    -- Relayouts set nothing again; a new size draws it again.
    S[kit.art].points = {}
    Bars:Rebuild()
    Equal(Points(kit.art), "all", "a relayout at the same size sets nothing again")
    -- Blizzard's own icons at 50 (Cooldowns) and 30 (Utility): art 50 in a
    -- 68x66 frame, art 30 in a 42x40 one. Yours at those sizes are the same.
    local function Frame(icon)
        local p, q = S[icon.shape.frame].points[1], S[icon.shape.frame].points[2]
        return ("%s %gx%g"):format(Points(icon.shape.art), S[icon].width + q[4] - p[4], S[icon].height + p[5] - q[5])
    end
    Bars:SetOption("cd", "size", 50)
    local fifty = Frame(first)
    Bars:SetOption("cd", "size", 30)
    Equal(fifty .. " | " .. Frame(first) .. " | " .. Points(kit.frame) .. " | " .. Points(first.count),
        "TOPLEFT 0,0 BOTTOMRIGHT 0,0 68x66 | TOPLEFT 0,0 BOTTOMRIGHT 0,0 42x40 | TOPLEFT -6,5 BOTTOMRIGHT 6,-5 | BOTTOMRIGHT -2,2",
        "at 50 and 30: the art the icon itself, in a frame as big as Blizzard's own 50 and 30 icons', the count 2 in from its corner")
    Bars:SetOption("cd", "size", 36)
    -- A spell's own size (settings per spell): its icon drawn at that size.
    Bars:SetOwnSize("cd", "Moonfire", 150)
    Equal(S[moon].width .. " " .. Points(moon.shape.frame) .. " | " .. Points(first.shape.frame), "54 TOPLEFT -10,9 BOTTOMRIGHT 10,-9 |"
        .. " TOPLEFT -7,6 BOTTOMRIGHT 7,-6", "a spell's own size: its icon drawn at that, the rest at the bar's")
    Bars:SetOwnSize("cd", "Moonfire", nil)
    -- Show the global cooldown: its sweep in Blizzard's swipe too. (The mock
    -- game's cooldown with the global one counted is the same answer.)
    local without = C_Spell.GetSpellCooldownDuration
    C_Spell.GetSpellCooldownDuration = function(id) return without(id, true) end
    Bars:SetOption("cd", "showGCD", true)
    Bars:RefreshAll()
    Equal(tostring(Last(moon.gcd, "SetSwipeTexture") == Style.BLIZZARD_SWIPE), "true", "the global cooldown's sweep in Blizzard's swipe")
    -- New icons come drawn; keys and counts step as before.
    Bars:Assign("Wrath", "cd")
    Equal(Drawn(bar.icons[3]), BLIZZARD, "a new icon comes drawn like Blizzard's")

    -- Names: under Blizzard's frame (8 under a 50 icon, then 3 more), each
    -- row that much further down; Square (from Icon details, no other
    -- change) lays the bar out again with them just under the icons.
    Bars:SetOption("cd", "size", 50)
    Bars:SetOption("cd", "perRow", 2)
    Bars:SetOption("cd", "showNames", true)
    local function Names()
        local at, row = S[first.label].points[1], S[bar.icons[3]].points[1]
        return at[1] .. " " .. tostring(at[2] == first) .. " " .. at[3] .. " " .. at[4] .. "," .. at[5] .. " " .. row[5] .. " " .. S[bar].height
    end
    local under = Names()
    ns.Set("iconStyle", "square")
    Style:ApplyDetails()
    local plain = Names()
    ns.Set("iconStyle", "blizzard")
    Style:ApplyDetails()
    Equal(under .. " | " .. plain .. " | " .. Names(), "TOP true BOTTOM 0,-11 -76 126 | TOP true BOTTOM 0,-3 -68 118 | TOP true BOTTOM"
        .. " 0,-11 -76 126", "names under Blizzard's frame, the second row 8 further down; square, just under the icons again")
    -- With a spell's own size, the row's biggest icon sets the room.
    Bars:SetOption("cd", "size", 36)
    Bars:SetOwnSize("cd", "Moonfire", 150)
    Equal(S[bar.icons[3]].points[1][5], -(54 + 4 + 14 + 9), "own sizes: the room under a row by its biggest icon's frame")
    Bars:SetOwnSize("cd", "Moonfire", nil)
    Bars:SetOption("cd", "showNames", false)
    Bars:SetOption("cd", "perRow", 20)

    -- The previews: Icon details' tray, Presets' tray, a spell's own panel,
    -- the Layout page's tiles (big enough ones, with Live preview on).
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("look")
    w.iconDetails:Click()
    local tray = w.iconPanel.tray.icons[1]
    Equal(#(S[tray.shape.art].masks or {}) .. " " .. tostring(S[tray.shape.frame].shown) .. " " .. tostring(Last(tray.cooldown, "SetSwipeTexture")
        == Style.BLIZZARD_SWIPE) .. " " .. Ringed(tray.decor), "1 true true false", "Icon details' preview drawn like your icons, no border")
    w.iconPanel:Hide()
    w:Select("cd")
    w.pages.bar.icons[1]:Click()
    local own = w.spellPanel.preview
    Equal(#(S[own.shape.art].masks or {}) .. " " .. tostring(S[own.shape.frame].shown) .. " " .. tostring(Last(own.cooldown, "SetSwipeTexture")
        == Style.BLIZZARD_SWIPE), "1 true true", "and a spell's own panel's preview")
    w.spellPanel:Hide()
    w:Select("look")
    local sample = w.sampleIcons.icons[1]
    Equal(Ringed(sample.decor) .. " " .. tostring(rawget(sample, "shape")), "true nil",
        "the Look page's own sample icons stay square, showing the border Blizzard's restyled icons get")
    -- (Four across in the pyramid: tiles big enough for keys and Blizzard's look.)
    Bars:SetOption("cd", "perRow", 4)
    ns.Layout:Apply("pyramid")
    Flush()
    -- In the layout, Cooldowns above the display with names sits higher by
    -- the frame's reach under its icons (6 at 36), so they clear what's under.
    Bars:SetOption("cd", "showNames", true)
    local high = ns.BarData("cd").y
    ns.Set("iconStyle", "square")
    Style:ApplyDetails()
    local low = ns.BarData("cd").y
    ns.Set("iconStyle", "blizzard")
    Style:ApplyDetails()
    Equal(("%g %g"):format(high - low, ns.BarData("cd").y - low), "6 6", "in a layout: a bar above the display with names sits 6 higher"
        .. " while drawn like Blizzard's, square as before")
    Bars:SetOption("cd", "showNames", false)
    w:Select("layout")
    local tiles, wrong, named = w.pages.layout.rows.cd.tiles, {}, 0
    for i, tile in ipairs(tiles) do
        if S[tile].shown then
            local want = tile.name ~= nil and Style:KeyReadable(S[tile].width)
            local masks, framed = #(S[tile.texture].masks or {}), tile.shape.frame ~= nil and S[tile.shape.frame].shown
            if want then named = named + 1 end
            if (masks == 1) ~= want or framed ~= want then wrong[#wrong + 1] = i .. " " .. masks .. " " .. tostring(framed) end
        end
    end
    Equal(table.concat(wrong, ", ") .. " | " .. tostring(named > 0), " | true",
        "the Layout page's tiles: those big enough with a spell drawn like Blizzard's, a small or empty one square")
    ns.Set("layoutPreview", false)
    w:Refresh()
    local plain = 0
    for _, tile in ipairs(tiles) do plain = plain + #(S[tile.texture].masks or {}) end
    Equal(plain, 0, "Live preview off: every tile square")
    ns.Set("layoutPreview", true)
    w:Hide()

    -- Back to square: every piece back exactly as it was.
    ns.Set("iconStyle", "square")
    Style:ApplyDetails()
    Equal(Drawn(first) .. " || " .. Drawn(bar.icons[3]) .. " || " .. tostring(Last(moon.gcd, "SetSwipeTexture") == Style.FLAT) .. " "
        .. Shaded(bar.decor) .. " " .. tostring(S[kit.range].shown), SQUARE .. " || " .. SQUARE .. " || true true false",
        "Square again: each as before, the global cooldown's sweep too, the border and the bar's shadow back")
    C_Spell.GetSpellCooldownDuration = without
    Equal(#printed, 0, "no errors from Blizzard's look")
end)()

-- The mock game's own additions for the DoTs part ------------------------------------------
-- Proved here, in the file the mock game lives in, as well as in
-- Tools/TestDots.lua: a status bar's fill measured against a secret most, your
-- health secret with a number behind it, each spell's own text as the game
-- really answers it, Blizzard's target frame at its measured sizes, and the
-- combat log shut.

;(function()
    Environment()
    -- A bar with a secret most and a plain value, which is the way round the
    -- DoTs band works: your target's sealed max health is the range and the
    -- damage still to come is the value, so the game does that division and
    -- nothing of the addon's ever knows the number. On a 30 health dummy.
    local band = New("StatusBar")
    band:SetSize(126, 20)
    band:SetStatusBarTexture("flat")
    band:SetReverseFill(true)
    band:SetMinMaxValues(0, UnitHealthMax("target"))
    band:SetValue(1)
    local fill = band:GetStatusBarTexture()
    Equal(("%.2f"):format(S[fill].width), "4.20", "1 damage on a 30 health dummy: the game draws a sliver, 126 wide over 30")
    band:SetValue(999999)
    Equal(("%.2f"):format(S[fill].width), "126.00", "far more damage than its health: the whole bar, never wider")
    Equal(tostring(Last(band, "SetReverseFill", 1)), "true", "the band fills from its right edge, as the health does")
    -- A most the mock game cannot look behind leaves the fill empty, as it
    -- did before the range could be secret at all.
    band:SetMinMaxValues(0, SECRETS.number)
    band:SetValue(1)
    Equal(("%.2f"):format(S[fill].width), "0.00", "a secret with no number behind it: nothing drawn")

    -- Your health: secret in a fight and out of one, a number only the game
    -- may look behind.
    local now, most = UnitHealth("target"), UnitHealthMax("target")
    Equal(tostring(IsSecret(now)) .. " " .. tostring(IsSecret(most)) .. " " .. type(now), "true true number",
        "health comes back secret, and says it is a number, so a type check alone never gets past one")
    Equal(tostring(Behind(now)) .. " " .. tostring(Behind(most)), "30 30", "with the real number behind it for the game's own sums")
    Health.target = 15
    Equal(tostring(Behind(UnitHealth("target"))), "15", "and the tests may set it")

    -- Each spell's own text, with the server's numbers in it.
    Equal(C_Spell.GetSpellDescription(172), "Corrupts the target, causing 40 Shadow damage over 12 sec.",
        "Corruption's text, as the game answered it at 0 spell power")
    Equal(C_Spell.GetSpellDescription(1400172), "Corrupts the target, causing 76 Shadow damage over 12 sec.",
        "and the same spell and rank wearing a +46 spell damage robe: the server scales it")
    Equal(C_Spell.GetSpellDescription(772), "Wounds the target causing them to bleed for 15 damage over 9 sec.", "Rend's text")
    Equal(C_Spell.GetSpellDescription(348), "Burns the enemy for 11 Fire damage and then an additional 15 Fire damage over 15 sec.",
        "Immolate's, which has a hit and then damage over time")
    Equal(C_Spell.GetSpellDescription(4321), nil, "a spell the game has no text for")
    Equal(SpellTextReads, 5, "each ask counted")
    SpellTextSecret = true
    Equal(IsSecret(C_Spell.GetSpellDescription(172)), true, "a client that keeps the text secret")
    SpellTextSecret = false
    SpellTextRefuse = true
    local read = pcall(C_Spell.GetSpellDescription, 172)
    SpellTextRefuse = false
    Equal(read, false, "and one that refuses to answer at all")
    local tip = C_TooltipInfo.GetSpellByID(980)
    Equal(#tip.lines .. " " .. tip.lines[1].leftText .. " " .. tostring(tip.lines[4].leftText == SpellText[980]),
        "4 Curse of Agony true", "the tooltip reader: four lines, the name first and the spell's text last")

    -- Blizzard's target frame, at its measured sizes, untouched.
    Equal(_G.TargetFrame, nil, "no target frame until a test asks for one")
    local frame, health, portrait = TargetFrameGame(true)
    Equal(frame:GetWidth() .. " " .. health:GetWidth() .. " " .. health:GetHeight() .. " " .. portrait:GetWidth(),
        "232 126 20 58", "the frame, its health bar 126 by 20 and its portrait 58 wide, as measured in game")
    Equal(tostring(_G.TargetFrame == frame) .. " " .. tostring(rawget(frame, "healthbar") == health),
        "true true", "it is the game's TargetFrame, its health bar under the key this client uses")
    Equal(#S[health].points .. " " .. S[health].alpha .. " " .. tostring(S[health].shown) .. " " .. tostring(S[health].last.SetParent)
        .. " " .. tostring(S[health].last.SetClipsChildren) .. " " .. tostring(S[health].last.SetFrameLevel),
        "0 1 true nil nil nil", "and nothing has been set on it: no point, its own alpha, shown, no parent, no clipping, no level")
    TargetFrameGame()
    Equal(_G.TargetFrame, nil, "taken back out of the game again")

    -- Your target's nameplate, in the shape Blizzard's plates have, and
    -- whether your target is dead.
    Equal(tostring(C_NamePlate.GetNamePlateForUnit("target")), "nil", "no nameplate up until a test asks for one")
    local plate, plateHealth = NamePlateGame(true)
    Equal(tostring(C_NamePlate.GetNamePlateForUnit("target") == plate) .. " "
        .. tostring(rawget(plate, "UnitFrame") ~= nil) .. " " .. plateHealth:GetWidth() .. " " .. plateHealth:GetHeight(),
        "true true 110 10", "the plate the game hands over for your target, its unit frame and that frame's health bar")
    Equal(#S[plateHealth].points .. " " .. tostring(S[plateHealth].last.SetParent) .. " "
        .. tostring(S[plateHealth].last.SetClipsChildren), "0 nil nil", "and nothing has been set on it either")
    NamePlateGame()
    Equal(tostring(C_NamePlate.GetNamePlateForUnit("target")), "nil", "and it goes again as a plate is taken away")
    Equal(tostring(UnitIsDeadOrGhost("target")) .. " " .. tostring(TargetDead), "false false", "your target is alive")
    TargetDead = true
    Equal(tostring(UnitIsDeadOrGhost("target")), "true", "and a test may lay it out")
    TargetDead = SECRET
    Equal(tostring(IsSecret(UnitIsDeadOrGhost("target"))), "true", "or have the game hold the answer back")
    TargetDead = false

    -- The combat log, shut.
    Equal(tostring(C_CombatLog.IsCombatLogRestricted()) .. " " .. tostring(_G.CombatLogGetCurrentEventInfo),
        "true nil", "the combat log is restricted and its reader is gone")
    local driver = New("Frame")
    local allowed = pcall(driver.RegisterEvent, driver, "COMBAT_LOG_EVENT_UNFILTERED")
    local unit = pcall(driver.RegisterUnitEvent, driver, "COMBAT_LOG_EVENT_UNFILTERED", "player")
    Equal(tostring(allowed) .. " " .. tostring(unit) .. " " .. tostring(next(S[driver].events)), "false false nil",
        "registering for it is refused outright, by unit too, and nothing is left heard")
    driver:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    Equal(tostring(S[driver].events.UNIT_SPELLCAST_SUCCEEDED), "true", "every other event is registered as before")
    Equal(#printed, 0, "no errors")
end)()

print = _G.print
Equal(SecretMisuse[1], nil, "no secret misused anywhere")
io.write("Bars and window checks passed: " .. checks .. " assertions.\n")
