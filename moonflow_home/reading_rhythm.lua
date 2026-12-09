local BB = require("ffi/blitbuffer")
local UI = require("ui/uimanager")
local Screen = require("device").screen
local Geom = require("ui/geometry")
local Theme = require("ui.themes")
local Time = require("ui/time")
local Guard = require("ui.guard")

local Rhythm = {}
Rhythm.__index = Rhythm

local KEY = "moonflow.reading_rhythm"
local intervals = { 3, 8, 18, 35 }
local REST = #intervals + 1
-- Span as a fraction of page width, and count of the ECG-like segments.
local beats = { {.22, 15}, {.32, 13}, {.43, 11}, {.55, 9}, {.66, 7} }
local ok_svg, SVG = pcall(require, "libs/libkoreader-nnsvg")
local floor = math.floor

local function stage(seconds)
    for i, threshold in ipairs(intervals) do
        if seconds < threshold then return i end
    end
    return REST
end

local function svgColor(value)
    if value <= 255 then value = value * 0x010101 end
    return string.format("#%06x", value)
end

function Rhythm:freeFrames()
    for _, frame in pairs(self.frames) do frame:free() end
    self.frames = {}
end

function Rhythm:cancel()
    if self.pending then
        UI:unschedule(self.tick)
        self.pending = nil
    end
end

function Rhythm:clearStrip()
    if self.paper then self.paper:free() end
    self.paper, self.region = nil, nil
end

function Rhythm:visible()
    return UI:getTopmostVisibleWidget() == (self.ui.dialog or self.ui)
end

function Rhythm:frameGeometry(level)
    local beat = beats[level or self.level]
    local width = math.max(1, floor(self.page_width * beat[1]))
    return width, floor((self.region.w - width) / 2), beat[2]
end

function Rhythm:draw(bb)
    local region = self.region
    local width, shift, count = self:frameGeometry()
    local x, y, h = region.x + shift, region.y, region.h
    local frame = self.frames[self.level]
    if frame then
        bb:alphablitFrom(frame, x, y, 0, 0, width, h)
        return
    end

    local cell = width / count
    if ok_svg and bb.alphablitFrom then
        local segments = {}
        local axis = floor(h / 2)
        for i = 0, count - 1 do
            local a = floor(i * cell)
            local b = math.max(a + 1, floor((i + .62) * cell))
            if i == floor(count / 2) then
                local p = function(at) return floor(a + (b - a) * at) end
                segments[#segments + 1] = string.format("M%d %dL%d %dL%d %dL%d %dL%d %d",
                    a, axis, p(.25), axis, p(.43), h - 1, p(.60), 1, b, axis)
            else
                segments[#segments + 1] = string.format("M%d %dH%d", a, axis, b)
            end
        end
        local markup = string.format(
            '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d"><path d="%s" fill="none" stroke="%s" stroke-width="%d" stroke-linecap="round" stroke-linejoin="round"/></svg>',
            width, h, table.concat(segments, " "), svgColor(self.accent), self.line_height)
        local svg, image
        local rendered = pcall(function()
            svg = SVG.new(markup, true)
            image = BB.new(width, h, BB.TYPE_BBRGB32)
            svg:drawTo(image)
        end)
        if svg then svg:free() end
        if rendered then
            self.frames[self.level] = image
            bb:alphablitFrom(image, x, y, 0, 0, width, h)
            return
        elseif image then
            image:free()
        end
        ok_svg = false
    end

    local color = Theme.color(self.accent)
    local rect = self.accent > 255 and bb.paintRectRGB32 or bb.paintRect
    for i = 0, count - 1 do
        local a = floor(i * cell)
        rect(bb, x + a, y + floor((h - self.line_height) / 2),
            math.max(1, floor((i + .62) * cell) - a), self.line_height, color)
    end
end

local function paint(self, bb, x, y)
    if self.paused or not rawequal(bb, Screen.bb) then return end
    local width = math.floor(math.min(self.view.dimen.w, Screen:getWidth() - x))
    local h = math.max(5, Screen:scaleByDPI(5))
    local stroke = math.max(1, Screen:scaleByDPI(1))
    local strip = floor(width * beats[REST][1])
    -- Keep the strip below Moon's page header even when its view module paints later.
    local header = 0
    local bars = self.view.view_modules.book_bars
    local doc = self.ui.document
    if doc and self.ui.rolling and doc.getHeaderHeight then
        header = math.max(header, doc:getHeaderHeight() or 0)
    end
    if bars and bars.topVisible and bars.topVisible(self.ui) then
        local layout = require("features.bars.layout")
        if layout.replace("top") then
            if layout.transparent and layout.transparent("top") then
                header = Screen:scaleBySize(layout.TRANSPARENT_TOP_HEIGHT)
            end
            header = header + Screen:scaleBySize(layout.topHeight() + (layout.topMargin and layout.topMargin() or 0))
        end
    end
    if strip < 24 or y + header + h + 2 > Screen:getHeight() then
        self:clearStrip()
        return
    end
    local colors = Theme.current().color
    local accent = colors.accent or colors.ink or 0
    if self.page_width ~= width or self.frame_height ~= h or self.line_height ~= stroke or self.accent ~= accent then
        self:freeFrames()
        self.page_width, self.frame_height, self.accent = width, h, accent
    end
    self.line_height = stroke
    if not self.paper or self.paper:getWidth() ~= strip or self.paper:getHeight() ~= h
        or self.paper:getType() ~= bb:getType() then
        self:clearStrip()
        self.paper = BB.new(strip, h, bb:getType())
    end
    self.rotation = Screen:getRotationMode()
    self.canvas = bb
    self.inverse = bb:getInverse()
    self.paper:setInverse(self.inverse)
    local left, top = x + floor((width - strip) / 2), y + header + 2
    if not self.region or self.region.x ~= left or self.region.y ~= top then
        self.region = Geom:new{ x = left, y = top, w = strip, h = h }
    end
    self.paper:blitFrom(bb, 0, 0, self.region.x, self.region.y, strip, h)
    self:draw(bb)
    self.painted_level = self.level
end

function Rhythm:paintTo(bb, x, y)
    if Guard.paint then return Guard.paint("moonflow reading rhythm", paint, self, bb, x, y) end
    return paint(self, bb, x, y)
end

function Rhythm:restore(next_level)
    local bb, region = Screen.bb, self.region
    if not region or not self:visible() or not rawequal(self.canvas, bb)
        or self.rotation ~= Screen:getRotationMode() or self.inverse ~= bb:getInverse() then return end
    local old_w, old_x = self:frameGeometry(self.painted_level)
    bb:blitFrom(self.paper, region.x + old_x, region.y, old_x, 0, old_w, region.h)
    local w, x = old_w, old_x
    if next_level then
        self.level = next_level
        local new_w, new_x = self:frameGeometry()
        if new_w > w then w, x = new_w, new_x end
        self:draw(bb)
        self.painted_level = next_level
    end
    UI:setDirty(nil, "ui", Geom:new{ x = region.x + x, y = region.y, w = w, h = region.h },
        self.accent > 255)
    return true
end

function Rhythm:advance()
    self.pending = nil
    if self.paused or not self.last or not self:visible() then
        self.last = nil
        return
    end
    local elapsed = Time.to_ms(Time.now() - self.last) / 1000
    local next_level = math.max(self.level, stage(elapsed))
    if next_level ~= self.level then
        if not self:restore(next_level) then self.level = next_level end
    end
    if self.level < REST then self:schedule(intervals[self.level] - elapsed) end
end

function Rhythm:schedule(seconds)
    self.pending = true
    UI:scheduleIn(math.max(.1, seconds), self.tick)
end

function Rhythm:turn(page)
    if self.paused or type(page) ~= "number" or page < 1 or page == self.page then return end
    self.page = page
    local now = Time.now()
    self.level = self.last and stage(Time.to_ms(now - self.last) / 1000) or 3
    self.last = now
    self:cancel()
    if self.level < REST and self:visible() then self:schedule(intervals[self.level]) end
end

function Rhythm:resetLayout()
    self:clearStrip()
end

function Rhythm:pause()
    self:cancel()
    self:clearStrip()
    self.last, self.paused, self.level = nil, true, 3
end

function Rhythm:resume()
    self.paused = nil
end

function Rhythm:detach(repaint)
    if repaint then
        self:restore()
    end
    self:pause()
    self:freeFrames()
    self.view.view_modules[KEY] = nil
    self.ui.moonflow_rhythm = nil
end

function Rhythm.attach(ui, repaint)
    local view = ui and ui.view
    if not view or not view.registerViewModule or ui.moonflow_rhythm then return end
    local self = setmetatable({ui = ui, view = view, frames = {}, level = 3,
        page = ui.getCurrentPage and ui:getCurrentPage()}, Rhythm)
    local function tick() self:advance() end
    self.tick = Guard.wrap and Guard.wrap("moonflow reading rhythm", tick) or tick
    ui.moonflow_rhythm = self
    view:registerViewModule(KEY, self)
    if repaint and self:visible() then
        UI:setDirty(ui.dialog or ui, function()
            if self.region then return "ui", self.region, self.accent > 255 end
        end)
    end
end

return Rhythm
