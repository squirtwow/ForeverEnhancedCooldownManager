-- What of Blizzard's own code runs inside the addon's: the secure aura
-- containers' own OnShow and OnHide (the open taint lead of 2026-10-07: the
-- addon showing or hiding the bars that hold them), and the secrets the
-- game keeps in a fight. The mock game is a copy of Tools/TestBars.lua's:
-- Tools/TestMockSync.mjs checks the two match, and with --write copies it
-- across. Tools/TestBars.lua is near the mock game's memory limit, so these
-- run here.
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

-- Aura containers: the game around it --------------------------------------------------------------

local function Fresh()
    Environment()
    _G.hooksecurefunc = function(t, key, hook)
        local original = t[key]
        rawset(t, key, function(...)
            if original then original(...) end
            hook(...)
        end)
    end
    _G.FECMFrame, _G.FECMTour, _G.FECMNotes, _G.FECMDebugFrame = nil, nil, nil, nil
end
-- Blizzard's container code run inside the addon's since the last ask, in
-- order, then forgotten.
local function Runs()
    local text = table.concat(ContainerRuns, " | ")
    for i = #ContainerRuns, 1, -1 do ContainerRuns[i] = nil end
    return text
end


-- The mock game shows and hides as the game does ----------------------------------------------------

do
    Fresh()
    local seen = {}
    local function Watch(frame, name)
        frame:SetScript("OnShow", function() seen[#seen + 1] = name .. " shown" end)
        frame:SetScript("OnHide", function() seen[#seen + 1] = name .. " hidden" end)
    end
    local function Seen()
        local text = table.concat(seen, ", ")
        seen = {}
        return text
    end
    local outer = CreateFrame("Frame", nil, UIParent)
    local inner = CreateFrame("Frame", nil, outer)
    local deep = CreateFrame("Frame", nil, inner)
    Watch(outer, "outer")
    Watch(inner, "inner")
    Watch(deep, "deep")
    outer:Hide()
    Equal(Seen(), "outer hidden, inner hidden, deep hidden", "hiding a frame runs OnHide on it and every shown frame inside it")
    outer:Show()
    Equal(Seen(), "outer shown, inner shown, deep shown", "and showing it runs their OnShow")
    outer:Hide()
    Seen()
    inner:Hide()
    Equal(Seen(), "", "a frame hidden inside a hidden one: nothing runs")
    deep:Hide()
    deep:Show()
    outer:Show()
    Equal(Seen(), "outer shown", "a frame still hidden inside it gets no OnShow, nor anything inside that")
    inner:Show()
    Equal(Seen(), "inner shown, deep shown", "until it shows itself")
    inner:Show()
    Equal(Seen(), "", "showing a shown frame runs nothing")
    -- Moved into a hidden frame, it goes with that one.
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:Hide()
    inner:SetParent(holder)
    holder:Show()
    Equal(Seen() .. " " .. tostring(Last(inner, "SetParent") == holder), "inner shown, deep shown true",
        "a frame moved into another follows that one")
    outer:Hide()
    Equal(Seen(), "outer hidden", "and no longer the one it left")

    -- A container's own OnShow and OnHide are Blizzard's, run inside
    -- whatever code showed or hid it. The tests' own code isn't the addon's.
    local bar = CreateFrame("Frame", nil, UIParent)
    local container = CreateFrame("AuraContainer", nil, bar, "CustomAuraContainerTemplate")
    bar:Hide()
    bar:Show()
    Equal(S[container].intrinsic .. " [" .. Runs() .. "]", "2 []", "its OnHide and OnShow ran, with no addon code on the stack")
    -- Code loaded from an addon file showing it: noted, with the function
    -- that did it and whether it was in a fight.
    local addon = assert(load("local bar = ... local function ShowBars() bar:Hide() bar:Show() end ShowBars()", "@Fake.lua"))
    addon(bar)
    lockdown = true
    addon(bar)
    lockdown = false
    Equal(Runs(), "OnHide Fake.lua ShowBars | OnShow Fake.lua ShowBars | OnHide Fake.lua ShowBars in a fight"
        .. " | OnShow Fake.lua ShowBars in a fight", "inside an addon's code: each run noted, with the function and the fight")
    Equal(#printed, 0, "no errors")
end

-- The mock game's secrets act like the game's ----------------------------------------------------------

do
    Fresh()
    local number, boolean, text = SECRETS.number, SECRETS.boolean, SECRETS.string
    Equal(type(number) .. " " .. type(boolean) .. " " .. type(text) .. " " .. type(SECRET) .. " " .. type(4) .. " " .. type({}),
        "number boolean string table number table", "type() says what a secret stands for, as the game's does")
    Equal(tostring(issecretvalue(number)) .. " " .. tostring(issecretvalue(SECRET)) .. " " .. tostring(issecretvalue(4))
        .. " " .. tostring(issecretvalue({})), "true true false false", "issecretvalue knows them all, and only them")
    trinketCooldown, range[8924] = { SECRET, SECRET, 1 }, SECRET
    local start, length, enable = GetInventoryItemCooldown("player", 13)
    Equal(tostring(rawequal(start, number)) .. " " .. tostring(rawequal(length, number)) .. " " .. enable .. " "
        .. tostring(rawequal(C_Spell.IsSpellInRange(8924, "target"), boolean)), "true true 1 true",
        "the mock game hands back a secret of the kind each API returns")
    -- Every way the addon's code could use one errors, and is noted.
    local uses = {
        "return s > 0", "return 0 <= s", "return s + 1", "return -s", "return s .. ''", "return #s", "return s.x",
        "s.x = 1", "local r = s() return r", "return tostring(s)", "return string.format('%s', s)", "for _ in pairs(s) do end",
        "return s == SECRETS.string",
    }
    local errors = {}
    for _, use in ipairs(uses) do
        local before = #SecretMisuse
        if pcall(assert(load("local s = ... " .. use, "@Fake.lua")), number) then
            errors[#errors + 1] = "no error: " .. use
        elseif #SecretMisuse ~= before + 1 then
            errors[#errors + 1] = "noted " .. (#SecretMisuse - before) .. " times: " .. use
        end
    end
    -- Taken off the list first, or the next check would fail on them.
    local noted, first = #SecretMisuse, SecretMisuse[1]
    for i = #SecretMisuse, 1, -1 do SecretMisuse[i] = nil end
    Equal(table.concat(errors, "; ") .. " " .. noted, " " .. #uses, "comparing, sums, joining, measuring, indexing,"
        .. " writing, calling, text and iterating all error in the addon's code, and each is noted")
    Equal(first, "Fake.lua:1: attempt to compare a secret number value", "noted with the addon's file and line")
    -- What Lua has no hook for: a plain test or == against a plain value.
    local quiet = assert(load("local s = ... return (s and 1 or 2) .. ' ' .. tostring(s == true) .. ' ' .. type(s)", "@Fake.lua"))
    Equal(quiet(boolean) .. " " .. #SecretMisuse, "1 false boolean 0", "`if secret` and `secret == true` can't be caught here")
    -- A misuse the addon's own pcall hides still fails the next check.
    pcall(assert(load("local s = ... return s < 1", "@Fake.lua")), number)
    local ok, err = pcall(Equal, 1, 1, "the next check")
    for i = #SecretMisuse, 1, -1 do SecretMisuse[i] = nil end
    Equal(tostring(ok) .. " " .. tostring(err):match("misused a secret before this check: Fake%.lua:1"), "false misused a secret before"
        .. " this check: Fake.lua:1", "the next check fails")
    for i = #SecretMisuse, 1, -1 do SecretMisuse[i] = nil end
    -- The mock game and the tests are the game's own code: they may look.
    Equal(tostring(number) .. " " .. tostring(number < 1) .. " " .. #text .. " " .. tostring(number.x), "secret false 0 nil",
        "the tests may look at a secret without an error")
    Equal(#SecretMisuse, 0, "and nothing is noted for them")
end

-- Blizzard's container code run inside the addon's: the 2026-10-07 lead ----------------------------------
-- A container's own OnShow and OnHide (OnShow_Intrinsic, OnHide_Intrinsic)
-- sign it up for its events again and mark it for a full update; the update
-- itself runs later, in its own OnUpdate. Up to audit batch 5 the addon
-- showed and hid the bars that hold containers (the Buffs and Debuffs bars'
-- own, and the Cooldowns and Utility bars' buff and debuff times), so those
-- ran inside its B:UpdateShown: on a fight starting, a target gained or lost
-- out of a fight, Use my bars ticked or unticked (in a fight too), a Buffs or
-- Debuffs bar's first or last entry, Hide out of combat, Edit Mode, Unlock
-- bars (batch 2 proved each). Since batch 6 a bar is shown before its first
-- container is made and never shown or hidden after that: it goes right out
-- instead (Bars.lua B:Hold). The checks below go everywhere those did and
-- prove none of it runs inside the addon's code now, and that a bar gone
-- right out is seen, takes the mouse and is laid out as a hidden one was.
-- Whether the game counted the container's later update as the addon's
-- (taint) can't be seen here. With Use my bars off (the default) no container
-- is ever made (audit batch 3).

-- Every container's own code run so far, by anyone: its OnShow and OnHide,
-- and its refreshes (UpdateAllAuras).
local function ContainerWork()
    local runs = 0
    for _, container in ipairs(containers) do
        runs = runs + (S[container].intrinsic or 0) + (S[container].refreshes or 0)
    end
    return runs
end

-- Whether each container made so far hears its auras change (signed up for
-- its events, as the game's would be), in the order they were made.
local function Heard()
    local heard = {}
    for i, container in ipairs(containers) do heard[i] = tostring(S[container].listening) end
    return table.concat(heard, " ")
end

-- The bars a player can see now, then Blizzard's container code run inside
-- the addon's since the last ask.
local function Now(B)
    local seen = {}
    for _, key in ipairs({ "cd", "util", "buff", "debuff" }) do
        local bar = B:Get(key)
        if bar and InSight(bar) then seen[#seen + 1] = key end
    end
    return "seen: " .. table.concat(seen, " ") .. "; runs: " .. Runs()
end

do
    -- Default settings (Use my bars off): never, as there are none.
    Fresh()
    Load(nil)
    Fire("PLAYER_TARGET_CHANGED")
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    target = false
    Fire("PLAYER_TARGET_CHANGED")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Runs(), "", "bars off (the default): the addon never runs a container's own code, logging in, fighting or targeting")
    -- Everything else a player with the bars off does: spells, gear, bags
    -- and loading screens, Edit Mode, /ccm and every page of it, the Look
    -- page's border and shadow, and the bars set up while off.
    EditModeManagerFrame:Show()
    EditModeManagerFrame:Hide()
    SlashCmdList.FECM("")
    for _, page in ipairs({ "general", "layout", "look", "cd", "buff", "debuff" }) do FECMFrame:Select(page) end
    FECMFrame.iconBorder.buttons[2]:Click()
    FECMFrame.iconShadow.buttons[3]:Click()
    local from = #timers
    for _, event in ipairs({ "SPELLS_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD",
        "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN", "PLAYER_LEVEL_UP" }) do
        Fire(event)
    end
    for i = from + 1, #timers do timers[i]() end
    Equal(#containers .. " " .. ContainerWork() .. " [" .. Runs() .. "]", "0 0 []",
        "bars off: no aura container is ever made, so none of Blizzard's container code runs, whatever the player does")
    FECMFrame:Hide()
    Equal(#printed, 0, "no errors")
end

-- Build 71037's new fishing lure, Camper's Lure, is a weapon enchant the
-- hand entries name, beside the older ones.
;(function()
    Fresh()
    local ns = Load({ notesSeen = "dev" })
    local lure, old = ns.HAND_ENCHANTS[8773], ns.HAND_ENCHANTS[266]
    Equal(tostring(lure and lure[1]) .. " " .. tostring(lure and lure[2]) .. " | " .. tostring(old and old[1]),
        "Camper's Lure 134895 | Aquadynamic Fish Attractor", "Camper's Lure (build 71037) named on the hand entries")
end)()

do
    -- Set up while off (entries, buff and debuff times): still none, until
    -- the bars are turned on.
    Fresh()
    local ns = Load({ notesSeen = "dev" })
    local B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    B:Assign("Moonfire", "cd")
    B:SetOption("cd", "showAuras", true)
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(#containers .. " " .. ContainerWork() .. " [" .. Runs() .. "]", "0 0 []",
        "bars off with entries and buff and debuff times set up: still no container")
    SlashCmdList.FECM("")
    FECMFrame:Select("general")
    FECMFrame.useBars:Click()
    Equal(#containers .. " " .. Now(B) .. " | " .. Heard(), "4 seen: cd buff debuff; runs:  | true true true true",
        "Use my bars ticked: the containers made then (the Cooldowns bar's two, the Buffs and Debuffs bars'), each in sight"
        .. " and signed up for its auras, with none of their own code run inside the addon's")
    FECMFrame.useBars:Click()
    local held = 0
    for _, key in ipairs(ns.BAR_KEYS) do
        if S[B:Get(key)].shown then held = held + 1 end
    end
    Equal(held .. " " .. Now(B) .. " | " .. Heard(), "3 seen: ; runs:  | true true true true",
        "unticked: the three bars holding containers gone right out, not hidden, none of the containers' own code run")
    -- Off again: the driver rests, so targets and fights reach none of them.
    local work = ContainerWork()
    for _ = 1, 2 do
        target = false
        Fire("PLAYER_TARGET_CHANGED")
        Fire("PLAYER_REGEN_DISABLED")
        lockdown = true
        target = true
        Fire("PLAYER_TARGET_CHANGED")
        lockdown = false
        Fire("PLAYER_REGEN_ENABLED")
    end
    Equal(ContainerWork() - work .. " [" .. Runs() .. "]", "0 []", "turned off again: targets and fights never reach the containers")
    FECMFrame:Hide()
    Equal(#printed, 0, "no errors")
end

do
    -- Use my bars on.
    Fresh()
    local ns = Load({ useBars = true })
    local B = ns.Bars
    Equal(Runs(), "", "logging in with bars on and nothing on them: none")
    -- Each step: the bars seen are as they were before batch 6, and none of
    -- the containers' own code runs inside the addon's (batch 2 found it in
    -- every one of these).
    B:SetAura("buff", "Thorns", true)
    Equal(Now(B), "seen: buff; runs: ", "the Buffs bar's first entry: it comes into sight, none run")
    B:SetAura("buff", "Thorns", false)
    Equal(tostring(S[B:Get("buff")].shown) .. " " .. Now(B), "true seen: ; runs: ",
        "its last taken off: gone right out, still shown, none run")
    B:SetAura("debuff", "Moonfire", true)
    Equal(Now(B), "seen: debuff; runs: ", "the Debuffs bar's first entry: none run")
    B:SetAura("debuff", "Moonfire", false)
    Equal(Now(B), "seen: ; runs: ", "and its last taken off: none run")
    B:SetAura("buff", "Thorns", true)
    B:Assign("Moonfire", "cd")
    B:SetOption("cd", "showAuras", true)
    Equal(Now(B), "seen: cd buff; runs: ", "buff and debuff times ticked on a shown Cooldowns bar: made, none run")
    B:SetOption("cd", "outOfCombat", "hide")
    Equal(tostring(S[B:Get("cd")].shown) .. " " .. Now(B), "true seen: buff; runs: ",
        "Hide out of combat with no target: the Cooldowns bar goes right out, still shown, none run")
    -- A fight starts: PLAYER_REGEN_DISABLED comes just before the lockdown.
    Fire("PLAYER_REGEN_DISABLED")
    Equal(Now(B), "seen: cd buff; runs: ", "a fight starts: back in sight, none run")
    lockdown = true
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(Now(B), "seen: cd buff; runs: ", "a target in the fight: none run")
    target = false
    Fire("PLAYER_TARGET_CHANGED")
    Equal(Now(B), "seen: cd buff; runs: ", "the target lost in the fight: none run")
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Now(B), "seen: cd buff; runs: ", "the fight ends with an enemy targeted: still up, none run")
    target = false
    Fire("PLAYER_TARGET_CHANGED")
    Equal(Now(B), "seen: buff; runs: ", "no target out of a fight: gone right out, none run")
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(Now(B), "seen: cd buff; runs: ", "an enemy targeted out of a fight: back, none run")
    -- Out of a fight with no target the Cooldowns bar is gone again; Edit
    -- Mode and Unlock bars bring it back (the addon's own Edit Mode hook).
    target = false
    Fire("PLAYER_TARGET_CHANGED")
    EditModeManagerFrame:Show()
    Equal(Now(B), "seen: cd buff; runs: ", "Edit Mode opening: back, none run")
    EditModeManagerFrame:Hide()
    Equal(Now(B), "seen: buff; runs: ", "and closing: gone, none run")
    B:SetUnlocked(true)
    Equal(Now(B), "seen: cd util buff debuff; runs: ", "Unlock bars: every bar, the empty Debuffs bar too, none run")
    B:SetUnlocked(false)
    Equal(Now(B), "seen: buff; runs: ", "Lock: none run")
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    Runs()
    SlashCmdList.FECM("")
    FECMFrame:Select("general")
    FECMFrame.useBars:Click()
    Equal(Now(B), "seen: ; runs: ", "Use my bars unticked: none run")
    FECMFrame.useBars:Click()
    Equal(Now(B), "seen: cd buff; runs: ", "ticked again: none run")
    FECMFrame:Hide()
    Equal(Now(B) .. " | " .. Heard(), "seen: cd buff; runs:  | true true true true",
        "the window closing: none run, and every container still hears its auras")
    Equal(#printed, 0, "no errors")
end

do
    -- Buff and debuff times first ticked on a Cooldowns bar hidden just then
    -- (Hide out of combat, no target): the bar is shown, gone right out,
    -- before they're made, so they're made in sight and hear their auras
    -- from the start, as they never get an OnShow from the addon after.
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev" })
    local B = ns.Bars
    B:Assign("Moonfire", "cd")
    B:SetOption("cd", "outOfCombat", "hide")
    local cd = B:Get("cd")
    Equal(tostring(S[cd].shown) .. " " .. tostring(cd.holds), "false nil", "no containers yet: hidden as before")
    B:SetOption("cd", "showAuras", true)
    local made = cd.auraContainers or { p = UIParent, t = UIParent }
    Equal(tostring(S[cd].shown) .. " " .. Now(B) .. " | " .. S[cd].alpha .. " " .. tostring(S[made.p].listening) .. " "
        .. tostring(S[made.t].listening), "true seen: ; runs:  | 0 true true",
        "ticked: shown but gone right out, its two containers made in sight and hearing their auras, none run")
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(Now(B), "seen: cd; runs: ", "an enemy targeted: in sight, none run")
    Equal(#printed, 0, "no errors")
end

do
    -- B:Hold on its own leaves the bar right out until the bars are next
    -- shown: here a Utility bar taken out of the layout while unlocked (its
    -- mover and arrows up inside the hidden bar), as when a container would
    -- be made in it with nothing laid out after.
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev" })
    local B, L = ns.Bars, ns.Layout
    ns.Set("growArrows", true)
    B:Assign("Wrath", "util")
    L:Apply("pyramid")
    L:TakeOut("util")
    B:SetUnlocked(true)
    local util = B:Get("util")
    Equal(tostring(S[util].shown) .. " " .. tostring(S[util.mover].shown) .. " " .. tostring(S[util.arrows].shown), "false true true",
        "out of the layout while unlocked: hidden, its mover and arrows up inside it")
    B:Hold(util)
    Equal(tostring(S[util].shown) .. " " .. tostring(InSight(util)) .. " " .. tostring(util.gone) .. " " .. S[util].alpha .. " "
        .. tostring(util.mover:IsVisible()) .. " " .. tostring(util.arrows:IsVisible()), "true false true 0 false false",
        "held: shown, but gone right out, see-through, its mover and arrows down")
    -- A bar already shown when it's held is left as it is (no layout or
    -- show may follow, as for B:Relayout).
    local cd = B:Get("cd")
    B:Hold(cd)
    Equal(tostring(InSight(cd)) .. " " .. tostring(cd.gone) .. " " .. S[cd].alpha .. " " .. tostring(cd.mover:IsVisible()) .. " "
        .. tostring(cd.arrows:IsVisible()), "true nil 1 true true", "held while shown: left in sight, its mover and arrows up")
    B:SetUnlocked(false)
    Equal(#printed, 0, "no errors")
end

do
    -- In a fight. Items running out wait for the fight to end, and the Buffs
    -- and Debuffs bars never come or go in one, but the Cooldowns and Utility
    -- bars do, as Use my bars is unticked in a fight: gone right out at once.
    Fresh()
    itemCount[5512] = 1
    local ns = Load({ useBars = true })
    local B = ns.Bars
    B:Assign("Moonfire", "cd")
    B:Assign("family:healthstone", "cd")
    B:SetAura("buff", "Thorns", true)
    B:SetOption("cd", "showAuras", true)
    -- Any show or hide of these two in the lockdown is noted (combatToggle).
    watched[B:Get("cd")], watched[B:Get("buff")] = true, true
    Runs()
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    itemCount[5512] = 0
    Fire("BAG_UPDATE_DELAYED")
    Equal(Runs(), "", "the last Healthstone used in a fight: the bar waits for the fight to end, none")
    SlashCmdList.FECM("")
    FECMFrame:Select("general")
    FECMFrame.useBars:Click()
    Equal(tostring(S[B:Get("cd")].shown) .. " " .. tostring(S[B:Get("cd")].combatToggle) .. " "
        .. tostring(S[B:Get("buff")].combatToggle) .. " " .. Now(B), "true nil nil seen: buff; runs: ", "Use my bars unticked in a"
        .. " fight: the Cooldowns bar goes right out at once, never hidden, none run (the Buffs bar waits)")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(tostring(S[B:Get("buff")].shown) .. " " .. Now(B), "true seen: ; runs: ", "and the Buffs bar once it ends, none run")
    FECMFrame:Hide()
    Equal(#printed, 0, "no errors")
end

-- How each bar looks to a player now: seen or not, whether its mover and
-- grow arrows are up (even see-through), how many frames on it take the mouse
-- (shown ones with the mouse on, or a mouse script: a see-through one still
-- catches clicks), and where it's placed and how big.
local function Picture(B)
    local lines = {}
    for _, key in ipairs({ "cd", "util", "buff", "debuff" }) do
        local bar, mice = B:Get(key), 0
        local function Walk(frame)
            local s = S[frame]
            if frame:IsVisible() and (Last(frame, "EnableMouse") == true or s.scripts.OnEnter or s.scripts.OnMouseUp
                or s.scripts.OnDragStart or s.scripts.OnReceiveDrag or s.scripts.OnClick) then
                mice = mice + 1
            end
            for _, kid in ipairs(s.kids or {}) do Walk(kid) end
        end
        Walk(bar)
        local point = S[bar].points[1] or {}
        lines[#lines + 1] = ("%s %s, mover %s, arrows %s, takes the mouse %d, at %s %s,%s, %sx%s"):format(key,
            InSight(bar) and "seen" or "unseen", tostring(bar.mover:IsVisible()), tostring(bar.arrows:IsVisible()), mice,
            tostring(point[1]), tostring(point[4]), tostring(point[5]), tostring(S[bar].width), tostring(S[bar].height))
    end
    return table.concat(lines, "; ")
end

do
    -- A bar gone right out is seen, takes the mouse, and is placed and sized
    -- as a hidden one was, by the layout, its mover and arrows, Unlock bars
    -- and Edit Mode: the same steps with the game's aura containers (bars
    -- holding them go right out) and without any (every bar shown and hidden
    -- as before batch 6), in a layout with grow arrows on. Played twice: with
    -- Cooldowns hiding and Utility fading out of combat, then with the bars
    -- holding containers fading (a bar gone right out must not show at the
    -- Fade opacity) and Utility, with buff and debuff times too, hiding.
    local function Play(withContainers, modes)
        Fresh()
        if not withContainers then _G.CustomAuraContainerSlotDefaultOptions = nil end
        local ns = Load({ useBars = true, notesSeen = "dev" })
        local B, L = ns.Bars, ns.Layout
        ns.Set("growArrows", true)
        B:Assign("Moonfire", "cd")
        B:Assign("Wrath", "util")
        B:SetAura("buff", "Thorns", true)
        B:SetOption("cd", "showAuras", true)
        if modes.utilAuras then B:SetOption("util", "showAuras", true) end
        for _, key in ipairs({ "cd", "util", "buff", "debuff" }) do
            if modes[key] then B:SetOption(key, "outOfCombat", modes[key]) end
        end
        L:Apply("pyramid")
        SlashCmdList.FECM("")
        FECMFrame:Select("general")
        local steps, gone = {}, 0
        local function Step(name)
            for _, key in ipairs(ns.BAR_KEYS) do
                if B:Get(key).gone then gone = gone + 1 end
            end
            steps[#steps + 1] = { name, Picture(B) }
        end
        Step("set up, out of a fight with no target (Cooldowns hides out of combat, Debuffs empty)")
        target = true
        Fire("PLAYER_TARGET_CHANGED")
        Step("an enemy targeted")
        target = false
        Fire("PLAYER_TARGET_CHANGED")
        Step("the target lost")
        Fire("PLAYER_REGEN_DISABLED")
        lockdown = true
        Step("a fight starts")
        target = true
        Fire("PLAYER_TARGET_CHANGED")
        Step("a target in the fight")
        lockdown = false
        Fire("PLAYER_REGEN_ENABLED")
        target = false
        Fire("PLAYER_TARGET_CHANGED")
        Step("the fight over, no target")
        B:SetUnlocked(true)
        Step("Unlock bars")
        B:SetUnlocked(false)
        Step("Lock")
        EditModeManagerFrame:Show()
        Step("Edit Mode open")
        EditModeManagerFrame:Hide()
        Step("Edit Mode closed")
        L:TakeOut("buff")
        Step("Buffs taken out of the layout")
        B:SetUnlocked(true)
        Step("unlocked with Buffs out")
        B:SetUnlocked(false)
        L:PutBack("buff")
        Step("Buffs put back")
        B:SetAura("buff", "Thorns", false)
        Step("the Buffs bar's last entry taken off")
        B:SetAura("debuff", "Moonfire", true)
        Step("the Debuffs bar's first entry")
        FECMFrame.useBars:Click()
        Step("Use my bars unticked")
        FECMFrame.useBars:Click()
        Step("ticked again")
        Fire("PLAYER_REGEN_DISABLED")
        lockdown = true
        FECMFrame.useBars:Click()
        Step("unticked in a fight")
        lockdown = false
        Fire("PLAYER_REGEN_ENABLED")
        Step("that fight over")
        FECMFrame.useBars:Click()
        FECMFrame:Hide()
        Step("ticked again, the window closed")
        return steps, gone, #containers, #printed
    end
    for _, case in ipairs({
        { name = "Cooldowns hiding, Utility fading", made = 4, modes = { cd = "hide", util = "fade" } },
        { name = "Cooldowns, Buffs and Debuffs fading, Utility with buff and debuff times hiding", made = 6,
            modes = { cd = "fade", util = "hide", buff = "fade", debuff = "fade", utilAuras = true } },
    }) do
        local with, gone, made, errors = Play(true, case.modes)
        local without, goneBefore, madeBefore, errorsBefore = Play(false, case.modes)
        Equal(made .. " " .. tostring(gone > 10) .. " " .. madeBefore .. " " .. goneBefore .. " " .. errors .. " " .. errorsBefore,
            case.made .. " true 0 0 0 0", case.name .. ": with the containers, bars holding them go right out at times; without,"
            .. " none is made or goes right out")
        for i, step in ipairs(with) do
            Equal(step[2], without[i][2], case.name .. ", " .. step[1] .. ": a bar gone right out looks, takes the mouse and is placed"
                .. " as a hidden one")
        end
    end
end

-- Your debuffs on you on the Debuffs bar too -------------------------------------------------------
-- A player looked for Weakened Soul on the Debuffs bar first. That bar's
-- container watches your target, and a container watches one unit, so your
-- debuffs on you get a second container of the bar's own, watching you. It's
-- made and driven as the Buffs bar's group for them is: the first time
-- they're ticked with your bars on, never in a fight (a tick then waits for it
-- to end), on a bar already holding a container (so never shown or hidden
-- after, B:Hold), in sight, each icon's look given as its group is added and
-- never after. The game sizes a container itself and nothing may hang off
-- one, so it's anchored to the bar: just past the bar's end the way it grows,
-- or in the bar's own spot while the bar has no entries.

-- A number as text, to four figures (1 and 1.0 alike).
local function Figure(v)
    return type(v) == "number" and ("%.4g"):format(v) or tostring(v)
end

-- Where the Debuffs bar's container for you sits: how many points, the
-- first one's point, whether it's on the bar, its point on the bar, the
-- offset, and the container's scale.
local function SelfSpot(bar)
    local own = bar.selfContainer
    if not own then return "none" end
    local points = S[own].points
    local p = points[1] or {}
    return #points .. " " .. tostring(p[1]) .. " " .. tostring(p[2] == bar) .. " " .. tostring(p[3]) .. " " .. Figure(p[4]) .. " "
        .. Figure(p[5]) .. " " .. Figure(S[own].scale)
end

-- The Debuffs bar's group for your debuffs on you, or an empty table.
local function SelfGroup(bar)
    local own = bar.selfContainer
    return own and S[own].groups.self or {}
end

do
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev" })
    local B = ns.Bars
    B:SetAura("debuff", "Moonfire", true)
    local debuff = B:Get("debuff")
    Runs()
    local before = #containers
    Equal(tostring(ns.BarData("debuff").selfDebuffs) .. " " .. tostring(debuff.selfContainer) .. " " .. before, "false nil 2",
        "off at first: nothing more made than the Buffs and Debuffs bars' own containers")
    B:SetOption("debuff", "selfDebuffs", true)
    local own = debuff.selfContainer
    local s = own and S[own] or {}
    Equal(tostring(#containers - before) .. " " .. tostring(s.unit) .. " " .. tostring(s.parent == debuff) .. " " .. tostring(s.listening)
        .. " [" .. Runs() .. "] " .. containerCallsInCombat, "1 player true true [] 0",
        "ticked: one more container, on the bar, watching you, made in sight and hearing your auras, none of its own code run"
        .. " inside the addon's")
    local group = SelfGroup(debuff)
    local filters = group.filters or {}
    Equal(tostring(group.filter) .. " " .. tostring(group.enabled) .. " " .. tostring(filters.isFromPlayerOrPlayerPet) .. " "
        .. tostring(filters.includeSpellIDs) .. " " .. tostring(group.max) .. " " .. #(group.frames or {}),
        "HARMFUL|PLAYER true true nil 4 10", "one group for your debuffs on you, by who cast them, no spell IDs, up to four: as the Buffs bar's")
    local mine = S[debuff.container]
    Equal(mine.unit .. " " .. tostring(mine.groups.self) .. " " .. tostring(mine.groups.g1.enabled), "target nil true",
        "the bar's own container still watches your target, with nothing of yours on you in it")
    Equal(Figure(S[debuff.container].scale) .. " " .. tostring(S[debuff].shown) .. " " .. tostring(debuff.holds), "1 true true",
        "the bar was holding a container already: it's never shown or hidden for this one")
    -- Where it sits: past the bar's end, the bar's spacing from it, as big as
    -- the bar's own icons.
    Equal(SelfSpot(debuff), "1 LEFT true RIGHT 4 0 1", "just past the bar's right end (it grows from its centre), the bar's spacing from it")
    B:SetOption("debuff", "grow", "left")
    Equal(SelfSpot(debuff), "1 RIGHT true LEFT -4 0 1", "growing left: past its left end, away from where it's held")
    B:SetOption("debuff", "grow", "right")
    Equal(SelfSpot(debuff), "1 LEFT true RIGHT 4 0 1", "growing right: past its right end")
    B:SetOption("debuff", "size", 54)
    Equal(SelfSpot(debuff) .. " " .. Figure(S[debuff.container].scale), "1 LEFT true RIGHT 2.667 0 1.5 1.5",
        "bigger icons: scaled with the bar's own, the same room from it")
    B:SetOption("debuff", "size", 36)
    B:SetOption("debuff", "grow", "centre")
    -- No entries: in the bar's own spot, the bar showing for them alone.
    B:SetAura("debuff", "Moonfire", false)
    Equal(SelfSpot(debuff) .. " " .. tostring(InSight(debuff)) .. " " .. tostring(group.enabled), "1 CENTER true CENTER 0 0 1 true true",
        "no entries: in the bar's own spot, the bar still showing for your debuffs on you")
    B:SetOption("debuff", "grow", "right")
    Equal(SelfSpot(debuff), "1 LEFT true LEFT 0 0 1", "growing right with no entries: from the edge it grows from")
    B:SetOption("debuff", "grow", "centre")
    B:SetAura("debuff", "Moonfire", true)
    Equal(SelfSpot(debuff), "1 LEFT true RIGHT 4 0 1", "an entry back: past the end again")
    -- They show whatever you target: the debuffs on you, not another's
    -- debuff or a buff, and a target change never touches their container.
    target = false
    local refreshes = s.refreshes or 0
    Fire("PLAYER_TARGET_CHANGED")
    s.Update({ { id = 6788, harmful = true, mine = true }, { id = 11196, harmful = true, mine = true }, { id = 99, harmful = true },
        { id = 467 } })
    Equal(#group.active .. " " .. tostring(InSight(own)) .. " " .. ((s.refreshes or 0) - refreshes), "2 true 0",
        "no target: your two debuffs on you show, another's debuff and a buff don't, and the target change didn't touch them")
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(#group.active .. " " .. ((s.refreshes or 0) - refreshes) .. " [" .. Runs() .. "]", "2 0 []",
        "an enemy targeted: still yours, still untouched, none of their code run inside the addon's")
    -- More than four of yours: four show, and the container makes no icon and
    -- runs none of the addon's code as it updates.
    local many = {}
    for i = 1, 7 do many[i] = { id = 90000 + i, harmful = true, mine = true } end
    s.Update(many)
    local bare = 0
    for _, button in ipairs(group.frames) do if not S[button].supplied.SetIcon then bare = bare + 1 end end
    Equal(#group.active .. " " .. s.late .. " " .. s.addonCalls .. " " .. bare, "4 0 0 0",
        "seven of yours: four show; no icon made and none of the addon's code run mid-update; every icon had its look as it was added")
    -- Missing debuffs greyed (fixed spots): off, as on the Buffs bar.
    B:SetOption("debuff", "showMissing", true)
    Equal(tostring(group.enabled), "false", "missing debuffs greyed: off, the spots belong to entries")
    B:SetOption("debuff", "showMissing", false)
    Equal(tostring(group.enabled), "true", "packed again: back on")
    -- Use my bars off: off with them; on: back.
    ns.Set("useBars", false)
    B:Rebuild()
    Equal(tostring(group.enabled) .. " " .. tostring(InSight(debuff)), "false false", "Use my bars off: off, the bar gone")
    ns.Set("useBars", true)
    B:Rebuild()
    Equal(tostring(group.enabled) .. " " .. tostring(InSight(debuff)), "true true", "on again: back")
    -- Both bars ticked: each shows them, each in its own container.
    B:SetOption("buff", "selfDebuffs", true)
    local buffGroup = S[B:Get("buff").container].groups.self
    Equal(tostring(buffGroup and buffGroup.enabled) .. " " .. tostring(group.enabled) .. " " .. #containers, "true true 3",
        "ticked on both bars: both show them, the Buffs bar in its own container, nothing more made")
    B:SetOption("buff", "selfDebuffs", false)
    -- Unticked: switched off, the container kept (as a group is); an empty
    -- bar goes right out again.
    B:SetOption("debuff", "selfDebuffs", false)
    Equal(tostring(group.enabled) .. " " .. tostring(debuff.selfContainer == own) .. " " .. #containers, "false true 3",
        "unticked: switched off, the container kept")
    B:SetAura("debuff", "Moonfire", false)
    Equal(tostring(InSight(debuff)) .. " " .. tostring(S[debuff].shown) .. " [" .. Runs() .. "]", "false true []",
        "unticked with no entries: the bar gone right out, still shown, none of the containers' code run")
    B:SetOption("debuff", "selfDebuffs", true)
    Equal(tostring(group.enabled) .. " " .. tostring(InSight(debuff)) .. " " .. #containers .. " " .. SelfSpot(debuff),
        "true true 3 1 CENTER true CENTER 0 0 1", "ticked again: the same container, back on, the empty bar back")
    Equal(#printed, 0, "no errors")
end

do
    -- Ticked in a fight: nothing is made or set up until it ends, as for the
    -- Buffs bar; unticked in one, it waits too.
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev" })
    local B = ns.Bars
    B:SetAura("debuff", "Moonfire", true)
    local debuff = B:Get("debuff")
    local before = #containers
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    B:SetOption("debuff", "selfDebuffs", true)
    Equal(tostring(debuff.selfContainer) .. " " .. (#containers - before) .. " " .. containerCallsInCombat, "nil 0 0",
        "ticked in a fight: nothing made or set up")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    local own = debuff.selfContainer
    Equal(tostring(own ~= nil) .. " " .. tostring(own and S[own].listening) .. " " .. tostring(SelfGroup(debuff).enabled) .. " ["
        .. Runs() .. "]", "true true true []", "made as it ends, in sight and hearing your auras, switched on")
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    B:SetOption("debuff", "selfDebuffs", false)
    Equal(tostring(SelfGroup(debuff).enabled) .. " " .. containerCallsInCombat, "true 0", "unticked in a fight: waits")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(tostring(SelfGroup(debuff).enabled), "false", "and goes once it's over")
    Equal(#printed, 0, "no errors")
end

do
    -- Saved ticked: made at login with the bars, and the empty bar shows for
    -- them. With your bars off, nothing is made, as ever.
    Fresh()
    Load({ notesSeen = "dev", bars = { debuff = { selfDebuffs = true } } })
    Equal(#containers .. " [" .. Runs() .. "]", "0 []", "saved ticked with your bars off: still no container")
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", bars = { debuff = { selfDebuffs = true } } })
    local debuff = ns.Bars:Get("debuff")
    local own = debuff.selfContainer
    Equal(#containers .. " " .. tostring(own and S[own].unit) .. " " .. tostring(own and S[own].listening) .. " "
        .. tostring(SelfGroup(debuff).enabled) .. " " .. tostring(InSight(debuff)) .. " [" .. Runs() .. "]",
        "3 player true true true []", "saved ticked with your bars on: made at login, watching you, the empty Debuffs bar showing")
    Equal(#printed, 0, "no errors")
end

do
    -- The tick: on the Buffs and Debuffs pages, each bar its own. The
    -- Debuffs one, seen working in game 2026-10-08, has no label of its own
    -- now: both read alike. Typing Weakened Soul in either page's add box
    -- points to both ticks, still on one line, and one left on a bar points
    -- to the tick on its page, or to the Buffs one.
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    SlashCmdList.FECM("")
    local w = FECMFrame
    local tick = w.pages.bar.options.showSelf
    local function Note()
        local hint = tick.hint
        if type(hint) == "function" then hint = hint(tick) end
        return hint
    end
    local seen = {}
    for _, key in ipairs({ "cd", "util", "buff", "debuff" }) do
        w:Select(key)
        if tick:IsVisible() then seen[#seen + 1] = key end
    end
    Equal(table.concat(seen, " "), "buff debuff", "on the Buffs and Debuffs pages only")
    -- A bar's icon for one of those debuffs, left on it from before the add
    -- box turned them away: what its note says on each page.
    ns.Bars:Assign("Moonfire", "cd")
    w:Select("cd")
    local iconNote = w.pages.bar.icons[1].hint
    local function IconNote(key)
        w:Select(key)
        return iconNote({ name = "Recently Bandaged" })
    end
    local icons = {}
    for _, key in ipairs({ "buff", "debuff", "cd" }) do icons[#icons + 1] = IconNote(key) end
    local longestIcon = 0
    for _, note in ipairs(icons) do longestIcon = math.max(longestIcon, #note) end
    Equal(table.concat(icons, " | ") .. " " .. tostring(longestIcon <= 94), "Recently Bandaged can't show here. Tick \"Show your debuffs"
        .. " on you\" and drag it off the bar. | Recently Bandaged can't show here. Tick \"Show your debuffs on you\" and drag it off the"
        .. " bar. | Recently Bandaged can't show here. Drag it off, and tick \"Show your debuffs on you\" on Buffs. true",
        "one left on a bar: its note names this page's tick, or the Buffs one, on one line")
    w:Select("buff")
    local buffLabel, buffNote = S[tick.text].text, Note()
    w:Select("debuff")
    Equal(buffLabel .. " | " .. S[tick.text].text, "Show your debuffs on you | Show your debuffs on you",
        "both read alike, the Debuffs one no longer marked (seen working in game)")
    S[tick].width = 0
    w:Select("buff")
    w:Select("debuff")
    Equal(S[tick].width > 18, true, "its click area is sized to the words again")
    w:Select("buff")
    Equal(S[tick.text].text, "Show your debuffs on you", "back on Buffs: its own words")
    w:Select("debuff")
    Equal(buffNote, "Debuffs you put on yourself, like Weakened Soul, after your buffs."
        .. " Not with missing buffs greyed or Only show missing.", "the Buffs one's note: not with either")
    Equal(Note(), "Debuffs you put on yourself, like Weakened Soul, at the end of this bar."
        .. " Not with missing debuffs greyed.", "the Debuffs one's: where they go")
    Equal(tostring(tick:GetChecked()), "false", "unticked at first")
    tick:Click()
    w:Select("buff")
    local buffTicked = tick:GetChecked()
    w:Select("debuff")
    Equal(tostring(ns.BarData("debuff").selfDebuffs) .. " " .. tostring(ns.BarData("buff").selfDebuffs) .. " " .. tostring(buffTicked)
        .. " " .. tostring(tick:GetChecked()) .. " " .. tostring(SelfGroup(ns.Bars:Get("debuff")).enabled), "true false false true true",
        "ticked on the Debuffs page: that bar's alone, and it shows them")
    local note = ns.Spells:SelfDebuffNote("Weakened Soul")
    local longest = ns.Spells:SelfDebuffNote("Recently Bandaged")
    Equal(tostring(note:find("Tick \"Show your debuffs on you\" on Buffs or Debuffs.", 1, true) ~= nil) .. " " .. tostring(#longest <= 100),
        "true true", "Weakened Soul typed: pointed to the tick on either bar, the longest still one line (94 letters fit in game)")
    w:Hide()
    Equal(#printed, 0, "no errors")
end

do
    -- /ccm debug (hidden, never announced) with entries on the Buffs and
    -- Debuffs bars: those keep them in holders, not icons, so the report
    -- lists each entry's spells there (it stopped on a nil icon before).
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev" })
    local B = ns.Bars
    B:Assign("Moonfire", "cd")
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    B:SetOption("cd", "showAuras", true)
    local function Report()
        local ok, err = pcall(SlashCmdList.FECM, "debug")
        local report = ok and FECMDebugFrame and S[FECMDebugFrame.edit].text or ("error: " .. tostring(err))
        if FECMDebugFrame then FECMDebugFrame:Hide() end
        return report
    end
    local function Has(report, text) return report:find(text, 1, true) ~= nil end
    local report = Report()
    Equal(tostring(Has(report, "buff bar: shown true (holds aura containers), 1 entries\n  1. Thorns | spells 467,782,1075,8914,9756,9910"))
        .. " " .. tostring(Has(report, "debuff bar: shown true (holds aura containers), 1 entries\n  1. Moonfire | spells 8921,8924,")),
        "true true", "the report lists each Buffs and Debuffs entry with its spells, not as an icon (it stopped on a nil icon before)")
    Equal(tostring(Has(report, "cd bar: shown true (holds aura containers), 1 icons\n  1. Moonfire | spell 8924 | reactive false"))
        .. " " .. tostring(Has(report, "util bar: shown false, 0 icons")), "true true", "and the Cooldowns and Utility icons as before")
    B:SetAura("buff", "Thorns", false)
    Equal(tostring(Has(Report(), "buff bar: shown false (holds aura containers), 0 entries\ndebuff bar:")), "true",
        "a bar gone right out reads as not shown")
    Equal(#printed, 0, "no errors")
end

-- Two spells of one name: GitHub issue 1 ------------------------------------------------------------
-- The Skyborne's Read Leyline gives two buffs both called Energized: 1270842
-- (15 seconds) and 1259691 (15 minutes). With 1259691 on the Buffs bar, the
-- page's search found no 1270842 ("No matches"), and adding it by ID only
-- gave the first entry a second ID: one icon lit by either. Now it goes on
-- pinned to its own ID ("Energized#1270842", Spells.lua S:Pin): an entry of
-- its own, with its own icon, place, joins and removal, each container group
-- or slot watching only its own entry's IDs, told out of combat only. The
-- Cooldowns and Utility bars go by name, as before. (In a function of its
-- own: this file's main chunk has little room for more locals.)

;(function()
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B, Sp = ns.Bars, ns.Spells
    local NAMES = { [1259691] = "Energized", [1270842] = "Energized", [1259705] = "Read Leyline" }
    local function Named()
        local game = C_Spell.GetSpellName
        C_Spell.GetSpellName = function(id) return NAMES[id] or game(id) end
    end
    Named()
    SlashCmdList.FECM("")
    local w = FECMFrame
    local page = w.pages.bar
    local db = ForeverEnhancedCooldownManagerDB
    local function Search(text)
        page.search:SetText(text)
        S[page.search].scripts.OnTextChanged(page.search, true)
    end
    -- The list's Energized rows, each with its muted text, and ticked,
    -- unticked or offered under Other spells; or the first heading when
    -- there are none.
    local function Rows()
        local out, heading = {}, nil
        for _, row in ipairs(page.rows) do
            if S[row].shown and S[row.check].shown and (S[row.name].text or ""):find("Energized", 1, true) then
                local muted = S[row.rank].text or ""
                out[#out + 1] = S[row.name].text .. (muted ~= "" and (" [" .. muted .. "]") or "") .. " "
                    .. (row.other and "offered" or row.check:GetChecked() and "ticked" or "unticked")
            elseif S[row].shown and not S[row.check].shown then
                heading = heading or S[row.header].text
            end
        end
        return #out > 0 and table.concat(out, " | ") or tostring(heading)
    end
    local function Other(lookup)
        for _, row in ipairs(page.rows) do
            if S[row].shown and row.other == lookup then return row end
        end
    end
    local function Note(frame)
        local hint = frame.hint
        if type(hint) == "function" then hint = hint(frame) end
        return hint
    end
    local function List(key) return table.concat(ns.BarData(key).spells, ",") end
    -- Spells remembered by name (db.custom): "Name=ids", in order.
    local function Custom()
        local out = {}
        for name, ids in pairs(db.custom or {}) do out[#out + 1] = name .. "=" .. table.concat(ids, ",") end
        table.sort(out)
        return table.concat(out, " ")
    end
    local function IDs(set)
        local list = {}
        for id in pairs(set or {}) do list[#list + 1] = id end
        table.sort(list)
        return table.concat(list, ",")
    end
    -- What each of a bar's container groups (packed) and slots (missing ones
    -- greyed) that's switched on watches, in order.
    local function Watched(key)
        local bar = B:Get(key)
        local s, out = S[bar.container], {}
        for i = 1, bar.groups do
            local group = s.groups["g" .. i]
            if group.enabled then out[#out + 1] = "g" .. i .. " " .. IDs(group.filters and group.filters.includeSpellIDs) end
        end
        for i = 1, ns.BUFF_SLOTS do
            local slot = s.slots["b" .. i]
            if slot.enabled then out[#out + 1] = "b" .. i .. " " .. IDs(slot.filters and slot.filters.includeSpellIDs) end
        end
        return table.concat(out, " | ")
    end
    -- The groups that light for these auras.
    local function Lit(key, auras)
        local bar = B:Get(key)
        local s, out = S[bar.container], {}
        s.Update(auras)
        for i = 1, bar.groups do
            if #s.groups["g" .. i].active > 0 then out[#out + 1] = "g" .. i end
        end
        return table.concat(out, " ")
    end
    local ENERGIZED, LONG = { id = 1259691 }, { id = 1270842 }

    -- The key: a spell's name and its ID, and nothing else reads as one.
    local name, id = Sp:Pinned("Energized#1270842")
    local refused = {}
    for _, key in ipairs({ "Energized", "Moonfire@2", "Energized#0", "Energized#01", "Energized#2147483648", "Energized#12a",
        "#1270842", "Ener@gized#1270842", "Ener#gized#1270842", "item:118", "family:healing" }) do
        if Sp:Pinned(key) then refused[#refused + 1] = key end
    end
    Equal(tostring(name) .. " " .. tostring(id) .. " | " .. table.concat(refused, " "), "Energized 1270842 | ",
        "a pinned key is a spell's name, # and its ID; a plain name, a fixed rank, an item or a bad ID isn't one")

    w:Select("buff")
    Search("1259691")
    local first = Rows()
    Search("1270842")
    Equal(first .. " | " .. Rows(), "Energized (ID 1259691) offered | Energized (ID 1270842) offered",
        "neither tracked: the Buffs page's search finds each by its ID")
    Search("1259691")
    Other("1259691").check:Click()
    Equal(S[w.note].text .. " " .. List("buff") .. " " .. Custom(), "Added Energized to Buffs. Energized Energized=1259691",
        "1259691 added: kept by name, remembered by its ID, as before")
    Search("1270842")
    local row = Other("1270842")
    Equal(Rows() .. " | " .. tostring(row and Note(row.check)), "Energized (ID 1270842) offered | Add Energized (ID 1270842) to Buffs"
        .. " as its own icon, for this spell ID only.", "then 1270842 is still found (it said No matches), and says what ticking it does")
    row.check:Click()
    Equal(S[w.note].text .. " " .. List("buff") .. " " .. Custom(),
        "Added Energized (ID 1270842) to Buffs. Energized,Energized#1270842 Energized=1259691",
        "added as an entry of its own, pinned to its ID; the first keeps its own ID, and nothing more is remembered")
    Equal(Rows(), "Energized (ID 1270842) ticked", "searched again: listed and ticked, not offered again")
    Search("1259691")
    Equal(Rows(), "Energized (ID 1259691) ticked", "the first, by its ID: ticked, its ID in brackets like the second's")
    Search("")
    Equal(Rows(), "Energized (ID 1259691) ticked | Energized (ID 1270842) ticked", "the whole list: both, each ticked, told apart alike")
    local bar = B:Get("buff")
    Equal(bar.count .. " | " .. Watched("buff"), "2 | g1 1259691 | g2 1270842", "two icons on the bar, each group watching its own ID")
    Equal(Lit("buff", { ENERGIZED }) .. " | " .. Lit("buff", { LONG }) .. " | " .. Lit("buff", { ENERGIZED, LONG }) .. " | "
        .. Lit("buff", { { id = 1259705 } }), "g1 | g2 | g1 g2 | ", "each lights for its own buff only, both for both, neither for the racial")
    Equal(page.icons[1].name .. " | " .. page.icons[2].name .. " | " .. Note(page.icons[2]), "Energized (ID 1259691) | Energized (ID 1270842) | Energized"
        .. " (ID 1270842). Click: its own settings. Drag it onto another icon to swap them, or off the bar to take it off.",
        "the page's tray names them apart, alike")
    -- Typed or dropped again, each is there already, as before.
    local said = {}
    for _, text in ipairs({ "1270842", "1259691" }) do
        local ok, message = B:Add("buff", text)
        said[#said + 1] = tostring(ok) .. " " .. message
    end
    local _, held = B:CanAdd("buff", "1270842")
    Equal(table.concat(said, " | ") .. " | " .. held .. " | " .. List("buff"), "true Energized (ID 1270842) is already on Buffs. | true"
        .. " Energized is already on Buffs. | Energized (ID 1270842) is already on Buffs. | Energized,Energized#1270842",
        "added again, each says it's on the bar already, and nothing changes")
    -- The Cooldowns bar goes by name, as before: an ID not pinned yet is
    -- taken in by the name's own entry there, and nothing new is pinned.
    NAMES[1300004] = "Energized"
    local _, cooldowns = B:CanAdd("cd", "1300004")
    Equal(cooldowns .. " " .. tostring(Sp:Pin(1300004, "cd")) .. " " .. tostring(Sp:Pin(1300004, "util")),
        "Drop to add Energized to Cooldowns. nil nil", "on the Cooldowns and Utility bars nothing new is pinned")
    -- But an ID pinned already goes there as that entry: given to the
    -- name's entry instead, it would light the first icon on Buffs for the
    -- second buff too.
    local _, pinnedThere = B:CanAdd("cd", "1270842")
    local added, addedNote = B:Add("cd", "1270842")
    Equal(pinnedThere .. " | " .. tostring(added) .. " " .. addedNote .. " | " .. List("cd") .. " | " .. Custom() .. " | "
        .. Watched("buff"), "Drop to add Energized (ID 1270842) to Cooldowns. | true Added Energized (ID 1270842) to Cooldowns."
        .. " | Energized#1270842 | Energized=1259691 | g1 1259691 | g2 1270842",
        "an ID pinned on Buffs, typed on Cooldowns: its pinned entry goes there, the first still watching its own ID only")
    B:Assign("Energized#1270842", nil)
    -- A name too long to share with an ID after it (a shared key is 64
    -- letters at most) goes by name, as before.
    local long = ("Long Spell Name "):rep(4):sub(1, 60)
    NAMES[1300001], NAMES[1300002] = long, long
    ns.AddCustom(long, { 1300001 })
    B:SetAura("buff", long, true)
    local _, longNote = B:CanAdd("buff", "1300002")
    Equal(tostring(Sp:Pin(1300002, "buff")) .. " " .. longNote, "nil Drop to add " .. long .. " to Buffs.",
        "a 60-letter name: not pinned, it joins its name's entry")
    B:SetAura("buff", long, false)
    -- Another spell of a spellbook spell's name: pinned, watching its own ID
    -- only, not the ranks the spellbook's entry watches.
    NAMES[1300003] = "Thorns"
    B:SetAura("buff", "Thorns", true)
    B:Add("buff", "1300003")
    Equal(List("buff") .. " | " .. Watched("buff"), "Energized,Energized#1270842,Thorns,Thorns#1300003 | g1 1259691 | g2 1270842"
        .. " | g3 467,782,1075,8914,9756,9910 | g4 1300003", "beside a spellbook spell: its own ID only, not the spell's ranks")
    B:SetAura("buff", "Thorns#1300003", false)
    B:SetAura("buff", "Thorns", false)
    -- Judged by its spell's own name, as any entry: a racial's buff pinned
    -- by its ID (the tauren's Plainsrunning) shows for that race only.
    B:SetAura("buff", "Plainsrunning#1299038", true)
    local skyborne = tostring(Sp:ForMe("Plainsrunning#1299038", "buff"))
    local race = _G.UnitRace
    _G.UnitRace = function() return "Tauren", "Tauren", 6 end
    B:Changed()
    Equal(skyborne .. " " .. tostring(Sp:ForMe("Plainsrunning#1299038", "buff")) .. " " .. table.concat((B:Mine("buff")), ","),
        "false true Energized,Energized#1270842,Plainsrunning#1299038", "a racial's buff pinned by ID: a tauren's, not a Skyborne's")
    _G.UnitRace = race
    B:SetAura("buff", "Plainsrunning#1299038", false)

    -- Each its own place, joins and look.
    B:MoveTo("buff", 2, 1)
    Equal(List("buff") .. " | " .. Watched("buff"), "Energized#1270842,Energized | g1 1270842 | g2 1259691", "moved: the groups follow")
    B:MoveTo("buff", 2, 1)
    B:SetJoined("buff", 2, true)
    Equal(bar.count .. " | " .. Watched("buff") .. " | " .. Lit("buff", { LONG }), "1 | g1 1259691,1270842 | g1",
        "joined: one icon, lit by either")
    B:SetJoined("buff", 2, false)
    B:SetOption("buff", "showMissing", true)
    B:SetOption("buff", "showNames", true)
    Equal(Watched("buff") .. " | " .. S[bar.holders[1].label].text .. " | " .. S[bar.holders[2].label].text,
        "b1 1259691 | b2 1270842 | Energized | Energized (ID 1270842)", "missing ones greyed: a slot each, each named")
    B:SetOption("buff", "showNames", false)
    B:SetOption("buff", "showMissing", false)
    Equal(Watched("buff"), "g1 1259691 | g2 1270842", "packed again")

    -- Taken off in a fight: the containers are told once it's over, the
    -- other entry still there, still remembered.
    Runs()
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    local ok, message = B:TakeOff("buff", "Energized#1270842")
    Equal(tostring(ok) .. " " .. message .. " " .. List("buff") .. " | " .. Watched("buff") .. " | " .. containerCallsInCombat,
        "true Took Energized (ID 1270842) off Buffs. Energized | g1 1259691 | g2 1270842 | 0",
        "taken off in a fight: off the list, nothing told to the containers yet")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Watched("buff") .. " | " .. Custom() .. " | " .. Lit("buff", { LONG }) .. " | [" .. Runs() .. "]",
        "g1 1259691 | Energized=1259691 |  | []", "after it: the other watches its own ID still, and nothing lights for the long one")
    B:Add("buff", "1270842")
    B:Remove("buff", 1)
    Equal(List("buff") .. " | " .. Custom() .. " | " .. Watched("buff") .. " | " .. Lit("buff", { ENERGIZED }) .. " | "
        .. Lit("buff", { LONG }), "Energized#1270842 |  | g1 1270842 |  | g1",
        "the first taken off: the pinned one stays, watching its own ID; the first's ID let go")
    Search("1270842")
    first = Rows()
    Search("1259691")
    Equal(first .. " | " .. Rows(), "Energized (ID 1270842) ticked | Energized (ID 1259691) offered",
        "the pinned one ticked by its ID; the other offered again")
    Other("1259691").check:Click()
    Equal(List("buff") .. " | " .. Custom() .. " | " .. Watched("buff"), "Energized#1270842,Energized | Energized=1259691 | g1 1270842"
        .. " | g2 1259691", "and goes back on by name, as the first did")

    Equal(#printed .. " " .. containerCallsInCombat, "0 0", "no errors, no container told anything in a fight")

    -- Kept over a reload, and on the Debuffs bar the same way.
    local saved = db
    Fresh()
    ns = Load(saved)
    B, Sp, db = ns.Bars, ns.Spells, ForeverEnhancedCooldownManagerDB
    Named()
    Equal(List("buff") .. " | " .. B:Get("buff").count .. " | " .. Watched("buff"), "Energized#1270842,Energized | 2 | g1 1270842"
        .. " | g2 1259691", "after a reload: both, each watching its own ID")
    ok, message = B:Add("debuff", "1270842")
    local group = S[B:Get("debuff").container].groups.g1
    Equal(tostring(ok) .. " " .. message .. " " .. List("debuff") .. " | " .. Watched("debuff") .. " | "
        .. tostring(group.filters.isFromPlayerOrPlayerPet), "true Added Energized (ID 1270842) to Debuffs. Energized#1270842 | g1 1270842"
        .. " | true", "on the Debuffs bar: the pinned one goes on as itself, only yours")
    B:Add("debuff", "1259691")
    Equal(List("debuff") .. " | " .. Watched("debuff") .. " | " .. Custom(), "Energized#1270842,Energized | g1 1270842 | g2 1259691"
        .. " | Energized=1259691", "and the first beside it, by name")
    Equal(#printed .. " " .. containerCallsInCombat, "0 0", "no errors, no container told anything in a fight")

    -- Saved by 1.5.6: an entry kept by name watches the IDs it was given,
    -- as it did. One given both IDs keeps one icon for both.
    Fresh()
    ns = Load({ useBars = true, notesSeen = "dev", everyone = "Old", custom = { Energized = { 1259691 }, Thorns = { 467 } },
        profiles = { Old = { cd = {}, util = {}, buff = { "Energized", "Thorns" }, debuff = {}, joins = { buff = { Thorns = true } } } } })
    B, Sp, db = ns.Bars, ns.Spells, ForeverEnhancedCooldownManagerDB
    Named()
    Equal(List("buff") .. " | " .. Watched("buff"), "Energized,Thorns | g1 467,782,1075,8914,9756,9910,1259691",
        "1.5.6's saved Energized: by name, watching its ID, joined as it was")
    ok, message = B:Add("buff", "1270842")
    Equal(message .. " " .. List("buff") .. " | " .. Custom(), "Added Energized (ID 1270842) to Buffs. Energized,Thorns,Energized#1270842"
        .. " | Energized=1259691 Thorns=467", "the second goes on pinned, beside it")
    Fresh()
    ns = Load({ useBars = true, notesSeen = "dev", everyone = "Old", custom = { Energized = { 1259691, 1270842 } },
        profiles = { Old = { cd = {}, util = {}, buff = { "Energized" }, debuff = {}, joins = {} } } })
    B, Sp, db = ns.Bars, ns.Spells, ForeverEnhancedCooldownManagerDB
    Named()
    ok, message = B:Add("buff", "1270842")
    Equal(Watched("buff") .. " | " .. message .. " " .. List("buff"), "g1 1259691,1270842 | Energized is already on Buffs. Energized",
        "one given both IDs before: one icon for both, as it was, and 1270842 is on the bar already")

    -- Spells added by ID are remembered for every profile. With both on the
    -- first profile's Buffs bar, another profile (another character) adding
    -- the 15-second one first gets it pinned too: by name it would have
    -- made the first profile's Energized watch the 15-second buff instead,
    -- two icons for one buff and none for the other.
    Fresh()
    ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    B, Sp, db = ns.Bars, ns.Spells, ForeverEnhancedCooldownManagerDB
    Named()
    B:Add("buff", "1259691")
    B:Add("buff", "1270842")
    local firstProfile = ns.ProfileName()
    ns.NewProfile("Second")
    SlashCmdList.FECM("")
    w = FECMFrame
    page = w.pages.bar
    w:Select("buff")
    Search("1270842")
    row = Other("1270842")
    Equal(Rows() .. " | " .. tostring(row and Note(row.check)), "Energized (ID 1270842) offered | Add Energized (ID 1270842) to Buffs"
        .. " as its own icon, for this spell ID only.", "another profile: the 15-second one offered pinned, the first's Energized remembered")
    row.check:Click()
    Equal(List("buff") .. " | " .. Custom() .. " | " .. Watched("buff"), "Energized#1270842 | Energized=1259691 | g1 1270842",
        "added there pinned; what the first's Energized watches is kept")
    ok, message = B:Add("buff", "1259691")
    Equal(message .. " " .. List("buff") .. " | " .. Custom() .. " | " .. Watched("buff"), "Added Energized to Buffs."
        .. " Energized#1270842,Energized | Energized=1259691 | g1 1270842 | g2 1259691", "then the 15-minute one there by name, as the first has it")
    ns.UseProfile(firstProfile)
    Equal(List("buff") .. " | " .. Watched("buff"), "Energized,Energized#1270842 | g1 1259691 | g2 1270842",
        "back on the first profile: each icon still watching its own ID")
    Equal(#printed, 0, "no errors")
end)()

-- Spells whose aura has another ID -----------------------------------------------------------------
-- Some spells put no aura on anyone themselves, or not the one a bar would
-- show: a rogue's poison is made by one spell and put on the target by
-- another of its name (Deadly Poison 2835 makes it, 2818 is the debuff),
-- Bloodrage's rage buff is 29131, a totem's buff on everyone near it is
-- its own spell, and the Skyborne's Read Leyline and Skysight set off
-- Energized and Elemental Blessing. The game data links each spell to those
-- auras (Ranks.lua ns.SPELL_AURAS, and by the aura's name ns.NAME_AURAS),
-- so its entry lights for them on the Buffs and Debuffs bars and in the
-- Cooldowns bar's buff and debuff times. The ranks of one aura are one
-- icon (ns.AURA_FAMILIES: a totem's buff, a talent's aura, Well Fed from
-- any food), as in 1.5.6, while two spells of one name (the two Energized)
-- still go on one each. A hunter's pet abilities are the pet's own spells,
-- and the trap debuffs build 70291 renamed keep every rank. (In a function
-- of its own: this file's main chunk has little room for more locals.)
;(function()
    local data = {}
    assert(loadfile("Ranks.lua"))("ForeverEnhancedCooldownManager", data)
    local function Has(list, ...)
        local set = {}
        for _, id in ipairs(list or {}) do set[id] = true end
        for _, id in ipairs({ ... }) do
            if not set[id] then return false end
        end
        return true
    end
    local function Joined(list) return list and table.concat(list, ",") or "none" end
    local function FamilyOf(id)
        for _, ids in ipairs(data.AURA_FAMILIES) do
            if Has(ids, id) then return ids end
        end
        return nil
    end
    -- From the game data (build 70425).
    local links = data.SPELL_AURAS
    Equal(Joined(links[2835]) .. " | " .. Joined(links[13220]) .. " | " .. Joined(links[3421]) .. " | " .. Joined(links[2687]) .. " | "
        .. Joined(links[1856]) .. " | " .. Joined(links[1238122]) .. " | " .. Joined(links[5246]) .. " | " .. Joined(links[11129]),
        "2818,434312 | 13218,13222,13223,13224 | 3409,11201,25809 | 29131 | 11327,11329 | 19675 | 20511 | 28682",
        "a poison's maker leads to its debuff (every rank's, for a name the later ranks share), Bloodrage to its rage buff,"
        .. " Vanish to its stealth, Feral Charge to its root, Intimidating Shout to its stun, Combustion to its stacks")
    Equal(Joined(links[1259705]) .. " | " .. Joined(links[1259686]) .. " | " .. Joined(links[8512]) .. " | " .. Joined(links[8227])
        .. " | " .. Joined(links[400574]) .. " | " .. Joined(links[1240827]) .. " | " .. Joined(links[1499]) .. " | " .. Joined(links[13809]),
        "1259691,1270842 | 1259688,1270893 | 8515,10609,10612 | 8230,8250,10521,15036 | 400573 | 401877,1240848,1240849"
        .. " | 3355,14308,14309 | 13810", "Read Leyline to Attuned and Energized, Skysight to Elemental Blessing and Charged, a totem"
        .. " to its buff (not Windfury's moment's extra attack, 8516), Arcane Blast to its stacks, Prayer of Mending to every rank's"
        .. " buff, the traps to theirs")
    -- Attuned and Charged, an hour each, were the second Energized and the
    -- second Elemental Blessing until build 70753 named them: no rule by
    -- name finds them now, so the generator links them by ID (SCRIPT_AURAS).
    -- Both stay auras no one learns, not spells of their own.
    Equal(tostring(Has(links[1259705], 1259691)) .. " " .. tostring(Has(links[1259686], 1270893)) .. " | "
        .. tostring(data.AURA_ONLY[1259691]) .. " " .. tostring(data.AURA_ONLY[1270893]) .. " | "
        .. tostring(data.RANKS.Attuned) .. " " .. tostring(data.RANKS.Charged),
        "true true | true true | nil nil", "Read Leyline leads to Attuned and Skysight to Charged, by ID")
    -- (A hunter's Lacerate, a bleed no class listed, was a family here until
    -- it went into ns.RANKS beside the druid's, 2026-11-01.)
    Equal(Joined(FamilyOf(8076)) .. " | " .. Joined(FamilyOf(24118)) .. " | " .. tostring(Has(FamilyOf(1248406), 1248420, 19709))
        .. " | " .. tostring(FamilyOf(1259691)) .. " " .. tostring(FamilyOf(1270842)) .. " " .. tostring(FamilyOf(1259688)),
        "8076,8162,8163,10441,25362 | none | true | nil nil nil",
        "one aura in several IDs: a totem buff's ranks, Well Fed from any food; never a spell's ranks in ns.RANKS (the hunter's"
        .. " Lacerate), the two Energized or the two Elemental Blessing")
    -- A talent ability's ranks are its own name's in ns.RANKS now (2026-10-20),
    -- every rank its buff had as a family before.
    Equal(tostring(FamilyOf(19506)) .. " " .. Joined(data.RANKS["Trueshot Aura"]) .. " | " .. tostring(FamilyOf(1310687)) .. " "
        .. Joined(data.RANKS["Sniper Shot"]) .. " | " .. tostring(FamilyOf(20925)) .. " " .. Joined(data.RANKS["Holy Shield"]),
        "nil 1299346,1299348,19506,20905,20906 | nil 1310687,1310785,1310786 | nil 20925,20927,20928,1239570",
        "a talent aura's ranks all in ns.RANKS (Trueshot Aura, Sniper Shot's three, Holy Shield's four), no family needed")
    Equal(Joined(FamilyOf(8182)) .. " | " .. Joined(FamilyOf(8185)) .. " | " .. Joined(FamilyOf(10596)),
        "8182,10476,10477 | 8185,10534,10535 | 10596,10598,10599",
        "a totem's Frost, Fire and Nature Resistance too, though a hunter's pet's passives hold those names")
    -- Build 70938 gave Morning Glory Dew a Drink of its own (1330734).
    Equal(tostring(Has(FamilyOf(1137), 1330734)) .. " " .. tostring(data.AURA_ONLY[1330734]), "true true",
        "Morning Glory Dew's new Drink is one icon with every other Drink")
    -- Build 70959's newer Well Fed: Prowler Steak's and Sunrise Omelette's
    -- (filed as Other, not Food & Drink) and the feasts' 45 minute one (their
    -- table casts the Food, no item does). Each joins the one Well Fed icon,
    -- and their Food the one Food icon.
    Equal(tostring(Has(FamilyOf(19705), 1225778, 1225779, 1225780, 1225782)) .. " "
        .. tostring(Has(FamilyOf(433), 1225769, 1225771, 1225772, 1225774)) .. " | " .. tostring(data.AURA_ONLY[1225778]) .. " "
        .. tostring(data.AURA_ONLY[1225780]) .. " " .. tostring(data.AURA_ONLY[1225782]), "true true | true true true",
        "Well Fed from Prowler Steak, Sunrise Omelette and a feast is one icon with every other Well Fed")
    local only = data.AURA_ONLY
    -- Aftermath's debuff is in ns.RANKS under its own name since 2026-11-13
    -- (an audit of the Debuffs search), so a warlock's search offers it.
    Equal(tostring(only[1259691] and only[1270842] and only[1248406]) .. " | " .. tostring(only[1264482]) .. " "
        .. tostring(only[20925]) .. " " .. tostring(only[17767]) .. " " .. tostring(only[1310786]) .. " | " .. tostring(only[18118])
        .. " " .. Joined(data.RANKS.Aftermath), "true | nil nil nil nil | nil 18118",
        "auras no one learns: Energized, Well Fed; not a bat's Sonic Blast, nor the talents Holy Shield and"
        .. " Sniper Shot, nor a voidwalker's Consume Shadows, nor Aftermath's debuff (a warlock's Debuffs search offers it)")
    Equal(Joined(data.RANKS.Bite) .. " | " .. Joined(data.RANKS["Furious Howl"]) .. " | " .. tostring(data.SPELL_CLASSES.Bite) .. " "
        .. tostring(data.SPELL_CLASSES.Dash) .. " | " .. tostring(data.COOLDOWNS[17261]) .. " " .. tostring(data.COOLDOWNS[17268]),
        "17253,17255,17256,17257,17258,17259,17260,17261 | 24604,24605,24603,24597 | HUNTER DRUID HUNTER | 10 nil",
        "a pet ability's ranks are the pet's own spells (not the hunter's Beast Training ones), still a hunter's, with their cooldown")
    Equal(tostring(data.RANKS["Immolation Trap Effect"]) .. " | " .. Joined(data.RANKS["Immolation Trap"]),
        "nil | 13795,13797,14298,14302,14299,14303,14300,14304,14301,14305",
        "build 70291 renamed Immolation Trap Effect: its burns are Immolation Trap's now")
    Equal(tostring(data.RANKS["Explosive Trap Effect"]) .. " " .. tostring(data.SPELL_CLASSES["Explosive Trap Effect"]) .. " | "
        .. Joined(data.RANKS["Explosive Trap"]) .. " " .. tostring(data.SPELL_CLASSES["Explosive Trap"]) .. " | "
        .. Joined(links[13813]) .. " " .. Joined(links[14317]),
        "nil nil | 13812,13813,14314,14316,14315,14317 HUNTER | 1334709,1334724,1334727 1334709,1334724,1334727",
        "build 70707 renamed Explosive Trap Effect: its fire is Explosive Trap's now, and each trap leads to every rank's fire"
        .. " (build 71427 gave the fire new spells, 1334709, 1334724 and 1334727)")

    local NAMES = { [2818] = "Deadly Poison", [13218] = "Wound Poison", [13224] = "Wound Poison", [29131] = "Bloodrage",
        [1259691] = "Energized", [1270842] = "Energized", [1259688] = "Elemental Blessing", [1270893] = "Elemental Blessing",
        [8076] = "Strength of Earth", [8162] = "Strength of Earth", [25362] = "Strength of Earth", [19506] = "Trueshot Aura",
        [20906] = "Trueshot Aura", [1248406] = "Well Fed", [1248420] = "Well Fed", [19709] = "Well Fed", [1225782] = "Well Fed",
        [401877] = "Prayer of Mending", [1240849] = "Prayer of Mending", [3355] = "Freezing Trap", [14309] = "Freezing Trap",
        [8182] = "Frost Resistance", [10477] = "Frost Resistance", [17538] = "Elixir of the Mongoose",
        [17626] = "Flask of the Titans", [7233] = "Fire Protection", [17543] = "Fire Protection",
        [1329326] = "Ghostly Strike" }
    for name, ids in pairs(data.RANKS) do
        for _, id in ipairs(ids) do NAMES[id] = NAMES[id] or name end
    end
    local ns, B, Sp, db
    local petKnows = {}
    local function Start(class, saved, racials)
        Fresh()
        for _, item in ipairs(racials or {}) do table.insert(book[1].items, item) end
        local game = C_Spell.GetSpellName
        C_Spell.GetSpellName = function(id) return NAMES[id] or game(id) end
        _G.UnitClass = function() return class, class end
        -- What your pet knows, in the pet's spellbook.
        _G.Enum.SpellBookSpellBank.Pet = 1
        C_SpellBook.IsSpellKnown = function(id, bank) return bank == 1 and petKnows[id] == true end
        ns = Load(saved or { useBars = true, notesSeen = "dev", helpSeen = true })
        B, Sp, db = ns.Bars, ns.Spells, ForeverEnhancedCooldownManagerDB
    end
    local function List(key) return table.concat(ns.BarData(key).spells, ",") end
    local function Custom(name) return Joined(db.custom and db.custom[name]) end
    local function IDs(set)
        local list = {}
        for id in pairs(set or {}) do list[#list + 1] = id end
        table.sort(list)
        return table.concat(list, ",")
    end
    -- What each of a bar's container groups that's switched on watches.
    local function Watched(key)
        local bar = B:Get(key)
        local s, out = S[bar.container], {}
        for i = 1, bar.groups do
            local group = s.groups["g" .. i]
            if group.enabled then out[#out + 1] = "g" .. i .. " " .. IDs(group.filters and group.filters.includeSpellIDs) end
        end
        return table.concat(out, " | ")
    end
    -- The groups that light for these auras, by ID: buffs on you, or your
    -- debuffs on the target.
    local function Lit(key, ...)
        local bar = B:Get(key)
        local s, auras, out = S[bar.container], {}, {}
        for _, id in ipairs({ ... }) do auras[#auras + 1] = { id = id, harmful = key == "debuff", mine = key == "debuff" } end
        s.Update(auras)
        for i = 1, bar.groups do
            if #s.groups["g" .. i].active > 0 then out[#out + 1] = "g" .. i end
        end
        return table.concat(out, " ")
    end
    local function Said(key, text)
        local ok, message = B:Add(key, text)
        return tostring(ok) .. " " .. message
    end

    -- A rogue's poisons, added by name on the Debuffs bar (the page's search
    -- offers them): each lights for its debuff on the target. Wound Poison's
    -- later ranks are spells of other names (Wound Poison II...), but their
    -- debuffs are all called Wound Poison: by name, it lights for every one.
    Start("ROGUE", nil, { { name = "Vanish", subName = "Rank 1", spellID = 1856, iconID = 1 },
        { name = "Vanish", subName = "Rank 2", spellID = 1857, iconID = 1 } })
    Equal(Said("debuff", "Deadly Poison") .. " | " .. Custom("Deadly Poison") .. " | " .. Watched("debuff"),
        "true Added Deadly Poison to Debuffs. | 2835 | g1 2818,2835,434312", "Deadly Poison by name: it watches its debuff too")
    Equal(Lit("debuff", 2818) .. " | " .. tostring(Sp:Pin(2818, "debuff")) .. " " .. Said("debuff", "2818") .. " | " .. List("debuff")
        .. " | " .. Watched("debuff"), "g1 | nil true Added Deadly Poison to Debuffs. | Deadly Poison | g1 2818,2835,434312",
        "your Deadly Poison on the target lights it; its ID typed after goes in with it, not on an icon of its own")
    -- (Since 2026-11-13 the debuffs are in ns.RANKS under Wound Poison too,
    -- but no one casts one (ns.DEBUFF_AURAS), so the name is still kept by
    -- the craft 13220, not rank 4's debuff.)
    Said("debuff", "Wound Poison")
    Equal(Custom("Wound Poison") .. " | " .. Watched("debuff") .. " | " .. Lit("debuff", 13224) .. " | " .. Lit("debuff", 13218),
        "13220 | g1 2818,2835,434312 | g2 13218,13220,13222,13223,13224 | g2 | g2", "Wound Poison by name lights for rank 4's debuff, and rank 1's")
    -- Vanish's stealth is its own spell too: its buff time on the Cooldowns
    -- bar watches it, for Vanish and for Vanish fixed at rank 1.
    B:Assign("Vanish", "cd")
    B:Assign("Vanish@1", "cd")
    B:SetOption("cd", "showAuras", true)
    local slots = S[B:Get("cd").auraContainers.p].slots
    Equal(IDs(slots.p1.filters.includeSpellIDs) .. " | " .. IDs(slots.p2.filters.includeSpellIDs), "1856,1857,11327,11329 | 1856,11327,11329",
        "Vanish's buff time watches its stealth, at either rank")
    Equal(#printed, 0, "no errors")

    -- A warrior's Bloodrage on the Buffs bar, and its buff time over its icon
    -- on the Cooldowns bar.
    Start("WARRIOR")
    Said("buff", "Bloodrage")
    Equal(Watched("buff") .. " | " .. Lit("buff", 29131) .. " | " .. tostring(Sp:Pin(29131, "buff")) .. " " .. List("buff"),
        "g1 2687,29131 | g1 | nil Bloodrage", "Bloodrage lights for its rage buff, and that buff's ID isn't pinned beside it")
    B:Assign("Bloodrage", "cd")
    B:SetOption("cd", "showAuras", true)
    local made = B:Get("cd").auraContainers
    local p1 = made and S[made.p].slots.p1
    Equal(tostring(p1 and p1.enabled) .. " " .. IDs(p1 and p1.filters.includeSpellIDs), "true 2687,29131",
        "on the Cooldowns bar its buff time watches the rage buff too")
    -- Show only when I can't afford it (a player's idea): no time over the
    -- bar's hidden icons, the tick kept; unticked, back.
    B:SetOption("cd", "onlyShort", true)
    local short = tostring(p1 and p1.enabled) .. " " .. tostring(ns.BarData("cd").showAuras)
    B:SetOption("cd", "onlyShort", false)
    Equal(short .. " " .. tostring(p1 and p1.enabled), "false true true",
        "Show only when I can't afford it: its buff time off, the tick kept; back once unticked")
    Equal(#printed, 0, "no errors")

    -- Ghostly Strike's second buff (a player's report, 11 Dec 2026): 1329326
    -- lets Ambush or Garrote go out of stealth and is used up by either,
    -- while the dodge buff (14278) stays. Typed by its ID it's an icon of its
    -- own, lit by that buff only; Ghostly Strike by name still lights for both.
    Start("ROGUE", nil, { { name = "Ghostly Strike", subName = "", spellID = 14278, iconID = 1 } })
    Said("buff", "Ghostly Strike")
    Equal(Said("buff", "1329326") .. " | " .. List("buff") .. " | " .. Watched("buff") .. " | " .. Lit("buff", 1329326)
        .. " | " .. Lit("buff", 14278), "true Added Ghostly Strike (ID 1329326) to Buffs. | Ghostly Strike,Ghostly Strike#1329326"
        .. " | g1 14278,1329326 | g2 1329326 | g1 g2 | g1",
        "Ghostly Strike's Ambush buff by ID: its own icon, dark once used up while the dodge buff stays")
    Equal(#printed, 0, "no errors")
    -- Death Wish's aura is hidden from addons (seen on Squirt's server, 3 Dec
    -- 2026), so its icon goes by your cast (Cast times): 30 seconds with the
    -- gold edge from the moment you cast it, in a fight too, then its own
    -- cooldown. Nothing for another spell's cast, none while Show buff and
    -- debuff time is off or the icon is ticked Cooldown only, and dying clears it.
    Start("WARRIOR", nil, { { name = "Bloodrage", subName = "", spellID = 2687, iconID = 1 },
        { name = "Death Wish", subName = "", spellID = 12328, iconID = 1 } })
    B:Assign("Bloodrage", "cd")
    B:Assign("Death Wish", "cd")
    local cdBar = B:Get("cd")
    local function Wish()
        for i = 1, cdBar.count do
            local icon = cdBar.icons[i]
            if icon.name == "Death Wish" then
                local parts = icon.castParts
                if not parts then return "none" end
                return tostring(S[parts.frame].shown) .. "/" .. tostring(Last(parts.cooldown, "SetCooldown", 2))
            end
        end
        return "missing"
    end
    local function Rage()
        for i = 1, cdBar.count do
            if cdBar.icons[i].name == "Bloodrage" then return cdBar.icons[i].castParts and "made" or "none" end
        end
    end
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-0-0-0", 12328)
    local untickedCast = Wish()
    B:SetOption("cd", "showAuras", true)
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-0-0-0", 2687)
    local otherCast = Wish() .. " " .. Rage()
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-0-0-0", 12328)
    local cast = Wish()
    B:SetCooldownOnly("cd", "Death Wish", true)
    local coolOnly = Wish()
    B:SetCooldownOnly("cd", "Death Wish", false)
    local back = Wish()
    Fire("PLAYER_DEAD")
    Equal(untickedCast .. " | " .. otherCast .. " | " .. cast .. " | " .. coolOnly .. " | " .. back .. " | " .. Wish(),
        "none | none none | true/30 | false/30 | true/30 | false/30",
        "Death Wish's 30 seconds from your cast, only with the tick on and not for Bloodrage; Cooldown only hides it; dying clears it")
    -- Over once its 30 seconds have passed: a relayout then leaves it hidden.
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-0-0-0", 12328)
    clock = clock + 31
    B:Relayout("cd")
    clock = clock - 31
    Equal(Wish() .. " " .. tostring(cdBar.auraContainers and cdBar.auraContainers.s), "false/30 nil",
        "after 30 seconds it stays hidden, and no extra aura container is made")
    Equal(#printed, 0, "no errors")

    -- Ranks of one aura join one icon, as in 1.5.6: a totem's buff and a
    -- talent's aura added by one rank's ID light for every rank, and the
    -- next rank's ID goes in with it. Well Fed from any food the same. The
    -- two Energized are two spells: the second still goes on as its own.
    Start("WARRIOR")
    Equal(Said("buff", "8076") .. " | " .. Custom("Strength of Earth") .. " | " .. Watched("buff") .. " | "
        .. Lit("buff", 25362), "true Added Strength of Earth to Buffs. | 8076 | g1 8076,8162,8163,10441,25362 | g1",
        "Strength of Earth by its first rank: lit by every rank")
    Equal(tostring(Sp:Pin(25362, "buff")) .. " | " .. Said("buff", "25362") .. " | " .. List("buff") .. " | " .. Custom("Strength of Earth")
        .. " | " .. B:Get("buff").count, "nil | true Added Strength of Earth to Buffs. | Strength of Earth | 8076,25362 | 1",
        "rank 5 by its ID: not pinned, it joins the one icon")
    Said("buff", "19506")
    Equal(tostring(Sp:Pin(20906, "buff")) .. " | " .. Said("buff", "20906") .. " | " .. List("buff") .. " | " .. Lit("buff", 1299346),
        "nil | true Added Trueshot Aura to Buffs. | Strength of Earth,Trueshot Aura | g2", "Trueshot Aura's ranks the same")
    Said("buff", "1248406")
    Equal(tostring(Sp:Pin(1248420, "buff")) .. " | " .. Said("buff", "1248420") .. " | " .. List("buff") .. " | "
        .. Lit("buff", 19709), "nil | true Added Well Fed to Buffs. | Strength of Earth,Trueshot Aura,Well Fed | g3",
        "Well Fed from another food joins the one icon, lit by any food's")
    Said("buff", "1259691")
    Equal(Said("buff", "1270842") .. " | " .. List("buff") .. " | " .. Sp:Find("Energized#1270842").name,
        "true Added Energized (ID 1270842) to Buffs. | Strength of Earth,Trueshot Aura,Well Fed,Energized,Energized#1270842"
        .. " | Energized (ID 1270842)", "the second Energized still goes on as its own icon, named by its ID")
    Equal(#printed, 0, "no errors")

    -- Well Fed by name (a player's report, 17 Nov 2026: missing from the
    -- Buffs bar's search): no one learns it, so it's offered and found by the
    -- game's name for any food's buff, and lights for every food's.
    Start("WARRIOR")
    local offered = "no"
    for _, item in ipairs(Sp:Suggest("well f", 50)) do
        if item.name == "Well Fed" then offered = "yes" end
    end
    Equal(offered .. " | " .. Said("buff", "Well Fed") .. " | " .. List("buff") .. " | " .. Lit("buff", 19709) .. " | "
        .. Lit("buff", 1248420) .. " | " .. Lit("buff", 1225782), "yes | true Added Well Fed to Buffs. | Well Fed | g1 | g1 | g1",
        "Well Fed offered while typing, added by name, lit by any food's buff (a feast's too)")
    Equal(#printed, 0, "no errors")

    -- A consumable's buff by name beside it (a player's ask, 25 Nov 2026:
    -- "elixir" and "mongoose" found nothing in the add box): nobody casts
    -- one, so it's offered and found by the game data's name for it
    -- (ns.ITEM_BUFFS), and the icon lights for its own buff only, not
    -- another elixir's. Its ID typed after goes to that icon, and a flask
    -- beside it is an icon of its own.
    Start("WARRIOR")
    offered = "no"
    for _, item in ipairs(Sp:Suggest("mongoose", 50)) do
        if item.name == "Elixir of the Mongoose" then offered = "yes " .. tostring(item.spellID) end
    end
    Equal(offered .. " | " .. Said("buff", "Elixir of the Mongoose") .. " | " .. List("buff") .. " | "
        .. Custom("Elixir of the Mongoose") .. " | " .. Watched("buff") .. " | " .. Lit("buff", 17537) .. "/" .. Lit("buff", 17538),
        "yes 17538 | true Added Elixir of the Mongoose to Buffs. | Elixir of the Mongoose | 17538 | g1 17538 | /g1",
        "the elixir offered while typing, added by name, watching and lit by its own buff, not Brute Force's")
    Equal(tostring(Sp:Pin(17538, "buff")) .. " | " .. Said("buff", "17538") .. " | " .. B:Get("buff").count .. " | "
        .. Said("buff", "Flask of the Titans") .. " | " .. Watched("buff") .. " | " .. Lit("buff", 17626),
        "nil | true Elixir of the Mongoose is already on Buffs. | 1 | true Added Flask of the Titans to Buffs. | "
        .. "g1 17538 | g2 17626 | g2", "its ID after is the same icon, and a flask goes on as its own, lit by its buff")
    -- Where two consumables give a buff of one name, one icon watches both
    -- (the game data joins them by name): Fire Protection lights for the
    -- greater potion's buff as well as the potion's, so a raid's icon isn't
    -- dark for whoever drank the other one.
    Start("WARRIOR")
    Equal(Said("buff", "Fire Protection") .. " | " .. Watched("buff") .. " | " .. Lit("buff", 7233) .. "/" .. Lit("buff", 17543),
        "true Added Fire Protection to Buffs. | g1 7233,17543 | g1/g1",
        "both fire protection potions light the one icon")
    -- An elixir's buff by its ID while it isn't on you (Oleg, 11 Dec 2026:
    -- 17539 found nothing): the game has no name for it, so the game data's.
    Start("WARRIOR")
    Equal(tostring(C_Spell.GetSpellName(17539)) .. " | " .. tostring(Sp:ItemBuffName(17539)) .. " | "
        .. tostring((Sp:Resolve("17539"))) .. " | " .. Said("buff", "17539") .. " | " .. Watched("buff") .. " | "
        .. Lit("buff", 17539) .. " | " .. tostring(Sp:ItemBuffName(12345678)),
        "nil | Greater Arcane Elixir | Greater Arcane Elixir | true Added Greater Arcane Elixir to Buffs. | g1 17539 | g1 | nil",
        "an elixir's buff ID with no name from the game is found by the game data's name, added and lit")
    Equal(#printed, 0, "no errors")

    -- The totem's Frost Resistance shares its name with a hunter's pet's
    -- passive, which is what the data's ranks hold under it: its own ranks
    -- still join one icon.
    Start("WARRIOR")
    Equal(Said("buff", "8182") .. " | " .. tostring(Sp:Pin(10477, "buff")) .. " | " .. Said("buff", "10477") .. " | " .. List("buff")
        .. " | " .. Custom("Frost Resistance") .. " | " .. Lit("buff", 10477) .. " | " .. B:Get("buff").count,
        "true Added Frost Resistance to Buffs. | nil | true Added Frost Resistance to Buffs. | Frost Resistance | 8182,10477 | g1 | 1",
        "Frost Resistance by rank 1's ID, then rank 3's: one icon, lit by either")
    Equal(#printed, 0, "no errors")

    -- Prayer of Mending by name, whoever casts it on you: its casts put no
    -- aura on anyone, and later ranks name only the first rank's buff.
    Start("WARRIOR")
    Said("buff", "Prayer of Mending")
    Equal(Lit("buff", 401877) .. " | " .. Lit("buff", 1240849), "g1 | g1", "lit by the first rank's buff, and the third's")

    -- The Skyborne's racials in the spellbook, on the Buffs bar: each lights
    -- for both buffs it gives, and the two Energized still go on one each.
    Start("DRUID", nil, { { name = "Read Leyline", subName = "Racial", spellID = 1259705, iconID = 1 },
        { name = "Skysight", subName = "Racial", spellID = 1259686, iconID = 1 } })
    B:SetAura("buff", "Read Leyline", true)
    B:SetAura("buff", "Skysight", true)
    Equal(Watched("buff") .. " | " .. Lit("buff", 1270842) .. " | " .. Lit("buff", 1259691) .. " | " .. Lit("buff", 1259688) .. " | "
        .. Lit("buff", 1270893), "g1 1259691,1259705,1270842 | g2 1259686,1259688,1270893 | g1 | g1 | g2 | g2",
        "Read Leyline lights for either Energized, Skysight for either Elemental Blessing")
    Said("buff", "1259691")
    Equal(Said("buff", "1270842") .. " | " .. List("buff") .. " | " .. Custom("Energized"),
        "true Added Energized (ID 1270842) to Buffs. | Read Leyline,Skysight,Energized,Energized#1270842 | 1259691",
        "beside them, the two Energized still go on one each")
    Equal(#printed, 0, "no errors")

    -- The same under build 70753's names: each racial lights for its
    -- Attuned or Charged by ID, whatever your game calls them.
    NAMES[1259691], NAMES[1270893] = "Attuned", "Charged"
    Start("DRUID", nil, { { name = "Read Leyline", subName = "Racial", spellID = 1259705, iconID = 1 },
        { name = "Skysight", subName = "Racial", spellID = 1259686, iconID = 1 } })
    B:SetAura("buff", "Read Leyline", true)
    B:SetAura("buff", "Skysight", true)
    Equal(Lit("buff", 1259691) .. " | " .. Lit("buff", 1270842) .. " | " .. Lit("buff", 1270893) .. " | " .. Lit("buff", 1259688),
        "g1 | g1 | g2 | g2", "Read Leyline lights for Attuned and Energized, Skysight for Charged and Elemental Blessing")
    NAMES[1259691], NAMES[1270893] = "Energized", "Elemental Blessing"
    Equal(#printed, 0, "no errors")

    -- A hunter's pet abilities: on the Cooldowns bar each goes by the pet's
    -- own spell, the one with the cooldown. Added by its ID, that ID; by
    -- name, the highest rank your pet knows; saved by a Beast Training
    -- spell before (Bite's 17254), the pet's highest rank.
    petKnows = { [17261] = true, [14921] = true }
    Start("HUNTER")
    Said("cd", "17261")
    Equal(Custom("Bite") .. " " .. Sp:Find("Bite").spellID .. " | " .. Said("util", "Growl") .. " | " .. Custom("Growl") .. " "
        .. Sp:Find("Growl").spellID, "17261 17261 | true Added Growl to Utility. | 14921 14921",
        "pet Bite by its ID goes by that ID; Growl by name, by your pet's (not a druid's 6795)")
    local calls = {}
    for _, id in ipairs(cooldownCalls) do calls[id] = true end
    Equal(tostring(calls[17261]) .. " " .. tostring(calls[14921]) .. " " .. tostring(calls[17268]), "true true nil",
        "their cooldowns asked of the pet's spells, not a Beast Training one")
    Said("buff", "Furious Howl")
    Said("debuff", "Scorpid Poison")
    Equal(Lit("buff", 24604) .. " | " .. Lit("debuff", 24587) .. " | " .. Custom("Scorpid Poison"),
        "g1 | g1 | 24587", "by name, Furious Howl lights for its buff and Scorpid Poison for its debuff, every rank")
    petKnows = {}
    Start("HUNTER", { useBars = true, notesSeen = "dev", everyone = "Old", custom = { Bite = { 17254 } },
        profiles = { Old = { cd = { "Bite" }, util = {}, buff = {}, debuff = {}, joins = {} } } })
    -- On a cooldown bar it shows only while a pet that knows it is out
    -- (Squirt, 2026-11-13: "Yea plz same as lock"; it showed with no pet).
    local away = Sp:Find("Bite").spellID .. " " .. tostring(Sp:ForMe("Bite", "cd"))
    petKnows = { [17261] = true }
    Equal(away .. " | " .. tostring(Sp:ForMe("Bite", "cd")), "17261 false | true",
        "Bite saved by its Beast Training spell: the pet's highest rank, shown on Cooldowns only while the pet out knows it")
    petKnows = {}
    -- With no pet out, Growl by name is still the pet's: the data's highest
    -- rank with a cooldown, not a druid's first. (Hidden till a pet that
    -- knows it is out, which the add says: Spells.lua S:PetAway.)
    Equal(Said("util", "Growl") .. " | " .. Custom("Growl") .. " " .. Sp:Find("Growl").spellID,
        "true Added Growl to Utility. It shows while a pet that knows it is out. | 14921 14921",
        "Growl by name with the pet away: the pet's top rank")
    -- Saved by name before (1.5.7 remembered the data's first rank: a
    -- druid's Growl and Dash, a warrior's Charge), or at a rank the pet out
    -- now has passed (Bite at rank 4): each goes by the rank the pet knows.
    petKnows = { [14921] = true, [27685] = true, [23110] = true, [17261] = true }
    Start("HUNTER", { useBars = true, notesSeen = "dev", everyone = "Old",
        custom = { Growl = { 6795 }, Charge = { 100 }, Dash = { 1850 }, Bite = { 17257 } },
        profiles = { Old = { cd = { "Bite" }, util = { "Growl", "Charge", "Dash" }, buff = {}, debuff = {}, joins = {} } } })
    B:RefreshAll()
    calls = {}
    for _, id in ipairs(cooldownCalls) do calls[id] = true end
    Equal(Sp:Find("Growl").spellID .. " " .. Sp:Find("Charge").spellID .. " " .. Sp:Find("Dash").spellID .. " " .. Sp:Find("Bite").spellID
        .. " | " .. tostring(calls[14921] and calls[27685] and calls[23110] and calls[17261]) .. " "
        .. tostring(calls[6795] or calls[100] or calls[1850] or calls[17257]), "14921 27685 23110 17261 | true nil",
        "saved by a druid's or warrior's rank, or the pet's old one: the pet's own spells, and their cooldowns asked of them")
    Equal(#printed, 0, "no errors")

    -- The fox's Trickster's Dance (Squirt's call for a hunter's pets,
    -- 2026-11-13): ns.RANKS holds the hunter's Beast Training spell
    -- (1310617, no cooldown), ns.PET_SPELLS the fox's own (1310612, three
    -- minutes). By name with no pet out it's remembered by the fox's and
    -- goes by it; with the fox out its cooldown is asked of that one.
    NAMES[1310612] = "Trickster's Dance"
    petKnows = {}
    Start("HUNTER")
    local dance = Said("cd", "Trickster's Dance") .. " " .. Custom("Trickster's Dance") .. " " .. Sp:Find("Trickster's Dance").spellID
        .. " " .. tostring(Sp:ForMe("Trickster's Dance", "cd"))
    petKnows = { [1310612] = true }
    B:Rebuild()
    B:RefreshAll()
    calls = {}
    for _, id in ipairs(cooldownCalls) do calls[id] = true end
    Equal(dance .. " | " .. tostring(Sp:ForMe("Trickster's Dance", "cd")) .. " " .. tostring(calls[1310612]) .. " " .. tostring(calls[1310617]),
        "true Added Trickster's Dance to Cooldowns. It shows while a pet that knows it is out. 1310612 1310612 false | true true nil",
        "the fox's Trickster's Dance by name: the fox's own spell, shown and its cooldown asked once the fox is out")
    petKnows = {}
    NAMES[1310612] = nil
    Equal(#printed, 0, "no errors")

    -- A warlock's demons' abilities (Squirt's call, 2026-11-13): on a
    -- cooldown bar Spell Lock's cooldown is asked of the felhunter's own
    -- spell, never of its silence (24259). Added by name with the imp out,
    -- each is remembered by its demon's spell, and on the Debuffs bar still
    -- lights for its debuff on the target, as before.
    petKnows = { [19244] = true, [19647] = true }
    Start("WARLOCK")
    local locked = Said("cd", "Spell Lock")
    B:RefreshAll()
    calls = {}
    for _, id in ipairs(cooldownCalls) do calls[id] = true end
    locked = locked .. " " .. tostring(calls[19647]) .. " " .. tostring(calls[24259])
    petKnows = { [3110] = true, [4511] = true }
    Start("WARLOCK")
    Equal(locked .. " | " .. Said("debuff", "Seduction") .. " | " .. Said("debuff", "Spell Lock") .. " | " .. Custom("Seduction") .. " "
        .. Custom("Spell Lock") .. " | " .. Watched("debuff") .. " | " .. Lit("debuff", 6358) .. " | " .. Lit("debuff", 24259),
        "true Added Spell Lock to Cooldowns. true nil | true Added Seduction to Debuffs. | true Added Spell Lock to Debuffs. | 6358 19647"
        .. " | g1 6358 | g2 19647,24259 | g1 | g2", "Spell Lock's cooldown asked of the felhunter's spell; with the imp out, Seduction"
        .. " and Spell Lock by name light for their debuffs on the Debuffs bar")
    petKnows = {}
    Equal(#printed, 0, "no errors")

    -- Saved by the trap debuffs' old names (build 70291 dropped "Effect",
    -- build 70707 Explosive Trap's too): each still watches every rank, and
    -- is still a hunter's only.
    local old = { useBars = true, notesSeen = "dev", everyone = "Old",
        custom = { ["Immolation Trap Effect"] = { 13797 }, ["Freezing Trap Effect"] = { 3355 }, ["Explosive Trap Effect"] = { 13812 } },
        profiles = { Old = { cd = {}, util = {}, buff = {}, joins = {},
            debuff = { "Immolation Trap Effect", "Freezing Trap Effect", "Explosive Trap Effect" } } } }
    Start("HUNTER", old)
    local burns, freezes = Sp:Find("Immolation Trap Effect").ids, Sp:Find("Freezing Trap Effect").ids
    local fires = Sp:Find("Explosive Trap Effect").ids
    Equal(tostring(Has(burns, 13797, 14298, 14299, 14300, 14301)) .. " " .. tostring(Has(freezes, 3355, 14308, 14309)) .. " "
        .. tostring(Has(fires, 13812, 14314, 14315)) .. " | " .. Lit("debuff", 14301) .. " | " .. Lit("debuff", 14309) .. " | "
        .. Lit("debuff", 14315) .. " | " .. tostring(Sp:ForMe("Explosive Trap Effect", "debuff")), "true true true | g1 | g2 | g3 | true",
        "each lights for its top rank, as for its first")
    Start("DRUID", old)
    Equal(tostring(Sp:ForMe("Immolation Trap Effect", "debuff")) .. " " .. tostring(Sp:ForMe("Explosive Trap Effect", "debuff")) .. " "
        .. B:Get("debuff").count, "false false 0", "a druid sharing the profile doesn't see them")
    Equal(#printed, 0, "no errors")

    -- Build 70425 renamed the Skyborne's Read Ley Line (Read Leyline) and
    -- the paladin's Blessing of Salvation and Greater Blessing of Salvation
    -- (Salvation and Mass Salvation), keeping their IDs; and brought Frost
    -- Blast, Revoke, a fourth Mana Tide Totem (its buff one of the Mana Tide
    -- family) and Reckoning's buff. Build 70707 took Frost Blast out of the
    -- spellbook, and since the 30 Oct hotfix no trainer teaches Salvation,
    -- Mass Salvation, Blessing of Light, Greater Blessing of Light or Revoke
    -- (build 70753's data has no name for them): no one learns them, so the
    -- data offers none of them.
    Equal(tostring(data.RANKS["Read Ley Line"]) .. " " .. Joined(data.RANKS["Read Leyline"]) .. " " .. tostring(data.SPELL_RACES["Read Leyline"])
        .. " | " .. tostring(data.RANKS["Blessing of Salvation"]) .. " " .. tostring(data.RANKS["Greater Blessing of Salvation"]) .. " "
        .. Joined(data.RANKS.Salvation) .. " " .. Joined(data.RANKS["Mass Salvation"]) .. " " .. tostring(data.SPELL_CLASSES["Mass Salvation"]),
        "nil 1259705 95 | nil nil none none nil", "the new name, the same ID; neither Salvation is taught now")
    Equal(Joined(data.RANKS["Frost Blast"]) .. " " .. tostring(Has(data.DEBUFFS.MAGE, "Frost Blast")) .. " | " .. Joined(data.RANKS.Revoke)
        .. " " .. tostring(data.SPELL_CLASSES.Revoke) .. " " .. Joined(data.RANKS["Blessing of Light"]) .. " "
        .. Joined(data.RANKS["Greater Blessing of Light"]) .. " " .. tostring(data.SPELL_CLASSES["Blessing of Light"]) .. " | "
        .. Joined(data.RANKS["Mana Tide Totem"]) .. " " .. Joined(FamilyOf(1325257)) .. " | " .. Joined(data.PASSIVE_BUFFS[20177]),
        "none false | none nil none none nil | 16190,17354,17359,1325256 16191,17355,17360,1325257 | 1326084",
        "Frost Blast gone; Revoke and both Blessings of Light no longer taught; Mana Tide's fourth rank, Reckoning's buff")
    -- And build 70707's own: Blood Fury's cooldown 3 min to 2, Ice Lance's
    -- first rank on an 8 sec cooldown (its later ranks' too, from the 30 Oct
    -- hotfix, in the data since build 70753), the mage's Improved Fireball and Elemental Precision renamed
    -- (passive talents, nothing to track), and Piercing Ice and Arcane Focus
    -- out of the tree (Tools/GenerateRanks.mjs OUT_OF_TREE: their rows are
    -- still in the data).
    Equal(tostring(data.COOLDOWNS[20572]) .. " | " .. tostring(data.COOLDOWNS[1312002]) .. " " .. tostring(data.COOLDOWNS[400640])
        .. " " .. tostring(data.COOLDOWNS[1240047]) .. " | " .. tostring(data.RANKS["Improved Fireball"]) .. " "
        .. Joined(data.PASSIVES.Accelerant) .. " " .. tostring(data.PASSIVES["Elemental Precision"]) .. " "
        .. tostring(Has(data.PASSIVES.Precision, 29438)),
        "120 | 8 8 8 | nil 11069 nil true", "Blood Fury 2 min, Ice Lance 8 sec at every rank, the two passives under their new names")
    -- Matching Forever's current trainers (2026-11-01): a hunter's Lacerate
    -- (a bleed, no cooldown) beside the druid's, and Feral Charge (Bear) at
    -- 15 sec. Rune-only spells (no one has them: Forever has no runes) are
    -- gone by name, with their debuffs; a real name keeps its seasonal
    -- helper IDs (Fire Blast's, Mutilate's).
    Equal(Joined(data.RANKS.Lacerate) .. " " .. tostring(data.SPELL_CLASSES.Lacerate) .. " "
        .. tostring(Has(data.DEBUFFS.HUNTER, "Lacerate")) .. " " .. tostring(data.COOLDOWNS[24118]) .. " | "
        .. Joined(data.RANKS["Feral Charge (Bear)"]) .. " " .. tostring(data.COOLDOWNS[16979]) .. " "
        .. tostring(data.SPELL_CLASSES["Feral Charge (Bear)"]),
        "414647,24118,1328617,24119,1328616,24120,414644,1235826,1299332,1235827 DRUID HUNTER true nil | 16979 15 DRUID",
        "the hunter's Lacerate and Feral Charge (Bear) are in the tables, beside the druid's five")
    -- Build 70753's own: Ferocious Bite's new first rank, Primal Bite's fourth
    -- gone, Holy Shield's fourth at 10 sec, Oath of Light a paladin's (both
    -- with no class in the data: CLASSLESS), Poised, Shifting Power 8 sec,
    -- Twist of Light under its new name, and Berserk and Improved Seal of
    -- Fury gone from their trees (OUT_OF_TREE).
    Equal(Joined(data.RANKS["Ferocious Bite"]) .. " | " .. Joined(data.RANKS["Primal Bite"]) .. " " .. tostring(data.COOLDOWNS[1238073])
        .. " | " .. tostring(data.COOLDOWNS[1239570]) .. " " .. Joined(data.RANKS["Oath of Light"]) .. " " .. tostring(data.SPELL_CLASSES["Oath of Light"])
        .. " | " .. tostring(data.SPELL_CLASSES.Poised) .. " " .. tostring(data.COOLDOWNS[1322605]) .. " | " .. tostring(data.RANKS["Twist of Light"])
        .. " " .. Joined(data.RANKS["Unsealed Wrath"]) .. " | " .. tostring(data.RANKS.Berserk) .. " " .. tostring(data.COOLDOWNS[417141]) .. " "
        .. tostring(data.RANKS["Improved Seal of Fury"]) .. " " .. tostring(data.PASSIVES["One-Handed Weapon Specialization"]),
        "1328618,22568,22827,22828,22829,31018 | 407995,1238069,1238070 nil | 10 1328548 PALADIN | DRUID ROGUE 8 | nil 1310735 | nil nil nil nil",
        "the druid's and paladin's changes from build 70753's data")
    -- Blizzard's launch notes' cooldowns, in the data itself since build
    -- 70790; Lava Burst, which they removed, gone with its trainer rows.
    local function Cooldowns(...)
        local out = {}
        for _, id in ipairs({ ... }) do out[#out + 1] = tostring(data.COOLDOWNS[id]) end
        return table.concat(out, ",")
    end
    Equal(Cooldowns(1464, 8820, 11604, 11605, 1240193) .. " | " .. Cooldowns(17364) .. " | " .. Cooldowns(408521, 1239242, 1239243) .. " | "
        .. Cooldowns(437009) .. " | " .. Cooldowns(1238299, 1238300, 1326047),
        "15,15,15,15,15 | 8 | 8,8,8 | 30 | nil,nil,nil", "Slam 15, Stormstrike 8 (build 70959), Riptide 8 (build 71542), Totemic Call 30; Lava Burst gone")
    -- Build 70790: talents only a class's tree holds (no SkillLineAbility row)
    -- are read from the tree, so their procs can be found for the Buffs and
    -- Debuffs bars, each for its own class. One with nothing of its own (Boot
    -- Knife) was a passive with no aura; since build 71346 it leads to its
    -- new buff, 1329285. Reckless Swings (a row with no class)
    -- is the warrior's, with its 15 sec.
    Equal(Joined(data.PASSIVES["Missile Barrage"]) .. " " .. Joined(data.PASSIVE_BUFFS[400588]) .. " " .. tostring(data.SPELL_CLASSES["Missile Barrage"])
        .. " | " .. Joined(data.PASSIVE_BUFFS[408498]) .. " " .. tostring(data.SPELL_CLASSES["Maelstrom Weapon"])
        .. " | " .. Joined(data.PASSIVE_DEBUFFS[1293695]) .. " " .. tostring(data.SPELL_CLASSES["Demonic Brand"])
        .. " | " .. Joined(data.PASSIVES["Boot Knife"]) .. " " .. Joined(data.PASSIVE_BUFFS[1329286]) .. " " .. tostring(data.SPELL_CLASSES["Boot Knife"])
        .. " | " .. Joined(data.RANKS["Reckless Swings"]) .. " " .. tostring(data.COOLDOWNS[1329555]) .. " " .. tostring(data.SPELL_CLASSES["Reckless Swings"])
        .. " " .. tostring(data.PASSIVES["Reckless Swings"]),
        "400588 400589,1326083 MAGE | 408505 SHAMAN | 1293696 WARLOCK | 1329286 1329285 ROGUE | 1329555 15 WARRIOR nil",
        "build 70790's tree-only talents and Reckless Swings")
    -- Unsealed Wrath's stacks (a player's report, 21 Nov 2026): the talent's
    -- Echo of each Seal, which the game's scripts give, light its icon.
    Equal(Joined(data.PASSIVE_BUFFS[1310735]) .. " " .. Joined(data.PASSIVES["Unsealed Wrath"]),
        "1311701,1311703,1311704,1311705,1328198,1328206 1310735", "Unsealed Wrath tracks its six Echo buffs")
    Equal(tostring(data.RANKS["Living Bomb"]) .. " " .. tostring(data.SPELL_CLASSES["Living Bomb"]) .. " "
        .. tostring(Has(data.DEBUFFS.MAGE, "Living Bomb")) .. " " .. tostring(data.RANKS.Starfall) .. " "
        .. tostring(data.NAME_AURAS["Living Bomb"]) .. " | " .. tostring(Has(data.RANKS["Fire Blast"], 2136, 400618)) .. " "
        .. tostring(Has(data.RANKS.Mutilate, 1241582, 399960)), -- Mutilate's rank 2 (build 70790 dropped 1310705-7)
        "nil nil false nil nil | true true", "rune-only names gone; real names keep their seasonal helper IDs")
    -- Rune-only passives go the same way (the add box offered Dance of the
    -- Wicked for its buff); the troll's Regeneration and the paladin's
    -- Vengeance aren't runes and stay.
    Equal(tostring(data.PASSIVES["Dance of the Wicked"]) .. " " .. tostring(data.PASSIVE_BUFFS[412798]) .. " "
        .. tostring(data.AURA_ONLY[412800]) .. " " .. tostring(data.PASSIVES["Secrets of Elune"]) .. " | "
        .. Joined(data.PASSIVES.Regeneration) .. " " .. Joined(data.PASSIVES.Vengeance),
        "nil nil nil nil | 20555 16909,20049", "rune-only passives gone; real passives stay")
    Equal(tostring(data.RANKS["Piercing Ice"]) .. " " .. tostring(data.SPELL_CLASSES["Piercing Ice"]) .. " "
        .. tostring(data.PASSIVES["Piercing Ice"]) .. " " .. tostring(data.PASSIVES["Arcane Focus"]),
        "nil nil nil nil", "Piercing Ice and Arcane Focus, gone from the mage's tree, are in no table")
    NAMES[16191], NAMES[1325257], NAMES[20177] = "Mana Tide", "Mana Tide", "Reckoning"
    Start("SHAMAN")
    Equal(Said("buff", "16191") .. " | " .. Lit("buff", 1325257) .. " | " .. tostring(Sp:AddNote("20177", "buff")) .. " | "
        .. tostring(Sp:AddNote("20177", "cd")), "true Added Mana Tide to Buffs. | g1 | nil | Reckoning is passive. Only its buff"
        .. " can be tracked, on the Buffs bar.", "Mana Tide lights for the fourth totem's; Reckoning goes on the Buffs bar now")
    NAMES[1310735] = "Unsealed Wrath"
    Equal(tostring(Sp:AddNote("1310735", "buff")) .. " | " .. tostring(Sp:AddNote("1310735", "cd")),
        "nil | Unsealed Wrath is passive. Only its buff can be tracked, on the Buffs bar.",
        "Unsealed Wrath goes on the Buffs bar for its Echo stacks, not on Cooldowns")

    -- Saved by the old names: every profile's keys move over as it loads
    -- (each bar's list and each form's, joins, the pulse's ticks and Long, a
    -- pinned one's name), and so do spells added by those names (merged with
    -- the new name's, each ID once). A list holding both keeps the first,
    -- with its join. A paladin who still knows Salvation (since build 70707
    -- no trainer teaches it or Mass Salvation) sees it for its own ID only.
    local function Renamed()
        return { useBars = true, notesSeen = "dev", helpSeen = true, everyone = "Old",
            custom = { ["Blessing of Salvation"] = { 25895, 1038 }, Salvation = { 1038 }, ["Read Ley Line"] = { 1259705 } },
            profiles = {
                Old = { cd = { "Read Ley Line" }, util = {}, buff = { "Blessing of Salvation" }, debuff = {}, joins = {},
                    forms = { [5] = { cd = { "Read Ley Line" } } },
                    pulsePick = { ["Read Ley Line"] = true, Barkskin = true }, pulseStyle = { ["Read Ley Line"] = "long" },
                    spellLook = { ["Read Ley Line"] = { font = "barlow", size = 120 } } },
                Other = { cd = {}, util = { "Read Ley Line#1259705" }, debuff = {},
                    buff = { "Arcane Intellect", "Blessing of Salvation", "Salvation", "Greater Blessing of Salvation" },
                    joins = { buff = { ["Blessing of Salvation"] = true, ["Greater Blessing of Salvation"] = true } },
                    spellLook = { ["Read Ley Line#1259705"] = { size = 90 } } } } }
    end
    local function Keys(set)
        local keys = {}
        for key, value in pairs(set or {}) do keys[#keys + 1] = key .. "=" .. (type(value) == "table" and Joined(value) or tostring(value)) end
        table.sort(keys)
        return table.concat(keys, " ")
    end
    NAMES[1038], NAMES[25895], NAMES[1259705] = "Salvation", "Mass Salvation", "Read Leyline"
    Start("PALADIN", Renamed(), { { name = "Salvation", spellID = 1038, iconID = 1 } })
    local mine, other = db.profiles.Old, db.profiles.Other
    Equal(table.concat(mine.cd, ",") .. " " .. table.concat(mine.forms[5].cd, ",") .. " " .. table.concat(mine.buff, ",") .. " | "
        .. Keys(mine.pulsePick) .. " | " .. Keys(mine.pulseStyle), "Read Leyline Read Leyline Salvation | Barkskin=true Read Leyline=true"
        .. " | Read Leyline=long", "your profile: each list, each form's, the pulse's ticks and Long")
    Equal(table.concat(other.buff, ",") .. " | " .. Keys(other.joins.buff) .. " | " .. table.concat(other.util, ","),
        "Arcane Intellect,Salvation,Mass Salvation | Mass Salvation=true Salvation=true | Read Leyline#1259705",
        "another profile too: the second Salvation gone, the joins kept, a pinned one under its new name")
    Equal(Keys(db.custom), "Read Leyline=1259705 Salvation=1038,25895", "spells added by those names, merged with the new name's")
    -- Each entry's own countdown look (settings per spell) moves with it.
    local function Look(look) return look and (tostring(look.font) .. "/" .. tostring(look.size)) or "none" end
    Equal(Look(mine.spellLook["Read Leyline"]) .. " " .. Look(mine.spellLook["Read Ley Line"]) .. " | "
        .. Look(other.spellLook["Read Leyline#1259705"]) .. " " .. Look(other.spellLook["Read Ley Line#1259705"]),
        "barlow/120 none | nil/90 none", "each entry's own countdown look goes with it to the new name, a pinned one's too")
    Equal(Lit("buff", 1038) .. " | " .. Lit("buff", 25895), "g1 | ",
        "a paladin's Salvation lights for its own ID; Mass Salvation, taught to no one now, no longer comes with it")
    Start("PALADIN", db)
    Equal(table.concat(db.profiles.Old.cd, ",") .. " | " .. Keys(db.custom), "Read Leyline | Read Leyline=1259705 Salvation=1038,25895",
        "loaded again: nothing left to move")

    -- Should an old name turn up after all (nothing saves one now), it still
    -- counts as the new one: Blessing of Salvation lights for Mass Salvation
    -- too, and Read Ley Line is still a Skyborne's racial, for them and kept
    -- by Clear.
    db.profiles.Old.buff[2], db.profiles.Old.cd[2] = "Blessing of Salvation", "Read Ley Line"
    db.custom["Blessing of Salvation"], db.custom["Read Ley Line"], db.custom.Energized = { 1038 }, { 1259691 }, { 1259691 }
    db.profiles.Old.cd[3] = "Energized"
    Sp:Stale()
    local race = _G.UnitRace
    _G.UnitRace = function() return "Skyborne", "Skyborne", 95 end
    local skyborne = tostring(Sp:ForMe("Read Ley Line", "cd"))
    _G.UnitRace = function() return "Human", "Human", 1 end
    Equal(tostring(Has(Sp:Find("Read Ley Line").ids, 1259705, 1270842)) .. " | " .. skyborne .. " " .. tostring(Sp:ForMe("Read Ley Line", "cd"))
        .. " | " .. tostring(Sp:Leftover("Read Ley Line", "cd")) .. " " .. tostring(Sp:Leftover("Energized", "cd")),
        "true | true false | false true", "an old name goes by the new one's IDs (and their auras), races and Clear")
    _G.UnitRace = race
    -- A profile shared from before the new names comes in under them, and so
    -- do the spells it added by name.
    Start("WARRIOR")
    local ok = ns.ImportProfile("Shared", { lists = { cd = { "Read Ley Line" }, util = {}, buff = { "Greater Blessing of Salvation" },
        debuff = {} }, joins = {}, pick = { ["Read Ley Line"] = true }, style = {},
        added = { ["Greater Blessing of Salvation"] = { 25895 } } }, false)
    local shared = db.profiles.Shared
    Equal(tostring(ok) .. " " .. table.concat(shared.cd, ",") .. " " .. table.concat(shared.buff, ",") .. " | " .. Keys(shared.pulsePick)
        .. " | " .. Keys(db.custom) .. " | " .. Lit("buff", 25895), "true Read Leyline Mass Salvation | Read Leyline=true"
        .. " | Mass Salvation=25895 | g1", "a profile shared under the old names comes in under the new ones")
    Equal(#printed, 0, "no errors")

    -- Blizzard's notes for launch rename three more, and which name your game
    -- uses depends on its build and hotfixes (70707 has the old three, 70753
    -- only Unsealed Wrath; a new name may bring a new ID). So a saved key goes
    -- to whichever your spellbook shows, whichever way that is, and nothing
    -- is lost on either side.
    local function Either(name, id)
        return { useBars = true, notesSeen = "dev", helpSeen = true, everyone = "Mine", custom = { [name] = { id or 16166 } },
            profiles = {
                Mine = { cd = { name }, util = {}, buff = { name .. "#16166" }, debuff = {}, joins = {},
                    forms = { [5] = { cd = { name } } }, pulsePick = { [name] = true, Barkskin = true }, pulseStyle = { [name] = "long" },
                    spellLook = { [name] = { font = "barlow", size = 120 } } },
                Other = { cd = {}, util = { name }, buff = {}, debuff = {}, joins = {}, pulsePick = { [name] = true } } } }
    end
    local function Everywhere()
        local mine, other = db.profiles.Mine, db.profiles.Other
        Sp:Fresh()
        return table.concat(mine.cd, ",") .. " " .. table.concat(mine.forms[5].cd, ",") .. " " .. table.concat(mine.buff, ",") .. " "
            .. table.concat(other.util, ",") .. " | " .. Keys(mine.pulsePick) .. " | " .. Keys(mine.pulseStyle) .. " | "
            .. Look(mine.spellLook[next(mine.spellLook)]) .. " " .. tostring(next(mine.spellLook)) .. " | " .. Keys(other.pulsePick) .. " | " .. Keys(db.custom)
    end
    -- What the pulse's list reads for a spell of this name (Tools/TestPulse.lua has the list itself).
    local function Ticked(name)
        return tostring(ns.PulsePicks()[name]) .. " " .. tostring(ns.PulseStyles()[name])
    end
    NAMES[16166] = "Lightning Mastery"
    Start("SHAMAN", Either("Elemental Mastery"), { { name = "Lightning Mastery", spellID = 16166, iconID = 1 } })
    Equal(Everywhere(), "Lightning Mastery Lightning Mastery Lightning Mastery#16166 Lightning Mastery | Barkskin=true Lightning Mastery=true"
        .. " | Lightning Mastery=long | barlow/120 Lightning Mastery | Lightning Mastery=true | Lightning Mastery=16166",
        "the old name saved, your game on the new one: every list, each profile, ticks, Long, look and added spell follow it")
    Equal(Ticked("Lightning Mastery"), "true long", "still ticked for the pulse, and still Long")
    Equal(tostring(Sp:Find("Lightning Mastery").spellID) .. " " .. tostring(Sp:Find("Elemental Mastery")) .. " " .. tostring(Sp:ForMe("Lightning Mastery", "cd"))
        .. " " .. Joined(Sp:Find("Lightning Mastery").ids), "16166 nil true 16166", "the entry goes by the new name, with its ID from the data's old name")
    Start("SHAMAN", db, { { name = "Lightning Mastery", spellID = 16166, iconID = 1 } })
    Equal(table.concat(db.profiles.Mine.cd, ",") .. " | " .. Ticked("Lightning Mastery"), "Lightning Mastery | true long", "loaded again: it stays")
    NAMES[16166] = "Elemental Mastery"
    Start("SHAMAN", Either("Lightning Mastery"), { { name = "Elemental Mastery", spellID = 16166, iconID = 1 } })
    Equal(Everywhere(), "Elemental Mastery Elemental Mastery Elemental Mastery#16166 Elemental Mastery | Barkskin=true Elemental Mastery=true"
        .. " | Elemental Mastery=long | barlow/120 Elemental Mastery | Elemental Mastery=true | Elemental Mastery=16166",
        "the new name saved, your game still on the old one: all of it follows that way too")
    Equal(Ticked("Elemental Mastery"), "true long", "still ticked for the pulse, and still Long")
    -- A new name with a new spell ID, as Totemic Call's new form may be.
    Start("SHAMAN", Either("Totemic Projection"), { { name = "Totemic Call", spellID = 1999999, iconID = 1 } })
    Equal(table.concat(db.profiles.Mine.cd, ",") .. " | " .. Keys(db.profiles.Mine.pulsePick), "Totemic Call | Barkskin=true Totemic Call=true",
        "the key goes by the name your spellbook shows, whatever the ID")
    Start("SHAMAN", Either("Totemic Call"), { { name = "Totemic Projection", spellID = 437009, iconID = 1 } })
    Sp:Fresh()
    Equal(table.concat(db.profiles.Mine.cd, ",") .. " | " .. Ticked("Totemic Projection"), "Totemic Projection | true long", "and the other way")
    -- A passive shows its name too, though it's never an entry of its own.
    Start("PALADIN", Either("Twist of Light", 1310735), { { name = "Unsealed Wrath", spellID = 1310735, iconID = 1, isPassive = true } })
    Sp:Fresh()
    Equal(table.concat(db.profiles.Mine.cd, ",") .. " | " .. Keys(db.custom), "Unsealed Wrath | Unsealed Wrath=1310735", "a passive's name is followed as well")
    Start("PALADIN", Either("Unsealed Wrath", 1310735), { { name = "Twist of Light", spellID = 1310735, iconID = 1, isPassive = true } })
    Sp:Fresh()
    Equal(table.concat(db.profiles.Mine.cd, ",") .. " | " .. tostring(Sp:ForMe("Twist of Light", "cd")) .. " " .. tostring(Sp:ForMe("Unsealed Wrath", "cd")),
        "Twist of Light | false false", "and back, and on a Cooldowns bar either name is a passive with nothing to track")
    -- Showing neither, nothing moves, and either name is still a shaman's;
    -- showing both, they're two spells.
    Start("SHAMAN", Either("Lightning Mastery"))
    Equal(table.concat(db.profiles.Mine.cd, ",") .. " | " .. Keys(db.profiles.Other.pulsePick) .. " | " .. tostring(Sp:AnotherClass("Lightning Mastery")),
        "Lightning Mastery | Lightning Mastery=true | false", "a shaman who hasn't it yet keeps the name as saved")
    Start("PALADIN", Either("Elemental Mastery"))
    Equal(table.concat(db.profiles.Mine.cd, ",") .. " | " .. tostring(Sp:ForMe("Elemental Mastery", "cd")) .. " " .. tostring(Sp:AnotherClass("Totemic Call")),
        "Elemental Mastery | false true", "another class: untouched, and not shown")
    Start("SHAMAN", Either("Elemental Mastery"), { { name = "Elemental Mastery", spellID = 16166, iconID = 1 },
        { name = "Lightning Mastery", spellID = 1999998, iconID = 1 } })
    Equal(table.concat(db.profiles.Mine.cd, ",") .. " " .. tostring(Sp:Find("Lightning Mastery").spellID), "Elemental Mastery 1999998", "both in your spellbook: two spells")
    -- A profile shared under the other name comes in under yours, once known.
    Start("SHAMAN", nil, { { name = "Lightning Mastery", spellID = 16166, iconID = 1 } })
    Sp:Fresh()
    ns.ImportProfile("Shared", { lists = { cd = { "Elemental Mastery" }, util = {}, buff = {}, debuff = {} }, joins = {},
        pick = { ["Elemental Mastery"] = true }, style = {}, added = { ["Elemental Mastery"] = { 16166 } } }, false)
    Equal(table.concat(db.profiles.Shared.cd, ",") .. " | " .. Keys(db.profiles.Shared.pulsePick) .. " | " .. Keys(db.custom),
        "Lightning Mastery | Lightning Mastery=true | Lightning Mastery=16166", "a shared profile under the old name")
    -- A first rank your game hasn't yet doesn't cost a spell its icon.
    local texture = C_Spell.GetSpellTexture
    C_Spell.GetSpellTexture = function(id) if id == 22568 then return 132127 end end
    Equal(tostring(Sp:Icon("Ferocious Bite")), "132127", "Ferocious Bite's icon on a build without its new first rank")
    C_Spell.GetSpellTexture = texture
    Equal(#printed, 0, "no errors")
end)()

-- Added where it can't show ------------------------------------------------------------------------
-- On the Cooldowns and Utility pages a buff's ID (Energized, 1259691) was
-- offered under Other spells, and ticking it said "Added Energized to
-- Cooldowns." Then it was gone: the game never says you know a buff, so it
-- showed for no one, with no row, no icon and no Clear left to take it off,
-- kept in the profile for good. Another class's spell searched by name (a
-- druid's Sprint) did the same. Neither is offered now, adding either is
-- turned away in a drag's words, and Clear takes what was stuck before
-- (but not another class's spell, which shows for the characters that have
-- it). Where the game can't say what you know, it goes on as before. (In a
-- function of its own: this file's main chunk has little room for more locals.)
;(function()
    local NAMES = { [1259691] = "Energized", [1270842] = "Energized", [1259705] = "Read Leyline", [11305] = "Sprint",
        [19244] = "Spell Lock", [12975] = "Last Stand", [1264482] = "Sonic Blast", [20925] = "Holy Shield", [7290] = "Soul Siphon",
        [17767] = "Consume Shadows" }
    local ns, B, w, page, db
    -- A Skyborne druid; with knows, the game says you know your spellbook's
    -- spells (and nothing else), as it does, and your pet the spells in pet.
    local function Start(saved, knows, class, pet)
        Fresh()
        local game = C_Spell.GetSpellName
        C_Spell.GetSpellName = function(id) return NAMES[id] or game(id) end
        if class then _G.UnitClass = function() return class, class end end
        if knows then
            local known = {}
            for _, tab in ipairs(book) do
                for _, item in ipairs(tab.items) do
                    if not item.future then known[item.spellID] = true end
                end
            end
            _G.Enum.SpellBookSpellBank.Pet = 1
            C_SpellBook.IsSpellKnown = function(id, bank)
                if bank == 1 then return (pet or {})[id] == true end
                return bank == 0 and known[id] == true
            end
        end
        ns = Load(saved or { useBars = true, notesSeen = "dev", helpSeen = true })
        B, db = ns.Bars, ForeverEnhancedCooldownManagerDB
        SlashCmdList.FECM("")
        w = FECMFrame
        page = w.pages.bar
    end
    local function Search(text)
        page.search:SetText(text)
        S[page.search].scripts.OnTextChanged(page.search, true)
    end
    -- The list's rows holding the text, ticked, unticked or offered under
    -- Other spells; or the first heading when there are none.
    local function Rows(match)
        local out, heading = {}, nil
        for _, row in ipairs(page.rows) do
            if S[row].shown and S[row.check].shown and (S[row.name].text or ""):lower():find(match, 1, true) then
                out[#out + 1] = S[row.name].text .. " " .. (row.other and "offered" or row.check:GetChecked() and "ticked" or "unticked")
            elseif S[row].shown and not S[row.check].shown then
                heading = heading or S[row.header].text
            end
        end
        return #out > 0 and table.concat(out, " | ") or tostring(heading)
    end
    local function Note(frame)
        local hint = frame.hint
        if type(hint) == "function" then hint = hint(frame) end
        return hint
    end
    local function Said(key, text)
        local ok, message = B:Add(key, text)
        return tostring(ok) .. " " .. message
    end
    local function List(key) return table.concat(ns.BarData(key).spells, ",") end
    local function Custom()
        local out = {}
        for name, ids in pairs(db.custom or {}) do out[#out + 1] = name .. "=" .. table.concat(ids, ",") end
        table.sort(out)
        return table.concat(out, " ")
    end

    -- Neither offered on the Cooldowns or Utility page, and turned away
    -- however it's added: by ID, by name, or held over the bar.
    Start(nil, true)
    w:Select("cd")
    Search("1259691")
    local energized = Rows("energized")
    Search("sprint")
    Equal(energized .. " | " .. Rows("sprint"), "NO MATCHES | NO MATCHES",
        "the Cooldowns page offers neither a buff's ID nor a rogue's spell")
    Equal(table.concat({ Said("cd", "1259691"), Said("util", "1259691"), Said("cd", "Sprint"), select(2, B:CanAdd("util", "1259691")) }, " | "),
        "false Energized can't show on the Cooldowns bar for you. | false Energized can't show on the Utility bar for you."
        .. " | false Sprint can't show on the Cooldowns bar for you. | Energized can't show on the Utility bar for you.",
        "added anyway: turned away in a drag's words, and held over the bar it says the same")
    Equal(List("cd") .. "|" .. List("util") .. "|" .. Custom(), "||", "nothing put on, nothing remembered")
    -- Your own spells still go on, learned or not; the buff still goes on
    -- the Buffs bar, where it shows.
    Search("hurric")
    Equal(Rows("hurricane") .. " | " .. Said("cd", "Hurricane") .. " | " .. table.concat((B:Mine("cd")), ","),
        "Hurricane offered | true Added Hurricane to Cooldowns. | Hurricane",
        "a druid spell not learned yet is still offered, and goes on (greyed)")
    w:Select("buff")
    Search("1259691")
    Equal(Rows("energized") .. " | " .. Said("buff", "1259691"), "Energized (ID 1259691) offered | true Added Energized to Buffs.",
        "on the Buffs page the buff is offered and goes on, as before")
    Equal(select(2, B:Transfer("buff", "cd", "Energized")), "Energized can't show on the Cooldowns bar for you.",
        "dragged from there onto the Cooldowns bar: turned away, as it always was")
    Equal(#printed, 0, "no errors")

    -- An elixir in your bags (a player's report, 11 Dec 2026: typing the
    -- buff's ID on the Buffs page found nothing): the bag item has the
    -- buff's name, and the Buffs page lists no items, yet the item counted
    -- as already listed, so the buff was never offered by ID or by name.
    Start(nil, true)
    NAMES[17539] = "Greater Arcane Elixir"
    bagItems[1] = { itemID = 13454, hyperlink = "|cffffffff|Hitem:13454::::::::|h[Greater Arcane Elixir]|h|r", iconFileID = 1 }
    local itemSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id) if id == 13454 then return "Greater Arcane Elixir" end return itemSpell(id) end
    ns.Spells:Stale()
    w:Select("buff")
    Search("17539")
    local byID = Rows("arcane elixir")
    Search("greater arc")
    Equal(byID .. " | " .. Rows("arcane elixir") .. " | " .. tostring(ns.Spells:Find("item:13454") ~= nil),
        "Greater Arcane Elixir (ID 17539) offered | Greater Arcane Elixir offered | true",
        "with the elixir in your bags, its buff is still offered on the Buffs page by ID and by name")
    Equal(Said("buff", "Greater Arcane Elixir") .. " | " .. List("buff") .. " | " .. tostring(ns.Spells:Resolve("Greater Arcane Elixir", "cd")),
        "true Added Greater Arcane Elixir to Buffs. | Greater Arcane Elixir | item:13454",
        "added by name it goes on as the buff; on the Cooldowns bar the name is still the item")
    w:Select("cd")
    Search("17539")
    Equal(Rows("arcane elixir"), "NO MATCHES", "the Cooldowns page still doesn't offer the buff's ID")
    NAMES[17539] = nil
    Equal(#printed, 0, "no errors")

    -- Stuck before: Energized by name and pinned on cooldown bars, beside a
    -- rogue's Sprint in the shared profile. Clear takes the buffs, which
    -- show for no one, and leaves Sprint for the rogue.
    local stuck = { useBars = true, notesSeen = "dev", helpSeen = true, everyone = "Old",
        custom = { Energized = { 1259691 }, Sprint = { 11305 } },
        profiles = { Old = { cd = { "Energized", "Sprint", "Moonfire" }, util = { "Energized#1270842" }, buff = { "Energized" },
            debuff = {}, joins = {} } } }
    Start(stuck, true)
    Equal(table.concat((B:Mine("cd")), ",") .. " | " .. table.concat(B:Leftovers("cd"), ",") .. " | " .. table.concat(B:Leftovers("util"), ",")
        .. " | " .. table.concat(B:Leftovers("buff"), ","), "Moonfire | Energized | Energized#1270842 | ",
        "Moonfire is yours; the two Energized on cooldown bars show for no one; on the Buffs bar it shows")
    w:Select("util")
    Equal(S[page.count].text .. " | " .. tostring(S[page.clear].shown) .. " | " .. Note(page.clear),
        "Empty | true | Take every icon off Utility, and buffs or debuffs added to it that can't show there. It asks for a second"
        .. " click.", "nothing of yours on Utility, but Clear shows, and says what it takes")
    page.clear:Click()
    page.clear:Click()
    Equal(List("util") .. " | " .. S[w.note].text .. " | " .. tostring(S[page.clear].shown), " | Utility cleared. | false",
        "cleared: the pinned Energized gone, and the button with it")
    w:Select("cd")
    Equal(Note(page.clear), "Take every icon off Cooldowns, and buffs or debuffs added to it that can't show there. It asks for a"
        .. " second click.", "the Cooldowns page's Clear says so too")
    page.clear:Click()
    page.clear:Click()
    Equal(List("cd") .. " | " .. List("buff") .. " | " .. Custom(), "Sprint | Energized | Energized=1259691 Sprint=11305",
        "Moonfire and Energized cleared; the rogue's Sprint stays, and so does Energized on the Buffs bar")
    Equal(tostring(S[page.clear].shown) .. " " .. Note(page.clear), "false Take every icon off Cooldowns. It asks for a second click.",
        "nothing left to take: no Clear, and its note as it was")
    Start(stuck, true, "ROGUE")
    Equal(table.concat((B:Mine("cd")), ",") .. " " .. tostring(ns.Spells:ForMe("Sprint", "cd")), "Sprint true", "the rogue still sees Sprint")
    Equal(#printed, 0, "no errors")

    -- Shared with a hunter and a paladin: the bat's Sonic Blast and the
    -- talent Holy Shield, kept by ID, are spells someone knows, though the
    -- data names no class for them, so a druid's Clear leaves them; a debuff
    -- no one learns, ticked on Utility before, goes. (Soul Siphon's 7290, which
    -- the data links to the warlock's talent; Aftermath's debuff was this one
    -- until 2026-11-13, when it became a warlock's, for the Debuffs search.)
    local shared = { useBars = true, notesSeen = "dev", helpSeen = true, everyone = "Old",
        custom = { ["Sonic Blast"] = { 1264482 }, ["Holy Shield"] = { 20925 }, ["Soul Siphon"] = { 7290 } },
        profiles = { Old = { cd = { "Sonic Blast" }, util = { "Holy Shield", "Soul Siphon" }, buff = {}, debuff = {}, joins = {} } } }
    Start(shared, true)
    Equal("[" .. table.concat((B:Mine("cd")), ",") .. "] [" .. table.concat(B:Leftovers("cd"), ",") .. "] ["
        .. table.concat(B:Leftovers("util"), ",") .. "]", "[] [] [Soul Siphon]", "none of it the druid's; only Soul Siphon's debuff a leftover")
    w:Select("util")
    Equal(Note(page.clear), "Take every icon off Utility, and buffs or debuffs added to it that can't show there. It asks for a second"
        .. " click.", "Clear says it takes debuffs too")
    page.clear:Click()
    page.clear:Click()
    B:Clear("cd")
    Equal(List("cd") .. " | " .. List("util") .. " | " .. Custom(), "Sonic Blast | Holy Shield | Holy Shield=20925 Sonic Blast=1264482",
        "cleared: Soul Siphon's debuff gone; the hunter's Sonic Blast and the paladin's Holy Shield stay")
    Start(shared, true, "HUNTER", { [1264482] = true })
    Equal(table.concat((B:Mine("cd")), ",") .. " " .. tostring(ns.Spells:Leftover("Sonic Blast", "cd")), "Sonic Blast false",
        "the hunter, his bat out, still has it")

    -- What you or your pet don't know yet still goes on the Cooldowns bar,
    -- shown once known, as before: the voidwalker's Consume Shadows while a
    -- warlock's imp is out, Last Stand before a warrior takes the talent.
    -- The page offers each by its ID. (The felhunter's Spell Lock too: its
    -- silence is a warlock's debuff since 2026-11-13, for the Debuffs search,
    -- so the name is a warlock's, but on a cooldown bar it still shows only
    -- while the felhunter is out (Squirt's call, ns.PET_SPELLS). Added by
    -- the felhunter's ID, it goes by that ID, never by the silence no one casts.)
    Start(nil, true, "WARLOCK")
    w:Select("cd")
    Search("17767")
    Equal(Rows("consume shadows") .. " | " .. Said("cd", "17767") .. " | " .. tostring(ns.Spells:ForMe("Consume Shadows", "cd"))
        .. " | " .. Said("cd", "19244") .. " " .. tostring(ns.Spells:ForMe("Spell Lock", "cd")) .. " " .. tostring(ns.Spells:Find("Spell Lock").spellID),
        "Consume Shadows (ID 17767) offered | true Added Consume Shadows to Cooldowns. | false | true Added Spell Lock to Cooldowns. It shows"
        .. " while a pet that knows it is out. false 19244",
        "the voidwalker's Consume Shadows with the imp out: offered and added, hidden until the voidwalker's out (Spell Lock too, by the"
        .. " felhunter's ID, and its add says so)")
    B:TakeOff("cd", "Spell Lock")
    Equal(Said("util", "Consume Shadows") .. " | " .. List("cd") .. " | " .. List("util"),
        "true Added Consume Shadows to Utility. |  | Consume Shadows", "added again by name on Utility, still hidden: it moves there")
    Start(db, true, "WARLOCK", { [17767] = true })
    Equal(table.concat((B:Mine("util")), ","), "Consume Shadows", "the voidwalker out: it shows")
    -- The felhunter's Devour Magic, which no class list names: the game finds
    -- no spell by a name only your pet knows, so the page didn't offer it and
    -- adding it by name failed (a CurseForge comment, 8 Dec 2026). Offered and
    -- added by name now, going by the rank the felhunter knows, shown only
    -- while it's out. Not offered to another class.
    Start(nil, true, "WARLOCK", { [19244] = true, [19505] = true })
    w:Select("cd")
    Search("devour")
    Equal(Rows("devour magic") .. " | " .. Said("cd", "Devour Magic") .. " | " .. table.concat((B:Mine("cd")), ",")
        .. " " .. tostring(ns.Spells:Find("Devour Magic").spellID),
        "Devour Magic offered | true Added Devour Magic to Cooldowns. | Devour Magic 19505",
        "a warlock, his felhunter out: Devour Magic offered, added by name, shown by the rank it knows")
    Start(db, true, "WARLOCK", { [3110] = true })
    Equal(table.concat((B:Mine("cd")), ","), "", "the imp out: Devour Magic hidden, kept")
    Start(db, true, "WARLOCK", { [19736] = true })
    Equal(table.concat((B:Mine("cd")), ",") .. " " .. tostring(ns.Spells:Find("Devour Magic").spellID), "Devour Magic 19736",
        "a felhunter with rank 4: shown by that rank")
    Start(nil, true, "MAGE")
    w:Select("cd")
    Search("devour")
    Equal(Rows("devour magic"), "NO MATCHES", "a mage isn't offered it")
    Equal(#printed, 0, "no errors")
    Start(nil, true, "WARRIOR")
    w:Select("cd")
    Search("12975")
    Equal(Rows("last stand") .. " | " .. Said("cd", "12975"), "Last Stand (ID 12975) offered | true Added Last Stand to Cooldowns.",
        "Last Stand before the talent's taken: offered and added")
    Equal(#printed, 0, "no errors")

    -- A pet's ability on a cooldown bar while no pet that knows it is out
    -- (Spells.lua S:PetAway): hidden on the bar, yet still yours, so its
    -- page lists it ticked, saying when it shows, a search finds it, Clear
    -- shows and takes it, and adding it again says why it isn't showing. A
    -- review of the hunter change (2026-11-13) found none of that: a hunter
    -- who gave up his boar had its Charge stuck in the profile, with no row,
    -- no icon and no Clear left to take it off. A warlock's Spell Lock with
    -- the imp out the same. Another class's (the succubus's Seduction for a
    -- hunter) stays for them; the voidwalker's Consume Shadows, which no
    -- class list names, is as before: hidden, and Clear leaves it.
    NAMES[14921], NAMES[27685], NAMES[19647], NAMES[6358] = "Growl", "Charge", "Spell Lock", "Seduction"
    local function Pets(cd, custom)
        return { useBars = true, notesSeen = "dev", helpSeen = true, everyone = "Old", custom = custom,
            profiles = { Old = { cd = cd, util = {}, buff = {}, debuff = {}, joins = {} } } }
    end
    local function Hunter()
        return Pets({ "Growl", "Charge", "Seduction" }, { Growl = { 14921 }, Charge = { 27685 }, Seduction = { 6358 } })
    end
    -- The list's rows holding the text, ticked or not, with what's said
    -- after the name; "none" when there are none.
    local function Listed(match)
        local out = {}
        for _, row in ipairs(page.rows) do
            if S[row].shown and S[row.check].shown and (S[row.name].text or ""):lower():find(match, 1, true) then
                local note = S[row.where].text or ""
                out[#out + 1] = S[row.name].text .. (row.check:GetChecked() and " ticked" or " unticked") .. (note ~= "" and (" (" .. note .. ")") or "")
            end
        end
        return #out > 0 and table.concat(out, " | ") or "none"
    end
    local function RowOf(name)
        for _, row in ipairs(page.rows) do
            if S[row].shown and S[row.check].shown and S[row.name].text == name then return row end
        end
    end
    local AWAY = "shows while a pet that knows it is out"
    Start(Hunter(), true, "HUNTER")
    w:Select("cd")
    Search("")
    local listed = Listed("growl") .. " | " .. Listed("charge") .. " | " .. Listed("seduction")
    Search("charge")
    Equal(listed .. " | " .. Listed("charge") .. " | " .. S[page.count].text .. " | " .. tostring(S[page.clear].shown) .. " | " .. Note(page.clear)
        .. " | " .. Said("cd", "Charge"), "Growl ticked (" .. AWAY .. ") | Charge ticked (" .. AWAY .. ") | none | Charge ticked (" .. AWAY
        .. ") | Empty | true | Take every icon off Cooldowns, and pet abilities hidden until their pet is out. It asks for a second click."
        .. " | true Charge is already on Cooldowns. It shows while a pet that knows it is out.",
        "no pet out: Growl and Charge hidden on the bar, but listed ticked, saying when they show, and found by a search; Clear shows;"
        .. " adding Charge again says why it isn't showing; the warlock's Seduction isn't listed")
    Search("")
    RowOf("Charge").check:Click()
    local unticked = List("cd")
    page.clear:Click()
    page.clear:Click()
    Equal(unticked .. " | " .. List("cd") .. " | " .. S[w.note].text .. " | " .. Said("cd", "Dash"),
        "Growl,Seduction | Seduction | Cooldowns cleared. | true Added Dash to Cooldowns. It shows while a pet that knows it is out.",
        "Charge unticked, then Clear takes Growl and leaves the warlock's Seduction; Dash added with no pet says when it shows")
    -- A wolf out: Growl shows as usual; the boar's Charge is listed, saying
    -- when it shows, and Clear takes both. A boar out: both show, nothing said.
    Start(Hunter(), true, "HUNTER", { [14921] = true })
    w:Select("cd")
    Search("")
    Equal(Listed("growl") .. " | " .. Listed("charge") .. " | " .. S[page.count].text .. " | " .. Said("cd", "Growl") .. " | " .. Said("cd", "Charge"),
        "Growl ticked | Charge ticked (" .. AWAY .. ") | 1 icon, drag to reorder | true Growl is already on Cooldowns. | true Charge is already on"
        .. " Cooldowns. It shows while a pet that knows it is out.", "a wolf out: Growl shows; the boar's Charge is listed and says why it's hidden")
    page.clear:Click()
    page.clear:Click()
    Equal(List("cd"), "Seduction", "Clear takes Growl and the boar's Charge")
    Start(Hunter(), true, "HUNTER", { [14921] = true, [27685] = true })
    w:Select("cd")
    Search("")
    Equal(Listed("growl") .. " | " .. Listed("charge") .. " | " .. S[page.count].text .. " | " .. Said("cd", "Charge"),
        "Growl ticked | Charge ticked | 2 icons, drag to reorder | true Charge is already on Cooldowns.", "a boar out: both show, as before")
    -- A warlock with the imp out: Spell Lock the same; Consume Shadows as before.
    Start(Pets({ "Spell Lock", "Consume Shadows" }, { ["Spell Lock"] = { 19647 }, ["Consume Shadows"] = { 17767 } }), true, "WARLOCK",
        { [3110] = true })
    w:Select("cd")
    Search("")
    Equal(Listed("spell lock") .. " | " .. Listed("consume") .. " | " .. tostring(S[page.clear].shown) .. " | " .. Said("cd", "Spell Lock"),
        "Spell Lock ticked (" .. AWAY .. ") | none | true | true Spell Lock is already on Cooldowns. It shows while a pet that knows it is out.",
        "the imp out: Spell Lock listed, saying when it shows; the voidwalker's Consume Shadows not listed, as before")
    page.clear:Click()
    page.clear:Click()
    Equal(List("cd"), "Consume Shadows", "Clear takes Spell Lock and leaves Consume Shadows, as before")
    NAMES[14921], NAMES[27685], NAMES[19647], NAMES[6358] = nil, nil, nil, nil
    Equal(#printed, 0, "no errors")

    -- Where the game can't say what you know, a buff's ID goes on the
    -- Cooldowns bar as before, and shows (ticked, so it can be taken off).
    Start(nil, false)
    w:Select("cd")
    Search("1259691")
    Equal(Rows("energized") .. " | " .. Said("cd", "1259691") .. " | " .. table.concat((B:Mine("cd")), ","),
        "Energized (ID 1259691) offered | true Added Energized to Cooldowns. | Energized", "the game can't say: offered and added, and shown")
    Equal(#printed, 0, "no errors")
end)()

-- Only show missing: buffs only while they're not on you ---------------------------------------------
-- A CurseForge comment asked for the Buffs bar to show a buff only while
-- it's missing (Fortitude, Inner Fire, Mark of the Wild: any of them). Out of
-- a fight the addon reads which entries are on you (GetPlayerAuraBySpellID,
-- each ID the entry's slot is given) and shows only the missing ones, greyed
-- in their fixed spots, side by side in the bar's room for them all; one on
-- you has no spot and its slot is off. In a fight the game keeps your buffs
-- secret, so nothing is read, shown, hidden, moved or told to the container:
-- a buff cast then lights in its slot over its greyed spot as usual, and the
-- bar catches up as the fight ends. Unlocked or in Edit Mode every entry
-- shows, to place the bar. (In a function of its own: this file's main chunk
-- has little room for more locals.)

;(function()
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    for _, name in ipairs({ "Thorns", "Clearcasting", "Nature's Grace", "Walk on Air" }) do B:SetAura("buff", name, true) end
    local bar = B:Get("buff")
    local box = S[bar.container]
    -- The next frame: the driver's refresh, once.
    local function NextFrame()
        local run = S[B.driver].scripts.OnUpdate
        if run then run(B.driver, 0) end
    end
    -- Your buffs changed, as the game says (UNIT_AURA), then the next frame.
    local function Changed()
        Fire("UNIT_AURA", "player")
        NextFrame()
    end
    -- The entries showing on the bar, in order, each at its place from the
    -- bar's left edge. With rows, its place across and up or down too, after
    -- the corner of the bar they're placed from.
    local function Showing(rows)
        local out, corner = {}, nil
        for i = 1, bar.count do
            local holder = bar.holders[i]
            if S[holder].shown then
                local p = S[holder].points[1]
                local at = p and (rows and ("%g,%g"):format(p[4], p[5]) or ("%g"):format(p[4])) or "nowhere"
                corner = corner or p and p[1]
                out[#out + 1] = S[holder.label].text .. "@" .. at
            end
        end
        return (rows and (tostring(corner) .. ": ") or "") .. table.concat(out, ", ")
    end
    -- The container's slots and groups switched on.
    local function On()
        local out = {}
        for i = 1, ns.BUFF_SLOTS do
            if box.slots["b" .. i].enabled then out[#out + 1] = "b" .. i end
        end
        for i = 1, bar.groups do
            if box.groups["g" .. i].enabled then out[#out + 1] = "g" .. i end
        end
        return table.concat(out, " ")
    end
    local function Heard() return tostring(S[B.driver].events.UNIT_AURA == true) end
    -- How many spell IDs the bar's entries watch in all.
    local function IDs()
        local n = 0
        for i = 1, bar.count do
            for _ in pairs(bar.slotIDs[i]) do n = n + 1 end
        end
        return n
    end
    local function Size() return S[bar].width .. "x" .. S[bar].height end
    -- Thorns on you at a rank you don't know (another druid's), and Nature's Grace up.
    PlayerAuras[9910], PlayerAuras[16886] = true, true

    -- Off (the default): as before, packed or with missing ones greyed, and
    -- nothing read or heard.
    Equal(tostring(ns.BarData("buff").onlyMissing) .. " | " .. On() .. " | " .. Showing() .. " | " .. AuraReads .. " " .. Heard(),
        "false | g1 g2 g3 g4 |  | 0 false", "off at first: packed as before, nothing read, your buffs changing not heard")
    B:SetOption("buff", "showMissing", true)
    Equal(On() .. " | " .. Showing() .. " | " .. Size() .. " | " .. AuraReads .. " " .. Heard(),
        "b1 b2 b3 b4 | Thorns@0, Clearcasting@40, Nature's Grace@80, Walk on Air@120 | 156x36 | 0 false",
        "with missing ones greyed: every entry in its spot, as before, and still nothing read")
    B:SetOption("buff", "showMissing", false)

    -- On: only the buffs not on you, side by side in your order, in the
    -- bar's room for all four.
    B:SetOption("buff", "onlyMissing", true)
    Equal(On() .. " | " .. Showing() .. " | " .. Size() .. " | " .. Heard(),
        "b2 b4 | Clearcasting@40, Walk on Air@80 | 156x36 | true",
        "on: Clearcasting and Walk on Air only, side by side and centred, the bar its size for all four, your buffs heard")
    local held = bar.holders[2]
    Equal(tostring(box.slots.b2.filters.includeSpellIDs[16870]) .. " " .. tostring(box.slots.b4.filters.includeSpellIDs[1308663])
        .. " " .. tostring(S[held.icon].desaturated) .. " " .. S[held.icon].alpha .. " " .. tostring(S[bar.holders[1]].shown)
        .. " " .. tostring(S[bar.holders[3]].shown), "true true true 0.45 false false",
        "each missing one watched in its slot and greyed in its spot; Thorns (any rank) and Nature's Grace, on you, have neither")
    B:SetOption("buff", "grow", "left")
    local left = Showing()
    B:SetOption("buff", "grow", "right")
    Equal(left .. " | " .. Showing(), "Clearcasting@120, Walk on Air@80 | Clearcasting@0, Walk on Air@40",
        "growing left: from the right edge, the first on the right; growing right: from the left edge")
    B:SetOption("buff", "grow", "centre")

    -- In rows (two to a row): the bar keeps two rows for all four, and the
    -- spots showing fill the first row, then the next; a short last row lines
    -- up as the bar grows, and no box goes round it (the whole bar's, not
    -- one round the icons in it).
    B:SetOption("buff", "perRow", 2)
    local two = Showing(true) .. " | " .. Size()
    PlayerAuras[16886] = nil
    Changed()
    Equal(two .. " || " .. Showing(true) .. " | " .. Size() .. " " .. tostring(bar.short),
        "TOPLEFT: Clearcasting@0,0, Walk on Air@40,0 | 76x76 || TOPLEFT: Clearcasting@0,0, Nature's Grace@40,0, Walk on Air@20,-40"
        .. " | 76x76 false", "two missing: both in the first row, the bar two rows high for all four; three: the third centred in the second")
    B:SetOption("buff", "grow", "left")
    left = Showing(true)
    B:SetOption("buff", "grow", "right")
    Equal(left .. " | " .. Showing(true), "TOPLEFT: Clearcasting@40,0, Nature's Grace@0,0, Walk on Air@40,-40 | TOPLEFT: Clearcasting@0,0,"
        .. " Nature's Grace@40,0, Walk on Air@0,-40", "growing left or right: the lone one in the second row at that edge")
    B:SetOption("buff", "grow", "centre")
    B:SetOption("buff", "wrap", "up")
    Equal(Showing(true) .. " | " .. Size(), "BOTTOMLEFT: Clearcasting@0,0, Nature's Grace@40,0, Walk on Air@20,40 | 76x76",
        "new rows above: the first row at the bottom, the second over it")
    B:SetOption("buff", "wrap", "down")
    B:SetOption("buff", "showNames", true)
    Equal(Showing(true) .. " | " .. Size() .. " " .. tostring(S[bar.holders[4].label].shown),
        "TOPLEFT: Clearcasting@0,0, Nature's Grace@40,0, Walk on Air@20,-54 | 76x90 true",
        "with spell names: room for them under each row, and the bar taller to match")
    B:SetOption("buff", "showNames", false)
    B:SetOption("buff", "perRow", 20)
    PlayerAuras[16886] = true
    Changed()
    Equal(Showing() .. " | " .. Size(), "Clearcasting@40, Walk on Air@80 | 156x36", "back in one row")

    -- Your buffs changing: read on the next frame, once however many came
    -- at once (every ID of every entry, with none on you).
    PlayerAuras[9910], PlayerAuras[16886] = nil, nil
    local reads = AuraReads
    for _ = 1, 3 do Fire("UNIT_AURA", "player") end
    local waiting = Showing()
    NextFrame()
    Equal(waiting .. " | " .. Showing() .. " | " .. On() .. " | " .. tostring(AuraReads - reads == IDs()),
        "Clearcasting@40, Walk on Air@80 | Thorns@0, Clearcasting@40, Nature's Grace@80, Walk on Air@120 | b1 b2 b3 b4 | true",
        "Thorns and Nature's Grace gone: three changes, one read on the next frame, and both show in their places")
    reads = AuraReads
    for _ = 1, 20 do NextFrame() end
    Equal(AuraReads - reads, 0, "never polled: with nothing heard, frames go by without a read")
    PlayerAuras[467] = true
    Changed()
    Equal(Showing() .. " | " .. On(), "Clearcasting@20, Nature's Grace@60, Walk on Air@100 | b2 b3 b4",
        "Thorns cast again, at your own rank: it goes and the rest close up")

    -- Joined: one icon for either, so it's on you while either is.
    B:SetJoined("buff", 2, true)
    local joined = Showing() .. " | " .. Size()
    PlayerAuras[467], PlayerAuras[16870] = nil, true
    Changed()
    local either = Showing()
    PlayerAuras[16870] = nil
    Changed()
    Equal(joined .. " | " .. either .. " | " .. Showing(), "Nature's Grace@20, Walk on Air@60 | 116x36 | Nature's Grace@20, Walk on Air@60"
        .. " | Thorns +1@0, Nature's Grace@40, Walk on Air@80", "Clearcasting joined to Thorns: one entry, up while either is, shown once neither is")
    B:SetJoined("buff", 2, false)

    -- An answer the game keeps secret, or one that can't be read, keeps
    -- what that entry was: Thorns, on you, stays hidden though it's gone;
    -- Nature's Grace, missing, stays shown though it's back.
    PlayerAuras[467] = true
    Changed()
    local before = Showing()
    local get = C_UnitAuras.GetPlayerAuraBySpellID
    C_UnitAuras.GetPlayerAuraBySpellID = function(id)
        if id == 782 then error("can't be read") end
        return get(id)
    end
    PlayerAuras[467], PlayerAuras[16886] = nil, SECRET
    Changed()
    Equal(before .. " | " .. Showing(), "Clearcasting@20, Nature's Grace@60, Walk on Air@100 | Clearcasting@20, Nature's Grace@60,"
        .. " Walk on Air@100", "Thorns unreadable and Nature's Grace secret: each stays as it was")
    C_UnitAuras.GetPlayerAuraBySpellID = get
    PlayerAuras[16886] = nil
    -- While the game says auras are secret out of a fight (a raid encounter),
    -- nothing is read, and nothing changes.
    AurasSecret = true
    reads = AuraReads
    PlayerAuras[16870] = true
    Changed()
    local secret = Showing() .. " | " .. (AuraReads - reads)
    -- One added then, never read, counts as missing, so it shows.
    local added = B:Add("buff", "Mark of the Wild")
    local withMark = Showing()
    B:SetAura("buff", "Mark of the Wild", false)
    AurasSecret, PlayerAuras[16870] = false, nil
    Changed()
    Equal(secret .. " | " .. tostring(added) .. " " .. withMark .. " | " .. Showing(), "Clearcasting@20, Nature's Grace@60, Walk on Air@100"
        .. " | 0 | true Clearcasting@20, Nature's Grace@60, Walk on Air@100, Mark of the Wild@140 | Thorns@0, Clearcasting@40,"
        .. " Nature's Grace@80, Walk on Air@120",
        "auras kept secret: nothing read or changed, and Mark of the Wild added then shows; all read again once they aren't")

    -- A fight: nothing read, shown, hidden, moved or told to the container.
    PlayerAuras[467], PlayerAuras[16870], PlayerAuras[16886] = nil, nil, true
    Changed()
    watched[bar] = true
    for _, holder in ipairs(bar.holders) do watched[holder] = true end
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    local calls, spots = containerCallsInCombat, Showing()
    reads = AuraReads
    local slot = box.slots.b2
    Equal(spots .. " | " .. Heard() .. " | " .. On() .. " | " .. tostring(S[bar.holders[2]].shown) .. " "
        .. tostring(Last(slot.button, "SetAllPoints") == bar.holders[2]) .. " " .. tostring(slot.filters.includeSpellIDs[16870]),
        "Thorns@20, Clearcasting@60, Walk on Air@100 | false | b1 b2 b4 | true true true",
        "in a fight your buffs aren't heard; a missing one's slot stays on, its icon over the greyed spot, so Clearcasting cast now lights there")
    PlayerAuras[16870], PlayerAuras[16886] = true, nil
    Fire("UNIT_AURA", "player")
    for _ = 1, 5 do NextFrame() end
    B:SetUnlocked(true)
    B:SetUnlocked(false)
    EditModeManagerFrame:Show()
    EditModeManagerFrame:Hide()
    local toggled = S[bar].combatToggle == true
    for _, holder in ipairs(bar.holders) do toggled = toggled or S[holder].combatToggle == true end
    Equal(Showing() .. " | " .. On() .. " | " .. (containerCallsInCombat - calls) .. " " .. (AuraReads - reads) .. " " .. tostring(toggled),
        spots .. " | b1 b2 b4 | 0 0 false",
        "Clearcasting cast and Nature's Grace gone, unlocked, locked and Edit Mode: nothing read, shown, hidden, moved or switched")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Showing() .. " | " .. On() .. " | " .. Heard(), "Thorns@20, Nature's Grace@60, Walk on Air@100 | b1 b3 b4 | true",
        "as it ends: Clearcasting, cast in the fight, goes; Nature's Grace, gone in it, shows; heard again")
    watched[bar] = nil
    for _, holder in ipairs(bar.holders) do watched[holder] = nil end
    -- A fight with nothing else waiting for its end: the buffs that came
    -- and went in it are read as it ends all the same.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    PlayerAuras[16870], PlayerAuras[16886] = nil, true
    Fire("UNIT_AURA", "player")
    NextFrame()
    local fought = Showing() .. " " .. tostring(bar.pendingLayout)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fought .. " | " .. Showing() .. " | " .. On(), "Thorns@20, Nature's Grace@60, Walk on Air@100 nil | Thorns@20, Clearcasting@60,"
        .. " Walk on Air@100 | b1 b2 b4", "nothing else waiting: Clearcasting, gone in the fight, and Nature's Grace, cast in it, read as it ends")
    PlayerAuras[16870], PlayerAuras[16886] = true, nil
    Changed()

    -- Your buffs still secret as a fight ends (the game slow to say they
    -- aren't, or an encounter going on after it): nothing changes then, and
    -- they're read again half a second later, so a buff gone in the fight
    -- shows without your buffs changing again. Four times at most, so never
    -- polled, and again once the game's restrictions change.
    local ran = 0
    -- Time going by: the timers queued so far, each run once.
    local function Wait()
        while ran < #timers do
            ran = ran + 1
            timers[ran]()
        end
    end
    Wait()
    local asks, ask = 0, C_Secrets.ShouldAurasBeSecret
    C_Secrets.ShouldAurasBeSecret = function()
        asks = asks + 1
        return ask()
    end
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    PlayerAuras[16870] = nil
    lockdown, AurasSecret = false, true
    Fire("PLAYER_REGEN_ENABLED")
    local ended = Showing() .. " " .. asks .. " " .. tostring(bar.unread)
    AurasSecret = false
    Wait()
    NextFrame()
    Equal(ended .. " | " .. Showing() .. " | " .. On() .. " " .. tostring(bar.unread), "Thorns@20, Nature's Grace@60, Walk on Air@100 1"
        .. " true | Thorns@0, Clearcasting@40, Nature's Grace@80, Walk on Air@120 | b1 b2 b3 b4 nil",
        "Clearcasting gone in the fight, still secret as it ends: kept as it was, then shown once read again, with no change to your buffs heard")
    -- Kept secret on: a read again still to come as another fight starts
    -- does nothing in it; as that one ends, read and four times again, then
    -- not till the game says its restrictions changed (heard out of a fight
    -- only), and on the next frame then, not as it says so.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    PlayerAuras[16870] = true
    local fighting = tostring(S[B.driver].events.ADDON_RESTRICTION_STATE_CHANGED) .. " " .. tostring(S[B.driver].events.ENCOUNTER_END)
    lockdown, AurasSecret, asks = false, true, 0
    Fire("PLAYER_REGEN_ENABLED")
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    Wait()
    NextFrame()
    local waited = asks .. " " .. tostring(bar.pendingLayout)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    for _ = 1, 10 do
        Wait()
        NextFrame()
    end
    local tried = asks
    for _ = 1, 20 do NextFrame() end
    Wait()
    local kept = Showing() .. " | " .. waited .. " " .. tried .. " " .. asks .. " | " .. fighting .. " "
        .. tostring(S[B.driver].events.ADDON_RESTRICTION_STATE_CHANGED) .. " " .. tostring(S[B.driver].events.ENCOUNTER_END)
    AurasSecret = false
    Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
    local told = Showing()
    NextFrame()
    Equal(kept .. " | " .. told .. " | " .. Showing(), "Thorns@0, Clearcasting@40, Nature's Grace@80, Walk on Air@120 | 1 nil 6 6 |"
        .. " nil nil true true | Thorns@0, Clearcasting@40, Nature's Grace@80, Walk on Air@120 | Thorns@20, Nature's Grace@60, Walk on Air@100",
        "Clearcasting cast in a fight, kept secret after it: lit over its spot; nothing in the next fight; read as it ends and four times"
        .. " again, then only once the game's restrictions change, on the next frame")
    reads = AuraReads
    Fire("ENCOUNTER_END")
    Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
    NextFrame()
    Wait()
    Equal(AuraReads - reads, 0, "with every buff answered, an encounter ending or the game's restrictions changing reads nothing")
    C_Secrets.ShouldAurasBeSecret = ask

    -- Arranging the bars: every entry, to place and size the bar by, the
    -- ones on you lit in their slots.
    B:SetUnlocked(true)
    local unlocked = Showing() .. " | " .. On()
    B:SetUnlocked(false)
    local locked = Showing() .. " | " .. On()
    EditModeManagerFrame:Show()
    local editing = Showing()
    EditModeManagerFrame:Hide()
    Equal(unlocked .. " || " .. locked .. " || " .. editing .. " || " .. Showing(),
        "Thorns@0, Clearcasting@40, Nature's Grace@80, Walk on Air@120 | b1 b2 b3 b4 || Thorns@20, Nature's Grace@60, Walk on Air@100"
        .. " | b1 b3 b4 || Thorns@0, Clearcasting@40, Nature's Grace@80, Walk on Air@120 || Thorns@20, Nature's Grace@60, Walk on Air@100",
        "unlocked or in Edit Mode, all four; locked or out of it, the missing ones")
    -- The Layout page draws every entry too.
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("layout")
    local names = {}
    for _, tile in ipairs(w.pages.layout.rows.buff.tiles) do
        if S[tile].shown and tile.name then names[#names + 1] = tile.name end
    end
    Equal(table.concat(names, ","), "Thorns,Clearcasting,Nature's Grace,Walk on Air", "the Layout page's drawing shows every entry")
    -- /ccm debug says which it last read as on you.
    SlashCmdList.FECM("debug")
    local report = S[FECMDebugFrame.edit].text
    FECMDebugFrame:Hide()
    Equal(tostring(report:find("1. Thorns | spells [%d,]+ | on you false\n  2. Clearcasting | spells 16870 | on you true") ~= nil),
        "true", "the debug report says which it last read as on you")
    -- Your debuffs on you go with packed buffs only.
    B:SetOption("buff", "selfDebuffs", true)
    Equal(tostring(ns.BuffBar:SelfOn(bar)), "false", "not with Only show missing")
    B:SetOption("buff", "selfDebuffs", false)

    -- The page: the tick on Buffs only, under the sliders; while it's on,
    -- missing buffs greyed is greyed out, keeping its own choice.
    local page = w.pages.bar
    local tick, greyed = page.options.onlyMissing, page.options.showMissing
    local function Note(frame)
        local hint = frame.hint
        if type(hint) == "function" then hint = hint(frame) end
        return hint
    end
    local seen = {}
    for _, key in ipairs({ "cd", "util", "buff", "debuff" }) do
        w:Select(key)
        if tick:IsVisible() then seen[#seen + 1] = key end
    end
    w:Select("buff")
    local at = S[tick].points[1]
    Equal(table.concat(seen, " ") .. " | " .. S[tick.text].text .. " | " .. at[1] .. " " .. at[2] .. " " .. at[3] .. " | " .. Note(tick),
        "buff | Only show missing | TOPLEFT 0 -107 | Shows a buff only while it's not on you. The game hides your buffs from addons"
        .. " in a fight, so changes then show once it ends.",
        "on the Buffs page only, under the sliders, saying what it does and its limit in a fight (seen working in game 2026-10-11)")
    Equal(tostring(tick:GetChecked()) .. " " .. tostring(greyed.usable) .. " " .. S[greyed].alpha .. " " .. tostring(greyed:GetChecked())
        .. " | " .. Note(greyed) .. " | " .. tostring(page.across:IsVisible() and page.options.wrap:IsVisible()
        and page.options.showNames:IsVisible()), "true false 0.35 false | Not with Only show missing, which shows only the buffs"
        .. " you're missing. | true", "ticked: missing buffs greyed greyed out, saying why; icons per row, new rows and names offered")
    tick:Click()
    greyed:Click()
    tick:Click()
    Equal(tostring(ns.BarData("buff").onlyMissing) .. " " .. tostring(ns.BarData("buff").showMissing) .. " " .. tostring(greyed.usable)
        .. " " .. tostring(greyed:GetChecked()) .. " " .. S[greyed].alpha, "true true false true 0.35",
        "unticked, missing buffs greyed ticked, ticked again: greyed out with its own choice kept")
    greyed:Click()
    Equal(tostring(ns.BarData("buff").showMissing) .. " " .. tostring(greyed:GetChecked()), "true true", "a click on it while greyed changes nothing")
    tick:Click()
    Equal(tostring(ns.BarData("buff").onlyMissing) .. " " .. tostring(greyed.usable) .. " " .. S[greyed].alpha .. " | " .. On() .. " | "
        .. Showing() .. " | " .. Heard(), "false true 1 | b1 b2 b3 b4 | Thorns@0, Clearcasting@40, Nature's Grace@80, Walk on Air@120 | false",
        "unticked: missing buffs greyed back, as it was, every entry in its spot, your buffs no longer heard")
    w:Select("debuff")
    B:SetOption("debuff", "onlyMissing", true)
    Equal(tostring(ns.BarData("debuff").onlyMissing) .. " " .. tostring(greyed.usable), "false true",
        "not on the Debuffs bar, where missing debuffs greyed stays its own")
    B:SetOption("buff", "showMissing", false)
    w:Select("buff")
    tick:Click()
    w:Hide()
    Equal(tostring(ns.BarData("buff").onlyMissing) .. " " .. On() .. " | " .. Showing(), "true b1 b3 b4 | Thorns@20, Nature's Grace@60,"
        .. " Walk on Air@100", "ticked again on the page: only the missing ones")

    -- A border round whole bars (Look page): none round this one while its
    -- spots come and go; with missing ones greyed, as before.
    ns.Set("iconBorder", "bar")
    local ring = tostring((B:BarDecorFor("buff")))
    B:SetOption("buff", "showMissing", true)
    ring = ring .. " " .. tostring((B:BarDecorFor("buff")))
    B:SetOption("buff", "onlyMissing", false)
    ring = ring .. " " .. tostring((B:BarDecorFor("buff")))
    B:SetOption("buff", "showMissing", false)
    B:SetOption("buff", "onlyMissing", true)
    Equal(ring, "false false true", "no border round the whole bar while its spots come and go; with missing ones greyed, as before")

    -- Kept over a reload, read again as you log in; with your bars off,
    -- nothing read or heard.
    local saved = ForeverEnhancedCooldownManagerDB
    Equal(tostring(saved.bars.buff.onlyMissing), "true", "saved with the Buffs bar's settings")
    Fresh()
    PlayerAuras[782] = true
    ns = Load(saved)
    B = ns.Bars
    bar = B:Get("buff")
    box = S[bar.container]
    Equal(tostring(ns.BarData("buff").onlyMissing) .. " | " .. Showing() .. " | " .. Heard() .. " " .. tostring(AuraReads > 0),
        "true | Clearcasting@20, Nature's Grace@60, Walk on Air@100 | true true", "after a reload: on, read at login, heard")
    ns.Set("useBars", false)
    B:Rebuild()
    reads = AuraReads
    PlayerAuras[782] = nil
    Fire("UNIT_AURA", "player")
    NextFrame()
    B:SetOption("buff", "onlyMissing", true)
    Equal(Heard() .. " " .. (AuraReads - reads), "false 0", "your bars off: nothing heard or read")
    -- Saved before it, or on the Debuffs bar: off.
    Fresh()
    ns = Load({ useBars = true, notesSeen = "dev", bars = { buff = { showMissing = true }, debuff = { onlyMissing = true } } })
    Equal(tostring(ns.BarData("buff").onlyMissing) .. " " .. tostring(ns.BarData("buff").showMissing) .. " "
        .. tostring(ns.BarData("debuff").onlyMissing) .. " " .. tostring(S[ns.Bars.driver].events.UNIT_AURA),
        "false true false nil", "saved before it: off, missing buffs greyed as it was; on the Debuffs bar: off")
    Equal(#printed, 0, "no errors")
end)()

-- Only when missing: single buffs only while they're not on you -----------------------------------
-- A player asked for Only show missing buff by buff (Discord). A buff
-- ticked Only when missing on the Buffs page shows only while it's missing
-- from you, greyed in a fixed slot and spot of its own, as Only show missing
-- does for every buff; the rest stay exactly as they are: the game's packed
-- icons (only while up), or greyed in their spots with missing ones greyed.
-- On a packed bar the spots lead the row (centred as if alone, or from the
-- edge it grows from) and the packed icons follow just past them. Which are
-- on you is read whenever any buff is ticked, out of a fight only, and only
-- for the ticked ones; in a fight nothing is read, shown, hidden, moved or
-- told to the container. Kept per profile, with the repair, a copy of the
-- profile and a buff taken off. (In a function of its own: this file's main
-- chunk has little room for more locals.)

;(function()
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    for _, name in ipairs({ "Thorns", "Clearcasting", "Nature's Grace", "Walk on Air" }) do B:SetAura("buff", name, true) end
    local bar = B:Get("buff")
    local box = S[bar.container]
    local function NextFrame()
        local run = S[B.driver].scripts.OnUpdate
        if run then run(B.driver, 0) end
    end
    local function Changed()
        Fire("UNIT_AURA", "player")
        NextFrame()
    end
    -- The spots showing, in order, each at its place from the bar's left edge.
    local function Showing()
        local out = {}
        for i = 1, bar.count do
            local holder = bar.holders[i]
            if S[holder].shown then
                local p = S[holder].points[1]
                out[#out + 1] = S[holder.label].text .. "@" .. (p and ("%g"):format(p[4]) or "nowhere")
            end
        end
        return table.concat(out, ", ")
    end
    -- The container's slots and groups switched on.
    local function On()
        local out = {}
        for i = 1, ns.BUFF_SLOTS do
            if box.slots["b" .. i].enabled then out[#out + 1] = "b" .. i end
        end
        for i = 1, bar.groups do
            if box.groups["g" .. i].enabled then out[#out + 1] = "g" .. i end
        end
        return table.concat(out, " ")
    end
    -- Where the game's packed icons line up from: the container's point on
    -- the bar's, and how far along (in the container's own scaled size).
    local function Packed()
        local p = S[bar.container].points[1]
        return p[1] .. " " .. tostring(p[3]) .. " " .. (p[4] and ("%g"):format(p[4]) or "0")
    end
    local function Heard() return tostring(S[B.driver].events.UNIT_AURA == true) end
    -- Thorns on you at another druid's rank, and Nature's Grace up.
    PlayerAuras[9910], PlayerAuras[16886] = true, true

    -- Off (the default): packed as before, nothing read or heard.
    local reads = AuraReads
    Equal(On() .. " | " .. Showing() .. " | " .. Packed() .. " | " .. (AuraReads - reads) .. " " .. Heard() .. " "
        .. tostring(B:OnlyWhenMissing("buff", "Thorns")), "g1 g2 g3 g4 |  | CENTER CENTER 0 | 0 false false",
        "off at first: packed as before, nothing read, your buffs not heard")
    Equal(tostring(B:SetOnlyWhenMissing("debuff", "Thorns", true)) .. " " .. tostring(B:SetOnlyWhenMissing("buff", "Wrath", true)),
        "false false", "not on the Debuffs bar, nor for a spell not on the Buffs bar")

    -- Thorns ticked, on you: it has no spot and its packed icon goes; the
    -- rest packed as before. Only Thorns is read; your buffs are heard.
    local asked, get = {}, C_UnitAuras.GetPlayerAuraBySpellID
    C_UnitAuras.GetPlayerAuraBySpellID = function(id)
        asked[id] = true
        return get(id)
    end
    Equal(tostring(B:SetOnlyWhenMissing("buff", "Thorns", true)) .. " " .. tostring(B:OnlyWhenMissing("buff", "Thorns")) .. " "
        .. tostring(ns.OnlyWhenMissing("buff").Thorns), "true true true", "ticked for Thorns, kept in the profile")
    C_UnitAuras.GetPlayerAuraBySpellID = get
    local others = asked[16870] or asked[16886] or asked[1308663]
    Equal(On() .. " | " .. Showing() .. " | " .. Packed() .. " | " .. Heard() .. " " .. tostring(asked[9910] == true) .. " "
        .. tostring(others == true), "g2 g3 g4 |  | CENTER CENTER 0 | true true false",
        "Thorns on you: no spot, its packed icon off, the rest packed as before; only Thorns read, your buffs heard")
    Equal(box.groups.g2.layout.layoutIndex .. " " .. tostring(box.groups.g2.filters.includeSpellIDs[16870]) .. " "
        .. box.groups.g4.layout.layoutIndex, "2 true 4", "the others' packed icons as they were, in your order")

    -- Thorns gone: greyed in its spot, centred as if alone, its slot on to
    -- light if cast in a fight; the packed icons just past it.
    PlayerAuras[9910] = nil
    Changed()
    local held = bar.holders[1]
    Equal(On() .. " | " .. Showing() .. " | " .. Packed() .. " | " .. tostring(S[held.icon].desaturated) .. " " .. S[held.icon].alpha
        .. " " .. tostring(box.slots.b1.filters.includeSpellIDs[467]) .. " " .. tostring(Last(box.slots.b1.button, "SetAllPoints") == held),
        "b1 g2 g3 g4 | Thorns@60 | LEFT LEFT 100 | true 0.45 true true",
        "Thorns gone: greyed in its spot in the middle, its slot on over it, the packed icons from just past it")
    B:SetOption("buff", "grow", "right")
    local right = Showing() .. " " .. Packed()
    B:SetOption("buff", "grow", "left")
    Equal(right .. " | " .. Showing() .. " " .. Packed(), "Thorns@0 LEFT LEFT 40 | Thorns@120 RIGHT RIGHT -40",
        "growing right: from the left edge, the packed icons after it; growing left: from the right edge, the packed icons before it")
    B:SetOption("buff", "grow", "centre")

    -- Two ticked and missing: side by side in your order, the packed icons
    -- past both.
    B:SetOnlyWhenMissing("buff", "Walk on Air", true)
    local two = On() .. " | " .. Showing() .. " | " .. Packed()
    B:SetOption("buff", "grow", "left")
    Equal(two .. " || " .. Showing() .. " " .. Packed(), "b1 b4 g2 g3 | Thorns@40, Walk on Air@80 | LEFT LEFT 120 || Thorns@120,"
        .. " Walk on Air@80 RIGHT RIGHT -80", "two missing: side by side, the packed icons past them; growing left, the first on the right")
    B:SetOption("buff", "grow", "centre")

    -- Bigger icons: the packed icons' container is scaled to their size, so
    -- its offset is in its own size, and a spot's numbers (its icon is in
    -- that container) are sized as the packed icons' are.
    local size = ns.BarData("buff").size
    B:SetOption("buff", "size", 45)
    Equal(Showing() .. " | " .. Packed() .. " | " .. box.scale .. " " .. held.size .. " "
        .. tostring(Last(held.slot.cooldown, "SetCountdownFont") == ns.Style:Countdown(36)) .. " " .. S[held].width,
        "Thorns@49, Walk on Air@98 | LEFT LEFT 117.6 | 1.25 36 true 45",
        "icons at 45: the spots at 45, the packed icons from past them in the container's size, the spot's numbers as theirs")
    B:SetOption("buff", "showMissing", true)
    Equal(box.scale .. " " .. held.size .. " " .. tostring(Last(held.slot.cooldown, "SetCountdownFont") == ns.Style:Countdown(45)),
        "1 45 true", "with missing ones greyed (no packed icons): the container at its own size, the numbers at 45")
    B:SetOption("buff", "showMissing", false)
    B:SetOption("buff", "size", size)
    Equal(tostring(B:MissingSpot("buff", "Thorns")) .. " " .. tostring(B:MissingSpot("buff", "Clearcasting")), "true false",
        "Glow when missing can go on Thorns's spot; Clearcasting, packed, has none")

    -- With missing ones greyed: every other buff in its spot as before, a
    -- ticked one only while it's missing, the spots showing closed up.
    B:SetOption("buff", "showMissing", true)
    local greyed = On() .. " | " .. Showing()
    PlayerAuras[467] = true
    Changed()
    Equal(greyed .. " || " .. On() .. " | " .. Showing(), "b1 b2 b3 b4 | Thorns@0, Clearcasting@40, Nature's Grace@80, Walk on Air@120"
        .. " || b2 b3 b4 | Clearcasting@20, Nature's Grace@60, Walk on Air@100",
        "missing ones greyed: every buff in its spot, Thorns too while missing; cast, it goes and the rest close up")
    -- A border round whole bars: none while a buff is ticked, as its spot
    -- comes and goes.
    local border = ns.Get("iconBorder")
    ns.Set("iconBorder", "bar")
    local ring = tostring((B:BarDecorFor("buff")))
    B:SetOnlyWhenMissing("buff", "Thorns", false)
    B:SetOnlyWhenMissing("buff", "Walk on Air", false)
    ring = ring .. " " .. tostring((B:BarDecorFor("buff"))) .. " " .. Heard()
    B:SetOnlyWhenMissing("buff", "Thorns", true)
    B:SetOnlyWhenMissing("buff", "Walk on Air", true)
    Equal(ring, "false true false", "no border round the whole bar while a buff is ticked; none ticked: as before, nothing heard")
    -- Another character's buff ticked in a shared profile (a paladin's Seal
    -- of Light, joined to Walk on Air) has no icon here, so nothing comes and
    -- goes: the border stays round the whole bar, and packed, Walk on Air's
    -- Glow when missing still has no spot to go on.
    B:SetOnlyWhenMissing("buff", "Thorns", false)
    B:SetOnlyWhenMissing("buff", "Walk on Air", false)
    local spells = ns.BarData("buff").spells
    spells[#spells + 1] = "Seal of Light"
    ns.Joins("buff")["Seal of Light"] = true
    ns.OnlyWhenMissing("buff")["Seal of Light"] = true
    B:Changed()
    local seal = tostring(ns.Spells:ForMe("Seal of Light", "buff")) .. " " .. bar.count .. " " .. tostring(next(bar.only)) .. " "
        .. tostring((B:BarDecorFor("buff"))) .. " " .. tostring(bar.decorState)
    B:SetOption("buff", "showMissing", false)
    seal = seal .. " " .. tostring(B:MissingSpot("buff", "Walk on Air"))
    B:SetOption("buff", "showMissing", true)
    B:SetAura("buff", "Seal of Light", false)
    Equal(seal .. " | " .. table.concat(spells, ",") .. " " .. tostring(ns.OnlyWhenMissing("buff")["Seal of Light"]),
        "false 4 nil true b false | Thorns,Clearcasting,Nature's Grace,Walk on Air nil",
        "another character's buff ticked: no icon here, the border kept, no glow spot for the buff joined to it; taken off, its tick goes")
    B:SetOnlyWhenMissing("buff", "Thorns", true)
    B:SetOnlyWhenMissing("buff", "Walk on Air", true)
    ns.Set("iconBorder", border)
    B:SetOption("buff", "showMissing", false)

    -- A fight: nothing read, shown, hidden, moved or told to the container.
    -- Walk on Air, missing as it starts, lights in its slot if cast; Thorns,
    -- on you, stays hidden though it drops. Both caught up as it ends.
    Equal(On() .. " | " .. Showing() .. " | " .. Packed(), "b4 g2 g3 | Walk on Air@60 | LEFT LEFT 100", "before the fight: Walk on Air missing")
    watched[bar] = true
    for _, holder in ipairs(bar.holders) do watched[holder] = true end
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    local calls = containerCallsInCombat
    reads = AuraReads
    PlayerAuras[467], PlayerAuras[1308663] = nil, true
    Fire("UNIT_AURA", "player")
    for _ = 1, 5 do NextFrame() end
    B:SetUnlocked(true)
    B:SetUnlocked(false)
    local toggled = S[bar].combatToggle == true
    for _, holder in ipairs(bar.holders) do toggled = toggled or S[holder].combatToggle == true end
    Equal(Heard() .. " | " .. On() .. " | " .. Showing() .. " | " .. Packed() .. " | " .. (containerCallsInCombat - calls) .. " "
        .. (AuraReads - reads) .. " " .. tostring(toggled), "false | b4 g2 g3 | Walk on Air@60 | LEFT LEFT 100 | 0 0 false",
        "in a fight: not heard, nothing read, shown, hidden, moved or switched; Walk on Air's slot stays on over its spot")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(On() .. " | " .. Showing() .. " | " .. Packed() .. " | " .. Heard(), "b1 g2 g3 | Thorns@60 | LEFT LEFT 100 | true",
        "as it ends: Thorns, gone in the fight, shows; Walk on Air, cast in it, goes; heard again")
    watched[bar] = nil
    for _, holder in ipairs(bar.holders) do watched[holder] = nil end

    -- Arranging the bars: every ticked one, to place the bar by.
    B:SetUnlocked(true)
    local unlocked = On() .. " | " .. Showing() .. " | " .. Packed()
    B:SetUnlocked(false)
    Equal(unlocked .. " || " .. On() .. " | " .. Showing(), "b1 b4 g2 g3 | Thorns@40, Walk on Air@80 | LEFT LEFT 120 || b1 g2 g3 | Thorns@60",
        "unlocked: both ticked ones, the packed icons past them; locked: only the missing one")

    -- /ccm debug says which are ticked and what each was last read as.
    SlashCmdList.FECM("debug")
    local report = S[FECMDebugFrame.edit].text
    FECMDebugFrame:Hide()
    Equal(tostring(report:find("1. Thorns | spells [%d,]+ | only when missing | on you false\n  2. Clearcasting | spells 16870\n") ~= nil),
        "true", "the debug report says which are ticked, and what each was last read as")

    -- With Only show missing (every buff), the ticks have nothing to add.
    B:SetOption("buff", "onlyMissing", true)
    Equal(tostring(ns.BuffBar:Flagged("buff", ns.BarData("buff"))) .. " " .. tostring(next(bar.only)) .. " | " .. On() .. " | " .. Showing(),
        "false nil | b1 b2 | Thorns@40, Clearcasting@80", "with Only show missing: every buff only while missing, the ticks aside")
    B:SetOption("buff", "onlyMissing", false)

    -- Kept in a copy of the profile, on its own there; a buff taken off the
    -- bar loses its tick; a reload repairs what's kept.
    local own = ns.ProfileName()
    ns.CopyProfile("Raid")
    local copied = tostring(B:OnlyWhenMissing("buff", "Walk on Air"))
    B:SetOnlyWhenMissing("buff", "Walk on Air", false)
    local db = ForeverEnhancedCooldownManagerDB
    Equal(copied .. " " .. tostring(db.profiles[own].onlyWhenMissing.buff["Walk on Air"]) .. " "
        .. tostring(db.profiles.Raid.onlyWhenMissing.buff["Walk on Air"]), "true true nil",
        "a copy keeps the ticks, each profile its own after")
    ns.UseProfile(own)
    B:SetAura("buff", "Thorns", false)
    B:SetAura("buff", "Thorns", true)
    Equal(tostring(B:OnlyWhenMissing("buff", "Thorns")) .. " " .. tostring(B:OnlyWhenMissing("buff", "Walk on Air")), "false true",
        "Thorns taken off and put back: no longer ticked; Walk on Air still is")
    local store = db.profiles[own].onlyWhenMissing
    store.buff.Wrath, store.buff.Clearcasting, store.debuff, store.cd = true, "yes", { Moonfire = true }, { Thorns = true }
    Fresh()
    ns = Load(db)
    B = ns.Bars
    store = db.profiles[own].onlyWhenMissing
    Equal(tostring(B:OnlyWhenMissing("buff", "Walk on Air")) .. " " .. tostring(store.buff.Wrath) .. " " .. tostring(store.buff.Clearcasting)
        .. " " .. tostring(store.debuff) .. " " .. tostring(store.cd) .. " " .. tostring(S[B.driver].events.UNIT_AURA == true),
        "true nil nil nil nil true",
        "after a reload: Walk on Air still ticked; a name not on the bar, anything but true and other bars dropped; heard")
    Equal(#printed, 0, "no errors")
end)()

-- One icon per Curse, Bane or Sting (1.8.1, a player's idea): only one of
-- each family can be yours on a target, so on the Debuffs bar ones side by
-- side are one icon, and one added goes beside its family, on by default;
-- nothing in the lists changes, so it can be unticked any time. A
-- right-click on the bar's page picks the one shown, faded, while none is up.
;(function()
    -- A warlock who knows these curses and banes, and Corruption.
    local WARLOCK = { { "Curse of Weakness", 702 }, { "Curse of Tongues", 1714 }, { "Curse of Recklessness", 704 },
        { "Bane of Agony", 980 }, { "Bane of Doom", 603 }, { "Corruption", 172 } }
    local function Warlock()
        Fresh()
        for _, spell in ipairs(WARLOCK) do
            table.insert(book[2].items, { name = spell[1], subName = "Rank 1", spellID = spell[2], iconID = spell[2] })
        end
        _G.UnitClass = function() return "Warlock", "WARLOCK" end
    end
    local class = _G.UnitClass
    Warlock()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B, db = ns.Bars, ForeverEnhancedCooldownManagerDB
    local function List() return table.concat(ns.BarData("debuff").spells, ",") end
    local function Joins()
        local out = {}
        for i, name in ipairs(ns.BarData("debuff").spells) do
            if B:Joined("debuff", i) then out[#out + 1] = name end
        end
        return table.concat(out, ",")
    end
    Equal(tostring(ns.Get("groupFamilies")), "true", "on by default")
    for _, name in ipairs({ "Curse of Weakness", "Corruption", "Bane of Agony", "Curse of Tongues", "Bane of Doom" }) do
        B:SetAura("debuff", name, true)
    end
    Equal(List() .. " | " .. Joins() .. " | " .. B:Get("debuff").count .. " | " .. tostring(next(ns.Joins("debuff"))),
        "Curse of Weakness,Curse of Tongues,Corruption,Bane of Agony,Bane of Doom | Curse of Tongues,Bane of Doom | 3 | nil",
        "each added beside its family, one icon with it: the Curses one, the Banes one, Corruption its own; no join saved")
    local exhaustion, weakness, pinned = B:Family("Curse of Exhaustion"), B:Family("Curse of Weakness@2"), B:Family("Curse of Weakness#702")
    Equal(tostring(exhaustion and exhaustion.key) .. " " .. tostring(weakness and weakness.key) .. " " .. tostring(pinned and pinned.key)
        .. " " .. tostring(B:Family("Corruption")), "curses curses curses nil",
        "by the spell's name at a rank or ID too; Curse of Exhaustion one of them")
    -- The join button can't split a family while ticked, and says why.
    local split, why = B:SetJoined("debuff", 2, false)
    Equal(tostring(split) .. " " .. tostring(why) .. " | " .. Joins(), "false " .. B.FAMILY_TIED .. " | Curse of Tongues,Bane of Doom",
        "the join button: no split, and why")

    -- A Judgement is one family too; a Seal is the Buffs bar's, not this one's.
    local judgement, seal, aspect = B:Family("Judgement of Light"), B:Family("Seal of Command"), B:Family("Aspect of the Hawk")
    Equal(tostring(judgement and judgement.bar) .. " " .. tostring(seal and seal.bar) .. " " .. tostring(aspect and aspect.key) .. " "
        .. tostring(B:Kindred("debuff", "Seal of Light", "Seal of Wisdom")) .. " " .. tostring(B:Kindred("buff", "Seal of Light",
        "Seal of Wisdom")) .. " " .. tostring(B:Kindred("buff", "Curse of Weakness", "Curse of Tongues")),
        "debuff buff aspects false true false", "Judgements on Debuffs; Seals, Auras and Aspects on Buffs, one icon there only")
    for _, name in ipairs({ "Seal of Light", "Blessing of Might", "Seal of Wisdom" }) do B:SetAura("buff", name, true) end
    Equal(table.concat(ns.BarData("buff").spells, ",") .. " | " .. tostring(B:Joined("buff", 2)) .. " " .. tostring(B:Joined("buff", 3)),
        "Seal of Light,Seal of Wisdom,Blessing of Might | true false", "on Buffs: a Seal added goes beside the other, one icon")
    for _, name in ipairs({ "Seal of Light", "Blessing of Might", "Seal of Wisdom" }) do B:SetAura("buff", name, false) end

    -- Unticked: each its own icon where it is, and a new one at the end.
    B:SetFamilies(false)
    B:SetAura("debuff", "Curse of Recklessness", true)
    Equal(List() .. " | " .. Joins() .. " | " .. B:Get("debuff").count, "Curse of Weakness,Curse of Tongues,Corruption,Bane of Agony,"
        .. "Bane of Doom,Curse of Recklessness |  | 6", "unticked: each its own icon, in place, a new one at the end")
    -- Ticked again: side by side ones are one icon; one apart stays apart
    -- until moved beside them.
    B:SetFamilies(true)
    Equal(List() .. " | " .. Joins(), "Curse of Weakness,Curse of Tongues,Corruption,Bane of Agony,Bane of Doom,Curse of Recklessness"
        .. " | Curse of Tongues,Bane of Doom", "ticked again: the ones side by side one icon, Curse of Recklessness apart")
    B:MoveTo("debuff", 6, 3)
    Equal(List() .. " | " .. Joins() .. " | " .. B:Get("debuff").count, "Curse of Weakness,Curse of Tongues,Curse of Recklessness,"
        .. "Corruption,Bane of Agony,Bane of Doom | Curse of Tongues,Curse of Recklessness,Bane of Doom | 3", "moved beside them: joined")

    -- A full bar: one more of a family still fits (it shares the icon), any
    -- other spell doesn't, and unticking (more icons than fit) is refused.
    local slots = ns.BUFF_SLOTS
    ns.BUFF_SLOTS = 3
    local idiocy, corruption = B:SetAura("debuff", "Curse of Idiocy", true), B:SetAura("debuff", "Immolate", true)
    local untick, room = B:SetFamilies(false)
    Equal(tostring(idiocy) .. " " .. tostring(corruption) .. " | " .. List() .. " | " .. tostring(untick) .. " " .. tostring(room)
        .. " " .. tostring(ns.Get("groupFamilies")), "true false | Curse of Weakness,Curse of Tongues,Curse of Recklessness,"
        .. "Curse of Idiocy,Corruption,Bane of Agony,Bane of Doom | false Debuffs has no room to split them: take a spell or two off"
        .. " it first. true", "full: a curse fits beside its family, Immolate doesn't, and unticking says why")
    ns.BUFF_SLOTS = slots
    B:SetAura("debuff", "Curse of Idiocy", false)

    -- The faded icon: the first of the group, or the one picked.
    B:SetOption("debuff", "showNames", true)
    local bar = B:Get("debuff")
    Equal(S[bar.holders[1].label].text, "Curse of Weakness +2", "the first's icon and name while none is up")
    Equal(tostring(B:PickMissing("debuff", 3)) .. " " .. tostring(B:Picked("debuff", 3)) .. " " .. S[bar.holders[1].label].text,
        "true true Curse of Recklessness +2", "Curse of Recklessness picked: its icon and name instead")
    B:PickMissing("debuff", 2)
    Equal(tostring(B:Picked("debuff", 3)) .. " " .. tostring(B:Picked("debuff", 2)) .. " " .. S[bar.holders[1].label].text,
        "false true Curse of Tongues +2", "another picked: only one at a time")
    B:PickMissing("debuff", 2)
    Equal(tostring(B:Picked("debuff", 2)) .. " " .. S[bar.holders[1].label].text .. " " .. tostring(B:PickMissing("debuff", 4)),
        "false Curse of Weakness +2 false", "picked again: unpicked, the first again; an icon on its own has nothing to pick")
    -- Two picked in one icon (after a move): the first counts, one dot.
    B:PickMissing("debuff", 3)
    ns.MissingPicks("debuff")["Curse of Tongues"] = true
    B:Changed()
    Equal(tostring(B:Picked("debuff", 2)) .. " " .. tostring(B:Picked("debuff", 3)) .. " " .. S[bar.holders[1].label].text,
        "true false Curse of Tongues +2", "two picked in one icon: the first is the one")
    ns.MissingPicks("debuff")["Curse of Tongues"] = nil
    B:Changed()

    -- Kept over a reload, and in a copy of the profile; a new profile's
    -- curses side by side are one icon too (the option is everyone's).
    local saved = db
    Warlock()
    ns = Load(saved)
    B = ns.Bars
    Equal(Joins() .. " | " .. tostring(B:Picked("debuff", 3)), "Curse of Tongues,Curse of Recklessness,Bane of Doom | true",
        "after a reload: one icon each, the pick kept")
    ns.CopyProfile("Raid")
    Equal(tostring(ns.ProfileName()) .. " " .. tostring(B:Picked("debuff", 3)) .. " | " .. Joins(),
        "Raid true | Curse of Tongues,Curse of Recklessness,Bane of Doom", "a copy keeps the pick")
    ns.NewProfile("Fresh")
    B:SetAura("debuff", "Curse of Tongues", true)
    B:SetAura("debuff", "Immolate", true)
    B:SetAura("debuff", "Curse of Weakness", true)
    Equal(List() .. " | " .. Joins(), "Curse of Tongues,Curse of Weakness,Immolate | Curse of Weakness",
        "a new profile: a curse added goes beside the other, one icon")
    Equal(#printed, 0, "no errors")
    _G.UnitClass = class
end)()

-- Glow when missing (1.8.1, a player's idea: a Seal that fell off): a buff
-- on the Buffs bar ticked to glow shows the Look page's glow on its greyed
-- spot, kept inside it (clipped) and under the game's icon, which covers it
-- while the buff is on you; the addon never reads whether it is.
;(function()
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetOption("buff", "showMissing", true)
    local bar = B:Get("buff")
    local holder = bar.holders[1]
    Equal(tostring(holder.glowHost) .. " " .. tostring(B:GlowsMissing("buff", "Thorns")), "nil false", "off at first: no glow made")
    Equal(tostring(B:SetGlowMissing("buff", "Thorns", true)) .. " " .. tostring(B:SetGlowMissing("debuff", "Thorns", true)) .. " "
        .. tostring(B:SetGlowMissing("buff", "Wrath", true)), "true false false",
        "ticked for a buff on the Buffs bar; not the Debuffs bar, nor a spell not on the bar")
    local host = holder.glowHost
    Equal(tostring(host ~= nil and S[host.glow].shown) .. " " .. tostring(Last(host, "SetClipsChildren")) .. " "
        .. tostring(S[host].parent == holder) .. " " .. tostring(Last(host, "SetFrameLevel")) .. " "
        .. tostring(bar.container and Last(bar.container, "SetFrameLevel")),
        "true true true nil 6", "its spot glows, the glow clipped to the spot, at the spot's own level: under the game's icons"
        .. " (their container 5 above the bar)")
    B:SetGlowMissing("buff", "Thorns", false)
    Equal(tostring(S[host.glow].shown), "false", "unticked: no glow")
    B:SetGlowMissing("buff", "Thorns", true)
    -- Kept over a reload; a name taken off the bar goes from the list too.
    local saved = ForeverEnhancedCooldownManagerDB
    Fresh()
    ns = Load(saved)
    B = ns.Bars
    Equal(tostring(B:GlowsMissing("buff", "Thorns")) .. " " .. tostring(B:Get("buff").holders[1].glowHost ~= nil),
        "true true", "after a reload: still glows")
    B:SetAura("buff", "Thorns", false)
    Fresh()
    ns = Load(saved)
    Equal(tostring(ns.GlowMissing("buff").Thorns), "nil", "taken off the bar: no longer kept")
    Equal(#printed, 0, "no errors")
end)()

-- Count ticks (1.8.1, a player's idea: Bane of Agony's ticks): each Debuffs
-- bar icon asks the game to draw its aura's time so far over its debuff's
-- pace, rounded down, at its top left, as the addon can't read it in a
-- fight. Hidden until ticked for its debuff; the pace is set out of combat.
;(function()
    local util, enum = _G.C_StringUtil, { _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty }
    local function Game()
        _G.C_StringUtil = { CreateNumericRuleFormatter = function()
            return { rules = {}, AddBreakpoint = function(self, rule) table.insert(self.rules, rule) end,
                ClearBreakpoints = function(self) self.rules = {} end }
        end }
        _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = { Up = 1, Down = 2 }, { ElapsedDuration = 2 }
    end
    -- What slot i's icon (fixed) and group i's (packed) show: "hidden", or
    -- "every N" seconds.
    local function Shows(bar, i)
        local out = {}
        local ticks = { bar.holders[i].slot and bar.holders[i].slot.ticks, (bar.groupTicks[i] or {})[1] }
        for n = 1, 2 do
            local t = ticks[n]
            local rules = t and t.formatter.rules
            out[n] = not t and "none" or not S[t.frame].shown and "hidden" or ("every " .. tostring(rules[#rules].components[1].div)
                .. (#rules == 1 and "" or " (" .. #rules .. " rules)"))
        end
        return table.concat(out, " / ")
    end
    -- Without the game's number rules (an older build): nothing asked, no errors.
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:SetAura("debuff", "Moonfire", true)
    Equal(tostring(S[B:Get("debuff").container].slots.b1.supplied.SetDurationText) .. " " .. tostring(B:Get("debuff").holders[1].slot.ticks),
        "nil nil", "no number rules in the game: no count asked for")
    Fresh()
    Game()
    ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    B = ns.Bars
    local bar = B:Get("debuff")
    local slot = S[bar.container].slots.b1
    local options = slot.supplied.durationTextOptions
    local component = options and options.textFormat.components[1]
    Equal(table.concat({ tostring(slot.supplied.SetDurationText ~= nil), tostring(S[B:Get("buff").container].slots.b1.supplied.SetDurationText),
        tostring(options and options.textFormat.formatString), tostring(component and component.property),
        tostring((S[slot.supplied.SetDurationText].points[1] or {})[1]), tostring(S[bar.holders[1].slot.ticks.frame].shown) }, " "),
        "true nil {} 2 TOPLEFT false", "each Debuffs bar icon asks for its time so far (not the Buffs bar's), at its top left, hidden")
    -- Ticked for a debuff on the bar that ticks; not for the Buffs bar, a
    -- spell not on the bar, nor one that doesn't tick.
    B:SetAura("debuff", "Moonfire", true)
    B:SetAura("debuff", "Wrath", true)
    Equal(Shows(bar, 1), "hidden / hidden", "packed (the default): the group's icon made, still hidden")
    B:SetAura("buff", "Moonfire", true)
    Equal(table.concat({ tostring(B:SetCountTicks("debuff", "Moonfire", true)), tostring(B:SetCountTicks("buff", "Moonfire", true)),
        tostring(B:SetCountTicks("debuff", "Corruption", true)), tostring(B:SetCountTicks("debuff", "Wrath", true)) }, " "),
        "true false false false", "ticked for Moonfire on the Debuffs bar only; not on the Buffs bar (it's on there too), nor"
        .. " Corruption (it ticks, but isn't on the bar), nor Wrath (no ticks)")
    B:SetAura("buff", "Moonfire", false)
    -- Paces from the game's data: one that ticks once, as it ends, isn't
    -- offered (its count would read 0 throughout); a trap kept under its old
    -- name still is.
    Equal(tostring(B:TickPace("Bane of Agony")) .. " " .. tostring(B:TickPace("Bane of Doom")) .. " "
        .. tostring(B:TickPace("Immolation Trap Effect")) .. " " .. tostring(B:TickPace("Rupture@3")), "2 nil 3 2",
        "Agony every 2 s; not Bane of Doom; the trap by its old name; a fixed rank by its spell's")
    -- The table from build 70938's data (15 Nov 2026): Deadly Poison I to
    -- V, Penance, Lacerating Strikes and Explosive Trap count now (by its
    -- old name too, Explosive Trap Effect); Deep Wound still does. Frost
    -- Trap doesn't (old name Frost Trap Aura): its periodic trigger fires
    -- nothing, only its slow does anything. Each trap lasts its debuff's own
    -- length, not the 60 s its laying spell waits on the ground. Curse of
    -- Idiocy is gone: nothing in Forever teaches it, so the Debuffs page no
    -- longer offers it.
    Equal(table.concat({ tostring(B:TickPace("Deadly Poison")), tostring(B:TickPace("Deadly Poison V")), tostring(B:TickPace("Penance")),
        tostring(B:TickPace("Lacerating Strikes")), tostring(B:TickPace("Explosive Trap")), tostring(B:TickPace("Explosive Trap Effect")),
        tostring(B:TickPace("Frost Trap")), tostring(B:TickPace("Frost Trap Aura")), tostring(B:TickPace("Deep Wound")),
        tostring(B:TickPace("Curse of Idiocy")), table.concat(ns.DEBUFF_LASTS["Explosive Trap"] or {}, ","),
        table.concat(ns.DEBUFF_LASTS["Frost Trap"] or {}, ","), table.concat(ns.DEBUFF_LASTS["Freezing Trap"] or {}, ","),
        table.concat(ns.DEBUFF_LASTS["Immolation Trap"] or {}, ","), tostring(ns.DEBUFF_LASTS["Curse of Idiocy"]) }, " "),
        "3 3 1 3 2 2 nil nil 3 nil 20 30 10,15,20 15 nil",
        "new paces: Deadly Poison, Penance, Lacerating Strikes, Explosive Trap (old name too), Deep Wound; not Frost Trap;"
        .. " the traps' debuff lengths only; none for Curse of Idiocy")
    Equal(Shows(bar, 1) .. " | " .. Shows(bar, 2), "every 3 / every 3 | hidden / hidden",
        "Moonfire's icon counts every 3 seconds, its pace in the game's data, fixed and packed; Wrath's doesn't")
    -- Fixed spots (Show missing ... greyed): the same.
    B:SetOption("debuff", "showMissing", true)
    Equal(Shows(bar, 1), "every 3 / every 3", "fixed spots count too, one rule each (the old one cleared)")
    -- Taken off and put back: it starts afresh, unticked, as after a reload;
    -- ticked again, the count follows it to its new place, after Wrath.
    B:SetAura("debuff", "Moonfire", false)
    B:SetAura("debuff", "Moonfire", true)
    Equal(tostring(B:CountsTicks("debuff", "Moonfire")) .. " | " .. Shows(bar, 1) .. " | " .. Shows(bar, 2),
        "false | hidden / hidden | hidden / hidden", "taken off and put back: unticked, as after a reload")
    B:SetCountTicks("debuff", "Moonfire", true)
    Equal(Shows(bar, 1) .. " | " .. Shows(bar, 2), "hidden / hidden | every 3 / every 3", "ticked again: counting in its new place")
    -- In a fight, the change waits for it to end (the icons are the game's).
    lockdown = true
    B:SetCountTicks("debuff", "Moonfire", false)
    Equal(Shows(bar, 2), "every 3 / every 3", "unticked in a fight: still counting until it ends")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Shows(bar, 2), "hidden / hidden", "the fight over: hidden")
    B:SetCountTicks("debuff", "Moonfire", true)
    -- Joined into one icon with Wrath, which doesn't tick: the game shows
    -- whichever is up and the addon can't tell which in a fight, so that
    -- icon can't count; the Debuffs page says why (B:TickClash).
    B:SetJoined("debuff", 2, true)
    Equal(Shows(bar, 1) .. " | " .. tostring(B:TickClash("debuff", "Moonfire")) .. " " .. tostring(B:TickClash("debuff", "Wrath")),
        "hidden / hidden | Wrath nil", "joined with Wrath (no ticks; this game has no colour curves to tell them apart): hidden,"
        .. " and Moonfire's row names Wrath (Wrath's has no Count ticks)")
    B:SetJoined("debuff", 2, false)
    Equal(Shows(bar, 2) .. " | " .. tostring(B:TickClash("debuff", "Moonfire")), "every 3 / every 3 | nil", "apart again: counting")
    -- Its count is smaller than the stack count, tucked in the corner, clear
    -- of the countdown.
    Equal(tostring(Last(bar.holders[2].slot.ticks.text, "SetFontObject")) .. " " .. tostring(Last(bar.holders[2].slot.count, "SetFontObject")),
        ns.Style:Ticks(bar.holders[2].size) .. " " .. ns.Style:Count(bar.holders[2].size), "the tick count's own smaller font")
    Equal(ns.Style:Ticks(36) .. " " .. ns.Style:Ticks(20), "FECMFont10 FECMFont8", "10 at 36, 8 at the smallest icons")
    -- From 1 by default, like stacks (a player's ask: Bane of Agony): rounded
    -- up, the time taken as at least a moment so it never reads 0 as it
    -- lands; from 0, rounded down, the old rule cleared each time.
    local ticks = bar.holders[2].slot.ticks
    local function Rule()
        local rules = ticks.formatter.rules
        local rule = rules[#rules]
        return rule.components[1].rounding .. " " .. tostring(rule.min) .. " " .. #rules
    end
    Equal(Rule(), "1 0.01 1", "from 1: rounded up, never 0 as it lands")
    B:SetOption("debuff", "tickFrom", 0)
    Equal(Rule(), "2 nil 1", "from 0: rounded down")
    B:SetOption("debuff", "tickFrom", 1)
    -- Where it sits, its size and colour: the Debuffs page's, on fixed spots
    -- and packed icons alike (the packed one at its drawn size, then scaled).
    B:SetOption("debuff", "tickAt", "BOTTOMRIGHT")
    B:SetOption("debuff", "tickColour", "gold")
    B:SetOption("debuff", "tickSize", 200)
    local function Look(t, size)
        local point = S[t.text].points[1] or {}
        return table.concat({ tostring(point[1]), tostring(point[2]), tostring(point[3]), tostring(Last(t.text, "SetJustifyH")),
            tostring((S[t.text].colour or {})[1]), tostring((S[t.text].colour or {})[2]),
            tostring(Last(t.text, "SetFontObject") == ns.Style:Ticks(size, 200)) }, " ")
    end
    Equal(Look(ticks, bar.holders[2].size) .. " | " .. Look(bar.groupTicks[2][1], 36),
        "BOTTOMRIGHT -1 1 RIGHT 1 0.82 true | BOTTOMRIGHT -1 1 RIGHT 1 0.82 true",
        "bottom right, gold, twice the size: on the fixed spot and the packed icon")
    B:SetOption("debuff", "tickAt", "CENTER")
    Equal(tostring((S[ticks.text].points[1] or {})[1]) .. " " .. tostring(#S[ticks.text].points) .. " " .. tostring(Last(ticks.text, "SetJustifyH")),
        "CENTER 1 CENTER", "the centre: one point, moved, not added")
    B:SetOption("debuff", "tickAt", "TOP")
    local top = S[ticks.text].points[1] or {}
    Equal(tostring(top[1]) .. " " .. tostring(top[2]) .. " " .. tostring(top[3]) .. " " .. tostring(Last(ticks.text, "SetJustifyH")),
        "TOP 0 -1 CENTER", "top centre (a player's pick): tucked a pixel in from the top")
    -- On the edge (the same player): centred on the border at its spot,
    -- half outside; the centre stays the centre.
    B:SetOption("debuff", "tickEdge", true)
    top = S[ticks.text].points[1] or {}
    Equal(tostring(top[1]) .. " " .. tostring(top[2] == ticks.frame) .. " " .. tostring(top[3]) .. " " .. tostring(top[4]) .. " "
        .. tostring(top[5]) .. " " .. tostring(#S[ticks.text].points), "CENTER true TOP 0 0 1", "on the edge: centred on the top border")
    B:SetOption("debuff", "tickAt", "TOPRIGHT")
    top = S[ticks.text].points[1] or {}
    Equal(tostring(top[1]) .. " " .. tostring(top[3]), "CENTER TOPRIGHT", "a corner: centred on the corner")
    B:SetOption("debuff", "tickAt", "CENTER")
    top = S[ticks.text].points[1] or {}
    Equal(tostring(top[1]) .. " " .. tostring(top[2]) .. " " .. tostring(top[3]), "CENTER 0 0", "the centre: as before")
    -- Custom (the colour pop-up): its own colour, kept beside it; a new one
    -- drawn at once, as a named one is.
    ns.BarData("debuff").tickCustom = "336699"
    B:SetOption("debuff", "tickColour", ns.CUSTOM)
    local custom = ("%.1f,%.1f,%.1f"):format(S[ticks.text].colour[1], S[ticks.text].colour[2], S[ticks.text].colour[3])
    ns.BarData("debuff").tickCustom = "ff0000"
    B:SetOption("debuff", "tickColour", ns.CUSTOM)
    Equal(custom .. " " .. ("%.1f,%.1f,%.1f"):format(S[ticks.text].colour[1], S[ticks.text].colour[2], S[ticks.text].colour[3])
        .. " " .. ("%.1f"):format(S[bar.groupTicks[2][1].text].colour[1]), "0.2,0.4,0.6 1.0,0.0,0.0 1.0",
        "a custom colour on the count, a new one at once, on packed icons too")
    for field, value in pairs({ tickAt = "TOPLEFT", tickColour = "white", tickSize = 100, tickEdge = false, tickCustom = "" }) do
        B:SetOption("debuff", field, value)
    end
    -- Kept over a reload; a name taken off the bar goes from the list too.
    local saved = ForeverEnhancedCooldownManagerDB
    Fresh()
    Game()
    ns = Load(saved)
    B = ns.Bars
    Equal(tostring(B:CountsTicks("debuff", "Moonfire")) .. " " .. Shows(B:Get("debuff"), 2), "true every 3 / none",
        "after a reload: still counting (fixed spots, so no packed groups made)")
    local own = ns.ProfileName()
    ns.CopyProfile("Raid")
    Equal(tostring(ns.ProfileName()) .. " " .. tostring(B:CountsTicks("debuff", "Moonfire")), "Raid true", "a copy of the profile counts too")
    ns.UseProfile(own)
    B:SetAura("debuff", "Moonfire", false)
    Fresh()
    Game()
    ns = Load(saved)
    Equal(tostring(ns.CountTicks("debuff").Moonfire), "nil", "taken off the bar: no longer kept")
    -- The old test's settings (/ccm ticks) go, and the command with them.
    saved.devTickTest, saved.devTickProbe, saved.devTickPace, saved.devSoundLog = true, {}, {}, { "last session's line" }
    Fresh()
    Game()
    ns = Load(saved)
    Equal(tostring(saved.devTickTest) .. " " .. tostring(saved.devTickProbe) .. " " .. tostring(saved.devTickPace) .. " "
        .. tostring(ns.ToggleTickTest) .. " " .. tostring(saved.devSoundLog), "nil nil nil nil nil",
        "the old test's settings cleared, and last session's aura sound log")
    _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = util, enum[1], enum[2]
    Equal(#printed, 0, "no errors")
end)()

-- Count ticks in a joined icon (a player's case: Bane of Doom beside Agony):
-- with the game's colour curves, the count runs at the counted debuff's pace
-- and goes see-through for the others, told apart by how long each lasts;
-- two as long, or a length not known, can't be told apart. And Glow when
-- missing on the Debuffs bar (the same player as the Buffs bar's), only
-- with an enemy targeted.
;(function()
    local before = { _G.C_StringUtil, _G.C_CurveUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty }
    Fresh()
    _G.C_StringUtil = { CreateNumericRuleFormatter = function()
        return { rules = {}, AddBreakpoint = function(self, rule) table.insert(self.rules, rule) end,
            ClearBreakpoints = function(self) self.rules = {} end }
    end }
    _G.C_CurveUtil = { CreateColorCurve = function()
        return { points = {}, AddPoint = function(self, x, c) table.insert(self.points, { x, c }) end,
            ClearPoints = function(self) self.points = {} end }
    end }
    _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = { Up = 1, Down = 2 }, { ElapsedDuration = 2, TotalDuration = 4 }
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    local bar = B:Get("debuff")
    local options = S[bar.container].slots.b1.supplied.durationTextOptions
    local color = options and options.textColor
    Equal(tostring(color and color.property) .. " " .. tostring(color ~= nil and color.curve == bar.holders[1].slot.ticks.curve), "4 true",
        "each count coloured by a curve on how long its aura lasts")
    B:SetAura("debuff", "Moonfire", true)
    B:SetAura("debuff", "Wrath", true)
    B:SetOption("debuff", "showMissing", true)
    B:SetCountTicks("debuff", "Moonfire", true)
    B:SetJoined("debuff", 2, true)
    ns.DEBUFF_LASTS.Wrath = { 30 } -- Wrath as a debuff lasting 30 s
    B:Changed()
    local ticks = bar.holders[1].slot.ticks
    local function Curve()
        local out = {}
        for _, point in ipairs(ticks.curve.points) do out[#out + 1] = point[1] .. "=" .. point[2].a end
        return table.concat(out, " ")
    end
    Equal(tostring(S[ticks.frame].shown) .. " | " .. Curve() .. " | " .. tostring(B:TickClash("debuff", "Moonfire")),
        "true | 0=1 20.99=1 21.01=0 100000=0 | nil",
        "joined with Wrath (30 s): counting, see-through from half way between Moonfire's 12 s and Wrath's 30")
    ns.DEBUFF_LASTS.Wrath = { 12 }
    B:Changed()
    Equal(tostring(S[ticks.frame].shown) .. " " .. tostring(B:TickClash("debuff", "Moonfire")), "false Wrath",
        "as long as Moonfire's: can't be told apart, hidden, and the row says why")
    ns.DEBUFF_LASTS.Wrath = nil
    B:Changed()
    Equal(tostring(S[ticks.frame].shown) .. " " .. tostring(B:TickClash("debuff", "Moonfire")), "false Wrath", "a length not known: the same")
    -- Two ticked at different paces (a review's case: Serpent then Viper
    -- Sting): the later one's row names the earlier, whichever is asked.
    ns.TICK_PERIODS.Wrath, ns.DEBUFF_LASTS.Wrath = 2, { 30 }
    Equal(tostring(B:TickClash("debuff", "Wrath")) .. " " .. tostring(B:TickClash("debuff", "Moonfire")), "Moonfire nil",
        "Moonfire counted: Wrath's row (second, another pace) names Moonfire; Moonfire's own row is fine")
    ns.TICK_PERIODS.Wrath = nil
    -- The one in the way is the one as long as a counted one, not just the
    -- first other (a review's case: Curses of Tongues, Weakness, Idiocy).
    ns.DEBUFF_LASTS.Thorns = { 12 }
    Equal(select(3, B:IconTicks({ "Wrath", "Thorns", "Moonfire" }, { Moonfire = true })), "Thorns",
        "as long as Moonfire: Thorns is named, not Wrath")
    ns.DEBUFF_LASTS.Thorns, ns.DEBUFF_LASTS.Wrath = nil, nil
    -- Rupture's lengths with each combo point (a review's case).
    Equal(table.concat(ns.DEBUFF_LASTS.Rupture, ","), "6,8,10,12,14,16", "Rupture lasts 6 to 16 s with combo points")
    -- The traps (a review's case): Immolation Trap counted in one icon with
    -- Explosive or Frost Trap is told apart by each debuff's own length (15 s
    -- against 20 or 30), not the 60 s their laying spells wait on the ground.
    local function Told(other)
        local pace, shows, clash = B:IconTicks({ "Immolation Trap", other }, { ["Immolation Trap"] = true })
        local out = {}
        for _, each in ipairs(shows or {}) do out[#out + 1] = each[1] .. "=" .. tostring(each[2]) end
        return tostring(pace) .. " " .. table.concat(out, ",") .. " " .. tostring(clash)
    end
    Equal(Told("Explosive Trap") .. " | " .. Told("Frost Trap"), "3 15=true,20=false nil | 3 15=true,30=false nil",
        "Immolation Trap counted beside Explosive or Frost Trap: told apart by their debuffs' lengths")
    B:SetJoined("debuff", 2, false)
    Equal(tostring(S[ticks.frame].shown) .. " " .. Curve(), "true 0=1 100000=1", "apart again: counting, its colour throughout")
    -- Glow when missing on the Debuffs bar: only with an enemy targeted.
    Equal(tostring(B:SetGlowMissing("debuff", "Moonfire", true)) .. " " .. tostring(B:GlowsMissing("debuff", "Moonfire")), "true true",
        "ticked for a debuff on the Debuffs bar")
    local host = bar.holders[1].glowHost
    target, hostile = false, false
    Fire("PLAYER_TARGET_CHANGED")
    local none = host and S[host].alpha
    target, hostile = true, true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(tostring(host ~= nil) .. " " .. tostring(none) .. " " .. tostring(host and S[host].alpha) .. " "
        .. tostring(host and S[host.glow].shown), "true 0 1 true", "its spot glows only with an enemy targeted")
    B:SetOption("debuff", "greyedNoTarget", true)
    target, hostile = false, false
    Fire("PLAYER_TARGET_CHANGED")
    Equal(tostring(S[host].alpha) .. " " .. tostring(S[bar.holders[1].icon].alpha), "0 0.45",
        "kept greyed with no target: the spot stays greyed, but no glow with nothing to put it on")
    -- Not on a corpse (a review's case): your target dying puts it out.
    target, hostile = true, true
    Fire("PLAYER_TARGET_CHANGED")
    local dead = _G.UnitIsDeadOrGhost
    _G.UnitIsDeadOrGhost = function(unit) return unit == "target" end
    Fire("UNIT_FLAGS", "target")
    local corpse = S[host].alpha
    _G.UnitIsDeadOrGhost = dead
    Equal(tostring(corpse) .. " " .. tostring(S[B.driver].events.UNIT_FLAGS), "0 true", "your target dead: no glow (heard as it dies)")
    _G.C_StringUtil, _G.C_CurveUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty =
        before[1], before[2], before[3], before[4]
    Equal(#printed, 0, "no errors")
end)()

-- Count ticks on the Cooldowns and Utility icons (Squirt, 14 Nov 2026, in
-- the Shaman preset review: the preset hides the Debuffs bar, so Flame
-- Shock's ticks on its Cooldowns icon). Ticked in a spell's own panel, off
-- by default, only for a spell whose debuff ticks. While the bar shows buff
-- and debuff times, one more slot on its debuff container, told the same
-- spells as the icon's debuff time, holds only the count: so it shows just
-- while your debuff is up on your target. The debuff's time is secret in a
-- fight, so the game draws the count (its time so far through the rule the
-- addon set out of combat), as on the Debuffs bar; the addon reads no aura.
-- Where it sits, its size and colour are the bar's own. Nothing made for a
-- bar with none ticked; kept over a reload and copied with the profile, as
-- the Debuffs bar's is; gone with its spell.
;(function()
    local before = { _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty }
    -- A fresh game with the number rules, and a shaman's Flame Shock known.
    local function Game()
        Fresh()
        _G.C_StringUtil = { CreateNumericRuleFormatter = function()
            return { rules = {}, AddBreakpoint = function(self, rule) table.insert(self.rules, rule) end,
                ClearBreakpoints = function(self) self.rules = {} end }
        end }
        _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = { Up = 1, Down = 2 }, { ElapsedDuration = 2 }
        table.insert(book[2].items, { name = "Flame Shock", subName = "Rank 1", spellID = 8050, iconID = 135813 })
    end
    Game()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:Assign("Flame Shock", "cd")
    B:Assign("Wrath", "cd")
    B:AddItem("cd", 5512)
    local cd = B:Get("cd")
    -- Off by default, nothing kept; offered for Flame Shock on the bar it's
    -- on, not Wrath (no ticks), nor where Flame Shock isn't, nor the Buffs bar.
    Equal(table.concat({ tostring(B:CountsTicks("cd", "Flame Shock")), tostring(ns.ProfileLists().countTicks.cd),
        tostring(B:SetCountTicks("cd", "Wrath", true)), tostring(B:SetCountTicks("util", "Flame Shock", true)),
        tostring(B:SetCountTicks("buff", "Flame Shock", true)), tostring(B:TickPace("Flame Shock")) }, " "), "false nil false false false 3",
        "off by default with nothing kept; not for Wrath, nor a bar Flame Shock isn't on; its pace every 3 s")
    -- Ticked with Show buff and debuff time off: kept, but nothing made.
    Equal(tostring(B:SetCountTicks("cd", "Flame Shock", true)) .. " " .. tostring(B:CountsTicks("cd", "Flame Shock")) .. " "
        .. tostring(cd.auraContainers) .. " " .. tostring(cd.tickSlots), "true true nil nil",
        "ticked with buff and debuff times off: kept, nothing made, nothing drawn")
    -- With them on: one count slot on the debuff side, told Flame Shock's
    -- spells as its debuff time is, only yours, its icon holding only the count.
    B:SetOption("cd", "showAuras", true)
    local t = S[cd.auraContainers.t]
    local k1, t1 = t.slots.k1, t.slots.t1
    local slot = cd.tickSlots and cd.tickSlots[1]
    local ticks = slot and slot.ticks
    local options = k1 and k1.supplied.durationTextOptions
    local component = options and options.textFormat.components[1]
    local function IDs(set)
        local list = {}
        for id in pairs(set or {}) do list[#list + 1] = id end
        table.sort(list)
        return table.concat(list, ",")
    end
    Equal(table.concat({ tostring(k1 and k1.filter), tostring(k1 and k1.enabled), tostring(k1 and k1.filters.includeSpellIDs[8050]),
        tostring(k1 and k1.filters.isFromPlayerOrPlayerPet), tostring(k1 and IDs(k1.filters.includeSpellIDs) == IDs(t1.filters.includeSpellIDs)),
        tostring(t.slots.k2), tostring(k1 and k1.supplied.SetIcon), tostring(k1 and k1.supplied.SetDurationCooldown) }, " "),
        "HARMFUL|PLAYER true true true true nil nil nil",
        "one count slot, your debuff on your target, the very spells its debuff time watches; no icon or sweep of its own")
    Equal(tostring(component and component.property) .. " " .. tostring(component and ticks and component.formatter == ticks.formatter) .. " "
        .. tostring(ticks and k1.supplied.SetDurationText == ticks.text) .. " " .. tostring(Last(slot.anchor, "SetAllPoints") == cd.icons[1]),
        "2 true true true", "the game draws its time so far through the count's rule, over Flame Shock's icon")
    local rules = ticks.formatter.rules
    Equal(#rules .. " " .. rules[1].components[1].div .. " " .. rules[1].components[1].rounding .. " " .. tostring(S[ticks.frame].shown),
        "1 3 1 true", "every 3 seconds, from 1 like stacks, its count set to show")
    -- In sight only while your Flame Shock is on the target (the game shows
    -- the slot's icon then), as its debuff time is; nothing read by the addon.
    local reads = AuraReads
    t.Update({ { id = 8050, harmful = true, mine = true } })
    local up = tostring(InSight(ticks.text)) .. " " .. tostring(InSight(t1.button))
    t.Update({})
    local gone = tostring(InSight(ticks.text)) .. " " .. tostring(InSight(t1.button))
    t.Update({ { id = 8050, harmful = true, other = true } })
    local theirs = tostring(InSight(ticks.text))
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    t.Update({ { id = 8050, harmful = true, mine = true } })
    local fight = tostring(InSight(ticks.text)) .. " " .. containerCallsInCombat
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(up .. " | " .. gone .. " | " .. theirs .. " | " .. fight .. " | " .. (AuraReads - reads), "true true | false false | false | true 0 | 0",
        "counting while your Flame Shock is up, with its time; not while it's gone, nor another player's; in a fight the game"
        .. " draws it with nothing asked of the container; no aura read")
    -- Where it sits, its size and colour, from 0: the Cooldowns bar's own,
    -- the Debuffs bar's left as they were.
    B:SetOption("cd", "tickAt", "BOTTOMLEFT")
    B:SetOption("cd", "tickColour", "gold")
    B:SetOption("cd", "tickFrom", 0)
    local point = S[ticks.text].points[1] or {}
    local debuff = ns.BarData("debuff")
    Equal(table.concat({ tostring(point[1]), tostring((S[ticks.text].colour or {})[2]), tostring(rules ~= ticks.formatter.rules),
        tostring(ticks.formatter.rules[1].components[1].rounding), tostring(Last(ticks.text, "SetFontObject") == ns.Style:Ticks(cd.icons[1].size)),
        debuff.tickAt, debuff.tickColour, tostring(debuff.tickFrom) }, " "), "BOTTOMLEFT 0.82 true 2 true TOPLEFT white 1",
        "bottom left, gold, from 0 (rounded down), sized for its icon: the Cooldowns bar's own; the Debuffs bar's as they were")
    -- Unticked in a fight: counting until it ends, then switched off and hidden.
    lockdown = true
    B:SetCountTicks("cd", "Flame Shock", false)
    local still = tostring(k1.enabled) .. " " .. tostring(S[ticks.frame].shown) .. " " .. tostring(cd.auraPending)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(still .. " | " .. tostring(k1.enabled) .. " " .. tostring(S[ticks.frame].shown), "true true true | false false",
        "unticked in a fight: still counting until it ends, then off and hidden")
    -- Ticked again, then Show buff and debuff time off: the slot switched
    -- off and its count hidden (none drawn while the icon shows no time).
    B:SetCountTicks("cd", "Flame Shock", true)
    local again = tostring(k1.enabled) .. " " .. tostring(S[ticks.frame].shown) .. " " .. tostring(t.slots.k2)
    B:SetOption("cd", "showAuras", false)
    t.Update({ { id = 8050, harmful = true, mine = true } })
    Equal(again .. " | " .. tostring(k1.enabled) .. " " .. tostring(S[ticks.frame].shown) .. " " .. tostring(InSight(ticks.text)),
        "true true nil | false false false", "ticked again: the same slot; buff and debuff times off: off, nothing drawn")
    B:SetOption("cd", "showAuras", true)
    Equal(ns.DebugReport():match("1%. Flame Shock[^\n]*"):match(" | counts ticks.*$"), " | counts ticks every 3 s: slot k1, rule 3:0",
        "/ccm debug says it counts, and how")
    -- Kept over a reload, and in a copy of the profile; the Debuffs bar's
    -- tick settings and Count ticks left alone.
    -- (Moonfire on Cat Form's own Cooldowns list only, as Swap with my form
    -- keeps it: kept too.)
    local saved = ForeverEnhancedCooldownManagerDB
    local mine = saved.profiles[ns.ProfileName()]
    mine.countTicks.cd.Wrath, mine.countTicks.cd.Gone, mine.countTicks.cd.Moonfire = "yes", true, true
    mine.forms = { [1] = { cd = { "Moonfire" } } }
    Game()
    ns = Load(saved)
    B = ns.Bars
    local kept = {}
    for name, on in pairs(ns.ProfileLists().countTicks.cd or {}) do kept[#kept + 1] = name .. "=" .. tostring(on) end
    table.sort(kept)
    Equal(table.concat(kept, " ") .. " " .. ns.BarData("cd").tickAt .. " " .. tostring(ns.BarData("cd").tickFrom),
        "Flame Shock=true Moonfire=true BOTTOMLEFT 0", "after a reload: Flame Shock still counts, and Moonfire on a form's list"
        .. " (odd ones dropped); its bar's settings kept")
    local own = ns.ProfileName()
    ns.CopyProfile("Raid")
    Equal(tostring(ns.ProfileName()) .. " " .. tostring(B:CountsTicks("cd", "Flame Shock")), "Raid true", "a copy of the profile counts too")
    ns.UseProfile(own)
    -- Moved to Utility: gone from Cooldowns, as it's off that bar; ticked
    -- there, it counts on that bar.
    B:Assign("Flame Shock", "util")
    Equal(tostring(B:CountsTicks("cd", "Flame Shock")) .. " " .. tostring(B:SetCountTicks("util", "Flame Shock", true)) .. " "
        .. tostring(B:CountsTicks("util", "Flame Shock")), "false true true", "moved to Utility: off Cooldowns, ticked there on its own")
    -- Taken off: gone, and none kept after a reload.
    B:Assign("Flame Shock", nil)
    Equal(tostring(B:CountsTicks("util", "Flame Shock")) .. " " .. tostring((ns.ProfileLists().countTicks.util or {})["Flame Shock"]),
        "false nil", "taken off: no longer kept")
    _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = before[1], before[2], before[3]
    Equal(#printed, 0, "no errors")
end)()

-- Cooldown only: one icon's cooldown in place of its buff or debuff time --------------------------
-- (Squirt, 25 Nov 2026: he put Stormstrike on a Cooldowns bar showing buff
-- and debuff times, and its icon showed the 12 seconds of the debuff it
-- leaves on the target instead of its own 8 second cooldown.) Ticked in a
-- spell's own panel, that one icon is left out of the bar's times: the
-- spells an icon's slots watch are the one gate (IDs), so both its slots go
-- off, the name its place is held under goes with them, its anchor parks out
-- of sight and the icon's own cooldown underneath is all that's left, while
-- every other icon on the bar keeps its time. Its count of its debuff's
-- ticks goes too (that count shows only while the time does), and an icon
-- ticked before the bar is laid out has no count slot made at all. Its glow
-- for a proc the game doesn't light stays: that's a glow, not a time, and
-- goes by the proc's own buff. Off by default; ticked in a fight, nothing is
-- asked of the container until it ends; a profile with Count ticks ticked
-- too keeps both, with Cooldown only winning.
;(function()
    local before = { _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty }
    -- A fresh game with the number rules (for Count ticks), a shaman's
    -- Stormstrike and Flame Shock known, and a warlock's Shadow Bolt for the
    -- proc glow.
    local function Game()
        Fresh()
        _G.C_StringUtil = { CreateNumericRuleFormatter = function()
            return { rules = {}, AddBreakpoint = function(self, rule) table.insert(self.rules, rule) end,
                ClearBreakpoints = function(self) self.rules = {} end }
        end }
        _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = { Up = 1, Down = 2 }, { ElapsedDuration = 2 }
        table.insert(book[2].items, { name = "Stormstrike", subName = "Rank 1", spellID = 17364, iconID = 132314 })
        table.insert(book[2].items, { name = "Flame Shock", subName = "Rank 1", spellID = 8050, iconID = 135813 })
        -- (A warlock's Shadow Bolt, the one spell Shadow Trance lights.)
        table.insert(book[2].items, { name = "Shadow Bolt", subName = "Rank 1", spellID = 686, iconID = 136197 })
    end
    Game()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B, A = ns.Bars, ns.IconAuras
    local cd, p, t
    local function Grab()
        cd = B:Get("cd")
        p, t = S[cd.auraContainers.p], S[cd.auraContainers.t]
    end
    -- Your Stormstrike and your Flame Shock, both up on your target.
    local DEBUFFS = { { id = 17364, harmful = true, mine = true }, { id = 8050, harmful = true, mine = true } }
    -- A spell's place on the bar with those debuffs up: its two slots on or
    -- off, the name the place is held under, whether its anchor sits over its
    -- icon (SetAllPoints leaves it no point of its own) or out of sight at
    -- -10000, and whether the game shows its overlay.
    local function Spot(name)
        local i
        for at = 1, cd.count do
            if cd.icons[at].name == name then i = at end
        end
        if not i then return "not on the bar" end
        local anchor, slot = cd.auraAnchors[i], t.slots["t" .. i]
        local point = S[anchor].points[1]
        t.Update(DEBUFFS)
        return ("%s/%s %s %s %s"):format(tostring(p.slots["p" .. i].enabled), tostring(slot.enabled), tostring(cd.auraNames[i]),
            point and (tostring(point[1]) .. " " .. tostring(point[4]))
                or (Last(anchor, "SetAllPoints") == cd.icons[i] and "over its icon" or "elsewhere"), tostring(InSight(slot.button)))
    end
    B:Assign("Stormstrike", "cd")
    B:Assign("Flame Shock", "cd")
    B:SetOption("cd", "showAuras", true)
    Grab()
    local reads = AuraReads

    -- Off by default: nothing kept, and both icons show their debuff's time,
    -- Stormstrike's 12 seconds over its own 8 second cooldown.
    Equal(tostring(ns.ProfileLists().cooldownOnly) .. " | " .. Spot("Stormstrike") .. " | " .. Spot("Flame Shock") .. " | "
        .. tostring(B:CooldownOnly("cd", "Stormstrike")),
        "nil | true/true Stormstrike over its icon true | true/true Flame Shock over its icon true | false",
        "off by default: nothing kept, both icons' slots on over them, each showing its debuff's time")
    -- Ticked for Stormstrike: kept, and its slots told no spells at all, so
    -- both go off, its name goes with them, its anchor parks and the game
    -- shows nothing over it with its debuff up. The bar still shows the
    -- times and Flame Shock's icon still shows its dot's.
    Equal(tostring(B:SetCooldownOnly("cd", "Stormstrike", true)) .. " " .. tostring(B:CooldownOnly("cd", "Stormstrike")) .. " | "
        .. Spot("Stormstrike") .. " | " .. Spot("Flame Shock") .. " | " .. tostring(A:On(cd)) .. " "
        .. tostring(ns.BarData("cd").showAuras),
        "true true | false/false nil CENTER -10000 false | true/true Flame Shock over its icon true | true true",
        "ticked: its slots off, its name and anchor gone with them, nothing shown over it; the bar's times and the rest of it untouched")
    -- Its own cooldown is what's left: read for its own spell and set on its
    -- own icon, as it always was.
    local icon
    for i = 1, cd.count do
        if cd.icons[i].name == "Stormstrike" then icon = cd.icons[i] end
    end
    cooldownCalls = {}
    B:RefreshAll()
    local read = false
    for _, id in ipairs(cooldownCalls) do if id == 17364 then read = true end end
    Equal(tostring(read) .. " " .. tostring(Last(icon.cooldown, "SetCooldownFromDurationObject") ~= nil), "true true",
        "its own cooldown is all that's left: read for Stormstrike's own spell and set on its icon")

    -- Count ticks on Flame Shock: its count slot on, counting while its
    -- debuff is up. Ticked Cooldown only too, the count goes with the time,
    -- as it only shows while that does: the one gate leaves the count slot
    -- no spells either, so it goes off, forgets its spell, hides and parks.
    -- The tick stays as the player left it, and /ccm debug says why.
    B:SetCountTicks("cd", "Flame Shock", true)
    local k1, slot = t.slots.k1, cd.tickSlots[1]
    local counting = tostring(k1.enabled) .. " " .. tostring(slot.name) .. " " .. tostring(S[slot.ticks.frame].shown)
    B:SetCooldownOnly("cd", "Flame Shock", true)
    local parked = S[slot.anchor].points[1]
    Equal(counting .. " | " .. tostring(k1.enabled) .. " " .. tostring(slot.name) .. " " .. tostring(S[slot.ticks.frame].shown) .. " "
        .. tostring(parked and parked[4]) .. " | " .. tostring(B:CountsTicks("cd", "Flame Shock")) .. " | " .. Spot("Flame Shock"),
        "true Flame Shock true | false nil false -10000 | true | false/false nil CENTER -10000 false",
        "the count goes with the time: its slot off, its spell forgotten, its count hidden and parked, its tick left as it was")
    Equal(A:TickReport(cd, "Flame Shock"), " | counts ticks every 3 s: off with Cooldown only",
        "/ccm debug says why it isn't counting: off with Cooldown only")
    B:SetCooldownOnly("cd", "Flame Shock", false)
    Equal(tostring(k1.enabled) .. " " .. tostring(slot.name) .. " " .. tostring(S[slot.ticks.frame].shown) .. " | " .. Spot("Flame Shock"),
        "true Flame Shock true | true/true Flame Shock over its icon true", "unticked: its debuff's time and its count both back")

    -- Glow for more procs is a glow, not a time: it goes by the proc's own
    -- buff in a container of its own, never the spells the times watch, so a
    -- Shadow Bolt ticked Cooldown only still lights for Shadow Trance.
    B:Assign("Shadow Bolt", "cd")
    B:SetOption("cd", "glowProcs", true)
    Grab()
    B:SetCooldownOnly("cd", "Shadow Bolt", true)
    local box = S[cd.procGlow.container]
    box.Update({ { id = 17941 } })
    Equal(Spot("Shadow Bolt") .. " | " .. tostring(box.slots.g1.enabled) .. " "
        .. tostring(box.slots.g1.filters.includeSpellIDs[17941]) .. " " .. tostring(S[box.slots.g1.button].shown),
        "false/false nil CENTER -10000 false | true true true",
        "its time off, its proc glow untouched: still told Shadow Trance, and lit by it")
    B:SetCooldownOnly("cd", "Shadow Bolt", false)

    -- Ticked in a fight: its time still showing with nothing asked of the
    -- container, then off with nothing left behind once the fight ends, as
    -- every change to these containers waits (A:Apply).
    B:SetCooldownOnly("cd", "Stormstrike", false)
    Grab()
    local calls = containerCallsInCombat
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    B:SetCooldownOnly("cd", "Stormstrike", true)
    local fight = Spot("Stormstrike") .. " " .. tostring(cd.auraPending) .. " " .. (containerCallsInCombat - calls)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fight .. " | " .. Spot("Stormstrike") .. " " .. tostring(cd.auraPending) .. " | " .. (AuraReads - reads),
        "true/true Stormstrike over its icon true true 0 | false/false nil CENTER -10000 false nil | 0",
        "ticked in a fight: its time still up with nothing asked of the container, then off once it ends; no aura read by the addon")

    -- A profile with both ticked for one entry (an older one, or a shared
    -- string): Cooldown only wins, nothing errors, and no count slot is even
    -- made. The ticks that can't be kept are dropped as it loads: a name no
    -- list has, a Debuffs bar (which can't hold this tick), and one that
    -- isn't true.
    local saved = ForeverEnhancedCooldownManagerDB
    local mine = saved.profiles[ns.ProfileName()]
    mine.cooldownOnly = { cd = { ["Flame Shock"] = true, Gone = true, Stormstrike = "yes" }, debuff = { Moonfire = true } }
    mine.countTicks = { cd = { ["Flame Shock"] = true } }
    Game()
    ns = Load(saved)
    B, A = ns.Bars, ns.IconAuras
    Grab()
    local kept = {}
    for key, set in pairs(ns.ProfileLists().cooldownOnly or {}) do
        for name in pairs(set) do kept[#kept + 1] = key .. ":" .. name end
    end
    table.sort(kept)
    Equal(table.concat(kept, " ") .. " | " .. tostring(B:CountsTicks("cd", "Flame Shock")) .. " "
        .. tostring(B:CooldownOnly("cd", "Flame Shock")) .. " " .. tostring(cd.tickSlots) .. " | " .. Spot("Flame Shock") .. " | "
        .. Spot("Stormstrike"),
        "cd:Flame Shock | true true nil | false/false nil CENTER -10000 false | true/true Stormstrike over its icon true",
        "reloaded with both ticked: both kept, its plain cooldown and no count slot made at all; the odd ones dropped,"
        .. " so Stormstrike's time is back")
    _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = before[1], before[2], before[3]
    Equal(#printed, 0, "no errors")
end)()

-- Icon details on the aura containers' icons -------------------------------------------------------
-- The swipe, the edge line and the countdown's size, colour and spot reach
-- the Buffs and Debuffs bars' icons (packed and fixed) and the buff and
-- debuff times over the cooldown icons: as each is made, and after a change,
-- out of a fight only, as their borders are (a change made in one waits for
-- it to end). Their numbers are put in the middle of the art as each is
-- made (as on your bars' icons: never left wherever the game puts them).

;(function()
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    B:Assign("Wrath", "cd")
    B:SetOption("cd", "showAuras", true)
    B:SetOption("debuff", "showMissing", true)
    B:Changed()
    local packed = B:Get("buff").groupParts[1]
    local fixed = B:Get("debuff").holders[1].slot
    local over = B:Get("cd").auraAnchors[1].parts[1]
    local own = B:Get("cd").icons[1].cooldown
    local function Looks(cooldown)
        local swipe, numbers = S[cooldown].last.SetSwipeColor, S[cooldown].numbers
        local at = numbers and S[numbers].points[1]
        return ("%g,%g,%g,%g"):format(swipe[1], swipe[2], swipe[3], swipe[4]) .. " " .. tostring(Last(cooldown, "SetDrawEdge")) .. " "
            .. tostring(Last(cooldown, "SetCountdownFont")) .. " " .. (at and (at[1] .. " " .. at[4] .. " " .. at[5]) or "game's")
    end
    local function All() return Looks(packed.cooldown) .. " | " .. Looks(fixed.cooldown) .. " | " .. Looks(over.cooldown) end
    Equal(All() .. " | " .. tostring(Last(packed.cooldown, "SetReverse")), "0,0,0,0.7 false FECMFont18 CENTER 0 0 | 0,0,0,0.7 false"
        .. " FECMFont18 CENTER 0 0 | 0,0,0,0.7 false FECMFont18 CENTER 0 0 | true",
        "at the defaults: each as it always was, its numbers set in the middle of its art as it's made")
    local numbers = S[packed.cooldown].numbers
    Equal(tostring(S[numbers].points[1][2] == packed.cooldown) .. " " .. S[numbers].points[1][3] .. " " .. #S[numbers].points,
        "true CENTER 1", "on the middle of its own cooldown, one point only: nothing of the addon's moves it off-centre")
    -- Changed in a fight: your own icons at once, the containers' as it ends.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    for key, value in pairs({ swipeColour = "blue", swipeSeeThrough = 20, countdownSize = 50, countdownColour = "green",
        countdownSpot = "BOTTOMLEFT", swipeEdge = true, edgeColour = "orange" }) do ns.Set(key, value) end
    ns.Style:ApplyDetails()
    local fight = All() .. " || " .. Looks(own)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fight, "0,0,0,0.7 false FECMFont18 CENTER 0 0 | 0,0,0,0.7 false FECMFont18 CENTER 0 0 | 0,0,0,0.7 false FECMFont18 CENTER 0 0"
        .. " || 0.24,0.55,0.88,0.8 true FECMCountdown9 BOTTOMLEFT 1 1", "in a fight: your own icons at once, the containers' icons left alone")
    Equal(All() .. " | " .. ("%g,%g,%g"):format(S[packed.cooldown].last.SetEdgeColor[1], S[packed.cooldown].last.SetEdgeColor[2],
        S[packed.cooldown].last.SetEdgeColor[3]), "0.24,0.55,0.88,0.8 true FECMCountdown9 BOTTOMLEFT 1 1 | 0.24,0.55,0.88,0.8 true"
        .. " FECMCountdown9 BOTTOMLEFT 1 1 | 0.24,0.55,0.88,0.8 true FECMCountdown9 BOTTOMLEFT 1 1 | 1,0.5,0.25",
        "as it ends: a blue swipe at 80%, the orange edge line, small green numbers in the bottom left, on each")
    -- New icons come in them too, as they're made.
    B:SetAura("debuff", "Wrath", true)
    B:Changed()
    local second = B:Get("debuff").holders[2].slot
    Equal(Looks(second.cooldown), "0.24,0.55,0.88,0.8 true FECMCountdown9 BOTTOMLEFT 1 1", "a new icon made in the details picked")
    -- Timer text (minutes then seconds) on the containers' icons too: out of
    -- a fight only, as the rest; and back to the game's own after.
    do
        local made = setmetatable({}, { __index = function() return function() end end })
        local util, enum, read = _G.C_StringUtil, _G.Enum, Proto.GetCountdownAbbrevThreshold
        _G.C_StringUtil = { CreateSecondsFormatter = function() return made end }
        _G.Enum = setmetatable({ SecondsFormatterAbbreviation = { OneLetter = 2 }, SecondsFormatterInterval = { Seconds = 0 },
            SecondsFormatterRounding = { RoundUp = 0 } }, { __index = enum })
        function Proto:GetCountdownAbbrevThreshold() return 90 end
        local function Text(cooldown)
            local formatter, switch = S[cooldown].last.SetCountdownFormatter, S[cooldown].last.SetCountdownAbbrevThreshold
            return (formatter == nil and "-" or formatter[1] == made and "m" or tostring(formatter[1])) .. "/"
                .. (switch == nil and "-" or tostring(switch[1]))
        end
        local function Texts()
            return Text(packed.cooldown) .. " " .. Text(fixed.cooldown) .. " " .. Text(over.cooldown) .. " " .. Text(second.cooldown)
                .. " | " .. Text(own)
        end
        Fire("PLAYER_REGEN_DISABLED")
        lockdown = true
        ns.Set("countdownFormat", "minutes")
        ns.Style:ApplyDetails()
        local fight = Texts()
        lockdown = false
        Fire("PLAYER_REGEN_ENABLED")
        Equal(fight .. " || " .. Texts(), "-/- -/- -/- -/- | m/60 || m/60 m/60 m/60 m/60 | m/60",
            "Timer text picked in a fight: your own icons at once, the containers' as it ends")
        ns.Set("countdownFormat", "game")
        ns.Style:ApplyDetails()
        Equal(Texts(), "nil/90 nil/90 nil/90 nil/90 | nil/90", "back to the game's own: the formatter cleared, the game's switch back")
        _G.C_StringUtil, _G.Enum, Proto.GetCountdownAbbrevThreshold = util, enum, read
    end
    -- Back to the defaults: each as it always was, its numbers back in the middle.
    for _, key in ipairs(ns.ICON_DETAILS) do ns.Set(key, ns.DEFAULTS[key]) end
    ns.Style:ApplyDetails()
    Equal(All(), "0,0,0,0.7 false FECMFont18 CENTER 0 0 | 0,0,0,0.7 false FECMFont18 CENTER 0 0 | 0,0,0,0.7 false FECMFont18 CENTER 0 0",
        "the defaults again: as they always were, the numbers in the middle")
    Equal(#printed, 0, "no errors")
end)()

-- Big stacks in the middle on the Buffs bars' icons ------------------------------------------------------
-- (A player's idea.) Ticked, a Buffs bar's icons (packed and fixed slots;
-- a weapon enchant's spot too, not checked here) show the stack count in the middle at the
-- countdown's size, and the countdown smaller along the bottom (or in the
-- Spot picked): always, stacks or none, never reading a count. Out of a
-- fight only, as the other details; ticked in one, it waits for the end.
-- The Debuffs bars' icons and the buff times over your cooldown icons stay
-- as they are. Unticked: back in the corner as they were made.

;(function()
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    B:Assign("Wrath", "cd")
    B:SetOption("cd", "showAuras", true)
    B:SetOption("debuff", "showMissing", true)
    B:Changed()
    local packed = B:Get("buff").groupParts[1]
    local fixed = B:Get("debuff").holders[1].slot
    local over = B:Get("cd").auraAnchors[1].parts[1]
    local function Pt(region, box)
        local p = S[region].points[#S[region].points]
        if not p then return "-" end
        if p.n == 3 then return p[1] .. " " .. p[2] .. " " .. p[3] end -- (from its parent, as made)
        return p[1] .. " " .. (p[2] == box and "box" or "?") .. " " .. p[4] .. " " .. p[5]
    end
    local function One(parts)
        return tostring(Last(parts.count, "SetFontObject")) .. " " .. Pt(parts.count, parts.box) .. " / "
            .. tostring(Last(parts.cooldown, "SetCountdownFont")) .. " " .. Pt(S[parts.cooldown].numbers or parts.cooldown)
    end
    local function All() return One(packed) .. " | " .. One(fixed) .. " | " .. One(over) end
    local before = All()
    Equal(tostring(packed.buff) .. " " .. tostring(fixed.buff) .. " " .. tostring(over.buff), "true false nil",
        "only the Buffs bar's icons are buff icons")
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    ns.Set("bigStacks", true)
    ns.Style:ApplyDetails()
    local fight = All()
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(tostring(fight == before) .. " || " .. All(), "true || FECMFont18 CENTER box 0 0 / FECMFont13 BOTTOM ? 0 1 | "
        .. before:match("| (.*)$"), "ticked in a fight: nothing till it ends; then the Buffs icon's count big in the middle,"
        .. " its countdown small along the bottom, the Debuffs icon and the buff time over Wrath as they were")
    -- A new Buffs icon comes in it; the Spot picked takes the small countdown.
    ns.Set("countdownSpot", "TOPLEFT")
    ns.Style:ApplyDetails()
    B:SetOption("buff", "showMissing", true)
    B:Changed()
    local slot = B:Get("buff").holders[1].slot
    Equal(One(slot), "FECMFont18 CENTER box 0 0 / FECMFont13 TOPLEFT ? 1 -1", "a fixed Buffs slot made while ticked: in it, the countdown"
        .. " in the Spot picked")
    ns.Set("countdownSpot", "CENTER")
    -- Unticked: back in the corner at a count's size, the numbers in the middle.
    ns.Set("bigStacks", false)
    ns.Style:ApplyDetails()
    Equal(One(slot) .. " | " .. One(packed), "FECMFont13 BOTTOMRIGHT box -1 1 / FECMFont18 CENTER ? 0 0 | FECMFont13 BOTTOMRIGHT box -1 1"
        .. " / FECMFont18 CENTER ? 0 0", "unticked: each count back in its corner, the countdown big in the middle")
    Equal(#printed, 0, "no errors")
end)()

-- Icons drawn like Blizzard's on the aura containers' icons ----------------------------------------
-- (A player's idea: Blizzard's look with Swap with my form.) Icon details'
-- Icons reach the Buffs and Debuffs bars' icons (packed, fixed slots and the
-- spots under them) and the buff and debuff times over the cooldown icons.
-- A container's icon gets its pieces (mask, frame, range shadow) as it's
-- made, hidden, since it only takes art then; the spots and your own icons
-- only once Blizzard is picked. Picked in a fight, your own icons change at
-- once and the containers' as it ends. Blizzard: masked whole art filling
-- the icon, in its frame, its swipe; the times over your icons lose their
-- gold edge for Blizzard's gold swipe, running as its cooldown items'; no
-- border round any of them. A greyed Debuffs spot going with no enemy takes
-- its frame with it. Square puts each back exactly.

;(function()
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true, iconBorder = "icon" })
    local B, Style = ns.Bars, ns.Style
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    B:Assign("Wrath", "cd")
    B:SetOption("cd", "showAuras", true)
    B:SetOption("debuff", "showMissing", true)
    B:Changed()
    target, hostile = true, true -- (the greyed Debuffs spots show with an enemy targeted)
    Fire("PLAYER_TARGET_CHANGED")
    local buff, debuff, cd = B:Get("buff"), B:Get("debuff"), B:Get("cd")
    local packed, holder = buff.groupParts[1], debuff.holders[1]
    local fixed, over, own = holder.slot, cd.auraAnchors[1].parts[1], cd.icons[1]
    -- One icon as drawn: masks on its art, the art's coordinates and points,
    -- its frame shown and its points, its swipe's art.
    local function Drawn(kit, cooldown)
        local frame, swipe = kit.frame, cooldown and Last(cooldown, "SetSwipeTexture")
        local p = frame and S[frame].points[1]
        return #(S[kit.art].masks or {}) .. " " .. tostring(Last(kit.art, "SetTexCoord")) .. " " .. #S[kit.art].points .. " "
            .. tostring(frame ~= nil and S[frame].shown) .. (p and S[frame].shown and (" " .. p[4] .. "," .. p[5]) or "") .. " "
            .. (swipe == nil and "-" or swipe == Style.FLAT and "flat" or swipe == Style.BLIZZARD_SWIPE and "blizzard" or tostring(swipe))
    end
    local function All()
        return Drawn(packed.shape, packed.cooldown) .. " | " .. Drawn(fixed.shape, fixed.cooldown) .. " | " .. Drawn(holder.shape)
            .. " | " .. Drawn(over.shape, over.cooldown)
    end
    local function Over()
        local swipe = S[over.cooldown].last.SetSwipeColor
        return tostring(S[over.edge].shown) .. " " .. tostring(Last(over.cooldown, "SetReverse")) .. " "
            .. ("%g,%g,%g,%g"):format(swipe[1], swipe[2], swipe[3], swipe[4])
    end
    local function Ringed(decor) return tostring(decor.border ~= nil and S[decor.border[1]].shown == true) end
    local SQUARE = "0 0.08 0 false flat | 0 0.08 0 false flat | 0 0.08 0 false - | 0 0.08 0 false flat"
    Equal(All() .. " | " .. Over() .. " | " .. tostring(packed.shape.mask ~= nil) .. " " .. tostring(over.shape.mask ~= nil) .. " "
        .. tostring(holder.shape.mask) .. " " .. tostring(own.shape.mask) .. " | " .. Ringed(packed.decor) .. " " .. Ringed(holder.decor),
        SQUARE .. " | true true 0,0,0,0.7 | true true nil nil | true true",
        "square as always: the containers' icons get Blizzard's pieces as they're made, hidden; the spots and your icons none yet")
    -- Picked in a fight: your own icons at once, the containers' (and their spots) as it ends.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    ns.Set("iconStyle", "blizzard")
    Style:ApplyDetails()
    local fight = All() .. " || " .. Drawn(own.shape, own.cooldown)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fight, SQUARE .. " || 1 0 2 true -7,6 blizzard", "in a fight: your own icon at once, the containers' left alone")
    Equal(All() .. " | " .. Over(), "1 0 2 true -7,6 blizzard | 1 0 2 true -7,6 blizzard | 1 0 2 true -7,6 - | 1 0 2 true -7,6 blizzard"
        .. " | false false 1,0.95,0.57,0.7", "as it ends: each masked, whole, in Blizzard's frame and swipe; the time over your"
        .. " icon in Blizzard's gold swipe, running its way, no gold edge")
    local mask = packed.shape.mask
    Equal(tostring(Last(mask, "SetAtlas")) .. " " .. tostring(Last(packed.shape.frame, "SetAtlas")) .. " "
        .. tostring(S[mask].parent == S[packed.shape.art].parent) .. " " .. tostring(Last(mask, "SetAllPoints") == packed.shape.art),
        "UI-HUD-CoolDownManager-Mask UI-HUD-CoolDownManager-IconOverlay true true",
        "Blizzard's own mask and frame atlases, the mask on the icon's own button, over its art")
    Equal(Ringed(packed.decor) .. " " .. Ringed(holder.decor), "false false", "no border round them")
    -- New icons come drawn like Blizzard's.
    B:SetAura("debuff", "Wrath", true)
    B:Changed()
    local second = debuff.holders[2]
    Equal(Drawn(second.slot.shape, second.slot.cooldown) .. " | " .. Drawn(second.shape), "1 0 2 true -7,6 blizzard | 1 0 2 true -7,6 -",
        "a new icon and its spot drawn like Blizzard's as they're made")
    -- A greyed Debuffs spot going with no enemy takes Blizzard's frame with it.
    target = false
    Fire("PLAYER_TARGET_CHANGED")
    local gone = tostring(S[holder.icon].alpha) .. " " .. tostring(S[holder.shape.frame].shown)
    target, hostile = true, true
    Fire("PLAYER_TARGET_CHANGED")
    Equal(gone .. " | " .. tostring(S[holder.icon].alpha) .. " " .. tostring(S[holder.shape.frame].shown), "0 false | 0.45 true",
        "no enemy: the greyed spot goes, frame and all; back with one")
    -- A bigger bar: the spots drawn at their new size (Blizzard's frame further out).
    B:SetOption("debuff", "size", 50)
    local p = S[holder.icon].points[1]
    Equal(p[1] .. " " .. p[4] .. "," .. p[5] .. " | " .. Drawn(holder.shape) .. " | " .. Drawn(fixed.shape, fixed.cooldown),
        "TOPLEFT 0,0 | 1 0 2 true -9,8 - | 1 0 2 true -9,8 blizzard", "at 50: the art fills the spot, the frame 9 and 8 past it,"
        .. " as Blizzard's own 50 icon")
    -- Names under the spots go under Blizzard's frame (8 under the spot at 50).
    B:SetOption("debuff", "showNames", true)
    local function Name()
        local at = S[holder.label].points[1]
        return at[1] .. " " .. tostring(at[2] == holder) .. " " .. at[3] .. " " .. at[4] .. "," .. at[5]
    end
    local under = Name()
    -- Back to square: each exactly as before.
    ns.Set("iconStyle", "square")
    Style:ApplyDetails()
    Equal(All() .. " | " .. Over() .. " | " .. Drawn(own.shape, own.cooldown) .. " | " .. Ringed(packed.decor) .. " " .. Ringed(holder.decor),
        SQUARE .. " | true true 0,0,0,0.7 | 0 0.08 0 false flat | true true", "square again: every piece back as it was, the gold"
        .. " edge, the swipe running the buff's way in Icon details' colour, and the borders")
    Equal(under .. " | " .. Name(), "TOP true BOTTOM 0,-11 | TOP true BOTTOM 0,-3",
        "a spot's name under Blizzard's frame (3 under it), and back just under the spot when square")
    Equal(#printed, 0, "no errors")
end)()

-- Should the game refuse Blizzard's look on an aura container's icon (its
-- pieces as the icon is made, or the mask on art already handed to it), the
-- bars still start and work, square or unmasked, nothing printed, and
-- /ccm debug says what was refused.
;(function()
    local create, add = Proto.CreateMaskTexture, Proto.AddMaskTexture
    -- Pieces refused as the containers' icons are made (Blizzard picked at login).
    Fresh()
    Proto.CreateMaskTexture = function(self)
        if S[self].kind == "Button" then error("refused") end
        return create(self)
    end
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true, iconStyle = "blizzard" })
    local B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:Assign("Wrath", "cd")
    local parts, own = B:Get("buff").groupParts[1], B:Get("cd").icons[1]
    Equal(tostring(B:Get("buff").container ~= nil) .. " " .. #parts.shape.cooldowns .. " " .. tostring(parts.shape.refused) .. " "
        .. #(S[parts.shape.art].masks or {}) .. " " .. tostring(Last(parts.shape.art, "SetTexCoord")) .. " | "
        .. #(S[own.texture].masks or {}) .. " | " .. #printed, "true 1 true 0 0.08 | 1 | 0",
        "pieces refused: the Buffs bar still starts, its icons square; your own icons drawn like Blizzard's; nothing printed")
    Equal(tostring(ns.DebugReport():match("Look: [^\n]*"):find("icons blizzard (refused: ", 1, true) ~= nil), "true", "/ccm debug says so")
    Proto.CreateMaskTexture = create
    -- The mask refused on art already handed over (picked later): drawn in
    -- its frame, unmasked.
    Fresh()
    ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    parts = B:Get("buff").groupParts[1]
    Proto.AddMaskTexture = function() error("refused") end
    ns.Set("iconStyle", "blizzard")
    ns.Style:ApplyDetails()
    Proto.AddMaskTexture = add
    Equal(#(S[parts.shape.art].masks or {}) .. " " .. tostring(S[parts.shape.frame].shown) .. " " .. tostring(parts.shape.masked == true) .. " "
        .. #printed .. " " .. tostring(ns.Style.shapeError ~= nil), "0 true false 0 true", "the mask refused: in its frame, unmasked, nothing printed")
    ns.Set("iconStyle", "square")
    ns.Style:ApplyDetails()
    Equal(#(S[parts.shape.art].masks or {}) .. " " .. tostring(S[parts.shape.frame].shown) .. " " .. tostring(Last(parts.shape.art, "SetTexCoord"))
        .. " " .. #printed, "0 false 0.08 0", "and square again as before")
end)()

-- Settings per spell on the aura containers' icons -------------------------------------------------
-- An entry's own countdown font and size (set in its panel on a bar's page)
-- reach its icon on the Buffs and Debuffs bars (a packed one's and a fixed
-- spot's) and the buff and debuff time over its cooldown icon: out of a
-- fight only, as Icon details do (one set in a fight waits for it to end),
-- while your own icons change at once. A joined icon takes the first of its
-- entries with a look. New icons are made in it; Icon details keep it.

;(function()
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetAura("buff", "Moonfire", true)
    B:SetAura("debuff", "Moonfire", true)
    B:Assign("Wrath", "cd")
    B:SetOption("cd", "showAuras", true)
    B:SetOption("debuff", "showMissing", true)
    B:Changed()
    local buff, debuff, cd = B:Get("buff"), B:Get("debuff"), B:Get("cd")
    local function Font(cooldown) return tostring(Last(cooldown, "SetCountdownFont")) end
    -- A packed entry's icons (its group's, all alike), by its place.
    local function Group(index)
        local font
        for _, parts in ipairs(buff.groupParts) do
            if parts.index == index then
                local own = Font(parts.cooldown)
                if font and font ~= own then return "mixed" end
                font = own
            end
        end
        return font or "none"
    end
    local function All()
        local over = cd.auraAnchors[1].parts
        return Group(1) .. " " .. Group(2) .. " | " .. Font(debuff.holders[1].slot.cooldown)
            .. " | " .. Font(over[1].cooldown) .. " " .. Font(over[2].cooldown) .. " || " .. Font(cd.icons[1].cooldown)
    end
    Equal(All(), "FECMFont18 FECMFont18 | FECMFont18 | FECMFont18 FECMFont18 || FECMFont18", "none with a look: each as before")
    -- Set in a fight: your own icon at once, the containers' as it ends.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    local set = tostring(B:SetSpellLook("Thorns", "font", "barlow")) .. " " .. tostring(B:SetSpellLook("Moonfire", "size", 150)) .. " "
        .. tostring(B:SetSpellLook("Wrath", "font", "fira"))
    local fight = All()
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(set .. " | " .. fight, "true true true | FECMFont18 FECMFont18 | FECMFont18 | FECMFont18 FECMFont18 || FECMFontfira18",
        "set in a fight: your own Wrath icon in Fira at once, the containers' icons left alone")
    Equal(All(), "FECMFontbarlow18 FECMFont27 | FECMFont27 | FECMFontfira18 FECMFontfira18 || FECMFontfira18",
        "as it ends: Thorns' packed icon in Barlow, Moonfire's at 150% on both bars, Wrath's time over its icon in Fira")
    -- A joined icon: the first of its entries with a look.
    B:SetSpellLook("Moonfire", "font", "saira")
    B:SetJoined("buff", 2, true)
    B:Changed()
    local joined = Group(1)
    B:SetSpellLook("Thorns", "font", nil)
    Equal(joined .. " " .. Group(1), "FECMFontbarlow18 FECMFontsaira27", "joined: Thorns' look, the first; without it, Moonfire's")
    -- Icon details keep each icon's own: Moonfire's own size, Wrath's own font at the new size.
    ns.Set("countdownSize", 50)
    ns.Style:ApplyDetails()
    Equal(Font(debuff.holders[1].slot.cooldown) .. " " .. Font(cd.auraAnchors[1].parts[1].cooldown) .. " " .. Font(cd.icons[1].cooldown)
        .. " " .. Group(1), "FECMFontsaira27 FECMFontfira9 FECMFontfira9 FECMFontsaira27",
        "a smaller countdown on the Look page: each keeps its own font, and an own size stays")
    ns.Set("countdownSize", 100)
    ns.Style:ApplyDetails()
    -- A new spot is made in its entry's look.
    B:SetAura("debuff", "Wrath", true)
    B:Changed()
    Equal(Font(debuff.holders[2].slot.cooldown), "FECMFontfira18", "a new spot for Wrath, made in its look")
    -- Taken off a bar: kept while another list has it; off its last, it goes.
    B:SetAura("buff", "Moonfire", false)
    local kept = ns.Style:LookKey(ns.SpellLook("Moonfire"))
    B:SetAura("debuff", "Moonfire", false)
    Equal(kept .. " " .. tostring(ns.SpellLook("Moonfire")) .. " " .. ns.Style:LookKey(ns.SpellLook("Wrath")), "saira/150 nil fira/",
        "off the Buffs bar: kept for the Debuffs bar; off that too: gone; Wrath, still on two, keeps its own")
    Equal(#printed, 0, "no errors")
end)()

-- Warn at N seconds left (a player's idea: Siphon Life warning with 3
-- seconds left on the target, Demon Armor at 10 minutes, together with Glow
-- when missing). The addon can't read an aura's time in a fight, so the
-- game draws it all, from rules set out of combat: the warned entry's
-- countdown turns red from N (its cooldown's formatter, written as the
-- Timer text picked), packed or fixed; round a fixed spot a red edge from N
-- (a second slot on the same spells, made with the rest, drawing only its
-- time left through a rule: the edge under N, nothing from N); and out of a
-- fight your own buff's spot glows from N, read from your buffs then, with
-- one timer for the next to cross. Off by default: nothing set or read.
;(function()
    local before = { _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty, _G.C_Timer, clock }
    local function Game()
        _G.C_StringUtil = { CreateNumericRuleFormatter = function()
            return { rules = {}, AddBreakpoint = function(self, rule) table.insert(self.rules, rule) end,
                ClearBreakpoints = function(self) self.rules, self.cleared = {}, (self.cleared or 0) + 1 end }
        end }
        _G.Enum.NumericRuleFormatRounding = { Nearest = 0, Up = 1, Down = 2 }
        _G.Enum.DurationTextBindingProperty = { RemainingDuration = 0, ElapsedDuration = 2, TotalDuration = 4 }
    end
    -- A rule set as text: each rule from its first second, red(...) in red, "edge N" the edge N across.
    local function Rules(formatter)
        if formatter == nil then return "none" end
        local out = {}
        for _, rule in ipairs(formatter.rules) do
            local text = rule.format:gsub("|cffff4040(.-)|r", "red(%1)"):gsub("|T[^:]*LowEdge:(%d+):%d+:[^|]*|t", "edge %1")
            out[#out + 1] = rule.threshold .. "=" .. text
        end
        return table.concat(out, " ")
    end
    -- A cooldown's numbers: "unset" with nothing ever set, else its rules ("none" once cleared).
    local function Numbers(cooldown)
        local call = S[cooldown].last.SetCountdownFormatter
        if not call then return "unset" end
        return Rules(call[1])
    end
    local function Slots(container)
        local made, on = 0, 0
        for key, slot in pairs(S[container].slots) do
            if key:find("^w") then
                made = made + 1
                if slot.enabled then on = on + 1 end
            end
        end
        return made .. " edge slots, " .. on .. " on"
    end

    -- An older game without number rules: no edge slots, and a warning
    -- leaves the countdown as it was.
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:SetAura("debuff", "Moonfire", true)
    B:SetWarnAt("debuff", "Moonfire", 3)
    local bar = B:Get("debuff")
    Equal(Slots(bar.container) .. " | " .. tostring(bar.marks) .. " | " .. Numbers(bar.groupParts[1].cooldown) .. " | " .. #printed,
        "0 edge slots, 0 on | nil | unset | 0", "no number rules in the game: no edge slots, the countdown as it was, no errors")

    -- With them: each aura bar makes its 16 edge slots with its 16 spots, all off.
    Fresh()
    Game()
    ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    B = ns.Bars
    bar = B:Get("debuff")
    local box = S[bar.container]
    local w1 = box.slots.w1
    local options = w1.supplied.durationTextOptions
    local text = w1.supplied.SetDurationText
    Equal(table.concat({ Slots(bar.container), Slots(B:Get("buff").container), box.made .. " made, " .. box.late .. " late",
        tostring(options.textFormat.formatString), tostring(options.textFormat.components[1].property),
        Rules(options.textFormat.components[1].formatter), tostring(S[w1.button].last.EnableMouse[1]),
        tostring(S[w1.button].last.SetAllPoints[1] == bar.holders[1]), tostring((S[text].points[1] or {})[1]),
        tostring(S[S[text].parent].last.SetFrameLevel[1]) }, " | "),
        "16 edge slots, 0 on | 16 edge slots, 0 on | 32 made, 0 late | {} | 0 | 0= | false | true | CENTER | 6",
        "each aura bar: 16 edge slots made with its spots, all off; each asks for its icon's time left, writes nothing yet, never"
        .. " takes the mouse, sits on its entry's spot, its text centred on a layer above the spot's icon")
    -- Nothing warned: nothing set on any icon, nothing of yours read.
    B:SetAura("debuff", "Moonfire", true)
    B:SetAura("buff", "Thorns", true)
    B:SetOption("buff", "showMissing", true)
    local reads = AuraReads
    Equal(Numbers(bar.groupParts[1].cooldown) .. " " .. Numbers(B:Get("buff").holders[1].slot.cooldown) .. " | " .. (AuraReads - reads) .. " "
        .. tostring(S[B.driver].events.UNIT_AURA == true) .. " | " .. tostring(B:WarnAt("debuff", "Moonfire")) .. " | "
        .. Slots(bar.container), "unset unset | 0 false | nil | 16 edge slots, 0 on",
        "off by default: no icon's numbers touched, none of your buffs read or heard")

    -- Moonfire warns at 3 seconds on the packed Debuffs bar: its countdown red under 3, as the game writes it; no edge.
    local packed = bar.groupParts[1]
    Equal(tostring(B:SetWarnAt("debuff", "Moonfire", 3)) .. " | " .. Numbers(packed.cooldown) .. " | " .. Slots(bar.container) .. " | "
        .. tostring(packed.index), "true | 0=red(%d) 3=%d 60=%dm 3600=%dh | 16 edge slots, 0 on | 1",
        "packed: Moonfire's countdown red under 3 seconds, then as before; no edge, as a packed icon has no spot to ring")
    -- Fixed spots (Show missing debuffs greyed): the edge slot on Moonfire's own spells, on its spot, the edge under 3.
    B:SetOption("debuff", "showMissing", true)
    local holder = bar.holders[1]
    local mark = holder.mark
    local w, b = box.slots.w1, box.slots.b1
    Equal(table.concat({ Numbers(holder.slot.cooldown), tostring(w.enabled), tostring(w.filters.includeSpellIDs == b.filters.includeSpellIDs),
        tostring(w.filters.isFromPlayerOrPlayerPet), Rules(mark.formatter), Slots(bar.container) }, " | "),
        "0=red(%d) 3=%d 60=%dm 3600=%dh | true | true | true | 0=edge 45 3= | 16 edge slots, 1 on",
        "fixed: its countdown red under 3, and its edge slot on, on the same spells as its spot (yours only), the edge 45 across"
        .. " (1.25 times its 36) under 3 and nothing from 3")
    local edge = mark.formatter.rules[1].format
    Equal(edge, "|T" .. ns.MEDIA .. "LowEdge:45:45:0:0:64:64:0:64:0:64:255:64:64|t", "the edge: the addon's own ring, tinted red")
    -- Changed to 5: each rule sent once; a bigger bar sizes the edge to it.
    local cleared = mark.formatter.cleared or 0
    B:SetWarnAt("debuff", "Moonfire", 5)
    Equal(Rules(mark.formatter) .. " | " .. (mark.formatter.cleared - cleared) .. " | " .. Numbers(holder.slot.cooldown),
        "0=edge 45 5= | 1 | 0=red(%d) 5=%d 60=%dm 3600=%dh", "5 seconds: the edge's rule replaced once, the numbers red under 5")
    -- Sent again with nothing changed: neither the numbers' formatter (fixed or packed) nor the edge's rule goes again.
    local sentFixed, sentPacked = S[holder.slot.cooldown].last.SetCountdownFormatter, S[packed.cooldown].last.SetCountdownFormatter
    cleared = mark.formatter.cleared
    ns.BuffBar:Apply(bar)
    Equal(tostring(rawequal(S[holder.slot.cooldown].last.SetCountdownFormatter, sentFixed)) .. " "
        .. tostring(rawequal(S[packed.cooldown].last.SetCountdownFormatter, sentPacked)) .. " " .. (mark.formatter.cleared - cleared),
        "true true 0", "applied again with nothing changed: no formatter or edge rule sent again")
    B:SetOption("debuff", "size", 48)
    Equal(Rules(mark.formatter), "0=edge 60 5=", "a bigger bar: the edge 60 across")
    B:SetOption("debuff", "size", 36)
    -- In a fight the icons are the game's: a change waits for it to end.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    B:SetWarnAt("debuff", "Moonfire", 10)
    local fight = Rules(mark.formatter) .. " " .. Numbers(holder.slot.cooldown)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fight .. " | " .. Rules(mark.formatter) .. " " .. Numbers(holder.slot.cooldown),
        "0=edge 45 5= 0=red(%d) 5=%d 60=%dm 3600=%dh | 0=edge 45 10= 0=red(%d) 10=%d 60=%dm 3600=%dh",
        "set in a fight: as it was until the fight ends, then 10")
    -- Joined with Wrath (Moonfire first): Wrath's alone, then Moonfire's, the first in the icon's order.
    B:SetAura("debuff", "Wrath", true)
    B:SetJoined("debuff", 2, true)
    B:SetWarnAt("debuff", "Moonfire", 0)
    B:SetWarnAt("debuff", "Wrath", 30)
    local wrath = Rules(mark.formatter)
    B:SetWarnAt("debuff", "Moonfire", 3)
    Equal(wrath .. " | " .. Rules(mark.formatter) .. " | " .. tostring(w.filters.includeSpellIDs[5176]) .. " " .. Slots(bar.container),
        "0=edge 45 30= | 0=edge 45 3= | true 16 edge slots, 1 on", "joined: Wrath's 30 while only it warns, then Moonfire's 3 (the first"
        .. " in the icon's order); one edge slot, on both spells")
    B:SetJoined("debuff", 2, false)
    B:SetWarnAt("debuff", "Wrath", nil)
    -- Off: the numbers back to the game's own, the edge slot off.
    B:SetWarnAt("debuff", "Moonfire", 0)
    Equal(Numbers(holder.slot.cooldown) .. " | " .. tostring(w.enabled) .. " | " .. Rules(mark.formatter) .. " | "
        .. tostring(S[holder.slot.cooldown].last.SetCountdownAbbrevThreshold), "none | false | 0= | nil",
        "Off: the formatter cleared, the edge slot off and writing nothing (the game's own switch never touched: it has none here)")
    -- The game's 1:31 form (its switch at 90): kept in the red numbers too.
    function Proto:GetCountdownAbbrevThreshold() return 90 end
    Fresh()
    Game()
    ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    B = ns.Bars
    B:SetAura("debuff", "Moonfire", true)
    B:SetWarnAt("debuff", "Moonfire", 120)
    bar = B:Get("debuff")
    packed = bar.groupParts[1]
    Equal(Numbers(packed.cooldown) .. " | " .. tostring(S[packed.cooldown].last.SetCountdownAbbrevThreshold[1]),
        "0=red(%d) 60=red(%d:%02d) 90=red(%dm) 120=%dm 3600=%dh | 60",
        "the game's 1:31 up to its switch at 90, then minutes; red under 2 minutes; the game's switch moved to a minute (the rules write 1:31)")
    local rule = S[packed.cooldown].last.SetCountdownFormatter[1].rules[2]
    Equal(rule.step .. " " .. rule.rounding .. " " .. rule.components[1].div .. "/" .. rule.components[1].rounding .. " "
        .. rule.components[2].mod .. "/" .. rule.components[2].rounding, "1 1 60/2 60/2",
        "1:31 as the game counts: whole seconds rounded up, then minutes and seconds")
    -- Timer text's minutes: the red rules in 3m, 2m, 1m, then 59s.
    ns.Set("countdownFormat", "minutes")
    ns.Style:ApplyDetails()
    Equal(Numbers(packed.cooldown), "0=red(%ds) 59=red(%dm) 120=%dm 3540=%dh", "with Timer text's minutes: 59s, then 1m, red under 2m")
    ns.Set("countdownFormat", "game")
    ns.Style:ApplyDetails()
    Equal(Numbers(packed.cooldown), "0=red(%d) 60=red(%d:%02d) 90=red(%dm) 120=%dm 3600=%dh", "and back")
    Proto.GetCountdownAbbrevThreshold = nil

    -- The Buffs bar: Thorns warns at 10 minutes, its spot greyed while missing.
    local ends, delays = {}, {}
    local get = C_UnitAuras.GetPlayerAuraBySpellID
    C_UnitAuras.GetPlayerAuraBySpellID = function(id)
        AuraReads = AuraReads + 1
        local ending = ends[id]
        if lockdown or ending == nil then return nil end
        if rawequal(ending, SECRET) then return { spellId = id, expirationTime = SECRETS.number } end
        if ending == "whole" then return SECRET end
        return { spellId = id, expirationTime = ending }
    end
    _G.C_Timer = { After = function(delay, fn)
        timers[#timers + 1] = fn
        delays[#delays + 1] = delay
    end }
    local function Run()
        local now = timers
        timers = {}
        for _, fn in ipairs(now) do fn() end
    end
    local function NextFrame() S[B.driver].scripts.OnUpdate(B.driver, 0) end
    local buff = B:Get("buff")
    B:SetAura("buff", "Thorns", true)
    B:SetOption("buff", "showMissing", true)
    B:SetGlowMissing("buff", "Thorns", true)
    holder = buff.holders[1]
    local function Lit()
        local host = holder.lowHost
        return tostring(host ~= nil and host.glow ~= nil and host.glow:IsShown())
    end
    reads = AuraReads
    ends[467] = clock + 700
    B:SetWarnAt("buff", "Thorns", 600)
    Equal(table.concat({ Lit(), tostring(delays[#delays]), tostring(AuraReads > reads), tostring(S[B.driver].events.UNIT_AURA == true),
        Numbers(holder.slot.cooldown), tostring(S[buff.container].slots.w1.enabled) }, " | "),
        "false | 100.05 | true | true | 0=red(%d) 60=red(%d:%02d) 90=red(%dm) 600=%dm 3600=%dh | true",
        "11 minutes 40 left: not lit, a timer for when it's 10 minutes; your buffs read and heard; red numbers and the edge slot too")
    -- Your buffs changing often (the same moment to wait for): still the one timer, none piling up.
    local queued, waiting = #delays, #timers
    for _ = 1, 3 do
        Fire("UNIT_AURA", "player")
        NextFrame()
    end
    Equal((#delays - queued) .. " " .. (#timers - waiting), "0 0", "your buffs changing again, the same moment to wait for: no more timers")
    -- Time passes: the timer reads it, now under 10 minutes: lit, on top of the bar's icons.
    clock = clock + 101
    Run()
    Equal(Lit() .. " " .. tostring(S[holder.lowHost].last.SetFrameLevel[1]) .. " " .. S[holder.lowHost].width,
        "true 16 36", "at 10 minutes: the ready glow lit, over the aura container's icons, the spot's size")
    -- Glow when missing too: it shows under the game's icon only while Thorns is gone; the low-time glow only while it's up.
    local both = Lit() .. " " .. tostring(holder.glowHost ~= nil)
    ends[467] = nil
    Fire("UNIT_AURA", "player")
    NextFrame()
    Equal(both .. " | " .. Lit(), "true true | false", "with Glow when missing: its glow under the game's icon (seen only while"
        .. " Thorns is gone), the low-time glow out as Thorns goes, so the two never show at once")
    -- Recast: 30 minutes again, out until it's under 10 again.
    ends[467] = clock + 1800
    Fire("UNIT_AURA", "player")
    NextFrame()
    Equal(Lit() .. " " .. tostring(delays[#delays]), "false 1200.05", "recast: out, and a timer for 20 minutes on")
    -- A stale timer does nothing: recast again, then the first one's time comes.
    ends[467] = clock + 3000
    Fire("UNIT_AURA", "player")
    NextFrame()
    clock = clock + 1201
    reads = AuraReads
    timers[1]()
    Equal(Lit() .. " " .. (AuraReads - reads), "false 0", "a timer set before a later read stands down: nothing read")
    -- A fight starts while it's lit: out; the game's red numbers and edge take over. Read again as it ends.
    ends[467] = clock + 30
    Fire("UNIT_AURA", "player")
    NextFrame()
    local lit = Lit()
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    local inFight = Lit() .. " " .. tostring(S[B.driver].events.UNIT_AURA == true)
    reads = AuraReads
    Run()
    inFight = inFight .. " " .. tostring(AuraReads == reads)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(lit .. " | " .. inFight .. " | " .. Lit(), "true | false false true | true",
        "lit, then a fight: out, nothing heard or read; lit again as it ends")
    -- Its time kept secret: out, read again a few times at most, nothing misused.
    ends[467] = SECRET
    timers = {}
    Fire("UNIT_AURA", "player")
    NextFrame()
    local tries = 0
    for _ = 1, 8 do
        if #timers == 0 then break end
        tries = tries + 1
        Run()
        NextFrame()
    end
    Equal(Lit() .. " " .. tostring(buff.lowUnread) .. " " .. tries .. " " .. tostring(SecretMisuse[1]), "false true 4 nil",
        "its time secret: out, read again four times at most, no secret misused")
    -- The whole answer secret, or auras kept secret out of a fight: no glow, nothing read past asking.
    ends[467] = "whole"
    Fire("UNIT_AURA", "player")
    NextFrame()
    local whole = Lit()
    ends[467] = clock + 30
    AurasSecret = true
    reads = AuraReads
    Fire("UNIT_AURA", "player")
    NextFrame()
    Equal(whole .. " " .. Lit() .. " " .. (AuraReads - reads), "false false 0", "a secret answer: out; auras kept secret: none read")
    AurasSecret = false
    Fire("ENCOUNTER_END")
    NextFrame()
    Equal(Lit(), "true", "the game lets them be read again (an encounter over): lit")
    -- Only when missing: Thorns has no icon while it's on you, so no warning: no glow, edge or red numbers.
    B:SetOnlyWhenMissing("buff", "Thorns", true)
    Equal(table.concat({ tostring(B:WarnUsable("buff", "Thorns")), tostring(buff.warns[1]), Lit(),
        tostring(S[buff.container].slots.w1.enabled), Numbers(holder.slot.cooldown), tostring(B:WarnAt("buff", "Thorns")) }, " "),
        "false nil false false none 600", "ticked Only when missing: no warning shows (kept for when it's unticked)")
    B:SetOnlyWhenMissing("buff", "Thorns", false)
    -- Packed (missing ones not greyed): only the red numbers; nothing read.
    B:SetOption("buff", "showMissing", false)
    reads = AuraReads
    Fire("UNIT_AURA", "player")
    NextFrame()
    local group
    for _, parts in ipairs(buff.groupParts) do
        if parts.index == 1 then group = group or parts end
    end
    Equal(Lit() .. " " .. tostring(S[buff.container].slots.w1.enabled) .. " " .. Numbers(group.cooldown) .. " "
        .. tostring(S[B.driver].events.UNIT_AURA == true) .. " " .. (AuraReads - reads),
        "false false 0=red(%d) 60=red(%d:%02d) 90=red(%dm) 600=%dm 3600=%dh false 0",
        "packed: the red numbers only; no edge or glow, and your buffs no longer read or heard")
    B:SetOption("buff", "showMissing", true)
    -- /ccm debug says it all.
    local report = ns.DebugReport()
    Equal(report:match("Warn at: [^\n]*") .. " || " .. report:match("1%. Thorns[^\n]*"), "Warn at: buff: Thorns 600s; debuff: Moonfire 120s"
        .. " | numbers: rules made 3, refused 0 | edge slots: buff made, debuff made || 1. Thorns | spells 467,782,1075,8914,9756,9910 | warn"
        .. " at 600s: red numbers true, edge on, rule 600:45, low glow true", "/ccm debug: what warns, the rules made (game 120 s, minutes"
        .. " 120 s, game 600 s), the edge slots, and each entry's state")
    -- Taken off its bar: forgotten; the glow out, the numbers cleared.
    B:SetAura("buff", "Thorns", false)
    Equal(tostring(B:WarnAt("buff", "Thorns")) .. " " .. Lit() .. " " .. Numbers(holder.slot.cooldown) .. " "
        .. tostring(S[B.driver].events.UNIT_AURA == true), "nil false none false", "off its bar: forgotten, out, cleared, not heard")
    C_UnitAuras.GetPlayerAuraBySpellID = get
    _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty, _G.C_Timer, clock =
        before[1], before[2], before[3], before[4], before[5]
    Equal(#printed, 0, "no errors")
end)()

-- Colour by time left, spell by spell ------------------------------------------------------------------
-- (A player's idea: a dot's countdown green above 10 seconds, yellow from
-- there, red under 5; Squirt, 23 Nov 2026: set in each spell's own box.)
-- The addon can't read an aura's time in a fight, so, as with Warn at, the
-- game picks the colour from number rules set out of combat: a ticked
-- entry's countdown on the Buffs and Debuffs bars (packed and fixed) in its
-- own three colours split at its own two times, written as the Timer text
-- picked. Never another entry's, the times over your cooldown icons, nor
-- your cooldown icons' own. Off by default: nothing set. Nothing of an
-- aura's is read. Entries with the same times and colours share one rule
-- set; past forty rule sets, those no icon uses are let go. Its own Warn at
-- wins. Changed in a fight: as it was until the fight ends. Unticked: the
-- game's own numbers again; off its bar: forgotten.
;(function()
    local before = { _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty }
    local NAMES = { ["59e659"] = "green", ffeb40 = "yellow", ff4033 = "red", ff4040 = "warn", b885ff = "purple", ["00ffff"] = "custom",
        ffffff = "white", ff9426 = "orange" }
    -- A cooldown's numbers: "unset" with nothing ever set, "none" once cleared, else each rule from its first second.
    local function Numbers(cooldown)
        local call = S[cooldown].last.SetCountdownFormatter
        if not call then return "unset" end
        if call[1] == nil then return "none" end
        local out = {}
        for _, rule in ipairs(call[1].rules) do
            out[#out + 1] = rule.threshold .. "=" .. rule.format:gsub("|cff(%x%x%x%x%x%x)(.-)|r", function(hex, text)
                return (NAMES[hex] or hex) .. "(" .. text .. ")"
            end)
        end
        return table.concat(out, " ")
    end
    local ns, B, fixed, second, over, own
    local MOONFIRE = { 10, 5, "green", "yellow", "red" }
    local function Set()
        B = ns.Bars
        B:SetAura("buff", "Thorns", true)
        B:SetAura("buff", "Clearcasting", true)
        B:SetAura("debuff", "Moonfire", true)
        B:SetAura("debuff", "Wrath", true)
        B:Assign("Wrath", "cd")
        B:SetOption("cd", "showAuras", true)
        B:SetOption("debuff", "showMissing", true)
        B:Changed()
        fixed, second = B:Get("debuff").holders[1].slot, B:Get("debuff").holders[2].slot
        over, own = B:Get("cd").auraAnchors[1].parts[1], B:Get("cd").icons[1].cooldown
    end
    -- The packed Buffs bar's icon for entry index (Thorns 1, Clearcasting 2).
    local function Group(index)
        for _, parts in ipairs(B:Get("buff").groupParts) do
            if parts.index == index then return parts end
        end
    end
    -- Thorns and Clearcasting (packed), Moonfire and Wrath (fixed), then the time over your Wrath icon and its own countdown.
    local function All()
        return Numbers(Group(1).cooldown) .. " | " .. Numbers(Group(2).cooldown) .. " | " .. Numbers(fixed.cooldown) .. " | "
            .. Numbers(second.cooldown) .. " || " .. Numbers(over.cooldown) .. " " .. Numbers(own)
    end

    -- An older game without number rules: ticked, every countdown as it was, no errors.
    Fresh()
    ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    Set()
    local took = B:SetTimeColours("debuff", "Moonfire", MOONFIRE)
    Equal(tostring(took) .. " " .. All() .. " | " .. #printed, "true unset | unset | unset | unset || unset unset | 0",
        "no number rules in the game: kept, every countdown as it was, no errors")

    Fresh()
    local makes = 0
    _G.C_StringUtil = { CreateNumericRuleFormatter = function()
        makes = makes + 1
        return { rules = {}, AddBreakpoint = function(self, rule) table.insert(self.rules, rule) end,
            ClearBreakpoints = function(self) self.rules = {} end }
    end }
    _G.Enum.NumericRuleFormatRounding = { Nearest = 0, Up = 1, Down = 2 }
    _G.Enum.DurationTextBindingProperty = { RemainingDuration = 0, ElapsedDuration = 2, TotalDuration = 4 }
    ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    Set()
    Equal(All() .. " | " .. tostring(ns.ProfileLists().timeColours) .. " " .. tostring(B:TimeColours("debuff", "Moonfire")),
        "unset | unset | unset | unset || unset unset | nil nil", "off by default: no countdown touched, nothing kept")

    -- Ticked for Moonfire alone: its countdown red under 5, yellow under 10, green above, as the game writes it; no other.
    local reads = AuraReads
    B:SetTimeColours("debuff", "Moonfire", MOONFIRE)
    local BANDS = "0=red(%d) 5=yellow(%d) 10=green(%d) 60=green(%dm) 3600=green(%dh)"
    Equal(All() .. " | " .. (AuraReads - reads), "unset | unset | " .. BANDS .. " | unset || unset unset | 0",
        "Moonfire's icon in its three colours; the other entries, the time over your cooldown icon and its own countdown left alone;"
        .. " nothing read")
    Equal(ns.DebugReport():match("Colour by time left: [^\n]*"), "Colour by time left: 1 spell (debuff: Moonfire 10/5s green yellow red)"
        .. " | rules made 1, refused 0", "/ccm debug: the spell with it, and one rule set made")
    -- Wrath with the same times and colours: the same rule set, none made.
    B:SetTimeColours("debuff", "Wrath", { 10, 5, "green", "yellow", "red" })
    local shared = rawequal(S[fixed.cooldown].last.SetCountdownFormatter[1], S[second.cooldown].last.SetCountdownFormatter[1])
    -- Thorns (packed) with its own: 12 and 3 seconds, white, orange and purple.
    B:SetTimeColours("buff", "Thorns", { 12, 3, "white", "orange", "purple" })
    local THORNS = "0=purple(%d) 3=orange(%d) 12=white(%d) 60=white(%dm) 3600=white(%dh)"
    -- (How many rule sets the game made for it so far, as /ccm debug says.)
    local function Made() return tonumber(ns.DebugReport():match("Colour by time left:[^\n]*rules made (%d+)")) end
    Equal(tostring(shared) .. " " .. Made() .. " | " .. All(), "true 2 | " .. THORNS .. " | unset | " .. BANDS .. " | " .. BANDS
        .. " || unset unset", "Wrath shares Moonfire's rule set (two made in all); Thorns packed in its own colours, Clearcasting left alone")

    -- Warn at on Moonfire: its own red wins on its icon; the rest keep their colours. Off again: the colours back.
    B:SetWarnAt("debuff", "Moonfire", 3)
    local warned = All()
    B:SetWarnAt("debuff", "Moonfire", 0)
    Equal(warned .. " ## " .. Numbers(fixed.cooldown), THORNS .. " | unset | 0=warn(%d) 3=%d 60=%dm 3600=%dh | " .. BANDS
        .. " || unset unset ## " .. BANDS, "Warn at 3 on Moonfire: its icon red under 3 and plain above, as Warn at's; Warn at off: in"
        .. " its colours again")

    -- Changed in a fight: the containers' icons as they were until it ends.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    B:SetTimeColours("debuff", "Moonfire", { 8, 5, "green", "yellow", "purple" })
    local fight = Numbers(fixed.cooldown)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    local NEW = "0=purple(%d) 5=yellow(%d) 8=green(%d) 60=green(%dm) 3600=green(%dh)"
    Equal(fight .. " ## " .. Numbers(fixed.cooldown) .. " | " .. Numbers(second.cooldown), BANDS .. " ## " .. NEW .. " | " .. BANDS,
        "changed in a fight: as it was until it ends, then 8 seconds and purple; Wrath's as it was")

    -- Timer text's minutes: the same colours in 59s, then 1m.
    ns.Set("countdownFormat", "minutes")
    ns.Style:ApplyDetails()
    Equal(Numbers(fixed.cooldown), "0=purple(%ds) 5=yellow(%ds) 8=green(%ds) 59=green(%dm) 3540=green(%dh)", "with Timer text's minutes")
    ns.Set("countdownFormat", "game")
    ns.Style:ApplyDetails()
    -- A colour of your own (Custom, kept as "#rrggbb").
    B:SetTimeColours("debuff", "Moonfire", { 8, 5, "#00ffff", "yellow", "purple" })
    Equal(Numbers(fixed.cooldown), "0=purple(%d) 5=yellow(%d) 8=custom(%d) 60=custom(%dm) 3600=custom(%dh)", "Custom's own colour")

    -- Only what can be kept: the second time under the first, whole seconds 1 to 60, its own colours, on its bar.
    local refused = {}
    for _, colours in ipairs({ { 5, 5, "green", "yellow", "red" }, { 5, 10, "green", "yellow", "red" }, { 61, 5, "green", "yellow", "red" },
        { 10, 0, "green", "yellow", "red" }, { 10, 4.5, "green", "yellow", "red" }, { 10, 5, "gold", "yellow", "red" },
        { 10, 5, "green", "#12345g", "red" }, { 10, 5, "green", "yellow" }, { 10, 5, "green", "yellow", "red", "white" }, "red" }) do
        refused[#refused + 1] = tostring(B:SetTimeColours("debuff", "Moonfire", colours))
    end
    refused[#refused + 1] = tostring(B:SetTimeColours("cd", "Wrath", MOONFIRE))
    refused[#refused + 1] = tostring(B:SetTimeColours("debuff", "Rejuvenation", MOONFIRE))
    Equal(table.concat(refused, " ") .. " | " .. Numbers(fixed.cooldown), "false false false false false false false false false false false false"
        .. " | 0=purple(%d) 5=yellow(%d) 8=custom(%d) 60=custom(%dm) 3600=custom(%dh)", "the same times, the second over the first,"
        .. " past 60, 0, half a second, not one of its colours, a broken Custom, four or six of them, not a table, the Cooldowns bar,"
        .. " an entry not on the bar: turned away, Moonfire's kept")

    -- Many changes (a drag through the game's colour picker): past forty rule
    -- sets, those no icon uses are let go; Wrath's, still in use, stays.
    -- (Straight on a cooldown of the addon's own, as the box's preview is.)
    local wrath = S[second.cooldown].last.SetCountdownFormatter[1]
    local probe = CreateFrame("Cooldown", nil, UIParent, "CooldownFrameTemplate")
    for high = 6, 55 do ns.Style:WarnText(probe, nil, { high, 5, "green", "yellow", "red" }) end
    B:Changed()
    local kept = rawequal(S[second.cooldown].last.SetCountdownFormatter[1], wrath)
    local before6 = Made()
    ns.Style:WarnText(probe, nil, { 54, 5, "green", "yellow", "red" })
    local last = Made() - before6
    ns.Style:WarnText(probe, nil, { 6, 5, "green", "yellow", "red" })
    Equal(tostring(kept) .. " " .. last .. " " .. (Made() - before6) .. " " .. Numbers(probe), "true 0 1 0=red(%d) 5=yellow(%d)"
        .. " 6=green(%d) 60=green(%dm) 3600=green(%dh)", "Wrath's rule set kept while in use; a recent one kept; an early one let go,"
        .. " made again when it's back")

    -- Only when missing on Thorns: no icon while it's up, so no colours (kept for when it's unticked).
    B:SetOnlyWhenMissing("buff", "Thorns", true)
    local only = tostring(B:Get("buff").times[1]) .. " " .. tostring(B:TimeColours("buff", "Thorns") ~= nil)
    B:SetOnlyWhenMissing("buff", "Thorns", false)
    Equal(only .. " | " .. Numbers(Group(1).cooldown), "nil true | " .. THORNS, "Only when missing: none on its icon, kept; unticked: back")

    -- Unticked: the game's own numbers again; off its bar: forgotten.
    B:SetTimeColours("debuff", "Moonfire", nil)
    B:SetTimeColours("debuff", "Wrath", nil)
    B:SetAura("buff", "Thorns", false)
    Equal(Numbers(fixed.cooldown) .. " | " .. Numbers(second.cooldown) .. " | " .. tostring(B:TimeColours("buff", "Thorns")) .. " "
        .. tostring(ns.ProfileLists().timeColours) .. " | " .. Numbers(over.cooldown) .. " " .. Numbers(own),
        "none | none | nil nil | none none", "unticked: plain again; Thorns off its bar: forgotten, none kept; your cooldown icon's"
        .. " never coloured (the game's own again after Timer text's minutes)")
    _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = before[1], before[2], before[3]
    Equal(#printed, 0, "no errors")
end)()

-- Dim until Warn at: an icon dark until its end is near ---------------------------------------------
-- (A player's idea: Moonfire's icon ticking down for all 12 seconds when
-- only its end matters.) Ticked entry by entry, off by default. With a Warn
-- at time and missing ones greyed, the entry's edge slot (above the game's
-- icon, its sweep and its numbers) draws, from its seconds up, the entry's
-- own icon art darkened, two pixels wider than its spot; under its seconds
-- the edge as before, so the icon lights up with its red countdown. Not
-- hidden outright (the greyed spot under it would look missing). Packed,
-- with no Warn at, Only when missing or on a weapon enchant: nothing more,
-- the tick kept. A change in a fight waits for it to end; each rule is sent
-- once. Turned down by the game: the edge alone, said in /ccm debug. Kept
-- per profile (copied, repaired over a reload), gone with its entry or bar.
;(function()
    local before = { _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty }
    local refuse, refuseEdge = false, false
    -- The game's number rules (Fresh() takes them away again), turning the cover down while refuse is set,
    -- the edge itself while refuseEdge is.
    local function Game()
        _G.C_StringUtil = { CreateNumericRuleFormatter = function()
            return { rules = {}, AddBreakpoint = function(self, rule)
                    if refuse and rule.format:find(":100:100:", 1, true) then error("format turned down", 0) end
                    if refuseEdge and rule.format:find("LowEdge", 1, true) then error("edge turned down", 0) end
                    table.insert(self.rules, rule)
                end,
                ClearBreakpoints = function(self) self.rules, self.cleared = {}, (self.cleared or 0) + 1 end }
        end }
        _G.Enum.NumericRuleFormatRounding = { Nearest = 0, Up = 1, Down = 2 }
        _G.Enum.DurationTextBindingProperty = { RemainingDuration = 0, ElapsedDuration = 2, TotalDuration = 4 }
    end
    -- A rule set as text: "edge N" the edge N across, "dim ICON N" the icon darkened N across.
    local function Rules(formatter)
        local out = {}
        for _, rule in ipairs(formatter.rules) do
            local text = rule.format:gsub("|T[^:]*LowEdge:(%d+):%d+:[^|]*|t", "edge %1")
                :gsub("|T([^:|]+):(%d+):%d+:0:0:100:100:8:92:8:92:77:77:77|t", "dim %1 %2")
            out[#out + 1] = rule.threshold .. "=" .. text
        end
        return table.concat(out, " ")
    end
    Fresh()
    Game()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    local bar = B:Get("debuff")
    local box = S[bar.container]
    local holder, w = bar.holders[1], box.slots.w1
    local mark = holder.mark
    local function Line() return tostring(ns.DebugReport():match("1%. Moonfire[^\n]*")) end
    B:SetAura("debuff", "Moonfire", true)

    -- Off by default; ticked without a Warn at time, or packed: nothing more.
    local off = tostring(B:DimsUntilWarn("debuff", "Moonfire")) .. " " .. tostring(B:DimUsable("debuff", "Moonfire"))
    Equal(table.concat({ off, tostring(B:SetDimUntilWarn("cd", "Moonfire", true)), tostring(B:SetDimUntilWarn("debuff", "Wrath", true)),
        tostring(B:SetDimUntilWarn("debuff", "Moonfire", true)), tostring(ns.DimUntilWarn("debuff").Moonfire),
        tostring(B:DimUsable("debuff", "Moonfire")), tostring(bar.dims[1]), Rules(mark.formatter), tostring(w.enabled) }, " | "),
        "false false | false | false | true | true | false | nil | 0= | false",
        "off by default; only for an entry on a Buffs or Debuffs bar; ticked with no Warn at: kept, greyed, nothing drawn")
    B:SetWarnAt("debuff", "Moonfire", 3)
    Equal(table.concat({ tostring(B:DimUsable("debuff", "Moonfire")), tostring(bar.dims[1]), Rules(mark.formatter), tostring(w.enabled),
        Line():match("dim until then [^|]*$") or "none" }, " | "),
        "false | 136096 | 0= | false | dim until then none (packed)",
        "a Warn at time on a packed bar: still greyed, no edge slot to dim with; /ccm debug says why")

    -- Missing debuffs greyed: the edge slot draws Moonfire's own icon darkened from 3 seconds up, the edge under 3.
    B:SetOption("debuff", "showMissing", true)
    Equal(table.concat({ tostring(B:DimUsable("debuff", "Moonfire")), Rules(mark.formatter), tostring(w.enabled),
        tostring(w.filters.includeSpellIDs == box.slots.b1.filters.includeSpellIDs), mark.rule }, " | "),
        "true | 0=edge 45 3=dim 136096 38 | true | true | 3:45:dim 38 136096",
        "greyed spots: usable; the edge slot on Moonfire's own spells, its icon dark and 38 across (its 36 spot and a pixel all"
        .. " round) from 3 seconds up, the red edge under 3")
    Equal(mark.formatter.rules[2].format, "|T136096:38:38:0:0:100:100:8:92:8:92:77:77:77|t",
        "the cover: Moonfire's icon, trimmed as the icons are, at under a third of its brightness")
    Equal(tostring(Line():match("rule [^,]*, low glow [^,]*, dim until then .*$")),
        "rule 3:45:dim 38 136096, low glow not on Debuffs, dim until then on", "/ccm debug: on")
    Equal(tostring(ns.DebugReport():match("| dim until Warn at: [^\n]*")), "| dim until Warn at: debuff: Moonfire",
        "/ccm debug lists what's dimmed on the Warn at line")
    -- Applied again with nothing changed: nothing sent again. A bigger bar: both grow with the spot.
    local cleared = mark.formatter.cleared
    ns.BuffBar:Apply(bar)
    local again = mark.formatter.cleared - cleared
    B:SetOption("debuff", "size", 48)
    Equal(again .. " | " .. Rules(mark.formatter), "0 | 0=edge 60 3=dim 136096 50", "nothing sent again; a bigger bar: 50 across")
    B:SetOption("debuff", "size", 36)
    -- In a fight the icons are the game's: a change waits for it to end.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    B:SetDimUntilWarn("debuff", "Moonfire", false)
    local fight = Rules(mark.formatter)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fight .. " | " .. Rules(mark.formatter) .. " | " .. tostring(bar.dims[1]) .. " | " .. tostring(Line():match("dim until then")),
        "0=edge 45 3=dim 136096 38 | 0=edge 45 3= | nil | nil",
        "unticked in a fight: still dimmed until it ends, then the edge alone, as before; /ccm debug no longer says it")
    B:SetDimUntilWarn("debuff", "Moonfire", true)
    -- Warn at Off: nothing drawn, the tick kept but greyed; back on, dimmed again.
    B:SetWarnAt("debuff", "Moonfire", 0)
    local noWarn = Rules(mark.formatter) .. " " .. tostring(w.enabled) .. " " .. tostring(B:DimUsable("debuff", "Moonfire")) .. " "
        .. tostring(B:DimsUntilWarn("debuff", "Moonfire"))
    B:SetWarnAt("debuff", "Moonfire", 5)
    Equal(noWarn .. " | " .. Rules(mark.formatter), "0= false false true | 0=edge 45 5=dim 136096 38",
        "Warn at Off: nothing drawn, the tick kept, greyed; 5 seconds: dark from 5 seconds up")
    -- Joined with Wrath (Moonfire first): one cover, Moonfire's icon, on both spells; ticked on Wrath alone, the same.
    B:SetAura("debuff", "Wrath", true)
    B:SetJoined("debuff", 2, true)
    local joined = Rules(mark.formatter) .. " " .. tostring(w.filters.includeSpellIDs[5176])
    B:SetDimUntilWarn("debuff", "Moonfire", false)
    B:SetDimUntilWarn("debuff", "Wrath", true)
    Equal(joined .. " | " .. Rules(mark.formatter) .. " " .. tostring(B:DimUsable("debuff", "Wrath")),
        "0=edge 45 5=dim 136096 38 true | 0=edge 45 5=dim 136096 38 true",
        "joined: one cover in Moonfire's icon on both spells; ticked on Wrath alone (warned by Moonfire's time), the same")
    B:SetDimUntilWarn("debuff", "Wrath", false)
    B:SetDimUntilWarn("debuff", "Moonfire", true)
    B:SetJoined("debuff", 2, false)
    B:SetAura("debuff", "Wrath", false)

    -- The game turning the edge itself down: no edge (rule nil, as without the tick), not blamed on the dimmed icon.
    refuseEdge = true
    B:SetWarnAt("debuff", "Moonfire", 4)
    local edgeOff = tostring(mark.rule) .. " " .. tostring(mark.dimRefused) .. " " .. tostring(ns.BuffBar.dimError) .. " ["
        .. Rules(mark.formatter) .. "] | " .. tostring(Line():match("edge [^,]*, rule [^,]*, low glow [^,]*, dim until then .*$"))
    refuseEdge = false
    B:SetWarnAt("debuff", "Moonfire", 5)
    Equal(edgeOff .. " | " .. Rules(mark.formatter),
        "nil nil nil [] | edge on, rule nil, low glow not on Debuffs, dim until then off | 0=edge 45 5=dim 136096 38",
        "the edge itself turned down: nothing drawn, /ccm debug puts it on the edge (rule nil), not the dimmed icon; taken: dimmed")

    -- The game turning the cover down: the edge alone (the icon as before), said in /ccm debug, not tried again until a change.
    refuse = true
    B:SetWarnAt("debuff", "Moonfire", 3)
    local turned = Rules(mark.formatter) .. " | " .. tostring(mark.dimRefused) .. " | " .. tostring(Line():match("dim until then .*$"))
    cleared = mark.formatter.cleared
    ns.BuffBar:Apply(bar)
    turned = turned .. " | " .. (mark.formatter.cleared - cleared)
    refuse = false
    B:SetWarnAt("debuff", "Moonfire", 5)
    Equal(turned .. " | " .. Rules(mark.formatter) .. " " .. tostring(mark.dimRefused) .. " | " .. tostring(Line():match("dim until then .*$")),
        "0=edge 45 3= | true | dim until then refused: format turned down | 0 | 0=edge 45 5=dim 136096 38 nil | dim until then on",
        "turned down: the edge alone, /ccm debug says why, not tried again; at the next change taken: dimmed")
    Equal(tostring(ns.BuffBar.dimError), "format turned down", "the first refusal kept for /ccm debug")

    -- The Buffs bar: Thorns the same; not with Only when missing, nor Only show missing; not on a weapon enchant.
    local buff = B:Get("buff")
    local bw, bmark = S[buff.container].slots.w1, buff.holders[1].mark
    local thorns = ns.Spells:Find("Thorns").icon
    B:SetAura("buff", "Thorns", true)
    B:SetOption("buff", "showMissing", true)
    B:SetWarnAt("buff", "Thorns", 600)
    B:SetDimUntilWarn("buff", "Thorns", true)
    local lit = Rules(bmark.formatter) .. " " .. tostring(bw.enabled)
    B:SetOnlyWhenMissing("buff", "Thorns", true)
    local only = tostring(B:DimUsable("buff", "Thorns")) .. " " .. tostring(buff.dims[1]) .. " " .. tostring(bw.enabled)
    B:SetOnlyWhenMissing("buff", "Thorns", false)
    B:SetOption("buff", "onlyMissing", true)
    only = only .. " " .. tostring(B:DimUsable("buff", "Thorns")) .. " " .. tostring(buff.dims[1])
    B:SetOption("buff", "onlyMissing", false)
    Equal(lit .. " | " .. only .. " | " .. Rules(bmark.formatter), "0=edge 45 600=dim " .. thorns .. " 38 true | false nil false false nil"
        .. " | 0=edge 45 600=dim " .. thorns .. " 38", "Thorns on the Buffs bar dark from 10 minutes up; Only when missing or Only"
        .. " show missing: greyed, nothing drawn; back as they go")
    B:SetAura("buff", "hand:main", true)
    B:SetWarnAt("buff", "hand:main", 600)
    local hand = tostring(B:SetDimUntilWarn("buff", "hand:main", true)) .. " " .. tostring(B:DimUsable("buff", "hand:main")) .. " "
        .. tostring(buff.dims[2]) .. " " .. tostring(S[buff.container].slots.w2.enabled)
    B:SetAura("buff", "hand:main", false)
    Equal(hand .. " " .. tostring(ns.DimUntilWarn("buff")["hand:main"]), "true false nil false nil",
        "a hand's weapon enchant (the addon's own spot): kept but greyed, nothing drawn; off the bar, forgotten")

    -- Kept in a copy of the profile, on its own there; over a reload, with the repair; gone with its entry.
    local own = ns.ProfileName()
    ns.CopyProfile("Raid")
    local copied = tostring(B:DimsUntilWarn("debuff", "Moonfire")) .. " " .. Rules(B:Get("debuff").holders[1].mark.formatter)
    B:SetDimUntilWarn("debuff", "Moonfire", false)
    local db = ForeverEnhancedCooldownManagerDB
    Equal(copied .. " | " .. tostring(db.profiles[own].dimUntilWarn.debuff.Moonfire) .. " " .. tostring(db.profiles.Raid.dimUntilWarn.debuff.Moonfire),
        "true 0=edge 45 5=dim 136096 38 | true nil", "a copy keeps the tick, each profile its own after")
    ns.UseProfile(own)
    local store = db.profiles[own].dimUntilWarn
    store.debuff.Wrath, store.buff.Thorns, store.cd = true, "yes", { Moonfire = true }
    Fresh()
    Game()
    ns = Load(db)
    B = ns.Bars
    bar = B:Get("debuff")
    store = db.profiles[own].dimUntilWarn
    Equal(table.concat({ tostring(B:DimsUntilWarn("debuff", "Moonfire")), Rules(bar.holders[1].mark.formatter), tostring(store.debuff.Wrath),
        tostring(store.buff.Thorns), tostring(store.cd) }, " "), "true 0=edge 45 5=dim 136096 38 nil nil nil",
        "after a reload: still ticked and drawn; a name off the bar, anything but true and a cooldown bar's dropped")
    B:SetAura("debuff", "Moonfire", false)
    B:SetAura("debuff", "Moonfire", true)
    Equal(tostring(B:DimsUntilWarn("debuff", "Moonfire")) .. " " .. tostring(B:WarnAt("debuff", "Moonfire")),
        "false nil", "taken off and put back: no longer ticked (nor warned)")
    -- Debuffs 2: its own ticks; gone with the bar.
    B:AddBar("debuff")
    B:SetAura("debuff2", "Moonfire", true)
    B:SetOption("debuff2", "showMissing", true)
    B:SetWarnAt("debuff2", "Moonfire", 3)
    local set = tostring(B:SetDimUntilWarn("debuff2", "Moonfire", true)) .. " " .. Rules(B:Get("debuff2").holders[1].mark.formatter) .. " "
        .. tostring(B:DimsUntilWarn("debuff", "Moonfire"))
    B:RemoveBar("debuff2")
    Equal(set .. " " .. tostring(ns.ProfileLists().dimUntilWarn.debuff2), "true 0=edge 45 3=dim 136096 38 false nil",
        "Debuffs 2: ticked and drawn on its own; removed: its ticks gone")
    Equal(S[bar.container].late .. " " .. S[bar.container].addonCalls .. " " .. #printed, "0 0 0", "nothing made or run mid-update; no errors")
    _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = before[1], before[2], before[3]
end)()

-- Glow while active: a buff's icon glows while it's up ---------------------------------------------
-- Ticked buff by buff in its own panel on a Buffs page (Buffs 2 too), off by
-- default. Every Buffs bar icon (each fixed slot's and each packed group's,
-- not the edge slots' nor your debuffs on you; the Debuffs bar's too)
-- gets a hidden frame inside the game's icon as it's made, with no scripts:
-- the Look page's gold edge, and a proc loop on the addon's own see-through
-- texture handed to the game once, which the game plays as the icon shows.
-- Where the game won't take it, the edge alone. Out of a fight the addon
-- shows the frame for the ticked entries (a joined icon for any of its
-- buffs); the game then shows it with its icon, only while the buff is up,
-- in a fight too, without running the addon's code. Never with Only show
-- missing or Only when missing (no icon while it's up), nor on a weapon
-- enchant's own spot. Kept per profile: over a reload and in a copy; gone
-- with its entry and with a removed extra bar.

;(function()
    Fresh()
    -- A game with number rules, so the bars have their edge slots too.
    local before = { _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty }
    _G.C_StringUtil = { CreateNumericRuleFormatter = function()
        return { AddBreakpoint = function() end, ClearBreakpoints = function() end }
    end }
    _G.Enum.NumericRuleFormatRounding = { Nearest = 0, Up = 1, Down = 2 }
    _G.Enum.DurationTextBindingProperty = { RemainingDuration = 0, ElapsedDuration = 2, TotalDuration = 4 }
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    for _, name in ipairs({ "Thorns", "Clearcasting", "Nature's Grace" }) do B:SetAura("buff", name, true) end
    B:SetAura("debuff", "Moonfire", true)
    B:SetOption("buff", "selfDebuffs", true)
    local bar = B:Get("buff")
    local box = S[bar.container]
    local function Across(frame) return ("%.1f"):format(S[frame].width) end
    -- The entries whose glow frames are shown, by the icons they're in:
    -- b (a fixed slot's) and g (a packed group's).
    local function Glowing()
        local out, seen = {}, {}
        for i = 1, ns.BUFF_SLOTS do
            local active = bar.holders[i].slot and bar.holders[i].slot.active
            if active and S[active.frame].shown then out[#out + 1] = "b" .. i end
        end
        for _, parts in ipairs(bar.groupParts) do
            if parts.active and S[parts.active.frame].shown and not seen[parts.index] then
                seen[parts.index] = true
                out[#out + 1] = "g" .. tostring(parts.index)
            end
        end
        table.sort(out)
        return table.concat(out, " ")
    end
    -- The glow inside an icon (a slot's or group's button), and whether it's
    -- drawn: it, its icon and the container all shown.
    local function In(button)
        for _, parts in ipairs(bar.groupParts) do
            if parts.active and S[parts.active.frame].parent == button then return parts.active end
        end
        for i = 1, ns.BUFF_SLOTS do
            local active = bar.holders[i].slot and bar.holders[i].slot.active
            if active and S[active.frame].parent == button then return active end
        end
    end
    local function Drawn(button)
        local frame = In(button).frame
        while frame and frame ~= bar.container do
            if not S[frame].shown then return false end
            frame = S[frame].parent
        end
        return true
    end
    -- How many animations an icon was handed, and its first.
    local function Handed(button) return #S[button].shownAnimations end
    local function Loop(button) return S[button].shownAnimations[1] end

    -- Made with every icon, hidden, with no scripts; the loop handed to the
    -- game once per icon. None in the edge slots, your debuffs on you, or
    -- on the Debuffs bar.
    local counts, bad = { b = 0, w = 0, g = 0, self = 0 }, {}
    for key, slot in pairs(box.slots) do
        local kind = key:sub(1, 1)
        counts[kind] = counts[kind] + Handed(slot.button)
    end
    for key, group in pairs(box.groups) do
        for _, button in ipairs(group.frames) do
            local kind = key == "self" and "self" or "g"
            counts[kind] = counts[kind] + Handed(button)
        end
    end
    local debuffs = 0
    for _, slot in pairs(S[B:Get("debuff").container].slots) do debuffs = debuffs + Handed(slot.button) end
    for _, group in pairs(S[B:Get("debuff").container].groups) do
        for _, button in ipairs(group.frames) do debuffs = debuffs + Handed(button) end
    end
    local active = bar.holders[1].slot.active
    local group = Loop(box.slots.b1.button)
    local art = S[group].parent
    local anims = { group:GetAnimations() }
    for _, frame in ipairs({ active.frame, active.loop, group }) do
        if next(S[frame].scripts) then bad[#bad + 1] = "a script" end
    end
    Equal(table.concat({ counts.b, counts.w, tostring(box.slots.w1 ~= nil), counts.g, counts.self, debuffs, tostring(S[active.frame].shown),
        tostring(S[active.loop].shown), tostring(S[active.loop].parent == active.frame), tostring(S[active.frame].parent == box.slots.b1.button),
        #bad }, " "), "16 0 true 30 0 26 false true true true 0",
        "made with each fixed slot's and packed group's icon, hidden, no scripts, the loop handed over once each; none on edge slots"
        .. " or your debuffs on you; the Debuffs bar's icons too")
    Equal(table.concat({ tostring(Last(art, "SetAtlas")), tostring(S[art].alpha), tostring(Last(group, "SetLooping")), #anims,
        S[anims[1]].kind, tostring(Last(anims[1], "SetFromAlpha")) .. "-" .. tostring(Last(anims[1], "SetToAlpha")), S[anims[2]].kind,
        tostring(Last(anims[2], "SetFlipBookRows")) .. "x" .. tostring(Last(anims[2], "SetFlipBookColumns")) .. "/"
        .. tostring(Last(anims[2], "SetFlipBookFrames")), tostring(Last(anims[2], "SetDuration")), tostring(S[art].handed) }, " "),
        "UI-HUD-ActionBar-Proc-Loop-Flipbook 0 REPEAT 2 Alpha 1-1 FlipBook 6x5/30 1 true",
        "the loop: the game's proc loop art on the addon's own texture, see-through until the game plays it, round and round")

    -- Off by default: none shown. Not on a Cooldowns bar, nor for a spell
    -- not on the bar.
    Equal(Glowing() .. "|" .. tostring(B:GlowsActive("buff", "Clearcasting")) .. " " .. tostring(B:GlowsActive("debuff", "Moonfire"))
        .. " " .. tostring(B:SetGlowActive("buff", "Wrath", true)) .. " " .. tostring(B:SetGlowActive("cd", "Moonfire", true)) .. " "
        .. tostring(B:SetGlowActive("debuff", "Wrath", true)), "|false false false false false",
        "off at first; not on a Cooldowns bar, nor a spell off its bar")

    -- On the Debuffs bar too (a player's idea: a proc-like debuff such as
    -- Shadow Vulnerability glowing while it's on the target): its icon glows,
    -- kept in the profile, off again unticked.
    local dbar = B:Get("debuff")
    local function DebuffGlowing()
        local out = {}
        for i = 1, ns.BUFF_SLOTS do
            local active = dbar.holders[i].slot and dbar.holders[i].slot.active
            if active and S[active.frame].shown then out[#out + 1] = "b" .. i end
        end
        for _, parts in ipairs(dbar.groupParts) do
            if parts.active and S[parts.active.frame].shown then out[#out + 1] = "g" .. tostring(parts.index) end
        end
        table.sort(out)
        return out[1] or ""
    end
    local dset = tostring(B:SetGlowActive("debuff", "Moonfire", true)) .. " " .. tostring(B:ActiveUsable("debuff", "Moonfire")) .. " "
        .. tostring(ns.GlowActive("debuff").Moonfire) .. " " .. DebuffGlowing()
    B:SetGlowActive("debuff", "Moonfire", false)
    Equal(dset .. " | " .. DebuffGlowing() .. " " .. tostring(ns.GlowActive("debuff").Moonfire) .. " " .. Glowing(), "true true true b1 |  nil ",
        "Debuffs bar: Moonfire ticked glows, kept; unticked: gone; the Buffs bar's untouched")

    -- Clearcasting ticked, packed: its icons' glow shown, only its.
    Equal(tostring(B:SetGlowActive("buff", "Clearcasting", true)) .. " " .. tostring(ns.GlowActive("buff").Clearcasting) .. " "
        .. tostring(B:GlowsActive("buff", "Clearcasting")) .. " " .. tostring(B:ActiveUsable("buff", "Clearcasting")) .. " | " .. Glowing(),
        "true true true true | b2 g2", "Clearcasting ticked: kept in the profile, its icons' glow shown, no other's")
    -- The game shows its icon while it's up: the glow with it, the loop
    -- played as it comes into sight; Thorns' icon has none. It goes as the
    -- buff does. Nothing made, and none of the addon's code run, meanwhile.
    local clear, thorns = box.groups.g2, box.groups.g1
    box.Update({ { id = 16870 }, { id = 467 } })
    local up = clear.active[1]
    local shown = S[up].shown
    local played = S[Loop(up)].plays .. " " .. tostring(S[Loop(up)].playing)
    local fine = tostring(Drawn(up)) .. " " .. tostring(Drawn(thorns.active[1]))
    box.Update({ { id = 467 } })
    Equal(table.concat({ tostring(shown), fine, played, tostring(S[up].shown), tostring(Drawn(up)),
        tostring(S[Loop(up)].playing), box.addonCalls, box.late }, " "), "true true false 1 true false false false 0 0",
        "up: drawn with its icon, the loop playing; Thorns' not; gone with the buff, the loop stopped; none of the addon's code run")
    box.Update({ { id = 16870 } })
    Equal(S[Loop(up)].plays .. " " .. tostring(Drawn(up)) .. " " .. box.addonCalls, "2 true 0", "back: played again, drawn")

    -- Joined: lit for any of its buffs ticked.
    B:SetJoined("buff", 2, true)
    local joined = Glowing()
    B:SetJoined("buff", 2, false)
    Equal(joined .. " | " .. Glowing(), "b1 g1 | b2 g2", "Clearcasting joined to Thorns: their one icon glows; apart again: its own")

    -- With missing ones greyed: its fixed slot's icon, sized round its spot.
    B:SetOption("buff", "showMissing", true)
    local slot = box.slots.b2.button
    box.Update({ { id = 16870 } })
    local holder = bar.holders[2]
    local fixed = Glowing() .. " " .. tostring(Drawn(slot)) .. " " .. Across(holder.slot.active.loop)
    local size = ns.BarData("buff").size
    B:SetOption("buff", "size", 45)
    box.Update({ { id = 16870 } })
    Equal(fixed .. " | " .. Across(holder.slot.active.loop) .. " " .. box.addonCalls, "b2 g2 true 50.4 | 63.0 0",
        "missing ones greyed: its slot's icon glows while it's up, the loop sized round its spot (36, then 45)")
    B:SetOption("buff", "showMissing", false)
    local packed = Across(In(up).loop)
    B:SetOption("buff", "size", size)
    Equal(packed, "50.4", "packed at 45: drawn at 36 and scaled, so the loop round 36")

    -- The Look page's Ready glow: the loop with Proc glow, the edge alone with Gold edge.
    ns.Set("readyGlow", "edge")
    B:ApplyGlow()
    local edge = tostring(S[In(up).frame].shown) .. " " .. tostring(S[In(up).loop].shown)
    ns.Set("readyGlow", "proc")
    B:ApplyGlow()
    Equal(edge .. " | " .. tostring(S[In(up).frame].shown) .. " " .. tostring(S[In(up).loop].shown), "true false | true true",
        "Gold edge: the edge alone; Proc glow: the loop too")

    -- In a fight: a tick, untick or style change waits for it to end; the
    -- game shows and hides the icons as ever, none of the addon's code run.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    local calls = containerCallsInCombat
    local ticked = tostring(B:SetGlowActive("buff", "Thorns", true))
    ns.Set("readyGlow", "edge")
    B:ApplyGlow()
    local fight = Glowing() .. " " .. tostring(S[In(up).loop].shown)
    box.Update({ { id = 467 } })
    box.Update({ { id = 16870 }, { id = 467 } })
    local inFight = tostring(Drawn(up)) .. " " .. tostring(Drawn(thorns.active[1])) .. " " .. box.addonCalls .. " " .. (containerCallsInCombat - calls)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(ticked .. " " .. fight .. " | " .. inFight .. " | " .. Glowing() .. " " .. tostring(S[In(up).loop].shown), "true b2 g2 true | true false 0 0"
        .. " | b1 b2 g1 g2 false", "in a fight: Thorns ticked and the style changed wait; Clearcasting's still shows with its icon, no code"
        .. " run; as it ends, Thorns glows too, edge only")
    ns.Set("readyGlow", "proc")
    B:ApplyGlow()
    B:SetGlowActive("buff", "Thorns", false)
    Equal(Glowing() .. " " .. tostring(B:GlowsActive("buff", "Thorns")) .. " " .. tostring(ns.GlowActive("buff").Thorns),
        "b2 g2 false nil", "unticked: Thorns' glow hidden, none kept")

    -- Only show missing, or Only when missing (on it or a buff joined to
    -- it): no icon while it's up, so greyed and never lit, the tick kept.
    B:SetOption("buff", "onlyMissing", true)
    local only = tostring(B:ActiveUsable("buff", "Clearcasting")) .. " " .. Glowing() .. " " .. tostring(B:GlowsActive("buff", "Clearcasting"))
    B:SetOption("buff", "onlyMissing", false)
    B:SetOnlyWhenMissing("buff", "Clearcasting", true)
    local when = tostring(B:ActiveUsable("buff", "Clearcasting")) .. " " .. Glowing()
    B:SetOnlyWhenMissing("buff", "Clearcasting", false)
    B:SetOnlyWhenMissing("buff", "Thorns", true)
    B:SetJoined("buff", 2, true)
    local beside = tostring(B:ActiveUsable("buff", "Clearcasting")) .. " " .. Glowing()
    B:SetJoined("buff", 2, false)
    B:SetOnlyWhenMissing("buff", "Thorns", false)
    Equal(only .. " | " .. when .. " | " .. beside .. " | " .. Glowing(), "false  true | false  | false  | b2 g2",
        "Only show missing, Only when missing, or joined to one: greyed and never lit, still ticked; back as they go")
    -- A weapon enchant's spot is the addon's own: greyed, never lit.
    B:SetAura("buff", "hand:main", true)
    local hand = tostring(B:SetGlowActive("buff", "hand:main", true)) .. " " .. tostring(B:ActiveUsable("buff", "hand:main")) .. " " .. Glowing()
    -- Joined with another character's buff (a paladin's Seal of Light, no
    -- icon here): still the enchant's own spot here, so still greyed.
    local spells = ns.BarData("buff").spells
    spells[#spells + 1] = "Seal of Light"
    ns.Joins("buff")["Seal of Light"] = true
    B:Changed()
    Equal(tostring(ns.Spells:ForMe("Seal of Light", "buff")) .. " " .. tostring(B:ActiveUsable("buff", "hand:main")) .. " "
        .. tostring(B:ActiveUsable("buff", "Seal of Light")) .. " " .. Glowing(), "false false false b2 g2",
        "a hand joined with another character's buff: greyed as its icon is judged, never lit")
    B:SetAura("buff", "Seal of Light", false)
    B:SetAura("buff", "hand:main", false)
    Equal(hand .. " " .. tostring(ns.GlowActive("buff")["hand:main"]), "true false b2 g2 nil",
        "a hand's weapon enchant: kept but greyed, never lit; off the bar, forgotten")

    -- /ccm debug says it.
    Equal(tostring(ns.DebugReport():match("2%. Clearcasting[^\n]*")), "2. Clearcasting | spells 16870 | glow while active: edge and loop",
        "/ccm debug: its glow, and that the game took the loop")

    -- Kept in a copy of the profile, on its own there; over a reload, with
    -- the repair; gone with its entry.
    local own = ns.ProfileName()
    ns.CopyProfile("Raid")
    local copied = tostring(B:GlowsActive("buff", "Clearcasting")) .. " " .. Glowing()
    B:SetGlowActive("buff", "Clearcasting", false)
    local db = ForeverEnhancedCooldownManagerDB
    Equal(copied .. " " .. tostring(db.profiles[own].glowActive.buff.Clearcasting) .. " " .. tostring(db.profiles.Raid.glowActive.buff.Clearcasting),
        "true b2 g2 true nil", "a copy keeps the tick, each profile its own after")
    ns.UseProfile(own)
    local store = db.profiles[own].glowActive
    store.buff.Wrath, store.buff.Thorns, store.debuff, store.cd = true, "yes", { Moonfire = true }, { Clearcasting = true }
    Fresh()
    ns = Load(db)
    B = ns.Bars
    bar = B:Get("buff")
    box = S[bar.container]
    store = db.profiles[own].glowActive
    Equal(table.concat({ tostring(B:GlowsActive("buff", "Clearcasting")), Glowing(), tostring(store.buff.Wrath), tostring(store.buff.Thorns),
        tostring(store.debuff and store.debuff.Moonfire), tostring(store.cd), Handed(box.slots.b2.button) }, " "), "true b2 g2 nil nil true nil 1",
        "after a reload: still ticked and shown, made with the new icons; a name off the bar, anything but true and a Cooldowns bar's dropped;"
        .. " the Debuffs bar's kept")
    store.debuff = nil
    B:SetAura("buff", "Clearcasting", false)
    B:SetAura("buff", "Clearcasting", true)
    Equal(tostring(B:GlowsActive("buff", "Clearcasting")) .. " " .. Glowing(), "false ", "taken off and put back: no longer ticked")

    -- Buffs 2: its own ticks and icons; gone with the bar.
    B:AddBar("buff")
    B:SetAura("buff2", "Walk on Air", true)
    local second = B:Get("buff2")
    local made = tostring(second.holders[1].slot.active ~= nil)
    local set = tostring(B:SetGlowActive("buff2", "Walk on Air", true))
    local lit = tostring(S[second.holders[1].slot.active.frame].shown) .. " " .. tostring(B:GlowsActive("buff", "Walk on Air"))
    B:RemoveBar("buff2")
    Equal(made .. " " .. set .. " " .. lit .. " " .. tostring(ns.ProfileLists().glowActive.buff2), "true true true false nil",
        "Buffs 2: made, ticked and shown on its own; removed: its ticks gone")
    Equal(box.late .. " " .. box.addonCalls .. " " .. #printed, "0 0 0", "nothing made or run mid-update; no errors")
    _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = before[1], before[2], before[3]
end)()

-- Glow while active's Glow size: how big its glow is -----------------------------------------------
-- One for the profile, for every buff that glows (a slider in each buff's
-- own panel, under the tick): 50% to 150%, 100% by default, which draws
-- exactly the glow it always had and keeps nothing. It grows or shrinks the
-- loop's spread past the icon and the edge's width (never under 1), on
-- every glow at once out of a fight; one changed in a fight waits for it
-- to end, with no container calls. Kept in the profile, in a copy too, put
-- back by a profile switch, and repaired over a reload.

;(function()
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    for _, name in ipairs({ "Thorns", "Clearcasting" }) do B:SetAura("buff", name, true) end
    B:SetGlowActive("buff", "Clearcasting", true)
    local bar, box
    -- Entry i's packed icon's glow, and its fixed slot's.
    local function Group(i)
        for _, parts in ipairs(bar.groupParts) do
            if parts.index == i and parts.active then return parts.active end
        end
    end
    local function Slot(i) return bar.holders[i].slot.active end
    -- A glow's loop across, then its edge's four sides.
    local function Size(active)
        local s = active.strips
        return ("%.1f %s/%s/%s/%s"):format(S[active.loop].width, tostring(S[s[1]].height), tostring(S[s[2]].height),
            tostring(S[s[3]].width), tostring(S[s[4]].width))
    end
    local function Again()
        bar = B:Get("buff")
        box = S[bar.container]
    end
    Again()
    local glow = Group(2)

    -- By default: 100%, none kept; the loop exactly 1.4 times the icon and
    -- the edge 2 wide, as before; drawn again at 100%, nothing is set.
    local usual = table.concat({ ns.GlowActiveSize(), tostring(ns.ProfileLists().glowActiveSize), tostring(S[glow.loop].width == 36 * 1.4),
        Size(glow), tostring(S[glow.frame].shown) }, " ")
    S[glow.strips[1]].last.SetHeight, S[glow.strips[3]].last.SetWidth, S[glow.loop].last.SetSize = nil, nil, nil
    B:ApplyGlow()
    Equal(usual .. " | " .. tostring(Last(glow.strips[1], "SetHeight")) .. " " .. tostring(Last(glow.strips[3], "SetWidth")) .. " "
        .. tostring(Last(glow.loop, "SetSize")), "100 nil true 50.4 2/2/2/2 true | nil nil nil",
        "100% by default, none kept: the loop round the icon and the edge as they always were, nothing set again")

    -- Each size: the loop's spread past the icon and the edge's width with
    -- it, never under 1; the lit glow at once, kept in the profile.
    local sizes = {}
    for _, percent in ipairs({ 50, 70, 80, 120, 130, 150 }) do
        B:SetGlowActiveSize(percent)
        sizes[#sizes + 1] = percent .. ": " .. Size(glow) .. " " .. tostring(ns.ProfileLists().glowActiveSize)
    end
    Equal(table.concat(sizes, " | "), "50: 43.2 1/1/1/1 50 | 70: 46.1 1/1/1/1 70 | 80: 47.5 2/2/2/2 80 | 120: 53.3 2/2/2/2 120"
        .. " | 130: 54.7 3/3/3/3 130 | 150: 57.6 3/3/3/3 150", "50% to 150%: the spread past the icon and the edge's width, at once, kept")
    -- Thorns, ticked now, glows at that size too; and a slot's glow round its
    -- own spot (missing buffs greyed, at 45).
    B:SetGlowActive("buff", "Thorns", true)
    local thorns = Size(Group(1))
    B:SetOption("buff", "showMissing", true)
    B:SetOption("buff", "size", 45)
    Again()
    Equal(thorns .. " | " .. Size(Slot(2)) .. " " .. tostring(S[Slot(2).frame].shown), "57.6 3/3/3/3 | 72.0 3/3/3/3 true",
        "another buff ticked glows at 150% too; a fixed slot's round its spot (45)")
    B:SetOption("buff", "showMissing", false)
    B:SetOption("buff", "size", 36)
    B:SetGlowActive("buff", "Thorns", false)
    Again()
    glow = Group(2)
    -- Gold edge (Ready glow): no loop, the edge still sized.
    ns.Set("readyGlow", "edge")
    B:SetGlowActiveSize(50)
    local edge = tostring(S[glow.loop].shown) .. " " .. Size(glow)
    ns.Set("readyGlow", "proc")
    B:ApplyGlow()
    Equal(edge .. " | " .. tostring(S[glow.loop].shown), "false 43.2 1/1/1/1 | true", "Gold edge: the edge alone, 1 wide at 50%")
    -- A small packed icon (20, its container scaled down): the edge kept 1
    -- wide on screen at 50%, and at 100% the usual 2.
    B:SetOption("buff", "size", 20)
    Again()
    glow = Group(2)
    local small = ("%.3f %.3f"):format(box.scale, S[glow.strips[1]].height * box.scale)
    B:SetGlowActiveSize(100)
    small = small .. " | " .. Size(glow)
    B:SetGlowActiveSize(50)
    B:SetOption("buff", "size", 36)
    Again()
    glow = Group(2)
    Equal(small .. " | " .. Size(glow), "0.556 1.000 | 50.4 2/2/2/2 | 43.2 1/1/1/1",
        "a small packed icon at 50%: the edge 1 wide on screen; at 100% the usual 2; back at 36, 1 again")
    -- Back at 100%: exactly as before, none kept.
    B:SetGlowActiveSize(100)
    Equal(tostring(S[glow.loop].width == 36 * 1.4) .. " " .. Size(glow) .. " " .. tostring(ns.ProfileLists().glowActiveSize),
        "true 50.4 2/2/2/2 nil", "100% again: the usual size exactly, none kept")
    -- Anything else can't be kept: the usual size.
    local odd = {}
    for _, value in ipairs({ 40, 160, 75.5, "big" }) do
        B:SetGlowActiveSize(value)
        odd[#odd + 1] = ns.GlowActiveSize() .. " " .. tostring(ns.ProfileLists().glowActiveSize)
    end
    Equal(table.concat(odd, ", ") .. " | " .. Size(glow), "100 nil, 100 nil, 100 nil, 100 nil | 50.4 2/2/2/2",
        "out of range, not whole or not a number: the usual size, none kept")

    -- In a fight: kept, but the glows wait for it to end, with no container
    -- calls; the game shows and hides the icons as ever.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    local calls = containerCallsInCombat
    S[glow.loop].last.SetSize = nil
    B:SetGlowActiveSize(150)
    box.Update({ { id = 16870 } })
    box.Update({})
    local fight = table.concat({ ns.GlowActiveSize(), Size(glow), tostring(Last(glow.loop, "SetSize")), tostring(bar.pending),
        containerCallsInCombat - calls, box.addonCalls }, " ")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fight .. " | " .. Size(glow), "150 50.4 2/2/2/2 nil true 0 0 | 57.6 3/3/3/3",
        "in a fight: kept, the glow left as it was, no container calls; as it ends, at 150%")

    -- /ccm debug says the size, when it isn't the usual one.
    Equal(tostring(ns.DebugReport():match("2%. Clearcasting[^\n]*")), "2. Clearcasting | spells 16870 | glow while active: edge and loop, size 150%",
        "/ccm debug: the glow's size")

    -- A copy of the profile keeps it, each its own after; switching back
    -- puts the profile's own size on the glows.
    local own = ns.ProfileName()
    ns.CopyProfile("Raid")
    Again()
    local copied = ns.GlowActiveSize() .. " " .. Size(Group(2))
    B:SetGlowActiveSize(70)
    local raid = Size(Group(2))
    ns.UseProfile(own)
    Again()
    local db = ForeverEnhancedCooldownManagerDB
    Equal(copied .. " | " .. raid .. " | " .. ns.GlowActiveSize() .. " " .. Size(Group(2)) .. " | " .. tostring(db.profiles[own].glowActiveSize)
        .. " " .. tostring(db.profiles.Raid.glowActiveSize), "150 57.6 3/3/3/3 | 46.1 1/1/1/1 | 150 57.6 3/3/3/3 | 150 70",
        "a copy keeps it, each profile its own after; switched back, the glow at its own size")

    -- Over a reload: kept, the glows made at it; anything that can't be
    -- kept, in any profile, dropped (the usual size).
    db.profiles.Raid.glowActiveSize = 400
    db.profiles.Low, db.profiles.Odd, db.profiles.Word, db.profiles.Usual = { glowActiveSize = 49 }, { glowActiveSize = 75.5 },
        { glowActiveSize = "big" }, { glowActiveSize = 100 }
    Fresh()
    ns = Load(db)
    B = ns.Bars
    Again()
    local kept = {}
    for _, name in ipairs({ "Raid", "Low", "Odd", "Word", "Usual" }) do kept[#kept + 1] = tostring(db.profiles[name].glowActiveSize) end
    Equal(ns.GlowActiveSize() .. " " .. Size(Group(2)) .. " " .. tostring(S[Group(2).frame].shown) .. " | " .. table.concat(kept, " "),
        "150 57.6 3/3/3/3 true | nil nil nil nil nil", "after a reload: 150% kept and drawn; 400, 49, 75.5, a word and 100 dropped")
    db.profiles[own].glowActiveSize = 160
    Fresh()
    ns = Load(db)
    B = ns.Bars
    Again()
    Equal(ns.GlowActiveSize() .. " " .. tostring(db.profiles[own].glowActiveSize) .. " " .. tostring(S[Group(2).loop].width == 36 * 1.4)
        .. " " .. Size(Group(2)), "100 nil true 50.4 2/2/2/2", "repaired over a reload: the usual size exactly")
    Equal(box.late .. " " .. box.addonCalls .. " " .. #printed, "0 0 0", "nothing made or run mid-update; no errors")
end)()

-- Glow while active where the game won't take the loop: the edge alone ------------------------------
;(function()
    for _, mode in ipairs({ "none", "refuse" }) do
        Fresh()
        ShownAnimations = mode
        local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
        local B = ns.Bars
        B:SetAura("buff", "Thorns", true)
        B:SetGlowActive("buff", "Thorns", true)
        local bar = B:Get("buff")
        local box = S[bar.container]
        local active = bar.holders[1].slot.active
        local group
        for _, parts in ipairs(bar.groupParts) do
            if parts.index == 1 then group = parts.active end
        end
        box.Update({ { id = 467 } })
        Equal(table.concat({ tostring(active.loop), tostring(group.loop), #S[box.slots.b1.button].shownAnimations,
            tostring(S[group.frame].shown), tostring(S[box.groups.g1.active[1]].shown), box.addonCalls,
            tostring(ns.DebugReport():match("1%. Thorns[^\n]*"):match("glow while active: .*$")), #printed }, " "),
            "nil nil 0 true true 0 glow while active: edge only, the game took no loop 0",
            "a game " .. (mode == "none" and "without shown animations" or "turning the loop down") .. ": the edge alone, shown with its icon")
    end
end)()

-- Play a sound: a buff or debuff plays a sound as it lands -------------------------------------------
-- (A player's idea, 17 Nov 2026.) Ticked entry by entry in its own panel on a
-- Buffs or Debuffs page, off by default. The game plays it: each ticked
-- entry's spell IDs registered with the game's aura sounds on the unit its
-- bar watches (you, or your target), as its sound's file, at most once a
-- second, at the pulse's volume (Sound Effects, or Master). Only after
-- logging in and never in a fight: a change then waits for it to end. A
-- change lets go of all of them first, then registers what's wanted; nothing
-- changed, no calls. None with Use my bars off, for a bar taken out of the
-- layout, a weapon enchant, or a game without them. Kept per profile, over a
-- reload (the IDs the game gave let go of as the addon loads) and in a copy;
-- gone with its entry and a removed extra bar. One spell a bar and a proc
-- both want: once, with the bar's sound.

;(function()
    -- Every file the bars need, with the pulse (the sounds' files, and the procs).
    local FILES = { "Core.lua", "Style.lua", "Skin.lua", "Resource.lua", "CastBar.lua", "Ranks.lua", "Forms.lua", "Spells.lua",
        "Keybinds.lua", "Buffs.lua", "IconAuras.lua", "Bars.lua", "BarExtras.lua", "Pulse.lua", "Layout.lua", "Theme.lua", "BarPage.lua", "LayoutPage.lua",
        "CastBarPage.lua", "ProfileMenu.lua", "Window.lua", "Tour.lua", "MinimapButton.lua", "Notes.lua", "Debug.lua" }
    local CHIME, BELL, GOLD, TRILL, JACKPOT = 7466072, 7466126, 7467072, 7466945, 7466955
    -- The IDs the mock game gave, mirrored from its calls, and those still registered.
    local given, live = 0, {}
    local function Start(saved, beforeLogin)
        Fresh()
        given, live = 0, {}
        _G.PlaySound = function() end
        local ns = {}
        _G.ForeverEnhancedCooldownManagerDB = saved
        for _, file in ipairs(FILES) do assert(loadfile(file))("ForeverEnhancedCooldownManager", ns) end
        Fire("ADDON_LOADED", "ForeverEnhancedCooldownManager")
        if not beforeLogin then
            Fire("PLAYER_LOGIN")
            Fire("PLAYER_ENTERING_WORLD")
        end
        return ns
    end
    -- The calls since the last ask, then forgotten: how many of ours were let
    -- go, any other let go, "KEPT" if an add came while one of ours was still
    -- registered, then each add in order.
    local function Calls()
        local removed, stray, adds, kept, last = 0, {}, {}, false, nil
        for _, call in ipairs(AuraSoundCalls) do
            local id = tonumber(call:match("^remove (%d+)"))
            if id then
                if live[id] then live[id], removed = nil, removed + 1 else stray[#stray + 1] = call end
            else
                if last ~= "add" and next(live) then kept = true end
                given = given + 1
                live[given] = true
                adds[#adds + 1] = call
            end
            last = id and "remove" or "add"
        end
        for i = #AuraSoundCalls, 1, -1 do AuraSoundCalls[i] = nil end
        local parts = {}
        if removed > 0 then parts[#parts + 1] = "removed " .. removed end
        if #stray > 0 then parts[#parts + 1] = table.concat(stray, ", ") end
        if kept then parts[#parts + 1] = "KEPT" end
        if #adds > 0 then parts[#parts + 1] = table.concat(adds, ", ") end
        return table.concat(parts, " | ")
    end
    -- The adds expected for entries ({ unit, name, file, ids } each: its
    -- entry's IDs unless given; the first for a spell two want), in the
    -- registry's order ("unit:id" as text), with the channel; after
    -- "removed n" when n of ours go first.
    local function Adds(ns, entries, channel, removed)
        local keys, lines = {}, {}
        for _, entry in ipairs(entries) do
            for _, id in ipairs(entry[4] or ns.Spells:Find(entry[2]).ids) do
                local at = entry[1] .. ":" .. id
                if not lines[at] then
                    keys[#keys + 1] = at
                    lines[at] = ("add %s %d %d %s 1"):format(entry[1], id, entry[3], channel or "SFX")
                end
            end
        end
        table.sort(keys)
        local out = {}
        for i, at in ipairs(keys) do out[i] = lines[at] end
        return (removed and removed > 0 and ("removed " .. removed .. " | ") or "") .. table.concat(out, ", ")
    end
    local function Live()
        local n = 0
        for _ in pairs(live) do n = n + 1 end
        return n
    end
    -- The IDs saved for the next load, and those registered now, as text.
    local function SavedIDs()
        return table.concat(ForeverEnhancedCooldownManagerDB.auraSoundIDs or {}, ",")
    end
    local function LiveIDs()
        local ids = {}
        for id in pairs(live) do ids[#ids + 1] = id end
        table.sort(ids)
        return table.concat(ids, ",")
    end

    -- Off by default: none kept, nothing registered after logging in with
    -- entries on both bars.
    local ns = Start({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetAura("buff", "Clearcasting", true)
    B:SetAura("debuff", "Moonfire", true)
    Equal(Calls() .. "|" .. tostring(ns.ProfileLists().auraSound) .. " " .. tostring(B:AuraSound("buff", "Thorns")) .. " "
        .. tostring(ForeverEnhancedCooldownManagerDB.auraSoundIDs) .. " " .. tostring(ns.Get("pulseProcSound")),
        "|nil nil nil false", "off by default: none kept, nothing registered, Sound on procs off")

    -- Thorns ticked: one chime per spell ID its icon watches (every rank),
    -- on you, at Sound Effects, at most once a second; the IDs saved.
    local set = tostring(B:SetAuraSound("buff", "Thorns", "chime"))
    Equal(set .. " " .. tostring(B:AuraSound("buff", "Thorns")) .. " " .. tostring(ns.ProfileLists().auraSound.buff.Thorns) .. " | " .. Calls(),
        "true chime chime | " .. Adds(ns, { { "player", "Thorns", CHIME } }), "Thorns ticked: kept, each of its IDs registered on you")
    Equal(SavedIDs() .. " " .. Live(), LiveIDs() .. " 6", "the IDs the game gave saved, in order")

    -- Moonfire on the Debuffs bar: on your target. All of ours go first.
    B:SetAuraSound("debuff", "Moonfire", "chime")
    Equal(Calls(), Adds(ns, { { "player", "Thorns", CHIME }, { "target", "Moonfire", CHIME } }, nil, 6),
        "Moonfire ticked: on your target; every one of ours let go first, then all registered again")
    -- Debuffs 2: its own tick, on your target too. A spell on both
    -- Debuffs bars plays the first bar's sound, once.
    B:AddBar("debuff")
    B:SetAura("debuff2", "Moonfire", true)
    local added = Calls()
    B:SetAuraSound("debuff2", "Moonfire", "bell")
    local both = Calls()
    local before = Live()
    B:SetAuraSound("debuff", "Moonfire", nil)
    Equal(added .. "|" .. both .. "|" .. Calls(), "||" .. Adds(ns, { { "player", "Thorns", CHIME }, { "target", "Moonfire", BELL } },
        nil, before), "Debuffs 2: added and ticked on Moonfire too, nothing new (the first bar's chime wins); unticked there, its bell")
    B:SetAuraSound("debuff2", "Moonfire", nil)
    B:RemoveBar("debuff2")
    B:SetAuraSound("debuff", "Moonfire", "chime")
    Calls()

    -- Another sound: every one of ours let go before the first add.
    before = Live()
    B:SetAuraSound("buff", "Thorns", "bell")
    Equal(Calls(), Adds(ns, { { "player", "Thorns", BELL }, { "target", "Moonfire", CHIME } }, nil, before),
        "Thorns' sound now Bell: all let go, then registered with its new file")

    -- Nothing changed, nothing asked: the bars laid out again, a setup
    -- change, a loading screen, the pulse applied.
    B:Rebuild()
    B:Changed()
    Fire("PLAYER_ENTERING_WORLD")
    for _, fn in ipairs(timers) do fn() end
    ns.Pulse:Apply()
    Equal(Calls(), "", "nothing changed: no calls")

    -- Play at Master volume (the Cooldown pulse page): registered again, at Master.
    ns.Set("pulseMaster", true)
    ns.Pulse:Apply()
    before = Live()
    local master = Calls()
    ns.Set("pulseMaster", false)
    ns.Pulse:Apply()
    Equal(master .. " || " .. Calls(), Adds(ns, { { "player", "Thorns", BELL }, { "target", "Moonfire", CHIME } }, "Master", before)
        .. " || " .. Adds(ns, { { "player", "Thorns", BELL }, { "target", "Moonfire", CHIME } }, nil, before),
        "Play at Master volume: all again at Master; off, at Sound Effects")

    -- In a fight: a tick or a rebuild waits for it to end; nothing asked meanwhile.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    set = tostring(B:SetAuraSound("buff", "Thorns", "chime"))
    B:Rebuild()
    B:SetAuraSound("debuff", "Moonfire", "gold")
    local fight = Calls() .. "|" .. tostring(B:AuraSound("buff", "Thorns")) .. " "
        .. tostring(ns.DebugReport():match("Aura sounds:[^\n]-waiting (%a+)"))
    lockdown = false
    before = Live()
    Fire("PLAYER_REGEN_ENABLED")
    local after = Calls()
    Equal(set .. " " .. fight .. " | " .. after, "true |chime true | " .. Adds(ns, { { "player", "Thorns", CHIME },
        { "target", "Moonfire", GOLD } }, nil, before), "in a fight: kept, nothing asked, the debug line says it waits; as it ends,"
        .. " registered once")
    Equal(tostring(after:find("fight", 1, true)) .. " " .. tostring(ns.DebugReport():match("Aura sounds:[^\n]-waiting (%a+)")), "nil false",
        "no call made in the fight; nothing waits now")

    -- Use my bars off: all let go. On: back. A bar taken out of the layout:
    -- its sounds go; put back, back.
    before = Live()
    ns.SetBars(false)
    B:Rebuild()
    local off = Calls()
    ns.SetBars(true)
    B:Rebuild()
    local on = Calls()
    Equal(off .. " || " .. on, "removed " .. before .. " || " .. Adds(ns, { { "player", "Thorns", CHIME }, { "target", "Moonfire", GOLD } }),
        "Use my bars off: all let go; on: all back")
    before = Live()
    ns.Layout:TakeOut("buff")
    local out = Calls()
    local mid = Live()
    ns.Layout:PutBack("buff")
    Equal(out .. " || " .. Calls(), Adds(ns, { { "target", "Moonfire", GOLD } }, nil, before) .. " || "
        .. Adds(ns, { { "player", "Thorns", CHIME }, { "target", "Moonfire", GOLD } }, nil, mid),
        "Buffs taken out of the layout: its sounds go; put back: back")

    -- Joined: only the ticked entry's own IDs, not the icon's other buff's.
    B:SetJoined("buff", 2, true)
    local joined = Calls()
    before = Live()
    B:SetAuraSound("buff", "Clearcasting", "trill")
    Equal(joined .. " || " .. Calls(), " || " .. Adds(ns, { { "player", "Thorns", CHIME }, { "player", "Clearcasting", TRILL },
        { "target", "Moonfire", GOLD } }, nil, before), "joined: nothing new; Clearcasting ticked: its own IDs alone, its own sound")
    before = Live()
    B:SetAuraSound("buff", "Thorns", nil)
    Equal(Calls(), Adds(ns, { { "player", "Clearcasting", TRILL }, { "target", "Moonfire", GOLD } }, nil, before),
        "Thorns unticked in the joined icon: Clearcasting's alone")
    B:SetJoined("buff", 2, false)
    Calls()

    -- A bar's sound and a proc's on the same spell: once, the bar's.
    ns.Set("pulse", true)
    ns.Set("pulseProcs", true)
    ns.Set("pulseProcSound", true)
    ns.Set("pulseSound", "jackpot")
    ns.SetPulsePick("proc:16870", true)
    ns.SetPulsePick("proc:16886", true)
    before = Live()
    local bars = #ns.Spells:Find("Clearcasting").ids + #ns.Spells:Find("Moonfire").ids
    ns.Pulse:Apply()
    Equal(Calls() .. " | " .. tostring(ns.DebugReport():match("wanted: [^|]*")), Adds(ns, { { "player", "Clearcasting", TRILL },
        { "player", "Nature's Grace", JACKPOT, { 16886 } }, { "player", "Clearcasting", JACKPOT, { 16870 } }, { "target", "Moonfire", GOLD } },
        nil, before) .. " | wanted: bars " .. bars .. ", procs 2 ",
        "procs with Sound on procs: Nature's Grace's jackpot; Clearcasting once, with the bar's trill")
    ns.Set("pulseProcSound", false)
    before = Live()
    ns.Pulse:Apply()
    Equal(Calls(), Adds(ns, { { "player", "Clearcasting", TRILL }, { "target", "Moonfire", GOLD } }, nil, before),
        "Sound on procs off: the procs' gone")
    ns.Set("pulse", false)
    ns.Pulse:Apply()
    Calls()

    -- Swap with my form: an entry on a form's list not showing is
    -- registered too (a change of form comes in a fight), and its tick is
    -- kept across forms.
    local swap = Start({ useBars = true, notesSeen = "dev", helpSeen = true, chars = { [character.guid] = "Mine" },
        profiles = { Mine = { cd = {}, util = {}, buff = {}, debuff = { "Wrath" }, swapForm = { debuff = true },
            forms = { [5] = { debuff = { "Moonfire" } } }, auraSound = { debuff = { Moonfire = "bell", Gone = "bell", Wrath = "none" } } } } })
    local SB = swap.Bars
    -- You change form (its ID, nil for none), and the next frame comes.
    local function Shift(form)
        Form = form
        Fire("UPDATE_SHAPESHIFT_FORM")
        local run = SB.driver and S[SB.driver].scripts.OnUpdate
        if run then run(SB.driver, 0) end
    end
    local unshown = table.concat(swap.BarData("debuff").spells, ",") .. " " .. Calls()
    Shift(5)
    local inForm = table.concat(swap.BarData("debuff").spells, ",") .. " " .. tostring(SB:AuraSound("debuff", "Moonfire")) .. " " .. Calls()
    SB:SetAuraSound("debuff", "Moonfire", "chime")
    local changed = Calls()
    Shift(nil)
    Equal(unshown .. " || " .. inForm .. " || " .. changed .. " || " .. tostring(SB:AuraSound("debuff", "Moonfire")) .. " " .. Calls() .. " "
        .. tostring(swap.ProfileLists().auraSound.debuff.Gone) .. " " .. tostring(swap.ProfileLists().auraSound.debuff.Wrath),
        "Wrath " .. Adds(swap, { { "target", "Moonfire", BELL } }) .. " || Moonfire bell  || "
        .. Adds(swap, { { "target", "Moonfire", CHIME } }, nil, #swap.Spells:Find("Moonfire").ids) .. " || chime  nil nil",
        "Swap with my form: Moonfire on Bear Form's list registered while Normal shows; ticked there, kept back in Normal;"
        .. " the form changes ask nothing; a name off the lists and None dropped")

    -- Taken off its list: forgotten, so put back it starts unticked. An
    -- extra bar removed: its sounds with it.
    ns = Start({ useBars = true, notesSeen = "dev", helpSeen = true })
    B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetAuraSound("buff", "Thorns", "chime")
    Calls()
    before = Live()
    B:SetAura("buff", "Thorns", false)
    local gone = Calls() .. " " .. tostring(ns.ProfileLists().auraSound)
    B:SetAura("buff", "Thorns", true)
    Equal(gone .. " | " .. tostring(B:AuraSound("buff", "Thorns")) .. " " .. Calls(), "removed " .. before .. " nil | nil ",
        "taken off: let go and forgotten; put back: unticked, nothing registered")
    B:AddBar("buff")
    B:SetAura("buff2", "Walk on Air", true)
    B:SetAuraSound("buff2", "Walk on Air", "gold")
    local second = Calls()
    before = Live()
    B:RemoveBar("buff2")
    Equal(second .. " || " .. Calls() .. " " .. tostring(ns.ProfileLists().auraSound), Adds(ns, { { "player", "Walk on Air", GOLD } })
        .. " || removed " .. before .. " nil", "Buffs 2: its own sound on you; removed: let go, none kept")

    -- Never a weapon enchant: a hand, a named poison. Nor a Cooldowns bar.
    B:SetAura("buff", "hand:main", true)
    local spells = ns.BarData("buff").spells
    spells[#spells + 1] = "Instant Poison"
    B:Changed()
    Equal(table.concat({ tostring(B:SoundUsable("buff", "hand:main")), tostring(B:SetAuraSound("buff", "hand:main", "chime")),
        tostring(B:SoundUsable("buff", "Instant Poison")), tostring(B:SetAuraSound("buff", "Instant Poison", "chime")),
        tostring(B:SetAuraSound("cd", "Moonfire", "chime")), tostring(B:SetAuraSound("buff", "Thorns", "none")),
        tostring(B:SetAuraSound("buff", "Thorns", "kazoo")), tostring(ns.ProfileLists().auraSound), Calls() }, " "),
        "false false false false false false false nil ", "a hand, a poison, a Cooldowns bar, None or no such sound: refused, nothing kept or asked")
    B:SetAura("buff", "Instant Poison", false)
    B:SetAura("buff", "hand:main", false)

    -- Over a reload: kept; the IDs saved last time let go as the addon loads,
    -- before any is registered, and none registered until you're logged in.
    B:SetAuraSound("buff", "Thorns", "chime")
    Calls()
    local db = ForeverEnhancedCooldownManagerDB
    -- Logging out or reloading: every one of ours let go, so none outlives
    -- the session if the addon isn't loaded next time; the saved IDs stay.
    before = Live()
    local kept = SavedIDs()
    Fire("PLAYER_LOGOUT")
    Equal(Calls() .. " | " .. tostring(kept ~= "" and SavedIDs() == kept) .. " | " .. tostring(db.devSoundLog),
        "removed " .. before .. " | true | nil",
        "logging out or reloading: every one of ours let go, the saved IDs kept for the next load, no log kept")
    db.auraSoundIDs = { 41, 42 }
    db.devSoundLog = { "last session's line" }
    ns = Start(db, true)
    B = ns.Bars
    local loading = table.concat(AuraSoundCalls, ", ") .. " " .. tostring(db.auraSoundIDs) .. " " .. tostring(db.devSoundLog)
    for i = #AuraSoundCalls, 1, -1 do AuraSoundCalls[i] = nil end
    Fire("PLAYER_LOGIN")
    Fire("PLAYER_ENTERING_WORLD")
    Equal(loading .. " | " .. Calls() .. " | " .. SavedIDs() .. " | " .. tostring(db.devSoundLog) .. " " .. tostring(ns.DevSoundLog),
        "remove 41, remove 42 nil nil | " .. Adds(ns, { { "player", "Thorns", CHIME } }) .. " | " .. LiveIDs() .. " | nil nil",
        "a reload: the saved IDs let go as it loads, a development build's log gone; registered again once logged in, the new IDs saved, nothing logged")
    local own = ns.ProfileName()
    ns.CopyProfile("Raid")
    Equal(tostring(ns.ProfileName()) .. " " .. tostring(B:AuraSound("buff", "Thorns")) .. " " .. Calls(), "Raid chime ",
        "a copy of the profile keeps it; the same sounds, nothing asked")
    ns.UseProfile(own)
    Calls()

    -- Turned down by the game: nothing kept, counted in /ccm debug with its
    -- first error, and not asked again until something changes.
    ns = Start({ useBars = true, notesSeen = "dev", helpSeen = true })
    B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    AuraSoundRefuse = "blocked"
    B:SetAuraSound("buff", "Thorns", "chime")
    local report = tostring(ns.DebugReport():match("Aura sounds:[^\n]*"))
    -- The first try: each of Thorns' IDs asked once, and refused.
    local tried = 0
    for _, call in ipairs(AuraSoundCalls) do
        if call:match("^refused player %d+$") then tried = tried + 1 end
    end
    tried = tried .. "/" .. #AuraSoundCalls
    for i = #AuraSoundCalls, 1, -1 do AuraSoundCalls[i] = nil end
    B:Rebuild()
    B:Changed()
    Fire("PLAYER_ENTERING_WORLD")
    for _, fn in ipairs(timers) do fn() end
    local again = #AuraSoundCalls .. " " .. tostring(ForeverEnhancedCooldownManagerDB.auraSoundIDs)
    AuraSoundRefuse = nil
    B:Rebuild()
    local still = #AuraSoundCalls
    B:SetAuraSound("debuff", "Moonfire", "bell")
    Equal(report:gsub("first error [^)]*blocked", "first error blocked") .. " | " .. tried .. " " .. again .. " " .. still .. " | " .. Calls(),
        "Aura sounds: 0 on, 6 refused (first error blocked) | wanted: bars 6, procs 0 | game can true | waiting false | channel SFX"
        .. " | ticked: buff Thorns chime | 6/6 0 nil 0 | " .. Adds(ns, { { "player", "Thorns", CHIME }, { "target", "Moonfire", BELL } }),
        "refused: each ID tried once, none on, counted with its first error; not asked again by a rebuild or a loading screen until a"
        .. " change; then all registered")
    Equal(tostring(ns.DebugReport():match("Aura sounds:[^\n]*")), "Aura sounds: " .. Live() .. " on, 0 refused | wanted: bars " .. Live()
        .. ", procs 0 | game can true | waiting false | channel SFX | ticked: buff Thorns chime; debuff Moonfire bell",
        "/ccm debug: the count on, each owner's, and the entries ticked")

    -- A game without them: no tick, no calls, no errors.
    ns = Start({ useBars = true, notesSeen = "dev", helpSeen = true })
    _G.C_UnitAuras.AddAuraSound = nil
    B = ns.Bars
    B:SetAura("buff", "Thorns", true)
    Equal(table.concat({ tostring(B:SoundUsable("buff", "Thorns")), tostring(B:SetAuraSound("buff", "Thorns", "chime")),
        tostring(B:AuraSound("buff", "Thorns")), Calls(), tostring(ns.DebugReport():match("Aura sounds:[^\n]-game can (%a+)")) }, " "),
        "false false nil  false",
        "a game without aura sounds: refused, nothing asked")
    Equal(#printed, 0, "no errors")
end)()

-- Mine only ------------------------------------------------------------------------------------------
-- (Oleg's ask, Squirt's yes, 27 Nov 2026: another player's same buff played
-- his sound.) The game's aura sound has no caster, so a buff ticked Mine only
-- isn't given to the game at all (nor a proc's sound for the same spell) and
-- the addon plays it itself: out of a fight, once a buff of yours newly lands
-- (isFromPlayerOrPlayerPet), at most once a second, never twice for one
-- landing, never for another player's, never in a fight and never late for
-- one that landed in it. A buff on you as it's ticked doesn't play. Off by
-- default; only on a Buffs bar, for an entry that can play a sound.
;(function()
    local FILES = { "Core.lua", "Style.lua", "Skin.lua", "Resource.lua", "CastBar.lua", "Ranks.lua", "Forms.lua", "Spells.lua",
        "Keybinds.lua", "Buffs.lua", "IconAuras.lua", "Bars.lua", "BarExtras.lua", "Pulse.lua", "Layout.lua", "Theme.lua", "BarPage.lua", "LayoutPage.lua",
        "CastBarPage.lua", "ProfileMenu.lua", "Window.lua", "Tour.lua", "MinimapButton.lua", "Notes.lua", "Debug.lua" }
    -- Each sound the addon played itself (its kit), and your buffs by spell
    -- ID: { yours, its aura instance }, as the game would answer out of a
    -- fight (nothing in one).
    local rung, on = {}, {}
    local function Start(saved)
        Fresh()
        rung, on = {}, {}
        _G.PlaySound = function(kit, channel) rung[#rung + 1] = tostring(kit) .. " " .. tostring(channel) end
        local ns = {}
        _G.ForeverEnhancedCooldownManagerDB = saved
        for _, file in ipairs(FILES) do assert(loadfile(file))("ForeverEnhancedCooldownManager", ns) end
        Fire("ADDON_LOADED", "ForeverEnhancedCooldownManager")
        Fire("PLAYER_LOGIN")
        Fire("PLAYER_ENTERING_WORLD")
        _G.C_UnitAuras.GetPlayerAuraBySpellID = function(id)
            if lockdown then return nil end
            local aura = on[id]
            if not aura then return nil end
            return { spellId = id, isFromPlayerOrPlayerPet = aura[1], auraInstanceID = aura[2] }
        end
        return ns
    end
    local function Rung()
        local out = table.concat(rung, ", ")
        rung = {}
        return out
    end
    local function Adds()
        local out = {}
        for _, call in ipairs(AuraSoundCalls) do
            if call:find("^add") then out[#out + 1] = call:match("^add (%a+ %d+)") end
        end
        for i = #AuraSoundCalls, 1, -1 do AuraSoundCalls[i] = nil end
        table.sort(out)
        return table.concat(out, ",")
    end
    -- A buff of Thorns' lands on you (yours or not), or goes.
    local function Lands(id, yours, instance)
        on[id] = { yours, instance }
        Fire("UNIT_AURA", "player")
    end
    local function Goes(id)
        on[id] = nil
        Fire("UNIT_AURA", "player")
    end

    local ns = Start({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    local CHIME, BELL = ns.Pulse.SOUNDS.chime .. " SFX", ns.Pulse.SOUNDS.bell .. " SFX"
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    local thorns = ns.Spells:Find("Thorns").ids
    local top = thorns[#thorns]
    -- Off by default; greyed (refused) until Play a sound is ticked; never
    -- on a Debuffs bar or a hand.
    local before = table.concat({ tostring(B:MineOnly("buff", "Thorns")), tostring(ns.ProfileLists().mineOnly and next(ns.ProfileLists().mineOnly)),
        tostring(B:SetAuraSound("debuff", "Moonfire", "chime")), tostring(B:SetMineOnly("debuff", "Moonfire", true)),
        tostring(B:MineOnly("debuff", "Moonfire")) }, " ")
    B:SetAura("buff", "hand:main", true)
    before = before .. " " .. tostring(B:SetMineOnly("buff", "hand:main", true)) .. " " .. tostring(B:MineOnly("buff", "hand:main"))
    B:SetAura("buff", "hand:main", false)
    Equal(before, "false nil true false false false false", "off by default; not on a Debuffs bar or a hand's enchant")

    -- Play a sound ticked: the game's, for every rank. Mine only ticked: all
    -- of Thorns' let go of and none given to the game again, Moonfire's
    -- (on your target) kept; a buff already on you doesn't play.
    B:SetAuraSound("buff", "Thorns", "chime")
    local given = Adds()
    on[top] = { true, 7 }
    local ok = tostring(B:SetMineOnly("buff", "Thorns", true))
    local now = Adds()
    Equal(table.concat({ ok, tostring(B:MineOnly("buff", "Thorns")), tostring(given:find("player " .. top, 1, true) ~= nil),
        tostring(now:find("player", 1, true)), tostring(now:find("target", 1, true) ~= nil), Rung() }, " | "),
        "true | true | true | nil | true | ",
        "ticked: Thorns no longer given to the game (Moonfire's kept); the Thorns already on you plays nothing")

    -- Yours lands: plays once, at the sound's own channel. The same aura read
    -- again (a second event, a rebuild) doesn't play twice. Another player's
    -- doesn't play. Yours again a second later plays; within the second, not.
    Goes(top)
    Lands(top, true, 11)
    local first = Rung()
    Fire("UNIT_AURA", "player")
    B:Rebuild()
    local again = Rung()
    clock = clock + 2
    Goes(top)
    Lands(top, false, 12)
    local theirs = Rung()
    clock = clock + 2
    Lands(top, true, 13)
    local yours = Rung()
    clock = clock + .5
    Goes(top)
    Lands(top, true, 14)
    local soon = Rung()
    clock = clock + 1
    Goes(top)
    Lands(top, true, 15)
    Equal(table.concat({ first, again, theirs, yours, soon, Rung() }, " | "), CHIME .. " |  |  | " .. CHIME .. " |  | " .. CHIME,
        "yours lands: once; read again: not twice; another player's: silent; yours over theirs: plays; within a second: not")

    -- In a fight: silent, and what landed in it isn't played late as it ends.
    clock = clock + 5
    Goes(top)
    Rung()
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    Lands(top, true, 20)
    local fight = Rung()
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Fire("UNIT_AURA", "player")
    local after = Rung()
    Goes(top)
    clock = clock + 5
    Lands(top, true, 21)
    Equal(fight .. " | " .. after .. " | " .. Rung(), " |  | " .. CHIME,
        "in a fight: silent; as it ends, the one that landed in it isn't played late; the next one is")

    -- Its sound changed: the new one. Unticked: the game is told again, and
    -- the addon plays nothing.
    B:SetAuraSound("buff", "Thorns", "bell")
    Goes(top)
    clock = clock + 5
    Lands(top, true, 22)
    local bell = Rung() .. " " .. tostring(Adds():find("player", 1, true))
    B:SetMineOnly("buff", "Thorns", false)
    local back = Adds()
    Goes(top)
    clock = clock + 5
    Lands(top, true, 23)
    Equal(bell .. " | " .. tostring(back:find("player " .. top, 1, true) ~= nil) .. " | " .. Rung(), BELL .. " nil | true | ",
        "its sound changed: the new one, still not the game's; unticked: given to the game again, the addon silent")

    -- A proc's sound for the same spell isn't given to the game either.
    B:SetAura("buff", "Clearcasting", true)
    B:SetAuraSound("buff", "Clearcasting", "chime")
    B:SetMineOnly("buff", "Clearcasting", true)
    ns.Set("pulse", true)
    ns.Set("pulseProcs", true)
    ns.Set("pulseProcSound", true)
    ns.SetPulsePick("proc:16870", true)
    Adds()
    ns.Pulse:Apply()
    B:Rebuild()
    ns.Pulse:Apply()
    local procs = Adds() .. " " .. tostring(ns.DebugReport():match("ticked: [^\n]*"))
    Equal(tostring(procs:find("player 16870", 1, true)) .. " " .. tostring(procs:match("buff Clearcasting chime mine only") ~= nil),
        "nil true", "a proc's sound for a Mine only spell isn't given to the game; /ccm debug says it's mine only")
    ns.Set("pulse", false)
    ns.Pulse:Apply()

    -- Taken off the bar: forgotten. A copy of the profile keeps it.
    B:SetMineOnly("buff", "Thorns", true)
    ns.CopyProfile("Raid")
    local copied = tostring(B:MineOnly("buff", "Thorns"))
    B:SetAura("buff", "Thorns", false)
    B:SetAura("buff", "Thorns", true)
    Equal(copied .. " " .. tostring(B:MineOnly("buff", "Thorns")) .. " " .. tostring(ns.ProfileLists().mineOnly.buff.Thorns),
        "true false nil", "a copy keeps it; taken off and put back: unticked")
    Equal(#printed, 0, "no errors")
end)()

-- Sound when the buff ends ----------------------------------------------------------------------------
-- (A player's idea, for a Paladin's seal; Squirt's yes, 6 Dec 2026.) An
-- entry on a Buffs or Debuffs bar can also play a sound as its aura goes:
-- registered with the game's Removed trigger for every spell ID its icon
-- watches, on the unit its bar watches. Off by default; separate from Play
-- a sound (either alone, or both: one registration of each per ID), so
-- unticking one keeps the other. Only where Play a sound can be, and where
-- the game has the Removed trigger. With Mine only it isn't given to the
-- game: the addon plays it as your own buff goes, out of a fight only,
-- never for another player's, never late. Taken off the bar: forgotten.
;(function()
    local FILES = { "Core.lua", "Style.lua", "Skin.lua", "Resource.lua", "CastBar.lua", "Ranks.lua", "Forms.lua", "Spells.lua",
        "Keybinds.lua", "Buffs.lua", "IconAuras.lua", "Bars.lua", "BarExtras.lua", "Pulse.lua", "Layout.lua", "Theme.lua", "BarPage.lua", "LayoutPage.lua",
        "CastBarPage.lua", "ProfileMenu.lua", "Window.lua", "Tour.lua", "MinimapButton.lua", "Notes.lua", "Debug.lua" }
    local rung, on = {}, {}
    local function Start()
        Fresh()
        rung, on = {}, {}
        _G.PlaySound = function(kit, channel) rung[#rung + 1] = tostring(kit) .. " " .. tostring(channel) end
        local ns = {}
        _G.ForeverEnhancedCooldownManagerDB = { useBars = true, notesSeen = "dev", helpSeen = true }
        for _, file in ipairs(FILES) do assert(loadfile(file))("ForeverEnhancedCooldownManager", ns) end
        Fire("ADDON_LOADED", "ForeverEnhancedCooldownManager")
        Fire("PLAYER_LOGIN")
        Fire("PLAYER_ENTERING_WORLD")
        _G.C_UnitAuras.GetPlayerAuraBySpellID = function(id)
            if lockdown then return nil end
            local aura = on[id]
            if not aura then return nil end
            return { spellId = id, isFromPlayerOrPlayerPet = aura[1], auraInstanceID = aura[2] }
        end
        return ns
    end
    local function Rung()
        local out = table.concat(rung, ", ")
        rung = {}
        return out
    end
    -- The registrations asked for since the last ask, by trigger ("add" or
    -- "ends"), as "unit id file" each, sorted; then forgotten.
    local function Asked()
        local out = { add = {}, ends = {} }
        for _, call in ipairs(AuraSoundCalls) do
            local how, rest = call:match("^(%a+) (%a+ %d+ %d+)")
            if out[how] then table.insert(out[how], rest) end
        end
        for i = #AuraSoundCalls, 1, -1 do AuraSoundCalls[i] = nil end
        table.sort(out.add)
        table.sort(out.ends)
        return out
    end
    -- The lines expected for a spell's every ID on a unit with a file.
    local function Each(ns, unit, name, file)
        local out = {}
        for _, id in ipairs(ns.Spells:Find(name).ids) do out[#out + 1] = unit .. " " .. id .. " " .. file end
        table.sort(out)
        return table.concat(out, ",")
    end
    local function Goes(id)
        on[id] = nil
        Fire("UNIT_AURA", "player")
    end
    local function Lands(id, yours, instance)
        on[id] = { yours, instance }
        Fire("UNIT_AURA", "player")
    end

    local ns = Start()
    local B = ns.Bars
    local FILE = ns.Pulse.SOUND_FILES
    local BELL = ns.Pulse.SOUNDS.bell .. " SFX"
    B:SetAura("buff", "Thorns", true)
    B:SetAura("debuff", "Moonfire", true)
    B:SetAura("buff", "hand:main", true)
    Asked()
    -- Off by default; usable where Play a sound is, never on a hand.
    Equal(table.concat({ tostring(B:EndSound("buff", "Thorns")), tostring(ns.ProfileLists().endSound), tostring(B:EndSoundUsable("buff", "Thorns")),
        tostring(B:EndSoundUsable("debuff", "Moonfire")), tostring(B:EndSoundUsable("buff", "hand:main")),
        tostring(B:SetEndSound("buff", "hand:main", "chime")), tostring(B:SetEndSound("cd", "Moonfire", "chime")),
        tostring(B:SetEndSound("buff", "Thorns", "none")), tostring(ns.ProfileLists().endSound), #Asked().ends }, " "),
        "nil nil true true false false false false nil 0", "off by default, none kept, nothing asked; not for a hand, a Cooldowns bar or None")

    -- Ticked alone: the Removed trigger for every rank of Thorns, on you;
    -- nothing on the Added trigger for it (Play a sound is off).
    local set = tostring(B:SetEndSound("buff", "Thorns", "bell"))
    local alone = Asked()
    Equal(table.concat({ set, tostring(B:EndSound("buff", "Thorns")), tostring(B:AuraSound("buff", "Thorns")),
        table.concat(alone.ends, ","), tostring(#alone.add) }, " | "), "true | bell | nil | " .. Each(ns, "player", "Thorns", FILE.bell)
        .. " | 0", "ticked alone: kept, every rank on the Removed trigger, none on Added")
    -- Both: one of each per ID, neither standing in for the other.
    B:SetAuraSound("buff", "Thorns", "chime")
    local both = Asked()
    -- Play a sound unticked: only the end sound's again; the end sound
    -- unticked with Play a sound back: only Play a sound's.
    B:SetAuraSound("buff", "Thorns", nil)
    local endOnly = Asked()
    B:SetAuraSound("buff", "Thorns", "chime")
    Asked()
    B:SetEndSound("buff", "Thorns", nil)
    local landOnly = Asked()
    Equal(table.concat({ table.concat(both.add, ","), table.concat(both.ends, ","), tostring(#endOnly.add), table.concat(endOnly.ends, ","),
        table.concat(landOnly.add, ","), tostring(#landOnly.ends), tostring(B:AuraSound("buff", "Thorns")), tostring(ns.ProfileLists().endSound) },
        " | "), table.concat({ Each(ns, "player", "Thorns", FILE.chime), Each(ns, "player", "Thorns", FILE.bell), "0",
        Each(ns, "player", "Thorns", FILE.bell), Each(ns, "player", "Thorns", FILE.chime), "0", "chime", "nil" }, " | "),
        "both: one of each per ID; Play a sound unticked keeps the end sound; the end sound unticked keeps Play a sound")
    B:SetAuraSound("buff", "Thorns", nil)
    Asked()

    -- A debuff's: on your target. /ccm debug says so.
    B:SetEndSound("debuff", "Moonfire", "gold")
    local debuff = Asked()
    Equal(table.concat(debuff.ends, ",") .. " | " .. tostring(ns.DebugReport():match("ticked: [^\n]*")),
        Each(ns, "target", "Moonfire", FILE.gold) .. " | ticked: debuff Moonfire ends gold",
        "a debuff's: on your target, on the Removed trigger; /ccm debug lists it")
    B:SetEndSound("debuff", "Moonfire", nil)

    -- Mine only covers it: not given to the game; yours going plays it once,
    -- out of a fight; another player's going, silent; in a fight silent and
    -- never late. Play a sound off meanwhile, so nothing as it lands.
    local thorns = ns.Spells:Find("Thorns").ids
    local top = thorns[#thorns]
    B:SetEndSound("buff", "Thorns", "bell")
    Asked()
    on[top] = { true, 5 }
    local mineOk = tostring(B:SetMineOnly("buff", "Thorns", true))
    local mine = Asked()
    local quiet = Rung()
    Goes(top)
    local gone = Rung()
    Lands(top, true, 6)
    local landed = Rung()
    clock = clock + 2
    Goes(top)
    Lands(top, false, 7)
    local theirs = Rung()
    Goes(top)
    local theirsGone = Rung()
    clock = clock + 2
    Lands(top, true, 8)
    Rung()
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    Goes(top)
    local fight = Rung()
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Fire("UNIT_AURA", "player")
    local after = Rung()
    Equal(table.concat({ mineOk, tostring(table.concat(mine.ends, ","):find("player", 1, true)), quiet, gone, landed, theirs, theirsGone,
        fight, after, tostring(ns.DebugReport():match("buff Thorns ends bell mine only") ~= nil) }, " | "),
        "true | nil |  | " .. BELL .. " |  | " .. BELL .. " |  |  |  | true",
        "Mine only: not the game's; yours going plays once (and its landing nothing, Play a sound off); yours swapped for another"
        .. " player's plays, theirs going is silent; in a fight silent, and not late after it; /ccm debug says mine only")
    -- Its land sound back on: both from the addon, each at its own time.
    B:SetAuraSound("buff", "Thorns", "chime")
    clock = clock + 5
    Lands(top, true, 9)
    local landsNow = Rung()
    clock = clock + 5
    Goes(top)
    Equal(landsNow .. " | " .. Rung() .. " | " .. tostring(table.concat(Asked().add, ","):find("player", 1, true)),
        ns.Pulse.SOUNDS.chime .. " SFX | " .. BELL .. " | nil", "with Play a sound too: its own sound as it lands, the end sound as it goes,"
        .. " neither the game's")
    B:SetMineOnly("buff", "Thorns", false)
    B:SetAuraSound("buff", "Thorns", nil)

    -- Taken off the bar: forgotten. A game without the Removed trigger: not usable.
    B:SetAura("buff", "Thorns", false)
    B:SetAura("buff", "Thorns", true)
    local forgot = tostring(B:EndSound("buff", "Thorns")) .. " " .. tostring(ns.ProfileLists().endSound)
    local removed = _G.Enum.UnitAuraSoundTrigger.Removed
    _G.Enum.UnitAuraSoundTrigger.Removed = nil
    local without = tostring(B:EndSoundUsable("buff", "Thorns")) .. " " .. tostring(B:SetEndSound("buff", "Thorns", "bell"))
        .. " " .. tostring(B:SoundUsable("buff", "Thorns"))
    _G.Enum.UnitAuraSoundTrigger.Removed = removed
    Equal(forgot .. " | " .. without, "nil nil | false false true", "taken off and put back: none kept; no Removed trigger in the"
        .. " game: not usable, Play a sound still is")
    -- An extra Buffs bar has it too, its own; removing the bar lets it go.
    B:AddBar("buff")
    B:SetAura("buff2", "Thorns", true)
    local extra = tostring(B:SetEndSound("buff2", "Thorns", "gold")) .. " " .. tostring(B:EndSound("buff2", "Thorns"))
    B:RemoveBar("buff2")
    Equal(extra .. " " .. tostring(ns.ProfileLists().endSound), "true gold nil", "Buffs 2 has its own; removing the bar lets it go")
    Equal(#printed, 0, "no errors")
end)()

-- Trinket 1's buff lights its spot -------------------------------------------------------------------
-- (A player's report.) Trinket 1 on the Buffs bar with Earthstrike worn: its
-- fixed slot is told Earthstrike's buff (25891), so the game shows its icon
-- (with its time left) while that buff is on you and for no other buff;
-- Warn at's edge slot watches the same buff. With no trinket worn it has no
-- spells: its slot stays off and nothing lights it, packed or fixed, so it
-- shows missing (its packed group, told no IDs, matches nothing either).
;(function()
    local before = { _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty }
    Fresh()
    _G.C_StringUtil = { CreateNumericRuleFormatter = function()
        return { rules = {}, AddBreakpoint = function(self, rule) table.insert(self.rules, rule) end,
            ClearBreakpoints = function(self) self.rules = {} end }
    end }
    _G.Enum.NumericRuleFormatRounding = { Nearest = 0, Up = 1, Down = 2 }
    _G.Enum.DurationTextBindingProperty = { RemainingDuration = 0, ElapsedDuration = 2, TotalDuration = 4 }
    local itemSpell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id)
        if id == 21180 then return "Earthstrike", 25891 end
        return itemSpell(id)
    end
    trinket = 21180
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:SetOption("buff", "showMissing", true)
    B:SetAura("buff", "trinket:1", true)
    B:SetWarnAt("buff", "trinket:1", 3)
    local bar = B:Get("buff")
    local box = S[bar.container]
    local b, w = box.slots.b1, box.slots.w1
    box.Update({ { id = 467 } })
    local other = tostring(S[b.button].shown)
    box.Update({ { id = 25891 } })
    Equal(table.concat({ other, tostring(S[b.button].shown), tostring(b.enabled), tostring(b.filters.includeSpellIDs[25891]),
        tostring(w.enabled), tostring(w.filters.includeSpellIDs[25891]), tostring(S[w.button].shown),
        tostring(bar.holders[1]:IsShown()), box.addonCalls, #printed }, " "),
        "false true true true true true true true 0 0", "Earthstrike's buff lights Trinket 1's slot (not another buff), its edge slot"
        .. " on the same buff; the game draws it all, none of the addon's code run")
    -- No trinket worn: no spells, its slot off, nothing lights it, fixed or packed.
    trinket = nil
    local from = #timers
    Fire("PLAYER_EQUIPMENT_CHANGED")
    for i = from + 1, #timers do timers[i]() end
    box.Update({ { id = 25891 }, { id = 467 } })
    local fixed = tostring(b.enabled) .. " " .. tostring(S[b.button].shown) .. " " .. tostring(bar.holders[1]:IsShown())
    B:SetOption("buff", "showMissing", false)
    box.Update({ { id = 25891 }, { id = 467 } })
    local lit = 0
    for _, group in pairs(box.groups) do lit = lit + #group.active end
    Equal(fixed .. " | " .. tostring(b.enabled) .. " " .. lit .. " | " .. #printed, "false false true | false 0 | 0",
        "no trinket: fixed, its spot shows missing and nothing lights it; packed, no icon for it either")
    C_Item.GetItemSpell = itemSpell
    _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = before[1], before[2], before[3]
end)()

-- Glow for more procs: a spell's icon glows for a proc the game doesn't light --------------------------
-- (A player's report: Nightfall never lit Shadow Bolt.) Ticked per cooldown
-- bar, off by default. Shadow Bolt (any rank) on a bar with it ticked gets a
-- slot in that bar's own container for your buffs, told Shadow Trance
-- (17941), its icon only a glow laid over Shadow Bolt's: the game's proc
-- loop handed over (Proc glow), or the gold edge (Gold edge, or a game that
-- won't take the loop). The game shows it only while Shadow Trance is up, in
-- a fight too, with none of the addon's code run; it's told and styled out
-- of a fight only, and placed by name in one. Nothing is made for a bar
-- without such a spell. (Shared with a profile string's look and layout
-- since 15 Nov 2026: TestShare.)

-- A warlock's Shadow Bolt, two ranks, in the mock spellbook (after Fresh).
-- (A global: this file's main chunk is at Lua's 200 locals.)
function ShadowBolt()
    table.insert(book[2].items, { name = "Shadow Bolt", subName = "Rank 1", spellID = 686, iconID = 136197 })
    table.insert(book[2].items, { name = "Shadow Bolt", subName = "Rank 2", spellID = 695, iconID = 136197 })
end

;(function()
    Fresh()
    ShadowBolt()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B, A = ns.Bars, ns.IconAuras
    B:Assign("Moonfire", "cd")
    B:Assign("Shadow Bolt", "cd")
    B:Assign("Wrath", "util")
    local bar, util = B:Get("cd"), B:Get("util")
    local made = #containers
    -- The icon on a bar with that name.
    local function Icon(on, name)
        for i = 1, on.count do
            if on.icons[i].name == name then return on.icons[i] end
        end
    end
    -- Whether a glow is drawn: it and everything up to its container shown.
    local function Drawn(active, container)
        local frame = active.frame
        while frame and frame ~= container do
            if not S[frame].shown then return false end
            frame = S[frame].parent
        end
        return true
    end
    -- Which of a glow's pieces show: the loop, then the edge's four sides.
    local function Pieces(active)
        local shown = { tostring(S[active.loop].shown) }
        for _, strip in ipairs(active.strips) do shown[#shown + 1] = tostring(S[strip].shown) end
        return table.concat(shown, "/")
    end

    -- The data: every Shadow Bolt rank Shadow Trance touches, from Ranks.lua.
    Equal(table.concat(ns.RANKS["Shadow Bolt"], ",") .. " " .. A.PROC_LIGHTS[1].spell .. " " .. table.concat(A.PROC_LIGHTS[1].procs, ","),
        "686,695,705,1088,1106,7641,11659,11660,11661,25307 Shadow Bolt 17941", "Shadow Trance lights Shadow Bolt, every rank")
    -- Off by default: nothing made, nothing said.
    Equal(table.concat({ tostring(ns.BarData("cd").glowProcs), tostring(bar.procGlow), #containers - made, tostring(A:GlowReport(bar)),
        tostring(bar.holds) }, " "), "false nil 0 nil nil", "off by default: nothing made, nothing in /ccm debug")
    -- Ticked on a bar with no such spell (Utility: Wrath): still nothing made.
    B:SetOption("util", "glowProcs", true)
    Equal(tostring(util.procGlow) .. " " .. (#containers - made) .. " |" .. tostring(A:GlowReport(util)),
        "nil 0 |  glow for more procs: no spell on this bar has one", "ticked with no such spell on the bar: nothing made, debug says why")

    -- Ticked on Cooldowns: its own container for your buffs, over the buff
    -- and debuff times' (bar + 7), the bar held; one slot, told Shadow
    -- Trance, its icon over Shadow Bolt's, given nothing of the buff's own,
    -- the glow inside it shown, the loop alone (Proc glow) round the icon,
    -- handed to the game once.
    B:SetOption("cd", "glowProcs", true)
    local glow = bar.procGlow
    local box = S[glow.container]
    local slot = box.slots.g1
    local active = glow.slots[1].active
    local bolt = Icon(bar, "Shadow Bolt")
    local ids = 0
    for _ in pairs(slot.filters.includeSpellIDs) do ids = ids + 1 end
    Equal(table.concat({ #containers - made, tostring(box.unit), tostring(Last(glow.container, "SetFrameLevel")),
        tostring(Last(glow.container, "EnableMouse")), tostring(Last(glow.container, "SetEditModePreviewEnabled")), tostring(bar.holds),
        tostring(slot.filter), tostring(slot.enabled), tostring(slot.filters.includeSpellIDs[17941]), ids,
        tostring(slot.filters.isFromPlayerOrPlayerPet), tostring(box.slots.g2), tostring(Last(glow.slots[1].anchor, "SetAllPoints") == bolt),
        tostring(next(slot.supplied)), tostring(S[active.frame].shown), Pieces(active), ("%.1f"):format(S[active.loop].width),
        #S[slot.button].shownAnimations, tostring(S[slot.button].shown) }, " "),
        "1 player 8 false false true HELPFUL true true 1 nil nil true nil true true/false/false/false/false 50.4 1 false",
        "ticked: a container for your buffs, one slot told Shadow Trance, over Shadow Bolt's icon, only the loop, handed over")

    -- The game shows it only while Shadow Trance is up (not Clearcasting),
    -- the loop playing; it goes with the buff. None of the addon's code run.
    box.Update({ { id = 16870 } })
    local other = tostring(S[slot.button].shown)
    box.Update({ { id = 16870 }, { id = 17941 } })
    local loop = S[slot.button].shownAnimations[1]
    local up = table.concat({ tostring(S[slot.button].shown), tostring(Drawn(active, glow.container)), S[loop].plays, tostring(S[loop].playing) }, " ")
    box.Update({ { id = 16870 } })
    Equal(other .. " | " .. up .. " | " .. tostring(S[slot.button].shown) .. " " .. tostring(S[loop].playing) .. " | " .. box.addonCalls
        .. " " .. box.late, "false | true true 1 true | false false | 0 0",
        "lit only while Shadow Trance is up, the loop playing; gone with it; none of the addon's code run")
    Equal(tostring(A:GlowReport(bar)) .. " | " .. tostring(ns.DebugReport():find(A:GlowReport(bar), 1, true) ~= nil),
        "  glow for more procs: Shadow Bolt:17941, loop | true", "/ccm debug: what it watches and how it glows")

    -- The Look page's Ready glow: Gold edge, the edge alone; Proc glow, the loop again.
    ns.Set("readyGlow", "edge")
    B:ApplyGlow()
    local edge = Pieces(active) .. " " .. tostring(A:GlowReport(bar):match("[^,]*$"))
    ns.Set("readyGlow", "proc")
    B:ApplyGlow()
    Equal(edge .. " | " .. Pieces(active), "false/true/true/true/true  edge (Ready glow) | true/false/false/false/false",
        "Gold edge: the edge alone; Proc glow: the loop alone")

    -- In a fight: Shadow Bolt moved to the front, the bar's icons bigger and
    -- Gold edge picked. The glow follows Shadow Bolt at once (by name); its
    -- look and size wait for the fight to end, with no container calls; the
    -- game lights it as ever.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    local calls = containerCallsInCombat
    local spells = ns.BarData("cd").spells
    spells[1], spells[2] = spells[2], spells[1]
    B:Relayout("cd")
    B:SetOption("cd", "size", 45)
    ns.Set("readyGlow", "edge")
    B:ApplyGlow()
    box.Update({ { id = 17941 } })
    local fight = table.concat({ tostring(bar.icons[1].name), tostring(Last(glow.slots[1].anchor, "SetAllPoints") == bar.icons[1]),
        Pieces(active), ("%.1f"):format(S[active.loop].width), tostring(bar.glowPending), tostring(S[slot.button].shown),
        containerCallsInCombat - calls, box.addonCalls }, " ")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fight .. " | " .. Pieces(active) .. " " .. ("%.1f"):format(S[active.loop].width) .. " " .. tostring(bar.glowPending),
        "Shadow Bolt true true/false/false/false/false 50.4 true true 0 0 | false/true/true/true/true 63.0 nil",
        "in a fight: the glow follows Shadow Bolt to the front at once, lit by the game; its look and size wait for the fight's end")
    ns.Set("readyGlow", "proc")
    B:ApplyGlow()
    B:SetOption("cd", "size", 36)

    -- A fixed rank (Shadow Bolt rank 1 on Utility, ticked there): its own
    -- container and slot, over the rank's icon.
    B:Assign("Shadow Bolt@1", "util")
    local second = util.procGlow
    local rank = second and S[second.container].slots.g1
    if rank then S[second.container].Update({ { id = 17941 } }) end
    Equal(table.concat({ tostring(second ~= nil and second ~= glow), tostring(rank and rank.enabled),
        tostring(rank and rank.filters.includeSpellIDs[17941]),
        tostring(rank and Last(second.slots[1].anchor, "SetAllPoints") == Icon(util, "Shadow Bolt@1")), tostring(rank and S[rank.button].shown),
        #containers - made }, " "), "true true true true true 2", "a fixed rank lights too: Utility's own container, over its icon")

    -- Unticked: its slot switched off, so nothing lights; the container kept.
    B:SetOption("cd", "glowProcs", false)
    box.Update({ { id = 17941 } })
    local off = tostring(slot.enabled) .. " " .. tostring(S[slot.button].shown) .. " " .. tostring(A:GlowReport(bar))
    B:SetOption("cd", "glowProcs", true)
    box.Update({ { id = 17941 } })
    local again = tostring(slot.enabled) .. " " .. tostring(S[slot.button].shown)
    -- Shadow Bolt taken off the bar: switched off too.
    B:Assign("Shadow Bolt", nil)
    box.Update({ { id = 17941 } })
    Equal(off .. " | " .. again .. " | " .. tostring(slot.enabled) .. " " .. tostring(S[slot.button].shown) .. " " .. (#containers - made)
        .. " |" .. tostring(A:GlowReport(bar)), "false false nil | true true | false false 2 |  glow for more procs: no spell on this bar has one",
        "unticked or Shadow Bolt taken off: its slot off, nothing lit; ticked again, back; the container kept")

    -- Show only when I can't afford it on the bar (a player's idea): off,
    -- so nothing lights over its hidden icons, the tick kept; back after.
    B:Assign("Shadow Bolt", "cd")
    B:SetOption("cd", "onlyShort", true)
    box.Update({ { id = 17941 } })
    local short = tostring(slot.enabled) .. " " .. tostring(S[slot.button].shown) .. " " .. tostring(ns.BarData("cd").glowProcs)
        .. " |" .. tostring(A:GlowReport(bar))
    B:SetOption("cd", "onlyShort", false)
    box.Update({ { id = 17941 } })
    Equal(short .. " | " .. tostring(slot.enabled) .. " " .. tostring(S[slot.button].shown),
        "false false true |  glow for more procs: off with Show only when I can't afford it | true true",
        "Show only when I can't afford it: no glow over the bar's hidden icons, the tick kept; unticked, back")

    -- Over a reload: kept, made again with the bar.
    local db = ForeverEnhancedCooldownManagerDB
    Fresh()
    ShadowBolt()
    ns = Load(db)
    B, A = ns.Bars, ns.IconAuras
    bar = B:Get("cd")
    glow = bar.procGlow
    slot = glow and S[glow.container].slots.g1
    Equal(table.concat({ tostring(ns.BarData("cd").glowProcs), tostring(slot and slot.enabled), tostring(slot and slot.filters.includeSpellIDs[17941]),
        tostring(Last(glow.slots[1].anchor, "SetAllPoints") == Icon(bar, "Shadow Bolt")), #printed }, " "), "true true true true 0",
        "after a reload: still ticked, made again over Shadow Bolt; no errors")
end)()

-- Glow for more procs where the game won't take the loop: the gold edge ------------------------------
;(function()
    for _, mode in ipairs({ "none", "refuse" }) do
        Fresh()
        ShownAnimations = mode
        ShadowBolt()
        local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
        local B = ns.Bars
        B:Assign("Shadow Bolt", "cd")
        B:SetOption("cd", "glowProcs", true)
        local bar = B:Get("cd")
        local box = S[bar.procGlow.container]
        local active = bar.procGlow.slots[1].active
        box.Update({ { id = 17941 } })
        local strips = 0
        for _, strip in ipairs(active.strips) do strips = strips + (S[strip].shown and 1 or 0) end
        Equal(table.concat({ tostring(active.loop), #S[box.slots.g1.button].shownAnimations, tostring(S[active.frame].shown), strips,
            tostring(S[box.slots.g1.button].shown), box.addonCalls, tostring(ns.IconAuras:GlowReport(bar):match("17941, (.*)$")), #printed }, " "),
            "nil 0 true 4 true 0 edge only, the game took no loop 0",
            "a game " .. (mode == "none" and "without shown animations" or "turning the loop down") .. ": the gold edge, shown with its icon")
    end
end)()

-- Totem time (a player's idea, 16 Nov 2026) -------------------------------------------------------
-- Ticked in Icon details, a totem's icon on a cooldown bar shows its totem's
-- time while it stands (GetTotemDuration's duration object), with the gold
-- edge of a buff's time. Which totem stands is read from GetTotemInfo (its
-- rank's numerals left off), or while that's secret, the last totem of that
-- element you cast. Off by default: nothing made or heard. An icon ticked
-- Cooldown only in its own panel shows none of it: that tick leaves out
-- every time laid over its icon, so its cooldown is what's left.
;(function()
    Fresh()
    table.insert(book[2].items, { name = "Strength of Earth Totem", subName = "Rank 1", spellID = 8075, iconID = 136023 })
    table.insert(book[2].items, { name = "Searing Totem", subName = "Rank 1", spellID = 3599, iconID = 135825 })
    local standing, up, secret = {}, {}, false -- by slot: the totem's name, and whether its time runs
    local durations = {}
    for slot = 1, 4 do durations[slot] = { IsActive = function() return Typed("boolean", up[slot]) end } end
    _G.GetTotemInfo = function(slot)
        if secret then return SECRETS.boolean, SECRETS.string, SECRETS.number, SECRETS.number, SECRETS.number, 1, SECRETS.number end
        local name = standing[slot]
        return name ~= nil, name or "", name and 100 or 0, name and 300 or 0, 1, 1, 0
    end
    _G.GetTotemDuration = function(slot) return durations[slot] end
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B, A = ns.Bars, ns.IconAuras
    local names = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id)
        if id == 3599 then return "Searing Totem" end
        return names(id)
    end
    B:Assign("Strength of Earth Totem", "cd")
    B:Assign("Searing Totem", "cd")
    B:Assign("Moonfire", "cd")
    local bar = B:Get("cd")
    local function Icon(name)
        for i = 1, bar.count do
            if bar.icons[i].name == name then return bar.icons[i] end
        end
    end
    local earth, fire, moon = Icon("Strength of Earth Totem"), Icon("Searing Totem"), Icon("Moonfire")
    local function Shows(icon)
        local parts = icon.totemParts
        if not parts then return "none" end
        local set, slot = Last(parts.cooldown, "SetCooldownFromDurationObject"), "-"
        for i = 1, 4 do if set ~= nil and set == durations[i] then slot = i end end
        return tostring(S[parts.frame].shown) .. "/" .. slot
    end
    local function All() return Shows(earth) .. " " .. Shows(fire) .. " " .. Shows(moon) end

    standing[2], up[2] = "Strength of Earth Totem IV", true
    Fire("PLAYER_TOTEM_UPDATE", 2)
    local off = All() .. " " .. tostring(ns.Get("totemTime"))

    ns.Set("totemTime", true)
    A:ApplyTotems()
    local ticked = All() .. " " .. tostring(S[earth.totemParts.frame].alpha) .. " " .. tostring(Last(earth.totemParts.art, "SetTexture") or
        S[earth.totemParts.art].texture)
    -- Its totem gone: the time goes.
    standing[2], up[2] = nil, false
    Fire("PLAYER_TOTEM_UPDATE", 2)
    local gone = All()
    Equal(off .. " | " .. ticked .. " | " .. gone, "none none none false | true/2 none none 1 1 | false/2 none none",
        "off: nothing made; ticked: Strength of Earth's icon shows slot 2's time (rank numerals left off); its totem gone, hidden")

    -- An icon ticked Cooldown only in its own panel is left out of these
    -- too: a totem's time is laid over the icon in the same spot and the same
    -- gold edge as a buff's, and would show a totem's whole minute in place
    -- of the cooldown that tick asks for. The next icon's totem time stays,
    -- and unticked the time is back.
    standing[2], up[2] = "Strength of Earth Totem IV", true
    Fire("PLAYER_TOTEM_UPDATE", 2)
    local coolOff = Shows(Icon("Strength of Earth Totem"))
    B:SetCooldownOnly("cd", "Strength of Earth Totem", true)
    local coolOn = Shows(Icon("Strength of Earth Totem"))
    standing[1], up[1] = "Searing Totem", true
    Fire("PLAYER_TOTEM_UPDATE", 1)
    local others = Shows(Icon("Searing Totem"))
    B:SetCooldownOnly("cd", "Strength of Earth Totem", false)
    Equal(coolOff .. " | " .. coolOn .. " | " .. others .. " | " .. Shows(Icon("Strength of Earth Totem")),
        "true/2 | false/2 | true/1 | true/2",
        "ticked Cooldown only: its totem's time left out too, the next icon's still shown; unticked, it's back")
    standing[1], up[1] = nil, false
    Fire("PLAYER_TOTEM_UPDATE", 1)
    standing[2], up[2] = nil, false
    Fire("PLAYER_TOTEM_UPDATE", 2)

    -- In a fight the slots are secret: your Searing Totem cast says slot 1 is
    -- it, and the game picks whether its time shows. Nothing secret misused.
    secret, up[1] = true, SECRET
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-0-0-0-0-0", 3599)
    Fire("PLAYER_TOTEM_UPDATE", 1)
    local parts = fire.totemParts
    Equal(All() .. " " .. tostring(parts and IsSecret(S[parts.frame].alphaFrom)) .. " " .. tostring(parts and S[parts.frame].alphaIf)
        .. " " .. #SecretMisuse .. " " .. A:TotemReport(), "false/2 true/1 none true 1 0 0 Searing Totem, nil, nil, nil",
        "secret in a fight: the last totem cast of that element, its time shown as the game says; nothing misused")
    secret = false

    -- Unticked: every totem time hidden at once, and nothing shown after.
    ns.Set("totemTime", false)
    A:ApplyTotems()
    standing[1], up[1] = "Searing Totem", true
    Fire("PLAYER_TOTEM_UPDATE", 1)
    B:Relayout("cd")
    Equal(All() .. " " .. #printed, "false/2 false/1 none 0", "unticked: hidden, and not shown again; no errors")
    _G.GetTotemInfo, _G.GetTotemDuration = nil, nil
end)()

-- Light up for anyone's debuffs ---------------------------------------------------------------------
-- (A player's idea, 23 Nov 2026: a warlock who wants to see which curses the
-- other warlocks in his raid already have on the boss, beside his own curse
-- group.) A Debuffs bar's slots and groups watch "HARMFUL|PLAYER", which the
-- game fixes as each is added, so only the debuffs you cast light its icons.
-- With the tick on the bar uses a second set of its own ("ab1".., "aw1.." and
-- "ag1..") watching "HARMFUL", made the first time it's on and never in a
-- fight, and the first set goes right off, so one aura never lights two
-- icons. Off by default: nothing more is made and nothing changes.
;(function()
    local before = { _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty }
    local function Game()
        _G.C_StringUtil = { CreateNumericRuleFormatter = function()
            return { rules = {}, AddBreakpoint = function(self, rule) table.insert(self.rules, rule) end,
                ClearBreakpoints = function(self) self.rules = {} end }
        end }
        _G.Enum.NumericRuleFormatRounding = { Nearest = 0, Up = 1, Down = 2 }
        _G.Enum.DurationTextBindingProperty = { RemainingDuration = 0, ElapsedDuration = 2, TotalDuration = 4 }
    end
    -- Every slot and group of either set that's switched on: its key, what it
    -- watches, and whether it's kept to a player's (nil: whoever cast it).
    local function On(bar)
        local s, keys, out = S[bar.container], {}, {}
        for key in pairs(s.slots) do keys[#keys + 1] = key end
        for key in pairs(s.groups) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do
            local piece = s.slots[key] or s.groups[key]
            if piece.enabled then
                out[#out + 1] = key .. " " .. tostring(piece.filter) .. " " .. tostring((piece.filters or {}).isFromPlayerOrPlayerPet)
            end
        end
        return table.concat(out, " | ")
    end
    -- The icons the game shows for these auras, in order.
    local function Lit(bar, auras)
        local s, lit = S[bar.container], {}
        s.Update(auras)
        for key, group in pairs(s.groups) do
            if #group.active > 0 then lit[#lit + 1] = key end
        end
        for key, slot in pairs(s.slots) do
            if S[slot.button].shown then lit[#lit + 1] = key end
        end
        table.sort(lit)
        return table.concat(lit, " ")
    end
    -- How many slots the container holds now.
    local function Made(bar)
        local slots = 0
        for _ in pairs(S[bar.container].slots) do slots = slots + 1 end
        return slots
    end
    -- An edge slot's rule as text ("edge N" the ring N across).
    local function Rules(formatter)
        if formatter == nil then return "none" end
        local out = {}
        for _, rule in ipairs(formatter.rules) do
            out[#out + 1] = rule.threshold .. "=" .. rule.format:gsub("|T[^:]*LowEdge:(%d+):%d+:[^|]*|t", "edge %1")
        end
        return table.concat(out, " ")
    end
    local MINE = { id = 8921, harmful = true, mine = true } -- your Moonfire
    local THEIRS = { id = 8921, harmful = true, other = true } -- another player's

    Fresh()
    Game()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:SetAura("debuff", "Moonfire", true)
    local bar = B:Get("debuff")
    local reads = AuraReads
    Runs()
    Equal(tostring(ns.BarData("debuff").anyCaster) .. " " .. tostring(bar.anySlots) .. " " .. Made(bar) .. " | " .. On(bar),
        "false nil 32 | g1 HARMFUL|PLAYER true",
        "off by default: nothing more than the bar's own 32 slots, its packed group watching the debuffs you cast")
    Equal(Lit(bar, { MINE }) .. " | " .. Lit(bar, { THEIRS }), "g1 | ",
        "your Moonfire lights its icon; another player's doesn't, as before")
    -- Ticked: the second set made and switched on, the first right off.
    B:SetOption("debuff", "anyCaster", true)
    local box = S[bar.container]
    Equal(tostring(bar.anySlots) .. " " .. tostring(bar.anyMarks) .. " " .. tostring(bar.anyGroups) .. " " .. Made(bar) .. " | "
        .. box.late .. " late [" .. Runs() .. "] " .. containerCallsInCombat .. " | " .. On(bar), "true true 1 64 | 0 late [] 0 | ag1 HARMFUL nil",
        "ticked: 16 more spots and 16 more edge slots, and a packed group of its own, watching every caster's Moonfire; only that"
            .. " set is on; no icon made late, none of the container's own code run inside the addon's, nothing asked in a fight")
    Equal(Lit(bar, { MINE }) .. " | " .. Lit(bar, { THEIRS }) .. " | " .. Lit(bar, { MINE, THEIRS }), "ag1 | ag1 | ag1",
        "yours lights it, another player's lights it too, and both at once still light the one icon")
    -- Unticked: its own set back, the second off.
    B:SetOption("debuff", "anyCaster", false)
    Equal(On(bar) .. " | " .. Lit(bar, { THEIRS }) .. " | " .. Lit(bar, { MINE }), "g1 HARMFUL|PLAYER true |  | g1",
        "unticked: its own set on again and the anyone's set off, so another player's no longer lights it")
    -- Fixed spots with Warn at: the anyone's spot and its own edge slot, on
    -- the same spells, the ring under 3 seconds as before.
    B:SetOption("debuff", "showMissing", true)
    B:SetWarnAt("debuff", "Moonfire", 3)
    B:SetOption("debuff", "anyCaster", true)
    local holder = bar.holders[1]
    Equal(On(bar) .. " | " .. tostring(holder.slot == holder.anySlot) .. " " .. tostring(holder.mark == holder.anyMark) .. " "
        .. Rules(holder.mark.formatter) .. " | " .. Lit(bar, { THEIRS }),
        "ab1 HARMFUL nil | aw1 HARMFUL nil | true true 0=edge 45 3= | ab1 aw1",
        "with missing debuffs greyed: the anyone's spot and its edge slot on, the ring under 3 seconds, and another player's"
            .. " Moonfire lights both")
    B:SetOption("debuff", "anyCaster", false)
    Equal(On(bar) .. " | " .. tostring(holder.slot == holder.mineSlot) .. " " .. Rules(holder.mark.formatter) .. " | "
        .. Lit(bar, { THEIRS }) .. " | " .. Lit(bar, { MINE }), "b1 HARMFUL|PLAYER true | w1 HARMFUL|PLAYER true | true 0=edge 45 3= |  | b1 w1",
        "unticked: its own spot and edge slot back, the ring as it was, and only yours lights them")
    -- Ticked in a fight: nothing until it ends, then the anyone's set.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    B:SetOption("debuff", "anyCaster", true)
    local fight = On(bar) .. " " .. containerCallsInCombat
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(fight .. " | " .. On(bar), "b1 HARMFUL|PLAYER true | w1 HARMFUL|PLAYER true 0 | ab1 HARMFUL nil | aw1 HARMFUL nil",
        "ticked in a fight: the bar as it was with nothing asked of the container, then the anyone's set once it ends")
    -- The Buffs bar has none: the tick can't be set there, and nothing is made.
    B:SetOption("buff", "anyCaster", true)
    Equal(tostring(ns.BarData("buff").anyCaster) .. " " .. tostring(B:Get("buff").anySlots) .. " " .. (AuraReads - reads),
        "false nil 0", "the Buffs bar has none: nothing kept and nothing made, and no aura read by the addon throughout")
    -- /ccm debug: each Debuffs bar's own line says whether it's on.
    B:AddBar("debuff")
    B:SetAura("debuff2", "Wrath", true)
    local said = {}
    for line in ns.DebugReport():gmatch("[^\n]+") do
        if line:find("anyone's debuffs", 1, true) then said[#said + 1] = line:match("anyone's debuffs.*$") end
    end
    Equal(table.concat(said, " | ") .. " | " .. #printed,
        "anyone's debuffs on, watching target | anyone's debuffs off, watching target | 0",
        "/ccm debug says which Debuffs bars have it on: Debuffs on, Debuffs 2 off, and whose debuffs each watches; no errors")
    B:RemoveBar("debuff2")
    -- Should the game turn the anyone's set's edge slots down, its own words
    -- go in /ccm debug with the rest for a player's bug report, and the tick
    -- still works with no ring while it's on (the countdown still turns red).
    B:AddBar("debuff")
    B:SetAura("debuff2", "Moonfire", true)
    local two = B:Get("debuff2")
    local addSlot = two.container.AddAuraSlot
    rawset(two.container, "AddAuraSlot", function(self, key, ...)
        if key:sub(1, 2) == "aw" then error("no edge slot here", 0) end
        return addSlot(self, key, ...)
    end)
    ns.BuffBar.markError = nil -- (said once: nothing has said it yet in this block)
    B:SetOption("debuff2", "anyCaster", true)
    rawset(two.container, "AddAuraSlot", addSlot)
    Equal(tostring(two.anySlots) .. " " .. tostring(two.anyMarks) .. " | " .. tostring(ns.BuffBar.markError) .. " | " .. On(two)
        .. " | " .. Lit(two, { THEIRS }) .. " | " .. #printed,
        "true false | anyone's debuffs: no edge slot here | ag1 HARMFUL nil | ag1 | 0",
        "the anyone's edge slots turned down: the tick still lights another player's, and the game's own words go in the report")
    -- And should the game make those edge slots but turn their number rules
    -- down for a spot (MarkLook), that spot has no mark of its own: only the
    -- set in use is ever driven, so no edge slot is switched on and nothing
    -- is written on the set that's off. (Its own bar: the one above keeps
    -- the tick on, and a bar put back takes its settings up again.)
    B:AddBar("debuff")
    B:SetAura("debuff3", "Wrath", true)
    local three = B:Get("debuff3")
    B:SetOption("debuff3", "showMissing", true)
    B:SetWarnAt("debuff3", "Wrath", 3)
    local spot = three.holders[1]
    local was = Rules(spot.mineMark and spot.mineMark.formatter)
    ns.BuffBar.markError = nil -- (said once: what the game turns down next is the spot's rules)
    _G.C_StringUtil = { CreateNumericRuleFormatter = function() error("no rules", 0) end }
    B:SetOption("debuff3", "anyCaster", true)
    Game()
    Equal(tostring(three.anyMarks) .. " " .. tostring(spot.anyMark) .. " " .. tostring(spot.mark == nil) .. " "
        .. tostring(ns.BuffBar.markError) .. " | " .. On(three) .. " | " .. Rules(spot.mineMark.formatter) .. " / " .. was
        .. " | " .. #printed,
        "true nil true no rules | ab1 HARMFUL nil | 0=edge 45 3= / 0=edge 45 3= | 0",
        "its spot's rules turned down: no mark on the spot, no edge slot switched on, the set that's off left as it was")
    B:RemoveBar("debuff3")
    B:RemoveBar("debuff2")
    _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, _G.Enum.DurationTextBindingProperty = before[1], before[2], before[3]
end)()

-- Holy Strength found by name in the add box (a player could only add it by
-- ID before, 27 Nov 2026), by the game's name; Demonic Brand already was, as
-- a warlock debuff (Ranks.lua), and still is.
do
    Fresh()
    local game = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id)
        if id == 20007 then return "Holy Strength" end
        if id == 2580 then return "Find Minerals" end
        if id == 2383 then return "Find Herbs" end
        if id == 1283701 then return "Boosted Disenchanting" end
        return game(id)
    end
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    -- Boosted Disenchanting (armrule, 24 Dec 2026): found by its name too, not only its ID.
    local boost, boostIDs = ns.Spells:Resolve("boosted disenchanting", "buff")
    local boosted = {}
    for _, found in ipairs(ns.Spells:Suggest("boosted", 24, "buff")) do boosted[found.name] = true end
    Equal(tostring(boost) .. " " .. tostring(boostIDs and boostIDs[1]) .. " " .. tostring(boosted["Boosted Disenchanting"]),
        "Boosted Disenchanting 1283701 true", "Boosted Disenchanting found by name")
    local holy, holyIDs = ns.Spells:Resolve("holy strength", "buff")
    local brand = ns.Spells:Resolve("Demonic Brand", "debuff")
    Equal(tostring(holy) .. " " .. tostring(holyIDs and holyIDs[1]) .. " | " .. tostring(brand),
        "Holy Strength 20007 | Demonic Brand", "Holy Strength found by name by its buff's ID, and Demonic Brand by name too")
    -- A profession's tracking (armrule, 14 Dec 2026): no class list has it.
    local ore, oreIDs = ns.Spells:Resolve("find minerals", "buff")
    local offered = {}
    for _, found in ipairs(ns.Spells:Suggest("find", 24, "buff")) do offered[found.name] = true end
    Equal(tostring(ore) .. " " .. tostring(oreIDs and oreIDs[1]) .. " " .. tostring(offered["Find Minerals"]) .. " " .. tostring(offered["Find Herbs"]) .. " "
        .. tostring(ns.Bars:Add("buff", "Find Herbs")), "Find Minerals 2580 true true true", "Find Minerals and Find Herbs found by name")
    -- A warlock adding it on the Debuffs page by name: it goes on, and the bar
    -- watches the brand on the target (1293696), not just the talent.
    local class = _G.UnitClass
    _G.UnitClass = function() return "Warlock", "WARLOCK" end
    ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local added = ns.Bars:Add("debuff", "Demonic Brand")
    _G.UnitClass = class
    local entry = ns.Spells:Find("Demonic Brand")
    Equal(tostring(added) .. " | " .. table.concat(ns.BarData("debuff").spells, ",") .. " | "
        .. (entry and table.concat(entry.ids or {}, ",") or "no entry"), "true | Demonic Brand | 1293695,1293696",
        "a warlock adds Demonic Brand on the Debuffs page by name, and the bar watches the brand (1293696)")
    C_Spell.GetSpellName = game
end

-- Icons per row on a packed bar (a player's report, 29 Nov 2026: Debuffs at
-- 1 per row, missing debuffs not greyed, stayed one row). The game's
-- container is told to wrap at a line as wide as that many icons, held by
-- the bar's top, and the bar is sized for the rows. One row tells it nothing.
do
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    local bar = B:Get("debuff")
    local told = {}
    rawset(bar.container, "SetFlowLayoutMaximumLineSize", function(_, size) told.size = size end)
    rawset(bar.container, "SetFlowLayoutAnchorPoint", function(_, point) told.point = point end)
    rawset(bar.container, "SetFlowLayoutGrowthDirection", function(_, h, v) told.dir = h .. "," .. v end)
    B:SetAura("debuff", "Moonfire", true)
    B:SetAura("debuff", "Wrath", true)
    B:SetAura("debuff", "Faerie Fire", true)
    local width, height = bar:GetWidth(), bar:GetHeight()
    Equal(tostring(told.size) .. " " .. tostring(bar.flowOn), "nil nil", "one row: the container is told nothing, as before")
    B:SetOption("debuff", "perRow", 1)
    local data = ns.BarData("debuff")
    local size, high = ns.IconSize(data), ns.IconHeight(data, ns.IconSize(data))
    Equal(tostring(told.size and told.size > 36 and told.size < 37) .. " " .. tostring(told.point) .. " " .. tostring(told.dir)
        .. " " .. tostring(bar.flowOn) .. " | " .. bar:GetWidth() .. " " .. bar:GetHeight(),
        "true TOPLEFT 1,-1 true | " .. size .. " " .. (bar.count * high + (bar.count - 1) * data.spacing),
        "1 per row: the container wraps after each icon, rows going down, and the bar is one icon wide, a row per entry")
    Equal(tostring(bar.count >= 2), "true", "(more than one entry on the bar)")
    local group = S[bar.container].groups.g2
    Equal(tostring(group.layout.lineSpacing == group.layout.groupSpacing), "true", "rows spaced as the icons are")
    B:SetOption("debuff", "grow", "left")
    Equal(tostring(told.point) .. " " .. tostring(told.dir) .. " " .. tostring(bar.flowLeft) .. " "
        .. S[bar.container].groups.g1.layout.layoutIndex, "TOPRIGHT -1,-1 true 1",
        "growing left: rows fill from the right, the groups in their own order")
    B:SetOption("debuff", "perRow", 12)
    Equal(tostring(told.size) .. " " .. tostring(told.point) .. " " .. tostring(bar.flowOn) .. " | "
        .. bar:GetWidth() .. " " .. bar:GetHeight(), "nil TOPLEFT false | " .. width .. " " .. height,
        "back to one row: the container's defaults again and the bar its old size")
end

-- Pet Buffs (a player's ask, 4 Dec 2026): Buffs 2 set to watch your pet. Its
-- container watches "pet", it's named Pet Buffs and kept in the profile,
-- gone while no pet is out; set back, it watches you; removed, it's forgotten.
;(function()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    local exists, pet = _G.UnitExists, false
    _G.UnitExists = function(unit)
        if unit == "pet" then return pet end
        return exists(unit)
    end
    B:AddBar("buff")
    B:SetAura("buff2", "Walk on Air", true)
    local bar = B:Get("buff2")
    local before = S[bar.container].unit .. " " .. ns.BAR_NAMES.buff2
    local ok = B:SetPetBar("buff2", true)
    Equal(before .. " | " .. tostring(ok) .. " " .. S[bar.container].unit .. " " .. ns.BAR_NAMES.buff2 .. " "
        .. tostring(ns.ProfileLists().petBars.buff2) .. " " .. ns.AuraUnit("buff2"),
        "player Buffs 2 | true pet Pet Buffs true pet", "set to your pet: its container watches your pet, named Pet Buffs, kept in the profile")
    B:UpdateShown()
    local gone = bar:GetAlpha()
    pet = true
    B:UpdateShown()
    Equal(gone .. " " .. bar:GetAlpha(), "0 1", "faded right out while no pet is out (in a fight too), back once one is")
    Equal(S[B:Get("buff").container].unit .. " " .. ns.AuraUnit("buff"), "player player", "the Buffs bar still watches you")
    B:SetPetBar("buff2", false)
    Equal(S[bar.container].unit .. " " .. ns.BAR_NAMES.buff2 .. " " .. tostring(ns.ProfileLists().petBars), "player Buffs 2 nil",
        "set back: watching you, named Buffs 2 again")
    B:SetPetBar("buff2", true)
    B:RemoveBar("buff2")
    Equal(tostring(ns.ProfileLists().petBars) .. " " .. tostring(ns.PetBar("buff2")) .. " " .. tostring((B:SetPetBar("buff", true))),
        "nil false false", "removed: forgotten; the Buffs bar itself can't watch your pet")
    _G.UnitExists = exists
end)()

-- Watch (Llethander's idea, 24 Dec 2026): a Debuffs bar set to Focus has its
-- container watch your focus, its greyed spots going by your focus; Debuffs
-- stays on your target beside it; a change in a fight waits for it to end;
-- any other value, or the setting on a Buffs bar, is never kept.
;(function()
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B, F = ns.Bars, ns.BuffBar
    local exists, attack, foes = _G.UnitExists, _G.UnitCanAttack, { target = false, focus = true }
    _G.UnitExists = function(unit)
        if foes[unit] ~= nil then return foes[unit] end
        return exists(unit)
    end
    _G.UnitCanAttack = function(_, unit)
        if foes[unit] ~= nil then return foes[unit] end
        return attack(_, unit)
    end
    B:AddBar("debuff")
    B:SetAura("debuff2", "Fear", true)
    local bar, main = B:Get("debuff2"), B:Get("debuff")
    local before = S[bar.container].unit .. " " .. ns.BarData("debuff2").watch .. " " .. ns.AuraUnit("debuff2")
    B:SetOption("debuff2", "watch", "focus")
    Equal(before .. " | " .. S[bar.container].unit .. " " .. ns.AuraUnit("debuff2") .. " " .. bar.watching .. " "
        .. S[main.container].unit .. " " .. ns.AuraUnit("debuff"),
        "target target target | focus focus focus target target",
        "set to Focus: Debuffs 2's container watches your focus, Debuffs stays on your target")
    Equal(tostring(bar.enemy) .. " " .. tostring(main.enemy), "true false",
        "the greyed spots go by your focus (an enemy here) on Debuffs 2, by your target (none) on Debuffs")
    foes.focus = false
    Fire("PLAYER_FOCUS_CHANGED")
    Equal(tostring(bar.enemy), "false", "a new focus (none now): its greyed spots follow at once")
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    B:SetOption("debuff2", "watch", "target")
    Equal(S[bar.container].unit .. " " .. ns.AuraUnit("debuff2"), "focus target", "in a fight the container keeps watching your focus")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(S[bar.container].unit .. " " .. bar.watching, "target target", "the fight over: back on your target")
    ns.BarData("debuff2").watch = "pet"
    ns.BarData("buff").watch = "focus"
    Equal(ns.BarData("debuff2").watch .. " " .. tostring(ns.BarData("buff").watch) .. " " .. ns.AuraUnit("buff"),
        "target nil player", "only target or focus, and only on a Debuffs bar")
    B:RemoveBar("debuff2")
    _G.UnitExists, _G.UnitCanAttack = exists, attack
end)()

-- Icon details' Colours by time left and Decimals (Zalik's ask, 8 Dec 2026):
-- every countdown in the three colours through the game's number rules, a
-- spell's own colours winning; tenths under the seconds picked; both off:
-- the formatter cleared.
;(function()
    local util, enum, read = _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, Proto.GetCountdownAbbrevThreshold
    Fresh()
    _G.C_StringUtil = { CreateNumericRuleFormatter = function()
        return { rules = {}, AddBreakpoint = function(self, rule) table.insert(self.rules, rule) end }
    end }
    _G.Enum.NumericRuleFormatRounding = { Up = 1, Down = 2 }
    function Proto:GetCountdownAbbrevThreshold() return 90 end
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B = ns.Bars
    B:SetAura("debuff", "Moonfire", true)
    B:Changed()
    local cooldown = B:Get("debuff").holders[1].slot.cooldown
    local function Rules()
        local call = S[cooldown].last.SetCountdownFormatter
        if not call then return "none" end
        if call[1] == nil then return "cleared" end
        local out = {}
        for _, rule in ipairs(call[1].rules) do out[#out + 1] = rule.threshold .. "=" .. rule.format end
        return table.concat(out, " ")
    end
    Equal(Rules(), "none", "off by default: nothing set")
    ns.Set("timeAll", true)
    ns.Style:ApplyDetails()
    Equal(Rules(), "0=|cffff4033%d|r 5=|cffffeb40%d|r 10=|cffffffff%d|r 60=|cffffffff%d:%02d|r 90=|cffffffff%dm|r"
        .. " 3600=|cffffffff%dh|r", "ticked: red under 5 s, yellow under 10, white above")
    ns.Set("countdownDecimals", 3)
    ns.Style:ApplyDetails()
    Equal(Rules():match("^[^ ]+ [^ ]+"), "0=|cffff4033%.1f|r 3=|cffff4033%d|r", "Decimals 3: tenths under 3 s, in the red")
    B:SetTimeColours("debuff", "Moonfire", { 20, 8, "green", "orange", "purple" })
    Equal(Rules():match("^[^ ]+ [^ ]+ [^ ]+"), "0=|cffb885ff%.1f|r 3=|cffb885ff%d|r 8=|cffff9426%d|r",
        "a spell's own colours win, with the tenths")
    B:SetTimeColours("debuff", "Moonfire", nil)
    ns.Set("timeAll", false)
    ns.Style:ApplyDetails()
    Equal(Rules(), "0=%.1f 3=%d 60=%d:%02d 90=%dm 3600=%dh", "Decimals alone: plain numbers with tenths")
    ns.Set("countdownDecimals", 0)
    ns.Style:ApplyDetails()
    Equal(Rules(), "cleared", "both off: the formatter cleared, the game's own numbers again")
    -- Times the wrong way round (a hand-edited save): no colours, no error.
    ns.Set("timeAll", true)
    ns.Set("timeAllSecond", 30)
    ns.Style:ApplyDetails()
    Equal(Rules(), "cleared", "second time over the first: left plain")
    _G.C_StringUtil, _G.Enum.NumericRuleFormatRounding, Proto.GetCountdownAbbrevThreshold = util, enum, read
    Equal(#printed, 0, "no errors")
end)()

-- Glow my action bars: a buff's spell's buttons glow while it's up ------------------------------------
-- (A player's idea, 19 Dec 2026.) Typed buff by buff in its box on a Buffs
-- page. Every Buffs bar icon (fixed slot's and packed group's) gets a holder
-- of the addon's own as it's made, ignoring the bar's opacity; out of a
-- fight its glows are placed over the buttons holding the spell, found from
-- your action bars as read (any key or none), so they show only while the
-- game shows the icon (the buff is up), in a fight too. The buttons are only
-- anchored to, never touched.

;(function()
    Fresh()
    local name0 = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id) if id == 5176 then return "Wrath" end return name0(id) end
    -- Wrath on the main bar's third button and the bottom left bar's first.
    actionSlots[3], actionSlots[61] = { "spell", 5176 }, { "spell", 5176 }
    local main, side = New("Button"), New("Button")
    _G.ActionButton3, _G.MultiBarBottomLeftButton1 = main, side
    local ns = Load({ useBars = true, notesSeen = "dev", helpSeen = true })
    local B, K = ns.Bars, ns.Keybinds
    for _, name in ipairs({ "Thorns", "Clearcasting" }) do B:SetAura("buff", name, true) end
    B:SetAura("debuff", "Moonfire", true)
    local bar = B:Get("buff")
    local function Index(name)
        for i = 1, ns.BUFF_SLOTS do if bar.names[i] == name then return i end end
    end
    -- Each icon's shown glows: where each sits (m: the main bar's button, s:
    -- the side bar's), for the entry's packed icons (the game makes ten for
    -- a group and shows one: every one has the same glows, so the shown one
    -- has them), each icon's the same or "differ".
    local function Glows(name)
        local seen
        for _, parts in ipairs(bar.groupParts) do
            if parts.index == Index(name) and parts.cast then
                local out = {}
                for _, piece in ipairs(parts.cast.pieces) do
                    if S[piece].shown then
                        local at = S[piece].points[1]
                        out[#out + 1] = (at[2] == main and "m" or at[2] == side and "s" or "?") .. at[4] .. "," .. at[5]
                    end
                end
                local text = table.concat(out, " ")
                if seen and seen ~= text then return "differ" end
                seen = text
            end
        end
        return seen or ""
    end
    local function Group(name)
        for _, parts in ipairs(bar.groupParts) do
            if parts.index == Index(name) then return parts end
        end
    end
    -- Every packed and fixed icon on the Buffs bar has a holder, none on the Debuffs bar.
    local holders, debuffHolders = 0, 0
    for _, parts in ipairs(bar.groupParts) do if parts.cast then holders = holders + 1 end end
    for i = 1, ns.BUFF_SLOTS do if bar.holders[i].slot and bar.holders[i].slot.cast then holders = holders + 1 end end
    for _, parts in ipairs(B:Get("debuff").groupParts) do if parts.cast then debuffHolders = debuffHolders + 1 end end
    local holder = Group("Thorns").cast
    Equal(table.concat({ tostring(holders > ns.BUFF_SLOTS), debuffHolders, tostring(Last(holder, "SetIgnoreParentAlpha")),
        tostring(S[holder].parent == Group("Thorns").button), #holder.pieces, tostring(K.read) }, " "), "true 0 true true 0 nil",
        "a holder in every Buffs bar icon (none on the Debuffs bar), its bar's opacity ignored, no glows yet, your bars not read")
    -- Off by default; not on a Debuffs bar.
    Equal(tostring(B:CastGlow("buff", "Thorns")) .. " " .. tostring((B:SetCastGlow("debuff", "Moonfire", "Wrath"))),
        "nil false", "nothing kept at first; a Debuffs bar can't")
    -- Typed: kept, your bars read, a glow over each button holding Wrath.
    local ok, kept = B:SetCastGlow("buff", "Thorns", "  Wrath ")
    Equal(tostring(ok) .. " " .. tostring(kept) .. " " .. tostring(ns.CastGlows("buff").Thorns) .. " " .. tostring(K.read) .. " | "
        .. Glows("Thorns") .. " | " .. Glows("Clearcasting"), "true Wrath Wrath true | s-2,2 m-2,2 | ",
        "Wrath typed for Thorns: kept, your bars read, a glow over both buttons holding it; Clearcasting none")
    local piece = holder.pieces[1]
    Equal(tostring(Last(piece, "SetFrameStrata")) .. " " .. tostring(Last(piece, "EnableMouse")) .. " " .. #S[piece].points,
        "HIGH false 2", "each glow over the bars, taking no mouse, round its button by two corners")
    -- Seen only while the game shows the icon: the buff up.
    local button = Group("Thorns").button
    button:Hide()
    local down = tostring(InSight(piece))
    button:Show()
    Equal(down .. " " .. tostring(InSight(piece)), "false true", "hidden with the game's icon (buff down), shown with it (buff up)")
    -- The buttons themselves never touched.
    Equal(tostring(next(S[main].last)) .. " " .. #S[main].points .. " " .. tostring(next(S[main].scripts)),
        "nil 0 nil", "the bar button: nothing set on it, no anchor, no script")
    -- In a fight nothing is placed; once it's over, your bars as they are then.
    lockdown = true
    actionSlots[61] = nil
    ns.BuffBar:CastGlows(bar)
    local fighting = Glows("Thorns") .. " " .. tostring(bar.castPending)
    lockdown = false
    Fire("ACTIONBAR_SLOT_CHANGED")
    timers[#timers]()
    Equal(fighting .. " | " .. Glows("Thorns") .. " " .. tostring(bar.castPending), "s-2,2 m-2,2 true | m-2,2 nil",
        "in a fight: left as placed; after it, read again: the side bar's button no longer holds it, so no glow there")
    -- A button not in sight gets none.
    rawset(main, "IsVisible", function() return false end)
    ns.BuffBar:CastGlows(bar)
    local hidden = Glows("Thorns")
    rawset(main, "IsVisible", nil)
    ns.BuffBar:CastGlows(bar)
    Equal("[" .. hidden .. "] " .. Glows("Thorns"), "[] m-2,2", "a button not in sight: no glow; in sight again: its glow")
    -- Only show missing: no icon while it's up, so none; Only when missing the same.
    B:SetOption("buff", "onlyMissing", true)
    local missing = Glows("Thorns") .. " " .. tostring(B:CastGlowUsable("buff", "Thorns"))
    B:SetOption("buff", "onlyMissing", false)
    Equal(missing .. " | " .. Glows("Thorns"), " false | m-2,2", "Only show missing: none, and greyed; unticked: back")
    -- Over a reload: kept.
    local saved = ForeverEnhancedCooldownManagerDB
    Fresh()
    C_Spell.GetSpellName = function(id) if id == 5176 then return "Wrath" end return name0(id) end
    actionSlots[3] = { "spell", 5176 }
    _G.ActionButton3 = main
    ns = Load(saved)
    B, bar = ns.Bars, ns.Bars:Get("buff")
    Equal(tostring(B:CastGlow("buff", "Thorns")) .. " " .. Glows("Thorns"), "Wrath m-2,2", "after a reload: kept, its glow back")
    -- Emptied: cleared, its glows gone.
    local cleared = tostring((B:SetCastGlow("buff", "Thorns", "")))
    Equal(cleared .. " " .. tostring(B:CastGlow("buff", "Thorns")) .. " [" .. Glows("Thorns") .. "] " .. tostring(ns.ProfileLists().castGlow),
        "true nil [] nil", "emptied: cleared, its glows gone, nothing left in the profile")
    -- An ID the game doesn't know, or a name too long: turned away, saying why.
    local _, why = B:SetCastGlow("buff", "Thorns", "999999")
    local _, long = B:SetCastGlow("buff", "Thorns", ("x"):rep(61))
    Equal(why .. " | " .. long, "No spell has ID 999999. | Type a spell's name, like Overpower.", "a bad ID or name turned away")
    _G.ActionButton3, _G.MultiBarBottomLeftButton1 = nil, nil
    C_Spell.GetSpellName = name0
    Equal(#printed, 0, "no errors")
end)()

Equal(SecretMisuse[1], nil, "no secret misused anywhere")
print = _G.print
io.write("Aura container checks passed: " .. checks .. " assertions.\n")
