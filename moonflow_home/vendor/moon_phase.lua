-- Lunar illumination ported from SunCalc v1.9.0, Vladimir Agafonkin.
-- SPDX-License-Identifier: BSD-2-Clause
-- See SunCalc-LICENSE.txt in this directory.
local sin, cos, tan, asin, acos, atan2 = math.sin, math.cos, math.tan, math.asin, math.acos, math.atan2
local pi = math.pi
local rad = pi / 180
local obliquity = 23.4397 * rad

local function equatorial(longitude, latitude)
    local right_ascension = atan2(sin(longitude) * cos(obliquity) - tan(latitude) * sin(obliquity), cos(longitude))
    local declination = asin(sin(latitude) * cos(obliquity) + cos(latitude) * sin(obliquity) * sin(longitude))
    return right_ascension, declination
end

return function(unix_seconds)
    local days = unix_seconds / 86400 + 2440587.5 - 2451545
    local mean_sun = rad * (357.5291 + 0.98560028 * days)
    local center = rad * (1.9148 * sin(mean_sun) + 0.02 * sin(2 * mean_sun) + 0.0003 * sin(3 * mean_sun))
    local sun_ra, sun_dec = equatorial(mean_sun + center + rad * 102.9372 + pi, 0)
    local mean_moon = rad * (134.963 + 13.064993 * days)
    local moon_lon = rad * (218.316 + 13.176396 * days + 6.289 * sin(mean_moon))
    local moon_lat = rad * 5.128 * sin(rad * (93.272 + 13.229350 * days))
    local moon_ra, moon_dec = equatorial(moon_lon, moon_lat)
    local moon_dist, sun_dist = 385001 - 20905 * cos(mean_moon), 149598000
    local delta = sun_ra - moon_ra
    local separation = sin(sun_dec) * sin(moon_dec) + cos(sun_dec) * cos(moon_dec) * cos(delta)
    local elongation = acos(math.max(-1, math.min(1, separation)))
    local incidence = atan2(sun_dist * sin(elongation), moon_dist - sun_dist * cos(elongation))
    local limb = atan2(cos(sun_dec) * sin(delta),
        sin(sun_dec) * cos(moon_dec) - cos(sun_dec) * sin(moon_dec) * cos(delta))
    return 0.5 + (limb < 0 and -1 or 1) * 0.5 * incidence / pi, (1 + cos(incidence)) / 2
end
