-- Run the actual addon files against a mock game for what happens around
-- the player's clicks: Use my bars unticked while a layout matched the
-- Personal Resource Display to your rows, a bar or the /ccm debug box still
-- being dragged as the game closes its windows (Escape, a loading screen,
-- death), a bar held through a bag or spell change, a rebuild or a fight
-- ending, What's new or the first-install welcome after a reload or
-- logout before they showed, and combo points staying up with the display
-- switched off (a reload too). The mock game is a copy of
-- Tools/TestBars.lua's: Tools/TestMockSync.mjs checks the two match, and
-- with --write copies it across. Tools/TestBars.lua is near the mock game's
-- memory limit, so these run here.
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

-- Lifecycle: the game around it ------------------------------------------------------------------
-- Blizzard's Personal Resource Display, as in Tools/TestBars.lua: where its
-- parts are, its width from Blizzard's own Bar Width setting, and keys the
-- addon only ever reads.

function Proto:GetRect()
    local r = S[self].rect
    if r then return r[1], r[2], r[3], r[4] end
end
local function Display()
    local prd = Blizzard(New("Frame"), "PersonalResourceDisplayFrame")
    S[prd].rect = { 400, 300, 200, 20 }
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
    getmetatable(prd).__newindex = function(_, key) error("wrote key " .. tostring(key) .. " on Blizzard's display", 2) end
    _G.PersonalResourceDisplayFrame = prd
    return prd
end
-- A fresh game with nothing of the addon's left on screen from the last.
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
-- The same settings, after a reload or the next login.
local function Reload()
    local saved = ForeverEnhancedCooldownManagerDB
    Environment(true)
    _G.FECMFrame, _G.FECMTour, _G.FECMNotes, _G.FECMDebugFrame = nil, nil, nil, nil
    return Load(saved)
end
local function RunTimers()
    for _, timer in ipairs(timers) do timer() end
end

-- Use my bars unticked: the display gets Blizzard's width back ---------------------------------------

do
    Fresh()
    local prd = Display()
    local ns = Load({ useBars = true, prdSkin = false })
    local B, L = ns.Bars, ns.Layout
    for _, name in ipairs({ "Moonfire", "Wrath", "Overpower" }) do B:Assign(name, "cd") end
    L:Apply("wide")
    local function Widths()
        return string.format("%g %g %g", S[prd].width, S[prd.HealthBarsContainer].width, S[prd.PowerBar].width)
    end
    local wide = string.format("%g", L:MatchWidth() or 0)
    Equal(tostring(L:Active()) .. " " .. tostring(tonumber(wide) > 200) .. " " .. Widths(), "true true " .. wide .. " " .. wide .. " " .. wide,
        "Wide: the display as wide as the widest row")
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("general")
    w.useBars:Click()
    Equal(tostring(B:Enabled()) .. " " .. tostring(L:Active()) .. " " .. Widths(), "false false 200 200 200",
        "Use my bars unticked on the General page: the display gets Blizzard's width back at once")
    w.useBars:Click()
    Equal(tostring(L:Active()) .. " " .. Widths(), "true " .. wide .. " " .. wide .. " " .. wide, "ticked again: matched to the rows again")
    -- In a fight the display's width waits for it to end, as always.
    lockdown = true
    w.useBars:Click()
    Equal(Widths(), wide .. " " .. wide .. " " .. wide, "unticked in a fight: the width waits")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Widths(), "200 200 200", "and is Blizzard's once the fight is over")
    -- No layout, so nothing matched: turning the bars on and off never
    -- touches the display's width.
    w.useBars:Click()
    L:TurnOff()
    S[prd].width = 150
    w.useBars:Click()
    w.useBars:Click()
    Equal(tostring(L:Active()) .. string.format(" %g", S[prd].width), "false 150", "bars turned off and on with no layout: untouched")
    w:Hide()
    Equal(#printed, 0, "no errors")
end

-- A bar or the debug box let go when the game closes its windows mid-drag -------------------------

do
    Fresh()
    local ns = Load({ useBars = true })
    local B, L = ns.Bars, ns.Layout
    for _, name in ipairs({ "Moonfire", "Wrath" }) do B:Assign(name, "cd") end
    -- The hidden debug box is let go as Escape closes it.
    SlashCmdList.FECM("debug")
    local box = FECMDebugFrame
    S[box].last.StopMovingOrSizing = nil
    S[box].scripts.OnDragStart(box)
    CloseSpecialWindows()
    Equal(tostring(S[box].shown) .. " " .. tostring(S[box].last.StopMovingOrSizing ~= nil), "false true",
        "the debug box closed mid-drag stops moving")
    B:SetAura("buff", "Thorns", true)
    -- Picks a bar up off its mover, as the mouse does, then moves it here.
    -- While the game is moving it, the addon anchoring it anywhere else
    -- could be the spot the game leaves it at as it's let go: noted.
    local function PickUp(key, x, y)
        local bar = B:Get(key)
        local s = S[bar]
        s.last.StartMoving, s.last.StopMovingOrSizing, s.placedWhileMoving = nil, nil, nil
        rawset(bar, "StartMoving", function(self) S[self].moving, S[self].last.StartMoving = true, {} end)
        rawset(bar, "StopMovingOrSizing", function(self) S[self].moving, S[self].last.StopMovingOrSizing = nil, {} end)
        rawset(bar, "ClearAllPoints", function(self)
            if S[self].moving then S[self].placedWhileMoving = true end
            S[self].points = {}
        end)
        S[bar.mover].scripts.OnDragStart(bar.mover)
        s.cx, s.cy = x, y
        return bar
    end
    SlashCmdList.FECM("")
    local w = FECMFrame
    B:SetUnlocked(true)
    local bar = PickUp("cd", 450, 350)
    Equal(tostring(bar.dragging) .. " " .. tostring(S[bar].last.StartMoving ~= nil) .. " " .. tostring(ns.BarData("cd").x),
        "true true nil", "unlocked: a bar picked up follows the cursor, from its first spot")
    -- Escape (or a loading screen, or death) closes the window, which locks the bars.
    CloseSpecialWindows()
    Equal(tostring(S[w].shown) .. " " .. tostring(B:IsUnlocked()) .. " " .. tostring(S[bar.mover].shown), "false false false",
        "Escape mid-drag: the window closes and the bars lock")
    Equal(tostring(bar.dragging) .. " " .. tostring(S[bar].last.StopMovingOrSizing ~= nil), "nil true",
        "the bar being dragged is let go, not left on the cursor")
    Equal(S[bar].placedWhileMoving, nil, "let go before the bars are laid out again as they lock, so it stays where the mouse left it")
    Equal(ns.BarData("cd").x ~= nil and ns.BarData("cd").y ~= nil, true, "and kept where it was let go")
    -- The game's own let go, should it still come: nothing more happens.
    S[bar].last.StopMovingOrSizing = nil
    S[bar.mover].scripts.OnDragStop(bar.mover)
    Equal(S[bar].last.StopMovingOrSizing, nil, "a late let go does nothing more")
    -- Locked from the Layout page mid-drag: the Buffs bar too.
    w:Show()
    B:SetUnlocked(true)
    local buffs = PickUp("buff", 520, 300)
    Equal(buffs.dragging, true, "the Buffs bar picked up")
    B:SetUnlocked(false)
    Equal(tostring(buffs.dragging) .. " " .. tostring(S[buffs].last.StopMovingOrSizing ~= nil) .. " " .. tostring(ns.BarData("buff").x ~= nil),
        "nil true true", "locked mid-drag: let go and kept")
    -- Its mover hidden any other way mid-drag (the interface hidden, say):
    -- let go all the same.
    B:SetUnlocked(true)
    bar = PickUp("cd", 430, 360)
    bar.mover:Hide()
    Equal(tostring(bar.dragging) .. " " .. tostring(S[bar].last.StopMovingOrSizing ~= nil), "nil true",
        "its mover hidden any other way mid-drag: let go too")
    B:SetUnlocked(false)
    -- Nothing held: locking changes nothing, and a layout stays.
    L:Apply("pyramid")
    B:SetUnlocked(true)
    S[bar].last.StopMovingOrSizing = nil
    B:SetUnlocked(false)
    Equal(tostring(L:Active()) .. " " .. tostring(S[bar].last.StopMovingOrSizing), "true nil", "locking with nothing held leaves the bars and layout be")
    Equal(#printed, 0, "no errors")
end

-- A bar held through a bag or spell change stays on the cursor ----------------------------------

do
    Fresh()
    bagItems = { { itemID = 118, hyperlink = "|cffffffff|Hitem:118|h[Minor Healing Potion]|h|r", iconFileID = 888 } }
    itemCount[118] = 3
    local ns = Load({ useBars = true, notesSeen = "dev" })
    local B, L = ns.Bars, ns.Layout
    B:Assign("Moonfire", "cd")
    B:Assign("item:118", "cd")
    SlashCmdList.FECM("")
    B:SetUnlocked(true)
    local bar, data = B:Get("cd"), ns.BarData("cd")
    local s = S[bar]
    -- The game carrying a bar: from where it sits, under the cursor till the
    -- mouse lets go. Anchored anywhere while it's carried, it goes back to
    -- that spot and stays there, off the cursor (snapped).
    rawset(bar, "StartMoving", function() s.moving, s.snapped, s.home = true, false, { s.cx, s.cy } end)
    rawset(bar, "StopMovingOrSizing", function() s.moving = nil end)
    rawset(bar, "ClearAllPoints", function()
        if s.moving then s.snapped, s.cx, s.cy = true, s.home[1], s.home[2] end
        s.points = {}
    end)
    local function Cursor(x, y)
        if s.moving and not s.snapped then s.cx, s.cy = x, y end
    end
    local function PickUp() S[bar.mover].scripts.OnDragStart(bar.mover) end
    local function LetGo() S[bar.mover].scripts.OnDragStop(bar.mover) end
    -- An event, then the next frame for the timers it queued: each runs now, once.
    local function Settle(event)
        local from = #timers
        Fire(event)
        for i = from + 1, #timers do timers[i]() end
    end
    local function Spot() return string.format("%s %s %s", tostring(data.x), tostring(data.y), tostring(data.point)) end
    local function Held() return tostring(bar.dragging) .. " " .. tostring(s.moving) .. " " .. tostring(s.snapped) end
    s.cx, s.cy = 500, 160 -- where it sits, above the action bar
    -- A plain drag, nothing else happening: where it lands.
    PickUp()
    Cursor(450, 350)
    LetGo()
    local dropped = Spot()
    Equal(Held() .. " " .. tostring(data.x ~= nil), "nil nil false true", "a plain drag: let go and kept where the mouse left it")
    PickUp()
    Cursor(560, 300)
    LetGo()
    Equal(Spot() ~= dropped, true, "dragged somewhere else")
    -- The same drag again, with the game busy while it's held.
    PickUp()
    Cursor(520, 320)
    itemCount[118] = 5
    Settle("BAG_UPDATE_DELAYED")
    Equal(Held(), "true true false", "a bag change while a bar is held: still on the cursor")
    Equal(S[bar.icons[2].count].text, 5, "its icons still change: the potion's new count")
    Cursor(480, 340)
    Book(true)
    Settle("SPELLS_CHANGED")
    Equal(Held(), "true true false", "a rank learned while it's held: still on the cursor")
    Equal(bar.icons[1].spellID, 8925, "its icons still change: Moonfire's new rank")
    B:Rebuild()
    Equal(Held(), "true true false", "the bars rebuilt (a change of yours) while it's held: still on the cursor")
    -- Held through a fight that used the last potion: the bars make room
    -- again as it ends.
    lockdown = true
    Fire("PLAYER_REGEN_DISABLED")
    itemCount[118] = 0
    lockdown = false
    Settle("PLAYER_REGEN_ENABLED")
    Equal(Held(), "true true false", "a fight ending while it's held: still on the cursor")
    Cursor(450, 350)
    LetGo()
    Equal(Held() .. " " .. Spot(), "nil nil false " .. dropped, "let go: it lands where the mouse left it, as a plain drag does")
    -- In a layout: a plain drag takes it out of the layout, where the mouse
    -- left it; held through a rebuild (which stacks the layout again), the same.
    L:Apply("pyramid")
    s.cx, s.cy = 300, 200 -- where the layout put it
    PickUp()
    Cursor(450, 350)
    LetGo()
    dropped = Spot()
    Equal(tostring(L:Active()) .. " " .. tostring(data.x ~= nil), "false true", "a plain drag out of a layout: kept where the mouse left it")
    L:Apply("pyramid")
    s.cx, s.cy = 300, 200 -- where the layout put it
    PickUp()
    Settle("SPELLS_CHANGED")
    B:Rebuild()
    Equal(Held(), "true true false", "held in a layout through a spell change and a rebuild: still on the cursor")
    Cursor(450, 350)
    LetGo()
    Equal(tostring(L:Active()) .. " " .. Spot(), "false " .. dropped, "let go: out of the layout, where the mouse left it, as a plain drag does")
    Equal(#printed, 0, "no errors")
end

-- What's new and the welcome stay due until they show ------------------------------------------------

do
    -- An update: What's new is due a moment after login, never in a fight.
    Fresh()
    local ns = Load({ useBars = true, notesSeen = "0.9.0" })
    Equal(ns.Version() .. " " .. ns.NotesSeen() .. " " .. tostring(FECMNotes), "dev 0.9.0 nil", "an update: What's new due, not noted yet")
    -- A reload or logout before it shows: still due.
    ns = Reload()
    Equal(ns.NotesSeen(), "0.9.0", "a reload before it shows keeps it due")
    -- Still in a fight when it would show, then a logout: still due.
    lockdown = true
    RunTimers()
    Equal(FECMNotes == nil and ns.NotesSeen(), "0.9.0", "waiting for the fight to end: still due")
    lockdown = false
    ns = Reload()
    RunTimers()
    local notes = FECMNotes
    Equal(tostring(notes ~= nil and S[notes].shown) .. " " .. ns.NotesSeen() .. " " .. tostring(notes and notes.seen),
        "true dev 0.9.0", "then it shows, noted as it does, its tour taking in everything since the version seen before")
    ns = Reload()
    RunTimers()
    Equal(FECMNotes, nil, "once per version")

    -- A first install: the welcome, kept over a reload before it shows, when
    -- the settings file isn't empty any more.
    Fresh()
    ns = Load(nil)
    local db = ForeverEnhancedCooldownManagerDB
    Equal(tostring(ns.firstInstall) .. " " .. tostring(ns.NotesSeen()) .. " " .. tostring(db.welcomeDue), "true nil true",
        "a first install: the welcome due, nothing noted yet")
    ns = Reload()
    Equal(tostring(ns.firstInstall) .. " " .. tostring(ns.WelcomeDue()), "false true", "reloaded before it showed: still due")
    RunTimers()
    local box = FECMTour
    Equal(tostring(box ~= nil and S[box].shown and S[box.title].text) .. " " .. tostring(FECMNotes == nil), "WELCOME true",
        "then the welcome shows, not What's new")
    Equal(ns.NotesSeen() .. " " .. tostring(db.welcomeDue), "dev nil", "noted as it shows")
    box.skip:Click()
    ns = Reload()
    RunTimers()
    Equal(FECMFrame == nil and FECMTour == nil and FECMNotes == nil, true, "the welcome only comes once")
    -- Anything but true saved for it: no welcome is due, and it's cleared.
    Fresh()
    ns = Load({ useBars = true, notesSeen = "dev", welcomeDue = "yes" })
    RunTimers()
    Equal(tostring(ForeverEnhancedCooldownManagerDB.welcomeDue) .. " " .. tostring(FECMTour == nil), "nil true",
        "a bad saved value: cleared, no welcome")
    Equal(#printed, 0, "no errors")
end

-- Combo points with the display switched off (Squirt's yes, 19 Nov 2026) --------------------------------------
-- For setups of icons only: with Combo points ticked, a cat druid's (or a
-- rogue's) stay up while the display is off. The addon's own row moves onto
-- the screen in the display's spot, as wide as it and as tall as their
-- height, your cast bar just under it and a layout's rows round it; back on,
-- it goes back onto the display. Unticked, or a druid out of cat form, the
-- rows close up where the display was, as before. After a reload with the
-- display off (Blizzard hasn't loaded it) they're up from the start; with the
-- display never seen, where your cast bar goes on its own. The display here
-- runs 400 to 600 across, its middle 90 under the screen's; the restyle's
-- 1px edge goes round it (202 by 22).

do
    local function At(frame)
        local p = S[frame].points[1]
        return p and string.format("%s %g %g", p[1], p[4], p[5]) or "none"
    end
    local function G(n) return string.format("%g", n) end
    local function Size(frame) return G(S[frame].width) .. "x" .. G(S[frame].height) end
    local power = 3 -- your power: 3 energy (cat form), 0 mana (caster form)
    _G.UnitPowerType = function() return power end
    Fresh()
    local prd = Display()
    local ns = Load({ useBars = true, prdCombo = true, castBar = true })
    local B, L, R, C = ns.Bars, ns.Layout, ns.Resource, ns.CastBar
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "util")
    L:Apply("pyramid")
    local row = R.combo
    -- Cooldowns over the display, your cast bar and Utility under it.
    local function Stack() return At(B:Get("cd")) .. " | " .. At(C.row) .. " | " .. At(B:Get("util")) end
    local function Home() return S[row].parent == prd and "display" or S[row].parent == UIParent and "screen" or "elsewhere" end
    local ON = "BOTTOM 0 -79 | TOP 0 -105 | TOP 0 -123"
    Equal(table.concat({ Home(), tostring(S[row].shown), At(row), tostring(R:ComboRow() == row), tostring(R:AwayRoom()), Stack() }, " "),
        "display true TOPLEFT 0 -4 true nil " .. ON, "the display on: the row under its power bar, as before")

    -- Switched off in Options: onto the screen in the display's spot, 200 by
    -- its 8 (the power bar's height), at the top of its room; Cooldowns on
    -- it, the cast bar under it as under the display (4 apart), Utility under that.
    prdOn = false
    Fire("CVAR_UPDATE", "nameplateShowSelf", "0")
    local OFF = "BOTTOM 0 -85 | TOP 0 -99 | TOP 0 -117"
    Equal(table.concat({ Home(), tostring(S[row].shown), At(row), Size(row), tostring(R:ComboRow()),
        tostring(R:AwayRoom()), G(L:Display().height), Stack() }, " "), "screen true TOP 0 -86 200x8 nil 8 10 " .. OFF,
        "switched off: the row on the screen in the display's spot, the cast bar under it, the rows round it")
    Equal(G(S[C.row].width) .. " " .. tostring(S[row].points[1][2] == UIParent), "200 true", "as wide as your cast bar under it")
    -- Only a change stacks again: nothing new, or points coming in, never;
    -- the same switch again, its own stack only.
    local stacks, Stack0 = 0, L.Stack
    L.Stack = function(self, ...)
        stacks = stacks + 1
        return Stack0(self, ...)
    end
    R:Apply()
    Fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    local quiet = stacks
    Fire("CVAR_UPDATE", "nameplateShowSelf", "0")
    Equal(quiet .. " " .. stacks .. " " .. Stack(), "0 1 " .. OFF, "nothing new: no stack; the switch again: its own stack only")
    L.Stack = Stack0
    -- Unticked: the rows close up where the display was, as before.
    ns.Set("prdCombo", false)
    R:Apply()
    local CLOSED = "BOTTOM 0 -90 | TOP 0 -90 | TOP 0 -108"
    Equal(tostring(S[row].shown) .. " " .. tostring(R:AwayRoom()) .. " " .. G(L:Display().height) .. " " .. Stack(), "false nil 0 " .. CLOSED,
        "unticked: no row, the rows close up as before")
    ns.Set("prdCombo", true)
    R:Apply()
    Equal(tostring(S[row].shown) .. " " .. Stack(), "true " .. OFF, "ticked again: back in the display's spot")
    -- A druid out of cat form: as before; back in it, up again.
    power = 0
    Fire("UPDATE_SHAPESHIFT_FORM")
    local caster = tostring(S[row].shown) .. " " .. Stack()
    power = 3
    Fire("UPDATE_SHAPESHIFT_FORM")
    Equal(caster .. " | " .. tostring(S[row].shown) .. " " .. Stack(), "false " .. CLOSED .. " | true " .. OFF,
        "out of cat form: the rows close up as before; in it again: the row back")
    -- In a fight your power can be secret: the row stays as it was, and your
    -- points go to it as they are, never read.
    power = SECRET
    lockdown = true
    Fire("UNIT_DISPLAYPOWER", "player")
    _G.UnitPower = function() return SECRET end
    Fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    Equal(tostring(S[row].shown) .. " " .. tostring(IsSecret(Last(row.segments[1], "SetValue"))) .. " " .. Stack(), "true true " .. OFF,
        "a secret power type in a fight: the row stays, your secret points handed straight on")
    _G.UnitPower = function() return 0 end
    power = 3
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")

    -- Back on: onto the display again, the rows round it as at first.
    prdOn = true
    Fire("CVAR_UPDATE", "nameplateShowSelf", "1")
    Equal(table.concat({ Home(), tostring(S[row].shown), At(row), tostring(R:ComboRow() == row), tostring(R:AwayRoom()), Stack() }, " "),
        "display true TOPLEFT 0 -4 true nil " .. ON, "switched on again: back under the display's power bar")
    -- Edit Mode's Visibility set to Hidden (read, never changed): the same as
    -- switched off; Always: back.
    Enum.PersonalResourceDisplayVisibleSetting = { Always = 0, InCombat = 1, Hidden = 2 }
    rawset(prd, "visibleSetting", 2)
    prd:Hide()
    local hidden = Home() .. " " .. At(row) .. " " .. Stack()
    rawset(prd, "visibleSetting", 0)
    prd:Show()
    Equal(hidden .. " | " .. Home() .. " " .. Stack(), "screen TOP 0 -86 " .. OFF .. " | display " .. ON,
        "Edit Mode's Hidden: on the screen, then back on the display with Always")
    Enum.PersonalResourceDisplayVisibleSetting = nil

    -- A reload with the display off: Blizzard hasn't loaded it, and the row
    -- is up from the start where the display was last seen.
    prdOn = false
    _G.PersonalResourceDisplayFrame = nil
    ns = Reload()
    RunTimers()
    B, L, R, C = ns.Bars, ns.Layout, ns.Resource, ns.CastBar
    row = R.combo
    Equal(table.concat({ tostring(row ~= nil and S[row].parent == UIParent), tostring(S[row].shown), At(row),
        Size(row), Stack() }, " "), "true true TOP 0 -86 216x8 " .. OFF,
        "after a reload with the display off: up from the start, in its spot, as wide as your widest row (Match)")
    -- Not loaded, the game can't measure it: the row and your cast bar are as
    -- wide as the display is given, so they keep up with your rows as they
    -- widen; your own width with Match unticked; neither, as last seen.
    local function Wide() return G(S[row].width) .. " " .. G(S[C.row].width) .. " " .. G(L:MatchWidth() or 0) end
    local per = ns.BarData("cd").perRow
    B:SetOption("cd", "perRow", per + 2)
    local wider = Wide()
    ns.Set("prdMatch", false)
    ns.Set("prdOwnWidth", true)
    ns.Set("prdWidth", 250)
    L:Stack()
    local own = Wide()
    ns.Set("prdOwnWidth", false)
    L:Stack()
    Equal(wider .. " | " .. own .. " | " .. Wide() .. " | " .. Stack(), "288 288 288 | 250 250 0 | 200 200 0 | " .. OFF,
        "not loaded: the row and cast bar follow a widened row, then your own width, then as last seen")
    ns.Set("prdMatch", true)
    B:SetOption("cd", "perRow", per)
    -- The window says so: the Look page still lists Combo points to colour
    -- (the display's own bars wait for it to load), and the Layout page's
    -- line and its tick's note say they stay in its spot.
    SlashCmdList.FECM("")
    local w = FECMFrame
    w:Select("look")
    local listed = {}
    for _, each in ipairs(w.eachRows) do
        if S[each].shown then listed[#listed + 1] = S[each.name].text end
    end
    w:Select("layout")
    local lp = w.pages.layout
    Equal(tostring(listed[1]) .. " | " .. S[lp.status].text .. " | " .. lp.shown.hint(lp.shown), "Combo points | "
        .. "Your rows close up round your combo points. | Blizzard's display, as in Options > Combat. Off, your rows close up and"
        .. " combo points stay put.", "the window: Combo points to colour, and the Layout page says they stay up")
    w:Hide()
    -- Switched on: Blizzard loads the display, and the row goes onto it.
    prdOn = true
    prd = Display()
    Fire("ADDON_LOADED", "Blizzard_PersonalResourceDisplay")
    RunTimers()
    Equal(Home() .. " " .. At(row) .. " " .. tostring(R:AwayRoom()) .. " " .. Stack(), "display TOPLEFT 0 -4 nil " .. ON,
        "switched on after it: onto the display as Blizzard loads it")

    -- Never seen (a first login with the display off): where your cast bar
    -- goes on its own, 150 under the middle, the cast bar under it; with a
    -- layout, the rows round it there. Nothing at the middle of the screen.
    Fresh()
    _G.PersonalResourceDisplayFrame = nil
    prdOn = false
    ns = Load({ useBars = true, prdCombo = true, castBar = true })
    B, L, R, C = ns.Bars, ns.Layout, ns.Resource, ns.CastBar
    row = R.combo
    local alone = At(row) .. " " .. Size(row) .. " " .. At(C.row)
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "util")
    L:Apply("pyramid")
    Equal(alone .. " | " .. At(row) .. " " .. G(S[row].width) .. " " .. Stack(), "TOP 0 -146 200x8 TOP 0 -158 | TOP 0 -146 216 BOTTOM 0 -146"
        .. " | TOP 0 -158 | TOP 0 -176", "never seen: under the middle with your cast bar under it; with a layout, the rows round it")
    -- A rogue's the same; another class: none made, nothing changes.
    Fresh()
    _G.UnitClass = function() return "Rogue", "ROGUE" end
    ns = Load({ useBars = true, prdCombo = true, castBar = true })
    local rogue = ns.Resource.combo
    Equal(tostring(rogue ~= nil and S[rogue].shown) .. " " .. At(rogue), "true TOP 0 -146", "a rogue's the same")
    Fresh()
    _G.UnitClass = function() return "Mage", "MAGE" end
    ns = Load({ useBars = true, prdCombo = true, castBar = true })
    Equal(tostring(ns.Resource.combo) .. " " .. tostring(ns.Resource:AwayRoom()) .. " " .. At(ns.CastBar.row), "nil nil TOP 0 -150",
        "a mage: no row, the cast bar where it always went")
    Equal(#printed, 0, "no errors")
    prdOn = true
    _G.UnitPowerType = nil
    _G.PersonalResourceDisplayFrame = nil
end

-- Vertical power bar and combo points (a player's idea, 2 Dec 2026) ----------------------------------------
-- Off unless ticked: nothing made, nothing heard. Ticked, the power bar is
-- the addon's own (Blizzard's display is never turned, sized or written on),
-- filling from the bottom, handed your power and its most as they come,
-- never read; it stands on the side picked, as tall as your stacked bars,
-- its 1px edge flush against theirs (the layout's gap apart once there is
-- one), on the display so it fades with it. Combo points ticked Vertical
-- stand as a column on their side, the first point at the bottom, no
-- longer under the display (the rows below close up); on the power bar's
-- side, further out. Display off: both on the screen. Unticked: gone, and
-- the rows as before. The display here runs 400 to 600 across, its top 80
-- under the screen's middle, the restyle's 1px edge round it (202 wide);
-- the combo points' row under it takes Utility down to 113 under the
-- middle. Stood up, the display ends 101 under, so the bars (Cooldowns, one
-- icon of 36, over it, Utility under it) run from 43 to 137 under the
-- middle, 101 either side of it.

do
    local function At(frame)
        local p = S[frame].points[1]
        return p and string.format("%s %s %s %g %g", p[1], p[2] == UIParent and "UIParent" or p[2] == nil and "nil" or "other",
            tostring(p[3]), p[4], p[5]) or "none"
    end
    local function G(n) return string.format("%g", n) end
    local function Size(frame) return G(S[frame].width) .. "x" .. G(S[frame].height) end
    local power = 3 -- energy (cat form)
    _G.UnitPowerType = function() return power, power == 3 and "ENERGY" or "MANA" end
    Fresh()
    _G.UnitPowerMax = function() return 100 end
    local prd = Display()
    local ns = Load({ useBars = true, prdCombo = true })
    local B, L, R = ns.Bars, ns.Layout, ns.Resource
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "util")
    local row = R.combo
    S[row].rect = { 400, 288, 200, 8 } -- under the power bar, Blizzard's padding apart, while it's a row
    L:Apply("pyramid")
    local function Util() return string.format("%g", S[B:Get("util")].points[1][5]) end
    -- What the vertical power bar hears (a frame of Resource.lua's with no
    -- parent; not the combo points' or energy bar's, which hear your form).
    local function Hears()
        local list = {}
        for _, frame in ipairs(frames) do
            local script, events = S[frame].scripts.OnEvent, S[frame].events
            if script and S[frame].parent == nil and debug.getinfo(script, "S").source == "@Resource.lua"
                and not events.UPDATE_SHAPESHIFT_FORM then
                for event in pairs(events) do list[#list + 1] = event end
            end
        end
        table.sort(list)
        return "[" .. table.concat(list, " ") .. "]"
    end
    local comboHears = Hears()
    Equal(table.concat({ tostring(R.vertical), tostring(ns.Get("prdVertical")), tostring(ns.Get("prdComboColumn")),
        ns.Get("prdVertSide"), ns.Get("prdComboSide"), ns.Get("prdVertWidth"), tostring(R:ComboRow() == row), Util(), comboHears }, " "),
        "nil false false left right 10 true -113 []", "off by default: no power bar made, the combo points under the display as before")

    -- Ticked: the addon's own bar, filling from the bottom, left of your bars,
    -- on the display, as tall as your bars inside their edges.
    ns.Set("prdVertical", true)
    R:Apply()
    local vert = R.vertical
    Equal(table.concat({ tostring(vert ~= nil and S[vert].shown), tostring(S[vert].parent == prd), tostring(Last(vert, "SetOrientation")),
        At(vert), Size(vert), Hears() }, " "),
        "true true VERTICAL TOPRIGHT UIParent CENTER -102 -44 10x104 [PLAYER_ENTERING_WORLD UNIT_DISPLAYPOWER"
        .. " UNIT_MAXPOWER UNIT_POWER_FREQUENT]",
        "ticked: its own bar, upright, on the display, left of your bars, edge to edge, as tall as them (the combo points' row"
        .. " under the display too); hearing your power")
    -- Your power is secret: handed to the bar as it comes, never read; the game fills it.
    local now, most = SecretNumber(30), SecretNumber(120)
    local UnitPower0, UnitPowerMax0 = _G.UnitPower, _G.UnitPowerMax
    _G.UnitPower = function(_, kind) return kind == 3 and now or 0 end
    _G.UnitPowerMax = function(_, kind) return kind == 3 and most or 0 end
    Fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
    local fill = S[vert:GetStatusBarTexture()]
    Equal(table.concat({ tostring(rawequal(Last(vert, "SetValue"), now)), tostring(Last(vert, "SetMinMaxValues", 1)),
        tostring(rawequal(Last(vert, "SetMinMaxValues", 2), most)), G(fill.width), G(fill.height) }, " "), "true 0 true 10 26",
        "your secret power and its most handed straight on: the game fills a quarter of it from the bottom")
    _G.UnitPower, _G.UnitPowerMax = UnitPower0, UnitPowerMax0
    -- Right of your bars; wider.
    ns.Set("prdVertSide", "right")
    ns.Set("prdVertWidth", 16)
    R:Apply()
    Equal(At(vert) .. " " .. Size(vert), "TOPLEFT UIParent CENTER 102 -44 16x104", "on the right, 16 wide")
    -- Height (Squirt, 3 Dec 2026: choose how big it is): a share of your
    -- bars' height, still level with their top.
    ns.Set("prdVertHeight", 50)
    R:Apply()
    local half = At(vert) .. " " .. Size(vert)
    ns.Set("prdVertHeight", 100)
    R:Apply()
    Equal(half .. " | " .. Size(vert), "TOPLEFT UIParent CENTER 102 -44 16x52 | 16x104", "Height 50%: half as tall from your bars' top; 100%: full again")
    -- Hide the flat bar (Squirt, 3 Dec 2026): the display's own power bar
    -- invisible by its alpha alone while ticked with the vertical bar on, and
    -- put back after; never hidden, never Edit Mode's setting.
    local flat = prd.PowerBar
    local function Alpha() return tostring(S[flat].alpha) end
    local before = Alpha()
    ns.Set("prdHideFlat", true)
    R:Apply()
    local hidden = Alpha() .. " " .. tostring(S[flat].shown)
    ns.Set("prdVertical", false)
    R:Apply()
    local verticalOff = Alpha()
    ns.Set("prdVertical", true)
    R:Apply()
    local again = Alpha()
    ns.Set("prdHideFlat", false)
    R:Apply()
    Equal(table.concat({ before, hidden, verticalOff, again, Alpha() }, " | "),
        "1 | 0 true | 1 | 0 | 1",
        "untouched until ticked; ticked: invisible but still shown; the vertical bar off or the tick off: back")

    -- Combo points Vertical: a column right of your bars, further out than
    -- the power bar on that side, the first point at the bottom; no longer
    -- under the display, so Utility moves up to it.
    ns.Set("prdComboColumn", true)
    R:Apply()
    local segs = row.segments
    local function Seg(i) local p = S[segs[i]].points[1]; return p[1] .. " " .. G(p[5]) .. " " .. G(S[segs[i]].height) end
    Equal(table.concat({ tostring(S[row].shown), tostring(S[row].parent == prd), tostring(R:ComboRow()), At(row), Size(row),
        tostring(Last(segs[1], "SetOrientation")), Seg(1), Seg(2), Seg(5), Util() }, " "),
        "true true nil TOPLEFT UIParent CENTER 120 -44 8x92 VERTICAL BOTTOMLEFT 0 16 BOTTOMLEFT 19 16 BOTTOMLEFT 76 16 -101",
        "a column past the power bar on the right, edge to edge, 8 wide (the power bar's height), five points from the bottom up")
    -- Your points: handed to each as they come; the first two fill.
    _G.UnitPower = function(_, kind) return kind == 4 and 2 or 0 end
    Fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    local values = {}
    for i, bar in ipairs(segs) do values[i] = G(S[S[bar].barTexture].height) end
    Equal(table.concat(values, " "), "16 16 0 0 0", "two points: the bottom two full, the rest empty")
    _G.UnitPower = function(_, kind) return kind == 4 and 4 or 0 end
    Fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    values = {}
    for i, bar in ipairs(segs) do values[i] = G(S[S[bar].barTexture].height) end
    Equal(table.concat(values, " "), "16 16 16 16 0", "four: all but the top one")
    _G.UnitPower = UnitPower0
    -- On the left: the power bar's on the right, so the column's flush with your bars there.
    ns.Set("prdComboSide", "left")
    R:Apply()
    Equal(At(row), "TOPRIGHT UIParent CENTER -102 -44", "on the left, flush with your bars")
    -- The layout's space between rows keeps them apart too.
    L:SetGap(4)
    Equal(At(vert) .. " | " .. At(row) .. " " .. Size(row), "TOPLEFT UIParent CENTER 106 -40 | TOPRIGHT UIParent CENTER -106 -40 8x100",
        "a gap of 4: both 4 further out, and as tall as your bars now are")
    L:SetGap(0)
    -- Both on one side: the power bar nearest.
    ns.Set("prdComboSide", "right")
    ns.Set("prdVertSide", "right")
    R:Apply()
    Equal(At(vert) .. " | " .. At(row), "TOPLEFT UIParent CENTER 102 -44 | TOPLEFT UIParent CENTER 120 -44", "one side: the power bar nearest")

    -- Display switched off: both on the screen beside your bars.
    prdOn = false
    Fire("CVAR_UPDATE", "nameplateShowSelf", "0")
    local away = tostring(S[vert].parent == UIParent) .. " " .. tostring(S[row].parent == UIParent) .. " " .. tostring(S[vert].shown)
        .. " " .. tostring(S[row].shown) .. " " .. tostring(R:AwayRoom())
    prdOn = true
    Fire("CVAR_UPDATE", "nameplateShowSelf", "1")
    Equal(away .. " | " .. tostring(S[vert].parent == prd) .. " " .. tostring(S[row].parent == prd), "true true true true nil | true true",
        "display off: both on the screen (the combo points take no room in its spot); back on: both on it again")

    -- Unticked: gone, nothing heard; the combo points back under the display.
    ns.Set("prdVertical", false)
    ns.Set("prdComboColumn", false)
    R:Apply()
    Equal(table.concat({ tostring(S[vert].shown), tostring(R:ComboRow() == row), tostring(Last(segs[1], "SetOrientation")), At(row),
        Hears(), Util(), #printed }, " "), "false true HORIZONTAL TOPLEFT other BOTTOMLEFT 0 -4 " .. comboHears .. " -113 0",
        "unticked: the power bar gone and deaf, the combo points a row under the display again")
    Equal(#printed, 0, "no errors")
    _G.UnitPowerType = nil
    _G.PersonalResourceDisplayFrame = nil
end

-- Hide when: each tick, Any or All, back in a fight, off unless ticked ----------------------------
-- A player's idea: out of combat a bar also hides while you're mounted, on a
-- flight path, resting, in a stance or form (any, or those picked) or have no
-- target, whichever are ticked on its page: as soon as any is so, or only
-- while all are. It's Hide out of combat's own hiding, so the bar comes back
-- as that does: in a fight, with an enemy targeted (unless Stay hidden with
-- an enemy targeted), unlocked and in Edit Mode. What each tick follows is
-- heard only while a bar you have is ticked for it. The Buffs and Debuffs
-- bars go right out (see-through) as they always do, never shown or hidden
-- in a fight. A secret answer counts as not so.

do
    Fresh()
    local mounted, flying, resting = false, false, false
    _G.IsMounted = function() return Typed("boolean", mounted) end
    _G.UnitOnTaxi = function(unit) assert(unit == "player", "your own flight"); return Typed("boolean", flying) end
    _G.IsResting = function() return Typed("boolean", resting) end
    local ns = Load({ useBars = true })
    local B = ns.Bars
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "util")
    local cd, util, driver = B:Get("cd"), B:Get("util"), B.driver
    target, hostile = false, true
    local function Seen() return tostring(InSight(cd)) .. " " .. tostring(InSight(util)) end
    local function Heard()
        local events = S[driver].events
        return table.concat({ tostring(events.PLAYER_MOUNT_DISPLAY_CHANGED), tostring(events.PLAYER_CONTROL_LOST),
            tostring(events.PLAYER_CONTROL_GAINED), tostring(events.PLAYER_UPDATE_RESTING), tostring(events.UPDATE_SHAPESHIFT_FORM) }, " ")
    end
    local function Ticks(key)
        local data, on = ns.BarData(key), {}
        for _, field in ipairs(ns.HIDE_WHEN) do on[#on + 1] = tostring(data[field]) end
        return table.concat(on, " ") .. " [" .. data.hideForms .. "] " .. data.hideMatch
    end

    -- Off unless ticked, on every bar, and nothing heard for it.
    Equal(Ticks("cd") .. " | " .. Ticks("buff") .. " | " .. Heard() .. " | " .. Seen(), "false false false false false false false [] any | "
        .. "false false false false false false false [] any | nil nil nil nil nil | true true", "all off by default, nothing heard, the bars shown")
    mounted, resting, flying = true, true, true
    B:UpdateShown()
    Equal(Seen(), "true true", "unticked, mounted, resting and flying change nothing")
    mounted, resting, flying = false, false, false

    -- Mounted: heard once ticked, the ticked bar only.
    B:SetOption("cd", "hideMounted", true)
    Equal(Heard() .. " | " .. Seen(), "true nil nil nil nil | true true", "ticked: your mount heard; not mounted, still shown")
    mounted = true
    Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    Equal(Seen(), "false true", "mounted: Cooldowns hides, Utility (not ticked) stays")
    -- Back in a fight, hidden again as it ends.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    Equal(Seen(), "true true", "a fight: back, as Hide out of combat's bars are")
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    Equal(Seen(), "false true", "the fight over, still mounted: hidden again")
    -- An enemy targeted brings it back, unless Stay hidden with an enemy targeted.
    target = true
    Fire("PLAYER_TARGET_CHANGED")
    local enemy = Seen()
    ns.Set("oocIgnoreTarget", true)
    B:UpdateShown()
    Equal(enemy .. " | " .. Seen(), "true true | false true", "an enemy targeted brings it back; with Stay hidden ticked, it stays hidden")
    ns.Set("oocIgnoreTarget", false)
    target = false
    Fire("PLAYER_TARGET_CHANGED")
    -- Unlocked (and in Edit Mode, the same way) it shows, to be moved.
    B:SetUnlocked(true)
    local open = Seen()
    B:SetUnlocked(false)
    Equal(open .. " | " .. Seen(), "true true | false true", "unlocked: shown; locked again: hidden")
    mounted = SECRET
    Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    Equal(Seen(), "true true", "a secret answer counts as not mounted: shown")
    mounted = false
    Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
    Equal(Seen(), "true true", "off the mount: shown")

    -- On a flight path: heard on the control events, checked again a moment later.
    B:SetOption("cd", "hideMounted", false)
    B:SetOption("util", "hideTaxi", true)
    Equal(Heard(), "nil true true nil nil", "Mounted unticked: not heard; the flight path is")
    flying = true
    local waiting = #timers
    Fire("PLAYER_CONTROL_LOST")
    Equal(Seen() .. " " .. tostring(#timers > waiting), "true false true", "on a flight path: Utility hides, and it looks again a moment later")
    flying = false
    Fire("PLAYER_CONTROL_GAINED")
    Equal(Seen(), "true true", "landed: shown")
    B:SetOption("util", "hideTaxi", false)

    -- Resting: the Buffs bar goes right out, as Hide out of combat makes it.
    B:SetAura("buff", "Thorns", true)
    B:SetOption("buff", "selfDebuffs", true) -- (in sight with no buff on you: your debuffs on you)
    local buffs = B:Get("buff")
    local function Buffs() return tostring(S[buffs].alpha) .. " " .. tostring(S[buffs].shown) end
    local rest = { Buffs() }
    B:SetOption("buff", "hideResting", true)
    resting = true
    Fire("PLAYER_UPDATE_RESTING")
    rest[2] = Buffs()
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    rest[3] = Buffs()
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    rest[4] = Buffs()
    resting = false
    Fire("PLAYER_UPDATE_RESTING")
    rest[5] = Buffs()
    Equal(table.concat(rest, " | "), "1 true | 0 true | 1 true | 0 true | 1 true", "resting: the Buffs bar goes right out (still shown);"
        .. " back in a fight, gone again after it, back out of the inn")
    B:SetOption("buff", "hideResting", false)
    B:SetOption("buff", "selfDebuffs", false)

    -- In a stance or form: any of them, or only those picked.
    B:SetOption("cd", "hideForm", true)
    Equal(Heard(), "nil nil nil nil true", "your form heard while ticked")
    local function Shift(form)
        Form = form
        Fire("UPDATE_SHAPESHIFT_FORM")
        S[driver].scripts.OnUpdate(driver, 0)
        return Seen()
    end
    Equal(Shift(5) .. " | " .. Shift(nil), "false true | true true", "one form known, none picked: the tick alone hides in it, shown out of it")
    -- (Squirt, 3 Dec 2026: a warrior is always in a stance.) With several to
    -- pick from, none picked hides nothing until one is.
    local KnownForms0 = ns.KnownForms
    ns.KnownForms = function() return { { form = 1, name = "Cat Form" }, { form = 5, name = "Dire Bear Form" } } end
    local several = Shift(5)
    Shift(nil)
    ns.KnownForms = KnownForms0
    Equal(several, "true true", "several forms known, none picked: nothing hides")
    B:SetOption("cd", "hideForms", ns.HideForms("1"))
    Equal(Shift(5) .. " | " .. Shift(1) .. " | " .. Shift(SECRET), "true true | false true | true true",
        "Cat Form picked: shown in Bear Form, hidden in Cat Form; a secret form counts as none")
    Equal(ns.HideForms("5,1,5,99,x") .. " [" .. ns.HideForms("abc") .. "] [" .. ns.HideForms(7) .. "] [" .. ns.HideForms("8") .. "]",
        "1,5 [] [] []", "the forms picked kept as their lists' numbers, each once, smallest first; nothing else")
    Shift(nil)
    B:SetOption("cd", "hideForm", false)
    B:SetOption("cd", "hideForms", "")

    -- No target, with Mounted: Any of these, then All of these.
    B:SetOption("cd", "hideMounted", true)
    B:SetOption("cd", "hideNoTarget", true)
    local function Case(isMounted, hasTarget)
        mounted, target, hostile = isMounted, hasTarget, false
        Fire("PLAYER_TARGET_CHANGED")
        return tostring(InSight(cd))
    end
    Equal(table.concat({ Case(true, true), Case(false, false), Case(false, true) }, " "), "false false true",
        "Any of these: mounted hides it, no target hides it, neither shows it")
    B:SetOption("cd", "hideMatch", "all")
    Equal(table.concat({ Case(true, true), Case(false, false), Case(true, false) }, " "), "true true false",
        "All of these: only mounted with no target hides it (the player's own example: out of combat and no target)")
    Fire("PLAYER_REGEN_DISABLED")
    Equal(Seen(), "true true", "and it comes back in a fight")
    Fire("PLAYER_REGEN_ENABLED")
    mounted, target, hostile = false, false, true

    -- No attackable target (a player's idea, CurseForge 100094357): no
    -- target or a friendly one hides it; an enemy shows it.
    B:SetOption("cd", "hideMounted", false)
    B:SetOption("cd", "hideNoTarget", false)
    B:SetOption("cd", "hideMatch", "any")
    B:SetOption("cd", "hideNoEnemy", true)
    local function Foe(hasTarget, isHostile)
        mounted, target, hostile = false, hasTarget, isHostile
        Fire("PLAYER_TARGET_CHANGED")
        return tostring(InSight(cd))
    end
    Equal(table.concat({ Foe(false, false), Foe(true, false), Foe(true, true) }, " "), "false false true",
        "No attackable target: no target hides it, a friendly target hides it, an enemy shows it")
    B:SetOption("cd", "hideNoEnemy", false)

    -- Target out of range (the same player's second idea): an enemy targeted
    -- out of reach of every spell on the bar keeps it hidden; in reach, no
    -- target or a secret answer shows it; in a fight it always shows.
    B:SetOption("cd", "hideRange", true)
    local function Reach(hasTarget, inReach)
        mounted, target, hostile = false, hasTarget, true
        range[8924] = inReach
        Fire("PLAYER_TARGET_CHANGED")
        return tostring(InSight(cd))
    end
    Equal(table.concat({ Reach(true, false), Reach(true, true), Reach(false, nil), Reach(true, nil) }, " "), "false true true true",
        "Target out of range: out of reach hides it, in reach shows it, no target or no answer shows it")
    Equal(tostring(InSight(util)), "true", "a bar not ticked shows with the enemy targeted")
    range[8924] = false
    Fire("PLAYER_TARGET_CHANGED")
    range[8924] = true
    Fire("SPELL_RANGE_CHECK_UPDATE", 8924, true, true)
    S[driver].scripts.OnUpdate(driver, 0)
    Equal(tostring(InSight(cd)), "true", "walking into range shows it on the next frame")
    range[8924] = false
    Fire("SPELL_RANGE_CHECK_UPDATE", 8924, false, true)
    S[driver].scripts.OnUpdate(driver, 0)
    local walkedOut = tostring(InSight(cd))
    Fire("PLAYER_REGEN_DISABLED")
    Equal(walkedOut .. " " .. tostring(InSight(cd)), "false true", "walking out of range hides it again; in a fight it comes back")
    Fire("PLAYER_REGEN_ENABLED")
    range[8924] = nil
    B:SetOption("cd", "hideRange", false)
    B:SetOption("cd", "hideMounted", true)
    B:SetOption("cd", "hideNoTarget", true)
    B:SetOption("cd", "hideMatch", "all")
    mounted, target, hostile = false, false, true

    -- Each profile its own with Bar options per profile ticked: the ticks go with the rest.
    ns.SetBarOptionsPerProfile(true)
    local own = ns.ProfileName()
    ns.CopyProfile("Hide Copy")
    B:SetOption("cd", "hideResting", true)
    B:SetOption("cd", "hideForms", "5")
    ns.UseProfile(own)
    local mine = Ticks("cd")
    ns.UseProfile("Hide Copy")
    Equal(mine .. " | " .. Ticks("cd"), "true false false false true false false [] all | true false true false true false false [5] all",
        "Bar options per profile: each profile keeps its own Hide when")
    ns.UseProfile(own)
    ns.SetBarOptionsPerProfile(false)

    -- Other settings per profile (mugiwaramike, CurseForge, 11 Dec 2026):
    -- the resource bar, cast bar and pulse go with the profile; the
    -- addon's own window colour stays every character's.
    local function Other()
        return table.concat({ tostring(ns.Get("prdHealthSize")), tostring(ns.Get("castHeight")), tostring(ns.Get("pulseLongGrow")),
            tostring(ns.Get("accent")) }, " ")
    end
    local before = Other()
    Equal(ns.SetOtherPerProfile(true), "Each profile keeps its own other settings now, starting with the ones you have.",
        "Other settings per profile ticked")
    ns.CopyProfile("Other Copy")
    ns.Set("prdHealthSize", 14)
    ns.Set("castHeight", 24)
    ns.Set("pulseLongGrow", 160)
    ns.Set("accent", "green")
    local copied = Other()
    ns.UseProfile(own)
    local back = Other()
    ns.UseProfile("Other Copy")
    Equal(before .. " | " .. copied .. " | " .. back .. " | " .. Other(),
        before .. " | 14 24 160 green | " .. before:gsub("%S+$", "green") .. " | 14 24 160 green",
        "each profile keeps its own resource bar, cast bar and pulse; the window colour stays everyone's")
    ns.UseProfile(own)
    Equal(ns.SetOtherPerProfile(false) .. " | " .. Other(), "Your other settings are every character's again. | "
        .. before:gsub("%S+$", "green"), "unticked: the settings on screen are every character's, the copies gone")
    ns.UseProfile("Other Copy")
    Equal(Other(), before:gsub("%S+$", "green"), "with it unticked, switching brings nothing in")
    ns.UseProfile(own)
    ns.Set("accent", nil)

    -- Unticked everywhere: nothing heard any more.
    for _, key in ipairs({ "cd", "util", "buff" }) do
        for _, field in ipairs(ns.HIDE_WHEN) do B:SetOption(key, field, false) end
    end
    Equal(Heard() .. " | " .. Seen(), "nil nil nil nil nil | true true", "all unticked: nothing heard, the bars shown")
    Equal(#printed, 0, "no errors")
    _G.IsMounted, _G.UnitOnTaxi, _G.IsResting = nil, nil, nil
    target, hostile = false, true
end

-- Other settings per profile at login (Topo, Discord, 23 Dec): logging onto
-- a character whose profile isn't the one on screen, when the character
-- isn't known until PLAYER_LOGIN, brings its settings in and redraws
-- everything already drawn with the other character's.
do
    Fresh()
    local ns = Load({ useBars = true })
    local own = ns.ProfileName()
    ns.SetOtherPerProfile(true)
    ns.Set("barStyle", "block")
    ns.CopyProfile("Alt Look")
    ns.Set("barStyle", "glass")
    local saved = _G.ForeverEnhancedCooldownManagerDB
    saved.chars[character.guid] = own
    Fresh()
    local guid = character.guid
    character.guid = nil
    ns = Load(saved, true)
    local before = ns.Get("barStyle")
    local redrawn, applied = 0, ns.OtherApplied
    ns.OtherApplied = function(...)
        redrawn = redrawn + 1
        return applied(...)
    end
    character.guid = guid
    Fire("PLAYER_LOGIN")
    Fire("PLAYER_ENTERING_WORLD")
    Equal(before .. " | " .. ns.Get("barStyle") .. " " .. redrawn, "glass | block 1",
        "a late login swap brings this character's look in and redraws what was drawn with the other one's")
end

-- Show in full on mouseover (BarExtras.lua): a bar faded or hidden out of ---------------------------
-- combat shows in full while the mouse is over its spot, found by numbers
-- (a hidden frame can't say), polled only while it's needed. The bars never
-- take the mouse.

do
    Fresh()
    local ns = Load({ useBars = true })
    local B, X = ns.Bars, ns.BarExtras
    B:Assign("Moonfire", "cd")
    B:Assign("Wrath", "util")
    B:SetAura("buff", "Thorns", true)
    local cd, util, buffs = B:Get("cd"), B:Get("util"), B:Get("buff")
    target, hostile = false, true
    local function Polling()
        local driver = X.hoverDriver
        return tostring(driver ~= nil and S[driver].scripts.OnUpdate ~= nil)
    end
    local function Poll(seconds)
        local driver = X.hoverDriver
        S[driver].scripts.OnUpdate(driver, seconds or 1)
    end
    local function Mouse(x, y) _G.GetCursorPosition = function() return x, y end end
    S[cd].cx, S[cd].cy = 500, 300
    S[buffs].cx, S[buffs].cy = 500, 400
    Equal(tostring(ns.BarData("cd").mouseover) .. " " .. tostring(ns.BarData("buff").mouseover) .. " " .. Polling(), "false false false",
        "off on every bar unless ticked, and nothing polled")
    B:SetOption("cd", "outOfCombat", "hide")
    Equal(tostring(InSight(cd)) .. " " .. Polling(), "false false", "hidden out of combat, not ticked: nothing polled")
    B:SetOption("cd", "mouseover", true)
    Equal(Polling(), "true", "ticked while hidden: the mouse is looked for")
    Mouse(500, 300)
    Poll()
    Equal(tostring(InSight(cd)) .. " " .. tostring(cd:GetAlpha()) .. " " .. tostring(B:Empty("cd")), "true 1 true",
        "the mouse over its spot: shown in full, its row left as it was (still empty to a layout)")
    Equal(tostring(Last(cd, "EnableMouse")) .. " " .. tostring(Last(cd.icons[1], "EnableMouse")), "false false",
        "the bar and its icons never take the mouse: clicks go through")
    Mouse(900, 700)
    Poll(.01)
    Equal(tostring(InSight(cd)), "true", "under a tenth of a second later nothing is looked at")
    Poll(.2)
    Equal(tostring(InSight(cd)), "false", "the mouse gone: hidden again")
    -- The bar's own scale: the game gives the cursor in the screen's pixels.
    rawset(cd, "GetEffectiveScale", function() return 2 end)
    Mouse(1000, 600)
    Poll()
    Equal(tostring(InSight(cd)), "true", "at twice the scale the cursor's pixels are halved to its spot")
    rawset(cd, "GetEffectiveScale", nil)
    Mouse(900, 700)
    Poll()
    -- Faded: in full while the mouse is there.
    B:SetOption("cd", "outOfCombat", "fade")
    Mouse(500, 300)
    Poll()
    local over = cd:GetAlpha()
    Mouse(900, 700)
    Poll()
    Equal(over .. " " .. cd:GetAlpha(), "1 0.3", "faded: in full under the mouse, faded again after")
    -- In a fight, unlocked or shown anyway: nothing polled.
    Fire("PLAYER_REGEN_DISABLED")
    local fighting = Polling()
    Fire("PLAYER_REGEN_ENABLED")
    B:SetOption("cd", "outOfCombat", "show")
    Equal(fighting .. " " .. Polling() .. " " .. tostring(InSight(cd)), "false false true", "in a fight, or shown out of one: no poll")
    -- Hide when's hiding too (No target).
    B:SetOption("cd", "hideNoTarget", true)
    Mouse(500, 300)
    Poll()
    Equal(tostring(InSight(cd)), "true", "hidden by Hide when: shown under the mouse too")
    Mouse(900, 700)
    Poll()
    B:SetOption("cd", "hideNoTarget", false)
    -- A Buffs bar hidden out of combat goes right out and comes back the same way.
    B:SetOption("buff", "outOfCombat", "hide")
    B:SetOption("buff", "mouseover", true)
    local gone = buffs:GetAlpha()
    Mouse(500, 400)
    Poll()
    Equal(gone .. " " .. buffs:GetAlpha(), "0 1", "the Buffs bar: right out, then in full under the mouse")
    Mouse(900, 700)
    Poll()
    B:SetOption("buff", "outOfCombat", "show")
    -- Unticked: the poll stops.
    B:SetOption("cd", "mouseover", false)
    B:SetOption("buff", "mouseover", false)
    B:SetOption("util", "outOfCombat", "hide")
    Equal(Polling() .. " " .. tostring(InSight(util)), "false false", "unticked: no poll, the hidden bar stays hidden")
    B:SetOption("util", "outOfCombat", "show")
    -- In combat (a player's idea): Show unless picked; Hide and Fade in a
    -- fight only; unlocked it shows anyway; the Buffs bar goes see-through.
    Equal(ns.BarData("cd").combatMode .. " " .. ns.BarData("buff").combatMode, "show show", "In combat: Show unless picked")
    B:SetOption("cd", "combatMode", "hide")
    B:SetOption("buff", "combatMode", "fade")
    local before = tostring(InSight(cd)) .. " " .. buffs:GetAlpha()
    Fire("PLAYER_REGEN_DISABLED")
    local fight = tostring(InSight(cd)) .. " " .. buffs:GetAlpha()
    B:SetUnlocked(true)
    local unlockedFight = tostring(InSight(cd))
    B:SetUnlocked(false)
    Fire("PLAYER_REGEN_ENABLED")
    local after = tostring(InSight(cd)) .. " " .. buffs:GetAlpha()
    Equal(before .. " | " .. fight .. " | " .. unlockedFight .. " | " .. after, "true 1 | false 0.3 | true | true 1",
        "Hide: gone in a fight; Fade: faded in one; unlocked: shown; after the fight: back")
    B:SetOption("cd", "combatMode", "fade")
    Fire("PLAYER_REGEN_DISABLED")
    local faded = tostring(InSight(cd)) .. " " .. cd:GetAlpha()
    Fire("PLAYER_REGEN_ENABLED")
    Equal(faded, "true 0.3", "a cooldown bar faded in a fight")
    B:SetOption("cd", "combatMode", "show")
    B:SetOption("buff", "combatMode", "show")
    Equal(#printed, 0, "no errors")
end

-- Follow my cursor (BarExtras.lua): a Buffs or Debuffs bar hangs off a frame ----------------------------
-- of the addon's own kept on the cursor, every frame while it's in sight;
-- back in its spot while unlocked or unticked; in a fight, still while the
-- game won't let it move.

do
    Fresh()
    local ns = Load({ useBars = true })
    local B, X = ns.Bars, ns.BarExtras
    B:Assign("Moonfire", "cd")
    B:SetAura("buff", "Thorns", true)
    local buffs = B:Get("buff")
    target, hostile = true, true
    local function Mouse(x, y) _G.GetCursorPosition = function() return x, y end end
    local function Anchor(frame)
        local at = S[frame].points[1] or {}
        local to = at[2] == UIParent and "UIParent" or at[2] == X.cursor and X.cursor ~= nil and "cursor" or tostring(at[2])
        local function N(v) return type(v) == "number" and ("%g"):format(v) or tostring(v) end
        return tostring(at[1]) .. " " .. to .. " " .. tostring(at[3]) .. " " .. N(at[4]) .. " " .. N(at[5])
    end
    local function Driving() return tostring(X.cursor ~= nil and S[X.cursor].scripts.OnUpdate ~= nil) end
    Equal(tostring(ns.BarData("buff").followCursor) .. " " .. tostring(ns.BarData("cd").followCursor) .. " " .. Driving(),
        "false false false", "off unless ticked; never on a Cooldowns bar")
    B:SetOption("cd", "followCursor", true)
    Equal(tostring(ns.BarData("cd").followCursor), "false", "a Cooldowns bar can't follow the cursor")
    Mouse(600, 500)
    B:SetOption("buff", "followCursor", true)
    Equal(Anchor(buffs) .. " | " .. Anchor(X.cursor) .. " | " .. Driving(), "TOP cursor CENTER 0 -40 | CENTER UIParent BOTTOMLEFT 600 500 | true",
        "ticked: hung 40 below the cursor's frame, which sits on the cursor; followed every frame")
    Equal(tostring(B:Empty("buff")) .. " " .. tostring(X:Following(buffs)), "true true", "out of its layout row while it follows")
    Mouse(650, 420)
    S[X.cursor].scripts.OnUpdate(X.cursor, .01)
    Equal(Anchor(X.cursor), "CENTER UIParent BOTTOMLEFT 650 420", "the cursor moved: so does its frame")
    -- Further right and up.
    B:SetOption("buff", "followX", 30)
    B:SetOption("buff", "followY", 10)
    Equal(Anchor(buffs), "TOP cursor CENTER 30 10", "Right and Up move it from the cursor")
    -- In a fight: following while the game lets it, still while it won't.
    Fire("PLAYER_REGEN_DISABLED")
    lockdown = true
    rawset(buffs, "IsProtected", function() return true end)
    Mouse(700, 400)
    S[X.cursor].scripts.OnUpdate(X.cursor, .01)
    local held = Anchor(X.cursor)
    rawset(buffs, "IsProtected", function() return false end)
    S[X.cursor].scripts.OnUpdate(X.cursor, .01)
    Equal(held .. " | " .. Anchor(X.cursor), "CENTER UIParent BOTTOMLEFT 650 420 | CENTER UIParent BOTTOMLEFT 700 400",
        "in a fight: still while the game says the bar is protected, following while it isn't")
    rawset(buffs, "IsProtected", nil)
    lockdown = false
    Fire("PLAYER_REGEN_ENABLED")
    -- Unlocked: back in its own spot to be placed; locked: by the cursor again.
    B:SetUnlocked(true)
    local unlocked = Anchor(buffs):match("^%S+ %S+")
    B:SetUnlocked(false)
    Equal(unlocked .. " | " .. Anchor(buffs), "BOTTOM UIParent | TOP cursor CENTER 30 10", "unlocked: in its spot; locked: by the cursor")
    -- Hidden out of combat: no frame followed.
    target = false
    B:SetOption("buff", "outOfCombat", "hide")
    Equal(Driving(), "false", "the bar out of sight: the cursor isn't followed")
    B:SetOption("buff", "outOfCombat", "show")
    -- Unticked: back in its spot, nothing followed.
    B:SetOption("buff", "followCursor", false)
    Equal(Anchor(buffs):match("^%S+ %S+") .. " " .. Driving() .. " " .. tostring(buffs.heldBy), "BOTTOM UIParent false nil",
        "unticked: back in its own spot, the cursor no longer followed")
    -- In a layout (Wide: Utility, Buffs, then Debuffs under the display), its
    -- row takes no room while it follows: Debuffs moves up under Utility.
    B:SetAura("debuff", "Moonfire", true)
    ns.Layout:Apply("wide")
    local rows = ns.BarData("debuff").y
    B:SetOption("buff", "followCursor", true)
    local closed = ns.BarData("debuff").y
    B:SetOption("buff", "followCursor", false)
    Equal(tostring(closed > rows) .. " " .. tostring(ns.BarData("debuff").y == rows), "true true",
        "in a layout its row closes up while it follows, and opens again unticked")
    Equal(#printed, 0, "no errors")
end

-- By my focus's nameplate (BarExtras.lua): a Cooldowns or Utility bar beside ------------------------
-- your focus's nameplate, shown only with a focus you can attack, in its own
-- spot with no plate; an empty bar ticked gets your interrupt.

do
    Fresh()
    table.insert(book[2].items, { name = "Bash", subName = "Rank 1", spellID = 5211, iconID = 132114 })
    local ns = Load({ useBars = true })
    local B, X = ns.Bars, ns.BarExtras
    B:Assign("Moonfire", "cd")
    local util = B:Get("util")
    target, hostile = true, true
    FocusThere, FocusHostile, FocusDead = false, true, false
    local function Anchor(frame)
        local at = S[frame].points[1] or {}
        local to = at[2] == UIParent and "UIParent" or at[2] == NamePlates.focus and "plate" or tostring(at[2])
        return tostring(at[1]) .. " " .. to .. " " .. tostring(at[3]) .. " " .. tostring(at[4]) .. " " .. tostring(at[5])
    end
    local function Heard() return tostring(X.focusEar and S[X.focusEar].events.PLAYER_FOCUS_CHANGED or nil) end
    local function Focus(event)
        Fire(event)
        timers[#timers]()
    end
    Equal(tostring(ns.BarData("util").focusPlate) .. " " .. ns.BarData("util").focusSide .. " " .. Heard(), "false above nil",
        "off unless ticked, above the plate, and your focus not heard")
    -- Ticked on the empty Utility bar: your interrupt goes on it.
    B:SetOption("util", "focusPlate", true)
    local added = X:OfferInterrupts("util")
    util = B:Get("util")
    Equal(table.concat(added, ",") .. " | " .. table.concat(ns.BarData("util").spells, ","), "Bash | Bash",
        "an empty bar ticked: your class's interrupt you know goes on it")
    Equal(#X:OfferInterrupts("util") .. " " .. #X:OfferInterrupts("cd"), "0 0", "a bar with something on it is left as it is")
    Equal(Heard() .. " " .. tostring(InSight(util)), "true false", "your focus heard; no focus: hidden")
    Fire("PLAYER_REGEN_DISABLED")
    Equal(tostring(InSight(util)), "false", "hidden in a fight too with no focus")
    Fire("PLAYER_REGEN_ENABLED")
    -- A focus you can attack, no plate: shown in its own spot.
    FocusThere = true
    Focus("PLAYER_FOCUS_CHANGED")
    Equal(tostring(InSight(util)) .. " " .. Anchor(util):match("^%S+ %S+"), "true BOTTOM UIParent", "a hostile focus, no plate: shown in its spot")
    -- Its plate shows: the bar sits on it.
    NamePlates.focus = New("Frame")
    Focus("NAME_PLATE_UNIT_ADDED")
    Equal(Anchor(util), "BOTTOM plate TOP 0 0", "its plate in sight: the bar sits above it")
    B:SetOption("util", "focusSide", "right")
    B:SetOption("util", "focusX", 10)
    B:SetOption("util", "focusY", -5)
    Equal(Anchor(util), "LEFT plate RIGHT 10 -5", "Right side, 10 right and 5 down")
    -- A plate the game keeps from addons: back in its own spot, still shown.
    rawset(NamePlates.focus, "IsForbidden", function() return true end)
    Focus("NAME_PLATE_UNIT_ADDED")
    Equal(tostring(InSight(util)) .. " " .. Anchor(util):match("^%S+ %S+"), "true BOTTOM UIParent", "a forbidden plate: shown in its own spot")
    rawset(NamePlates.focus, "IsForbidden", nil)
    -- The plate's lookup failing outright: the same.
    local plates = C_NamePlate
    _G.C_NamePlate = { GetNamePlateForUnit = function() error("not in here") end }
    Focus("NAME_PLATE_UNIT_REMOVED")
    Equal(Anchor(util):match("^%S+ %S+"), "BOTTOM UIParent", "the game refusing the plate: in its own spot")
    _G.C_NamePlate = plates
    Focus("NAME_PLATE_UNIT_ADDED")
    -- Friendly, dead or a secret answer.
    FocusHostile = false
    Focus("UNIT_FACTION")
    local friendly = tostring(InSight(util))
    FocusHostile = SECRET
    Focus("UNIT_FACTION")
    local secret = tostring(InSight(util))
    FocusHostile, FocusDead = true, true
    Focus("UNIT_HEALTH")
    local dead = tostring(InSight(util))
    FocusDead = false
    Focus("UNIT_HEALTH")
    Equal(friendly .. " " .. secret .. " " .. dead .. " " .. tostring(InSight(util)), "false true false true",
        "a friendly focus hides it, a secret answer keeps it, a dead one hides it, alive again shows it")
    -- Your focus's health heard only as it dies or comes back.
    local before = #timers
    Fire("UNIT_HEALTH")
    Equal(#timers - before, 0, "its health changing otherwise: nothing done")
    -- Unlocked: shown in its own spot to be placed.
    FocusThere = false
    Focus("PLAYER_FOCUS_CHANGED")
    B:SetUnlocked(true)
    Equal(tostring(InSight(util)) .. " " .. Anchor(util):match("^%S+ %S+"), "true BOTTOM UIParent", "unlocked: shown in its own spot")
    B:SetUnlocked(false)
    -- A Buffs bar can't, and unticked nothing is heard.
    B:SetOption("buff", "focusPlate", true)
    B:SetOption("util", "focusPlate", false)
    Equal(tostring(ns.BarData("buff").focusPlate) .. " " .. Heard() .. " " .. tostring(InSight(util)), "false nil true",
        "never on a Buffs bar; unticked: your focus not heard, the bar back")
    Equal(#printed, 0, "no errors")
end

-- Tooltips on icons (BarExtras.lua): hovering an icon on your own bars shows ----------------------------
-- the addon's own box (never the game's tooltip) with its name, its spell's
-- text and its cooldown left, polled only while ticked and a bar is in
-- sight; out of combat unless In combat too is ticked. The icons never take
-- the mouse.

do
    Fresh()
    local ns = Load({ useBars = true })
    local B, X = ns.Bars, ns.BarExtras
    B:Assign("Moonfire", "cd")
    B:SetAura("buff", "Thorns", true)
    B:SetOption("buff", "showMissing", true)
    target, hostile = true, true
    SpellText[8924] = "Burns the enemy for 25 Arcane damage and then an additional 12 Arcane damage over 9 sec."
    SpellText[782] = "Thorns sprout from the friendly target causing 6 Nature damage to attackers."
    SpellNames[8924] = "Moonfire"
    local cd, buffs = B:Get("cd"), B:Get("buff")
    local icon, holder = cd.icons[1], buffs.holders[1]
    local function Polling() return tostring(X.tipDriver ~= nil and S[X.tipDriver].scripts.OnUpdate ~= nil) end
    local function Poll()
        S[X.tipDriver].scripts.OnUpdate(X.tipDriver, 1)
        local tip = X.tip
        if not (tip and S[tip].shown) then return "none" end
        return S[tip.title].text .. " | " .. S[tip.text].text .. " | " .. S[tip.cool].text
    end
    Equal(tostring(ns.Get("iconTips")) .. " " .. tostring(ns.Get("iconTipsCombat")) .. " " .. Polling(), "false true false",
        "off unless ticked, nothing polled; in a fight too once ticked")
    ns.Set("iconTipsCombat", false)
    X:SetTips(true)
    Equal(Polling() .. " " .. Poll(), "true none", "ticked with a bar in sight: polled; the mouse on no icon, no box")
    S[icon].mouseOver = true
    Equal(Poll(), "Moonfire | " .. SpellText[8924] .. " | ", "over Moonfire's icon: its name and its spell's own text")
    -- The game's tooltip lines between them, as the reader gives them.
    local function Rows()
        local out = {}
        for _, row in ipairs(X.tip.rows) do
            if S[row.left].shown then out[#out + 1] = S[row.left].text .. "/" .. S[row.right].text end
        end
        return table.concat(out, ", ")
    end
    Equal(Rows() .. " | " .. S[X.tip.rank].text, "25 Mana/, Instant/ | Rank 2",
        "the reader's lines between the name and its text; its rank from its place in its ranks (the reader leaves it out)")
    _G.C_Spell.GetSpellSubtext = function(id) return id == 8924 and "Rank 7" or "" end
    Poll()
    local said = S[X.tip.rank].text
    _G.C_Spell.GetSpellSubtext = function() return SECRET end
    Poll()
    local held = S[X.tip.rank].text
    _G.C_Spell.GetSpellSubtext = nil
    Equal(said .. " / " .. held, "Rank 7 / Rank 2", "the game's own rank words first; held back: its place in its ranks")
    local reader = _G.C_TooltipInfo.GetSpellByID
    _G.C_TooltipInfo.GetSpellByID = function(id)
        local text = SpellText[id]
        if not text then return nil end
        return { lines = {
            { leftText = "Moonfire", rightText = "Rank 4", rightColor = { r = .5, g = .5, b = .5 } },
            { leftText = "95 Mana", rightText = "30 yd range" },
            { leftText = "Instant cast" },
            { leftText = text, leftColor = { r = 1, g = .82, b = 0 } } } }
    end
    local full = Poll()
    local rows, rank = Rows(), S[X.tip.rank].text
    Equal(full .. " # " .. rows .. " # " .. rank,
        "Moonfire | " .. SpellText[8924] .. " |  # 95 Mana/30 yd range, Instant cast/ # Rank 4",
        "like the game's: the rank on the right, mana beside range, then cast time, the text below")
    -- Any line held back (in a fight): the name and the spell's own text, no rows.
    _G.C_TooltipInfo.GetSpellByID = function(id)
        return { lines = { { leftText = "Moonfire" }, { leftText = SECRET } } }
    end
    Equal(Poll() .. " # " .. Rows(), "Moonfire | " .. SpellText[8924] .. " |  # ", "a line held back: the short box")
    _G.C_TooltipInfo.GetSpellByID = function() error("the game refused") end
    Equal(Poll() .. " # " .. Rows(), "Moonfire | " .. SpellText[8924] .. " |  # ", "the reader refused: the short box")
    -- Out of the tests below: the short box, as they were written for.
    _G.C_TooltipInfo.GetSpellByID = function() return nil end
    local restoreReader = reader
    Equal(tostring(Last(icon, "EnableMouse")) .. " " .. tostring(Last(X.tip, "EnableMouse")) .. " " .. tostring(Last(X.tip, "SetFrameStrata")),
        "false false TOOLTIP", "the icon and the box never take the mouse; the box over everything")
    -- Its cooldown left, when the game says; a secret or the global cooldown: none.
    _G.C_Spell.GetSpellCooldown = function() return { startTime = clock - 2, duration = 10 } end
    local cooling = Poll()
    _G.C_Spell.GetSpellCooldown = function() return { startTime = clock - 60, duration = 185 } end
    local long = Poll()
    _G.C_Spell.GetSpellCooldown = function() return { startTime = SECRET, duration = SECRET } end
    local secret = Poll()
    _G.C_Spell.GetSpellCooldown = function() return { startTime = clock, duration = 1.5 } end
    local global = Poll()
    _G.C_Spell.GetSpellCooldown = nil
    Equal(cooling:match("[^|]*$") .. "/" .. long:match("[^|]*$") .. "/" .. secret:match("[^|]*$") .. "/" .. global:match("[^|]*$"),
        " Cooldown: 8 sec left/ Cooldown: 2:05 left/ / ", "8 seconds, 2:05, a secret answer and the global cooldown: none")
    -- Its text secret (in a fight) or refused: just its name.
    SpellTextSecret = true
    local hidden = Poll()
    SpellTextSecret, SpellTextRefuse = false, true
    local refused = Poll()
    SpellTextRefuse = false
    Equal(hidden .. " / " .. refused, "Moonfire |  |  / Moonfire |  | ", "a secret or refused text: just the name")
    -- In a fight: none unless In combat too.
    lockdown = true
    local fight = Poll()
    ns.Set("iconTipsCombat", true)
    local fightToo = Poll():match("^[^|]*")
    lockdown = false
    ns.Set("iconTipsCombat", false)
    Equal(fight .. " / " .. fightToo, "none / Moonfire ", "in a fight: none, unless In combat too is ticked")
    -- The Buffs bar's spot: its buff.
    S[icon].mouseOver = false
    S[holder].mouseOver = true
    Equal(Poll(), "Thorns | " .. SpellText[782] .. " | ", "over a Buffs bar's spot: the buff's name and text, no cooldown")
    S[holder].mouseOver = false
    Equal(Poll(), "none", "the mouse off the icons: the box goes")
    -- Click a buff to cast it (furiant's idea): off, no buttons; ticked, the
    -- game's own spell button over the Buffs bar's Thorns spot, cast by name
    -- (your best rank); placed, shown and hidden out of a fight only.
    local spellInfo, knows = _G.C_Spell.GetSpellInfo, ns.Spells.KnowsID
    _G.C_Spell.GetSpellInfo = function(name) if name == "Thorns" then return { spellID = 782, name = "Thorns" } end end
    ns.Spells.KnowsID = function(_, id) return id == 782 end
    for method, value in pairs({ GetLeft = 480, GetBottom = 380, GetWidth = 40, GetHeight = 40, GetEffectiveScale = 1 }) do
        rawset(holder, method, function() return value end)
    end
    Equal(tostring(ns.Get("buffClickCast")) .. " " .. tostring(X.castCount or 0), "false 0", "off unless ticked: no buttons")
    X:SetCasts(true)
    local caster = X.casters and X.casters[1]
    Equal(tostring(X.castCount) .. " " .. tostring(caster and S[caster].template) .. " " .. tostring(caster and S[caster].parent == UIParent)
        .. " " .. tostring(caster and Last(caster, "SetAttribute", 1)) .. " " .. tostring(caster and Last(caster, "SetAttribute", 2))
        .. " " .. tostring(caster and caster:IsShown()),
        "1 SecureActionButtonTemplate true spell Thorns true", "ticked: the game's spell button, UIParent's, over Thorns")
    local p = S[caster].points[1]
    Equal(table.concat({ p[1], tostring(p[2] == UIParent), p[3] }, " ") .. (" %d %d %d"):format(p[4], p[5], caster:GetWidth()),
        "BOTTOMLEFT true BOTTOMLEFT 480 380 40", "placed on the screen where the spot is, never anchored to the bar")
    ns.Spells.KnowsID = function() return false end
    lockdown = true
    X:PlaceCasters()
    local fightShown = tostring(caster:IsShown())
    lockdown = false
    X:PlaceCasters()
    Equal(fightShown .. " " .. tostring(caster:IsShown()) .. " " .. X.castCount, "true false 0",
        "a spell you don't know: in a fight left as it was, after it hidden")
    ns.Spells.KnowsID = function(_, id) return id == 782 end
    X:PlaceCasters()
    X:SetCasts(false)
    Equal(tostring(caster:IsShown()) .. " " .. X.castCount, "false 0", "unticked: hidden")
    _G.C_Spell.GetSpellInfo, ns.Spells.KnowsID = spellInfo, knows
    for _, method in ipairs({ "GetLeft", "GetBottom", "GetWidth", "GetHeight", "GetEffectiveScale" }) do rawset(holder, method, nil) end
    -- The bars out of sight: nothing polled. Unticked: the same.
    target = false
    B:SetOption("cd", "outOfCombat", "hide")
    B:SetOption("buff", "outOfCombat", "hide")
    local away = Polling()
    B:SetOption("cd", "outOfCombat", "show")
    B:SetOption("buff", "outOfCombat", "show")
    local back = Polling()
    X:SetTips(false)
    Equal(away .. " " .. back .. " " .. Polling() .. " " .. tostring(ns.Get("iconTips")), "false true false false",
        "every bar out of sight: no poll; back: polled; unticked: none")
    _G.C_TooltipInfo.GetSpellByID = restoreReader
    Equal(#printed, 0, "no errors")
end

print = _G.print
Equal(SecretMisuse[1], nil, "no secret misused anywhere")
io.write("Lifecycle checks passed: " .. checks .. " assertions.\n")
