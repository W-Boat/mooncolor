-- Moon adapter; original SimpleUI geometry and interaction retained. See THIRD_PARTY.md.
-- sui_talk_window.lua — Simple UI
-- The conversation window of the Critter module: a bubble with the critter's
-- opening line, which takes the place of the module's bubble, and under it
-- (above it when there is no room below) a separate panel with the answers to
-- pick from. A "?" stands next to the critter's head while the window is open.
--
-- The window is a popup over the screen, anchored to the rectangle of the
-- module's bubble, and draws in the bubble's style: stepped blocks of one `unit`
-- (sui_pixel_shapes.lua) or anti-aliased rounded boxes (smooth). A tap on an answer
-- picks it; a tap outside, the Back key, a suspend and a change of the screen
-- size close it. Without a touch screen the Up and Down keys move an inverted
-- bar with an arrow over the answers and Press picks the one it is on; with a
-- touch screen no answer is marked.
--
--   TalkWindow.open{
--       opener       = "Line of the critter", -- nil leaves the module's bubble as it is
--       opener_lines = 3,                     -- most lines the opener takes, optional
--       options      = { { text = "...", on_pick = function() end }, ... },
--       other        = { text = "...", on_pick = function() end },  -- last row, optional
--       anchor       = Geom,                  -- rectangle of the module's bubble
--       side         = "left" | "right",      -- where the critter stands
--       critter_rect = Geom,                  -- rectangle of the critter
--       style        = "pixel" | "smooth",    -- style of the bubble
--       unit         = 4,                     -- pixel size, in px
--       scale        = 1,                     -- size factor of the module
--       faces        = { message, message_bold,
--                        answer },             -- answer: face of the answers, else message
--   }
-- Returns the window; window:close() closes it.

local Paint=require("moonflow_home.paint")
local Device         = require("device")
local Geom           = require("ui/geometry")
local UIManager      = require("ui/uimanager")
local Container      = require("ui/widget/container/widgetcontainer")
local Modal          = require("ui.themes.widgets.modal")
local Theme          = require("ui.themes")

local AAPaint  = require("moonflow_home.aa")
local Bubble   = require("moonflow_home.vendor.bubble")
local Shapes   = require("moonflow_home.vendor.shapes")
local SUIStyle = require("moonflow_home.style_adapter")

local Screen = Device.screen

-- Most lines the opening line and an answer take; longer text is cut with an ellipsis.
local OPENER_LINES = 3
local ANSWER_LINES = 3

local TalkWindow = {}

local function ceilTo(value, unit)
    return math.ceil(value / unit) * unit
end

local paintRects = Bubble.paintRects

-- Paints the frame of the w x h box at x, y: in the pixel style the stepped
-- `shape` (nil for a box too small for its unit: a plain framed rectangle), in
-- the smooth style a rounded box.
local function paintFrame(bb, l, shape, x, y, w, h)
    local COLOR = SUIStyle.COLOR
    if not l.pixel then
        if not AAPaint.fillRoundedRect(bb, x, y, w, h, l.radius, COLOR.surface, 255) then
            Paint.rect(bb,x, y, w, h, COLOR.surface)
        end
        if not AAPaint.strokeRoundedRect(bb, x, y, w, h, l.radius, l.border, COLOR.text_primary) then
            Paint.border(bb,x, y, w, h, l.border, COLOR.text_primary)
        end
    elseif shape then
        local sx, sy = x + math.floor((w - shape.w) / 2), y + math.floor((h - shape.h) / 2)
        paintRects(bb, shape.fill, sx, sy, COLOR.surface)
        paintRects(bb, shape.border, sx, sy, COLOR.text_primary)
    else
        Paint.rect(bb,x, y, w, h, COLOR.surface)
        Paint.border(bb,x, y, w, h, l.border, COLOR.text_primary)
    end
end

-- Text box for the conversation, drawn without a background so it reads over a
-- light or a dark row; text that needs more than `lines` lines is cut with an
-- ellipsis.
local function textBox(text, face, bold, width, color, lines)
    return Bubble.textBox(text, face, bold, width, lines, color, true)
end

-- Function that paints the tail of the bubble, nil when it has none. The tail
-- stands where the module's own bubble has it, so it covers that one. `left` and
-- `right` are the x of the edges of the bubble frame.
local function tailPainter(l, o, reach, left, right)
    local COLOR = SUIStyle.COLOR
    if not o.side or reach == 0 then return nil end
    local anchor = o.anchor
    if not l.pixel then
        local tail = Bubble.smoothTail(anchor.h, reach, l.border, l.radius, o.side)
        if not tail then return nil end
        local x = o.side == "left" and left - reach or right - l.border
        return function(bb) tail:paintTo(bb, x, anchor.y) end
    end
    local unit = l.unit
    local steps, top = Shapes.tailRows(anchor.h, reach, unit)
    if not steps or not l.bubble_shape then return nil end
    local shape = Shapes.tail(steps, unit, o.side)
    local x = o.side == "left" and left - (steps - 1) * unit or right - unit
    return function(bb)
        paintRects(bb, shape.border, x, anchor.y + top, COLOR.text_primary)
        paintRects(bb, shape.fill, x, anchor.y + top, COLOR.surface)
    end
end

-- Everything the window paints, laid out for `opts` in screen coordinates.
local function layout(opts)
    local COLOR = SUIStyle.COLOR
    local unit, scale, faces = math.max(1, opts.unit or 1), opts.scale or 1, opts.faces
    local pixel = opts.style == "pixel"
    local border, pad, reach = Bubble.metrics(scale, opts.side ~= nil, opts.style, unit)
    local theme = Theme.current()
    -- scale already includes the Moon UI scale.
    local row_pad  = math.floor((opts.compact and 2 or opts.bounds and theme.space.xs or theme.space.sm) * scale)
    local row_min  = math.floor((opts.compact and theme.control.height*.6 or opts.bounds and theme.control.height or theme.control.height + theme.space.md) * scale)
    local margin   = Theme.px(theme.space.sm)
    local sep_h    = math.max(1, math.floor((pixel and unit or border) / 2))
    local box_x    = opts.anchor.x + (opts.side == "left" and reach or 0)
    local box_w    = opts.anchor.w - reach
    local inset    = border + pad                       -- from a box edge to its text
    local text_w   = box_w - 2 * inset
    if text_w<1 then return nil end
    local function fit(height) return pixel and ceilTo(height, unit) or height end

    local l = {
        pixel = pixel, unit = unit, border = border, pad = pad, inset = inset, faces = faces,
        radius = Bubble.radius(scale), sep_h = sep_h, box_x = box_x, box_w = box_w,
    }

    -- Bubble: the opening line, as the module's bubble shows its text. Without
    -- one the module's bubble stays and the window does not draw its own.
    l.opener    = opts.opener and textBox(opts.opener, faces.message, faces.message_bold, text_w,
                                          COLOR.text_primary, opts.compact and 1 or opts.opener_lines or OPENER_LINES)
    l.content_h = l.opener and l.opener:getSize().h or 0
    l.bubble_y  = opts.anchor.y
    l.bubble_h  = l.opener and fit(math.max(opts.compact and 0 or opts.anchor.h, l.content_h + 2 * inset)) or opts.anchor.h
    l.bubble_shape = pixel and l.opener and Shapes.box(box_w, l.bubble_h, unit) or nil

    -- Panel: a row per answer, the last one the way to another phrase.
    local items = {}
    for _i, option in ipairs(opts.options) do items[#items + 1] = option end
    items[#items + 1] = opts.extra
    items[#items + 1] = opts.other
    local answer_face = faces.answer or faces.message
    l.answer_face = answer_face
    l.arrow = Shapes.glyph("arrow", math.max(1, math.floor(SUIStyle.faceHeight(answer_face) / 5)))
    local columns=opts.compact and #items>2 and box_w>=Theme.px(220) and 2 or 1
    local cell_w=math.floor((box_w-2*border)/columns)
    l.answer_inset=inset-border
    l.row_w=cell_w-2*l.answer_inset-l.arrow.w-pad
    if l.row_w<1 then
        if l.opener then l.opener:free()end
        return nil
    end
    l.rows = {}
    local heights,offsets={},{}
    for i, item in ipairs(items) do
        local text = textBox(item.text, answer_face, false, l.row_w, COLOR.text_primary, opts.compact and 1 or ANSWER_LINES)
        local h = math.max(row_min, text:getSize().h + 2 * row_pad)
        local band=math.ceil(i/columns)
        heights[band]=math.max(heights[band]or 0,h)
        l.rows[i] = { item = item, text = text, band=band,column=(i-1)%columns }
    end
    local rows_h=0
    for band,h in ipairs(heights)do
        offsets[band]=rows_h
        rows_h=rows_h+h+(band<#heights and sep_h or 0)
    end
    l.panel_h = fit(rows_h + 2 * border)
    l.panel_shape = pixel and Shapes.box(box_w, l.panel_h, unit) or nil

    -- The panel stands apart from the bubble.
    local gap = opts.compact and unit or math.max(2 * unit, pad)
    if opts.bounds then
        local bounds=opts.bounds
        if opts.compact and l.opener then
            l.bubble_y=math.max(bounds.y,math.min(l.bubble_y,bounds.y+bounds.h-l.bubble_h-gap-l.panel_h))
        end
        local below=l.bubble_y+l.bubble_h+gap
        local above=l.bubble_y-gap-l.panel_h
        if l.bubble_y<bounds.y or below-gap>bounds.y+bounds.h
            or opts.anchor.x<bounds.x or opts.anchor.x+opts.anchor.w>bounds.x+bounds.w then
            TalkWindow.freeLayout(l)
            return nil
        elseif below+l.panel_h<=bounds.y+bounds.h then l.panel_y=below
        elseif above>=bounds.y then l.panel_y=above
        else
            TalkWindow.freeLayout(l)
            return nil
        end
    else
        l.panel_y=Shapes.stack(l.bubble_y,l.bubble_h,l.panel_h,Screen:getHeight(),margin,gap)
    end
    local rows_y = l.panel_y + border + math.floor((l.panel_h - 2 * border - rows_h) / 2)
    for _i, row in ipairs(l.rows) do
        row.rect = Geom:new{x=box_x+border+row.column*cell_w,y=rows_y+offsets[row.band],w=cell_w,h=heights[row.band]}
        row.separator=row.band<#heights
    end

    l.bubble_rect = Geom:new{ x = opts.anchor.x, y = l.bubble_y, w = opts.anchor.w, h = l.bubble_h }
    l.panel_rect  = Geom:new{ x = box_x, y = l.panel_y, w = box_w, h = l.panel_h }

    -- Bubble tail, pointing at the critter. In the pixel style the shape is
    -- centred in the box, so the tail follows its edge.
    local shape_w = l.bubble_shape and l.bubble_shape.w or box_w
    local left = box_x + math.floor((box_w - shape_w) / 2)
    l.paint_tail = l.opener and not opts.compact and tailPainter(l, opts, reach, left, left + shape_w) or nil

    -- "?" at the top right of the critter.
    -- The companion artwork can already contain punctuation. Do not add a
    -- second mark over an installed companion's sprite.
    if not opts.owner and opts.critter_rect and opts.critter_rect.y >= 0 then
        local glyph = Shapes.glyph("question", math.max(1, unit))
        l.mark = { glyph = glyph, x = opts.critter_rect.x + opts.critter_rect.w - glyph.w, y = opts.critter_rect.y }
    end
    local left,top,right,bottom=l.panel_rect.x,l.panel_rect.y,box_x+box_w,l.panel_y+l.panel_h
    if l.opener then
        left,top=math.min(left,l.bubble_rect.x),math.min(top,l.bubble_y)
        right,bottom=math.max(right,l.bubble_rect.x+l.bubble_rect.w),math.max(bottom,l.bubble_y+l.bubble_h)
    end
    if l.mark then
        left,top=math.min(left,l.mark.x),math.min(top,l.mark.y)
        right,bottom=math.max(right,l.mark.x+l.mark.glyph.w),math.max(bottom,l.mark.y+l.mark.glyph.h)
    end
    l.region=Geom:new{x=left,y=top,w=right-left,h=bottom-top}
    return l
end

TalkWindow.layout=layout
function TalkWindow.freeLayout(lay)
    if lay.opener then lay.opener:free() end
    for _, row in ipairs(lay.rows) do
        row.text:free()
        if row.inverted then row.inverted:free() end
    end
end
function TalkWindow.close(owner)
    local window = TalkWindow.current
    if window and (not owner or window.owner == owner) then window:close() end
end

local Panel = Container:extend{}
function Panel:paintTo(bb)
    local COLOR, l = SUIStyle.COLOR, self.owner.lay

    -- Bubble: frame, tail and opening line.
    local text_x = l.box_x + l.inset
    if l.opener then
        paintFrame(bb, l, l.bubble_shape, l.box_x, l.bubble_y, l.box_w, l.bubble_h)
        if l.paint_tail then l.paint_tail(bb) end
        l.opener:paintTo(bb, text_x, l.bubble_y + math.floor((l.bubble_h - l.content_h) / 2))
    end

    -- Panel: the answers, the marked one inverted.
    paintFrame(bb, l, l.panel_shape, l.box_x, l.panel_y, l.box_w, l.panel_h)
    local bar_inset = math.floor(l.pad / 2)   -- of the marked bar and the lines, from the frame
    for i, row in ipairs(l.rows) do
        local rect, text = row.rect, row.text
        local label_x=rect.x+l.answer_inset
        if self.owner.focus == i then
            Paint.rect(bb,rect.x + bar_inset, rect.y, rect.w - 2 * bar_inset, rect.h, COLOR.text_primary)
            row.inverted = row.inverted
                or textBox(row.item.text, l.answer_face, false, l.row_w, COLOR.surface, ANSWER_LINES)
            text = row.inverted
            paintRects(bb, l.arrow.rects, label_x, rect.y + math.floor((rect.h - l.arrow.h) / 2), COLOR.surface)
        end
        text:paintTo(bb,label_x+l.arrow.w+l.pad,rect.y+math.floor((rect.h-text:getSize().h)/2))
        if row.separator then
            Paint.rect(bb,rect.x + bar_inset, rect.y + rect.h, rect.w - 2 * bar_inset, l.sep_h, COLOR.text_dim)
        end
    end

    if l.mark then paintRects(bb, l.mark.glyph.rects, l.mark.x, l.mark.y, COLOR.text_primary) end
end

local Popup = Modal:extend{swipe_dismiss="off",modal=true}

function Popup:init()
    -- Moon derives the mask from covers_fullscreen. The conversation is
    -- transparent so KOReader must still paint the widgets beneath it.
    self.covers_fullscreen = true
    Modal.init(self)
    self.covers_fullscreen = false
    self:setPanel(Panel:new{owner=self,dimen=self.dimen})
    local has_dpad = Device.hasDPad and Device:hasDPad()
    if has_dpad and #self.lay.rows > 0 then
        self.focus = 1
        self.key_events.FocusUp = { { "Up" }, event="TalkUp" }
        self.key_events.FocusDown = { { "Down" }, event="TalkDown" }
        self.key_events.FocusSelect = { { "Press" }, event="TalkPress" }
    end
end

function Popup:pick(row)
    if self.closed then return end
    local callback=row.item.on_pick
    self:close()
    local defer=UIManager.tickAfterNext or UIManager.nextTick
    defer(UIManager,function()
        if require("ui.exit_windows").exiting then return end
        require("ui.guard").call("moonflow companion answer",require("moonflow_home.store").transaction,callback)
    end)
end

function Popup:onTapModal(_args, ges)
    for _i, row in ipairs(self.lay.rows) do
        if ges.pos:intersectWith(row.rect) then
            self:pick(row)
            return true
        end
    end
    if not (ges.pos:intersectWith(self.lay.bubble_rect) or ges.pos:intersectWith(self.lay.panel_rect)) then
        self:dismiss()
    end
    return true
end

function Popup:moveFocus(step)
    if not self.focus then return true end
    local row = self.lay.rows[self.focus]
    if row.inverted then row.inverted:free(); row.inverted = nil end
    self.focus = (self.focus - 1 + step) % #self.lay.rows + 1
    UIManager:setDirty(self.lay.pixel and self or "all", function() return "ui", self.lay.panel_rect end)
    return true
end

function Popup:onTalkUp() return self:moveFocus(-1) end
function Popup:onTalkDown() return self:moveFocus(1) end
function Popup:onTalkPress()
    local row = self.focus and self.lay.rows[self.focus]
    if row then self:pick(row) end
    return true
end

function Popup:onSuspend() self:close() end
function Popup:onSetRotationMode() self:close() end
function Popup:onScreenResize() self:close() end

function Popup:close()
    if self.closed then return end
    UIManager:close(self,"ui",self.lay.region)
end

function Popup:onCloseWidget()
    if self.closed then return end
    self.closed = true
    if TalkWindow.current == self then TalkWindow.current = nil end
    TalkWindow.freeLayout(self.lay)
    Modal.onCloseWidget(self)
end

function TalkWindow.open(opts, prepared_layout)
    TalkWindow.close()
    local lay = prepared_layout or layout(opts)
    if not lay then return nil end
    if require("ui.exit_windows").exiting then
        TalkWindow.freeLayout(lay)
        return nil
    end
    local popup = Popup:new{lay=lay,owner=opts.owner,close_callback=opts.on_close}
    TalkWindow.current=popup
    UIManager:show(popup,"ui",lay.region)
    return popup
end

return TalkWindow
