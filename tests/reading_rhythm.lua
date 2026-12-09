check("reading rhythm uses the reader paint path and one bounded regional timer", function()
    local UI = require("ui/uimanager")
    local Time = require("ui/time")
    local screen = Device.screen
    local svg_name = "libs/libkoreader-nnsvg"
    local old_svg = package.loaded[svg_name]
    local old_now, old_bb, new, theme = Kit.now, screen.bb, BB.new, Theme.current
    local now, to_ms = Time.now, Time.to_ms
    local rotation = screen.getRotationMode
    local topmost, schedule, unschedule, dirty = UI.getTopmostVisibleWidget, UI.scheduleIn, UI.unschedule, UI.setDirty
    local svg_count, restored, paints = 0, 0, 0
    local accent = 0x316487
    Time.now = function() return Kit.now end
    Time.to_ms = function(ms) return ms end
    screen.getRotationMode = function() return 0 end
    package.loaded[svg_name] = {
        new = function(markup, from_string)
            assert(from_string and markup:find('stroke="' .. string.format("#%06x", accent) .. '"', 1, true))
            svg_count = svg_count + 1
            return { drawTo = function() end, free = function() end }
        end,
    }
    BB.new = function(w, h, t)
        return { getWidth = function() return w end, getHeight = function() return h end,
            getType = function() return t end, setInverse = function() end, blitFrom = function() end,
            free = function() end }
    end
    screen.bb = { getType = function() return 5 end, getInverse = function() return 0 end,
        blitFrom = function() restored = restored + 1 end,
        alphablitFrom = function() paints = paints + 1 end }
    Theme.current = function() return {color = {accent = accent}} end
    local reader = {view = {view_modules = {}, dimen = {w = screen:getWidth()}},
        getCurrentPage = function() return 7 end}
    function reader.view:registerViewModule(key, widget) self.view_modules[key] = widget end
    local top, pending, delay = reader
    local updates = {}
    local header = 0
    UI.getTopmostVisibleWidget = function() return top end
    UI.scheduleIn = function(_, seconds, fn)
        assert(not pending, "duplicate timer")
        pending, delay = fn, seconds
    end
    UI.unschedule = function(_, fn) if pending == fn then pending = nil end end
    UI.setDirty = function(_, widget, mode, region, rgb)
        assert(not widget and mode == "ui" and region.y == header + 2 and region.h == 5 and rgb)
        updates[#updates + 1] = region.w
    end
    local function tick(at)
        Kit.now = at
        local fn = assert(pending)
        pending = nil
        fn()
    end
    Kit.now = 0
    assert(Engine.config().reading_rhythm == false)
    require("moonflow_home.reading_rhythm").attach(reader)
    local rhythm = reader.moonflow_rhythm
    rhythm:paintTo(screen.bb, 0, 0)
    assert(svg_count == 1 and paints == 1 and not pending)
    reader.rolling, reader.document = {}, {getHeaderHeight = function() return 21 end}
    header = 21
    rhythm:paintTo(screen.bb, 0, 0)
    assert(rhythm.region.y == 23 and svg_count == 1)
    rhythm:turn(7)
    assert(not pending)
    rhythm:turn(8)
    Kit.now = 1000
    rhythm:turn(9)
    rhythm:paintTo(screen.bb, 0, 0)
    assert(rhythm.level == 1 and delay == 3 and #updates == 0)
    tick(4000)
    tick(9000)
    tick(19000)
    tick(36000)
    assert(#updates == 4 and updates[1] < updates[2] and updates[2] < updates[3] and updates[3] < updates[4])
    assert(not pending and restored == 4 and svg_count == 5)

    -- A menu covering the reader stops the timer and cannot be overwritten.
    Kit.now = 37000
    rhythm:turn(10)
    assert(not pending and rhythm.level == 5)
    Kit.now = 38000
    rhythm:turn(11)
    top = {}
    tick(41000)
    assert(not pending and #updates == 4 and not rhythm.last)
    top = reader
    accent = 0xc06131
    rhythm:paintTo(screen.bb, 0, 0)
    assert(svg_count == 6)
    rhythm:turn(12)
    assert(pending)
    rhythm:pause()
    assert(not pending and not rhythm.paper)
    rhythm:resume()
    rhythm:paintTo(screen.bb, 0, 0)
    rhythm:detach(true)
    assert(#updates == 5 and not next(reader.view.view_modules) and not reader.moonflow_rhythm)
    Kit.now, screen.bb, BB.new, Theme.current = old_now, old_bb, new, theme
    Time.now, Time.to_ms = now, to_ms
    screen.getRotationMode = rotation
    UI.getTopmostVisibleWidget, UI.scheduleIn, UI.unschedule, UI.setDirty = topmost, schedule, unschedule, dirty
    package.loaded[svg_name] = old_svg
end)
