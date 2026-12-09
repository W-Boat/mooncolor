local Engine=require("moonflow_engine")
local _=require("moonflow_home.l10n")
local function entries(desktop)
    Engine.install()
    local function row(opts)return require("ui.themes.widgets.row").widget(opts)end
    local function toggle(key,title,subtitle,icon)
        return function(width)return row{width=width,title=title,subtitle=subtitle,icon=icon,
            toggle=Engine.config()[key],callback=function()Engine.set(key,not Engine.config()[key],desktop)end}end
    end
    local function selectRow(key,title,choices)
        return function(width)
            local items={}
            for _idx,item in ipairs(choices)do items[#items+1]={text=_(item.text),value=item.id}end
            local Row=require("ui.themes.widgets.row")
            local current=Engine.config()[key]
            local function apply(id)Engine.set(key,id,desktop)end
            if Row.choice then return Row.choice{width=width,title=_(title),icon="palette",items=items,current=current,on_select=apply}end
            local status
            for _idx,item in ipairs(items)do if item.value==current then status=item.text end end
            return Row.widget{width=width,title=_(title),icon="palette",status=status,callback=function()
                require("ui.themes.widgets.list"):new{title=_(title),items=items,current=current,centered=true,on_select=apply}:show()
            end}
        end
    end
    local styles={{id="native",text="月读原样式"},{id="pill",text="胶囊高亮"},{id="line",text="底部短线"},
        {id="tonal",text="圆角色块"},{id="top",text="顶部指示线"},{id="dot",text="圆点指示"},
        {id="simpleui",text="SimpleUI 通栏指示线"},{id="floating",text="SimpleUI 悬浮圆角"}}
    return {{group="device",order=310,id="appearance",icon="dark_mode",
        title="Moonflow",subtitle="流动的是月光还是你的眼睛",
        page={title="moonflow",sections=function()
            local sections={{title="桌面底栏",rows={
                toggle("enabled","启用底栏增强",Engine.status(),"bottom_navigation"),
                toggle("navbar_labels","显示文字","关闭后仅显示图标，长按查看名称","text_fields"),
                selectRow("navbar_style","底栏样式",styles),
                toggle("navbar_compact","紧凑布局","缩小底栏高度与图标，增加内容空间","density_small"),
            }},{title="阅读侧栏与查询面板底栏",rows={
                toggle("sidebar_labels","显示文字",nil,"text_fields"),
                selectRow("sidebar_style","阅读底栏样式",styles),
                toggle("sidebar_compact","紧凑布局",nil,"density_small"),
            }},
            {title="可选首页组件",rows={
                function(width)return row{width=width,title=_("像素读书伴侣"),icon="pets",kind="nav",
                    subtitle=_("外观、发言字体、阅读目标与副驾驶"),
                    callback=function()require("moonflow_home.critter"):new():showSettings(desktop)end}end,
                function(width)return row{width=width,title=_("阅读热力图 · SimpleUI"),icon="local_fire_department",kind="nav",
                    status=require("moonflow_home.heatmap").styleName(),
                    callback=function()
                        local Heatmap=require("moonflow_home.heatmap")
                        Heatmap.settings(Heatmap.refreshVisible,desktop)
                    end}end,
                function(width)
                    local Lyrics=require("moonflow_home.lyrics")
                    local address=Lyrics.config()
                    return row{width=width,title="InkLyrics 歌词",icon="music_note",kind="nav",
                        status=address~="" and address or "设置电脑地址",callback=function()
                            Lyrics.settings(function()if desktop.settings_overlay then desktop.settings_overlay:updateView()end end)
                        end}
                end,
            }},
            {title=_("阅读扩展"),rows={
                function(width)return row{width=width,title=_("管理阅读快捷按钮"),icon="dashboard",kind="nav",
                    callback=function()require("moonflow_home.copilot").readerSettings(desktop)end}end,
                toggle("reading_rhythm",_("段落呼吸灯 · Beta"),_("用跟随主题色的页顶细线显示翻页节奏"),"monitor_heart"),
                function(width)return row{width=width,title=_("阅读时区 · Beta"),kind="nav",icon="hourglass_top",
                    subtitle=_("从阅读快捷面板生成，在月读页眉或页脚添加"),
                    callback=function()require("moonflow_home.story_clock").settings(desktop)end}end,
                toggle("selection_compact",_("精简选中菜单"),_("低频操作移到「更多」"),"more_horiz"),
                function(width)return row{width=width,title=_("自定义选中菜单"),kind="nav",icon="sort",
                    callback=function()require("moonflow_home.selection_menu").settings(desktop)end}end,
                function(width)return row{width=width,title=_("全屏书籍加载页"),icon="hourglass_top",
                    toggle=Engine.config().loading_screen,callback=function()
                        Engine.set("loading_screen",not Engine.config().loading_screen,desktop)
                    end}end,
                function(width)
                    local O=require("moonflow_home.options")
                    return row{width=width,title=_("与书中角色对话"),icon="chat",
                        subtitle=_("阅读快捷面板和 X-Ray 人物详情，使用月读 AI"),
                        toggle=O.get("role_chat"),callback=function()
                            local enable=not O.get("role_chat")
                            if O.set("role_chat",enable)then
                                if enable then Engine.attachRoleChat()end
                                if desktop.settings_overlay then desktop.settings_overlay:updateView()end
                            end
                        end}
                end,
                function(width)return require("moonflow_home.bookends").row(width,desktop)end,
                function(width)
                    local O=require("moonflow_home.options")
                    return require("moonflow_home.choice").row{width=width,title=_("月读输入法外观"),
                        icon="keyboard",subtitle=_("候选栏和键帽样式，重新打开键盘生效"),
                        current=O.get("ime_clean_style"),
                        items={{value="native",text=_("月读原样式")},{value="white",text=_("纯白平面")},
                            {value="theme",text=_("跟随月读主题")}},
                        on_select=function(style)
                            if O.set("ime_clean_style",style)then
                                if style~="native"then Engine.attachIME()end
                                if desktop.settings_overlay then desktop.settings_overlay:updateView()end
                            end
                        end}
                end,
                function(width)
                    local O=require("moonflow_home.options")
                    local enabled=O.get("ime_clean_style")~="native"
                    return row{width=width,title=_("键盘按键圆角"),icon="rounded_corner",enabled=enabled,
                        status=enabled and tostring(O.get("ime_key_radius"))or _("使用月读原样式"),
                        callback=enabled and function()
                            O.number(_("键盘按键圆角"),"ime_key_radius",0,16,function()
                                if desktop and desktop.settings_overlay then desktop.settings_overlay:updateView()end
                            end)
                        end or nil}
                end,
                function(width)return row{width=width,title=_("正文样式"),icon="format_quote",kind="nav",
                    subtitle=_("内置预设、AI 新建与恢复原文"),
                    callback=function()require("moonflow_home.reading_style").open(nil,desktop)end}end,
            }},
            {title=_("EPUB 工具"),rows={
                function(width)return row{width=width,title=_("连接 Sigil"),kind="nav",icon="wifi_find",
                    callback=function()require("moonflow_home.sigil").open(desktop)end}end,
                function(width)return row{width=width,title=_("Markdown 转为 EPUB"),kind="nav",icon="markdown",
                    callback=function()require("moonflow_home.reflow").pickMarkdown(desktop)end}end,
                function(width)
                    local Options=require("moonflow_home.options")
                    return row{width=width,title=_("默认选中当前阅读样式"),icon="palette",toggle=Options.get("reflow_embed_styles"),
                        callback=function()
                            Options.set("reflow_embed_styles",not Options.get("reflow_embed_styles"))
                            if desktop.settings_overlay then desktop.settings_overlay:updateView()end
                        end}
                end,
                function(width)
                    local Options=require("moonflow_home.options")
                    return row{width=width,title=_("重建时选择 TXT 分章规则"),icon="format_list_numbered",
                        toggle=Options.get("reflow_ask_chapters"),callback=function()
                            Options.set("reflow_ask_chapters",not Options.get("reflow_ask_chapters"))
                            if desktop.settings_overlay then desktop.settings_overlay:updateView()end
                        end}
                end,
            }},
            {title=_("版本与维护"),rows={
                function(width)return row{width=width,title=_("当前版本"),icon="info",status=Engine.VERSION,chevron=false}end,
                function(width)return row{width=width,title=_("检查更新"),icon="system_update",
                    callback=function()require("moonflow_home.market").open(desktop)end}end,
            }}}
            local statusbar=require("moonflow_home.statusbar")
            table.insert(sections,3,{title=_("状态栏"),rows=statusbar.rows(Engine,desktop)})
            return sections
        end}}}
end
-- Metadata is safe during plugin discovery. Home classes and statistics load
-- only when Moon opens its home component registry, never on reader menus.
local function home(id,label,icon,category,module)
    return setmetatable({id=Engine.ID.."."..id,label=_(label),icon=icon,category=category},
        {__index=function(_,key)return require(module)[key]end})
end
return {api=1,id=Engine.ID,version=Engine.VERSION,
    provides={source=false,home_widgets={
        home("critter","像素读书伴侣","pets","daily","moonflow_home.critter"),
        home("heatmap","阅读热力图 · SimpleUI","calendar_view_month","stats","moonflow_home.heatmap"),
        home("lyrics","正在播放 · InkLyrics","music_note","daily","moonflow_home.lyrics_widget"),
    },features={setting={entries=entries},panel="moonflow_home.copilot",lockscreen="moonflow_home.lunar_lock",hooks={onReaderReady=function(plugin)
        if Engine.attachSidebar then Engine.attachSidebar()end
        if Engine.attachLookup then Engine.attachLookup()end
        Engine.attachReflow()
        local panel=require("moonflow_home.panel")
        panel.attachReaderMenu()
        panel.attach(false)
        local ui=plugin and plugin.ui
        require("ui/uimanager"):nextTick(function()
            if ui and ui.document then require("moonflow_home.copilot").syncReaderActions()end
        end)
        if ui and ui.highlight then
            local function attach()
                require("moonflow_home.selection_menu").attach(ui.highlight,function()
                    return Engine.config().selection_compact
                end)
            end
            -- Moon installs its highlight menu after emitting reader.ready.
            if ui.registerPostReaderReadyCallback then ui:registerPostReaderReadyCallback(attach)
            else attach()end
        end
    end}}}}
