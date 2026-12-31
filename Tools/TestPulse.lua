-- Run the actual addon files against a mock game for the Cooldown pulse:
-- its page in the /ccm window under More, after Raid Timers, its choices
-- and live preview, its two styles (Quick and Long, each with its own size,
-- time and sound, picked on each row), which cooldowns it lists (every
-- spell you know with a cooldown of its own, from the game data, to tick;
-- your items, to untick), how it hands the game's duration objects to
-- Cooldown frames of its own without ever reading them, the pulse itself
-- (its fade, growth, queue and sound), moving it, that everything on its
-- page fits, and its settings over a reload. The mock game is a copy of
-- Tools/TestBars.lua's: Tools/TestMockSync.mjs checks the two match, and
-- with --write copies it across.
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

-- Cooldown pulse: the game around it ---------------------------------------------------------
-- Stand-ins for what the window's other pages need (Raid Timers' previews
-- run none of Blizzard's code), the game's sounds, a screen, and cooldowns
-- the addon may hand on but never read.

local blizzardCalling = false
_G.hooksecurefunc = function(t, key, hook)
    if type(t) == "string" then t, key, hook = _G, t, key end
    local original = t[key]
    rawset(t, key, function(...)
        original(...)
        local was = blizzardCalling
        blizzardCalling = false
        hook(...)
        blizzardCalling = was
    end)
end
local function BlizzardFrames()
    _G.TimerTracker = Blizzard(New("Frame"), "TimerTracker")
    rawset(TimerTracker, "timerList", {})
    _G.TimerTracker_StartTimerOfType = function() assert(blizzardCalling, "the addon ran Blizzard's countdown") end
    _G.RaidWarningFrame = Blizzard(New("Frame"), "RaidWarningFrame")
    rawset(RaidWarningFrame, "fontStringPool", { EnumerateActive = function() return pairs({}) end })
    rawset(RaidWarningFrame, "AddMessage", function() assert(blizzardCalling, "the addon added a raid warning") end)
    for i = 1, 5 do
        local bar = New("StatusBar")
        for _, key in ipairs({ "TextBorder", "Background", "Border", "Spark", "Icon", "Flash", "BorderShield" }) do
            rawset(bar, key, New("Texture", bar))
        end
        rawset(bar, "Text", New("FontString", bar))
        rawset(bar, "UpdateBarFillTexture", function() assert(blizzardCalling, "the addon ran a boss bar's fill") end)
        _G["Boss" .. i .. "TargetFrameSpellBar"] = bar
    end
    _G.C_AddOns, _G.EraUI = nil, nil
end

-- A cooldown's duration object, as the game hands it over: secret in a
-- fight, so the addon may pass it on but never look inside.
local sealed = setmetatable({}, {
    __index = function() error("the pulse read a cooldown's duration", 2) end,
    __newindex = function() error("the pulse wrote on a cooldown's duration", 2) end,
})
-- Sounds played, the spells whose cooldowns were asked for, and spells
-- whose cooldown is on hold (it starts once their effect is used up).
local sounds, asked, held = {}, {}, {}
-- Like the game: clearing a cooldown is counted, as well as noted, and
-- the game may answer it with the done script.
function Proto:Clear()
    local s = S[self]
    s.clears = (s.clears or 0) + 1
    s.last.Clear = table.pack()
    if s.scripts.OnCooldownDone then s.scripts.OnCooldownDone(self) end
end

-- The duration for a cooldown come back (Zero, by spell ID), sealed the same:
-- a Cooldown frame handed it clears, as the game's does by default, and
-- hides, with no done script. (Globals: the main chunk is at 200 locals.)
ZERO = setmetatable({}, getmetatable(sealed))
function Proto:SetCooldownFromDurationObject(duration)
    S[self].last.SetCooldownFromDurationObject = table.pack(duration)
    if rawequal(duration, ZERO) then self:Hide() end
end

local function PulseGame()
    sounds, asked, held = {}, {}, {}
    Zero = {}
    _G.PlaySound = function(kit, channel) sounds[#sounds + 1] = kit .. " " .. tostring(channel) end
    _G.C_Spell.GetSpellCooldownDuration = function(id, ignoreGCD)
        assert(ignoreGCD == true, "global cooldown must be ignored")
        asked[#asked + 1] = id
        if Zero[id] then return ZERO end
        return sealed
    end
    -- Like the game: the times secret in a fight, whether it's on hold never,
    -- nor whether it's only the global cooldown (OnGCD, by spell ID: a
    -- global, as this file's main chunk is at Lua's 200 locals).
    OnGCD = {}
    _G.C_Spell.GetSpellCooldown = function(id)
        return { isEnabled = not held[id], isOnGCD = OnGCD[id], startTime = SECRET, duration = SECRET, modRate = SECRET }
    end
    _G.GetSpellBaseCooldown = nil
    -- A trinket with a use: Lucky Charm.
    local itemSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id) if id == 9999 then return "Lucky", 1 end return itemSpell(id) end
    -- A druid with a few long cooldowns: Barkskin and Bash (a minute each),
    -- and Walk on Air, a racial (a minute and a half since build 70425).
    table.insert(book[2].items, { name = "Barkskin", spellID = 22812, iconID = 136097 })
    table.insert(book[2].items, { name = "Bash", subName = "Rank 1", spellID = 5211, iconID = 132114 })
    S[UIParent].width, S[UIParent].height = 1366, 768
    -- Each frame's template, noted.
    local create = _G.CreateFrame
    _G.CreateFrame = function(kind, name, parent, template)
        local made = create(kind, name, parent, template)
        S[made].template = template
        return made
    end
end

-- Every file in the order the .toc loads them (Tools/TestRules.mjs checks the .toc).
local FILES = { "Core.lua", "SquirtVersions.lua", "Style.lua", "Skin.lua", "Resource.lua", "CastBar.lua", "RaidTimers.lua", "Ranks.lua", "Forms.lua", "Spells.lua",
    "Keybinds.lua", "Buffs.lua", "IconAuras.lua", "Bars.lua", "BarExtras.lua", "Pulse.lua", "Layout.lua", "Theme.lua", "BarPage.lua",
    "LayoutPage.lua", "CastBarPage.lua", "RaidTimersPage.lua", "PulsePage.lua", "ProfileShare.lua", "ProfileMenu.lua", "Window.lua",
    "Tour.lua", "MinimapButton.lua", "Notes.lua", "Debug.lua" }
local function LoadAll(saved)
    local ns = {}
    _G.ForeverEnhancedCooldownManagerDB = saved
    for _, file in ipairs(FILES) do assert(loadfile(file))("ForeverEnhancedCooldownManager", ns) end
    Fire("ADDON_LOADED", "ForeverEnhancedCooldownManager")
    Fire("PLAYER_LOGIN")
    Fire("PLAYER_ENTERING_WORLD")
    return ns
end

-- The next frame: what the pulse's events asked for is done now, once.
local function Tick(P)
    local driver = P.driver
    local work = S[driver].scripts.OnUpdate
    if work then work(driver, 0) end
end
-- The next frame for the timers queued after from (the bars and the window
-- redrawn once after a spellbook change): each runs now, once.
local function Later(from)
    for i = from + 1, #timers do timers[i]() end
end
-- Time passing on the pulse while it shows.
local function Run(P, seconds)
    local frame = P.frame
    if S[frame].shown then S[frame].scripts.OnUpdate(frame, seconds) end
end
-- Every pulse showing and waiting played out.
local function Finish(P)
    local frame = P.frame
    while frame and S[frame].shown do S[frame].scripts.OnUpdate(frame, 5) end
end
-- The game says a cooldown frame is done.
local function Done(cooldown)
    S[cooldown].scripts.OnCooldownDone(cooldown)
end
-- The page's list as text: headers, then each row ticked or not, its name,
-- its cooldown and its style.
local function Rows(page)
    local out = {}
    for _, row in ipairs(page.rows) do
        if S[row].shown then
            if S[row.header].shown then
                out[#out + 1] = S[row.header].text
            else
                out[#out + 1] = (row.check.checked and "[x] " or "[ ] ") .. S[row.name].text .. " " .. S[row.long].text .. " "
                    .. (row.style.selected == "long" and "Long" or "Quick")
            end
        end
    end
    return table.concat(out, " | ")
end
-- A cooldown's row on the page, by its key.
local function RowFor(page, key)
    for _, row in ipairs(page.rows) do
        if row.key == key and S[row].shown then return row end
    end
end
-- Clicks a row's Quick or Long.
local function Switch(row, style)
    row.style.buttons[style == "long" and 2 or 1]:Click()
end
-- The sliders showing, each with its value.
local function Sliders(page)
    local out = {}
    for _, slider in ipairs(page.sliders) do
        if S[slider].shown then out[#out + 1] = S[slider.label].text .. " " .. S[slider.value].text end
    end
    return table.concat(out, ", ")
end
-- A control's note, as the footer shows it.
local function Note(control)
    local hint = control.hint
    if type(hint) == "function" then hint = hint(control) end
    return hint
end
-- One of the pulse's saved lists: its keys, in order.
-- One of the pulse's lists in this character's profile, as saved.
local function Profile(list)
    local db = ForeverEnhancedCooldownManagerDB
    local profile = type(db.profiles) == "table" and type(db.chars) == "table" and db.profiles[db.chars[UnitGUID("player")]]
    return profile and profile[list]
end
local function Saved(list)
    local keys = {}
    for key in pairs(Profile(list) or {}) do keys[#keys + 1] = tostring(key) end
    table.sort(keys)
    return table.concat(keys, ",")
end
-- What's showing now, and in which style.
local function Now(P)
    local key, _, style = P:Showing()
    return tostring(key) .. " " .. tostring(style)
end

-- The window: Cooldown pulse under More, after Raid Timers ----------------------------------

Environment()
BlizzardFrames()
PulseGame()
-- Every name the addon puts in the game's global space as it first loads
-- and its window opens, for the check beside Forever Enhanced Cooldown
-- Pulse near the end. A global: the main chunk is near Lua's limit of 200 locals.
ADDED_GLOBALS = {}
setmetatable(_G, { __newindex = function(globals, name, value)
    if value ~= nil then ADDED_GLOBALS[#ADDED_GLOBALS + 1] = tostring(name) end
    rawset(globals, name, value)
end })
local ns = LoadAll(nil)
local P = ns.Pulse
Tick(P)
ns.ShowWindow()
setmetatable(_G, nil)
local w = FECMFrame
local page = w.pages.pulse
do
    local function Top(item) return -S[item].points[1][3] end
    local function At(item) return S[item].points[1][2] .. "," .. -S[item].points[1][3] end
    Equal(S[w.nav.pulse.label].text, "Pulse", "Pulse on its tile in the window's list")
    -- (Tiles two to a row since 2 Dec 2026: Raid Timers left, Pulse right.)
    Equal(At(w.nav.raid) .. " " .. At(w.nav.pulse), "8,311 92,311", "under More, beside Raid Timers")
    local news = S[w.news].points[1]
    Equal(Top(w.nav.pulse) + S[w.nav.pulse].height <= 489 - news[3] - S[w.news].height, true,
        "clear of the What's new button at the foot of the list")
    Equal(w.nav.pulse.hint, "Cooldown pulse: a big icon in the middle of your screen when a cooldown is ready.",
        "its full name and what it's for on hover")
    w.nav.pulse:Click()
    Equal(tostring(S[page].shown) .. " " .. tostring(S[w.pages.raid].shown) .. " " .. tostring(S[w.nav.pulse.fill].shown),
        "true false true", "clicked: its page, and it's the one highlighted")
end

-- Off by default, with the approved defaults (seen working in game, so no Needs testing) -------

do
    Equal(tostring(ns.Get("pulse")) .. " " .. tostring(page.master.checked), "false false", "off by default")
    Equal(S[page.master.text].text, "Pulse an icon when a cooldown is ready", "no Needs testing: the user tested it in game")
    local widths = {}
    for _, slider in ipairs(page.sliders) do widths[#widths + 1] = S[slider.value].width end
    Equal(table.concat(widths, " "), "28 28 36 36 36 36 36", "room for 160% and 2.5s beside each track (Grows to for each style)")
    Equal(page.edit.selected .. " | " .. Sliders(page), "quick | Size 272, Shows for 1.0s, See-through 80%, Grows to 135%",
        "Edit starts on Quick, at the approved defaults: Quick's size and time, then the look both styles share")
    Equal(tostring(S[page.slider.pulseLongSize].shown) .. " " .. tostring(S[page.slider.pulseLongTime].shown), "false false",
        "Long's own hidden meanwhile")
    Equal(ns.Get("pulseLongSize") .. " " .. ns.Get("pulseLongTime") .. " " .. ns.Get("pulseLongSound") .. " | "
        .. table.concat(ns.PULSE_LONG_TIME, " ") .. " | " .. table.concat(ns.PULSE_TIME, " "), "400 25 none | 3 50 25 | 3 20 10",
        "Long: bigger, 2.5 s and silent to start, up to 5 s (Quick up to 2 s)")
    Equal(page.border.selected .. " " .. page.sound.selected .. " " .. S[page.sound.name].text .. " " .. tostring(page.shadow.checked) .. " "
        .. tostring(page.items.checked) .. " " .. tostring(page.volume.checked), "thin none None true true false",
        "a thin border and a shadow, no sound, trinkets and potions too, at the Sound Effects volume")
    Equal(S[page.previewButton.label].text, "Preview Quick", "Preview says which style it plays")
    Equal(ns.Get("pulseX") .. " " .. ns.Get("pulseY") .. " | " .. S[page.where].text, "0 0 | In the middle of your screen.",
        "in the middle of the screen")
    Equal(S[page.status].text, "Off. Tick the box below to start.", "the title row says how to start")
    Equal(select(1, P:Watchers()) .. " " .. tostring(P.holder) .. " " .. #asked, "0 nil 0", "off: nothing watched, nothing asked of the game")
    Equal(Rows(page), "SPELLS | [ ] Barkskin 1 min Quick | [ ] Bash 1 min Quick | [ ] Overpower 5s Quick | [ ] Walk on Air 1.5 min Quick",
        "every spell you know with a cooldown of its own, by name, each unticked and Quick, with its cooldown; Moonfire and Attack (none) left out")
    Equal(tostring(page.add) .. " " .. tostring(page.slider.pulseMin) .. " " .. tostring(ns.Get("pulseMin")) .. " " .. tostring(P.Add),
        "nil nil nil nil", "no Cooldowns from slider, and no box to add a spell by name")
    Equal(S[page.about].text, "tick the ones you want to pulse, then pick Quick or Long for each", "the list says what to do")
    local controls = { page.master, page.previewButton, page.move, page.reset, page.shadow, page.items, page.volume, page.procSound }
    for _, pills in ipairs({ page.edit, page.sound, page.border }) do
        for _, button in ipairs(pills.buttons) do controls[#controls + 1] = button end
    end
    for _, slider in ipairs(page.sliders) do controls[#controls + 1] = slider end
    local plain = 0
    for _, control in ipairs(controls) do
        local hint = Note(control)
        if type(hint) == "string" and #hint > 10 and hint:find("\226\128\148") == nil then plain = plain + 1 end
    end
    Equal(plain .. "/" .. #controls, "23/23", "every control says what it does on hover, no dashes")
    -- Sound on procs: off by default.
    Equal(tostring(ns.Get("pulseProcSound")) .. " " .. tostring(page.procSound.checked) .. " " .. S[page.procSound.text].text,
        "false false Sound on procs", "Sound on procs off by default")
    -- See-through: 80% leaves a tenth (the user's pick, once the far end),
    -- and past it, fainter still.
    local shown = {}
    for _, see in ipairs({ 0, 40, 80, 85, 90 }) do
        ns.Set("pulseSeeThrough", see)
        shown[#shown + 1] = string.format("%.3f", P:Opacity())
    end
    Equal(table.concat(shown, " "), "1.000 0.550 0.100 0.070 0.040", "see-through: 80% leaves a tenth, then fainter to 90%")
    -- The checks below were measured at the first build's look.
    for key, value in pairs({ pulseSize = 320, pulseTime = 7, pulseSeeThrough = 30, pulseGrow = 120 }) do ns.Set(key, value) end
end

-- On, then ticked: a Cooldown frame of its own for each, handed the game's duration ---------

page.master:Click()
do
    Equal(tostring(ns.Get("pulse")) .. " " .. select(1, P:Watchers()) .. " " .. #asked .. " | " .. S[page.status].text,
        "true 0 0 | Nothing to pulse yet: tick some below.", "on with nothing ticked: nothing watched or asked, and the title row says what to do")
    Equal(Note(RowFor(page, "Barkskin").check), "Tick to pulse when Barkskin is ready.", "a row says what ticking does")
    for _, key in ipairs({ "Barkskin", "Bash", "Walk on Air" }) do RowFor(page, key).check:Click() end
    Equal(Saved("pulsePick") .. " | " .. S[page.status].text, "Barkskin,Bash,Walk on Air | 3 cooldowns pulse when they're ready.",
        "three ticked: saved by name, and counted")
    Equal(Rows(page), "SPELLS | [x] Barkskin 1 min Quick | [x] Bash 1 min Quick | [ ] Overpower 5s Quick | [x] Walk on Air 1.5 min Quick",
        "ticked on the page")
    Equal(S[RowFor(page, "Overpower").style].alpha .. " " .. S[RowFor(page, "Bash").style].alpha, "1 1",
        "every row's switch at full strength, ticked or not: it can be set first")
    Equal(Note(RowFor(page, "Overpower").style.buttons[1]), "Once ticked, Overpower pulses Quick. Each style has its own size, time"
        .. " and sound, set under Edit above.", "an unticked row's switch says it pulses once ticked")
    Equal(Note(RowFor(page, "Overpower").style.buttons[2]), "Once ticked, Overpower pulses Quick. Click for Long. Each style has its"
        .. " own size, time and sound, set under Edit above.", "and Long says what clicking it does")
end
local count, watchers = P:Watchers()
do
    Equal(count, 3, "ticked: three cooldowns watched")
    local holder = P.holder
    Equal(tostring(S[holder].parent) .. " " .. S[holder].width .. "x" .. S[holder].height .. " "
        .. tostring(Last(holder, "EnableMouse")) .. " " .. tostring(holder:IsVisible()), "nil 1x1 false true",
        "the watchers sit on a shown frame of their own (not hidden with the interface), one unit square, with no mouse")
    local keys = {}
    for key, watch in pairs(watchers) do
        keys[#keys + 1] = key
        local cd = watch.cooldown
        Equal(S[cd].kind .. " " .. S[cd].template .. " " .. tostring(S[cd].parent == holder) .. " " .. tostring(Last(cd, "SetDrawSwipe"))
            .. tostring(Last(cd, "SetDrawEdge")) .. tostring(Last(cd, "SetDrawBling")) .. " "
            .. tostring(Last(cd, "SetHideCountdownNumbers")) .. " " .. tostring(Last(cd, "EnableMouse")),
            "Cooldown CooldownFrameTemplate true falsefalsefalse true false",
            key .. ": Blizzard's Cooldown frame, as on your bars, that draws nothing and takes no mouse")
        Equal(Last(cd, "SetCooldownFromDurationObject") == sealed, true, key .. ": handed the game's duration as it is")
    end
    table.sort(keys)
    local seen, ids = {}, {}
    for _, id in ipairs(asked) do
        if not seen[id] then seen[id], ids[#ids + 1] = true, id end
    end
    table.sort(ids)
    Equal(table.concat(keys, ",") .. " | " .. table.concat(ids, ","), "Barkskin,Bash,Walk on Air | 5211,22812,1259416",
        "each ticked one asked for, without the global cooldown; Overpower, unticked, never")
    -- Cooldowns change: each is asked again, once, on the next frame.
    asked = {}
    Fire("SPELL_UPDATE_COOLDOWN")
    Fire("SPELL_UPDATE_COOLDOWN")
    Equal(#asked, 0, "nothing asked until the next frame")
    Tick(P)
    Equal(#asked, 3, "then each watched spell once, however many events")
    -- In a fight the same, the duration never read.
    lockdown = true
    Fire("SPELL_UPDATE_COOLDOWN")
    Tick(P)
    Equal(#asked, 6, "in a fight too")
    -- On hold (like Presence of Mind still up): it hasn't started, so it's
    -- cleared, its duration not even asked for, until it starts.
    local bark = watchers.Barkskin.cooldown
    local clears = S[bark].clears or 0
    S[bark].last.SetCooldownFromDurationObject = nil
    held[22812], asked = true, {}
    Fire("SPELL_UPDATE_COOLDOWN")
    Tick(P)
    table.sort(asked)
    Equal(table.concat(asked, ",") .. " " .. ((S[bark].clears or 0) - clears) .. " "
        .. tostring(Last(bark, "SetCooldownFromDurationObject")) .. " " .. tostring(P:Showing()), "5211,1259416 1 nil nil",
        "Barkskin's cooldown on hold, in a fight: cleared, never counted from the cast, and no pulse for the clear")
    held[22812] = nil
    Fire("SPELL_UPDATE_COOLDOWN")
    Tick(P)
    Equal(Last(bark, "SetCooldownFromDurationObject") == sealed, true, "once it starts: handed on")
    -- Only the global cooldown (Barkskin sitting ready, in a fight): the game
    -- says so plainly, so nothing is asked or handed on and the watcher keeps
    -- what it had. Its end is no pulse.
    clears = S[bark].clears or 0
    S[bark].last.SetCooldownFromDurationObject = nil
    OnGCD[22812], asked = true, {}
    Fire("SPELL_UPDATE_COOLDOWN")
    Tick(P)
    table.sort(asked)
    Equal(table.concat(asked, ",") .. " " .. ((S[bark].clears or 0) - clears) .. " "
        .. tostring(Last(bark, "SetCooldownFromDurationObject")) .. " " .. tostring(P:Showing()), "5211,1259416 0 nil nil",
        "only the global cooldown on Barkskin, in a fight: not asked for, not cleared, nothing handed on, no pulse")
    OnGCD[22812] = nil
    Fire("SPELL_UPDATE_COOLDOWN")
    Tick(P)
    Equal(Last(bark, "SetCooldownFromDurationObject") == sealed, true, "past the global cooldown: handed on again")
    lockdown = false
end

-- A cooldown done: its icon pulses ---------------------------------------------------------------

local frame
do
    clock = clock + 5 -- past the quiet after logging in
    local barkskin = watchers.Barkskin.cooldown
    Done(barkskin)
    frame = P.frame
    Equal(Now(P), "Barkskin quick", "Barkskin is ready: it pulses, Quick")
    Equal(tostring(S[frame].shown) .. " " .. tostring(S[frame].parent == UIParent) .. " " .. Last(frame, "SetFrameStrata")
        .. " " .. tostring(Last(frame, "EnableMouse")) .. " " .. tostring(Last(frame.art, "EnableMouse")), "true true HIGH false false",
        "a plain frame of the addon's own, high up, that never takes the mouse")
    local at = S[frame].points[1]
    Equal(S[frame].width .. " " .. table.concat({ at[1], tostring(at[2] == UIParent), at[3], at[4], at[5] }, " "),
        "320 CENTER true CENTER 0 0", "320 big, in the middle of the screen")
    Equal(S[frame.art.texture].texture .. " " .. tostring(S[frame].alpha == 0), "136097 true", "Barkskin's icon, starting unseen")
    local function Look() return string.format("%.3f %.1f", S[frame].alpha, S[frame.art].width) end
    Run(P, .0525)
    Equal(Look(), "0.331 329.2", "fading in fast: half way in after 0.05 s, already growing")
    Run(P, .1575)
    Equal(Look(), "0.663 352.6", "held at full, 30% see-through")
    Run(P, .28)
    Equal(Look(), "0.361 378.2", "fading out, still growing")
    Run(P, .25)
    Equal(tostring(S[frame].shown) .. " " .. tostring(P:Showing()), "false nil", "gone after 0.7 s")
    -- Told twice: once only.
    Done(barkskin)
    Equal(tostring(P:Showing()), "nil", "Barkskin done again within 3 seconds is the same one: no second pulse")
    clock = clock + 3
    Done(barkskin)
    Equal(P:Showing(), "Barkskin", "three seconds on, it can pulse again")
    Finish(P)
    -- Just after a loading screen, a login or a reload: no pulses for two seconds.
    Fire("PLAYER_ENTERING_WORLD")
    Tick(P)
    local bash = watchers.Bash.cooldown
    clock = clock + 1.5
    Done(bash)
    Equal(tostring(P:Showing()), "nil", "just after a loading screen: no pulse")
    clock = clock + 1
    Done(bash)
    Equal(P:Showing(), "Bash", "two seconds on, it pulses")
    Finish(P)
    -- Shown and done within a global cooldown (Bash sitting ready, handed one
    -- in a fight anyway): no pulse. Shown for its own minute: it pulses.
    clock = clock + 5
    bash:Hide()
    bash:Show()
    Equal(type(bash.started), "number", "the game shows a watcher as a cooldown starts: the time is noted")
    clock = clock + 1.5
    Done(bash)
    Equal(tostring(P:Showing()), "nil", "a ready spell's watcher done a global cooldown after it showed: no pulse")
    bash:Hide()
    bash:Show()
    clock = clock + 60
    Done(bash)
    Equal(P:Showing(), "Bash", "done a minute after it showed: it pulses")
    Finish(P)
    -- Your cast kicked (Fate): the school's lockout reads as a cooldown on
    -- every spell of it. One that starts just after the interrupt passes
    -- without a pulse; the next real cooldown pulses again.
    Equal(tostring(S[P.driver].events.UNIT_SPELLCAST_INTERRUPTED), "true", "an interrupted cast of yours is heard")
    clock = clock + 5
    Fire("UNIT_SPELLCAST_INTERRUPTED", "player")
    bash:Hide()
    bash:Show()
    clock = clock + 4
    Done(bash)
    Equal(tostring(P:Showing()), "nil", "a lockout from a kick ending: no pulse")
    clock = clock + 5
    bash:Hide()
    bash:Show()
    clock = clock + 60
    Done(bash)
    Equal(P:Showing(), "Bash", "a real cooldown after the lockout: it pulses")
    Finish(P)
    -- Early resets too: a cooldown counting that a talent brings back early
    -- (the game hands a zero duration and the watcher stops) pulses then.
    -- On by default (since 29 Nov 2026); never for one only just started,
    -- nor one sitting ready. Turned off first, to check off too.
    Equal(tostring(ns.Get("pulseResets")), "true", "early resets: on by default")
    ns.Set("pulseResets", false)
    function EarlyReset(after)
        Zero[5211] = nil
        bash:Hide()
        bash:Show()
        clock = clock + after
        Zero[5211] = true
        Fire("SPELL_UPDATE_COOLDOWN")
        Tick(P)
        return tostring(P:Showing()) .. " " .. tostring(bash:IsShown())
    end
    clock = clock + 5
    Equal(EarlyReset(8), "nil false", "a cooldown reset early, with Early resets off: stopped, no pulse")
    ns.Set("pulseResets", true)
    clock = clock + 5
    Equal(EarlyReset(8), "Bash false", "with it on, in a fight: it pulses as it comes back")
    Finish(P)
    clock = clock + 5
    Equal(EarlyReset(1), "nil false", "one only a global cooldown old when it stops: no pulse")
    clock = clock + 5
    Fire("SPELL_UPDATE_COOLDOWN")
    Tick(P)
    Equal(tostring(P:Showing()), "nil", "one sitting ready, asked again: no pulse")
    ns.Set("pulseResets", false)
    Zero = {}
    -- With the interface hidden (Alt+Z), none.
    clock = clock + 5
    S[UIParent].shown = false
    Done(watchers["Walk on Air"].cooldown)
    S[UIParent].shown = true
    Equal(tostring(P:Showing()), "nil", "the interface hidden: no pulse")
    Equal(#sounds, 0, "no sound chosen, none played")
    -- Hidden mid-pulse with the interface (Alt+Z, a cinematic), as the game
    -- hides it: what showed and waited is let go, not played late.
    for _, key in ipairs({ "h1", "h2", "h3" }) do P:Queue(1, key) end
    S[frame].scripts.OnHide(frame)
    local key, waiting = P:Showing()
    Equal(tostring(key) .. " " .. waiting .. " " .. tostring(S[frame].shown), "nil 0 false",
        "the interface hidden mid-pulse: nothing left showing or waiting")
    Equal(tostring(P:Queue(1, "after")) .. " " .. P:Showing(), "true after", "and the next pulse shows as usual")
    Finish(P)
end

-- Shooting a wand: each shot can hand a ready spell a wait of its own, so
-- spells are handed nothing until the shooting (and its last shot) is over.
do
    clock, lockdown = clock + 60, true
    RangedWorn, asked = 5240, {}
    Fire("START_AUTOREPEAT_SPELL")
    Fire("SPELL_UPDATE_COOLDOWN")
    Tick(P)
    Equal(#asked .. " " .. tostring(P:Wanding()), "0 true", "a wand shooting, in a fight: no spell asked for")
    -- A cooldown already counting before the shooting still pulses as it ends.
    Done(watchers.Barkskin.cooldown)
    Equal(P:Showing(), "Barkskin", "a real cooldown ending while the wand shoots: it pulses")
    Finish(P)
    Fire("STOP_AUTOREPEAT_SPELL")
    Later(#timers - 1 < 0 and 0 or #timers - 1) -- (before its last shot could be over: nothing yet)
    Fire("SPELL_UPDATE_COOLDOWN")
    Tick(P)
    Equal(#asked .. " " .. tostring(P:Wanding()), "0 true", "the wand stopped, its last shot may still be out: still none asked for")
    clock = clock + P.WAND_TAIL + .1
    Fire("SPELL_UPDATE_COOLDOWN")
    Tick(P)
    Equal(tostring(#asked > 0) .. " " .. tostring(P:Wanding()), "true false", "the shooting over: each spell fed again")
    -- A bow's auto attack runs all fight among real cooldowns: nothing paused.
    RangedWorn, asked = 2504, {}
    Fire("START_AUTOREPEAT_SPELL")
    Fire("SPELL_UPDATE_COOLDOWN")
    Tick(P)
    Equal(tostring(#asked > 0) .. " " .. tostring(P:Wanding()), "true false", "a bow's auto attack: spells fed as usual")
    Fire("STOP_AUTOREPEAT_SPELL")
    -- A wand started, then a loading screen before it's heard to stop: never stuck.
    RangedWorn = 5240
    Fire("START_AUTOREPEAT_SPELL")
    Equal(tostring(P:Wanding()), "true", "a wand again")
    S[P.driver].scripts.OnEvent(P.driver, "PLAYER_ENTERING_WORLD")
    Equal(tostring(P:Wanding()), "false", "a loading screen lets go of the shooting")
    Tick(P)
    RangedWorn, lockdown = nil, false
    clock = clock + P.QUIET + .1
end

-- Several at once: one after another, never a flood --------------------------------------------

do
    local took = {}
    for _, key in ipairs({ "a", "b", "c", "d", "e", "b" }) do took[#took + 1] = tostring(P:Queue(1, key)) end
    Equal(table.concat(took, " "), "true true true true false false",
        "one shows and three wait; any more are let go, and one already waiting isn't added again")
    local order = {}
    for _ = 1, 5 do
        order[#order + 1] = tostring(P:Showing())
        Run(P, 1)
    end
    Equal(table.concat(order, " "), "a b c d nil", "one after another, each in full, never stacked")
    Equal(tostring(P:Queue(1, "a")), "true", "and once played out, room again")
    Finish(P)
end

-- Sound, border and shadow ------------------------------------------------------------------------

do
    page.sound.buttons[3]:Click()
    Equal(ns.Get("pulseSound") .. " " .. S[page.sound.name].text .. " " .. table.concat(sounds, ","), "chime Chime 316447 SFX",
        "the next arrow: Chime, and it plays")
    P:Queue(1, "x")
    Equal(#sounds .. " " .. sounds[#sounds], "2 316447 SFX", "and each pulse plays it")
    Finish(P)
    page.sound.buttons[3]:Click()
    Equal(sounds[#sounds], "316493 SFX", "Bell")
    -- Its name opens the sounds in their groups (zawc's idea and Squirt's
    -- groups, 27 Dec 2026): Bell's showing, None first; pointing at another
    -- group shows it; a sound clicked is picked and played, the menu staying.
    local count = #sounds
    page.sound.buttons[2]:Click()
    local menu = _G.ForeverEnhancedCooldownManagerSoundMenu
    local function MenuSound(key)
        for _, button in ipairs(menu.sounds) do
            if button:IsShown() and button.key == key then return button end
        end
    end
    local function MenuGroup(key)
        for _, button in ipairs(menu.groups) do
            if button.group.key == key then return button end
        end
    end
    local shown = {}
    for _, button in ipairs(menu.sounds) do
        if button:IsShown() then shown[#shown + 1] = button.key end
    end
    Equal(tostring(menu and menu:IsShown()) .. " " .. (#sounds - count) .. " " .. ns.Get("pulseSound") .. " " .. #shown .. " "
        .. shown[1] .. " " .. shown[3] .. " " .. #menu.groups, "true 0 bell 16 none bell 6",
        "its name opens the sounds' six groups, Bell's showing with None first, playing nothing yet")
    MenuGroup("animals"):Click()
    MenuSound("wolf"):Click()
    Equal(ns.Get("pulseSound") .. " " .. S[page.sound.name].text .. " " .. sounds[#sounds] .. " " .. tostring(menu:IsShown()),
        "wolf Wolf 316415 SFX true", "a sound in another group: picked and played, the menu staying to try others")
    page.sound.buttons[3]:Click()
    Equal(ns.Get("pulseSound"), "boatHorn", "the arrows step through every sound: Wolf (the last animal), then the first device")
    page.sound.buttons[1]:Click()
    Equal(ns.Get("pulseSound"), "wolf", "and back")
    page.sound.buttons[2]:Click()
    Equal(tostring(menu:IsShown()), "false", "its name again closes them")
    page.sound.buttons[2]:Click()
    MenuGroup("popular"):Click()
    MenuSound("bell"):Click()
    Equal(ns.Get("pulseSound") .. " " .. sounds[#sounds], "bell 316493 SFX", "back to Bell, from the first group")
    -- Play at Master volume: the same sound, on the game's Master channel.
    page.volume:Click()
    MenuSound("bell"):Click()
    Equal(tostring(ns.Get("pulseMaster")) .. " " .. sounds[#sounds], "true 316493 Master", "Play at Master volume: played on Master")
    page.volume:Click()
    MenuSound("bell"):Click()
    Equal(tostring(ns.Get("pulseMaster")) .. " " .. sounds[#sounds], "false 316493 SFX", "unticked: Sound Effects again")
    page.sound.buttons[2]:Click()
    -- Round the list both ways.
    page.sound.buttons[1]:Click()
    page.sound.buttons[1]:Click()
    Equal(ns.Get("pulseSound"), "none", "the back arrow: Chime, then None")
    count = #sounds
    page.sound.buttons[2]:Click()
    MenuSound("none"):Click()
    Equal(#sounds - count, 0, "None plays nothing")
    page.sound.buttons[2]:Click()
    page.sound.buttons[1]:Click()
    Equal(ns.Get("pulseSound") .. " " .. S[page.sound.name].text, "wolfHowl Wolf howl", "back from None: round to the very last sound")
    page.sound.buttons[3]:Click()
    Equal(ns.Get("pulseSound"), "none", "and on from the last: None")
    local missing, kits = {}, {}
    for _, key in ipairs(ns.PULSE_SOUND_KEYS) do
        local kit = P.SOUNDS[key]
        if key ~= "none" and not (kit and ns.PULSE_SOUND_NAMES[key] and not kits[kit] and ns.SOUND_GROUP_OF[key] and P.SOUND_FILES[key]) then
            missing[#missing + 1] = key
        end
        if kit then kits[kit] = true end
    end
    Equal(#ns.PULSE_SOUND_KEYS .. " [" .. table.concat(missing, ",") .. "]", "68 []", "None and 67 sounds, each its own, with a name, a group and a file")
    local heard = #sounds
    P:Queue(1, "y")
    Finish(P)
    Equal(#sounds .. " " .. ns.Get("pulseLongSound"), heard .. " none", "None: silent; and all of it Quick's, Long's sound untouched")

    local art = frame.art
    local function Ring(ring) return tostring(S[ring[1]].shown) .. " " .. S[ring[1]].height end
    P:Queue(1, "look")
    Equal(Ring(art.border) .. " " .. Last(art.border[1], "SetColorTexture", 4) .. " | " .. Ring(art.shadow[1]) .. " "
        .. Ring(art.shadow[4]) .. " " .. S[art.shadow[4][1]].points[1][5] .. " " .. Last(art.shadow[1][1], "SetColorTexture", 4),
        "true 2 1 | true 5 true 5 17 0.55", "at 320: a thin dark border 2 thick, then a soft shadow of four rings 5 thick, fading out")
    Finish(P)
    page.border.buttons[3]:Click()
    page.shadow:Click()
    P:Queue(1, "look 2")
    Equal(Ring(art.border) .. " | " .. tostring(S[art.shadow[1][1]].shown), "true 5 | false", "Thick, and Shadow unticked")
    Finish(P)
    page.border.buttons[1]:Click()
    P:Queue(1, "look 3")
    Equal(tostring(S[art.border[1]].shown), "false", "None: no border")
    Finish(P)
    page.border.buttons[2]:Click()
    page.shadow:Click()
    Equal(ns.Get("pulseBorder") .. " " .. tostring(ns.Get("pulseShadow")), "thin true", "back to thin with a shadow")
end

-- Two styles: Quick or Long, picked on each row ------------------------------------------------

do
    local bark = RowFor(page, "Barkskin")
    Equal(S[bark.style.buttons[1].label].text .. " " .. S[bark.style.buttons[2].label].text .. " " .. bark.style.selected .. " "
        .. S[bark.style].width .. " " .. table.concat(S[bark.style].points[1], " "), "Quick Long quick 96 RIGHT -4 0",
        "each row has a small Quick | Long switch on its right, on Quick to start")
    Equal(Note(bark.style.buttons[1]) .. " | " .. Note(bark.style.buttons[2]), "Barkskin pulses Quick. Each style has its own size,"
        .. " time and sound, set under Edit above. | Barkskin pulses Quick. Click for Long. Each style has its own size, time and"
        .. " sound, set under Edit above.", "it says what it is on hover, and what Long does")
    Switch(bark, "long")
    Equal(Note(bark.style.buttons[1]):sub(1, 39), "Barkskin pulses Long. Click for Quick. ", "switched: says Long, and Quick goes back")
    Equal(Saved("pulseStyle") .. " " .. Profile("pulseStyle").Barkskin .. " | " .. Rows(page),
        "Barkskin long | SPELLS | [x] Barkskin 1 min Long | [x] Bash 1 min Quick | [ ] Overpower 5s Quick | [x] Walk on Air 1.5 min Quick",
        "switched to Long: saved, the rest stay Quick")
    Equal(select(1, P:Watchers()), 3, "the same three watched")
    -- Its pulse: Long's own size, time and sound.
    clock = clock + 5
    local heard = #sounds
    Done(watchers.Barkskin.cooldown)
    Equal(Now(P) .. " " .. S[frame].width .. " " .. (#sounds - heard), "Barkskin long 400 0",
        "Barkskin pulses Long: 400 big, with Long's sound (none yet)")
    Run(P, .1875)
    Equal(string.format("%.3f %.0f", S[frame].alpha, S[frame.art].width), "0.331 420",
        "fading in over Long's time: half way in after 0.19 s, growing by Long's own Grows to (135), not Quick's (120)")
    Run(P, 2.2)
    Equal(tostring(S[frame].shown), "true", "still there at 2.4 s")
    Run(P, .2)
    Equal(Now(P), "nil nil", "gone after 2.5 s")
    -- Quick as it was.
    Done(watchers.Bash.cooldown)
    Equal(Now(P) .. " " .. S[frame].width, "Bash quick 320", "Bash still pulses Quick, 320 big")
    Run(P, .65)
    Equal(tostring(S[frame].shown), "true", "for Quick's time")
    Run(P, .1)
    Equal(Now(P), "nil nil", "gone after 0.7 s, as before")

    -- Edit: Long. The page shows and sets Long's own.
    page.edit.buttons[2]:Click()
    Equal(P.editing .. " " .. page.edit.selected .. " | " .. Sliders(page) .. " | " .. page.sound.selected .. " | "
        .. S[page.previewButton.label].text, "long long | Size 400, Shows for 2.5s, See-through 30%, Grows to 135% | none | Preview Long",
        "Edit: Long. Long's own size, time, sound and Grows to (Quick's is 120), then the shared look")
    page.slider.pulseLongSize:Choose(448)
    page.slider.pulseLongTime:Choose(40)
    page.sound.buttons[3]:Click()
    page.sound.buttons[3]:Click()
    Equal(ns.Get("pulseLongSize") .. " " .. ns.Get("pulseLongTime") .. " " .. ns.Get("pulseLongSound") .. " " .. sounds[#sounds] .. " | "
        .. ns.Get("pulseSize") .. " " .. ns.Get("pulseTime") .. " " .. ns.Get("pulseSound"), "448 40 bell 316493 SFX | 320 7 none",
        "Long's size, time and sound set (Bell played as picked); Quick's unchanged")
    Equal(Note(page.sound.buttons[1]), "A sound with each Long pulse. The arrows play each sound in turn, and clicking the name shows them all in groups.",
        "the sound says which style it's for")
    -- Preview plays Long.
    heard = #sounds
    page.previewButton:Click()
    Equal(Now(P) .. " " .. S[frame].width .. " " .. (#sounds - heard) .. " " .. sounds[#sounds], "preview long 448 1 316493 SFX",
        "Preview: a Long pulse, its size and bell")
    Run(P, 3.9)
    Equal(tostring(S[frame].shown), "true", "for Long's 4 s")
    Finish(P)
    -- And in play.
    clock = clock + 5
    Done(watchers.Barkskin.cooldown)
    Equal(Now(P) .. " " .. S[frame].width .. " " .. sounds[#sounds], "Barkskin long 448 316493 SFX", "Barkskin: Long's new size and sound")
    Finish(P)
    -- Edit: Quick again, and Preview plays Quick.
    page.edit.buttons[1]:Click()
    heard = #sounds
    page.previewButton:Click()
    Equal(P.editing .. " " .. Sliders(page) .. " | " .. page.sound.selected .. " | " .. Now(P) .. " " .. S[frame].width .. " "
        .. (#sounds - heard), "quick Size 320, Shows for 0.7s, See-through 30%, Grows to 120% | none | preview quick 320 0",
        "Edit: Quick. Its own again, and Preview plays Quick, silent")
    -- Edit switched while a preview shows: the new Preview takes its place at once.
    page.edit.buttons[2]:Click()
    heard = #sounds
    page.previewButton:Click()
    Equal(Now(P) .. " " .. S[frame].width .. " " .. select(2, P:Showing()) .. " " .. (#sounds - heard), "preview long 448 0 1",
        "Preview Quick showing, Edit: Long, Preview: Long at once, with its bell, nothing left waiting")
    page.edit.buttons[1]:Click()
    page.previewButton:Click()
    Equal(Now(P) .. " " .. S[frame].width .. " " .. select(2, P:Showing()), "preview quick 320 0", "and the other way round")
    Equal(tostring(P:Preview()) .. " " .. Now(P), "false preview quick", "the same style again: the one showing carries on")
    -- One waiting behind a pulse plays the style being edited when its turn comes.
    Finish(P)
    clock = clock + 5
    Done(watchers.Bash.cooldown)
    page.previewButton:Click()
    page.edit.buttons[2]:Click()
    page.previewButton:Click()
    Equal(Now(P) .. " " .. select(2, P:Showing()), "Bash quick 1", "behind Bash's pulse: one preview waits")
    Run(P, .75)
    Equal(Now(P) .. " " .. S[frame].width, "preview long 448", "and plays Long, as Edit now shows")
    page.edit.buttons[1]:Click()
    Finish(P)
    Switch(RowFor(page, "Barkskin"), "quick")
    Equal(tostring(Profile("pulseStyle").Barkskin) .. " " .. RowFor(page, "Barkskin").style.selected, "nil quick",
        "back to Quick: nothing saved")
end

-- Trinkets and potions -------------------------------------------------------------------------------

do
    trinket = 9999
    Fire("PLAYER_EQUIPMENT_CHANGED")
    Tick(P)
    ns.Bars:Assign("family:healing", "cd")
    P:Apply()
    w:Refresh()
    Equal(tostring(watchers["slot:13"]) .. " " .. tostring(watchers["family:healing"]) .. " | " .. Rows(page),
        "nil nil | SPELLS | [x] Barkskin 1 min Quick | [x] Bash 1 min Quick | [ ] Overpower 5s Quick | [x] Walk on Air 1.5 min Quick"
        .. " | ITEMS | [ ] Trinket 1: Lucky Charm trinket Quick | [ ] Healing Potions none left Quick",
        "a trinket with a use put on, and a potion on your Cooldowns bar (none carried yet: none left): listed under Items,"
            .. " unticked to start, so not watched")
    RowFor(page, "slot:13").check:Click()
    RowFor(page, "family:healing").check:Click()
    Equal(tostring(watchers["slot:13"] ~= nil) .. " " .. tostring(watchers["family:healing"] ~= nil) .. " " .. Saved("pulsePick"),
        "true true Barkskin,Bash,Walk on Air,family:healing,slot:13", "ticked: watched, saved with the spells")
    Equal(S[page.status].text, "5 cooldowns pulse when they're ready.", "counted")
    -- Plain numbers: a cooldown running is handed on; one only as long as
    -- the global cooldown is cleared, never counted.
    trinketCooldown, itemCooldown = { 50, 120, 1 }, { 100, 1.5, 1 }
    Fire("BAG_UPDATE_COOLDOWN")
    Tick(P)
    local trinketCd, potionCd = watchers["slot:13"].cooldown, watchers["family:healing"].cooldown
    Equal(tostring(Last(trinketCd, "SetCooldown", 1)) .. " " .. tostring(Last(trinketCd, "SetCooldown", 2)), "50 120",
        "the trinket's cooldown handed on")
    Equal(tostring(Last(potionCd, "SetCooldown")) .. " " .. tostring((S[potionCd].clears or 0) > 0) .. " " .. tostring(P:Showing()),
        "nil true nil", "the global cooldown alone: cleared, and no pulse for it")
    -- Hidden in a fight: the watcher keeps what it had.
    lockdown = true
    trinketCooldown = { SECRET, SECRET, 1 }
    S[trinketCd].last.SetCooldown = nil
    local clears = S[trinketCd].clears or 0
    Fire("BAG_UPDATE_COOLDOWN")
    Tick(P)
    Equal(tostring(Last(trinketCd, "SetCooldown")) .. " " .. ((S[trinketCd].clears or 0) - clears), "nil 0",
        "secret numbers: left as they were")
    lockdown = false
    trinketCooldown = { 0, 0, 1 }
    clock = clock + 5
    itemCount[118] = 2
    Done(potionCd)
    Equal(P:Showing() .. " " .. S[frame.art.texture].texture, "family:healing 888", "a potion ready pulses its own icon")
    Finish(P)
    -- An item can be Long too.
    Switch(RowFor(page, "family:healing"), "long")
    clock = clock + 5
    Done(potionCd)
    Equal(Now(P) .. " " .. Profile("pulseStyle")["family:healing"], "family:healing long long",
        "Healing Potions switched to Long: pulse Long")
    Finish(P)
    -- On hold (not enabled: 0, or false as C_Item says it), as Blizzard's
    -- own read it: not started, so not counted.
    for _, enable in ipairs({ 0, false }) do
        itemCooldown = { 100, 120, enable }
        S[potionCd].last.SetCooldown = nil
        Fire("BAG_UPDATE_COOLDOWN")
        Tick(P)
        Equal(tostring(Last(potionCd, "SetCooldown")), "nil", "a cooldown on hold (" .. tostring(enable) .. "): not counted")
    end
    itemCooldown = { 100, 120, true }
    Fire("BAG_UPDATE_COOLDOWN")
    Tick(P)
    Equal(tostring(Last(potionCd, "SetCooldown", 2)), "120", "enabled (true from C_Item): counted")
    -- Your last one drunk: none left to drink, so no pulse (as your bars hide it).
    itemCount[118] = 0
    clock = clock + 5
    Done(potionCd)
    Equal(tostring(P:Showing()), "nil", "a potion you carry none of now: no pulse")
    -- Healing and Mana Potions share one cooldown: one pulse, not two, in
    -- the style of the one that tells first.
    itemCount[118], itemCount[2455] = 1, 1
    ns.Bars:Assign("family:mana", "cd")
    ns.SetPulsePick("family:mana", true)
    P:Apply()
    itemCooldown = { 200, 120, true }
    Fire("BAG_UPDATE_COOLDOWN")
    Tick(P)
    clock = clock + 5
    Done(potionCd)
    Done(watchers["family:mana"].cooldown)
    local key, waiting, style = P:Showing()
    Equal(key .. " " .. waiting .. " " .. style, "cd:200:120 0 long", "potions sharing a cooldown: one pulse, the second let go")
    Finish(P)
    Switch(RowFor(page, "family:healing"), "quick")
    ns.Bars:Assign("family:mana", nil)
    ns.SetPulsePick("family:mana", false)
    P:Apply()
    Equal(tostring(watchers["family:mana"]) .. " " .. Saved("pulseStyle"), "nil ", "Mana Potions off the bar: not watched; nothing Long")
    -- Straight from your bags, no bar needed (the user: some want a potion
    -- only as a pulse): Mana Potions, still carried, and a bag item with a use.
    bagItems[1] = { itemID = 6948, hyperlink = "|cffffffff|Hitem:6948::|h[Hearthstone]|h|r", iconFileID = 134414 }
    itemCount[6948] = 1
    local bagSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id) if id == 6948 then return "Hearthstone", 8690 end return bagSpell(id) end
    ns.Spells:Scan()
    w:Refresh()
    Equal(Rows(page):match("ITEMS.*"), "ITEMS | [x] Trinket 1: Lucky Charm trinket Quick | [x] Healing Potions on your bars Quick"
        .. " | [ ] Mana Potions in your bags Quick | [ ] Hearthstone in your bags Quick",
        "potions you carry and bag items with a use, listed from your bags, unticked")
    -- Items listed from your bags, trinkets and items on your bars: each
    -- tick says what it does, none marked experimental.
    do
        local trinketRow, barRow = RowFor(page, "slot:13"), RowFor(page, "family:healing")
        trinketRow.check:SetChecked(false)
        barRow.check:SetChecked(false)
        Equal(Note(RowFor(page, "item:6948").check) .. " | " .. Note(RowFor(page, "family:mana").check) .. " | "
            .. Note(trinketRow.check) .. " | " .. Note(barRow.check),
            "Tick to pulse when Hearthstone is ready. | Tick to pulse when Mana Potions is ready."
            .. " | Tick to pulse when Trinket 1: Lucky Charm is ready. | Tick to pulse when Healing Potions is ready.",
            "items from your bags, trinkets and items on your bars: none marked experimental on their ticks")
        trinketRow.check:SetChecked(true)
        barRow.check:SetChecked(true)
    end
    -- Mana Potions ticked, on no bar, and your last one drunk: still listed,
    -- as it's ticked, saying none left (it won't pulse until you carry one),
    -- as Forever Enhanced Cooldown Pulse's row does. One on your bars with
    -- none left says so too. Carrying one again: back as before.
    do
        RowFor(page, "family:mana").check:Click()
        itemCount[2455] = 0
        w:Refresh()
        Equal(Rows(page):match("ITEMS.*"), "ITEMS | [x] Trinket 1: Lucky Charm trinket Quick | [x] Healing Potions on your bars Quick"
            .. " | [x] Mana Potions none left Quick | [ ] Hearthstone in your bags Quick",
            "a ticked potion you carry none of, on no bar: none left, not in your bags")
        itemCount[118] = 0
        w:Refresh()
        Equal(S[RowFor(page, "family:healing").long].text, "none left", "a potion on your bars with none left: none left")
        itemCount[118], itemCount[2455] = 1, 1
        w:Refresh()
        Equal(Rows(page):match("ITEMS.*"), "ITEMS | [x] Trinket 1: Lucky Charm trinket Quick | [x] Healing Potions on your bars Quick"
            .. " | [x] Mana Potions in your bags Quick | [ ] Hearthstone in your bags Quick", "carried again: on your bars, in your bags")
        RowFor(page, "family:mana").check:Click()
        Equal(tostring(Profile("pulsePick")["family:mana"]), "nil", "unticked again")
    end
    RowFor(page, "item:6948").check:Click()
    Equal(tostring(watchers["item:6948"] ~= nil) .. " " .. tostring(Profile("pulsePick")["item:6948"]), "true true", "ticked: watched")
    -- Run out of it: gone. Carrying it again, with /ccm shut: read again, watched again.
    bagItems[1], itemCount[6948] = nil, 0
    ns.Spells:Scan()
    P:Apply()
    Equal(tostring(watchers["item:6948"]), "nil", "none left: not watched")
    w:Hide()
    -- A count the game keeps secret is never compared: not read again yet.
    itemCount[6948] = SECRET
    Fire("BAG_UPDATE_DELAYED")
    Tick(P)
    Equal(tostring(watchers["item:6948"]), "nil", "a count the game keeps secret: never compared, not read again")
    bagItems[1], itemCount[6948] = { itemID = 6948, hyperlink = "|cffffffff|Hitem:6948::|h[Hearthstone]|h|r", iconFileID = 134414 }, 1
    Fire("BAG_UPDATE_DELAYED")
    Tick(P)
    Equal(tostring(watchers["item:6948"] ~= nil), "true", "back in your bags: watched again, the window shut")
    -- Run out of again with /ccm shut: kept (only your bags changed), and no
    -- pulse for it. Then the list read again without it (your bars laid out
    -- again, by a change to one): no longer listed, it's asked about by its
    -- own ID, and still says nothing. As in Forever Enhanced Cooldown Pulse.
    do
        bagItems[1], itemCount[6948] = nil, 0
        Fire("BAG_UPDATE_DELAYED")
        Tick(P)
        local kept = watchers["item:6948"]
        clock = clock + 5
        Done(kept.cooldown)
        local before = tostring(P:Showing())
        ns.Bars:Rebuild()
        clock = clock + 5
        Done(kept.cooldown)
        Equal(before .. " | " .. tostring(kept == watchers["item:6948"]) .. " " .. tostring(ns.Spells:Find("item:6948")) .. " "
            .. tostring(P:Showing()), "nil | true nil nil",
            "run out of, /ccm shut: no pulse; the list read again without it: still watched, no longer listed, and still no pulse")
        bagItems[1], itemCount[6948] = { itemID = 6948, hyperlink = "|cffffffff|Hitem:6948::|h[Hearthstone]|h|r", iconFileID = 134414 }, 1
        Fire("BAG_UPDATE_DELAYED")
        Tick(P)
    end
    w:Show()
    RowFor(page, "item:6948").check:Click()
    bagItems[1], itemCount[6948] = nil, 0
    C_Item.GetItemSpell = bagSpell
    ns.Spells:Scan()
    P:Apply()
    w:Refresh()
    page.items:Click()
    Equal(tostring(watchers["slot:13"]) .. " " .. tostring(watchers["family:healing"]) .. " | " .. Rows(page),
        "nil nil | SPELLS | [x] Barkskin 1 min Quick | [x] Bash 1 min Quick | [ ] Overpower 5s Quick | [x] Walk on Air 1.5 min Quick",
        "Trinkets and potions too unticked: spells only")
    page.items:Click()
end

-- Ticking and unticking ------------------------------------------------------------------------------

do
    local bashRow = RowFor(page, "Bash")
    local reach = Last(bashRow.check, "SetHitRectInsets", 2)
    Equal(reach .. " " .. tostring(4 + 16 - reach < S[bashRow].width - 4 - S[bashRow.style].width), "-448 true",
        "the whole row clicks its tick, up to its switch")
    Equal(Note(bashRow.check), "Untick to leave Bash out.", "and says what unticking does")
    local old = watchers.Bash.cooldown
    bashRow.check:Click()
    Equal(tostring(Profile("pulsePick").Bash) .. " " .. tostring(watchers.Bash) .. " "
        .. tostring(old.watch) .. " " .. tostring(bashRow.check.checked) .. " " .. S[bashRow.style].alpha, "nil nil nil false 1",
        "unticked: forgotten, its watcher let go, its switch still full strength")
    Equal(S[page.status].text, "4 cooldowns pulse when they're ready.", "one fewer")
    Equal(Note(bashRow.check), "Tick to pulse when Bash is ready.", "ticking says it puts it back")
    clock = clock + 5
    Done(old)
    Equal(tostring(P:Showing()), "nil", "a watcher let go says nothing")
    bashRow.check:Click()
    Equal(tostring(Profile("pulsePick").Bash) .. " " .. tostring(watchers.Bash ~= nil), "true true", "ticked again: back")
    -- An item unticked: left out until it's ticked again.
    local potionRow = RowFor(page, "family:healing")
    potionRow.check:Click()
    Equal(Saved("pulsePick") .. " " .. tostring(watchers["family:healing"]), "Barkskin,Bash,Walk on Air,slot:13 nil",
        "an item unticked: left out, as a spell is")
    potionRow.check:Click()
    Equal(Saved("pulsePick") .. " " .. tostring(watchers["family:healing"] ~= nil), "Barkskin,Bash,Walk on Air,family:healing,slot:13 true",
        "ticked again: back")
    -- Nothing ticked: the title row says what to do.
    page.items:Click()
    for _, key in ipairs({ "Barkskin", "Bash", "Walk on Air" }) do RowFor(page, key).check:Click() end
    Equal(select(1, P:Watchers()) .. " " .. S[page.status].text .. " " .. tostring(S[page.empty].shown), "0 Nothing to pulse yet: tick some below. false",
        "nothing ticked: nothing watched, and the title row says so")
    for _, key in ipairs({ "Barkskin", "Bash", "Walk on Air" }) do RowFor(page, key).check:Click() end
    page.items:Click()
    Equal(select(1, P:Watchers()), 5, "all back")
end

-- Moving it ---------------------------------------------------------------------------------------------

do
    page.move:Click()
    local mover = P.mover
    Equal(tostring(P:Moving()) .. " " .. tostring(S[w].shown), "true false", "Move: the box shows and the window steps aside")
    Equal(S[mover].width .. " " .. Last(mover, "SetFrameStrata") .. " " .. tostring(Last(mover, "EnableMouse")) .. " "
        .. tostring(Last(mover, "SetClampedToScreen")) .. " " .. tostring(Last(mover, "RegisterForDrag")),
        "320 DIALOG true true LeftButton", "Quick's size, draggable, kept on the screen")
    Equal(S[mover.icon].texture .. " " .. S[mover.title].text .. " " .. S[mover.done.label].text, "136097 COOLDOWN PULSE Done",
        "your first cooldown's icon in it, named, with Done")
    -- Dragged so its middle is 100 right of the screen's and 50 down (the screen's middle is at 500, 400).
    S[mover].cx, S[mover].cy = 600, 350
    S[mover].scripts.OnDragStart(mover)
    S[mover].scripts.OnDragStop(mover)
    local at = S[mover].points[1]
    Equal(ns.Get("pulseX") .. " " .. ns.Get("pulseY") .. " | " .. table.concat({ at[1], tostring(at[2] == UIParent), at[3], at[4], at[5] }, " "),
        "100 -50 | CENTER true CENTER 100 -50", "let go: saved from the middle of the screen")
    Equal(tostring(Last(mover, "SetUserPlaced")) .. " " .. tostring(mover.dragging), "false nil",
        "kept out of the game's own layout, as your bars are")
    clock = clock + 5
    P:Queue(1, "moved")
    Equal(S[frame].points[1][4] .. " " .. S[frame].points[1][5], "100 -50", "the pulse shows there")
    Finish(P)
    P:Queue(1, "moved long", nil, "long")
    Equal(S[frame].width .. " " .. S[frame].points[1][4] .. " " .. S[frame].points[1][5], "448 100 -50", "a Long pulse too")
    Finish(P)
    mover.done:Click()
    Equal(tostring(P:Moving()) .. " " .. tostring(S[w].shown) .. " " .. w.selected, "false true pulse",
        "Done: the box goes, and the window comes back on this page")
    -- With Long picked under Edit, the box is Long's size.
    page.edit.buttons[2]:Click()
    page.move:Click()
    Equal(S[mover].width, 448, "with Long picked under Edit: a box Long's size")
    mover.done:Click()
    page.edit.buttons[1]:Click()
    page.move:Click()
    S[mover].scripts.OnMouseUp(mover, "LeftButton")
    Equal(tostring(P:Moving()), "true", "a left click is only a drag")
    S[mover].scripts.OnMouseUp(mover, "RightButton")
    Equal(tostring(P:Moving()) .. " " .. tostring(S[w].shown) .. " " .. tostring(ns.Get("pulseX")), "false true 100",
        "a right-click finishes too, where it was put")
    Equal(S[page.where].text, "Moved 100 right and 50 down from the middle.", "the page says where, in plain words")
    local spot = S[page.spotBox].points[1]
    Equal(string.format("%.1f %.1f %.1f", S[page.spotBox].width, spot[4], spot[5]), "27.5 8.6 -4.3",
        "the small screen shows it there, to scale")
    page.reset:Click()
    Equal(ns.Get("pulseX") .. " " .. ns.Get("pulseY") .. " | " .. S[page.where].text .. " | " .. S[w.note].text,
        "0 0 | In the middle of your screen. | The pulse is back in the middle of your screen.", "Reset: the middle again")
    -- Not in a fight, and a fight ends a move.
    lockdown = true
    page.move:Click()
    Equal(tostring(P:Moving()) .. " " .. S[w.note].text, "false Finish the fight first, then move it.", "in a fight: not now, and why")
    lockdown = false
    page.move:Click()
    Fire("PLAYER_REGEN_DISABLED")
    Equal(tostring(P:Moving()) .. " " .. ns.Get("pulseX"), "false 0", "a fight starting puts the box away")
    Fire("PLAYER_REGEN_ENABLED")
    -- Mid-drag: the box can't hear the mouse let go once hidden, so where it
    -- is now is kept (50 left of the middle and 100 up).
    page.move:Click()
    S[mover].cx, S[mover].cy = 450, 500
    S[mover].scripts.OnDragStart(mover)
    S[mover].last.SetUserPlaced = nil
    Fire("PLAYER_REGEN_DISABLED")
    Equal(tostring(P:Moving()) .. " " .. ns.Get("pulseX") .. " " .. ns.Get("pulseY") .. " " .. tostring(Last(mover, "SetUserPlaced"))
        .. " " .. tostring(mover.dragging), "false -50 100 false nil", "a fight starting mid-drag: the box goes, where it was put kept")
    Fire("PLAYER_REGEN_ENABLED")
    ns.ShowWindow()
    w:Select("pulse")
    Equal(S[page.where].text, "Moved 50 left and 100 up from the middle.", "the page says so")
    page.reset:Click()
    -- Only one way: just that.
    ns.Set("pulseY", -40)
    w:Refresh()
    Equal(S[page.where].text, "Moved 40 down from the middle.", "one way only")
    page.reset:Click()
end

-- The live preview, and Preview ---------------------------------------------------------------------

do
    Equal(S[page.screen].width .. "x" .. S[page.screen].height .. " " .. S[page.spotBox].width, "117x66 27.5",
        "a small screen the shape of yours, the pulse on it to scale")
    -- A very wide screen (32:9): only as wide as its room, clear of UP CLOSE.
    S[UIParent].width = 2732
    w:Refresh()
    Equal(S[page.screen].width .. "x" .. S[page.screen].height .. " " .. string.format("%.1f", S[page.spotBox].width), "172x48 20.1",
        "a very wide screen: no wider than its room, the pulse still to scale")
    S[UIParent].width = 1366
    w:Refresh()
    Equal(S[page.sample.texture].texture .. " " .. S[page.spot.texture].texture, "136097 136097", "your first cooldown's icon")
    local tray = page.tray
    S[tray].scripts.OnUpdate(tray, .0525)
    Equal(string.format("%.3f %.1f %.2f", S[page.sample].alpha, S[page.sample].width, S[page.spot].width), "0.331 41.2 28.29",
        "both pulse as the real one does")
    S[tray].scripts.OnUpdate(tray, 1)
    Equal(S[page.sample].alpha, 0, "then rest a moment before the next")
    Equal(S[page.sample.border[1]].height .. " " .. tostring(S[page.sample.shadow[1][1]].shown), "1 true",
        "with your border and shadow, made small")
    page.slider.pulseSeeThrough:Choose(60)
    S[tray].scripts.OnUpdate(tray, .3) -- 1.3 s a round: half way in again
    Equal(string.format("%.3f", S[page.sample].alpha), "0.163", "more see-through at once")
    page.slider.pulseSeeThrough:Choose(30)
    -- With Long picked under Edit: Long's size on the small screen, and its
    -- time (4 s and a rest a round: 4.9 s in is half way in again).
    page.edit.buttons[2]:Click()
    S[tray].scripts.OnUpdate(tray, 3.5475)
    Equal(string.format("%.1f %.3f %.1f", S[page.spotBox].width, S[page.sample].alpha, S[page.sample].width), "38.5 0.331 42.0",
        "with Long picked: Long's size on the small screen, its time and its own Grows to")
    page.edit.buttons[1]:Click()
    S[tray].scripts.OnUpdate(tray, 0)
    Equal(string.format("%.1f %.3f", S[page.spotBox].width, S[page.sample].alpha), "27.5 0.000", "Quick's again: resting at 4.9 s")

    page.master:Click()
    Equal(select(1, P:Watchers()) .. " " .. tostring(watchers.Barkskin), "0 nil", "off: nothing watched")
    page.previewButton:Click()
    Equal(P:Showing() .. " " .. Last(frame, "SetFrameStrata") .. " " .. S[frame.art.texture].texture, "preview TOOLTIP 136097",
        "Preview: a pulse now, over the window, with your first cooldown's icon, even while it's off")
    Finish(P)
    page.master:Click()
end

-- Everything fits: each label clear of its control, nothing on anything else ------------------------
-- Text in the game runs about seven units a letter in the window's usual
-- font (measured on a screenshot of the first build: "Cooldowns fro" took
-- about 90, so its label ran into a track 100 along). Counted at 7.5 here,
-- 6.5 in the small font, and more for capitals, to be sure.

local function Wide(text, font)
    text = tostring(text or "")
    local small = type(font) == "string" and font:find("Small") ~= nil
    local capitals = text:find("%a") ~= nil and text == text:upper()
    local each = small and (capitals and 7.5 or 6.5) or (capitals and 9 or 7.5)
    return #text * each
end
do
    -- Where things are on the page: every place worked out from the anchors
    -- it set, each frame at its size, text as wide as Wide says, a tick its
    -- box and label. Rect gives left, top, width and height from the page's
    -- top left, y down.
    local function Size(obj)
        local s = S[obj]
        if s.kind == "FontString" then
            if s.width > 0 then return s.width, 12 end
            return Wide(s.text, s.template), 12
        end
        if obj.box and obj.text then return 18 + Wide(S[obj.text].text, S[obj.text].template), 16 end
        return s.width, s.height
    end
    local function At(point, left, top, width, height)
        local x = point:find("LEFT") and left or point:find("RIGHT") and left + width or left + width / 2
        local y = point:find("TOP") and top or point:find("BOTTOM") and top + height or top + height / 2
        return x, y
    end
    local function Rect(obj)
        local s = S[obj]
        local width, height = Size(obj)
        local p = s.points[1]
        local point, relative, relativePoint, x, y = p[1], s.parent, p[1], p[2] or 0, p[3] or 0
        if type(p[2]) == "table" then point, relative, relativePoint, x, y = p[1], p[2], p[3], p[4] or 0, p[5] or 0 end
        local left, top, w, h = 0, 0, 0, 0
        if relative ~= page then left, top, w, h = Rect(relative) end
        local ax, ay = At(relativePoint, left, top, w, h)
        local ox, oy = At(point, 0, 0, width, height)
        return ax + x - ox, ay - y - oy, width, height
    end
    local function Overlap(a, b)
        return a[1] < b[1] + b[3] and b[1] < a[1] + a[3] and a[2] < b[2] + b[4] and b[2] < a[2] + a[4]
    end
    -- Every piece of the options showing: inside them, and none on another.
    local function Laid()
        local left, top, width, height = Rect(page.options)
        local rects, outside, overlaps = {}, {}, {}
        for _, obj in ipairs(objects) do
            if S[obj].parent == page.options and S[obj].shown then
                assert(#S[obj].points == 1, "one anchor each")
                local l, t, wide, high = Rect(obj)
                local rect = { l, t, wide, high, S[obj].text or (obj.text and S[obj.text].text) or (obj.label and S[obj.label].text) or S[obj].kind }
                if l < left or t < top or l + wide > left + width or t + high > top + height then outside[#outside + 1] = rect[5] end
                for _, other in ipairs(rects) do
                    if Overlap(rect, other) then overlaps[#overlaps + 1] = rect[5] .. " on " .. other[5] end
                end
                rects[#rects + 1] = rect
            end
        end
        return #rects .. " | " .. table.concat(outside, ", ") .. " | " .. table.concat(overlaps, ", ")
    end
    -- (Sound on procs, in the left column's free row since 17 Nov 2026, is the 17th.)
    for i, style in ipairs({ "Quick", "Long" }) do
        page.edit.buttons[i]:Click()
        Equal(Laid(), "17 |  | ", style .. " under Edit: every tick, label, choice and slider inside the options, none on another")
    end
    page.edit.buttons[1]:Click()

    -- Each slider's label clear of its track, whose thumb reaches 5 back
    -- over the track's start at the lowest value (the overlap the user saw),
    -- and each value clear of the thumb at the highest.
    local limits = { pulseSize = ns.PULSE_SIZE, pulseLongSize = ns.PULSE_LONG_SIZE, pulseTime = ns.PULSE_TIME,
        pulseLongTime = ns.PULSE_LONG_TIME, pulseSeeThrough = ns.PULSE_SEE_THROUGH, pulseGrow = ns.PULSE_GROW,
        pulseLongGrow = ns.PULSE_GROW }
    local tight = {}
    for _, slider in ipairs(page.sliders) do
        local track = S[slider.track].points
        local label = S[slider.label]
        if Wide(label.text, label.template) + 5 + 3 > track[1][2] then tight[#tight + 1] = label.text end
        for _, value in ipairs({ limits[slider.key][1], limits[slider.key][2] }) do
            slider:Set(value)
            local shown = S[slider.value]
            if Wide(shown.text, shown.template) + 5 > -track[2][2] or Wide(shown.text, shown.template) > shown.width then
                tight[#tight + 1] = slider.key .. " at " .. shown.text
            end
        end
        slider:Set(ns.Get(slider.key))
    end
    -- Each choice's label clear of its buttons, and each button's name inside it.
    local function Fits(pills)
        local label = S[pills.label]
        if Wide(label.text, label.template) + 6 > S[pills].points[1][2] - label.points[1][2] then tight[#tight + 1] = label.text end
        for _, button in ipairs(pills.buttons) do
            local name = S[button.label]
            if Wide(name.text, name.template) + 4 > S[button].width then tight[#tight + 1] = name.text end
        end
    end
    for _, pills in ipairs({ page.edit, page.sound, page.border }) do Fits(pills) end
    -- A row's switch, and its cooldown in its room before it.
    local row = RowFor(page, "family:healing")
    for _, button in ipairs(row.style.buttons) do
        local name = S[button.label]
        if Wide(name.text, name.template) + 4 > S[button].width then tight[#tight + 1] = name.text end
    end
    for _, text in ipairs({ "on your bars", "in your bags", "none left", "trinket", "1.5 min", "2 hours" }) do
        if Wide(text, S[row.long].template) > S[row.long].width then tight[#tight + 1] = text end
    end
    local room = S[page.sound.play].width
    for _, key in ipairs(ns.PULSE_SOUND_KEYS) do
        local name = ns.PULSE_SOUND_NAMES[key]
        if Wide(name, S[page.sound.name].template) + 4 > room then tight[#tight + 1] = name end
    end
    Equal(table.concat(tight, ", "), "", "every label beside its control with room to spare, every value and name inside its own")

    -- The title row: the longest it says, clear of Preview; and the list's
    -- heading and its note inside the page.
    local title = S[page.title]
    local from = 16 + Wide(title.text, title.template) + 10
    local longest = 0
    for _, said in ipairs({ "Off. Tick the box below to start.", "Nothing to pulse yet: tick some below.",
        "12 cooldowns pulse when they're ready.", "Running in Forever Enhanced Cooldown Pulse instead.",
        "12 cooldowns pulse when ready, 12 procs as they land.", "12 procs pulse as they land." }) do
        longest = math.max(longest, Wide(said, S[page.status].template))
    end
    local previewLeft = 638 - 16 - S[page.previewButton].width
    local heading = 16 + Wide(S[page.heading].text, S[page.heading].template) + 10 + Wide(S[page.about].text, S[page.about].template)
    Equal(tostring(from + longest + 8 <= previewLeft) .. " " .. tostring(heading <= 16 + 606), "true true",
        "the title row clear of Preview, the list's heading and note inside the page")
    Equal(tostring(Wide("Preview Quick", "GameFontHighlightSmall") + 8 <= S[page.previewButton].width), "true", "Preview's name inside it")
    -- A row switch's note, for every name listed, in two lines of the footer at most.
    local widest, named = 0, 0
    for _, row in ipairs(page.rows) do
        if S[row].shown and row.key then
            named = named + 1
            for _, button in ipairs(row.style.buttons) do widest = math.max(widest, Wide(Note(button), S[w.note].template)) end
        end
    end
    Equal(tostring(named > 0) .. " " .. tostring(widest <= 2 * S[w.note].width), "true true", "a row switch's note fits two lines of the footer")

    -- Our own words: none of an older addon's names for these choices, and no long dashes.
    local words, found = { "Fade", "Opacity", "Alpha", "Hold", "Scal", "Ignore", "Remaining", "Cooldowns from", "Add a spell" }, {}
    for _, obj in ipairs(objects) do
        local text = S[obj].kind == "FontString" and S[obj].text
        local parent = S[obj].parent
        while parent and parent ~= page do parent = S[parent] and S[parent].parent end
        if type(text) == "string" and parent == page then
            for _, word in ipairs(words) do
                if text:find(word, 1, true) then found[#found + 1] = text end
            end
            if text:find("\226\128\148") then found[#found + 1] = text end
        end
    end
    Equal(table.concat(found, ", "), "", "our own plain words on the page")
end

-- The game data: each spell's base cooldown --------------------------------------------------------------

do
    Equal(P:BaseCooldown(22812) .. " " .. P:BaseCooldown(871) .. " " .. P:BaseCooldown(1856) .. " " .. P:BaseCooldown(8921) .. " "
        .. P:BaseCooldown(6603) .. " " .. P:BaseCooldown(17), "60 900 300 0 0 4",
        "from the game data: Barkskin, Shield Wall, Vanish, Power Word: Shield; Moonfire and Attack have none")
    Equal(P:BaseCooldown(1312002) .. " " .. P:BaseCooldown(400640) .. " " .. P:BaseCooldown(1240047), "8 8 8",
        "Ice Lance 8 sec at every rank (ranks 2 to 6 from the 30 Oct hotfix), so it's offered past rank 1")
    Equal(P:BaseCooldown(1464) .. " " .. P:BaseCooldown(11605) .. " " .. P:BaseCooldown(17364) .. " " .. P:BaseCooldown(408521) .. " "
        .. P:BaseCooldown(437009) .. " " .. P:BaseCooldown(1322605), "15 15 8 8 30 8",
        "Blizzard's notes for launch: Slam, Stormstrike (8 from build 70959), Riptide, Totemic Call; Shifting Power from build 70753's data")
    Equal(P:BaseCooldown(999999), 0, "a spell the data doesn't cover, with no way to ask: none")
    _G.GetSpellBaseCooldown = function(id)
        if id == 999999 then return 45000, 1500 end
        if id == 999998 then return SECRETS.number end
        return 99000
    end
    Equal(string.format("%g %g %g", P:BaseCooldown(999999), P:BaseCooldown(999998), P:BaseCooldown(8921)), "45 0 0",
        "asked of the game only for a spell the data doesn't cover, and only a plain answer counts")
    _G.GetSpellBaseCooldown = nil
end

-- Plain words: seconds read the same everywhere, and the tour's first step
-- names both pages under More.

do
    Equal(ns.PulseLong(4) .. ", " .. ns.PulseLong(45) .. ", " .. ns.PulseLong(90) .. ", " .. ns.PulseLong(180) .. ", "
        .. ns.PulseLong(3600), "4s, 45s, 1.5 min, 3 min, 1 hour", "a cooldown in plain words, seconds as the sliders say them")
    Equal(ns.Tour:News("0.9.0")[1].text(), "Everything is in this list: Presets at the top, then your four bars, Look, Layout, Cast bar"
        .. " and General, and Raid Timers and Cooldown pulse under More.", "the tour's first step points out both pages under More")
end

-- Ticks follow the profile, as the bars' lists do -----------------------------------------------------

do
    local own = ns.ProfileName()
    Equal(tostring(ForeverEnhancedCooldownManagerDB.pulsePick) .. " " .. Saved("pulsePick"),
        "nil Barkskin,Bash,Walk on Air,family:healing,slot:13", "ticks are saved in this character's profile")
    ns.SetPulseStyle("Bash", "long")
    local made = ns.NewProfile("Empty")
    w:Refresh()
    Equal(tostring(made) .. " " .. select(1, P:Watchers()) .. " [" .. Saved("pulsePick") .. "] " .. Rows(page),
        "true 0 [] SPELLS | [ ] Barkskin 1 min Quick | [ ] Bash 1 min Quick | [ ] Overpower 5s Quick | [ ] Walk on Air 1.5 min Quick"
        .. " | ITEMS | [ ] Trinket 1: Lucky Charm trinket Quick | [ ] Healing Potions in your bags Quick | [ ] Mana Potions in your bags Quick",
        "a new, empty profile: nothing ticked, all Quick, nothing watched; its bars are empty, so the potions show from your bags")
    ns.UseProfile(own)
    w:Refresh()
    Equal(select(1, P:Watchers()) .. " " .. RowFor(page, "Bash").style.selected, "5 long", "back on your own: your ticks and Long again")
    ns.CopyProfile("Copied")
    Equal(ns.ProfileName() .. " " .. select(1, P:Watchers()) .. " " .. Saved("pulsePick") .. " " .. Saved("pulseStyle"),
        "Copied 5 Barkskin,Bash,Walk on Air,family:healing,slot:13 Bash", "a copy takes your ticks and Long")
    ns.SetPulsePick("Barkskin", false)
    ns.UseProfile(own)
    Equal(tostring(Profile("pulsePick").Barkskin) .. " " .. select(1, P:Watchers()), "true 5", "unticking in the copy leaves your own alone")
    ns.DeleteProfile("Copied")
    ns.DeleteProfile("Empty")
    ns.SetPulseStyle("Bash", nil)
    w:Refresh()
end

-- Kept over a reload; anything wrong falls back ---------------------------------------------------------

do
    page.sound.buttons[3]:Click()
    page.sound.buttons[3]:Click()
    page.slider.pulseSize:Choose(400)
    ns.SetPulsePick("Bash", false)
    ns.SetPulseStyle("Barkskin", "long")
    local saved = ForeverEnhancedCooldownManagerDB
    Environment()
    BlizzardFrames()
    PulseGame()
    local again = LoadAll(saved)
    Tick(again.Pulse)
    local n, kept = again.Pulse:Watchers()
    Equal(tostring(again.Get("pulse")) .. " " .. again.Get("pulseSize") .. " " .. again.Get("pulseSound") .. " | "
        .. again.Get("pulseLongSize") .. " " .. again.Get("pulseLongTime") .. " " .. again.Get("pulseLongSound") .. " | " .. n .. " "
        .. tostring(kept.Bash) .. " " .. again.Pulse.editing, "true 400 bell | 448 40 bell | 3 nil quick",
        "on, both styles' choices and what's ticked, all kept; Edit back on Quick")
    Equal(table.concat(asked, ","):find("5211", 1, true), nil, "Bash, unticked, isn't even asked about")
    -- Just logged in: quiet, then it works, in its style.
    Done(kept.Barkskin.cooldown)
    Equal(tostring(again.Pulse:Showing()), "nil", "no pulse as you log in")
    clock = clock + 5
    Done(kept.Barkskin.cooldown)
    Equal(Now(again.Pulse) .. " " .. S[again.Pulse.frame].width, "Barkskin long 448", "after that, it pulses, still Long")

    Environment()
    BlizzardFrames()
    PulseGame()
    local bad = LoadAll({ pulse = "yes", pulseSize = 9999, pulseTime = 1, pulseSeeThrough = -5, pulseGrow = 300, pulseBorder = "pink",
        pulseSound = 3, pulseLongSize = 30, pulseLongTime = 51, pulseLongSound = "horn", pulseX = 1e9, pulseShadow = "no",
        pulseItems = 1, pulseMin = 0, pulseAdd = { Growl = true },
        pulseSkip = { ["family:healing"] = true },
        pulsePick = { Barkskin = true, Bash = "yes", [3] = true, [""] = true, ["slot:13"] = true, ["family:mana"] = "yes" },
        pulseStyle = { Barkskin = "long", Bash = "LONG", Thorns = "quick", [5] = "long", ["slot:13"] = "long", Moonfire = true } })
    Equal(tostring(bad.Get("pulse")) .. " " .. bad.Get("pulseSize") .. " " .. bad.Get("pulseTime") .. " " .. bad.Get("pulseSeeThrough")
        .. " " .. bad.Get("pulseGrow") .. " " .. bad.Get("pulseBorder") .. " " .. bad.Get("pulseSound") .. " | " .. bad.Get("pulseLongSize")
        .. " " .. bad.Get("pulseLongTime") .. " " .. bad.Get("pulseLongSound") .. " | " .. bad.Get("pulseX") .. " "
        .. tostring(bad.Get("pulseShadow")) .. " " .. tostring(bad.Get("pulseItems")),
        "false 272 10 80 135 thin none | 400 25 none | 0 true true", "anything wrong in the saved settings reads as the default")
    Equal(tostring(ForeverEnhancedCooldownManagerDB.pulseSkip) .. " " .. tostring(ForeverEnhancedCooldownManagerDB.pulsePick) .. " "
        .. tostring(ForeverEnhancedCooldownManagerDB.pulseStyle) .. " | " .. Saved("pulsePick") .. " | " .. Saved("pulseStyle"),
        "nil nil nil | Barkskin,slot:13 | Barkskin,slot:13",
        "the test builds' ticks for every character move into the profile, only proper entries: spells by name, items by key,"
        .. " Long by either; the left-out items, forgotten")
    Equal(tostring(ForeverEnhancedCooldownManagerDB.pulseMin) .. " " .. tostring(ForeverEnhancedCooldownManagerDB.pulseAdd), "nil nil",
        "the first test build's Cooldowns from and spells added by name, forgotten")
    -- Grows to was one setting for both styles (until 12 Dec 2026): Long starts from yours.
    PulseGame()
    local before = LoadAll({ pulseGrow = 150 })
    Equal(before.Get("pulseGrow") .. " " .. before.Get("pulseLongGrow"), "150 150", "an older Grows to carries over to Long's own")
    PulseGame()
    local split = LoadAll({ pulseGrow = 150, pulseLongGrow = 110 })
    Equal(split.Get("pulseGrow") .. " " .. split.Get("pulseLongGrow"), "150 110", "and Long's own, once set, is kept")
    Equal(bad.Pulse:StyleOf("Barkskin") .. " " .. bad.Pulse:StyleOf("Bash") .. " " .. bad.Pulse:StyleOf("Moonfire"), "long quick quick",
        "read as Long only when saved as Long")

    Environment()
    BlizzardFrames()
    PulseGame()
    local lists = LoadAll({ pulsePick = "x", pulseStyle = true, pulseLongTime = 2 })
    local db = ForeverEnhancedCooldownManagerDB
    Equal(tostring(db.pulsePick) .. " " .. tostring(db.pulseStyle) .. " " .. type(Profile("pulsePick")) .. " " .. type(Profile("pulseStyle"))
        .. " " .. lists.Get("pulseLongTime"), "nil nil table table 25",
        "lists that aren't lists start empty; a time under the shortest reads as the default")
    local profile = db.profiles[db.chars[UnitGUID("player")]]
    profile.pulsePick, profile.pulseStyle = 5, { Bash = "long", Thorns = "quick", [""] = "long" }
    Environment()
    BlizzardFrames()
    PulseGame()
    LoadAll(db)
    Equal(type(Profile("pulsePick")) .. " " .. Saved("pulseStyle"), "table Bash", "and in a profile too")
end

-- A new spell learned: listed at once, unticked -----------------------------------------------------

do
    Environment()
    BlizzardFrames()
    PulseGame()
    -- A character with no cooldowns yet: Attack and Smite.
    book = { { name = "General", items = { { name = "Attack", spellID = 6603 } } },
        { name = "Holy", items = { { name = "Smite", subName = "Rank 1", spellID = 585, iconID = 135924 } } } }
    local learner = LoadAll({ pulse = true })
    local P = learner.Pulse
    Tick(P)
    learner.ShowWindow()
    FECMFrame:Select("pulse")
    local page = FECMFrame.pages.pulse
    Equal(Rows(page) .. " | " .. tostring(S[page.empty].shown) .. " " .. S[page.empty].text .. " | " .. S[page.status].text,
        " | true None of your spells has a cooldown of its own yet. New ones show here as you learn them."
        .. " | Nothing to pulse yet: tick some below.", "no cooldowns yet: the list says new ones show as you learn them")
    -- Power Word: Shield learned (the user's own example: 4 s).
    table.insert(book[2].items, { name = "Power Word: Shield", subName = "Rank 1", spellID = 17, iconID = 135940 })
    local from, scan, scans, refresh, redraws = #timers, learner.Spells.Scan, 0, FECMFrame.Refresh, 0
    learner.Spells.Scan = function(...) scans = scans + 1 return scan(...) end
    FECMFrame.Refresh = function(...) redraws = redraws + 1 return refresh(...) end
    Fire("SPELLS_CHANGED")
    Fire("SPELLS_CHANGED")
    Equal(Rows(page):find("Power Word", 1, true), nil, "learned: not listed until the next frame")
    Later(from)
    Tick(P)
    learner.Spells.Scan, FECMFrame.Refresh = scan, refresh
    Equal(scans .. " " .. redraws, "1 1", "two spellbook changes at once: one redraw, your spells read once, not again by the pulse")
    Equal(Rows(page) .. " | " .. tostring(S[page.empty].shown), "SPELLS | [ ] Power Word: Shield 4s Quick | false",
        "learned: listed on the next frame, unticked, Quick, its 4 s cooldown")
    Tick(P)
    Equal(select(1, P:Watchers()), 0, "and not watched until it's ticked")
    RowFor(page, "Power Word: Shield").check:Click()
    local n, watched = P:Watchers()
    Equal(n .. " " .. S[page.status].text, "1 1 cooldown pulses when it's ready.", "ticked: watched")
    clock = clock + 5
    Done(watched["Power Word: Shield"].cooldown)
    Equal(Now(P), "Power Word: Shield quick", "and it pulses when it's ready")
    Finish(P)
    -- A new level: the list is read again on the next frame.
    table.insert(book[2].items, { name = "Psychic Scream", subName = "Rank 1", spellID = 8122, iconID = 136184 })
    Fire("PLAYER_LEVEL_UP")
    Equal(Rows(page):find("Psychic Scream", 1, true), nil, "not until the next frame")
    Tick(P)
    Equal(Rows(page), "SPELLS | [x] Power Word: Shield 4s Quick | [ ] Psychic Scream 30s Quick",
        "a new level: the new spell listed, unticked; the ticked one kept")
    Equal(select(1, P:Watchers()), 1, "still only the ticked one watched")
    -- Unlearned (talents reset): its row and its watcher go on the next
    -- frame, and its old cooldown ending says nothing.
    local old = watched["Power Word: Shield"].cooldown
    table.remove(book[2].items, 2)
    from = #timers
    Fire("SPELLS_CHANGED")
    Later(from)
    Equal(Rows(page) .. " | " .. S[page.status].text, "SPELLS | [ ] Psychic Scream 30s Quick | Nothing to pulse yet: tick some below.",
        "unlearned: its row gone on the next frame, nothing counted")
    Tick(P)
    clock = clock + 5
    Done(old)
    Equal(select(1, P:Watchers()) .. " " .. tostring(old.watch) .. " " .. tostring(P:Showing()) .. " " .. #printed, "0 nil nil 0",
        "its watcher let go on the next frame; its old cooldown ending: no pulse, no error")
    Equal(tostring(Profile("pulsePick")["Power Word: Shield"]), "true", "still ticked should it be learned again")
end


-- Two trinkets at once, or a trinket and a potion: a pulse each ---------------------------------
-- Items sharing a cooldown pulse once (every potion), but two trinkets used
-- in the same moment, or a trinket and a potion with the same start and
-- length, run their own cooldowns: each pulses, the second taking its turn.
-- A potion or healthstone in your bags is its family's row, listed once.

;(function()
    Environment()
    BlizzardFrames()
    PulseGame()
    -- Lucky Charm in the first slot and a Second Charm in the other, both with a use.
    local worn, cooldowns = { [13] = 9999, [14] = 9998 }, { [13] = { 0, 0, 1 }, [14] = { 0, 0, 1 } }
    local itemSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id)
        if id == 9998 then return "Charm", 2 end
        if id == 2455 then return "Mana Potion", 3 end
        return itemSpell(id)
    end
    _G.GetInventoryItemID = function(_, slot) return worn[slot] end
    _G.GetInventoryItemLink = function(_, slot)
        return "|cff1eff00|Hitem:" .. tostring(worn[slot]) .. "|h[" .. (slot == 13 and "Lucky Charm" or "Second Charm") .. "]|h|r"
    end
    _G.GetInventoryItemCooldown = function(_, slot)
        local c = cooldowns[slot]
        return c[1], c[2], c[3]
    end
    local tns = LoadAll({ pulse = true })
    local TP = tns.Pulse
    Tick(TP)
    itemCount[118] = 1
    tns.SetPulsePick("slot:13", true)
    tns.SetPulsePick("slot:14", true)
    tns.SetPulsePick("family:healing", true)
    TP:Apply()
    local _, watching = TP:Watchers()
    Equal(tostring(watching["slot:13"] ~= nil) .. " " .. tostring(watching["slot:14"] ~= nil) .. " " .. tostring(watching["family:healing"] ~= nil),
        "true true true", "both trinkets and Healing Potions ticked: each watched")
    -- Both trinkets used in the same moment: the same start and length.
    cooldowns[13], cooldowns[14] = { 200, 120, 1 }, { 200, 120, 1 }
    Fire("BAG_UPDATE_COOLDOWN")
    Tick(TP)
    clock = clock + 5
    Done(watching["slot:13"].cooldown)
    Done(watching["slot:14"].cooldown)
    local key, waiting = TP:Showing()
    Equal(key .. " " .. waiting .. " " .. tostring(watching["slot:13"].shared) .. " " .. tostring(watching["slot:14"].shared),
        "slot:13 1 nil nil", "two trinkets used together: each pulses, the second waiting its turn, neither sharing")
    TP:Next()
    Equal(tostring((TP:Showing())), "slot:14", "then the second trinket's own pulse")
    Finish(TP)
    -- A trinket and a potion with the same start and length: a pulse each too.
    cooldowns[13], itemCooldown = { 400, 120, 1 }, { 400, 120, true }
    Fire("BAG_UPDATE_COOLDOWN")
    Tick(TP)
    clock = clock + 5
    Done(watching["slot:13"].cooldown)
    Done(watching["family:healing"].cooldown)
    key, waiting = TP:Showing()
    Equal(key .. " " .. waiting, "slot:13 1", "a trinket and a potion with the same cooldown: the trinket now, the potion next")
    TP:Next()
    Equal(tostring((TP:Showing())), "cd:400:120", "the potion's own pulse, keyed by the cooldown potions share")
    Finish(TP)

    -- Carrying a Minor Healing Potion: Healing Potions lists it, the bag
    -- item isn't listed again (each pulse is the family's).
    local function Keys()
        local keys = {}
        for _, entry in ipairs(TP:Items()) do keys[#keys + 1] = entry.key end
        return table.concat(keys, ",")
    end
    bagItems[1] = { itemID = 118, hyperlink = "|cffffffff|Hitem:118::|h[Minor Healing Potion]|h|r", iconFileID = 888 }
    tns.Spells:Scan()
    Equal(Keys(), "slot:13,slot:14,family:healing", "a potion in your bags: once, as Healing Potions, not twice")
    Equal(tostring(tns.Spells:Find("item:118") ~= nil), "true", "though your bars can still list it from your bags")
    -- Wanted on its own, it shows: ticked (an older list), or on a bar by itself.
    tns.SetPulsePick("item:118", true)
    Equal(Keys(), "slot:13,slot:14,family:healing,item:118", "ticked on its own: listed, so it can be unticked")
    tns.SetPulsePick("item:118", false)
    tns.Bars:Assign("item:118", "cd")
    Equal(Keys(), "slot:13,slot:14,family:healing,item:118", "on a bar by itself: listed")
    tns.Bars:Assign("item:118", nil)
    Equal(Keys(), "slot:13,slot:14,family:healing", "off the bar: once again")
    -- Or on a form's own list of a bar (Swap with my form), any form.
    local profile = ForeverEnhancedCooldownManagerDB.profiles[tns.ProfileName()]
    profile.forms = { [5] = { util = { "item:118" } } }
    Equal(Keys(), "slot:13,slot:14,family:healing,item:118", "on bear form's Utility list by itself: listed")
    profile.forms = nil
    -- A class without mana has no Mana Potions row: one carried shows on its own.
    _G.UnitClass = function() return "Warrior", "WARRIOR" end
    bagItems[1] = { itemID = 2455, hyperlink = "|cffffffff|Hitem:2455::|h[Minor Mana Potion]|h|r", iconFileID = 888 }
    itemCount[2455] = 1
    tns.Spells:Scan()
    Equal(Keys(), "slot:13,slot:14,family:healing,item:2455", "a warrior's mana potion: no Mana Potions row, so its own")
    -- A profile shared with a class with mana keeps Mana Potions on the bar:
    -- the warrior's list adds it last. The potion is still its row, once.
    local cdSpells = tns.BarData("cd").spells
    cdSpells[#cdSpells + 1] = "family:mana"
    tns.Spells:Scan()
    Equal(Keys(), "slot:13,slot:14,family:healing,family:mana",
        "Mana Potions on the bar from a shared profile: a warrior's mana potion listed once, as that row")
    cdSpells[#cdSpells] = nil
    tns.Spells:Scan()
    _G.UnitClass = function() return "Druid", "DRUID" end

    -- Lucky Charm put on the Cooldowns bar from your bags before you wore
    -- it stays that item on the bar, listed beside Trinket 1. Both ticked,
    -- its cooldown pulses once, as the slot; with the slot unticked, the
    -- bar's one pulses for it.
    C_Item.IsEquippedItem = function(id) return id == worn[13] or id == worn[14] end
    cdSpells[#cdSpells + 1] = "item:9999"
    tns.Spells:Scan()
    tns.SetPulsePick("item:9999", true)
    TP:Apply()
    Equal(tostring(watching["slot:13"] ~= nil) .. " " .. tostring(watching["item:9999"] ~= nil), "true true",
        "the worn trinket ticked twice over: as Trinket 1, and as the item on your bars")
    cooldowns[13], itemCooldown = { 600, 120, 1 }, { 600, 120, true }
    Fire("BAG_UPDATE_COOLDOWN")
    Tick(TP)
    clock = clock + 5
    Done(watching["slot:13"].cooldown)
    Done(watching["item:9999"].cooldown)
    key, waiting = TP:Showing()
    Equal(key .. " " .. waiting, "slot:13 0", "one trinket, ticked twice: one pulse, the slot's")
    Finish(TP)
    tns.SetPulsePick("slot:13", false)
    TP:Apply()
    cooldowns[13], itemCooldown = { 800, 120, 1 }, { 800, 120, true }
    Fire("BAG_UPDATE_COOLDOWN")
    Tick(TP)
    clock = clock + 5
    Done(watching["item:9999"].cooldown)
    key, waiting = TP:Showing()
    Equal(tostring(key) .. " " .. waiting, "cd:800:120 0", "its slot unticked: the item on your bars pulses for it")
    Finish(TP)
    Equal(#printed, 0, "no errors from trinkets and potions")
end)()

-- Trinkets and potions too: only those with a cooldown pulse ---------------------------------------

do
    local items = FECMFrame.pages.pulse.items
    Equal(items.hint, "Your trinkets, potions, healthstones and other items with a use in your bags. Only ones with a cooldown pulse.",
        "its note says only items with a cooldown pulse")
    Equal(tostring(Wide(items.hint, "GameFontHighlightSmall") <= 2 * S[FECMFrame.note].width), "true", "in two lines of the footer at most")
end

-- Where a frame is in the window: left, top, right, bottom, y down from its
-- top left, worked out from its anchors as the game would. Text is as wide
-- as Wide says, a tick its box and label. A global: the main chunk is near
-- Lua's limit of 200 locals.
function Placed(obj, depth)
    depth = depth or 0
    assert(depth < 40, "anchors that go round in a circle")
    if obj == FECMFrame then return 0, 0, 820, 560 end
    local s = S[obj]
    local width, height = s.width, s.height
    if s.kind == "FontString" then
        if width == 0 then width = Wide(s.text, s.template) end
        height = height > 0 and height or 12
    end
    if rawget(obj, "box") and rawget(obj, "text") then width, height = 18 + Wide(S[obj.text].text, S[obj.text].template), 16 end
    if #s.points == 0 then return Placed(s.parent, depth + 1) end
    local left, top, right, bottom, cx, cy
    for _, p in ipairs(s.points) do
        local point, relative, relativePoint, x, y = p[1], s.parent, p[1], p[2] or 0, p[3] or 0
        if type(p[2]) == "table" then point, relative, relativePoint, x, y = p[1], p[2], p[3] or p[1], p[4] or 0, p[5] or 0 end
        local rl, rt, rr, rb = Placed(relative, depth + 1)
        local ax = relativePoint:find("LEFT") and rl or relativePoint:find("RIGHT") and rr or (rl + rr) / 2
        local ay = relativePoint:find("TOP") and rt or relativePoint:find("BOTTOM") and rb or (rt + rb) / 2
        ax, ay = ax + x, ay - y
        if point:find("LEFT") then left = ax elseif point:find("RIGHT") then right = ax else cx = ax end
        if point:find("TOP") then top = ay elseif point:find("BOTTOM") then bottom = ay else cy = ay end
    end
    if not left and not right then left = cx - width / 2 end
    left = left or right - width
    right = right or left + width
    if not top and not bottom then top = cy - height / 2 end
    top = top or bottom - height
    bottom = bottom or top + height
    return left, top, right, bottom
end

-- The tour box showing, against the part it outlines and the page it's on:
-- nothing when it fits, or what's wrong. The box inside the page, the part
-- outlined there, and the box clear of the outline round it.
function BoxFits(page)
    local box = FECMTour
    local o = S[box.outline].points
    local l, t = Placed(o[1][2])
    local _, _, r, b = Placed(o[2][2])
    l, t, r, b = l - 4, t - 4, r + 4, b + 4
    local bl, bt, br, bb = Placed(box)
    local pl, pt, pr, pb = Placed(page)
    local wrong = {}
    if bl < pl or bt < pt or br > pr or bb > pb then
        wrong[#wrong + 1] = ("box off the page (%g %g %g %g)"):format(bl - pl, bt - pt, br - pl, bb - pt)
    end
    if l + 4 < pl or t + 4 < pt or r - 4 > pr or b - 4 > pb then wrong[#wrong + 1] = "part off the page" end
    if bl < r and l < br and bt < b and t < bb then wrong[#wrong + 1] = "box on its part" end
    return table.concat(wrong, ", ")
end

-- What's new for the Cooldown pulse, and the ? on every page ------------------------------------
-- What's new tours an update's steps: 1.5.0's, the Cooldown pulse page's
-- four (turn it on, pick your cooldowns, Quick and Long, where it shows) and
-- the Look page's Ready glow, then 1.6.0's, the Cooldowns page's Dim on
-- cooldown and Swap your icons; never the page help's. The ? walks through
-- the page showing: every step about it, once, on it, each box on the page
-- and clear of what it points at, and changes nothing.

;(function()
    Environment()
    BlizzardFrames()
    PulseGame()
    -- A druid with Bear Form, so Swap with my form (only for a character
    -- who knows a form) and its step show.
    table.insert(book[2].items, { name = "Bear Form", spellID = 5487, iconID = 132276 })
    _G.FECMFrame, _G.FECMTour, _G.FECMNotes = nil, nil, nil
    local tns = LoadAll({ useBars = true, notesSeen = "1.4.4" })
    local Tour = tns.Tour
    local function Titles(list)
        local titles = {}
        for _, step in ipairs(list) do titles[#titles + 1] = step.title end
        return table.concat(titles, ", ")
    end
    local NEW = "Turn it on, Pick your cooldowns, Quick and Long, Where it shows, Ready glow"
    local SIX = "Dim on cooldown, Swap your icons"
    -- As 1.6.0 was released: later versions' steps weren't out yet (Tools/TestBars.lua has the newest).
    tns.Version = function() return "1.6.0" end
    local versions = {}
    for _, step in ipairs(Tour:News("1.4.4")) do versions[#versions + 1] = step.version end
    Equal(Titles(Tour:News("1.4.4")) .. " | " .. table.concat(versions, " ") .. " | " .. Titles(Tour:News(nil)),
        NEW .. ", " .. SIX .. " | 1.5.0 1.5.0 1.5.0 1.5.0 1.5.0 1.6.0 1.6.0 | " .. SIX,
        "after 1.4.4: the Cooldown pulse's four steps and Ready glow, 1.5.0's, then 1.6.0's two; by hand 1.6.0's, the newest")
    Equal(Titles(Tour:News("1.5.9")) .. " | " .. Titles(Tour:News("1.6.0")), SIX .. " | ",
        "after 1.5.9: exactly 1.6.0's two (a druid with Bear Form); after 1.6.0 nothing more")
    -- Plain and short: no em dash, none longer than the basics' steps.
    local basics, long = 0, {}
    for _, step in ipairs(Tour:News("0.9.0")) do
        local text = type(step.text) == "function" and step.text() or step.text
        if step.version == "1.0.0" then basics = math.max(basics, #text) end
    end
    for _, step in ipairs(Tour:News("1.4.4")) do
        local text = type(step.text) == "function" and step.text() or step.text
        local already = type(step.alreadyText) == "function" and step.alreadyText() or step.alreadyText
        local all = text .. " " .. step.title .. " " .. (step.try or "") .. " " .. (already or "")
        if #text > basics or all:find("\226\128\148", 1, true) or all:find("/fecm", 1, true) then long[#long + 1] = step.title end
    end
    Equal(table.concat(long, ", "), "", "each plain, no longer than the basics' steps, and never /fecm")
    -- The page help's steps are in no What's new, nor the full tour.
    local all = Titles(Tour:News("0.9.0"))
    local leaked = {}
    for _, title in ipairs({ "Missing ones greyed", "Only missing ones", "Join two into one", "Your debuffs on you", "Colours", "Height and parts",
        "Minimap button", "Help" }) do
        if all:find(title, 1, true) then leaked[#leaked + 1] = title end
    end
    Equal(table.concat(leaked, ", "), "", "no page help step in What's new, from any version")

    -- After an update from 1.4.4: What's new, then Got it tours them.
    for _, timer in ipairs(timers) do timer() end
    local notes = FECMNotes
    Equal(tostring(S[notes].shown) .. " " .. tostring(notes.autoTour), "true true", "What's new after 1.4.4, Got it going on into its tour")
    notes.done:Click()
    local w, box = FECMFrame, FECMTour
    local pulse = w.pages.pulse
    local seen = {}
    local function Step()
        return S[box.count].text .. " " .. w.selected .. " " .. S[box.title].text
    end
    Equal(Step() .. " | " .. tostring(S[box.outline].points[1][2] == pulse.master) .. " " .. BoxFits(pulse) .. "|"
        .. tostring(S[box.text].text:find("Try it: tick it.", 1, true) ~= nil), "1 of 7 pulse TURN IT ON | true |true",
        "the first: the Cooldown pulse page's on tick, the box under it on the page, asking you to tick it")
    pulse.master:Click()
    S[box].scripts.OnUpdate(box, 1)
    Equal(Step() .. " | " .. tostring(S[box.outline].points[1][2] == pulse.panel) .. " " .. BoxFits(pulse) .. "|"
        .. tostring(S[box.text].text:find("Try it: tick one.", 1, true) ~= nil), "2 of 7 pulse PICK YOUR COOLDOWNS | true |true",
        "ticked: on to the list of cooldowns, the box above it")
    box.next:Click()
    Equal(Step() .. " | " .. tostring(S[box.outline].points[1][2] == pulse.styles) .. " " .. BoxFits(pulse) .. "|"
        .. tostring(S[box.text].text:find("Try it: pick Long, then Preview.", 1, true) ~= nil), "3 of 7 pulse QUICK AND LONG | true |true",
        "then Edit and what follows it, the box beside them")
    -- The box sits over the look both styles share, clear of Edit, Size, Shows for and Sound.
    local edge = select(3, Placed(pulse.styles))
    for _, part in ipairs({ pulse.edit, pulse.slider.pulseSize, pulse.slider.pulseTime, pulse.sound }) do
        seen[#seen + 1] = tostring(select(3, Placed(part)) <= edge)
    end
    Equal(table.concat(seen, " ") .. " " .. tostring(select(1, Placed(box)) >= edge + 14), "true true true true true",
        "Edit, Size, Shows for and Sound inside the part outlined, the box past it")
    pulse.edit.buttons[2]:Click()
    pulse.previewButton:Click()
    S[box].scripts.OnUpdate(box, 1)
    Equal(Step(), "3 of 7 pulse QUICK AND LONG", "Long picked and previewed: the step stays")
    Finish(tns.Pulse)
    pulse.edit.buttons[1]:Click()
    box.next:Click()
    local o = S[box.outline].points
    Equal(Step() .. " | " .. tostring(o[1][2] == pulse.move and o[2][2] == pulse.reset) .. " " .. BoxFits(pulse) .. "|"
        .. tostring(S[box.text].text:find("Try it", 1, true)), "4 of 7 pulse WHERE IT SHOWS | true |nil",
        "then Move and Reset, the box under them, no Try it (Move puts the window away)")
    box.next:Click()
    Equal(Step() .. " | " .. tostring(S[box.outline].points[1][2] == w.readyGlow.part) .. " " .. BoxFits(w.pages.look) .. "| "
        .. S[box.next.label].text, "5 of 7 look READY GLOW | true | Next", "and Ready glow on the Look page, the last of 1.5.0's")
    -- Then 1.6.0's, on the Cooldowns page: On cooldown, its tick and Dimmed
    -- icons as one part, then Swap with my form.
    local bp = w.pages.bar
    box.next:Click()
    o = S[box.outline].points
    Equal(Step() .. " | " .. tostring(o[1][2] == bp.options.onCooldown.part and o[2][2] == bp.options.onCooldown.part) .. " "
        .. BoxFits(bp) .. "|" .. tostring(S[box.text].text:find("Try it: pick Dim.", 1, true) ~= nil) .. " " .. S[box.next.label].text,
        "6 of 7 cd DIM ON COOLDOWN | true |true Next", "then 1.6.0's Dim on cooldown, the box under the part, asking you to pick Dim")
    box.next:Click()
    local tick, editing = bp.options.swapForm, bp.options.editing
    o = S[box.outline].points
    local p = S[box].points[1]
    Equal(Step() .. " | " .. S[box.text].text .. " | " .. tostring(o[1][2] == tick and o[2][2] == tick) .. " " .. p[1] .. " "
        .. tostring(p[2] == tick) .. " " .. p[3] .. " " .. BoxFits(bp) .. "|" .. tostring(S[box.text].text:find("Try it", 1, true)) .. " "
        .. tostring(S[editing].shown) .. " " .. S[box.next.label].text,
        "7 of 7 cd SWAP YOUR ICONS | Ticked, each form gets its own icons on this bar, swapped in combat too."
        .. " Use Editing below to set up another form's without changing form. | true TOPLEFT true BOTTOMLEFT |nil false Done",
        "and Swap with my form, the last: its tick outlined, the box under it, no Try it")
    -- Ticked while it shows, Editing comes under the tick: the outline takes
    -- it in, and the box moves under it, at its right end, covering neither.
    tick:Click()
    o, p = S[box.outline].points, S[box].points[1]
    Equal(tostring(tns.Swaps("cd")) .. " " .. tostring(S[editing].shown) .. " " .. tostring(o[1][2] == tick and o[2][2] == editing)
        .. " " .. p[1] .. " " .. tostring(p[2] == editing) .. " " .. p[3] .. " " .. BoxFits(bp) .. "|"
        .. tostring(select(2, Placed(box)) >= select(4, Placed(editing)) + 14),
        "true true true TOPRIGHT true BOTTOMRIGHT |true", "ticked: Editing outlined too, the box under it at its right end")
    tick:Click()
    o, p = S[box.outline].points, S[box].points[1]
    Equal(tostring(S[editing].shown) .. " " .. tostring(o[2][2] == tick) .. " " .. p[1] .. " " .. tostring(p[2] == tick),
        "false true TOPLEFT true", "unticked: back under the tick")
    box.next:Click()
    Equal(tostring(S[box].shown) .. " " .. S[w.note].text, "false That's what's new. See it again any time from What's new, or with /ccm new.",
        "Done ends it")
    Equal(tostring(tns.Get("pulse")) .. " " .. tns.Get("readyGlow") .. " " .. tns.BarData("cd").onCooldown .. " "
        .. tostring(tns.Swaps("cd")), "true proc show false", "the tour only changed what you did yourself")
    tns.Set("pulse", false)
    tns.Pulse:Apply()

    -- The ? on every page: that page's steps only, on it, each box fitting.
    local help = w.help
    local problems, twice = {}, {}
    local function Walk(key)
        w:Select(key)
        -- Each step once: a What's new step that was page help before (Dim
        -- on cooldown, Swap your icons) is in one list only.
        local once = {}
        for _, step in ipairs(Tour:Page(key)) do
            if once[step] or once[step.title] then twice[#twice + 1] = key .. " " .. step.title end
            once[step], once[step.title] = true, true
        end
        help:Click()
        local page = w.pages[key] or w.pages.bar
        local titles, shown, outlined, count, showed = {}, {}, true, S[box.count].text, {}
        local done
        repeat
            if showed[S[box.title].text] then twice[#twice + 1] = key .. " " .. S[box.title].text .. " (shown)" end
            showed[S[box.title].text] = true
            titles[#titles + 1] = S[box.title].text
            shown[w.selected] = true
            if not (S[box.outline].shown and S[box.arrow].shown) then outlined = false end
            -- (A step pointing into the list on the left, Extra bars' + Add a
            -- bar: its box inside the window.)
            local part, inList = S[box.outline].points[1][2], false
            while part and S[part] do
                if part == w.navFrame then inList = true end
                part = S[part].parent
            end
            local wrong = BoxFits(inList and FECMFrame or page)
            if wrong ~= "" then problems[#problems + 1] = key .. " " .. S[box.title].text .. ": " .. wrong end
            done = S[box.next.label].text == "Done"
            box.next:Click()
        until done or #titles > 20
        local pages = {}
        for name in pairs(shown) do pages[#pages + 1] = name end
        table.sort(pages)
        return table.concat(titles, ", ") .. " | " .. count:match("of (%d+)") .. " | " .. table.concat(pages, ",") .. " " .. tostring(outlined)
    end
    local before = {}
    for key in pairs(tns.DEFAULTS) do before[#before + 1] = key .. "=" .. tostring(tns.Get(key)) end
    table.sort(before)
    local BAR = "ADD SPELLS, THIS BAR'S OPTIONS"
    -- (The next update's steps, 3 Dec 2026: Hide when on every bar's page,
    -- My layouts, Window size, Bar options per profile, Vertical power bar.)
    local SPELL = BAR .. ", HEALTHSTONES AND POTIONS, DIM WHEN READY, DIM ON COOLDOWN, SWAP YOUR ICONS, AN ICON'S OWN SETTINGS, EXTRA BARS,"
        .. " HIDE WHEN, MORE HIDE WHEN, IGNORE RANGE, TALENT, GLOW WHEN READY, OVER OR UNDER, GREY AT A STACK COUNT | 15" -- (1.14.1: Ignore range and Talent; then Glow when ready, 23 Dec 2026; Over or under and Grey at a stack count, the next update's, 31 Dec 2026)
    local expected = {
        cd = SPELL .. " | cd true",
        util = SPELL .. " | util true",
        buff = BAR .. ", GLOW WHEN MISSING, ONLY WHEN MISSING, AN ICON'S OWN SETTINGS, EXTRA BARS, HIDE WHEN, MORE HIDE WHEN,"
            .. " SHOW EACH PROC, TALENT, HIDE IN BGS, KEYBINDS ON BUFFS, MISSING ONES GREYED, ONLY MISSING ONES, JOIN TWO INTO ONE, YOUR DEBUFFS ON YOU"
            .. " | 16 | buff true", -- (Hide in BGs, 24 Dec 2026; Keybinds on buffs, the next update's, 26 Dec 2026)
        debuff = BAR .. ", COUNT TICKS, AN ICON'S OWN SETTINGS, EXTRA BARS, HIDE WHEN, MORE HIDE WHEN, TALENT, WATCH YOUR FOCUS,"
            .. " COOLDOWNS WHILE MISSING, MISSING ONES GREYED, JOIN TWO INTO ONE, YOUR DEBUFFS ON YOU | 13 | debuff true", -- (Watch, the next update's, 25 Dec 2026; Cooldowns while missing, 31 Dec 2026)
        look = "THE LOOK, KEYBINDS ON ICONS, FONT AND BAR TEXTURE, READY GLOW, COLOUR SWATCH, ICON DETAILS, BLOCK DESIGN,"
            .. " COLOUR FADE, VERTICAL POWER BAR, HIGHLIGHT POWER, COUNTDOWN COLOURS | 11 | look true",
        layout = "LAYOUTS, LIVE PREVIEW, ALL BARS, GROW ARROWS, MY LAYOUTS | 5 | layout true",
        cast = "CAST BAR, TICK SOUND, COLOURS, HEIGHT AND PARTS | 4 | cast true",
        general = "SWITCH YOUR BARS ON, ONE ICON EACH, WINDOW SIZE, MINIMAP BUTTON, HELP | 5 | general true",
        raid = "RAID TIMERS, SIZES, EDIT MODE | 3 | raid true",
        pulse = "TURN IT ON, PICK YOUR COOLDOWNS, QUICK AND LONG, WHERE IT SHOWS, MORE SOUNDS | 5 | pulse true", -- (More sounds, the next update's, 27 Dec 2026)
        presets = "OFFICIAL PRESETS, COMMUNITY SETUPS, HOW TO IMPORT | 3 | presets true",
    }
    local pages, wrong = {}, {}
    for key in pairs(w.nav) do pages[#pages + 1] = key end
    table.sort(pages)
    for _, key in ipairs(pages) do
        local got = Walk(key)
        if got ~= expected[key] then wrong[#wrong + 1] = key .. ": " .. got end
    end
    Equal(table.concat(pages, ",") .. " | " .. table.concat(wrong, "; "), "buff,cast,cd,debuff,general,layout,look,presets,pulse,raid,util | ",
        "every page in the list has a walkthrough of two steps or more, its own steps only, staying on it, each part outlined:"
        .. " the four bars share their page's steps, but Buffs and Debuffs skip the spell bars' Show items, When ready, On cooldown"
        .. " and Swap with your form (a druid with Bear Form)")
    Equal(table.concat(problems, "; "), "", "on every page, each box inside the page and clear of the part it points at")
    Equal(table.concat(twice, "; "), "", "no page's walkthrough has a step twice")
    local after = {}
    for key in pairs(tns.DEFAULTS) do after[#after + 1] = key .. "=" .. tostring(tns.Get(key)) end
    table.sort(after)
    Equal(table.concat(after, " "), table.concat(before, " "), "walking every page changed no setting")
    Equal(tostring(S[box].shown) .. " " .. S[w.note].text, "false That's this page. Click ? any time to see it again.",
        "Done ends each, saying where to find it again")
    -- The Cooldown pulse page's first step moves on once the pulse is ticked on.
    w:Select("pulse")
    help:Click()
    pulse.master:Click()
    S[box].scripts.OnUpdate(box, 1)
    Equal(Step(), "2 of 5 pulse PICK YOUR COOLDOWNS", "ticked on: the walkthrough moves on by itself")
    box.skip:Click()
    Equal(S[w.note].text, "Click ? any time to see it again.", "Skip tour ends it")
    pulse.master:Click()
    Equal(tostring(tns.Get("pulse")), "false", "off again")
    Equal(#printed, 0, "no errors from What's new or the walkthroughs")
end)()

-- The ? in the title bar: its place, and the bar pages sharing one page -----------------------------
-- (TestBars.lua's window is near the mock game's memory limit, so these run here.)

;(function()
    Environment()
    BlizzardFrames()
    PulseGame()
    -- A druid with Bear Form: Swap with my form's step shows (Tools/TestForms.lua: not without a form).
    table.insert(book[2].items, { name = "Bear Form", spellID = 5487, iconID = 132276 })
    _G.FECMFrame, _G.FECMTour, _G.FECMNotes = nil, nil, nil
    local hns = LoadAll({ useBars = true, notesSeen = "dev" })
    for _, timer in ipairs(timers) do timer() end
    SlashCmdList.FECM("")
    local w = FECMFrame
    local help = w.help
    -- Beside the X, in the window's own square style; the make-smaller
    -- square left of it (a player's ask, 22 Nov 2026), and the profile menu
    -- moves along for them.
    local small = w.smallButton
    local hp, sp, pp = S[help].points[1], S[small].points[1], S[w.profileButton].points[1]
    Equal(S[help.label].text .. " " .. S[help].width .. "x" .. S[help].height .. " " .. hp[1] .. " " .. tostring(hp[2] == w.close) .. " "
        .. hp[3] .. " " .. hp[4] .. " | " .. S[small].width .. "x" .. S[small].height .. " " .. sp[1] .. " " .. tostring(sp[2] == help) .. " "
        .. sp[3] .. " " .. sp[4] .. " | " .. pp[1] .. " " .. tostring(pp[2] == w.unlockAll and S[w.unlockAll].points[1][2] == small) .. " " .. pp[3] .. " " .. pp[4] .. " | "
        .. tostring(S[help].parent == w.header) .. " " .. tostring(help.hint),
        "? 22x22 RIGHT true LEFT -6 | 22x22 RIGHT true LEFT -6 | RIGHT true LEFT -8 | true nil",
        "a ? square beside the X, the make-smaller square left of it and the profile menu left of that; on hover a tooltip"
            .. " under the ? says what it does, not the footer (Tools/TestHelp.lua)")
    -- The title (large text, ten units a letter to be sure) clear of the
    -- profile menu, which starts 28 further left than before the ?, and 28
    -- more for the make-smaller square.
    local profileLeft = Placed(w.profileButton)
    Equal(tostring(1 + 12 + 26 + 8 + #"Forever Enhanced Cooldown Manager" * 10 + 20 <= profileLeft) .. " " .. profileLeft,
        "true 443", "the title clear of the profile menu, which starts at 443")
    local Tour = hns.Tour
    local box
    -- The bar showing is what a bar step talks about.
    local bp = w.pages.bar
    hns.Bars:SetOption("util", "whenReady", "dim")
    w:Select("util")
    help:Click()
    box = FECMTour
    for _ = 1, 3 do box.next:Click() end
    Equal(S[box.title].text .. " " .. tostring(S[box.text].text:find("Utility already dims its ready icons.", 1, true) ~= nil) .. " "
        .. tostring(S[box.outline].points[1][2] == bp.options.whenReady.part), "DIM WHEN READY true true",
        "on Utility, Dim when ready says Utility already dims, outlining its When ready")
    hns.Bars:SetOption("util", "whenReady", "show")
    -- Another page picked meanwhile: the outline hides; Next goes back to the
    -- walkthrough's own page, not Cooldowns.
    box.back:Click()
    w:Select("cd")
    Equal(tostring(S[box].shown) .. " " .. tostring(S[box.outline].shown) .. " " .. tostring(S[box.arrow].shown), "true false false",
        "on another bar's page, even one sharing its page, the outline and arrow hide")
    box.next:Click()
    Equal(w.selected .. " " .. S[box.title].text .. " " .. tostring(S[box.outline].shown), "util DIM WHEN READY true",
        "Next brings it back to Utility")
    -- Then On cooldown, its tick and Dimmed icons as one part, the box under
    -- them: 1.6.0's What's new step, with its Try it, in the walkthrough once.
    box.next:Click()
    do
        local part, o, p = bp.options.onCooldown.part, S[box.outline].points, S[box].points[1]
        local accent = "\n\n|cff" .. hns.Theme:Hex(hns.Theme:Accent())
        Equal(S[box.title].text .. " | " .. S[box.text].text .. " | " .. tostring(o[1][2] == part and o[2][2] == part) .. " "
            .. tostring(p[2] == part) .. " " .. p[1] .. " " .. p[3] .. " " .. tostring(S[bp.options.onCooldown].shown
            and S[bp.options.dimUnusable].shown and S[bp.options.dimOpacity].shown) .. " " .. S[box.next.label].text,
            "DIM ON COOLDOWN | Each icon can dim or hide while its spell cools down."
            .. " The tick below dims spells you can't cast, and Dimmed icons sets how dim."
            .. accent .. "Try it: pick Dim.|r | true true TOPLEFT BOTTOMLEFT true Next",
            "then On cooldown: outlining it, its tick and Dimmed icons, the box under them, asking you to pick Dim")
        -- Utility's own choice: Dim already there, it says so.
        hns.Bars:SetOption("util", "onCooldown", "dim")
        box.back:Click()
        box.next:Click()
        Equal(S[box.title].text .. " " .. tostring(S[box.text].text:find(accent .. "Utility already dims its icons on cooldown.|r", 1, true) ~= nil),
            "DIM ON COOLDOWN true", "on Utility, with Dim picked there, it says Utility already dims them")
        hns.Bars:SetOption("util", "onCooldown", "show")
    end
    -- Then the last: Swap with my form, the box under its tick.
    box.next:Click()
    do
        local tick, o, p = bp.options.swapForm, S[box.outline].points, S[box].points[1]
        Equal(S[box.title].text .. " | " .. S[box.text].text .. " | " .. tostring(o[1][2] == tick and o[2][2] == tick) .. " "
            .. tostring(p[2] == tick) .. " " .. p[1] .. " " .. p[3] .. " " .. tostring(S[tick].shown) .. " " .. S[box.next.label].text,
            "SWAP YOUR ICONS | Ticked, each form gets its own icons on this bar, swapped in combat too."
            .. " Use Editing below to set up another form's without changing form."
            .. " | true true TOPLEFT BOTTOMLEFT true Next",
            "then Swap with my form: outlining its tick, the box under it, before 1.10.0's two")
    end
    box.skip:Click()
    Equal(tostring(S[box].shown) .. " " .. S[w.note].text, "false Click ? any time to see it again.", "Skip tour ends it, saying the same")
    -- Buffs: each of its own steps points at its own part, the box hung from it.
    w:Select("buff")
    help:Click()
    -- (1.8.1's Glow when missing and 1.9.0's Only when missing point at the
    -- list, after the options; 1.10.0's two at the tray and, in the list on
    -- the left, + Add a bar under Buffs, or Buffs' own row while that waits
    -- for a spell.)
    local plus = w.navPlus.buff
    -- (The next update's Hide when, at its button, after Extra bars.)
    local parts = { bp.listPanel, bp.optionsArea, bp.listPanel, bp.listPanel, bp.tray, plus:IsShown() and plus or w.nav.buff,
        bp.hideWhen, bp.hideWhen, bp.tray, bp.tray, bp.tray, bp.optionsArea.ticks.debuffKeys, bp.options.showMissing, bp.options.onlyMissing, bp.tray, bp.options.showSelf }
    -- (1.14.1's Show each proc and Talent, at the tray, after Hide when: 23 Dec 2026.)
    local right = 0
    for i, part in ipairs(parts) do
        local o, p = S[box.outline].points, S[box].points[1]
        if o[1][2] == part and o[2][2] == part and p[2] == part and S[part].shown then right = right + 1 end
        if i == 6 then
            Equal(S[box.title].text .. " | " .. S[box.text].text .. " | " .. p[1] .. " " .. p[3], "EXTRA BARS | Once this bar has a spell,"
                .. " + Add a bar on the left adds another bar like it, with its own spells, options and Layout row."
                .. " | TOPLEFT TOPRIGHT", "1.10.0's Extra bars, in the list on the left, the box beside it")
        elseif i == 3 then
            Equal(S[box.title].text, "GLOW WHEN MISSING", "1.8.1's Glow when missing, on the list")
        elseif i == 4 then
            Equal(S[box.title].text .. " | " .. S[box.text].text, "ONLY WHEN MISSING | Tick Only when missing beside a buff in this list"
                .. " and its icon shows only while that buff is missing, so you see what to cast again.",
                "1.9.0's Only when missing, on the list too")
        elseif i == 7 then
            Equal(S[box.title].text, "HIDE WHEN", "the next update's Hide when, at its button")
        elseif i == 8 then
            Equal(S[box.title].text, "MORE HIDE WHEN", "the next update's two new Hide when ticks, at the same button")
        elseif i == 9 then
            Equal(S[box.title].text, "SHOW EACH PROC", "1.14.1's Show each proc, at the tray")
        elseif i == 10 then
            Equal(S[box.title].text, "TALENT", "1.14.1's Talent, at the tray")
        elseif i == 11 then
            Equal(S[box.title].text, "HIDE IN BGS", "the next update's Hide in BGs, at the tray")
        elseif i == 12 then
            Equal(S[box.title].text, "KEYBINDS ON BUFFS", "the next update's Keybinds on buffs, at its tick")
        elseif i == 13 then
            Equal(S[box.text].text, "Ticked, each buff keeps its spot, greyed while it's missing from you. Unticked, only the ones up show, in one row.",
                "the Buffs bar's missing ones: from you")
        elseif i == 14 then
            Equal(S[box.title].text .. " | " .. S[box.text].text, "ONLY MISSING ONES | Ticked, a buff shows only while it's not on you,"
                .. " so you see what to cast again. Changes in a fight show once it ends.",
                "then Only show missing, in plain words, with its in-combat limit")
        elseif i == 16 then
            Equal(S[box.text].text, "Shows debuffs you put on yourself, like Weakened Soul or Recently Bandaged, after your buffs."
                .. " Not with missing buffs greyed or Only show missing.", "the Buffs bar's debuffs on you: not with either")
        end
        box.next:Click()
    end
    Equal(right, 16, "every Buffs step outlines its own part, there to see, the box hung from it")
    -- Look: 1.9.0's four each outline their own part (the colour's swatch,
    -- Icon details, the designs, Colour fade), the box hung from it.
    w:Select("look")
    help:Click()
    for _ = 1, 4 do box.next:Click() end
    local lookParts = { { "COLOUR SWATCH", w.barColour }, { "ICON DETAILS", w.iconDetails }, { "BLOCK DESIGN", w.barDesign },
        { "COLOUR FADE", w.colourFade } }
    local lookRight = {}
    for _, want in ipairs(lookParts) do
        local o, p = S[box.outline].points, S[box].points[1]
        lookRight[#lookRight + 1] = S[box.title].text .. " " .. tostring(o[1][2] == want[2] and o[2][2] == want[2] and p[2] == want[2]
            and S[want[2]].shown and BoxFits(w.pages.look) == "")
        box.next:Click()
    end
    Equal(table.concat(lookRight, ", "), "COLOUR SWATCH true, ICON DETAILS true, BLOCK DESIGN true, COLOUR FADE true",
        "on the Look page, 1.9.0's steps each outline their own part, the box hung from it, inside the page and clear of it")
    w:Select("debuff")
    help:Click()
    -- Past Add spells, This bar's options, 1.8.1's Count ticks, 1.10.0's two, 1.11.0's Hide when, More Hide when, 1.14.1's Talent
    -- and the next update's Watch your focus and Cooldowns while missing.
    for _ = 1, 10 do box.next:Click() end
    Equal(S[box.text].text, "Ticked, each debuff keeps its spot, greyed while it's missing from your target."
        .. " Unticked, only the ones up show, in one row.", "the Debuffs bar's: from your target")
    -- Its own Your debuffs on you, at the end of the bar.
    for _ = 1, 2 do box.next:Click() end
    local o = S[box.outline].points
    Equal(S[box.title].text .. " | " .. S[box.text].text .. " | " .. tostring(o[1][2] == bp.options.showSelf and S[bp.options.showSelf].shown),
        "YOUR DEBUFFS ON YOU | Shows debuffs you put on yourself, like Weakened Soul or Recently Bandaged, at the end of this bar."
        .. " Not with missing debuffs greyed. | true", "the Debuffs bar's debuffs on you: at the end of the bar, outlining its tick")
    box.skip:Click()
    -- Cast bar's Colours: the box under both rows, clear of the chosen
    -- colours' names (Blizzard's gold, Silver) that the step talks about.
    w:Select("cast")
    help:Click()
    -- Past Tick sound (1.9.1), second on the page.
    for _ = 1, 2 do box.next:Click() end
    local cp = w.pages.cast
    local function Clear(a, b)
        local al, at, ar, ab = Placed(a)
        local bl, bt, br, bb = Placed(b)
        return not (al < br and bl < ar and at < bb and bt < ab)
    end
    Equal(S[box.title].text .. " " .. S[cp.chosen].text .. ", " .. S[cp.swingChosen].text .. " " .. tostring(Clear(box, cp.chosen)) .. " "
        .. tostring(Clear(box, cp.swingChosen)) .. " " .. S[box].points[1][1] .. " " .. S[box].points[1][3] .. " " .. BoxFits(cp) .. "|",
        "COLOURS Blizzard's gold, Silver true true TOPLEFT BOTTOMLEFT |", "Colours: the box under the rows, clear of the chosen colours' names")
    box.skip:Click()

    -- Over the profile menu: a word on it in the footer, no walkthrough.
    w:Select("look")
    w.profileButton:Click()
    help:Click()
    Equal(tostring(S[box].shown) .. " " .. tostring(S[w.profilePanel].shown) .. " " .. S[w.note].text,
        "false true Click a profile or role to use it, right-click a role to save. Share or Import as text.",
        "with the profile menu open, the footer explains it (Share and Import too) and the menu stays")
    w.profileButton:Click()
    -- A page with nothing to walk through: the footer says so.
    local start = Tour.StartPage
    Tour.StartPage = function() return false end
    help:Click()
    Equal(tostring(S[box].shown) .. " " .. S[w.note].text,
        "false Nothing to walk through here yet. Hover over anything and this line says what it does.", "nothing to show: a word in the footer")
    Tour.StartPage = start
    Equal(#Tour:Page("nowhere") .. " " .. tostring(Tour:StartPage("nowhere")) .. " " .. tostring(S[box].shown), "0 false false",
        "a page with no steps starts nothing")
    -- The full tour is still the nine basics.
    SlashCmdList.FECM("tour")
    Equal(S[box.count].text .. " " .. S[box.title].text, "1 of 9 THE MENU", "the full tour is still the nine basics")
    box.skip:Click()
    Equal(#printed, 0, "no errors from the walkthroughs")
end)()

-- Ready glow: how a ready reactive ability shows on your own bars ---------------------------------
-- Picked at the foot of the Look page, right of the window's accent:
-- Blizzard's proc glow (the default) or a plain gold edge. A look, so no
-- Needs testing. Every icon changes at once, and it's kept over a reload.
-- Without Blizzard's template, both are the edge. Your bars read the game's
-- cooldowns here, so the pulse's sealed ones (PulseGame) stay out.

;(function()
    Environment()
    BlizzardFrames()
    _G.FECMFrame, _G.FECMTour, _G.FECMNotes = nil, nil, nil
    local gns = LoadAll({ useBars = true, notesSeen = "dev" })
    for _, timer in ipairs(timers) do timer() end
    local B = gns.Bars
    B:Assign("Overpower", "cd")
    usable[7384] = true
    B:RefreshAll()
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("look")
    local glow, icon = w.readyGlow, B:Get("cd").icons[1]
    local labels = {}
    for _, button in ipairs(glow.buttons) do labels[#labels + 1] = S[button.label].text end
    Equal(S[glow.label].text .. " | " .. table.concat(labels, ", ") .. " | " .. glow.selected .. " " .. tostring(S[glow].shown),
        "Ready glow | Proc glow, Gold edge, Off | proc true", "Ready glow: Proc glow, Gold edge and Off, Proc glow picked")
    -- At the foot, level with the accent and right of it, inside the page;
    -- its label clear of the choices and of the accent's name, each name
    -- inside its button.
    local gp, lp, pp = S[glow].points[1], S[glow.label].points[1], S[glow.part].points[1]
    local accent = S[w.swatches[#w.swatches]].points[1]
    Equal(gp[1] .. " " .. gp[2] .. " " .. gp[3] .. " | " .. lp[1] .. " " .. lp[3] .. " | " .. pp[1] .. " " .. pp[2] .. " " .. pp[3] .. " "
        .. S[glow.part].width .. " | " .. accent[1] .. " " .. accent[3], "BOTTOMRIGHT -16 14 | BOTTOMRIGHT 18 | BOTTOMRIGHT -16 14 290 | BOTTOMLEFT 14",
        "at the foot's right, level with the accent's swatches and label; one part round label and choices for the tour")
    local page = w.pages.look
    local l = Placed(page)
    local labelLeft, _, labelRight = Placed(glow.label)
    local pillsLeft, _, pillsRight = Placed(glow)
    local partLeft = Placed(glow.part)
    local chosenRight = l + 126 + #gns.ACCENT_KEYS * 26 + 2 + Wide("Orange", "GameFontHighlightSmall")
    Equal(tostring(labelRight + 10 <= pillsLeft) .. " " .. tostring(labelLeft >= chosenRight + 20) .. " " .. tostring(partLeft <= labelLeft) .. " "
        .. tostring(pillsRight <= l + 638 - 16) .. " " .. tostring(Wide("Proc glow", "GameFontHighlightSmall") + 4 <= S[glow.buttons[1]].width),
        "true true true true true", "the label before the choices and clear of the accent's name, inside the part and the page; each name inside its button")
    local notes = {}
    for _, button in ipairs(glow.buttons) do notes[#notes + 1] = button.hint end
    Equal(table.concat(notes, " | "), "Blizzard's proc glow, as on your action bars, round a ready ability like Overpower"
        .. " on your own bars. | A plain gold edge inside the icon of a ready ability like Overpower, on your own bars."
        .. " | No ready glow on your own bars. Glow while active and Glow for more procs still show.",
        "each choice says what it is, with no Needs testing (a look, not a gameplay feature), naming abilities as examples only")
    -- Each in two lines of the footer at most.
    local fits = true
    for _, note in ipairs(notes) do fits = fits and Wide(note, "GameFontHighlightSmall") <= 2 * S[w.note].width end
    Equal(tostring(fits), "true", "each choice's note fits two lines of the footer")
    -- Picked: saved, every icon at once, the lit one staying lit.
    local proc = icon.glow
    glow.buttons[2]:Click()
    Equal(gns.Get("readyGlow") .. " " .. glow.selected .. " " .. tostring(icon.glow ~= proc and icon.glow.proc == nil) .. " "
        .. tostring(S[icon.glow].shown) .. " " .. tostring(S[proc].shown), "edge edge true true false",
        "Gold edge picked: the ready Overpower shows the edge at once, Blizzard's glow put out")
    -- Off (a player's ask, 8 Dec 2026): the ready Overpower doesn't glow at all.
    glow.buttons[3]:Click()
    B:RefreshAll()
    Equal(gns.Get("readyGlow") .. " " .. glow.selected .. " " .. tostring(S[icon.glow].shown), "off off false",
        "Off picked: no ready glow on the ready Overpower")
    glow.buttons[2]:Click()
    B:RefreshAll()
    Equal(tostring(S[icon.glow].shown), "true", "Gold edge again: lit again")
    -- Kept over a reload; anything else saved reads as Proc glow.
    local saved = ForeverEnhancedCooldownManagerDB
    Environment(true)
    BlizzardFrames()
    gns = LoadAll(saved)
    usable[7384] = true
    gns.Bars:RefreshAll()
    local again = gns.Bars:Get("cd").icons[1]
    Equal(gns.Get("readyGlow") .. " " .. tostring(again.glow.proc) .. " " .. tostring(S[again.glow].shown) .. " " .. tostring(again.glows.proc),
        "edge nil true nil", "kept over a reload: the edge from the start, Blizzard's never even made")
    saved.readyGlow = "sparkles"
    Environment(true)
    BlizzardFrames()
    gns = LoadAll(saved)
    usable[7384] = true
    gns.Bars:RefreshAll()
    Equal(gns.Get("readyGlow") .. " " .. tostring(gns.Bars:Get("cd").icons[1].glow.proc), "proc true", "anything else saved: Proc glow")

    -- Without Blizzard's template, both choices use the edge, made once.
    Environment()
    BlizzardFrames()
    local create = _G.CreateFrame
    local tried = 0
    _G.CreateFrame = function(kind, name, parent, template)
        if template == "ActionButtonSpellAlertTemplate" then
            tried = tried + 1
            error("no such template")
        end
        return create(kind, name, parent, template)
    end
    gns = LoadAll({ useBars = true })
    gns.Bars:Assign("Overpower", "cd")
    usable[7384] = true
    gns.Bars:RefreshAll()
    local bare = gns.Bars:Get("cd").icons[1]
    local fallback = bare.glow
    Equal(tostring(fallback.proc) .. " " .. tostring(S[fallback].shown) .. " " .. tostring(bare.glows.proc == fallback) .. " " .. tried,
        "nil true true 1", "no template: the plain edge, lit, standing in for Proc glow")
    gns.Set("readyGlow", "edge")
    gns.Bars:ApplyGlow()
    gns.Set("readyGlow", "proc")
    gns.Bars:ApplyGlow()
    Equal(tostring(bare.glow == fallback) .. " " .. tostring(S[fallback].shown) .. " " .. tried, "true true 1",
        "either choice: the same edge, still lit, the template not tried again")
    usable[7384] = nil
    Equal(#printed, 0, "no errors from the ready glow")
end)()

-- Forever Enhanced Cooldown Pulse beside it: one pulse at a time --------------------------------------
-- That addon is this pulse on its own. With both installed only one pulses:
-- whichever is on keeps it, the other's tick greyed out with a note saying
-- where it runs and how to swap; with both saved as on, this one wins. Both
-- join one shared table, ForeverPulseLink, and tell each other when their
-- ticks change, so nothing needs a reload. That addon is stood in for here
-- (on the link at rank 1, its tick settable), and run as its own Link.lua
-- when it's beside this one.

;(function()
    local MANAGER, PULSE = "ForeverEnhancedCooldownManager", "ForeverEnhancedCooldownPulse"
    local NOTE = "Cooldown pulse is on in Forever Enhanced Cooldown Pulse. Turn it off there to use this one."
    local RUNNING = "Running in Forever Enhanced Cooldown Pulse instead."
    local ABOUT = "A big icon in the middle of your screen the moment a cooldown is ready, in a fight too. It never takes the mouse."
    local OFF = "Off. Tick the box below to start."
    local ON = "2 cooldowns pulse when they're ready."
    -- Forever Enhanced Cooldown Pulse, stood in for: its tick, and how often it's told something changed.
    local function Other(on)
        local other = { on = on, told = 0 }
        other.owner = { name = "Forever Enhanced Cooldown Pulse", rank = 1,
            IsOn = function() return other.on end,
            Refresh = function() other.told = other.told + 1 end }
        return other
    end
    local function Join(other) ForeverPulseLink:Register(PULSE, other.owner) end
    -- Its tick clicked: saved, then the others told.
    local function Flip(other, on)
        other.on = on
        ForeverPulseLink:Notify(PULSE)
    end
    -- A login with these settings and the link as left (nil: none yet),
    -- Barkskin and Bash ticked, the window open on the page.
    local function Start(saved, link)
        Environment()
        BlizzardFrames()
        PulseGame()
        _G.FECMFrame, _G.FECMTour, _G.FECMNotes = nil, nil, nil
        _G.ForeverPulseLink = link
        local lns = LoadAll(saved)
        Tick(lns.Pulse)
        lns.SetPulsePick("Barkskin", true)
        lns.SetPulsePick("Bash", true)
        lns.Pulse:Apply()
        lns.ShowWindow()
        FECMFrame:Select("pulse")
        return lns, FECMFrame.pages.pulse
    end
    -- The tick (ticked, usable, alpha), the title row, and how many cooldowns are watched.
    local function State(lns, page)
        return tostring(page.master.checked) .. " " .. tostring(page.master.usable) .. " " .. S[page.master].alpha .. " | "
            .. S[page.status].text .. " | " .. (lns.Pulse:Watchers())
    end
    local function Runner() return tostring((ForeverPulseLink:Runner())) end
    -- A watched cooldown done, past the quiet after logging in: what pulses.
    local function Ready(lns, key)
        clock = clock + 5
        local _, list = lns.Pulse:Watchers()
        if list[key] then Done(list[key].cooldown) end
        local showing = tostring((lns.Pulse:Showing()))
        Finish(lns.Pulse)
        return showing
    end

    -- Absent: the pulse runs here, as ever.
    local lns, page = Start({ pulse = true }, nil)
    local link = ForeverPulseLink
    local entry, joined = link.owners[MANAGER], 0
    for _ in pairs(link.owners) do joined = joined + 1 end
    Equal(State(lns, page), "true true 1 | " .. ON .. " | 2", "no Forever Enhanced Cooldown Pulse: the pulse runs here, its tick free")
    Equal(link.version .. " " .. joined .. " " .. entry.name .. " " .. entry.rank .. " " .. tostring(entry.IsOn()) .. " " .. Runner(),
        "1 1 Forever Enhanced Cooldown Manager 2 true " .. MANAGER, "on the link by its folder name, with its title, rank 2 and its tick")
    Equal(tostring(lns.Pulse:Elsewhere()) .. " " .. tostring(lns.Pulse:Note()) .. " | " .. Note(page.master), "nil nil | " .. ABOUT,
        "its tick says what it does")
    Equal(Ready(lns, "Barkskin"), "Barkskin", "a cooldown done pulses")
    local added = {}
    for _, name in ipairs(ADDED_GLOBALS) do
        -- Its saved settings, and its API for other addons (ForeverEnhancedCooldownManagerAPI, RaidTimers.lua).
        -- And its key binding's names, which the game reads by these exact names (Bindings.xml, 23 Dec 2026).
        if not (name:match("^FECM") or name:match("^SLASH_FECM%d$") or name:match("^ForeverEnhancedCooldownManager%u%u")
            or name:match("^BINDING_HEADER_FECM$") or name:match("^BINDING_NAME_FECM_")) then
            added[#added + 1] = name
        end
    end
    table.sort(added)
    Equal(#ADDED_GLOBALS > 5 and table.concat(added, ","), "ForeverPulseLink,SquirtVersions",
        "in the game's global space, only the addon's own names, the link and the shared update notices (each one table, made"
        .. " by whichever addon loads first): none to clash with Forever Enhanced Cooldown Pulse's")

    -- Present and on, this one off: it joins while the window is open, and this tick greys out at once.
    lns, page = Start({ pulse = false }, nil)
    Equal(State(lns, page), "false true 1 | " .. OFF .. " | 0", "off on its own: its tick free")
    local other = Other(true)
    Join(other)
    Equal(State(lns, page) .. " | " .. Runner(), "false false 0.35 | " .. RUNNING .. " | 0 | " .. PULSE,
        "Forever Enhanced Cooldown Pulse joins with its pulse on: it runs there, this tick greys out at once, the title row says so")
    Equal(Note(page.master) .. " | " .. tostring(Last(page.master, "SetEnabled")) .. " " .. tostring(Last(page.master, "SetMotionScriptsWhileDisabled")),
        NOTE .. " | false true", "unclickable, its hover note saying where the pulse runs and how to swap")
    local told = other.told
    page.master:Click()
    Equal(tostring(lns.Get("pulse")) .. " " .. tostring(page.master.checked) .. " " .. (other.told - told) .. " " .. (lns.Pulse:Watchers()),
        "false false 0 0", "clicked anyway: nothing changes, nothing is told, nothing watched")
    local footer = S[FECMFrame.note]
    Equal(tostring(Wide(NOTE, footer.template) <= 2 * footer.width), "true", "the note fits two lines of the footer")
    -- The ? walks the page: its first step says where the pulse runs, and that there's nothing to do here.
    local basics = 0
    for _, step in ipairs(lns.Tour:News("0.9.0")) do
        local text = type(step.text) == "function" and step.text() or step.text
        if step.version == "1.0.0" then basics = math.max(basics, #text) end
    end
    FECMFrame.help:Click()
    local box = FECMTour
    local said = S[box.text].text
    local step = "Cooldown pulse is on in Forever Enhanced Cooldown Pulse. Turn it off there to use this one."
    Equal(S[box.title].text .. " | " .. tostring(said:find(step, 1, true) == 1) .. " "
        .. tostring(said:find("Nothing to do here while it runs there.", 1, true) ~= nil) .. " " .. tostring(#step <= basics) .. " "
        .. tostring(step:find("\226\128\148", 1, true)) .. " | " .. BoxFits(page), "TURN IT ON | true true true nil | ",
        "the ? on the page: Turn it on says it runs there, nothing to do here, plain and short, its box on the page")
    box.skip:Click()

    -- Toggled there, live: greyed and freed at once, no reload.
    Flip(other, false)
    Equal(State(lns, page) .. " | " .. Runner(), "false true 1 | " .. OFF .. " | 0 | nil", "turned off there: this tick free again at once")
    Flip(other, true)
    Equal(State(lns, page), "false false 0.35 | " .. RUNNING .. " | 0", "and on again: greyed again at once")
    Flip(other, false)

    -- Present and off: this tick is free, and clicking it tells that addon at once.
    told = other.told
    page.master:Click()
    Equal((other.told - told) .. " | " .. State(lns, page) .. " | " .. Runner(), "1 | true true 1 | " .. ON .. " | 2 | " .. MANAGER,
        "ticked on here: Forever Enhanced Cooldown Pulse is told at once, and the pulse runs here")
    Equal(Ready(lns, "Bash"), "Bash", "and pulses here")
    -- On here, then on there too: this one keeps it.
    Flip(other, true)
    Equal(State(lns, page) .. " | " .. Runner(), "true true 1 | " .. ON .. " | 2 | " .. MANAGER,
        "turned on there while this one is on: this one keeps it, its tick free")
    Equal(Ready(lns, "Barkskin"), "Barkskin", "and still pulses here")
    page.master:Click()
    Equal(State(lns, page) .. " | " .. Runner() .. " " .. tostring(lns.Get("pulse")), "false false 0.35 | " .. RUNNING .. " | 0 | " .. PULSE .. " false",
        "turned off here: it runs there, and this tick greys out")
    Equal(Ready(lns, "Barkskin"), "nil", "a cooldown done now pulses only there, never here too")

    -- Both saved as on (a player with both, or one updating from 1.5.0): this one wins, whichever loads first.
    other = Other(true)
    lns, page = Start({ pulse = true }, { owners = { [PULSE] = other.owner } })
    Equal(other.told .. " | " .. State(lns, page) .. " | " .. Runner(), "1 | true true 1 | " .. ON .. " | 2 | " .. MANAGER,
        "that addon's link made first: this one joins it and is heard; both on, this one wins, its tick free")
    Equal(Ready(lns, "Barkskin"), "Barkskin", "and it pulses here")
    other = Other(true)
    lns, page = Start({ pulse = true }, nil)
    Join(other)
    Equal(State(lns, page) .. " | " .. Runner(), "true true 1 | " .. ON .. " | 2 | " .. MANAGER, "that one joining after: this one still wins")
    told = other.told
    page.master:Click()
    Equal((other.told - told) .. " | " .. State(lns, page) .. " | " .. Runner(), "1 | false false 0.35 | " .. RUNNING .. " | 0 | " .. PULSE,
        "turned off here: that one is told and takes over, and this tick greys out")
    Flip(other, false)
    Equal(State(lns, page) .. " | " .. tostring(lns.Get("pulse")), "false true 1 | " .. OFF .. " | 0 | false",
        "turned off there too: this tick free again, still off")

    -- One whose calls fail breaks nothing here; a link a newer version left keeps its own code.
    lns, page = Start({ pulse = false }, nil)
    ForeverPulseLink:Register(PULSE, { name = "Broken", rank = 5, IsOn = function() error("broken") end,
        Refresh = function() error("broken") end })
    Equal(State(lns, page), "false true 1 | " .. OFF .. " | 0", "an addon whose calls fail counts as off: this tick free")
    page.master:Click()
    Equal(State(lns, page) .. " | " .. #printed, "true true 1 | " .. ON .. " | 2 | 0", "ticked: the pulse runs here, the failing call passed over")
    local calls = {}
    local newer = { version = 2, owners = {} }
    function newer:Register(key, owner)
        calls[#calls + 1] = "Register " .. key
        self.owners[key] = owner
    end
    function newer:Notify(from) calls[#calls + 1] = "Notify " .. from end
    function newer:Runner() return nil end
    local functions = { newer.Register, newer.Notify, newer.Runner }
    lns, page = Start({ pulse = false }, newer)
    page.master:Click()
    Equal(tostring(ForeverPulseLink == newer) .. " " .. newer.version .. " "
        .. tostring(newer.Register == functions[1] and newer.Notify == functions[2] and newer.Runner == functions[3]) .. " | "
        .. table.concat(calls, ", "), "true 2 true | Register " .. MANAGER .. ", Notify " .. MANAGER,
        "a link from a newer version: kept, its own code used to join and to tell")
    Equal(State(lns, page), "true true 1 | " .. ON .. " | 2", "its Runner naming none: ticked on, the pulse runs here")
    lns, page = Start({ pulse = true }, "left over")
    Equal(type(ForeverPulseLink) .. " " .. tostring(ForeverPulseLink.owners[MANAGER] ~= nil) .. " | " .. State(lns, page),
        "table true | true true 1 | " .. ON .. " | 2", "something else under its name: a link made in its place")

    -- The real thing, when it's beside this addon: its Link.lua, run as its own,
    -- after its Locale.lua (first in its .toc: the note's words, ns.L, since 1.0.5).
    local chunk = loadfile("../ForeverEnhancedCooldownPulse/Link.lua")
    local words = loadfile("../ForeverEnhancedCooldownPulse/Locale.lua")
    if chunk then
        lns, page = Start({ pulse = true }, nil)
        local theirs = { TITLE = "Forever Enhanced Cooldown Pulse", on = true }
        function theirs.Get(key) if key == "pulse" then return theirs.on end end
        if words then words(PULSE, theirs) end
        chunk(PULSE, theirs)
        theirs.Link:Start()
        local L = theirs.Link
        local function Theirs() return tostring(L:Runs()) .. " " .. tostring(L:Note()) .. " " .. tostring(S[L.watcher].shown) end
        Equal(State(lns, page) .. " | " .. Theirs(), "true true 1 | " .. ON .. " | 2 | false Cooldown pulse is on in Forever Enhanced"
            .. " Cooldown Manager. Turn it off there to use this one. false",
            "its own Link.lua, both on: this one runs; there, it waits with the note, never reading this one's settings")
        page.master:Click()
        Equal(State(lns, page) .. " | " .. Theirs(), "false false 0.35 | " .. RUNNING .. " | 0 | true nil false",
            "turned off here: it runs there at once, this tick greyed")
        theirs.on = false
        L:Changed()
        Equal(State(lns, page) .. " | " .. Theirs(), "false true 1 | " .. OFF .. " | 0 | false nil false", "turned off there: this tick free")
        page.master:Click()
        theirs.on = true
        L:Changed()
        Equal(State(lns, page) .. " | " .. Theirs(), "true true 1 | " .. ON .. " | 2 | false Cooldown pulse is on in Forever Enhanced"
            .. " Cooldown Manager. Turn it off there to use this one. false", "both on again: this one keeps it")
        Equal(Ready(lns, "Bash"), "Bash", "and pulses here")
    else
        io.write("Forever Enhanced Cooldown Pulse isn't beside this addon: its own Link.lua not run.\n")
    end
    _G.ForeverPulseLink = nil
    Equal(#printed, 0, "no errors beside Forever Enhanced Cooldown Pulse")
end)()

-- Names Blizzard's notes gave for launch: which one your game uses depends on
-- its build and hotfixes, so a tick and Long go to whichever your spellbook
-- shows, either way, and the spell still pulses.
;(function()
    local function Login(name, id, saved, asked)
        Environment()
        BlizzardFrames()
        PulseGame()
        _G.GetSpellBaseCooldown = asked
        _G.FECMFrame, _G.FECMTour, _G.FECMNotes = nil, nil, nil
        table.insert(book[1].items, { name = name, spellID = id, iconID = 1 })
        local lns = LoadAll({ notesSeen = "dev", helpSeen = true, pulse = true, chars = { [character.guid] = "Mine" },
            profiles = { Mine = { pulsePick = { [saved] = true }, pulseStyle = { [saved] = "long" } } } })
        Tick(lns.Pulse)
        return lns
    end
    local function Row(lns, name)
        local _, watchers = lns.Pulse:Watchers()
        for _, row in ipairs(lns.Pulse:Spells()) do
            if row.name == name then
                return string.format("%s %g %s %s", tostring(row.on), row.base, lns.Pulse:StyleOf(row.key), tostring(watchers[row.key] ~= nil))
            end
        end
        return "not listed"
    end
    Equal(Row(Login("Lightning Mastery", 16166, "Elemental Mastery"), "Lightning Mastery"), "true 120 long true", "saved by the old name, the game on the new")
    Equal(Row(Login("Elemental Mastery", 16166, "Lightning Mastery"), "Elemental Mastery"), "true 120 long true", "saved by the new name, the game on the old")
    Equal(Row(Login("Totemic Call", 437009, "Totemic Projection"), "Totemic Call"), "true 30 long true", "the same ID under the new name")
    Equal(Row(Login("Totemic Projection", 437009, "Totemic Call"), "Totemic Projection"), "true 30 long true", "and the other way")
    local function Asked(id) return id == 1999999 and 30000 or 0 end
    Equal(Row(Login("Totemic Call", 1999999, "Totemic Projection", Asked), "Totemic Call"), "true 30 long true", "a new ID: by its name, its cooldown asked of the game")
    _G.GetSpellBaseCooldown = nil
    Equal(#printed, 0, "no errors from the names that go either way")
end)()

-- Procs: a pulse the moment one lands ---------------------------------------------------------------
-- Procs too lists your class's procs to tick, each Quick or Long. Your buffs are secret in a fight and the addon never reads one:
-- the game's own aura container gets a slot per proc ticked, told its
-- buff's IDs out of a fight, whose icon is the pulse's look, every texture
-- see-through, with one animation group handed over for the game to play as
-- the icon comes into sight. The mock container does as the game does: it
-- plays a handed group as its icon comes into sight and stops it as it
-- goes, counting each play, and refuses a handed texture's alpha after.

;(function()
    local ran = 0 -- the timers run so far (Pass)
    -- A mage logged in with these settings, the window open on the page.
    -- shown: how the game takes a handed animation (Environment's
    -- ShownAnimations); bare: a game without the containers.
    local function Mage(saved, shown, bare)
        Environment()
        ran = 0
        BlizzardFrames()
        PulseGame()
        ShownAnimations = shown
        if bare then _G.CustomAuraContainerSlotDefaultOptions = nil end
        _G.UnitClass = function() return "Mage", "MAGE" end
        _G.FECMFrame, _G.FECMTour, _G.FECMNotes, _G.ForeverPulseLink = nil, nil, nil, nil
        local lns = LoadAll(saved)
        Tick(lns.Pulse)
        lns.ShowWindow()
        FECMFrame:Select("pulse")
        return lns, FECMFrame.pages.pulse
    end
    -- The pulse's container: the one with proc slots.
    local function Box()
        for _, box in ipairs(containers) do
            if S[box].slots and S[box].slots.p1 then return box end
        end
    end
    -- The page's proc rows: ticked or not, name, key, icon and style.
    local function Procs(page)
        local out = {}
        for _, row in ipairs(page.rows) do
            if S[row].shown and row.proc then
                out[#out + 1] = (row.check.checked and "[x] " or "[ ] ") .. S[row.name].text .. " " .. row.key .. " "
                    .. tostring(S[row.icon].texture) .. " " .. (row.style.selected == "long" and "Long" or "Quick")
            end
        end
        return table.concat(out, " | ")
    end
    -- What a slot was told: its filter, on or off, and its buff IDs (any other filter named).
    local function Told(slot)
        if not slot then return "no slot" end
        local ids, other = {}, {}
        for key, value in pairs(slot.filters or {}) do
            if key == "includeSpellIDs" then
                for id in pairs(value) do ids[#ids + 1] = id end
            else
                other[#other + 1] = key
            end
        end
        table.sort(ids)
        return slot.filter .. " " .. tostring(slot.enabled) .. " " .. table.concat(ids, ",") .. (#other > 0 and (" +" .. table.concat(other, ",")) or "")
    end
    -- A texture's animations in the group: each fade's from, to, start and
    -- length, then the grow's sizes, start, length, easing and middle (each
    -- number to three places, trailing zeros off).
    local function N(v) return (("%.3f"):format(v):gsub("%.?0+$", "")) end
    local function Fades(group, target)
        local out = {}
        for _, anim in ipairs({ group:GetAnimations() }) do
            if anim:GetTarget() == target then
                if S[anim].kind == "Alpha" then
                    out[#out + 1] = N(Last(anim, "SetFromAlpha")) .. ">" .. N(Last(anim, "SetToAlpha")) .. " @" .. N(Last(anim, "SetStartDelay"))
                        .. " for " .. N(Last(anim, "SetDuration"))
                else
                    local origin = S[anim].last.SetOrigin
                    out[#out + 1] = S[anim].kind .. " grow " .. N(Last(anim, "SetScaleFrom")) .. ">" .. N(Last(anim, "SetScaleTo")) .. " @"
                        .. N(Last(anim, "SetStartDelay")) .. " for " .. N(Last(anim, "SetDuration")) .. " " .. tostring(Last(anim, "SetSmoothing"))
                        .. " " .. origin[1] .. " " .. N(origin[2]) .. " " .. N(origin[3])
                end
            end
        end
        return table.concat(out, ", ")
    end
    local function Inside(region, frame)
        local at = S[region] and S[region].parent
        while at do
            if at == frame then return true end
            at = S[at] and S[at].parent
        end
        return false
    end
    local function Line(lns) return tostring(lns.DebugReport():match("Proc pulse:[^\n]*")) end
    -- Time passing: the clock on, then the timers queued since the last
    -- time (one waiting longer queues itself again, for the next).
    local function Pass(seconds)
        clock = clock + seconds
        local from = ran
        ran = #timers
        Later(from)
    end
    -- A container's proc slots: their groups' plays in all, and whether an
    -- icon showing is in sight (shown, and nothing it sits in see-through).
    local function Plays(box)
        local count = 0
        for _, s in pairs(S[box].slots) do
            for _, g in ipairs(S[s.button].shownAnimations) do count = count + S[g].plays end
        end
        return count
    end
    local function Seen(box)
        for _, s in pairs(S[box].slots) do
            if S[s.button].shown and InSight(s.button) then return true end
        end
        return false
    end
    -- What the game does and shows after something: whether the container
    -- looked at all your buffs afresh on its next frame, how many pulses it
    -- played, whether one is seen then, just before `wait` seconds are up,
    -- and just after.
    local function Replay(box, what, wait)
        local plays = Plays(box)
        what()
        local now = tostring(S[box].Refresh()) .. " " .. (Plays(box) - plays) .. " " .. tostring(Seen(box))
        Pass(wait - .1)
        local before = tostring(Seen(box))
        Pass(.2)
        return now .. " " .. before .. " " .. tostring(Seen(box))
    end

    -- Off by default: the tick, free, under Trinkets and potions too; no container, no Procs in the list.
    local lns, page = Mage({ notesSeen = "dev", helpSeen = true, pulse = true })
    local P = lns.Pulse
    Equal(tostring(lns.Get("pulseProcs")) .. " " .. tostring(page.procs.checked) .. " " .. tostring(page.procs.usable) .. " " .. #containers
        .. " " .. tostring(Rows(page):find("PROCS", 1, true)) .. " | " .. S[page.procs.text].text .. " | " .. Note(page.procs),
        "false false true 0 nil | Procs too | Your class's procs, like Clearcasting or Missile Barrage: a pulse the moment one lands, in a"
        .. " fight too.",
        "off by default: its tick free, saying what it does, not marked experimental; no container made, no Procs in the list")
    local function Spot(control) local p = S[control].points[1]; return p[1] .. " " .. p[2] .. " " .. p[3] end
    Equal(Spot(page.items) .. " | " .. Spot(page.procs) .. " | " .. Spot(page.volume) .. " | " .. S[page.options].height,
        "TOPLEFT 312 -94 | TOPLEFT 312 -116 | TOPLEFT 312 -138 | 156", "right under Trinkets and potions too, Master volume moved down, the options taller")
    Equal(Spot(page.procSound) .. " | " .. Spot(page.resets), "TOPLEFT 0 -138 | TOPLEFT 0 -116",
        "Sound on procs in the left column's free row, under Early resets too, level with Master volume")

    -- On, for a mage: his four procs by name, each keyed by its buff's ID.
    page.procs:Click()
    local rows = Rows(page)
    Equal(tostring(lns.Get("pulseProcs")) .. " " .. #containers .. " | " .. Procs(page) .. " | " .. S[page.status].text .. " | "
        .. tostring(rows:find("SPELLS", 1, true) < rows:find("PROCS", 1, true)),
        "true 0 | [ ] Clearcasting proc:12536 136170 Quick | [ ] Fingers of Frost proc:400670 236227 Quick | [ ] Heating Up proc:400625 236218"
        .. " Quick | [ ] Missile Barrage proc:400589 236221 Quick | Nothing to pulse yet: tick some below. | true",
        "ticked on: the mage's procs under the spells, by name, each keyed by its first buff's ID with its icon, unticked and Quick; still no container")
    local barrage = RowFor(page, "proc:400589")
    Equal(S[barrage.long].text .. "| " .. Note(barrage.check) .. " | " .. Note(barrage.style.buttons[2]),
        "| Tick to pulse when Missile Barrage lands. | Once ticked, Missile Barrage pulses Quick. Click for Long. Each style has"
        .. " its own size, time and sound, set under Edit above. Procs play their sound only with Sound on procs ticked.",
        "no cooldown beside it; its tick and switch say what they do, a proc's sound only with Sound on procs")

    -- Ticked: the container, made now, and slot p1 told Missile Barrage's two buffs.
    barrage.check:Click()
    local box = Box()
    local slot = box and S[box].slots.p1
    local count = 0
    for _ in pairs(box and S[box].slots or {}) do count = count + 1 end
    Equal(tostring(box ~= nil) .. " " .. #containers .. " " .. tostring(S[box].template) .. " " .. tostring(S[box].parent == UIParent) .. " "
        .. tostring(S[box].unit) .. " " .. tostring(Last(box, "SetEditModePreviewEnabled")) .. " " .. tostring(Last(box, "SetFrameStrata")) .. " "
        .. tostring(Last(box, "EnableMouse")) .. " | " .. count .. " " .. Told(slot) .. " | " .. Saved("pulsePick") .. " | " .. S[page.status].text,
        "true 1 CustomAuraContainerTemplate true player false HIGH false | 1 HELPFUL true 400589,1326083 | proc:400589 | 1 proc pulses as it lands.",
        "ticked: one container of the game's, the player's, high up, no mouse, no Edit Mode stand-ins; one slot for your buffs told both IDs, on")
    Equal((Note(RowFor(page, "proc:400589").check)), "Untick to leave Missile Barrage out.", "ticked, its row says how to leave it out")
    -- Made and told its proc, the game looks at all your buffs afresh: the
    -- container see-through for the cooldown pulse's quiet and a Quick
    -- pulse (2 and 1 seconds, and a moment), then seen again.
    local made = tostring(S[box].full) .. " " .. S[box].alpha .. " " .. tostring(Line(lns):match("hushed %d+, hush refused %a+"))
    S[box].Refresh({})
    Pass(P.QUIET + 1.15)
    local hushed = S[box].alpha
    Pass(.2)
    Equal(made .. " | " .. hushed .. " " .. S[box].alpha, "true 0 hushed 1, hush refused no | 0 1",
        "made and told: the game will look afresh, so it's hushed (the debug line counts it) for the quiet and a Quick pulse, then seen again")

    -- Its look: on the addon's own frame, no mouse anywhere, the pulse's icon
    -- given as the game's, every texture see-through, one group handed over.
    local button = slot.button
    local holder = Last(button, "SetAllPoints")
    local icon = slot.supplied.SetIcon
    local art = S[icon].parent
    local group = S[button].shownAnimations[1]
    local at = S[holder].points[1]
    Equal(tostring(Last(button, "EnableMouse")) .. " " .. tostring(Last(art, "EnableMouse")) .. " " .. tostring(Last(holder, "EnableMouse")) .. " "
        .. tostring(S[holder].parent == UIParent) .. " " .. tostring(Last(art, "SetAllPoints") == button) .. " " .. tostring(icon == art.texture) .. " "
        .. tostring(S[art].parent == button) .. " | " .. table.concat({ at[1], tostring(at[2] == UIParent), at[3], at[4], at[5] }, " ") .. " "
        .. S[holder].width .. "x" .. S[holder].height .. " | " .. #S[button].shownAnimations,
        "false false false true true true true | CENTER true CENTER 0 0 272x272 | 1",
        "the game's icon over the addon's frame in the pulse's spot at Quick's size, the pulse's icon given as its own, no mouse on any; one group handed")
    local anims, targets, textures, inside, unseen, scripted = { group:GetAnimations() }, {}, 0, 0, 0, 0
    for _, region in ipairs({ group, art, button, holder }) do
        if next(S[region].scripts) then scripted = scripted + 1 end
    end
    for _, anim in ipairs(anims) do
        if next(S[anim].scripts) then scripted = scripted + 1 end
        local target = anim:GetTarget()
        if not targets[target] then
            targets[target] = true
            if S[target].kind == "Texture" then textures = textures + 1 end
            if Inside(target, button) then inside = inside + 1 end
            if S[target].alpha == 0 then unseen = unseen + 1 end
            if next(S[target].scripts) then scripted = scripted + 1 end
        end
    end
    Equal(#anims .. " animations, " .. textures .. " textures, " .. inside .. " inside, " .. unseen .. " see-through, " .. scripted .. " scripts | "
        .. tostring(S[group].handed) .. " " .. tostring(S[group].parent == art),
        "84 animations, 21 textures, 21 inside, 21 see-through, 0 scripts | true true",
        "the icon, its border's four strips and the shadow's sixteen: each a texture inside the game's icon, see-through until it plays,"
        .. " four animations each; no scripts on anything")
    Equal(Fades(group, icon), "0>0.1 @0 for 0.15, 0.1>0.1 @0.15 for 0.3, 0.1>0 @0.45 for 0.55, Scale grow 1>1.35 @0 for 1 OUT CENTER 0 0",
        "the icon: in fast to the pulse's opacity, held, out, growing to Grows to over Quick's time from its middle, quickly at first")
    Equal(Fades(group, art.border[1]):match("Scale.*$") .. " | " .. Fades(group, art.border[4]):match("Scale.*$") .. " | "
        .. Fades(group, art.shadow[1][3]):match("Scale.*$") .. " | " .. Fades(group, art.shadow[4][2]):match("Scale.*$"),
        "Scale grow 1>1.35 @0 for 1 OUT CENTER 0 -137 | Scale grow 1>1.35 @0 for 1 OUT CENTER -137 0 | Scale grow 1>1.35 @0 for 1 OUT CENTER 140 0"
        .. " | Scale grow 1>1.35 @0 for 1 OUT CENTER 0 152",
        "each ring's strips grow from the icon's middle: the border's top and right, the shadow's first left and last bottom")

    -- The game plays it as the proc lands; not again while it's up; again once it's gone and back.
    S[box].Update({ { id = 400589, mine = true } })
    local landed = S[group].plays .. " " .. tostring(S[button].shown) .. " " .. tostring(S[group].playing) .. " " .. tostring(Seen(box))
    S[box].Update({ { id = 400589, mine = true }, { id = 12536, mine = true } })
    local still = S[group].plays
    S[box].Update({ { id = 12536, mine = true } })
    local gone = S[group].plays .. " " .. tostring(S[button].shown) .. " " .. tostring(S[group].playing)
    S[box].Update({ { id = 1326083, mine = true } })
    Equal(landed .. " | " .. still .. " | " .. gone .. " | " .. S[group].plays .. " | " .. S[box].addonCalls .. " " .. tostring(P:Showing()) .. " " .. #sounds,
        "1 true true true | 1 | 1 false false | 2 | 0 nil 0",
        "Missile Barrage lands: it pulses, seen; still up: not again; gone: stopped; back (its other buff): again. None of the addon's code ran,"
        .. " and the cooldown pulse and its sounds untouched")

    -- Still up (its other buff), the game would replay it each time it
    -- looks at all your buffs afresh. Each time it does, unseen: hushed for
    -- a Quick pulse (and the quiet after a loading screen or a change to
    -- the slots), then seen again. A fight starting (UNIT_FLAGS) and
    -- ending, in the fight only its see-through changed; your PvP flag
    -- (UNIT_FACTION); a loading screen (its full aura update); the
    -- interface back after Alt+Z; Heating Up ticked, the slots told again
    -- (Missile Barrage moves to the second, after Heating Up by name), and
    -- unticked.
    local quick, quiet = P:Seconds("quick") + .25, P.QUIET + P:Seconds("quick") + .25
    do
        local calls = containerCallsInCombat
        local fight = Replay(box, function()
            lockdown = true
            Fire("PLAYER_REGEN_DISABLED")
            Fire("UNIT_FLAGS", "player")
        end, quick)
        local told = containerCallsInCombat - calls
        local ended = Replay(box, function()
            lockdown = false
            Fire("PLAYER_REGEN_ENABLED")
            Fire("UNIT_FLAGS", "player")
        end, quick)
        local faction = Replay(box, function() Fire("UNIT_FACTION", "player") end, quick)
        local loading = Replay(box, function()
            Fire("PLAYER_ENTERING_WORLD")
            Fire("UNIT_AURA", "player", { isFullUpdate = true })
        end, quiet)
        local altZ = Replay(box, function()
            UIParent:Hide()
            UIParent:Show()
        end, quick)
        local heating = Replay(box, function() RowFor(page, "proc:400625").check:Click() end, quiet)
        local second = Told(S[box].slots.p2)
        local unticked = Replay(box, function() RowFor(page, "proc:400625").check:Click() end, quiet)
        Equal(table.concat({ fight, told, ended, faction, loading, altZ, heating, second, unticked }, " | "),
            "true 1 false false true | 0 | true 1 false false true | true 1 false false true | true 1 false false true | true 1 false false true"
            .. " | true 1 false false true | HELPFUL true 400589,1326083 | true 1 false false true",
            "Missile Barrage up: the game replays it as a fight starts and ends, your PvP flag changes, after a loading screen, Alt+Z,"
            .. " and Heating Up ticked and unticked; each time unseen, for as long as it lasts, then seen again; in the fight nothing told the game")
        -- Not for your target's flags, nor when nothing changed on the page.
        local hushes = Line(lns):match("hushed %d+")
        local target = Replay(box, function() Fire("UNIT_FLAGS", "target") end, quick)
        local same = Replay(box, function() P:Apply() end, quick)
        Equal(target .. " | " .. same .. " | " .. tostring(Line(lns):match("hushed %d+") == hushes) .. " " .. #printed,
            "false 0 true true true | false 0 true true true | true 0",
            "your target's flags, or the page applied with nothing new: the game doesn't look afresh, nothing hushed, nothing printed")
    end

    -- Moved, Long, and the look both styles share: the frame and the animations follow.
    lns.Set("pulseX", 50)
    lns.Set("pulseY", -30)
    P:Apply()
    at = S[holder].points[1]
    Equal(table.concat({ at[1], tostring(at[2] == UIParent), at[3], at[4], at[5] }, " "), "CENTER true CENTER 50 -30", "moved: its frame follows")
    Switch(RowFor(page, "proc:400589"), "long")
    Equal(Saved("pulseStyle") .. " " .. S[holder].width .. " " .. tostring(S[box].slots.p1 == slot) .. " " .. #S[button].shownAnimations .. " | "
        .. Fades(group, icon) .. " | " .. Fades(group, art.border[1]):match("CENTER.*$") .. " | " .. tostring(Line(lns):match("retune refused %a+")),
        "proc:400589 400 true 1 | 0>0.1 @0 for 0.375, 0.1>0.1 @0.375 for 0.75, 0.1>0 @1.125 for 1.375, Scale grow 1>1.35 @0 for 2.5 OUT CENTER 0 0"
        .. " | CENTER 0 -201.5 | retune refused no",
        "Long: saved by its key, the same slot at Long's size and time, its rings from the middle of the bigger icon, retuned with no refusal")
    lns.Set("pulseSeeThrough", 40)
    lns.Set("pulseGrow", 120) -- Quick's: not this Long proc's
    lns.Set("pulseLongGrow", 150)
    P:Apply()
    Equal(Fades(group, icon), "0>0.55 @0 for 0.375, 0.55>0.55 @0.375 for 0.75, 0.55>0 @1.125 for 1.375, Scale grow 1>1.5 @0 for 2.5 OUT CENTER 0 0",
        "See-through and Long's Grows to: the fades reach the pulse's opacity, the grow Long's size (Quick's left alone)")
    Switch(RowFor(page, "proc:400589"), "quick")

    -- In a fight: nothing told the game until it ends.
    lockdown = true
    local calls = containerCallsInCombat
    RowFor(page, "proc:400589").check:Click()
    RowFor(page, "proc:400625").check:Click()
    Equal((containerCallsInCombat - calls) .. " " .. Told(S[box].slots.p1) .. " | " .. tostring(Line(lns):match("pending %a+")),
        "0 HELPFUL true 400589,1326083 | pending true", "Missile Barrage unticked and Heating Up ticked in a fight: nothing told the game, it waits")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Told(S[box].slots.p1) .. " " .. S[holder].width .. " | " .. tostring(Line(lns):match("pending %a+")), "HELPFUL true 400625 272 | pending false",
        "as the fight ends: the slot told Heating Up, at Quick's size")

    -- Unticked, the pulse off, or running in Forever Enhanced Cooldown Pulse: switched off.
    RowFor(page, "proc:400625").check:Click()
    local unticked = Told(S[box].slots.p1)
    RowFor(page, "proc:400625").check:Click()
    page.master:Click()
    local off = Told(S[box].slots.p1)
    page.master:Click()
    local again = Told(S[box].slots.p1)
    ForeverPulseLink:Register("ForeverEnhancedCooldownPulse", { name = "Forever Enhanced Cooldown Pulse", rank = 5,
        IsOn = function() return true end, Refresh = function() end })
    local there = Told(S[box].slots.p1)
    ForeverPulseLink.owners.ForeverEnhancedCooldownPulse = nil
    ForeverPulseLink:Notify("ForeverEnhancedCooldownPulse")
    local back = Told(S[box].slots.p1)
    page.procs:Click()
    local procsOff = Told(S[box].slots.p1) .. " " .. tostring(Rows(page):find("PROCS", 1, true))
    page.procs:Click()
    Equal(table.concat({ unticked, off, again, there, back, procsOff, Told(S[box].slots.p1) }, " | "),
        "HELPFUL false 400625 | HELPFUL false 400625 | HELPFUL true 400625 | HELPFUL false 400625 | HELPFUL true 400625 | HELPFUL false 400625 nil"
        .. " | HELPFUL true 400625", "switched off unticked, with the pulse off, while it runs in the other addon, and with Procs too unticked;"
        .. " on again each time it's back")

    -- /ccm debug: one line, with the hushes and whether the game keeps each ticked proc secret.
    Equal((Line(lns):gsub("hushed %d+", "hushed N")), "Proc pulse: ticked 1, on true, game can true | slots made 2, on 1, taken 2/2,"
        .. " retune refused no | pending false | hushed N, hush refused no | secret: Heating Up false | error none",
        "the debug line: ticked, on, two slots made (Heating Up was ticked beside Missile Barrage) and the game took both, hushed with no"
        .. " refusal, and Heating Up isn't secret")
    SpellAurasSecret[400625] = true
    local secret = Line(lns):match("secret: [^|]*")
    SpellAurasSecret[400625] = SECRET
    Equal(secret .. "| " .. Line(lns):match("secret: [^|]*"), "secret: Heating Up true | secret: Heating Up ? ",
        "secret, and an answer that's secret itself: unknown")

    -- A retune the game refuses: the frame still sized, the change waits for a reload, nothing printed.
    for _, anim in ipairs(anims) do rawset(anim, "SetDuration", function() error("forbidden aspect") end) end
    lns.Set("pulseSize", 304)
    P:Apply()
    Equal(S[holder].width .. " " .. tostring(Line(lns):find("retune refused [^|]*forbidden aspect") ~= nil) .. " " .. #printed, "304 true 0",
        "a retune refused: its frame still sized, the debug line says so, no error")

    -- The game refusing the hush: Heating Up up, a fight's start replays it
    -- and it's seen, as before; the debug line says so, nothing printed.
    Pass(quiet)
    Pass(.2)
    S[box].Update({ { id = 400625, mine = true } })
    rawset(box, "SetAlpha", function() error("forbidden aspect") end)
    local refused = Replay(box, function() Fire("UNIT_FLAGS", "player") end, quick)
    rawset(box, "SetAlpha", nil)
    Equal(refused .. " | " .. tostring(Line(lns):find("hush refused [^|]*forbidden aspect") ~= nil) .. " " .. #printed, "true 1 true true true | true 0",
        "the hush refused: the replay seen as before, the debug line says so, no error")

    -- A game that won't take the animation, or has none: no error, nothing shows, and the debug line says so.
    local results = {}
    for _, shown in ipairs({ "refuse", "none" }) do
        local sns = Mage({ notesSeen = "dev", helpSeen = true, pulse = true, pulseProcs = true, chars = { [character.guid] = "Mine" },
            profiles = { Mine = { pulsePick = { ["proc:400589"] = true } } } }, shown)
        local sbox = Box()
        local sslot = sbox and S[sbox].slots.p1
        S[sbox].Update({ { id = 400589, mine = true } })
        local line = Line(sns)
        results[#results + 1] = Told(sslot) .. " " .. #S[sslot.button].shownAnimations .. " " .. S[sslot.supplied.SetIcon].alpha .. " "
            .. tostring(line:match("taken %d/%d")) .. " " .. tostring(line:match("error none") == nil) .. " " .. #printed
    end
    Equal(table.concat(results, " | "), "HELPFUL true 400589,1326083 0 0 taken 0/1 true 0 | HELPFUL true 400589,1326083 0 0 taken 0/1 true 0",
        "refused, or no way to hand it: the slot still there and on, its icon see-through, the debug line says it wasn't taken, nothing printed")

    -- A game without the containers: the tick greyed, saying why; nothing made, even saved on.
    local bns, bpage = Mage({ notesSeen = "dev", helpSeen = true, pulse = true, pulseProcs = true, chars = { [character.guid] = "Mine" },
        profiles = { Mine = { pulsePick = { ["proc:400589"] = true } } } }, nil, true)
    Equal(tostring(bpage.procs.checked) .. " " .. tostring(bpage.procs.usable) .. " " .. #containers .. " " .. Procs(bpage) .. "| " .. Note(bpage.procs)
        .. " | " .. tostring(Line(bns):match("game can %a+")) .. " | " .. S[bpage.status].text,
        "true false 0 | Your game can't show proc pulses. | game can false | Nothing to pulse yet: tick some below.",
        "no containers: Procs too greyed with why, no rows, nothing made")

    -- Logged in or reloaded with Missile Barrage up: its slot made, the game
    -- shows it at once, unseen; seen again after the quiet and a Quick pulse.
    local rns = Mage({ notesSeen = "dev", helpSeen = true, pulse = true, pulseProcs = true, chars = { [character.guid] = "Mine" },
        profiles = { Mine = { pulsePick = { ["proc:400589"] = true } } } })
    local rbox = Box()
    local reload = Replay(rbox, function() S[rbox].auras = { { id = 400589, mine = true } } end, quiet)
    Equal(reload .. " | " .. tostring(Line(rns):match("hushed %d+")), "true 1 false false true | hushed 1",
        "reloaded with Missile Barrage up: shown at once, unseen, for the quiet and a Quick pulse, then seen again")
    _G.ForeverPulseLink = nil
    Equal(#printed, 0, "no errors from proc pulses")
end)()

-- Sound on procs: a ticked proc's style's sound as it lands ----------------------------------------
-- (A player's idea, 17 Nov 2026.) Off by default. Ticked, each ticked proc's
-- buff IDs are registered with the game's own aura sounds on you, as its
-- style's sound's file (none for a style set to None), at the pulse's
-- volume, at most once a second: the game plays it as the proc lands, in a
-- fight too. Only while proc pulses run here (not with the pulse running in
-- Forever Enhanced Cooldown Pulse, nor with Procs too off), never before
-- you're logged in nor in a fight (a change then waits for it to end); the
-- IDs saved last session let go of as the addon loads. Greyed with why on a
-- game without aura sounds; one line in /ccm debug.

;(function()
    local function Mage(saved, bare)
        Environment()
        BlizzardFrames()
        PulseGame()
        if bare then _G.C_UnitAuras.AddAuraSound = nil end
        _G.UnitClass = function() return "Mage", "MAGE" end
        _G.FECMFrame, _G.FECMTour, _G.FECMNotes, _G.ForeverPulseLink = nil, nil, nil, nil
        local lns = LoadAll(saved)
        Tick(lns.Pulse)
        lns.ShowWindow()
        FECMFrame:Select("pulse")
        return lns, FECMFrame.pages.pulse
    end
    -- The aura sound calls since the last ask, then forgotten: the removes
    -- (in order), then the adds as made; said if a remove came after an add.
    local function Calls()
        local removes, adds, order = {}, {}, ""
        for _, call in ipairs(AuraSoundCalls) do
            if call:find("^remove") then
                if #adds > 0 then order = " (a remove after an add)" end
                removes[#removes + 1] = call
            else
                adds[#adds + 1] = call
            end
        end
        for i = #AuraSoundCalls, 1, -1 do AuraSoundCalls[i] = nil end
        table.sort(removes)
        for _, call in ipairs(adds) do removes[#removes + 1] = call end
        return table.concat(removes, ", ") .. order
    end
    local function Line(lns) return tostring(lns.DebugReport():match("Aura sounds:[^\n]*")) end
    local function Saved() return table.concat(ForeverEnhancedCooldownManagerDB.auraSoundIDs or {}, ",") end
    -- Missile Barrage ticked Long (its sound Bell), Clearcasting Quick (its sound None).
    local function Settings(more)
        local saved = { notesSeen = "dev", helpSeen = true, pulse = true, pulseProcs = true, pulseLongSound = "bell", pulseSound = "none",
            chars = { [character.guid] = "Mine" }, profiles = { Mine = { pulsePick = { ["proc:400589"] = true, ["proc:12536"] = true },
                pulseStyle = { ["proc:400589"] = "long" } } } }
        for key, value in pairs(more or {}) do saved[key] = value end
        return saved
    end
    local BARRAGE = "add player 1326083 7466126 %s 1, add player 400589 7466126 %s 1"

    local lns, page = Mage(Settings())
    Equal(tostring(lns.Get("pulseProcSound")) .. " " .. tostring(page.procSound.checked) .. " " .. tostring(page.procSound.usable) .. " | "
        .. Calls() .. " | " .. Line(lns), "false false true |  | Aura sounds: 0 on, 0 refused | wanted: bars 0, procs 0 | game can true"
        .. " | waiting false | channel SFX | ticked: none", "off by default: usable, nothing registered")
    page.procSound:Click()
    Equal(tostring(lns.Get("pulseProcSound")) .. " | " .. Calls() .. " | " .. Saved() .. " | " .. Line(lns), "true | " .. BARRAGE:format("SFX", "SFX")
        .. " | 1,2 | Aura sounds: 2 on, 0 refused | wanted: bars 0, procs 2 | game can true | waiting false | channel SFX | ticked: none",
        "ticked: Missile Barrage's two buffs on you with Long's Bell, at most once a second; Clearcasting's Quick has none; the IDs saved")
    -- Play at Master volume: registered again at Master; off, at Sound Effects.
    page.volume:Click()
    local master = Calls()
    page.volume:Click()
    Equal(master .. " | " .. Calls(), "remove 1, remove 2, " .. BARRAGE:format("Master", "Master") .. " | remove 3, remove 4, "
        .. BARRAGE:format("SFX", "SFX"), "Play at Master volume: all again at Master; off, at Sound Effects")
    -- Quick given a sound: Clearcasting's too, in the registry's order.
    lns.Set("pulseSound", "zippy")
    lns.Pulse:Apply()
    Equal(Calls(), "remove 5, remove 6, add player 12536 7467027 SFX 1, " .. BARRAGE:format("SFX", "SFX"),
        "Quick's sound Zippy: Clearcasting plays it too")
    lns.Set("pulseSound", "none")
    lns.Pulse:Apply()
    Calls()

    -- In a fight: unticked, then ticked again, nothing asked until it ends.
    lockdown = true
    Fire("PLAYER_REGEN_DISABLED")
    page.procSound:Click()
    local fight = Calls() .. "|" .. tostring(lns.Get("pulseProcSound")) .. " " .. tostring(lns.DebugReport():match("Proc pulse:[^\n]-pending (%a+)"))
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    local ended = Calls()
    lockdown = true
    page.procSound:Click()
    local again = Calls()
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fight .. " | " .. ended .. " | " .. again .. " | " .. Calls(), "|false true | remove 10, remove 11 |  | " .. BARRAGE:format("SFX", "SFX"),
        "in a fight: unticked, nothing asked, it waits; as it ends, let go; ticked in the next, registered as that one ends")

    -- Running in Forever Enhanced Cooldown Pulse: none here (that one plays
    -- its own); back, registered again. Procs too off: none.
    ForeverPulseLink:Register("ForeverEnhancedCooldownPulse", { name = "Forever Enhanced Cooldown Pulse", rank = 5,
        IsOn = function() return true end, Refresh = function() end })
    local there = Calls()
    ForeverPulseLink.owners.ForeverEnhancedCooldownPulse = nil
    ForeverPulseLink:Notify("ForeverEnhancedCooldownPulse")
    local back = Calls()
    page.procs:Click()
    local procsOff = Calls()
    page.procs:Click()
    Equal(there .. " | " .. back .. " | " .. procsOff .. " | " .. Calls(), "remove 12, remove 13 | " .. BARRAGE:format("SFX", "SFX")
        .. " | remove 14, remove 15 | " .. BARRAGE:format("SFX", "SFX"), "the pulse running in the other addon: let go here, back when it's"
        .. " here again; Procs too unticked: let go, ticked: back")

    -- Turned down by the game: none on, counted with its first error in /ccm
    -- debug; not asked again by the pulse applied again or a loading screen.
    page.procSound:Click()
    Calls()
    AuraSoundRefuse = "blocked"
    page.procSound:Click()
    local refused = Line(lns):gsub("first error [^)]*blocked", "first error blocked") .. " | " .. Calls()
    lns.Pulse:Apply()
    Fire("PLAYER_ENTERING_WORLD")
    Tick(lns.Pulse)
    AuraSoundRefuse = nil
    Equal(refused .. " | " .. Calls(), "Aura sounds: 0 on, 2 refused (first error blocked) | wanted: bars 0, procs 2 | game can true"
        .. " | waiting false | channel SFX | ticked: none | refused player 1326083, refused player 400589 | ",
        "refused: each tried once, none on, counted with the first error, nothing kept; not asked again for the same")
    Equal(#printed, 0, "no errors")

    -- Reloaded: the IDs saved last session let go as the addon loads, and
    -- nothing registered before you're logged in, even with the procs applied.
    Environment()
    BlizzardFrames()
    PulseGame()
    _G.UnitClass = function() return "Mage", "MAGE" end
    _G.FECMFrame, _G.FECMTour, _G.FECMNotes, _G.ForeverPulseLink = nil, nil, nil, nil
    local rns = {}
    _G.ForeverEnhancedCooldownManagerDB = Settings({ pulseProcSound = true, auraSoundIDs = { 41, 42 } })
    for _, file in ipairs(FILES) do assert(loadfile(file))("ForeverEnhancedCooldownManager", rns) end
    Fire("ADDON_LOADED", "ForeverEnhancedCooldownManager")
    rns.Pulse:Apply()
    local loading = table.concat(AuraSoundCalls, ", ") .. " " .. tostring(ForeverEnhancedCooldownManagerDB.auraSoundIDs)
    for i = #AuraSoundCalls, 1, -1 do AuraSoundCalls[i] = nil end
    Fire("PLAYER_LOGIN")
    Equal(loading .. " | " .. Calls() .. " | " .. Saved(), "remove 41, remove 42 nil | " .. BARRAGE:format("SFX", "SFX") .. " | 1,2",
        "a reload: last session's IDs let go as it loads, nothing registered until logged in, then the new IDs saved")

    -- A game without aura sounds: greyed, saying why; nothing asked.
    local bns, bpage = Mage(Settings({ pulseProcSound = true }), true)
    Equal(table.concat({ tostring(bpage.procSound.checked), tostring(bpage.procSound.usable), Calls(), tostring(bns.Pulse:CanSound()) }, " ")
        .. " | " .. Note(bpage.procSound) .. " | " .. tostring(Line(bns):match("game can %a+")) .. " " .. #printed, "true false  false | Your game"
        .. " can't play proc sounds. | game can false 0", "no aura sounds: greyed, saying why, nothing asked, no errors")
    _G.ForeverPulseLink = nil
end)()

-- Your pet's abilities (P:PetSpells, ns.PET_PULSE): a warlock with his
-- felhunter out sees its Spell Lock and Devour Magic under Pet; ticked,
-- Spell Lock is watched by the rank the felhunter knows. The imp out
-- instead (UNIT_PET): Spell Lock stays listed to untick, saying the pet's
-- not out, and isn't watched; the imp's Phase Shift shows. A hunter's pet's
-- Dash is "pet:Dash"; a druid with the same spell known sees no Pet heading.
;(function()
    local petKnows = {}
    local function Logged(class)
        Environment()
        BlizzardFrames()
        PulseGame()
        _G.Enum.SpellBookSpellBank.Pet = 1
        _G.C_SpellBook.IsSpellKnown = function(id, bank) return bank == 1 and petKnows[id] == true end
        _G.UnitClass = function() return class, class:upper() end
        _G.FECMFrame, _G.FECMTour, _G.FECMNotes, _G.ForeverPulseLink = nil, nil, nil, nil
        local lns = LoadAll({ notesSeen = "dev", helpSeen = true, pulse = true, chars = { [character.guid] = "Mine" },
            profiles = { Mine = {} } })
        Tick(lns.Pulse)
        lns.ShowWindow()
        FECMFrame:Select("pulse")
        return lns, FECMFrame.pages.pulse
    end
    local function Pets(page)
        local rows = Rows(page)
        return rows:match("PET | (.-) | [A-Z]+ |") or rows:match("PET | (.*)$") or "none"
    end

    petKnows = { [19244] = true, [19647] = true, [19505] = true, [19731] = true }
    local lns, page = Logged("Warlock")
    Equal(Pets(page), "[ ] Devour Magic 8s Quick | [ ] Spell Lock 30s Quick", "felhunter out: its abilities with a cooldown, under Pet")
    RowFor(page, "pet:Spell Lock").check:Click()
    Tick(lns.Pulse)
    local _, watchers = lns.Pulse:Watchers()
    local watch = watchers["pet:Spell Lock"]
    Equal(tostring(lns.PulsePicks()["pet:Spell Lock"]) .. " " .. tostring(watch and watch.spellID), "true 19647",
        "ticked: watched by the felhunter's rank 2")

    petKnows = { [4511] = true }
    Fire("UNIT_PET", "player")
    Tick(lns.Pulse)
    page:Refresh()
    _, watchers = lns.Pulse:Watchers()
    Equal(Pets(page) .. " | " .. tostring(watchers["pet:Spell Lock"]), "[ ] Phase Shift 10s Quick | [x] Spell Lock pet not out Quick | nil",
        "the imp out: Spell Lock stays to untick, not watched; Phase Shift shows")
    Equal(Note(RowFor(page, "pet:Spell Lock").check), "Spell Lock pulses only while a pet that knows it is out. Untick to leave it out.",
        "its hover says why")

    petKnows = { [23099] = true }
    local _, hpage = Logged("Hunter")
    Equal(Pets(hpage) .. " " .. tostring(RowFor(hpage, "pet:Dash") ~= nil), "[ ] Dash 30s Quick true", "a hunter's pet's Dash")
    local _, dpage = Logged("Druid")
    Equal(Pets(dpage), "none", "a druid: no Pet heading")
    _G.ForeverPulseLink = nil
end)()

Equal(#printed, 0, "no errors")

print = _G.print
Equal(SecretMisuse[1], nil, "no secret misused anywhere")
io.write("Cooldown pulse checks passed: " .. checks .. " assertions.\n")
