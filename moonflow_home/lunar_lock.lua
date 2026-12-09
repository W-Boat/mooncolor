local _ = require("moonflow_home.l10n")

local Lunar = {}
local phase_names = {
    _("新月"), _("蛾眉月"), _("上弦月"), _("盈凸月"),
    _("满月"), _("亏凸月"), _("下弦月"), _("残月"),
}

-- A stylized north-up lunar disk. Maria and crater groups are original vectors.
local disk = [[
<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
<defs>
  <radialGradient id="disk" cx="44%" cy="37%" r="67%">
    <stop offset="0" stop-color="#eeeeee"/>
    <stop offset=".72" stop-color="#c7c7c7"/>
    <stop offset="1" stop-color="#9e9e9e"/>
  </radialGradient>
  <radialGradient id="mare">
    <stop offset="0" stop-color="#545454" stop-opacity=".62"/>
    <stop offset="1" stop-color="#777777" stop-opacity=".23"/>
  </radialGradient>
  <radialGradient id="crater" cx="41%" cy="35%">
    <stop offset="0" stop-color="#575757" stop-opacity=".52"/>
    <stop offset=".68" stop-color="#939393" stop-opacity=".28"/>
    <stop offset="1" stop-color="#f8f8f8" stop-opacity=".53"/>
  </radialGradient>
</defs>
<circle cx="128" cy="128" r="123" fill="none" stroke="#555555" stroke-width=".7"/>
<path d="M128 1v7m0 240v7M1 128h7m240 0h7" stroke="#969696" stroke-width="1"/>
<circle cx="128" cy="128" r="104" fill="url(#disk)"/>
<g fill="url(#mare)">
  <path d="M63 93C68 76 75 67 91 63S119 62 122 76c5 11-1 18 8 26 12 12 8 27-4 35-11 8-14 23-29 19-10-2-14-17-26-19-17-4-21-28-8-44z"/>
  <path d="M101 60c7-19 29-27 50-19 13 5 18 11 15 23-4 11-16 17-28 19-11 2-19-5-25-12z"/>
  <path d="M148 81c18-10 33-7 45 5 14 13 8 31-4 37-12 8-27 0-29 11-1 8 10 14 2 22-8 8-26-4-28-16-2-15 11-20 11-31-1-9-7-23 3-28z"/>
  <path d="M154 163c14-7 25 10 39 6 10-3 14 7 8 15-9 15-33 18-45 9-10-8-14-25-2-30z"/>
</g>
<g fill="url(#crater)">
  <circle cx="111" cy="185" r="12"/><circle cx="83" cy="120" r="8"/>
  <circle cx="119" cy="113" r="9"/><circle cx="170" cy="61" r="6"/>
  <circle cx="196" cy="96" r="9"/><circle cx="203" cy="133" r="7"/>
  <circle cx="182" cy="150" r="5"/><circle cx="76" cy="164" r="10"/>
  <circle cx="137" cy="206" r="6"/><circle cx="54" cy="125" r="11"/>
  <circle cx="104" cy="57" r="5"/><circle cx="152" cy="121" r="5"/>
  <circle cx="151" cy="185" r="8"/><circle cx="90" cy="201" r="7"/>
  <circle cx="147" cy="151" r="4"/><circle cx="173" cy="201" r="5"/>
  <circle cx="187" cy="182" r="6"/><circle cx="128" cy="156" r="7"/>
</g>
<path d="M111 185l-31-24m31 24 23-39m-23 39 50 5m-50-5 3 27m-3-27-23 18" fill="none" stroke="#eeeeee" stroke-opacity=".28" stroke-width="1.6"/>
@SHADOW@
<circle cx="128" cy="128" r="104" fill="none" stroke="#858585" stroke-width=".8"/>
</svg>]]

function Lunar.svg(phase, lit)
    local dark = ""
    if lit <= .001 then
        dark = '<circle cx="128" cy="128" r="104" fill="#191919" fill-opacity=".95"/>'
    elseif lit < .999 then
        local waxing = phase < .5
        local outer = waxing and 0 or 1
        local inner = lit >= .5 and 1 - outer or outer
        local rx = math.floor(104 * math.abs(1 - 2 * lit) * 1000 + .5) / 1000
        local back = rx > 0 and string.format("A%.3f 104 0 0 %d 128 24", rx, inner) or "L128 24"
        -- Use a decimal point even when the operating system locale uses a comma.
        dark = string.format('<path d="M128 24A104 104 0 0 %d 128 232%sZ" fill="#191919" fill-opacity=".93"/>',
            outer, (back:gsub(",", ".")))
    end
    return (disk:gsub("@SHADOW@", function() return dark end))
end

local daily, day_key
function Lunar.day(now)
    local date = os.date("*t", now)
    local key = string.format("%04d-%02d-%02d", date.year, date.month, date.day)
    -- Sample at local noon, so the same date is stable across repeated locks.
    if day_key ~= key then
        local phase, lit = require("moonflow_home.vendor.moon_phase")(
            os.time{year = date.year, month = date.month, day = date.day, hour = 12, min = 0, sec = 0})
        daily = {date = key, phase = phase, lit = lit,
            name = phase_names[math.floor(phase * 8 + .5) % 8 + 1]}
        day_key = key
    end
    return daily
end

local function blocks(rect)
    local BB = require("ffi/blitbuffer")
    local day = Lunar.day()
    local w, h = rect.w, rect.h
    local size = math.max(1, math.floor(math.min(w * .73, h * .57)))
    local x, y = math.floor((w - size) / 2), math.floor(h * .11)
    local widget = { getSize = function() return {w = size, h = size} end }
    function widget:paintTo(bb, ox, oy)
        local ok, SVG = pcall(require, "libs/libkoreader-nnsvg")
        if not ok then
            -- Keep the descriptive fallback if the SVG engine is unavailable.
            return
        end
        local svg, image
        local rendered, err = pcall(function()
            svg = SVG.new(Lunar.svg(day.phase, day.lit), true)
            image = BB.new(size, size, BB.TYPE_BBRGB32)
            svg:drawTo(image, size / 256)
        end)
        if svg then svg:free() end
        if rendered then bb:alphablitFrom(image, ox, oy, 0, 0, size, size) end
        if image then image:free() end
        if not rendered then require("logger").warn("moonflow lunar lockscreen", err) end
    end

    local scale = math.min(w, h * .76)
    local title = math.max(14, math.floor(scale * .064))
    local caption = math.max(10, math.floor(scale * .032))
    local rule = math.floor(w * .26)
    local first = math.max(y + size + caption, math.floor(h * .68))
    local function text(label, top, font_size, tone, bold)
        return {text = label, x = 0, y = top, size = font_size, width = w,
            align = "center", box = false, color = BB.Color8(tone), bold = bold}
    end
    return {
        {kind = "rule", x = 0, y = 0, width = w, height = h, color = BB.Color8(26)},
        {kind = "widget", widget = widget, x = x, y = y},
        text(day.name, first, title, 237, true),
        text(string.format(_("照亮 %d%%"), math.floor(day.lit * 100 + .5)),
            first + math.floor(title * 1.5), caption, 185),
        {kind = "rule", x = math.floor((w - rule) / 2), y = math.floor(h * .88), width = rule,
            height = 1, color = BB.Color8(105)},
        text(day.date, math.floor(h * .9), caption, 185),
    }
end

function Lunar.components()
    return {{
        id = "lunar_phase",
        label = _("墨水屏月相 · Beta"),
        full_screen = true,
        supports_narrow = false,
        supports_position = false,
        -- Moon checks its composition cache first, including the local date.
        realtime = true,
        cache_key = function() return "lunar-v1" end,
        blocks = blocks,
    }}
end

return Lunar
