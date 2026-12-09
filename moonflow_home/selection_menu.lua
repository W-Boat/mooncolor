-- Condense Moon's selection toolbar while retaining its native ButtonDialog,
-- anchors, selection handles, and every registered button's behavior.
local M={}
local _=require("moonflow_home.l10n")
local LOOKUP="moonflow_lookup"
local primary={highlight=true,add_note=true,dictionary=true,[LOOKUP]=true}
local native_keys={
    ["01_select"]="select",["02_highlight"]="highlight",["03_copy"]="copy",
    ["04_add_note"]="add_note",["05_wikipedia"]="wikipedia",["06_dictionary"]="dictionary",
    ["07_translate"]="translate",["09_view_html"]="view_html",["12_generate_qr_code"]="qrcode",
    ["12_search"]="search",["12_xray_lookup"]="xray",["12_ai_explain"]="ai_explain",
}

local function storage()
    return require("utils.settings").getSource("ext.moonflow")
end

local function placement(buttons,key)
    local choice=type(buttons)=="table" and buttons[key]
    if choice=="main" or choice=="more" then return choice end
    return primary[key] and "main" or "more"
end

local function lookup(highlight,index)
    local selected=highlight.selected_text
    local text=selected and selected.text
    if type(text)~="string" or not text:find("%S")then return end
    local Lookup=require("features.rare.lookup")
    local dictionary=highlight.ui and highlight.ui.dictionary
    if dictionary and dictionary.cleanSelection then text=dictionary:cleanSelection(text,true)end
    if not text or text==""then return end
    highlight:onClose(true)
    return Lookup.open{ui=highlight.ui,text=text,from_highlight=true,index=index}
end

local function lookupButton(highlight,index,enabled)
    return {text=_("月读"),callback=function()return lookup(highlight,index)end,
        show_in_highlight_dialog_func=enabled}
end

function M.register(Ext,enabled)
    if M.registered or not Ext or not Ext.POINTS["highlight.buttons"]then return end
    Ext.add("highlight.buttons",{key=LOOKUP,factory=function(highlight,index)
        return lookupButton(highlight,index,enabled)
    end})
    M.registered=true
end

local function condense(opts,keys,highlight,Dialog,UI)
    local pinned,extra={},{}
    local places=storage().selection_button_places
    local reader=require("utils.settings").get("reader")
    local custom_order=reader.reader_popup_button_order or {}
    local lookup_ordered=false
    for _,key in ipairs(custom_order)do
        if key==LOOKUP then lookup_ordered=true;break end
    end
    for _,row in ipairs(opts.buttons)do
        for _,button in ipairs(row)do
            local index=keys[button]
            local key=native_keys[index] or index
            if placement(places,key)=="main"then
                if index==LOOKUP and not lookup_ordered then
                    local position=#pinned+1
                    for i,other in ipairs(pinned)do
                        if keys[other]=="04_add_note" or keys[other]=="06_dictionary"then position=i;break end
                    end
                    table.insert(pinned,position,button)
                else
                    pinned[#pinned+1]=button
                end
            else
                extra[#extra+1]=button
            end
        end
    end
    local function showMore()
        local original=highlight.highlight_dialog
        local selected=highlight.selected_text
        if not original or not selected then return end
        local open
        local rows={{}}
        for _,button in ipairs(extra)do
            local entry={}
            for key,value in pairs(button)do entry[key]=value end
            for _,key in ipairs{"callback","hold_callback"}do
                local callback=button[key]
                if callback then
                    entry[key]=function(...)
                        UI:close(open)
                        if highlight.highlight_dialog==original and highlight.selected_text==selected then
                            return callback(...)
                        end
                    end
                end
            end
            if #rows[#rows]==2 then rows[#rows+1]={}end
            rows[#rows][#rows[#rows]+1]=entry
        end
        open=Dialog:new{title=_("更多选中操作"),buttons=rows}
        -- Keep the extra tap from flashing the whole page on e-ink.
        function open:onCloseWidget()
            UI:setDirty(nil,"ui",self.movable.dimen)
        end
        UI:show(open,function()return "[ui]",open.movable.dimen end)
    end
    if #extra>0 then
        pinned[#pinned+1]={text=_("更多"),callback=showMore}
    end
    local rows={{}}
    for _,button in ipairs(pinned)do
        if #rows[#rows]==5 then rows[#rows+1]={}end
        rows[#rows][#rows[#rows]+1]=button
    end
    opts.buttons=rows
end

function M.attach(highlight,enabled)
    if not highlight or highlight._moonflow_selection then return end
    local host=package.loaded["reader.highlight_menu"]
    if not host or not host.orderedFactories or not highlight._book_popup_patched then return end
    local show=highlight.onShowHighlightMenu
    if type(show)~="function"then return end
    if not M.registered and highlight.addToHighlightDialog then
        highlight:addToHighlightDialog(LOOKUP,function(owner,index)
            return lookupButton(owner,index,enabled)
        end)
    end
    local Dialog=require("ui/widget/buttondialog")
    local UI=require("ui/uimanager")
    function highlight:onShowHighlightMenu(index)
        if not enabled()or not self.selected_text then return show(self,index)end
        local ordered=host.orderedFactories
        local new=Dialog.new
        local keys={}
        local is_selection
        host.orderedFactories=function(owner)
            local factories=ordered(owner)
            if owner~=self then return factories end
            is_selection=true
            for _,item in ipairs(factories)do
                local factory,key=item.factory,item.index
                item.factory=function(...)
                    local button=factory(...)
                    if button then keys[button]=key end
                    return button
                end
            end
            return factories
        end
        Dialog.new=function(class,opts)
            if class==Dialog and is_selection and opts and opts.buttons and opts.anchor then
                Dialog.new=new
                condense(opts,keys,self,Dialog,UI)
            end
            return new(class,opts)
        end
        local result={pcall(show,self,index)}
        Dialog.new,host.orderedFactories=new,ordered
        if not result[1]then error(result[2],0)end
        return unpack(result,2)
    end
    highlight._moonflow_selection=true
end

function M.settings(desktop)
    local Overlay=require("desktop.pages.setting.overlay")
    local Host=require("reader.highlight_menu")
    local Settings=require("utils.settings")
    local Row=require("ui.themes.widgets.row")
    local Choice=require("moonflow_home.choice")
    local function refresh()
        if desktop.settings_overlay then desktop.settings_overlay:updateView()end
    end
    local function readerSettings()
        local reader=Settings.get("reader")
        reader.reader_popup_seen=reader.reader_popup_seen or {}
        reader.reader_popup_seen[LOOKUP]=reader.reader_popup_seen[LOOKUP] or {title=_("月读")}
        return reader
    end
    local function locations()
        local reader=readerSettings()
        local known=reader.reader_popup_seen or {}
        local visibility=reader.reader_popup_buttons or {}
        local places=storage().selection_button_places or {}
        local rows={}
        local labels={
            [LOOKUP]=_("月读"),highlight=_("高亮"),add_note=_("添加笔记"),dictionary=_("词典"),
            copy=_("复制"),select=_("选择"),translate=_("翻译"),wikipedia=_("百度百科"),
            ai_explain=_("AI 解释"),xray=_("X-Ray 查询"),search=_("搜索"),
            share=_("书摘"),view_html=_("查看HTML"),qrcode=_("生成二维码"),
        }
        local icons={ [LOOKUP]="dark_mode",highlight="format_ink_highlighter",add_note="note_add",
            dictionary="book",copy="content_copy",translate="translate",ai_explain="auto_awesome" }
        for _index,key in ipairs(Host.order())do
            local id=key
            rows[#rows+1]=function(width)
                local title=labels[id] or (known[id] and known[id].title) or id
                local visible=visibility[id]~=false
                return Choice.row{width=width,title=title,icon=icons[id] or "extension",
                    subtitle=not visible and _("已隐藏") or nil,
                    current=placement(places,id),
                    items={{text=_("首层"),value="main"},{text=_("更多"),value="more"}},
                    on_select=function(value)
                        local data=storage()
                        if type(data.selection_button_places)~="table"then data.selection_button_places={}end
                        if data.selection_button_places[id]~=value then
                            data.selection_button_places[id]=value
                            Settings.saveSource("ext.moonflow")
                            refresh()
                        end
                    end}
            end
        end
        return rows
    end
    local function manage()
        Overlay.push(desktop,{id="feature:ext.moonflow:selection-order",title=_("按钮顺序与显示"),
            sections=function()
                local reader=readerSettings()
                local order=Host.order()
                local enabled,hidden={},{}
                for _,id in ipairs(order)do
                    local list=Host.isEnabled(id) and enabled or hidden
                    list[#list+1]=id
                end
                local Theme=require("ui.themes")
                local Button=require("ui.themes.widgets.button")
                local Group=require("ui/widget/horizontalgroup")
                local Span=require("ui/widget/horizontalspan")
                local function rows(ids,visible)
                    local result={}
                    for index,id in ipairs(ids)do
                        result[#result+1]=function(width)
                            local size=Theme.px(36)
                            local function control(icon,on,callback)
                                return Button:new{icon=icon,variant="ghost",width=size,height=size,
                                    enabled=on,callback=callback}
                            end
                            local function swap(other)
                                local a,b
                                for i,key in ipairs(order)do
                                    if key==id then a=i elseif key==other then b=i end
                                end
                                if not(a and b)then return end
                                order[a],order[b]=order[b],order[a]
                                reader.reader_popup_button_order=order
                                Settings.save("reader",reader);refresh()
                            end
                            local known=reader.reader_popup_seen[id]
                            local gap=Theme.px(4)
                            return Row.widget{width=width,title=known and known.title or id,chevron=false,
                                icon="extension",status=Group:new{align="center",
                                    control(visible and "visibility_off"or "visibility",true,function()
                                        reader.reader_popup_buttons=reader.reader_popup_buttons or {}
                                        reader.reader_popup_buttons[id]=not visible
                                        Settings.save("reader",reader);refresh()
                                    end),
                                    Span:new{width=gap},
                                    control("arrow_upward",visible and index>1,function()swap(ids[index-1])end),
                                    Span:new{width=gap},
                                    control("arrow_downward",visible and index<#ids,function()swap(ids[index+1])end),
                                }}
                        end
                    end
                    return result
                end
                return {{title=_("已启用"),rows=rows(enabled,true)},{title=_("未启用"),rows=rows(hidden,false)}}
            end})
    end
    Overlay.push(desktop,{id="feature:ext.moonflow:selection",title=_("选中菜单"),
        sections=function()
            return {
                {rows={function(width)return Row.widget{width=width,title=_("按钮顺序与显示"),
                    kind="nav",icon="sort",callback=manage}end}},
                {title=_("按键位置"),rows=locations()},
            }
        end})
end

return M
