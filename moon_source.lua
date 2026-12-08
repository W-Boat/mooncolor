local Engine=require("moonflow_engine")
local _=require("moonflow_home.l10n")
local function entries(desktop)
    Engine.install()
    local function row(opts)return require("ui.themes.widgets.row").widget(opts)end
    local function toggle(key,title,subtitle)
        return function(width)return row{width=width,title=title,subtitle=subtitle,
            toggle=Engine.config()[key],callback=function()Engine.set(key,not Engine.config()[key],desktop)end}end
    end
    local function selectRow(key,title,choices)
        return function(width)
            local items={}
            for _idx,item in ipairs(choices)do items[#items+1]={text=_(item.text),value=item.id}end
            local Row=require("ui.themes.widgets.row")
            local current=Engine.config()[key]
            local function apply(id)Engine.set(key,id,desktop)end
            if Row.choice then return Row.choice{width=width,title=_(title),items=items,current=current,on_select=apply}end
            local status
            for _idx,item in ipairs(items)do if item.value==current then status=item.text end end
            return Row.widget{width=width,title=_(title),status=status,callback=function()
                require("ui.themes.widgets.list"):new{title=_(title),items=items,current=current,centered=true,on_select=apply}:show()
            end}
        end
    end
    local styles={{id="native",text="月读原样式"},{id="pill",text="胶囊高亮"},{id="line",text="底部短线"},
        {id="tonal",text="圆角色块"},{id="top",text="顶部指示线"},{id="dot",text="圆点指示"},
        {id="simpleui",text="SimpleUI 通栏指示线"},{id="floating",text="SimpleUI 悬浮圆角"}}
    return {{group="desktop",order=310,id="appearance",icon="navigation",
        title="moonflow",subtitle="底栏 · 像素伴侣 · 热力图 · "..Engine.VERSION,
        page={title="moonflow",sections=function()
            local sections={{title="桌面底栏",rows={
                toggle("enabled","启用底栏增强",Engine.status()),
                toggle("navbar_labels","显示文字","关闭后仅显示图标，长按查看名称"),
                selectRow("navbar_style","底栏样式",styles),
                toggle("navbar_compact","紧凑布局","缩小底栏高度与图标，增加内容空间"),
            }},{title="阅读侧栏底栏",rows={
                toggle("sidebar_labels","显示文字","可与桌面底栏分别设置"),
                selectRow("sidebar_style","侧栏底栏样式",styles),
                toggle("sidebar_compact","紧凑布局","仅影响阅读侧栏，不改变桌面尺寸"),
            }},{title=_("彩屏状态栏"),rows=require("moonflow_home.statusbar").rows(Engine,desktop)},
            {title="可选首页组件",rows={
                function(width)return row{width=width,title=_("像素读书伴侣"),icon="pets",kind="nav",
                    subtitle=_("外观、发言字体、阅读目标与副驾驶"),
                    callback=function()require("moonflow_home.critter"):new():showSettings(desktop)end}end,
                function(width)return row{width=width,title=_("阅读热力图 · SimpleUI"),subtitle="首页编辑 → 添加组件 → 统计；保留月读原生热力图",
                    callback=function()
                        require("moonflow_home.heatmap").settings(function()Engine.refresh(desktop)end)
                    end}end,
            }},{title=_("输入法外观"),rows=require("moonflow_home.keyboard_skin").rows()},
            {title=_("版本与维护"),rows={
                function(width)return row{width=width,title=_("当前版本"),status=Engine.VERSION,chevron=false}end,
                function(width)return row{width=width,title=_("检查更新"),icon="system_update",
                    callback=function()require("moonflow_home.market").open(desktop)end}end,
            }}}
            local game=require("moonflow_home.liferestart")
            if game.available() then
                table.insert(sections,#sections,{title=_("游戏"),rows={
                    function(width)return row{width=width,title=_("人生重开"),icon="sports_esports",
                        callback=function()game.open()end}end,
                }})
            end
            if not game.available() then
                sections[#sections].rows[#sections[#sections].rows+1]=function(width)
                    return row{width=width,title=_("人生重开"),chevron=false,
                        subtitle=_("安装联合包中的 liferestart.koplugin 后重启 KOReader")}
                end
            end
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
    },features={setting={entries=entries},panel="moonflow_home.copilot",hooks={onReaderReady=function()
        if Engine.attachSidebar then Engine.attachSidebar()end
        require("moonflow_home.panel").attach(false)
    end}}}}
