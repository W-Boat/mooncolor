local M={}
local _=require("moonflow_home.l10n")

M.styles={
    {value="plain",text=_("简洁正文"),icon="article",css="body{line-height:1.65}p{margin:.45em 0}h1,h2,h3{break-after:avoid}"},
    {value="paper",text=_("墨水屏纸本"),icon="menu_book",css=[[
body{margin:5%;color:#222;line-height:1.7}p{text-indent:2em;orphans:2;widows:2}
h1,h2,h3{break-after:avoid;line-height:1.3}h1{border-bottom:1px solid #666;padding-bottom:.3em}
blockquote{border-left:2px solid #777;padding-left:.8em}
img,svg{max-width:100%;height:auto}
]]},
    {value="compact",text=_("紧凑阅读"),icon="density_small",css=[[
body{margin:3%;line-height:1.45}p{margin:.25em 0;text-indent:1.5em}
h1,h2,h3{break-after:avoid;margin:.8em 0 .35em}img,svg{max-width:100%;height:auto}
]]},
    {value="plugin",text=_("月读与 Moonflow 当前样式"),icon="palette"},
    {value="source",text=_("保留源排版"),icon="format_paint"},
}

local function isHtml(path)
    local ext=path:lower():match("%.([%a%d]+)$")
    return ext=="xhtml" or ext=="html" or ext=="htm"
end

local function attr(tag,name)
    return tag:match("%s"..name.."%s*=%s*\"([^\"]*)\"")
        or tag:match("%s"..name.."%s*=%s*'([^']*)'")
end

local function relative(path)
    return type(path)=="string" and path~="" and not path:find("[\\:%?%z]") and path:sub(1,1)~="/"
        and not ("/"..path.."/"):find("/../",1,true)
end

local void={br=true,hr=true,img=true,input=true,meta=true,link=true,wbr=true}
local semantic={footnote=true,endnote=true,footnotes=true,endnotes=true,noteref=true,backlink=true}
local function tagName(tag)return tag:lower():match("[^:]+$")end
local function dropElements(xml,drop)
    local result,depth,skip,last={},0,nil,1
    for first,slash,tag,attrs,after in xml:gmatch("()<(/?)([%w:_%-]+)([^<>]*)>()")do
        tag=tagName(tag)
        if slash=="/" then
            if not void[tag] then
                if skip and depth==skip then last,skip=after,nil end
                depth=math.max(0,depth-1)
            end
        else
            local empty=attrs:sub(-1)=="/" or void[tag]
            if not empty then depth=depth+1 end
            if not skip and drop(tag,attrs) then
                result[#result+1]=xml:sub(last,first-1)
                if empty then last=after else skip=depth end
            end
        end
    end
    if #result==0 then return xml end
    if not skip then result[#result+1]=xml:sub(last)end
    return table.concat(result)
end

local function note(_,attrs)
    local epub=attr(attrs,"epub:type")or ""
    for token in epub:gmatch("%S+")do if semantic[token]then return true end end
    local role=attr(attrs,"role")or ""
    if role=="doc-footnote" or role=="doc-endnote" or role=="doc-noteref" or role=="doc-backlink"then return true end
    for token in (attr(attrs,"class")or ""):lower():gmatch("%S+")do
        if semantic[token]then return true end
    end
end

local function artwork(tag)
    return tag=="img" or tag=="image" or tag=="picture" or tag=="svg"
end

function M.content(xml,config)
    if config.style~="source" then
        xml=dropElements(xml,function(tag,attrs)
            local rel=tag=="link" and attr(attrs,"rel")
            return tag=="style" or rel and (" "..rel:lower().." "):find(" stylesheet ",1,true)
        end)
        xml=xml:gsub("%s+[sS][tT][yY][lL][eE]%s*=%s*\"[^\"]*\"","")
            :gsub("%s+[sS][tT][yY][lL][eE]%s*=%s*'[^']*'","")
    end
    if not config.images then
        xml=dropElements(xml,artwork)
    end
    if not config.notes then
        xml=dropElements(xml,note)
    end
    if config.mode then
        local transform=require("moonflow_home.reading_style").transform
        if config.html then xml=transform("<body>"..xml.."</body>",config.mode,config.anchor):sub(7,-8)
        else xml=transform(xml,config.mode,config.anchor)end
    end
    return xml
end

function M.inline(css)
    return '<style type="text/css">\n'..(css or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;")..'\n</style>'
end

function M.fromHTML(opts,config,write,progress)
    local Text=require("utils.text")
    local file,err=io.open(opts.source,"rb")
    if not file then return {err=err}end
    local html=file:read(12*1024*1024+1)or ""
    file:close()
    if #html>12*1024*1024 then return {err=_("源网页超出转换大小限制")}end
    html=html:gsub("^\239\187\191","")
    local head=html:match("<[hH][eE][aA][dD][^>]*>(.-)</[hH][eE][aA][dD]%s*>") or ""
    local body_tag,body=html:match("(<[bB][oO][dD][yY]%f[%s>][^>]*>)(.-)</[bB][oO][dD][yY]%s*>")
    body=body or html
    local binaries
    if config.fb2 then
        binaries={}
        local bodies={}
        for opening,content in html:gmatch("(<body%f[%s>][^>]*>)(.-)</body%s*>")do
            local name=attr(opening,"name")
            local notes=name=="notes" or name=="comments"
            if not notes or config.notes then
                content=content:gsub("<section%f[%s>]",notes and '<div epub:type="footnote"'or "<div")
                    :gsub("</section%s*>","</div>"):gsub("<title[^>]*>(.-)</title%s*>",function(title)
                        return "<h2>"..title:gsub("</?p%s*>"," ").."</h2>"
                    end)
                    :gsub("<empty%-line[^>]*>","<br/>"):gsub("<(/?)emphasis%f[%s>]","<%1em")
                    :gsub("<a%f[%s>][^>]*>",function(tag)
                        local href=attr(tag,"l:href")or attr(tag,"xlink:href")or ""
                        return '<a href="'..Text.xmlEscape(Text.xmlDecode(href))..'"'
                            .. (attr(tag,"type")=="note"and ' epub:type="noteref"'or "")..'>'
                    end)
                bodies[#bodies+1]=content
            end
        end
        body=table.concat(bodies,"\n")
        if config.images then
            for tag,encoded in html:gmatch("(<binary%f[%s>][^>]*>)(.-)</binary%s*>")do
                local id,media=attr(tag,"id"),attr(tag,"content%-type")
                local ext=({["image/png"]="png",["image/jpeg"]="jpg",["image/gif"]="gif",["image/webp"]="webp"})[media]
                if id and ext and #encoded<=3*1024*1024 then binaries[id]={encoded=encoded,ext=ext,type=media}end
            end
            body=body:gsub("<image%f[%s>][^>]*>",function(tag)
                local href=attr(tag,"l:href")or attr(tag,"xlink:href")or ""
                return '<img src="'..Text.xmlEscape(Text.xmlDecode(href))..'" alt=""/>'
            end)
        end
        if body==""then return {err=_("未找到可转换的 FB2 正文")}end
    end
    body=dropElements(body,function(tag)return tag=="script" or tag=="iframe"end)
    local css=config.css or ""
    if config.style=="source" then
        for part in head:gmatch("<style[^>]*>(.-)</style%s*>")do
            css=css.."\n"..part:gsub("@[Ii][Mm][Pp][Oo][Rr][Tt][^;]*;","")
        end
    end
    local assets,by_file={},{}
    local parent=opts.source:match("^(.*)[/\\]")or "."
    local lfs=require("libs/libkoreader-lfs")
    local function assetPath(src)
        if not relative(src)then return end
        local at=parent
        for part in src:gmatch("[^/]+")do
            at=at.."/"..part
            if lfs.symlinkattributes and lfs.symlinkattributes(at,"mode")=="link"then return end
        end
        return at
    end
    if config.style=="source" then
        for tag in head:gmatch("<link%f[%s>][^>]*>")do
            local href=attr(tag,"href")
            local path=href and href:lower():match("%.css$") and assetPath(href)
            if path and tag:lower():match("rel%s*=%s*['\"]stylesheet") then
                local css_file=io.open(path,"rb")
                if css_file then
                    local part=css_file:read(128*1024+1)or ""
                    css_file:close()
                    if #part<=128*1024 then css=css.."\n"..part:gsub("@[Ii][Mm][Pp][Oo][Rr][Tt][^;]*;","")end
                end
            end
        end
    end
    local mime={png="image/png",jpg="image/jpeg",jpeg="image/jpeg",gif="image/gif",webp="image/webp",svg="image/svg+xml"}
    if config.images then
        body=body:gsub("<img%f[%s>][^>]*>",function(tag)
            local src=attr(tag,"src")
            if not src then return ""end
            src=Text.xmlDecode(src):gsub("%%(%x%x)",function(hex)return string.char(tonumber(hex,16))end)
            local blob=binaries and src:sub(1,1)=="#" and binaries[src:sub(2)]
            local ext=blob and blob.ext or src:lower():match("%.([%a]+)$")
            local path=ext and mime[ext] and assetPath(src)
            if not (blob or path)then return ""end
            local asset=by_file[src]
            if not asset then
                if #assets>=100 then return ""end
                if not blob then
                    local bytes=lfs.attributes(path,"size")
                    if not bytes or bytes<1 or bytes>8*1024*1024 then return ""end
                end
                asset={path=not blob and path or nil,encoded=blob and blob.encoded or nil,
                    name="media/image-"..(#assets+1).."."..ext,type=mime[ext]}
                assets[#assets+1],by_file[src]=asset,asset
            end
            local alt=attr(tag,"alt")or ""
            return '<img src="'..asset.name..'" alt="'..Text.xmlEscape(Text.xmlDecode(alt))..'"/>'
        end)
    end
    -- HTML commonly uses void elements; the EPUB writer emits XHTML.
    body=body:gsub("<([%a]+)([^<>]-)>",function(tag,attrs)
        if (tag=="br" or tag=="hr" or tag=="img" or tag=="input" or tag=="wbr") and attrs:sub(-1)~="/" then
            return "<"..tag..attrs.."/>"
        end
    end)
    body=M.content(body,config)
    body=body:gsub("(&[%a][%w]*;)",function(entity)
        if entity=="&amp;" or entity=="&lt;" or entity=="&gt;" or entity=="&quot;" or entity=="&apos;"then return entity end
        local decoded=Text.xmlDecode(entity)
        return Text.xmlEscape(decoded)
    end)
    local title=opts.title or opts.source:match("([^/\\]+)%.[^.]+$") or _("正文")
    local body_attributes
    if config.style=="source" and body_tag then
        local fields={}
        for _,key in ipairs{"id","class","dir","style"}do
            local value=attr(body_tag,key)
            if value then fields[#fields+1]=" "..key..'="'..Text.xmlEscape(Text.xmlDecode(value))..'"' end
        end
        body_attributes=table.concat(fields)
    end
    local chapters={{title=title,html=body}}
    local ok,write_err=write({dest=opts.dest,title=title,author=opts.author,language=opts.language,
        identifier=opts.identifier,chapters=chapters},css~="" and css or nil,function(done,total)
        progress(_("正在写入 EPUB"),done,total)
    end,assets,body_attributes)
    return ok and {} or {err=write_err or _("写入 EPUB 失败")}
end

function M.repack(opts,config,progress)
    local Archive=require("ffi/archiver")
    local input,output=Archive.Reader:new(),Archive.Writer:new()
    local tmp=opts.dest..".part"
    local ok,err=pcall(function()
        assert(input:open(opts.source),input.err)
        assert(output:open(tmp,"epub"),output.err)
        local stamp=os.time()
        output:setZipCompression("store")
        assert(output:addFileFromMemory("mimetype","application/epub+zip",stamp),output.err)
        output:setZipCompression("deflate")
        local seen,total,count={},0,0
        local function imagePath(path)
            local ext=path:lower():match("%.([%a%d]+)$")
            return ext=="png" or ext=="jpg" or ext=="jpeg" or ext=="gif" or ext=="webp" or ext=="svg"
                or ext=="avif" or ext=="bmp" or ext=="tif" or ext=="tiff" or ext=="jxl"
        end
        local function cleanManifest(data)
            local ids={}
            data=data:gsub("<item%f[%s>][^>]*>",function(item)
                local media=attr(item,"media%-type") or ""
                local href=attr(item,"href")or ""
                if media:match("^image/") and imagePath(href:lower():gsub("%%(%x%x)",function(hex)
                    return string.char(tonumber(hex,16))
                end))then
                    local id=attr(item,"id")
                    if id then ids[id]=true end
                    return ""
                end
                return item
            end)
            data=data:gsub("<meta%f[%s>][^>]*>",function(meta)
                return attr(meta,"name")=="cover" and ids[attr(meta,"content")] and "" or meta
            end)
            return (data:gsub("<itemref%f[%s>][^>]*>",function(item)
                return ids[attr(item,"idref")] and "" or item
            end))
        end
        for item in input:iterate()do
            local path,size=item.path,tonumber(item.size)
            count=count+1
            assert(count<=12000 and size and size>=0 and size<=32*1024*1024,"EPUB 条目超出大小限制")
            total=total+size
            assert(total<=256*1024*1024,"EPUB 解压体积超出大小限制")
            assert(not seen[path] and relative(path),"EPUB 路径无效")
            seen[path]=true
            if item.mode=="file" and path~="mimetype" and (config.images or not imagePath(path))then
                local data=size==0 and "" or assert(input:extractToMemory(path),input.err)
                if isHtml(path)then
                    assert(not data:find("\0",1,true),"EPUB 正文编码暂不支持")
                    data=M.content(data,config)
                    if config.css then
                        data=data:gsub("</[hH][eE][aA][dD]%s*>",function(tag)return M.inline(config.css)..tag end,1)
                    end
                elseif not config.images and path:lower():match("%.opf$")then
                    data=cleanManifest(data)
                end
                assert(output:addFileFromMemory(path,data,stamp),output.err)
            end
            if count%16==0 then progress(_("正在写入 EPUB"),count,0)end
        end
        assert(not input.err,input.err)
        assert(seen["META-INF/container.xml"],"EPUB 缺少容器清单")
    end)
    input:close()
    output:close()
    if ok then ok,err=os.rename(tmp,opts.dest)end
    if not ok then os.remove(tmp);return {err=tostring(err or "无法写入 EPUB")}end
    return {}
end

return M
