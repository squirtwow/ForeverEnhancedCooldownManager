-- The /ccm window: Search settings at the top of the list down the left
-- (Search.lua), then Presets, then your bars, each with a preview of its
-- icons, then the Look and General pages; the chosen page fills the rest.
-- A bar's page (BarPage.lua) shows its icons, its options and a spell list to
-- tick from. Drawn in the flat charcoal Theme style.
local _, ns = ...
local T = ns.Theme

local WIDTH, HEIGHT = 820, 560
local HEADER, FOOTER, NAV = 42, 28, 180
ns.WINDOW_HEADER, ns.WINDOW_FOOTER = HEADER, FOOTER -- for a bar page's spell panel (BarPage.lua)
local PREVIEW = 9 -- icons previewed under each bar's name
-- The bar list (LayBars): its first bar's top (under Presets and the Your
-- bars heading), each bar's room as always (a 39 high row and 2 under it,
-- since the pages went to tiles on 2 Dec 2026), each + Add a bar line's (12
-- high, and 2 under it), the least a bar's row ever takes (32 high with 12
-- px icons: past that the list scrolls), and the room kept at its right
-- for the scroll thumb while it does.
local LIST_TOP, BAR_STEP, PLUS_STEP, PLUS_HIGH, LEAST_STEP, THUMB_ROOM = 56, 41, 14, 12, 34, 8
-- The pages under the bars (Look to DoTs): each one's tile, and from one
-- row of tiles to the next.
local ITEM_HIGH, ITEM_STEP = 26, 28
-- Those tiles, two to a row (Squirt's pick, 2 Dec 2026, so the whole list
-- fits without scrolling): each one's width, and where each column starts.
local TILE = { width = 80, x = { 8, 92 } }
-- Presets, first in the list (PresetsItem): in from the list's sides, down
-- from its top, and as high as the pages under the bars. The search box
-- over it moves it, and LIST_TOP, down by the room it takes (BuildWindow).
local PRESETS_IN, PRESETS_TOP = 8, 6
local HEART = "Heart.tga" -- white on clear, tinted to the accent in the footer's credit
-- A list's scroll thumb, wherever there's one: the bar pages, Look and the profiles.
ns.SCROLL_NOTE = "Drag to scroll the list, or turn the mouse wheel over it."
-- The two pages under More that can be held out of the window for a release:
-- false keeps that page's row out of the list, and nothing else changes.
ns.FILL_PAGE_READY, ns.DOTS_PAGE_READY = true, true

local function Version()
    local version = ns.Version()
    return version == "dev" and version or "v" .. version
end

-- Pages ----------------------------------------------------------------------------

local function Detail(page, text, x, y, width)
    local detail = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    detail:SetPoint("TOPLEFT", x, y)
    detail:SetWidth(width or 420)
    detail:SetText(text)
    return detail
end

-- Look: Blizzard's Cooldown Manager and the Personal Resource Display
-- restyled, laid out like a bar's page: a
-- title row, a panel with a live preview bar, the choices under it, your
-- Tracked Bars to colour one by one, and the window's accent at the foot.
local SWATCH, SWATCH_GAP = 20, 6 -- colour swatches
local ROW, ROW_SWATCH = 24, 16 -- the list of Tracked Bars
-- The preview's icons, for the border and shadow.
local SAMPLE_ICONS = { "Spell_Nature_Lightning", "Ability_Rogue_Sprint", "Spell_Holy_FlashHeal", "Spell_Fire_Fireball" }
-- And keys on them, for the keybinds: made up, so the preview isn't tied to your own.
local SAMPLE_KEYS = { "1", "S2", "M4", "C3" }
local ICON, ICON_GAP = 26, 4
-- The font and bar texture choices: a short bar for each texture, and what
-- each one says on hover, then what they're used for.
local FILL_SWATCH = { 36, 20 }
local FONT_NOTES = {
    friz = "Friz Quadrata, the game's own font",
    arial = "Arial Narrow, plain and narrow",
    morpheus = "Morpheus, the game's storybook lettering",
    skurri = "Skurri, heavy like the game's big numbers",
    game = "Game font, your game's own, for names in any language",
    -- The free fonts that come with the addon (Media\Fonts).
    barlow = "Barlow Semi Condensed, narrow like road signs",
    saira = "Saira Semi Condensed, square and narrow",
    fira = "Fira Sans Condensed, narrow, with Cyrillic too",
    accidental = "Accidental Presidency, tall, narrow and bold",
}
ns.FONT_NOTES = FONT_NOTES -- and a spell's own font (BarPage.lua)
local FONT_USE = ", for countdowns, counts, keys and names on icons, and the text on your cast bar and Tracked Bars."
local TEXTURE_NOTES = {
    flat = "Flat colour",
    classic = "The game's classic unit frame bar",
    raid = "The game's raid frame bar",
    skills = "The game's skill bar, from the character sheet",
}
local TEXTURE_USE = " on your cast bar, swing timer and combo points, and the restyled Tracked Bars and resource display."
local DARK_LABEL = 66 -- room for the Darkness slider's label before its track
-- Ready glow's choices at the foot, and room for its label before them
-- (about seven units a letter in the game: "Ready glow" needs about 70).
local GLOW_PILLS, GLOW_LABEL = 200, 80

local function Swatch(parent, size, onClick)
    local swatch = CreateFrame("Button", nil, parent, "BackdropTemplate")
    swatch:SetSize(size, size)
    swatch:SetScript("OnClick", onClick)
    return swatch
end

-- Your class icon (or the class given's) on a texture; false where there's none to show.
local function ClassArt(icon, class)
    if not class then
        local _
        _, class = UnitClass("player")
    end
    if not class then return false end
    local atlas, coords = "classicon-" .. class:lower(), CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        icon:SetAtlas(atlas)
    elseif coords then
        icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        return false
    end
    return true
end

ns.ClassArt = ClassArt -- (a buff's classes in its panel: BarPage.lua)

-- Your class icon on the Class swatch, so it isn't taken for a second orange
-- (or whichever colour your class shares).
local function ClassIcon(swatch)
    local _, class = UnitClass("player")
    if not class then return end
    local icon = swatch:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    if not ClassArt(icon) then
        icon:Hide()
        return
    end
    swatch.icon = icon
end

-- A swatch in its colour, outlined in white when it's the one chosen.
local function PaintSwatch(swatch, colour, chosen)
    local border = chosen and { 1, 1, 1, 1 } or T.CONTROL_BORDER
    T:Flat(swatch, { colour[1], colour[2], colour[3], 1 }, border)
end

-- Colour rows ------------------------------------------------------------------------
-- Every colour row but the window's accent is one small swatch in the colour
-- in use, with a small arrow. Clicking it opens a pop-up under it, in the
-- window's flat look: Custom first, drawn as a rainbow, then the row's
-- named colours, the one chosen outlined in white. A named one is picked
-- the way the row always picked it (click it again for the row's default)
-- and the pop-up closes; Custom opens the game's colour picker for any
-- colour, kept beside the named ones (ns.CUSTOM). One pop-up at a time: it
-- closes on Escape, a click anywhere else, another page, its row going, or
-- the window closing.
local POP_SWATCH, POP_PAD, POP_GAP = 20, 6, 4
local POP_LEVEL = 68 -- over the Presets panel (64), under the tour (70) and Are you sure? (80)
local ARROW_ROOM = 12 -- a row's swatch: its colour, then its arrow
local WINDOW_STRATA = "FULLSCREEN_DIALOG"
-- Window size (the Look page; a player's ask): the window's scale, which
-- every pop-up, panel and the tour inside it follow, and which the small
-- strip, the link box and the ?'s tooltip (made on the screen, not in the
-- window) are given too, so they all line up. 1 at 100%.
local function WindowScale()
    local percent = ns.Get("windowScale")
    return (type(percent) == "number" and percent or 100) / 100
end
-- Custom's rainbow: round the colour wheel, red back to red.
local RAINBOW = { { 1, 0, 0 }, { 1, 1, 0 }, { 0, 1, 0 }, { 0, 1, 1 }, { 0, 0, 1 }, { 1, 0, 1 }, { 1, 0, 0 } }
local CUSTOM_NOTE = "Custom: any colour from the game's colour picker. Cancel puts back the old one."
local popupOpen -- the pop-up showing, if one is
local picking -- while the game's colour picker is open for a row: what the row had, and the colour last set

-- A texture fading from one colour to another, across or up.
local function Shade(texture, orientation, from, to)
    if CreateColor and texture.SetGradient then
        texture:SetGradient(orientation, CreateColor(from[1], from[2], from[3], from[4] or 1), CreateColor(to[1], to[2], to[3], to[4] or 1))
    elseif texture.SetGradientAlpha then
        texture:SetGradientAlpha(orientation, from[1], from[2], from[3], from[4] or 1, to[1], to[2], to[3], to[4] or 1)
    end
end

-- Custom's swatch: bands of the rainbow side by side, each fading into the
-- next, and darker toward the foot, inside its 1px edge.
local function Rainbow(swatch)
    local inner = POP_SWATCH - 2
    local band = inner / (#RAINBOW - 1)
    for i = 1, #RAINBOW - 1 do
        local strip = swatch:CreateTexture(nil, "ARTWORK")
        strip:SetTexture(ns.Style.FLAT)
        strip:SetPoint("TOPLEFT", 1 + (i - 1) * band, -1)
        strip:SetSize(band, inner)
        Shade(strip, "HORIZONTAL", RAINBOW[i], RAINBOW[i + 1])
    end
    local dark = swatch:CreateTexture(nil, "ARTWORK", nil, 1)
    dark:SetTexture(ns.Style.FLAT)
    dark:SetPoint("TOPLEFT", 1, -1)
    dark:SetPoint("BOTTOMRIGHT", -1, 1)
    Shade(dark, "VERTICAL", { 0, 0, 0, .5 }, { 0, 0, 0, 0 })
end

-- However the pop-up closes (Escape hides it itself): forgotten, and the
-- window's name is the window's again.
local function Forget(popup)
    if popupOpen == popup then popupOpen = nil end
    local name = popup.escape
    popup.escape = nil
    if name and _G[name] == popup then _G[name] = popup.window end
    pcall(popup.UnregisterEvent, popup, "GLOBAL_MOUSE_DOWN")
end

local function ClosePopup()
    local popup = popupOpen
    if not popup then return end
    Forget(popup)
    popup:Hide()
end

-- A row's swatch in the colour in use, with your class icon on it for
-- Class, and its pop-up's swatches, the one chosen outlined.
local function PaintChoice(button)
    local spec = button.spec
    local chosen, colour = spec.chosen(), spec.shown()
    button.fill:SetColorTexture(colour[1], colour[2], colour[3], 1)
    button.icon:SetShown(chosen == "class" and button.icon.art == true)
    for _, swatch in ipairs(button.swatches) do PaintSwatch(swatch, spec.colourOf(swatch.key), swatch.key == chosen) end
    local edge = chosen == ns.CUSTOM and { 1, 1, 1, 1 } or T.CONTROL_BORDER
    button.custom:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
end

-- Shown as the one pop-up up (OpenPopup, and a page's own: PagePopup).
local function Raise(popup, window)
    popup:Show()
    popupOpen = popup
    -- Escape closes the pop-up alone. The game's Escape hides every window
    -- on its list by name (UISpecialFrames, read in its own secure call), so
    -- while the pop-up is up the window's name stands for the pop-up: one
    -- Escape hides only that, and the name is the window's again as it closes.
    local name = window:GetName()
    if name and _G[name] == window then
        _G[name] = popup
        popup.escape = name
    end
    -- And a click anywhere else, which the game tells any frame that asks.
    pcall(popup.RegisterEvent, popup, "GLOBAL_MOUSE_DOWN")
end

-- Under its swatch, or over it where the window's foot is too close (the
-- Each bar list's last rows).
local function OpenPopup(button)
    ClosePopup()
    local popup, window = button.popup, button.window
    button:Paint() -- a colour row's swatches, or a font row's list (FontChoice)
    popup:ClearAllPoints()
    local bottom, floor = button:GetBottom(), window:GetBottom()
    if type(bottom) == "number" and type(floor) == "number" and bottom - popup:GetHeight() - 4 < floor + FOOTER then
        popup:SetPoint("BOTTOMLEFT", button, "TOPLEFT", 0, 4)
    else
        popup:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
    end
    Raise(popup, window)
end

-- The game's colour picker, open for a row's Custom. While it's open the
-- window steps down a layer, under it (the picker is one of the game's
-- dialogs), and back up as it closes. Only its own setup call is used.
local function EndPicking(window)
    picking = nil
    window.colourWatch:Hide()
    if window.stepped then
        window.stepped = nil
        window:SetFrameStrata(WINDOW_STRATA)
    end
end

-- Whether the game's interface is in gamepad mode now. Then the picker sets
-- up gamepad buttons as it opens (override bindings), and bindings changed
-- from an addon's click leave the game's own code erroring in Forever, so
-- Custom waits for the mouse and keyboard.
local function GamepadMode()
    local style = C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle
    local pad = Enum and Enum.InputDeviceInterfaceType and Enum.InputDeviceInterfaceType.Gamepad
    if type(style) ~= "function" or pad == nil then return false end
    local ok, current = pcall(style)
    return ok and current == pad
end

-- The row's colour follows the picker as you pick (each new colour Custom,
-- kept beside the named ones), from the custom colour it kept or else the
-- one in use; Cancel or a click outside the picker puts back what the row
-- had. (Escape, by the game's source, hides the picker through its Escape
-- list, which calls neither: the colour picked so far stays, as for the
-- game's own pickers.)
-- Out of combat, and not in gamepad mode.
local function PickCustom(button)
    local window, spec = button.window, button.spec
    ClosePopup()
    if InCombatLockdown() then
        window:Say("Finish combat first, then pick a custom colour.")
        return window:Refresh()
    end
    local picker = _G.ColorPickerFrame
    if type(picker) ~= "table" or (type(picker.SetupColorPickerAndShow) ~= "function" and type(picker.SetColorRGB) ~= "function") then
        window:Say("The game's colour picker isn't there. Pick one of the other colours instead.")
        return window:Refresh()
    end
    if GamepadMode() then
        window:Say("Custom needs the mouse and keyboard, not the gamepad. Pick one of the other colours instead.")
        return window:Refresh()
    end
    if picking then EndPicking(window) end -- one row at a time: the one before keeps its colour
    local kept = ns.Hex(spec.custom())
    local start = kept and ns.HexColour("#" .. kept) or spec.shown()
    local session = { key = spec.chosen(), hex = spec.custom(), last = T:Hex(spec.shown()) }
    picking = session
    local function Follow()
        if picking ~= session then return end
        local ok, r, g, b = pcall(picker.GetColorRGB, picker)
        if not (ok and type(r) == "number" and type(g) == "number" and type(b) == "number") then return end
        local hex = T:Hex({ r, g, b })
        if hex == session.last then return end
        session.last = hex
        spec.setCustom(hex)
    end
    local function Cancel()
        if picking ~= session then return end
        spec.restore(session.key, session.hex)
        EndPicking(window)
    end
    window.stepped = true
    window:SetFrameStrata("HIGH")
    local info = { r = start[1], g = start[2], b = start[3], hasOpacity = false, swatchFunc = Follow, cancelFunc = Cancel }
    local opened
    if type(picker.SetupColorPickerAndShow) == "function" then
        opened = pcall(picker.SetupColorPickerAndShow, picker, info)
    else
        -- An older picker: its own fields, then shown.
        picker.func, picker.swatchFunc, picker.cancelFunc, picker.hasOpacity = Follow, Follow, Cancel, false
        picker.previousValues = { r = start[1], g = start[2], b = start[3] }
        opened = pcall(picker.SetColorRGB, picker, start[1], start[2], start[3]) and pcall(picker.Show, picker)
    end
    if not opened then
        Cancel()
        window:Say("The game's colour picker didn't open. Pick one of the other colours instead.")
        return window:Refresh()
    end
    window.colourWatch:Show()
end

-- Watches for the picker closing (OK keeps the colour), on the screen
-- rather than the window, so it still sees it with the window shut.
local function Watch(window)
    if window.colourWatch then return end
    local watch = CreateFrame("Frame", nil, UIParent)
    watch:SetSize(1, 1)
    watch:SetPoint("TOPLEFT")
    watch:Hide()
    watch:SetScript("OnUpdate", function()
        local picker = _G.ColorPickerFrame
        if not (type(picker) == "table" and picker:IsShown()) then EndPicking(window) end
    end)
    window.colourWatch = watch
end

-- A colour row's swatch and its pop-up; the row places the swatch. spec:
-- keys (its named colours, in order), colourOf(key) (each one's colour),
-- chosen() (the key in use: a named one, Custom, or the row's default),
-- shown() (the colour in use now), pick(key) (a named one clicked, the row's
-- own way), note (each named one's hover: text, or a function of its key),
-- about (the swatch's own hover), and for Custom: custom() (the colour kept
-- beside, six hex digits or ""), setCustom(hex) (Custom, in that colour)
-- and restore(key, hex) (both back as they were). The pop-up's swatches are
-- .custom and .swatches (the named ones, in order); :Paint() shows the
-- choice, as the row's page refreshes.
local function ColourChoice(window, parent, size, spec)
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(size + ARROW_ROOM, size)
    T:Flat(button, T.CONTROL, T.CONTROL_BORDER)
    button.window, button.spec, button.Paint = window, spec, PaintChoice
    local fill = button:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetSize(size - 4, size - 4)
    button.fill = fill
    local icon = button:CreateTexture(nil, "OVERLAY")
    icon:SetAllPoints(fill)
    icon.art = ClassArt(icon)
    icon:Hide()
    button.icon = icon
    local arrow = button:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture(ns.MEDIA .. "TourArrow.tga")
    arrow:SetTexCoord(0, 1, 1, 0) -- pointing down
    arrow:SetSize(8, 5)
    arrow:SetPoint("RIGHT", -3, 0)
    arrow:SetVertexColor(T.MUTED[1], T.MUTED[2], T.MUTED[3], 1)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, .06)
    window:Hint(button, spec.about)

    -- The pop-up: on the window, so nothing on the page covers it.
    local count = #spec.keys + 1
    local popup = CreateFrame("Frame", nil, window, "BackdropTemplate")
    popup:SetSize(POP_PAD * 2 + count * POP_SWATCH + (count - 1) * POP_GAP, POP_PAD * 2 + POP_SWATCH)
    popup:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
    popup:SetFrameLevel(window:GetFrameLevel() + POP_LEVEL)
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true) -- what's under it isn't clicked by mistake
    T:Flat(popup, T.PANEL, T.CONTROL_BORDER)
    T:Paint(function(accent) popup:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    popup:Hide()
    popup.window, popup.owner = window, button
    popup:SetScript("OnHide", function(self)
        Forget(self)
        -- Gone with the window: hidden itself too, so it doesn't come back with it.
        if self:IsShown() then self:Hide() end
    end)
    popup:SetScript("OnEvent", function(self)
        -- A click outside it and its swatch (which opens and closes it).
        if popupOpen == self and not self:IsMouseOver() and not button:IsMouseOver() then ClosePopup() end
    end)
    window:Hint(popup, "Pick a colour, or Custom for any colour.")
    button.popup = popup
    local custom = Swatch(popup, POP_SWATCH, function() PickCustom(button) end)
    custom:SetPoint("TOPLEFT", POP_PAD, -POP_PAD)
    T:Flat(custom, { 0, 0, 0, 1 }, T.CONTROL_BORDER)
    Rainbow(custom)
    custom.key = ns.CUSTOM
    window:Hint(custom, CUSTOM_NOTE)
    button.custom = custom
    local swatches, note = {}, spec.note
    for i, key in ipairs(spec.keys) do
        local swatch = Swatch(popup, POP_SWATCH, function()
            ClosePopup()
            spec.pick(key)
        end)
        swatch:SetPoint("TOPLEFT", POP_PAD + i * (POP_SWATCH + POP_GAP), -POP_PAD)
        swatch.key = key
        if key == "class" then ClassIcon(swatch) end
        window:Hint(swatch, type(note) == "function" and function() return note(key) end or note)
        swatches[i] = swatch
    end
    button.swatches = swatches

    button:SetScript("OnClick", function(self)
        if popupOpen == self.popup then ClosePopup() else OpenPopup(self) end
    end)
    -- Its row gone (another page, its part switched off): the pop-up goes too.
    button:HookScript("OnHide", function(self)
        if popupOpen == self.popup then ClosePopup() end
    end)
    Watch(window)
    return button
end

-- A colour row for one of the look's settings (ns.COLOUR_SETTINGS): what
-- spec needs to read it and keep Custom's colour beside it, and changed()
-- after each change (to show it on your bars).
local function SettingChoice(setting, spec, changed)
    local kept = setting .. "Custom"
    spec.chosen = spec.chosen or function() return ns.Get(setting) end
    spec.custom = function() return ns.Get(kept) end
    spec.setCustom = function(hex)
        ns.SetMany(function()
            ns.Set(kept, hex)
            ns.Set(setting, ns.CUSTOM)
        end)
        changed()
    end
    spec.restore = function(key, hex)
        ns.SetMany(function()
            ns.Set(kept, hex)
            ns.Set(setting, key)
        end)
        changed()
    end
    return spec
end
-- Shared with the Cast bar, Raid Timers and bar pages.
ns.ColourChoice, ns.SettingChoice = ColourChoice, SettingChoice

-- Font rows ----------------------------------------------------------------------------
-- Every font choice (the Look page's, the Health and power text's, the
-- Presets' Make it yours, Raid Timers' and a spell's own) is one box with
-- the font in use, its name in its own face, and a small arrow: there are
-- more fonts than a row of buttons has room for. Clicking it opens a list
-- under it (over it near the window's foot), each font's name in its own
-- face, the one in use filled in the accent; a click picks one and closes
-- it. It closes as a colour row's pop-up does: Escape, a click elsewhere,
-- another page, its row going or the window closing. Its list's rows are
-- .buttons, each with its .key and .label, as a row of choices' are, and
-- :SetSelected(key) shows the choice.
local FONT_ROW, FONT_PAD = 18, 4
local FONT_LIST = 200 -- the list's narrowest

-- The box in the font chosen, and the list with it filled in.
local function PaintFonts(button)
    local spec, chosen = button.spec, button.selected
    if chosen ~= nil then
        button.label:SetFontObject(spec.face(chosen))
        button.label:SetText(spec.name(chosen))
        local c = T.TEXT
        button.label:SetTextColor(c[1], c[2], c[3])
    end
    local accent, on = T:Accent(), T:OnAccent()
    for _, row in ipairs(button.buttons) do
        local picked = row.key == chosen
        row.fill:SetShown(picked)
        T:Fill(row.fill, accent)
        row.label:SetFontObject(spec.face(row.key))
        local c = picked and on or T.TEXT
        row.label:SetTextColor(c[1], c[2], c[3])
    end
end

-- A font row's box and its list; the row places the box. spec: keys (in
-- order), name(key) (each one's name), note(key) (each one's hover: text,
-- or a function of its key), pick(key) (one clicked), about (the box's own
-- hover), and face(key) (the font its name is shown in: its own, unless
-- given).
local function FontChoice(window, parent, width, spec)
    spec.face = spec.face or function(key) return ns.Style:SampleFont(key) end
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width, 20)
    T:Flat(button, T.FIELD, T.CONTROL_BORDER)
    button.window, button.spec, button.Paint = window, spec, PaintFonts
    local label = button:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(spec.face(spec.keys[1]))
    label:SetPoint("LEFT", 8, 0)
    label:SetPoint("RIGHT", -18, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    button.label = label
    local arrow = button:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture(ns.MEDIA .. "TourArrow.tga")
    arrow:SetTexCoord(0, 1, 1, 0) -- pointing down
    arrow:SetSize(8, 5)
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetVertexColor(T.MUTED[1], T.MUTED[2], T.MUTED[3], 1)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, .06)
    window:Hint(button, spec.about)

    -- The list: on the window, so nothing on the page covers it.
    local across = math.max(width, FONT_LIST)
    local popup = CreateFrame("Frame", nil, window, "BackdropTemplate")
    popup:SetSize(across, FONT_PAD * 2 + #spec.keys * FONT_ROW)
    popup:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
    popup:SetFrameLevel(window:GetFrameLevel() + POP_LEVEL)
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    T:Flat(popup, T.PANEL, T.CONTROL_BORDER)
    T:Paint(function(accent) popup:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    popup:Hide()
    popup.window, popup.owner = window, button
    popup:SetScript("OnHide", function(self)
        Forget(self)
        if self:IsShown() then self:Hide() end
    end)
    popup:SetScript("OnEvent", function(self)
        if popupOpen == self and not self:IsMouseOver() and not button:IsMouseOver() then ClosePopup() end
    end)
    window:Hint(popup, "Pick a font.")
    button.popup = popup
    local rows, note = {}, spec.note
    for i, key in ipairs(spec.keys) do
        local row = CreateFrame("Button", nil, popup)
        row:SetSize(across - FONT_PAD * 2, FONT_ROW)
        row:SetPoint("TOPLEFT", FONT_PAD, -FONT_PAD - (i - 1) * FONT_ROW)
        row.fill = row:CreateTexture(nil, "BACKGROUND")
        row.fill:SetAllPoints()
        row.fill:Hide()
        local shine = row:CreateTexture(nil, "HIGHLIGHT")
        shine:SetAllPoints()
        shine:SetColorTexture(1, 1, 1, .08)
        row.label = row:CreateFontString(nil, "OVERLAY")
        row.label:SetFontObject(spec.face(key))
        row.label:SetPoint("LEFT", 8, 0)
        row.label:SetPoint("RIGHT", -8, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row.label:SetText(spec.name(key))
        row.key = key
        row:SetScript("OnClick", function()
            ClosePopup()
            spec.pick(key)
        end)
        window:Hint(row, type(note) == "function" and function() return note(key) end or note)
        rows[i] = row
    end
    button.buttons = rows

    button:SetScript("OnClick", function(self)
        if popupOpen == self.popup then ClosePopup() else OpenPopup(self) end
    end)
    button:HookScript("OnHide", function(self)
        if popupOpen == self.popup then ClosePopup() end
    end)
    function button:SetSelected(key)
        self.selected = key
        PaintFonts(self)
    end
    -- Greyed out and unclickable while it doesn't apply; still says why on hover.
    function button:SetUsable(usable)
        self:SetEnabled(usable)
        self:SetMotionScriptsWhileDisabled(true)
        self:SetAlpha(usable and 1 or .35)
        if not usable and popupOpen == self.popup then ClosePopup() end
    end
    T:Paint(function() if button.selected ~= nil then PaintFonts(button) end end)
    return button
end
ns.FontChoice = FontChoice

-- A page's own small pop-up (the Layout page's icon size box), in the same
-- look and one at a time with the colour and font ones. It closes as they
-- do: Escape, a click anywhere but on it or what opened it, another page or
-- the window closing. The page fills it and places it, then :Open(owner)
-- shows it (owner: what opened it), :Close() and :IsOpen().
local function PagePopup(window, width, height)
    local popup = CreateFrame("Frame", nil, window, "BackdropTemplate")
    popup:SetSize(width, height)
    popup:SetFrameLevel(window:GetFrameLevel() + POP_LEVEL)
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true) -- what's under it isn't clicked by mistake
    T:Flat(popup, T.PANEL, T.CONTROL_BORDER)
    T:Paint(function(accent) popup:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    popup:Hide()
    popup.window = window
    popup:SetScript("OnHide", function(self)
        Forget(self)
        if self:IsShown() then self:Hide() end
    end)
    popup:SetScript("OnEvent", function(self)
        local owner = self.owner
        if popupOpen == self and not self:IsMouseOver() and not (owner and owner:IsMouseOver()) then ClosePopup() end
    end)
    function popup:Open(owner)
        ClosePopup()
        self.owner = owner
        Raise(self, window)
    end
    function popup:Close()
        if popupOpen == self then ClosePopup() end
    end
    function popup:IsOpen()
        return popupOpen == self
    end
    return popup
end
ns.PagePopup = PagePopup

-- Health and power text --------------------------------------------------------------
-- A panel over the window from the Look page's Set up: where the text goes
-- on each of the display's bars and what it shows, how its numbers are
-- written, its size and its font, under a preview of two sample bars drawn
-- by the same code as the display's (Resource.lua). Each choice shows at
-- once on the preview, and on your bars while the Look page's tick is on:
-- while it's off, the panel says so, with a way to turn it on. Its shade
-- leaves the window's footer clear, so each control still says what it
-- does there. Made the first time it opens.
local PANEL_WIDTH = 540
local PANEL_PREVIEW_TOP = 38 -- the preview, under the title; the rows start 12 under it
local PANEL_ROW = 25 -- from one row to the next
local PANEL_ROW_TIGHT = 22 -- and the closest they go, to fit the window (TextPanel)
local PANEL_AT = 100 -- where each row's choices start, clear of its label
local PANEL_PILLS = 300 -- a row's choices
local PANEL_FONTS = 340 -- the fonts' six
local PANEL_SPOTS = 420 -- what a spot can show: up to seven, at the health bar's ends
local PREVIEW_BAR = { 260, 18 }
-- Each sample bar: its colour while it's Blizzard's own, how full it is, and
-- where; a druid's extra mana bar (in your power colour, as on the display)
-- and energy bar thinner, under them.
local SAMPLE_BARS = {
    health = { setting = "prdHealth", colour = { 0, .8, 0 }, fill = 84, y = -8 },
    power = { setting = "prdPower", colour = { 0, 0, 1 }, fill = 78, y = -30 },
    extra = { setting = "prdPower", colour = { 0, 0, 1 }, fill = 52, y = -52, height = 14 },
    energy = { setting = "prdEnergyColour", colour = { 1, 1, 0 }, fill = 80, y = -70, height = 9 },
}
-- The bars in the panel's Bar picker, and the preview's height for 2, 3 or 4.
local TEXT_BARS = { "health", "power", "extra", "energy" }
local TEXT_BAR_NAMES = { health = "Health", power = "Power", extra = "Extra mana", energy = "Energy" }
local PREVIEW_HEIGHT = { [2] = 56, [3] = 74, [4] = 88 }
-- (One line, so the panel keeps its room for the vertical power bar's Height row.)
local TEXT_NOTE = "Shown in and out of combat. Mana shows what you have now, not after your cast."
local AT_NOTES = {
    centre = "One text in the middle of your %s bar.",
    sides = "A pair at the ends of your %s bar. Long text is cut short rather than run into the other.",
    off = "No text on your %s bar.",
}
local FORMAT_NOTES = {
    none = "Nothing on this side.",
    value = "What you have now, like 4,321.",
    both = "What you have now and the most you can have, like 4,321 / 5,120.",
    percent = "As a percent, like 84%.",
    bare = "As a percent with no % sign, like 84. Full shows 100.",
    heals = "Heals on their way to you, like +1200. Blank while none are coming.",
    absorbs = "Shields on you, like (850) from Power Word: Shield. Blank while you have none.",
}
local NUMBER_NOTES = {
    full = "Numbers in full, like 4,321.",
    short = "Numbers shortened by the game, like 4.3K or 12K.",
}

-- A row of choices that sets key, with its label; each choice says what it does.
local function PanelPills(window, dialog, label, key, keys, names, width, notes, Changed)
    -- The fonts and what a spot shows, by their names' length (Percent (no sign) is long).
    local items = { fit = key == "prdTextFont" or names == ns.TEXT_FORMAT_NAMES }
    for _, choice in ipairs(keys) do items[#items + 1] = { key = choice, label = names[choice] } end
    local pills = T:Segmented(dialog, items, width, function(value)
        ns.Set(key, value)
        Changed()
    end)
    for _, button in ipairs(pills.buttons) do window:Hint(button, notes[button.key]) end
    local text = T:Text(dialog, "GameFontHighlight")
    text:SetText(label)
    return { key = key, pills = pills, parts = { { text, 16, -4 }, { pills, PANEL_AT, 0 } } }
end

-- A bar's rows: where its text goes, then what the middle, or each end,
-- shows; only while it's the bar picked (picked() gives its kind).
local function PanelBar(window, dialog, rows, kind, prefix, Changed, picked)
    local word = TEXT_BAR_NAMES[kind]
    local atNotes, centreKeys, centreNotes = {}, {}, {}
    for key, note in pairs(AT_NOTES) do atNotes[key] = note:format(word:lower()) end
    for _, key in ipairs(ns.TEXT_FORMAT_KEYS) do
        if key ~= "none" then
            centreKeys[#centreKeys + 1] = key
            centreNotes[key] = FORMAT_NOTES[key]
        end
    end
    local at = prefix .. "At"
    local atRow = PanelPills(window, dialog, word, at, ns.TEXT_AT_KEYS, ns.TEXT_AT_NAMES, PANEL_PILLS, atNotes, Changed)
    atRow.when = function() return picked() == kind end
    rows[#rows + 1] = atRow
    local function Is(where) return function() return picked() == kind and ns.Get(at) == where end end
    -- The health bar's ends can show heals and shields too.
    local sides = kind == "health" and ns.TEXT_HEALTH_KEYS or ns.TEXT_FORMAT_KEYS
    for _, spot in ipairs({ { "Centre", centreKeys, centreNotes, "centre" }, { "Left", sides, FORMAT_NOTES, "sides" },
        { "Right", sides, FORMAT_NOTES, "sides" } }) do
        local row = PanelPills(window, dialog, spot[1], prefix .. spot[1], spot[2], ns.TEXT_FORMAT_NAMES, PANEL_SPOTS, spot[3], Changed)
        -- Under the bar's own row, its label set in and quieter.
        row.parts[1][2] = 28
        row.parts[1][1]:SetTextColor(T.MUTED[1], T.MUTED[2], T.MUTED[3])
        row.when = Is(spot[4])
        rows[#rows + 1] = row
    end
    -- Its own size, under them while it has text: a thin bar can keep small
    -- text while the others grow.
    local key = prefix .. "Size"
    local size = T:Slider(dialog, "Size", ns.TEXT_SIZE, 1, PANEL_AT - 28 + PANEL_PILLS + 40, function(value)
        ns.Set(key, value)
        Changed()
    end, PANEL_AT - 28)
    size.label:SetTextColor(T.MUTED[1], T.MUTED[2], T.MUTED[3])
    window:Hint(size, "The text's size on your " .. word:lower() .. " bar. Text too long for the bar is cut short.")
    rows[#rows + 1] = { parts = { { size, 28, 0 } }, size = size, kind = kind,
        when = function() return picked() == kind and ns.Get(at) ~= "off" end }
    return size
end

-- The preview: sample bars, health over power (and a druid's extra mana
-- and energy under them), in the Look page's texture and each bar's
-- colour, with their text.
local function PanelPreview(dialog)
    local tray = CreateFrame("Frame", nil, dialog, "BackdropTemplate")
    tray:SetPoint("TOPLEFT", 16, -PANEL_PREVIEW_TOP)
    tray:SetSize(PANEL_WIDTH - 32, PREVIEW_HEIGHT[2])
    T:Flat(tray, T.FIELD, T.BORDER)
    local bars = {}
    for kind, look in pairs(SAMPLE_BARS) do
        local bar = CreateFrame("StatusBar", nil, tray)
        bar:SetSize(PREVIEW_BAR[1], look.height or PREVIEW_BAR[2])
        bar:SetPoint("TOP", 0, look.y)
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(look.fill)
        bar.track = bar:CreateTexture(nil, "BACKGROUND")
        bar.track:SetAllPoints()
        bar.slots = ns.Resource:TextSlots(bar)
        bars[kind] = bar
    end
    return tray, bars
end

local function TextPanel(window)
    local shade = CreateFrame("Frame", nil, window)
    shade:SetPoint("TOPLEFT")
    shade:SetPoint("BOTTOMRIGHT", 0, FOOTER)
    -- Over the profile menu (60), under the tour (70) and Are you sure? (80).
    shade:SetFrameLevel(window:GetFrameLevel() + 64)
    shade:EnableMouse(true) -- nothing behind it can be clicked meanwhile
    local dim = shade:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, .45)
    shade:Hide()
    local dialog = CreateFrame("Frame", nil, shade, "BackdropTemplate")
    dialog:SetSize(PANEL_WIDTH, 320)
    -- Centred under the title bar, so its tallest (both warnings over a pair
    -- on each bar) still clears it.
    dialog:SetPoint("CENTER", 0, -HEADER / 2)
    T:Flat(dialog, T.PANEL, T.CONTROL_BORDER)
    shade.dialog = dialog
    local title = T:Heading(dialog, "Health and power text")
    title:SetPoint("TOPLEFT", 16, -16)
    local tray, preview = PanelPreview(dialog)
    shade.preview, shade.tray = preview, tray
    local function Changed()
        if ns.Resource then ns.Resource:Apply() end
        window:Refresh()
    end

    -- While the display is off: why there's no text on it, and a way to switch it on.
    local rows = {}
    local off = T:Text(dialog, "GameFontHighlightSmall", T.WARN)
    off:SetText("Your Personal Resource Display is off.")
    local turnOn = T:Button(dialog, "Turn on", 70, 18)
    turnOn:SetScript("OnClick", function() window.turnOnPersonal:Click() end)
    window:Hint(turnOn, "Switch your Personal Resource Display on (Options > Combat).")
    rows[1] = { parts = { { off, 16, -3 }, { turnOn, PANEL_WIDTH - 16 - 70, 0 } },
        when = function() return not ns.PersonalDisplayOn() end }
    shade.turnOn = turnOn
    -- While the Look page's tick is off: the choices show only on the
    -- preview, so say so, and a way to tick it from here.
    local textOff = T:Text(dialog, "GameFontHighlightSmall", T.WARN)
    textOff:SetText("The text is off on your bars.")
    local textOn = T:Button(dialog, "Turn on", 70, 18)
    textOn:SetScript("OnClick", function()
        if not ns.Get("prdText") then window.prdText:Click() end
    end)
    window:Hint(textOn, "Show this text on your bars, as ticking Health and power text on the Look page does.")
    rows[2] = { parts = { { textOff, 16, -3 }, { textOn, PANEL_WIDTH - 16 - 70, 0 } },
        when = function() return not ns.Get("prdText") end }
    shade.textOff, shade.textOn = textOff, textOn
    -- Which bar's text you're setting up: Health and Power, and for a druid
    -- the extra mana bar and, while it's ticked, the energy bar. Not saved:
    -- it opens on Health, and one you no longer have goes back to it.
    local _, class = UnitClass("player")
    local druid = class == "DRUID"
    local picked = "health"
    local function Has(kind)
        if kind == "extra" then return druid end
        if kind == "energy" then return druid and ns.Get("prdEnergy") == true end
        return true
    end
    local function Picked() return picked end
    shade.Has = Has
    local pickers = {}
    for count = 2, druid and 4 or 2 do
        local items = {}
        for i = 1, count do items[i] = { key = TEXT_BARS[i], label = TEXT_BAR_NAMES[TEXT_BARS[i]] } end
        local pills = T:Segmented(dialog, items, count == 2 and 180 or PANEL_PILLS + 40, function(kind)
            picked = kind
            shade:Refresh()
        end)
        for _, button in ipairs(pills.buttons) do window:Hint(button, "Which bar's text to set up. The preview shows them all.") end
        local label = T:Text(dialog, "GameFontHighlight")
        label:SetText("Bar")
        rows[#rows + 1] = { pills = pills, selected = Picked, parts = { { label, 16, -4 }, { pills, PANEL_AT, 0 } },
            when = function()
                local has = 2 + (Has("extra") and 1 or 0) + (Has("energy") and 1 or 0)
                return has == count
            end }
        pickers[count] = pills
    end
    shade.pickers = pickers
    local PREFIXES = { health = "prdHealth", power = "prdPower", extra = "prdExtra", energy = "prdEnergy" }
    local sizes = {}
    for _, kind in ipairs(TEXT_BARS) do sizes[kind] = PanelBar(window, dialog, rows, kind, PREFIXES[kind], Changed, Picked) end
    shade.sizes = sizes
    rows[#rows + 1] = PanelPills(window, dialog, "Numbers", "prdTextNumbers", ns.TEXT_NUMBER_KEYS, ns.TEXT_NUMBER_NAMES, 160,
        NUMBER_NOTES, Changed)
    -- The Look page's font first, its name in that font; then each of the
    -- others in its own face, in a list from one box (FontChoice).
    local fontChoice = FontChoice(window, dialog, PANEL_FONTS, {
        keys = ns.TEXT_FONT_KEYS,
        name = function(key) return key == "look" and "Look page" or ns.FONT_NAMES[key] end,
        face = function(key) return ns.Style:SampleFont(key == "look" and ns.Get("font") or key) end,
        note = function(key)
            if key == "look" then return "The font picked on the Look page, now " .. ns.FONT_NAMES[ns.Get("font")] .. "." end
            return FONT_NOTES[key] .. ", just for this text."
        end,
        pick = function(key)
            ns.Set("prdTextFont", key)
            Changed()
        end,
        about = "The font for this text: the Look page's, or one just for it. Click for the fonts.",
    })
    local fontLabel = T:Text(dialog, "GameFontHighlight")
    fontLabel:SetText("Font")
    local fonts = { key = "prdTextFont", pills = fontChoice, parts = { { fontLabel, 16, -4 }, { fontChoice, PANEL_AT, 0 } } }
    rows[#rows + 1] = fonts
    -- The bars themselves, under the text's choices (two players' ideas,
    -- 28 Nov 2026; ResourceExtras.lua): the Look page has no room left.
    local function Extra(label, key, note)
        local check = T:Check(dialog, label, function(self)
            ns.Set(key, self:GetChecked() and true or false)
            if ns.ResourceExtras then ns.ResourceExtras:Refresh() end
        end)
        window:Hint(check, note)
        return check
    end
    shade.byAmount = Extra("Colour by amount", "prdByAmount",
        "Your health bar turns yellow at half and red as it runs low. Your power bar keeps its colour and darkens as it empties.")
    shade.queued = Extra("Show queued swing cost", "prdQueued",
        "Heroic Strike, Cleave, Maul or Raptor Strike waiting for your next swing: what it will cost shows as a dark band"
        .. " at the end of your power bar until the swing goes off.")
    -- Show queued spell (terninn's ask, Squirt's yes, 6 Dec 2026), beside
    -- Show queued swing cost in the same row (a row more would leave the
    -- fullest panel taller than the window): an icon beside your cast bar.
    shade.queuedSpell = Extra("Show queued spell", "queuedSpell",
        "Shows the spell that goes off next as a small icon beside your cast bar: one queued during a cast, or Heroic Strike and"
        .. " the like waiting for your swing. Needs the cast bar or swing timer on.")
    -- (Retail has no swings to queue: no Show queued swing cost there.)
    if ns.RETAIL then
        shade.queued:Hide()
        rows[#rows + 1] = { parts = { { shade.byAmount, 16, 0 }, { shade.queuedSpell, 172, 0 } } }
    else
        rows[#rows + 1] = { parts = { { shade.byAmount, 16, 0 }, { shade.queued, 172, 0 }, { shade.queuedSpell, 372, 0 } } }
    end
    -- Highlight power (a player's idea, 9 Dec 2026; ResourceExtras.lua): the
    -- power bar in colours of its own at up to three levels, each with a
    -- glow if wanted. The row: the tick, Levels (its box, greyed until
    -- ticked) and the levels on, in short.
    local function Highlighted()
        if ns.ResourceExtras then ns.ResourceExtras:Refresh() end
        window:Refresh()
    end
    shade.highlight = T:Check(dialog, "Highlight power", function(self)
        ns.Set("prdHighlight", self:GetChecked() and true or false)
        Highlighted()
    end)
    window:Hint(shade.highlight, "Changes your power bar's colour at the levels you set under Levels.")
    shade.levelsButton = T:Button(dialog, "Levels", 80, 22)
    shade.levelsButton:SetMotionScriptsWhileDisabled(true)
    window:Hint(shade.levelsButton, function()
        if not ns.Get("prdHighlight") then return "Tick Highlight power first." end
        return "Set up to three levels, each with its own colour."
    end)
    shade.levelsSummary = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    shade.levelsSummary:SetWidth(PANEL_WIDTH - 262 - 16)
    shade.levelsSummary:SetJustifyH("LEFT")
    shade.levelsSummary:SetWordWrap(false)
    rows[#rows + 1] = { parts = { { shade.highlight, 16, -2 }, { shade.levelsButton, 172, 0 }, { shade.levelsSummary, 262, -5 } } }
    -- Show spell cost (a player's idea, 18 Dec 2026; ResourceExtras.lua): the
    -- tick, a box for the spell's name (or ID), and the spell found: its
    -- icon and what one cast costs.
    local function CostChanged()
        if ns.ResourceExtras then ns.ResourceExtras:Refresh() end
        shade:RefreshCost()
    end
    shade.cost = T:Check(dialog, "Show spell cost", function(self)
        ns.Set("prdCost", self:GetChecked() and true or false)
        CostChanged()
    end)
    window:Hint(shade.cost, "Shades what one cast of the spell costs at the end of your power bar, with a mark for each cast"
        .. " after it, so you can count the casts left.")
    local costSpell = T:Input(dialog, "Spell name or ID", 150)
    local function Typed(self)
        ns.Set("prdCostSpell", (self:GetText() or ""):match("^%s*(.-)%s*$"))
        CostChanged()
    end
    costSpell:HookScript("OnEnterPressed", Typed)
    costSpell:HookScript("OnEditFocusLost", Typed)
    window:Hint(costSpell, function()
        if not ns.Get("prdCost") then return "Tick Show spell cost first." end
        return "Type a spell you know, like Cat Form, then press Enter."
    end)
    shade.costSpell = costSpell
    shade.costIcon = dialog:CreateTexture(nil, "ARTWORK")
    shade.costIcon:SetSize(18, 18)
    shade.costFound = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    shade.costFound:SetWidth(PANEL_WIDTH - 354 - 16)
    shade.costFound:SetJustifyH("LEFT")
    shade.costFound:SetWordWrap(false)
    rows[#rows + 1] = { parts = { { shade.cost, 16, -2 }, { costSpell, 172, -1 }, { shade.costIcon, 330, -2 },
        { shade.costFound, 354, -5 } } }
    function shade:RefreshCost()
        local on = ns.Get("prdCost") == true
        self.cost:SetChecked(on)
        if not costSpell:HasFocus() then
            local saved = ns.Get("prdCostSpell")
            costSpell:SetText(type(saved) == "string" and saved or "")
            costSpell.placeholder:SetShown((costSpell:GetText() or "") == "")
        end
        costSpell:SetEnabled(on)
        costSpell:SetAlpha(on and 1 or .5)
        local name, icon, words
        if ns.ResourceExtras then name, icon, words = ns.ResourceExtras:CostInfo() end
        self.costIcon:SetTexture(icon)
        self.costIcon:SetShown(icon ~= nil)
        local typed = ns.Get("prdCostSpell")
        if name then
            self.costFound:SetText(words)
        elseif type(typed) == "string" and typed ~= "" then
            self.costFound:SetText("No spell you know by that name")
        else
            self.costFound:SetText("")
        end
        self.costFound:SetAlpha(on and 1 or .5)
    end

    -- The Levels box, in this panel's place while it's open (Squirt, 9 Dec
    -- 2026: over the panel, the panel's own controls showed through it) and
    -- under the colour pop-ups: a row per level (on, its level in percent,
    -- its colour, Glow), each greyed until that level is on. Done or closing
    -- this panel closes it, and the panel's back.
    local LEVEL_ROW, LEVELS_WIDTH = 28, 430
    local box = CreateFrame("Frame", nil, shade, "BackdropTemplate")
    box:SetFrameLevel(window:GetFrameLevel() + 65)
    box:SetSize(LEVELS_WIDTH, 44 + (#ns.HIGHLIGHT_LEVELS + 1) * LEVEL_ROW + 22 + 10 + 22 + 14)
    box:SetPoint("CENTER", dialog, "CENTER")
    box:EnableMouse(true)
    T:Flat(box, T.PANEL, T.CONTROL_BORDER)
    T:Paint(function(accent) box:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
    box:Hide()
    shade.levels = box
    local boxTitle = T:Heading(box, "Power levels")
    boxTitle:SetPoint("TOPLEFT", 16, -16)
    box.rows = {}
    for i, keys in ipairs(ns.HIGHLIGHT_LEVELS) do
        local row = {}
        local y = -44 - (i - 1) * LEVEL_ROW
        local LEVEL_OFF = "Tick Level " .. i .. " first."
        row.on = T:Check(box, "Level " .. i, function(self)
            ns.Set(keys.on, self:GetChecked() and true or false)
            Highlighted()
        end)
        row.on:SetPoint("TOPLEFT", 16, y - 2)
        window:Hint(row.on, "Turns this level on.")
        row.at = T:Slider(box, "At", ns.HIGHLIGHT_AT, 1, 200, function(value)
            ns.Set(keys.at, value)
            Highlighted()
        end, 24)
        row.at.value:SetWidth(36)
        local set = row.at.Set
        function row.at:Set(value)
            set(self, value)
            self.value:SetText(value .. "%")
        end
        row.at:SetPoint("TOPLEFT", 100, y)
        window:Hint(row.at, function()
            if not ns.Get(keys.on) then return LEVEL_OFF end
            return "Where the colour changes. 60% is 60 rage or energy."
        end)
        row.colour = ColourChoice(window, box, SWATCH, SettingChoice(keys.colour, {
            keys = ns.TIME_COLOUR_KEYS,
            colourOf = ns.TimeColour,
            shown = function() return ns.TimeColour(ns.ColourKey(keys.colour)) end,
            pick = function(key)
                ns.Set(keys.colour, key)
                Highlighted()
            end,
            note = function(key) return ns.TIME_COLOUR_NAMES[key] .. " from this level up." end,
            about = "The colour at this level. Click for the colours.",
        }, Highlighted))
        row.colour:SetPoint("TOPLEFT", 312, y)
        row.glow = T:Check(box, "Glow", function(self)
            ns.Set(keys.glow, self:GetChecked() and true or false)
            Highlighted()
        end)
        row.glow:SetPoint("TOPLEFT", 360, y - 2)
        window:Hint(row.glow, function()
            if not ns.Get(keys.on) then return LEVEL_OFF end
            return "The bar's edge pulses in this colour from this level up."
        end)
        box.rows[i] = row
    end
    -- Own colour at full (Squirt, 10 Dec 2026: a full rogue stays yellow).
    box.full = T:Check(box, "Own colour at full", function(self)
        ns.Set("prdHighFull", self:GetChecked() and true or false)
        Highlighted()
    end)
    box.full:SetPoint("TOPLEFT", 16, -44 - #ns.HIGHLIGHT_LEVELS * LEVEL_ROW - 2)
    window:Hint(box.full, "At full, the bar goes back to its usual colour, like yellow for energy.")
    local boxNote = T:Text(box, "GameFontHighlightSmall", T.MUTED)
    boxNote:SetWidth(LEVELS_WIDTH - 32)
    boxNote:SetJustifyH("LEFT")
    boxNote:SetPoint("TOPLEFT", 16, -44 - (#ns.HIGHLIGHT_LEVELS + 1) * LEVEL_ROW - 4)
    boxNote:SetText("The bar shows the highest level you've reached.")
    local boxDone = T:Button(box, "Done", 90, 22)
    boxDone:SetPoint("BOTTOMRIGHT", -16, 14)
    boxDone:SetScript("OnClick", function() box:Hide() end)
    window:Hint(boxDone, "Back to the text settings.")
    box.done = boxDone
    shade.levelsButton:SetScript("OnClick", function()
        dialog:Hide()
        box:Show()
        window:Refresh()
    end)
    box:SetScript("OnHide", function() dialog:Show() end)
    shade:HookScript("OnHide", function() box:Hide() end)

    -- The row's short list, lowest level first, and the box as saved.
    function shade:RefreshLevels()
        local high = ns.Get("prdHighlight") == true
        local button = self.levelsButton
        button:SetEnabled(high)
        button.usable = high
        button:SetAlpha(high and 1 or .35)
        if not high then box:Hide() end
        local on = {}
        for _, keys in ipairs(ns.HIGHLIGHT_LEVELS) do
            if ns.Get(keys.on) == true then
                local key = ns.Get(keys.colour)
                on[#on + 1] = { at = ns.Get(keys.at), name = key == ns.CUSTOM and ns.CUSTOM_NAME or ns.TIME_COLOUR_NAMES[key] or key }
            end
        end
        table.sort(on, function(a, b) return a.at < b.at end)
        local parts = {}
        for _, level in ipairs(on) do parts[#parts + 1] = level.at .. "% " .. level.name end
        self.levelsSummary:SetText(#parts > 0 and table.concat(parts, ", ") or "No levels on")
        self.levelsSummary:SetAlpha(high and 1 or .5)
        for i, keys in ipairs(ns.HIGHLIGHT_LEVELS) do
            local row, lit = box.rows[i], ns.Get(keys.on) == true
            row.on:SetChecked(lit)
            row.at:Set(ns.Get(keys.at))
            row.at:SetUsable(lit)
            row.colour:Paint()
            row.colour:SetAlpha(lit and 1 or .35)
            row.glow:SetChecked(ns.Get(keys.glow) == true)
            row.glow:SetUsable(lit)
        end
        box.full:SetChecked(ns.Get("prdHighFull") == true)
    end
    -- Your power standing upright beside your bars (a player's idea;
    -- Resource.lua), which side of them and how wide, greyed until ticked.
    local function Vertical()
        if ns.Resource then ns.Resource:Apply() end
        window:Refresh()
    end
    shade.vertical = T:Check(dialog, "Vertical power bar", function(self)
        ns.Set("prdVertical", self:GetChecked() and true or false)
        Vertical()
    end)
    window:Hint(shade.vertical, "Your power as an upright bar beside your bars. Tick Hide the flat bar to hide the display's own.")
    local sideLabel = T:Text(dialog, "GameFontHighlight")
    sideLabel:SetText("Side")
    local sideItems = {}
    for _, key in ipairs(ns.VERT_SIDES) do sideItems[#sideItems + 1] = { key = key, label = ns.VERT_SIDE_NAMES[key] } end
    shade.vertSide = T:Segmented(dialog, sideItems, 110, function(key)
        ns.Set("prdVertSide", key)
        Vertical()
    end)
    local VERT_OFF = "Tick Vertical power bar first."
    for _, button in ipairs(shade.vertSide.buttons) do
        window:Hint(button, function()
            if not ns.Get("prdVertical") then return VERT_OFF end
            return ns.VERT_SIDE_NAMES[button.key] .. " of your bars, nearer than vertical combo points on the same side."
        end)
    end
    shade.vertWidth = T:Slider(dialog, "Width", ns.VERT_WIDTH, 1, 190, function(value)
        ns.Set("prdVertWidth", value)
        Vertical()
    end, 50)
    window:Hint(shade.vertWidth, function()
        if not ns.Get("prdVertical") then return VERT_OFF end
        return "How wide the vertical power bar is. It's as tall as your stacked bars."
    end)
    rows[#rows + 1] = { key = "prdVertSide", pills = shade.vertSide,
        parts = { { shade.vertical, 16, -2 }, { sideLabel, 170, -4 }, { shade.vertSide, 205, 0 }, { shade.vertWidth, 334, 0 } } }
    -- How tall it stands, and the display's own power bar out of sight (Squirt,
    -- 3 Dec 2026: choose how big it is; two power bars is one too many).
    shade.vertHeight = T:Slider(dialog, "Height", ns.VERT_HEIGHT, 5, 190, function(value)
        ns.Set("prdVertHeight", value)
        Vertical()
    end, 50)
    shade.vertHeight.value:SetWidth(36)
    local setHeight = shade.vertHeight.Set
    function shade.vertHeight:Set(value)
        setHeight(self, value)
        self.value:SetText(value .. "%")
    end
    window:Hint(shade.vertHeight, function()
        if not ns.Get("prdVertical") then return VERT_OFF end
        return "How tall the vertical power bar is, as a share of your bars stacked on the Layout page, from their top."
    end)
    shade.hideFlat = T:Check(dialog, "Hide the flat bar", function(self)
        ns.Set("prdHideFlat", self:GetChecked() and true or false)
        Vertical()
    end)
    window:Hint(shade.hideFlat, function()
        if not ns.Get("prdVertical") then return VERT_OFF end
        return "Hides the display's own power bar while the vertical power bar is on. Its space stays."
    end)
    rows[#rows + 1] = { parts = { { shade.hideFlat, 16, -2 }, { shade.vertHeight, 334, 0 } } }
    shade.rows, shade.fonts = rows, fonts.pills

    -- The note beside Done rather than over it (9 Dec 2026: Highlight power's
    -- row would otherwise leave the fullest panel taller than the window).
    local note = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    note:SetWidth(PANEL_WIDTH - 32 - 100)
    note:SetText(TEXT_NOTE)
    local done = T:Button(dialog, "Done", 90, 22)
    done:SetPoint("BOTTOMRIGHT", -16, 14)
    done:SetScript("OnClick", function() shade:Hide() end)
    window:Hint(done, "Close this panel.")
    shade.done = done
    window:HookScript("OnHide", function() shade:Hide() end)

    -- The rows that apply, one under the next, and the panel as tall as they need.
    function shade:Refresh()
        if not Has(picked) then picked = "health" end
        -- The preview as tall as the bars you have, and the rows under it.
        local bars = 0
        for _, kind in ipairs(TEXT_BARS) do
            local has = Has(kind)
            preview[kind]:SetShown(has)
            if has then bars = bars + 1 end
        end
        tray:SetHeight(PREVIEW_HEIGHT[bars])
        local y = -(PANEL_PREVIEW_TOP + PREVIEW_HEIGHT[bars] + 12)
        -- Its rows closer when they'd leave the panel taller than the window
        -- under its title bar (a druid with every bar, 18 Dec 2026, once Show
        -- spell cost had a row), never under PANEL_ROW_TIGHT.
        local count = 0
        for _, row in ipairs(rows) do
            if row.when == nil or row.when() then count = count + 1 end
        end
        local noteHeight = math.max(22, note:GetStringHeight() or 24)
        local room = (window:GetHeight() or 0) - FOOTER - HEADER
        local over = -y + count * PANEL_ROW + 2 + noteHeight + 14 - room
        local pitch = PANEL_ROW
        if room > 0 and over > 0 and count > 0 then pitch = math.max(PANEL_ROW_TIGHT, PANEL_ROW - math.ceil(over / count)) end
        for _, row in ipairs(rows) do
            local shown = row.when == nil or row.when()
            for _, part in ipairs(row.parts) do
                local region = part[1]
                region:SetShown(shown)
                if shown then
                    region:ClearAllPoints()
                    region:SetPoint("TOPLEFT", part[2], y + part[3])
                end
            end
            if shown and row.pills then row.pills:SetSelected(row.selected and row.selected() or ns.Get(row.key)) end
            if shown then y = y - pitch end
        end
        for kind, slider in pairs(sizes) do slider:Set(ns.Resource:TextSize(kind)) end
        shade.byAmount:SetChecked(ns.Get("prdByAmount") == true)
        shade.queued:SetChecked(ns.Get("prdQueued") == true)
        shade.queuedSpell:SetChecked(ns.Get("queuedSpell") == true)
        shade.highlight:SetChecked(ns.Get("prdHighlight") == true)
        shade:RefreshLevels()
        shade:RefreshCost()
        local upright = ns.Get("prdVertical") == true
        shade.vertical:SetChecked(upright)
        shade.vertWidth:Set(ns.Get("prdVertWidth"))
        shade.vertSide:SetUsable(upright)
        shade.vertWidth:SetUsable(upright)
        shade.vertHeight:Set(ns.Get("prdVertHeight"))
        shade.vertHeight:SetUsable(upright)
        shade.hideFlat:SetChecked(ns.Get("prdHideFlat") == true)
        shade.hideFlat:SetUsable(upright)
        fonts.pills.buttons[1].label:SetFontObject(ns.Style:SampleFont(ns.Get("font")))
        note:ClearAllPoints()
        note:SetPoint("LEFT", dialog, "TOPLEFT", 16, y - 2 - noteHeight / 2)
        dialog:SetHeight(math.ceil(-y + 2 + noteHeight + 14))
        local texture = ns.Style:BarTexture()
        for kind, bar in pairs(preview) do
            local look = SAMPLE_BARS[kind]
            local key = look.setting and ns.ColourKey(look.setting) or "default"
            local colour = key ~= "default" and ns.Style:BarColour(key) or look.colour
            bar:SetStatusBarTexture(texture)
            ns.Style:FillColour(bar, colour, 1)
            bar.track:SetColorTexture(ns.Style:TrackColour())
            ns.Resource:WriteSample(bar.slots, kind)
        end
    end
    function shade:Open()
        self:Show()
        self:Refresh()
    end
    return shade
end

-- Icon details -----------------------------------------------------------------------
-- A panel over the window from the Look page's Icon details, beside the
-- preview's icons: the cooldown swipe's colour and how much of the icon
-- shows through it, the countdown numbers' size, colour, spot and text
-- (Timer text), and a line along the swipe's edge (Style.lua's Icon
-- details). Each shows at once
-- on the panel's own icons (their cooldowns running round, drawn by the
-- calls your bars' icons use), on your bars and on Blizzard's icons.
-- Everything starts as the icons always looked; Defaults puts it all back.
-- Then Key press glow, your bars' icons lit while you hold their key: a
-- part switched on or off like Keybinds on icons (ns.SHARE_PARTS), so
-- Defaults leaves it as it is.
-- Like the Health and power text panel, its shade leaves the footer clear.
-- Made the first time it opens.
-- (rows: how many rows of choices there are, Key press glow's the ninth, Tooltips on icons' the tenth; the note goes under them.)
local DETAIL = { width = 540, at = 110, row = 25, rows = 12, icon = 40, gap = 14, tray = { 38, 64 } }
local DETAIL_TIMES = { 9, 15, 24, 40 } -- each preview icon's cooldown, in seconds, round and round
local DETAIL_NOTE = "On your bars, and on Blizzard's icons with Apply this look to the Cooldown Manager on."
    .. " Icons, Key press glow and tooltips affect your bars only."

-- The preview: four icons in a row, each with a cooldown of the addon's
-- own going round, its key on it as on your bars.
local function DetailTray(dialog)
    local tray = CreateFrame("Frame", nil, dialog, "BackdropTemplate")
    tray:SetPoint("TOPLEFT", 16, -DETAIL.tray[1])
    tray:SetSize(DETAIL.width - 32, DETAIL.tray[2])
    T:Flat(tray, T.FIELD, T.BORDER)
    tray.icons = {}
    local across = #DETAIL_TIMES * (DETAIL.icon + DETAIL.gap) - DETAIL.gap
    for i, seconds in ipairs(DETAIL_TIMES) do
        local icon = CreateFrame("Frame", nil, tray)
        icon:SetSize(DETAIL.icon, DETAIL.icon)
        icon:SetPoint("LEFT", tray, "CENTER", -across / 2 + (i - 1) * (DETAIL.icon + DETAIL.gap), 0)
        local art = icon:CreateTexture(nil, "ARTWORK")
        art:SetAllPoints()
        art:SetTexture("Interface\\Icons\\" .. SAMPLE_ICONS[i])
        ns.Style:Zoom(art)
        local cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
        cooldown:SetAllPoints(art)
        cooldown:SetSwipeTexture(ns.Style.FLAT)
        cooldown:SetDrawBling(false)
        cooldown:SetHideCountdownNumbers(false)
        -- Each starts again as it ends, while the panel shows.
        cooldown:SetScript("OnCooldownDone", function(self)
            if tray:IsVisible() then self:SetCooldown(GetTime(), seconds) end
        end)
        local top = CreateFrame("Frame", nil, icon)
        top:SetAllPoints()
        top:SetFrameLevel(cooldown:GetFrameLevel() + 1)
        icon.cooldown, icon.seconds = cooldown, seconds
        icon.key = ns.Style:KeyText(top)
        icon.decor = ns.Style:Decor(icon, icon)
        icon.shape = ns.Style:ShapeKit(icon, art, { cooldown })
        tray.icons[i] = icon
    end
    return tray
end

-- The preview in the details picked, drawn by the calls your bars' icons use.
local function PaintDetails(tray)
    local S = ns.Style
    local border, shadow = S:DecorFor("icon", true)
    for i, icon in ipairs(tray.icons) do
        local cooldown = icon.cooldown
        S:Shape(icon.shape, DETAIL.icon)
        S:CooldownLook(cooldown)
        cooldown:SetCountdownFont(S:Countdown(DETAIL.icon))
        local lift = S:KeyLook(icon.key, icon, DETAIL.icon, S:CountdownSize(DETAIL.icon))
        local keyed = S:SetKey(icon.key, SAMPLE_KEYS[i])
        local get = cooldown.GetCountdownFontString
        S:KeyRoom(nil, nil, nil, type(get) == "function" and get(cooldown) or nil, cooldown, lift, keyed)
        S:ShowDecor(icon.decor, border, shadow)
    end
end

-- A row's label, at its left.
local function DetailLabel(dialog, text)
    local label = T:Text(dialog, "GameFontHighlight")
    label:SetText(text)
    return label
end

-- A slider whose value is a percent, "30%", with room for it up to its track.
local function DetailSlider(dialog, label, limits, width, labelWidth, onChange)
    local slider = T:Slider(dialog, label, limits, 5, width, onChange, labelWidth)
    slider.value:SetWidth(36)
    local set = slider.Set
    function slider:Set(value)
        set(self, value)
        self.value:SetText(value .. "%")
    end
    return slider
end

-- A colour row's swatch for one of the details, and the colour's name
-- beside it. Changed(): after each pick.
local function DetailColour(window, dialog, setting, keys, colourOf, names, about, note, Changed)
    local choice = ColourChoice(window, dialog, SWATCH, SettingChoice(setting, {
        keys = keys,
        colourOf = colourOf,
        shown = function() return colourOf(ns.ColourKey(setting)) end,
        pick = function(key)
            ns.Set(setting, key)
            Changed()
        end,
        note = function(key) return (key == "class" and "Your class colour" or names[key]) .. note end,
        about = about,
    }, Changed))
    choice.name = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    choice.name:SetPoint("LEFT", choice, "RIGHT", 8, 0)
    choice.names = names
    return choice
end

-- The swipe's row: its colour, and how much of the icon shows through it.
local function SwipeRow(window, dialog, Changed)
    local colour = DetailColour(window, dialog, "swipeColour", ns.SWIPE_COLOUR_KEYS, function(key) return ns.Style:SwipeColour(key) end,
        ns.SWIPE_COLOUR_NAMES, "The colour of the swipe going round each icon as it cools down. Click for the colours.",
        " for the swipe over each icon as it cools down.", Changed)
    local seeThrough = DetailSlider(dialog, "See-through", ns.SWIPE_SEE_THROUGH, 292, 92, function(value)
        ns.Set("swipeSeeThrough", value)
        Changed()
    end)
    window:Hint(seeThrough, "How much of each icon shows through the swipe. 30% is the default, 100% is no swipe.")
    return colour, seeThrough
end

-- The countdown's rows: its size and colour, then its spot on the icon.
local function CountdownRows(window, dialog, Changed)
    local size = DetailSlider(dialog, "Size", ns.COUNTDOWN_SIZE, 230, 40, function(value)
        ns.Set("countdownSize", value)
        Changed()
    end)
    window:Hint(size, "How big the countdown's numbers are. 100% is about half the icon, the default.")
    local colourLabel = DetailLabel(dialog, "Colour")
    local colour = DetailColour(window, dialog, "countdownColour", ns.COUNT_COLOUR_KEYS, ns.CountColour, ns.COUNT_COLOUR_NAMES,
        "The colour of the countdown's numbers. Click for the colours.", " for the countdown's numbers.", Changed)
    local items = { fit = true }
    for _, key in ipairs(ns.COUNTDOWN_SPOTS) do items[#items + 1] = { key = key, label = ns.COUNTDOWN_SPOT_NAMES[key] } end
    local spot = T:Segmented(dialog, items, DETAIL.width - 16 - DETAIL.at, function(key)
        ns.Set("countdownSpot", key)
        Changed()
    end)
    for _, button in ipairs(spot.buttons) do
        window:Hint(button, button.key == "CENTER" and "The countdown in the middle of each icon, the default."
            or ("The countdown at the " .. ns.COUNTDOWN_SPOT_NAMES[button.key]:lower() .. " of each icon. It can sit over a keybind"
                .. " or a count in the same spot."))
    end
    -- Its text (Timer text): as the game writes it, or minutes then seconds.
    local formats = {}
    for _, key in ipairs(ns.COUNTDOWN_FORMATS) do formats[#formats + 1] = { key = key, label = ns.COUNTDOWN_FORMAT_NAMES[key] } end
    local format = T:Segmented(dialog, formats, DETAIL.width - 16 - DETAIL.at, function(key)
        ns.Set("countdownFormat", key)
        Changed()
    end)
    for _, button in ipairs(format.buttons) do
        window:Hint(button, button.key == "game" and "The countdown as the game writes it, like 2:52. The default."
            or "Whole minutes, then seconds under a minute: 3m, 2m, 1m, then 59s. On your bars and Blizzard's icons.")
    end
    -- Its outline (a player's idea): thick as always, thin, or none.
    local outlines = {}
    for _, key in ipairs(ns.COUNTDOWN_OUTLINES) do outlines[#outlines + 1] = { key = key, label = ns.COUNTDOWN_OUTLINE_NAMES[key] } end
    local outline = T:Segmented(dialog, outlines, 240, function(key)
        ns.Set("countdownOutline", key)
        Changed()
    end)
    local OUTLINE_HINTS = {
        thick = "A heavier outline on bigger numbers, the default.",
        thin = "A light outline at every size, for softer numbers.",
        none = "No outline, only a soft shadow behind the numbers.",
    }
    for _, button in ipairs(outline.buttons) do window:Hint(button, OUTLINE_HINTS[button.key]) end
    return size, colourLabel, colour, spot, format, outline
end

-- The icons' row: square as your bars have always been, or drawn like
-- Blizzard's Cooldown Manager (Style.lua's Icons).
local function IconsRow(window, dialog, Changed)
    local items = {}
    for _, key in ipairs(ns.ICON_STYLE_KEYS) do items[#items + 1] = { key = key, label = ns.ICON_STYLE_NAMES[key] } end
    local style = T:Segmented(dialog, items, 160, function(key)
        ns.Set("iconStyle", key)
        Changed()
    end)
    for _, button in ipairs(style.buttons) do
        window:Hint(button, button.key == "square" and "Square icons with no frame, the default."
            or ("Your bars' icons drawn like Blizzard's Cooldown Manager: rounded, in its frame, with its swipe and range"
                .. " shadow. Its own rows sit 4 closer."))
    end
    return style
end

-- The edge line's row: the tick, and its colour while it's ticked.
local function EdgeRow(window, dialog, Changed)
    local tick = T:Check(dialog, "Edge line", function(self)
        ns.Set("swipeEdge", self:GetChecked())
        Changed()
    end)
    window:Hint(tick, "A bright line along the edge of the swipe as it goes round. Off, Blizzard's icons keep their own.")
    -- The game's own line shown in the pop-up as a pale gold, for the line it
    -- draws untinted.
    local colour = DetailColour(window, dialog, "edgeColour", ns.EDGE_COLOUR_KEYS, function(key)
        return key == "game" and { 1, .9, .62 } or ns.Style:EdgeColour(key)
    end, ns.EDGE_COLOUR_NAMES, function()
        if not ns.Get("swipeEdge") then return "Tick Edge line first." end
        return "The edge line's colour: the game's own, or tinted. Click for the colours."
    end, " for the edge line.", Changed)
    -- Greyed out and unclickable while the line is off; it still says why on hover.
    colour:SetMotionScriptsWhileDisabled(true)
    return tick, colour
end

-- Key press glow's row (Bars.lua, a player's idea): your bars' icons only,
-- off until ticked. Your action bars are read again first (Keybinds.lua),
-- as the keybinds' tick has it; unticked, every border goes out at once.
local function PressRow(window, dialog)
    local tick = T:Check(dialog, "Key press glow", function(self)
        ns.Set("keyPressGlow", self:GetChecked())
        if ns.Keybinds then ns.Keybinds:Update() end
        if ns.Bars then ns.Bars:ApplyKeyPress() end
        window:Refresh()
    end)
    window:Hint(tick, "A gold border on a Cooldowns or Utility icon while you hold its key, like a held action button.")
    return tick
end

-- Tooltips on icons (BarExtras.lua), in the row under: your bars' icons
-- only, off until ticked, in a fight too unless In combat too beside it is
-- unticked (greyed until the first is).
local function TipsRow(window, dialog)
    local tick = T:Check(dialog, "Tooltips on icons", function(self)
        if ns.BarExtras then ns.BarExtras:SetTips(self:GetChecked()) else ns.Set("iconTips", self:GetChecked()) end
        window:Refresh()
    end)
    window:Hint(tick, "Hovering an icon on your own bars shows its tooltip, like the game's, with its cooldown left."
        .. " The icons still let clicks through.")
    local fight = T:Check(dialog, "In combat too", function(self)
        ns.Set("iconTipsCombat", self:GetChecked())
        window:Refresh()
    end)
    window:Hint(fight, function()
        if not ns.Get("iconTips") then return "Tick Tooltips on icons first." end
        return "Shows the box in combat as well. Off, it only shows out of combat."
    end)
    return tick, fight
end

-- Totem time, beside it (IconAuras.lua, a player's idea): your bars' icons
-- only, off until ticked; unticked, every totem's time goes at once.
local function TotemRow(window, dialog)
    local tick = T:Check(dialog, "Totem time", function(self)
        ns.Set("totemTime", self:GetChecked())
        if ns.IconAuras then ns.IconAuras:ApplyTotems() end
        window:Refresh()
    end)
    window:Hint(tick, "Totem icons on your Cooldowns and Utility bars show the totem's time left while it stands.")
    return tick
end

-- Click a buff to cast it (BarExtras.lua, a player's idea), in a row of its
-- own under Tooltips on icons: off until ticked.
local function CastRow(window, dialog)
    local tick = T:Check(dialog, "Click a buff to cast it", function(self)
        if ns.BarExtras then ns.BarExtras:SetCasts(self:GetChecked()) else ns.Set("buffClickCast", self:GetChecked()) end
        window:Refresh()
    end)
    window:Hint(tick, "Click a buff on your Buffs bars to cast it, like Inner Fire once it runs out. Your own spells only."
        .. " Set up out of a fight.")
    return tick
end

-- Colour by time left on every countdown, and Decimals (Zalik's ask, 8 Dec
-- 2026): the tick, then the first colour, the first time, the middle
-- colour, the second time and the last colour, left to right as a countdown
-- runs down, as a spell's own box has them (BarPage.lua PanelTime); a
-- spell's own colours and Warn at win. Then a slider for tenths of a second
-- near the end (2.3), Off at 0. row.tick, row.parts, row.decimals;
-- row:Refresh() shows them as kept.
local TIME_ALL = { swatch = 20, arrow = 12, slider = 104, gap = 6, tick = 32 }
local TIME_ALL_KEYS = { "timeAllFirst", "timeAllSecond", "timeAllAbove", "timeAllMiddle", "timeAllLast" }
local function TimeAllRow(window, dialog, Changed)
    local row = {}
    local function Now()
        local now = {}
        for i, key in ipairs(TIME_ALL_KEYS) do now[i] = ns.Get(key) end
        return now
    end
    local function On() return ns.Get("timeAll") == true end
    row.tick = T:Check(dialog, "", function(self)
        ns.Set("timeAll", self:GetChecked())
        Changed()
    end)
    window:Hint(row.tick, "Countdowns change colour at the two times beside this. A spell's own Colour by time left or Warn at wins.")
    local function Colour(at, about, note)
        local key = TIME_ALL_KEYS[at]
        local choice = ns.ColourChoice(window, dialog, TIME_ALL.swatch, {
            keys = ns.TIME_COLOUR_KEYS,
            colourOf = ns.TimeColour,
            chosen = function()
                local kept = ns.Get(key)
                return ns.TIME_COLOURS[kept] and kept or ns.CUSTOM
            end,
            shown = function() return ns.TimeColour(ns.Get(key)) end,
            pick = function(picked)
                ns.Set(key, picked)
                Changed()
            end,
            note = function(picked) return ns.TIME_COLOUR_NAMES[picked] .. note end,
            about = function() return about end,
            custom = function()
                local kept = ns.Get(key)
                return ns.TIME_COLOURS[kept] and "" or tostring(kept):sub(2)
            end,
            setCustom = function(hex)
                ns.Set(key, "#" .. hex)
                Changed()
            end,
            restore = function(picked, hex)
                if picked == ns.CUSTOM then picked = ns.Hex(hex) and ("#" .. ns.Hex(hex)) or ns.DEFAULTS[key] end
                ns.Set(key, picked)
                Changed()
            end,
        })
        choice:SetMotionScriptsWhileDisabled(true)
        return choice
    end
    -- A time's slider in whole seconds ("10s"): the first stops a second over
    -- the second, the second a second under the first.
    local function Step(at, about)
        local slider = T:Slider(dialog, "", ns.TIME_STEP, 1, TIME_ALL.slider, function(value)
            local now = Now()
            if at == 1 and value <= now[2] then value = math.min(ns.TIME_STEP[2], now[2] + 1) end
            if at == 2 and value >= now[1] then value = math.max(ns.TIME_STEP[1], now[1] - 1) end
            ns.Set(TIME_ALL_KEYS[at], value)
            Changed()
        end, 0)
        slider.value:SetWidth(30)
        local set = slider.Set
        function slider:Set(value)
            set(self, value)
            self.value:SetText(value .. "s")
        end
        window:Hint(slider, function() return about(Now()) end)
        return slider
    end
    row.parts = {
        Colour(3, "Every countdown's colour above the first time. Click for the colours.", " above the first time."),
        Step(1, function(now) return ("The first time: under %ds left a countdown turns to the middle colour."):format(now[1]) end),
        Colour(4, "Every countdown's colour from the first time down to the second. Click for the colours.",
            " from the first time down to the second."),
        Step(2, function(now) return ("The second time: under %ds left a countdown takes the last colour, to the end."):format(now[2]) end),
        Colour(5, "Every countdown's colour under the second time, to the end. Click for the colours.",
            " under the second time, to the end."),
    }
    -- Decimals: tenths of a second under this many seconds, Off at 0.
    row.decimals = T:Slider(dialog, "", ns.COUNTDOWN_DECIMALS, 1, 160, function(value)
        ns.Set("countdownDecimals", value)
        Changed()
    end, 0)
    row.decimals.value:SetWidth(30)
    local set = row.decimals.Set
    function row.decimals:Set(value)
        set(self, value)
        self.value:SetText(value == 0 and "Off" or (value .. "s"))
    end
    window:Hint(row.decimals, "Tenths of a second near the end, like 2.3, below the time picked. 0 turns it off.")
    -- Placed on two rows by At(region, x, row, down): the colours on line, Decimals on the next.
    function row:Place(At, line)
        At(self.tick, DETAIL.at, line, 2)
        local x = DETAIL.at + TIME_ALL.tick
        for i, part in ipairs(self.parts) do
            At(part, x, line)
            x = x + (i % 2 == 1 and TIME_ALL.swatch + TIME_ALL.arrow or TIME_ALL.slider) + TIME_ALL.gap
        end
        At(self.decimals, DETAIL.at, line + 1)
    end
    function row:Refresh()
        local on, now = On(), Now()
        self.tick:SetChecked(on)
        self.parts[2]:Set(now[1])
        self.parts[4]:Set(now[2])
        for i, part in ipairs(self.parts) do
            if i % 2 == 0 then
                part:SetUsable(on)
            else
                part:Paint()
                part:SetEnabled(on)
                part:SetAlpha(on and 1 or .35)
            end
        end
        self.decimals:Set(ns.Get("countdownDecimals"))
    end
    return row
end

local function IconPanel(window)
    local shade = CreateFrame("Frame", nil, window)
    shade:SetPoint("TOPLEFT")
    shade:SetPoint("BOTTOMRIGHT", 0, FOOTER)
    -- Over the profile menu (60), under the tour (70) and Are you sure? (80).
    shade:SetFrameLevel(window:GetFrameLevel() + 64)
    shade:EnableMouse(true) -- nothing behind it can be clicked meanwhile
    local dim = shade:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, .45)
    shade:Hide()
    local dialog = CreateFrame("Frame", nil, shade, "BackdropTemplate")
    dialog:SetSize(DETAIL.width, 300)
    dialog:SetPoint("CENTER", 0, -HEADER / 2)
    T:Flat(dialog, T.PANEL, T.CONTROL_BORDER)
    shade.dialog = dialog
    local title = T:Heading(dialog, "Icon details")
    title:SetPoint("TOPLEFT", 16, -16)
    local quiet = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    quiet:SetPoint("LEFT", title, "RIGHT", 8, 0)
    quiet:SetText("the icons, swipe, countdown, edge line and key press glow")
    local tray = DetailTray(dialog)
    shade.tray = tray
    local function Changed()
        ns.Style:ApplyDetails()
        shade:Refresh()
        window:Refresh()
    end

    -- The rows, each a label at the left and its choices from DETAIL.at.
    local y = -(DETAIL.tray[1] + DETAIL.tray[2] + 14)
    local function At(region, x, row, down)
        region:SetPoint("TOPLEFT", x, y - row * DETAIL.row - (down or 0))
    end
    At(DetailLabel(dialog, "Icons"), 16, 0, 4)
    local iconStyle = IconsRow(window, dialog, Changed)
    At(iconStyle, DETAIL.at, 0)
    At(DetailLabel(dialog, "Swipe"), 16, 1, 4)
    local swipeColour, seeThrough = SwipeRow(window, dialog, Changed)
    At(swipeColour, DETAIL.at, 1)
    At(seeThrough, DETAIL.width - 16 - 292, 1)
    At(DetailLabel(dialog, "Countdown"), 16, 2, 4)
    local size, colourLabel, countdownColour, spot, format, outline = CountdownRows(window, dialog, Changed)
    At(size, DETAIL.at, 2)
    At(colourLabel, DETAIL.at + 248, 2, 4)
    At(countdownColour, DETAIL.at + 298, 2)
    -- The countdown's own two rows under it, their labels set in and quieter.
    for row, label in ipairs({ "Spot", "Text", "Outline", "Colours", "Decimals" }) do
        local text = DetailLabel(dialog, label)
        text:SetTextColor(T.MUTED[1], T.MUTED[2], T.MUTED[3])
        At(text, 28, row + 2, 4)
    end
    At(spot, DETAIL.at, 3)
    At(format, DETAIL.at, 4)
    At(outline, DETAIL.at, 5)
    local timeAll = TimeAllRow(window, dialog, Changed)
    timeAll:Place(At, 6)
    shade.timeAll = timeAll
    local edge, edgeColour = EdgeRow(window, dialog, Changed)
    At(edge, 16, 8, 2)
    At(edgeColour, DETAIL.at, 8)
    -- Big stacks in the middle beside it (Style.lua, a player's idea): buff icons only.
    local stacks = T:Check(dialog, "Big stacks in the middle", function(self)
        ns.Set("bigStacks", self:GetChecked())
        Changed()
    end)
    window:Hint(stacks, "Big stack count in the middle of buff icons, small countdown at the bottom. Not on Cooldowns or Utility.")
    At(stacks, DETAIL.at + 140, 8, 2)
    local press = PressRow(window, dialog)
    At(press, 16, 9, 2)
    local totem = TotemRow(window, dialog)
    At(totem, DETAIL.at + 140, 9, 2)
    shade.tips, shade.tipsFight = TipsRow(window, dialog)
    At(shade.tips, 16, 10, 2)
    At(shade.tipsFight, DETAIL.at + 140, 10, 2)
    shade.cast = CastRow(window, dialog)
    At(shade.cast, 16, 11, 2)
    shade.swipeColour, shade.seeThrough, shade.size, shade.countdownColour = swipeColour, seeThrough, size, countdownColour
    shade.spot, shade.format, shade.edge, shade.edgeColour, shade.outline = spot, format, edge, edgeColour, outline
    shade.iconStyle, shade.press, shade.totem, shade.stacks = iconStyle, press, totem, stacks

    local note = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    note:SetWidth(DETAIL.width - 32)
    note:SetText(DETAIL_NOTE)
    At(note, 16, DETAIL.rows, 4)
    local done = T:Button(dialog, "Done", 90, 22)
    done:SetPoint("BOTTOMRIGHT", -16, 14)
    done:SetScript("OnClick", function() shade:Hide() end)
    window:Hint(done, "Close this panel.")
    local defaults = T:Button(dialog, "Defaults", 90, 22)
    defaults:SetPoint("RIGHT", done, "LEFT", -6, 0)
    defaults:SetScript("OnClick", function()
        ns.SetMany(function()
            for _, key in ipairs(ns.ICON_DETAILS) do ns.Set(key, ns.DEFAULTS[key]) end
        end)
        Changed()
    end)
    window:Hint(defaults, "Puts everything here back to the default look. Your custom colour and Key press glow stay.")
    shade.done, shade.defaults = done, defaults
    window:HookScript("OnHide", function() shade:Hide() end)
    -- Tall enough for the note's lines: sized as it's made, and again each
    -- time it shows, as the other panels are (a hidden note may not have
    -- measured its lines yet).
    local function Height()
        dialog:SetHeight(math.ceil(-y + DETAIL.rows * DETAIL.row + 4 + math.max(24, note:GetStringHeight() or 0) + 10 + 22 + 14))
    end
    Height()

    -- The choices as they are now, and the preview.
    function shade:Refresh()
        Height()
        for _, choice in ipairs({ swipeColour, countdownColour, edgeColour }) do
            choice:Paint()
            local key = choice.spec.chosen()
            choice.name:SetText(key == ns.CUSTOM and ns.CUSTOM_NAME or choice.names[key] or "")
        end
        iconStyle:SetSelected(ns.Get("iconStyle"))
        seeThrough:Set(ns.Get("swipeSeeThrough"))
        size:Set(ns.Get("countdownSize"))
        spot:SetSelected(ns.Get("countdownSpot"))
        format:SetSelected(ns.Get("countdownFormat"))
        outline:SetSelected(ns.Get("countdownOutline"))
        shade.timeAll:Refresh()
        press:SetChecked(ns.Get("keyPressGlow"))
        totem:SetChecked(ns.Get("totemTime"))
        shade.tips:SetChecked(ns.Get("iconTips"))
        shade.tipsFight:SetChecked(ns.Get("iconTipsCombat"))
        shade.cast:SetChecked(ns.Get("buffClickCast"))
        shade.tipsFight:SetUsable(ns.Get("iconTips") == true)
        stacks:SetChecked(ns.Get("bigStacks"))
        local edgeOn = ns.Get("swipeEdge") == true
        edge:SetChecked(edgeOn)
        edgeColour:SetEnabled(edgeOn)
        edgeColour:SetAlpha(edgeOn and 1 or .35)
        edgeColour.name:SetAlpha(edgeOn and 1 or .35)
        local changed = false
        for _, key in ipairs(ns.ICON_DETAILS) do changed = changed or ns.Get(key) ~= ns.DEFAULTS[key] end
        defaults:SetEnabled(changed)
        defaults:SetAlpha(changed and 1 or .45)
        PaintDetails(tray)
    end
    -- Open: the preview's cooldowns start, each part way round.
    function shade:Open()
        self:Show()
        local now = GetTime()
        for i, icon in ipairs(tray.icons) do icon.cooldown:SetCooldown(now - icon.seconds * i / 5, icon.seconds) end
        self:Refresh()
    end
    return shade
end

-- Presets ----------------------------------------------------------------------------
-- A panel over the window from the Look page's Presets: Keep mine (your look
-- as it is), then each look (ProfileShare.lua's P.LOOKS). Picking one shows
-- it at once, live, on your own bars and in a large preview drawn by the
-- addon's own code (icons with keys, a Tracked Bar, the display's text, a
-- cast bar with tick marks), nothing saved until Apply: Done, a reload or
-- another page puts your look back. Make it yours swaps in a font and a
-- colour of your own. Then what to switch on with it, ticked as the look
-- suggests, those already on ticked and greyed; Apply, Undo and Done. Made
-- the first time it opens.
local PRESET_WIDTH = 620
local PRESET_TILE, PRESET_GAP = { 110, 24 }, 7
local PRESET_TRAY = { 76, 96 } -- the preview: where it starts, and how tall
local PRESET_OWN = 200 -- Make it yours: its font row, its colour row 26 under
local PRESET_TICKS = 276 -- where the Also turn on ticks start, two columns
local PRESET_ROW = 22
local PRESET_SWATCH = 18
local PRESET_TICK_AT = { .8, .6, .4, .2 } -- the cast bar's ticks: a channel of five

-- The preview: icons with keys, a Tracked Bar on the left; the display's
-- health and power with their text and a cast bar on the right. Each part
-- is the addon's own, so it shows a look exactly as your bars would.
local function PresetTray(dialog)
    local tray = CreateFrame("Frame", nil, dialog, "BackdropTemplate")
    tray:SetPoint("TOPLEFT", 16, -PRESET_TRAY[1])
    tray:SetSize(PRESET_WIDTH - 32, PRESET_TRAY[2])
    T:Flat(tray, T.FIELD, T.BORDER)
    tray.icons = {}
    for i = 1, 6 do
        local icon = CreateFrame("Frame", nil, tray)
        icon:SetSize(ICON, ICON)
        icon:SetPoint("TOPLEFT", 12 + (i - 1) * (ICON + ICON_GAP), -10)
        local texture = icon:CreateTexture(nil, "ARTWORK")
        texture:SetAllPoints()
        texture:SetTexture("Interface\\Icons\\" .. SAMPLE_ICONS[(i - 1) % #SAMPLE_ICONS + 1])
        ns.Style:Zoom(texture)
        icon.decor = ns.Style:Decor(icon, icon)
        icon.key = ns.Style:KeyText(icon)
        icon.shape = ns.Style:ShapeKit(icon, texture)
        tray.icons[i] = icon
    end
    if ns.Skin and ns.Skin.Sample then
        tray.tracked = ns.Skin:Sample(tray, 260)
        tray.tracked:SetPoint("TOPLEFT", 12, -52)
    end
    tray.bars = {}
    for i, kind in ipairs({ "health", "power" }) do
        local bar = CreateFrame("StatusBar", nil, tray)
        bar:SetSize(260, 14)
        bar:SetPoint("TOPLEFT", 310, -10 - (i - 1) * 18)
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(i == 1 and 84 or 78)
        bar.track = bar:CreateTexture(nil, "BACKGROUND")
        bar.track:SetAllPoints()
        bar.edge = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
        bar.edge:SetPoint("TOPLEFT", -1, 1)
        bar.edge:SetPoint("BOTTOMRIGHT", 1, -1)
        bar.edge:SetColorTexture(0, 0, 0, 1)
        bar.line = ns.Style:BlockLine(bar, bar, true)
        bar.kind = kind
        bar.slots = ns.Resource:TextSlots(bar, kind)
        tray.bars[i] = bar
    end
    if ns.CastBar then
        local cast = ns.CastBar:Make(tray)
        cast:SetPoint("TOPLEFT", 310, -50)
        cast:SetWidth(260)
        cast.icon:SetTexture("Interface\\Icons\\Spell_Shadow_LifeDrain02")
        cast.bar.name:SetText("Drain Life")
        cast.bar:SetMinMaxValues(0, 5)
        cast.bar:SetValue(3)
        tray.cast = cast
    end
    return tray
end

-- Paints the preview in the look showing now (a preset's while you pick).
local function PaintTray(tray)
    local S = ns.Style
    S:ApplyFont()
    local iconBorder, iconShadow = S:DecorFor("icon", true)
    for i, icon in ipairs(tray.icons) do
        S:Shape(icon.shape, ICON)
        S:ShowDecor(icon.decor, iconBorder, iconShadow)
        S:KeyLook(icon.key, icon, ICON, S:CountdownSize(ICON))
        S:SetKey(icon.key, ns.Get("keybinds") and SAMPLE_KEYS[(i - 1) % #SAMPLE_KEYS + 1] or nil)
    end
    if tray.tracked and ns.Skin then ns.Skin:ApplyBarLook() end
    local texture = S:BarTexture()
    for _, bar in ipairs(tray.bars) do
        local colour = bar.kind == "health" and { 0, .8, 0 } or { 0, 0, 1 }
        bar:SetStatusBarTexture(texture)
        S:FillColour(bar, colour, 1)
        bar.track:SetColorTexture(S:TrackColour())
        S:ShowBlockLine(bar.line)
        ns.Resource:WriteSample(bar.slots, bar.kind)
    end
    local cast = tray.cast
    if cast then
        local C = ns.CastBar
        C:Look(cast, true)
        C:Time(cast.bar.time, 3, 5)
        C:Marks(cast.bar, PRESET_TICK_AT)
        C:Lag(cast, .1, 180, true)
    end
end

local function PresetsPanel(window)
    local P = ns.ProfileShare
    local shade = CreateFrame("Frame", nil, window)
    shade:SetPoint("TOPLEFT")
    shade:SetPoint("BOTTOMRIGHT", 0, FOOTER)
    -- Over the profile menu (60), under the tour (70) and Are you sure? (80).
    shade:SetFrameLevel(window:GetFrameLevel() + 64)
    shade:EnableMouse(true)
    local dim = shade:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, .45)
    shade:Hide()
    local dialog = CreateFrame("Frame", nil, shade, "BackdropTemplate")
    dialog:SetSize(PRESET_WIDTH, 300)
    dialog:SetPoint("CENTER", 0, -HEADER / 2)
    T:Flat(dialog, T.PANEL, T.CONTROL_BORDER)
    shade.dialog = dialog
    local title = T:Heading(dialog, "Presets")
    title:SetPoint("TOPLEFT", 16, -16)
    local quiet = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    quiet:SetPoint("LEFT", title, "RIGHT", 8, 0)
    quiet:SetText("how everything looks, in one click")

    -- The looks: Keep mine, then each preset, as tiles in a row.
    local picked, chosen, own = "keep", {}, {}
    local looks = { { key = "keep", name = "Keep mine", about = "Your look as it is: change the font or colour below, or only switch on what you tick." } }
    for _, look in ipairs(P.LOOKS) do looks[#looks + 1] = look end
    local tiles = {}
    local Refresh, Show
    for i, look in ipairs(looks) do
        local tile = T:Button(dialog, look.name, PRESET_TILE[1], PRESET_TILE[2])
        tile:SetPoint("TOPLEFT", 16 + (i - 1) * (PRESET_TILE[1] + PRESET_GAP), -44)
        tile.key = look.key
        tile:SetScript("OnClick", function()
            picked, own = look.key, {}
            -- Its suggestions ticked, yours already on kept.
            chosen = {}
            for _, key in ipairs(look.extras or {}) do chosen[key] = true end
            Show()
        end)
        window:Hint(tile, look.name .. ": " .. look.about)
        tiles[i] = tile
    end
    shade.cards = tiles
    local tray = PresetTray(dialog)
    shade.tray = tray
    local about = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    about:SetPoint("TOPLEFT", 16, -(PRESET_TRAY[1] + PRESET_TRAY[2] + 8))
    about:SetWidth(PRESET_WIDTH - 32)
    about:SetJustifyH("LEFT")

    -- Make it yours: a font and a colour in place of the look's own.
    local function OwnLabel(text, y)
        local label = T:Text(dialog, "GameFontHighlight")
        label:SetPoint("TOPLEFT", 16, -y - 4)
        label:SetText(text)
    end
    OwnLabel("Font", PRESET_OWN)
    local fontKeys = { "look" }
    for _, key in ipairs(ns.FONT_KEYS) do fontKeys[#fontKeys + 1] = key end
    -- The look's own font's name in its face, the rest each in its own.
    local function LookFont()
        local look = P.LookValues(picked) or {}
        return look.font or ns.GetSaved("font")
    end
    local fonts = FontChoice(window, dialog, 240, {
        keys = fontKeys,
        name = function(key) return key == "look" and "Look's own" or ns.FONT_NAMES[key] end,
        face = function(key) return ns.Style:SampleFont(key == "look" and LookFont() or key) end,
        note = function(key)
            return key == "look" and "The font the look comes with." or (FONT_NOTES[key] .. ", in place of the look's.")
        end,
        pick = function(key)
            own.font = key ~= "look" and key or nil
            Show()
        end,
        about = "A font for your numbers and text in place of the look's. Click for the fonts.",
    })
    fonts:SetPoint("TOPLEFT", 100, -PRESET_OWN)
    OwnLabel("Colour", PRESET_OWN + 26)
    local colourKeys = { "look" }
    for _, key in ipairs(ns.BAR_COLOUR_KEYS) do colourKeys[#colourKeys + 1] = key end
    -- The colour the look picked comes with (yours, for Keep mine).
    local function LookColour()
        local look = P.LookValues(picked) or {}
        return ns.Style:BarColour(look.barColour or ns.ColourKey("barColour", ns.GetSaved))
    end
    local colour = ColourChoice(window, dialog, PRESET_SWATCH, {
        keys = colourKeys,
        colourOf = function(key) return key == "look" and LookColour() or ns.Style:BarColour(key) end,
        chosen = function() return own.colour or "look" end,
        shown = function()
            if own.colour == ns.CUSTOM then return ns.HexColour("#" .. tostring(own.colourCustom)) or LookColour() end
            return own.colour and ns.Style:BarColour(own.colour) or LookColour()
        end,
        pick = function(key)
            own.colour = key ~= "look" and key or nil
            Show()
        end,
        note = function(key)
            return key == "look" and "The colour the look comes with." or (ns.BAR_COLOUR_NAMES[key]
                .. (key == "class" and " (your class colour)" or "") .. " for your bars, in place of the look's.")
        end,
        about = "A colour for your bars in place of the look's. Click for the colours.",
        -- Custom starts from the custom colour you have, if any.
        custom = function() return own.colourCustom or ns.GetSaved("barColourCustom") end,
        setCustom = function(hex)
            own.colour, own.colourCustom = ns.CUSTOM, hex
            Show()
        end,
        restore = function(key, hex)
            own.colour = key ~= "look" and key or nil
            own.colourCustom = ns.Hex(hex)
            Show()
        end,
    })
    colour:SetPoint("TOPLEFT", 100, -(PRESET_OWN + 26))
    shade.fonts, shade.colour, shade.swatches = fonts, colour, colour.swatches

    -- What to switch on with it: those for your class, in two columns,
    -- ticked as the look suggests; one already on shows ticked and can't be
    -- unticked here.
    local heading = T:Text(dialog, "GameFontHighlight")
    heading:SetPoint("TOPLEFT", 16, -(PRESET_TICKS - 22))
    heading:SetText("Also turn on")
    local headingNote = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    headingNote:SetPoint("LEFT", heading, "RIGHT", 8, 0)
    headingNote:SetText("ticked for you by the look; already on stays on")
    local _, class = UnitClass("player")
    local extras = P.ExtrasFor(class)
    local ticks, rows = {}, math.ceil(#extras / 2)
    for i, extra in ipairs(extras) do
        local check = T:Check(dialog, extra.label, function(self) chosen[extra.key] = self:GetChecked() or nil end)
        local column, row = math.floor((i - 1) / rows), (i - 1) % rows
        check:SetPoint("TOPLEFT", 16 + column * (PRESET_WIDTH - 32) / 2, -PRESET_TICKS - row * PRESET_ROW)
        check.extra = extra
        window:Hint(check, function()
            if P.ExtraOn(extra) then return extra.label .. " is already on." end
            return (extra.about or extra.label .. ".") .. " Switched on with this look when ticked."
        end)
        ticks[i] = check
    end
    shade.ticks = ticks

    -- What happened, under the ticks, over the buttons.
    local said = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    said:SetWidth(PRESET_WIDTH - 32)
    said:SetJustifyH("LEFT")
    said:SetPoint("TOPLEFT", 16, -(PRESET_TICKS + rows * PRESET_ROW + 4))
    local done = T:Button(dialog, "Done", 80, 22)
    done:SetPoint("BOTTOMRIGHT", -16, 14)
    done:SetScript("OnClick", function() shade:Hide() end)
    window:Hint(done, "Close this panel without applying the look.")
    local undo = T:Button(dialog, "Undo", 80, 22)
    undo:SetPoint("RIGHT", done, "LEFT", -6, 0)
    undo:SetScript("OnClick", function()
        local _, message = P.UndoLook()
        picked, chosen, own = "keep", {}, {}
        said:SetText(message)
        Refresh()
        window:Refresh()
    end)
    window:Hint(undo, "Put back the look you had before the presets, and switch off what they turned on.")
    local apply = T:Button(dialog, "Apply", 80, 22)
    apply:SetPoint("RIGHT", undo, "LEFT", -6, 0)
    apply:SetScript("OnClick", function()
        local _, message = P.ApplyLook(picked, chosen, own)
        said:SetText(message)
        Refresh()
        window:Refresh()
    end)
    window:Hint(apply, "Keep this look, and switch on what's ticked.")
    shade.apply, shade.undo, shade.done, shade.said = apply, undo, done, said
    window:HookScript("OnHide", function() shade:Hide() end)
    -- Closed without Apply (Done, another page, the window shut): your look back.
    shade:SetScript("OnHide", function()
        picked, own = "keep", {}
        if ns.Previewing() then P.PreviewLook(nil) end
    end)

    -- The choices as they are now, and the preview in the look showing.
    function Refresh()
        local selected
        for i, tile in ipairs(tiles) do
            local on = tile.key == picked
            if on then selected = looks[i] end
            local border = on and T:Accent() or T.CONTROL_BORDER
            tile:SetBackdropBorderColor(border[1], border[2], border[3], 1)
        end
        about:SetText(selected and selected.about or "")
        fonts:SetSelected(own.font or "look")
        colour:Paint()
        for _, check in ipairs(ticks) do
            local already = P.ExtraOn(check.extra)
            check:SetChecked(already or chosen[check.extra.key] == true)
            check:SetUsable(not already)
        end
        undo:SetEnabled(P.CanUndoLook())
        undo:SetAlpha(P.CanUndoLook() and 1 or .45)
        PaintTray(tray)
        dialog:SetHeight(math.ceil(PRESET_TICKS + rows * PRESET_ROW + 4 + (said:GetStringHeight() or 24) + 10 + 22 + 14))
    end
    -- The look picked (with yours swapped in) on your bars and the preview.
    function Show()
        P.PreviewLook(picked ~= "keep" and picked or next(own) and "keep" or nil, own)
        Refresh()
    end
    shade.Refresh = function() Refresh() end
    function shade:Open()
        picked, chosen, own = "keep", {}, {}
        said:SetText("Nothing changes until you Apply. Your bars, the window's accent and where things sit stay as they are.")
        self:Show()
        Refresh()
    end
    return shade
end

-- The Look page's tick for the display's text, and Set up beside it for the
-- panel above: at the foot of the right-hand column, level with the combo
-- points' tick, so the choices keep their height and the Each bar box its
-- room. Named like the panel, short enough for Set up to fit beside it.
-- Its Refresh keeps both up to date.
local function TextRow(window, Choice, x)
    local options = window.lookOptions
    local tick = Choice("Health and power text", "prdText", -181,
        "Your health and power as numbers on the resource display, in and out of combat.",
        function() if ns.Resource then ns.Resource:Apply() end end, x)
    local setUp = T:Button(options, "Set up", 64, 18)
    setUp:SetPoint("LEFT", tick, "RIGHT", 8, 0)
    setUp:SetScript("OnClick", function()
        window.textPanel = window.textPanel or TextPanel(window)
        window.textPanel:Open()
    end)
    window:Hint(setUp, "Your bars' text, with a preview. Also Colour by amount, Show queued swing cost and Vertical power bar.")
    window.prdText, window.prdTextSetUp = tick, setUp
    local row = {}
    function row:Refresh()
        tick:SetChecked(ns.Get("prdText"))
        local panel = window.textPanel
        if panel and panel:IsShown() then panel:Refresh() end
    end
    return row
end

-- A row of the Each bar list: its colour, for the bar it shows now
-- (row.entry: a Tracked Bar's spell, or one of the display's settings).
-- Picking the bar's own colour again goes back: to the colour for all
-- Tracked Bars, or Blizzard's own for the personal bars (entry.back, in
-- entry.base). Redraw shows each change.
local function EachChoice(row, Redraw)
    local function Entry() return row.entry or {} end
    local function SetBoth(setting, key, hex)
        ns.SetMany(function()
            ns.Set(setting .. "Custom", hex)
            ns.Set(setting, key)
        end)
    end
    return {
        keys = ns.BAR_COLOUR_KEYS,
        colourOf = function(key) return ns.Style:BarColour(key) end,
        chosen = function()
            local entry = Entry()
            if entry.spell then return (ns.BarChoiceFor(entry.spell)) end
            return entry.setting and ns.Get(entry.setting) or nil
        end,
        shown = function()
            local entry = Entry()
            if entry.spell then return ns.Style:BarColour(ns.BarColourFor(entry.spell) or ns.ColourKey("barColour")) end
            local key = entry.setting and ns.ColourKey(entry.setting) or "default"
            return key ~= "default" and ns.Style:BarColour(key) or entry.base or { 0, 0, 0 }
        end,
        pick = function(key)
            local entry = Entry()
            if entry.spell then
                ns.SetBarColour(entry.spell, ns.BarChoiceFor(entry.spell) ~= key and key or nil)
            elseif entry.setting then
                ns.Set(entry.setting, ns.Get(entry.setting) ~= key and key or "default")
            end
            Redraw()
        end,
        note = function()
            local entry = Entry()
            return entry.back and ("A colour for this bar. Click it again for " .. entry.back .. ".")
                or "A colour for this bar. Click it again to use the colour for all bars."
        end,
        about = function() return (row.name:GetText() or "This bar") .. ": its own colour. Click for the colours." end,
        custom = function()
            local entry = Entry()
            if entry.spell then
                local _, hex = ns.BarChoiceFor(entry.spell)
                return hex or ""
            end
            return entry.setting and ns.Get(entry.setting .. "Custom") or ""
        end,
        setCustom = function(hex)
            local entry = Entry()
            if entry.spell then
                ns.SetBarColour(entry.spell, ns.CUSTOM, hex)
            elseif entry.setting then
                SetBoth(entry.setting, ns.CUSTOM, hex)
            end
            Redraw()
        end,
        restore = function(key, hex)
            local entry = Entry()
            if entry.spell then
                ns.SetBarColour(entry.spell, key, hex)
            elseif entry.setting then
                SetBoth(entry.setting, key, hex)
            end
            Redraw()
        end,
    }
end

local function BuildLook(window, page, width)
    local inner = width - 32
    local function Redraw()
        if ns.Skin then ns.Skin:ApplyBarLook() end
        if ns.Resource then ns.Resource:Apply() end
        window:Refresh()
    end
    -- Borders and shadows reach Blizzard's icons, your bars and your cast bar.
    local function Redecorate()
        if ns.Skin then ns.Skin:ApplyDecor() end
        if ns.Bars then ns.Bars:ApplyDecor() end
        if ns.CastBar then ns.CastBar:Apply() end
        window:Refresh()
    end

    -- Title row; Presets at the right, and a reload beside it once one is needed.
    local title = T:Heading(page, "Look")
    title:SetPoint("TOPLEFT", 16, -16)
    local about = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    about:SetPoint("LEFT", title, "RIGHT", 10, 0)
    about:SetText("Restyled Cooldown Manager and resource display")
    local presets = T:Button(page, "Presets", 80, 20)
    presets:SetPoint("TOPRIGHT", -16, -12)
    presets:SetScript("OnClick", function()
        window.presetsPanel = window.presetsPanel or PresetsPanel(window)
        window.presetsPanel:Open()
    end)
    window:Hint(presets, "One-click looks for this page, your text and your cast bar.")
    window.presets = presets
    local off = T:Text(page, "GameFontHighlightSmall", T.WARN)
    off:SetPoint("LEFT", title, "RIGHT", 10, 0)
    off:SetText("Blizzard's Cooldown Manager is off.")
    window.off = off
    local function TurnOnManager()
        local on, why = ns.TurnOn("cooldownViewerEnabled")
        window:Say(on and "Blizzard's Cooldown Manager is on. Reload to finish." or why
            or "It couldn't be switched on here: Options > Gameplay > Advanced Options.")
        window:Refresh()
    end
    local managerOn = T:Button(page, "Turn on", 70, 18)
    managerOn:SetPoint("LEFT", off, "RIGHT", 8, 0)
    managerOn:SetScript("OnClick", TurnOnManager)
    window:Hint(managerOn, "Switch Blizzard's Cooldown Manager on (Options > Gameplay > Advanced Options).")
    window.turnOnManager = managerOn
    -- Straight from the click, while the window is still shown.
    local function Reload()
        if InCombatLockdown() then
            window:Say("Finish combat first, then reload.")
            window:Refresh()
            return
        end
        ReloadUI()
    end
    local reload = T:Button(page, "Reload to apply", 120, 20)
    reload:SetPoint("RIGHT", presets, "LEFT", -8, 0)
    reload:SetScript("OnClick", Reload)
    window:Hint(reload, "Reload your interface so the changes here take effect.")
    window.reload = reload

    -- The preview: a bar like Blizzard's, in the design and colour chosen.
    local tray = CreateFrame("Frame", nil, page, "BackdropTemplate")
    tray:SetPoint("TOPLEFT", 16, -38)
    tray:SetSize(inner, 48)
    T:Flat(tray, T.PANEL, T.BORDER)
    if ns.Skin and ns.Skin.Sample then
        window.preview = ns.Skin:Sample(tray, 300)
        window.preview:SetPoint("LEFT", tray, "LEFT", 12, 0)
    end
    -- And a few icons, for the border and shadow.
    local sample = CreateFrame("Frame", nil, tray)
    sample:SetSize(#SAMPLE_ICONS * (ICON + ICON_GAP) - ICON_GAP, ICON)
    sample:SetPoint("RIGHT", -18, 0)
    sample.decor = ns.Style:Decor(sample, sample)
    sample.icons = {}
    for i, art in ipairs(SAMPLE_ICONS) do
        local icon = CreateFrame("Frame", nil, sample)
        icon:SetSize(ICON, ICON)
        icon:SetPoint("LEFT", (i - 1) * (ICON + ICON_GAP), 0)
        local texture = icon:CreateTexture(nil, "ARTWORK")
        texture:SetAllPoints()
        texture:SetTexture("Interface\\Icons\\" .. art)
        ns.Style:Zoom(texture)
        icon.decor = ns.Style:Decor(icon, icon)
        icon.key = ns.Style:KeyText(icon)
        sample.icons[i] = icon
    end
    window.sampleIcons = sample
    -- Beside them, Icon details: the swipe, the countdown and the edge line
    -- on your icons and Blizzard's, and your icons' shape and Key press glow,
    -- in a panel over the window.
    local details = T:Button(tray, "Icon details", 96, 20)
    details:SetPoint("RIGHT", sample, "LEFT", -14, 0)
    details:SetScript("OnClick", function()
        window.iconPanel = window.iconPanel or IconPanel(window)
        window.iconPanel:Open()
    end)
    window:Hint(details, "Swipe colour, countdown size, colour and spot, edge line, icon shape and Key press glow,"
        .. " on your icons and Blizzard's.")
    window.iconDetails = details

    -- The choices: the design and colour, then what the look applies to.
    local options = CreateFrame("Frame", nil, page)
    options:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", 0, -12)
    options:SetSize(inner, 198)
    window.lookOptions = options
    local function Label(text, y)
        local label = T:Text(options, "GameFontHighlight")
        label:SetPoint("TOPLEFT", 0, y)
        label:SetText(text)
    end
    -- The design and Colour fade reach every bar at once: the Tracked Bars
    -- and the preview's, the resource display, your cast bar and Raid
    -- Timers' bars.
    local function Restyle()
        if ns.CastBar then ns.CastBar:Apply() end
        if ns.RaidTimers and ns.RaidTimers.started then ns.RaidTimers:Apply() end
        Redraw()
    end
    Label("Design", -4)
    local designs = {}
    for _, key in ipairs(ns.BAR_STYLE_KEYS) do designs[#designs + 1] = { key = key, label = ns.BAR_STYLE_NAMES[key] } end
    local design = T:Segmented(options, designs, 210, function(key)
        ns.Set("barStyle", key)
        Restyle()
    end)
    design:SetPoint("TOPLEFT", 100, 0)
    local DESIGN_NOTES = { block = " Block: slimmer Tracked Bars, each bar in a black edge with a thin warm line inside." }
    for _, button in ipairs(design.buttons) do
        window:Hint(button, "The design for Blizzard's Tracked Bars, your cast bar and, with its look on, your resource display."
            .. (DESIGN_NOTES[button.key] or ""))
    end
    window.barDesign = design
    Label("Colour", -32)
    local barColour = ColourChoice(window, options, SWATCH, SettingChoice("barColour", {
        keys = ns.BAR_COLOUR_KEYS,
        colourOf = function(key) return ns.Style:BarColour(key) end,
        shown = function() return ns.Style:BarColour(ns.ColourKey("barColour")) end,
        pick = function(key)
            ns.Set("barColour", key)
            Redraw()
        end,
        note = function(key)
            return (key == "class" and "Your class colour" or ns.BAR_COLOUR_NAMES[key]) .. " for all your Tracked Bars. Each bar can have its own below."
        end,
        about = "The colour for all your Tracked Bars. Click for the colours.",
    }, Redraw))
    barColour:SetPoint("TOPLEFT", 100, -28)
    window.barColour, window.barSwatches = barColour, barColour.swatches
    local barChosen = T:Text(options, "GameFontHighlightSmall", T.MUTED)
    barChosen:SetPoint("TOPLEFT", 100 + SWATCH + ARROW_ROOM + 8, -32)
    window.barChosen = barChosen

    -- A border and a shadow, each round every icon or round whole bars.
    local decorItems = {}
    for _, key in ipairs(ns.DECOR_KEYS) do decorItems[#decorItems + 1] = { key = key, label = ns.DECOR_NAMES[key] } end
    local function Decor(label, setting, y, note)
        Label(label, y - 4)
        local pills = T:Segmented(options, decorItems, 210, function(key)
            ns.Set(setting, key)
            Redecorate()
        end)
        pills:SetPoint("TOPLEFT", 100, y)
        for _, button in ipairs(pills.buttons) do window:Hint(button, note) end
        return pills
    end
    local border = Decor("Border", "iconBorder", -60,
        "A thin black border round each icon, or each whole bar whose icons stay put. Yours and Blizzard's,"
            .. " but not your icons drawn like Blizzard's (Icon details).")
    local shadow = Decor("Shadow", "iconShadow", -88,
        "A soft shadow round each icon, or each whole bar whose icons stay put. Your cast bar gets one too."
            .. " Not on your icons drawn like Blizzard's (Icon details).")
    window.iconBorder, window.iconShadow = border, shadow

    -- What the look applies to; the footer explains each.
    local function Choice(label, key, y, note, after, x)
        local check = T:Check(options, label, function(self)
            ns.Set(key, self:GetChecked())
            if after then after() end
            window:Refresh()
        end)
        check:SetPoint("TOPLEFT", x or 0, y)
        window:Hint(check, note)
        return check
    end
    local look = Choice("Apply this look to the Cooldown Manager", "skin", -116,
        "Square icons, bold numbers and these bars. Needs a reload. Countdown numbers: Edit Mode, click a bar, untick its timer.")
    local personal = Choice("Apply this look to the Personal Resource Display", "prdSkin", -138,
        "Blizzard's health and power bars under you (Options > Combat). Needs a reload.")
    local repeatMana = Choice("Tidy extra mana bar", "prdHideRepeat", -160,
        "The second mana bar some specs get, under your main bar: hidden in caster form, half size in forms.",
        function() if ns.Resource then ns.Resource:Apply() end end)
    local combo = Choice("Combo points", "prdCombo", -182,
        "Five segments as wide as the display, for rogues and druids in cat form. The game's own go see-through while these show."
        .. " Set up: their height and spot.", function() if ns.Resource then ns.Resource:Apply() end end)
    -- Their height and spot (a player's idea) in a pop-up (ComboSetUp.lua).
    window.comboSetUpButton = T:Button(options, "Set up", 64, 18)
    window.comboSetUpButton:SetPoint("LEFT", combo, "RIGHT", 8, 1) -- 1 up: inside the choices' foot, as the text's Set up
    window.comboSetUpButton:SetScript("OnClick", function(self)
        window.comboSetUp = window.comboSetUp or (ns.ComboSetUp and ns.ComboSetUp(window))
        if window.comboSetUp then window.comboSetUp:Toggle(self) end
    end)
    window:Hint(window.comboSetUpButton, "Combo point height, and whether they sit under or over the display or in a column"
        .. " beside your bars.")
    -- Beside Combo points' Set up, under the druids' energy tick (a player's idea).
    local hideSpent = Choice("Hide spent flash", "prdHideSpent", -182,
        "The fading flash on your power bar after you spend energy, rage or mana: hidden, so the bar drops straight away.",
        function() if ns.Resource then ns.Resource:Apply() end end, 192) -- (past Set up)
    window.hideSpent = hideSpent
    -- Druids only: their energy in other forms, beside the extra mana bar's
    -- tick (both their form bars on one row) and clear of Thick edges.
    local energyTick = Choice("Show energy bar in other forms", "prdEnergy", -160,
        "Your energy under the display in caster, bear and your other forms. In cat form it's your main bar as usual.",
        function() if ns.Resource then ns.Resource:Apply() end end, 176)
    local _, myClass = UnitClass("player")
    energyTick:SetShown(myClass == "DRUID")
    window.look, window.personal, window.repeatMana, window.combo = look, personal, repeatMana, combo
    window.energyTick = energyTick
    -- Colour fade, level with the colour and past its name, clear of the
    -- keybinds' choices on the right.
    window.colourFade = Choice("Colour fade", "colourFade", -30,
        "Every bar fades from a deeper shade of its colour into a lighter one, in any design: Tracked Bars, the resource"
        .. " display, your cast bar and Raid Timers.", Restyle, 210)

    -- Keybinds on the icons, in the right-hand column clear of the rows on
    -- the left: the tick, then where on each icon (level with Colour) and how
    -- big (level with Border). Changes show at once on the preview, your
    -- bars and Blizzard's icons.
    local KEYS_X = 330
    local function KeyLook()
        if ns.Bars then ns.Bars:ApplyKeybinds() end
        if ns.Skin then
            ns.Skin:StartKeys()
            ns.Skin:ApplyKeybinds()
        end
    end
    local function Rekey()
        if ns.Keybinds then ns.Keybinds:Update() end
        KeyLook()
    end
    local keybinds = Choice("Keybinds on icons", "keybinds", -2,
        "The key that casts each spell or uses each item, from your action bars, on your Cooldowns and Utility bars. Blizzard's icons get them while Apply this look to the Cooldown Manager is on, or with Blizzard look ticked.",
        Rekey, KEYS_X)
    -- Blizzard's icons keyed with the look off, on the tick's own row.
    local keysPlain = Choice("Blizzard look", "keybindsPlain", -2,
        "Keys on Blizzard's Cooldown Manager icons too, with Apply this look to the Cooldown Manager off: Blizzard's own look stays.",
        KeyLook, KEYS_X + 150)
    local placeItems = {}
    for _, key in ipairs(ns.KEYBIND_POSITIONS) do
        placeItems[#placeItems + 1] = { key = key, label = ns.KEYBIND_POSITION_NAMES[key] }
    end
    local keyPlace = T:Segmented(options, placeItems, 258, function(key)
        ns.Set("keybindPosition", key)
        KeyLook()
        window:Refresh()
    end)
    keyPlace:SetPoint("TOPLEFT", KEYS_X + 18, -28)
    -- Greyed out while the tick is off, and each says why on hover.
    local KEYS_OFF = "Tick Keybinds on icons first."
    for _, button in ipairs(keyPlace.buttons) do
        window:Hint(button, function()
            return ns.Get("keybinds") and "Where the key sits on each icon. At the bottom, the count or charges on an icon with a key move to the top right."
                or KEYS_OFF
        end)
    end
    local keySize = T:Slider(options, "Size", ns.KEYBIND_SIZE, 10, 258, function(value)
        ns.Set("keybindSize", value)
        KeyLook()
        window:Refresh()
    end)
    keySize:SetPoint("TOPLEFT", KEYS_X + 18, -60)
    window:Hint(keySize, function()
        return ns.Get("keybinds") and "The key's size: 100 follows each icon's size. It stays clear of the countdown, which moves over a little on small icons."
            or KEYS_OFF
    end)
    window.keybinds, window.keyPlace, window.keySize = keybinds, keyPlace, keySize
    window.keysPlain = keysPlain

    -- The font for the numbers and text, and the texture for the bars, under
    -- the keybinds, level with Shadow and the first tick: each font's name in
    -- its own face, each texture as a short bar in the colour for all bars.
    -- The preview above shows both; everything changes at once.
    local FACES_X = KEYS_X + 52 -- where the choices start, clear of their labels
    local faces = CreateFrame("Frame", nil, options) -- both rows as one, for the tour to outline
    faces:SetPoint("TOPLEFT", KEYS_X, -88)
    faces:SetSize(inner - KEYS_X, 48)
    window.faces = faces
    local function Refont()
        ns.Style:ApplyFont()
        if ns.Bars then ns.Bars:ApplyFont() end
        window:Refresh()
    end
    local function Retexture()
        if ns.CastBar then ns.CastBar:Apply() end
        Redraw()
    end
    local fontLabel = T:Text(options, "GameFontHighlight")
    fontLabel:SetPoint("TOPLEFT", KEYS_X, -92)
    fontLabel:SetText("Font")
    -- Each font's name in its own face, in a list from one box (FontChoice).
    local font = FontChoice(window, options, inner - FACES_X, {
        keys = ns.FONT_KEYS,
        name = function(key) return ns.FONT_NAMES[key] end,
        note = function(key) return FONT_NOTES[key] .. FONT_USE end,
        pick = function(key)
            ns.Set("font", key)
            Refont()
        end,
        about = "The font for the numbers and text on icons and bars. Click for the fonts.",
    })
    font:SetPoint("TOPLEFT", FACES_X, -88)
    local textureLabel = T:Text(options, "GameFontHighlight")
    textureLabel:SetPoint("TOPLEFT", KEYS_X, -120)
    textureLabel:SetText("Texture")
    local fills = {}
    for i, key in ipairs(ns.BAR_TEXTURE_KEYS) do
        local swatch = Swatch(options, SWATCH, function()
            ns.Set("barTexture", key)
            Retexture()
        end)
        swatch:SetSize(FILL_SWATCH[1], FILL_SWATCH[2])
        swatch:SetPoint("TOPLEFT", FACES_X + (i - 1) * (FILL_SWATCH[1] + SWATCH_GAP), -116)
        swatch.key = key
        -- The texture itself, inside the swatch's 1px edge.
        swatch.fill = swatch:CreateTexture(nil, "ARTWORK")
        swatch.fill:SetPoint("TOPLEFT", 1, -1)
        swatch.fill:SetPoint("BOTTOMRIGHT", -1, 1)
        swatch.fill:SetTexture(ns.Style.BAR_TEXTURES[key])
        window:Hint(swatch, TEXTURE_NOTES[key] .. TEXTURE_USE)
        fills[i] = swatch
    end
    local fillChosen = T:Text(options, "GameFontHighlightSmall", T.MUTED)
    fillChosen:SetPoint("TOPLEFT", FACES_X + #ns.BAR_TEXTURE_KEYS * (FILL_SWATCH[1] + SWATCH_GAP) + 2, -120)
    window.fontChoice, window.fills, window.fillChosen = font, fills, fillChosen

    -- How dark the empty part of the bars is, under the textures and level
    -- with the second tick on the left, its track in line with the keybinds'
    -- Size; then Thick edges under its track, level with the third tick, and
    -- the display's text at the column's foot, level with the last. Each is
    -- clear of the long ticks beside it. The preview above and your bars
    -- change at once, as you drag.
    local function Reshade()
        if ns.Skin then ns.Skin:ApplyBarLook() end
        if ns.Resource then ns.Resource:Apply() end
        if ns.CastBar then ns.CastBar:Apply() end
    end
    local darkness = T:Slider(options, "Darkness", ns.BAR_DARKNESS, 5, inner - FACES_X, function(value)
        ns.Set("barDarkness", value)
        Reshade()
        window:Refresh()
    end, DARK_LABEL)
    darkness:SetPoint("TOPLEFT", FACES_X, -136)
    local thick = Choice("Thick edges", "thickEdges", -160,
        "A 2px black edge round your bars instead of 1px (in their own colour for Outline). Your cast bar, swing timer, combo"
        .. " points, resource display and Tracked Bars, and the icons beside them.", Reshade, FACES_X + DARK_LABEL)
    window:Hint(darkness, "How dark the empty part of all your bars is. 0 is the default, 100 is solid black.")
    window.darkness, window.thickEdges = darkness, thick
    local textRow = TextRow(window, Choice, KEYS_X)

    -- Each Tracked Bar in a colour of its own.
    local eachTitle = T:Heading(page, "Each bar")
    eachTitle:SetPoint("TOPLEFT", options, "BOTTOMLEFT", 0, -12)
    local eachAbout = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    eachAbout:SetPoint("LEFT", eachTitle, "RIGHT", 10, 0)
    eachAbout:SetText("a colour of its own for any of your bars")
    local personalOn = T:Button(page, "Turn on", 70, 18)
    personalOn:SetPoint("TOPRIGHT", options, "BOTTOMRIGHT", 0, -8)
    personalOn:SetScript("OnClick", function()
        local on, why = ns.TurnOn("nameplateShowSelf")
        window:Say(on and "Your Personal Resource Display is on. Reload to finish." or why
            or "It couldn't be switched on here: Options > Combat > Personal Resource Display.")
        window:Refresh()
    end)
    window:Hint(personalOn, "Switch your Personal Resource Display on (Options > Combat).")
    local personalOff = T:Text(page, "GameFontHighlightSmall", T.WARN)
    personalOff:SetPoint("RIGHT", personalOn, "LEFT", -8, 0)
    personalOff:SetJustifyH("RIGHT")
    personalOff:SetText("Your Personal Resource Display is off.")
    window.turnOnPersonal, window.personalOff = personalOn, personalOff
    local listPanel = CreateFrame("Frame", nil, page, "BackdropTemplate")
    listPanel:SetPoint("TOPLEFT", eachTitle, "BOTTOMLEFT", 0, -8)
    listPanel:SetPoint("BOTTOMRIGHT", -16, 44)
    T:Box(listPanel)
    window.eachPanel = listPanel
    local empty = T:Text(listPanel, "GameFontHighlightSmall", T.MUTED)
    empty:SetPoint("TOPLEFT", 12, -12)
    empty:SetWidth(inner - 24)
    window.eachEmpty = empty
    -- Level with the reason the list is empty, at the box's right, a button
    -- to sort it out: beside the reason, not under it, so both fit under the
    -- display's three rows (a rogue's or a druid's combo points) too.
    local FIX = 90
    local fix = T:Button(listPanel, "Turn on", FIX, 20)
    fix:SetPoint("TOPRIGHT", -12, -8)
    fix:SetScript("OnClick", function(self) if self.action then self.action() end end)
    window:Hint(fix, function() return fix.about end)
    window.eachFix = fix
    local listWidth = inner - 30
    -- Pinned by two corners, again once the page shows (see the bar page).
    -- foot: the room left under it, more while the reason sits there (Refresh).
    local scroll = T:Scroll(listPanel, listWidth)
    local foot = 6
    local function Pin()
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", listPanel, "TOPLEFT", 8, -6)
        scroll:SetPoint("BOTTOMRIGHT", listPanel, "BOTTOMRIGHT", -16, foot)
        scroll:ScrollTo(scroll:GetVerticalScroll() or 0)
    end
    Pin()
    page:HookScript("OnShow", function() C_Timer.After(0, Pin) end)
    -- The wheel would slide a row's pop-up off with its row, out of the
    -- list's view: it closes (dragging the bar is a click, which closes it).
    scroll:HookScript("OnMouseWheel", function() ClosePopup() end)
    window:Hint(scroll.thumb, ns.SCROLL_NOTE)
    local rows = {}
    window.eachRows = rows
    window.eachScroll = scroll
    local SWATCHES_AT = 260
    local function Row(i)
        if rows[i] then return rows[i] end
        local row = CreateFrame("Frame", nil, scroll.content)
        row:SetSize(listWidth, ROW)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
        -- The row says what it's for round its swatch, which says its own.
        row:EnableMouse(true)
        window:Hint(row, function()
            return (row.name:GetText() or "This bar") .. ": click the swatch on the right for a colour for this bar alone."
        end)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(18, 18)
        row.icon:SetPoint("LEFT", 4, 0)
        ns.Style:Zoom(row.icon)
        row.name = T:Text(row, "GameFontHighlight")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.name:SetWidth(SWATCHES_AT - 40)
        row.colour = ColourChoice(window, row, ROW_SWATCH, EachChoice(row, Redraw))
        row.colour:SetPoint("LEFT", SWATCHES_AT, 0)
        row.swatches = row.colour.swatches
        row.chosen = T:Text(row, "GameFontHighlightSmall", T.MUTED)
        row.chosen:SetPoint("LEFT", SWATCHES_AT + ROW_SWATCH + ARROW_ROOM + 8, 0)
        rows[i] = row
        return row
    end

    -- The window's own accent, at the foot.
    local accentLabel = T:Text(page, "GameFontHighlight")
    accentLabel:SetPoint("BOTTOMLEFT", 16, 18)
    accentLabel:SetText("Window accent")
    local swatches = {}
    for i, key in ipairs(ns.ACCENT_KEYS) do
        local swatch = Swatch(page, SWATCH, function()
            ns.Set("accent", key)
            T:Repaint()
            window:Refresh()
        end)
        swatch:SetPoint("BOTTOMLEFT", 126 + (i - 1) * (SWATCH + SWATCH_GAP), 14)
        swatch.key = key
        window:Hint(swatch, T.ACCENTS[key].name .. " for this window's headings, ticks, sliders and highlights.")
        swatches[i] = swatch
    end
    window.swatches = swatches
    local chosen = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    chosen:SetPoint("BOTTOMLEFT", 126 + #ns.ACCENT_KEYS * (SWATCH + SWATCH_GAP) + 2, 18)

    -- How a ready reactive ability (Overpower, Riposte, Mongoose Bite and
    -- the rest of ns.REACTIVE) shows on your own bars, at the foot's right,
    -- clear of the accent: Blizzard's proc glow or a plain gold edge. Every
    -- icon changes at once, one glowing now too.
    local glowItems = {}
    for _, key in ipairs(ns.READY_GLOW_KEYS) do glowItems[#glowItems + 1] = { key = key, label = ns.READY_GLOW_NAMES[key] } end
    local readyGlow = T:Segmented(page, glowItems, GLOW_PILLS, function(key)
        ns.Set("readyGlow", key)
        if ns.Bars then ns.Bars:ApplyGlow() end
        window:Refresh()
    end)
    readyGlow:SetPoint("BOTTOMRIGHT", -16, 14)
    local glowLabel = T:Text(page, "GameFontHighlight")
    glowLabel:SetPoint("BOTTOMRIGHT", -16 - GLOW_PILLS - 10, 18)
    glowLabel:SetJustifyH("RIGHT")
    glowLabel:SetText("Ready glow")
    readyGlow.label = glowLabel
    local GLOW_NOTES = {
        proc = "Blizzard's proc glow, as on your action bars, round a ready ability like Overpower on your own bars.",
        edge = "A plain gold edge inside the icon of a ready ability like Overpower, on your own bars.",
        off = "No ready glow on your own bars. Glow while active and Glow for more procs still show.",
    }
    for _, button in ipairs(readyGlow.buttons) do window:Hint(button, GLOW_NOTES[button.key]) end
    -- The label and its choices as one part, for the tour to outline.
    local glowPart = CreateFrame("Frame", nil, page)
    glowPart:SetPoint("BOTTOMRIGHT", -16, 14)
    glowPart:SetSize(GLOW_PILLS + 10 + GLOW_LABEL, 20)
    readyGlow.part = glowPart
    window.readyGlow = readyGlow

    -- Why the list is empty, if it is, and a button's label, action and note
    -- to fix it where the addon can.
    local function ApplyLook()
        ns.Set("skin", true)
        window:Say("Reload to apply the look, then colour your bars here.")
        window:Refresh()
    end
    local function EmptyText(spells)
        if not ns.loaded.skin then
            if ns.Get("skin") then
                return "Reload first, then colour your bars one by one here.", "Reload", Reload,
                    "Reload your interface so the look takes effect."
            end
            return "Apply this look to the Cooldown Manager and reload to colour your bars one by one.", "Turn on", ApplyLook,
                "Tick Apply this look to the Cooldown Manager above, then reload."
        end
        if not ns.CooldownManagerOn() then
            return "Blizzard's Cooldown Manager is off.", "Turn on", TurnOnManager, "Switch Blizzard's Cooldown Manager on."
        end
        if #spells == 0 then
            return "Once you set up Tracked Bars in Blizzard's Cooldown Settings, they're listed here to colour."
        end
    end

    function page:Refresh()
        local on = ns.CooldownManagerOn()
        off:SetShown(not on)
        managerOn:SetShown(not on)
        about:SetShown(on)
        local personalShown = ns.Get("prdSkin") and not ns.PersonalDisplayOn()
        personalOff:SetShown(personalShown)
        personalOn:SetShown(personalShown)
        -- The warning takes the heading's row, so the heading's note steps aside.
        eachAbout:SetShown(not personalShown)
        reload:SetShown(ns.NeedsReload())
        look:SetChecked(ns.Get("skin"))
        personal:SetChecked(ns.Get("prdSkin"))
        repeatMana:SetChecked(ns.Get("prdHideRepeat"))
        combo:SetChecked(ns.Get("prdCombo"))
        hideSpent:SetChecked(ns.Get("prdHideSpent"))
        if window.comboSetUp and window.comboSetUp:IsOpen() then window.comboSetUp:Refresh() end
        energyTick:SetChecked(ns.Get("prdEnergy"))
        textRow:Refresh()
        design:SetSelected(ns.Get("barStyle"))
        border:SetSelected(ns.Get("iconBorder"))
        shadow:SetSelected(ns.Get("iconShadow"))
        ns.Style:ShowDecor(sample.decor, ns.Style:DecorFor("bar"))
        local iconBorder, iconShadow = ns.Style:DecorFor("icon")
        for _, icon in ipairs(sample.icons) do ns.Style:ShowDecor(icon.decor, iconBorder, iconShadow) end
        -- Keybinds: a new file, so only after a full restart.
        local here, keysOn = ns.Keybinds ~= nil, ns.Get("keybinds")
        keybinds:SetShown(here)
        keyPlace:SetShown(here)
        keySize:SetShown(here)
        keybinds:SetChecked(keysOn)
        keysPlain:SetShown(here)
        keysPlain:SetChecked(ns.Get("keybindsPlain"))
        keyPlace:SetSelected(ns.Get("keybindPosition"))
        keyPlace:SetUsable(keysOn)
        keySize:Set(ns.Get("keybindSize"))
        keySize:SetUsable(keysOn)
        -- The same calls as the bars, so the preview can't drift from them.
        for i, icon in ipairs(sample.icons) do
            ns.Style:KeyLook(icon.key, icon, ICON, ns.Style:CountdownSize(ICON))
            ns.Style:SetKey(icon.key, SAMPLE_KEYS[i])
        end
        local chosenColour = ns.Get("barColour")
        barColour:Paint()
        window.colourFade:SetChecked(ns.Get("colourFade"))
        barChosen:SetText(chosenColour == ns.CUSTOM and ns.CUSTOM_NAME or ns.BAR_COLOUR_NAMES[chosenColour])
        -- The font, and each texture in the colour for all bars.
        font:SetSelected(ns.Get("font"))
        local texture, tint = ns.Get("barTexture"), ns.Style:BarColour(ns.ColourKey("barColour"))
        for _, swatch in ipairs(fills) do
            PaintSwatch(swatch, { 0, 0, 0 }, swatch.key == texture)
            swatch.fill:SetVertexColor(tint[1], tint[2], tint[3])
        end
        fillChosen:SetText(ns.BAR_TEXTURE_NAMES[texture])
        darkness:Set(ns.Get("barDarkness"))
        thick:SetChecked(ns.Get("thickEdges"))
        local accent = ns.Get("accent")
        for _, swatch in ipairs(swatches) do
            PaintSwatch(swatch, T.ACCENTS[swatch.key].colour, swatch.key == accent)
        end
        chosen:SetText(T.ACCENTS[accent].name)
        readyGlow:SetSelected(ns.Get("readyGlow"))
        if window.iconPanel and window.iconPanel:IsShown() then window.iconPanel:Refresh() end

        -- The Personal Resource Display's bars first, then your Tracked Bars.
        local entries = {}
        local display = ns.Resource and ns.Resource:Shown()
        -- Each with the colour its swatch shows while it's Blizzard's own or red.
        if ns.loaded.prdSkin and display then
            entries[1] = { setting = "prdHealth", name = "Personal health", icon = "Interface\\Icons\\INV_Potion_54", back = "Blizzard's own",
                base = SAMPLE_BARS.health.colour }
            entries[2] = { setting = "prdPower", name = "Personal power", icon = "Interface\\Icons\\INV_Potion_76", back = "Blizzard's own",
                base = SAMPLE_BARS.power.colour }
        end
        local _, class = UnitClass("player")
        -- A druid's power bar in cat and bear form, each with its own colour
        -- if picked, else Personal power's (a player's idea, 14 Dec 2026).
        if #entries > 0 and class == "DRUID" then
            local key = ns.ColourKey("prdPower")
            local power = key ~= "default" and ns.Style:BarColour(key) or nil
            entries[3] = { setting = "prdEnergyColour", name = "Cat form energy", icon = "Interface\\Icons\\Ability_Druid_CatForm",
                back = "your Personal power colour", base = power or SAMPLE_BARS.energy.colour }
            entries[4] = { setting = "prdRageColour", name = "Bear form rage", icon = "Interface\\Icons\\Ability_Racial_BearForm",
                back = "your Personal power colour", base = power or { 1, 0, 0 } }
        end
        -- Combo points also with the display switched off, not loaded: they
        -- stay up in its spot then (Resource.lua).
        local comboUp = display or ns.Layout ~= nil and ns.Layout:DisplayOff()
        if comboUp and ns.Get("prdCombo") and (class == "ROGUE" or class == "DRUID") then
            entries[#entries + 1] = { setting = "prdComboColour", name = "Combo points",
                icon = "Interface\\Icons\\Ability_Rogue_Eviscerate", back = "red", base = ns.Resource.COMBO_RED }
        end
        local personalRows = #entries
        local spells = ns.loaded.skin and on and ns.Skin and ns.Skin:TrackedBars() or {}
        local why, fixLabel, fixAction, fixNote = EmptyText(spells)
        if not why then
            for _, id in ipairs(spells) do entries[#entries + 1] = { spell = id } end
        end
        local top = 12 + personalRows * ROW
        -- Over three rows (a druid's) leave the reason no room under them: it
        -- sits at the box's foot then, and the rows scroll above it.
        local low = why ~= nil and personalRows > 3
        if foot ~= (low and 36 or 6) then
            foot = low and 36 or 6
            Pin()
        end
        empty:ClearAllPoints()
        if low then empty:SetPoint("BOTTOMLEFT", 12, 12) else empty:SetPoint("TOPLEFT", 12, -top) end
        empty:SetWidth(inner - 24 - (fixAction and FIX + 12 or 0))
        empty:SetText(why or "")
        empty:SetShown(why ~= nil)
        fix:SetLabel(fixLabel or "")
        fix.action, fix.about = fixAction, fixNote
        fix:ClearAllPoints()
        -- Its middle on the reason's first line.
        if low then fix:SetPoint("BOTTOMRIGHT", -12, 8) else fix:SetPoint("TOPRIGHT", -12, -(top - 4)) end
        fix:SetShown(fixAction ~= nil)
        for i, entry in ipairs(entries) do
            local row = Row(i)
            row.entry = entry
            local chosen
            if entry.spell then
                local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(entry.spell)
                row.name:SetText(type(name) == "string" and name or ("Spell " .. entry.spell))
                row.icon:SetTexture(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(entry.spell) or 134400)
                chosen = ns.BarChoiceFor(entry.spell) -- saved at any rank of its spell
            else
                row.name:SetText(entry.name)
                row.icon:SetTexture(entry.icon)
                chosen = ns.Get(entry.setting)
                if chosen == "default" then chosen = nil end
            end
            row.colour:Paint()
            row.chosen:SetText(chosen == ns.CUSTOM and ns.CUSTOM_NAME or chosen and ns.BAR_COLOUR_NAMES[chosen] or "Default")
            row:Show()
        end
        for i = #entries + 1, #rows do rows[i]:Hide() end
        scroll.content:SetHeight(math.max(1, #entries * ROW))
        scroll:ScrollTo(scroll:GetVerticalScroll() or 0)
    end
end

-- A link to copy, in the window's own look: an addon can't open a web page
-- or the CurseForge app itself. The link stays as it is, selected.
local COPY = "Press Ctrl+C to copy, then paste it into your browser."
local copyBox
local function CopyLink(title, url, note)
    if not copyBox then
        local box = CreateFrame("Frame", "FECMCopyLink", UIParent, "BackdropTemplate")
        box:SetSize(420, 136)
        box:SetPoint("CENTER", 0, 120)
        box:SetFrameStrata("FULLSCREEN_DIALOG")
        box:SetToplevel(true)
        box:EnableMouse(true)
        T:Flat(box, T.BG, T.CONTROL_BORDER)
        T:Paint(function(accent) box:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1) end)
        box.title = T:Heading(box, "")
        box.title:SetPoint("TOPLEFT", 16, -16)
        box.note = T:Text(box, "GameFontHighlightSmall", T.MUTED)
        box.note:SetPoint("TOPLEFT", 16, -36)
        box.note:SetWidth(388)
        box.input = T:Input(box, "", 388)
        box.input:SetPoint("TOPLEFT", 16, -72)
        box.input:SetScript("OnTextChanged", function(self)
            if self:GetText() ~= box.url then
                self:SetText(box.url or "")
                self:HighlightText()
            end
        end)
        box.input:SetScript("OnEscapePressed", function() box:Hide() end)
        box.input:SetScript("OnEnterPressed", function() box:Hide() end)
        local close = T:Button(box, "Close", 90, 22)
        close:SetPoint("BOTTOMRIGHT", -16, 12)
        close:SetScript("OnClick", function() box:Hide() end)
        box.close = close
        copyBox = box
    end
    copyBox.url = url
    copyBox:SetScale(WindowScale()) -- at the window's size
    copyBox.title:SetText(title:upper())
    copyBox.note:SetText(note or COPY)
    copyBox:Show()
    copyBox:Raise()
    copyBox.input:SetText(url)
    copyBox.input:HighlightText()
    copyBox.input:SetFocus()
end
local ERAUI_LINKS = {
    { label = "CurseForge", url = "https://www.curseforge.com/wow/addons/eraui",
        note = COPY .. " On CurseForge, Install opens the CurseForge app." },
    { label = "GitHub", url = "https://github.com/squirtwow/EraUI" },
}
ns.DISCORD_URL = "https://discord.gg/FVfcDWJncr"
-- The website: its official presets and the setups players share (Presets).
-- Both cards link to its home page, so players see its intro first (Squirt's
-- call, 15 Nov 2026), written www. first as he asked (a browser takes it as is).
ns.SITE_URL = "www.squirtsaddons.com"
ns.PRESETS_URL = ns.SITE_URL
ns.COMMUNITY_URL = ns.SITE_URL

-- The Discord invite, ready to copy: from the General page, What's new and
-- /ccm discord.
function ns.ShowDiscord()
    CopyLink("Join the Discord", ns.DISCORD_URL, "Found a bug or have an idea? " .. COPY)
end

-- Presets ----------------------------------------------------------------------------
-- The website's setups in a page of their own (Squirt's pick, 15 Nov 2026),
-- first in the list and in gold whatever the accent, so they stand out: a
-- card for the official presets and one for the setups players share, each
-- with its link to copy (an addon can't open a web page), and how to import
-- one under them. Opened from the list, the profile menu's Find presets and
-- /ccm presets.
local GOLD = T.GOLD
local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1" -- the game's own star marker
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask" -- a round white disc
local CARD = { top = 62, high = 168, gap = 14 } -- the two cards: how far down, how high, and between them

-- The game's star, in gold (or the colour given): by Presets in the list,
-- and inside the official card's shield.
local function Star(parent, size, colour)
    colour = colour or GOLD
    local star = parent:CreateTexture(nil, "OVERLAY")
    star:SetSize(size, size)
    star:SetTexture(STAR)
    star:SetDesaturated(true)
    star:SetVertexColor(colour[1], colour[2], colour[3])
    return star
end

-- A gold shield with a dark star on it, for the official presets: a block
-- with a point under it (the tour's arrow, turned over).
local function Shield(card)
    local mark = CreateFrame("Frame", nil, card)
    mark:SetSize(14, 16)
    local top = mark:CreateTexture(nil, "ARTWORK")
    top:SetPoint("TOPLEFT")
    top:SetSize(14, 9)
    top:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    local point = mark:CreateTexture(nil, "ARTWORK")
    point:SetPoint("TOPLEFT", 0, -9)
    point:SetSize(14, 7)
    point:SetTexture(ns.MEDIA .. "TourArrow.tga")
    point:SetTexCoord(0, 1, 1, 0)
    point:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    local star = Star(mark, 9, T.PANEL)
    star:SetPoint("CENTER", 0, 2)
    mark.parts = { top, point, star }
    return mark
end

-- Two people, one behind the other, in the accent, for the setups players
-- share: a round head over round shoulders (the top of a disc) each.
local function People(card)
    local mark = CreateFrame("Frame", nil, card)
    mark:SetSize(18, 15)
    local parts = {}
    -- (Each its own sublevel, so the one in front is drawn over the other.)
    local function Person(x, y, alpha, sublevel)
        local head = mark:CreateTexture(nil, "ARTWORK", nil, sublevel)
        head:SetSize(6, 6)
        head:SetPoint("TOPLEFT", x + 3, -y)
        local body = mark:CreateTexture(nil, "ARTWORK", nil, sublevel)
        body:SetSize(12, 6)
        body:SetPoint("TOPLEFT", x, -(y + 7))
        body:SetTexCoord(0, 1, 0, .5)
        for _, part in ipairs({ head, body }) do
            part:SetTexture(DISC)
            part:SetAlpha(alpha)
            parts[#parts + 1] = part
        end
    end
    Person(6, 0, .5, 1) -- behind, to the right
    Person(0, 2, 1, 2)
    T:Paint(function(accent)
        for _, part in ipairs(parts) do part:SetVertexColor(accent[1], accent[2], accent[3]) end
    end)
    mark.parts = parts
    return mark
end

-- Get the link on the official card: filled with gold, dark words on it,
-- a lighter gold under the mouse.
local function GoldButton(button)
    local on = T:OnAccent(GOLD)
    local lit = { GOLD[1] + (1 - GOLD[1]) * .2, GOLD[2] + (1 - GOLD[2]) * .2, GOLD[3] + (1 - GOLD[3]) * .2 }
    button:SetBackdropColor(GOLD[1], GOLD[2], GOLD[3], 1)
    button:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 1)
    button.label:SetTextColor(on[1], on[2], on[3])
    -- The font's black drop shadow smears dark words (as on a light accent).
    button.label:SetShadowColor(0, 0, 0, 0)
    button:SetScript("OnEnter", function(self) self:SetBackdropColor(lit[1], lit[2], lit[3], 1) end)
    button:SetScript("OnLeave", function(self) self:SetBackdropColor(GOLD[1], GOLD[2], GOLD[3], 1) end)
end

-- Get the link on the players' card: outlined in the accent, its words too,
-- lighter under the mouse.
local function OutlineButton(button)
    button:SetBackdropColor(T.PANEL[1], T.PANEL[2], T.PANEL[3], 1)
    T:Paint(function(accent)
        button:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
        button.label:SetTextColor(accent[1], accent[2], accent[3])
    end)
    button:SetScript("OnEnter", function(self) self:SetBackdropColor(T.HOVER[1], T.HOVER[2], T.HOVER[3], 1) end)
    button:SetScript("OnLeave", function(self) self:SetBackdropColor(T.PANEL[1], T.PANEL[2], T.PANEL[3], 1) end)
end

-- A card: its edge along the top (gold or the accent), its mark and title,
-- what it holds, a quiet line and Get the link, which opens its link to copy.
local function PresetCard(window, page, x, width, spec)
    local card = CreateFrame("Frame", nil, page, "BackdropTemplate")
    card:SetPoint("TOPLEFT", x, -CARD.top)
    card:SetSize(width, CARD.high)
    T:Flat(card, T.PANEL, spec.gold and GOLD or T.BORDER)
    local edge = card:CreateTexture(nil, "ARTWORK")
    edge:SetPoint("TOPLEFT", 1, -1)
    edge:SetPoint("TOPRIGHT", -1, -1)
    edge:SetHeight(2)
    if spec.gold then
        edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        -- A little gold washed in from the right, as the accent is over the pages.
        local wash = T:Fade(card, T.FADE.page / 2, GOLD)
        wash:SetPoint("TOPLEFT", 1, -3)
        wash:SetPoint("BOTTOMRIGHT", -1, 1)
    else
        T:Paint(function(accent) edge:SetColorTexture(accent[1], accent[2], accent[3], 1) end)
    end
    card.edge = edge
    card.mark = (spec.gold and Shield or People)(card)
    card.mark:SetPoint("TOPLEFT", 14, -15)
    card.title = T:Text(card, "GameFontHighlight")
    card.title:SetPoint("TOPLEFT", 38, -17)
    card.title:SetText(spec.title)
    card.text = T:Text(card, "GameFontHighlightSmall")
    card.text:SetPoint("TOPLEFT", 14, -42)
    card.text:SetWidth(width - 28)
    card.text:SetText(spec.text)
    card.note = T:Text(card, "GameFontHighlightSmall", T.MUTED)
    card.note:SetPoint("TOPLEFT", 14, -88)
    card.note:SetWidth(width - 28)
    card.note:SetText(spec.note)
    local link = T:Button(card, "Get the link", 110, 24)
    link:SetPoint("BOTTOMLEFT", 14, 14)
    -- (Styled first: setting its scripts after its hint would drop the hint.)
    if spec.gold then GoldButton(link) else OutlineButton(link) end
    link:SetScript("OnClick", function() CopyLink(spec.title, spec.url) end)
    window:Hint(link, spec.hint)
    card.link = link
    return card
end

-- How to import, a numbered step a row.
local IMPORT_STEPS = { "Copy a string on the site", "Click your profile name, then Import", "Paste, then Make new profile" }
local STEP_ROW, STEP_BADGE = 26, 18

local function BuildPresets(window, page, width)
    local title = T:Text(page, "GameFontNormalSmall", GOLD)
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("PRESETS")
    page.title = title
    page.about = Detail(page, "Ready-made setups you can import in a click, on squirtsaddons.com.", 16, -34, width - 32)

    local cardWidth = math.floor((width - 32 - CARD.gap) / 2)
    page.official = PresetCard(window, page, 16, cardWidth, {
        gold = true, title = "Official presets", url = ns.PRESETS_URL,
        text = "27 setups by Squirt, one for every spec. Each one comes with screenshots from the game.",
        note = "Every class, every spec",
        hint = "The link to Squirt's presets on squirtsaddons.com, ready to copy.",
    })
    page.community = PresetCard(window, page, 16 + cardWidth + CARD.gap, cardWidth, {
        title = "Community setups", url = ns.COMMUNITY_URL,
        text = "Setups shared by other players. Each one is checked before it goes live.",
        note = "Share yours too: click your profile name, then Share.",
        hint = "The link to setups other players share on squirtsaddons.com, ready to copy.",
    })

    local top = CARD.top + CARD.high + 24
    page.how = T:Heading(page, "How to import")
    page.how:SetPoint("TOPLEFT", 16, -top)
    -- The steps in one frame, for the page's walkthrough to point at.
    local steps = CreateFrame("Frame", nil, page)
    steps:SetPoint("TOPLEFT", 16, -(top + 20))
    steps:SetSize(300, #IMPORT_STEPS * STEP_ROW - (STEP_ROW - STEP_BADGE))
    page.steps, page.stepRows = steps, {}
    for i, words in ipairs(IMPORT_STEPS) do
        local badge = CreateFrame("Frame", nil, steps, "BackdropTemplate")
        badge:SetSize(STEP_BADGE, STEP_BADGE)
        badge:SetPoint("TOPLEFT", 0, -(i - 1) * STEP_ROW)
        T:Flat(badge, T.FIELD, T.CONTROL_BORDER)
        local number = T:Text(badge, "GameFontHighlightSmall")
        number:SetPoint("CENTER")
        number:SetJustifyH("CENTER")
        number:SetText(tostring(i))
        T:Paint(function(accent)
            badge:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
            number:SetTextColor(accent[1], accent[2], accent[3])
        end)
        local text = T:Text(steps, "GameFontHighlightSmall")
        text:SetPoint("LEFT", badge, "RIGHT", 8, 0)
        text:SetText(words)
        page.stepRows[i] = { badge = badge, number = number, text = text }
    end

    -- Nothing on it changes: the accent repaints what's in it.
    function page:Refresh() end
end

-- The Presets page, opened: from the profile menu's Find presets and
-- /ccm presets.
function ns.ShowPresets()
    ns.ShowWindow()
    if not ns.RETAIL then ns.window:Select("presets") end
end

local function BuildGeneral(window, page)
    local B = ns.Bars
    T:Heading(page, "Your bars"):SetPoint("TOPLEFT", 16, -16)
    local bars = T:Check(page, "Use my bars", function(self)
        local message = ns.SetBars(self:GetChecked())
        if message then window:Say(message) end
        B:Rebuild()
        window:Refresh()
    end)
    bars:SetPoint("TOPLEFT", 16, -36)
    window:Hint(bars, "Your own Cooldowns, Utility, Buffs and Debuffs bars, in place of Blizzard's Cooldown Manager.")
    window.useBars = bars
    -- Beside it (a player's idea, on by default): on the Buffs and Debuffs
    -- bars, one family's spells side by side are one icon, and one added goes
    -- beside its family, since only one can be up. Turned away (a full bar),
    -- says why.
    local families = T:Check(page, "Group one-at-a-time spells", function(self)
        local _, message = B:SetFamilies(self:GetChecked())
        if message then window:Say(message) end
        window:Refresh()
    end)
    families:SetPoint("TOPLEFT", 260, -36)
    window:Hint(families, "Side-by-side Seals, Auras, Aspects, Curses, Banes, Stings or Judgements share one icon, as only one can be up.")
    window.groupFamilies = families
    -- Under them (a player's idea, off unless ticked): out of combat, bars
    -- set to Fade or Hide stay that way with an enemy targeted.
    local ignoreTarget = T:Check(page, "Stay hidden with an enemy targeted", function(self)
        ns.Set("oocIgnoreTarget", self:GetChecked())
        B:UpdateShown()
    end)
    ignoreTarget:SetPoint("TOPLEFT", 16, -58)
    window:Hint(ignoreTarget, "Out of combat, bars set to Fade or Hide stay that way with an enemy targeted.")
    window.oocIgnoreTarget = ignoreTarget
    -- Beside it, for hunters, warriors and rogues (off unless ticked): out
    -- of ammo, the best arrows or shot in your bags go in (Spells.lua).
    local ammoSwap = T:Check(page, "Swap to my next ammo", function(self)
        ns.Set("ammoSwap", self:GetChecked())
        ns.Spells:ApplyAmmoSwap()
    end)
    ammoSwap:SetPoint("TOPLEFT", 260, -58)
    window:Hint(ammoSwap, "Loads the best arrows or shot from your bags when you run out. In combat, it waits until the fight ends.")
    window.ammoSwap = ammoSwap
    Detail(page, "Cooldowns, Utility, Buffs and Debuffs bars of your own, set up on the left. Move and arrange them on the Layout page.", 34, -78)

    T:Heading(page, "Minimap button"):SetPoint("TOPLEFT", 16, -118)
    local minimap = T:Check(page, "Show the minimap button", function(self)
        ns.Set("minimap", self:GetChecked())
        if ns.MinimapButton then ns.MinimapButton:Apply() end
    end)
    minimap:SetPoint("TOPLEFT", 16, -138)
    window:Hint(minimap, "A button on the minimap for these settings. Off, Options > AddOns and /ccm still open them.")
    window.minimap = minimap
    local free = T:Check(page, "Free-floating", function(self)
        if ns.MinimapButton then ns.MinimapButton:SetFree(self:GetChecked()) end
    end)
    free:SetPoint("TOPLEFT", 260, -138)
    window:Hint(free, "Drag the button anywhere on screen. It shows even with the minimap hidden.")
    window.minimapFree = free
    Detail(page, "Click it for these settings, right-click for What's new, and drag it round the minimap, or anywhere while it's free-floating.",
        34, -158)
    -- Beside it, the window's own size (a player's ask): this window with
    -- every pop-up and panel in it, 80 to 130%, 100 as it's always been
    -- (ns.ApplyWindowScale). Dragged, the window waits for the mouse to let
    -- go, or it would grow or shrink under the slider being dragged; the
    -- mouse wheel changes it at once.
    T:Heading(page, "Window"):SetPoint("TOPLEFT", 380, -118)
    local size = T:Slider(page, "Size", ns.WINDOW_SCALE, 5, WIDTH - NAV - 2 - 16 - 380, function(value)
        ns.Set("windowScale", value)
        if not (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) then ns.ApplyWindowScale() end
    end, 44)
    size:SetPoint("TOPLEFT", 380, -138)
    size.value:SetWidth(36)
    local setSize = size.Set
    function size:Set(value)
        setSize(self, value)
        self.value:SetText(value .. "%")
    end
    size.track:HookScript("OnMouseUp", function() ns.ApplyWindowScale() end)
    window:Hint(size, "How big this window is, with its pop-ups and panels: 100% is its usual size.")
    window.windowSize = size

    -- Updates: a line in chat when a newer version is out (Core.lua's update
    -- notices).
    T:Heading(page, "Updates"):SetPoint("TOPLEFT", 16, -198)
    local updates = T:Check(page, "Tell me when an update is out", function(self)
        ns.Set("updateNotice", self:GetChecked())
    end)
    updates:SetPoint("TOPLEFT", 16, -218)
    window:Hint(updates, "A chat line once a session when a newer version is out. Uses one of your chat channel slots.")
    window.updateNotice = updates
    local noNews = T:Check(page, "No What's new pop-up", function(self)
        ns.Set("noWhatsNew", self:GetChecked())
    end)
    noNews:SetPoint("TOPLEFT", 300, -218)
    window:Hint(noNews, "What's new stops opening by itself after an update. The What's new button and /ccm new still show it.")
    window.noWhatsNew = noNews
    Detail(page, "Versions are swapped with your guild, your group, players nearby and a hidden chat channel.", 34, -238)

    -- Help: the tour of the basics, as a first install offers it, and the
    -- Discord for bugs and ideas.
    T:Heading(page, "Help"):SetPoint("TOPLEFT", 16, -278)
    local tour = T:Button(page, "Take the tour", 110, 22)
    tour:SetPoint("TOPLEFT", 16, -296)
    tour:SetScript("OnClick", function() if ns.Tour then ns.Tour:Start() end end)
    window:Hint(tour, "A short tour of this window, a page at a time. /ccm tour starts it too.")
    window.tour = tour
    local discord = T:Button(page, "Discord", 80, 22)
    discord:SetPoint("TOPLEFT", 134, -296)
    discord:SetScript("OnClick", ns.ShowDiscord)
    window:Hint(discord, "The Discord invite, ready to copy: bugs, ideas and help.")
    window.discord = discord
    local helpAbout = T:Text(page, "GameFontHighlightSmall", T.MUTED)
    helpAbout:SetPoint("LEFT", discord, "RIGHT", 10, 0)
    helpAbout:SetText("A tour of the basics, or the Discord for bugs and ideas.")

    -- More from Squirt: the author's other addons, and a way to open them.
    T:Heading(page, "More from Squirt"):SetPoint("TOPLEFT", 16, -338)
    local more = CreateFrame("Frame", nil, page, "BackdropTemplate")
    more:SetPoint("TOPLEFT", 16, -358)
    more:SetSize(WIDTH - NAV - 34, 74)
    T:Flat(more, T.PANEL, T.BORDER)
    local moreIcon = more:CreateTexture(nil, "ARTWORK")
    moreIcon:SetSize(36, 36)
    moreIcon:SetPoint("TOPLEFT", 12, -12)
    moreIcon:SetTexture(ns.MEDIA .. "EraUIIcon.tga") -- its own copy, so it shows without EraUI too
    local moreName = T:Text(more, "GameFontHighlight")
    moreName:SetPoint("TOPLEFT", 60, -12)
    moreName:SetText("EraUI")
    local moreAbout = T:Text(more, "GameFontHighlightSmall", T.MUTED)
    -- Two lines, then the line under them at the foot: clear of each other.
    moreAbout:SetPoint("TOPLEFT", 60, -28)
    moreAbout:SetWidth(330) -- clear of the buttons on the right
    moreAbout:SetText("The Classic look for WoW Forever's whole interface, with quality of life options.")
    local moreState = T:Text(more, "GameFontHighlightSmall", T.MUTED)
    moreState:SetPoint("BOTTOMLEFT", 60, 8)
    local moreOpen = T:Button(more, "Open", 80, 22)
    moreOpen:SetPoint("RIGHT", -12, 0)
    moreOpen:SetScript("OnClick", function()
        local run = SlashCmdList and SlashCmdList.ERAUI
        if run then
            window:Hide()
            run("")
        end
    end)
    window:Hint(moreOpen, "Open EraUI's settings, as /era does.")
    local moreLinks = {}
    for i, link in ipairs(ERAUI_LINKS) do
        local button = T:Button(more, link.label, 90, 22)
        button:SetPoint("RIGHT", -12 - (#ERAUI_LINKS - i) * 98, 0)
        button:SetScript("OnClick", function() CopyLink("EraUI on " .. link.label, link.url, link.note) end)
        window:Hint(button, "EraUI on " .. link.label .. ", as a link to copy.")
        moreLinks[i] = button
    end
    window.moreOpen, window.moreState, window.moreLinks = moreOpen, moreState, moreLinks

    function page:Refresh()
        local installed = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EraUI")
        moreOpen:SetShown(installed and true or false)
        for _, button in ipairs(moreLinks) do button:SetShown(not installed) end
        moreState:SetText(installed and "Installed. Type /era, or click Open."
            or "Get it on CurseForge or GitHub: click one for its link.")
        bars:SetChecked(B:Enabled())
        families:SetChecked(ns.Get("groupFamilies"))
        ignoreTarget:SetChecked(ns.Get("oocIgnoreTarget"))
        ammoSwap:SetShown(ns.Spells:UsesAmmo())
        ammoSwap:SetChecked(ns.Get("ammoSwap"))
        minimap:SetChecked(ns.Get("minimap"))
        free:SetChecked(ns.Get("minimapFree"))
        size:Set(ns.Get("windowScale"))
        updates:SetChecked(ns.Get("updateNotice"))
        noNews:SetChecked(ns.Get("noWhatsNew"))
        -- New files only load after a full restart: until then, no tour.
        tour:SetShown(ns.Tour ~= nil)
    end
end

-- The bar list ---------------------------------------------------------------------

-- What each page is for, in the footer on hover.
local NAV_NOTES = {
    presets = "Ready-made setups for every spec, and setups other players share, on squirtsaddons.com.",
    look ="Restyle Blizzard's Cooldown Manager and your resource display: designs, borders, fonts, text and glows.",
    layout = "One-click layouts that stack your bars around your Personal Resource Display.",
    cast = "Your own cast bar and a swing timer, under your Personal Resource Display.",
    general = "Your bars on or off, the minimap button, the window's size, update notices, the tour, the Discord and EraUI.",
    raid = "Blizzard's pull countdown, raid warnings and boss cast bars, in your look.",
    pulse = "Cooldown pulse: a big icon in the middle of your screen when a cooldown is ready.",
    totems = "Your totems on a bar of their own: each one's time left, and red when you're out of its range.",
    fill = "A spell you can't pay for fills up from the bottom with the power it needs.",
    dots = "The damage your spells still have to deal, marked on your target's health bar.",
    announce = "Calls out the spells you tick in chat: when you cast them, and when they're ready again.",
    procs = "A big icon near your character while a proc is up, and trigger glows for your interrupt, break free and cure spells.",
    skyriding = "Your Skyriding abilities on a bar of their own, only while you're on a Skyriding mount.",
}
-- (Retail: no red by range; each totem's cooldown instead.)
if ns.RETAIL then NAV_NOTES.totems = "Your totems on a bar of their own: each one's time left, and the cooldowns of the ones you pick." end

-- A bar's row (previews), or a page's tile at x (tileX): the same lit fill,
-- glow, hover and note, but the tile TILE.width wide with its name centred
-- and the accent's mark along its foot, not down its left.
local function NavItem(window, nav, key, label, y, previews, tileX)
    local item = CreateFrame("Button", nil, nav)
    if tileX then
        item:SetPoint("TOPLEFT", tileX, -y)
        item:SetSize(TILE.width, ITEM_HIGH)
    else
        item:SetPoint("TOPLEFT", 0, -y)
        item:SetPoint("RIGHT")
        item:SetHeight(previews and BAR_STEP - 2 or ITEM_HIGH)
    end
    item.fill = item:CreateTexture(nil, "BACKGROUND")
    item.fill:SetAllPoints()
    T:Fill(item.fill, T.SELECTED)
    item.glow = T:Fade(item, T.FADE.selected)
    item.glow:SetAllPoints()
    item.mark = item:CreateTexture(nil, "ARTWORK")
    item.mark:SetPoint(tileX and "BOTTOMRIGHT" or "TOPLEFT")
    item.mark:SetPoint("BOTTOMLEFT")
    if tileX then item.mark:SetHeight(2) else item.mark:SetWidth(3) end
    T:Paint(function(accent) T:Fill(item.mark, accent) end)
    local hover = item:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, .04)
    item.label = T:Text(item, "GameFontHighlight")
    -- (A bar's row is laid out again as the list is: BarRow.)
    if tileX then
        item.label:SetPoint("LEFT", 2, 0)
        item.label:SetPoint("RIGHT", -2, 0)
        item.label:SetJustifyH("CENTER")
    else
        item.label:SetPoint("TOPLEFT", 14, previews and -9 or -(ITEM_HIGH - 12) / 2)
    end
    item.label:SetText(label)
    -- A tile's name stays on one line: one too long for it (Resource fill)
    -- takes the smaller font instead of wrapping (Squirt, 2 Dec 2026).
    if tileX then
        local label2 = item.label
        if label2.SetWordWrap then label2:SetWordWrap(false) end
        local measure = label2.GetUnboundedStringWidth or label2.GetStringWidth
        local wide = measure and measure(label2)
        if type(wide) == "number" and wide > 76 then label2:SetFontObject("GameFontHighlightSmall") end
    end
    item.count = T:Text(item, "GameFontHighlightSmall", T.MUTED)
    item.count:SetPoint("TOPRIGHT", -12, previews and -10 or -(ITEM_HIGH - 10) / 2)
    item.count:SetJustifyH("RIGHT")
    if previews then
        item.icons = {}
        for i = 1, PREVIEW do
            local icon = item:CreateTexture(nil, "ARTWORK")
            icon:SetSize(14, 14)
            icon:SetPoint("TOPLEFT", 14 + (i - 1) * 16, -26)
            ns.Style:Zoom(icon)
            item.icons[i] = icon
        end
    end
    item.key = key
    item:SetScript("OnClick", function() window:Select(key) end)
    window:Hint(item, NAV_NOTES[key] or ("Your " .. label .. " bar: its icons, how it shows, and your spells to tick onto it."))
    return item
end

-- Presets, first in the list, over Your bars: a page like the others (lit
-- while it's open, the same hover), but set in from the list's sides and
-- drawn in gold whatever the accent, edged and washed in it, with the
-- game's star by its name, so it stands out.
local function PresetsItem(window, nav)
    local item = CreateFrame("Button", nil, nav, "BackdropTemplate")
    item:SetPoint("TOPLEFT", PRESETS_IN, -PRESETS_TOP)
    item:SetPoint("RIGHT", -PRESETS_IN, 0)
    item:SetHeight(ITEM_HIGH)
    T:Flat(item, T.NAV, { GOLD[1], GOLD[2], GOLD[3], .6 })
    local function Inside(region)
        region:SetPoint("TOPLEFT", 1, -1)
        region:SetPoint("BOTTOMRIGHT", -1, 1)
        return region
    end
    item.wash = Inside(T:Fade(item, T.FADE.page, GOLD))
    -- Lit as the other pages are, in gold.
    item.fill = Inside(item:CreateTexture(nil, "BACKGROUND", nil, 1))
    item.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], .12)
    item.glow = Inside(T:Fade(item, T.FADE.selected, GOLD))
    item.mark = item:CreateTexture(nil, "ARTWORK")
    item.mark:SetPoint("TOPLEFT", 1, -1)
    item.mark:SetPoint("BOTTOMLEFT", 1, 1)
    item.mark:SetWidth(3)
    item.mark:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    Inside(item:CreateTexture(nil, "HIGHLIGHT")):SetColorTexture(1, 1, 1, .04)
    item.star = Star(item, 14)
    item.star:SetPoint("LEFT", 10, 0)
    item.label = T:Text(item, "GameFontHighlight", GOLD)
    item.label:SetPoint("LEFT", item.star, "RIGHT", 6, 0)
    item.label:SetText("Presets")
    item.key = "presets"
    item:SetScript("OnClick", function() window:Select("presets") end)
    window:Hint(item, NAV_NOTES.presets)
    return item
end

-- A kind's "+ Add a bar" line (Squirt's pick, 13 Nov 2026: a + under each
-- bar to add another, instead of the button on its page): small, in the
-- accent, set in a little under the last bar of its kind (LayBars). It
-- shows, greys and says what it does as that button did: once the bar has
-- spells or an extra bar of its kind is there; greyed while another can't
-- be added (both there, four in all, a fight), saying why, a click too.
-- Clicked: that kind's next extra bar (Core.lua), its page opened.
local function PlusLine(window, nav, kind)
    local line = CreateFrame("Button", nil, nav)
    line:SetSize(NAV - 32, PLUS_HIGH)
    line:Hide()
    local hover = line:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, .04)
    line.label = T:Text(line, "GameFontHighlightSmall")
    line.label:SetPoint("LEFT", 6, 0)
    line.label:SetText("+ Add a bar")
    T:Paint(function(accent) line.label:SetTextColor(accent[1], accent[2], accent[3]) end)
    line.kind = kind
    line:SetScript("OnClick", function()
        local ok, added, message = ns.Bars:AddBar(kind)
        if not ok then
            window:Say(added)
            return window:Refresh()
        end
        window:Say(message)
        window:Select(added)
    end)
    window:Hint(line, function()
        local can, extra = ns.CanAddBar(kind)
        if not can then return extra end
        -- (Its "2" is a second bar of the kind, its "3" a third.)
        local nth = extra == ns.EXTRAS_OF[kind][2] and "third" or "second"
        return "Adds " .. ns.BAR_NAMES[extra] .. ": a " .. nth .. " " .. ns.BAR_NAMES[kind] .. " bar with its own spells, size,"
            .. " options and Layout row."
    end)
    return line
end

-- A bar's row, height high (every bar's the same): its name and count, and
-- a preview of its icons under them, always: 39 as always, a little
-- shorter with smaller icons once the bars fill their room, never under 32
-- (the list scrolls instead: LayBars). Never set in: an extra bar's row is
-- like the four's.
local function BarRow(item, height)
    item:SetHeight(height)
    local size = height >= BAR_STEP - 2 and 14 or 12
    -- The room round the name's line and the icons: 6 over, 3 between and
    -- 4 under at 39, less as it shrinks.
    local free = height - 12 - size
    local top, under = math.min(9, math.floor(free * .45 + .5)), math.min(6, math.floor(free * .3 + .5))
    item.label:ClearAllPoints()
    item.label:SetPoint("TOPLEFT", 14, -top)
    item.count:ClearAllPoints()
    item.count:SetPoint("TOPRIGHT", -12, -(top + 1))
    for i, icon in ipairs(item.icons) do
        icon:ClearAllPoints()
        icon:SetSize(size, size)
        icon:SetPoint("TOPLEFT", 14 + (i - 1) * (size + 2), -(height - under - size))
    end
end

-- Everything under the bars (the rule, Look to General, More and its
-- pages) in its place under them, from y down, as built (BuildWindow).
local function PlaceUnder(window, y)
    for _, part in ipairs(window.under) do
        part[1]:ClearAllPoints()
        part[1]:SetPoint("TOPLEFT", part[2], -(y + part[3]))
        if part[4] then part[1]:SetPoint("RIGHT", part[4], 0) end
    end
end

-- The bars' list (window.barList), pinned by two corners as every list
-- that scrolls is on this client: from the first bar's top down its view
-- (window.barView), the list's full width while it all shows, else short of
-- the thumb's room at its right. Again a moment after the window shows
-- (BuildWindow), for one pinned while the window was hidden.
local function PinBars(window)
    local list, scrolls = window.barList, window.barScrolls
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", window.navFrame, "TOPLEFT", 0, -LIST_TOP)
    list:SetPoint("BOTTOMRIGHT", window.navFrame, "TOPRIGHT", scrolls and -THUMB_ROOM or 0, -(LIST_TOP + window.barView))
    list.content:SetSize(NAV - (scrolls and THUMB_ROOM or 0), window.barHeight)
    -- (Kept within its range: back at the top once it all shows.)
    list:ScrollTo(list:GetVerticalScroll() or 0)
end

-- A bar's row in sight in a list that scrolls, with its kind's + line under
-- it too where both fit: scrolled no further than that takes.
local function BarInView(window, key)
    local list, item, view = window.barList, window.nav[key], window.barView
    local top, at = item.listY, list:GetVerticalScroll() or 0
    local bottom = top + item:GetHeight()
    local line = window.navPlus[ns.BAR_KIND[key]]
    if line:IsShown() and line.listY > top and line.listY + PLUS_HIGH - top <= view then bottom = line.listY + PLUS_HIGH end
    if top < at then
        at = top
    elseif bottom > at + view then
        at = bottom - view
    end
    list:ScrollTo(at)
end

-- The bars down the list (concept B, Squirt's pick, 13 Nov 2026): every bar
-- you have (ns.BAR_KEYS, each kind's together) a row like the four's, with
-- its own count and preview, never set in; under a kind's last bar its
-- + Add a bar line while that shows; everything else under them. Their
-- room is what the list has left over the rest (window.barRoom: 223 with
-- all five pages under More, the four with a + under each taking 220):
-- every row as always while they fit; else every row a little shorter with
-- smaller icons, down to 32 high with 12 px icons; past that rows stay so
-- and the list scrolls in the room, so no row ever loses its preview or
-- goes to one line. Either way it ends above What's new: rows made shorter
-- fill the room, and while they're as always what's under them follows
-- straight under the last. An extra bar's row is made the first time it's
-- there, and hidden while it isn't.
-- Laid out again only when the bars you have, or the + lines showing,
-- change (then true); the + lines grey on every refresh.
local function LayBars(window)
    local plus, shown = {}, {}
    for _, kind in ipairs(ns.BASE_BAR_KEYS) do
        local show = #ns.Bars:Mine(kind) > 0
        for _, extra in ipairs(ns.EXTRAS_OF[kind]) do show = show or ns.HasBar(extra) end
        window.navPlus[kind]:SetAlpha(ns.CanAddBar(kind) and 1 or .45)
        if show then plus[#plus + 1], shown[kind] = kind, true end
    end
    local laid = table.concat(ns.BAR_KEYS, " ") .. " + " .. table.concat(plus, " ")
    if window.barsLaid == laid then return false end
    window.barsLaid = laid
    -- Each bar's room: as always where it fits, else what the + lines leave,
    -- shared, but never less than the least a row takes.
    local room = window.barRoom
    local step = math.max(LEAST_STEP, math.min(BAR_STEP, math.floor((room - #plus * PLUS_STEP) / #ns.BAR_KEYS)))
    for _, key in ipairs(ns.ALL_BAR_KEYS) do
        local item = window.nav[key]
        if item and not ns.HasBar(key) then item:Hide() end
    end
    for _, line in pairs(window.navPlus) do line:Hide() end
    local y = 0
    for i, key in ipairs(ns.BAR_KEYS) do
        local item = window.nav[key]
        if not item then
            item = NavItem(window, window.barList.content, key, ns.BAR_NAMES[key], y, true)
            window.nav[key] = item
        end
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", 0, -y)
        item:SetPoint("RIGHT")
        BarRow(item, step - 2)
        item.listY = y
        item:Show()
        y = y + step
        local kind, after = ns.BAR_KIND[key], ns.BAR_KEYS[i + 1]
        if shown[kind] and not (after and ns.BAR_KIND[after] == kind) then
            local line = window.navPlus[kind]
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", 20, -y)
            line.listY = y
            line:Show()
            y = y + PLUS_STEP
        end
    end
    -- Rows made shorter fill the room (a few left over at most) and a list
    -- that scrolls takes all of it, so what's under them sits at the room's
    -- foot; else it sits under the last.
    window.barHeight, window.barScrolls = y, y > room
    window.barView = step < BAR_STEP and room or y
    PinBars(window)
    PlaceUnder(window, LIST_TOP + window.barView)
    return true
end

-- Setup ------------------------------------------------------------------------------

-- "Are you sure?": a small dialog over the whole window, for anything that
-- can't simply be clicked back. window:Ask(title, detail, button, action).
local function BuildConfirm(window)
    local shade = CreateFrame("Frame", nil, window)
    shade:SetAllPoints()
    shade:SetFrameLevel(window:GetFrameLevel() + 80)
    shade:EnableMouse(true) -- nothing behind it can be clicked meanwhile
    local dim = shade:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, .45)
    shade:Hide()
    local dialog = CreateFrame("Frame", nil, shade, "BackdropTemplate")
    dialog:SetSize(320, 112)
    dialog:SetPoint("CENTER")
    T:Flat(dialog, T.PANEL, T.CONTROL_BORDER)
    dialog.title = T:Text(dialog, "GameFontHighlight")
    dialog.title:SetPoint("TOPLEFT", 14, -14)
    dialog.title:SetWidth(292)
    dialog.detail = T:Text(dialog, "GameFontHighlightSmall", T.MUTED)
    dialog.detail:SetPoint("TOPLEFT", dialog.title, "BOTTOMLEFT", 0, -8)
    dialog.detail:SetWidth(292)
    local yes = T:Button(dialog, "", 90, 22)
    yes:SetPoint("BOTTOMRIGHT", -14, 14)
    yes.label:SetTextColor(T.WARN[1], T.WARN[2], T.WARN[3])
    local no = T:Button(dialog, "Cancel", 90, 22)
    no:SetPoint("RIGHT", yes, "LEFT", -6, 0)
    window.confirm = { shade = shade, dialog = dialog, yes = yes, no = no }
    local pending
    local function Close()
        pending = nil
        shade:Hide()
    end
    no:SetScript("OnClick", Close)
    yes:SetScript("OnClick", function()
        local action = pending
        Close()
        if action then action() end
    end)
    window:HookScript("OnHide", Close)
    function window:Ask(title, detail, label, action)
        pending = action
        dialog.title:SetText(title)
        dialog.detail:SetText(detail)
        yes:SetLabel(label)
        -- A long profile name wraps, and the dialog grows to fit it all.
        local text = (dialog.title:GetStringHeight() or 14) + 8 + (dialog.detail:GetStringHeight() or 14)
        dialog:SetHeight(math.max(112, math.ceil(14 + text + 16 + 22 + 14)))
        shade:Show()
    end
end

-- The footer: the version on the left; on the right a note for the control
-- under the mouse, or else the last message, or else who made the addon.
-- Built before the pages, which give their controls notes as they're made.

-- "Made with <heart> by Squirt", the heart and name in the accent. The font
-- has no heart, so it's a small white texture inline in the text, tinted by
-- the escape's own colour: the text lays it out, so it sits right however
-- the line is justified, and it repaints with the line.
local function Credit()
    local accent = T:Accent()
    local function Byte(v) return math.floor(math.max(0, math.min(1, v)) * 255 + .5) end
    return ("Made with |T%s:0:0:0:0:32:32:0:32:0:32:%d:%d:%d|t by |cff%sSquirt|r"):format(ns.MEDIA .. HEART,
        Byte(accent[1]), Byte(accent[2]), Byte(accent[3]), T:Hex(accent))
end

local function BuildFooter(window)
    local version = T:Text(window, "GameFontHighlightSmall", T.MUTED)
    version:SetPoint("BOTTOMLEFT", 12, 9)
    version:SetText(Version() .. "   Options > AddOns or /ccm to open")
    window.versionText = version
    local note = T:Text(window, "GameFontHighlightSmall", T.MUTED)
    note:SetPoint("BOTTOMRIGHT", -12, 9)
    note:SetJustifyH("RIGHT")
    note:SetWidth(560)
    window.note = note
    -- Shown at the next refresh, and until the one after.
    function window:Say(text)
        self.message = text
    end

    -- With a spell or item on the game cursor: over a bar's drop target (a
    -- control with .drop, the bar's key or a function giving it), what
    -- dropping it there does, worked out without changing anything;
    -- anywhere else, why it was last turned away, while it's still held.
    -- Nil while the cursor holds nothing.
    function window:Holding(hovered)
        local held = ns.Bars:Holding()
        if not held then
            self.refused = nil
            return nil
        end
        local key = hovered and hovered.drop
        if type(key) == "function" then key = key(hovered) end
        if key then
            local _, text = ns.Bars:CursorNote(key)
            return text
        end
        local refused = self.refused
        if refused and refused.held == held then return refused.text end
        self.refused = nil
    end
    -- A drop turned away: why stays up while what was dropped is still held,
    -- wherever the mouse goes (the row, its icons, its buttons).
    function window:Refused(text)
        self.refused = { held = ns.Bars:Holding(), text = text }
    end

    -- The hovered control's note, worked out afresh (some change as you
    -- click), or what the footer rests on: the last message, or the credit.
    -- A message just said goes in front of the hovered control's note until
    -- the mouse moves onto a control, or the next refresh. What's held on
    -- the cursor goes in front of both.
    function window:ShowNote()
        local hovered = self.hovered
        if hovered and not hovered:IsVisible() then hovered, self.hovered = nil, nil end
        local text = hovered and not self.saying and hovered.hint
        if type(text) == "function" then text = text(hovered) end
        self.lastNote = self.said or Credit()
        note:SetText(self.dragging or self:Holding(hovered) or text or self.lastNote)
    end
    -- While an icon is dragged in the window, what letting go of it does
    -- goes in front of everything; nil once it's let go.
    function window:DragNote(text)
        self.dragging = text
        self:ShowNote()
    end
    function window:Note(control)
        self.hovered, self.saying = control, nil
        self:ShowNote()
    end
    -- Off a control, the footer rests. Notes follow the game's own enter and
    -- leave, which know what's on top (the "Are you sure?" dialog, the
    -- profile menu, the tour's box), not where the mouse is: from a control
    -- onto the next, a row onto its buttons or back, the game sends both in
    -- the same frame, so the resting line in between is never drawn. Only
    -- the control whose note is up can take it down, whichever order the
    -- game sends them.
    function window:Unnote(control)
        if self.hovered ~= control then return end
        self.hovered = nil
        self:ShowNote()
    end
    -- Every control's note, set up the same way. text: its note, or a
    -- function for one that changes. Hooked, so each keeps its own hover
    -- look. A slider has it all over, its label and value too, and on its
    -- track, which takes the mouse over the rest.
    function window:Hint(control, text)
        if control.track then
            control:EnableMouse(true)
            self:Hint(control.track, text)
        end
        control.hint = text
        control:HookScript("OnEnter", function() window:Note(control) end)
        control:HookScript("OnLeave", function() window:Unnote(control) end)
    end
    -- Closed, nothing is under the mouse any more: open, the footer rests.
    window:HookScript("OnHide", function() window.hovered, window.dragging, window.refused = nil, nil, nil end)
    -- Something picked up or put away (or dropped on a bar): the footer
    -- follows at once, while the window is open.
    local cursor = CreateFrame("Frame", nil, window)
    cursor:RegisterEvent("CURSOR_CHANGED")
    cursor:SetScript("OnEvent", function()
        if window:IsShown() then window:ShowNote() end
    end)
    window.cursorWatch = cursor
    -- A new accent recolours the heart and name at once.
    T:Paint(function() window:ShowNote() end)
end

-- The ? beside the X: a walkthrough of the page showing (Tour.lua), or a
-- word in the footer where there's none, as over the profile menu. Hovered,
-- a tooltip just under it says what it does. Until it's first clicked (once
-- for the whole account), it gently pulses in the accent and a note under
-- it points it out, with an x to put the note away, on the pages it leaves
-- room on. Neither shows while the welcome, the tour or a walkthrough is
-- up, nor over the profile menu or What's new: they come back after, and
-- each time the window opens again.
local NUDGE_TEXT = "New: click ? for help with any page"
local NUDGE_PAD = 10
local NUDGE_TEXT_WIDTH = 240 -- one line, with room to spare
local NUDGE_GAP = 4 -- between the ? and the tip of the note's arrow
local NUDGE_ARROW = { 16, 9 }
local NUDGE_PERIOD = 2.4 -- seconds for one slow pulse, dim to lit and back
local NUDGE_FILL, NUDGE_EDGE = .3, .8 -- how much accent at its strongest: inside, and the edge

local function BuildHelp(window, header)
    local help = T:Square(header, "?")
    help:SetSize(22, 22)
    help:SetPoint("RIGHT", header.close, "LEFT", -6, 0)
    window.help = help
    function window:Help()
        if self.profilePanel and self.profilePanel:IsShown() then
            -- With Share and Import there (a new file: after a full restart).
            -- The menu's own hint, always in sight, says x deletes and a typed name makes one.
            self:Say(self.profileShare and "Click a profile or role to use it, right-click a role to save. Share or Import as text."
                or "Click a profile or role to use it, right-click a role to save. Type a name to make one.")
            return self:Refresh()
        end
        if ns.Tour and ns.Tour:StartPage(self.selected) then return end
        self:Say("Nothing to walk through here yet. Hover over anything and this line says what it does.")
        self:Refresh()
    end
    help:HookScript("OnEnter", function(self)
        T:ShowTip(self, "Page help", "Walks you through this page, a step at a time.", "below", WindowScale())
    end)
    help:HookScript("OnLeave", function(self) T:HideTip(self) end)

    -- The pulse: the accent glowing softly inside the ? and on its edge.
    local glow = help:CreateTexture(nil, "ARTWORK")
    glow:SetPoint("TOPLEFT", 1, -1)
    glow:SetPoint("BOTTOMRIGHT", -1, 1)
    glow:SetAlpha(0)
    glow:Hide()
    help.glow = glow
    -- The note: under the ? and the X, inside the window (which stays on
    -- screen), below the title bar, its arrow pointing up at the ?. Under
    -- the profile menu (60), the tour (70, 80) and Are you sure? (80).
    local nudge = CreateFrame("Frame", nil, window, "BackdropTemplate")
    nudge:SetSize(NUDGE_PAD + NUDGE_TEXT_WIDTH + 6 + 16 + 6, 28) -- its height again once the text is in
    nudge:SetFrameLevel(window:GetFrameLevel() + 50)
    nudge:SetClampedToScreen(true)
    nudge:EnableMouse(true) -- what's under it isn't clicked by mistake
    T:Flat(nudge, T.BG, T.CONTROL_BORDER)
    nudge.text = T:Text(nudge, "GameFontHighlightSmall")
    nudge.text:SetWidth(NUDGE_TEXT_WIDTH)
    nudge.text:SetJustifyH("CENTER")
    nudge.text:SetWordWrap(true)
    nudge.text:SetText(NUDGE_TEXT)
    nudge.text:SetPoint("LEFT", NUDGE_PAD, 0)
    local away = T:Square(nudge, "x")
    away:SetSize(16, 16)
    away:SetPoint("RIGHT", -6, 0)
    window:Hint(away, "Put this note away. The ? stays, for help with any page.")
    nudge.close = away
    nudge:SetHeight(2 * 8 + math.max(12, math.ceil(nudge.text:GetStringHeight() or 12)))
    nudge:SetPoint("TOPRIGHT", header.close, "BOTTOMRIGHT", 0, -(NUDGE_GAP + NUDGE_ARROW[2]))
    nudge.arrow = nudge:CreateTexture(nil, "ARTWORK")
    nudge.arrow:SetTexture(ns.MEDIA .. "TourArrow.tga")
    nudge.arrow:SetSize(NUDGE_ARROW[1], NUDGE_ARROW[2])
    nudge.arrow:SetTexCoord(0, 1, 0, 1)
    nudge.arrow:SetPoint("TOP", help, "BOTTOM", 0, -NUDGE_GAP)
    nudge:Hide()
    window.helpNudge = nudge

    -- Runs every frame until the ? is clicked: the note and the pulse, held
    -- back while something else is up.
    local driver = CreateFrame("Frame", nil, window)
    driver:SetSize(1, 1)
    driver:SetPoint("TOPLEFT")
    nudge.driver = driver
    local since, accent = 0, nil
    -- The accent picked, kept here (this runs every frame), and its share of
    -- the edge's colour worked out in place, with nothing made each frame.
    T:Paint(function(colour) accent = colour end)
    local function Edge(share)
        local from = T.CONTROL_BORDER
        help:SetBackdropBorderColor(from[1] + (accent[1] - from[1]) * share, from[2] + (accent[2] - from[2]) * share,
            from[3] + (accent[3] - from[3]) * share, 1)
    end
    local function Held()
        return (ns.Tour ~= nil and ns.Tour:Active()) or (window.profilePanel ~= nil and window.profilePanel:IsShown())
            or (ns.notes ~= nil and ns.notes:IsShown())
    end
    -- The note only where nothing is under it: the bar pages and General.
    -- Elsewhere buttons or words sit at the right of the page's top row, so
    -- there only the ? pulses: on a bar page too while it shows Clear (once
    -- the bar has spells) or an extra bar's Remove bar (BarPage.lua).
    local function Room()
        local key = window.selected
        if ns.BAR_NAMES[key] ~= nil then
            local page = window.pages and window.pages.bar
            return not (page and (page.another:IsShown() or page.clear:IsShown()))
        end
        return key == "general"
    end
    local function Update(_, elapsed)
        since = (since + (elapsed or 0)) % NUDGE_PERIOD
        local held = Held()
        nudge:SetShown(not held and Room())
        glow:SetShown(not held)
        -- Dim to lit and back, smoothly.
        local share = held and 0 or (1 - math.cos(since / NUDGE_PERIOD * 2 * math.pi)) / 2
        glow:SetAlpha(NUDGE_FILL * share)
        Edge(NUDGE_EDGE * share)
    end
    driver:SetScript("OnUpdate", Update)
    -- Clicked once, by the ? or the note's x: gone for good.
    local function Seen()
        ns.SetHelpSeen()
        driver:Hide()
        nudge:Hide()
        glow:Hide()
        Edge(0)
    end
    driver:SetShown(not ns.HelpSeen())
    away:SetScript("OnClick", Seen)
    help:SetScript("OnClick", function(self)
        T:HideTip(self)
        Seen()
        window:Help()
    end)
    -- Each time the window opens the pulse starts dim, the note waiting a
    -- frame to see what else is up; closed, both go with it.
    window:HookScript("OnShow", function() since = 0 end)
    window:HookScript("OnHide", function()
        T:HideTip(help)
        nudge:Hide()
        glow:Hide()
    end)
    -- A new accent: the note and the glow at once, the ?'s edge next frame.
    T:Paint(function(accent)
        nudge:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
        nudge.arrow:SetVertexColor(accent[1], accent[2], accent[3], 1)
        glow:SetColorTexture(accent[1], accent[2], accent[3], 1)
    end)
end

-- Smaller (a player's ask, 22 Nov 2026: to see the screen while moving bars):
-- the - in the title bar swaps the window for a small strip where its title
-- bar was, with Lock bars (or Unlock bars) and Open. Your bars stay as they
-- were; the strip's X locks them, as closing the window does. Opening the
-- window any way (Open, /ccm, the minimap button) puts the strip away.
-- Unlock all (furiant, 29 Dec 2026: one layout mode showing everything): the
-- bars unlocked, and every part with a place of its own out to drag with
-- them. Unlock bars on the Layout page does the same (Bars.lua calls
-- ns.ShowAllMovers). Each part's own Move still works by itself.
local allShown = false
local MOVERS = { "ProcAlerts", "ShieldArc", "Dots", "Pulse", "Skyriding" }

function ns.AllUnlocked()
    return allShown
end

function ns.ShowAllMovers(on)
    on = on and true or false
    -- Locked and nothing out: leave a part's own Move alone.
    if not on and not allShown then return end
    -- Still "all" while each locks, so none brings the window back on its page.
    allShown = true
    for _, name in ipairs(MOVERS) do
        local part = ns[name]
        if part and part.MoveAll then part:MoveAll(on) end
    end
    allShown = on
end

function ns.SetAllUnlocked(on)
    if ns.Bars and ns.Bars:Enabled() then
        ns.Bars:SetUnlocked(on)
    else
        ns.ShowAllMovers(on)
    end
end

local function BuildSmall(window, header)
    local button = T:Square(header, "")
    button:SetSize(22, 22)
    button:SetPoint("RIGHT", window.help, "LEFT", -6, 0)
    window.smallButton = button
    -- A bar in the accent, not a "-" (Squirt: "cant really tell its there").
    local line = button:CreateTexture(nil, "OVERLAY")
    line:SetSize(10, 2)
    line:SetPoint("CENTER", 0, -3)
    T:Paint(function(accent) line:SetColorTexture(accent[1], accent[2], accent[3], 1) end)
    button.line = line
    window:Hint(button, "Make the window small, so you can see your bars while you move them. They stay unlocked.")
    local strip = CreateFrame("Frame", "FECMSmallFrame", UIParent, "BackdropTemplate")
    strip:SetSize(360, 38)
    strip:SetFrameStrata(WINDOW_STRATA)
    strip:SetToplevel(true)
    strip:SetClampedToScreen(true)
    strip:EnableMouse(true)
    strip:SetMovable(true)
    strip:RegisterForDrag("LeftButton")
    strip:SetScript("OnDragStart", strip.StartMoving)
    -- Kept where you drag it, for every time it shows (Squirt, 30 Dec 2026:
    -- it sat over his proc alerts each time).
    strip:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local left, top = self:GetLeft(), self:GetTop()
        if left and top then ns.SetSmallSpot(math.floor(left + .5), math.floor(top + .5)) end
    end)
    T:Flat(strip, T.HEADER, T.CONTROL_BORDER)
    strip:Hide()
    window.small = strip
    -- Easy to spot over the world (Squirt: "cant really tell its there"): the
    -- addon's icon, its name with the accent, an accent edge and a line on top.
    local icon = strip:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", 9, 0)
    icon:SetTexture(ns.MEDIA .. "FECMIcon.tga")
    local name = T:Text(strip, "GameFontHighlight")
    name:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    local top = strip:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", -1, -1)
    top:SetHeight(2)
    T:Paint(function(accent)
        name:SetText("|cff" .. T:Hex(accent) .. "Cooldown|r Manager")
        strip:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
        top:SetColorTexture(accent[1], accent[2], accent[3], 1)
    end)
    local close = T:Square(strip, "X")
    close:SetSize(22, 22)
    close:SetPoint("RIGHT", -7, 0)
    local open = T:Button(strip, "Open", 54, 22)
    open:SetPoint("RIGHT", close, "LEFT", -6, 0)
    local lock = T:Button(strip, "Lock all", 80, 22)
    lock:SetPoint("RIGHT", open, "LEFT", -6, 0)
    strip.close, strip.open, strip.lock = close, open, lock
    local function Label()
        lock:SetLabel(ns.AllUnlocked() and "Lock all" or "Unlock all")
    end
    strip:SetScript("OnShow", Label)
    lock:SetScript("OnClick", function()
        ns.SetAllUnlocked(not ns.AllUnlocked())
        Label()
    end)
    open:SetScript("OnClick", function() window:Show() end)
    close:SetScript("OnClick", function()
        strip:Hide()
        ns.SetAllUnlocked(false)
    end)
    local function Shrink()
        -- Where the window's title bar was, the strip's top left on its top
        -- left, at the window's size (Window size).
        strip:SetScale(WindowScale())
        local left, top = window:GetLeft(), window:GetTop()
        strip:ClearAllPoints()
        local keptX, keptY = ns.SmallSpot()
        if keptX then
            strip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", keptX, keptY)
        elseif left and top then
            local scale = window:GetEffectiveScale() / strip:GetEffectiveScale()
            strip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * scale, top * scale)
        else
            strip:SetPoint("TOP", UIParent, "TOP", 0, -120)
        end
        window.shrinking = true
        window:Hide()
        window.shrinking = nil
        strip:Show()
    end
    button:SetScript("OnClick", Shrink)

    -- Unlock all, beside the -: everything out to drag, and the window made
    -- small so you can see them. Lock all (here or on the strip) locks them.
    local all = T:Button(header, "Unlock all", 84, 22)
    all:SetPoint("RIGHT", button, "LEFT", -6, 0)
    window.unlockAll = all
    function all:Refresh()
        self:SetLabel(ns.AllUnlocked() and "Lock all" or "Unlock all")
    end
    all:SetScript("OnShow", all.Refresh)
    all:SetScript("OnClick", function(self)
        if ns.AllUnlocked() then
            ns.SetAllUnlocked(false)
            self:Refresh()
            return
        end
        if InCombatLockdown() then return end
        ns.SetAllUnlocked(true)
        self:Refresh()
        Shrink()
    end)
    window:Hint(all, "Show everything this addon puts on your screen, to move at once: your bars, proc alerts,"
        .. " DoTs, the pulse and the shield. The window goes small so you can see them.")
end

-- Window size (the General page): the window at the size picked, with every
-- pop-up and panel in it (they're its own), and the small strip with it.
-- Its middle stays where it is on the screen, so it grows or shrinks round
-- it, and it's kept on the screen as ever. The link box and the ?'s tooltip
-- take the size as they show. (window.sizeScale: the scale it has now.)
function ns.ApplyWindowScale()
    local window = ns.window
    if not window then return end
    local scale, old = WindowScale(), window.sizeScale or 1
    if window.small then window.small:SetScale(scale) end
    if math.abs(scale - old) < .001 then return end
    local x, y = window:GetCenter()
    window:SetScale(scale)
    window.sizeScale = scale
    if type(x) == "number" and type(y) == "number" then
        window:ClearAllPoints()
        window:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * old / scale, y * old / scale)
    end
    if copyBox then copyBox:SetScale(scale) end
end

local function BuildWindow()
    local window = CreateFrame("Frame", "FECMFrame", UIParent, "BackdropTemplate")
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER", 0, 40)
    window.sizeScale = WindowScale() -- Window size (General page; ns.ApplyWindowScale)
    window:SetScale(window.sizeScale)
    window:SetFrameStrata(WINDOW_STRATA)
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    T:Flat(window, T.BG, T.CONTROL_BORDER)
    window:Hide()
    -- Set before anything hooks these: setting a script later would drop the
    -- hooks the pages and the profile menu add.
    window:SetScript("OnShow", function(self)
        if self.small then self.small:Hide() end -- (open again: the small strip goes, BuildSmall)
        -- A size picked as it last closed mid-drag (Window size) takes now.
        ns.ApplyWindowScale()
        self:Refresh()
    end)
    window:SetScript("OnHide", function(self)
        -- Closed mid-drag, it never hears the mouse let go: stop moving now.
        self:StopMovingOrSizing()
        -- Made smaller (BuildSmall), your bars stay unlocked to move.
        if not self.shrinking then ns.SetAllUnlocked(false) end
        -- A colour row's pop-up goes with it.
        ClosePopup()
    end)
    ns.CloseOnEscape(window)

    -- Header: the addon's icon, and "Enhanced" in the accent.
    local header = T:TitleBar(window, HEADER)
    -- The accent washes in from the right, over the title bar and the pages.
    window.fades = { header = header.fade, page = T:Fade(window, T.FADE.page) }
    window.fades.page:SetPoint("TOPLEFT", NAV + 1, -(HEADER + 1))
    window.fades.page:SetPoint("BOTTOMRIGHT", -1, FOOTER)
    window.close = header.close
    window.header = header
    BuildFooter(window)
    window:Hint(header.close, "Close the window. The minimap button or /ccm opens it again.")
    BuildHelp(window, header)
    BuildSmall(window, header)
    BuildConfirm(window)
    ns.BuildProfileMenu(window, header, window.unlockAll)

    -- The bar list down the left.
    local nav = CreateFrame("Frame", nil, window, "BackdropTemplate")
    nav:SetPoint("TOPLEFT", 1, -(HEADER + 1))
    nav:SetPoint("BOTTOMLEFT", 1, FOOTER)
    nav:SetWidth(NAV)
    window.navFrame = nav
    T:Flat(nav, T.NAV, T.NAV)
    local edge = nav:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPRIGHT")
    edge:SetPoint("BOTTOMRIGHT")
    edge:SetWidth(1)
    T:Fill(edge, T.BORDER)
    window.nav = {}
    -- Search settings over everything (Search.lua, a new file, so only after
    -- a full restart): Presets and the bars go down under it. The window is
    -- built once, so this moves them once.
    local searchRoom = ns.BuildSearch and ns.BuildSearch(window, nav) or 0
    LIST_TOP, PRESETS_TOP = LIST_TOP + searchRoom, PRESETS_TOP + searchRoom
    if ns.RETAIL then LIST_TOP = LIST_TOP - (ITEM_HIGH + 4) end -- (no Presets there, below)
    -- Presets first, over the bars (PresetsItem).
    window.nav.presets = PresetsItem(window, nav)
    -- (Retail: the presets are Forever's, so no line for them there.)
    if ns.RETAIL then window.nav.presets:Hide() end
    -- The addon's own bars, headed so they aren't taken for Blizzard's
    -- Essential or Utility Cooldowns.
    local yours = T:Text(nav, "GameFontHighlightSmall", T.MUTED)
    yours:SetPoint("TOPLEFT", 14, -(LIST_TOP - 16))
    yours:SetText("YOUR BARS")
    window.yourBars = yours
    -- The bars, in a list that scrolls once they don't all fit (LayBars):
    -- the four, each kind's + Add a bar line (none showing yet) and the
    -- extra bars you add. Pinned as the four are now, and again as the
    -- window shows (PinBars).
    local list = T:Scroll(nav, NAV)
    window.barList = list
    window:Hint(list.thumb, ns.SCROLL_NOTE)
    local y = 0
    for _, key in ipairs(ns.BASE_BAR_KEYS) do
        window.nav[key] = NavItem(window, list.content, key, ns.BAR_NAMES[key], y, true)
        BarRow(window.nav[key], BAR_STEP - 2)
        window.nav[key].listY = y
        y = y + BAR_STEP
    end
    window.navPlus = {}
    for _, kind in ipairs(ns.BASE_BAR_KEYS) do window.navPlus[kind] = PlusLine(window, list.content, kind) end
    window.barsLaid = table.concat(ns.BASE_BAR_KEYS, " ") .. " + "
    window.barHeight, window.barView, window.barScrolls = y, y, false
    PinBars(window)
    window:HookScript("OnShow", function() C_Timer.After(0, function() PinBars(window) end) end)
    y = LIST_TOP + y
    -- Everything under the bars, where it always was, each part kept with
    -- its x, how far under the bars it is and its right edge if it has one,
    -- for LayBars to place it under the bars' room.
    local under, bars = {}, y
    window.under = under
    local function Under(part, x, at, right)
        under[#under + 1] = { part, x, at, right }
        return part
    end
    local rule = nav:CreateTexture(nil, "BORDER")
    rule:SetPoint("TOPLEFT", 12, -(y + 4))
    rule:SetPoint("RIGHT", -12, 0)
    rule:SetHeight(1)
    T:Fill(rule, T.BORDER)
    Under(rule, 12, 4, -12)
    y = y + 12
    -- The pages as tiles, two to a row: left, then right, then the next row
    -- 28 under. A page that isn't there leaves no gap; a row left with one
    -- tile is ended before the next part (EndRow).
    local column = 0
    local function Listed(key, label)
        local x = TILE.x[column + 1]
        window.nav[key] = Under(NavItem(window, nav, key, label, y, false, x), x, y - bars)
        column = 1 - column
        if column == 0 then y = y + ITEM_STEP end
    end
    local function EndRow()
        if column == 1 then column, y = 0, y + ITEM_STEP end
    end
    Listed("look", "Look")
    Listed("layout", "Layout")
    -- New files only load after a full restart: until then there's no Cast bar page.
    local castPage = ns.BuildCastBarPage ~= nil
    if castPage then Listed("cast", "Cast bar") end
    Listed("general", "General")
    EndRow()
    -- More: pages beyond the Cooldown Manager and your bars, headed like
    -- your bars: Raid Timers, then Cooldown pulse (Pulse on its tile), then
    -- Totems (shamans only), then Resource fill, then DoTs. New files, so
    -- each only after a full restart.
    local raidPage = ns.BuildRaidTimersPage ~= nil
    local pulsePage = ns.BuildPulsePage ~= nil
    local totemsPage = ns.BuildTotemsPage ~= nil and ns.Totems ~= nil and ns.Totems:ForMe()
    -- The Resource fill and DoTs pages, each behind its own switch (set at the
    -- top of this file): both were held back from the 28 Nov 2026 release and
    -- are back on, the fill seen in game and the DoTs list's row fixed.
    local fillPage = ns.FILL_PAGE_READY == true and ns.BuildFillPage ~= nil and ns.Fill ~= nil
    local dotsPage = ns.DOTS_PAGE_READY == true and ns.BuildDotsPage ~= nil and ns.Dots ~= nil and not ns.RETAIL
    -- Announce (22 Dec 2026), last: a new file, so after a full restart.
    local announcePage = ns.BuildAnnouncePage ~= nil
    -- Proc alerts (23 Dec 2026), after it: a new file too.
    local procsPage = ns.BuildProcAlertsPage ~= nil and ns.ProcAlerts ~= nil
    -- Skyriding (retail only, 1 Jan 2027), last: a new file too.
    local skyPage = ns.BuildSkyridingPage ~= nil and ns.Skyriding ~= nil and ns.Skyriding:Available()
    if raidPage or pulsePage or totemsPage or fillPage or dotsPage or announcePage or procsPage or skyPage then
        local moreRule = nav:CreateTexture(nil, "BORDER")
        moreRule:SetPoint("TOPLEFT", 12, -(y + 3))
        moreRule:SetPoint("RIGHT", -12, 0)
        moreRule:SetHeight(1)
        T:Fill(moreRule, T.BORDER)
        Under(moreRule, 12, y + 3 - bars, -12)
        local moreHeading = T:Text(nav, "GameFontHighlightSmall", T.MUTED)
        moreHeading:SetPoint("TOPLEFT", 14, -(y + 9))
        moreHeading:SetText("MORE")
        window.moreHeading = Under(moreHeading, 14, y + 9 - bars)
        y = y + 23
        if raidPage then Listed("raid", "Raid Timers") end
        if pulsePage then Listed("pulse", "Pulse") end
        if totemsPage then Listed("totems", "Totems") end
        if fillPage then Listed("fill", "Resource fill") end
        if dotsPage then Listed("dots", "DoTs") end
        if announcePage then Listed("announce", "Announce") end
        if procsPage then Listed("procs", "Proc alerts") end
        if skyPage then Listed("skyriding", "Skyriding") end
        EndRow()
    end
    -- The bars' room (LayBars): the list's height (489) less What's new at
    -- its foot with 3 over it (12 + 22 + 3), Presets and the heading over
    -- the bars (56) and everything under them (173 with all five pages
    -- under More, three rows of tiles; 145 with four): 223, or 251 without
    -- a shaman's Totems. The search box takes 24 more off the top (199 and
    -- 227). The four with a + under each take 220, so without Totems all of
    -- it fits; more bars are laid out shorter (LayBars), down to the least
    -- a row takes, and the list scrolls past that.
    window.barRoom = (HEIGHT - HEADER - FOOTER - 1) - (12 + 22 + 3) - LIST_TOP - (y - 2 - bars)
    if window.barRoom < window.barHeight then window.barsLaid = nil end
    -- What's new in this version, at the foot of the list.
    local news = T:Button(nav, "What's new", NAV - 24, 22)
    news:SetPoint("BOTTOMLEFT", 12, 12)
    news:SetScript("OnClick", function() if ns.ShowNotes then ns.ShowNotes() end end)
    window:Hint(news, "What changed in this version. /ccm new shows it too.")
    window.news = news

    -- Pages fill the rest.
    local function Page()
        local page = CreateFrame("Frame", nil, window)
        page:SetPoint("TOPLEFT", NAV + 1, -(HEADER + 1))
        page:SetPoint("BOTTOMRIGHT", -1, FOOTER)
        page:Hide()
        return page
    end
    window.pages = { presets = Page(), look = Page(), layout = Page(), general = Page(), bar = Page() }
    BuildPresets(window, window.pages.presets, WIDTH - NAV - 2)
    BuildLook(window, window.pages.look, WIDTH - NAV - 2)
    ns.BuildLayoutPage(window, window.pages.layout, WIDTH - NAV - 2, HEIGHT - HEADER - FOOTER - 1)
    if castPage then
        window.pages.cast = Page()
        ns.BuildCastBarPage(window, window.pages.cast, WIDTH - NAV - 2)
    end
    if raidPage then
        window.pages.raid = Page()
        ns.BuildRaidTimersPage(window, window.pages.raid, WIDTH - NAV - 2)
    end
    if pulsePage then
        window.pages.pulse = Page()
        ns.BuildPulsePage(window, window.pages.pulse, WIDTH - NAV - 2)
    end
    if totemsPage then
        window.pages.totems = Page()
        ns.BuildTotemsPage(window, window.pages.totems, WIDTH - NAV - 2)
    end
    if fillPage then
        window.pages.fill = Page()
        ns.BuildFillPage(window, window.pages.fill, WIDTH - NAV - 2)
    end
    if dotsPage then
        window.pages.dots = Page()
        ns.BuildDotsPage(window, window.pages.dots, WIDTH - NAV - 2)
    end
    if announcePage then
        window.pages.announce = Page()
        ns.BuildAnnouncePage(window, window.pages.announce, WIDTH - NAV - 2)
    end
    if procsPage then
        window.pages.procs = Page()
        ns.BuildProcAlertsPage(window, window.pages.procs, WIDTH - NAV - 2)
    end
    if skyPage then
        window.pages.skyriding = Page()
        ns.BuildSkyridingPage(window, window.pages.skyriding, WIDTH - NAV - 2)
    end
    BuildGeneral(window, window.pages.general)
    ns.BuildBarPage(window, window.pages.bar, WIDTH - NAV - 2)

    window.selected = "cd"
    function window:Select(key)
        self.selected = key
        self.profilePanel:Hide()
        ClosePopup()
        -- And the Health and power text panel, whose shade would leave the
        -- new page dimmed and blocked (the tour, /ccm reset, What's new).
        if self.textPanel then self.textPanel:Hide() end
        if self.presetsPanel then self.presetsPanel:Hide() end
        if self.iconPanel then self.iconPanel:Hide() end
        if self.spellPanel then self.spellPanel:Hide() end
        if self.dotsPanel then self.dotsPanel:Hide() end -- Which spells (DotsPage.lua)
        self:Refresh()
        if ns.Tour then ns.Tour:Sync() end
    end

    function window:Refresh()
        self:RefreshProfiles()
        if self.unlockAll then self.unlockAll:Refresh() end
        -- An extra bar's page (Extra bars, Core.lua) whose bar is gone (removed,
        -- or another profile switched to): its kind's page instead.
        if ns.BAR_NAMES[self.selected] and not ns.HasBar(self.selected) then self.selected = ns.BAR_KIND[self.selected] end
        local selected = self.selected
        local barPage = ns.BAR_NAMES[selected] ~= nil
        -- The list has every bar you have, each extra one too, and the + Add
        -- a bar lines (LayBars). In a list that scrolls, the lit bar comes
        -- into sight once it's lit or laid out again, not on every refresh
        -- (that would undo the wheel).
        local relaid = LayBars(self)
        local lit = self.nav[selected] and selected or ns.BAR_KIND[selected] or selected
        if self.barScrolls and ns.BAR_NAMES[lit] and (relaid or lit ~= self.barSeen) then BarInView(self, lit) end
        self.barSeen = lit
        for key, item in pairs(self.nav) do
            local chosen = key == lit
            item.fill:SetShown(chosen)
            item.glow:SetShown(chosen)
            item.mark:SetShown(chosen)
            if ns.BAR_NAMES[key] and ns.HasBar(key) then
                -- Yours only: another class's, in a shared profile, stay hidden,
                -- and one you haven't learned yet shows greyed in its own icon.
                local spells = ns.Bars:Mine(key)
                item.count:SetText(#spells)
                for i, preview in ipairs(item.icons) do
                    if spells[i] then
                        preview:SetTexture(ns.Spells:Icon(spells[i]))
                        preview:SetDesaturated(ns.Spells:Find(spells[i]) == nil)
                    end
                    preview:SetShown(spells[i] ~= nil)
                end
            end
        end
        -- A page this game doesn't have (DoTs, picked on Forever, opened on
        -- retail): the Look page instead. Audit 31 Dec 2026.
        if not barPage and not self.pages[selected] then
            selected = self.pages.look and "look" or next(self.pages)
            self.selected = selected
        end
        for key, page in pairs(self.pages) do
            page:SetShown(key == (barPage and "bar" or selected))
        end
        if barPage then self.pages.bar:Refresh(selected) else self.pages[selected]:Refresh() end
        -- A message takes the footer, even from the control just clicked,
        -- for now: the next refresh without one, or the mouse onto another
        -- control, brings a hovered control's note back, updated.
        self.said, self.message = self.message, nil
        self.saying = self.said ~= nil
        self:ShowNote()
    end

    ns.window = window
    -- What Switch with my talents last did before the window was first made,
    -- in the footer as it first opens (Core.lua TalentNote).
    if ns.talentNote then window:Say(ns.talentNote) end
    return window
end

function ns.ShowWindow()
    local window = ns.window or BuildWindow()
    -- Clear of the Health and power text panel for whatever opened it (the
    -- tour's first step points at the menu under it, and picks no page).
    if window.textPanel then window.textPanel:Hide() end
    if window.presetsPanel then window.presetsPanel:Hide() end
    if window.iconPanel then window.iconPanel:Hide() end
    if window.spellPanel then window.spellPanel:Hide() end
    if window.dotsPanel then window.dotsPanel:Hide() end -- Which spells (DotsPage.lua)
    window:Show()
    window:Raise()
end

-- /fecm reset: opens the Layout page and asks, just as its Reset button does.
function ns.AskReset()
    ns.ShowWindow()
    local window = ns.window
    window:Select("layout")
    local reset = window.pages.layout.reset
    if reset then reset:Click() end
end

function ns.Toggle()
    local window = ns.window or BuildWindow()
    window:SetShown(not window:IsShown())
end
