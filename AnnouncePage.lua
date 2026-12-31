-- The Announce page in the /ccm window, under More (Hail's idea, Squirt's
-- yes 22 Dec 2026, his list of spells by class): pick where the lines go
-- (Say, Yell, Party, Raid, any of them), then tick the spells of your class
-- you want called out. A ticked spell says "<spell> used!" as you cast it
-- and "<spell> is ready again." once its cooldown is over (BarExtras.lua).
-- No bar needed: any spell on the list works, on a bar or not. Nothing is
-- ticked until you tick it.
local _, ns = ...
local T = ns.Theme

local ROW = 34 -- between the spells' rows
local LINE = 26 -- between Your words' two rows
local COLUMN = 200 -- between the spells' three columns
local ICON = 26 -- a spell's icon, before its tick
local QUESTION = 134400 -- the question mark, for a spell the game can't find
local CHANNEL_STEP = 72 -- between the five chats' ticks

-- Squirt's list, 22 Dec 2026, Forever's own spells with them. A Mage's
-- portals by faction: each only to its own side's cities.
local SPELLS = {
    WARRIOR = { "Shield Wall", "Last Stand", "Challenging Shout", "Recklessness", "Taunt", "Mocking Blow", "Pummel",
        "Shield Bash", "Intimidating Shout", "Disarm", "Vanguard" },
    PALADIN = { "Lay on Hands", "Divine Intervention", "Divine Shield", "Blessing of Protection", "Blessing of Sacrifice",
        "Blessing of Freedom", "Redemption", "Voice of Truth", "Templar's Bulwark", "Light's Vigil", "Seal of Fury" },
    DRUID = { "Innervate", "Rebirth", "Revive", "Challenging Roar", "Frenzied Regeneration", "Tranquility", "Wild Growth" },
    PRIEST = { "Power Infusion", "Fear Ward", "Contingency Plan", "Divine Grace", "Dark Sacrifice", "Confounding Flash",
        "Chastise", "Resurrection", "Shackle Undead", "Psychic Scream", "Mind Control", "Prayer of Mending", "Penance" },
    SHAMAN = { "Mana Tide Totem", "Tremor Totem", "Grounding Totem", "Reincarnation", "Ancestral Spirit", "Earth Shock",
        "Call of the Elements", "Call of the Ancestors", "Call of the Spirits", "Totemic Call", "Riptide" },
    WARLOCK = { "Soulstone Resurrection", "Ritual of Summoning", "Portal of Summoning", "Banish", "Seduction",
        "Subjugate Demon", "Howl of Terror", "Bane of Havoc" },
    MAGE = { "Counterspell", "Polymorph", "Ice Block" },
    HUNTER = { "Tranquilizing Shot", "Distracting Shot", "Feign Death", "Enchanted Flare" },
    ROGUE = { "Kick", "Sap", "Blind", "Gouge", "Kidney Shot", "Vanish", "Evasion", "Sprint" },
}
local PORTALS = {
    Horde = { "Portal: Orgrimmar", "Portal: Undercity", "Portal: Thunder Bluff" },
    Alliance = { "Portal: Stormwind", "Portal: Ironforge", "Portal: Darnassus" },
}
-- Each spell's ID in Forever's data (build 70425's names), so its icon shows
-- for a spell the character hasn't learned yet: by name the game only finds
-- ones you know (Squirt's priest, 23 Dec 2026: question marks).
local ICON_IDS = {
    ["Shield Wall"] = 871,
    ["Last Stand"] = 12975,
    ["Challenging Shout"] = 1161,
    ["Recklessness"] = 1719,
    ["Taunt"] = 355,
    ["Mocking Blow"] = 694,
    ["Pummel"] = 6552,
    ["Shield Bash"] = 72,
    ["Intimidating Shout"] = 5246,
    ["Disarm"] = 676,
    ["Vanguard"] = 1310317,
    ["Lay on Hands"] = 633,
    ["Divine Intervention"] = 19752,
    ["Divine Shield"] = 642,
    ["Blessing of Protection"] = 1022,
    ["Blessing of Sacrifice"] = 6940,
    ["Blessing of Freedom"] = 1044,
    ["Redemption"] = 574,
    ["Voice of Truth"] = 1310897,
    ["Templar's Bulwark"] = 1311015,
    ["Light's Vigil"] = 1310909,
    ["Seal of Fury"] = 1037,
    ["Innervate"] = 29166,
    ["Rebirth"] = 20484,
    ["Revive"] = 24341,
    ["Challenging Roar"] = 5209,
    ["Frenzied Regeneration"] = 22842,
    ["Tranquility"] = 740,
    ["Wild Growth"] = 408120,
    ["Power Infusion"] = 10060,
    ["Fear Ward"] = 6346,
    ["Contingency Plan"] = 1277456,
    ["Divine Grace"] = 1277370,
    ["Dark Sacrifice"] = 2946,
    ["Confounding Flash"] = 1277455,
    ["Chastise"] = 19337,
    ["Resurrection"] = 2006,
    ["Shackle Undead"] = 1425,
    ["Psychic Scream"] = 8122,
    ["Mind Control"] = 605,
    ["Prayer of Mending"] = 41637,
    ["Penance"] = 402174,
    ["Mana Tide Totem"] = 16190,
    ["Tremor Totem"] = 8143,
    ["Grounding Totem"] = 8177,
    ["Reincarnation"] = 20608,
    ["Ancestral Spirit"] = 2008,
    ["Earth Shock"] = 8042,
    ["Call of the Elements"] = 66842,
    ["Call of the Ancestors"] = 66843,
    ["Call of the Spirits"] = 66844,
    ["Riptide"] = 22419,
    ["Soulstone Resurrection"] = 20707,
    ["Ritual of Summoning"] = 698,
    ["Portal of Summoning"] = 437169,
    ["Banish"] = 710,
    ["Seduction"] = 6358,
    ["Subjugate Demon"] = 1098,
    ["Howl of Terror"] = 5484,
    ["Bane of Havoc"] = 1225228,
    ["Counterspell"] = 2139,
    ["Polymorph"] = 118,
    ["Ice Block"] = 11958,
    ["Tranquilizing Shot"] = 19801,
    ["Distracting Shot"] = 14274,
    ["Feign Death"] = 5384,
    ["Enchanted Flare"] = 1221404,
    ["Kick"] = 1766,
    ["Sap"] = 2070,
    ["Blind"] = 2094,
    ["Gouge"] = 1776,
    ["Kidney Shot"] = 408,
    ["Vanish"] = 1856,
    ["Evasion"] = 4086,
    ["Sprint"] = 2983,
    ["Portal: Orgrimmar"] = 11417,
    ["Portal: Undercity"] = 11418,
    ["Portal: Thunder Bluff"] = 11420,
    ["Portal: Stormwind"] = 10059,
    ["Portal: Ironforge"] = 11416,
    ["Portal: Darnassus"] = 11419,}
ns.ANNOUNCE_SPELLS, ns.ANNOUNCE_PORTALS = SPELLS, PORTALS -- (for the tests)

-- Retail (Squirt, 1 Jan 2027: "do it for all classes/specs"): your own
-- spellbook's instead of a list by class, so it's right for every spec and
-- changes with your talents: your interrupts, then the spells with the
-- longest cooldowns of LONG seconds or more, as many as the page has room
-- for, then your portals. Not the General tab's (Revive Battle Pets, the
-- Skyriding abilities, racials). Any other can be typed in.
local LONG, ROOM = 60, 15
local function RetailList()
    local S, X = ns.Spells, ns.BarExtras
    if not S then return {} end
    S:Find("") -- (the spell list read again if it's stale)
    local _, class = UnitClass("player")
    local kicks, general = {}, nil
    for _, name in ipairs(X and X.INTERRUPTS and X.INTERRUPTS[class] or {}) do kicks[name] = true end
    if C_SpellBook and C_SpellBook.GetSpellBookSkillLineInfo then
        local info = C_SpellBook.GetSpellBookSkillLineInfo(1)
        general = info and info.name
    end
    local function Plain(value) return type(value) == "number" and not (issecretvalue and issecretvalue(value)) end
    local first, long, portals = {}, {}, {}
    for _, entry in ipairs(S:List() or {}) do
        local id, name = entry.spellID, entry.name
        if entry.kind == "spell" and type(id) == "number" and type(name) == "string" and entry.line ~= general then
            local ok, ms = pcall(GetSpellBaseCooldown or function() end, id)
            local wait = ok and Plain(ms) and ms / 1000 or 0
            -- (A spell with charges has its time on the charge instead.)
            local got, charges = pcall(C_Spell.GetSpellCharges or function() end, id)
            local each = got and type(charges) == "table" and charges.cooldownDuration
            if Plain(each) then wait = math.max(wait, each) end
            if kicks[name] then
                first[#first + 1] = name
            elseif name:find("^Portal: ") then
                portals[#portals + 1] = name
            elseif wait >= LONG then
                long[#long + 1] = { name = name, wait = wait }
            end
        end
    end
    table.sort(long, function(a, b)
        if a.wait ~= b.wait then return a.wait > b.wait end
        return a.name < b.name
    end)
    local list = first
    for _, spell in ipairs(long) do
        if #list < ROOM then list[#list + 1] = spell.name end
    end
    for _, name in ipairs(portals) do
        if #list < ROOM then list[#list + 1] = name end
    end
    return list
end

-- Your class's spells on the list, in its order (a Mage's portals after).
function ns.AnnounceList()
    if ns.RETAIL then return RetailList() end
    local ok, _, class = pcall(UnitClass, "player")
    local list = {}
    for _, name in ipairs(ok and SPELLS[class] or {}) do list[#list + 1] = name end
    if ok and class == "MAGE" then
        local faction = UnitFactionGroup and UnitFactionGroup("player")
        for _, name in ipairs(PORTALS[faction] or {}) do list[#list + 1] = name end
    end
    return list
end

-- (Say, Yell and Emote only inside a dungeon, raid or battleground: the
-- game blocks an addon saying them on its own outside one, Squirt's tests
-- 22 Dec 2026. Outside, your group's chat takes them, BarExtras.lua.)
local INSIDE = " In dungeons, raids and battlegrounds; outside them, your party or raid chat instead."
local CHANNELS = {
    { "Say", "announceSay", "Says it in /say." .. INSIDE },
    { "Yell", "announceYell", "Yells it." .. INSIDE },
    { "Emote", "announceEmote", "As an emote: your name, then \"used Kick!\"." .. INSIDE },
    { "Party", "announceParty", "Says it in party chat while you're in a party." },
    { "Raid", "announceRaid", "Says it in raid chat while you're in a raid." },
}


-- A spell's icon by its name, or the question mark when the game can't find it.
local function Art(name)
    for _, ask in ipairs({ name, ICON_IDS[name] }) do
        local ok, art = pcall(C_Spell.GetSpellTexture, ask)
        if ok and art and not (issecretvalue and issecretvalue(art)) then return art end
    end
    return QUESTION
end

-- One spot in the spells' grid: the spell's icon, its tick and, for one you
-- added yourself, an x to take it off. Made as needed and kept.
local function Row(window, page)
    local row = {}
    row.icon = page:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetTexCoord(.08, .92, .08, .92)
    row.tick = T:Check(page, " ", function(self)
        ns.AnnounceSpells()[row.spell] = self:GetChecked() and true or nil
        if ns.BarExtras then ns.BarExtras:HearCasts() end
    end)
    row.tick:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.remove = T:Button(page, "x", 16, 16)
    row.remove:SetPoint("LEFT", row.tick, "RIGHT", 4, 0)
    row.remove:SetScript("OnClick", function()
        local kept = ns.AnnounceCustom()
        for i = #kept, 1, -1 do
            if kept[i] == row.spell then table.remove(kept, i) end
        end
        ns.AnnounceSpells()[row.spell] = nil
        if ns.BarExtras then ns.BarExtras:HearCasts() end
        page:Refresh()
    end)
    window:Hint(row.remove, "Take this spell off the list.")
    return row
end

function ns.BuildAnnouncePage(window, page, width)
    local title = T:Heading(page, "Announce")
    title:SetPoint("TOPLEFT", 16, -16)
    local about = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    about:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    about:SetWidth(width - 32)
    about:SetJustifyH("LEFT")
    about:SetText("Ticked spells say when you cast them, and again when they're ready.")

    local said = T:Text(page, "GameFontHighlight")
    said:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -16)
    said:SetText("Say in")
    page.channels = {}
    for i, pick in ipairs(CHANNELS) do
        local tick = T:Check(page, pick[1], function(self)
            ns.Set(pick[2], self:GetChecked())
            if ns.BarExtras then ns.BarExtras:HearCasts() end
            page:Preview()
        end)
        tick:SetPoint("LEFT", said, "LEFT", 70 + (i - 1) * CHANNEL_STEP, 0)
        tick.setting = pick[2]
        window:Hint(tick, pick[3])
        page.channels[i] = tick
    end

    -- When I'm sapped (Squirt, 23 Dec 2026): "Sapped!" as Sap lands on you,
    -- in the same chats (BarExtras.lua X:HearSap).
    local sap = T:Check(page, "When I'm sapped", function(self)
        ns.Set("announceSapped", self:GetChecked())
        if ns.BarExtras then ns.BarExtras:HearSap() end
    end)
    sap:SetPoint("TOPLEFT", said, "BOTTOMLEFT", 0, -14)
    window:Hint(sap, "Says \"Sapped!\" when a rogue saps you. Outside dungeons an alert comes up: click it, or press its key"
        .. " (Key Bindings, Forever Enhanced Cooldown Manager), to tell people near you.")
    page.sap = sap
    -- Move the alert (Squirt, 23 Dec 2026): shows it to drag, a click on it to finish.
    local move = T:Button(page, "Move the alert", 110, 20)
    move:SetPoint("LEFT", sap, "LEFT", 220, 0)
    move:SetScript("OnClick", function() if ns.BarExtras then ns.BarExtras:MoveSap(true) end end)
    window:Hint(move, "Shows the sapped alert so you can drag it where you want it. Click it to finish.")
    page:HookScript("OnHide", function() if ns.BarExtras then ns.BarExtras:MoveSap(false) end end)

    -- Your own words (Squirt, 23 Dec 2026), %spell% the spell's name, kept
    -- as you press Enter or click away; emptied, the words it started with.
    -- Beside them, how they'll look in chat.
    local words = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    words:SetPoint("TOPLEFT", sap, "BOTTOMLEFT", 0, -20)
    words:SetText("YOUR WORDS")
    page.lines = {}
    for i, pick in ipairs({ { "When cast", "announceUsed" }, { "When ready", "announceReady" } }) do
        local label = T:Text(page, "GameFontHighlight")
        label:SetPoint("TOPLEFT", words, "BOTTOMLEFT", 0, -10 - (i - 1) * LINE)
        label:SetText(pick[1])
        local box = T:Input(page, ns.DEFAULTS[pick[2]], 200)
        box:SetPoint("LEFT", label, "LEFT", 90, 0)
        box:SetMaxLetters(120)
        local function Keep(self)
            local text = (self:GetText() or ""):match("^%s*(.-)%s*$")
            ns.Set(pick[2], text ~= "" and text or ns.DEFAULTS[pick[2]])
            page:Preview()
        end
        box:HookScript("OnEnterPressed", Keep)
        box:HookScript("OnEditFocusLost", Keep)
        box:HookScript("OnTextChanged", function(self, typed) if typed then page:Preview(self, pick[2]) end end)
        window:Hint(box, "Your own words. %spell% is the spell's name. Press Enter to keep them; empty it for the words it started with.")
        box.setting = pick[2]
        page.lines[i] = box
    end
    local example = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    example:SetPoint("TOPLEFT", words, "BOTTOMLEFT", 330, -6)
    example:SetText("How it looks in chat")
    page.preview = T:Text(page, "GameFontHighlightSmall")
    page.preview:SetPoint("TOPLEFT", example, "BOTTOMLEFT", 0, -6)
    page.preview:SetWidth(260)
    page.preview:SetJustifyH("LEFT")
    page.preview:SetSpacing(4)

    -- Your spells: your class's list, then any you added, three across, each
    -- with its icon. A spell of your own goes on by its name, ticked.
    local heading = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    heading:SetPoint("TOPLEFT", words, "BOTTOMLEFT", 0, -16 - 2 * LINE)
    heading:SetText("YOUR SPELLS")
    local add = T:Input(page, "Add a spell, then Enter", 180)
    add:SetPoint("LEFT", heading, "LEFT", 330, 0)
    add:SetMaxLetters(60)
    add:HookScript("OnEnterPressed", function(self)
        local name = (self:GetText() or ""):match("^%s*(.-)%s*$")
        self:SetText("")
        self.placeholder:Show()
        if name == "" then return end
        local kept, have = ns.AnnounceCustom(), false
        for _, spell in ipairs(ns.AnnounceList()) do if spell:lower() == name:lower() then have = spell end end
        for _, spell in ipairs(kept) do if spell:lower() == name:lower() then have = spell end end
        if not have then kept[#kept + 1] = name end
        ns.AnnounceSpells()[have or name] = true
        if ns.BarExtras then ns.BarExtras:HearCasts() end
        page:Refresh()
    end)
    window:Hint(add, "Type a spell that isn't on the list, like Blind, and press Enter. It's said like the rest.")
    page.add = add
    page.none = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    page.none:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -12)
    page.none:SetText(ns.RETAIL and "No spells with a long cooldown yet. Add a spell above."
        or "Nothing on the list for your class yet. Add a spell above.")
    page.rows = {}

    -- The two lines as chat shows them: yours, or the one being typed.
    function page:Preview(typing, key)
        local me = UnitName and UnitName("player") or "You"
        if issecretvalue and issecretvalue(me) then me = "You" end
        local spell = ns.AnnounceList()[1] or "Kick"
        local function Said(setting)
            local text = (typing and key == setting) and typing:GetText() or ns.Get(setting)
            text = tostring(text or ""):match("^%s*(.-)%s*$")
            if text == "" then text = ns.DEFAULTS[setting] end
            return (text:gsub("%%spell%%", function() return spell end):gsub("|", ""))
        end
        local how = ns.Get("announceYell") == true and not (ns.Get("announceSay") == true) and "yells" or "says"
        self.preview:SetText(("[%s] %s: %s\n[%s] %s: %s"):format(me, how, Said("announceUsed"), me, how, Said("announceReady")))
    end

    function page:Refresh()
        for _, tick in ipairs(self.channels) do tick:SetChecked(ns.Get(tick.setting) == true) end
        self.sap:SetChecked(ns.Get("announceSapped") == true)
        for _, box in ipairs(self.lines) do
            if not box:HasFocus() then
                local text = ns.Get(box.setting)
                box:SetText(text == ns.DEFAULTS[box.setting] and "" or text)
                box.placeholder:SetShown(box:GetText() == "")
            end
        end
        self:Preview()
        -- The grid: the list's spells, then yours with an x each.
        local picked, list, own = ns.AnnounceSpells(), {}, {}
        for _, name in ipairs(ns.AnnounceList()) do list[#list + 1] = name end
        for _, name in ipairs(ns.AnnounceCustom()) do
            list[#list + 1] = name
            own[name] = true
        end
        for i, name in ipairs(list) do
            local row = self.rows[i] or Row(window, self)
            self.rows[i] = row
            row.spell = name
            local column, line = (i - 1) % 3, math.floor((i - 1) / 3)
            row.icon:ClearAllPoints()
            row.icon:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", column * COLUMN, -(10 + line * ROW))
            row.icon:SetTexture(Art(name))
            -- (A long name cut to its column, whole on hover, as on Proc alerts.)
            local text = row.tick.text
            text:SetWidth(0)
            text:SetWordWrap(false)
            text:SetText(name)
            local wide = math.min(text:GetStringWidth() or 0, COLUMN - ICON - 32 - (own[name] and 20 or 0))
            text:SetWidth(wide)
            row.tick:SetSize(18 + wide, 16)
            if not row.hinted then
                row.hinted = true
                window:Hint(row.tick, function() return row.spell end)
            end
            row.tick:SetChecked(picked[name] == true)
            row.icon:Show()
            row.tick:Show()
            row.remove:SetShown(own[name] == true)
        end
        for i = #list + 1, #self.rows do
            local row = self.rows[i]
            row.icon:Hide()
            row.tick:Hide()
            row.remove:Hide()
        end
        self.none:SetShown(#list == 0)
    end
end
