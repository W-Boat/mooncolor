local Options = require("moonflow_home.options")
local M = {}

local function channels(value)
    if value <= 255 then return value, value, value end
    return math.floor(value / 65536), math.floor(value / 256) % 256, value % 256
end

local function brightness(value)
    local r, g, b = channels(value)
    return .2126 * r + .7152 * g + .0722 * b
end

local function palette(BB, Theme, style)
    if style == "white" then
        return {
            strip = BB.COLOR_WHITE, panel = BB.COLOR_WHITE, key = BB.COLOR_WHITE,
            modifier = BB.Color8(233), active = BB.Color8(207), active_ink = BB.COLOR_BLACK,
            ink = BB.COLOR_BLACK, muted = BB.COLOR_GRAY, outline = BB.Color8(216),
            focus = BB.COLOR_BLACK, focus_ink = BB.COLOR_WHITE, arrow = BB.COLOR_BLACK,
        }
    end

    local c = Theme.current().color
    local page, accent = c.page, c.accent
    local device = require("device")
    local screen = device.screen
    if (device.hasColorScreen and not device:hasColorScreen())
        or (screen.isColorEnabled and not screen:isColorEnabled()) then
        page, accent = math.floor(brightness(page) + .5), math.floor(brightness(c.ink) + .5)
    end
    local colored = accent > 255
    local dark = brightness(page) < 128
    local pr, pg, pb = channels(page)
    local ar, ag, ab = channels(accent)
    local function tint(amount)
        local function mix(base, target)
            return math.floor(base + (target - base) * amount + .5)
        end
        local r, g, b = mix(pr, ar), mix(pg, ag), mix(pb, ab)
        if r == g and g == b then return BB.Color8(r) end
        return BB.ColorRGB32(r, g, b, 255)
    end
    local ink = BB.Color8(dark and 245 or 28)
    local focus = tint(colored and .28 or .24)
    return {
        strip = tint(.05), panel = tint(.16), key = tint(.04), modifier = tint(.22),
        active = tint(.38), active_ink = ink,
        ink = ink, muted = BB.Color8(dark and 196 or 85), outline = BB.Color8(dark and 115 or 184),
        focus = focus, focus_ink = ink, arrow = ink,
    }
end

local function drawRect(BB, bb, x, y, w, h, color)
    local draw = not BB.isColor8(color) and bb.paintRectRGB32 or bb.paintRect
    draw(bb, x, y, w, h, color)
end

local function drawArrow(BB, bb, x, y, size, direction, color)
    local draw = not BB.isColor8(color) and bb.paintRectRGB32 or bb.paintRect
    for row = -size, size do
        local at = x + direction * (size - math.abs(row))
        draw(bb, at - 1, y + row, 2, 1, color)
    end
end

local function styleStrip(strip, colors, BB, Theme, Geometry)
    local hint_min_width = Theme.px(72)
    local themed = strip.moonflow_style == "theme"
    local nativeFree = strip.free
    if nativeFree then
        function strip:free()
            if self.moonflow_hint then
                self.moonflow_hint:free()
                self.moonflow_hint = nil
            end
            return nativeFree(self)
        end
    end
    function strip:paintTo(bb, x, y)
        local dimen = self.dimen
        dimen.x, dimen.y = x, y
        self.painted = true
        drawRect(BB, bb, x, y, dimen.w, dimen.h, colors.strip)
        local cx, hasCandidate = x, false
        for index, cell in ipairs(self.cells) do
            local bounds = cell.dimen or Geometry:new{}
            bounds.x, bounds.y, bounds.w, bounds.h = cx, y, cell.w, dimen.h
            cell.dimen = bounds
            local focused = cell.role ~= nil and cell.role == self.focus_role
            if focused and cell.w > 0 then
                local round = not BB.isColor8(colors.focus) and bb.paintRoundedRectRGB32 or bb.paintRoundedRect
                local h = math.max(1, dimen.h - 4)
                if not themed and round then
                    round(bb, cx, y + 2, cell.w, h, colors.focus, math.floor(math.min(6, h / 2, cell.w / 2)))
                else
                    drawRect(BB, bb, cx, y + 2, cell.w, h, colors.focus)
                end
            end
            if (index == 1 or index == #self.cells) and cell.callback and cell.w >= 4 then
                local color = focused and colors.focus_ink or colors.arrow
                if themed and cell.tw then
                    local size = cell.tw:getSize()
                    cell.tw.fgcolor = focused and colors.focus_ink or colors.ink
                    cell.tw:paintTo(bb, cx + math.floor((cell.w - size.w) / 2),
                        y + math.floor((dimen.h - size.h) / 2))
                else
                    drawArrow(BB, bb, cx + math.floor(cell.w / 2), y + math.floor(dimen.h / 2),
                        math.max(1, math.min(6, math.floor(cell.w / 5), math.floor(dimen.h / 5))),
                        index == 1 and -1 or 1, color)
                end
            elseif index > 1 and index < #self.cells and cell.tw and cell.w > 0 then
                hasCandidate = true
                local size = cell.tw:getSize()
                cell.tw.fgcolor = focused and colors.focus_ink or colors.ink
                cell.tw:paintTo(bb, cx + math.floor((cell.w - size.w) / 2), y + math.floor((dimen.h - size.h) / 2))
            end
            cx = cx + cell.w + self.gap
        end
        if not hasCandidate and dimen.w >= hint_min_width then
            if not self.moonflow_hint then
                self.moonflow_hint = require("ui/widget/textwidget"):new{
                    text = require("moonflow_home.l10n")("开始输入"),
                    face = Theme.face("cfont", Theme.current().font.caption),
                    fgcolor = colors.muted, max_width = dimen.w - Theme.px(20),
                }
            end
            local size = self.moonflow_hint:getSize()
            self.moonflow_hint:paintTo(bb, x + math.floor((dimen.w - size.w) / 2),
                y + math.floor((dimen.h - size.h) / 2))
        end
    end
end

-- Keep KOReader's private-use icon glyphs on their original face. Changing the
-- face of a normal label also invalidates its cached measurement and shaping.
local function themedFace(faces, Theme, size)
    local face = faces[size]
    if face == nil then
        face = Theme.face("cfont", size * 100 / Theme.scale()) or false
        faces[size] = face
    end
    return face
end

local function styleLabels(node, frameWidth, faces, Theme, ink, muted, alternate)
    if type(node) ~= "table" then return end
    if node.text and node.face and node.free then
        node.fgcolor = alternate and muted or ink
        local size = node.face.orig_size
        local text = type(node.text) == "string" and node.text or ""
        local icon = text:find("\238[\128-\191][\128-\191]")
            or text:find("\239[\128-\163][\128-\191]")
        if size and not icon then
            local face = themedFace(faces, Theme, size)
            if face and node.face ~= face then
                node.face = face
                local width = alternate and node.max_width or frameWidth
                if width then node.max_width = math.max(1, width) end
                node:free()
            end
        end
        return
    end
    for index, child in ipairs(node) do
        styleLabels(child, frameWidth, faces, Theme, ink, muted,
            alternate or (index == 2 and node[1] and node[1].dimen and child.overlap_align == "right"))
    end
end

local function paintKey(frame, bb, x, y)
    local color = frame.background
    if not color then return frame.moonflow_native_paint(frame, bb, x, y) end
    local w, h = frame.width or frame.moonflow_width, frame.height or frame.moonflow_height
    local r = frame.moonflow_round
    local draw = bb[frame.moonflow_rect]
    if h>2*r then draw(bb, x, y + r, w, h - 2 * r, color)end
    for _,band in ipairs(frame.moonflow_corners)do
        local offset,start,rows=band[1],band[2],band[3]
        draw(bb,x+offset,y+start,w-2*offset,rows,color)
        draw(bb,x+offset,y+h-start-rows,w-2*offset,rows,color)
    end
    -- Let the native container draw its border, label and focus exactly once.
    frame.background = nil
    frame.moonflow_native_paint(frame, bb, x, y)
    frame.background = color
end

local function styleKeys(keyboard, strip, root, BB, Theme)
    local colors = strip.moonflow_colors
    root.background = colors.panel
    root.color = colors.outline
    local faces = strip.moonflow_faces
    local rounding = strip.moonflow_radius
    local inset = Theme.px(6)
    local lightGray = BB.COLOR_LIGHT_GRAY
    local colorType = type(lightGray)
    local corners = {}
    for _, row in ipairs(keyboard.layout or {}) do
        for _, key in ipairs(row) do
            local frame = key.keyboard == keyboard and key[1]
            if frame and frame.background and key.width and key.height then
                local active = lightGray and type(frame.background) == colorType and frame.background == lightGray
                local modifier = key.icon or key.key == " " or key.key == "\n"
                    or (key.label and key.label ~= key.key and not key.key_chars)
                frame.background = active and colors.active or modifier and colors.modifier or colors.key
                frame.color = colors.outline
                local border = frame.bordersize or 0
                frame.radius = math.max(0, math.min(rounding,
                    math.floor(math.min(key.width, key.height) / 2) - border))
                if frame.radius > 0 and not frame.moonflow_native_paint then
                    local r = frame.radius + border
                    if not corners[r] then
                        local spans = {}
                        for i = 0, r - 1 do
                            local offset=math.floor(r-math.sqrt(r*r-(r-i-.5)^2)+.5)
                            local last=spans[#spans]
                            if last and last[1]==offset then last[3]=last[3]+1
                            else spans[#spans+1]={offset,i,1} end
                        end
                        corners[r] = spans
                    end
                    frame.moonflow_native_paint = frame.paintTo
                    frame.moonflow_corners = corners[r]
                    frame.moonflow_round = r
                    frame.moonflow_width,frame.moonflow_height=key.width,key.height
                    frame.moonflow_rect=BB.isColor8(frame.background) and "paintRect" or "paintRectRGB32"
                    frame.paintTo = paintKey
                end
                -- KOReader's flash forces two synchronous paints and waits
                -- for the display before invoking the key callback.
                key.flash_keyboard = false
                styleLabels(frame[1], key.width - 2 * border - inset, faces, Theme,
                    active and colors.active_ink or colors.ink, colors.muted, false)
            end
        end
    end
end

function M.install(assign)
    local ok, Strip = pcall(require, "features.ime.strip")
    if not ok or type(Strip.new) ~= "function" or type(Strip.paintTo) ~= "function" then return end
    local BB = require("ffi/blitbuffer")
    local Theme = require("ui.themes")
    local Font = require("ui/font")
    local Geometry = require("ui/geometry")
    local original = Strip.new
    local cached_theme,cached_accent,cached_color,cached_style,cached_palette
    local cached_faces,cached_scale,cached_font
    assign(Strip, "new", function(class, opts)
        local strip = original(class, opts)
        local style = Options.get("ime_clean_style")
        if style == "native" then return strip end
        strip.moonflow_style = style
        local theme=Theme.current()
        local scale=Theme.scale()
        local device=require("device")
        local color=(not device.hasColorScreen or device:hasColorScreen())
            and (not device.screen.isColorEnabled or device.screen:isColorEnabled())
        if not cached_palette or theme~=cached_theme or theme.color.accent~=cached_accent
            or color~=cached_color or style~=cached_style then
            cached_theme,cached_accent,cached_color,cached_style=theme,theme.color.accent,color,style
            cached_palette=palette(BB,Theme,style)
        end
        local font = Font.fontmap and Font.fontmap.cfont
        if not cached_faces or cached_font ~= font or cached_scale ~= scale then
            cached_font,cached_scale=font,scale
            cached_faces={}
        end
        -- Set the face before Moon creates or measures any candidate widgets.
        local face = strip.face
        if face and face.orig_size then
            strip.face = themedFace(cached_faces, Theme, face.orig_size) or face
        end
        strip.moonflow_colors = cached_palette
        strip.moonflow_faces = cached_faces
        strip.moonflow_radius = Theme.px(Options.get("ime_key_radius"))
        styleStrip(strip, strip.moonflow_colors, BB, Theme, Geometry)
        return strip
    end)

    local keyboardOK, Keyboard = pcall(require, "ui/widget/virtualkeyboard")
    if keyboardOK and type(Keyboard.initLayer) == "function" then
        local initLayer = Keyboard.initLayer
        assign(Keyboard, "initLayer", function(self, ...)
            local result = initLayer(self, ...)
            local root = self[1] and self[1][1]
            local content = root and root[1]
            local rows = content and content[1]
            local strip = rows and rows[1]
            if strip and strip.moonflow_colors then styleKeys(self, strip, root, BB, Theme) end
            return result
        end)
    end
    return true
end

return M
