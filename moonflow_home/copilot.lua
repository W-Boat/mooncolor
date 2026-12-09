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

local reader_tools={
    {id="reading_style",title="正文样式",icon="format_quote"},
    {id="story_clock",title="阅读时区 · Beta",icon="hourglass_top"},
    {id="reflow",title="转为 EPUB",icon="auto_fix_high"},
    {id="sigil",title="连接 Sigil",icon="wifi_find"},
}
local prefix="ext.moonflow."

function M.readerSettings(desktop)
    local Panel=require("features.panel.reader")
    M.syncReaderActions()
    local Row=require("ui.themes.widgets.row")
    local Theme=require("ui.themes")
    local Group=require("ui/widget/horizontalgroup")
    local Span=require("ui/widget/horizontalspan")
    local Overlay=require("desktop.pages.setting.overlay")
    local function refresh()
        if desktop.settings_overlay then desktop.settings_overlay:updateView()end
    end
    Overlay.push(desktop,{title=_("阅读快捷面板"),sections=function()
        local active,hidden,positions={},{},{}
        for _,item in ipairs(Panel.options())do positions[item.id]=item.position end
        for _index,item in ipairs(reader_tools)do
            local id=item.id=="reflow" and item.id or prefix..item.id
            local entry={id=id,icon=item.icon,title=_(item.title),position=positions[id]}
            local list=entry.position and active or hidden
            list[#list+1]=entry
        end
        table.sort(active,function(a,b)return a.position<b.position end)
        local function button(icon,enabled,callback)
            local size=Theme.px(36)
            return require("ui.themes.widgets.button"):new{icon=icon,enabled=enabled,
                variant="ghost",width=size,height=size,callback=callback}
        end
        local function rows(list,shown)
            local out={}
            for index,entry in ipairs(list)do
                out[#out+1]=function(width)
                    local gap=Theme.px(4)
                    return Row.widget{width=width,title=entry.title,icon=entry.icon,chevron=false,
                        status=Group:new{align="center",
                            button(shown and "visibility_off" or "visibility",true,function()
                                Panel.setEnabled(entry.id,not shown);refresh()
                            end),
                            Span:new{width=gap},
                            button("arrow_upward",shown and index>1,function()
                                Panel.swap(entry.id,list[index-1].id);refresh()
                            end),
                            Span:new{width=gap},
                            button("arrow_downward",shown and index<#list,function()
                                Panel.swap(entry.id,list[index+1].id);refresh()
                            end),
                        }}
                end
            end
            return out
        end
        return {{title=_("已启用"),rows=rows(active,true)},{title=_("未启用"),rows=rows(hidden,false)}}
    end})
end

function M.syncReaderActions()
    local Settings=require("utils.settings")
    local saved=Settings.getSource("ext.moonflow")
    if saved.reader_tools_registered then return end
    local ok,Panel=pcall(require,"features.panel.reader")
    if not ok then return end
    local registered,ordered={},{}
    for _,item in ipairs(Panel.options())do
        registered[item.id]=true
        if item.position then ordered[item.position]=item.id end
    end
    if not registered[prefix.."sigil"] or not registered[prefix.."story_clock"] or not registered[prefix.."reading_style"] then return end
    local configured=Settings.get("features.panel")
    local ids,seen={},{}
    local current=configured.quick_panel_reader_actions
    for _,id in ipairs(type(current)=="table" and current or ordered)do ids[#ids+1]=id;seen[id]=true end
    for _,item in ipairs(reader_tools)do
        local id=item.id=="reflow" and item.id or prefix..item.id
        if registered[id] and not seen[id] then ids[#ids+1]=id end
    end
    configured.quick_panel_reader_actions=ids
    Settings.save("features.panel",configured)
    saved.reader_tools_registered=true
    Settings.saveSource("ext.moonflow")
end

function M.actions()
    return {
        {id="copilot",title=_("伴侣的阅读副驾驶"),icon="pets",scope="reader",run=function(ctx)M.open(ctx)end},
        {id="bookends",title=_("Bookends 页眉页脚"),icon="view_agenda",scope="reader",run=function(ctx)
            require("moonflow_home.bookends").open(ctx.ui)
        end},
        {id="reading_style",title=_("正文样式"),icon="format_quote",scope="reader",run=function(ctx)
            require("moonflow_home.reading_style").open(ctx and ctx.ui)
        end},
        {id="story_clock",title=_("阅读时区 · Beta"),icon="hourglass_top",scope="reader",
            run=function(ctx) require("moonflow_home.story_clock").open(ctx and ctx.ui) end},
        {id="sigil",title=_("连接 Sigil"),icon="wifi_find",scope="reader",
            run=function(ctx)
                local ui=ctx and ctx.ui
                if ui then require("moonflow_home.sigil").open{plugin=ui.book or ui.moon,moonflow_reader=ui}end
            end},
        {id="role_chat",title=_("与书中角色对话"),icon="chat",scope="reader",
            available=function()return require("moonflow_home.options").get("role_chat")end,
            run=function(ctx)
                if require("moonflow_home.options").get("role_chat")then require("moonflow_home.role_chat").pick(ctx.ui)end
            end},
    }
end
return M
