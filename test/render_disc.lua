-- Render the dial at Kindle Paperwhite 5 resolution for a few fractions, to PNG.
-- Run from the KOReader directory: ./luajit <this file> <plugin dir> <out dir>
require("setupkoenv")
local plugin_dir, out_dir = arg[1], arg[2]
package.path = plugin_dir .. "/?.lua;" .. package.path
local Blitbuffer = require("ffi/blitbuffer")
local Disc = require("dialtimer_disc")
local W, H = 1236, 1648
for _, minutes in ipairs({ 60, 45, 25, 12, 3, 0 }) do
    local bb = Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_WHITE)
    local size = math.floor(math.min(W * 0.78, H * 0.5))
    local d = Disc:new{ size = size, fraction = minutes / 60 }
    local t0 = os.clock()
    d:paintTo(bb, math.floor((W - size) / 2), 300)
    local ms = (os.clock() - t0) * 1000
    local file = string.format("%s/disc-%02d.png", out_dir, minutes)
    bb:writePNG(file)
    print(string.format("%2d min  %6.1f ms  %s", minutes, ms, file))
end
