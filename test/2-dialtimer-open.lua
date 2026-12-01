-- Dev only (never copied to the Kindle): open the dial timer as soon as KOReader starts.
local UIManager = require("ui/uimanager")
UIManager:scheduleIn(1, function()
    UIManager:broadcastEvent(require("ui/event"):new("ShowDialTimer"))
end)
