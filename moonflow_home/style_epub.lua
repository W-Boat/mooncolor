local M={}
local function signature(path,revision)
    local attr=require("libs/libkoreader-lfs").attributes(path)
    if not attr or attr.mode~="file"then return end
    return revision..":"..tostring(attr.modification)..":"..tostring(attr.size)
end
function M.cached(origin,dir,revision)
    local sig=signature(origin,revision)
    if not sig then return end
    local Derived=require("reader.session.derived_note")
    local meta=Derived.readMeta(dir)
    local target=dir.."/book.epub"
    if meta and meta.origin==origin and meta.signature==sig and meta.no_matches==true then
        return nil,sig,true
    end
    if meta and meta.origin==origin and meta.signature==sig and meta.file==target
            and require("libs/libkoreader-lfs").attributes(target,"mode")=="file"then
        return target,sig
    end
    return nil,sig
end
function M.build(origin,dir,sig,transform)
    local Archiver=require("ffi/archiver")
    local reader=Archiver.Reader:new()
    local writer=Archiver.Writer:new()
    local target=dir.."/book.epub"
    local tmp=target..".part"
    local ok,count=pcall(function()
        assert(reader:open(origin),reader.err)
        assert(writer:open(tmp,"epub"),writer.err)
        local stamp=os.time()
        writer:setZipCompression("store")
        assert(writer:addFileFromMemory("mimetype","application/epub+zip",stamp),writer.err)
        writer:setZipCompression("deflate")
        local matches,total,entries=0,0,0
        local paths={}
        for entry in reader:iterate()do
            entries=entries+1
            assert(entries<=12000,"EPUB 文件条目过多")
            if entry.mode=="file" and entry.path~="mimetype"then
                assert(not paths[entry.path],"EPUB 中有重复条目")
                paths[entry.path]=true
                local size=tonumber(entry.size)
                assert(size and size>=0 and size<=32*1024*1024,"EPUB 包内文件超出大小限制")
                total=total+size
                assert(total<=256*1024*1024,"EPUB 解压体积超出大小限制")
                local data=size==0 and ""or assert(reader:extractToMemory(entry.path),reader.err)
                local ext=entry.path:lower():match("%.([%a]+)$")
                if (ext=="xhtml"or ext=="html"or ext=="htm") and size<=2*1024*1024 then
                    local n
                    data,n=transform(data)
                    matches=matches+n
                end
                assert(writer:addFileFromMemory(entry.path,data,stamp),writer.err)
            end
        end
        assert(not reader.err,reader.err)
        return matches
    end)
    reader:close()
    writer:close()
    if not ok or count==0 then
        os.remove(tmp)
        if ok then
            local exists=require("libs/libkoreader-lfs").attributes(target,"mode")=="file"
            local meta=require("json").encode{origin=origin,file=exists and target or nil,signature=sig,no_matches=true}
            require("utils.fs").write(dir.."/meta.json",meta)
            return {no_matches=true}
        end
        return {err=tostring(count)}
    end
    if not os.rename(tmp,target)then
        os.remove(tmp)
        return {err="无法保存 EPUB 样式缓存"}
    end
    local meta=require("json").encode{origin=origin,file=target,signature=sig}
    if not require("utils.fs").write(dir.."/meta.json",meta)then
        return {err="无法登记 EPUB 样式缓存"}
    end
    return {file=target,count=count}
end
return M
