-- Adapted from SimpleUI sui_heatmap_widgets.lua; GPL-3.0-or-later.
-- Only pure geometry retained; see THIRD_PARTY.md.
local HW={}
function HW.classify(seconds, max_seconds)
    if not seconds or seconds <= 0 or not max_seconds or max_seconds <= 0 then return 0 end
    local ratio = seconds / max_seconds
    if ratio <= 0.25 then return 1 end
    if ratio <= 0.50 then return 2 end
    if ratio <= 0.75 then return 3 end
    return 4
end
function HW.buildRangeGrid(daily_map, start_t, end_t)
    -- Days are stepped through the date fields at noon, so a DST change can
    -- neither repeat nor skip one, whatever the time of start_t and end_t.
    local s, e = os.date("*t", start_t), os.date("*t", end_t)
    local start_noon = os.time{ year = s.year, month = s.month, day = s.day, hour = 12 }
    local end_noon   = os.time{ year = e.year, month = e.month, day = e.day, hour = 12 }
    local start_offset = (s.wday + 5) % 7                  -- days back to Monday
    local end_offset   = (8 - e.wday) % 7                  -- days forward to Sunday

    -- Noon-to-noon spans are whole days give or take a DST hour.
    local range_days = math.floor((end_noon - start_noon) / 86400 + 0.5) + 1
    local total_days = start_offset + range_days + end_offset
    local num_cols   = math.ceil(total_days / 7)

    local start_str = os.date("%Y-%m-%d", start_t)
    local end_str   = os.date("%Y-%m-%d", end_t)

    local cols = {}
    local i = -start_offset
    for col = 1, num_cols do
        local col_days = {}
        for row = 1, 7 do
            local t    = os.time{ year = s.year, month = s.month, day = s.day + i, hour = 12 }
            local dstr = os.date("%Y-%m-%d", t)
            local dt   = os.date("*t", t)
            local in_range = (dstr >= start_str and dstr <= end_str)
            col_days[row] = {
                in_range       = in_range,
                is_month_start = (in_range and dt.day == 1),
                month          = dt.month,
                year           = dt.year,
                seconds        = daily_map[dstr] or 0,
            }
            i = i + 1
        end
        cols[col] = col_days
    end
    return cols, num_cols
end
return HW
