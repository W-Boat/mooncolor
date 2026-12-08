-- SimpleUI's pure mood model uses this namespaced Moon settings adapter.
local Store={depth=0,dirty=false}
local function source()return require("utils.settings").getSource("ext.moonflow")end
function Store:get(key)return source()["companion_"..key]end
function Store:setNoFlush(key,value)
    local data=source()
    key="companion_"..key
    if rawequal(data[key],value) then return end
    data[key]=value
    Store.dirty=true
    if Store.depth==0 then Store.flush()end
end
function Store.flush()
    if Store.dirty then require("utils.settings").saveSource("ext.moonflow");Store.dirty=false end
end
local function run(defer,fn,...)
    Store.depth=Store.depth+1
    local result={pcall(fn,...)}
    Store.depth=Store.depth-1
    if Store.depth==0 and Store.dirty then
        if defer then
            if not Store.pending then
                Store.pending=true
                local UI=require("ui/uimanager")
                local nextTick=UI.tickAfterNext or UI.nextTick
                nextTick(UI,function()
                    Store.pending=nil
                    Store.flush()
                end)
            end
        else
            Store.flush()
        end
    end
    if not result[1]then error(result[2],0)end
    return unpack(result,2)
end
function Store.transaction(fn,...)return run(false,fn,...)end
function Store.afterPaint(fn,...)return run(true,fn,...)end
Store.set=Store.setNoFlush
Store.saveSetting=Store.setNoFlush
function Store:delNoFlush(key)self:setNoFlush(key,nil)end
Store.delSetting=Store.delNoFlush
function Store:nilOrTrue(key)return self:get(key)~=false end
function Store:isTrue(key)return self:get(key)==true end
return Store
