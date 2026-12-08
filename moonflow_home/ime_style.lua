local Options = require("moonflow_home.options")
local M = {}

local function palette(BB, Theme, style)
    if style == "white" then
        return {
            strip = BB.COLOR_WHITE, panel = BB.COLOR_WHITE, key = BB.COLOR_WHITE,
            modifier = BB.Color8(233), active = BB.Color8(207), active_ink = BB.COLOR_BLACK,
            ink = BB.COLOR_BLACK, muted = BB.COLOR_GRAY, outline = BB.Color8(216),
            focus = BB.COLOR_BLACK, focus_ink = BB.COLOR_WHITE, arrow = BB.COLOR_BLACK,
        }
    end

    local theme = Theme.current()
    local c = theme.color
    local accent = c.accent
    local device = require("device")
    local screen = device.screen
    if (device.hasColorScreen and not device:hasColorScreen())
        or (screen.isColorEnabled and not screen:isColorEnabled()) then
        accent = c.ink
    end
    local colored = accent > 255
    local tint = function(amount) return Theme.color(Theme.mix(c.page, accent, amount)) end
    local primary = theme.button and theme.button.primary
    local ink = Theme.color(c.ink)
    return {
        strip = tint(colored and .14 or .03),
        panel = tint(colored and .24 or .10),
        key = tint(colored and .08 or .01),
        modifier = tint(colored and .32 or .16),
        active = colored and Theme.color(accent) or tint(.25),
        active_ink = colored and Theme.color(primary and primary.ink or 255) or ink,
        ink = ink, muted = Theme.color(c.muted), outline = BB.Color8(160),
        focus = colored and Theme.color(accent) or ink,
        focus_ink = colored and Theme.color(primary and primary.ink or 255) or Theme.color(c.page),
        arrow = colored and Theme.color(accent) or ink,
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
                if round then
                    round(bb, cx, y + 2, cell.w, h, colors.focus, math.floor(math.min(6, h / 2, cell.w / 2)))
                else
                    drawRect(BB, bb, cx, y + 2, cell.w, h, colors.focus)
                end
            end
            if (index == 1 or index == #self.cells) and cell.callback and cell.w >= 4 then
                local color = focused and colors.focus_ink or colors.arrow
                drawArrow(BB, bb, cx + math.floor(cell.w / 2), y + math.floor(dimen.h / 2),
                    math.max(1, math.min(6, math.floor(cell.w / 5), math.floor(dimen.h / 5))),
                    index == 1 and -1 or 1, color)
            elseif index > 1 and index < #self.cells and cell.tw and cell.w > 0 then
                hasCandidate = true
                local size = cell.tw:getSize()
                cell.tw.fgcolor = focused and colors.focus_ink or colors.ink
                cell.tw:paintTo(bb, cx + math.floor((cell.w - size.w) / 2), y + math.floor((dimen.h - size.h) / 2))
            end
            cx = cx + cell.w + self.gap
        end
        if not hasCandidate and dimen.w >= Theme.px(72) then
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
local function styleLabels(node, frameWidth, faces, Theme, ink, muted, alternate)
    if type(node) ~= "table" then return end
    if node.text and node.face and node.free then
        node.fgcolor = alternate and muted or ink
        local size = node.face.orig_size
        local text = type(node.text) == "string" and node.text or ""
        local icon = text:find("\238[\128-\191][\128-\191]")
            or text:find("\239[\128-\163][\128-\191]")
        if size and not icon then
            local face = faces[size]
            if face == nil then
                face = Theme.face("cfont", size * 100 / Theme.scale()) or false
                faces[size] = face
            end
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

local function styleKeys(keyboard, strip, root, BB, Theme)
    local colors = strip.moonflow_colors
    root.background = colors.panel
    root.color = colors.outline
    local faces = {}
    local lightGray = BB.COLOR_LIGHT_GRAY
    local colorType = type(lightGray)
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
                frame.radius = math.max(0, math.min(Theme.px(4),
                    math.floor(math.min(key.width, key.height) / 2) - border))
                styleLabels(frame[1], key.width - 2 * border - Theme.px(6), faces, Theme,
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
    local Geometry = require("ui/geometry")
    local original = Strip.new
    assign(Strip, "new", function(class, opts)
        local strip = original(class, opts)
        local style = Options.get("ime_clean_style")
        if style == "native" then return strip end
        local face = opts.face
        if face and face.orig_size then
            strip.face = Theme.face("cfont", face.orig_size * 100 / Theme.scale()) or face
        end
        strip.moonflow_colors = palette(BB, Theme, style)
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
