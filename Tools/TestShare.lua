-- Run the actual addon files against a mock game for sharing a profile as
-- text (ProfileShare.lua, and Core.lua's ns.ImportProfile): a full profile
-- with its look and layout goes out and comes back the same on another
-- account, Import always makes a new profile under a free name and leaves
-- the one you're on as it is, another class's spells stay in it but off
-- your bars, and broken, cut short, huge, deeply nested, wrong and hostile
-- strings never error, never run anything, and only leave sane values. The
-- mock game is a copy of Tools/TestBars.lua's: Tools/TestMockSync.mjs checks
-- the two match, and with --write copies it across.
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

-- Share: the game around it ----------------------------------------------------------------------
-- Stand-ins for what the window's other pages need, as in Tools/TestWidgets.lua,
-- so every file the addon ships loads.

_G.hooksecurefunc = function(t, key, hook)
    if type(t) == "string" then t, key, hook = _G, t, key end
    local original = t[key]
    rawset(t, key, function(...)
        if original then original(...) end
        hook(...)
    end)
end
local function BlizzardFrames()
    _G.TimerTracker = Blizzard(New("Frame"), "TimerTracker")
    rawset(TimerTracker, "timerList", {})
    _G.TimerTracker_StartTimerOfType = function() end
    _G.RaidWarningFrame = Blizzard(New("Frame"), "RaidWarningFrame")
    rawset(RaidWarningFrame, "fontStringPool", { EnumerateActive = function() return pairs({}) end })
    rawset(RaidWarningFrame, "AddMessage", function() end)
    _G.C_AddOns, _G.EraUI = nil, nil
    _G.PlaySound = function() end
    _G.C_Spell.GetSpellCooldown = function() return { isEnabled = true } end
    _G.GetSpellBaseCooldown = nil
    S[UIParent].width, S[UIParent].height = 1366, 768
end

-- Every file in the order the .toc loads them (Tools/TestRules.mjs checks the .toc).
local FILES = { "Core.lua", "SquirtVersions.lua", "Style.lua", "Skin.lua", "Resource.lua", "CastBar.lua", "RaidTimers.lua", "Ranks.lua", "Forms.lua", "Spells.lua",
    "Keybinds.lua", "Buffs.lua", "IconAuras.lua", "Bars.lua", "BarExtras.lua", "Pulse.lua", "Layout.lua", "Theme.lua", "BarPage.lua",
    "LayoutPage.lua", "CastBarPage.lua", "RaidTimersPage.lua", "PulsePage.lua", "ProfileShare.lua", "ProfileMenu.lua",
    "Window.lua", "Tour.lua", "MinimapButton.lua", "Notes.lua", "Debug.lua" }

-- A fresh game for the character set in `character`, logged in with these
-- saved settings.
local function Start(saved)
    Environment()
    BlizzardFrames()
    _G.FECMFrame, _G.FECMTour, _G.FECMNotes, _G.FECMDebugFrame = nil, nil, nil, nil
    local ns = {}
    _G.ForeverEnhancedCooldownManagerDB = saved
    for _, file in ipairs(FILES) do assert(loadfile(file))("ForeverEnhancedCooldownManager", ns) end
    Fire("ADDON_LOADED", "ForeverEnhancedCooldownManager")
    Fire("PLAYER_LOGIN")
    Fire("PLAYER_ENTERING_WORLD")
    return ns
end

-- The tests' own helpers, in one table: this file's main chunk shares Lua's
-- 200 locals with the mock game.
local H = {}

-- Any value as text, tables with their keys in order, so two can be compared.
function H.Text(v)
    if type(v) == "string" then return ("%q"):format(v) end
    -- As the game's Lua 5.1 has it: 0 and 0.0 are one number.
    if type(v) == "number" then return v == math.floor(v) and ("%d"):format(v) or ("%.14g"):format(v) end
    if type(v) ~= "table" then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        if type(a) ~= type(b) then return type(a) < type(b) end
        return a < b
    end)
    local parts = {}
    for _, k in ipairs(keys) do parts[#parts + 1] = "[" .. H.Text(k) .. "]=" .. H.Text(v[k]) end
    return "{" .. table.concat(parts, ",") .. "}"
end

-- The share format, written here a second time on purpose (not the addon's
-- own code), to make strings of any shape: T, F, N<number>;, S<length>:<text>,
-- [values] for a list and {key value ...} for a table.
function H.Pack(v)
    local kind = type(v)
    if kind == "boolean" then return v and "T" or "F" end
    if kind == "number" then
        if v == math.floor(v) and math.abs(v) < 2147483648 then return ("N%d;"):format(v) end
        return ("N%.14g;"):format(v)
    end
    if kind == "string" then return "S" .. #v .. ":" .. v end
    local count = 0
    for _ in pairs(v) do count = count + 1 end
    local out = {}
    if count == #v then
        for _, item in ipairs(v) do out[#out + 1] = H.Pack(item) end
        return "[" .. table.concat(out) .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        if type(a) ~= type(b) then return type(a) == "number" end
        return a < b
    end)
    for _, k in ipairs(keys) do out[#out + 1] = H.Pack(k) .. H.Pack(v[k]) end
    return "{" .. table.concat(out) .. "}"
end

-- Base64, written here a second time too: six bits at a time.
function H.Base64(raw)
    local letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local bits = {}
    for i = 1, #raw do
        local byte = raw:byte(i)
        for b = 7, 0, -1 do bits[#bits + 1] = math.floor(byte / 2 ^ b) % 2 end
    end
    while #bits % 6 ~= 0 do bits[#bits + 1] = 0 end
    local out = {}
    for i = 1, #bits, 6 do
        local n = 0
        for b = 0, 5 do n = n * 2 + bits[i + b] end
        out[#out + 1] = letters:sub(n + 1, n + 1)
    end
    while #out % 4 ~= 0 do out[#out + 1] = "=" end
    return table.concat(out)
end

function H.String(data)
    return "FECM1:" .. H.Base64(type(data) == "string" and data or H.Pack(data))
end

-- The same few numbers every run: fuzzing that fails, fails again.
H.seed = 20261008
function H.Random(n)
    H.seed = (H.seed * 1103515245 + 12345) % 2147483648
    return H.seed % n
end

-- Random values for random profiles: names, keys and settings the format
-- knows, and plenty it doesn't, numbers in and out of range, ticks, and
-- lists and tables of them, sometimes deeper than a string may go.
H.WORDS = { "l", "g", "s", "b", "k", "j", "p", "q", "c", "n", "a", "cd", "util", "buff", "debuff", "extra", "size", "spacing",
    "perRow", "grow", "wrap", "point", "x", "y", "on", "preset", "base", "gap", "above", "below", "hidden", "beside", "left", "right",
    "barStyle", "font", "accent", "useBars", "castHeight", "pulseX", "showTimer", "Moonfire", "Thorns", "Wrath", "item:118",
    "item:0", "slot:13", "slot:9", "family:mana", "family:x", "ammo", "Moonfire@2", "@", "long", "short", "split", "arial", "wide",
    "evil", "TOP", "CENTER", "centre", "down", "up", "dim", "hide", "fade", "show", "blue", "neon", "|cffff0000x|r", "a\0b", " x",
    ("z"):rep(70), "", 'loadstring("x")()' }
H.NUMBERS = { 0, 1, -1, 2.5, 3, 13, 40, 64, 65, 3999, 4000, -4000, 1e9, 2147483647, 2147483648, 1e300, -0.5, 7 }
function H.RandomValue(depth)
    local roll = H.Random(10)
    if depth >= 5 or roll < 3 then return H.WORDS[H.Random(#H.WORDS) + 1] end
    if roll < 5 then return H.NUMBERS[H.Random(#H.NUMBERS) + 1] end
    if roll < 6 then return H.Random(2) == 0 end
    local t = {}
    if roll < 8 then
        for i = 1, H.Random(6) do t[i] = H.RandomValue(depth + 1) end
    else
        for _ = 1, H.Random(6) do
            local key = H.Random(4) == 0 and H.NUMBERS[H.Random(#H.NUMBERS) + 1] or H.WORDS[H.Random(#H.WORDS) + 1]
            t[key] = H.RandomValue(depth + 1)
        end
    end
    return t
end
function H.RandomProfile()
    local root = {}
    for _, key in ipairs({ "l", "g", "j", "p", "q", "c", "n", "a", "zz" }) do
        if H.Random(3) > 0 then root[key] = H.RandomValue(1) end
    end
    if H.Random(2) == 0 then
        root.l = { cd = H.RandomValue(2), util = H.RandomValue(2), buff = H.RandomValue(2), debuff = H.RandomValue(2) }
    end
    if H.Random(2) == 0 then
        root.g = { s = H.RandomValue(2), b = { cd = H.RandomValue(3), buff = H.RandomValue(3) }, l = H.RandomValue(2), k = H.RandomValue(2) }
    end
    -- Each form's lists (Swap with my form): forms with lists of their own,
    -- one that shares another's (8, Dire Bear Form) and none at all, no
    -- deeper than a string may go. Drawn from numbers of their own, so the
    -- rest of each random profile is as it was before form lists.
    local main = H.seed
    H.seed = H.formSeed or 20261015
    if H.Random(3) > 0 then
        root.f = { [5] = { cd = H.RandomValue(4), util = H.RandomValue(4), buff = H.RandomValue(4) }, [8] = H.RandomValue(3),
            [1] = H.RandomValue(3), [H.NUMBERS[H.Random(#H.NUMBERS) + 1]] = H.RandomValue(3) }
    end
    -- And the bars swapping with your form (w), or, as 1.6.0 shared it,
    -- with a bar's settings in the look.
    if H.Random(3) == 0 then
        root.w = H.Random(2) == 0 and { cd = true, util = H.RandomValue(2), buff = true } or H.RandomValue(2)
    end
    if type(root.g) == "table" and type(root.g.b) == "table" and type(root.g.b.cd) == "table" and H.Random(2) == 0 then
        root.g.b.cd.swapForm = ({ true, false, "yes", 1 })[H.Random(4) + 1]
    end
    H.formSeed, H.seed = H.seed, main
    return root
end

-- Runs fn with every way Lua or the game has of running text as code
-- replaced by one that notes the call and stops: whether fn ran without an
-- error, what it returned, and the calls tried.
H.RUNNERS = { "loadstring", "load", "dofile", "loadfile", "require", "setfenv", "getfenv", "RunScript", "RunMacroText",
    "RunMacro", "securecall", "ConsoleExec" }
function H.Trap(fn, ...)
    local saved, tried = {}, {}
    for _, name in ipairs(H.RUNNERS) do
        saved[name] = rawget(_G, name)
        rawset(_G, name, function() tried[#tried + 1] = name; error(name .. " was called") end)
    end
    local result = table.pack(pcall(fn, ...))
    for _, name in ipairs(H.RUNNERS) do rawset(_G, name, saved[name]) end
    return result[1], result[2], result[3], tried, result[4]
end

-- Whether what P.Read gave back is sane, worked out here without the
-- addon's checks: "" when it is, else the first thing wrong.
function H.Sane(ns, shared)
    local function Word(v)
        return type(v) == "string" and #v >= 1 and #v <= 64 and not v:find("[%c|]") and v == v:match("^%s*(.-)%s*$")
    end
    local function ID(v) return type(v) == "number" and v == math.floor(v) and v >= 1 and v <= 2147483647 end
    local known = { lists = true, forms = true, swap = true, joins = true, only = true, pick = true, style = true, added = true,
        looks = true, warns = true, setup = true, count = true, picks = true, skipped = true, name = true, version = true,
        extras = true, sizes = true, traps = true, options = true, glowSize = true, sounds = true, endSounds = true, times = true }
    for k in pairs(shared) do
        if not known[k] then return "an unknown key " .. tostring(k) end
    end
    -- Extra bars: two of each kind ("2" and "3"), four at most, true each.
    if type(shared.extras) ~= "table" then return "extras" end
    local extras = 0
    for k, v in pairs(shared.extras) do
        local kind = type(k) == "string" and k:match("^(%a+)[23]$")
        if not (kind == "cd" or kind == "util" or kind == "buff" or kind == "debuff") or v ~= true then
            return "an extra bar " .. tostring(k)
        end
        extras = extras + 1
    end
    if extras > 4 then return "extra bars" end
    if type(shared.skipped) ~= "number" or shared.skipped < 0 then return "skipped" end
    -- The bars swapping with your form: the Cooldowns, Utility and Debuffs
    -- bars (an extra Debuffs bar with it), true each.
    if type(shared.swap) ~= "table" then return "swap" end
    -- (The extra cooldown bars too since 6 Dec 2026.)
    local EXTRA_SWAP = { debuff2 = true, debuff3 = true, cd2 = true, util2 = true, cd3 = true, util3 = true }
    local function Swappable(k)
        return k == "cd" or k == "util" or k == "debuff" or (EXTRA_SWAP[k] and shared.extras[k] == true)
    end
    for k, v in pairs(shared.swap) do
        if not Swappable(k) or v ~= true then return "a bar swapping " .. tostring(k) end
    end
    if shared.name ~= nil and not (type(shared.name) == "string" and #shared.name <= 48 and not shared.name:find("[%c|]")) then return "name" end
    if shared.version ~= nil and not (type(shared.version) == "string" and shared.version:find("^[%w%.%-]+$")) then return "version" end
    local count, on, cooldown = 0, {}, {}
    for k in pairs(shared.lists) do
        if not ns.BAR_NAMES[k] then return "a list for no bar" end
        if not (ns.EXTRAS_OF[k] or shared.extras[k]) then return "a list for an extra bar it hasn't: " .. k end
    end
    local keys = {}
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        if ns.EXTRAS_OF[key] or shared.extras[key] then keys[#keys + 1] = key end
    end
    for _, key in ipairs(keys) do
        local list, seen = shared.lists[key], {}
        local spells = not ns.AURA_BARS[key] -- a cooldown bar's: on one of them, not two
        if type(list) ~= "table" or #list > 40 then return "the " .. key .. " list" end
        for k, v in pairs(list) do
            if type(k) ~= "number" or not Word(v) or seen[v] then return "an entry on " .. key end
            if spells and cooldown[v] then return "on two cooldown bars: " .. v end
            seen[v], on[v] = true, true
            if spells then cooldown[v] = true end
            if v:find("^item:") and not v:find("^item:[1-9]%d*$") then return "an item key " .. v end
            if v:find("^slot:") and v ~= "slot:13" and v ~= "slot:14" then return "a slot key " .. v end
            if v:find("^hand:") and v ~= "hand:main" and v ~= "hand:off" then return "a hand key " .. v end
            if v:find("^hand:") and ns.BAR_KIND[key] ~= "buff" then return "a hand off the Buffs bar: " .. key end
            if v:find("^trinket:") and v ~= "trinket:1" and v ~= "trinket:2" then return "a trinket key " .. v end
            if v:find("^trinket:") and ns.BAR_KIND[key] ~= "buff" then return "a trinket off the Buffs bar: " .. key end
            if v:find("^proc:") then return "a proc's pulse key on a bar: " .. key end
            -- A spell pinned to one ID: a name, # and a whole ID, nothing else.
            local pinned = v:match("^[^#@]+#([1-9]%d*)$")
            if v:find("#", 1, true) and not (pinned and ID(tonumber(pinned))) then return "a pinned key " .. v end
        end
        count = count + #list
    end
    -- Each form's lists: a form with a list of its own (the game data's), the
    -- Cooldowns, Utility and Debuffs bars only (an extra Debuffs bar with
    -- it), an entry on one of a form's two cooldown bars, once on a Debuffs
    -- bar's. Not in the count: that's the bars' own lists (each form's
    -- starts as a copy).
    if type(shared.forms) ~= "table" then return "forms" end
    for form, lists in pairs(shared.forms) do
        if type(form) ~= "number" or ns.FORM_LISTS[form] ~= form or type(lists) ~= "table" then return "a form " .. tostring(form) end
        local cooldowns = {}
        for key, list in pairs(lists) do
            if not Swappable(key) or type(list) ~= "table" or #list > 40 then return "a form's list " .. tostring(key) end
            local inForm = ns.AURA_BARS[key] and {} or cooldowns
            for k, v in pairs(list) do
                if type(k) ~= "number" or not Word(v) or inForm[v] then return "an entry on a form's " .. key end
                if v:find("^hand:") then return "a hand on a form's " .. key end
                if v:find("^trinket:") then return "a trinket on a form's " .. key end
                if v:find("^proc:") then return "a proc's pulse key on a form's " .. key end
                inForm[v], on[v] = true, true
            end
        end
    end
    if shared.count ~= count then return "count" end
    -- (A join: a name with one before it on one of its bar's lists, a form's too.)
    for key, set in pairs(shared.joins) do
        if not ns.AURA_BARS[key] then return "joins on " .. tostring(key) end
        local after = {}
        for _, list in ipairs({ shared.lists[key] or {} }) do
            for i, v in ipairs(list) do if i > 1 then after[v] = true end end
        end
        for _, lists in pairs(shared.forms) do
            for i, v in ipairs(lists[key] or {}) do if i > 1 then after[v] = true end end
        end
        for name, v in pairs(set) do
            if v ~= true or not on[name] or not after[name] then return "a join " .. tostring(name) end
        end
    end
    -- Only when missing: a Buffs bar's only (Buffs 2's with it), names on its
    -- list, true each.
    if type(shared.only) ~= "table" then return "only" end
    for key, set in pairs(shared.only) do
        if ns.BAR_KIND[key] ~= "buff" or not shared.lists[key] or type(set) ~= "table" then
            return "only when missing on " .. tostring(key)
        end
        local listed = {}
        for _, v in ipairs(shared.lists[key]) do listed[v] = true end
        for name, v in pairs(set) do
            if v ~= true or not listed[name] then return "only when missing " .. tostring(name) end
        end
    end
    local picks = 0
    for name, v in pairs(shared.pick) do
        if v ~= true or not Word(name) then return "a pick" end
        picks = picks + 1
    end
    if picks ~= shared.picks or picks > 400 then return "picks" end
    for name, v in pairs(shared.style) do
        if v ~= "long" or not Word(name) then return "a style" end
    end
    for name, ids in pairs(shared.added) do
        if not on[name] or #ids < 1 or #ids > 10 or name:find("#", 1, true) then return "added " .. tostring(name) end
        for _, id in pairs(ids) do
            if not ID(id) then return "an added ID" end
        end
    end
    -- Each entry's own countdown look: names on its lists, a font this
    -- version has and a whole size from 50 to 150, at least one of them.
    if type(shared.looks) ~= "table" then return "looks" end
    local fonts, looks = {}, 0
    for _, key in ipairs(ns.FONT_KEYS) do fonts[key] = true end
    for name, look in pairs(shared.looks) do
        if not on[name] or type(look) ~= "table" or not (look.font or look.size or look.reagents) then return "a look " .. tostring(name) end
        for field, v in pairs(look) do
            if field == "font" then
                if not fonts[v] then return "a look's font" end
            elseif field == "size" then
                if not (type(v) == "number" and v == math.floor(v) and v >= 50 and v <= 150) then return "a look's size" end
            elseif field == "reagents" then
                if v ~= true then return "a look's reagents" end
            else
                return "a look's " .. tostring(field)
            end
        end
        looks = looks + 1
    end
    if looks > 200 then return "looks" end
    -- Warn at: the Buffs and Debuffs bars' only, names on that bar's lists
    -- (a form's too), a whole number of seconds from 1 to an hour each.
    if type(shared.warns) ~= "table" then return "warns" end
    for key, set in pairs(shared.warns) do
        if not ns.AURA_BARS[key] or not shared.lists[key] or type(set) ~= "table" then return "warns on " .. tostring(key) end
        local listed = {}
        for _, v in ipairs(shared.lists[key]) do listed[v] = true end
        for _, lists in pairs(shared.forms) do
            for _, v in ipairs(lists[key] or {}) do listed[v] = true end
        end
        for name, v in pairs(set) do
            if not listed[name] or not (type(v) == "number" and v == math.floor(v) and v >= 1 and v <= 3600) then
                return "a warning " .. tostring(name)
            end
        end
    end
    -- Colour by time left: the Buffs and Debuffs bars' only, names on that
    -- bar's lists (a form's too), five each: two whole seconds from 1 to 60,
    -- the first over the second, then three of its six colours or "#rrggbb".
    if type(shared.times) ~= "table" then return "times" end
    local timeKeys = { green = true, yellow = true, orange = true, red = true, white = true, purple = true }
    for key, set in pairs(shared.times) do
        if not ns.AURA_BARS[key] or not shared.lists[key] or type(set) ~= "table" then return "times on " .. tostring(key) end
        local listed = {}
        for _, v in ipairs(shared.lists[key]) do listed[v] = true end
        for _, lists in pairs(shared.forms) do
            for _, v in ipairs(lists[key] or {}) do listed[v] = true end
        end
        for name, v in pairs(set) do
            local count = 0
            for _ in pairs(type(v) == "table" and v or {}) do count = count + 1 end
            local function Second(n) return type(n) == "number" and n == math.floor(n) and n >= 1 and n <= 60 end
            if not listed[name] or count ~= 5 or not (Second(v[1]) and Second(v[2]) and v[2] < v[1]) then return "a time colour " .. tostring(name) end
            for i = 3, 5 do
                local c = v[i]
                if not (timeKeys[c] or (type(c) == "string" and c:find("^#%x%x%x%x%x%x$") and c == c:lower())) then
                    return "a time colour " .. tostring(name) .. " " .. tostring(c)
                end
            end
        end
    end
    -- Play a sound: the Buffs and Debuffs bars' only, names on that bar's
    -- lists (a form's too), never a weapon enchant, one of the pulse's
    -- sounds but None each.
    -- (Sound when the buff ends the same, in endSounds.)
    if type(shared.sounds) ~= "table" then return "sounds" end
    if type(shared.endSounds) ~= "table" then return "end sounds" end
    local soundKeys = {}
    for _, key in ipairs(ns.PULSE_SOUND_KEYS) do soundKeys[key] = key ~= "none" or nil end
    for _, sounds in ipairs({ shared.sounds, shared.endSounds }) do
        for key, set in pairs(sounds) do
            if not ns.AURA_BARS[key] or not shared.lists[key] or type(set) ~= "table" then return "sounds on " .. tostring(key) end
            local listed = {}
            for _, v in ipairs(shared.lists[key]) do listed[v] = true end
            for _, lists in pairs(shared.forms) do
                for _, v in ipairs(lists[key] or {}) do listed[v] = true end
            end
            for name, v in pairs(set) do
                if not listed[name] or not soundKeys[v] or name:find("^hand:") or ns.WEAPON_ENCHANTS[name] then
                    return "a sound " .. tostring(name)
                end
            end
        end
    end
    -- An icon's own size: a bar it has, names on that bar's lists (a form's
    -- too), a whole percent from 50 to 150 each.
    if type(shared.sizes) ~= "table" then return "sizes" end
    for key, set in pairs(shared.sizes) do
        if not shared.lists[key] or type(set) ~= "table" then return "sizes on " .. tostring(key) end
        local listed = {}
        for _, v in ipairs(shared.lists[key]) do listed[v] = true end
        for _, lists in pairs(shared.forms) do
            for _, v in ipairs(lists[key] or {}) do listed[v] = true end
        end
        for name, v in pairs(set) do
            if not listed[name] or not (type(v) == "number" and v == math.floor(v) and v >= 50 and v <= 150) then
                return "a size " .. tostring(name)
            end
        end
    end
    -- Show the trap I last laid: a Cooldowns or Utility bar it has (an
    -- extra one too), traps on that bar's lists (a form's too), true each.
    if type(shared.traps) ~= "table" then return "traps" end
    local trapNames = { ["Freezing Trap"] = true, ["Immolation Trap"] = true, ["Frost Trap"] = true, ["Explosive Trap"] = true }
    for key, set in pairs(shared.traps) do
        if ns.AURA_BARS[key] or not shared.lists[key] or type(set) ~= "table" then return "traps on " .. tostring(key) end
        local listed = {}
        for _, v in ipairs(shared.lists[key]) do listed[v] = true end
        for _, lists in pairs(shared.forms) do
            for _, v in ipairs(lists[key] or {}) do listed[v] = true end
        end
        for name, v in pairs(set) do
            if v ~= true or not listed[name] or not trapNames[name:match("^[^@#]+")] then return "a trap " .. tostring(name) end
        end
    end
    -- Each entry's own ticks: only the nine carried, each on a bar of a kind
    -- that has it, names on that bar's lists (a form's too), true each;
    -- Count ticks only for one that ticks, Others only for a hand's enchant.
    if type(shared.options) ~= "table" then return "options" end
    local kinds = { countTicks = { debuff = true, cd = true, util = true }, glowMissing = { buff = true, debuff = true },
        glowActive = { buff = true, debuff = true }, handOthers = { buff = true }, dimUntilWarn = { buff = true, debuff = true },
        missingPicks = { buff = true, debuff = true }, hideWithPet = { buff = true }, onlyInInstances = { buff = true },
        cooldownOnly = { cd = true, util = true }, mineOnly = { buff = true }, everyCopy = { buff = true },
        rangeOff = { cd = true, util = true }, glowReady = { cd = true, util = true, debuff = true },
        hideInBattlegrounds = { buff = true } }
    for field, sets in pairs(shared.options) do
        if not kinds[field] or type(sets) ~= "table" then return "an option " .. tostring(field) end
        for key, set in pairs(sets) do
            local kind = type(key) == "string" and key:match("^(%a+)%d?$")
            if not (kind and kinds[field][kind]) or not shared.lists[key] or type(set) ~= "table" then
                return field .. " on " .. tostring(key)
            end
            local listed = {}
            for _, v in ipairs(shared.lists[key]) do listed[v] = true end
            for _, lists in pairs(shared.forms) do
                for _, v in ipairs(lists[key] or {}) do listed[v] = true end
            end
            for name, v in pairs(set) do
                if v ~= true or not listed[name] then return field .. " " .. tostring(name) end
                if field == "countTicks" and not ns.TICK_PERIODS[name:match("^[^@#]+")] then return "ticks counted for " .. name end
                if field == "handOthers" and name ~= "hand:main" and name ~= "hand:off" then return "others only on " .. name end
                if field == "mineOnly" and name:find("^hand:") then return "mine only on " .. name end
                if field == "everyCopy" and name:find("^hand:") then return "every copy on " .. name end
            end
        end
    end
    local glow = shared.glowSize
    if glow ~= nil and not (type(glow) == "number" and glow == math.floor(glow) and glow >= 50 and glow <= 150 and glow ~= 100) then
        return "a glow size"
    end
    local setup = shared.setup
    if setup == nil then return "" end
    local share = {}
    for _, key in ipairs(ns.SHARE_LOOK) do share[key] = true end
    for key, v in pairs(setup.look) do
        if not share[key] or not ns.Valid(key, v) then return "a look setting " .. tostring(key) end
    end
    local fields = {}
    for _, field in ipairs(ns.SHARE_BAR_FIELDS) do fields[field] = true end
    for key, bar in pairs(setup.bars) do
        if not ns.BAR_NAMES[key] then return "a bar " .. tostring(key) end
        for field, v in pairs(bar) do
            if not fields[field] then return "a bar setting " .. tostring(field) end
            if (field == "x" or field == "y") and not (type(v) == "number" and math.abs(v) < 4000) then return "a spot" end
            if field == "size" and not (type(v) == "number" and v >= 20 and v <= 64) then return "a size" end
            -- Glow for more procs: a cooldown bar's, true or false.
            if field == "glowProcs" and (type(v) ~= "boolean" or key:find("^buff") or key:find("^debuff")) then
                return "glow for more procs on " .. key
            end
            -- Show only when I can't afford it: the same.
            if field == "onlyShort" and (type(v) ~= "boolean" or key:find("^buff") or key:find("^debuff")) then
                return "show only when I can't afford it on " .. key
            end
            -- Light up for anyone's debuffs: a Debuffs bar's, true or false.
            if field == "anyCaster" and (type(v) ~= "boolean" or not key:find("^debuff")) then
                return "anyone's debuffs on " .. key
            end
            -- Watch: a Debuffs bar's, your target or your focus.
            if field == "watch" and (not (v == "target" or v == "focus") or not key:find("^debuff")) then
                return "watch on " .. key
            end
            -- Hide when: its ticks true or false, the forms picked as their
            -- lists' numbers, and Any or All.
            if field:find("^hide") and field ~= "hidePet" and field ~= "hideOutside" then
                local good = type(v) == "boolean"
                if field == "hideForms" then good = type(v) == "string" and v:find("^%d+[,%d]*$") ~= nil end
                if field == "hideMatch" then good = v == "any" or v == "all" end
                if not good then return "hide when on " .. key end
            end
        end
    end
    local layoutKeys = { on = true, preset = true, base = true, left = true, right = true, gap = true, spacing = true,
        above = true, below = true, hidden = true, beside = true, freeStack = true, closeRows = true, stackX = true, stackY = true }
    for field, v in pairs(setup.layout) do
        if not layoutKeys[field] then return "a layout setting " .. tostring(field) end
        if (field == "freeStack" or field == "closeRows") and type(v) ~= "boolean" then return "a layout tick " .. field end
        if (field == "stackX" or field == "stackY") and not (type(v) == "number" and v == v and math.abs(v) < 4000) then
            return "the stack's spot"
        end
        if (field == "left" or field == "right") and not ns.BAR_NAMES[v] then return "a side" end
        if (field == "above" or field == "below") then
            for _, key in pairs(v) do
                -- (a bar's, the Totems bar's, or the cast bar's)
                if not (ns.BAR_NAMES[key] or key == ns.TOTEM_ROW or key == ns.CAST_ROW) then return "a row" end
            end
        end
    end
    for id, colour in pairs(setup.colours) do
        if not ID(id) or not ns.Valid("barColour", colour) then return "a colour" end
        -- Custom only with its own colour beside it.
        if colour == ns.CUSTOM and ns.Hex(setup.custom[id]) ~= setup.custom[id] then return "a custom colour" end
    end
    for id in pairs(setup.custom) do
        if setup.colours[id] ~= ns.CUSTOM then return "a custom colour for a bar not in Custom" end
    end
    for _, key in ipairs(ns.COLOUR_SETTINGS) do
        if setup.look[key] == ns.CUSTOM and not ns.Hex(setup.look[key .. "Custom"]) then return "Custom with no colour: " .. key end
    end
    -- Parts: only those a string can switch on, each true.
    local known = {}
    for _, part in ipairs(ns.SHARE_PARTS) do known[part.key] = true end
    for key, v in pairs(setup.parts or {}) do
        if not known[key] or v ~= true then return "a part " .. tostring(key) end
    end
    -- What a string from its version says nothing of (yours stay): settings
    -- strings carry, true each; or nil.
    if setup.keep ~= nil then
        if type(setup.keep) ~= "table" then return "keep" end
        for key, v in pairs(setup.keep.look or {}) do
            if not share[key] or v ~= true then return "a look setting kept " .. tostring(key) end
        end
        for key, bar in pairs(setup.keep.bars or {}) do
            if not ns.BAR_NAMES[key] or type(bar) ~= "table" then return "a bar kept " .. tostring(key) end
            for field, v in pairs(bar) do
                if not fields[field] or v ~= true then return "a bar setting kept " .. tostring(field) end
            end
        end
    end
    return ""
end

-- Every value a shared profile carries, read from the game as it is now: the
-- look, each bar's settings, the layout and the Tracked Bar colours.
function H.SetupNow(ns)
    local look = {}
    for _, key in ipairs(ns.SHARE_LOOK) do look[key] = ns.Get(key) end
    local bars = {}
    for _, key in ipairs(ns.BAR_KEYS) do
        local data, own = ns.BarData(key), {}
        for _, field in ipairs(ns.SHARE_BAR_FIELDS) do own[field] = data[field] end
        bars[key] = own
    end
    local layout, saved = {}, ns.LayoutData()
    for _, field in ipairs({ "on", "preset", "base", "gap", "spacing", "left", "right", "above", "below", "hidden", "beside",
        "freeStack", "closeRows", "stackX", "stackY" }) do
        layout[field] = saved[field]
    end
    local colours, custom, saved, kept = {}, {}, ns.BarColours()
    for id, colour in pairs(saved) do colours[id] = colour end
    for id, hex in pairs(kept) do custom[id] = hex end
    return H.Text({ look = look, bars = bars, layout = layout, colours = colours, custom = custom })
end

-- The profile you're on, as its lists, and the bars swapping with your form.
function H.ProfileNow(ns)
    local lists, swap = {}, {}
    for _, key in ipairs(ns.BAR_KEYS) do
        lists[key] = ns.ActiveList(key)
        if ns.Swaps(key) then swap[key] = true end
    end
    return H.Text({ lists = lists, buff = ns.Joins("buff"), debuff = ns.Joins("debuff"), pick = ns.PulsePicks(),
        style = ns.PulseStyles(), swap = swap })
end

-- Watches what draws the look again: a function giving the parts drawn
-- since, in order of name, each once.
function H.Spy(ns)
    local called = {}
    for _, spy in ipairs({ { ns.Style, "ApplyFont", "font" }, { ns.Bars, "ApplyDecor", "icon decor" },
        { ns.Bars, "ApplyGlow", "icon glow" }, { ns.Bars, "ApplyKeybinds", "icon keys" }, { ns.Skin, "ApplyBarLook", "restyled bars" },
        { ns.Resource, "Apply", "display" }, { ns.CastBar, "Apply", "cast bar" }, { ns.RaidTimers, "Apply", "raid timers" } }) do
        local module, method, label = spy[1], spy[2], spy[3]
        local original = module[method]
        module[method] = function(...)
            called[label] = true
            return original(...)
        end
    end
    return function()
        local list = {}
        for label in pairs(called) do list[#list + 1] = label end
        table.sort(list)
        return table.concat(list, ", ")
    end
end

-- Settings a shared profile never carries: parts on by default (a string
-- never switches one back on), and the window's own. (The parts it
-- switches on are ns.SHARE_PARTS.)
H.NOT_SHARED = { "prdByAmount", "prdQueued", -- (28 Nov 2026: not in strings yet; a part each, with a letter, later)
    "queuedSpell", -- (Show queued spell, 6 Dec 2026: kept out like Show queued swing cost)
    "announceSay", "announceYell", "announceEmote", "announceParty", "announceRaid", "announceSapped", "announceUsed", "announceReady", -- (Announce's channels, 22 Dec 2026: where you talk, not the look)
    "iconTips", "iconTipsCombat", "buffClickCast", -- (Tooltips on icons, 19 Dec 2026, and Click a buff to cast it: how you use your mouse, not the look)
    "prdHighlight", -- (Highlight power and its three levels, 9 Dec 2026: kept out like Colour by amount)
    "prdHigh1", "prdHigh1At", "prdHigh1Colour", "prdHigh1ColourCustom", "prdHigh1Glow",
    "prdHigh2", "prdHigh2At", "prdHigh2Colour", "prdHigh2ColourCustom", "prdHigh2Glow",
    "prdHigh3", "prdHigh3At", "prdHigh3Colour", "prdHigh3ColourCustom", "prdHigh3Glow", "prdHighFull",
    "swingBoth", -- (Melee and Auto Shot together, 9 Dec 2026: kept out like the highlight)
    "prdCost", "prdCostSpell", -- (Show spell cost, 18 Dec 2026: kept out like the highlight)
    "skin", "prdSkin", "groupFamilies", "oocIgnoreTarget", "ammoSwap", "listItems", "listRanks", "listTicked", "accent", "windowScale", "layoutPreview",
    "growArrows", "snapGrid", "snapSize", "minimap", "minimapAngle", "minimapFree", "minimapX", "minimapY", "talentSwitch", "updateNotice", "noWhatsNew",
    "keybindsPlain", "totemTime", "anyStance" }
-- The Resource fill's own settings (Fill.lua, FillBars.lua) stay yours: a
-- shared profile carries none of them, its two ticks included, so a string
-- never switches it on or changes how it looks. (Saved for the whole
-- account, as every setting here is; it is the string they are kept out of.)
for _, key in ipairs({ "fill", "fillBars", "fillStyle", "fillMove", "fillStrength", "fillDarkness", "fillBubbles", "fillFlash", "fillLine",
    "fillDim", "fillCost", "fillMana", "fillManaCustom", "fillRage", "fillRageCustom", "fillEnergy",
    "fillEnergyCustom" }) do
    H.NOT_SHARED[#H.NOT_SHARED + 1] = key
end
-- The DoTs page's own settings (Dots.lua, DotsBand.lua) stay yours, as the
-- Resource fill's do: a shared profile carries none of them, its master tick
-- included, so a string never switches the band on or changes how it looks.
for _, key in ipairs({ "dots", "dotBand", "dotLine", "dotSkull", "dotList", "dotOthers", "dotNameplates",
    "dotBandColour", "dotBandColourCustom", "dotLineColour", "dotLineColourCustom", "dotBandStrength", "dotSize",
    "dotSpacing", "dotRowHeight", "dotPerRow", "dotGrow", "dotWrap", "dotNumbers", "dotTimer", "dotAmber",
    "dotProcs", "dotOutOfCombat", "dotX", "dotY" }) do
    H.NOT_SHARED[#H.NOT_SHARED + 1] = key
end
-- Proc alerts (ProcAlerts.lua, 23 Dec 2026) stay yours too.
for _, key in ipairs({ "procAlerts", "procAlertSize", "procAlertEach", "procAlertSound", "procAlertGlow" }) do
    H.NOT_SHARED[#H.NOT_SHARED + 1] = key
end
-- So do Trigger glows (TriggerGlows.lua, 29 Dec 2026), colours included.
for _, key in ipairs({ "triggerInterrupt", "triggerBreak", "triggerActionBars", "triggerInterruptColour", "triggerInterruptColourCustom",
    "triggerBreakColour", "triggerBreakColourCustom", "triggerDispel", "triggerDispelColour", "triggerDispelColourCustom",
    "missingCooldownColour", "missingCooldownColourCustom",
    "skyriding", "skyridingSize", "skyridingSpacing" }) do -- (and the retail Skyriding bar, 1 Jan 2027) -- (and Show cooldowns while missing's colour, 31 Dec 2026)
    H.NOT_SHARED[#H.NOT_SHARED + 1] = key
end
-- So does the Shield arc (ShieldArc.lua, 28 Dec 2026).
for _, key in ipairs({ "shieldArc", "shieldArcStyle", "shieldArcColour", "shieldArcFull", "shieldArcAmount", "shieldArcSize", "shieldArcShadowform", "shieldArcGhost" }) do
    H.NOT_SHARED[#H.NOT_SHARED + 1] = key
end
-- Every part a string can switch on, in order, with its letter.
H.PARTS = "useBars=u prdCombo=c prdEnergy=e prdText=t keybinds=k keyPressGlow=g castBar=b swingTimer=s castBatch=h castTicks=m"
    .. " castLatency=l pullTimer=r raidWarnings=w bossCasts=o pulse=p pulseProcs=q totemBar=x prdVertical=v"

-- Every setting is either shared or kept out, on purpose -------------------------------------------
-- A setting added later must be put on one side or the other.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true })
    local sides, both = {}, {}
    for _, key in ipairs(ns.SHARE_LOOK) do sides[key] = "shared" end
    for _, part in ipairs(ns.SHARE_PARTS) do
        if sides[part.key] then both[#both + 1] = part.key end
        sides[part.key] = "part"
    end
    for _, key in ipairs(H.NOT_SHARED) do
        if sides[key] then both[#both + 1] = key end
        sides[key] = "kept"
    end
    local loose = {}
    for key in pairs(ns.DEFAULTS) do
        if not sides[key] then loose[#loose + 1] = key end
    end
    for key in pairs(sides) do
        if ns.DEFAULTS[key] == nil then loose[#loose + 1] = key .. " (no such setting)" end
    end
    table.sort(loose)
    Equal(table.concat(loose, ", ") .. "|" .. table.concat(both, ", "), "|",
        "every setting is shared or kept out, none both: the look goes, a tick switching a part on or off never does")
    local barChecks, fields = ns.ProfileShare.BAR_CHECKS, {}
    for _, field in ipairs(ns.SHARE_BAR_FIELDS) do fields[#fields + 1] = field .. (barChecks[field] and "" or " unchecked") end
    for field in pairs(barChecks) do
        local found = false
        for _, f in ipairs(ns.SHARE_BAR_FIELDS) do found = found or f == field end
        if not found then fields[#fields + 1] = field .. " not shared" end
    end
    Equal(table.concat(fields, ","), "size,heightPct,spacing,perRow,whenReady,onCooldown,dimUnusable,dimOpacity,outOfCombat,showMissing,"
        .. "onlyMissing,greyedNoTarget,showNames,showTimer,showAuras,showGCD,selfDebuffs,grow,wrap,point,x,y,tickAt,tickSize,tickColour,"
        .. "tickFrom,tickEdge,tickCustom,glowProcs,onlyShort,keepColour,hidePet,hideOutside,missingColour,debuffKeys,anyCaster,watch,closeGaps,"
        .. "hideMounted,hideTaxi,hideResting,hideForm,hideForms,hideNoTarget,hideNoEnemy,hideRange,hideMatch,hideSkyriding,onlySkyriding,missingCooldown,"
        .. "mouseover,followCursor,followX,followY,focusPlate,focusSide,focusX,focusY,combatMode,ignoreRange",
        "each bar setting shared has its own check, and only those; Swap with my form isn't one (it's the profile's)")
    -- Every bar setting a bar keeps is shared (ns.BarData), Glow for more
    -- procs too since 15 Nov 2026: none left behind.
    local data, kept = ns.BarData("cd"), {}
    for field in pairs(data) do
        local found = false
        for _, f in ipairs(ns.SHARE_BAR_FIELDS) do found = found or f == field end
        if not found then kept[#kept + 1] = field end
    end
    table.sort(kept)
    Equal(table.concat(kept, ","), "", "every setting a bar keeps goes with the look and layout")
    -- Glow for more procs: a plain true or false.
    local procChecks = {}
    for _, value in ipairs({ true, false, "true", 1 }) do procChecks[#procChecks + 1] = tostring(barChecks.glowProcs(value)) end
    Equal(table.concat(procChecks, " "), "true true false false", "Glow for more procs is true or false")
    -- Show the global cooldown: a plain true or false, false left out.
    local gcdChecks = {}
    for _, value in ipairs({ true, false, "true", 1 }) do gcdChecks[#gcdChecks + 1] = tostring(barChecks.showGCD(value)) end
    Equal(table.concat(gcdChecks, " "), "true true false false", "Show the global cooldown is true or false")
    -- On cooldown takes When ready's three choices and nothing else; its
    -- tick is a plain true or false.
    local checks = {}
    for _, value in ipairs({ "show", "dim", "hide", "fade", "Dim", 1, true }) do
        checks[#checks + 1] = tostring(barChecks.onCooldown(value))
    end
    for _, value in ipairs({ true, false, "true", 1 }) do checks[#checks + 1] = tostring(barChecks.dimUnusable(value)) end
    Equal(table.concat(checks, " "), "true true true false false false false true true false false",
        "On cooldown is Show, Dim or Hide; Dim when you can't cast it is true or false")
    -- Dimmed icons: a number from 10 to 90 (percent), nothing else.
    checks = {}
    for _, value in ipairs({ 10, 40, 90, 55, 5, 95, 0, -40, "40", true, 0 / 0, math.huge }) do
        checks[#checks + 1] = tostring(barChecks.dimOpacity(value))
    end
    Equal(table.concat(checks, " "), "true true true true false false false false false false false false",
        "Dimmed icons is a number from 10 to 90")
end

-- A full profile, out and back ----------------------------------------------------------------------
-- Every list, join, pulse tick and Long style, a spell added by ID, and a
-- look, bar settings, a layout and Tracked Bar colours unlike the defaults.
-- Read back, it's the same; imported on another account with its look and
-- layout, that account's profile and setup are the same, and it shares the
-- very same string. Settings a string never carries stay the importer's own.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, barStyle = "split", barColour = "blue",
        barTexture = "raid", font = "arial", iconBorder = "icon", iconShadow = "bar", barDarkness = 40, thickEdges = true,
        readyGlow = "edge", keybindPosition = "TOP", iconStyle = "blizzard",
        keybindSize = 120, barScale = 110, prdHideRepeat = false, prdHealth = "green", castHeight = 24, castIcon = false,
        swingColour = "purple", pullColour = "class", warningFont = "morpheus", warningShadow = false, raidSize = 120,
        pulseSize = 300, pulseSound = "bell", pulseMaster = true, pulseX = -120, pulseY = 85.5,
        -- Parts it switches on (keybinds, pulse); the rest never shared, each account's own.
        accent = "teal", keybinds = true, pulse = true, minimap = false, growArrows = true, listItems = true })
    local P, B, L = ns.ProfileShare, ns.Bars, ns.Layout
    for key, list in pairs({ cd = { "Moonfire", "Wrath", "Mortal Strike", "slot:13", "family:healing", "Moonfire@1" },
        util = { "Overpower", "ammo", "item:118" }, buff = { "Thorns", "Mark of the Wild", "Power Word: Fortitude" },
        debuff = { "Moonfire", "Garrote" } }) do
        for _, entry in ipairs(list) do table.insert(ns.ActiveList(key), entry) end
    end
    ns.AddCustom("Power Word: Fortitude", { 1243 })
    ns.Joins("buff")["Mark of the Wild"] = true
    ns.SetPulsePick("Moonfire", true)
    ns.SetPulsePick("item:118", true)
    ns.SetPulseStyle("Moonfire", "long")
    ns.SetPulseStyle("Wrath", "long")
    B:Changed()
    B:SetOption("cd", "size", 48)
    B:SetOption("cd", "whenReady", "dim")
    B:SetOption("cd", "outOfCombat", "fade")
    B:SetOption("util", "onCooldown", "dim")
    B:SetOption("util", "dimUnusable", true)
    B:SetOption("util", "dimOpacity", 25)
    B:SetOption("util", "swapForm", true)
    -- Utility's own list for Bear Form, set up from the bar's page: made
    -- from its normal list without Overpower (Battle Stance only).
    ns.SetEditingForm(5)
    B:FormChanged()
    ns.SetEditingForm(nil)
    B:FormChanged()
    B:SetOption("util", "perRow", 6)
    B:SetOption("util", "showNames", true)
    B:SetOption("buff", "showMissing", true)
    B:SetOption("buff", "onlyMissing", true)
    B:SetOption("buff", "spacing", 2)
    B:SetOption("debuff", "selfDebuffs", true)
    B:SetOption("debuff", "showTimer", false)
    B:SetOption("debuff", "greyedNoTarget", true)
    L:Apply("sides")
    L:SetGap(3)
    L:TakeOut("util")
    ns.SetBarColour(1234, "blue")
    ns.SetBarColour(5678, "class")
    local profile, setup = H.ProfileNow(ns), H.SetupNow(ns)

    local ok, text, _, tried = H.Trap(P.Export)
    Equal(tostring(ok) .. " " .. #tried, "true 0", "Share makes a string, running nothing")
    Equal(text:sub(1, 6) .. " " .. tostring(text:sub(7):find("^[%w%+/]+=*$") ~= nil), "FECM1: true",
        "it starts FECM1: and the rest is plain Base64, which survives chat")
    Equal(#text < 2000, true, "a full profile fits in one Discord message (" .. #text .. " letters)")
    io.write("Share: a full profile with its look and layout is " .. #text .. " letters as a string.\n")
    Equal(P.Export(), text, "the same profile always makes the same string")

    local read, shared, why, readTried = H.Trap(P.Read, text)
    Equal(tostring(read) .. " " .. tostring(why) .. " " .. #readTried .. " " .. H.Sane(ns, shared) .. "|", "true nil 0 |",
        "read back: no error, nothing run, every value sane")
    Equal(tostring(shared.name) .. " | " .. shared.version .. " | " .. shared.skipped, "nil | dev | 0",
        "no name (by default it's your character's, and strings get posted in public), the version that made it, nothing left out")
    Equal(tostring(text:find("Zriel", 1, true)), "nil", "the character's name is nowhere in it")
    Equal(H.Text({ lists = shared.lists, buff = shared.joins.buff, debuff = shared.joins.debuff or {}, pick = shared.pick,
        style = shared.style, swap = shared.swap }), profile,
        "every list, join, pulse tick and Long style comes back the same, and the bars swapping with your form")
    Equal(H.Text(shared.added), H.Text({ ["Power Word: Fortitude"] = { 1243 } }), "and the spell added by ID, with its ID")
    local look = {}
    for _, key in ipairs(ns.SHARE_LOOK) do
        if ns.Get(key) ~= ns.DEFAULTS[key] then look[key] = ns.Get(key) end
    end
    Equal(H.Text(shared.setup.look), H.Text(look), "the look: every shared setting unlike the default, and no other")
    Equal(tostring(shared.setup.look.barDarkness) .. " " .. tostring(shared.setup.look.thickEdges), "40 true",
        "the bars' darkness and thick edges among it")
    Equal(tostring(shared.setup.look.accent) .. " " .. tostring(shared.setup.look.keybinds) .. " " .. tostring(shared.setup.look.castBar)
        .. " " .. tostring(shared.setup.look.pulse), "nil nil nil nil", "never the accent, nor a tick that switches a part on")
    local cd, debuff, util = shared.setup.bars.cd, shared.setup.bars.debuff, shared.setup.bars.util
    Equal(cd.size .. " " .. cd.whenReady .. " " .. cd.outOfCombat .. " " .. tostring(cd.showTimer) .. " " .. tostring(cd.showNames)
        .. " | " .. tostring(debuff.showTimer) .. " " .. tostring(debuff.selfDebuffs), "48 dim fade nil nil | false true",
        "each bar's settings unlike the defaults, and only those")
    Equal(tostring(util.onCooldown) .. " " .. tostring(util.dimUnusable) .. " " .. tostring(cd.onCooldown) .. " "
        .. tostring(cd.dimUnusable), "dim true nil nil",
        "Utility's On cooldown and Dim when you can't cast it with them; Cooldowns' left out at their defaults")
    Equal(tostring(util.dimOpacity) .. " " .. tostring(cd.dimOpacity), "25 nil",
        "Utility's Dimmed icons with them; Cooldowns' left out at 40%, the default")
    Equal(H.Text(shared.swap) .. " " .. tostring(util.swapForm) .. " " .. tostring(cd.swapForm), '{["util"]=true} nil nil',
        "Utility's Swap with my form with the profile, beside its lists, not with the bar's settings; Cooldowns' left out, off")
    Equal(H.Text(shared.forms), H.Text({ [5] = { util = { "ammo", "item:118" } } }),
        "and Utility's own list for Bear Form, as made from its normal one")
    local buff = shared.setup.bars.buff
    Equal(tostring(buff.onlyMissing) .. " " .. tostring(buff.showMissing) .. " " .. tostring(debuff.onlyMissing) .. " "
        .. tostring(cd.onlyMissing), "true true nil nil",
        "the Buffs bar's Only show missing with them, and its missing ones greyed kept beside it")
    Equal(tostring(debuff.greyedNoTarget) .. " " .. tostring(buff.greyedNoTarget) .. " " .. tostring(cd.greyedNoTarget), "true nil nil",
        "the Debuffs bar's Keep them greyed with no target with them; the other bars have none")
    Equal(tostring(cd.point) .. " " .. tostring(cd.x) .. " " .. tostring(cd.wrap) .. " " .. tostring(debuff.grow) .. " | "
        .. tostring(util.point == ns.BarData("util").point and util.x == ns.BarData("util").x and util.y == ns.BarData("util").y),
        "nil nil nil nil | true", "no spot or way to grow for a bar the layout places (it works them out again), a bar taken out keeps its spot")
    Equal(H.Text(shared.setup.colours), H.Text({ [1234] = "blue", [5678] = "class" }), "Tracked Bar colours")
    Equal(shared.setup.layout.preset .. " " .. shared.setup.layout.gap .. " " .. tostring(shared.setup.layout.hidden.util)
        .. " " .. shared.setup.layout.left .. " " .. shared.setup.layout.right, "sides 3 true buff debuff", "and the layout")
    Equal(P.Describe(shared), "Holds 14 bar entries and 2 pulse ticks, with icons for 1 form and its look and layout.",
        "said in a line: the bars' own entries (not Bear Form's copies again), and the one form with icons of its own")
    -- Move the stack on its own and Close up empty rows (6 Dec 2026): the
    -- layout's own, as gap is, left out while off; the stack's spot with them.
    Equal(tostring(shared.setup.layout.freeStack) .. " " .. tostring(shared.setup.layout.closeRows) .. " "
        .. tostring(shared.setup.layout.stackX), "nil nil nil", "off, and no spot of the stack's own: none of them in the string")
    do
        local layout = ns.LayoutData()
        layout.freeStack, layout.closeRows, layout.stackX, layout.stackY = true, true, 120, -240
        local moved = P.Read(P.Export()).setup.layout
        Equal(table.concat({ tostring(moved.freeStack), tostring(moved.closeRows), tostring(moved.stackX), tostring(moved.stackY) }, " "),
            "true true 120 -240", "ticked, with a spot: both ticks and the spot go with the layout")
        layout.stackX = 5000
        moved = P.Read(P.Export()).setup.layout
        Equal(tostring(moved.stackX) .. " " .. tostring(moved.stackY) .. " " .. tostring(ns.LayoutData().stackX),
            "nil nil nil", "a spot off the screen is never kept, so never shared")
        layout = ns.LayoutData()
        layout.freeStack, layout.closeRows = false, false
    end

    -- Another account: its own profile and settings.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true, accent = "orange", keybinds = false, listItems = false })
    ns2.Bars:Assign("Wrath", "cd")
    local db = ForeverEnhancedCooldownManagerDB
    local own = ns2.ProfileName()
    local ownBefore = H.Text(db.profiles[own])
    local shared2 = ns2.ProfileShare.Read(text)
    local redrawn = H.Spy(ns2)
    -- The box's name when none is typed (the string has none).
    local ran, done, message, importTried, name = H.Trap(ns2.ProfileShare.Import, ns2.ProfileShare.IMPORTED, shared2, true)
    Equal(redrawn(), "cast bar, display, font, icon decor, icon glow, icon keys, raid timers, restyled bars",
        "everything that shows the look is drawn again, as the pages do on a change")
    Equal(tostring(ran and done) .. " " .. #importTried .. " | " .. tostring(name) .. " | " .. tostring(message),
        "true 0 | Shared profile | Imported Shared profile with its look and layout, and switched to it. Also turned on 2 of its"
        .. " settings.",
        "imported with its look and layout, running nothing, as \"Shared profile\" when no name is typed")
    Equal(ns2.ProfileName() .. " | " .. tostring(db.chars["Player-1-0077"]), "Shared profile | Shared profile",
        "and this character switched to it")
    Equal(H.ProfileNow(ns2), profile, "every list, join, pulse tick and Long style the same")
    Equal(H.SetupNow(ns2), setup, "the look, every bar's settings and spot, the layout and the colours the same")
    Equal(ns2.Get("barDarkness") .. " " .. tostring(ns2.Get("thickEdges")) .. " " .. tostring(S[ns2.CastBar.row.bar.inner[1]].shown),
        "40 true true", "the darkness and thick edges came too, on the cast bar at once")
    Equal(tostring(ns2.BarData("buff").onlyMissing) .. " " .. tostring(ns2.BarData("buff").showMissing) .. " "
        .. tostring(ns2.Bars:Get("buff").spots ~= nil and S[ns2.Bars.driver].events.UNIT_AURA),
        "true true true", "Only show missing came too, on the Buffs bar at once, hearing your buffs change")
    Equal(tostring(ns2.BarData("debuff").greyedNoTarget) .. " " .. tostring(ns2.BarData("buff").greyedNoTarget), "true false",
        "and Keep them greyed with no target, on the Debuffs bar")
    Equal(tostring(ns2.Swaps("util")) .. " " .. tostring(ns2.Swaps("cd")) .. " "
        .. tostring(S[ns2.Bars.driver].events.UPDATE_SHAPESHIFT_FORM) .. " | " .. H.Text(db.profiles["Shared profile"].swapForm) .. " "
        .. H.Text(db.profiles[own].swapForm), 'true false true | {["util"]=true} nil',
        "Swap with my form came too, on Utility only, in the new profile (yours as it was), hearing your form change at once")
    Equal(H.Text(db.profiles["Shared profile"].forms), H.Text({ [5] = { util = { "ammo", "item:118" } } }),
        "and Utility's own list for Bear Form")
    Equal(ns2.BarData("util").dimOpacity .. " " .. ns2.BarData("cd").dimOpacity, "25 40",
        "Utility's Dimmed icons came too; Cooldowns' at 40%")
    Equal(H.Text(ns2.CustomSpells()["Power Word: Fortitude"]), "{[1]=1243}", "the spell added by ID, added here too")
    Equal(H.Text(db.profiles[own]), ownBefore, "the importer's own profile is as it was")
    Equal(ns2.Get("accent") .. " " .. tostring(ns2.Get("keybinds")) .. " " .. tostring(ns2.Get("castBar")) .. " "
        .. tostring(ns2.Get("pulse")) .. " " .. tostring(ns2.Get("minimap")) .. " " .. tostring(ns2.Get("growArrows")) .. " "
        .. tostring(ns2.Get("listItems")), "orange true false true true false false",
        "the parts it has on come on (keybinds, the pulse); nothing the string doesn't carry changes: the accent, the window's own")
    Equal(ns2.ProfileShare.Export(), text, "and it shares the very same string back")
    Equal(table.concat((ns2.Bars:Mine("cd")), ","), "Moonfire,Wrath,slot:13,family:healing,Moonfire@1",
        "the bars show it: a druid's own, the warrior's spell left off")
    -- The Look page shows the darkness and thick edges that came with it.
    SlashCmdList.FECM("")
    FECMFrame:Select("look")
    Equal(tostring(S[FECMFrame.darkness.value].text) .. " " .. tostring(FECMFrame.thickEdges:GetChecked()), "40 true",
        "and the Look page shows the imported darkness and thick edges")
end

-- Only show missing in strings made before it -------------------------------------------------------
-- The Buffs bar's Only show missing goes with the look and layout like its
-- other settings. A string made before it (with none) reads as off, and so
-- does one on the Debuffs bar, which has none; anything but true or false is
-- left out.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetOption("buff", "onlyMissing", true)
    local function Lists() return { cd = {}, util = {}, buff = { "Thorns" }, debuff = {} } end
    -- Made by 1.5.8: missing buffs greyed, and nothing about Only show missing.
    local old = P.Read(H.String({ a = "1.5.8", l = Lists(), g = { s = {}, b = { buff = { showMissing = true } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. tostring(old.setup.bars.buff.onlyMissing), "|0 nil",
        "a string from before it reads as it did, with no Only show missing")
    local ok = P.Import("Old", old, true)
    Equal(tostring(ok) .. " " .. tostring(ns.BarData("buff").onlyMissing) .. " " .. tostring(ns.BarData("buff").showMissing) .. " "
        .. tostring(S[B.driver].events.UNIT_AURA), "true false true nil",
        "imported with its look: Only show missing off, its missing buffs greyed on, your buffs no longer heard")
    local odd = P.Read(H.String({ l = Lists(), g = { s = {}, b = { buff = { onlyMissing = true }, debuff = { onlyMissing = true } },
        l = {}, k = {} } }))
    P.Import("Odd", odd, true)
    Equal(tostring(ns.BarData("buff").onlyMissing) .. " " .. tostring(ns.BarData("debuff").onlyMissing),
        "true false", "on the Buffs bar it comes; on the Debuffs bar, which has none, it's off")
    local bad = P.Read(H.String({ l = Lists(), g = { s = {}, b = { buff = { onlyMissing = "yes" } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.bars.buff.onlyMissing), "|1 nil",
        "anything but true or false: left out, and counted")
    Equal(#printed, 0, "no errors")
end

-- Only when missing in strings ------------------------------------------------------------------------
-- The buffs ticked Only when missing go with the profile (m: "buff" ->
-- name -> true), beside its lists: imported with or without the look, into
-- the new profile only, and shared back the same. A string made before it
-- has none. On the Debuffs bar (which has none), a name not on the Buffs
-- bar's list, or anything but true: left out, and counted.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    local own = ns.ProfileName()
    for _, name in ipairs({ "Thorns", "Mark of the Wild" }) do B:SetAura("buff", name, true) end
    B:SetOnlyWhenMissing("buff", "Thorns", true)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. H.Text(shared.only) .. " | " .. P.Describe(shared),
        '|0 {["buff"]={["Thorns"]=true}} | Holds 2 bar entries, with its look and layout.',
        "Share: Thorns ticked Only when missing goes with the profile")
    local ok = P.Import("Mine", shared, false)
    Equal(tostring(ok) .. " " .. ns.ProfileName() .. " " .. tostring(B:OnlyWhenMissing("buff", "Thorns")) .. " "
        .. tostring(B:OnlyWhenMissing("buff", "Mark of the Wild")) .. " " .. H.Text(db.profiles.Mine.onlyWhenMissing.buff) .. " "
        .. H.Text(db.profiles[own].onlyWhenMissing.buff) .. " " .. tostring(S[B.driver].events.UNIT_AURA),
        'true Mine true false {["Thorns"]=true} {["Thorns"]=true} true',
        "imported without its look: the new profile has it (yours as it was), your buffs heard at once")
    Equal(P.Export(), text, "and it shares the very same string back")
    local function Lists() return { cd = {}, util = {}, buff = { "Thorns", "Mark of the Wild" }, debuff = { "Moonfire" } } end
    local old = P.Read(H.String({ a = "1.8.2", l = Lists() }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. H.Text(old.only), "|0 {}", "a string from before it: none, nothing left out")
    P.Import("Old", old, false)
    Equal(ns.ProfileName() .. " " .. tostring(next(ns.OnlyWhenMissing("buff"))) .. " " .. tostring(S[B.driver].events.UNIT_AURA),
        "Old nil nil", "imported: no buff ticked, your buffs no longer heard")
    local odd = P.Read(H.String({ l = Lists(), m = { buff = { Thorns = true, Wrath = true, ["Mark of the Wild"] = "yes" },
        debuff = { Moonfire = true } } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. H.Text(odd.only), '|3 {["buff"]={["Thorns"]=true}}',
        "a name not on the list, anything but true and the Debuffs bar: left out and counted; Thorns kept")
    local wrong = P.Read(H.String({ l = Lists(), m = "Thorns" }))
    Equal(H.Sane(ns, wrong) .. "|" .. wrong.skipped .. " " .. H.Text(wrong.only), "|1 {}", "not a table: left out, and counted")
    Equal(#printed, 0, "no errors")
end

-- Settings per spell in profiles and strings --------------------------------------------------------
-- Each entry's own countdown font and size (a player's idea; i: entry ->
-- { font, size }) go with the profile: kept at load only for entries on its
-- lists (a form's too) and only what this version can use, so a profile
-- from before them loads as it was; copied with Copy, sharing nothing;
-- shared and imported with or without the look, into the new profile only,
-- and shared back the same. A string made before them has none (an older
-- version reading a newer string counts i as 1 left out: KNOWN). Anything
-- odd is left out and counted. The fonts shipped with the addon go in a
-- shared look like the game's own.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local saved = { notesSeen = "dev", helpSeen = true, useBars = true, chars = { ["Player-1-0001"] = "Mine" }, profiles = {
        Mine = { cd = { "Moonfire" }, util = {}, buff = { "Thorns" }, debuff = {}, forms = { [5] = { cd = { "Growl" } } },
            spellLook = { Moonfire = { font = "barlow", size = 120 }, Thorns = { font = "comic", size = 80 }, Growl = { font = "saira" },
                Wrath = { font = "fira" }, Gone = "x", Starfire = { size = 500 } } },
        Old = { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } } }
    local ns = Start(saved)
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    local MINE = '{["Growl"]={["font"]="saira"},["Moonfire"]={["font"]="barlow",["size"]=120},["Thorns"]={["size"]=80}}'
    Equal(ns.ProfileName() .. " " .. H.Text(db.profiles.Mine.spellLook) .. " " .. tostring(db.profiles.Old.spellLook), "Mine " .. MINE .. " nil",
        "loaded: only entries on its lists (a form's too), each field this version uses; a profile from before them gets none")

    -- Copy: the new profile has them, sharing nothing with yours.
    ns.CopyProfile("Copy")
    local copy, mine = db.profiles.Copy.spellLook, db.profiles.Mine.spellLook
    Equal(ns.ProfileName() .. " " .. H.Text(copy) .. " " .. tostring(copy ~= mine and copy.Moonfire ~= mine.Moonfire), "Copy " .. MINE .. " true",
        "Copy carries each entry's own look, sharing nothing")
    B:SetSpellLook("Moonfire", "size", 90)
    Equal(copy.Moonfire.size .. " " .. mine.Moonfire.size, "90 120", "a change on the copy leaves the profile it came from as it was")
    -- An entry taken off its last list lets its look go; one still on another keeps it.
    B:Assign("Moonfire", nil)
    Equal(tostring(copy.Moonfire) .. " " .. tostring(mine.Moonfire ~= nil), "nil true", "off every list: its look goes, in that profile only")

    -- Share and Import.
    ns.UseProfile("Mine")
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. H.Text(shared.looks) .. " | " .. P.Describe(shared),
        "|0 " .. MINE .. " | Holds 2 bar entries, with icons for 1 form, own countdowns for 3 spells and its look and layout.",
        "Share: each entry's own look goes with the profile, and the line says so (commas, then and before the last)")
    local ok = P.Import("Theirs", shared, false)
    Equal(tostring(ok) .. " " .. ns.ProfileName() .. " " .. H.Text(db.profiles.Theirs.spellLook) .. " "
        .. ns.Style:LookKey(ns.SpellLook("Moonfire")) .. " " .. H.Text(db.profiles.Mine.spellLook),
        "true Theirs " .. MINE .. " barlow/120 " .. MINE, "imported without its look: the new profile has them, yours as it was")
    Equal(P.Export(), text, "and it shares the very same string back")
    P.Import("Theirs too", shared, true)
    Equal(H.Text(db.profiles["Theirs too"].spellLook), MINE, "with its look too")
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = { "Thorns" }, debuff = {} } end
    local old = P.Read(H.String({ a = "1.9.1", l = Lists() }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. H.Text(old.looks), "|0 {}", "a string from before them: none, nothing left out")
    P.Import("Old string", old, false)
    Equal(tostring(db.profiles["Old string"].spellLook) .. " " .. tostring(ns.SpellLook("Moonfire")) .. " " .. tostring(ns.HasSpellLooks()),
        "nil nil false", "imported: none")
    local odd = P.Read(H.String({ l = Lists(), i = { Moonfire = { font = "barlow", size = 120, colour = "red" }, Thorns = { font = "comic" },
        Wrath = { size = 100 }, Starfire = "big", [""] = { size = 90 } } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. H.Text(odd.looks), '|5 {["Moonfire"]={["font"]="barlow",["size"]=120}}',
        "a field this version doesn't know, a font it doesn't have, names not on its lists, not a look: left out and counted")
    local wrong = P.Read(H.String({ l = Lists(), i = "Moonfire" }))
    Equal(H.Sane(ns, wrong) .. "|" .. wrong.skipped .. " " .. H.Text(wrong.looks), "|1 {}", "not a table: left out, and counted")

    -- The fonts shipped with the addon in a shared look: kept as the game's are.
    local fonts = P.Read(H.String({ l = Lists(), g = { s = { font = "saira", warningFont = "fira", prdTextFont = "barlow" }, b = {}, l = {},
        k = {} } }))
    Equal(H.Sane(ns, fonts) .. "|" .. fonts.skipped .. " " .. fonts.setup.look.font .. " " .. fonts.setup.look.warningFont .. " "
        .. fonts.setup.look.prdTextFont, "|0 saira fira barlow", "the shipped fonts in a look: kept")
    local newer = P.Read(H.String({ l = Lists(), g = { s = { font = "expressway" }, b = {}, l = {}, k = {} } }))
    Equal(newer.skipped .. " " .. tostring(newer.setup.look.font), "1 nil", "a font this version doesn't have: left out, and counted")
    Equal(#printed, 0, "no errors")
end

-- Warn at N seconds left in profiles and strings ---------------------------------------------------
-- (A player's idea: Siphon Life at 3 seconds, Demon Armor at 10 minutes.)
-- Each aura bar's warned entries (t: bar -> name -> seconds) go with the
-- profile: kept at load only for an aura bar's entries on its list and a
-- whole number of seconds from 1 to an hour, so a profile from before
-- loads as it was; copied with Copy, sharing nothing; forgotten as an
-- entry leaves its bar; shared and imported with or without the look, into
-- the new profile only, and shared back the same. A string from before has
-- none; anything odd is left out and counted.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local saved = { notesSeen = "dev", helpSeen = true, useBars = true, chars = { ["Player-1-0001"] = "Mine" }, profiles = {
        Mine = { cd = { "Moonfire" }, util = {}, buff = { "Thorns" }, debuff = { "Moonfire" },
            warnAt = { buff = { Thorns = 600, Gone = 5, Moonfire = 3, Rejuvenation = 7.5 }, debuff = { Moonfire = 3, Wrath = 0 },
                cd = { Moonfire = 3 } } },
        Odd = { cd = {}, util = {}, buff = { "Thorns" }, debuff = {}, warnAt = { buff = { Thorns = 0 }, debuff = "x" } },
        Old = { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } } }
    local ns = Start(saved)
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    local MINE = '{["buff"]={["Thorns"]=600},["debuff"]={["Moonfire"]=3}}'
    Equal(ns.ProfileName() .. " " .. H.Text(db.profiles.Mine.warnAt) .. " " .. tostring(db.profiles.Old.warnAt) .. " "
        .. tostring(db.profiles.Odd.warnAt), "Mine " .. MINE .. " nil nil", "loaded: only an aura bar's entries on its list, whole"
        .. " seconds from 1 to an hour; a profile from before them, or with none left, keeps no table")
    Equal(tostring(B:WarnAt("buff", "Thorns")) .. " " .. tostring(B:WarnAt("debuff", "Moonfire")) .. " " .. tostring(B:WarnAt("cd", "Moonfire")),
        "600 3 nil", "read by bar and entry; none on the Cooldowns bar")

    -- Copy: the new profile has them, sharing nothing with yours.
    ns.CopyProfile("Copy")
    local copy, mine = db.profiles.Copy.warnAt, db.profiles.Mine.warnAt
    Equal(ns.ProfileName() .. " " .. H.Text(copy) .. " " .. tostring(copy ~= mine and copy.buff ~= mine.buff), "Copy " .. MINE .. " true",
        "Copy carries each warned entry, sharing nothing")
    B:SetWarnAt("buff", "Thorns", 300)
    Equal(copy.buff.Thorns .. " " .. mine.buff.Thorns, "300 600", "a change on the copy leaves the profile it came from as it was")
    -- Taken off its bar: its warning goes, in that profile only; put back, none.
    B:SetAura("debuff", "Moonfire", false)
    B:SetAura("debuff", "Moonfire", true)
    Equal(tostring(copy.debuff) .. " " .. tostring(mine.debuff.Moonfire) .. " " .. tostring(B:WarnAt("debuff", "Moonfire")), "nil 3 nil",
        "off its bar: forgotten there (and put back, none), in that profile only")
    -- Off again: Off (0) or nil clears it; an odd number or an entry not on the bar is turned away.
    Equal(table.concat({ tostring(B:SetWarnAt("buff", "Thorns", 7.5)), tostring(B:SetWarnAt("buff", "Rejuvenation", 3)),
        tostring(B:SetWarnAt("cd", "Moonfire", 3)), tostring(B:SetWarnAt("buff", "Thorns", 4000)), tostring(B:SetWarnAt("buff", "Thorns", 0)),
        tostring(db.profiles.Copy.warnAt) }, " "), "false false false false true nil", "half a second, an entry not on the bar, the Cooldowns bar, over an"
        .. " hour: turned away; Off clears it, and with none left no table is kept")

    -- Share and Import.
    ns.UseProfile("Mine")
    local text = P.Export()
    -- Dim until Warn at goes with the profile too (d, since 15 Nov 2026):
    -- ticked, the string carries it; an import from one without has none.
    B:SetDimUntilWarn("debuff", "Moonfire", true)
    local dimmed = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. H.Text(shared.warns) .. " | " .. P.Describe(shared),
        "|0 " .. MINE .. " | Holds 3 bar entries, with low-time warnings for 2 auras and its look and layout.",
        "Share: each warned entry goes with the profile, and the line says so")
    local ok = P.Import("Theirs", shared, false)
    Equal(tostring(ok) .. " " .. ns.ProfileName() .. " " .. H.Text(db.profiles.Theirs.warnAt) .. " " .. tostring(B:WarnAt("buff", "Thorns"))
        .. " " .. H.Text(db.profiles.Mine.warnAt), "true Theirs " .. MINE .. " 600 " .. MINE,
        "imported without its look: the new profile has them, yours as it was")
    Equal(tostring(dimmed == text) .. " " .. tostring(B:DimsUntilWarn("debuff", "Moonfire")) .. " "
        .. tostring(db.profiles.Mine.dimUntilWarn.debuff.Moonfire), "false false true",
        "Dim until Warn at: a string of its own with it ticked; imported from the one without, none; still ticked in yours")
    Equal(P.Export(), text, "and it shares the very same string back")
    local fromDimmed = P.Read(dimmed)
    P.Import("Dimmed", fromDimmed, false)
    Equal(H.Text(fromDimmed.options.dimUntilWarn) .. " " .. fromDimmed.skipped .. " " .. tostring(B:DimsUntilWarn("debuff", "Moonfire"))
        .. " " .. tostring(P.Export() == dimmed), '{["debuff"]={["Moonfire"]=true}} 0 true true',
        "the string with it ticked: imported, ticked in the new profile too, the same string back")
    P.Import("Theirs too", shared, true)
    Equal(H.Text(db.profiles["Theirs too"].warnAt), MINE, "with its look too")
    local function Lists() return { cd = {}, util = {}, buff = { "Thorns" }, debuff = { "Moonfire" } } end
    local old = P.Read(H.String({ a = "1.9.1", l = Lists() }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. H.Text(old.warns), "|0 {}", "a string from before them: none, nothing left out")
    P.Import("Old string", old, false)
    Equal(tostring(db.profiles["Old string"].warnAt) .. " " .. tostring(B:WarnAt("buff", "Thorns")), "nil nil", "imported: none")
    local odd = P.Read(H.String({ l = Lists(), t = { buff = { Thorns = 10, Moonfire = 3, Starfire = "x", Gone = 0 },
        debuff = { Moonfire = 4000 }, cd = { Moonfire = 3 } } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. H.Text(odd.warns), '|5 {["buff"]={["Thorns"]=10}}',
        "a name not on that bar's list, not a number, 0, over an hour, a bar with none: left out and counted")
    local wrong = P.Read(H.String({ l = Lists(), t = "Thorns" }))
    Equal(H.Sane(ns, wrong) .. "|" .. wrong.skipped .. " " .. H.Text(wrong.warns), "|1 {}", "not a table: left out, and counted")
    Equal(#printed, 0, "no errors")
end

-- Show the trap I last laid in profiles and strings --------------------------------------------------
-- (Squirt, 15 Nov 2026: "thatll need to be enabled for the traps to swap",
-- of the Hunter preset, which goes out as a string.) A trap's tick on a
-- Cooldowns or Utility bar goes with the profile (bar -> name -> true):
-- kept at load only for a cooldown bar's entries on its lists, copied with
-- Copy sharing nothing, and carried in shared strings (r): out and back
-- into a new profile, said in what a string holds; unticked, a string has
-- none; odd ones in a string left out and counted.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local saved = { notesSeen = "dev", helpSeen = true, useBars = true, chars = { ["Player-1-0001"] = "Mine" }, profiles = {
        Mine = { cd = { "Freezing Trap", "Moonfire" }, util = { "Frost Trap" }, buff = {}, debuff = { "Frost Trap" },
            lastTrap = { cd = { ["Freezing Trap"] = true, Moonfire = "yes", Gone = true }, debuff = { ["Frost Trap"] = true } } },
        Old = { cd = { "Freezing Trap" }, util = {}, buff = {}, debuff = {} } } }
    local ns = Start(saved)
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    local MINE = '{["cd"]={["Freezing Trap"]=true}}'
    Equal(ns.ProfileName() .. " " .. H.Text(db.profiles.Mine.lastTrap) .. " " .. tostring(db.profiles.Old.lastTrap),
        "Mine " .. MINE .. " nil", "loaded: only a cooldown bar's entries on its lists, true each; a profile from before keeps no table")
    -- Copy: the new profile has it, sharing nothing with yours.
    ns.CopyProfile("Copy")
    local copy, mine = db.profiles.Copy.lastTrap, db.profiles.Mine.lastTrap
    Equal(ns.ProfileName() .. " " .. H.Text(copy) .. " " .. tostring(copy ~= mine and copy.cd ~= mine.cd), "Copy " .. MINE .. " true",
        "Copy carries it, sharing nothing")
    B:SetLastTrap("util", "Frost Trap", true)
    Equal(H.Text(copy) .. " " .. H.Text(mine), '{["cd"]={["Freezing Trap"]=true},["util"]={["Frost Trap"]=true}} ' .. MINE,
        "a tick on the copy leaves the profile it came from as it was")
    -- In a string: unticked, none; ticked, carried, and said.
    ns.UseProfile("Mine")
    B:SetLastTrap("cd", "Freezing Trap", false)
    local plain = P.Export()
    B:SetLastTrap("cd", "Freezing Trap", true)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(table.concat({ H.Text(P.Read(plain).traps), tostring(plain == text), H.Text(shared.traps), H.Sane(ns, shared) .. "|" .. shared.skipped,
        P.Describe(shared) }, " | "), "{} | false | " .. MINE .. " | |0 | Holds 4 bar entries, with the trap you last laid shown on 1 icon"
        .. " and its look and layout.", "unticked: none in the string; ticked: carried, and said in what it holds")
    -- Imported: the new profile has it ticked, as yours does, and shares the
    -- same string back.
    P.Import("Theirs", shared, true)
    Equal(ns.ProfileName() .. " " .. H.Text(db.profiles.Theirs.lastTrap) .. " " .. tostring(B:ShowsLastTrap("cd", "Freezing Trap")) .. " "
        .. H.Text(db.profiles.Mine.lastTrap) .. " " .. tostring(P.Export() == text), "Theirs " .. MINE .. " true " .. MINE .. " true",
        "imported: ticked in the new profile too; yours as it was; the same string back")
    -- Odd ones left out, each counted: a spell that isn't a trap, traps not
    -- on that bar's lists, not true, the Debuffs bar's, a bar it hasn't.
    -- Not a table: left out too.
    local odd = P.Read(H.String({ l = { cd = { "Freezing Trap", "Moonfire" }, util = { "Frost Trap" }, buff = {}, debuff = { "Frost Trap" } },
        r = { cd = { ["Freezing Trap"] = true, Moonfire = true, ["Immolation Trap"] = true, ["Explosive Trap@2"] = true },
            util = { ["Frost Trap"] = "yes" }, debuff = { ["Frost Trap"] = true }, cd2 = { ["Freezing Trap"] = true } } }))
    local none = P.Read(H.String({ l = { cd = { "Freezing Trap" }, util = {}, buff = {}, debuff = {} }, r = "odd" }))
    Equal(H.Text(odd.traps) .. " " .. odd.skipped .. " " .. H.Sane(ns, odd) .. "| " .. H.Text(none.traps) .. " " .. none.skipped,
        MINE .. " 6 | {} 1", "odd ones left out and counted; only Freezing Trap on Cooldowns kept")
    Equal(#printed, 0, "no errors")
end

-- Count ticks on a Cooldowns or Utility spell in profiles and strings -------------------------------
-- (Squirt, 14 Nov 2026, in the Shaman preset review.) Kept with the profile
-- as the Debuffs bar's Count ticks is (bar -> name -> true): at load only
-- names on that bar's lists, true each; copied with Copy, sharing nothing;
-- and, like the Debuffs bar's, carried in a shared string since 15 Nov 2026
-- (k, Squirt's yes for the FECM Setups website): ticked, the string
-- carries it and a profile made from one counts; unticked, it has none.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local saved = { notesSeen = "dev", helpSeen = true, useBars = true, chars = { ["Player-1-0001"] = "Mine" }, profiles = {
        Mine = { cd = { "Moonfire", "Wrath" }, util = {}, buff = {}, debuff = { "Moonfire" },
            countTicks = { cd = { Moonfire = true, Wrath = "yes", Gone = true }, util = { Moonfire = true }, debuff = { Moonfire = true } } } } }
    local ns = Start(saved)
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    local function Counting(profile)
        local out = {}
        for _, key in ipairs({ "cd", "util", "debuff" }) do
            local set = profile.countTicks and profile.countTicks[key]
            out[#out + 1] = key .. ":" .. (set and H.Text(set) or "none")
        end
        return table.concat(out, " ")
    end
    local MINE = 'cd:{["Moonfire"]=true} util:{} debuff:{["Moonfire"]=true}'
    Equal(Counting(db.profiles.Mine) .. " | " .. tostring(B:CountsTicks("cd", "Moonfire")) .. " " .. tostring(B:CountsTicks("cd", "Wrath")),
        MINE .. " | true false", "loaded: only names on that bar's lists, true each, as the Debuffs bar's")
    -- Copy: the new profile counts too, sharing no table with yours.
    ns.CopyProfile("Copy")
    local copy, mine = db.profiles.Copy.countTicks, db.profiles.Mine.countTicks
    Equal(ns.ProfileName() .. " " .. Counting(db.profiles.Copy) .. " " .. tostring(copy ~= mine and copy.cd ~= mine.cd),
        "Copy " .. MINE .. " true", "Copy carries it, sharing nothing")
    B:SetCountTicks("cd", "Moonfire", false)
    Equal(tostring(copy.cd.Moonfire) .. " " .. tostring(mine.cd.Moonfire), "nil true", "unticked on the copy: yours as it was")
    -- In a string: both bars' carried (k), said in what it holds.
    ns.UseProfile("Mine")
    local ticked = P.Export()
    B:SetCountTicks("cd", "Moonfire", false)
    B:SetCountTicks("debuff", "Moonfire", false)
    local plain = P.Export()
    B:SetCountTicks("cd", "Moonfire", true)
    B:SetCountTicks("debuff", "Moonfire", true)
    local shared = P.Read(ticked)
    Equal(table.concat({ tostring(ticked == plain), H.Text(P.Read(plain).options.countTicks), H.Text(shared.options.countTicks),
        H.Sane(ns, shared) .. "|" .. shared.skipped, P.Describe(shared) }, " | "), 'false | {} | {["cd"]={["Moonfire"]=true},'
        .. '["debuff"]={["Moonfire"]=true}} | |0 | Holds 3 bar entries, with 2 icon options and its look and layout.',
        "ticked: carried for both bars, and said in what it holds; unticked: none in the string")
    P.Import("Theirs", shared, true)
    local theirs = db.profiles.Theirs.countTicks
    Equal(ns.ProfileName() .. " " .. tostring(B:CountsTicks("cd", "Moonfire")) .. " " .. tostring(B:CountsTicks("debuff", "Moonfire")) .. " "
        .. tostring(B:CountsTicks("cd", "Wrath")) .. " | " .. H.Text({ cd = theirs.cd, debuff = theirs.debuff }) .. " | "
        .. Counting(db.profiles.Mine) .. " | " .. tostring(P.Export() == ticked), 'Theirs true true false | {["cd"]={["Moonfire"]=true},'
        .. '["debuff"]={["Moonfire"]=true}} | ' .. MINE .. " | true", "imported: both count in the new profile; yours as it was; the same"
        .. " string back")
    -- From before it, none; odd ones left out and counted: a spell with no
    -- tick pace, a name not on that bar's lists, not true, the Buffs bar
    -- (which counts none), a bar it hasn't; not a table.
    local function Lists() return { cd = { "Moonfire", "Wrath" }, util = { "Rip" }, buff = { "Rejuvenation" }, debuff = { "Moonfire" } } end
    local old = P.Read(H.String({ a = "1.10.12", l = Lists() }))
    local odd = P.Read(H.String({ l = Lists(), k = { cd = { Moonfire = true, Wrath = true, Gone = true }, util = { Rip = "yes" },
        debuff = { Moonfire = true }, buff = { Rejuvenation = true }, cd2 = { Moonfire = true } } }))
    local wrong = P.Read(H.String({ l = Lists(), k = "Moonfire" }))
    Equal(table.concat({ H.Text(old.options.countTicks) .. " " .. old.skipped, H.Text(odd.options.countTicks) .. " " .. odd.skipped
        .. " " .. H.Sane(ns, odd), H.Text(wrong.options.countTicks) .. " " .. wrong.skipped }, " | "),
        '{} 0 | {["cd"]={["Moonfire"]=true},["debuff"]={["Moonfire"]=true}} 5  | {} 1',
        "from before it: none, nothing left out; odd ones left out and counted; not a table: left out")
    Equal(#printed, 0, "no errors")
end

-- Cooldown only on a Cooldowns or Utility spell in profiles and strings ------------------------------
-- (Squirt, 25 Nov 2026: Stormstrike's icon showed its debuff's 12 seconds in
-- place of its 8 second cooldown.) Kept with the profile as the other per-
-- entry ticks are (bar -> name -> true): at load only names on a Cooldowns
-- or Utility bar's lists (a form's too), true each, so a profile from before
-- it loads as it was; copied with Copy, sharing nothing; and carried in a
-- shared string under C (every small letter was taken by then), so a setup
-- posted for a class shows what its screenshots do. A string from 1.10.20 or
-- before has none; odd ones are left out and counted. A letter must never
-- change once strings are out, so every tick's letter is pinned here.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local saved = { notesSeen = "dev", helpSeen = true, useBars = true, chars = { ["Player-1-0001"] = "Mine" }, profiles = {
        Mine = { cd = { "Moonfire", "Wrath" }, util = { "Rake" }, buff = {}, debuff = { "Moonfire" },
            swapForm = { cd = true }, forms = { [5] = { cd = { "Lacerate" } } },
            -- Lacerate is on Bear Form's Cooldowns list only: its tick is kept too.
            cooldownOnly = { cd = { Moonfire = true, Lacerate = true, Wrath = "yes", Gone = true }, util = { Rake = true },
                debuff = { Moonfire = true } } } } }
    local ns = Start(saved)
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    -- Every tick's letter, so a letter can't quietly change or be used twice.
    local codes = {}
    for _, tick in ipairs(ns.SHARE_TICKS) do codes[#codes + 1] = tick.code .. "=" .. tick.field end
    Equal(table.concat(codes, " "), "k=countTicks o=glowMissing v=glowActive h=handOthers d=dimUntilWarn e=missingPicks"
        .. " u=hideWithPet b=onlyInInstances C=cooldownOnly M=mineOnly E=everyCopy R=rangeOff G=glowReady B=hideInBattlegrounds", "each entry's own ticks, each under the letter it has always had")
    local MINE = '{["cd"]={["Lacerate"]=true,["Moonfire"]=true},["util"]={["Rake"]=true}}'
    Equal(H.Text(db.profiles.Mine.cooldownOnly) .. " | " .. tostring(B:CooldownOnly("cd", "Moonfire")) .. " "
        .. tostring(B:CooldownOnly("cd", "Wrath")) .. " " .. tostring(B:CooldownOnly("debuff", "Moonfire")), MINE .. " | true false false",
        "loaded: only names on a Cooldowns or Utility bar's lists (a form's too), true each; the Debuffs bar's dropped")
    -- Copy: the new profile has it too, sharing no table with yours.
    ns.CopyProfile("Copy")
    local copy, mine = db.profiles.Copy.cooldownOnly, db.profiles.Mine.cooldownOnly
    Equal(ns.ProfileName() .. " " .. H.Text(copy) .. " " .. tostring(copy ~= mine and copy.cd ~= mine.cd), "Copy " .. MINE .. " true",
        "Copy carries it, sharing nothing")
    B:SetCooldownOnly("cd", "Moonfire", false)
    Equal(tostring(copy.cd.Moonfire) .. " " .. tostring(mine.cd.Moonfire), "nil true", "unticked on the copy: yours as it was")
    -- In a string: carried under C, counted among its icon options, and the
    -- string changes with the tick.
    ns.UseProfile("Mine")
    local ticked = P.Export()
    B:SetCooldownOnly("cd", "Moonfire", false)
    B:SetCooldownOnly("util", "Rake", false)
    local plain = P.Export()
    B:SetCooldownOnly("cd", "Moonfire", true)
    B:SetCooldownOnly("util", "Rake", true)
    local shared = P.Read(ticked)
    Equal(table.concat({ tostring(ticked == plain), H.Text(P.Read(plain).options.cooldownOnly), H.Text(shared.options.cooldownOnly),
        H.Sane(ns, shared) .. "|" .. shared.skipped, P.Describe(shared) }, " | "),
        'false | {["cd"]={["Lacerate"]=true}} | ' .. MINE .. " | |0 | Holds 4 bar entries, with icons for 1 form, 3 icon options"
        .. " and its look and layout.",
        "carried in the string and counted among its icon options; unticked, the two go from it (Bear Form's Lacerate stays)")
    -- Imported: the new profile has it, yours is left as it was, and the same
    -- string comes back out.
    P.Import("Theirs", shared, true)
    Equal(ns.ProfileName() .. " " .. tostring(B:CooldownOnly("cd", "Moonfire")) .. " " .. tostring(B:CooldownOnly("util", "Rake")) .. " "
        .. tostring(B:CooldownOnly("cd", "Wrath")) .. " | " .. H.Text(db.profiles.Theirs.cooldownOnly) .. " | "
        .. H.Text(db.profiles.Mine.cooldownOnly) .. " | " .. tostring(P.Export() == ticked),
        "Theirs true true false | " .. MINE .. " | " .. MINE .. " | true",
        "imported: the new profile has it, yours as it was, and the very same string back")
    -- From before it, none; odd ones left out and counted: a name not on its
    -- lists, not true, the Buffs and Debuffs bars (which have no cooldowns to
    -- show instead), a bar it hasn't; not a table. An item's entry is kept,
    -- and does nothing: an item puts no buff or debuff on anyone, so its icon
    -- never showed a time to leave out.
    local function Lists() return { cd = { "Moonfire", "Wrath", "item:118" }, util = { "Rake" }, buff = { "Rejuvenation" },
        debuff = { "Moonfire" } } end
    local old = P.Read(H.String({ a = "1.10.20", l = Lists() }))
    local odd = P.Read(H.String({ l = Lists(), C = { cd = { Moonfire = true, Gone = true, Wrath = "yes", ["item:118"] = true },
        util = { Rake = true }, buff = { Rejuvenation = true }, debuff = { Moonfire = true }, cd2 = { Moonfire = true } } }))
    local wrong = P.Read(H.String({ l = Lists(), C = "Moonfire" }))
    Equal(table.concat({ H.Text(old.options.cooldownOnly) .. " " .. old.skipped, H.Text(odd.options.cooldownOnly) .. " " .. odd.skipped
        .. " " .. H.Sane(ns, odd), H.Text(wrong.options.cooldownOnly) .. " " .. wrong.skipped }, " | "),
        '{} 0 | {["cd"]={["Moonfire"]=true,["item:118"]=true},["util"]={["Rake"]=true}} 5  | {} 1',
        "from 1.10.20 or before: none, nothing left out; odd ones left out and counted; an item's kept and does nothing")
    Equal(#printed, 0, "no errors")
end

-- Every icon option in strings ----------------------------------------------------------------------
-- (Squirt, 15 Nov 2026: "yea add it", so a setup from the FECM Setups
-- website looks and works as its screenshots.) Each entry's own ticks go
-- with the profile under their letters (k Count ticks, o Glow when missing,
-- v Glow while active, h Others only, d Dim until Warn at, e the entry a
-- joined icon shows while none is up), and so does Glow size (s); with the
-- look and layout, Glow for more procs and the tick count's look on the
-- Cooldowns and Utility bars. All at once: out and back the same, said in
-- a line, imported on another account with and without the look into new
-- profiles, and shared back as the very same string. A string from before
-- them reads and imports as it did. Odd ones are left out and counted: an
-- option on a bar that hasn't it, a name not on its lists, a spell with no
-- tick pace, Others only on anything but a hand's enchant, not true, a
-- glow size out of range or of the wrong kind, a bar it hasn't.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local saved = { notesSeen = "dev", helpSeen = true, useBars = true, chars = { ["Player-1-0001"] = "Mine" }, profiles = {
        Mine = { cd = { "Moonfire", "Wrath", "Rip" }, util = { "Overpower", "Rake" },
            buff = { "Thorns", "Mark of the Wild", "hand:main", "Clearcasting" }, debuff = { "Moonfire", "Insect Swarm", "Faerie Fire" },
            joins = { buff = { ["Mark of the Wild"] = true }, debuff = { ["Insect Swarm"] = true } }, warnAt = { debuff = { Moonfire = 3 } },
            spellLook = { Wrath = { reagents = true } }, swapForm = { cd = true }, forms = { [5] = { cd = { "Moonfire", "Lacerate" } } },
            -- Lacerate is on Bear Form's Cooldowns list only: its tick goes too.
            countTicks = { cd = { Lacerate = true } } } } }
    local ns = Start(saved)
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    local FIELDS = { "countTicks", "glowMissing", "glowActive", "handOthers", "dimUntilWarn", "missingPicks" }
    -- A profile's (or a read string's) own ticks, each set with something in it.
    local function Options(profile)
        local out = {}
        for _, field in ipairs(FIELDS) do
            local sets = {}
            for key, set in pairs(type(profile[field]) == "table" and profile[field] or {}) do
                if type(set) == "table" and next(set) then sets[key] = set end
            end
            if next(sets) then out[field] = sets end
        end
        return H.Text(out)
    end
    local set = { B:SetCountTicks("cd", "Moonfire", true), B:SetCountTicks("util", "Rake", true), B:SetCountTicks("debuff", "Moonfire", true),
        B:SetGlowMissing("buff", "Thorns", true), B:SetGlowMissing("debuff", "Faerie Fire", true), B:SetGlowActive("buff", "Clearcasting", true),
        B:SetHandOthers("buff", "hand:main", true), B:SetDimUntilWarn("debuff", "Moonfire", true), B:PickMissing("buff", 2),
        B:PickMissing("debuff", 2) }
    for i, v in ipairs(set) do set[i] = tostring(v) end
    B:SetGlowActiveSize(130)
    B:SetOption("cd", "glowProcs", true)
    B:SetOption("cd", "tickAt", "BOTTOM")
    B:SetOption("cd", "tickColour", "gold")
    B:SetOption("util", "tickFrom", 0)
    local want = Options(ns.ProfileLists())
    Equal(table.concat(set, " ") .. " | " .. want, "true true true true true true true true true true | "
        .. '{["countTicks"]={["cd"]={["Lacerate"]=true,["Moonfire"]=true},["debuff"]={["Moonfire"]=true},["util"]={["Rake"]=true}},'
        .. '["dimUntilWarn"]={["debuff"]={["Moonfire"]=true}},["glowActive"]={["buff"]={["Clearcasting"]=true}},'
        .. '["glowMissing"]={["buff"]={["Thorns"]=true},["debuff"]={["Faerie Fire"]=true}},["handOthers"]={["buff"]={["hand:main"]=true}},'
        .. '["missingPicks"]={["buff"]={["Mark of the Wild"]=true},["debuff"]={["Insect Swarm"]=true}}}',
        "every icon option ticked, each kept in the profile (Lacerate's on Bear Form's list)")

    -- Out and back.
    local text = P.Export()
    local shared = P.Read(text)
    local cd, util = shared.setup.bars.cd, shared.setup.bars.util
    Equal(table.concat({ H.Sane(ns, shared) .. "|" .. shared.skipped, Options(shared.options), tostring(shared.glowSize),
        H.Text(shared.looks), tostring(cd.glowProcs) .. " " .. tostring(util.glowProcs) .. " " .. tostring(cd.tickAt) .. " "
        .. tostring(cd.tickColour) .. " " .. tostring(util.tickFrom), tostring(P.Export() == text) }, " | "),
        "|0 | " .. want .. ' | 130 | {["Wrath"]={["reagents"]=true}} | true nil BOTTOM gold 0 | true',
        "read back the same, nothing left out: every icon option, Glow size, Show reagent count, Glow for more procs and the tick"
        .. " count's look on Cooldowns and Utility; the same string every time")
    Equal(P.Describe(shared), "Holds 12 bar entries, with icons for 1 form, own countdowns for 1 spell, low-time warnings for 1 aura,"
        .. " 11 icon options and its look and layout.", "said in one line, the icon options counted together")

    -- A string from before them (made by 1.10.12): none, nothing left out,
    -- and imported as it was, with or without its look.
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = { "Thorns", "Mark of the Wild" }, debuff = { "Moonfire" } } end
    local old = P.Read(H.String({ a = "1.10.12", l = Lists(), j = { buff = { ["Mark of the Wild"] = true } }, t = { debuff = { Moonfire = 3 } },
        g = { s = {}, b = { cd = { whenReady = "dim" } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. Options(old.options) .. " " .. tostring(old.glowSize) .. " " .. P.Describe(old),
        "|0 {} nil Holds 4 bar entries, with low-time warnings for 1 aura and its look and layout.",
        "a string from before them reads as it did: no icon options, no Glow size")
    P.Import("Old", old, false)
    local made = db.profiles.Old
    Equal(table.concat({ ns.ProfileName(), Options(made), tostring(made.glowActiveSize), ns.GlowActiveSize(), H.Text(made.joins.buff),
        H.Text(made.warnAt), tostring(B:CountsTicks("cd", "Moonfire")), tostring(B:GlowsMissing("buff", "Thorns")) }, " | "),
        'Old | {} | nil | 100 | {["Mark of the Wild"]=true} | {["debuff"]={["Moonfire"]=3}} | false | false',
        "imported: its joins and warnings as before, no icon option and the usual Glow size")
    P.Import("Old look", old, true)
    Equal(ns.BarData("cd").whenReady .. " " .. tostring(ns.BarData("cd").glowProcs) .. " " .. ns.BarData("cd").tickAt .. " "
        .. ns.BarData("cd").tickColour .. " " .. ns.BarData("util").tickFrom .. " " .. Options(db.profiles["Old look"]),
        "dim true BOTTOM gold 0 {}", "with its look: its own bar settings, the rest at their defaults, but Glow for more procs and"
        .. " the tick count's look on Cooldowns and Utility stay yours (a string from before them says nothing of them), as before")

    -- Odd ones: each left out and counted, the rest kept.
    local function Odd() return { cd = { "Moonfire", "Wrath" }, util = { "Rake" }, buff = { "Thorns", "hand:main", "Clearcasting" },
        debuff = { "Moonfire", "Faerie Fire" } } end
    local odd = P.Read(H.String({ l = Odd(),
        -- Wrath (no tick pace), Gone (not on the list), the Buffs bar (none), not a table: 4.
        k = { cd = { Moonfire = true, Wrath = true, Gone = true }, buff = { Thorns = true }, util = "x" },
        -- Cooldowns (none), not true: 2.
        o = { cd = { Moonfire = true }, buff = { Thorns = 1 }, debuff = { ["Faerie Fire"] = true } },
        -- Cooldowns (none), Buffs 2 (it hasn't one): 2. (Debuffs kept.)
        v = { debuff = { Moonfire = true }, buff = { Clearcasting = true }, buff2 = { Thorns = true }, cd = { Moonfire = true } },
        -- Thorns (not a hand's enchant), Off hand (not on the list): 2.
        h = { buff = { Thorns = true, ["hand:main"] = true, ["hand:off"] = true } },
        -- Cooldowns (none), a bar by number: 2.
        d = { buff = { Thorns = true }, cd = { Moonfire = true }, [7] = { x = true } },
        -- Not a table, a size out of range: 2.
        e = "evil", s = 300 }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. Options(odd.options) .. " " .. tostring(odd.glowSize),
        '|14 {["countTicks"]={["cd"]={["Moonfire"]=true}},["dimUntilWarn"]={["buff"]={["Thorns"]=true}},'
        .. '["glowActive"]={["buff"]={["Clearcasting"]=true},["debuff"]={["Moonfire"]=true}},["glowMissing"]={["debuff"]={["Faerie Fire"]=true}},'
        .. '["handOthers"]={["buff"]={["hand:main"]=true}}} nil', "odd ones left out and counted; only what can be kept")
    P.Import("Odd", odd, false)
    Equal(Options(db.profiles.Odd) .. " " .. tostring(B:CountsTicks("cd", "Wrath")) .. " " .. tostring(B:HandOthers("buff", "Thorns")),
        Options(odd.options) .. " false false", "imported: only those kept")

    -- Glow while active and Dim until Warn at on a weapon enchant's icon
    -- (its spot is the addon's own: the panel greys both there): left out
    -- and counted, on a hand's alone or with another enchant, or a named
    -- enchant's (a rank's too); kept where a buff is joined in its icon, and
    -- Dim until Warn at on the Debuffs bar as before.
    local function Hands() return { cd = { "Moonfire" }, util = {}, debuff = { "Moonfire" },
        buff = { "Thorns", "hand:main", "hand:off", "Rockbiter Weapon", "Windfury Weapon@2", "Mark of the Wild", "Firestone" } } end
    local hands = P.Read(H.String({ l = Hands(),
        j = { buff = { ["hand:main"] = true, ["Rockbiter Weapon"] = true, ["Mark of the Wild"] = true } },
        t = { buff = { ["hand:main"] = 60, ["hand:off"] = 60, Firestone = 60 }, debuff = { Moonfire = 3 } },
        -- The Off hand, Rockbiter and Firestone: 3.
        v = { buff = { Thorns = true, ["hand:main"] = true, ["hand:off"] = true, ["Rockbiter Weapon"] = true, ["Windfury Weapon@2"] = true,
            Firestone = true } },
        -- The Off hand and Firestone: 2.
        d = { buff = { ["hand:main"] = true, ["hand:off"] = true, Firestone = true }, debuff = { Moonfire = true } } }))
    Equal(H.Sane(ns, hands) .. "|" .. hands.skipped .. " " .. Options(hands.options),
        '|5 {["dimUntilWarn"]={["buff"]={["hand:main"]=true},["debuff"]={["Moonfire"]=true}},'
        .. '["glowActive"]={["buff"]={["Thorns"]=true,["Windfury Weapon@2"]=true,["hand:main"]=true}}}',
        "on a weapon enchant's icon alone, Glow while active and Dim until Warn at are left out and counted; with a buff joined in, kept")
    P.Import("Hands", hands, false)
    local usable = {}
    for _, name in ipairs(Hands().buff) do
        usable[#usable + 1] = name .. "=" .. tostring(B:ActiveUsable("buff", name)) .. "/" .. tostring(B:GlowsActive("buff", name))
    end
    Equal(table.concat(usable, " ") .. " | " .. tostring(B:DimsUntilWarn("buff", "hand:off")) .. " " .. tostring(B:DimsUntilWarn("buff", "hand:main")),
        "Thorns=true/true hand:main=true/true hand:off=false/false Rockbiter Weapon=false/false Windfury Weapon@2=true/true"
        .. " Mark of the Wild=true/false Firestone=true/false | false true",
        "imported: none ticked where the panel greys it, so none is stuck ticked and greyed (a druid's panel doesn't know a"
        .. " warlock's Firestone, which never shows for them)")
    -- One left from before (an icon split since it was ticked): Share leaves it out.
    local store = ns.ProfileLists()
    store.glowActive.buff["hand:off"], store.dimUntilWarn.buff.Firestone = true, true
    local again = P.Read(P.Export())
    Equal(again.skipped .. " " .. Options(again.options), "0 " .. Options(hands.options),
        "Share leaves out those on a weapon enchant's icon alone too")

    -- A string from before a spell's new name (Blessing of Salvation is
    -- Salvation since build 70425, Greater Blessing of Salvation Mass
    -- Salvation): its own options come under the new name, as its list
    -- entry, join and Warn at do, and go out again. (No spell that moved
    -- ticks, so Count ticks isn't here; it moves the same way.)
    local renamed = P.Read(H.String({ l = { cd = { "Moonfire" }, util = {}, debuff = { "Moonfire" },
        buff = { "Thorns", "Blessing of Salvation", "Greater Blessing of Salvation" } },
        j = { buff = { ["Blessing of Salvation"] = true } }, t = { buff = { ["Blessing of Salvation"] = 60 } },
        m = { buff = { ["Greater Blessing of Salvation"] = true } }, o = { buff = { ["Blessing of Salvation"] = true } },
        v = { buff = { ["Blessing of Salvation"] = true } }, d = { buff = { ["Blessing of Salvation"] = true } },
        e = { buff = { ["Blessing of Salvation"] = true } } }))
    P.Import("Renamed", renamed, false)
    local moved = db.profiles.Renamed
    local underNew = '{["dimUntilWarn"]={["buff"]={["Salvation"]=true}},["glowActive"]={["buff"]={["Salvation"]=true}},'
        .. '["glowMissing"]={["buff"]={["Salvation"]=true}},["missingPicks"]={["buff"]={["Salvation"]=true}}}'
    Equal(table.concat({ renamed.skipped, table.concat(moved.buff, ","), H.Text(moved.joins.buff), H.Text(moved.warnAt), Options(moved),
        H.Text(moved.onlyWhenMissing), tostring(B:GlowsMissing("buff", "Salvation")) .. " " .. tostring(B:GlowsActive("buff", "Salvation"))
        .. " " .. tostring(B:DimsUntilWarn("buff", "Salvation")) .. " " .. tostring(B:OnlyWhenMissing("buff", "Mass Salvation")) }, " | "),
        '0 | Thorns,Salvation,Mass Salvation | {["Salvation"]=true} | {["buff"]={["Salvation"]=60}} | ' .. underNew
        .. ' | {["buff"]={["Mass Salvation"]=true}} | true true true true',
        "imported under the new names: each option with its entry, and the bar goes by them")
    local out = P.Read(P.Export())
    Equal(out.skipped .. " " .. Options(out.options), "0 " .. underNew, "and shared again under the new names, none lost")
    Equal(#printed, 0, "no errors")
    -- Glow size: a whole percent from 50 to 150, not the usual 100.
    local sizes = {}
    for _, value in ipairs({ 75, 150, 50, 100, 49, 151, 75.5, "130", true }) do
        local read = P.Read(H.String({ l = Odd(), s = value }))
        sizes[#sizes + 1] = tostring(read.glowSize) .. "/" .. read.skipped
    end
    Equal(table.concat(sizes, " "), "75/0 150/0 50/0 nil/1 nil/1 nil/1 nil/1 nil/1 nil/1",
        "Glow size kept only as a whole percent from 50 to 150, other than the usual; the rest left out and counted")
    Equal(#printed, 0, "no errors")

    -- Another account, with its look: a new profile with every option, the
    -- bars' settings too, the same string back; the importer's own as it was.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local db2 = ForeverEnhancedCooldownManagerDB
    local own = ns2.ProfileName()
    local ownBefore = H.Text(db2.profiles[own])
    local B2 = ns2.Bars
    local ok = ns2.ProfileShare.Import("With look", ns2.ProfileShare.Read(text), true)
    local with = db2.profiles["With look"]
    Equal(table.concat({ tostring(ok), ns2.ProfileName(), Options(with), tostring(with.glowActiveSize) .. " " .. ns2.GlowActiveSize(),
        tostring(ns2.BarData("cd").glowProcs) .. " " .. ns2.BarData("cd").tickAt .. " " .. ns2.BarData("cd").tickColour .. " "
        .. ns2.BarData("util").tickFrom, H.Text(with.spellLook), tostring(ns2.ProfileShare.Export() == text),
        tostring(H.Text(db2.profiles[own]) == ownBefore) }, " | "),
        "true | With look | " .. want .. ' | 130 130 | true BOTTOM gold 0 | {["Wrath"]={["reagents"]=true}} | true | true',
        "imported with its look: every option in the new profile, Glow size, the bars' settings, the same string back; yours as it was")
    Equal(table.concat({ tostring(B2:CountsTicks("cd", "Moonfire")), tostring(B2:CountsTicks("util", "Rake")),
        tostring(B2:GlowsMissing("debuff", "Faerie Fire")), tostring(B2:GlowsActive("buff", "Clearcasting")),
        tostring(B2:HandOthers("buff", "hand:main")), tostring(B2:DimsUntilWarn("debuff", "Moonfire")), tostring(B2:Picked("buff", 2)),
        tostring(B2:Picked("debuff", 2)) }, " "), "true true true true true true true true", "and the bars go by them")
    -- A third, without its look: the profile's options all the same, the bars' settings its own.
    character = { guid = "Player-1-0088", name = "Tam", realm = "Zephras" }
    local ns3 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns3.ProfileShare.Import("No look", ns3.ProfileShare.Read(text), false)
    local plain = ForeverEnhancedCooldownManagerDB.profiles["No look"]
    Equal(table.concat({ Options(plain), tostring(plain.glowActiveSize), tostring(ns3.BarData("cd").glowProcs) .. " " .. ns3.BarData("cd").tickAt,
        tostring(#printed) }, " | "), want .. " | 130 | false TOPLEFT | 0",
        "imported without its look: every option and Glow size (the profile's), the bars' settings the importer's own")
end)()

-- Hide with my pet and Only in instances (a player's idea: for single
-- buffs, not the whole bar), ticked buff by buff on a Buffs bar: carried
-- under letters of their own (u and b), read back the same, counted with
-- the icon options, imported with the profile and kept by a copy of it. A
-- string from before them (1.10.19) reads and imports as it did, with
-- none; odd ones (another kind of bar, a bar the string hasn't, a name not
-- on the list, not true) are left out and counted.
;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, chars = { ["Player-1-0001"] = "Mine" }, profiles = {
        Mine = { cd = { "Moonfire" }, util = {}, buff = { "Thorns", "Mark of the Wild", "Clearcasting" }, debuff = { "Moonfire" } } } })
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    -- A profile's (or a read string's) two, each bar with something in it.
    local function Away(profile)
        local out = {}
        for _, field in ipairs({ "hideWithPet", "onlyInInstances" }) do
            local sets = {}
            for key, set in pairs(type(profile[field]) == "table" and profile[field] or {}) do
                if type(set) == "table" and next(set) then sets[key] = set end
            end
            if next(sets) then out[field] = sets end
        end
        return H.Text(out)
    end
    local set = { B:SetHideWithPet("buff", "Thorns", true), B:SetOnlyInInstances("buff", "Clearcasting", true),
        B:SetOnlyInInstances("buff", "Thorns", true), B:SetHideWithPet("debuff", "Moonfire", true), B:SetOnlyInInstances("buff", "Wrath", true) }
    for i, v in ipairs(set) do set[i] = tostring(v) end
    local want = '{["hideWithPet"]={["buff"]={["Thorns"]=true}},["onlyInInstances"]={["buff"]={["Clearcasting"]=true,["Thorns"]=true}}}'
    Equal(table.concat(set, " ") .. " | " .. Away(ns.ProfileLists()), "true true true false false | " .. want,
        "ticked on the Buffs bar, kept in the profile; never on the Debuffs bar, nor for a spell not on the bar")
    local text = P.Export()
    local shared = P.Read(text)
    Equal(table.concat({ H.Sane(ns, shared) .. "|" .. shared.skipped, Away(shared.options), tostring(P.Export() == text) }, " | "),
        "|0 | " .. want .. " | true", "out and back: both, nothing left out, the same string every time")
    Equal(P.Describe(shared), "Holds 5 bar entries, with 3 icon options and its look and layout.", "counted with the icon options")
    -- Their own letters, read from a string made by hand.
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = { "Thorns", "Mark of the Wild", "Clearcasting" }, debuff = { "Moonfire" } } end
    local made = P.Read(H.String({ l = Lists(), u = { buff = { ["Mark of the Wild"] = true } }, b = { buff = { Thorns = true } } }))
    Equal(H.Sane(ns, made) .. "|" .. made.skipped .. " " .. Away(made.options),
        '|0 {["hideWithPet"]={["buff"]={["Mark of the Wild"]=true}},["onlyInInstances"]={["buff"]={["Thorns"]=true}}}',
        "u is Hide with my pet, b Only in instances")
    -- Imported (without its look): the new profile has them, and the bar goes by them.
    P.Import("Shared", shared, false)
    Equal(table.concat({ ns.ProfileName(), Away(db.profiles.Shared), tostring(B:HidesWithPet("buff", "Thorns")),
        tostring(B:OnlyInInstances("buff", "Clearcasting")), tostring(B:HidesWithPet("buff", "Clearcasting")) }, " | "),
        "Shared | " .. want .. " | true | true | false", "imported: in the new profile, and the bar goes by them")
    -- Copied: the copy has its own, sharing no table.
    ns.CopyProfile("Copy")
    local copy = db.profiles.Copy
    Equal(Away(copy) .. " " .. tostring(copy.hideWithPet.buff ~= db.profiles.Shared.hideWithPet.buff), want .. " true",
        "a copy of the profile keeps them, in tables of its own")
    -- A string from before them: none, nothing left out, imported as it was.
    local old = P.Read(H.String({ a = "1.10.19", l = Lists(), m = { buff = { Thorns = true } } }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. Away(old.options) .. " " .. H.Text(old.only),
        '|0 {} {["buff"]={["Thorns"]=true}}', "a string from 1.10.19 reads as it did: no Hide with my pet or Only in instances")
    P.Import("Old", old, false)
    Equal(Away(db.profiles.Old) .. " " .. tostring(B:HidesWithPet("buff", "Thorns")) .. " " .. tostring(B:OnlyWhenMissing("buff", "Thorns")),
        "{} false true", "imported: none ticked, its Only when missing as before")
    -- Odd ones: each left out and counted, the rest kept.
    local odd = P.Read(H.String({ l = Lists(),
        -- The Debuffs bar (a Buffs bar's alone), a name not on the list: 2.
        u = { buff = { Thorns = true, Gone = true }, debuff = { Moonfire = true } },
        -- Not true, Buffs 2 (the string hasn't one), not a table: 3.
        b = { buff = { Clearcasting = 1 }, buff2 = { Thorns = true }, buff3 = "x" } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. Away(odd.options), '|5 {["hideWithPet"]={["buff"]={["Thorns"]=true}}}',
        "odd ones left out and counted; only what can be kept")
    local junk = P.Read(H.String({ l = Lists(), u = "evil" }))
    Equal(junk.skipped .. " " .. Away(junk.options), "1 {}", "not a table: left out and counted")
    Equal(#printed, 0, "no errors")
end)()

-- A big setup in one string ---------------------------------------------------------------------------
-- (For the FECM Setups website's presets.) 12 cooldowns, 7 utility, 6 buffs
-- and 5 debuffs, lists for three forms, and every option on: joins, Only
-- when missing, pulse ticks and Long, Warn at, Colour by time left, own
-- countdowns and sizes, Show the trap I last laid, every icon option, Glow size, and in its look
-- Glow for more procs and the tick count's look. Read back with all of it
-- and nothing left out, within the longest string read, and the same
-- string back from a new profile made from it.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local cds = { "Moonfire", "Wrath", "Starfire", "Hurricane", "Innervate", "Barkskin", "Nature's Grasp", "Force of Nature", "Starsurge",
        "Entangling Roots", "Rip", "Rake" }
    local pulse, long = {}, {}
    for i, name in ipairs(cds) do
        pulse[name] = true
        if i <= 4 then long[name] = "long" end
    end
    local profile = { cd = cds, util = { "Overpower", "Faerie Fire", "Bash", "Dash", "Tiger's Fury", "Freezing Trap", "Lacerate" },
        buff = { "Thorns", "Mark of the Wild", "Omen of Clarity", "Clearcasting", "hand:main", "Nature's Grace" },
        debuff = { "Moonfire", "Insect Swarm", "Faerie Fire", "Rip", "Rake" },
        forms = { [5] = { cd = { "Maul", "Swipe", "Bash", "Demoralizing Roar", "Enrage", "Frenzied Regeneration" }, util = { "Growl", "Lacerate" } },
            [1] = { cd = { "Claw", "Shred", "Rip", "Rake", "Ferocious Bite", "Tiger's Fury" }, util = { "Dash", "Cower", "Prowl" } },
            [31] = { cd = { "Moonfire", "Wrath", "Starfire", "Hurricane", "Insect Swarm", "Starsurge" }, util = { "Innervate", "Barkskin" } } },
        swapForm = { cd = true, util = true },
        joins = { buff = { ["Mark of the Wild"] = true }, debuff = { ["Insect Swarm"] = true } },
        onlyWhenMissing = { buff = { Thorns = true } }, pulsePick = pulse, pulseStyle = long,
        warnAt = { buff = { Thorns = 600, ["Mark of the Wild"] = 600 }, debuff = { Moonfire = 3, ["Insect Swarm"] = 2, Rip = 2 } },
        spellLook = { Wrath = { font = "barlow", size = 120 }, Starfire = { reagents = true }, Moonfire = { size = 90 } },
        iconSize = { cd = { Moonfire = 120, Wrath = 120, Shred = 80 }, debuff = { Moonfire = 110 } },
        lastTrap = { util = { ["Freezing Trap"] = true } },
        countTicks = { cd = { Moonfire = true, Rip = true, Rake = true, ["Entangling Roots"] = true }, util = { Lacerate = true },
            debuff = { Moonfire = true, ["Insect Swarm"] = true, Rip = true, Rake = true } },
        glowMissing = { buff = { Thorns = true, ["Mark of the Wild"] = true }, debuff = { ["Faerie Fire"] = true } },
        glowActive = { buff = { Clearcasting = true, ["Nature's Grace"] = true } }, handOthers = { buff = { ["hand:main"] = true } },
        dimUntilWarn = { debuff = { Moonfire = true, ["Insect Swarm"] = true } },
        missingPicks = { buff = { ["Mark of the Wild"] = true }, debuff = { ["Insect Swarm"] = true } }, glowActiveSize = 120,
        auraSound = { buff = { Thorns = "bell", Clearcasting = "fanfare" }, debuff = { Moonfire = "chime", Rip = "warhorn" } },
        timeColours = { buff = { ["Nature's Grace"] = { 10, 5, "green", "yellow", "red" } },
            debuff = { Moonfire = { 10, 5, "green", "yellow", "red" }, ["Insect Swarm"] = { 12, 3, "white", "#ff8800", "purple" },
                Rip = { 10, 5, "green", "yellow", "red" }, Rake = { 10, 5, "green", "yellow", "red" } } } }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, keybinds = true, castBar = true, pulse = true, prdText = true,
        barStyle = "split", font = "barlow", chars = { ["Player-1-0001"] = "Big" }, profiles = { Big = profile },
        bars = { cd = { glowProcs = true, tickAt = "BOTTOM", tickColour = "gold", size = 44 }, util = { glowProcs = true, tickFrom = 0 },
            debuff = { tickColour = "red", showMissing = true } } })
    local P = ns.ProfileShare
    local mine = ns.ProfileLists()
    local text = P.Export()
    local shared = P.Read(text)
    -- Sets by bar with something in them, as text.
    local function Sets(sets)
        local out = {}
        for key, set in pairs(type(sets) == "table" and sets or {}) do
            if type(set) == "table" and next(set) then out[key] = set end
        end
        return H.Text(out)
    end
    -- Each thing the profile has beside the string's: whether they match.
    local same = {}
    for _, pair in ipairs({ { "onlyWhenMissing", "only" }, { "warnAt", "warns" }, { "iconSize", "sizes" }, { "lastTrap", "traps" },
        { "joins", "joins" }, { "auraSound", "sounds" }, { "timeColours", "times" } }) do
        same[#same + 1] = pair[1] .. "=" .. tostring(Sets(mine[pair[1]]) == Sets(shared[pair[2]]))
    end
    for _, field in ipairs({ "countTicks", "glowMissing", "glowActive", "handOthers", "dimUntilWarn", "missingPicks" }) do
        same[#same + 1] = field .. "=" .. tostring(Sets(mine[field]) == Sets(shared.options[field]))
    end
    same[#same + 1] = "spellLook=" .. tostring(H.Text(mine.spellLook) == H.Text(shared.looks))
    same[#same + 1] = "forms=" .. tostring(H.Text(mine.forms) == H.Text(shared.forms))
    same[#same + 1] = "glowActiveSize=" .. tostring(mine.glowActiveSize == shared.glowSize)
    Equal(table.concat({ H.Sane(ns, shared) .. "|" .. shared.skipped, tostring(#text <= P.MAX_TEXT), table.concat(same, " "),
        tostring(shared.setup.bars.cd.glowProcs) .. " " .. tostring(shared.setup.bars.util.glowProcs) }, " | "),
        "|0 | true | onlyWhenMissing=true warnAt=true iconSize=true lastTrap=true joins=true auraSound=true timeColours=true countTicks=true"
        .. " glowMissing=true glowActive=true handOthers=true dimUntilWarn=true missingPicks=true spellLook=true forms=true glowActiveSize=true"
        .. " | true true", "read back with every option the profile has and nothing left out, within the longest string read")
    Equal(P.Describe(shared), "Holds 30 bar entries and 12 pulse ticks, with icons for 3 forms, own countdowns for 3 spells, low-time"
        .. " warnings for 5 auras, colours by time left for 5 auras, own sizes for 4 icons, the trap you last laid shown on 1 icon, 23 icon"
        .. " options and its look and layout.",
        "said in one line (each sound one of the icon options)")
    io.write("Share: a big setup with every option on is " .. #text .. " letters as a string.\n")
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns2.ProfileShare.Import("Big", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ns2.ProfileShare.Export() == text) .. " " .. #printed, "true 0", "imported with its look on another account: the same string back")
end)()

-- Every new choice of one update at once, out and back ----------------------------------------------
-- (The warlock's list, built in groups: each group's own block is above.)
-- Two extra bars with their lists, settings and a spot moved by numbers,
-- own countdowns, Warn at on an extra bar and a base one, own icon sizes,
-- and in the look the minutes countdown, the shipped fonts, heals and
-- absorbs at the health bar's ends and a percent with no sign, all in one
-- profile: none drops another. Read back sane with nothing left out, said
-- in one line, copied sharing no table, kept over a switch to a profile
-- without the extras and a reload, imported on another account with and
-- without the look into new profiles (the look only when asked; Ticked only
-- never goes), and shared back as the very same string.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, prdText = true, listTicked = true,
        countdownFormat = "minutes", font = "barlow", warningFont = "saira", prdTextFont = "fira",
        prdHealthAt = "sides", prdHealthLeft = "heals", prdHealthRight = "absorbs", prdPowerCentre = "bare" })
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    local mine = ns.ProfileName()
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "util")
    B:SetAura("debuff", "Moonfire", true)
    B:SetAura("buff", "Thorns", true)
    local added = { B:AddBar("debuff") }
    added[#added + 1] = select(2, B:AddBar("buff"))
    B:SetAura("debuff2", "Wrath", true)
    B:SetAura("buff2", "Mark of the Wild", true)
    B:SetOption("debuff2", "showMissing", true)
    B:SetOption("buff2", "showMissing", true)
    B:SetOption("debuff2", "size", 44)
    B:SetSpellLook("Wrath", "font", "saira")
    B:SetSpellLook("Wrath", "size", 130)
    B:SetSpellLook("Moonfire", "font", "fira")
    B:SetWarnAt("debuff2", "Wrath", 3)
    B:SetWarnAt("buff2", "Mark of the Wild", 600)
    B:SetWarnAt("debuff", "Moonfire", 5)
    B:SetOwnSize("debuff2", "Wrath", 130)
    B:SetOwnSize("cd", "Moonfire", 75)
    local moved = B:MoveBar("debuff2", 120, -40)
    Equal(tostring(added[1]) .. " " .. tostring(added[2]) .. " " .. tostring(added[4]) .. " " .. tostring(moved) .. " | "
        .. table.concat(ns.BAR_KEYS, " "), "true debuff2 buff2 true | cd util buff buff2 debuff debuff2",
        "two extra bars added, each after its kind, and Debuffs 2 moved by numbers")
    -- What a profile carries of this update's: the lists, the extra bars, own countdowns, warnings and sizes.
    local function Carried(p)
        return H.Text({ cd = p.cd, util = p.util, buff = p.buff, buff2 = p.buff2, debuff = p.debuff, debuff2 = p.debuff2,
            extraBars = p.extraBars, spellLook = p.spellLook, warnAt = p.warnAt, iconSize = p.iconSize })
    end
    local carried = Carried(ns.ProfileLists())
    Equal(carried, '{["buff"]={[1]="Thorns"},["buff2"]={[1]="Mark of the Wild"},["cd"]={[1]="Moonfire"},["debuff"]={[1]="Moonfire"},'
        .. '["debuff2"]={[1]="Wrath"},["extraBars"]={["buff2"]=true,["debuff2"]=true},["iconSize"]={["cd"]={["Moonfire"]=75},'
        .. '["debuff2"]={["Wrath"]=130}},["spellLook"]={["Moonfire"]={["font"]="fira"},["Wrath"]={["font"]="saira",["size"]=130}},'
        .. '["util"]={[1]="Wrath"},["warnAt"]={["buff2"]={["Mark of the Wild"]=600},["debuff"]={["Moonfire"]=5},["debuff2"]={["Wrath"]=3}}}',
        "all kept in the profile together")

    local text = P.Export()
    local shared = P.Read(text)
    local look, d2 = shared.setup.look, shared.setup.bars.debuff2
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. tostring(#text < 2000) .. " | " .. H.Text({ extras = shared.extras,
        looks = shared.looks, warns = shared.warns, sizes = shared.sizes, debuff2 = shared.lists.debuff2, buff2 = shared.lists.buff2 }),
        '|0 true | {["buff2"]={[1]="Mark of the Wild"},["debuff2"]={[1]="Wrath"},["extras"]={["buff2"]=true,["debuff2"]=true},'
        .. '["looks"]={["Moonfire"]={["font"]="fira"},["Wrath"]={["font"]="saira",["size"]=130}},["sizes"]={["cd"]={["Moonfire"]=75},'
        .. '["debuff2"]={["Wrath"]=130}},["warns"]={["buff2"]={["Mark of the Wild"]=600},["debuff"]={["Moonfire"]=5},["debuff2"]={["Wrath"]=3}}}',
        "read back sane, nothing left out, short enough for one Discord message: every new part of the profile")
    Equal(table.concat({ tostring(look.countdownFormat), tostring(look.font), tostring(look.warningFont), tostring(look.prdTextFont),
        tostring(look.prdHealthAt), tostring(look.prdHealthLeft), tostring(look.prdHealthRight), tostring(look.prdPowerCentre),
        tostring(look.listTicked), tostring(look.prdText) }, " "), "minutes barlow saira fira sides heals absorbs bare nil nil",
        "and in its look every new choice, never Ticked only nor a tick switching a part on")
    Equal(tostring(d2.size) .. " " .. tostring(d2.showMissing) .. " " .. tostring(d2.x == ns.BarData("debuff2").x and d2.y == ns.BarData("debuff2").y),
        "44 true true", "Debuffs 2's own settings, and the spot it was moved to")
    Equal(P.Describe(shared), "Holds 6 bar entries, with own countdowns for 2 spells, low-time warnings for 3 auras, 2 extra bars, own"
        .. " sizes for 2 icons and its look and layout.", "said in one line: commas, then and before the last")

    -- Copy: the same, sharing no table; a switch away and back; a reload.
    ns.CopyProfile("Copy")
    local copy, original, shares = db.profiles.Copy, db.profiles[mine], {}
    for _, field in ipairs({ "extraBars", "spellLook", "warnAt", "iconSize", "debuff2", "buff2" }) do
        if copy[field] == original[field] then shares[#shares + 1] = field end
        for key, value in pairs(type(copy[field]) == "table" and copy[field] or {}) do
            if type(value) == "table" and value == original[field][key] then shares[#shares + 1] = field .. "." .. key end
        end
    end
    Equal(Carried(ns.ProfileLists()) .. " " .. table.concat(shares, " ") .. "| " .. tostring(P.Export() == text), carried .. " | true",
        "Copy carries all of it, sharing no table, and shares the same string")
    ns.UseProfile(mine)
    ns.CopyProfile("Plain")
    B:RemoveBar("debuff2")
    B:RemoveBar("buff2")
    local plain = table.concat(ns.BAR_KEYS, " ")
    ns.UseProfile(mine)
    Equal(plain .. " | " .. table.concat(ns.BAR_KEYS, " ") .. " | " .. Carried(ns.ProfileLists()) .. " " .. tostring(P.Export() == text),
        "cd util buff debuff | cd util buff buff2 debuff debuff2 | " .. carried .. " true",
        "a profile with the extras removed, then back: all there, the same string")
    local reloaded = Start(db)
    Equal(reloaded.ProfileName() .. " " .. tostring(reloaded.ProfileShare.Export() == text) .. " " .. tostring(reloaded.Get("listTicked"))
        .. " " .. reloaded.Get("countdownFormat"), mine .. " true true minutes", "over a reload: the same string, your own choices kept")

    -- Another account, with its look, then without it on a third.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local db2 = ForeverEnhancedCooldownManagerDB
    local own = ns2.ProfileName()
    local ownBefore = H.Text(db2.profiles[own])
    local ok = ns2.ProfileShare.Import("With look", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ok) .. " " .. ns2.ProfileName() .. " | " .. Carried(ns2.ProfileLists()) .. " | " .. table.concat(ns2.BAR_KEYS, " ")
        .. " " .. ns2.BarData("debuff2").size .. " " .. tostring(ns2.ProfileShare.Export() == text) .. " " .. tostring(H.Text(db2.profiles[own]) == ownBefore),
        "true With look | " .. carried .. " | cd util buff buff2 debuff debuff2 44 true true",
        "imported with its look: a new profile with all of it and the extra bars, the same string back, the importer's own as it was")
    Equal(table.concat({ ns2.Get("countdownFormat"), ns2.Get("font"), ns2.Get("warningFont"), ns2.Get("prdTextFont"), ns2.Get("prdHealthAt"),
        ns2.Get("prdHealthLeft"), ns2.Get("prdHealthRight"), ns2.Get("prdPowerCentre"), tostring(ns2.Get("listTicked")) }, " "),
        "minutes barlow saira fira sides heals absorbs bare false", "the look came; Ticked only stayed the importer's own")
    character = { guid = "Player-1-0088", name = "Tam", realm = "Zephras" }
    local ns3 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns3.ProfileShare.Import("No look", ns3.ProfileShare.Read(text), false)
    Equal(Carried(ns3.ProfileLists()) .. " | " .. ns3.Get("countdownFormat") .. " " .. ns3.Get("font") .. " " .. ns3.Get("prdHealthLeft") .. " "
        .. tostring(ns3.ProfileShare.Export() == text), carried .. " | game friz value false",
        "imported without its look: all of the profile's, the look the importer's own (so its string differs)")
    Equal(#printed, 0, "no errors")
end)()

-- Third bars of a kind in strings (a player's idea: a third cooldown bar) ---------------------------------
-- Four extra bars, Cooldowns 3 and Debuffs 3 among them, out and back sane,
-- nothing left out, in one Discord message; imported on another account
-- with its look, the same string back. A string naming a fifth, or Buffs 4,
-- is read sane with those left out and counted.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    for _, kind in ipairs({ "cd", "cd", "debuff", "debuff" }) do B:AddBar(kind) end
    B:Assign("Moonfire", "cd3")
    B:Assign("Wrath", "cd2")
    B:SetAura("debuff3", "Moonfire", true)
    B:SetWarnAt("debuff3", "Moonfire", 4)
    B:SetOption("cd3", "size", 40)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(table.concat({ H.Sane(ns, shared), tostring(shared.skipped), tostring(#text < 2000), H.Text(shared.extras), H.Text(shared.lists.cd3),
        H.Text(shared.warns.debuff3), tostring(shared.setup.bars.cd3.size), P.Describe(shared) }, " | "),
        ' | 0 | true | {["cd2"]=true,["cd3"]=true,["debuff2"]=true,["debuff3"]=true} | {[1]="Moonfire"} | {["Moonfire"]=4} | 40 | Holds 3 bar'
        .. " entries, with low-time warnings for 1 aura, 4 extra bars and its look and layout.",
        "four extra bars, two of them third ones: read back sane, nothing left out, said in one line")
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns2.ProfileShare.Import("With look", ns2.ProfileShare.Read(text), true)
    Equal(table.concat(ns2.BAR_KEYS, " ") .. " | " .. ns2.BarData("cd3").size .. " " .. tostring(ns2.ProfileShare.Export() == text),
        "cd cd2 cd3 util buff debuff debuff2 debuff3 | 40 true", "imported with its look on another account: all four, the same string back")
    local odd = ns2.ProfileShare.Read(H.String({ l = { cd = {}, util = {}, buff = {}, debuff = {}, buff4 = { "Thorns" }, util3 = { "Wrath" } },
        x = { cd2 = true, util2 = true, buff2 = true, debuff2 = true, util3 = true, buff4 = true } }))
    Equal(H.Sane(ns2, odd) .. "|" .. tostring(odd.skipped) .. " " .. H.Text(odd.extras), '|4 {["buff2"]=true,["cd2"]=true,["debuff2"]=true,'
        .. '["util2"]=true}', "a fifth extra bar (Utility 3) and Buffs 4: left out, each with its list, and counted")
    Equal(#printed, 0, "no errors")
end

-- Keep them greyed with no target in strings --------------------------------------------------------
-- The Debuffs bar's tick goes with the look and layout like its other
-- settings. A string made before it reads as off, and so does one on the
-- Buffs bar, which has none; anything but true or false is left out.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:SetAura("debuff", "Moonfire", true)
    B:SetOption("debuff", "showMissing", true)
    B:SetOption("debuff", "greyedNoTarget", true)
    local function Lists() return { cd = {}, util = {}, buff = {}, debuff = { "Moonfire" } } end
    -- Made by 1.6.0: missing debuffs greyed, and nothing about keeping them.
    local old = P.Read(H.String({ a = "1.6.0", l = Lists(), g = { s = {}, b = { debuff = { showMissing = true } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. tostring(old.setup.bars.debuff.greyedNoTarget), "|0 nil",
        "a string from before it reads as it did, with no Keep them greyed with no target")
    P.Import("Old", old, true)
    Equal(tostring(ns.BarData("debuff").greyedNoTarget) .. " " .. tostring(ns.BarData("debuff").showMissing), "false true",
        "imported with its look: off, its missing debuffs greyed on")
    local odd = P.Read(H.String({ l = Lists(), g = { s = {}, b = { buff = { greyedNoTarget = true }, debuff = { greyedNoTarget = true } },
        l = {}, k = {} } }))
    P.Import("Odd", odd, true)
    Equal(tostring(ns.BarData("debuff").greyedNoTarget) .. " " .. tostring(ns.BarData("buff").greyedNoTarget),
        "true false", "on the Debuffs bar it comes; on the Buffs bar, which has none, it's off")
    local bad = P.Read(H.String({ l = Lists(), g = { s = {}, b = { debuff = { greyedNoTarget = "yes" } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.bars.debuff.greyedNoTarget), "|1 nil",
        "anything but true or false: left out, and counted")
    Equal(#printed, 0, "no errors")
end

-- Missing buffs in colour in strings -------------------------------------------------------------
-- The Buffs bar's In colour (a player's ask, 24 Nov 2026) goes with the look
-- and layout like the Debuffs bar's. A string from 1.10.20 or before (or
-- with no version) says nothing of it, so yours stays; one made since that
-- leaves it out has it off. On a cooldown bar, which has none, it's left out
-- and counted.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetOption("buff", "showMissing", true)
    B:SetOption("buff", "missingColour", true)
    local shared = P.Read(P.Export())
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. tostring(shared.setup.bars.buff.missingColour), "|0 true",
        "out and back with the look: the Buffs bar's In colour carried")
    local function Lists() return { cd = {}, util = {}, buff = { "Thorns" }, debuff = {} } end
    local function Took(name, version)
        B:SetOption("buff", "missingColour", true)
        P.Import(name, P.Read(H.String({ a = version, l = Lists(), g = { s = {}, b = {}, l = {}, k = {} } })), true)
        return tostring(ns.BarData("buff").missingColour)
    end
    Equal(Took("Old", "1.10.20") .. " " .. Took("None", nil) .. " " .. Took("New", "dev"), "true true false",
        "from 1.10.20 or before yours stays; made since and left out: off")
    local odd = P.Read(H.String({ a = "dev", l = Lists(), g = { s = {}, b = { cd = { missingColour = true } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped, "|1", "on a cooldown bar, which has none: left out and counted")
    Equal(#printed, 0, "no errors")
end

-- Light up for anyone's debuffs in strings -------------------------------------------------------
-- The Debuffs bar's tick (a player's idea, 23 Nov 2026) goes with the look
-- and layout like its other settings, an extra Debuffs bar's too. A string
-- from 1.10.20 or before (or with no version) says nothing of it, so yours
-- stays; one made since that leaves it out has it off. On a Buffs or
-- cooldown bar, which have none, it's left out and counted, and so is
-- anything but true or false.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:SetAura("debuff", "Moonfire", true)
    B:SetOption("debuff", "anyCaster", true)
    local shared = P.Read(P.Export())
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. tostring(shared.setup.bars.debuff.anyCaster) .. " "
        .. tostring(shared.setup.bars.buff.anyCaster), "|0 true nil",
        "out and back with the look: the Debuffs bar's carried, the Buffs bar's left out (it has none)")
    local function Lists() return { cd = {}, util = {}, buff = {}, debuff = { "Moonfire" } } end
    local function Took(name, version)
        B:SetOption("debuff", "anyCaster", true)
        P.Import(name, P.Read(H.String({ a = version, l = Lists(), g = { s = {}, b = {}, l = {}, k = {} } })), true)
        return tostring(ns.BarData("debuff").anyCaster)
    end
    Equal(Took("Old", "1.10.20") .. " " .. Took("None", nil) .. " " .. Took("New", "dev"), "true true false",
        "from 1.10.20 or before yours stays; made since and left out: off")
    local odd = P.Read(H.String({ a = "dev", l = Lists(), g = { s = {}, b = { buff = { anyCaster = true },
        cd = { anyCaster = true }, debuff = { anyCaster = true } }, l = {}, k = {} } }))
    P.Import("Odd", odd, true)
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. tostring(ns.BarData("debuff").anyCaster) .. " "
        .. tostring(ns.BarData("buff").anyCaster), "|2 true false",
        "on the Debuffs bar it comes; on the Buffs and Cooldowns bars, which have none, it's left out and counted")
    local bad = P.Read(H.String({ a = "dev", l = Lists(), g = { s = {}, b = { debuff = { anyCaster = "yes" } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.bars.debuff.anyCaster), "|1 nil",
        "anything but true or false: left out, and counted")
    -- An extra Debuffs bar's own, out and back with it.
    B:AddBar("debuff")
    B:SetOption("debuff2", "anyCaster", true)
    local extra = P.Read(P.Export())
    Equal(H.Sane(ns, extra) .. "|" .. extra.skipped .. " " .. tostring(extra.setup.bars.debuff2.anyCaster), "|0 true",
        "Debuffs 2 has its own, carried with the bar")
    -- Watch (Llethander's idea): Debuffs 2 on your focus, out and back; a
    -- Buffs bar's, or anything but target or focus, left out and counted.
    B:SetOption("debuff2", "watch", "focus")
    local watched = P.Read(P.Export())
    Equal(H.Sane(ns, watched) .. "|" .. watched.skipped .. " " .. tostring(watched.setup.bars.debuff2.watch) .. " "
        .. tostring(watched.setup.bars.debuff.watch), "|0 focus nil",
        "Debuffs 2's Watch: Focus is carried; Debuffs on its default (your target) says nothing")
    local wrong = P.Read(H.String({ a = "dev", l = Lists(), g = { s = {}, b = { buff = { watch = "focus" },
        debuff = { watch = "pet" } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, wrong) .. "|" .. wrong.skipped .. " " .. tostring(wrong.setup.bars.debuff.watch), "|2 nil",
        "on a Buffs bar, or not target or focus: left out, and counted")
    B:SetOption("debuff2", "watch", "target")
    B:RemoveBar("debuff2")
    Equal(#printed, 0, "no errors")
end

-- Hide when in strings -------------------------------------------------------------------------------
-- Each bar's Hide when (a player's idea) goes with the look and layout like
-- its other settings: its five ticks, the forms picked and Any or All, on
-- every kind of bar, an extra one's too. Left at their defaults (off, none
-- picked, Any) a string carries none of them, so strings stay as short as
-- before. A string from 1.10.23 or before (or with no version) says nothing
-- of them, so yours stay; one made since that leaves them out has them off.
-- The forms picked are their lists' numbers as kept ("1,5"): anything else
-- is left out and counted, and so is anything but Any or All, or a tick
-- that isn't true or false.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    local quiet = P.Read(P.Export())
    local said = {}
    for key, bar in pairs(quiet.setup.bars) do
        for field in pairs(bar) do
            if field:find("^hide") and field ~= "hidePet" and field ~= "hideOutside" then said[#said + 1] = key .. "." .. field end
        end
    end
    Equal(H.Sane(ns, quiet) .. "|" .. table.concat(said, " "), "|", "all at their defaults: a string carries none of them")
    local function Ticks(key)
        local data, on = ns.BarData(key), {}
        for _, field in ipairs(ns.HIDE_WHEN) do on[#on + 1] = tostring(data[field]) end
        return table.concat(on, " ") .. " [" .. data.hideForms .. "] " .. data.hideMatch
    end
    local function Mine()
        for _, field in ipairs(ns.HIDE_WHEN) do B:SetOption("cd", field, true) end
        B:SetOption("cd", "hideForms", "1,5")
        B:SetOption("cd", "hideMatch", "all")
        B:SetOption("buff", "hideResting", true)
    end
    local function Plain()
        for _, key in ipairs({ "cd", "buff" }) do
            for _, field in ipairs(ns.HIDE_WHEN) do B:SetOption(key, field, false) end
            B:SetOption(key, "hideForms", "")
            B:SetOption(key, "hideMatch", "any")
        end
    end
    Mine()
    local text = P.Export()
    local shared = P.Read(text)
    local cd = shared.setup.bars.cd
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. table.concat({ tostring(cd.hideMounted), tostring(cd.hideTaxi),
        tostring(cd.hideResting), tostring(cd.hideForm), tostring(cd.hideNoTarget), tostring(cd.hideNoEnemy), tostring(cd.hideRange), tostring(cd.hideForms), tostring(cd.hideMatch),
        tostring(shared.setup.bars.buff.hideResting), tostring(shared.setup.bars.buff.hideMounted) }, " "),
        "|0 true true true true true true true 1,5 all true nil", "out and back with the look: every tick, the forms picked and All carried, each bar its own")
    -- Imported with the look into settings all off: they come back.
    Plain()
    P.Import("Hide Back", P.Read(text), true)
    Equal(Ticks("cd") .. " | " .. Ticks("buff"), "true true true true true true true [1,5] all | false false true false false false false [] any",
        "imported with the look: each bar's Hide when as it was shared")
    -- Old strings: yours stay; since then, left out means off.
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } end
    local function Took(name, version)
        Mine()
        P.Import(name, P.Read(H.String({ a = version, l = Lists(), g = { s = {}, b = {}, l = {}, k = {} } })), true)
        return Ticks("cd")
    end
    Equal(Took("Old", "1.10.23") .. " || " .. Took("None", nil) .. " || " .. Took("New", "dev"), "true true true true true true true [1,5] all || "
        .. "true true true true true true true [1,5] all || false false false false false false false [] any",
        "from 1.10.23 or before (or no version) yours stay; made since and left out: off")
    -- A string with odd ones: each left out and counted, the good one kept.
    local odd = P.Read(H.String({ a = "dev", l = Lists(), g = { s = {}, b = { cd = { hideMounted = "yes", hideTaxi = true,
        hideForms = "5,99", hideMatch = "both" }, util = { hideForms = "1,5", hideNoTarget = 1 } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. tostring(odd.setup.bars.cd.hideTaxi) .. " " .. tostring(odd.setup.bars.cd.hideForms)
        .. " " .. tostring(odd.setup.bars.cd.hideMatch) .. " " .. tostring(odd.setup.bars.util.hideForms), "|4 true nil nil 1,5",
        "a tick that isn't true or false, forms not as kept, and anything but Any or All: left out and counted")
    -- An extra bar's own, out and back with it.
    B:AddBar("util")
    B:SetOption("util2", "hideNoTarget", true)
    local extra = P.Read(P.Export())
    Equal(H.Sane(ns, extra) .. "|" .. extra.skipped .. " " .. tostring(extra.setup.bars.util2.hideNoTarget), "|0 true",
        "Utility 2 has its own, carried with the bar")
    B:RemoveBar("util2")
    Plain()
    Equal(#printed, 0, "no errors")
end

-- Show in full on mouseover, Follow my cursor and By my focus's nameplate in strings ---------------------
-- Each bar's own, carried with the look; a Buffs or Debuffs bar's cursor
-- and a Cooldowns or Utility bar's focus only, and at their defaults none.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    local NEW = { "mouseover", "followCursor", "followX", "followY", "focusPlate", "focusSide", "focusX", "focusY" }
    local function Carried(shared)
        local said = {}
        for _, key in ipairs({ "cd", "util", "buff", "debuff" }) do
            for _, field in ipairs(NEW) do
                local value = (shared.setup.bars[key] or {})[field]
                if value ~= nil then said[#said + 1] = key .. "." .. field .. "=" .. tostring(value) end
            end
        end
        return table.concat(said, " ")
    end
    Equal(Carried(P.Read(P.Export())), "", "all at their defaults: a string carries none of them")
    B:SetOption("cd", "mouseover", true)
    B:SetOption("cd", "focusPlate", true)
    B:SetOption("cd", "focusSide", "left")
    B:SetOption("cd", "focusX", -12)
    B:SetOption("buff", "followCursor", true)
    B:SetOption("buff", "followY", 25)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. Carried(shared),
        "|0 cd.mouseover=true cd.focusPlate=true cd.focusSide=left cd.focusX=-12 buff.followCursor=true buff.followY=25",
        "out with the look: each bar's own, only those changed")
    for _, field in ipairs(NEW) do
        for _, key in ipairs({ "cd", "buff" }) do B:SetOption(key, field, nil) end -- (back to its default)
    end
    P.Import("Follow Back", P.Read(text), true)
    local cd, buff = ns.BarData("cd"), ns.BarData("buff")
    Equal(table.concat({ tostring(cd.mouseover), tostring(cd.focusPlate), cd.focusSide, cd.focusX, tostring(buff.followCursor), buff.followY },
        " "), "true true left -12 true 25", "imported with the look: back as shared")
    -- On the wrong kind of bar, or out of its limits: left out and counted.
    local Lists = function() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } end
    local odd = P.Read(H.String({ a = "dev", l = Lists(), g = { s = {}, b = { cd = { followCursor = true, followX = 5 },
        buff = { focusPlate = true, mouseover = "yes" }, util = { focusSide = "up", focusX = 500 } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. Carried(odd), "|6 ", "a cursor on a Cooldowns bar, a focus on a Buffs bar,"
        .. " a tick that isn't true or false and a side or offset out of reach: each left out and counted")
    Equal(#printed, 0, "no errors")
end

-- Swap with my form in strings ------------------------------------------------------------------------
-- The tick goes with the profile (w), beside its form lists: imported with
-- or without the look, into the new profile only. A string made by 1.6.0
-- has it with a bar's settings in the look: read into the profile all the
-- same. A string made before it reads as off; on the Buffs or Debuffs bar,
-- which have none, it's off; anything but true is left out (1.6.0's false
-- read as off), and so is the never-released Only show what your form can
-- use. Each form's lists go with the profile (f): only a form with a list
-- of its own (the game's data: Dire Bear Form shares Bear Form's), the
-- Cooldowns and Utility bars only, each entry checked as on a bar's list
-- and on one of a form's two bars; a string with none makes none.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    local own = ns.ProfileName()
    B:Assign("Moonfire", "cd")
    B:SetOption("cd", "swapForm", true)
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } end
    -- Made by 1.5.9: When ready, and nothing about forms.
    local old = P.Read(H.String({ a = "1.5.9", l = Lists(), g = { s = {}, b = { cd = { whenReady = "dim" } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. H.Text(old.swap) .. " " .. H.Text(old.forms), "|0 {} {}",
        "a string from before it reads as it did: no Swap with my form, and no form lists")
    local ok = P.Import("Old", old, true)
    Equal(tostring(ok) .. " " .. tostring(ns.Swaps("cd")) .. " " .. ns.BarData("cd").whenReady .. " "
        .. tostring(S[B.driver].events.UPDATE_SHAPESHIFT_FORM) .. " " .. H.Text(db.profiles.Old.forms) .. " | "
        .. H.Text(db.profiles[own].swapForm), 'true false dim nil {} | {["cd"]=true}',
        "imported with its look: off, When ready as it says, your form no longer heard, no form lists; the profile you were on"
            .. " still ticked")
    -- Made by 1.6.0: the tick with a bar's settings, in the look.
    local odd = P.Read(H.String({ a = "1.6.0", l = Lists(), g = { s = {}, b = { cd = { swapForm = true }, buff = { swapForm = true },
        util = { swapForm = false } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. H.Text(odd.swap) .. " " .. tostring(odd.setup.bars.cd.swapForm),
        '|0 {["cd"]=true} nil', "a 1.6.0 string: its tick read for the profile, not the look; the Buffs bar's off, nothing left out")
    P.Import("Odd", odd, true)
    Equal(tostring(ns.Swaps("cd")) .. " " .. tostring(ns.Swaps("buff")) .. " " .. tostring(ns.Swaps("util")) .. " "
        .. tostring(S[B.driver].events.UPDATE_SHAPESHIFT_FORM) .. " " .. tostring(rawget(db.bars.cd, "swapForm")), "true false false true nil",
        "on the Cooldowns bar it comes, heard at once; on the Buffs bar, which has none, it's off; never with the bars' settings")
    P.Import("Odd Lists", odd, false)
    Equal(ns.ProfileName() .. " " .. tostring(ns.Swaps("cd")), "Odd Lists true", "and without its look too: it's the profile's")
    local bad = P.Read(H.String({ l = Lists(), g = { s = {}, b = { cd = { swapForm = "yes", onlyForm = true } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. H.Text(bad.swap) .. " " .. tostring(bad.setup.bars.cd.onlyForm),
        "|2 {} nil", "anything but true or false left out, and the never-released Only show what your form can use: both counted")
    -- Made now: the profile's ticks (w), only true on the Cooldowns or
    -- Utility bar; anything else left out and counted.
    local w = P.Read(H.String({ l = Lists(), w = { cd = true, util = "yes", buff = true, x = true } }))
    Equal(H.Sane(ns, w) .. "|" .. w.skipped .. " " .. H.Text(w.swap), '|3 {["cd"]=true}',
        "w: Cooldowns' tick kept; Utility's \"yes\", the Buffs bar's and a bar no one has left out")
    local notTable = P.Read(H.String({ l = Lists(), w = "cd" }))
    Equal(H.Sane(ns, notTable) .. "|" .. notTable.skipped .. " " .. H.Text(notTable.swap), "|1 {}", "w that isn't a table: left out")
    ns.UseProfile(own)
    local mine = P.Read(P.Export())
    Equal(H.Text(mine.swap) .. " " .. tostring(mine.setup.bars.cd.swapForm), '{["cd"]=true} nil',
        "shared: the tick goes with the profile (w), not with the bar's settings")
    -- Form lists: Bear Form's (5) with a spell twice, one on both its bars,
    -- a number, a bad item and a Buffs list; Cat Form's (1) with too many;
    -- Dire Bear Form's (8, Bear Form's own), a form no class takes, a list
    -- that isn't one, and a form by name.
    local many = {}
    for i = 1, 45 do many[i] = "Spell " .. i end
    local text = H.String({ l = Lists(), c = { ["Spell 3"] = { 1243 } }, f = {
        [5] = { cd = { "Maul", "Swipe", "Maul", 7, "item:0" }, util = { "Swipe", "Bash", "slot:13" }, buff = { "Thorns" }, x = {} },
        [1] = { cd = many }, [8] = { cd = { "Maul" } }, [99] = { cd = { "Maul" } }, [31] = "nope", moon = { cd = {} } } })
    local forms = P.Read(text)
    Equal(H.Sane(ns, forms) .. "|" .. H.Text(forms.forms[5]) .. " | " .. #forms.forms[1].cd .. " " .. forms.forms[1].cd[40] .. " | "
        .. tostring(forms.forms[8]) .. " " .. tostring(forms.forms[99]) .. " | " .. forms.skipped .. " | " .. H.Text(forms.added)
        .. " | " .. P.Describe(forms),
        '|{["cd"]={[1]="Maul",[2]="Swipe"},["util"]={[1]="Bash",[2]="slot:13"}} | 40 Spell 40 | nil nil | 15 | {["Spell 3"]={[1]=1243}}'
            .. " | Holds 1 bar entry, with icons for 2 forms. 15 left out, as this version doesn't use them.",
        "read: each form's lists checked as a bar's are, the rest left out and counted; a spell added by ID only on a form's"
            .. " list keeps its IDs; said as the forms with icons, their entries not counted as the bars'")
    P.Import("Forms", forms, false)
    local saved = db.profiles.Forms.forms
    Equal(H.Text(saved[5]) .. " | " .. #saved[1].cd .. " | " .. tostring(saved[8]) .. " | " .. H.Text(ns.CustomSpells()["Spell 3"]),
        '{["cd"]={[1]="Maul",[2]="Swipe"},["util"]={[1]="Bash",[2]="slot:13"}} | 40 | nil | {[1]=1243}',
        "imported: each form's lists as read, in the new profile, and the spell added by ID")
    B:Changed()
    Equal(H.Text(ns.CustomSpells()["Spell 3"]), "{[1]=1243}", "kept while it's on a form's list (no bar's normal list has it)")
    local again = P.Read(P.Export())
    Equal(H.Text(again.forms) .. " | " .. H.Text(again.added), H.Text(forms.forms) .. " | " .. H.Text(forms.added),
        "shared again: the same form lists, and the added spell's IDs")
    -- Shared while Cooldowns shows bear form's list: the normal list still
    -- goes as the normal one.
    ns.SetEditingForm(5)
    local whileBear = P.Read(P.Export())
    ns.SetEditingForm(nil)
    Equal(table.concat(ns.ActiveList("cd"), ",") .. " | " .. table.concat(whileBear.lists.cd, ",") .. " | "
        .. table.concat(whileBear.forms[5].cd, ","), "Moonfire | Moonfire | Maul,Swipe",
        "shared while bear form's list shows: each list as itself")
    Equal(#printed, 0, "no errors")
end

-- Swap with my form on a Debuffs bar, in strings ------------------------------------------------------
-- (Squirt's yes, 16 Nov 2026: a player's idea, one debuff shown only in a
-- certain form.) The Debuffs bar's tick (w) and each form's list for it (f)
-- go with the profile as the cooldown bars' do: a form's list checked as a
-- bar's, each debuff once on it (it may be on a cooldown bar's list for that
-- form too); an extra Debuffs bar's only with that bar. Each entry's own
-- choices for a debuff only on a form's list (Warn at, Count ticks, a join
-- after an entry there) go with it. Strings without any read and share
-- exactly as before, and a 1.6.0 string never ticks the Debuffs bar.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    for _, entry in ipairs({ "Moonfire", "Garrote", "Rake" }) do table.insert(ns.ActiveList("debuff"), entry) end
    B:Assign("Moonfire", "cd")
    B:Changed()
    local plain = P.Export()
    B:SetOption("debuff", "swapForm", true)
    -- Bear form's own list, set up from the bar's page: Faerie Fire, then
    -- Moonfire joined to it (first on the normal list, where it joins
    -- nothing), then Insect Swarm counting its ticks; Faerie Fire warns at 5.
    ns.SetEditingForm(5)
    local bear = ns.ActiveList("debuff")
    for i = #bear, 1, -1 do bear[i] = nil end
    for _, entry in ipairs({ "Faerie Fire", "Moonfire", "Insect Swarm" }) do table.insert(bear, entry) end
    ns.SetEditingForm(nil)
    ns.Joins("debuff")["Moonfire"] = true
    ns.SetWarnAt("debuff", "Faerie Fire", 5)
    ns.CountTicks("debuff")["Insect Swarm"] = true
    B:Changed()
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. H.Text(shared.swap) .. " | " .. H.Text(shared.forms) .. " | "
        .. H.Text(shared.joins.debuff) .. " " .. H.Text(shared.warns.debuff) .. " " .. H.Text(shared.options.countTicks.debuff),
        '|0 {["debuff"]=true} | {[5]={["debuff"]={[1]="Faerie Fire",[2]="Moonfire",[3]="Insect Swarm"}}} | {["Moonfire"]=true}'
            .. ' {["Faerie Fire"]=5} {["Insect Swarm"]=true}',
        "shared: the Debuffs bar's tick and bear form's list (Moonfire on it and on Cooldowns), its join, Warn at and Count ticks")
    Equal(P.Describe(shared), "Holds 4 bar entries, with icons for 1 form, low-time warnings for 1 aura, 1 icon option and its look"
        .. " and layout.", "said in a line: the bars' own entries, the one form with a list of its own, its warning and tick")
    local ok = P.Import("Bear debuffs", shared, false)
    local saved = db.profiles["Bear debuffs"]
    Equal(tostring(ok) .. " " .. ns.ProfileName() .. " " .. tostring(ns.Swaps("debuff")) .. " | " .. H.Text(saved.swapForm) .. " "
        .. H.Text(saved.forms) .. " | " .. H.Text(saved.joins.debuff) .. " " .. H.Text(saved.warnAt.debuff) .. " "
        .. H.Text(saved.countTicks.debuff),
        'true Bear debuffs true | {["debuff"]=true} {[5]={["debuff"]={[1]="Faerie Fire",[2]="Moonfire",[3]="Insect Swarm"}}} | '
            .. '{["Moonfire"]=true} {["Faerie Fire"]=5} {["Insect Swarm"]=true}',
        "imported: ticked in the new profile, with bear form's list and each of its debuffs' choices")
    Equal(P.Export(), text, "and it shares the very same string back")
    -- An extra Debuffs bar's only with that bar; the rest as ever.
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = { "Rake" } } end
    local extra = P.Read(H.String({ l = Lists(), w = { debuff = true, debuff2 = true }, f = { [1] = { debuff = { "Rake", "Rake", 7 },
        debuff2 = { "Rake" }, buff = { "Thorns" } } } }))
    Equal(H.Sane(ns, extra) .. "|" .. extra.skipped .. " " .. H.Text(extra.swap) .. " " .. H.Text(extra.forms),
        '|5 {["debuff"]=true} {[1]={["debuff"]={[1]="Rake"}}}',
        "no Debuffs 2 in the string: its tick and list left out, as are a debuff twice, a number and a Buffs bar's list")
    local withExtra = P.Read(H.String({ l = { cd = {}, util = {}, buff = {}, debuff = {}, debuff2 = { "Rake" } }, x = { debuff2 = true },
        w = { debuff2 = true }, f = { [1] = { debuff2 = { "Rake" } } } }))
    Equal(H.Sane(ns, withExtra) .. "|" .. withExtra.skipped .. " " .. H.Text(withExtra.swap) .. " " .. H.Text(withExtra.forms),
        '|0 {["debuff2"]=true} {[1]={["debuff2"]={[1]="Rake"}}}', "with Debuffs 2: its tick and cat form's list for it")
    -- Made by 1.6.0, the tick with a bar's settings: never the Debuffs bar's.
    local old = P.Read(H.String({ a = "1.6.0", l = Lists(), g = { s = {}, b = { debuff = { swapForm = true } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. H.Text(old.swap), "|0 {}", "a 1.6.0 string with it on the Debuffs bar: off, as it was")
    -- A string without any (shared before it was ticked): no tick, no form
    -- lists, and imported it shares the very same string back.
    local before = P.Read(plain)
    P.Import("Plain", before, false)
    Equal(H.Sane(ns, before) .. "|" .. before.skipped .. " " .. H.Text(before.swap) .. " " .. H.Text(before.forms) .. " "
        .. tostring(ns.Swaps("debuff")) .. " | " .. tostring(P.Export() == plain), "|0 {} {} false | true",
        "a string without it: off, no form lists, and the same string back")
    Equal(#printed, 0, "no errors")
end

-- Dimmed icons in strings made before it ------------------------------------------------------------
-- Each bar's Dimmed icons goes with the look and layout like its other
-- settings. A string made before it (with none) reads as 40%, as dim as
-- icons always were; anything but a number from 10 to 90 is left out.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    B:SetOption("cd", "dimOpacity", 70)
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } end
    -- Made by 1.5.9: When ready on Dim, and nothing about how dim.
    local old = P.Read(H.String({ a = "1.5.9", l = Lists(), g = { s = {}, b = { cd = { whenReady = "dim" } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. tostring(old.setup.bars.cd.dimOpacity), "|0 nil",
        "a string from before it reads as it did, with no Dimmed icons")
    local ok = P.Import("Old", old, true)
    Equal(tostring(ok) .. " " .. ns.BarData("cd").dimOpacity .. " " .. ns.BarData("cd").whenReady .. " "
        .. tostring(S[B:Get("cd").icons[1]].alpha), "true 40 dim 0.4", "imported with its look: 40%, so its ready icons dim as they did")
    local bad = P.Read(H.String({ l = Lists(), g = { s = {}, b = { cd = { dimOpacity = 5 }, util = { dimOpacity = "40" } }, l = {},
        k = {} } }))
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.bars.cd.dimOpacity) .. " "
        .. tostring(bad.setup.bars.util.dimOpacity), "|2 nil nil", "anything but a number from 10 to 90: left out, and counted")
    Equal(#printed, 0, "no errors")
end

-- Show the global cooldown in strings ----------------------------------------------------------------
-- Each cooldown bar's tick goes with the look and layout like its other
-- settings, only when ticked (off is the default). A string made before it
-- reads as off; anything but true or false is left out.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    -- Ticked, its sweep asks for the cooldown with the global one counted
    -- (the mock game's answer is the same either way).
    local own = C_Spell.GetSpellCooldownDuration
    C_Spell.GetSpellCooldownDuration = function(id) return own(id, true) end
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "util")
    B:SetOption("util", "showGCD", true)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. tostring(shared.setup.bars.util.showGCD) .. " "
        .. tostring(shared.setup.bars.cd.showGCD), "|0 true nil", "Utility's tick goes in the string; Cooldowns', off, is left out")
    B:SetOption("util", "showGCD", false)
    local ok = P.Import("Ticked", shared, true)
    Equal(tostring(ok) .. " " .. tostring(ns.BarData("util").showGCD) .. " " .. tostring(ns.BarData("cd").showGCD), "true true false",
        "imported with its look: ticked on Utility, off on Cooldowns")
    local function Lists() return { cd = { "Moonfire" }, util = { "Wrath" }, buff = {}, debuff = {} } end
    -- Made by 1.10.2: nothing about it.
    local old = P.Read(H.String({ a = "1.10.2", l = Lists(), g = { s = {}, b = { cd = { whenReady = "dim" } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. tostring(old.setup.bars.cd.showGCD), "|0 nil",
        "a string from before it reads as it did, with no Show the global cooldown")
    P.Import("Old", old, true)
    Equal(tostring(ns.BarData("cd").showGCD) .. " " .. tostring(ns.BarData("util").showGCD), "false false", "imported: off")
    local bad = P.Read(H.String({ l = Lists(), g = { s = {}, b = { cd = { showGCD = "yes" }, util = { showGCD = 1 } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.bars.cd.showGCD) .. " " .. tostring(bad.setup.bars.util.showGCD),
        "|2 nil nil", "anything but true or false: left out, and counted")
    Equal(#printed, 0, "no errors")
end

-- Glow for more procs in strings ------------------------------------------------------------------------
-- (Carried since 15 Nov 2026, Squirt's yes: a shared setup looks and works
-- as its screenshots.) Each cooldown bar's tick goes with the look and
-- layout like its other settings, only when ticked (off is the default),
-- and only a cooldown bar's: on the Buffs or Debuffs bar it's left out and
-- counted. A string made before it (by 1.10.13 or before, or with no
-- version) says nothing of it: imported with its look, your own tick stays,
-- as it did before, and so do Early resets and the tick count's look on
-- Cooldowns and Utility (carried since then too). One made since that
-- leaves it out has it off, as every bar setting a string leaves out.
-- Without its look, your own tick stays. Anything but true or false is
-- left out.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "util")
    B:SetOption("cd", "glowProcs", true)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(table.concat({ H.Sane(ns, shared) .. "|" .. shared.skipped, tostring(shared.setup.bars.cd.glowProcs),
        tostring(shared.setup.bars.util.glowProcs) }, " "), "|0 true nil", "Cooldowns' tick goes in the string; Utility's, off, is left out")
    -- Made by 1.10.12: nothing about it. Imported with its look: your own
    -- tick stays, as it did before (Early resets and the Cooldowns and
    -- Utility bars' tick count look too); the rest of its look comes.
    local function Lists() return { cd = { "Moonfire" }, util = { "Wrath" }, buff = { "Thorns" }, debuff = { "Moonfire" } } end
    local function Made(version, bars, look)
        return P.Read(H.String({ a = version, l = Lists(), g = { s = look or {}, b = bars or { cd = { whenReady = "dim" } }, l = {}, k = {} } }))
    end
    local old = Made("1.10.12")
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. tostring(old.setup.bars.cd.glowProcs), "|0 nil",
        "a string from before it reads as it did, with no Glow for more procs")
    ns.Set("pulseResets", true)
    B:SetOption("cd", "tickAt", "BOTTOM")
    B:SetOption("util", "tickColour", "gold")
    B:SetOption("debuff", "tickAt", "TOP")
    P.Import("Old", old, true)
    local function Now()
        return table.concat({ tostring(ns.BarData("cd").glowProcs), ns.BarData("cd").whenReady, tostring(ns.Get("pulseResets")),
            ns.BarData("cd").tickAt, ns.BarData("util").tickColour, ns.BarData("debuff").tickAt }, " ")
    end
    Equal(Now(), "true dim true BOTTOM gold TOPLEFT", "imported with its look: Glow for more procs, Early resets and the Cooldowns and"
        .. " Utility bars' tick count look stay yours, as before; its own bar settings come, the Debuffs bar's tick count look at its default")
    -- Made by 1.10.13 (the last before them), or with no version: the same.
    -- Edited to carry one after all, that one comes.
    local same = {}
    for _, version in ipairs({ "1.10.13", "v1.10.13", "1.9.9", "zzz" }) do
        P.Import("Old " .. version, Made(version), true)
        same[#same + 1] = Now()
    end
    P.Import("No version", P.Read(H.String({ l = Lists(), g = { s = {}, b = { cd = { whenReady = "dim" } }, l = {}, k = {} } })), true)
    same[#same + 1] = Now()
    P.Import("Edited", Made("1.10.12", { cd = { glowProcs = false, tickAt = "TOP" } }, { pulseResets = false }), true)
    same[#same + 1] = Now()
    Equal(table.concat(same, ", "), "true dim true BOTTOM gold TOPLEFT, true dim true BOTTOM gold TOPLEFT, true dim true BOTTOM gold TOPLEFT,"
        .. " true dim true BOTTOM gold TOPLEFT, true dim true BOTTOM gold TOPLEFT, false show false TOP gold TOPLEFT",
        "made by 1.10.13 or before, or with no version that reads: yours stay; one it carries comes")
    -- Made since (the next update, or straight from the source): one it
    -- leaves out is off, as every bar setting a string leaves out.
    local since = {}
    for _, version in ipairs({ "1.10.14", "1.11.0", "dev" }) do
        ns.Set("pulseResets", false) -- (its default is on since 29 Nov 2026)
        B:SetOption("cd", "glowProcs", true)
        B:SetOption("cd", "tickAt", "BOTTOM")
        P.Import("New " .. version, Made(version), true)
        since[#since + 1] = Now()
    end
    Equal(table.concat(since, ", "), "false dim true TOPLEFT white TOPLEFT, false dim true TOPLEFT white TOPLEFT,"
        .. " false dim true TOPLEFT white TOPLEFT", "made since: each left out at its default, as every setting a string leaves out")
    -- On the Buffs or Debuffs bar (which have none), or anything but true or false: left out and counted.
    local bad = P.Read(H.String({ a = "dev", l = Lists(), g = { s = {}, b = { cd = { glowProcs = "yes" }, util = { glowProcs = 1 },
        buff = { glowProcs = true }, debuff = { glowProcs = false } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.bars.cd.glowProcs) .. " " .. tostring(bad.setup.bars.util.glowProcs)
        .. " " .. tostring(bad.setup.bars.buff.glowProcs) .. " " .. tostring(bad.setup.bars.debuff.glowProcs), "|4 nil nil nil nil",
        "anything but true or false, and the aura bars' (which have none): left out, and counted")
    P.Import("Bad", bad, true)
    Equal(tostring(ns.BarData("buff").glowProcs) .. " " .. tostring(ns.BarData("cd").glowProcs), "false false", "imported: none ticked")
    Equal(#printed, 0, "no errors")
    -- Another account: with its look, ticked there; without it, your own stays.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns2.Bars:SetOption("util", "glowProcs", true)
    local ok = ns2.ProfileShare.Import("Glowing", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ok) .. " " .. tostring(ns2.BarData("cd").glowProcs) .. " " .. tostring(ns2.BarData("util").glowProcs) .. " "
        .. tostring(ns2.ProfileShare.Export() == text), "true true false true",
        "imported with its look: ticked on Cooldowns, off on Utility (as the string has it), the same string back")
    character = { guid = "Player-1-0088", name = "Tam", realm = "Zephras" }
    local ns3 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns3.Bars:SetOption("util", "glowProcs", true)
    ns3.ProfileShare.Import("No look", ns3.ProfileShare.Read(text), false)
    Equal(tostring(ns3.BarData("cd").glowProcs) .. " " .. tostring(ns3.BarData("util").glowProcs) .. " " .. #printed, "false true 0",
        "imported without its look: your own ticks stay")
end)()

-- Icon height in a string ------------------------------------------------------------------------------
-- (A player's idea: icons wider or taller than square.) A bar's Icon height
-- goes in a string where it isn't 100%, is read back the same and comes
-- with the look. A string from 1.10.14 or before (or with no version) says
-- nothing of it, so each bar's stays as it is; one made since that leaves
-- it out has it at 100%, as every setting a string leaves out. Outside 50
-- to 150, or not a number: left out and counted.
;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "util")
    local plain = P.Export()
    B:SetOption("util", "heightPct", 130)
    local text = P.Export()
    local shared = P.Read(text)
    B:SetOption("util", "heightPct", 100)
    local back = P.Export()
    B:SetOption("util", "heightPct", 130)
    Equal(table.concat({ H.Sane(ns, shared) .. "|" .. shared.skipped, tostring(shared.setup.bars.util.heightPct),
        tostring(shared.setup.bars.cd.heightPct), tostring(P.Read(plain).setup.bars.util.heightPct), tostring(back == plain),
        tostring(text ~= plain) }, " "), "|0 130 nil nil true true",
        "Utility's 130% goes in the string; Cooldowns' 100% is left out, and at 100% the string is exactly as before")
    -- Older strings: nothing about it, so each bar's stays; one made since
    -- that leaves it out: 100%; one edited to carry it: that.
    local function Lists() return { cd = { "Moonfire" }, util = { "Wrath" }, buff = { "Thorns" }, debuff = { "Moonfire" } } end
    local function Made(version, bars)
        return P.Read(H.String({ a = version, l = Lists(), g = { s = {}, b = bars or { cd = { whenReady = "dim" } }, l = {}, k = {} } }))
    end
    local function Took(name, shared)
        B:SetOption("util", "heightPct", 130)
        P.Import(name, shared, true)
        return ns.BarData("util").heightPct .. " " .. ns.BarData("cd").whenReady
    end
    local old = {}
    for _, version in ipairs({ "1.10.14", "1.10.13", "1.9.9" }) do old[#old + 1] = Took("Old " .. version, Made(version)) end
    old[#old + 1] = Took("No version", P.Read(H.String({ l = Lists(), g = { s = {}, b = { cd = { whenReady = "dim" } }, l = {}, k = {} } })))
    old[#old + 1] = Took("Edited", Made("1.10.14", { util = { heightPct = 80 } }))
    Equal(table.concat(old, ", "), "130 dim, 130 dim, 130 dim, 130 dim, 80 show",
        "a string from 1.10.14 or before, or with no version, says nothing of it: Utility's 130% stays; one edited to carry it: that")
    local since = {}
    for _, version in ipairs({ "1.10.15", "1.11.0", "dev" }) do since[#since + 1] = Took("New " .. version, Made(version)) end
    Equal(table.concat(since, ", "), "100 dim, 100 dim, 100 dim", "made since: left out, so 100%")
    -- Odd values: left out and counted.
    local bad = P.Read(H.String({ a = "dev", l = Lists(), g = { s = {}, b = { cd = { heightPct = 49 }, util = { heightPct = 151 },
        buff = { heightPct = "120" }, debuff = { heightPct = 90 } }, l = {}, k = {} } }))
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.bars.cd.heightPct) .. " " .. tostring(bad.setup.bars.util.heightPct)
        .. " " .. tostring(bad.setup.bars.buff.heightPct) .. " " .. tostring(bad.setup.bars.debuff.heightPct), "|3 nil nil nil 90",
        "under 50, over 150 or not a number: left out, and counted; 90 kept")
    -- Another account, with its look: Utility at 130%, the same string back.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns2.Bars:SetOption("cd", "heightPct", 70)
    local ok = ns2.ProfileShare.Import("Tall", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ok) .. " " .. ns2.BarData("util").heightPct .. " " .. ns2.BarData("cd").heightPct .. " "
        .. tostring(ns2.ProfileShare.Export() == text) .. " " .. #printed, "true 130 100 true 0",
        "imported with its look: Utility at 130%, Cooldowns at 100% as the string has it, the same string back")
end)()

-- Play a sound and Sound on procs in profiles and strings ----------------------------------------------
-- (A player's idea, 17 Nov 2026.) Each aura bar's entries that play a sound go
-- with the profile under y (bar -> name -> sound key), those on that bar's
-- lists (a form's too), never a weapon enchant: read back the same, counted
-- among the icon options, imported into the new profile with or without the
-- look, and shared back as the very same string; none ticked, the string is
-- exactly as before. A string from before has none. In an edited one, None,
-- a sound this version doesn't have, a name not on the list, a weapon
-- enchant, a bar with none or anything not a table is left out and counted.
-- Sound on procs goes with the look: a string from 1.10.15 or before says
-- nothing of it, so with its look yours stays; one made since that leaves it
-- out has it off, as every setting a string leaves out.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    B:AddBar("debuff")
    B:SetAura("debuff2", "Wrath", true)
    local plain = P.Export()
    B:SetAuraSound("buff", "Thorns", "warhorn")
    B:SetAuraSound("debuff", "Moonfire", "chime")
    B:SetAuraSound("debuff2", "Wrath", "bell")
    local text = P.Export()
    local shared = P.Read(text)
    local SOUNDS = '{["buff"]={["Thorns"]="warhorn"},["debuff"]={["Moonfire"]="chime"},["debuff2"]={["Wrath"]="bell"}}'
    B:SetAuraSound("buff", "Thorns", nil)
    B:SetAuraSound("debuff", "Moonfire", nil)
    B:SetAuraSound("debuff2", "Wrath", nil)
    local back = P.Export()
    Equal(table.concat({ H.Sane(ns, shared) .. "|" .. shared.skipped, H.Text(shared.sounds), tostring(text ~= plain), tostring(back == plain),
        tostring(P.Read(plain).sounds and next(P.Read(plain).sounds)) }, " ") .. " | " .. P.Describe(shared), "|0 " .. SOUNDS
        .. " true true nil | Holds 3 bar entries, with an extra bar, 3 icon options and its look and layout.",
        "Share: each entry's sound goes with the profile, Debuffs 2's too, said among the icon options; none ticked, the string as before")
    -- Imported without its look, then with it: the new profile has them, the same string back.
    local ok = P.Import("Theirs", shared, false)
    local without = tostring(ok) .. " " .. ns.ProfileName() .. " " .. H.Text(db.profiles.Theirs.auraSound) .. " "
        .. tostring(B:AuraSound("buff", "Thorns")) .. " " .. tostring(P.Export() == text)
    P.Import("Theirs too", shared, true)
    Equal(without .. " | " .. H.Text(db.profiles["Theirs too"].auraSound) .. " " .. tostring(B:AuraSound("debuff2", "Wrath")),
        "true Theirs " .. SOUNDS .. " warhorn true | " .. SOUNDS .. " bell", "imported with or without its look: the new profile has"
        .. " them, and shares the very same string back")
    -- A string from before them: none, nothing left out.
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = { "Thorns", "hand:main" }, debuff = { "Moonfire", "Rip" } } end
    local old = P.Read(H.String({ a = "1.10.15", l = Lists() }))
    P.Import("Old string", old, false)
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. H.Text(old.sounds) .. " " .. tostring(db.profiles["Old string"].auraSound) .. " "
        .. tostring(B:AuraSound("buff", "Thorns")), "|0 {} nil nil", "a string from before them: none, nothing left out")
    -- Edited: only a sound this version has, on a name on that bar's list, never a weapon enchant.
    local odd = P.Read(H.String({ l = Lists(), y = { buff = { Thorns = "none", ["hand:main"] = "chime" },
        debuff = { Moonfire = "kazoo", Gone = "bell", Rip = "gold", [7] = "bell" }, cd = { Moonfire = "chime" }, debuff2 = { Wrath = "bell" },
        buff2 = "x" } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. H.Text(odd.sounds), '|8 {["debuff"]={["Rip"]="gold"}}',
        "None, a sound it doesn't have, a hand, a name not on the list, not a name, a Cooldowns bar, a bar it hasn't and not a table:"
        .. " left out and counted")
    local wrong = P.Read(H.String({ l = Lists(), y = "Thorns" }))
    Equal(H.Sane(ns, wrong) .. "|" .. wrong.skipped .. " " .. H.Text(wrong.sounds), "|1 {}", "not a table: left out, and counted")

    -- Sound on procs: in the look while ticked; from a string from 1.10.15
    -- or before (or with no version) yours stays; from one made since that
    -- leaves it out, off; carried, as the string has it.
    ns.Set("pulseProcSound", true)
    local look = P.Read(P.Export()).setup.look
    local function Made(version, settings)
        return P.Read(H.String({ a = version, l = Lists(), g = { s = settings or {}, b = { cd = { whenReady = "dim" } }, l = {}, k = {} } }))
    end
    local function Took(name, shared, before)
        ns.Set("pulseProcSound", before ~= false)
        P.Import(name, shared, true)
        return tostring(ns.Get("pulseProcSound"))
    end
    local results = {}
    for _, version in ipairs({ "1.10.15", "1.10.14", "1.10.13", "1.9.9" }) do results[#results + 1] = Took("Old " .. version, Made(version)) end
    results[#results + 1] = Took("No version", P.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {} } })))
    for _, version in ipairs({ "1.10.16", "1.11.0", "dev" }) do results[#results + 1] = Took("New " .. version, Made(version)) end
    results[#results + 1] = Took("Carried", Made("dev", { pulseProcSound = true }), false)
    results[#results + 1] = Took("Carried old", Made("1.10.15", { pulseProcSound = false }))
    Equal(tostring(look.pulseProcSound) .. " | " .. table.concat(results, " "), "true | true true true true true false false false true false",
        "in the look while ticked; from 1.10.15 or before yours stays, from since it's off unless carried; carried, as the string has it")
    -- The look settings strings from 1.10.13 and 1.10.14 left yours, still do.
    ns.Set("pulseResets", false) -- (away from its default, on since 29 Nov 2026)
    B:SetOption("util", "heightPct", 130)
    P.Import("Still old", Made("1.10.13"), true)
    local still = tostring(ns.Get("pulseResets")) .. " " .. ns.BarData("util").heightPct
    B:SetOption("util", "heightPct", 130)
    P.Import("Still 1.10.15", Made("1.10.15"), true)
    Equal(still .. " | " .. tostring(ns.Get("pulseResets")) .. " " .. ns.BarData("util").heightPct .. " " .. #printed, "false 130 | true 100 0",
        "a 1.10.13 string keeps Early resets and Icon height as before; a 1.10.15 one keeps only Sound on procs")
end)()

-- Sound when the buff ends in profiles and strings -----------------------------------------------------
-- (A player's idea, 6 Dec 2026: for a Paladin's seal.) Each aura bar's
-- entries that play a sound as their aura goes travel under Y (bar -> name ->
-- sound key), beside Play a sound's y and apart from it: read back the same,
-- counted among the icon options, imported with or without the look, the
-- same string back, and none ticked, the string as before. A copy of the
-- profile keeps them. An edited one is checked as y is. A version from
-- before it doesn't know Y: left out and said (as every unknown key is).

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    local plain = P.Export()
    B:SetEndSound("buff", "Thorns", "bell")
    B:SetEndSound("debuff", "Moonfire", "anvil")
    B:SetAuraSound("buff", "Thorns", "chime")
    local text = P.Export()
    local shared = P.Read(text)
    local ENDS = '{["buff"]={["Thorns"]="bell"},["debuff"]={["Moonfire"]="anvil"}}'
    local raw = H.Text(ns.ProfileLists().endSound)
    ns.CopyProfile("Copied")
    local copied = H.Text(db.profiles.Copied.endSound)
    Equal(table.concat({ H.Sane(ns, shared) .. "|" .. shared.skipped, H.Text(shared.endSounds), H.Text(shared.sounds), raw, copied,
        tostring(text ~= plain) }, " ") .. " | " .. P.Describe(shared), "|0 " .. ENDS .. ' {["buff"]={["Thorns"]="chime"}} ' .. ENDS
        .. " " .. ENDS .. " true | Holds 2 bar entries, with 3 icon options and its look and layout.",
        "each entry's end sound goes with the profile apart from Play a sound's, counted among the icon options; a copy keeps them")
    B:SetEndSound("buff", "Thorns", nil)
    B:SetEndSound("debuff", "Moonfire", nil)
    B:SetAuraSound("buff", "Thorns", nil)
    local back = P.Export()
    local ok = P.Import("Theirs", shared, false)
    local without = tostring(ok) .. " " .. H.Text(db.profiles.Theirs.endSound) .. " " .. tostring(B:EndSound("debuff", "Moonfire")) .. " "
        .. tostring(P.Export() == text)
    P.Import("Theirs too", shared, true)
    Equal(tostring(back == plain) .. " | " .. without .. " | " .. H.Text(db.profiles["Theirs too"].endSound),
        "true | true " .. ENDS .. " anvil true | " .. ENDS, "none ticked: the string as before; imported with or without its look: the"
        .. " new profile has them, and shares the very same string back")
    -- Edited: checked as Play a sound's are; not a table, counted.
    local function Lists() return { cd = {}, util = {}, buff = { "Thorns", "hand:main" }, debuff = { "Moonfire" } } end
    local odd = P.Read(H.String({ l = Lists(), Y = { buff = { Thorns = "none", ["hand:main"] = "chime" }, debuff = { Moonfire = "gold",
        Gone = "bell" }, cd = { Moonfire = "chime" } } }))
    local wrong = P.Read(H.String({ l = Lists(), Y = "Thorns" }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. H.Text(odd.endSounds) .. " | " .. wrong.skipped .. " " .. H.Text(wrong.endSounds),
        '|4 {["debuff"]={["Moonfire"]="gold"}} | 1 {}', "None, a hand, a name not on the list and a Cooldowns bar left out and"
        .. " counted; not a table, counted")
    Equal(#printed, 0, "no errors")
end)()

-- The display's own width and the combo points' height and spot in a string ---------------------------
-- (Players' ideas.) Each goes in the look only when it isn't its default,
-- so a string from anyone who never touched them is exactly as before, and
-- comes back the same on import. A string from 1.10.16 or before (or with no
-- version) says nothing of them, so with its look yours stay; one made since
-- that leaves them out has them at their defaults. Odd values are left out
-- and counted.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    local KEYS = { "prdOwnWidth", "prdWidth", "prdComboHeight", "prdComboAt" }
    local function Now()
        local list = {}
        for _, key in ipairs(KEYS) do list[#list + 1] = tostring(ns.Get(key)) end
        return table.concat(list, " ")
    end
    local plain = P.Export()
    local look = P.Read(plain).setup.look
    local none = tostring(look.prdOwnWidth) .. " " .. tostring(look.prdWidth) .. " " .. tostring(look.prdComboHeight) .. " " .. tostring(look.prdComboAt)
    ns.Set("prdOwnWidth", true)
    ns.Set("prdWidth", 260)
    ns.Set("prdComboHeight", 14)
    ns.Set("prdComboAt", "above")
    local text = P.Export()
    local shared = P.Read(text)
    local carried = {}
    for _, key in ipairs(KEYS) do carried[#carried + 1] = tostring(shared.setup.look[key]) end
    Equal(none .. " | " .. H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. table.concat(carried, " ") .. " " .. tostring(text ~= plain),
        "nil nil nil nil | |0 true 260 14 above true", "left out at their defaults; carried once set")
    -- Imported with its look on another account: the same, and the same string back.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local ok = ns2.ProfileShare.Import("Wide", ns2.ProfileShare.Read(text), true)
    local got = {}
    for _, key in ipairs(KEYS) do got[#got + 1] = tostring(ns2.Get(key)) end
    Equal(tostring(ok) .. " " .. table.concat(got, " ") .. " " .. tostring(ns2.ProfileShare.Export() == text), "true true 260 14 above true",
        "imported with its look: each as the string has it, and the same string back")
    -- Older strings keep yours; one made since that leaves them out: defaults.
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } end
    local function Made(version, settings)
        return P.Read(H.String({ a = version, l = Lists(), g = { s = settings or {}, b = {}, l = {}, k = {} } }))
    end
    local function Took(name, from)
        ns.Set("prdOwnWidth", true)
        ns.Set("prdWidth", 260)
        ns.Set("prdComboHeight", 14)
        ns.Set("prdComboAt", "above")
        P.Import(name, from, true)
        return Now()
    end
    local results = {}
    for _, version in ipairs({ "1.10.16", "1.10.15", "1.9.9" }) do results[#results + 1] = Took("Old " .. version, Made(version)) end
    results[#results + 1] = Took("No version", P.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {} } })))
    for _, version in ipairs({ "1.10.17", "1.11.0", "dev" }) do results[#results + 1] = Took("New " .. version, Made(version)) end
    results[#results + 1] = Took("Carried old", Made("1.10.16", { prdWidth = 180, prdComboAt = "below" }))
    Equal(table.concat(results, ", "), "true 260 14 above, true 260 14 above, true 260 14 above, true 260 14 above, false 200 0 below,"
        .. " false 200 0 below, false 200 0 below, true 180 14 below",
        "from 1.10.16 or before yours stay; made since, left out: the defaults; carried: as the string has it")
    -- Odd values: left out and counted.
    local bad = Made("dev", { prdOwnWidth = "yes", prdWidth = 401, prdComboHeight = 31, prdComboAt = "middle" })
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.look.prdWidth) .. " " .. tostring(bad.setup.look.prdComboAt),
        "|4 nil nil", "not a tick, past 400, past 30, not a spot: left out and counted")
    Equal(#printed, 0, "no errors")
end)()

-- The vertical power bar and combo points in strings ----------------------------------------------------
-- (A player's idea.) The vertical power bar's tick is a part (v): in the
-- string while on, switched on for you with its look (and named in the
-- question), never switched off. Its side and width, and the combo points'
-- Vertical and side, go in the look only when they aren't their default,
-- and come back the same. A string from 1.10.23 or before (or with no
-- version) says nothing of them, so with its look yours stay; one made
-- since that leaves them out has them at their defaults. Odd values: left
-- out and counted.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    local KEYS = { "prdComboColumn", "prdComboSide", "prdVertSide", "prdVertWidth" }
    local function Now(on)
        local list = { tostring(on.Get("prdVertical")) }
        for _, key in ipairs(KEYS) do list[#list + 1] = tostring(on.Get(key)) end
        return table.concat(list, " ")
    end
    local function Moved(on)
        on.Set("prdComboColumn", true)
        on.Set("prdComboSide", "left")
        on.Set("prdVertSide", "right")
        on.Set("prdVertWidth", 16)
    end
    local plain = P.Read(P.Export())
    local none = { tostring(plain.setup.parts.prdVertical) }
    for _, key in ipairs(KEYS) do none[#none + 1] = tostring(plain.setup.look[key]) end
    Moved(ns)
    ns.Set("prdVertical", true)
    local text = P.Export()
    local shared = P.Read(text)
    local carried = { tostring(shared.setup.parts.prdVertical) }
    for _, key in ipairs(KEYS) do carried[#carried + 1] = tostring(shared.setup.look[key]) end
    Equal(table.concat(none, " ") .. " | " .. H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. table.concat(carried, " "),
        "nil nil nil nil nil | |0 true true left right 16", "left out at their defaults; carried once set, the power bar's tick as a part")
    -- Another account: with its look, the power bar comes on and each is as the string has it, the same string back.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local question = ns2.ProfileShare.LookQuestion(ns2.ProfileShare.Read(text))
    local ok = ns2.ProfileShare.Import("Upright", ns2.ProfileShare.Read(text), true)
    Equal(tostring(question:find("Vertical power bar", 1, true) ~= nil) .. " " .. tostring(ok) .. " " .. Now(ns2) .. " "
        .. tostring(ns2.ProfileShare.Export() == text), "true true true true left right 16 true",
        "named in the question; imported with its look: the power bar on, each as the string has it, and the same string back")
    -- A string without it never switches yours off.
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } end
    local function Made(version, settings)
        return P.Read(H.String({ a = version, l = Lists(), g = { s = settings or {}, b = {}, l = {}, k = {} } }))
    end
    local function Took(name, from)
        Moved(ns)
        P.Import(name, from, true)
        return Now(ns)
    end
    local results = {}
    for _, version in ipairs({ "1.10.23", "1.10.21", "1.10.16" }) do results[#results + 1] = Took("Old " .. version, Made(version)) end
    results[#results + 1] = Took("No version", P.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {} } })))
    for _, version in ipairs({ "1.10.24", "1.11.0", "dev" }) do results[#results + 1] = Took("New " .. version, Made(version)) end
    results[#results + 1] = Took("Carried old", Made("1.10.23", { prdVertWidth = 20, prdComboSide = "right" }))
    Equal(table.concat(results, ", "), "true true left right 16, true true left right 16, true true left right 16, true true left right 16,"
        .. " true false right left 10, true false right left 10, true false right left 10, true true right right 20",
        "the power bar stays on; from 1.10.23 or before yours stay; made since, left out: the defaults; carried: as the string has it")
    -- Odd values: left out and counted.
    local bad = Made("dev", { prdComboColumn = "yes", prdComboSide = "middle", prdVertSide = 3, prdVertWidth = 41 })
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.look.prdVertWidth) .. " " .. tostring(bad.setup.look.prdComboSide),
        "|4 nil nil", "not a tick, not a side, past 40: left out and counted")
    Equal(#printed, 0, "no errors")
end)()

-- Show only when I can't afford it in a string -----------------------------------------------------------
-- (A player's idea.) A cooldown bar's tick goes in the string while on, is
-- left out while off, and comes with the look. A string from 1.10.16 or
-- before (or with no version) says nothing of it, so with its look yours
-- stays; one made since that leaves it out has it off. Anything but true or
-- false, and the Buffs and Debuffs bars' (which have none): left out and
-- counted.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "util")
    local plain = P.Read(P.Export())
    B:SetOption("cd", "onlyShort", true)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(table.concat({ tostring(plain.setup.bars.cd.onlyShort), H.Sane(ns, shared) .. "|" .. shared.skipped,
        tostring(shared.setup.bars.cd.onlyShort), tostring(shared.setup.bars.util.onlyShort) }, " "), "nil |0 true nil",
        "left out while off; Cooldowns' tick goes in the string, Utility's, off, is left out")
    -- Imported with its look on another account: ticked as the string has it, the same string back.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns2.Bars:SetOption("util", "onlyShort", true)
    local ok = ns2.ProfileShare.Import("Short", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ok) .. " " .. tostring(ns2.BarData("cd").onlyShort) .. " " .. tostring(ns2.BarData("util").onlyShort) .. " "
        .. tostring(ns2.ProfileShare.Export() == text), "true true false true",
        "imported with its look: ticked on Cooldowns, off on Utility, the same string back")
    -- Older strings keep yours; one made since that leaves it out: off.
    local function Lists() return { cd = { "Moonfire" }, util = { "Wrath" }, buff = {}, debuff = {} } end
    local function Made(version, bars)
        return P.Read(H.String({ a = version, l = Lists(), g = { s = {}, b = bars or { cd = { whenReady = "dim" } }, l = {}, k = {} } }))
    end
    local function Took(name, from)
        B:SetOption("cd", "onlyShort", true)
        P.Import(name, from, true)
        return tostring(ns.BarData("cd").onlyShort)
    end
    local results = {}
    for _, version in ipairs({ "1.10.16", "1.10.13", "1.9.9" }) do results[#results + 1] = Took("Old " .. version, Made(version)) end
    results[#results + 1] = Took("No version", P.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {} } })))
    for _, version in ipairs({ "1.10.17", "1.11.0", "dev" }) do results[#results + 1] = Took("New " .. version, Made(version)) end
    results[#results + 1] = Took("Carried old", Made("1.10.16", { cd = { onlyShort = false } }))
    Equal(table.concat(results, " "), "true true true true false false false false",
        "from 1.10.16 or before yours stays; made since, left out: off; carried: as the string has it")
    -- Anything but true or false, and the aura bars': left out and counted.
    local bad = Made("dev", { cd = { onlyShort = "true" }, util = { onlyShort = 1 }, buff = { onlyShort = true },
        debuff = { onlyShort = false } })
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.bars.cd.onlyShort) .. " "
        .. tostring(bad.setup.bars.util.onlyShort) .. " " .. tostring(bad.setup.bars.buff.onlyShort) .. " "
        .. tostring(bad.setup.bars.debuff.onlyShort), "|4 nil nil nil nil",
        "not true or false, and the aura bars' (which have none): left out, and counted")
    local checks = {}
    for _, value in ipairs({ true, false, "true", 1 }) do checks[#checks + 1] = tostring(P.BAR_CHECKS.onlyShort(value)) end
    Equal(table.concat(checks, " "), "true true false false", "Show only when I can't afford it is true or false")
    Equal(#printed, 0, "no errors")
end)()

-- Big stacks in the middle in a string ---------------------------------------------------------------------
-- (A player's idea.) It goes in the look only while ticked, so a string from
-- anyone who never ticked it is exactly as before. A string from 1.10.17 or
-- before (or with no version) says nothing of it, so with its look yours
-- stays; one made since that leaves it out has it off. Anything but true or
-- false: left out and counted. Defaults in Icon details unticks it.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    local plain = P.Export()
    local none = tostring(P.Read(plain).setup.look.bigStacks)
    ns.Set("bigStacks", true)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(none .. " | " .. H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. tostring(shared.setup.look.bigStacks) .. " "
        .. tostring(text ~= plain), "nil | |0 true true", "left out while off; carried once ticked")
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local ok = ns2.ProfileShare.Import("Stacks", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ok) .. " " .. tostring(ns2.Get("bigStacks")) .. " " .. tostring(ns2.ProfileShare.Export() == text), "true true true",
        "imported with its look: ticked, and the same string back")
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } end
    local function Made(version, settings)
        return P.Read(H.String({ a = version, l = Lists(), g = { s = settings or {}, b = {}, l = {}, k = {} } }))
    end
    local function Took(name, from)
        ns.Set("bigStacks", true)
        P.Import(name, from, true)
        return tostring(ns.Get("bigStacks"))
    end
    local results = {}
    for _, version in ipairs({ "1.10.17", "1.10.16", "1.9.9" }) do results[#results + 1] = Took("Old " .. version, Made(version)) end
    results[#results + 1] = Took("No version", P.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {} } })))
    for _, version in ipairs({ "1.10.18", "1.11.0", "dev" }) do results[#results + 1] = Took("New " .. version, Made(version)) end
    results[#results + 1] = Took("Carried old", Made("1.10.17", { bigStacks = false }))
    Equal(table.concat(results, " "), "true true true true false false false false",
        "from 1.10.17 or before yours stays; made since, left out: off; carried: as the string has it")
    local bad = Made("dev", { bigStacks = "yes" })
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. tostring(bad.setup.look.bigStacks), "|1 nil", "not a tick: left out and counted")
    ns.Set("bigStacks", true)
    for _, key in ipairs(ns.ICON_DETAILS) do ns.Set(key, ns.DEFAULTS[key]) end
    Equal(tostring(ns.Get("bigStacks")), "false", "Icon details' Defaults unticks it")
    Equal(#printed, 0, "no errors")
end)()

-- Colour by time left, spell by spell, in profiles and strings ------------------------------------------
-- (A player's idea; Squirt, 23 Nov 2026: set in each spell's own box.) Kept
-- by bar and entry like Warn at: at load only an aura bar's entries on its
-- lists, each with two whole seconds (the first over the second) and three
-- of its colours (or Custom's "#rrggbb"), each in a table of its own; a
-- copy of the profile shares no table; taken off its bar, forgotten in that
-- profile only. Carried under a letter of its own (T, beside Warn at's t):
-- out and back the same, said in what a string holds, imported into the new
-- profile with or without its look. A string from before it (1.10.19)
-- reads and imports as it did, with none; odd ones are left out and counted.
-- None of it is the look's (nothing in Icon details any more).

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local saved = { notesSeen = "dev", helpSeen = true, useBars = true, chars = { ["Player-1-0001"] = "Mine" }, profiles = {
        Mine = { cd = { "Moonfire" }, util = {}, buff = { "Thorns", "Clearcasting" }, debuff = { "Moonfire", "Insect Swarm" },
            timeColours = { buff = { Thorns = { 20, 8, "white", "#ff8800", "purple" }, Gone = { 10, 5, "green", "yellow", "red" } },
                debuff = { Moonfire = { 10, 5, "green", "yellow", "red" }, ["Insect Swarm"] = { 5, 5, "green", "yellow", "red" } },
                cd = { Moonfire = { 10, 5, "green", "yellow", "red" } } } },
        Odd = { cd = {}, util = {}, buff = { "Thorns" }, debuff = {}, timeColours = { buff = { Thorns = { 10, 5, "gold", "yellow", "red" } },
            debuff = "x" } },
        Old = { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } } }
    local ns = Start(saved)
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    -- As text, each one's five in a row ({10,5,"green","yellow","red"}).
    local function Text(value) return (H.Text(value):gsub("%[%d+%]=", "")) end
    local MINE = '{["buff"]={["Thorns"]={20,8,"white","#ff8800","purple"}},["debuff"]={["Moonfire"]={10,5,"green","yellow","red"}}}'
    Equal(ns.ProfileName() .. " " .. Text(db.profiles.Mine.timeColours) .. " " .. tostring(db.profiles.Old.timeColours) .. " "
        .. tostring(db.profiles.Odd.timeColours), "Mine " .. MINE .. " nil nil", "loaded: only an aura bar's entries on its list, each"
        .. " with times and colours it can use; a profile from before it, or with none left, keeps no table")
    Equal(Text(B:TimeColours("buff", "Thorns")) .. " " .. tostring(B:TimeColours("cd", "Moonfire")) .. " "
        .. tostring(B:TimeColours("buff", "Clearcasting")), '{20,8,"white","#ff8800","purple"} nil nil', "read by bar and entry;"
        .. " none on the Cooldowns bar")

    -- Copy: the new profile has them, sharing no table with yours.
    ns.CopyProfile("Copy")
    local copy, mine = db.profiles.Copy.timeColours, db.profiles.Mine.timeColours
    Equal(ns.ProfileName() .. " " .. Text(copy) .. " " .. tostring(copy ~= mine and copy.buff ~= mine.buff and copy.buff.Thorns ~= mine.buff.Thorns),
        "Copy " .. MINE .. " true", "Copy carries each one, sharing no table")
    B:SetTimeColours("buff", "Thorns", { 30, 8, "white", "#ff8800", "purple" })
    Equal(copy.buff.Thorns[1] .. " " .. mine.buff.Thorns[1], "30 20", "a change on the copy leaves the profile it came from as it was")
    -- Taken off its bar: forgotten there (and put back, none), in that profile only.
    B:SetAura("debuff", "Moonfire", false)
    B:SetAura("debuff", "Moonfire", true)
    Equal(tostring(copy.debuff) .. " " .. Text(mine.debuff.Moonfire) .. " " .. tostring(B:TimeColours("debuff", "Moonfire")),
        'nil {10,5,"green","yellow","red"} nil', "off its bar: forgotten there, in that profile only")
    ns.UseProfile("Mine")

    -- Share: carried under T, read back the same, said in one line.
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. Text(shared.times) .. " | " .. P.Describe(shared),
        "|0 " .. MINE .. " | Holds 5 bar entries, with colours by time left for 2 auras and its look and layout.",
        "Share: each one goes with the profile, and the line says so")
    Equal(tostring(P.Export() == text) .. " " .. tostring(shared.setup.look.timeColours), "true nil",
        "the same string every time; nothing of it in the look")
    -- Its own letter, read from a string made by hand.
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = { "Thorns", "Clearcasting" }, debuff = { "Moonfire" } } end
    local made = P.Read(H.String({ l = Lists(), T = { debuff = { Moonfire = { 12, 3, "white", "orange", "#00ffff" } } } }))
    Equal(H.Sane(ns, made) .. "|" .. made.skipped .. " " .. Text(made.times), '|0 {["debuff"]={["Moonfire"]={12,3,"white","orange","#00ffff"}}}',
        "T is Colour by time left")
    -- Imported without its look, then with it: the new profile has them, yours as it was, the bar goes by them.
    local ok = P.Import("Theirs", shared, false)
    Equal(tostring(ok) .. " " .. ns.ProfileName() .. " " .. Text(db.profiles.Theirs.timeColours) .. " "
        .. Text(B:TimeColours("debuff", "Moonfire")) .. " " .. Text(db.profiles.Mine.timeColours), "true Theirs " .. MINE
        .. ' {10,5,"green","yellow","red"} ' .. MINE, "imported without its look: the new profile has them, yours as it was")
    Equal(tostring(db.profiles.Theirs.timeColours.debuff.Moonfire ~= shared.times.debuff.Moonfire) .. " " .. tostring(P.Export() == text),
        "true true", "in tables of its own, and the very same string back")
    P.Import("Theirs too", shared, true)
    Equal(Text(db.profiles["Theirs too"].timeColours), MINE, "with its look too")
    -- On another account.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns2.ProfileShare.Import("Kess", ns2.ProfileShare.Read(text), true)
    Equal(Text(ns2.Bars:TimeColours("buff", "Thorns")) .. " " .. tostring(ns2.ProfileShare.Export() == text),
        '{20,8,"white","#ff8800","purple"} true', "on another account: kept, and the same string back")
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    -- A string from before it: none, nothing left out, imported as it was.
    local old = P.Read(H.String({ a = "1.10.19", l = Lists(), t = { debuff = { Moonfire = 3 } } }))
    Equal(H.Sane(ns, old) .. "|" .. old.skipped .. " " .. H.Text(old.times) .. " " .. H.Text(old.warns), '|0 {} {["debuff"]={["Moonfire"]=3}}',
        "a string from 1.10.19 reads as it did: no Colour by time left, its Warn at as before")
    P.Import("Old string", old, false)
    Equal(tostring(db.profiles["Old string"].timeColours) .. " " .. tostring(B:TimeColours("debuff", "Moonfire")) .. " "
        .. tostring(B:WarnAt("debuff", "Moonfire")), "nil nil 3", "imported: none, its Warn at as before")
    -- Odd ones: each left out and counted, the rest kept.
    local lists = Lists()
    lists.debuff = { "Moonfire", "Insect Swarm", "Rip" }
    local odd = P.Read(H.String({ l = lists, T = {
        -- A name not on the list, the second time over the first: 2.
        buff = { Thorns = { 10, 5, "green", "yellow", "red" }, Gone = { 10, 5, "green", "yellow", "red" }, Clearcasting = { 5, 10, "green", "yellow", "red" } },
        -- Past 60, four of them, not one of its colours: 3.
        debuff = { Moonfire = { 61, 5, "green", "yellow", "red" }, ["Insect Swarm"] = { 10, 5, "green", "yellow" },
            Rip = { 10, 5, "gold", "yellow", "red" } },
        -- The Cooldowns bar (no countdown of an aura's), not a table: 2.
        cd = { Moonfire = { 10, 5, "green", "yellow", "red" } }, debuff2 = "x" } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. Text(odd.times), '|7 {["buff"]={["Thorns"]={10,5,"green","yellow","red"}}}',
        "odd ones left out and counted; only what can be kept")
    local junk = P.Read(H.String({ l = Lists(), T = "evil" }))
    Equal(junk.skipped .. " " .. H.Text(junk.times), "1 {}", "not a table: left out and counted")
    Equal(#printed, 0, "no errors")
end)()

-- The Totems bar's row in a string ---------------------------------------------------------------------------
-- (Squirt's yes, 19 Nov 2026.) A shaman's layout can hold the Totems bar's
-- row (Stack it with my bars): a string carries it as a row, never that bar's
-- own settings, and reads it back. Where there's no Totems bar (no shaman,
-- or here, no Totems.lua) it's kept but takes no room. Never beside the display.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P = ns.ProfileShare
    ns.Bars:Assign("Moonfire", "cd")
    ns.Layout:Apply("pyramid")
    table.insert(ns.LayoutData().below, 2, ns.TOTEM_ROW)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. table.concat(shared.setup.layout.below, ","), "|0 util,totems,buff,debuff",
        "the Totems bar's row goes in the string and reads back")
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local ok = ns2.ProfileShare.Import("Totems", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ok) .. " " .. table.concat(ns2.LayoutData().below, ",") .. " | " .. table.concat(ns2.Layout:Rows(), ",") .. " "
        .. tostring(ns2.ProfileShare.Export() == text), "true util,totems,buff,debuff | cd,util,buff,debuff true",
        "imported with no Totems bar: kept, no row, and the same string back")
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } end
    local odd = P.Read(H.String({ a = "dev", l = Lists(), g = { s = {}, b = {}, k = {},
        l = { above = { "totems", "cd" }, below = { "util" }, left = "totems" } } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. table.concat(odd.setup.layout.above, ",") .. " " .. tostring(odd.setup.layout.left),
        "|1 totems,cd nil", "beside the display: left out and counted")
    Equal(#printed, 0, "no errors")
end)()

-- The cast bar's row in a string ------------------------------------------------------------------------------
-- (A player's idea, 15 Dec 2026.) Moved away from the display on the Layout
-- page, the cast bar's row goes in the string as a row, its side in the look
-- (Above the resource display), and reads back and comes in with the layout.
-- Right against the display nothing is kept for it, so the string is the
-- same as before. Never beside the display.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, castBar = true })
    local P, L = ns.ProfileShare, ns.Layout
    ns.Bars:Assign("Moonfire", "cd")
    L:Apply("pyramid")
    local function Rows(layout) return table.concat(layout.above, ",") .. "|" .. table.concat(layout.below, ",") end
    local plain = P.Read(P.Export())
    Equal(Rows(plain.setup.layout) .. " " .. tostring(plain.setup.look.castAbove), "cd|util,buff,debuff nil",
        "right under the display: nothing for it in the string")
    -- Over the display, Cooldowns between them.
    L:MoveDisplay(1)
    L:Swap(ns.CAST_ROW, -1)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. Rows(shared.setup.layout) .. " " .. tostring(shared.setup.look.castAbove),
        "|0 cast,cd|util,buff,debuff true", "moved: its row goes in the string and reads back, its side in the look")
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true, castBar = true })
    local ok = ns2.ProfileShare.Import("Casting", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ok) .. " " .. Rows(ns2.LayoutData()) .. " " .. tostring(ns2.Get("castAbove")) .. " | " .. table.concat(ns2.Layout:Rows(), ",")
        .. " " .. tostring(ns2.ProfileShare.Export() == text), "true cast,cd|util,buff,debuff true | cast,cd,util,buff,debuff true",
        "imported with the layout: over Cooldowns, over the display, and the same string back")
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } end
    local odd = P.Read(H.String({ a = "dev", l = Lists(), g = { s = {}, b = {}, k = {},
        l = { above = { "cd" }, below = { "util", "cast" }, right = "cast" } } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " " .. Rows(odd.setup.layout) .. " " .. tostring(odd.setup.layout.right),
        "|1 cd|util,cast nil", "beside the display: left out and counted")
    Equal(#printed, 0, "no errors")
end)()

-- The Totems bar in a string ---------------------------------------------------------------------------------
-- (Squirt's yes, 19 Nov 2026: a shaman's string brings the Totems bar.) Its
-- tick is a part (x): on in the string, it comes on with the look, never
-- going off. Its settings go with the look, each only where it differs from
-- the default. A string from 1.10.17 or before (or with no version) says
-- nothing of them, so with its look yours stay; one made since that leaves
-- them out has them at their defaults. Odd values: left out and counted.
-- Without its look nothing of it changes. (No Totems.lua here:
-- Tools/TestTotems.lua checks the bar drawn after an import.)

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P = ns.ProfileShare
    ns.Bars:Assign("Moonfire", "cd")
    -- Each of its settings in a string's look, in order (nil: left out).
    local function Look(look)
        local out = {}
        for _, key in ipairs(ns.TOTEM_LOOK) do out[#out + 1] = tostring(look[key]) end
        return table.concat(out, " ")
    end
    -- And yours now: the tick, then the same.
    local function Now(n)
        local out = { tostring(n.Get("totemBar")) }
        for _, key in ipairs(n.TOTEM_LOOK) do out[#out + 1] = tostring(n.Get(key)) end
        return table.concat(out, " ")
    end
    local NONE = ("nil "):rep(12) .. "nil"
    local DEFAULTS = "false 36 100 4 4 centre down show true false false efwa -300 -175"
    local SET = { totemSize = 44, totemHeight = 80, totemSpacing = 6, totemPerRow = 2, totemGrow = "left", totemWrap = "up",
        totemOutOfCombat = "fade", totemTimer = false, totemNames = true, totemRange = true, totemOrder = "awfe", totemX = -320,
        totemY = -120 }
    local ALL = "44 80 6 2 left up fade false true true awfe -320 -120"
    local plain = P.Read(P.Export())
    Equal(table.concat(ns.TOTEM_LOOK, ",") .. " | " .. Now(ns) .. " | " .. Look(plain.setup.look) .. " " .. tostring(plain.setup.parts.totemBar),
        "totemSize,totemHeight,totemSpacing,totemPerRow,totemGrow,totemWrap,totemOutOfCombat,totemTimer,totemNames,totemRange,totemOrder,"
        .. "totemX,totemY | " .. DEFAULTS .. " | " .. NONE .. " nil", "off and at its defaults: none of it in the string")
    ns.Set("totemBar", true)
    for key, value in pairs(SET) do ns.Set(key, value) end
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " " .. Look(shared.setup.look) .. " | " .. tostring(shared.setup.parts.totemBar),
        "|0 " .. ALL .. " | true", "on and set up: its tick a part, every setting with the look, read back sane")
    ns.Set("totemSize", 36)
    local one = P.Read(P.Export()).setup.look
    ns.Set("totemSize", 44)
    Equal(tostring(one.totemSize) .. " " .. tostring(one.totemHeight), "nil 80", "one back at its default: left out")

    -- Another account: without its look nothing of it; with it, all of it,
    -- switched on, and the same string back.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local ok = ns2.ProfileShare.Import("Lists", ns2.ProfileShare.Read(text), false)
    Equal(tostring(ok) .. " " .. Now(ns2), "true " .. DEFAULTS, "imported without its look: the Totems bar left as it was")
    ok = ns2.ProfileShare.Import("Totems", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ok) .. " " .. Now(ns2) .. " " .. tostring(ns2.ProfileShare.Export() == text), "true true " .. ALL .. " true",
        "imported with its look: on and set up as shared, and the same string back")

    -- Older strings keep yours; one made since that leaves them out: the
    -- defaults; carried: as the string has it. The tick is never turned off.
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} } end
    local function Made(version, settings)
        return P.Read(H.String({ a = version, l = Lists(), g = { s = settings or {}, b = {}, l = {}, k = {} } }))
    end
    local function Took(name, from)
        ns.Set("totemBar", true)
        for key, value in pairs(SET) do ns.Set(key, value) end
        P.Import(name, from, true)
        return tostring(ns.Get("totemBar")) .. " " .. ns.Get("totemSize") .. " " .. ns.Get("totemOrder")
    end
    local results = {}
    for _, version in ipairs({ "1.10.17", "1.10.16", "1.9.9" }) do results[#results + 1] = Took("Old " .. version, Made(version)) end
    results[#results + 1] = Took("No version", P.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {} } })))
    for _, version in ipairs({ "1.10.18", "1.11.0", "dev" }) do results[#results + 1] = Took("New " .. version, Made(version)) end
    results[#results + 1] = Took("Carried old", Made("1.10.17", { totemSize = 50 }))
    Equal(table.concat(results, ", "), "true 44 awfe, true 44 awfe, true 44 awfe, true 44 awfe, true 36 efwa, true 36 efwa, true 36 efwa,"
        .. " true 50 awfe", "from 1.10.17 or before yours stay; made since, left out: the defaults; carried: as the string has it; on stays on")

    -- Odd values: each left out and counted.
    local bad = Made("dev", { totemSize = 65, totemHeight = "tall", totemSpacing = -1, totemPerRow = 5, totemGrow = "up",
        totemWrap = "left", totemOutOfCombat = "never", totemTimer = "yes", totemNames = 1, totemRange = "true", totemOrder = "eefa",
        totemX = 4001, totemY = "0" })
    Equal(H.Sane(ns, bad) .. "|" .. bad.skipped .. " " .. Look(bad.setup.look), "|13 " .. NONE,
        "too big, not a number, below 0, past 4, not a way to grow or wrap, not a choice, not ticks, not an order, past 4000: left out and counted")
    -- A string from this version read by an older one: its settings and
    -- letter are names that one doesn't know, left out and counted as any
    -- other (here, names and a letter this version doesn't know).
    local newer = P.Read(H.String({ a = "dev", l = Lists(), g = { s = { totemSize = 44, totemGlow = true }, b = {}, l = {}, k = {}, o = "xz" } }))
    Equal(H.Sane(ns, newer) .. "|" .. newer.skipped .. " " .. tostring(newer.setup.look.totemSize) .. " " .. H.Text(newer.setup.parts),
        '|2 44 {["totemBar"]=true}', "names and letters it doesn't know: left out and counted, the rest read")
    Equal(#printed, 0, "no errors")
end)()

-- The display switched off in a string ------------------------------------------------------------------
-- (Squirt, 19 Nov 2026: icons-only setups for the website.) Shared with
-- Blizzard's Personal Resource Display off, a string says so (d). Imported
-- with its look: the question names it, it goes off, a reload is asked
-- for, and the same string comes back. Without its look, or already off:
-- nothing about it. Odd values: left out and counted.

;(function()
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    prdOn = true
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P = ns.ProfileShare
    ns.Bars:Assign("Moonfire", "cd")
    local shownText = P.Export()
    prdOn = false
    local text = P.Export()
    local shown, hidden = P.Read(shownText), P.Read(text)
    Equal(tostring(shown.setup.displayOff) .. " " .. tostring(hidden.setup.displayOff) .. " " .. H.Sane(ns, hidden) .. "|" .. hidden.skipped,
        "nil true |0", "display on: nothing in the string; off: it says so, read back sane")
    local odd = P.Read(H.String({ a = "dev", l = { cd = { "Moonfire" }, util = {}, buff = {}, debuff = {} },
        g = { s = {}, b = {}, l = {}, k = {}, d = "yes" } }))
    Equal(tostring(odd.setup.displayOff) .. " " .. odd.skipped, "nil 1", "not true: left out and counted")

    -- Another account, its display on.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    prdOn = true
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P2 = ns2.ProfileShare
    local NAMED = "It turns off your Personal Resource Display too (reload after)."
    Equal(tostring(P2.LookQuestion(P2.Read(text)):find(NAMED, 1, true) ~= nil) .. " "
        .. tostring(P2.LookQuestion(P2.Read(shownText)):find(NAMED, 1, true) ~= nil), "true false",
        "the question names it only for a string shared with it off")
    local ok = P2.Import("Lists", P2.Read(text), false)
    Equal(tostring(ok) .. " " .. tostring(prdOn), "true true", "without its look: your display stays on")
    local message
    ok, message = P2.Import("Icons", P2.Read(text), true)
    Equal(tostring(ok) .. " " .. tostring(prdOn) .. " " .. tostring(message:find("Your Personal Resource Display is off.", 1, true) ~= nil)
        .. " " .. tostring(message:find("Reload to finish.", 1, true) ~= nil) .. " " .. tostring(P2.Export() == text),
        "true false true true true", "with its look: off, said so, a reload asked for, and the same string back")
    Equal(tostring(P2.LookQuestion(P2.Read(text)):find(NAMED, 1, true) ~= nil), "false", "already off: not named again")
    ok = P2.Import("Shown", P2.Read(shownText), true)
    Equal(tostring(ok) .. " " .. tostring(prdOn), "true false", "a string shared with it on never turns yours back on")
    Equal(#printed, 0, "no errors")
    prdOn = true -- (back on for the checks after)
end)()

-- Import makes a new profile, and leaves yours as it is ----------------------------------------------

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, barStyle = "outline" })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    ns.SetPulsePick("Moonfire", true)
    local db = ForeverEnhancedCooldownManagerDB
    db.chars["Player-1-0009"] = "Zriel (Druid) - Zephras" -- another character on it too
    local own = ns.ProfileName()
    local before, setup = H.Text(db.profiles[own]), H.SetupNow(ns)
    -- Someone else's, with the same name as yours, a look and a layout.
    local text = H.String({ n = own, a = "1.5.3", l = { cd = { "Wrath" }, util = {}, buff = {}, debuff = {} },
        g = { s = { barStyle = "glass" }, b = { cd = { size = 60 } }, l = { on = true, preset = "wide", base = "wide" }, k = {} } })
    local shared = P.Read(text)
    local redrawn = H.Spy(ns)
    local ok, message, name = P.Import(shared.name, shared, false)
    Equal(redrawn(), "", "unticked, nothing about the look is drawn again")
    Equal(tostring(ok) .. " | " .. tostring(name) .. " | " .. tostring(message), "true | Zriel (Druid) - Zephras 2 | "
        .. "Imported Zriel (Druid) - Zephras 2, and switched to it.", "a name that's taken gets a number after it")
    Equal(ns.ProfileName() .. " | " .. table.concat(ns.ActiveList("cd"), ","), "Zriel (Druid) - Zephras 2 | Wrath",
        "you're on the new profile, with its spells")
    Equal(H.Text(db.profiles[own]), before, "yours is exactly as it was")
    Equal(H.SetupNow(ns), setup, "unticked, its look and layout don't come: yours stay")
    Equal(db.chars["Player-1-0009"], own, "another character on your old profile stays on it")
    shared.lists.cd[1] = "Starfire"
    Equal(db.profiles[name].cd[1], "Wrath", "the new profile is its own copy, not the string's")
    ok, message, name = P.Import(own, P.Read(text), false)
    Equal(tostring(name), "Zriel (Druid) - Zephras 3", "again: the next number")
    ok, message, name = P.Import("Raid night", P.Read(text), false)
    local second = select(3, P.Import("Raid night", P.Read(text), false))
    Equal(tostring(name) .. " | " .. tostring(second), "Raid night | Raid night 2", "a name typed is used, or numbered if taken")
    local long = ("N"):rep(48)
    P.Import(long, P.Read(text), false)
    name = select(3, P.Import(long, P.Read(text), false))
    Equal(tostring(name) .. " " .. #tostring(name), ("N"):rep(46) .. " 2 48", "a long name taken: cut so its number fits")
    local count = #ns.ProfileNames()
    local refusals = {}
    for _, try in ipairs({ { "Bad|Name", P.Read(text) }, { "   ", P.Read(text) }, { "Fine", nil } }) do
        local good, why = P.Import(try[1], try[2], false)
        refusals[#refusals + 1] = tostring(good) .. " " .. tostring(why)
    end
    lockdown = true
    local good, why = P.Import("In a fight", P.Read(text), true)
    lockdown = false
    refusals[#refusals + 1] = tostring(good) .. " " .. tostring(why)
    Equal(table.concat(refusals, " | ") .. " | " .. (#ns.ProfileNames() - count), "false Profile names can't use the | character. | "
        .. "false Type a profile name first. | false Paste a profile first. | false Profiles can't change in combat. | 0",
        "a bad name, no name, nothing read or a fight: refused, and nothing made")
    Equal(ns.Get("barStyle"), "outline", "a refusal with the look ticked changes no look either")
    -- Core repairs whatever it's handed, even unchecked: a bad look setting
    -- or one that isn't shared, a size out of range, a broken layout.
    ok = ns.ImportProfile("Unchecked", { lists = { cd = { "Wrath", 7, "" } }, pick = { Wrath = "yes" },
        setup = { look = { barStyle = "evil", accent = "teal", useBars = false, font = "skurri" }, bars = { cd = { size = 999, grow = "up" } },
            layout = { on = "yes", above = { "cd", "cd" }, hidden = { cd = "yes" } }, colours = { [0] = "blue", [12] = "neon" } } }, true)
    local layout = ns.LayoutData()
    Equal(tostring(ok) .. " | " .. table.concat(ns.ActiveList("cd"), ",") .. " | " .. H.Text(ns.PulsePicks()) .. " | " .. ns.Get("barStyle")
        .. " " .. ns.Get("accent") .. " " .. tostring(ns.Get("useBars")) .. " " .. ns.Get("font") .. " | " .. ns.BarData("cd").size .. " "
        .. ns.BarData("cd").grow .. " | " .. tostring(layout.on) .. " " .. table.concat(layout.above, ",") .. " " .. H.Text(layout.hidden)
        .. " | " .. H.Text(ns.BarColours()) .. " | " .. tostring(db.barStyle),
        "true | Wrath | {} | glass purple true skurri | 64 centre | false cd {} | {} | nil",
        "Core.lua repairs what comes in: only sane values stay (nothing bad even saved), and nothing it doesn't share changes")
    -- A spell you added by ID yourself keeps your IDs; one new to you comes with the string's.
    ns.ActiveList("buff")[1] = "Power Word: Fortitude"
    ns.AddCustom("Power Word: Fortitude", { 10938 })
    B:Changed()
    P.Import("Added", P.Read(H.String({ l = { buff = { "Power Word: Fortitude", "Spirit Link" } },
        c = { ["Power Word: Fortitude"] = { 1243 }, ["Spirit Link"] = { 9999 } } })), false)
    Equal(H.Text(ns.CustomSpells()["Power Word: Fortitude"]) .. " " .. H.Text(ns.CustomSpells()["Spirit Link"]), "{[1]=10938} {[1]=9999}",
        "spells added by ID: yours keep your IDs, one new to you comes with the string's")
    -- A name on one of your profiles the game doesn't know (so it shows
    -- nothing there): the string's IDs for it don't come, as they'd show on
    -- yours too (added spells are every profile's).
    P.Import("Mine again", P.Read(H.String({ l = { buff = { "Totally Unknown Spell" } } })), false)
    local mineAgain = ns.ProfileName()
    P.Import("Theirs", P.Read(H.String({ l = { buff = { "Totally Unknown Spell", "Brand New Spell" } },
        c = { ["Totally Unknown Spell"] = { 1243 }, ["Brand New Spell"] = { 1244 } } })), false)
    Equal(tostring(ns.CustomSpells()["Totally Unknown Spell"]) .. " " .. H.Text(ns.CustomSpells()["Brand New Spell"]), "nil {[1]=1244}",
        "a name already on one of your profiles takes no IDs from a string; one on none of them does")
    ns.UseProfile(mineAgain)
    ns.Spells:Stale()
    Equal(ns.ProfileName() .. " " .. tostring(ns.Spells:Find("Totally Unknown Spell")), "Mine again nil",
        "back on yours, it still shows nothing")
end

-- Another class's spells stay in it, off your bars ----------------------------------------------------
-- A warrior's profile on a druid: each character only shows its own class's
-- spells, as with a profile shared between characters.

do
    character = { guid = "Player-1-0005", name = "Ayla", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    local text = H.String({ n = "Grom (Warrior) - Zephras", l = { cd = { "Mortal Strike", "Moonfire", "Execute" },
        util = { "Sinister Strike", "Wrath" }, buff = { "Battle Shout", "Thorns" }, debuff = { "Rend", "Moonfire" } } })
    local shared = P.Read(text)
    Equal(tostring(shared.setup) .. " | " .. P.Describe(shared), "nil | Holds 9 bar entries.", "a string with no look or layout")
    P.Import(shared.name, shared, false)
    local mine = {}
    for _, key in ipairs(ns.BAR_KEYS) do mine[#mine + 1] = key .. ": " .. table.concat((B:Mine(key)), ",") end
    Equal(table.concat(mine, " | "), "cd: Moonfire | util: Wrath | buff: Thorns | debuff: Moonfire",
        "only a druid's spells are yours")
    Equal(table.concat(ns.BarData("cd").spells, ",") .. " | " .. table.concat(ns.BarData("buff").spells, ","),
        "Mortal Strike,Moonfire,Execute | Battle Shout,Thorns", "the warrior's stay in the profile, for a warrior using it")
    Equal(B:Get("cd").count .. " " .. B:Get("util").count, "1 1", "and only yours go on the bars")
    SlashCmdList.FECM("")
    Equal(tostring(S[FECMFrame.nav.cd.count].text), "1", "the window's bar list counts yours only")
end

-- Two spells of one name, out and back (GitHub issue 1) ----------------------------------------------
-- A spell pinned to one ID ("Energized#1270842", beside the Energized added
-- by 1259691) goes in a string by its key alone, with no added IDs: the key
-- carries its ID. Read back and imported on another account, each is an
-- entry of its own again, watching its own ID, joins and all, and that
-- account shares the very same string. A string made by 1.5.6 (by the
-- released code, commit 7ba1dda) still reads and imports as it did, and the
-- second Energized then goes on pinned beside its one. A key that only
-- looks pinned is left out, as are added IDs for a pinned key.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    local game = C_Spell.GetSpellName
    local function Named(id) return ({ [1259691] = "Energized", [1270842] = "Energized" })[id] or game(id) end
    C_Spell.GetSpellName = Named
    local function IDs(set)
        local list = {}
        for id in pairs(set or {}) do list[#list + 1] = id end
        table.sort(list)
        return table.concat(list, ",")
    end
    -- Each of a bar's icons' spell IDs.
    local function Slots(bar)
        local out = {}
        for i = 1, bar.count do out[i] = IDs(bar.slotIDs[i]) end
        return table.concat(out, " | ")
    end
    B:Add("buff", "1259691")
    B:SetAura("buff", "Thorns", true)
    B:Add("buff", "1270842")
    B:SetJoined("buff", 3, true)
    B:Add("debuff", "1270842")
    local profile = H.ProfileNow(ns)
    Equal(profile:find('"Energized#1270842"', 1, true) ~= nil and H.Text(ns.CustomSpells()), '{["Energized"]={[1]=1259691}}',
        "on your bars: the pinned one on Buffs (joined to Thorns) and Debuffs, the first remembered by its ID")
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " | " .. table.concat(shared.lists.buff, ",") .. " | "
        .. table.concat(shared.lists.debuff, ",") .. " | " .. H.Text(shared.joins.buff) .. " | " .. H.Text(shared.added),
        '|0 | Energized,Thorns,Energized#1270842 | Energized#1270842 | {["Energized#1270842"]=true} | {["Energized"]={[1]=1259691}}',
        "read back: both by their keys, the join, and added IDs only for the one kept by name")
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local ok, message = ns2.ProfileShare.Import("Energized", ns2.ProfileShare.Read(text), true)
    local B2 = ns2.Bars
    Equal(tostring(ok) .. " " .. message .. " | " .. H.Text(ns2.CustomSpells()), 'true Imported Energized with its look and layout, and'
        .. ' switched to it. | {["Energized"]={[1]=1259691}}', "imported on another account: the first's ID comes, nothing for the pinned one")
    Equal(H.ProfileNow(ns2), profile, "every list and join the same")
    Equal(Slots(B2:Get("buff")) .. " || " .. Slots(B2:Get("debuff")), "1259691 | 467,782,1075,8914,9756,9910,1270842 || 1270842",
        "each its own icon again, watching its own ID (the pinned one joined to Thorns)")
    Equal(ns2.ProfileShare.Export(), text, "and it shares the very same string back")

    -- Made by 1.5.6, with Energized added by 1259691 on the Buffs bar and
    -- Mark of the Wild joined to it.
    local OLD = "FECM1:e1MxOmFTMzpkZXZTMTpje1M5OkVuZXJnaXplZFtOMTI1OTY5MTtdfVMxOmd7UzE6YntTNDpidWZmW11TMjpjZFtdUzY6ZGVidWZmW11TNDp1dGls"
        .. "W119UzE6a1tdUzE6bHtTNTphYm92ZVtdUzU6YmVsb3dbUzI6Y2RTNDp1dGlsUzQ6YnVmZlM2OmRlYnVmZl1TMzpnYXBOMDtTNjpoaWRkZW5bXVMyOm9uRlM3OnNw"
        .. "YWNpbmdOMDt9UzE6c1tdfVMxOmp7UzQ6YnVmZntTMTY6TWFyayBvZiB0aGUgV2lsZFR9fVMxOmx7UzQ6YnVmZltTNjpUaG9ybnNTOTpFbmVyZ2l6ZWRTMTY6TWFy"
        .. "ayBvZiB0aGUgV2lsZF1TMjpjZFtTODpNb29uZmlyZV1TNjpkZWJ1ZmZbUzg6TW9vbmZpcmVdUzQ6dXRpbFtdfX0="
    character = { guid = "Player-1-0078", name = "Orla", realm = "Zephras" }
    local ns3 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local old = ns3.ProfileShare.Read(OLD)
    Equal(H.Sane(ns3, old) .. "|" .. old.skipped .. " | " .. table.concat(old.lists.buff, ",") .. " | " .. H.Text(old.joins.buff) .. " | "
        .. H.Text(old.added) .. " | " .. ns3.ProfileShare.Describe(old), '|0 | Thorns,Energized,Mark of the Wild | {["Mark of the Wild"]=true}'
        .. ' | {["Energized"]={[1]=1259691}} | Holds 5 bar entries, with its look and layout.', "a 1.5.6 string reads as it did")
    ok = ns3.ProfileShare.Import("Old", old, false)
    local B3 = ns3.Bars
    Equal(tostring(ok) .. " " .. H.Text(ns3.CustomSpells()) .. " | " .. Slots(B3:Get("buff")),
        'true {["Energized"]={[1]=1259691}} | 467,782,1075,8914,9756,9910 | 1259691',
        "and imports as it did: Energized by name, watching its ID")
    C_Spell.GetSpellName = Named
    local said
    ok, said = B3:Add("buff", "1270842")
    Equal(said .. " " .. table.concat(ns3.BarData("buff").spells, ",") .. " | " .. Slots(B3:Get("buff")), "Added Energized (ID 1270842)"
        .. " to Buffs. Thorns,Energized,Mark of the Wild,Energized#1270842 | 467,782,1075,8914,9756,9910 | 1259691 | 1270842",
        "the second goes on pinned beside it, an icon of its own")
    Equal(H.Text(ns3.ProfileShare.Read(ns3.ProfileShare.Export()).added), '{["Energized"]={[1]=1259691}}',
        "shared again: added IDs only for the one by name")

    -- Keys that only look pinned, and added IDs for a pinned key: left out.
    local odd = P.Read(H.String({ l = { buff = { "Energized#0", "Energized#1270842", "#5", "Ener@gized#7", "Energized#99999999999",
        "Energized#12a", "Ener#gized#3" } }, c = { ["Energized#1270842"] = { 5 }, Energized = { 1 } } }))
    Equal(H.Sane(ns, odd) .. "|" .. table.concat(odd.lists.buff, ",") .. " | " .. H.Text(odd.added) .. " | " .. odd.skipped,
        "|Energized#1270842 | {} | 8", "a bad ID, no name, a rank mark, an ID past the biggest, or # twice: left out, and no IDs for a pinned key")
    Equal(#printed, 0, "no errors")
end

-- Broken, cut short, huge, nested, wrong and hostile strings ------------------------------------------
-- Each read without an error and without running anything: nothing back and
-- why, or a profile whose every value is sane.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P = ns.ProfileShare
    ns.Bars:Assign("Moonfire", "cd")
    ns.Bars:SetAura("buff", "Thorns", true)
    ns.SetPulsePick("Moonfire", true)
    local good = P.Export()
    local body = good:sub(7)
    local errors, ran, insane, results = {}, {}, {}, {}
    -- Reads one, noting anything wrong; gives back what it read.
    local function Try(label, text)
        local ok, shared, why, tried = H.Trap(P.Read, text)
        if not ok then errors[#errors + 1] = label .. ": " .. tostring(shared) end
        for _, name in ipairs(tried) do ran[#ran + 1] = label .. ": " .. name end
        if ok and shared ~= nil then
            local problem = type(shared) == "table" and H.Sane(ns, shared) or "not a table"
            if problem ~= "" then insane[#insane + 1] = label .. ": " .. problem end
            if why ~= nil then insane[#insane + 1] = label .. ": a profile and a reason" end
        elseif ok and text:find("%S") and type(why) ~= "string" then
            insane[#insane + 1] = label .. ": no profile and no reason"
        end
        results[label] = ok and (shared ~= nil and "read" or tostring(why)) or "error"
        return shared, why
    end
    local function Found(list) return #list == 0 and "none" or table.concat(list, "; ", 1, math.min(#list, 3)) end

    -- Fixed cases, each with what it must say.
    local cases = {
        { "empty", "", "nil" }, { "spaces", "  \n\t ", "nil" },
        { "prefix only", "FECM1:", P.DAMAGED }, { "padding only", "FECM1:====", P.DAMAGED },
        { "one letter", "FECM1:A", P.DAMAGED }, { "three nothings", "FECM1:AAAA", P.DAMAGED },
        { "a stray =", "FECM1:A===", P.DAMAGED }, { "not Base64", "FECM1:!!!!", P.DAMAGED },
        { "an = inside", "FECM1:AA==" .. body, P.DAMAGED }, { "one more =", good .. "=", P.DAMAGED },
        { "more after it", good .. "AAAA", P.DAMAGED },
        { "lower case", "fecm1:" .. body, P.NOT_OURS }, { "no number", "FECM:" .. body, P.NOT_OURS },
        { "version 0", "FECM0:" .. body, P.NOT_OURS }, { "a newer version", "FECM2:" .. body, P.NEWER },
        { "a huge version", "FECM99999999999999999999:" .. body, P.NEWER },
        { "the cursor's", "FEC1:" .. body, P.NOT_OURS }, { "raid frames'", "FERF1:" .. body, P.NOT_OURS },
        { "a semicolon", "FECM1;" .. body, P.NOT_OURS },
        -- A whole message pasted: read from FECM1: to the last Base64 letter;
        -- one that doesn't read then says to copy only the string.
        { "something before", "XFECM1:" .. body, "read" }, { "colour codes round it", "|cffff0000" .. good .. "|r", "read" },
        { "a message round it", "my profile: " .. good .. " :)", "read" },
        { "a code block with a language", "```txt\n" .. good .. "\n```", "read" },
        { "words before, cut short", "here: " .. good:sub(1, -9), P.PART },
        { "words run into it", "here: " .. good .. "enjoy", P.PART }, { "run into words, nothing before", good .. "enjoy", P.DAMAGED },
        { "code marks before, cut short", "```" .. good:sub(1, -9) .. "```", P.DAMAGED },
        { "a word before the prefix only", "my FECM1:", P.PART },
        { "plain words", "Here is my setup, enjoy", P.NOT_OURS }, { "Lua", "return loadstring('x')()", P.NOT_OURS },
        { "a slash command", "/run RunScript('x')", P.NOT_OURS },
        { "code, packed", H.String("loadstring(\"print(1)\")()"), P.DAMAGED },
        { "not a table", H.String("T"), P.NOT_OURS }, { "a list", H.String({ "a", "b" }), P.NOT_OURS },
        { "a table of nothing known", H.String({ x = 1, y = { 2 } }), P.NOT_OURS },
        { "far too long", ("x"):rep(70000), P.TOO_LONG }, { "just too long", "FECM1:" .. ("A"):rep(P.MAX_TEXT), P.TOO_LONG },
        { "in code marks", "`" .. good .. "`", "read" }, { "in quotes", '"' .. good .. '"', "read" },
        { "with line breaks", good:sub(1, 20) .. "\n" .. good:sub(21, 50) .. " \r\n " .. good:sub(51), "read" },
        { "deep tables", H.String(("{S1:a"):rep(1000) .. "T" .. ("}"):rep(1000)), P.DAMAGED },
        { "deep lists", H.String(("["):rep(5000) .. ("]"):rep(5000)), P.DAMAGED },
        { "five deep", H.String({ g = { b = { cd = { size = { 1 } } } } }), P.DAMAGED },
        { "four deep", H.String({ g = { b = { cd = { size = 40 } } } }), "read" },
        { "too many values", H.String({ l = { cd = (function() local t = {} for i = 1, 5000 do t[i] = "a" end return t end)() } }), P.DAMAGED },
        { "a key twice", H.String("{S1:lS1:xS1:lS1:y}"), P.DAMAGED }, { "a table as a key", H.String("{[]T}"), P.DAMAGED },
        { "a ture as a key", H.String("{TT}"), P.DAMAGED }, { "unclosed", H.String("{S1:l[S1:a"), P.DAMAGED },
        { "text too long for itself", H.String("{S1:lS99:abc}"), P.DAMAGED }, { "text cut short", H.String("{S1:lS2:abc}"), P.DAMAGED },
        { "a length too big", H.String("{S1:lS1000:a}"), P.DAMAGED }, { "no length", H.String("{S1:lS:}"), P.DAMAGED },
        { "a hex number", H.String("{S1:lN0x10;}"), P.DAMAGED }, { "infinity", H.String("{S1:lN1e999;}"), P.DAMAGED },
        { "not a number", H.String("{S1:lNnan;}"), P.DAMAGED }, { "two points", H.String("{S1:lN1.5.5;}"), P.DAMAGED },
        { "two minuses", H.String("{S1:lN--1;}"), P.DAMAGED }, { "a long number", H.String("{S1:lN" .. ("1"):rep(30) .. ";}"), P.DAMAGED },
        { "no semicolon", H.String("{S1:lN12}"), P.DAMAGED }, { "a stray letter", H.String("{S1:lX}"), P.DAMAGED },
        { "a nul byte", H.String("{S1:l\0}"), P.DAMAGED }, { "nothing after a key", H.String("{S1:l}"), P.DAMAGED },
    }
    local wrong = {}
    for _, case in ipairs(cases) do
        Try(case[1], case[2])
        if results[case[1]] ~= case[3] then wrong[#wrong + 1] = case[1] .. " said " .. results[case[1]] end
    end
    Equal(table.concat(wrong, "; "), "", "each broken, wrong or hostile string says why, in plain words (" .. #cases .. " of them)")
    -- Cut short anywhere: never read as a profile.
    local cut = 0
    for i = 0, #good - 1 do
        Try("cut at " .. i, good:sub(1, i))
        if results["cut at " .. i] == "read" then cut = cut + 1 end
    end
    Equal(cut, 0, "the string cut short at every length (" .. #good .. "): never read as a profile")
    -- A letter changed anywhere, three ways.
    local letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/="
    for i = 7, #good do
        for _ = 1, 3 do
            local at = H.Random(#letters) + 1
            Try("changed at " .. i, good:sub(1, i - 1) .. letters:sub(at, at) .. good:sub(i + 1))
        end
    end
    -- Random Base64, and random bytes.
    for n = 1, 300 do
        local text = {}
        for _ = 1, 4 * (1 + H.Random(100)) do
            local at = H.Random(64) + 1
            text[#text + 1] = letters:sub(at, at)
        end
        Try("random Base64 " .. n, "FECM1:" .. table.concat(text))
        local bytes = {}
        for _ = 1, 1 + H.Random(300) do bytes[#bytes + 1] = string.char(H.Random(256)) end
        Try("random bytes " .. n, table.concat(bytes))
        Try("random packed bytes " .. n, H.String(table.concat(bytes)))
    end
    -- Random pieces of the format itself, so the reader is walked down every path.
    local pieces = { "{", "}", "[", "]", "T", "F", "N1;", "N-2.5;", "N1e3;", "N40;", "S0:", "S1:l", "S1:g", "S1:s", "S1:b", "S1:n",
        "S1:p", "S1:j", "S2:cd", "S4:util", "S4:buff", "S6:debuff", "S8:Moonfire", "S6:Thorns", "S4:size", "S7:preset", "S4:wide",
        "S8:barStyle", "S5:split", "S3:|cf", "S2:a\0", "S99:x" }
    for n = 1, 1500 do
        local text = {}
        for _ = 1, 1 + H.Random(60) do text[#text + 1] = pieces[H.Random(#pieces) + 1] end
        Try("random pieces " .. n, H.String(table.concat(text)))
        Try("random pieces in a table " .. n, H.String("{S1:l{S2:cd[" .. table.concat(text) .. "]}S1:g{" .. table.concat(text) .. "}}"))
    end
    -- Random profiles: the right shape, with any keys and values in it, so
    -- the checks on what's kept are walked down every path too.
    local read = 0
    for n = 1, 1500 do
        local label = "random profile " .. n
        Try(label, H.String(H.RandomProfile()))
        if results[label] == "read" then read = read + 1 end
    end
    Equal(read > 300, true, "hundreds of random profiles read, so the checks on what's kept are tried (" .. read .. " of 1500)")
    Equal(Found(errors), "none", "no string ever errors")
    Equal(Found(ran), "none", "no string ever runs anything: no loadstring, load, RunScript or the like is called")
    Equal(Found(insane), "none", "every profile read is sane, and every refusal says why")
end

-- A hostile string that reads: only what's known and sane is kept ------------------------------------
-- Code as names, colour codes, links, control characters, wrong types,
-- numbers out of range, unknown bars, keys and settings, settings that would
-- switch parts on: each left out and counted, or kept as plain text that's
-- never run and never shows.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, accent = "purple" })
    local P = ns.ProfileShare
    local code = 'loadstring("print(1)")()'
    local hostile = {
        n = "Evil|cffff0000Red|r\nName" .. ("x"):rep(80), a = "1.5.3; os.exit()",
        l = { cd = { "Moonfire", "Moonfire", code, "RunScript('x')", "|cffff0000Red|r", "|TInterface\\Icons\\X:0|t", "a\0b", "a\nb",
            " Moonfire", "Wrath ", ("W"):rep(65), "item:118", "item:0", "item:-1", "item:99999999999", "item:0118", "slot:13", "slot:99",
            "family:healing", "family:evil", "Moonfire@3", "Moonfire@999", "@3", "ammo", 42, true, { "nested" } },
            util = { "Moonfire", "Overpower" }, buff = "Thorns", debuff = { [1] = "Rend", [3] = "Garrote", x = "y" },
            extra = { "Moonfire" } },
        j = { buff = { Thorns = true }, debuff = { Rend = true }, cd = { Moonfire = true } },
        p = { Moonfire = true, Wrath = "yes", ["|cffEvil"] = true, [7] = true },
        q = { Moonfire = "long", Wrath = "short" },
        c = { [code] = { 1, 1.5, -3, 1e12, "7", 99 }, NotListed = { 5 }, Moonfire = {} },
        g = { s = { barStyle = "evil", accent = "teal", useBars = true, castBar = true, pulse = true, keybinds = true,
                skin = false, castHeight = 999, pulseX = 5000, font = "arial", prdMatch = "yes", iconBorder = "bar" },
            b = { cd = { size = 1e300, spacing = -5, grow = "up", point = "EVIL", x = 3999, y = -4000, showTimer = "no",
                whenReady = "dim", evil = true }, zz = { size = 40 } },
            l = { on = "yes", preset = "evil", base = "wide", gap = 99, spacing = 3, above = { "cd", "zz", 7 }, below = "util",
                hidden = { cd = true, util = "yes", zz = true }, left = "nope", right = "buff", evil = 1 },
            k = { [1234] = "blue", [0] = "blue", [1.5] = "blue", [-3] = "blue", x = "blue", [99] = "neon" } },
        evil = "x", [1] = "y",
    }
    local text = H.String(hostile)
    local ok, shared, why, tried = H.Trap(P.Read, text)
    Equal(tostring(ok) .. " " .. tostring(why) .. " " .. #tried .. " " .. H.Sane(ns, shared) .. "|", "true nil 0 |",
        "a hostile string that reads: no error, nothing run, every value sane")
    Equal(tostring(shared.name:find("[%c|]")) .. " " .. #shared.name .. " " .. tostring(shared.version), "nil 48 nil",
        "its name without codes or line breaks, cut to fit; a version that isn't one left out")
    Equal(table.concat(shared.lists.cd, ","), "Moonfire," .. code .. ",RunScript('x'),item:118,slot:13,family:healing,Moonfire@3,ammo",
        "only plain names and keys the bars know, each once: code kept only as a name, never run")
    Equal(table.concat(shared.lists.util, ",") .. " | " .. table.concat(shared.lists.buff, ",") .. " | "
        .. table.concat(shared.lists.debuff, ","), "Overpower |  | Rend",
        "a spell on one cooldown bar only, no list from text, a list only up to its first gap")
    Equal(H.Text(shared.joins) .. " " .. H.Text(shared.pick) .. " " .. H.Text(shared.style),
        '{["buff"]={},["debuff"]={}} {["Moonfire"]=true} {["Moonfire"]="long"}',
        "joins only to an entry before them on the Buffs or Debuffs bar; ticks and Long only as they're kept")
    Equal(H.Text(shared.added), H.Text({ [code] = { 1, 99 } }), "added spells only for names on its bars, with whole IDs")
    Equal(H.Text(shared.setup.look), H.Text({ font = "arial", iconBorder = "bar" }),
        "only look settings, each valid: nothing that switches a part on, never the accent")
    Equal(H.Text(shared.setup.bars.cd) .. " " .. tostring(shared.setup.bars.zz), H.Text({ whenReady = "dim", x = 3999 }) .. " nil",
        "bar settings only in range and of their kind, only for your four bars")
    Equal(H.Text(shared.setup.layout), H.Text({ base = "wide", spacing = 3, right = "buff", above = { "cd" }, below = {},
        hidden = { cd = true } }), "the layout's known settings, each valid")
    Equal(H.Text(shared.setup.colours), "{[1234]=\"blue\"}", "Tracked Bar colours by whole spell IDs, in a bar colour")
    Equal(shared.skipped, 64, "everything else left out and counted")
    Equal(P.Describe(shared), "Holds 10 bar entries and 1 pulse tick, with its look and layout. 64 left out, as this version"
        .. " doesn't use them.", "and the box says so")
    -- Imported with its look and layout: still nothing run, nothing switched on.
    local ran, done, message, importTried = H.Trap(P.Import, "Hostile", shared, true)
    Equal(tostring(ran and done) .. " " .. #importTried .. " " .. tostring(message), "true 0 Imported Hostile with its look and layout, and"
        .. " switched to it. Your bars are off: tick Use my bars on General.", "imported: nothing run")
    Equal(tostring(ns.Get("useBars")) .. " " .. ns.Get("accent") .. " " .. tostring(ns.Get("castBar")) .. " " .. tostring(ns.Get("pulse"))
        .. " " .. tostring(ns.Get("keybinds")) .. " " .. tostring(ns.Get("skin")), "false purple false false false true",
        "your bars, the accent and every part stay as they were")
    Equal(ns.Get("font") .. " " .. ns.LayoutData().base .. " " .. table.concat(ns.LayoutData().below, ","), "arial wide util,debuff",
        "its sane look and layout came, repaired as they went in (a bar in no row goes under the display)")
    local shown, _, _, shownTried = H.Trap(function()
        ns.Set("useBars", true)
        ns.Bars:Rebuild()
        SlashCmdList.FECM("")
        FECMFrame:Select("cd")
        FECMFrame:Refresh()
    end)
    Equal(tostring(shown) .. " " .. #shownTried .. " " .. tostring(ns.BarData("cd").spells[2] == code), "true 0 true",
        "code as a name is only text: kept in the profile, and the bars and window draw it without running anything")
end

-- Share only hands out strings Import reads ---------------------------------------------------------
-- A profile too big to read back, by its letters or by how many values it
-- holds, is refused with a reason: never a string Import turns away, nor one
-- the copy box would cut.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P = ns.ProfileShare
    ns.Bars:Assign("Moonfire", "cd")
    -- The bytes a string unpacks to, from its Base64.
    local function Bytes(text)
        local body = text:sub(7)
        return #body / 4 * 3 - #body:match("=*$")
    end
    -- Pulse ticks with 64-letter names (69 bytes each) to just under the
    -- most a string may hold, then one-letter ones (5 bytes each) across it.
    ns.SetPulsePick("a", true) -- the pulse list itself, so each tick after adds only its own bytes
    local start = Bytes(P.Export())
    for i = 1, math.floor((23990 - start) / 69) do ns.SetPulsePick(("%03d"):format(i) .. ("x"):rep(61), true) end
    local size = Bytes(P.Export())
    local letters, wrong, edge = "bcdefghijklmnopqrstuvwxyz", {}, {}
    for i = 1, 20 do
        ns.SetPulsePick(letters:sub(i, i), true)
        size = size + 5
        local ok, text, why, tried = H.Trap(P.Export)
        local got = not ok and "an error" or #tried > 0 and "ran something"
            or text and (text:sub(1, 6) == "FECM1:" and Bytes(text) == size and P.Read(text) ~= nil and #text <= P.MAX_TEXT
                and "reads" or "a string that doesn't read: " .. #text)
            or why == P.TOO_MUCH and "too much" or tostring(why)
        local want = size <= 23994 and "reads" or "too much"
        if got ~= want then wrong[#wrong + 1] = size .. " bytes: " .. got end
        if size >= 23995 and size <= 24000 then edge[#edge + 1] = size end
    end
    Equal(table.concat(wrong, "; "), "", "growing past the limit: every string Share makes reads back, and past it Share says"
        .. " it's too much (from 23,995 bytes, over " .. P.MAX_TEXT .. " letters)")
    Equal(#edge > 0, true, "tried just past the longest string, packed small enough but too long in letters")
    -- Too many values to read (each tick is two), though short enough.
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    for i = 1, 2100 do ns2.SetPulsePick(("p%04d"):format(i), true) end
    local text, why = ns2.ProfileShare.Export()
    Equal(tostring(text) .. " " .. tostring(why), "nil " .. P.TOO_MUCH, "2,100 pulse ticks (too many values to read): too much to share")
    SlashCmdList.FECM("")
    local w = FECMFrame
    w.profileButton:Click()
    w.profileShare:Click()
    Equal(tostring(S[w.shareBox.shade].shown) .. " " .. S[w.note].text, "false " .. P.TOO_MUCH,
        "Share says so in the footer, and no box opens")
    w:Hide()
    Equal(#printed, 0, "no errors")
end

-- The profile menu: Share and Import -------------------------------------------------------------------

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, barStyle = "outline" })
    local P, B = ns.ProfileShare, ns.Bars
    B:Assign("Moonfire", "cd")
    SlashCmdList.FECM("")
    local w = FECMFrame
    local box = w.shareBox
    w.profileButton:Click()
    local function Points(frame)
        local p = S[frame].points[1]
        return p and (p[1] .. " " .. tostring(p[2] == nil or type(p[2]) == "table" and "frame" or p[2]) .. " "
            .. tostring(p[3]) .. " " .. tostring(p[4])) or "none"
    end
    Equal(S[w.profileShare.label].text .. " " .. S[w.profileImport.label].text .. " " .. S[w.profileFind.label].text .. " | "
        .. Points(w.profileFind) .. " | " .. Points(w.profileImport) .. " | " .. Points(w.profileShare) .. " | "
        .. tostring(S[w.profileImport].points[1][2] == w.profileFind) .. " " .. tostring(S[w.profileShare].points[1][2] == w.profileImport),
        "Share Import Find presets | TOPRIGHT -10 -6 nil | RIGHT frame LEFT -4 | RIGHT frame LEFT -4 | true true",
        "Share, Import and Find presets at the top right of the profile menu, level with its heading, Find presets last")
    Equal(S[w.profileInput].points[1][3] .. " " .. S[w.profileList].points[2][5], "-54 -50",
        "the list and the name box where they were")
    Equal(tostring(rawget(w.profileShare, "hint")) .. " | " .. tostring(rawget(w.profileImport, "hint")),
        "Your profile, with your bars' look and layout, as text to copy and share. | "
        .. "Paste a shared profile to make it a new profile. Yours stays as it is.", "each says what it does")

    -- Share: the string, selected, to copy; it can't be typed over.
    w.profileShare:Click()
    Equal(tostring(S[box.shade].shown) .. " " .. tostring(S[w.profilePanel].shown) .. " " .. S[box.title].text .. " "
        .. tostring(S[box.copy].shown) .. " " .. tostring(S[box.paste].shown) .. " " .. tostring(S[box.make].shown) .. " "
        .. S[box.no.label].text, "true false SHARE A PROFILE true false false Close",
        "Share opens the box over the window, the menu put away: the string and Close")
    Equal(box.copy:GetText() == P.Export(), true, "the string is the profile you're on")
    Equal(tostring(S[box.copy].last.HighlightText ~= nil) .. " " .. tostring(S[box.copy].last.SetFocus ~= nil), "true true",
        "selected, ready for Ctrl+C")
    box.copy:SetText("typed over")
    S[box.copy].scripts.OnTextChanged(box.copy)
    Equal(box.copy:GetText() == P.Export(), true, "typing over it puts it back")
    -- Putting it back changes the text too, as the game tells it: even in a
    -- box that kept fewer letters than it was given (Share never makes one
    -- that long), it's put back once, never in a loop.
    local puts, set = 0, box.copy.SetText
    rawset(box.copy, "SetText", function(self, t)
        puts = puts + 1
        set(self, t:sub(1, 100))
        S[self].scripts.OnTextChanged(self)
    end)
    local fine = pcall(box.copy.SetText, box.copy, "typed again")
    rawset(box.copy, "SetText", nil)
    Equal(tostring(fine) .. " " .. puts, "true 2", "put back once, never in a loop")
    box.copy:SetText(P.Export())
    S[box.copy].last.HighlightText = nil
    S[box.copy].scripts.OnMouseUp(box.copy)
    Equal(S[box.copy].last.HighlightText ~= nil, true, "a click in it selects it all again, so Ctrl+C still copies it all")
    Equal(Last(box.copy, "SetMaxLetters") >= P.MAX_TEXT, true, "the box holds the longest string Share makes, uncut")
    Equal(S[box.detail].text, "Your profile, with your bars' look and layout, as text. Press Ctrl+C to copy it, then paste it"
        .. " where you like, such as Discord.", "and the box says how")
    box.no:Click()
    Equal(S[box.shade].shown, false, "Close puts it away")
    lockdown = true
    w.profileButton:Click()
    w.profileShare:Click()
    Equal(tostring(S[box.shade].shown) .. " " .. tostring(box.copy:GetText() == P.Export()), "true true", "sharing works in a fight too")
    lockdown = false
    box.no:Click()

    -- Import: nothing changes until the profile is made.
    local function Paste(text)
        box.paste:SetText(text)
        S[box.paste].scripts.OnTextChanged(box.paste)
    end
    local function Colour(text)
        local c = S[text].colour
        return c and (c[1] .. "," .. c[2] .. "," .. c[3]) or "none"
    end
    w.profileButton:Click()
    w.profileImport:Click()
    Equal(tostring(S[box.shade].shown) .. " " .. S[box.title].text .. " " .. tostring(S[box.paste].shown) .. " "
        .. tostring(S[box.copy].shown) .. " " .. tostring(S[box.look].shown) .. " " .. S[box.no.label].text .. " "
        .. tostring(box.make.usable) .. " | " .. S[box.status].text, "true IMPORT A PROFILE true false false Cancel false | "
        .. "Paste a profile to see what it holds.", "Import opens the box: a place to paste, Make greyed until a profile's there")
    Paste("Here is my setup")
    Equal(S[box.status].text .. " " .. Colour(box.status) .. " " .. tostring(box.make.usable), P.NOT_OURS .. " 1,0.45,0.3 false",
        "anything else says so, in the warning colour")
    local mine = P.Export()
    Paste("Here you go: ```txt\n" .. mine .. "\n``` have fun")
    Equal(S[box.status].text .. " " .. tostring(box.make.usable), "Holds 1 bar entry, with its look and layout. true",
        "a whole Discord message pasted, the string in a code block: it reads")
    Paste("Here you go: " .. mine:sub(1, -20))
    Equal(S[box.status].text .. " " .. Colour(box.status) .. " " .. tostring(box.make.usable), P.PART .. " 1,0.45,0.3 false",
        "a message whose string doesn't read: copy only the string")
    Equal(S[box.detail].text, "Paste a profile someone shared. It becomes a new profile, and yours stays as it is."
        .. " Spells your class can't use don't show.", "the box says another class's spells won't show")
    local text = H.String({ n = "Grom (Warrior) - Zephras", l = { cd = { "Wrath" }, util = {}, buff = {}, debuff = {} },
        g = { s = { barStyle = "glass" }, b = {}, l = {}, k = {} }, future = "a key this version doesn't know" })
    Paste(text)
    Equal(S[box.status].text .. " | " .. box.name:GetText() .. " | " .. tostring(S[box.look].shown) .. " "
        .. tostring(box.look:GetChecked()) .. " " .. tostring(box.make.usable) .. " | " .. S[box.lookNote].text,
        "Holds 1 bar entry, with its look and layout. 1 left out, as this version doesn't use it. | Grom (Warrior) - Zephras | "
        .. "true false true | " .. P.LOOK_OFF, "a profile says what it holds, its name goes in the name box, and its look is offered, unticked")
    Paste("")
    Equal(box.name:GetText() .. "|" .. tostring(box.make.usable), "|false", "emptied, the name it put there goes with it")
    box.name:SetText("My pick")
    Paste(text)
    Equal(box.name:GetText(), "My pick", "a name typed stays over the string's own")
    box.name:SetText("")
    Paste(text)

    -- Its look ticked: asked first; Cancel changes nothing.
    Equal(S[box.look.text].text .. " | " .. tostring(rawget(box.look, "hint")), "Also use its look and layout | Uses its bar"
        .. " sizes, spots, layout and look on every character, and turns on what it uses. It asks first.",
        "the tick says what it does, not marked experimental")
    box.look:Click()
    Equal(S[box.lookNote].text, P.LOOK_ON, "ticked, it says what changes")
    local count = #ns.ProfileNames()
    S[box.paste].last.ClearFocus, S[box.name].last.ClearFocus = nil, nil
    box.make:Click()
    local confirm = w.confirm
    Equal(tostring(S[box.paste].last.ClearFocus ~= nil) .. " " .. tostring(S[box.name].last.ClearFocus ~= nil), "true true",
        "the text boxes let go of the keyboard while it asks: keys don't type behind it, and Escape closes the window")
    Equal(tostring(S[confirm.shade].shown) .. " " .. S[confirm.dialog.title].text .. " | " .. S[confirm.dialog.detail].text,
        "true Use its look and layout too? | Your bar sizes, spots, layout and look change to the shared ones, on every character."
        .. " To keep a copy of yours, Share it first.", "Make asks first, saying what changes and how to keep yours (it has nothing to switch on)")
    confirm.no:Click()
    Equal(tostring(S[box.shade].shown) .. " " .. (#ns.ProfileNames() - count) .. " " .. ns.Get("barStyle"), "true 0 outline",
        "Cancel: back in the box, nothing made or changed")
    local _, _, _, tried = H.Trap(function()
        box.make:Click()
        confirm.yes:Click()
    end)
    Equal(#tried .. " " .. tostring(S[box.shade].shown) .. " " .. tostring(S[w.profilePanel].shown) .. " | " .. ns.ProfileName() .. " | "
        .. ns.Get("barStyle") .. " | " .. S[w.note].text, "0 false false | Grom (Warrior) - Zephras | glass | Imported Grom (Warrior) -"
        .. " Zephras with its look and layout, and switched to it.", "yes: made, switched to, its look on, the box closed and the footer says so")

    -- Unticked: straight away, no question.
    w.profileButton:Click()
    w.profileImport:Click()
    Paste(mine)
    box.make:Click()
    Equal(tostring(S[confirm.shade].shown) .. " " .. ns.ProfileName() .. " " .. ns.Get("barStyle") .. " | " .. S[w.note].text,
        "false Shared profile glass | Imported Shared profile, and switched to it.",
        "unticked: made at once, as \"Shared profile\" (your own string carries no name), the look left as it is")
    -- Refused in a fight: the box stays and says why.
    w.profileButton:Click()
    w.profileImport:Click()
    Paste(mine)
    lockdown = true
    box.make:Click()
    lockdown = false
    Equal(tostring(S[box.shade].shown) .. " " .. S[box.status].text .. " " .. Colour(box.status),
        "true Profiles can't change in combat. 1,0.45,0.3", "in a fight: refused, the box stays and says why")
    w:Hide()
    Equal(S[box.shade].shown, false, "closing the window puts the box away")

    -- Every part of the box says what it does; the ? over the profile menu and the tour's Profiles step mention them.
    local missing = {}
    for _, part in ipairs({ box.shade, box, box.copy, box.paste, box.name, box.look, box.make, box.no }) do
        if rawget(part, "hint") == nil then missing[#missing + 1] = S[part].kind end
    end
    Equal(table.concat(missing, ","), "", "the box, its text boxes, tick and buttons each have a note in the footer")
    ns.ShowWindow()
    w.profileButton:Click()
    w.help:Click()
    Equal(S[w.note].text, "Click a profile or role to use it, right-click a role to save. Share or Import as text.",
        "the ? over the profile menu mentions Share and Import (and the roles)")
    Equal(#S[w.note].text <= 91, true, "on one line, no longer than before")
    w.profileButton:Click()
    ns.Tour:Start()
    for _ = 1, 20 do
        if S[FECMTour.title].text == "PROFILES" then break end
        FECMTour.next:Click()
    end
    Equal(S[FECMTour.text].text:find("Share and Import trade them as text.", 1, true) ~= nil, true,
        "the tour's Profiles step mentions them")
    ns.Tour:Stop()

    -- Words fit: about 7.5 units a letter, 6.5 in the small font (as Tools/TestHelp.lua counts).
    local function Wide(text, small) return #text * (small and 6.5 or 7.5) end
    Equal(tostring(14 + Wide(S[box.nameLabel].text, true) < 140) .. " " .. tostring(18 + Wide(S[box.look.text].text) < 452) .. " "
        .. tostring(Wide(S[box.make.label].text, true) < 130 - 8) .. " " .. tostring(Wide("Import", true) < 56 - 8) .. " "
        .. tostring(Wide(P.NOT_OURS, true) < 452) .. " " .. tostring(Wide(P.DAMAGED, true) < 452), "true true true true true true",
        "the labels fit their room, and a refusal fits on one line")
end

-- Game font (1.8.0): a game in Chinese, Korean or Russian starts in its own
-- font, which can write its names; Friz Quadrata and the rest can't.
do
    local locale, standard = _G.GetLocale, _G.STANDARD_TEXT_FONT
    _G.GetLocale, _G.STANDARD_TEXT_FONT = function() return "zhTW" end, "Fonts\\blei00d.TTF"
    local ns = Start({})
    local P = ns.ProfileShare
    Equal(table.concat({ tostring(ns.GAME_FONT_FIRST), ns.Get("font"), ns.Get("warningFont"), ns.Style.FONTS.game,
        ns.Style:FontFile(), ns.Style:NameFont() }, " | "),
        "true | game | game | Fonts\\blei00d.TTF | Fonts\\blei00d.TTF | GameFontHighlightSmall",
        "a game in Chinese: Game font by default, for icons and raid warnings, in the game's own file; names in its small text")
    Equal(P.LookValues("bold").font .. " " .. P.LookValues("minimal", { font = "skurri" }).font .. " "
        .. P.LookValues("minimal").prdTextFont .. " " .. P.LookValues("clean").prdTextFont, "game skurri game look",
        "a preset keeps Game font there, for the display's text too, unless you pick another in Make it yours")
    local report = ns.DebugReport()
    Equal(tostring(report:match("Fonts: [^\n]*")) .. " | " .. tostring(report:match("\n  game %(([^)]*)%)")) .. " | "
        .. tostring(report:match("\n  friz %([^)]*%): (en %S+, zh %S+, ko %S+, ru %S+)\n") ~= nil),
        "Fonts: game language zhTW, game font Fonts\\blei00d.TTF, Game font first true | Fonts\\blei00d.TTF | true",
        "/ccm debug: the game's language and font, each font's file and its sample widths")
    _G.GetLocale, _G.STANDARD_TEXT_FONT = function() return "enUS" end, "Fonts\\FRIZQT__.TTF"
    ns = Start({})
    Equal(table.concat({ tostring(ns.GAME_FONT_FIRST), ns.Get("font"), ns.Get("warningFont"), ns.Style.FONTS.game,
        ns.ProfileShare.LookValues("bold").font }, " | "), "false | friz | friz | Fonts\\FRIZQT__.TTF | skurri",
        "in English: Friz Quadrata as before, Game font is Friz Quadrata, and presets keep their own fonts")
    _G.GetLocale, _G.STANDARD_TEXT_FONT = locale, standard
end

-- Custom colours, shared ------------------------------------------------------------------------
-- A colour in Custom goes with its own colour beside it: the look's
-- settings (each with Custom after its name), a Tracked Bar's (h, beside
-- its colour in k) and the Debuffs bar's tick count (tickCustom). A custom
-- colour kept beside a named one goes too. Custom with no colour of its
-- own is left out and counted, and so is a colour with nothing in Custom.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, castColour = "custom", castColourCustom = "336699",
        barColour = "green", barColourCustom = "ff8000", warningColour = "custom", warningColourCustom = "abcdef" })
    local P = ns.ProfileShare
    ns.SetBarColour(1234, ns.CUSTOM, "00ff00")
    ns.SetBarColour(5678, "blue")
    ns.BarData("debuff").tickCustom = "cc00cc"
    ns.Bars:SetOption("debuff", "tickColour", ns.CUSTOM)
    local setup = H.SetupNow(ns)
    local text = P.Export()
    local shared = P.Read(text)
    local look, debuff = shared.setup.look, shared.setup.bars.debuff
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " | " .. look.castColour .. " " .. look.castColourCustom .. " " .. look.barColour
        .. " " .. look.barColourCustom .. " " .. look.warningColour .. " " .. look.warningColourCustom .. " | " .. H.Text(shared.setup.colours)
        .. " " .. H.Text(shared.setup.custom) .. " | " .. debuff.tickColour .. " " .. debuff.tickCustom,
        '|0 | custom 336699 green ff8000 custom abcdef | {[1234]="custom",[5678]="blue"} {[1234]="00ff00"} | custom cc00cc',
        "shared: each Custom with its own colour, and one kept beside a named colour")
    -- Another account takes all of it, and shares the very same string.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns2.ProfileShare.Import("Custom", ns2.ProfileShare.Read(text), true)
    Equal(H.SetupNow(ns2) == setup, true, "imported: the look, the bars' and the Tracked Bars' colours the same")
    local cast = ns2.CastBar:CastColour()
    Equal(ns2.ColourKey("castColour") .. " " .. ns2.ColourKey("barColour") .. " " .. ns2.BarColourFor(1234) .. " "
        .. ns2.CountColourKey(ns2.BarData("debuff")) .. " " .. ("%.1f,%.1f,%.1f"):format(cast[1], cast[2], cast[3]),
        "#336699 green #00ff00 #cc00cc 0.2,0.4,0.6", "each in its custom colour")
    -- Custom with no colour of its own, a colour for a bar not in Custom,
    -- or a colour that isn't six hex digits: left out, and counted.
    local function Lists() return { cd = {}, util = {}, buff = {}, debuff = {} } end
    local odd = P.Read(H.String({ l = Lists(), g = { s = { castColour = "custom", swingColour = "custom", swingColourCustom = "#12345",
        pullColour = "custom", pullColourCustom = "a1b2c3" }, b = { debuff = { tickColour = "custom" } }, l = {},
        k = { [11] = "custom", [12] = "custom", [13] = "blue" }, h = { [12] = "0000ff", [13] = "ff0000", [14] = "00ff00" } } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " | " .. H.Text(odd.setup.look) .. " | " .. H.Text(odd.setup.bars.debuff) .. " | "
        .. H.Text(odd.setup.colours) .. " " .. H.Text(odd.setup.custom),
        '|7 | {["pullColour"]="custom",["pullColourCustom"]="a1b2c3"} | {} | {[12]="custom",[13]="blue"} {[12]="0000ff"}',
        "Custom only with its own colour: the rest left out, and counted")
    -- A string from before Custom reads as it did.
    local before = P.Read(H.String({ a = "1.8.2", l = Lists(), g = { s = { castColour = "blue" }, b = {}, l = {}, k = { [11] = "green" } } }))
    Equal(H.Sane(ns, before) .. "|" .. before.skipped .. " " .. H.Text(before.setup.custom), "|0 {}", "a string from before reads as it did")
    -- The checks: Custom is a choice every colour takes, its colour six
    -- hex digits as kept, or none.
    local checks = {}
    for _, value in ipairs({ "abcdef", "", "ABCDEF", "#abcdef", "abcde", 123456, true }) do
        checks[#checks + 1] = tostring(ns.Valid("castColourCustom", value)) .. "/" .. tostring(P.BAR_CHECKS.tickCustom(value))
    end
    Equal(table.concat(checks, " ") .. " | " .. tostring(ns.Valid("castColour", "custom")) .. " " .. tostring(ns.Valid("barColour", "custom"))
        .. " " .. tostring(P.BAR_CHECKS.tickColour("custom")) .. " " .. tostring(ns.Valid("accent", "custom")),
        "true/true true/true false/false false/false false/false false/false false/false | true true true false",
        "six hex digits in lower case, or none; Custom a choice of every colour but the window's accent")
end

-- Icon details, shared ---------------------------------------------------------------------------
-- The icons' style (square or like Blizzard's), the swipe's colour and see-through, the countdown's size, colour, spot and
-- text (Timer text), and the edge line go with the look, each where it differs from the
-- default (Custom with its own colour beside it); another account takes
-- them, on its icons too, and shares the very same string. Odd values are
-- left out and counted, and a string from before them reads as it did.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, swipeColour = "custom", swipeColourCustom = "112233",
        swipeSeeThrough = 55, countdownSize = 130, countdownColour = "gold", countdownSpot = "TOPRIGHT", countdownFormat = "minutes",
        countdownOutline = "thin", swipeEdge = true, edgeColour = "purple", iconStyle = "blizzard", bigStacks = true,
        timeAll = true, timeAllFirst = 20, timeAllSecond = 8, timeAllAbove = "green", timeAllMiddle = "#123456", timeAllLast = "purple",
        countdownDecimals = 3, bars = { cd = { spells = { "Moonfire" } } } })
    local P = ns.ProfileShare
    local setup = H.SetupNow(ns)
    local text = P.Export()
    local shared = P.Read(text)
    local look, kept = shared.setup.look, {}
    for _, key in ipairs(ns.ICON_DETAILS) do kept[#kept + 1] = tostring(look[key]) end
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " | " .. table.concat(kept, " ") .. " " .. tostring(look.swipeColourCustom) .. " "
        .. tostring(look.countdownColourCustom), "|0 | custom 55 130 gold TOPRIGHT minutes thin true purple blizzard true"
        .. " true 20 8 green #123456 purple 3 112233 nil",
        "shared: every detail unlike the default, Custom with its own colour, nothing left out")
    -- Blizzard's icons go short (I = "b"), so a full profile drawn like
    -- Blizzard's still fits one Discord message (the full profile's check);
    -- spelled out in full they read the same.
    local function Raw(shareText)
        local letters, bits, out = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", {}, {}
        for c in (shareText:sub(7):gsub("=", "")):gmatch(".") do
            local n = letters:find(c, 1, true) - 1
            for b = 5, 0, -1 do bits[#bits + 1] = math.floor(n / 2 ^ b) % 2 end
        end
        for i = 1, #bits - 7, 8 do
            local n = 0
            for b = 0, 7 do n = n * 2 + bits[i + b] end
            out[#out + 1] = string.char(n)
        end
        return table.concat(out)
    end
    local raw = Raw(text)
    local long = P.Read(H.String({ l = { cd = {}, util = {}, buff = {}, debuff = {} }, g = { s = { iconStyle = "blizzard" }, b = {}, l = {} } }))
    Equal(tostring(raw:find("S1:IS1:b", 1, true) ~= nil) .. " " .. tostring(raw:find("iconStyle", 1, true)) .. " " .. long.skipped .. " "
        .. tostring(long.setup.look.iconStyle), "true nil 0 blizzard",
        "Blizzard's icons written short, with no iconStyle in the string; spelled out in full, read the same")
    -- Another account takes all of it, on its icons too, and shares the same string.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true, bars = { cd = { spells = { "Wrath" } } } })
    ns2.ProfileShare.Import("Details", ns2.ProfileShare.Read(text), true)
    local cooldown = ns2.Bars:Get("cd").icons[1].cooldown
    local swipe, edge = S[cooldown].last.SetSwipeColor, S[cooldown].last.SetEdgeColor
    Equal(tostring(H.SetupNow(ns2) == setup) .. " " .. tostring(ns2.ProfileShare.Export() == text) .. " | "
        .. ("%.3f,%.3f,%.3f,%g"):format(swipe[1], swipe[2], swipe[3], swipe[4]) .. " " .. tostring(Last(cooldown, "SetDrawEdge")) .. " "
        .. ("%.2f,%.2f,%.2f"):format(edge[1], edge[2], edge[3]) .. " " .. tostring(Last(cooldown, "SetCountdownFont")),
        "true true | 0.067,0.133,0.200,0.45 true 0.60,0.43,0.91 FECMCountdown23thin",
        "imported: the same look and string, and its icons in the details at once")
    Equal(ns2.Get("countdownFormat"), "minutes", "and minutes then seconds with it")
    local art = ns2.Bars:Get("cd").icons[1].texture
    Equal(ns2.Get("iconStyle") .. " " .. #(S[art].masks or {}) .. " " .. tostring(Last(cooldown, "SetSwipeTexture")),
        "blizzard 1 Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe", "and its icons drawn like Blizzard's at once")
    -- Odd values left out and counted; a string from before them reads as it did.
    local function Lists() return { cd = {}, util = {}, buff = {}, debuff = {} } end
    local odd = P.Read(H.String({ l = Lists(), g = { s = { swipeColour = "custom", swipeSeeThrough = 120, countdownSize = 40,
        countdownColour = "pink", countdownSpot = "MIDDLE", swipeEdge = "yes", edgeColour = "gold", countdownColourCustom = "#00ff00",
        countdownFormat = "hours", iconStyle = "round", I = "round" }, b = {}, l = {} } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " | " .. H.Text(odd.setup.look), "|11 | {}", "odd details: all left out, and counted")
    local before = P.Read(H.String({ a = "1.8.2", l = Lists(), g = { s = { iconBorder = "icon" }, b = {}, l = {} } }))
    Equal(H.Sane(ns, before) .. "|" .. before.skipped .. " " .. tostring(before.setup.look.swipeColour) .. " "
        .. tostring(before.setup.look.iconStyle), "|0 nil nil", "a string from before reads as it did, its icons square")
end

-- Percent (no sign), shared ------------------------------------------------------------------------
-- A spot of the display's text showing the percent with no % sign goes with
-- the look like the other formats; another account takes it and shares the
-- same string. A string from before it reads as it did.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, prdPowerAt = "sides", prdPowerRight = "bare" })
    local text = ns.ProfileShare.Export()
    local shared = ns.ProfileShare.Read(text)
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns2.ProfileShare.Import("Bare", ns2.ProfileShare.Read(text), true)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " | " .. tostring(shared.setup.look.prdPowerRight) .. " " .. ns2.Get("prdPowerRight")
        .. " " .. tostring(ns2.ProfileShare.Export() == text), "|0 | bare bare true",
        "shared: Percent (no sign) with the look, taken by another account, the same string back")
end

-- Incoming heals and Absorbs, shared ---------------------------------------------------------------
-- The health bar's ends showing heals and shields go with the look like the
-- other formats; another account takes them and shares the same string. A
-- string with them in the health bar's middle or on another bar has them
-- left out and counted (as an older version counts these), and one from
-- before them reads as it did.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, prdHealthAt = "sides", prdHealthLeft = "heals",
        prdHealthRight = "absorbs" })
    local P = ns.ProfileShare
    local text = P.Export()
    local shared = P.Read(text)
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns2.ProfileShare.Import("Heals", ns2.ProfileShare.Read(text), true)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " | " .. tostring(shared.setup.look.prdHealthLeft) .. " "
        .. tostring(shared.setup.look.prdHealthRight) .. " " .. ns2.Get("prdHealthLeft") .. " " .. ns2.Get("prdHealthRight") .. " "
        .. tostring(ns2.ProfileShare.Export() == text), "|0 | heals absorbs heals absorbs true",
        "shared: Incoming heals and Absorbs with the look, taken by another account, the same string back")
    local function Lists() return { cd = {}, util = {}, buff = {}, debuff = {} } end
    local odd = P.Read(H.String({ l = Lists(), g = { s = { prdHealthCentre = "heals", prdPowerLeft = "absorbs",
        prdExtraRight = "heals", prdEnergyLeft = "absorbs", prdHealthRight = "heals" }, b = {}, l = {} } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " | " .. H.Text(odd.setup.look), '|4 | {["prdHealthRight"]="heals"}',
        "anywhere but the health bar's ends: left out and counted")
    local before = P.Read(H.String({ a = "1.9.1", l = Lists(), g = { s = { prdHealthAt = "sides", prdHealthLeft = "value" }, b = {}, l = {} } }))
    Equal(H.Sane(ns, before) .. "|" .. before.skipped .. " " .. tostring(before.setup.look.prdHealthLeft), "|0 value",
        "a string from before them reads as it did")
end

-- Block and Colour fade, shared ------------------------------------------------------------------
-- The fourth design and Colour fade go with the look like the rest of it;
-- another account takes both and shares the very same string. A string
-- from before them keeps its own design and leaves the fade off, and odd
-- values are left out and counted.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, barStyle = "block", colourFade = true })
    local P = ns.ProfileShare
    local setup = H.SetupNow(ns)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Sane(ns, shared) .. "|" .. shared.skipped .. " | " .. tostring(shared.setup.look.barStyle) .. " "
        .. tostring(shared.setup.look.colourFade), "|0 | block true", "shared: Block and Colour fade with the look, nothing left out")
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns2.ProfileShare.Import("Blocky", ns2.ProfileShare.Read(text), true)
    Equal(ns2.Get("barStyle") .. " " .. tostring(ns2.Get("colourFade")) .. " " .. tostring(H.SetupNow(ns2) == setup) .. " "
        .. tostring(ns2.ProfileShare.Export() == text), "block true true true",
        "imported: Block and Colour fade on another account, which shares the very same string")
    local function Lists() return { cd = {}, util = {}, buff = {}, debuff = {} } end
    local before = ns2.ProfileShare.Read(H.String({ a = "1.8.2", l = Lists(), g = { s = { barStyle = "outline" }, b = {}, l = {} } }))
    ns2.ProfileShare.Import("Plain", before, true)
    Equal(ns2.Get("barStyle") .. " " .. tostring(ns2.Get("colourFade")), "outline false",
        "a string from before them: its own design, and the fade off")
    local odd = P.Read(H.String({ l = Lists(), g = { s = { barStyle = "blocky", colourFade = "yes" }, b = {}, l = {} } }))
    Equal(H.Sane(ns, odd) .. "|" .. odd.skipped .. " | " .. H.Text(odd.setup.look), "|2 | {}", "odd values: left out, and counted")
end

-- Main hand enchant and Off hand enchant, shared ---------------------------------------------------
-- Their keys ("hand:main", "hand:off") go in a string like any entry's, with
-- their Only when missing and Warn at, and come back on another account,
-- for every class. Any other "hand:" key is left out and counted. (A version
-- before them keeps the two as names it doesn't know, shown for no one:
-- Tools/TestBars.lua.)
do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    for _, entry in ipairs({ "hand:main", "hand:off", "Thorns" }) do table.insert(ns.ActiveList("buff"), entry) end
    B:Changed()
    B:SetOnlyWhenMissing("buff", "hand:off", true)
    B:SetWarnAt("buff", "hand:main", 600)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(table.concat(shared.lists.buff, ",") .. " | " .. H.Text(shared.only) .. " | " .. H.Text(shared.warns) .. " | "
        .. shared.skipped .. " | " .. H.Sane(ns, shared) .. "|", 'hand:main,hand:off,Thorns | {["buff"]={["hand:off"]=true}} | '
        .. '{["buff"]={["hand:main"]=600}} | 0 | |', "both hands in the string, with Only when missing and Warn at")
    local odd = P.Read(H.String({ l = { cd = {}, util = {}, buff = { "hand:main", "hand:ranged", "hand:", "hand:MAIN", "hand:off" },
        debuff = {} } }))
    Equal(table.concat(odd.lists.buff, ",") .. " | " .. odd.skipped .. " | " .. H.Sane(ns, odd) .. "|", "hand:main,hand:off | 3 | |",
        "any other hand key left out, and counted")
    -- An edited string with a hand on a cooldown bar, Debuffs or a form's
    -- list: left out there (a spell icon with no spell), and counted.
    local wrong = P.Read(H.String({ l = { cd = { "hand:main", "Moonfire" }, util = { "hand:off" }, buff = { "hand:off" },
        debuff = { "hand:main" } }, f = { [5] = { cd = { "hand:main", "Maul" }, util = { "hand:off" } } } }))
    Equal(table.concat(wrong.lists.cd, ",") .. " | " .. table.concat(wrong.lists.util, ",") .. " | " .. table.concat(wrong.lists.buff, ",")
        .. " | " .. table.concat(wrong.lists.debuff, ",") .. " | " .. table.concat(wrong.forms[5] and wrong.forms[5].cd or {}, ",")
        .. " | " .. tostring(wrong.forms[5] and #wrong.forms[5].util) .. " | " .. wrong.skipped .. " | " .. H.Sane(ns, wrong) .. "|",
        "Moonfire |  | hand:off |  | Maul | 0 | 5 | |", "a hand on Cooldowns, Utility, Debuffs or a form's list: left out, and counted")
    -- Another account, a warlock: the same entries, on his Buffs bar.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    _G.UnitClass = function() return "Warlock", "WARLOCK" end
    local ok, done = H.Trap(ns2.ProfileShare.Import, "Hands", ns2.ProfileShare.Read(text), false)
    Equal(tostring(ok and done) .. " | " .. table.concat(ns2.BarData("buff").spells, ",") .. " | " .. table.concat((ns2.Bars:Mine("buff")), ",")
        .. " | " .. tostring(ns2.Bars:OnlyWhenMissing("buff", "hand:off")) .. " " .. tostring(ns2.Bars:WarnAt("buff", "hand:main")),
        "true | hand:main,hand:off,Thorns | hand:main,hand:off,Thorns | true 600", "imported on a warlock: both hands his too, as they were")
    Equal(ns2.ProfileShare.Export(), text, "and shared back as the very same string")
end

-- Trinket 1 and Trinket 2, shared ------------------------------------------------------------------
-- Their keys ("trinket:1", "trinket:2") go in a string like the hands', with
-- their Only when missing and Warn at, and come back on another account,
-- for every class. Any other "trinket:" key is left out and counted, and so
-- is one on a cooldown bar, Debuffs or a form's list (a spell icon with no
-- spell). (A version before them keeps the two as names it doesn't know,
-- shown for no one.)
do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P, B = ns.ProfileShare, ns.Bars
    for _, entry in ipairs({ "trinket:1", "trinket:2", "Thorns" }) do table.insert(ns.ActiveList("buff"), entry) end
    B:Changed()
    B:SetOnlyWhenMissing("buff", "trinket:2", true)
    B:SetWarnAt("buff", "trinket:1", 10)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(table.concat(shared.lists.buff, ",") .. " | " .. H.Text(shared.only) .. " | " .. H.Text(shared.warns) .. " | "
        .. shared.skipped .. " | " .. H.Sane(ns, shared) .. "|", 'trinket:1,trinket:2,Thorns | {["buff"]={["trinket:2"]=true}} | '
        .. '{["buff"]={["trinket:1"]=10}} | 0 | |', "both trinkets in the string, with Only when missing and Warn at")
    local odd = P.Read(H.String({ l = { cd = {}, util = {}, buff = { "trinket:1", "trinket:3", "trinket:", "trinket:01", "trinket:2" },
        debuff = {} } }))
    Equal(table.concat(odd.lists.buff, ",") .. " | " .. odd.skipped .. " | " .. H.Sane(ns, odd) .. "|", "trinket:1,trinket:2 | 3 | |",
        "any other trinket key left out, and counted")
    local wrong = P.Read(H.String({ l = { cd = { "trinket:1", "Moonfire" }, util = { "trinket:2" }, buff = { "trinket:2" },
        debuff = { "trinket:1" } }, f = { [5] = { cd = { "trinket:1", "Maul" }, util = { "trinket:2" } } } }))
    Equal(table.concat(wrong.lists.cd, ",") .. " | " .. table.concat(wrong.lists.util, ",") .. " | " .. table.concat(wrong.lists.buff, ",")
        .. " | " .. table.concat(wrong.lists.debuff, ",") .. " | " .. table.concat(wrong.forms[5] and wrong.forms[5].cd or {}, ",")
        .. " | " .. tostring(wrong.forms[5] and #wrong.forms[5].util) .. " | " .. wrong.skipped .. " | " .. H.Sane(ns, wrong) .. "|",
        "Moonfire |  | trinket:2 |  | Maul | 0 | 5 | |", "a trinket on Cooldowns, Utility, Debuffs or a form's list: left out, and counted")
    -- Another account, a warrior: the same entries, on his Buffs bar.
    character = { guid = "Player-1-0078", name = "Brann", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    _G.UnitClass = function() return "Warrior", "WARRIOR" end
    local ok, done = H.Trap(ns2.ProfileShare.Import, "Trinkets", ns2.ProfileShare.Read(text), false)
    Equal(tostring(ok and done) .. " | " .. table.concat(ns2.BarData("buff").spells, ",") .. " | "
        .. table.concat((ns2.Bars:Mine("buff")), ",") .. " | " .. tostring(ns2.Bars:OnlyWhenMissing("buff", "trinket:2")) .. " "
        .. tostring(ns2.Bars:WarnAt("buff", "trinket:1")),
        "true | trinket:1,trinket:2,Thorns | trinket:1,trinket:2,Thorns | true 10", "imported on a warrior: both trinkets his too, as they were")
    Equal(ns2.ProfileShare.Export(), text, "and shared back as the very same string")
end

-- The Cooldown pulse's procs, shared ------------------------------------------------------------------
-- A proc ticked to pulse, and one switched to Long, go in a string by key
-- ("proc:" and its buff's ID, the same in every language) and come back on
-- another account. A key for a proc no class has, or not written as one,
-- is left out and counted; a proc's key on a bar's list is left out too
-- (a spell icon with no spell). Procs too itself is never in the look: it
-- switches a part on (ns.SHARE_PARTS).
do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, pulse = true, pulseProcs = true })
    local P = ns.ProfileShare
    ns.SetPulsePick("proc:16870", true)
    ns.SetPulseStyle("proc:16870", "long")
    -- A mage's, ticked in a profile a druid shares: any class's proc reads.
    ns.SetPulsePick("proc:400589", true)
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Text(shared.pick) .. " | " .. H.Text(shared.style) .. " | " .. shared.skipped .. " | " .. tostring(shared.setup.look.pulseProcs)
        .. " | " .. H.Sane(ns, shared) .. "|", '{["proc:16870"]=true,["proc:400589"]=true} | {["proc:16870"]="long"} | 0 | nil | |',
        "a proc's tick and Long in the string by its key, Procs too left out")
    local odd = P.Read(H.String({ l = { cd = { "Moonfire", "proc:16870" }, util = {}, buff = { "proc:16870", "Thorns" }, debuff = {} },
        p = { ["proc:16870"] = true, ["proc:1326083"] = true, ["proc:99"] = true, ["proc:"] = true, ["proc:016870"] = true,
            ["proc:16870x"] = true, ["proc:abc"] = true },
        q = { ["proc:16870"] = "long", ["proc:99"] = "long" } }))
    Equal(H.Text(odd.pick) .. " | " .. H.Text(odd.style) .. " | " .. table.concat(odd.lists.cd, ",") .. " | "
        .. table.concat(odd.lists.buff, ",") .. " | " .. odd.skipped .. " | " .. H.Sane(ns, odd) .. "|",
        '{["proc:16870"]=true} | {["proc:16870"]="long"} | Moonfire | Thorns | 9 | |',
        "only a proc's own key read: not its second buff's, one no class has, nor one written another way; none on a bar; each counted")
    -- Another account, a mage: the same ticks and Long, and his proc rows show them.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, pulse = true, pulseProcs = true })
    _G.UnitClass = function() return "Mage", "MAGE" end
    local ok, done = H.Trap(ns2.ProfileShare.Import, "Procs", ns2.ProfileShare.Read(text), false)
    local rows = {}
    for _, entry in ipairs(ns2.Pulse:Procs()) do rows[#rows + 1] = entry.name .. " " .. tostring(entry.on) .. " " .. entry.style end
    Equal(tostring(ok and done) .. " | " .. table.concat(rows, ", ") .. " | " .. tostring(ns2.PulsePicks()["proc:16870"]),
        "true | Clearcasting false quick, Fingers of Frost false quick, Heating Up false quick, Missile Barrage true quick | true",
        "imported on a mage: Missile Barrage ticked; the druid's Clearcasting kept by its key, not the mage's own")
    Equal(ns2.ProfileShare.Export(), text, "and shared back as the very same string")
end

-- The parts it has on, in strings ------------------------------------------------------------------
-- Every part on goes with the look and layout (o), a letter each. Imported
-- with its look ticked, each one off for you is switched on: named in the
-- question first, counted in the line after (short enough for the footer);
-- nothing of yours is turned off. The pulse and its procs aren't switched on
-- while they run in the other addon, nor procs the game can't show; a part
-- your class doesn't use comes on unnamed. Without the look nothing
-- switches. Only letters this version knows are read; a part on by default
-- (the look on Blizzard's bars) never goes in a string. The cast bar's tick
-- sound goes with the look, as the pulse's sounds do.

do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, prdCombo = true, swingTimer = true, keybinds = true,
        castTickSound = "bell", skin = false })
    local P = ns.ProfileShare
    local order, letters = {}, {}
    for _, part in ipairs(ns.SHARE_PARTS) do
        order[#order + 1] = part.key .. "=" .. part.code
        letters[part.code] = (letters[part.code] or 0) + 1
    end
    local twice = {}
    for code, count in pairs(letters) do
        if count > 1 or #code ~= 1 then twice[#twice + 1] = code end
    end
    Equal(table.concat(order, " ") .. " |" .. table.concat(twice, " "), H.PARTS .. " |",
        "every part a string can switch on, in order, each its own single letter")
    local text = P.Export()
    local shared = P.Read(text)
    Equal(H.Text(shared.setup.parts) .. " | " .. shared.skipped .. " | " .. H.Sane(ns, shared) .. "| " .. shared.setup.look.castTickSound,
        '{["keybinds"]=true,["prdCombo"]=true,["swingTimer"]=true,["useBars"]=true} | 0 | | bell',
        "the parts you have on go in the string, those off and the looks on by default don't; the tick sound goes with the look")
    Equal(P.Describe(shared), "Holds 0 bar entries, with its look and layout.", "said as before")

    -- Another account: with its look, what's off there comes on; nothing goes off.
    character = { guid = "Player-1-0077", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, prdSkin = false, skin = false, castTickSound = "chime", pulse = true })
    local keyed = 0
    local update = ns2.Keybinds.Update
    ns2.Keybinds.Update = function(...)
        keyed = keyed + 1
        return update(...)
    end
    _G.UnitClass = function() return "Rogue", "ROGUE" end
    Equal(ns2.ProfileShare.LookQuestion(ns2.ProfileShare.Read(text)), "Your bar sizes, spots, layout and look change to the shared ones,"
        .. " on every character. It also turns on Combo points, Keybinds on icons and Swing timer. Your own bars come on in place of"
        .. " Blizzard's Cooldown Manager, which turns off (reload after). To keep a copy of yours, Share it first.",
        "the question names each part it switches on, and says Blizzard's Cooldown Manager goes off as your bars come on")
    local ok, message = ns2.ProfileShare.Import("Parts", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ok) .. " " .. message, "true Imported Parts with its look and layout, and switched to it. Also turned on 4 of its"
        .. " settings. Reload to finish.", "imported with its look: the parts counted, and a reload asked for (your bars came on)")
    local now = {}
    for _, key in ipairs({ "useBars", "skin", "prdSkin", "prdCombo", "keybinds", "swingTimer", "castTickSound", "pulse", "castBar" }) do
        now[#now + 1] = key .. "=" .. tostring(ns2.Get(key))
    end
    Equal(table.concat(now, " ") .. " | " .. keyed, "useBars=true skin=false prdSkin=false prdCombo=true keybinds=true swingTimer=true"
        .. " castTickSound=bell pulse=true castBar=false | 1",
        "on as shared; the looks you turned off stay off, the tick sound is the look's, your pulse stays on; keys read again")
    Equal(#ns2.ProfileShare.WouldTurnOn(ns2.ProfileShare.Read(text)) .. " | " .. ns2.ProfileShare.LookQuestion(ns2.ProfileShare.Read(text)),
        "0 | Your bar sizes, spots, layout and look change to the shared ones, on every character. To keep a copy of yours, Share it first.",
        "the same string again: nothing left to switch on, and the question says none")
    Equal(H.Text(ns2.ProfileShare.Read(ns2.ProfileShare.Export()).setup.parts), '{["keybinds"]=true,["prdCombo"]=true,["pulse"]=true,'
        .. '["swingTimer"]=true,["useBars"]=true}', "shared back: its parts and your own pulse")

    -- A third: without its look, nothing switches.
    character = { guid = "Player-1-0088", name = "Tam", realm = "Zephras" }
    local ns3 = Start({ notesSeen = "dev", helpSeen = true })
    ok, message = ns3.ProfileShare.Import("Lists only", ns3.ProfileShare.Read(text), false)
    Equal(tostring(ok) .. " " .. tostring(ns3.Get("prdCombo")) .. " " .. tostring(ns3.Get("swingTimer")) .. " " .. ns3.Get("castTickSound")
        .. " | " .. message, "true false false none | Imported Lists only, and switched to it. Your bars are off: tick Use my bars on General.",
        "unticked: no part switches")

    -- Only letters this version knows; the rest left out and counted.
    local function Lists() return { cd = {}, util = {}, buff = {}, debuff = {} } end
    local odd = P.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {}, o = "cpZ1 c?" } }))
    Equal(H.Text(odd.setup.parts) .. " | " .. odd.skipped .. " | " .. H.Sane(ns, odd) .. "|", '{["prdCombo"]=true,["pulse"]=true} | 4 | |',
        "only letters it knows, one twice still once; a capital, a digit, a space and a mark left out, each counted")
    local map = P.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {}, o = { prdCombo = true } } }))
    local long = P.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {}, o = ("c"):rep(65) } }))
    local empty = P.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {}, o = "" } }))
    local old = P.Read(H.String({ a = "1.9.0", l = Lists(), g = { s = {}, b = {}, l = {}, k = {} } }))
    Equal(H.Text(map.setup.parts) .. " " .. map.skipped .. " | " .. H.Text(long.setup.parts) .. " " .. long.skipped .. " | "
        .. H.Text(empty.setup.parts) .. " " .. empty.skipped .. " | " .. H.Text(old.setup.parts) .. " " .. old.skipped,
        "{} 1 | {} 1 | {} 0 | {} 0", "not letters, or too many: left out and counted; none, or a string from before them: no parts")

    -- The pulse running in the other addon: neither it nor its procs switched
    -- on here. A preset's Undo goes (it would switch off what came on).
    character = { guid = "Player-1-0099", name = "Vel", realm = "Zephras" }
    local ns4 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ns4.Pulse.Elsewhere = function() return "Forever Enhanced Cooldown Pulse" end
    ns4.ProfileShare.ApplyLook("clean", { cast = true })
    local undoBefore = ns4.ProfileShare.CanUndoLook()
    local elsewhere = ns4.ProfileShare.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {}, o = "pqbsu" } }))
    ok, message = ns4.ProfileShare.Import("Elsewhere", elsewhere, true)
    Equal(elsewhere.skipped .. " " .. tostring(ok) .. " " .. tostring(ns4.Get("pulse")) .. " " .. tostring(ns4.Get("pulseProcs")) .. " "
        .. tostring(ns4.Get("castBar")) .. " " .. tostring(ns4.Get("swingTimer")) .. " " .. tostring(undoBefore) .. " "
        .. tostring(ns4.ProfileShare.CanUndoLook()) .. " | " .. message, "0 true false false true true true false | Imported Elsewhere with"
        .. " its look and layout, and switched to it. Also turned on 1 of its settings.",
        "the pulse and its procs left to the other addon; the cast bar already on from the preset; the swing timer on, counted; Undo gone")

    -- A mage: combo points and the druid's energy bar come on (every
    -- character's) but aren't named; proc pulses the game can't show stay off.
    character = { guid = "Player-1-0101", name = "Mira", realm = "Zephras" }
    local ns6 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    _G.UnitClass = function() return "Mage", "MAGE" end
    ns6.Pulse.CanProcs = function() return false end
    local mage = ns6.ProfileShare.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {}, o = "ceq" } }))
    local asked = ns6.ProfileShare.LookQuestion(mage)
    ok, message = ns6.ProfileShare.Import("Mage", mage, true)
    Equal(tostring(ok) .. " " .. tostring(ns6.Get("prdCombo")) .. " " .. tostring(ns6.Get("prdEnergy")) .. " " .. tostring(ns6.Get("pulseProcs"))
        .. " | " .. asked .. " | " .. message, "true true true false | Your bar sizes, spots, layout and look change to the shared ones, on"
        .. " every character. To keep a copy of yours, Share it first. | Imported Mage with its look and layout, and switched to it.",
        "on for the account, named for no one who can't use them; proc pulses the game can't show left off")

    -- Every part at once, a druid with the longest name: each named in the
    -- question (none marked experimental); the line after still fits the
    -- footer's two lines (560 wide, at most 5.6 a letter).
    character = { guid = "Player-1-0102", name = "Bram", realm = "Zephras" }
    local ns7 = Start({ notesSeen = "dev", helpSeen = true })
    _G.UnitClass = function() return "Druid", "DRUID" end
    local all = ns7.ProfileShare.Read(H.String({ l = Lists(), g = { s = {}, b = {}, l = {}, k = {}, o = "ucetkgbshmlrwopq" } }))
    asked = ns7.ProfileShare.LookQuestion(all)
    ok, message = ns7.ProfileShare.Import(("N"):rep(ns7.PROFILE_MAX), all, true)
    local _, experimental = asked:gsub("experimental", "")
    Equal(tostring(ok) .. " " .. experimental .. " " .. tostring(#message * 5.6 <= 2 * 560) .. " | " .. asked,
        "true 0 true | Your bar sizes, spots, layout and look change to the shared ones, on every character. It also turns on Combo"
        .. " points, Energy bar in other forms, Health and power text, Keybinds on icons, Key press glow, Cast bar, Swing timer, Crafting"
        .. " batch time, Cast bar tick marks, Cast bar latency, Pull countdown, Raid warnings, Boss cast"
        .. " bars, Cooldown pulse and Proc pulses. Your own bars come on in place of Blizzard's Cooldown"
        .. " Manager, which turns off (reload after). To keep a copy of yours, Share it first.",
        "all sixteen named before (Key press glow too), none marked experimental; the line after fits the footer ("
            .. #message .. " letters)")
    -- In a fight nothing switches (an import is refused there).
    character = { guid = "Player-1-0100", name = "Pell", realm = "Zephras" }
    local ns5 = Start({ notesSeen = "dev", helpSeen = true })
    lockdown = true
    ok = ns5.ProfileShare.Import("Fight", ns5.ProfileShare.Read(text), true)
    lockdown = false
    Equal(tostring(ok) .. " " .. tostring(ns5.Get("prdCombo")) .. " " .. tostring(ns5.Get("useBars")), "false false false",
        "refused in a fight: no part switched")
    Equal(#printed, 0, "no errors")
end

-- Key press glow in a string: a part, as Keybinds on icons is ------------------------------------------
-- (Squirt's yes, 15 Nov 2026.) Off by default, so a string only carries it
-- ticked, as its letter g. With the look it comes on for another account,
-- named in the question, your action bars read again for it; without the
-- look it stays as it was. A string without it (made before it, or by
-- someone with it off) never changes yours, on or off. An older FECM leaves
-- the letter out and counts it, as any letter it doesn't know (above).

do
    local function Lists() return { cd = {}, util = {}, buff = {}, debuff = {} } end
    character = { guid = "Player-1-0201", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true, keybinds = true, keyPressGlow = true })
    local P = ns.ProfileShare
    local text = P.Export()
    local shared = P.Read(text)
    local saved = ForeverEnhancedCooldownManagerDB
    Equal(H.Text(shared.setup.parts) .. " | " .. shared.skipped .. " | " .. H.Sane(ns, shared) .. "|",
        '{["keyPressGlow"]=true,["keybinds"]=true,["useBars"]=true} | 0 | |', "ticked: it goes in the string beside the keybinds")
    local off = Start({ notesSeen = "dev", helpSeen = true, useBars = true, keybinds = true })
    local plain = off.ProfileShare.Read(off.ProfileShare.Export())
    Equal(H.Text(plain.setup.parts) .. " " .. tostring(saved.keyPressGlow) .. " " .. tostring(off.Get("keyPressGlow")),
        '{["keybinds"]=true,["useBars"]=true} true false', "off (the default): not in the string")

    -- Another account: with the look it comes on, named, its keys read again.
    character = { guid = "Player-1-0202", name = "Kess", realm = "Zephras" }
    local ns2 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local keyed = 0
    local update = ns2.Keybinds.Update
    ns2.Keybinds.Update = function(...)
        keyed = keyed + 1
        return update(...)
    end
    local asked = ns2.ProfileShare.LookQuestion(ns2.ProfileShare.Read(text))
    local ok, message = ns2.ProfileShare.Import("Pressed", ns2.ProfileShare.Read(text), true)
    Equal(tostring(ok) .. " " .. tostring(ns2.Get("keyPressGlow")) .. " " .. tostring(ns2.Get("keybinds")) .. " " .. keyed .. " | "
        .. asked .. " | " .. message, "true true true 1 | Your bar sizes, spots, layout and look change to the shared ones, on every"
        .. " character. It also turns on Keybinds on icons and Key press glow. To keep a copy of yours, Share it first. | Imported"
        .. " Pressed with its look and layout, and switched to it. Also turned on 2 of its settings.",
        "with its look: on, named in the question and counted after, your action bars read again once")
    Equal(H.Text(ns2.ProfileShare.Read(ns2.ProfileShare.Export()).setup.parts),
        '{["keyPressGlow"]=true,["keybinds"]=true,["useBars"]=true}', "and shared back the same")

    -- Without its look: nothing switches.
    character = { guid = "Player-1-0203", name = "Tam", realm = "Zephras" }
    local ns3 = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    ok = ns3.ProfileShare.Import("Lists only", ns3.ProfileShare.Read(text), false)
    Equal(tostring(ok) .. " " .. tostring(ns3.Get("keyPressGlow")), "true false", "unticked: it stays off")

    -- A string without it, from before it (no version letter g) or with it
    -- off: yours stays as it is, with the look and without, on or off.
    local before = H.String({ a = "1.10.13", l = Lists(), g = { s = {}, b = {}, l = {}, k = {}, o = "uk" } })
    local kept = {}
    for _, mine in ipairs({ true, false }) do
        for _, look in ipairs({ true, false }) do
            character = { guid = "Player-1-02" .. (mine and "1" or "2") .. (look and "1" or "2"), name = "Vel", realm = "Zephras" }
            local nsK = Start({ notesSeen = "dev", helpSeen = true, useBars = true, keyPressGlow = mine })
            local read = nsK.ProfileShare.Read(before)
            ok = nsK.ProfileShare.Import("Old", read, look)
            kept[#kept + 1] = tostring(ok) .. " " .. tostring(read.setup.parts.keyPressGlow) .. " " .. read.skipped .. " "
                .. tostring(nsK.Get("keyPressGlow"))
        end
    end
    Equal(table.concat(kept, " | "), "true nil 0 true | true nil 0 true | true nil 0 false | true nil 0 false",
        "an old string: nothing left out, and Key press glow as you had it (on stays on, off stays off), look or not")
    Equal(#printed, 0, "no errors")
end

-- Potions, shared ----------------------------------------------------------------------------
-- A potion's buff ("potion:" and its item ID) goes in a string on a Buffs
-- bar; a malformed one, or one on any other bar, is left out and counted.
do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local P = ns.ProfileShare
    local read = P.Read(H.String({ l = { cd = { "potion:13455" }, util = {}, buff = { "potion:13455", "potion:", "potion:0", "potion:x" },
        debuff = { "potion:13455" } } }))
    Equal(table.concat(read.lists.buff, ",") .. " | " .. table.concat(read.lists.cd, ",") .. " | " .. table.concat(read.lists.debuff, ",")
        .. " | " .. read.skipped, "potion:13455 |  |  | 5", "a potion on the Buffs bar only, and a malformed key left out")
end

-- Potions you carry, on the Buffs page ----------------------------------------------------------------
-- (Oleg's ask; elixirs and flasks too since 2 Dec 2026.) Each potion,
-- elixir or flask in your bags whose use puts a buff on you is an entry of
-- the Potions section, on its own picture, lit by its use's buff: by the
-- game's filing or by its name. One that only restores (no time in its use's
-- text) isn't, nor a Healing Potion (its family's), nor cloth. A battle and a
-- guardian elixir are an entry each. The section follows your bags. One on a
-- Buffs bar stays once you carry none. A shared string's potion you've never
-- had reads in without a word, and its icon shows only while its buff is on you.
do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local ns = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    local Sp, B = ns.Spells, ns.Bars
    -- Item ID -> { its name, its use's spell, its class and subclass, that spell's text }.
    local ITEMS = {
        [3387] = { "Limited Invulnerability Potion", 3169, 0, 1, "Makes you immune to physical attacks for 6 sec." },
        [13452] = { "Elixir of the Mongoose", 17538, 0, 2, "Increases Agility by 25 and chance to get a critical hit by 2% for 1 hour." },
        [13447] = { "Elixir of the Sages", 17535, 0, 2, "Increases Intellect and Spirit by 18 for 1 hour." },
        [13510] = { "Flask of the Titans", 17626, 0, 3, "Increases the player's maximum health by 1200 for 2 hours." },
        [3825] = { "Elixir of Fortitude", 3593, 0, 0, "Increases the player's maximum health by 120 for 1 hour." },
        [18253] = { "Major Rejuvenation Potion", 22729, 0, 1, "Restores 1440 to 1760 mana and health." },
        [2459] = { "Swiftness Potion", 2379, 0, 1, nil }, -- (its text not loaded yet)
        [4338] = { "Mageweave Cloth", nil, 7, 5, nil },
        [118] = { "Minor Healing Potion", 439, 0, 1, "Restores 70 to 90 health." },
    }
    local getSpell, getInfo = C_Item.GetItemSpell, C_Item.GetItemInfoInstant
    C_Item.GetItemSpell = function(id)
        local item = ITEMS[id]
        if item then return item[2] and item[1], item[2] end
        return getSpell(id)
    end
    C_Item.GetItemInfoInstant = function(id)
        local item = ITEMS[id]
        if item then return id, nil, nil, "", nil, item[3], item[4] end
        return getInfo(id)
    end
    for _, item in pairs(ITEMS) do
        if item[2] then SpellText[item[2]] = item[5] end
    end
    local function Carry(...)
        bagItems = {}
        for i, id in ipairs({ ... }) do
            bagItems[i] = { itemID = id, hyperlink = "|cffffffff|Hitem:" .. id .. "::|h[" .. ITEMS[id][1] .. "]|h|r", iconFileID = 1000 + i }
        end
    end
    -- The Potions section: each entry's key, its buff's IDs and its picture.
    local function Potions()
        Sp:Find("")
        local out = {}
        for _, entry in ipairs(Sp:List()) do
            if entry.line == "Potions" then
                out[#out + 1] = entry.key .. "=" .. table.concat(entry.ids, "/") .. "@" .. tostring(entry.icon) .. ":" .. entry.kind
            end
        end
        return table.concat(out, " ")
    end
    Carry(3387, 13452, 13447, 13510, 3825, 18253, 2459, 4338, 118)
    Sp:Stale()
    Equal(Potions(), "potion:3387=3169@1001:potion potion:13452=17538@1002:potion potion:13447=17535@1003:potion"
        .. " potion:13510=17626@1004:potion potion:3825=3593@1005:potion potion:2459=2379@1007:potion",
        "a potion, both elixirs, a flask and one named Elixir, each on its own picture; the restore-only potion, cloth and Healing Potion left out")
    -- Your bags change with the window open: the section follows them.
    SlashCmdList.FECM("")
    Carry(13452, 18253)
    Fire("BAG_UPDATE_DELAYED")
    local fewer = Potions()
    -- One ticked on the Buffs bar stays after the last is drunk.
    Equal(tostring(B:SetAura("buff", "potion:13452", true)), "true", "a potion goes on the Buffs bar")
    Carry(18253)
    Fire("BAG_UPDATE_DELAYED")
    Equal(fewer .. " | " .. Potions() .. " | " .. tostring((B:Fits("cd", Sp:Find("potion:13452")))),
        "potion:13452=17538@1001:potion | potion:13452=17538@888:potion | false",
        "bags changed: only the elixir you carry; drunk while on the Buffs bar, it stays (on the game's picture for it); never on Cooldowns")
    Equal(#printed, 0, "no errors")

    -- A string with potions on its Buffs bar, imported by a character who
    -- carries none of them: one the game knows and one it has never loaded.
    -- Read in, nothing left out, nothing said; the one never loaded gets no
    -- slot, and the other's slot watches its buff alone, so with missing
    -- buffs not greyed (the Buffs bar's default) it shows only while that
    -- buff is on you.
    character = { guid = "Player-1-0002", name = "Vel", realm = "Zephras" }
    local other = Start({ notesSeen = "dev", helpSeen = true, useBars = true })
    getSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id)
        local item = ITEMS[id]
        if item then return item[2] and item[1], item[2] end
        return getSpell(id)
    end
    local raw = H.String({ l = { cd = {}, util = {}, buff = { "potion:13452", "potion:99999" }, debuff = {} } })
    local theirs = other.ProfileShare.Read(raw)
    local ok = other.ProfileShare.Import("Theirs", theirs, false)
    local bar = other.Bars:Get("buff")
    Equal(table.concat({ tostring(ok), theirs.skipped, table.concat(other.BarData("buff").spells, ","),
        tostring(other.Spells:Find("potion:99999")), tostring(bar.count), table.concat(other.Spells:Find("potion:13452").ids, ","),
        tostring(other.BarData("buff").showMissing) }, " | "),
        "true | 0 | potion:13452,potion:99999 | nil | 1 | 17538 | false",
        "imported with none carried: kept on the list, nothing left out; the unknown one unresolved with no slot, the other's slot"
        .. " watching its buff alone, missing ones not shown")
    Equal(#printed, 0, "no errors")
end

-- Mine only, shared and copied ------------------------------------------------------------------------
-- (Oleg's ask, Squirt's yes, 27 Nov 2026.) A Buffs bar's buffs ticked Mine
-- only (bar -> name -> true) load only for names on a Buffs bar's lists, go
-- with Copy sharing nothing, and travel in a shared string under M. A string
-- from before it has none; odd ones are left out and counted: another kind
-- of bar, a hand's enchant (it plays no sound), a name not on the list.
do
    character = { guid = "Player-1-0001", name = "Zriel", realm = "Zephras" }
    local saved = { notesSeen = "dev", helpSeen = true, useBars = true, chars = { ["Player-1-0001"] = "Mine" }, profiles = {
        Mine = { cd = { "Moonfire" }, util = {}, buff = { "Thorns", "hand:main" }, debuff = { "Moonfire" },
            auraSound = { buff = { Thorns = "chime" } },
            mineOnly = { buff = { Thorns = true, Gone = true, ["Mark of the Wild"] = "yes" }, debuff = { Moonfire = true } } } } }
    local ns = Start(saved)
    local P, B = ns.ProfileShare, ns.Bars
    local db = ForeverEnhancedCooldownManagerDB
    local MINE = '{["buff"]={["Thorns"]=true}}'
    Equal(H.Text(db.profiles.Mine.mineOnly) .. " " .. tostring(B:MineOnly("buff", "Thorns")), MINE .. " true",
        "loaded: only names on a Buffs bar's list, true each; the Debuffs bar's dropped")
    ns.CopyProfile("Copy")
    local copy, mine = db.profiles.Copy.mineOnly, db.profiles.Mine.mineOnly
    Equal(ns.ProfileName() .. " " .. H.Text(copy) .. " " .. tostring(copy ~= mine and copy.buff ~= mine.buff), "Copy " .. MINE .. " true",
        "Copy carries it, sharing nothing")
    ns.UseProfile("Mine")
    local ticked = P.Export()
    B:SetMineOnly("buff", "Thorns", false)
    local plain = P.Export()
    B:SetMineOnly("buff", "Thorns", true)
    local shared = P.Read(ticked)
    Equal(table.concat({ tostring(ticked == plain), H.Text(P.Read(plain).options.mineOnly), H.Text(shared.options.mineOnly),
        H.Sane(ns, shared) .. "|" .. shared.skipped }, " | "), "false | {} | " .. MINE .. " | |0",
        "carried in the string; unticked, it goes from it")
    P.Import("Theirs", shared, true)
    Equal(ns.ProfileName() .. " " .. tostring(B:MineOnly("buff", "Thorns")) .. " " .. H.Text(db.profiles.Theirs.mineOnly) .. " "
        .. tostring(P.Export() == ticked), "Theirs true " .. MINE .. " true", "imported: kept, and the very same string back")
    local function Lists() return { cd = { "Moonfire" }, util = {}, buff = { "Thorns", "hand:main" }, debuff = { "Moonfire" } } end
    local old = P.Read(H.String({ a = "1.10.23", l = Lists() }))
    local odd = P.Read(H.String({ l = Lists(), M = { buff = { Thorns = true, ["hand:main"] = true, Gone = true, Rejuvenation = "yes" },
        debuff = { Moonfire = true }, cd = { Moonfire = true } } }))
    Equal(H.Text(old.options.mineOnly) .. " " .. old.skipped .. " | " .. H.Text(odd.options.mineOnly) .. " " .. odd.skipped .. " "
        .. H.Sane(ns, odd), "{} 0 | " .. MINE .. " 5 ",
        "from 1.10.23 or before: none; odd ones (a hand, a name not listed, not true, the Debuffs and Cooldowns bars) left out and counted")
    Equal(#printed, 0, "no errors")
end

print = _G.print
Equal(SecretMisuse[1], nil, "no secret misused anywhere")
Equal(WidgetMisses[1], nil, "no method Forever lacks looked for anywhere")
io.write("Share checks passed: " .. checks .. " assertions.\n")
