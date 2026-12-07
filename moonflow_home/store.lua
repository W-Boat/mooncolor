-- SimpleUI's pure mood model uses this namespaced Moon settings adapter.
local Store={depth=0,dirty=false}
local function source()return require("utils.settings").getSource("ext.moonflow")end
function Store:get(key)return source()["companion_"..key]end
function Store:setNoFlush(key,value)
    -- No timer or suspend hook: writes happen only on an actual state change.
    source()["companion_"..key]=value
    Store.dirty=true
    if Store.depth==0 then Store.flush()end
end
function Store.flush()
    if Store.dirty then require("utils.settings").saveSource("ext.moonflow");Store.dirty=false end
end
function Store.transaction(fn,...)
    Store.depth=Store.depth+1
    local result={pcall(fn,...)}
    Store.depth=Store.depth-1
    if Store.depth==0 then Store.flush()end
    if not result[1]then error(result[2],0)end
    return unpack(result,2)
end
Store.set=Store.setNoFlush
Store.saveSetting=Store.setNoFlush
function Store:delNoFlush(key)self:setNoFlush(key,nil)end
Store.delSetting=Store.delNoFlush
function Store:nilOrTrue(key)return self:get(key)~=false end
function Store:isTrue(key)return self:get(key)==true end
return Store
