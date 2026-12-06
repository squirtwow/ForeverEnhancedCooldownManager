-- Snap to grid (Snap.lua; Layout page): a bar let go after a drag lands on
-- the nearest grid line from the middle of the screen, or lines up with
-- another bar's edge or middle (or the screen's middle) within 8; off,
-- nothing moves. Run from the addon folder.
local checks = 0
local function equal(got, want, label)
    checks = checks + 1
    assert(got == want, label .. ": expected " .. tostring(want) .. ", got " .. tostring(got))
end

-- A small screen: UIParent 1000 x 600 at scale 1, its middle at 500, 300.
local Proto = {}
local function New()
    return setmetatable({ shown = true, scale = 1, scripts = {} }, { __index = function(_, k)
        if Proto[k] then return Proto[k] end
        if type(k) == "string" and k:match("^[A-Z]") then return function() end end
    end })
end
function Proto:Show() self.shown = true end
function Proto:Hide() self.shown = false end
function Proto:IsShown() return self.shown end
function Proto:SetScript(k, fn) self.scripts[k] = fn end
function Proto:GetEffectiveScale() return self.scale end
function Proto:GetRect() return self.x, self.y, self.w, self.h end
function Proto:GetCenter() return self.x + self.w / 2, self.y + self.h / 2 end
function Proto:GetWidth() return self.w end
function Proto:GetHeight() return self.h end
function Proto:SetPoint(point, _, relPoint, x, y)
    if not self.w then return end -- a grid line
    assert(point == "CENTER" and relPoint == "BOTTOMLEFT", "snapped by its middle from the screen's corner")
    self.x, self.y = x - self.w / 2, y - self.h / 2
end
function Proto:CreateTexture() return New() end

_G.UIParent = New()
UIParent.x, UIParent.y, UIParent.w, UIParent.h = 0, 0, 1000, 600
_G.CreateFrame = function() return New() end
_G.GetPhysicalScreenSize = function() return 1000, 768 end

local settings = { snapGrid = false, snapSize = 16 }
local unlocked = false
local ns = { Bars = { IsUnlocked = function() return unlocked end } }
function ns.Get(key) return settings[key] end
assert(loadfile("Snap.lua"))("ForeverEnhancedCooldownManager", ns)
local S = ns.Snap

-- One way across: the nearest grid line to the low edge, middle or high edge.
local move, line = S.Axis(3, 103, 16, {})
equal(move, -3, "low edge 3 onto 0")
move, line = S.Axis(20, 120, 16, nil)
equal(move, -4, "low edge 20 onto 16 (middle 6 off 64, high 8 off 128)")
equal(line, 16, "lands on 16")
equal((S.Axis(-55, 45, 16, nil)), 3, "high edge 45 onto 48 (low 7 off, middle 5 off)")
-- Another bar's line within 8 wins over a nearer grid line.
move, line = S.Axis(100, 200, 16, { 205 })
equal(move, 5, "high edge pulled to the other bar's 205")
equal(line, 205, "lands on the other bar's line")
equal((S.Axis(100, 200, 16, { 215 })), -4, "215 is 15 off: the grid's 96 instead")
equal((S.Axis(10, 20, 0, nil)), 0, "no grid and nothing near: stays")

-- Solve: other bars' edges and middles, and the screen's middle.
local dx, dy, lx, ly = S.Solve({ left = -42, right = 48, bottom = 101, top = 141 },
    { { left = 50, right = 150, bottom = 0, top = 98 } }, 16)
equal(dx, 2, "right edge 48 to the other's left 50 (nearer than the middle 3 to 0)")
equal(lx, 50, "the line across")
equal(dy, -3, "bottom 101 down to the other's top 98")
equal(ly, 98, "the line up")

-- A drag, off: nothing moves.
local bar = New()
bar.x, bar.y, bar.w, bar.h = 503, 307, 100, 40 -- 3 right of the middle, 7 above it
S:Track(bar)
S:Begin(bar)
S:Finish(bar)
equal(bar.x, 503, "off: stays across")
equal(bar.y, 307, "off: stays up")
equal(S.moving, nil, "off: no drag followed")

-- On: its left edge and its foot onto the screen's middle lines.
settings.snapGrid = true
S:Begin(bar)
equal(S.moving, bar, "on: the drag is followed")
S:Finish(bar)
equal(S.moving, nil, "let go")
equal(bar.x, 500, "left edge onto the middle line")
equal(bar.y, 300, "foot onto the middle line")

-- A frame at its own scale (2): measured and moved in the screen's units.
local big = New()
big.scale, big.x, big.y, big.w, big.h = 2, 251.5, 160, 50, 20 -- on screen: left 3, foot 20, 100 x 40
S:Track(big)
S:Begin(big)
S:Finish(big)
equal(big.x * 2 - 500, 0, "scaled: left edge onto the middle line")
equal(big.y, 160, "scaled: its foot already level with the other bar's middle")

-- A hidden or gone bar isn't lined up with.
-- (Its foot at 20 sat on the bar's middle; with that bar hidden, the grid's
-- nearest line is 16.)
bar.shown = false
S:Begin(big)
S:Finish(big)
equal(big.y * 2 - 300, 16, "the hidden bar left out: foot onto the grid's 16")
bar.shown = true

-- Frames moving with the one dragged (the stack's bars, as its handle is
-- dragged: Layout.lua) aren't lined up with, for that drag only.
local near = New()
near.x, near.y, near.w, near.h = 300, 163, 100, 20 -- its foot at -137, middle -127, top -117
S:Track(near)
local handle = New()
handle.x, handle.y, handle.w, handle.h = 472, 166, 56, 18 -- its foot at -134, middle -125, top -116
S:Begin(handle, { [near] = true })
equal(S.apart ~= nil, true, "the frames moving with it kept for the drag")
S:Finish(handle)
equal(S.apart, nil, "and let go with it")
equal(handle.y - 300, -137, "near left out: its middle onto the grid's -128")
handle.y = 166
S:Begin(handle)
S:Finish(handle)
equal(handle.y - 300, -135, "with nothing left out its top lines up with near's, 1 off")
near.shown = false

-- The grid with your bars unlocked, and its size changed: no errors.
unlocked = true
S:Refresh()
settings.snapSize = 8
S:Refresh()
settings.snapGrid = false
S:Refresh()

print("Snap to grid checks passed: " .. checks .. " assertions.")
