check("lunar illumination matches SunCalc and the lockscreen day is stable", function()
    local calculate = require("moonflow_home.vendor.moon_phase")
    -- UTC fixtures from the upstream v1.9.0 implementation.
    for _, row in ipairs({
        {1796774400, .0134754518351, .0017911293672},
        {1797379200, .2148629258803, .3905081597495},
        {1798070400, .4887007264728, .9987404414356},
        {1796169600, .7727392977589, .4288051878386},
    }) do
        local phase, lit = calculate(row[1])
        assert(math.abs(phase - row[2]) < 1e-9 and math.abs(lit - row[3]) < 1e-9)
    end
    local desc = dofile(PLUGIN_ROOT .. "/moon_source.lua")
    local Lunar = require(desc.provides.features.lockscreen)
    local date = {year = 2026, month = 12, day = 9, hour = 1}
    local early = Lunar.day(os.time(date))
    date.hour = 23
    assert(rawequal(early, Lunar.day(os.time(date))) and early.date == "2026-12-09")
    date.day = 10
    assert(not rawequal(early, Lunar.day(os.time(date))))
    local waxing = Lunar.svg(.125, .25)
    local waning = Lunar.svg(.875, .25)
    assert(waxing:find("M128 24A104 104 0 0 0 128 232", 1, true))
    assert(waning:find("M128 24A104 104 0 0 1 128 232", 1, true))
    assert(waxing:find('cx="44%"', 1, true) and not waxing:find("@SHADOW@", 1, true))
    assert(not Lunar.svg(.5, 1):find("M128 24A104 104", 1, true))
    assert(Lunar.svg(0, 0):find('fill-opacity=".95"', 1, true))

    -- On a host with external lockscreen support, verify Moon resolves the public extension.
    local ok, lookup = pcall(require, "features.lockscreen.components.base")
    if ok and lookup.resolvable then
        local Registry = require("source.registry")
        local extensions, ready = Registry.extensions, Registry.extensionsReady
        Registry.extensions = function() return {{id = desc.id, features = desc.provides.features}} end
        Registry.extensionsReady = function() return true end
        local component = assert(lookup.find("ext.moonflow.lunar_phase"))
        assert(component.full_screen and component.realtime and not component.supports_position)
        local blocks = component.blocks({x = 0, y = 0, w = 1264, h = 1680, pad = 0})
        local image = blocks[2]
        assert(blocks[1].height == 1680 and image.y + image.widget:getSize().h < blocks[3].y)
        assert(blocks[6].y < 1680)
        Registry.extensions, Registry.extensionsReady = extensions, ready
    end
end)
