-- Snap to grid (a player's ask on Discord, 4 Dec 2026: line the bars up
-- without Edit Mode). While ticked on the Layout page, a bar, the cast bar or
-- the Totems bar let go after a drag lands on the nearest line of a grid
-- drawn from the middle of the screen, or level with an edge or the middle
-- of another of your bars (or the screen's middle) when it's that close.
-- While your bars are unlocked a faint grid shows, its middle lines
-- brighter, and while one is dragged a gold line shows where it will land.
-- Frames of this addon's own only, taking no mouse: Edit Mode and
-- Blizzard's frames are never touched.
local _, ns = ...

local S = {}
ns.Snap = S

local NEAR = 8 -- how close another bar's edge pulls one in, in the screen's units
local STEP = .03 -- how often the guide line follows a drag

-- The frames that can be dragged (each bar, the cast bar, the Totems bar),
-- for lining one up with the others.
local tracked = {}
function S:Track(frame)
    if frame then tracked[frame] = true end
end

-- One way across: the move that lands the low edge, the middle or the high
-- edge on a line. A line in lines (other bars' edges and middles, the
-- screen's middle) within NEAR wins, the nearest first; else the grid's
-- nearest line to any of the three. Returns the move and the line landed on
-- (nil with no grid and nothing near).
function S.Axis(low, high, size, lines)
    local edges = { low, (low + high) / 2, high }
    local best, line
    for _, at in ipairs(lines or {}) do
        for _, edge in ipairs(edges) do
            local move = at - edge
            if math.abs(move) <= NEAR and (best == nil or math.abs(move) < math.abs(best)) then
                best, line = move, at
            end
        end
    end
    if best then return best, line end
    if type(size) ~= "number" or size <= 0 then return 0, nil end
    for _, edge in ipairs(edges) do
        local at = math.floor(edge / size + .5) * size
        local move = at - edge
        if best == nil or math.abs(move) < math.abs(best) then best, line = move, at end
    end
    return best, line
end

-- A rectangle (left, right, bottom, top, from the middle of the screen) moved
-- onto the grid of size, or lined up with one of others: the move across
-- and up, and the lines it lands on.
function S.Solve(rect, others, size)
    local xs, ys = { 0 }, { 0 }
    for _, other in ipairs(others or {}) do
        xs[#xs + 1], xs[#xs + 2], xs[#xs + 3] = other.left, (other.left + other.right) / 2, other.right
        ys[#ys + 1], ys[#ys + 2], ys[#ys + 3] = other.bottom, (other.bottom + other.top) / 2, other.top
    end
    local dx, lineX = S.Axis(rect.left, rect.right, size, xs)
    local dy, lineY = S.Axis(rect.bottom, rect.top, size, ys)
    return dx, dy, lineX, lineY
end

-- Where a frame is, in the screen's units from its middle.
local function Rect(frame)
    local left, bottom, width, height = frame:GetRect()
    local cx, cy = UIParent:GetCenter()
    if not (left and bottom and width and height and cx and cy) then return nil end
    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    left, bottom = left * scale - cx, bottom * scale - cy
    return { left = left, right = left + width * scale, bottom = bottom, top = bottom + height * scale }
end

-- (apart: frames moving with it, left out: Begin.)
local function Others(moving, apart)
    local list = {}
    apart = apart or {}
    for frame in pairs(tracked) do
        if frame ~= moving and not apart[frame] and frame:IsShown() and not frame.gone then
            local rect = Rect(frame)
            if rect and rect.right > rect.left then list[#list + 1] = rect end
        end
    end
    return list
end

local function On()
    return ns.Get("snapGrid") == true
end

-- One physical pixel, in the screen's units: the grid's lines stay sharp.
local function Pixel()
    local high = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize())
    local scale = UIParent:GetEffectiveScale()
    if type(high) ~= "number" or high <= 0 or not scale or scale <= 0 then return 1 end
    return 768 / high / scale
end

-- The grid: made the first time it shows, drawn again when its size or the
-- screen's changes.
local grid
local function Line(frame, list, i, vertical, at, colour)
    local line = list[i]
    if not line then
        line = frame:CreateTexture(nil, "ARTWORK")
        list[i] = line
    end
    line:ClearAllPoints()
    line:SetColorTexture(colour[1], colour[2], colour[3], colour[4])
    if vertical then
        line:SetSize(Pixel(), UIParent:GetHeight())
        line:SetPoint("CENTER", frame, "CENTER", at, 0)
    else
        line:SetSize(UIParent:GetWidth(), Pixel())
        line:SetPoint("CENTER", frame, "CENTER", 0, at)
    end
    line:Show()
end

local FAINT, MIDDLE = { 1, 1, 1, .12 }, { 1, 1, 1, .4 }

local function Draw(size)
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    local key = size .. " " .. math.floor(width + .5) .. " " .. math.floor(height + .5) .. " " .. Pixel()
    if grid.key == key then return end
    grid.key = key
    local n = 0
    local function Lines(vertical, reach)
        for i = 0, math.floor(reach / 2 / size) do
            n = n + 1
            Line(grid, grid.lines, n, vertical, i * size, i == 0 and MIDDLE or FAINT)
            if i > 0 then
                n = n + 1
                Line(grid, grid.lines, n, vertical, -i * size, FAINT)
            end
        end
    end
    Lines(true, width)
    Lines(false, height)
    for i = n + 1, #grid.lines do grid.lines[i]:Hide() end
end

local function Make()
    if grid then return end
    grid = CreateFrame("Frame", nil, UIParent)
    grid:SetAllPoints(UIParent)
    grid:SetFrameStrata("BACKGROUND")
    grid:EnableMouse(false)
    grid.lines = {}
    grid:Hide()
    -- The gold lines where a dragged bar will land, over the bars.
    local guide = CreateFrame("Frame", nil, UIParent)
    guide:SetAllPoints(UIParent)
    guide:SetFrameStrata("HIGH")
    guide:EnableMouse(false)
    guide.lines = {}
    guide:Hide()
    grid.guide = guide
end

-- Shows the grid while it's ticked and your bars are unlocked, or one is
-- being dragged.
function S:Refresh()
    local show = On() and (self.moving ~= nil or (ns.Bars ~= nil and ns.Bars:IsUnlocked() == true))
    if not show then
        if grid then grid:Hide() end
        return
    end
    Make()
    Draw(ns.Get("snapSize"))
    grid:Show()
end

local GOLD = { 1, .82, 0, .9 }
local elapsed = 0
local function Follow(_, delay)
    elapsed = elapsed + delay
    if elapsed < STEP then return end
    elapsed = 0
    local frame = S.moving
    local rect = frame and Rect(frame)
    local guide = grid.guide
    if not rect then
        guide:Hide()
        return
    end
    local _, _, lineX, lineY = S.Solve(rect, Others(frame, S.apart), ns.Get("snapSize"))
    local n = 0
    if lineX then
        n = n + 1
        Line(guide, guide.lines, n, true, lineX, GOLD)
    end
    if lineY then
        n = n + 1
        Line(guide, guide.lines, n, false, lineY, GOLD)
    end
    for i = n + 1, #guide.lines do guide.lines[i]:Hide() end
    guide:Show()
end

-- A drag starting (after StartMoving): the grid and the guide line show.
-- apart (a set of frames, or nil): ones that move with it once it's let go,
-- so never lined up with (the bars in a stack whose handle is dragged:
-- Layout.lua).
function S:Begin(frame, apart)
    self.apart = apart
    if not On() then return end
    self.moving = frame
    self:Refresh()
    elapsed = STEP
    grid.guide:SetScript("OnUpdate", Follow)
    grid.guide:Show()
end

-- A drag let go (after StopMovingOrSizing, before its spot is kept): the
-- frame moved onto the line it lands on. Nothing while it's not ticked.
function S:Finish(frame)
    local was, apart = self.moving, self.apart
    self.moving, self.apart = nil, nil
    if grid then
        grid.guide:SetScript("OnUpdate", nil)
        grid.guide:Hide()
    end
    if was then self:Refresh() end
    if not (On() and frame) then return end
    local rect = Rect(frame)
    local x, y = frame:GetCenter()
    if not (rect and x and y) then return end
    local dx, dy = S.Solve(rect, Others(frame, apart), ns.Get("snapSize"))
    if dx == 0 and dy == 0 then return end
    local scale = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x + dx * scale, y + dy * scale)
end
