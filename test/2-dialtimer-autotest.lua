-- Test harness only (never copied to the Kindle): runs a 3-minute timer on "Balanced",
-- logs every screen refresh, takes screenshots, then quits.
local UIManager = require("ui/uimanager")
local Screen = require("device").screen
local logger = require("logger")
local shots = os.getenv("KO_HOME") .. "/shots/"
local function shot(name) Screen:shot(shots .. name .. ".png"); logger.info("TTTEST shot", name) end

local function timer()
    for i = #UIManager._window_stack, 1, -1 do
        local w = UIManager._window_stack[i].widget
        if w.name == "DialTimerScreen" then return w end
    end
end

local t0
local orig = UIManager.setDirty
UIManager.setDirty = function(self, widget, refreshtype, region, ...)
    local t = timer()
    if t0 and widget == t and type(refreshtype) == "string" then
        logger.info(string.format("TTTEST refresh +%3ds left=%3d %-4s %s", os.time() - t0, t:secondsLeft(),
            refreshtype, region and string.format("%dx%d", region.w, region.h) or "whole window"))
    end
    return orig(self, widget, refreshtype, region, ...)
end

UIManager:scheduleIn(3, function()
    G_reader_settings:saveSetting("dialtimer", { work = 25, short_break = 5, long_break = 15, cycle = 4, minutes = 25, updates = "balanced" })
    UIManager:broadcastEvent(require("ui/event"):new("ShowDialTimer"))
    UIManager:scheduleIn(2, function()
        local t = timer()
        t:setSingle(3)
        shot("1-idle-3min")
        t0 = os.time()
        t:onTapDial()
        UIManager:scheduleIn(31, function() shot("2-running-2m30") end)
        UIManager:scheduleIn(184, function()
            shot("3-done")
            logger.info("TTTEST end", timer().left, timer().ends_at)
            UIManager:quit()
        end)
    end)
end)
