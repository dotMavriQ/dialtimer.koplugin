-- Test harness only (never copied to the Kindle): pretends to be a Kindle and checks
-- that the timer holds the screensaver the way KeepAlive does, restores only what it
-- changed, and restarts the idle countdown when time is up. Prints PASS or FAIL.
local Device = require("device")
local PluginShare = require("pluginshare")
local UIManager = require("ui/uimanager")
local logger = require("logger")

Device.isKindle = function() return true end
local lipc = {}
local real_execute = os.execute
os.execute = function(cmd)
    if cmd:find("lipc%-set%-prop") then lipc[#lipc + 1] = cmd:match("(%d)$"); return 0 end
    return real_execute(cmd)
end
local activity = 0
UIManager.event_hook:registerWidget("InputEvent", { onInputEvent = function() activity = activity + 1 end })

local results, failed = {}, false
local function check(name, ok)
    results[#results + 1] = (ok and "PASS " or "FAIL ") .. name
    if not ok then failed = true end
end
local function timer()
    for i = #UIManager._window_stack, 1, -1 do
        local w = UIManager._window_stack[i].widget
        if w.name == "DialTimerScreen" then return w end
    end
end

UIManager:scheduleIn(2, function()
    G_reader_settings:saveSetting("dialtimer", { work = 25, short_break = 5, long_break = 15, cycle = 4, minutes = 25, updates = "balanced" })
    UIManager:broadcastEvent(require("ui/event"):new("ShowDialTimer"))
    UIManager:scheduleIn(1, function()
        local t = timer()
        check("keepalive off before", not PluginShare.keepalive)
        t:setSingle(1)
        t:onTapDial()
        check("keepalive on while running", PluginShare.keepalive == true)
        check("screensaver blocked while running", lipc[#lipc] == "1")
        t:onTapDial() -- pause
        check("keepalive released on pause", PluginShare.keepalive == false and lipc[#lipc] == "0")
        t:onTapDial() -- carry on
        local before = activity
        UIManager:scheduleIn(62, function()
            check("idle countdown restarted when time is up", activity > before)
            check("keepalive released when time is up", PluginShare.keepalive == false and lipc[#lipc] == "0")
            -- A KeepAlive the user turned on must survive a timer.
            PluginShare.keepalive = true
            local n = #lipc
            t:setSingle(5)
            t:onTapDial()
            t:onTapDial()
            check("user's own KeepAlive left alone", PluginShare.keepalive == true and #lipc == n)
            PluginShare.keepalive = false
            for _, r in ipairs(results) do logger.info("KTEST " .. r) end
            logger.info("KTEST " .. (failed and "FAILED" or "ALL PASSED"), "lipc calls:", table.concat(lipc, ","))
            UIManager:quit()
        end)
    end)
end)
