-- Data-only quote files; no network or SimpleUI runtime dependency.
local M={}
function M.directory()
    return require("datastorage"):getSettingsDir().."/moonflow/quotes"
end
function M.customQuotes()
    local lfs=require("libs/libkoreader-lfs");local dir=M.directory();local quotes={}
    if lfs.attributes(dir,"mode")~="directory"then return quotes end
    local files={};for name in lfs.dir(dir)do if name:match("^[^.].*%.lua$")then files[#files+1]=name end end;table.sort(files)
    for _,name in ipairs(files)do
        local chunk=loadfile(dir.."/"..name)
        if chunk then
            setfenv(chunk,{})
            local ok,data=pcall(chunk)
            if ok and type(data)=="table"then
                for _,entry in ipairs(data)do
                    if type(entry)=="table"and type(entry.q)=="string"and entry.q~=""then
                        quotes[#quotes+1]={q=entry.q,a=type(entry.a)=="string"and entry.a or nil,b=type(entry.b)=="string"and entry.b or nil}
                    end
                end
            end
        end
    end
    return quotes
end
return M
