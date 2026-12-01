--[[
The dial: a filled wedge for the time that is left, reaching anti-clockwise
from 12 o'clock and shrinking back towards it as time runs out, inside a ring with a tick for every five minutes.

Drawn straight onto the blitbuffer. The wedge is a polygon (the centre plus points
along the arc) filled one row at a time, which LuaJIT does in a few milliseconds even
at the Paperwhite's 1236 x 1648.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local Widget = require("ui/widget/widget")

local floor, sin, cos, pi = math.floor, math.sin, math.cos, math.pi

local Disc = Widget:extend{
    size = 400,          -- diameter in pixels
    fraction = 1,        -- share of the dial still to go, 0..1
    dial_minutes = 60,   -- a full turn of the dial, like the real thing
    -- Solid black: e-ink can redraw pure black and white with its fast, low-power
    -- A2 waveform, while grey needs the slow, flashing one.
    wedge_color = Blitbuffer.COLOR_BLACK,
}

function Disc:init()
    self.dimen = Geom:new{ w = self.size, h = self.size }
end

-- Fill the polygon `pts` (a flat list x1, y1, x2, y2, ...) row by row, even-odd rule.
local function fillPolygon(bb, pts, color)
    local n = #pts / 2
    local min_y, max_y = math.huge, -math.huge
    for i = 2, #pts, 2 do
        if pts[i] < min_y then min_y = pts[i] end
        if pts[i] > max_y then max_y = pts[i] end
    end
    local xs = {}
    for y = floor(min_y), floor(max_y) do
        local sy = y + 0.5 -- sample the middle of the row
        local count = 0
        for i = 1, n do
            local j = i % n + 1
            local x1, y1 = pts[2 * i - 1], pts[2 * i]
            local x2, y2 = pts[2 * j - 1], pts[2 * j]
            if (y1 <= sy and y2 > sy) or (y2 <= sy and y1 > sy) then
                count = count + 1
                xs[count] = x1 + (sy - y1) * (x2 - x1) / (y2 - y1)
            end
        end
        for k = count + 1, #xs do xs[k] = nil end
        table.sort(xs)
        for k = 1, count - 1, 2 do
            local a, b = floor(xs[k] + 0.5), floor(xs[k + 1] + 0.5)
            if b > a then bb:paintRect(a, y, b - a, 1, color) end
        end
    end
end

-- A point on the circle, `turn` being 0..1 anti-clockwise from 12 o'clock: on a Time
-- Timer the minutes count up to the left, so 15 minutes is the top-left quarter.
local function onCircle(cx, cy, r, turn)
    local a = turn * 2 * pi
    return cx - r * sin(a), cy - r * cos(a)
end

function Disc:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local r = floor(self.size / 2)
    local cx, cy = x + r, y + r
    local wedge_r = floor(r * 0.86)
    local ring = math.max(2, floor(r * 0.025))

    -- The wedge: from 12 o'clock anti-clockwise to the minutes still left, like the red
    -- disc on a desk timer.
    local f = math.max(0, math.min(1, self.fraction))
    if f >= 0.9999 then
        bb:paintCircle(cx, cy, wedge_r, self.wedge_color)
    elseif f > 0 then
        local pts = { cx, cy }
        local steps = math.max(2, floor(f * 360))
        for s = 0, steps do
            local px, py = onCircle(cx, cy, wedge_r, f * s / steps)
            pts[#pts + 1] = px
            pts[#pts + 1] = py
        end
        fillPolygon(bb, pts, self.wedge_color)
    end

    -- Ring and ticks: a long tick every 15 minutes, a short one every 5.
    bb:paintCircle(cx, cy, r, Blitbuffer.COLOR_BLACK, ring)
    for m = 0, self.dial_minutes - 1, 5 do
        local long = m % 15 == 0
        local inner = long and r * 0.88 or r * 0.92
        local dot = long and math.max(3, floor(r * 0.03)) or math.max(2, floor(r * 0.018))
        local px, py = onCircle(cx, cy, (inner + r - ring) / 2, m / self.dial_minutes)
        bb:paintCircle(floor(px + 0.5), floor(py + 0.5), dot, Blitbuffer.COLOR_BLACK)
    end

    -- The knob in the middle, with a white rim so it shows on top of the black wedge.
    local knob = math.max(6, floor(r * 0.07))
    bb:paintCircle(cx, cy, knob + math.max(2, floor(r * 0.02)), Blitbuffer.COLOR_WHITE)
    bb:paintCircle(cx, cy, knob, Blitbuffer.COLOR_BLACK)
end

return Disc
