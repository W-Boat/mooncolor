local M={}
local VERSION="-v1"
local MAX_CHAPTER=768*1024
local DIR="moonflow-reading-style"
local formats={
    {marker="【系统提示】",kind="notice"},
    {marker="〖系统提示〗",kind="notice"},
    {marker="[系统提示]",kind="notice"},
    {marker="【任务】",kind="notice"},
    {marker="【作者有话说】",kind="note"},
    {marker="【弹幕】",kind="note"},
    {marker="【论坛】",kind="note"},
    {marker="【聊天】",kind="dialogue"},
}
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
        if value:sub(1,#format.marker)==format.marker then return format.kind end
    end
    if mode=="quotes"and ((value:match("^“.+”$")) or value:match("^「.+」$") or value:match("^『.+』$"))then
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
            local start,last,open,line,close=html:find("^(<[pP]%s*>)([^<>]+)(</[pP]%s*>)",lt)
            if start==lt then
                local kind=M.classify(line,mode)
                chunks[#chunks+1]=html:sub(pos,lt-1)
                if kind then
                    count=count+1
                    chunks[#chunks+1]='<p style="'..css[kind]..'">'..line..close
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
    if mode~="marked"and mode~="quotes"then return end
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
        return {copyPath(origin,"marked"),copyPath(origin,"quotes")}
    end)
    M.chapter_available=true
end
local function escape(value)
    return (value:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"))
end
function M.preview(ui,mode)
    local text=require("reader.context").visibleText(ui)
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
function M.open(ui)
    if not ui or not ui.document then return end
    local snapshot=current()
    local identity=snapshot and snapshot.identity
    local chapter=M.chapter_available and identity and identity.source and identity.source.type=="chapter"
        and ui.rolling and ui.rolling.getLastPercent and ui.switchDocument
    local items={{text="预览当前页",callback=function()M.preview(ui,get(identity)or "quotes")end}}
    if chapter then
        local mode=get(identity)
        local function row(label,value)
            return {text=label,checked=mode==value,callback=function()apply(ui,snapshot,value)end}
        end
        items[#items+1]=row("原文",nil)
        items[#items+1]=row("卡片 · 显式标记", "marked")
        items[#items+1]=row("卡片与引号对白", "quotes")
    end
    require("ui.themes.widgets.list"):new{title="正文样式",centered=true,items=items}:show()
end
return M
