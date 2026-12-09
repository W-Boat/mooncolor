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
local function write(opts,css,progress)
    local Html=require("convert.html2epub")
    if not css then return Html.write(opts,progress)end
    local Archiver=require("ffi/archiver")
    local factory=Archiver.Writer.new
    local archive
    function Archiver.Writer:new(...)
        local writer=factory(self,...)
        archive=writer
        local add=writer.addFileFromMemory
        function writer:addFileFromMemory(path,data,mtime)
            if path=="OEBPS/content.opf"then
                local manifest='<item id="moonflow-style" href="moonflow.css" media-type="text/css"/>'
                local count
                data,count=data:gsub("</manifest>",manifest.."</manifest>",1)
                if count~=1 or not add(self,"OEBPS/moonflow.css",css,mtime)then return nil end
            elseif path:match("^OEBPS/chapter_%d+%.xhtml$")then
                local count
                data,count=data:gsub("</head>",'<link rel="stylesheet" type="text/css" href="moonflow.css"/></head>',1)
                if count~=1 then return nil end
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
    function TaskDialog.start(spec)
        if type(spec.key)~="string" or spec.key:sub(1,7)~="reflow\0"then return originalStart(spec)end
        local reader=package.loaded["apps/reader/readerui"]
        local ui=reader and reader.instance
        local snapshot=require("reader.session").current()
        if not (ui and ui.document and snapshot and snapshot.identity)then return originalStart(spec)end
        local file,identity=ui.document.file,snapshot.identity
        if spec.key~="reflow\0"..identity.source_id.."\0"..identity.stable_id then return originalStart(spec)end
        local is_txt=file:lower():match("%.txt$")~=nil
        local markdown=isMarkdown(file)
        local embed,ask=Options.get("reflow_embed_styles"),is_txt and Options.get("reflow_ask_chapters")
        if markdown then
            if M.markdownAvailable()then ask=false else markdown=false end
        end
        if not embed and not ask and not markdown then return originalStart(spec)end
        local function start(rule)
            if reader.instance~=ui or not ui.document or ui.document.file~=file then return end
            local config=embed and M.capture(ui,identity)or {}
            config.chapters=markdown and "markdown" or rule or "auto"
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
        if not ask then return start("auto")end
        local choices={}
        for i,choice in ipairs(require("moonflow_home.chapter_rules").choices)do choices[i]=choice end
        if M.markdownAvailable()then
            choices[#choices+1]={value="markdown",text=_("Markdown 格式"),icon="markdown"}
        end
        require("ui.themes.widgets.list"):new{title=_("TXT 分章规则"),centered=true,items=choices,on_select=start}:show()
    end
    M.installed=true
end

return M
