local filename=debug.getinfo(1,"S").source:sub(2):gsub("\\","/")
local root=filename:match("^(.*)/moonflow_home/[^/]+$")or "."
local M={getPluginDir=function()return root.."/"end}

local function copyFile(from,to)
    local input,err=io.open(from,"rb")
    if not input then return nil,err end
    local tmp=to..".moonflow-import"
    local output
    output,err=io.open(tmp,"wb")
    if not output then input:close();return nil,err end
    while not err do
        local chunk,read_error=input:read(65536)
        if not chunk then err=read_error;break end
        local _,write_error=output:write(chunk)
        err=write_error
    end
    input:close()
    local closed,close_error=output:close()
    if not closed then err=err or close_error end
    local ok
    if not err then ok,err=os.rename(tmp,to)end
    if not ok then os.remove(tmp)end
    return ok,err
end

local function copyMissing(from,to,mode,ensureDir,lfs)
    local kind=mode(from,"mode")
    if not kind or kind=="link"then return end
    local current=mode(to,"mode")
    if kind=="file"and not current then
        assert(copyFile(from,to))
    elseif kind=="directory"and(current==nil or current=="directory")then
        assert(ensureDir(to))
        for name in lfs.dir(from)do
            if name~="."and name~=".."then copyMissing(from.."/"..name,to.."/"..name,mode,ensureDir,lfs)end
        end
    end
end

function M.userRoot()
    if M._user_root then return M._user_root end
    local legacy=require("datastorage"):getSettingsDir().."/moonflow"
    local moon=require("utils.paths")
    if type(moon.root)~="function"or type(moon.ensureDir)~="function"then return legacy end
    local target=moon.root().."/moonflow"
    local lfs=require("libs/libkoreader-lfs")
    local mode=lfs.symlinkattributes or lfs.attributes
    if mode(legacy,"mode")=="directory"then
        local settings=require("utils.settings")
        local saved=settings.getSource("ext.moonflow")
        if not saved.moonflow_assets_in_backup then
            local ok,err=pcall(function()
                for _,name in ipairs{"critters","quotes"}do
                    copyMissing(legacy.."/"..name,target.."/"..name,mode,moon.ensureDir,lfs)
                end
            end)
            if not ok then
                require("logger").warn("moonflow custom asset import:",err)
                return legacy
            end
            -- After a restore, deliberately removed files must not reappear from the old tree.
            saved.moonflow_assets_in_backup=true
            settings.saveSource("ext.moonflow")
        end
    end
    M._user_root=target
    return target
end
return M
