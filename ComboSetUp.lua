-- The combo points' height and spot (a player's idea): a small pop-up from
-- the Look page's Set up, beside the Combo points tick. Height: as tall as
-- the power bar until you move it, or 3 to 30. Spot: under the display's
-- lowest bar, as before, or over its health bar; the cast bar, swing timer
-- and your rows move so nothing overlaps (Resource.lua, Layout.lua). It
-- works with the tick off too: the settings wait for when it's on. Or
-- Vertical (a player's idea): a column beside your bars on the side picked,
-- filling bottom to top, as wide as the height picked here. A window
-- pop-up (ns.PagePopup): one at a time, gone on Escape, a click elsewhere,
-- another page or the window closing.
local _, ns = ...
local T = ns.Theme

local WIDTH, HEIGHT = 230, 110
local SIDE_X = 134 -- the side's choices, past the Vertical tick and its label

function ns.ComboSetUp(window)
    local popup = ns.PagePopup(window, WIDTH, HEIGHT)
    local function Apply()
        if ns.Resource then ns.Resource:Apply() end
    end
    local title = T:Heading(popup, "Combo points")
    title:SetPoint("TOPLEFT", 10, -10)
    local reset = T:Button(popup, "Reset", 54, 18)
    reset:SetPoint("TOPRIGHT", -8, -6)
    local height = T:Slider(popup, "Height", { ns.COMBO_HEIGHT_LOW, ns.COMBO_HEIGHT[2] }, 1, WIDTH - 20, function(value)
        ns.Set("prdComboHeight", value)
        Apply()
    end, 56)
    height:SetPoint("TOPLEFT", 10, -32)
    local spotLabel = T:Text(popup, "GameFontHighlight")
    spotLabel:SetPoint("TOPLEFT", 10, -62)
    spotLabel:SetText("Spot")
    local spot = T:Segmented(popup, { { key = "below", label = "Below" }, { key = "above", label = "Above" } }, 120, function(key)
        ns.Set("prdComboAt", key)
        popup:Refresh()
        Apply()
    end)
    spot:SetPoint("TOPLEFT", 60, -58)
    -- Vertical: a column beside your bars, and which side of them.
    local vertical = T:Check(popup, "Vertical", function(self)
        ns.Set("prdComboColumn", self:GetChecked())
        popup:Refresh()
        Apply()
    end)
    vertical:SetPoint("TOPLEFT", 10, -86)
    local sideLabel = T:Text(popup, "GameFontHighlight")
    sideLabel:SetPoint("TOPLEFT", SIDE_X - 34, -86)
    sideLabel:SetText("Side")
    local sides = {}
    for _, key in ipairs(ns.VERT_SIDES) do sides[#sides + 1] = { key = key, label = ns.VERT_SIDE_NAMES[key] } end
    local side = T:Segmented(popup, sides, WIDTH - 8 - SIDE_X, function(key)
        ns.Set("prdComboSide", key)
        popup:Refresh()
        Apply()
    end)
    side:SetPoint("TOPLEFT", SIDE_X, -82)
    reset:SetScript("OnClick", function()
        ns.Set("prdComboHeight", 0)
        ns.Set("prdComboAt", "below")
        ns.Set("prdComboColumn", false)
        ns.Set("prdComboSide", ns.DEFAULTS.prdComboSide)
        Apply()
        popup:Refresh()
    end)
    local function Column() return ns.Get("prdComboColumn") == true end
    local COLUMN_SPOT = "Standing in a column beside your bars: untick Vertical to put them under or over the display."
    window:Hint(popup, "The combo points' height and spot. Escape or a click elsewhere closes this.")
    window:Hint(reset, "As tall as your power bar again, under the display.")
    window:Hint(height, function()
        if Column() then return "How wide the column is. Until you move this, it's as wide as your power bar is tall." end
        return "How tall the combo points are. Until you move this, they're as tall as your power bar."
    end)
    window:Hint(spot.buttons[1], function() return Column() and COLUMN_SPOT or "Under the display's lowest bar, as before." end)
    window:Hint(spot.buttons[2], function()
        return Column() and COLUMN_SPOT or "Over the display's health bar. Rows above, and your cast bar when it's set above too, go over them."
    end)
    window:Hint(vertical, "A column beside your bars, filling from the bottom up, as tall as your bars stacked on the Layout page"
        .. " (the display alone without them).")
    local SIDE_OFF = "Tick Vertical first."
    window:Hint(side.buttons[1], function() return Column() and "Left of your bars. The vertical power bar, on the same side, stands nearer." or SIDE_OFF end)
    window:Hint(side.buttons[2], function() return Column() and "Right of your bars. The vertical power bar, on the same side, stands nearer." or SIDE_OFF end)
    popup.title, popup.reset, popup.height, popup.spotLabel, popup.spot = title, reset, height, spotLabel, spot
    popup.vertical, popup.sideLabel, popup.side = vertical, sideLabel, side

    -- The height in use (the power bar's, while yours is 0), kept within the
    -- slider's ends, and the spot picked; standing in a column, its width,
    -- the side picked, and the spot greyed.
    function popup:Refresh()
        local now = ns.Resource and ns.Resource:ComboHeight() or ns.COMBO_HEIGHT_LOW
        now = math.max(ns.COMBO_HEIGHT_LOW, math.min(ns.COMBO_HEIGHT[2], math.floor(now + .5)))
        local column = Column()
        height.label:SetText(column and "Width" or "Height")
        height:Set(now)
        spot:SetSelected(ns.Get("prdComboAt"))
        spot:SetUsable(not column)
        vertical:SetChecked(column)
        side:SetSelected(ns.Get("prdComboSide"))
        side:SetUsable(column)
    end
    -- Under the button that opened it; clicked again, it closes.
    function popup:Toggle(owner)
        if self:IsOpen() then return self:Close() end
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -4)
        self:Open(owner)
        self:Refresh()
    end
    return popup
end
