--[[
Dial timer for KOReader: a countdown shown as a wedge that shrinks back to 12 o'clock, with Pomodoro.

Open it from Tools > Dial timer, or bind "Dial timer" to a gesture.

    Tap the dial          start / pause
    5 ... 60              a single countdown of that many minutes
    Pomodoro              25 min focus, 5 min break, 15 min break after every 4th focus

How often the dial moves is a setting ("Updates"), to trade feedback against battery:

    Smooth     every 5 seconds
    Balanced   every 15 seconds, the default
    Frugal     once a minute

Only the dial is redrawn on those ticks, in black and white with e-ink's fast A2
waveform. The minutes text changes once a minute, the last two minutes tick every 5
seconds (except on Frugal), and a full refresh every 5 minutes clears the ghosting the
fast waveform leaves. While a timer runs the device is kept from going to sleep.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Dispatcher = require("dispatcher")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local PluginShare = require("pluginshare")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Disc = require("dialtimer_disc")
local T = require("ffi/util").template
local _ = require("gettext")
local Screen = Device.screen

local PRESETS = { 5, 10, 15, 25, 45, 60 }
local DEFAULTS = { work = 25, short_break = 5, long_break = 15, cycle = 4, minutes = 25, updates = "balanced" }
local UPDATES = {
    { key = "smooth",   label = _("Smooth"),   every = 5 },
    { key = "balanced", label = _("Balanced"), every = 15 },
    { key = "frugal",   label = _("Frugal"),   every = 60 },
}
local FINAL_STRETCH = 120     -- seconds: the last two minutes tick faster...
local FINAL_EVERY = 5         -- ...every 5 seconds
local FULL_REFRESH_EVERY = 300 -- seconds between full, ghost-clearing refreshes

local function updateMode(key)
    for _i, mode in ipairs(UPDATES) do
        if mode.key == key then return mode end
    end
    return UPDATES[2]
end

-- Keep the device awake while a timer runs, and let it sleep again afterwards.
--
-- On a Kindle this blocks powerd's screensaver, the same way KOReader's own KeepAlive
-- plugin does, and it also sets PluginShare.keepalive like KeepAlive does. AutoSuspend
-- checks that flag: with the screensaver blocked it must not reset powerd's t1 timeout,
-- which crashes the Kindle. Only what this plugin switched on is switched off again, so
-- a KeepAlive the user turned on stays on.
local awake = false
local own_keepalive = false
local function stayAwake(on)
    if on == awake then return end
    awake = on
    if on then UIManager:preventStandby() else UIManager:allowStandby() end
    PluginShare.pause_auto_suspend = on or nil
    if Device:isKindle() then
        if on and not PluginShare.keepalive then
            PluginShare.keepalive = true
            own_keepalive = true
            os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver 1")
        elseif not on and own_keepalive then
            os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver 0")
            PluginShare.keepalive = false
            own_keepalive = false
        end
    end
end

-- Count the end of a timer as activity, so the idle countdown to sleep starts now.
-- Otherwise a timer as long as the auto-suspend delay ends in the same second the
-- device goes to sleep, and the "done" message is never seen.
local function countAsActivity()
    UIManager.event_hook:execute("InputEvent")
end

---------------------------------------------------------------------------------------
-- The full-screen timer

local TimerScreen = InputContainer:extend{
    name = "DialTimerScreen",
    covers_fullscreen = true,
    settings = nil,
}

function TimerScreen:init()
    self.width, self.height = Screen:getWidth(), Screen:getHeight()
    self.disc_size = math.floor(math.min(self.width * 0.78, self.height * 0.5))
    self.mode = "single"      -- or "pomodoro"
    self.phase = "work"       -- pomodoro: "work", "short", "long"
    self.round = 1            -- pomodoro: which focus block, 1..cycle
    self.total = self.settings.minutes * 60
    self.left = self.total    -- seconds left while paused
    self.ends_at = nil        -- os.time() at which a running timer ends
    self.last_full = os.time()
    if Device:isTouchDevice() then
        self.ges_events.TapDial = { GestureRange:new{ ges = "tap", range = function() return self.disc.dimen end } }
    end
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end
    self:build()
end

function TimerScreen:secondsLeft()
    if self.ends_at then return math.max(0, self.ends_at - os.time()) end
    return self.left
end

function TimerScreen:title()
    if self.mode == "single" then
        return T(_("%1 minute timer"), math.floor(self.total / 60))
    elseif self.phase == "work" then
        return T(_("Focus %1 of %2"), self.round, self.settings.cycle)
    elseif self.phase == "long" then
        return _("Long break")
    end
    return _("Break")
end

function TimerScreen:status(left)
    if self.ends_at then
        return T(_("Running, ends at %1 · tap the dial to pause"), os.date("%H:%M", self.ends_at))
    elseif left == self.total then
        return _("Tap the dial to start")
    elseif left == 0 then
        return _("Done · tap the dial to go again")
    end
    return _("Paused · tap the dial to carry on")
end

local function minutesText(left)
    if left == 0 then return _("Time's up") end
    if left < 60 then return _("Under a minute") end
    local m = math.ceil(left / 60)
    return m == 1 and _("1 minute") or T(_("%1 minutes"), m)
end

-- Share of the dial still to go. The dial holds 60 minutes, like a desk timer;
-- longer timers use the whole dial.
function TimerScreen:fraction(left)
    return left / 60 / math.max(60, self.total / 60)
end

function TimerScreen:build()
    local left = self:secondsLeft()
    self.shown_text = minutesText(left)
    self.disc = Disc:new{ size = self.disc_size, fraction = self:fraction(left), dial_minutes = 60 }
    local mode = updateMode(self.settings.updates)

    local width = math.floor(self.width * 0.9)
    local preset_row = {}
    for _i, m in ipairs(PRESETS) do
        preset_row[#preset_row + 1] = { text = tostring(m), callback = function() self:setSingle(m) end }
    end
    local buttons = ButtonTable:new{
        width = width,
        show_parent = self,
        buttons = {
            preset_row,
            {
                { text = _("Pomodoro"), callback = function() self:setPomodoro() end },
                { text = T(_("Updates: %1"), mode.label), callback = function() self:nextUpdateMode() end },
                { text = _("Reset"), callback = function() self:reset() end },
                { text = _("Close"), callback = function() self:onClose() end },
            },
        },
    }

    local gap = VerticalSpan:new{ width = Screen:scaleBySize(24) }
    self[1] = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        bordersize = 0, padding = 0, margin = 0,
        width = self.width, height = self.height,
        CenterContainer:new{
            dimen = Geom:new{ w = self.width, h = self.height },
            VerticalGroup:new{
                align = "center",
                TextWidget:new{ text = self:title(), face = Font:getFace("tfont", 30) },
                gap,
                self.disc,
                gap,
                TextWidget:new{ text = self.shown_text, face = Font:getFace("tfont", 44) },
                VerticalSpan:new{ width = Screen:scaleBySize(8) },
                TextWidget:new{ text = self:status(left), face = Font:getFace("cfont", 20), fgcolor = Blitbuffer.COLOR_DARK_GRAY },
                gap,
                buttons,
            },
        },
    }
end

-- Rebuild the whole screen (text changed, mode changed, ...).
function TimerScreen:redraw(full)
    self:build()
    if full then self.last_full = os.time() end
    UIManager:setDirty(self, full and "full" or "ui")
end

-- Seconds between dial updates right now.
function TimerScreen:interval(left)
    local mode = updateMode(self.settings.updates)
    if mode.every < 60 and left <= FINAL_STRETCH then return FINAL_EVERY end
    return mode.every
end

-- Wake up on the next step of the dial. Steps are counted back from the end time, and
-- every interval divides 60, so the minute changes always land on a step.
function TimerScreen:schedule()
    UIManager:unschedule(self.tick)
    if not self.ends_at then return end
    local left = self:secondsLeft()
    local every = self:interval(left)
    local wait = left % every
    if wait == 0 then wait = math.min(every, left) end
    self.tick = self.tick or function() self:onTick() end
    UIManager:scheduleIn(math.max(1, wait), self.tick)
end

function TimerScreen:onTick()
    local left = self:secondsLeft()
    if left <= 0 then return self:finish() end
    if os.time() - self.last_full >= FULL_REFRESH_EVERY then
        self:redraw(true)
    elseif minutesText(left) ~= self.shown_text then
        self:redraw()
    else
        -- Only the dial moved: repaint it alone, black and white, with the fast waveform.
        self.disc.fraction = self:fraction(left)
        UIManager:setDirty(self, "a2", self.disc.dimen)
    end
    self:schedule()
end

function TimerScreen:nextUpdateMode()
    local current = updateMode(self.settings.updates)
    for i, mode in ipairs(UPDATES) do
        if mode == current then
            self.settings.updates = UPDATES[i % #UPDATES + 1].key
            break
        end
    end
    self:redraw()
    self:schedule()
end

function TimerScreen:start()
    self.ends_at = os.time() + self:secondsLeft()
    stayAwake(true)
    self:redraw()
    self:schedule()
end

function TimerScreen:pause()
    self.left = self:secondsLeft()
    self.ends_at = nil
    UIManager:unschedule(self.tick)
    stayAwake(false)
    self:redraw()
end

function TimerScreen:onTapDial()
    if self.ends_at then
        self:pause()
    elseif self:secondsLeft() == 0 then
        self:reset()
        self:start()
    else
        self:start()
    end
    return true
end

function TimerScreen:load(minutes)
    UIManager:unschedule(self.tick)
    stayAwake(false)
    self.ends_at = nil
    self.total = minutes * 60
    self.left = self.total
end

function TimerScreen:setSingle(minutes)
    self.mode = "single"
    self.settings.minutes = minutes
    self:load(minutes)
    self:redraw(true)
end

function TimerScreen:setPomodoro()
    self.mode, self.phase, self.round = "pomodoro", "work", 1
    self:load(self.settings.work)
    self:redraw(true)
end

function TimerScreen:reset()
    self:load(math.floor(self.total / 60))
    self:redraw(true)
end

function TimerScreen:finish()
    local finished = self:title()
    self.ends_at, self.left = nil, 0
    countAsActivity()
    stayAwake(false)
    local next_text
    if self.mode == "pomodoro" then
        if self.phase == "work" then
            self.phase = self.round >= self.settings.cycle and "long" or "short"
            self:load(self.phase == "long" and self.settings.long_break or self.settings.short_break)
        else
            self.round = self.phase == "long" and 1 or self.round + 1
            self.phase = "work"
            self:load(self.settings.work)
        end
        next_text = T(_("Next: %1. Tap the dial to start it."), self:title())
    end
    self:redraw(true)
    UIManager:show(InfoMessage:new{
        text = T(_("%1 is done."), finished) .. (next_text and ("\n" .. next_text) or ""),
    })
end

function TimerScreen:onShow()
    UIManager:setDirty(self, "full")
    return true
end

function TimerScreen:onClose()
    UIManager:close(self)
    return true
end

function TimerScreen:onCloseWidget()
    UIManager:unschedule(self.tick)
    stayAwake(false)
    G_reader_settings:saveSetting("dialtimer", self.settings)
    UIManager:setDirty(nil, "full")
end

---------------------------------------------------------------------------------------
-- The plugin: a menu entry and a gesture action

local DialTimer = WidgetContainer:extend{
    name = "dialtimer",
    is_doc_only = false,
}

function DialTimer:init()
    Dispatcher:registerAction("dialtimer_show",
        { category = "none", event = "ShowDialTimer", title = _("Dial timer"), general = true })
    self.ui.menu:registerToMainMenu(self)
end

function DialTimer:addToMainMenu(menu_items)
    menu_items.dialtimer = {
        text = _("Dial timer"),
        sorting_hint = "tools",
        callback = function() self:onShowDialTimer() end,
    }
end

function DialTimer:onShowDialTimer()
    local settings = G_reader_settings:readSetting("dialtimer") or {}
    for k, v in pairs(DEFAULTS) do
        if settings[k] == nil then settings[k] = v end
    end
    UIManager:show(TimerScreen:new{ settings = settings })
    return true
end

return DialTimer
