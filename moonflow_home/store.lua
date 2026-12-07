-- SimpleUI's pure mood model uses this namespaced Moon settings adapter.
local Store={}
local function source()return require("utils.settings").getSource("ext.mooncolor")end
function Store:get(key)return source()["companion_"..key]end
function Store:setNoFlush(key,value)
    -- No timer or suspend hook: writes happen only on an actual state change.
    source()["companion_"..key]=value
    require("utils.settings").saveSource("ext.mooncolor")
end
return Store
