-- Minimal adapter for the upstream companion's shared settings model.
local M={}
function M.readChoice(key,choices,default)
    local value=require("moonflow_home.store"):get(key)
    for _,choice in ipairs(choices)do if value==choice then return value end end
    return default
end
return M
