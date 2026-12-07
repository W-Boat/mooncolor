-- The only legacy identifiers in this version are read here for one-time migration.
local M={}
function M.run()
    if M.done then return end
    local S=require("utils.settings")
    local current=S.getSource("ext.moonflow")
    if current.migration_v1 then M.done=true;return end
    local old=S.getSource("ext.mooncolor")
    local changed=false
    local function retained(key)
        return key=="enabled" or key=="critter" or key:match("^navbar_")
            or key:match("^sidebar_") or key:match("^critter_")
            or key:match("^companion_") or key:match("^heatmap_")
    end
    for k,v in pairs(old)do
        if type(k)=="string" and current[k]==nil and retained(k) then
            current[k]=v;changed=true
        end
    end
    if type(S.get)=="function"then
        local home=S.get("desktop.pages.home");local modified=false
        local widgets=type(home.home_widgets)=="table" and home.home_widgets or {}
        for _,row in ipairs(widgets)do
            if type(row)=="table" and type(row.id)=="string" and row.id:sub(1,14)=="ext.mooncolor."then
                row.id="ext.moonflow."..row.id:sub(15);modified=true
            end
        end
        if modified then S.save("desktop.pages.home",home);changed=true end
    end
    if changed then current.migration_v1=true;S.saveSource("ext.moonflow")end
    M.done=true
end
return M
