local M={}
local _=require("moonflow_home.l10n")
local function show(title,text)
    require("ui.themes.widgets.text_viewer"):new{title=title,text=text}:show()
end

local function thought(id,title)
    local Store=require("moonflow_home.store")
    local entries=Store:get("copilot_thoughts")or{}
    require("ui.themes.widgets.input"):new{title=title,fields={{text=entries[id]or ""}},
        callback=function(value)
            local fresh=Store:get("copilot_thoughts")or{}
            if fresh[id]==value or(not fresh[id]and value=="")then return end
            fresh[id]=value~=""and value or nil
            Store:set("copilot_thoughts",fresh)
        end}:show()
end

local function highlights(ui,book)
    local excerpts={}
    local function append(items)
        for i=#items,1,-1 do
            local item=items[i]
            local quote=item.text
            if type(quote)=="string"and quote~=""then
                excerpts[#excerpts+1]=quote..(type(item.note)=="string"and item.note~=""and "\n"..item.note or "")
                if #excerpts>=6 then return end
            end
        end
    end
    if ui and ui.annotation and ui.annotation.annotations then
        append(ui.annotation.annotations)
    else
        local ok,rows=pcall(function()return require("book.note_db").all(book.source_id,book.stable_id)end)
        if not ok then show(_("近期摘录"),_("暂时无法读取摘录。"));return end
        local decode=require("book.note.normalize").decode
        for i=#rows,1,-1 do
            append(decode(rows[i].payload)or{})
            if #excerpts>=6 then break end
        end
    end
    show(_("近期摘录"),#excerpts>0 and table.concat(excerpts,"\n\n")or _("这本书还没有摘录。"))
end

local function status(ctx,owner,ready)
    local Facts=require("moonflow_home.facts")
    local facts=Facts.cached(ctx)or owner and owner.facts
    if not facts or not facts.stats_fresh then
        Facts.load(ctx,function()return ready()end,function(current)
            if current then M.showGoals(current)end
        end)
    else M.showGoals(facts)end
end

function M.showGoals(f)
    local daily,annual=require("moonflow_home.facts").goals()
    show(_("阅读目标"),string.format(_("今日阅读 %d 分钟%s\n今年读完 %d 本%s\n连续阅读 %d 天"),
        math.floor((f.today_secs or 0)/60),daily>0 and string.format(_(" / %d 分钟"),daily/60)or "",
        f.books_year or 0,annual>0 and string.format(_(" / %d 本"),annual)or "",f.streak or 0))
end

function M.open(ctx,owner)
    ctx=ctx or {}
    ctx=setmetatable({},{__index=ctx})
    local ui=ctx.ui
    if not ui and owner and owner.panel then
        local reader=package.loaded["apps/reader/readerui"]
        ui=reader and reader.instance
    end
    local session=ui and package.loaded["reader.session"]
    local current=session and session.current and session.current()
    local identity=current and current.identity
    if identity and identity.source_id then ctx.source={id=identity.source_id}
    elseif not ctx.source and not(ctx.desktop and ctx.desktop.source)then ctx.source=require("source.registry").current()end
    local book
    if identity and identity.source_id and identity.stable_id then
        book={source_id=identity.source_id,stable_id=identity.stable_id,title=identity.book and identity.book.title,
            percent=math.floor((current.fraction or 0)*100)}
    elseif ctx.source or ctx.desktop then
        book=require("moonflow_home.library").current(ctx)
    end
    local items={}
    local function add(text,icon,callback)
        items[#items+1]={text=_(text),icon=icon,callback=callback}
    end
    if book and book.source_id and book.stable_id then
        local title=book.title or book.stable_id
        local id=book.source_id.."\0"..book.stable_id
        items[1]={widget=function(width)
            local text=string.format(_("%s · 已读 %d%%"),title,math.floor(tonumber(book.percent)or 0))
            local last=tonumber(book.read_at)
            if not ui and last and last>0 then text=text.."\n"..string.format(_("上次阅读：%s"),os.date("%Y-%m-%d",last))end
            return require("ui.themes.widgets.text").box("body",text,width,{max_lines=3})
        end}
        if not ui and (ctx.desktop or ctx.plugin)then
            add("继续阅读","menu_book",function()require("desktop.pages.home.base").openBook(ctx,book)end)
        end
        add("近期摘录","format_quote",function()highlights(ui,book)end)
        add("待思考问题","edit_note",function()thought(id,_("待思考问题"))end)
    end
    add("阅读目标","track_changes",function()
        status(ctx,owner,function()
            if require("ui.exit_windows").exiting then return false end
            local reader=package.loaded["apps/reader/readerui"]
            return ui and reader and reader.instance==ui or not ui and not(ctx.desktop and ctx.desktop.closed)
        end)
    end)
    if ui and ui.document then
        local O=require("moonflow_home.options")
        if O.get("role_chat")then add("与书中角色对话","chat",function()require("moonflow_home.role_chat").pick(ui)end)end
        add("正文样式","format_quote",function()require("moonflow_home.reading_style").open(ui)end)
        local ok,registry=pcall(require,"features.panel.actions.registry")
        if ok then
            local reader=require("features.panel.reader")
            for _,id in ipairs{"ai_recap","ai_ask","xray","ai_report"}do
                local action=registry.get(id)
                local available,enabled=pcall(registry.available,action,{ui=ui})
                if available and enabled then
                    items[#items+1]={text=action.title,icon=action.icon,callback=function()
                        reader.executeAction(id,ui)
                    end}
                end
            end
        end
    end
    return require("ui.themes.widgets.sheet"):new{title=_("阅读副驾驶"),items=items}:show()
end

local launcher="ext.moonflow.tools"
local legacy={
    ["ext.moonflow.copilot"]=true,
    ["ext.moonflow.bookends"]=true,
    ["ext.moonflow.reading_style"]=true,
    ["ext.moonflow.story_clock"]=true,
    ["ext.moonflow.sigil"]=true,
    ["ext.moonflow.role_chat"]=true,
}

function M.readerSettings(desktop)
    M.syncReaderActions()
    local Settings=require("features.panel.setting")
    for _index,entry in ipairs(Settings.entries(desktop))do
        if entry.id=="reader" and entry.page then
            return require("desktop.pages.setting.overlay").push(desktop,entry.page)
        end
    end
end

function M.syncReaderActions()
    local Settings=require("utils.settings")
    local saved=Settings.getSource("ext.moonflow")
    if saved.reader_tools_grouped then return end
    local ok,Panel=pcall(require,"features.panel.reader")
    if not ok then return end
    local registered,ordered=false,{}
    for _index,item in ipairs(Panel.options())do
        if item.id==launcher then registered=true end
        if item.position then ordered[item.position]=item.id end
    end
    if not registered then return end
    local configured=Settings.get("features.panel")
    local current=configured.quick_panel_reader_actions
    local ids,added={},false
    for _index,id in ipairs(type(current)=="table" and current or ordered)do
        if id==launcher or legacy[id]then
            if not added then ids[#ids+1]=launcher;added=true end
        else
            ids[#ids+1]=id
        end
    end
    if not added then ids[#ids+1]=launcher end
    configured.quick_panel_reader_actions=ids
    Settings.save("features.panel",configured)
    saved.reader_tools_grouped=true
    Settings.saveSource("ext.moonflow")
end

function M.openTools(ui)
    if not (ui and ui.document)then return end
    local options=require("moonflow_home.options")
    local Sheet=require("ui.themes.widgets.sheet")
    local items={}
    local function add(text,icon,callback)
        items[#items+1]={text=_(text),icon=icon,callback=callback}
    end
    local companion,widget,sheet
    if options.get("critter_panel")then
        items[1]={widget=function(width)
            companion=require("moonflow_home.critter"):new{panel=true}
            local plugin=ui.book or ui.moon
            local session=package.loaded["reader.session"]
            local current=session and session.current()
            local identity=current and current.identity
            local ctx={ui=ui,plugin=plugin,source=identity and {id=identity.source_id},
                closePanel=function()if sheet then sheet:close()end end}
            local room=math.floor(require("device").screen:getHeight()*.35)
            local height=companion:heightRange(ctx,{width=width,height=room}).height
            widget=companion:build(ctx,{width=width,height=height})
            companion.active=true
            return widget
        end}
    end
    add("伴侣的阅读副驾驶","pets",function()M.open({ui=ui})end)
    add("正文样式","format_quote",function()require("moonflow_home.reading_style").open(ui)end)
    add("阅读时区 · Beta","hourglass_top",function()require("moonflow_home.story_clock").open(ui)end)
    local ReaderPanel=require("features.panel.reader")
    local registry=require("features.panel.actions.registry")
    if registry.available(registry.get("reflow"),{ui=ui})then
        add("转为 EPUB","auto_fix_high",function()ReaderPanel.executeAction("reflow",ui)end)
    end
    add("连接 Sigil","wifi_find",function()
        require("moonflow_home.sigil").open{plugin=ui.book or ui.moon,moonflow_reader=ui}
    end)
    if options.get("role_chat")then
        add("与书中角色对话","chat",function()require("moonflow_home.role_chat").pick(ui)end)
    end
    add("Bookends 页眉页脚","view_agenda",function()require("moonflow_home.bookends").open(ui)end)
    sheet=Sheet:new{title="Moonflow",items=items,close_callback=function()
        if companion then
            companion:destroy()
            if widget and widget.free then widget:free()end
        end
    end}
    if companion then companion.panel_host=sheet end
    return sheet:show()
end

function M.actions()
    return {{id="tools",title="Moonflow",icon="dark_mode",scope="reader",
        run=function(ctx)M.openTools(ctx and ctx.ui)end}}
end

return M
