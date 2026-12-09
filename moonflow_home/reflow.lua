local M={}
local Options=require("moonflow_home.options")
local _=require("moonflow_home.l10n")
local active={}

local markdown_css=[[
body { margin: 5%; line-height: 1.55; color: #202020; }
p { text-indent: 0; margin: 0.55em 0; orphans: 2; widows: 2; }
h1, h2, h3, h4, h5, h6 { text-align: left; page-break-after: avoid; line-height: 1.25; margin: 1em 0 0.4em; }
h1 { border-bottom: 1px solid #666; padding-bottom: 0.25em; }
ul, ol { margin: 0.45em 0; padding-left: 1.5em; } li { margin: 0.2em 0; }
blockquote { border-left: 0.2em solid #777; padding-left: 0.7em; margin: 0.6em 0; }
pre, code { font-family: monospace; } pre { white-space: pre-wrap; overflow-wrap: anywhere; word-wrap: break-word; word-break: break-all;
    background: #efefef; padding: 0.55em; border: 1px solid #aaa; font-size: 0.9em; }
table.md-table { table-layout: fixed; width: 100%; } th, td { overflow-wrap: anywhere; word-wrap: break-word; }
a { color: inherit; text-decoration: underline; }
]]

function M.capture(ui,identity)
    local found,Typeset=pcall(require,"features.typeset")
    local native=found and Typeset.css and Typeset.css() or ""
    local tweak=ui and ui.styletweak
    local custom=tweak and tweak.getCssText and tweak:getCssText() or ""
    if custom=="" and tweak and tweak.enabled~=false and tweak.book_style_tweak_enabled then
        custom=tweak.book_style_tweak or ""
    end
    -- Keep portable CSS in the package. Local/remote imports cannot
    -- be resolved in an independent reflow copy.
    local css=(native.."\n"..custom):gsub("@[Ii][Mm][Pp][Oo][Rr][Tt][^;]*;","")
    local mode,anchor=require("moonflow_home.reading_style").exportStyle(identity)
    return {css=css:find("%S") and css or nil,mode=mode,anchor=anchor}
end

local function markdownBook(text,opts)
    local Md=require("convert.md2html")
    local Text=require("utils.text")
    -- Parse once, then split only top-level headings. A heading inside a
    -- blockquote, list or code block stays with that block.
    local html=Md.toHtml(text):gsub("&([%a][%w]+);",function(entity)
        if entity=="amp" or entity=="lt" or entity=="gt" or entity=="quot" or entity=="apos"then return end
        local original="&"..entity..";"
        local decoded=Text.xmlDecode(original)
        if decoded~=original then return Text.xmlEscape(decoded)end
        return "&amp;"..entity..";"
    end)
    local title=opts.title
    if type(title)~="string" or title==""then
        title=(opts.source or ""):match("([^/\\]+)%.[^.]+$")or _("未命名")
    end
    local chapters={}
    local depth,start,heading,level=0,1,title,1
    local section_level
    local function add(finish)
        local body=html:sub(start,finish)
        if body:find("%S")then chapters[#chapters+1]={title=heading,html=body,depth=level}end
    end
    for offset,close,tag,tail,after in html:gmatch("()<(/?)([%w]+)([^>]*)>()")do
        if close=="/"then
            depth=math.max(0,depth-1)
        elseif tail:sub(-1)~="/" and tag~="br" and tag~="hr"then
            local rank=tag:match("^h([12])$")
            if depth==0 and rank then
                local stop=html:find("</"..tag..">",after,true)
                local name=stop and Text.xmlDecode(html:sub(after,stop-1):gsub("<[^>]*>",""))
                if name and name:find("%S")then
                    add(offset-1)
                    rank=tonumber(rank)
                    section_level=math.min(section_level or rank,rank)
                    start,heading,level=offset,name,rank-section_level+1
                end
            end
            depth=depth+1
        end
    end
    add(#html)
    if #chapters==0 then return nil,_("Markdown 没有可转换的正文")end
    return {title=title,author=opts.author,chapters=chapters},nil,Md.CSS.."\n"..markdown_css
end

local function isMarkdown(file)
    local ext=file:lower():match("%.([^.]+)$")
    return ext=="md" or ext=="markdown"
end

-- Extend Moon's writer as it builds the archive. There is no second ZIP pass,
-- and the style is shared by all chapters rather than copied into each one.
local function write(opts,css,progress,assets,body_attributes)
    local Html=require("convert.html2epub")
    if not css and not assets then return Html.write(opts,progress)end
    local Archiver=require("ffi/archiver")
    local factory=Archiver.Writer.new
    local archive
    function Archiver.Writer:new(...)
        local writer=factory(self,...)
        archive=writer
        local add=writer.addFileFromMemory
        function writer:addFileFromMemory(path,data,mtime)
            if path=="OEBPS/content.opf"then
                local manifest={}
                if css then
                    manifest[1]='<item id="moonflow-style" href="moonflow.css" media-type="text/css"/>'
                    if not add(self,"OEBPS/moonflow.css",css,mtime)then return nil end
                end
                for i,asset in ipairs(assets or {})do
                    local bytes
                    if asset.encoded then
                        bytes=require("mime").unb64(asset.encoded)
                    else
                        local file=io.open(asset.path,"rb")
                        if not file then return nil end
                        bytes=file:read(8*1024*1024+1)or ""
                        file:close()
                    end
                    if not bytes then return nil end
                    if #bytes>8*1024*1024 or not add(self,"OEBPS/"..asset.name,bytes,mtime)then return nil end
                    manifest[#manifest+1]=string.format('<item id="moonflow-img-%d" href="%s" media-type="%s"/>',i,asset.name,asset.type)
                end
                local count
                data,count=data:gsub("</manifest>",table.concat(manifest,"\n").."</manifest>",1)
                if count~=1 then return nil end
            elseif path:match("^OEBPS/chapter_%d+%.xhtml$")then
                if assets then
                    data=data:gsub('<html xmlns="http://www.w3.org/1999/xhtml"','<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"',1)
                    local head,tail=data:match("^(.-</head>)(.*)$")
                    if head then data=head:gsub("<style[^>]*>.-</style>","")..tail end
                    if body_attributes then
                        data=data:gsub("<body>",function()return "<body"..body_attributes..">"end,1)
                    end
                end
                if css then
                    local count
                    data,count=data:gsub("</head>",'<link rel="stylesheet" type="text/css" href="moonflow.css"/></head>',1)
                    if count~=1 then return nil end
                end
            end
            return add(self,path,data,mtime)
        end
        return writer
    end
    local ok,result,err=pcall(Html.write,opts,progress)
    Archiver.Writer.new=factory
    if not ok then
        if archive then pcall(archive.close,archive)end
        os.remove(opts.dest..".part")
        return nil,result
    end
    return result,err
end

function M.convert(converter,opts,config,progress)
    if config.archive then return require("moonflow_home.reflow_rich").repack(opts,config,progress)end
    if config.html then return require("moonflow_home.reflow_rich").fromHTML(opts,config,write,progress)end
    local text,err=opts.text
    if not text then
        local source=config.chapters=="markdown" and opts.source or opts.text_file or opts.source
        text,err=converter.read(source)
    end
    if not text then return {err=err or _("无法读取正文")}end
    local function chapters(done,total)progress(_("正在识别章节"),done,total)end
    local book,style
    if config.chapters=="markdown"then book,err,style=markdownBook(text,opts)
    elseif config.chapters=="auto"then book=converter.parse(text,opts,chapters)
    else book=require("moonflow_home.chapter_rules").parse(text,opts,config.chapters,chapters)end
    text,opts.text=nil,nil
    if not book then return {err=err}end
    if config.mode then
        local transform=require("moonflow_home.reading_style").transform
        for _,ch in ipairs(book.chapters)do
            local styled=transform("<body>"..ch.html.."</body>",config.mode,config.anchor)
            ch.html=styled:sub(7,-8)
        end
    end
    if opts.tail_html then
        local last=book.chapters[#book.chapters]
        last.html=last.html..opts.tail_html
    end
    local css=config.css
    if style then css=style.."\n"..(css or "")end
    local ok,write_error=write({dest=opts.dest,title=book.title,author=book.author,
        language=opts.language,identifier=opts.identifier,chapters=book.chapters},css,
        function(done,total)progress(_("正在写入 EPUB"),done,total)end)
    return ok and {} or {err=write_error or _("写入 EPUB 失败")}
end

local function build(converter,opts,config,callback,progress)
    local job=require("workers.job").run(function(report)
        local last_step,last_pct
        return M.convert(converter,opts,config,function(step,done,total)
            local percent=total>0 and math.floor(done*100/total) or 0
            if last_step~=step or last_pct~=percent then
                last_step,last_pct=step,percent
                report({step=step,done=done,total=total})
            end
        end)
    end,{name="moonflow.reflow",kind="medium",
        on_progress=progress and function(value)progress(value.step,value.done,value.total)end,
        on_done=function(result)callback(not result.err,result.err)end,
        on_failed=function(err)callback(nil,err)end,
    })
    return {cancel=function()job:cancel()end}
end

function M.markdownAvailable()
    local ok,module=pcall(require,"convert.md2html")
    return ok and type(module.toHtml)=="function"
end

function M.pickMarkdown(desktop)
    if not M.markdownAvailable()then
        return require("ui.themes.widgets.toast"):new{text=_("当前月读版本不支持 Markdown 转换")}:show()
    end
    require("ui.themes.widgets.path_picker"):new{select_file=true,filter=isMarkdown,
        on_select=function(file)
            local Paths=require("utils.paths")
            local dir=Paths.cacheDir().."/moonflow-markdown"
            local Toast=require("ui.themes.widgets.toast")
            if not Paths.ensureDir(dir)then return Toast:new{text=_("无法创建转换缓存")}:show()end
            local source=require("source.registry").resolve("local")
            if not source or not source.importBookAsync or (source.configured and not source:configured())then
                return Toast:new{text=_("请先配置月读本地书库")}:show()
            end
            local function failed(err)
                Toast:new{text=tostring(err or _("Markdown 转换失败")):match("^[^\r\n]+")}:show()
            end
            local name=file:match("([^/\\]+)%.[^.]+$")or "Markdown"
            local function tempFile()
                if Paths.tmpname then return Paths.tmpname(".epub")end
                return dir.."/"..Paths.slugFor(file)..".epub"
            end
            local ok,dest=pcall(tempFile)
            if not ok then return failed(dest)end
            local config=Options.get("reflow_embed_styles") and M.capture(nil)or {}
            config.chapters="markdown"
            require("workers.ui.task_dialog").start{
                key="moonflow-markdown\0"..file,kind="convert",title=name,cancellable=true,
                run=function(report,done)
                    local job=build(require("convert.text2epub"),{source=file,dest=dest,title=name},config,
                        function(ok,err)done({ok=ok,err=err})end,report)
                    return {cancel=function()
                        job.cancel()
                        os.remove(dest..".part")
                        os.remove(dest)
                    end}
                end,
                on_done=function(result)
                    if not result.ok then return failed(result.err)end
                    source:importBookAsync(dest,name..".epub",function(ok,err,path)
                        os.remove(dest)
                        if not ok then return failed(err)end
                        if desktop.closed or require("ui.exit_windows").exiting then return end
                        local book=path and require("book.books_db").get("local",path)
                        desktop:onEvent("shelf_changed")
                        if book and desktop.plugin then
                            require("desktop.open").book(desktop.plugin,book)
                        else
                            Toast:new{text=_("已导入月读书库")}:show()
                        end
                    end)
                end,
            }
        end,
    }:show()
end

function M.install()
    if M.installed then return end
    local TaskDialog=require("workers.ui.task_dialog")
    local originalStart=TaskDialog.start
    local converterInstalled
    local reflow
    local function richRun(ui,identity,config,report,done)
        local file=ui.document.file
        local Paths=require("utils.paths")
        local dir=Paths.bookWorkDir(identity.stable_id,identity.source_id).."/reflow"
        if not Paths.ensureDir(dir)then done({ok=false,err=_("无法创建转换缓存")});return end
        local dest=dir.."/book.epub"
        local book=identity.book or {}
        local job=build(nil,{source=file,dest=dest,title=book.title,author=book.authors},config,function(ok,err)
            if not ok then done({ok=false,err=err});return end
            local Derived=require("reader.session.derived_note")
            if Derived.purge then pcall(Derived.purge,dest)end
            local meta=require("json").encode{origin=file,file=dest}
            local written,why=require("utils.fs").write(dir.."/meta.json",meta)
            done({ok=not not written,file=written and dest or nil,err=why})
        end,report)
        return {cancel=function()job.cancel();os.remove(dest..".part")end}
    end
    function TaskDialog.start(spec)
        if type(spec.key)~="string" or spec.key:sub(1,7)~="reflow\0"then return originalStart(spec)end
        local reader=package.loaded["apps/reader/readerui"]
        local ui=reader and reader.instance
        local snapshot=require("reader.session").current()
        if not (ui and ui.document and snapshot and snapshot.identity)then return originalStart(spec)end
        local file,identity=ui.document.file,snapshot.identity
        if spec.key~="reflow\0"..identity.source_id.."\0"..identity.stable_id then return originalStart(spec)end
        local is_txt=file:lower():match("%.txt$")~=nil
        local ext=file:lower():match("%.([^./]+)$")
        local is_epub=ext=="epub"
        local is_html=ext=="html" or ext=="htm" or ext=="xhtml"
        local is_fb2=ext=="fb2"
        local rich=is_epub or is_html or is_fb2
        local markdown=isMarkdown(file)
        local embed,ask=Options.get("reflow_embed_styles"),is_txt and Options.get("reflow_ask_chapters")
        if markdown then
            if M.markdownAvailable()then ask=false else markdown=false end
        end
        local function start(rule,style,images,notes)
            if reader.instance~=ui or not ui.document or ui.document.file~=file then return end
            local config=style and style.value=="plugin" and M.capture(ui,identity) or {}
            if style then config.style=style.value;config.css=config.css or style.css end
            config.chapters=markdown and "markdown" or rule or "auto"
            if rich and style then
                config.archive,config.html,config.fb2=is_epub,is_html or is_fb2,is_fb2
                config.images,config.notes=images,notes
                spec.run=function(report,done)return richRun(ui,identity,config,report,done)end
                spec.restartable=false
                spec.cancellable=true
                return originalStart(spec)
            end
            if not config.css and not config.mode and config.chapters=="auto"then return originalStart(spec)end
            if not converterInstalled then
                local Converter=require("convert.text2epub")
                local originalBuild=Converter.build
                function Converter.build(opts,callback,progress)
                    local conversion=active[opts.dest]
                    if not conversion then return originalBuild(opts,callback,progress)end
                    return build(Converter,opts,conversion,callback,progress)
                end
                converterInstalled=true
            end
            local run=spec.run
            local dest=require("utils.paths").bookWorkDir(identity.stable_id,identity.source_id).."/reflow/book.epub"
            function spec.run(report,done)
                local function clear()if active[dest]==config then active[dest]=nil end end
                active[dest]=config
                local ok,child=pcall(run,report,function(result)clear();done(result)end)
                if not ok then clear();error(child,0)end
                return {cancel=function()
                    clear()
                    if child and child.cancel then child.cancel(child)end
                end}
            end
            return originalStart(spec)
        end
        local function withStyle(rule)
            local List=require("ui.themes.widgets.list")
            local styles=require("moonflow_home.reflow_rich").styles
            local choices,by_id={},{}
            if not rich then
                choices[1]={value="native",text=_("月读默认排版"),icon="article"}
                by_id.native=choices[1]
            end
            for _,style in ipairs(styles)do
                if style.value~="source" or is_html or is_fb2 then
                    choices[#choices+1]=style;by_id[style.value]=style
                end
            end
            List:new{title=_("EPUB 排版样式"),centered=true,items=choices,
                current=embed and "plugin" or (choices[1] and choices[1].value),
                on_select=function(value)
                    local style=by_id[value]
                    if not style then return end
                    if not rich then return start(rule,style)end
                    local contents={
                        {value="both",text=_("保留图片和脚注"),icon="collections_bookmark"},
                        {value="images",text=_("仅保留图片"),icon="image"},
                        {value="notes",text=_("仅保留脚注"),icon="sticky_note_2"},
                        {value="text",text=_("仅保留正文"),icon="article"},
                    }
                    List:new{title=_("EPUB 保留内容"),centered=true,items=contents,current="both",
                        on_select=function(kind)
                            start(rule,style,kind=="both"or kind=="images",kind=="both"or kind=="notes")
                        end}:show()
                end}:show()
        end
        if not ask then return withStyle("auto")end
        local choices={}
        for i,choice in ipairs(require("moonflow_home.chapter_rules").choices)do choices[i]=choice end
        if M.markdownAvailable()then
            choices[#choices+1]={value="markdown",text=_("Markdown 格式"),icon="markdown"}
        end
        require("ui.themes.widgets.list"):new{title=_("TXT 分章规则"),centered=true,items=choices,on_select=withStyle}:show()
    end
    -- Remove Moon's old warning for rich inputs while keeping its existing
    -- selection of cached/rebuild editions and opening the result.
    local ok,host=pcall(require,"features.reflow")
    if ok and type(host.show)=="function" then
        reflow=host.show
        function host.show(ui,...)
            local file=ui and ui.document and ui.document.file or ""
            local ext=file:lower():match("%.([^./]+)$")
            if ext~="epub" and ext~="html" and ext~="htm" and ext~="xhtml" and ext~="fb2" then return reflow(ui,...)end
            local Confirm=require("ui.themes.widgets.confirm")
            local new=Confirm.new
            local gettext=require("gettext")
            local warning=gettext("只保留文字并重新识别章节，图片、脚注和原排版会丢失；排版版另存，原书保留不变。继续？")
            local resume=gettext("检测到上次未完成的排版，将从断点继续。图片、脚注和原排版仍会丢失；排版版另存，原书保留不变。")
            local function withoutLegacyWarning(callback,...)
                function Confirm:new(opts)
                    local message=opts.text or ""
                    if message:find(warning,1,true)==1 or message:find(resume,1,true)==1 then
                        return {show=function()opts.ok_callback()end}
                    end
                    return new(self,opts)
                end
                local result={pcall(callback,...)}
                Confirm.new=new
                if not result[1]then error(result[2],0)end
                return unpack(result,2)
            end
            local Sheet=require("ui.themes.widgets.sheet")
            local oldSheet=Sheet.new
            function Sheet:new(opts)
                if opts.title==gettext("转为 EPUB") or opts.title==gettext("优化排版") then
                    local item=opts.items and opts.items[2]
                    if item and item.callback then
                        local callback=item.callback
                        item.callback=function(...)return withoutLegacyWarning(callback,...)end
                    end
                end
                return oldSheet(self,opts)
            end
            local success,result=pcall(withoutLegacyWarning,reflow,ui,...)
            Sheet.new=oldSheet
            if not success then error(result,0)end
            return result
        end
    end
    M.installed=true
end

return M
