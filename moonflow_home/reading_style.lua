local M={}
local VERSION="-v2"
local MAX_CHAPTER=768*1024
local DIR="moonflow-reading-style"
local presets={
    {id="marked",title="网文卡片",summary="系统、任务、聊天和作者附言",sample="【系统提示】获得一枚铜钥匙。\n【聊天】阿青：我在楼下。"},
    {id="quotes",title="对白与卡片",summary="独立引号对白及显式网文标记",sample="“雨停了，我们走吧。”\n【任务】寻找北门。"},
    {id="dialogue",title="对白与聊天",summary="聊天标记或独立引号对白",sample="【聊天】阿青：我在楼下。\n「你听见了吗？」"},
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
end
local css={
    notice="border-left: 0.2em solid #525252; background-color: #eee; color: #171717; padding: 0.35em 0.5em; text-indent: 0;",
    note="border-top: 1px solid #777; color: #202020; background-color: #f5f5f5; padding: 0.3em 0.45em; text-indent: 0;",
    dialogue="border: 1px solid #777; color: #171717; background-color: #f5f5f5; padding: 0.3em 0.45em; text-indent: 0;",
    quote="border-left: 1px solid #777; padding-left: 0.6em; text-indent: 0;",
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
local function set(identity,mode)
    local s=settings()
    local key=styleKey(identity)
    if not key or get(identity)==mode then return end
    s.reading_styles=type(s.reading_styles)=="table"and s.reading_styles or {}
    s.reading_styles[key]=mode
    require("utils.settings").saveSource("ext.moonflow")
end
function M.classify(line,mode)
    local value=line:match("^%s*(.-)%s*$")
    value=value:gsub("^　","")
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
    if (mode=="quotes"or mode=="dialogue") and
            (value:match("^“.+”$") or value:match("^「.+」$") or value:match("^『.+』$"))then
        return "quote"
    end
end
function M.transform(html,mode)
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
            if open then
                local attrs=open:gsub('"[^"]*"',""):gsub("'[^']*'","")
                if open:lower():match("%sstyle%s*=") or attrs:find([=[["']]=])then start=nil end
            end
            if start==lt then
                local kind=M.classify(line,mode)
                chunks[#chunks+1]=html:sub(pos,lt-1)
                if kind then
                    count=count+1
                    chunks[#chunks+1]=open:sub(1,-2)..' style="'..css[kind]..'">'..line..close
                else
                    chunks[#chunks+1]=open..line..close
                end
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
local function copyPath(origin,mode)
    local base,chapter=origin:match("^(.*)/(%d+)%.html$")
    if not base then return end
    -- Sibling output retains the original base URL for local resources.
    return base.."/"..chapter.."."..DIR..VERSION.."-"..mode..".html"
end
local empty_cache={}
function M.generate(origin,mode)
    if not known(mode)then return end
    local target=copyPath(origin,mode)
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
    local styled,count=M.transform(html,mode)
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
    return (path:gsub("(%d+)%."..DIR:gsub("-","%%-").."%-v%d+%-%a+%.html$","%1.html"))
end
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
        local ok,styled=pcall(M.generate,origin,mode)
        return ok and styled or result
    end)
    Ext.add("note.chapter_variants",function(_,origin)
        local paths={}
        for _,preset in ipairs(presets)do
            local path=copyPath(origin,preset.id)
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
        for _,preset in ipairs(presets)do Ext.add("note.derived_dirs",DIR.."-"..preset.id)end
    end
    M.chapter_available=true
end
local function escape(value)
    return (value:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"))
end
function M.preview(ui,mode,sample)
    local text=sample or require("reader.context").visibleText(ui)
    if not text or text==""then toast("当前页没有可用正文");return end
    local parts={}
    local matched=false
    for line in text:gmatch("[^\r\n]+")do
        local kind=M.classify(line,mode)
        if kind then matched=true end
        parts[#parts+1]=kind and ('<p style="'..css[kind]..'">'..escape(line)..'</p>') or ("<p>"..escape(line).."</p>")
    end
    local Viewer=require("ui.themes.widgets.text_viewer")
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
            self:setPanel(Group:new{align="center",
                Title.widget{width=width,title="当前页样式预览",right_icon="close",right_callback=function()self:close()end},
                box,self:buttonRow({
                    {text="上一页",callback=function()turn(-1)end},
                    {text="下一页",callback=function()turn(1)end},
                    {text="查看原文",callback=function()
                        self:close()
                        Viewer:new{title="当前页原文",text=text}:show()
                    end},
                },width),
            })
        end
        Dialog:new{}:show()
        return
    end
    local preview
    preview=Viewer:new{
        title=matched and "当前页样式预览" or "当前页 · 未命中样式规则",
        text=text,html=table.concat(parts),fullscreen=true,
        buttons={{text="查看原文",callback=function()preview:setContent{html="",text=text}end}},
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
local function switchEpub(ui,origin,target,Derived)
    local ds=require("docsettings"):open(target)
    local Prefs=require("reader.prefs")
    local prefs=Prefs.capture(ui)
    if prefs then Prefs.write(ds,prefs)end
    local xp=ui.document.getXPointer and ui.document:getXPointer()
    if xp then ds:saveSetting("last_xpointer",xp)else ds:delSetting("last_xpointer")end
    ds:saveSetting("last_percent",ui.rolling:getLastPercent())
    ds:flush()
    Derived.remember(ui,origin,target~=origin and target or nil)
    ui:switchDocument(target)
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
    local Paths=require("utils.paths")
    local identity=snapshot.identity
    if not Paths.bookWorkDir or not Paths.ensureDir then toast("此月读版本仅支持预览");return end
    local dir=Paths.bookWorkDir(identity.stable_id,identity.source_id).."/"..DIR.."-"..mode
    if not Paths.ensureDir(dir)then toast("无法创建样式缓存");return end
    local ok,Worker=pcall(require,"workers.ui.task_dialog")
    if not ok or not Worker.start then toast("此月读版本仅支持预览");return end
    local Edition=require("moonflow_home.style_epub")
    local function open(target)
        if current()==snapshot and ui.document and ui.document.file==file and target~=file then
            switchEpub(ui,origin,target,Derived)
        end
    end
    local target,signature,no_matches=Edition.cached(origin,dir,VERSION)
    if target then open(target);return end
    if no_matches then toast("本书没有符合该预设的段落");return end
    if not signature then toast("无法读取原书");return end
    Worker.start{
        key="moonflow-style:"..identityKey(identity)..":"..mode,kind="convert",
        title="生成正文样式",restartable=true,
        run=function(report,done)
            report("正在处理书籍排版…")
            return require("workers.job").run(function()
                return Edition.build(origin,dir,signature,function(html)return M.transform(html,mode)end)
            end,{name="moonflow.epub_style",kind="heavy",
                on_done=function(result)done(result or {err="未生成样式版"})end,
                on_failed=function(err)done({err=tostring(err)})end,
            })
        end,
        on_done=function(result)
            if not result or not result.file then
                toast(result and result.err or "样式生成失败")
                return
            end
            if current()~=snapshot or not ui.document or ui.document.file~=file then
                toast("样式版已缓存，下次可直接打开")
                return
            end
            open(result.file)
        end,
    }
end
function M.open(ui,desktop)
    if not ui then
        local Reader=package.loaded["apps/reader/readerui"]
        ui=Reader and Reader.instance
    end
    local snapshot=current()
    local identity=ui and ui.document and snapshot and snapshot.identity
    local chapter=M.chapter_available and identity and identity.source and identity.source.type=="chapter"
        and ui.rolling and ui.rolling.getLastPercent and ui.switchDocument
    local epub=identity and not chapter and sourceEpub(ui)
    if epub then
        local ok,worker=pcall(require,"workers.ui.task_dialog")
        epub=ok and worker.start and epub or nil
    end
    local active=chapter and get(identity) or epub and ui.document.file:match("/"..DIR:gsub("-","%%-").."%-(%a+)/book[^/]*%.epub$")
    local Row=require("ui.themes.widgets.row")
    local Overlay=require("desktop.pages.setting.overlay")
    desktop=desktop or require("desktop.pages.setting").host(nil)
    local function choose(mode)
        if chapter then apply(ui,snapshot,mode)
        elseif epub then applyEpub(ui,snapshot,mode)end
    end
    local function presetPage(preset)
        Overlay.push(desktop,{title=preset.title,sections=function()
            local rows={function(width)
                return Row.widget{width=width,title="预览示例",subtitle=preset.summary,icon="preview",
                    callback=function()M.preview(nil,preset.id,preset.sample)end}
            end}
            if ui and ui.document then rows[#rows+1]=function(width)
                return Row.widget{width=width,title="预览当前页",icon="article",
                    callback=function()M.preview(ui,preset.id)end}
            end end
            if chapter or epub then rows[#rows+1]=function(width)
                return Row.widget{width=width,title="套用于本书",icon="check",
                    callback=function()
                        Overlay.closeAll(desktop)
                        choose(preset.id)
                    end}
            end end
            return {{rows=rows}}
        end})
    end
    Overlay.push(desktop,{title="正文样式",sections=function()
        local rows={}
        for _,preset in ipairs(presets)do rows[#rows+1]=function(width)
            return Row.widget{width=width,title=preset.title,subtitle=preset.summary,kind="nav",
                status=active==preset.id and "已启用"or nil,status_on=active==preset.id,
                callback=function()presetPage(preset)end}
        end end
        local restore={}
        if chapter or epub then restore[1]=function(width)
            return Row.widget{width=width,title="恢复原文",icon="undo",enabled=active~=nil,
                callback=function()Overlay.closeAll(desktop);choose(nil)end}
        end else restore[1]=function(width)
            return Row.note and Row.note(width,"打开按章书或 EPUB 后可套用。其他格式可预览当前页。")
                or Row.widget{width=width,title="打开书后预览正文样式",chevron=false}
        end end
        return {{title="本书",rows=restore},{title="预设",rows=rows}}
    end})
end
return M
