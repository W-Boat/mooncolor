local M={}
local Custom=require("moonflow_home.style_presets")
local VERSION="-v2"
local MAX_CHAPTER=768*1024
local DIR="moonflow-reading-style"
local presets={
    {id="marked",title="网文卡片",summary="系统、任务、聊天和作者附言",sample="【系统提示】获得一枚铜钥匙。\n【聊天】阿青：我在楼下。"},
    {id="quotes",title="对白与卡片",summary="独立引号对白及显式网文标记",sample="“雨停了，我们走吧。”\n【任务】寻找北门。"},
    {id="dialogue",title="对白与聊天",summary="聊天标记或独立引号对白",sample="【聊天】阿青：我在楼下。\n「你听见了吗？」"},
    {id="spoken",title="书页对白",summary="独立对白使用细线，段内对白使用浅色衬底",sample="“我们走吧。”\n窗外的风停了。她说：「等我一下。」"},
    {id="system",title="系统与任务",summary="系统通知、属性与任务提示",sample="〖叮！获得铜钥匙〗\n【属性面板】体力：12"},
    {id="notes",title="附言与弹幕",summary="作者附言、论坛楼层和弹幕",sample="【作者有话说】明天见。\n【论坛】三楼：我也注意到了。"},
}
local formats={
    {"【系统提示】","notice"},{"〖系统提示〗","notice"},{"[系统提示]","notice"},
    {"【系统】","notice"},{"〖叮","notice"},{"【任务】","notice"},{"【属性面板】","notice"},
    {"【作者有话说】","note"},{"【弹幕】","note"},{"〖弹幕〗","note"},{"【论坛】","note"},
    {"【聊天】","dialogue"},{"【群聊】","dialogue"},
}
local function known(mode)
    for _,preset in ipairs(presets)do if preset.id==mode then return preset end end
    return Custom.get(mode)
end
local css={
    notice="border-left: 0.2em solid #525252; background-color: #eee; color: #171717; padding: 0.35em 0.5em; text-indent: 0;",
    note="border-top: 1px solid #777; color: #202020; background-color: #f5f5f5; padding: 0.3em 0.45em; text-indent: 0;",
    dialogue="border: 1px solid #777; color: #171717; background-color: #f5f5f5; padding: 0.3em 0.45em; text-indent: 0;",
    quote="border-left: 1px solid #777; padding-left: 0.6em; text-indent: 0;",
    spoken="border-left: 1px solid #73798a; background-color: #eef1f4; color: #1e2630; padding: 0.24em 0.6em; text-indent: 0;",
}
local function toast(text)
    require("ui.themes.widgets.toast"):new{text=text}:show()
end
local function current()
    local Session=package.loaded["reader.session"]
    return Session and Session.current and Session.current()
end
local function identityKey(identity)
    local source=tostring(identity.source_id)
    return #source..":"..source..tostring(identity.stable_id)
end
local function styleKey(identity)
    if not identity or identity.source_id==nil or identity.stable_id==nil then return end
    return identityKey(identity)
end
local function settings()
    return require("utils.settings").getSource("ext.moonflow")
end
local function get(identity)
    local map=settings().reading_styles
    local key=styleKey(identity)
    return key and type(map)=="table" and map[key] or nil
end
function M.exportStyle(identity)
    local mode=get(identity)
    local preset=mode and known(mode)
    if not preset then return end
    local anchor=Custom.anchor(styleKey(identity),preset)
    return preset.css and preset or mode,anchor
end
local function set(identity,mode)
    local s=settings()
    local key=styleKey(identity)
    if not key or get(identity)==mode then return end
    s.reading_styles=type(s.reading_styles)=="table"and s.reading_styles or {}
    s.reading_styles[key]=mode
    require("utils.settings").saveSource("ext.moonflow")
end
local function quotation(value)
    return value:match("^“.+”$") or value:match("^「.+」$") or value:match("^『.+』$")
end
function M.classify(line,mode,anchor)
    if type(mode)=="table" then
        local value=Custom.normalized(line)
        if anchor and value:sub(1,#anchor)==anchor then return mode.layout end
        for _,prefix in ipairs(mode.prefixes)do
            if value:sub(1,#prefix)==prefix then return mode.layout end
        end
        if mode.quotation and quotation(value) then return mode.layout end
        return
    end
    local value=line:match("^%s*(.-)%s*$")
    value=value:gsub("^　","")
    if mode=="spoken" and (quotation(value) or value:match('^".+"$') or value:match('^«.+»$')) then return "spoken" end
    for _,format in ipairs(formats)do
        if value:sub(1,#format[1])==format[1]then
            local kind=format[2]
            if mode=="marked" or mode=="quotes" or (mode=="system"and kind=="notice")
                    or (mode=="notes"and kind=="note") or (mode=="dialogue"and kind=="dialogue")then
                return kind
            end
            return
        end
    end
    if (mode=="quotes"or mode=="dialogue") and quotation(value)then
        return "quote"
    end
end
local inline={a=true,em=true,strong=true,b=true,i=true,span=true,u=true,s=true,small=true,sub=true,sup=true,br=true}
local markupStyles={marked=true,quotes=true,dialogue=true,spoken=true,system=true,notes=true}
local blocks={p="[pP]",div="[dD][iI][vV]",blockquote="[bB][lL][oO][cC][kK][qQ][uU][oO][tT][eE]"}
local function inlineText(line)
    local valid=true
    local text=line:gsub("<(/?[%a]+)[^<>]*>",function(tag)
        local name=tag:gsub("^/", ""):lower()
        if not inline[name] then valid=false end
        return name=="br" and " " or ""
    end)
    if valid and not text:find("[<>]") then return text end
end
local function withStyle(open,style)
    local pos=open:find("%s")
    while pos do
        local _,nameEnd,name=open:find("^%s+([%w_:%-%.]+)",pos)
        if not name then break end
        local _,eq=open:find("^%s*=%s*",nameEnd+1)
        if eq then
            local quote=open:sub(eq+1,eq+1)
            if quote~='"' and quote~="'" then return end
            local finish=open:find(quote,eq+2,true)
            if not finish then return end
            if name:lower()=="style" then
                return open:sub(1,finish-1).."; "..style..open:sub(finish)
            end
            pos=finish+1
        else
            pos=nameEnd+1
        end
    end
    return open:sub(1,-2)..' style="'..style..'">'
end
function M.transform(html,mode,anchor,keepChapterCoordinates)
    local custom=type(mode)=="table" and mode or Custom.get(mode)
    if not custom and not markupStyles[mode] then return html,0 end
    local rich=custom or mode=="spoken"
    local decode=rich and require("utils.text").xmlDecode
    local dialogue=mode=="spoken" and not keepChapterCoordinates and require("moonflow_home.dialogue_markup")
    local body_a,body_b=html:find("<[bB][oO][dD][yY]%f[%s>][^>]*>")
    if not body_a then return html,0 end
    local end_a
    for ending in html:gmatch("()</[bB][oO][dD][yY]%s*>")do end_a=ending end
    if not end_a then return html,0 end
    local count=0
    local pos=body_b+1
    local chunks={html:sub(1,body_b)}
    local lower
    while pos<end_a do
        local lt=html:find("<",pos,true)
        if not lt or lt>=end_a then break end
        local tail=html:sub(lt,lt+12)
        local tag=tail:match("^<([%a]+)")
        tag=tag and tag:lower()
        local raw_end
        if tail:sub(1,4)=="<!--"then
            local _,last=html:find("-->",lt+4,true)
            raw_end=last or end_a-1
        elseif tag=="script" or tag=="style" or tag=="textarea" or tag=="pre"then
            lower=lower or html:lower()
            local _,last=lower:find("</"..tag.."%s*>",lt)
            raw_end=last or end_a-1
        end
        if raw_end then
            raw_end=math.min(raw_end,end_a-1)
            chunks[#chunks+1]=html:sub(pos,raw_end)
            pos=raw_end+1
        else
            local start,last,open,line,close=html:find("^(<[pP]%f[%s>][^<>]*>)([^<>]+)(</[pP]%s*>)",lt)
            local content=line
            local block=rich and blocks[tag]
            if block and not start then
                local _,opening,actual=html:find("^(<"..block.."%f[%s>][^<>]*>)",lt)
                local finish,closed
                local fragment
                if opening then
                    fragment=html:sub(opening+1,math.min(end_a-1,opening+16384))
                    finish,closed=fragment:find("</"..block.."%s*>")
                end
                if finish then
                    local inner=fragment:sub(1,finish-1)
                    content=inlineText(inner)
                    if content then start,last,open,line,close=lt,opening+closed,actual,inner,fragment:sub(finish,closed) end
                end
            end
            if open then
                local attrs=open:gsub('"[^"]*"',""):gsub("'[^']*'","")
                if attrs:find([=[["']]=]) or (not rich and attrs:lower():match("%sstyle%s*=")) then start=nil end
            end
            if start==lt then
                local kind=M.classify(rich and decode(content) or line,custom or mode,anchor)
                chunks[#chunks+1]=html:sub(pos,lt-1)
                if kind then
                    local style=custom and custom.css or css[kind]
                    local styled=withStyle(open,style)
                    if styled then
                        open=mode=="spoken" and styled:sub(1,-2)..' data-moonflow-dialogue="1">' or styled
                        count=count+1
                    end
                end
                if dialogue then
                    local marked,n=dialogue.inline(line)
                    if n>0 then line=marked;count=count+n end
                end
                chunks[#chunks+1]=open..line..close
                pos=last+1
            else
                -- A nonmatching tag may have quoted attribute values.
                local at=lt+1
                local quote
                while at<end_a do
                    local char=html:sub(at,at)
                    if quote then
                        if char==quote then quote=nil end
                    elseif char==">"then break
                    elseif char=='"' or char=="'"then quote=char end
                    at=at+1
                end
                chunks[#chunks+1]=html:sub(pos,at<end_a and at or end_a-1)
                pos=at+1
            end
        end
    end
    if count==0 then return html,0 end
    chunks[#chunks+1]=html:sub(math.min(pos,end_a))
    return table.concat(chunks),count
end
local function copyPath(origin,mode,revision)
    local base,chapter=origin:match("^(.*)/(%d+)%.html$")
    if not base then return end
    -- Sibling output retains the original base URL for local resources.
    return base.."/"..chapter.."."..DIR..VERSION.."-"..mode..(revision and "-r"..revision or "")..".html"
end
local empty_cache={}
function M.generate(origin,mode,identity)
    local preset=known(mode)
    if not preset then return end
    local anchor,serial=Custom.anchor(identity and styleKey(identity),preset)
    if mode=="spoken" then serial=2 end
    local target=copyPath(origin,mode,serial)
    if not target then return end
    local lfs=require("libs/libkoreader-lfs")
    local stat=lfs.attributes(origin)
    if not stat or stat.mode~="file" or stat.size>MAX_CHAPTER then return end
    local signature=tostring(stat.modification)..":"..stat.size
    local target_stat=lfs.attributes(target)
    if target_stat and target_stat.mode=="file" and target_stat.modification>=stat.modification then return target end
    if empty_cache[target]==signature then return end
    local input=io.open(origin,"rb")
    if not input then return end
    local html=input:read(MAX_CHAPTER+1)
    input:close()
    if not html or #html>MAX_CHAPTER or html:sub(1,16)=="<!--moon:temp-->"then return end
    -- Moon mirrors chapter annotations by their original DOM coordinate.
    local styled,count=M.transform(html,preset.css and preset or mode,anchor,true)
    if count==0 then
        local entries=0
        for _ in pairs(empty_cache)do entries=entries+1 end
        if entries>=48 then empty_cache={}end
        empty_cache[target]=signature
        return
    end
    local tmp=target..".part"
    local output=io.open(tmp,"wb")
    if not output then return end
    local written=output:write(styled)
    local closed=output:close()
    if not written or not closed or not os.rename(tmp,target)then os.remove(tmp);return end
    return target
end
local function originalFor(path)
    local base=DIR:gsub("-","%%-")
    return (path:gsub("(%d+)%."..base.."%-v%d+%-[%w%-]+%.html$","%1.html"))
end
local registerDerived
local layoutTarget, createFromAI
function M.attach(assign)
    local Ext=require("utils.extension")
    local Paths=require("utils.paths")
    if not (Ext.POINTS and Ext.POINTS["reader.chapter_variant"] and Ext.POINTS["note.chapter_variants"]
        and Paths.chapterOrigin and Ext.call)then return end
    local original=Paths.chapterOrigin
    assign(Paths,"chapterOrigin",function(path)return original(originalFor(path))end)
    local call=Ext.call
    assign(Ext,"call",function(point,...)
        local result=call(point,...)
        if point~="reader.chapter_variant"then return result end
        local identity,_,origin=...
        if result and result~=origin then return result end
        local mode=get(identity)
        if not mode then return result end
        local ok,styled=pcall(M.generate,origin,mode,identity)
        return ok and styled or result
    end)
    Ext.add("note.chapter_variants",function(identity,origin)
        local paths={}
        for _,preset in ipairs(presets)do
            local path=copyPath(origin,preset.id)
            if path then paths[#paths+1]=path end
            if preset.id=="spoken" then
                path=copyPath(origin,preset.id,2)
                if path then paths[#paths+1]=path end
            end
        end
        for _,preset in ipairs(Custom.list())do
            local _,serial=Custom.anchor(styleKey(identity),preset)
            local path=copyPath(origin,preset.id,serial)
            if path then paths[#paths+1]=path end
        end
        local base,chapter=origin:match("^(.*)/(%d+)%.html$")
        if base then
            for _,mode in ipairs{"marked","quotes"}do
                paths[#paths+1]=base.."/"..chapter.."."..DIR.."-v1-"..mode..".html"
            end
        end
        return paths
    end)
    if Ext.POINTS["note.derived_dirs"]then
        local registered={}
        registerDerived=function(id)
            if registered[id]then return end
            Ext.add("note.derived_dirs",DIR.."-"..id)
            registered[id]=true
        end
        for _,preset in ipairs(presets)do registerDerived(preset.id)end
        for _,preset in ipairs(Custom.list())do registerDerived(preset.id)end
    end
    if Ext.POINTS["highlight.buttons"]then
        Ext.add("highlight.buttons",{key="moonflow_style_preset",factory=function(highlight)
            return {text="AI 正文样式",
                show_in_highlight_dialog_func=function()
                    local selected=highlight.selected_text
                    local ui=highlight.ui
                    local session=current()
                    local identity=session and session.identity
                    local file=ui and ui.document and ui.document.file
                    return ui and selected and type(selected.text)=="string" and selected.text~="" and ui.rolling
                        and styleKey(identity) and type(file)=="string"
                        and ((identity.source and identity.source.type=="chapter") or file:lower():match("%.epub$"))
                end,
                callback=function()
                    local ui,selected=highlight.ui,highlight.selected_text
                    local target=layoutTarget(ui)
                    if not target or not selected then toast("请打开原书或原章后再套用样式");return end
                    local ok,value=pcall(function()return require("reader.context").selection(ui,selected).paragraph end)
                    local excerpt=ok and Custom.excerpt(value) or Custom.excerpt(selected.text)
                    if not excerpt then return end
                    if highlight.onClose then highlight:onClose() end
                    createFromAI(nil,excerpt,target)
                end}
        end})
    end
    M.chapter_available=true
end
function M.checkDeletedEdition(ui)
    local path=ui and ui.document and ui.document.file
    local mode=type(path)=="string" and path:match("/"..DIR:gsub("-","%%-").."%-(custom%d+)/book%.epub$")
    if not mode or Custom.get(mode) or not ui.switchDocument then return end
    require("ui/uimanager"):nextTick(function()
        if ui.document and ui.document.file==path and not ui.tearing_down then
            local target=layoutTarget(ui)
            if target then target.apply(ui,target.snapshot,nil)end
        end
    end)
end
local function escape(value)
    return (value:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"))
end
function M.preview(ui,mode,sample,opts)
    local text=sample or require("reader.context").visibleText(ui)
    if not text or text==""then toast("当前页没有可用正文");return end
    local parts={}
    local matched=false
    for line in text:gmatch("[^\r\n]+")do
        local kind=M.classify(line,mode,opts and opts.anchor)
        if kind then matched=true end
        local style=type(mode)=="table" and mode.css or css[kind]
        local content=escape(line)
        if mode=="spoken" then
            local wrapped,n=require("moonflow_home.dialogue_markup").wrap(content)
            content,matched=wrapped,matched or n>0
        end
        parts[#parts+1]=kind and ('<p style="'..style..'">'..content..'</p>') or ("<p>"..content.."</p>")
    end
    local Viewer=require("ui.themes.widgets.text_viewer")
    local title=opts and opts.title or (matched and "当前页样式预览" or "当前页 · 未命中样式规则")
    local save=opts and opts.save
    if not Viewer.setContent then
        local Modal=require("ui.themes.widgets.modal")
        local Theme=require("ui.themes")
        local screen=require("device").screen
        local margin=Theme.px(16)
        local width=math.max(1,screen:getWidth()-2*margin)
        local height=math.max(1,math.floor(screen:getHeight()*.68))
        local box=require("ui.themes.widgets.html").widget{width=width,height=height,html=table.concat(parts)}
        local page=1
        local Dialog=Modal:extend{}
        function Dialog:init()
            Modal.init(self)
            local Group=require("ui/widget/verticalgroup")
            local Title=require("ui.themes.widgets.titlebar")
            local function turn(delta)
                local target=math.max(1,math.min(box.page_count or 1,page+delta))
                if target==page then return end
                page=target
                box:setPageNumber(page)
                require("ui/uimanager"):setDirty(self,"ui")
            end
            local buttons={
                    {text="上一页",callback=function()turn(-1)end},
                    {text="下一页",callback=function()turn(1)end},
                    save and {text=opts.action,variant="primary",callback=function()self:close();save()end}
                    or {text="查看原文",callback=function()
                        self:close()
                        Viewer:new{title="当前页原文",text=text}:show()
                    end},
            }
            self:setPanel(Group:new{align="center",
                Title.widget{width=width,title=title,right_icon="close",right_callback=function()self:close()end},
                box,self:buttonRow(buttons,width),
            })
        end
        Dialog:new{}:show()
        return
    end
    local preview
    preview=Viewer:new{
        title=title,
        text=text,html=table.concat(parts),fullscreen=true,
        buttons={save and {text=opts.action,variant="primary",callback=function()preview:close();save()end}
            or {text="查看原文",callback=function()preview:setContent{html="",text=text}end}},
    }
    preview:show()
end
local function apply(ui,snapshot,mode)
    if current()~=snapshot or not ui.document then return end
    local identity=snapshot.identity
    local Paths=require("utils.paths")
    local file=ui.document.file
    local origin=Paths.chapterOrigin(file)
    -- Give Moon's existing bilingual/bionic variant precedence.
    if file~=origin and originalFor(file)==file then toast("先切回原章，再设置正文样式");return end
    local index=tonumber(identity.chapter_idx)
    if not index or not origin:match("/%d+%.html$") then toast("此书可预览当前页样式");return end
    local previous=get(identity)
    set(identity,mode)
    local target=require("utils.extension").call("reader.chapter_variant",identity,index,origin)or origin
    if target==file then
        if mode=="spoken" and ui.handleEvent then ui:handleEvent(require("ui/event"):new("ApplyStyleSheet"))end
        toast(mode and "已保存，本章无匹配内容时保持原文" or "已恢复原文")
        return
    end
    local ok,err=require("book.store").touch(target,identity,{chapter_idx=index})
    if not ok then set(identity,previous);toast(tostring(err or "无法打开样式版"));return end
    local ds=require("docsettings"):open(target)
    local Prefs=require("reader.prefs")
    local prefs=Prefs.capture(ui)
    if prefs then Prefs.write(ds,prefs)end
    local xpointer=ui.document.getXPointer and ui.document:getXPointer()
    if xpointer then ds:saveSetting("last_xpointer",xpointer)
    else ds:delSetting("last_xpointer")end
    ds:saveSetting("last_percent",ui.rolling:getLastPercent())
    ds:flush()
    ui:switchDocument(target)
end
local function sourceEpub(ui)
    if not ui.rolling or not ui.document or not ui.switchDocument then return end
    local path=ui.document.file
    if type(path)~="string" or not path:lower():match("%.epub$")then return end
    local ok,Derived=pcall(require,"reader.session.derived_note")
    if not ok or not Derived.originOf or not Derived.remember then return end
    local origin=Derived.originOf(path)
    if origin and not path:find("/"..DIR.."-",1,true)then return end
    return origin or path,Derived
end
local function dialoguePosition(ui, derived, target)
    if not derived.locate or not ui.document.getXPointer or not ui.document.getTextFromXPointer then return end
    local xp=ui.document:getXPointer()
    local ok,text=pcall(function()
        local block=require("reader.context").blockXPointer(xp)
        local raw=ui.document:getTextFromXPointer(block)
        if type(raw)=="string" then return require("utils.text").truncateUtf8(raw,240)end
    end)
    if not ok or not text or text=="" then return end
    local percent=ui.rolling:getLastPercent()
    return function()
        local Reader=package.loaded["apps/reader/readerui"]
        local reader=Reader and Reader.instance
        if not reader or not reader.document or reader.document.file~=target then return end
        local located,anchor=pcall(derived.locate,reader.document,text,percent)
        if located and anchor then reader:handleEvent(require("ui/event"):new("GotoXPointer",anchor))end
    end
end
local function switchEpub(ui,origin,target,Derived)
    local ds=require("docsettings"):open(target)
    local Prefs=require("reader.prefs")
    local prefs=Prefs.capture(ui)
    if prefs then Prefs.write(ds,prefs)end
    local changedMarkup=ui.document.file:find("/"..DIR.."-spoken/",1,true) or target:find("/"..DIR.."-spoken/",1,true)
    local afterOpen=changedMarkup and dialoguePosition(ui,Derived,target)
    local xp=not changedMarkup and ui.document.getXPointer and ui.document:getXPointer()
    if xp then ds:saveSetting("last_xpointer",xp)else ds:delSetting("last_xpointer")end
    ds:saveSetting("last_percent",ui.rolling:getLastPercent())
    ds:flush()
    Derived.remember(ui,origin,target~=origin and target or nil)
    ui:switchDocument(target,nil,afterOpen or nil)
end
local function applyEpub(ui,snapshot,mode)
    if current()~=snapshot or not ui.document then return end
    local origin,Derived=sourceEpub(ui)
    if not origin then return end
    local file=ui.document.file
    if not mode then
        if origin~=file then switchEpub(ui,origin,origin,Derived)end
        return
    end
    local preset=known(mode)
    if not preset then return end
    local Paths=require("utils.paths")
    local identity=snapshot.identity
    local anchor,serial=Custom.anchor(styleKey(identity),preset)
    if mode=="spoken" then serial=2 end
    if not Paths.bookWorkDir or not Paths.ensureDir then toast("此月读版本仅支持预览");return end
    local dir=Paths.bookWorkDir(identity.stable_id,identity.source_id).."/"..DIR.."-"..mode
    if not Paths.ensureDir(dir)then toast("无法创建样式缓存");return end
    local ok,Worker=pcall(require,"workers.ui.task_dialog")
    if not ok or not Worker.start then toast("此月读版本仅支持预览");return end
    local Edition=require("moonflow_home.style_epub")
    local function open(target,rebuilt)
        if current()~=snapshot or not ui.document or ui.document.file~=file then return end
        if rebuilt or target~=file then
            if rebuilt and file==target and ui.document.invalidateCacheFile then ui.document:invalidateCacheFile()end
            switchEpub(ui,origin,target,Derived)
        elseif mode=="spoken" and ui.handleEvent then
            ui:handleEvent(require("ui/event"):new("ApplyStyleSheet"))
        end
    end
    local revision=VERSION..(serial and "-r"..serial or "")
    local target,signature,no_matches=Edition.cached(origin,dir,revision)
    local function noMatch()
        if file:find("/"..DIR.."-"..mode.."/",1,true) and current()==snapshot and ui.document and ui.document.file==file then
            switchEpub(ui,origin,origin,Derived)
        end
        toast("本书没有符合该预设的段落")
    end
    if target then open(target);return end
    if no_matches then noMatch();return end
    if not signature then toast("无法读取原书");return end
    Worker.start{
        key="moonflow-style:"..identityKey(identity)..":"..mode,kind="convert",
        title="生成正文样式",restartable=true,
        run=function(report,done)
            report("正在处理书籍排版…")
            return require("workers.job").run(function()
                return Edition.build(origin,dir,signature,function(html)return M.transform(html,preset.css and preset or mode,anchor)end)
            end,{name="moonflow.epub_style",kind="heavy",
                on_done=function(result)done(result or {err="未生成样式版"})end,
                on_failed=function(err)done({err=tostring(err)})end,
            })
        end,
        on_done=function(result)
            if result and result.no_matches then noMatch();return end
            if not result or not result.file then
                toast(result and result.err or "样式生成失败")
                return
            end
            if current()~=snapshot or not ui.document or ui.document.file~=file then
                toast("样式版已缓存，下次可直接打开")
                return
            end
            open(result.file,true)
        end,
    }
end
layoutTarget=function(ui)
    local snapshot=current()
    local identity=ui and ui.document and snapshot and snapshot.identity
    if not styleKey(identity) or not ui.rolling or not ui.rolling.getLastPercent or not ui.switchDocument then return end
    local file=ui.document.file
    if M.chapter_available and identity.source and identity.source.type=="chapter" then
        local origin=require("utils.paths").chapterOrigin(file)
        if not origin:match("/%d+%.html$") or (file~=origin and originalFor(file)==file) then return end
        return {ui=ui,snapshot=snapshot,file=file,apply=apply,active=get(identity)}
    end
    if sourceEpub(ui) then
        local ok,worker=pcall(require,"workers.ui.task_dialog")
        if ok and worker.start then
            local active=file:match("/"..DIR:gsub("-","%%-").."%-(%w+)/book[^/]*%.epub$")
            return {ui=ui,snapshot=snapshot,file=file,apply=applyEpub,active=active}
        end
    end
end
local function choose(target,mode)
    if not target then return end
    local ui=target.ui
    if current()~=target.snapshot or not ui.document or ui.document.file~=target.file then
        toast("预设已保存，请在要使用的书中重新套用")
        return
    end
    target.apply(ui,target.snapshot,mode)
end
createFromAI=function(previous,excerpt,target,onSaved)
    Custom.request(previous,excerpt,function(draft)
        local sample=excerpt or draft.sample
        M.preview(nil,draft,sample,{
            title=draft.title.." · 样式预览", anchor=excerpt,
            action=target and "保存并重新打开" or "保存预设",
            save=function()
                local preset,err=Custom.save(draft,previous)
                if not preset then toast(err or "未能保存预设");return end
                if registerDerived then registerDerived(preset.id)end
                if excerpt and target then Custom.bind(styleKey(target.snapshot.identity),preset,excerpt)end
                if onSaved then onSaved(preset)end
                if target then choose(target,preset.id)else toast("正文样式预设已保存")end
            end,
        })
    end)
end
function M.open(ui,desktop)
    if not ui then
        local Reader=package.loaded["apps/reader/readerui"]
        ui=Reader and Reader.instance
    end
    local target=layoutTarget(ui)
    local active=target and target.active
    local Row=require("ui.themes.widgets.row")
    local Overlay=require("desktop.pages.setting.overlay")
    desktop=desktop or require("desktop.pages.setting").host(nil)
    local function refresh()
        if desktop.settings_overlay then desktop.settings_overlay:updateView()end
    end
    local function input(title,label,initial,callback)
        require("ui.themes.widgets.input"):new{title=title,fields={{label=label,text=initial or "",height=76}},callback=callback}:show()
    end
    local function presetPage(preset)
        Overlay.push(desktop,{title=preset.title,sections=function()
            preset=known(preset.id) or preset
            local mode=preset.css and preset or preset.id
            local rows={function(width)
                return Row.widget{width=width,title="预览示例",subtitle=preset.summary,icon="preview",
                    callback=function()M.preview(nil,mode,preset.sample)end}
            end}
            if ui and ui.document then rows[#rows+1]=function(width)
                return Row.widget{width=width,title="预览当前页",icon="article",
                    callback=function()
                        local anchor=target and Custom.anchor(styleKey(target.snapshot.identity),preset)
                        M.preview(ui,mode,nil,anchor and {anchor=anchor} or nil)
                    end}
            end end
            if preset.revision then rows[#rows+1]=function(width)
                return Row.widget{width=width,title="用 AI 修改",icon="auto_awesome",kind="nav",callback=function()
                    createFromAI(preset,nil,active==preset.id and target or nil,function()
                        if active==preset.id then Overlay.closeAll(desktop)
                        elseif desktop.settings_overlay then desktop.settings_overlay:updateView()end
                    end)
                end}
            end end
            if preset.revision then
                rows[#rows+1]=function(width)
                    return Row.widget{width=width,title="复制预设 JSON",icon="content_copy",callback=function()
                        local encoded=Custom.export(preset)
                        if encoded then require("device").input.setClipboardText(encoded);toast("已复制正文样式预设")end
                    end}
                end
                rows[#rows+1]=function(width)
                    return Row.widget{width=width,title="重命名",icon="edit",callback=function()
                        input("重命名正文样式","预设名称",preset.title,function(value)
                            if Custom.rename(preset,value)then refresh()else toast("请检查预设名称")end
                        end)
                    end}
                end
                rows[#rows+1]=function(width)
                    return Row.widget{width=width,title="删除预设",icon="delete",callback=function()
                        require("ui.themes.widgets.confirm"):new{text="删除这个正文样式预设？",ok_text="删除",ok_callback=function()
                            if active==preset.id then choose(target,nil)end
                            if Custom.remove(preset)then Overlay.closeAll(desktop)end
                        end}:show()
                    end}
                end
            end
            if target then rows[#rows+1]=function(width)
                return Row.widget{width=width,title="套用于本书",icon="check",
                    callback=function()
                        Overlay.closeAll(desktop)
                        choose(target,preset.id)
                    end}
            end end
            return {{rows=rows}}
        end})
    end
    Overlay.push(desktop,{title="正文样式",sections=function()
        local function presetRows(list)
            local rows={}
            for _,preset in ipairs(list)do rows[#rows+1]=function(width)
                return Row.widget{width=width,title=preset.title,subtitle=preset.summary,kind="nav",
                    icon=preset.icon or "format_quote",status=active==preset.id and "已启用"or nil,status_on=active==preset.id,
                    callback=function()presetPage(preset)end}
            end end
            return rows
        end
        local custom=presetRows(Custom.list())
        table.insert(custom,1,function(width)
            return Row.widget{width=width,title="用 AI 新建预设",icon="auto_awesome",kind="nav",callback=function()
                createFromAI(nil,nil,nil,function()
                    if desktop.settings_overlay then desktop.settings_overlay:updateView()end
                end)
            end}
        end)
        table.insert(custom,2,function(width)
            return Row.widget{width=width,title="导入正文样式",icon="file_download",kind="nav",callback=function()
                input("导入正文样式","粘贴预设 JSON",nil,function(value)
                    local preset=Custom.import(value)
                    if not preset then toast("正文样式预设格式无效");return end
                    M.preview(nil,preset,preset.sample,{title=preset.title.." · 导入预览",action="保存预设",save=function()
                        local saved,err=Custom.save(preset)
                        if not saved then toast(err or "无法保存预设");return end
                        if registerDerived then registerDerived(saved.id)end
                        refresh()
                    end})
                end)
            end}
        end)
        local restore={}
        if target then restore[1]=function(width)
            return Row.widget{width=width,title="恢复原文",icon="undo",enabled=active~=nil,
                callback=function()Overlay.closeAll(desktop);choose(target,nil)end}
        end else restore[1]=function(width)
            return Row.widget{width=width,title="按章书和 EPUB 支持应用正文样式",icon="menu_book",chevron=false}
        end end
        local sections={{title="本书",rows=restore},{title="内置预设",rows=presetRows(presets)},{title="自定义预设",rows=custom}}
        local rows={function(width)
            return require("moonflow_home.emphasis").row(ui,width,function()
                if desktop.settings_overlay then desktop.settings_overlay:updateView()end
            end)
        end}
        rows[#rows+1]=function(width)
            local enabled=ui and ui.styletweak and ui.rolling and ui.doc_settings and ui.document
            return Row.widget{width=width,title="本书排版细节",icon="tune",kind="nav",enabled=enabled and true or false,
                callback=function()
                    if enabled then require("moonflow_home.typeset_detail").open(ui,target and function()
                        Overlay.closeAll(desktop);choose(target,"spoken")
                    end or nil,function()Overlay.closeAll(desktop)end)end
                end}
        end
        local okPresets,native=pcall(require,"reader.presets")
        if okPresets and type(native.list)=="function"then rows[#rows+1]=function(width)
            return Row.widget{width=width,title="整套排版预设",icon="bookmarks",kind="nav",
                callback=function()require("moonflow_home.layout_presets").open(ui,desktop)end}
        end end
        local ok,typeset=pcall(require,"features.typeset")
        if ok and type(typeset.show)=="function"then rows[#rows+1]=function(width)
            return Row.widget{width=width,title="月读排版",icon="format_line_spacing",kind="nav",
                subtitle="段落、首字下沉、章节标题与引用",callback=typeset.show}
        end end
        local okUnderline,underline=pcall(require,"features.underline.page")
        if okUnderline and type(underline.sections)=="function"then rows[#rows+1]=function(width)
            return Row.widget{width=width,title="月读正文横线",icon="horizontal_rule",kind="nav",callback=function()
                Overlay.push(desktop,{title="正文横线",sections=function()return underline.sections(desktop)end})
            end}
        end end
        if ui and ui.styletweak and ui.styletweak.tweaks_by_id and ui.styletweak.tweaks_by_id.pure_black_and_white then
            rows[#rows+1]=function(width)
                local tweak=ui.styletweak
                local item=tweak.tweaks_by_id.pure_black_and_white
                return Row.widget{width=width,title="原生纯黑白",icon="contrast",toggle=tweak:isTweakEnabled(item.id),
                    callback=function()tweak:onToggleStyleTweak(item.id,item,true);refresh()end}
            end
        end
        sections[#sections+1]={title="文字与排版",rows=rows}
        local bars={function(width)return require("moonflow_home.bookends").row(width,desktop)end}
        local okBars,nativeBars=pcall(require,"features.bars.setting")
        if okBars and type(nativeBars.entries)=="function"then
            local supported,layout=pcall(require,"features.bars.layout")
            if supported and type(layout.set)=="function"then
                bars[#bars+1]=function(width)
                    return Row.widget{width=width,title="阅读栏预设",icon="view_agenda",kind="nav",
                        callback=function()require("moonflow_home.bar_presets").open(ui,desktop)end}
                end
            end
            for _,entry in ipairs(nativeBars.entries(desktop))do
                if entry.page then bars[#bars+1]=function(width)
                    return Row.widget{width=width,title=entry.title,icon=entry.icon,kind="nav",
                        callback=function()Overlay.push(desktop,entry.page)end}
                end end
            end
        end
        sections[#sections+1]={title="阅读页眉与页脚",rows=bars}
        return sections
    end})
end
return M
