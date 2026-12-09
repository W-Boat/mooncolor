check("only-bottom-bar-hooks-and-settings",function()
    assert(Engine.config().navbar_style=="line"and not Engine.config().navbar_labels)
    assert(Engine.config().loading_screen and not Engine.config().auto_update_check)
    assert(Engine.ID=="ext.moonflow"and saves==0)
    assert(not package.loaded["book.catalog"]and not package.loaded["book.stats_db"]and not package.loaded["moonflow_home.sprite"])
    assert(Theme.current==original.theme and BB.Color8==original.bb)
    local UI=require("ui/uimanager")
    assert(UI.setDirty==original.dirty and UI.close==original.close)
    assert(require("ui.themes.widgets.box").paintTo==original.box)
    for _,name in ipairs{"moonflow_loading","moonflow_update","moonflow_install","moonflow_tools","online.hitokoto"}do
        assert(not package.loaded[name])
    end
end)
check("old-and-malformed-settings-fall-back-without-writing",function()
    saved.sidebar_style="invalid";saved.sidebar_labels="false";saved.navbar_style="unknown"
    Engine.reload();assert(Engine.config().sidebar_style=="pill"and Engine.config().navbar_style=="pill")
    assert(Engine.config().sidebar_labels==true)
    assert(Engine.set("loading_screen",false)and not Engine.set("navbar_style","unknown"))
    saved.sidebar_style=nil;saved.sidebar_labels=nil;saved.navbar_style="line"
    Engine.reload();assert(not Engine.config().sidebar_labels)
end)
for _,theme in ipairs{"paper","bold","soft"}do
 for _,style in ipairs{"pill","line","tonal","top","dot","simpleui","floating"}do
  for _,labels in ipairs{true,false}do
   for _,compact in ipairs{true,false}do
    check(theme.."/"..style.."/labels="..tostring(labels).."/compact="..tostring(compact),function()
        Kit.use(theme);Engine.set("navbar_style",style);Engine.set("navbar_labels",labels);Engine.set("navbar_compact",compact)
        local selected,rect
        local nav=Tabbar.widget{width=601,tabs={{id="home",text="首页",icon="home"},
            {id="library",text="图书馆",icon="menu_book"},{id="settings",text="设置",icon="settings"}},
            active="library",on_tab=function(id,r)selected=id;rect=r end}
        local h=Theme.px(labels and(compact and 56 or 64)or(compact and 40 or 48))
        assert(nav:getSize().w==601 and nav:getSize().h==h and Tabbar.height()==h)
        local taps=test_find(nav,function(w)return w.onTapThemeArea end)
        assert(#taps==3)
        for index,tap in ipairs(taps)do
            local box=style=="tonal"and index==2 and tap[1][1]or nil
            local stack=box and box[1]or tap[1][1]
            local available=box and box.box_h or tap[1].dimen.h
            assert(stack:getSize().h<=available,"content overflow "..stack:getSize().h..">"..available)
        end
        nav:paintTo(Kit.canvas(),0,700)
        taps[2]:onTapThemeArea(taps[2]);assert(not selected,"active tab repeated callback")
        taps[3]:onTapThemeArea(taps[3]);assert(selected=="settings"and rect==taps[3].dimen)
        assert(rect.x+rect.w==(style=="floating"and 601-Theme.px(12)or 601))
        local titles=test_find(nav,function(w)return w.text=="首页"end)
        assert((#titles>0)==labels)
        if not labels then
            local holds=test_find(nav,function(w)return w.onMoonNavHold end)
            local before=#Kit.shown;holds[1]:onMoonNavHold(holds[1]);assert(#Kit.shown==before+1)
        end
    end)
   end
  end
 end
end
check("styles-have-distinct-indicators-and-fixed-height",function()
    Kit.use("paper");Engine.set("navbar_labels",true);Engine.set("navbar_compact",false)
    local signatures={}
    for _,style in ipairs{"pill","line","tonal","top","dot","simpleui","floating"}do
        Engine.set("navbar_style",style)
        local nav=Tabbar.widget{width=600,tabs={{id="a",text="首页",icon="home"}},active="a"}
        local bb=Kit.canvas();nav:paintTo(bb,0,0)
        local parts={}
        for _,op in ipairs(bb.ops)do parts[#parts+1]=table.concat({op.op,op.x,op.y,op.w,op.h,op.r or 0},":")end
        local sig=table.concat(parts,"|");assert(not signatures[sig],"identical style "..style);signatures[sig]=true
    end
end)
check("native-hold-icon-file-and-explicit-labels-are-preserved",function()
    local Icon=require("ui.themes.widgets.icon");local widget=Icon.widget;local passed
    Icon.widget=function(opts)passed=opts.file;return widget(opts)end
    local held
    local nav=Tabbar.widget{width=600,show_labels=false,tabs={{id="a",text="首页",icon="home",icon_file="custom.png"}},
        active="a",on_hold=function(id)held=id end}
    assert(passed=="custom.png")
    assert(#test_find(nav,function(w)return w.text=="首页"end)==0)
    local holds=test_find(nav,function(w)return w.onMoonNavHold end)
    holds[1]:onMoonNavHold(holds[1]);assert(held=="a")
    Icon.widget=widget
end)
check("sidebar-context-and-native-page-tabs",function()
    Engine.set("navbar_labels",true);Engine.set("navbar_compact",false)
    Engine.set("sidebar_labels",false);Engine.set("sidebar_compact",true);Engine.set("sidebar_style","dot")
    local plainHeight=Tabbar.plainHeight and Tabbar.plainHeight()
    local sidebar={render=function(self)
        self.h=Tabbar.plainHeight and Tabbar.plainHeight()or Tabbar.height()
        local build=Tabbar.plain or Tabbar.widget
        self.bar=build{width=510,tabs={{id="info",text="信息",icon="info"}},active="info"}
        if self.raise then error("render failed")end
    end}
    local old=package.loaded["features.sidebar"];package.loaded["features.sidebar"]=sidebar
    Engine.attachSidebar();Engine.attachSidebar();sidebar:render()
    assert(sidebar.h==Theme.px(40)and sidebar.bar:getSize().h==Theme.px(40))
    assert(#test_find(sidebar.bar,function(w)return w.text=="信息"end)==0)
    assert(Tabbar.height()==Theme.px(64))
    if Tabbar.plainHeight then assert(Tabbar.plainHeight()==plainHeight)end
    sidebar.raise=true;assert(not pcall(sidebar.render,sidebar))
    assert(Tabbar.height()==Theme.px(64))
    if Tabbar.plainHeight then assert(Tabbar.plainHeight()==plainHeight)end
    package.loaded["features.sidebar"]=old
end)
check("lookup tabs inherit reading style without restyling other modals",function()
    local name="features.rare.lookup"
    local old=package.loaded[name]
    local lookup={}
    function lookup:rebuild(native)
        local bar=Tabbar.plain or Tabbar.widget
        self.bar=bar{width=360,height=Theme.px(70),tabs={
            {id="dict",text="词典",icon="dictionary"},{id="ai",text="AI",icon="auto_awesome"}},
            active="dict",on_tab=function(id)self.selected=id end}
        if native then error("broken query")end
    end
    package.loaded[name]=lookup
    Engine.attachLookup()
    lookup:rebuild()
    assert(lookup.bar:getSize().h==Theme.px(40))
    assert(#test_find(lookup.bar,function(w)return w.text=="词典"end)==0)
    local taps=test_find(lookup.bar,function(w)return type(w.onTapThemeArea)=="function"end)
    assert(#taps==2)
    lookup.bar:paintTo(Kit.canvas(),0,0);taps[2]:onTapThemeArea(taps[2]);assert(lookup.selected=="ai")
    assert(not pcall(lookup.rebuild,lookup,true) and Tabbar.height()==Theme.px(64))
    Engine.set("sidebar_style","native");lookup:rebuild();assert(lookup.bar:getSize().h==Theme.px(70))
    Engine.set("sidebar_style","dot")
    package.loaded[name]=old
end)
check("official-theme-color-follows-without-patching-or-reloading",function()
    if not Theme.color then return end
    Kit.use("paper");Kit.color_enabled=true
    for _,preset in ipairs{"ocean","garden","clay"}do
        Kit.display.theme_preset=preset
        local accent=Theme.current().color.navigation or Theme.current().color.accent
        assert(accent~=nil)
        local nav=Tabbar.widget{width=600,tabs={{id="a",text="首页",icon="home"}},active="a"}
        assert(#test_find(nav,function(w)return w.fgcolor==accent end)>0)
        nav:paintTo(Kit.canvas(),0,0)
    end
    Kit.color_enabled=false
end)
check("disable-restores-native-layout-and-unchanged-settings-do-not-refresh",function()
    local before=saves
    assert(Engine.set("navbar_labels",Engine.config().navbar_labels,{updateView=function()error("rebuild")end}))
    assert(saves==before)
    Engine.set("enabled",false)
    assert(Tabbar.height()==original.height())
    local opts={width=600,tabs={{id="a",text="首页",icon="home"}},active="a"}
    local a,b=Tabbar.widget(opts),original.widget(opts)
    assert(a:getSize().h==b:getSize().h)
    Engine.set("enabled",true)
end)
check("changing reader sidebar preference refreshes only its settings overlay",function()
    local refreshed=0
    local desktop={updateView=function()error("desktop rebuild")end,
        settings_overlay={updateView=function()refreshed=refreshed+1 end}}
    local previous=Engine.config().sidebar_labels
    Engine.set("sidebar_labels",not previous,desktop)
    assert(refreshed==1 and Engine.config().sidebar_labels~=previous)
    Engine.set("sidebar_labels",previous,desktop)
    assert(refreshed==2 and Engine.config().sidebar_labels==previous)
end)
check("settings-and-main-only-expose-requested-features",function()
    local desc=dofile(PLUGIN_ROOT.."/moon_source.lua")
    local sections=desc.provides.features.setting.entries({updateView=function()end})[1].page.sections()
    assert(#sections==7 and #sections[1].rows==4 and #sections[2].rows==3 and #sections[3].rows==1 and #sections[6].rows==4)
    local hasColorScreen=Device.hasColorScreen
    Device.hasColorScreen=function()return true end
    local color=desc.provides.features.setting.entries({updateView=function()end})[1].page.sections()
    assert(#color==7 and #color[3].rows==3)
    Device.hasColorScreen=hasColorScreen
    assert(#desc.provides.home_widgets==3 and not package.loaded["moonflow_home.critter"] and not package.loaded["moonflow_home.lyrics"])
    assert(desc.provides.features.panel=="moonflow_home.copilot")
    local sheet=require("ui.themes.widgets.list");local new=sheet.new;local choice
    local row=require("ui.themes.widgets.row");local rowWidget=row.widget
    row.widget=function(opts)choice=opts;return opts end
    Engine.set("navbar_style","native")
    sections[1].rows[3](600)
    local list
    sheet.new=function(_,opts)list=opts;return {show=function()end}end
    choice.callback();assert(#list.items==8)
    for _,item in ipairs(list.items)do list.on_select(item.value)end
    assert(Engine.config().navbar_style=="floating")
    sheet.new=new;row.widget=rowWidget
    local Main=dofile(PLUGIN_ROOT.."/main.lua")
    assert(type(Main.onNetworkConnected)=="function")
    for _,method in ipairs{"onMoonflowTools"}do
        assert(not Main[method],method)
    end
    local items={};Main:addToMainMenu(items);assert(items.moonflow and not items.moonflow_tools)
    local before=#Kit.scheduled
    Main:init()
    for i=1,100 do Engine.config()end
    assert(#Kit.scheduled==before)
end)

check("reader panel replaces old Moonflow buttons in place and preserves user ordering",function()
    local mod="features.panel.reader"
    local old=package.loaded[mod]
    local Settings=require("utils.settings")
    local get,save=Settings.get,Settings.save
    local marker=saved.reader_tools_grouped
    saved.reader_tools_grouped=nil
    local panel_config,flushes={quick_panel_reader_actions={
        "toc","ext.moonflow.reading_style","reflow","ext.moonflow.story_clock","ext.moonflow.sigil","settings",
    }},0
    local actions={"toc","ext.moonflow.tools","reflow","settings"}
    package.loaded[mod]={options=function()
        local options={}
        for i,id in ipairs(actions)do
            options[i]={id=id,position=i<=2 and i or nil}
        end
        return options
    end}
    Settings.get=function(section)
        if section=="features.panel" then return panel_config end
        return get(section)
    end
    Settings.save=function(section,config)assert(section=="features.panel" and config==panel_config);flushes=flushes+1 end
    local Copilot=require("moonflow_home.copilot")
    Copilot.syncReaderActions()
    assert(table.concat(panel_config.quick_panel_reader_actions,",")==table.concat(actions,","))
    panel_config.quick_panel_reader_actions={"toc"}
    Copilot.syncReaderActions()
    assert(flushes==1 and #panel_config.quick_panel_reader_actions==1)
    local overlayName="desktop.pages.setting.overlay"
    local Overlay=package.loaded[overlayName]
    local panelSettings="features.panel.setting"
    local previous=package.loaded[panelSettings]
    local nativePage={title="阅读快捷面板"}
    package.loaded[panelSettings]={entries=function()
        return {{id="desktop",page={}},{id="reader",page=nativePage}}
    end}
    local page
    package.loaded[overlayName]={push=function(_,spec)page=spec end}
    Copilot.readerSettings({})
    assert(page==nativePage)
    package.loaded[panelSettings]=previous
    package.loaded[overlayName]=Overlay
    saved.reader_tools_grouped=marker
    Settings.get,Settings.save,package.loaded[mod]=get,save,old
end)

check("reader lights use Moon sliders, skip edit mode, and limit refresh to normal UI",function()
    local touch="ui/widget/touchmenu"
    local lights="features.panel.desktop"
    local sliders="features.panel.widget.slider"
    local old={package.loaded[touch],package.loaded[lights],package.loaded[sliders]}
    local UI=require("ui/uimanager")
    local dirty=UI.setDirty
    local mode,rect,level
    UI.setDirty=function(_,_,refresh)mode,rect=refresh()end
    package.loaded[lights]={
        sliders=function()return {{kind="brightness",min=0,max=100,floor=1,value=50},
            {kind="warmth",min=0,max=10,floor=0,value=5}}end,
        setLevel=function(kind,fraction)level=kind..fraction end,
    }
    package.loaded[sliders]={new=function(_,opts)return opts end}
    local TouchMenu={init=function()end,updateItems=function(self)
        UI:setDirty(self.show_parent,function()return "flashui",self.dimen end)
    end}
    package.loaded[touch]=TouchMenu
    require("moonflow_home.panel").attachReaderMenu()
    local function group()return {resetLayout=function(self)self.reset=true end}end
    local content=group()
    local body={name="book_quick_panel_body",width=600,dimen={h=100},content}
    local panel={box_h=120,dimen={h=120},body}
    local outer=group();outer[1]=panel
    local menu=setmetatable({show_parent={},dimen={h=160},item_group=outer,item_table={_book_reader_panel=true}},
        {__index=TouchMenu})
    body.editing=true;menu:updateItems()
    assert(#content==0 and mode=="ui")
    body.editing=false;menu:updateItems()
    assert(#content==3 and rect.h>160 and body.dimen.h==100+rect.h-160)
    content[2].on_level(content[2].kind,.5)
    assert(level=="brightness0.5" and content[3].kind=="warmth")
    menu:updateItems();assert(#content==3)
    menu.item_table={_book_quick_panel=true};menu:updateItems();assert(mode=="flashui")
    UI.setDirty=dirty
    package.loaded[touch],package.loaded[lights],package.loaded[sliders]=unpack(old,1,3)
end)

check("reader menu keeps a single Moon panel and leaves desktop menu intact",function()
    local name="ui/widget/touchmenu"
    local old=package.loaded[name]
    local TouchMenu={init=function(self)return self.last_index end}
    package.loaded[name]=TouchMenu
    local Panel=require("moonflow_home.panel")
    Panel.attachReaderMenu()
    Panel.attachReaderMenu()
    local reader={_book_reader_panel=true}
    local desktop={_book_quick_panel=true}
    local stock={id="settings"}
    local tabs={reader,desktop,stock}
    local menu={tab_item_table=tabs,last_index=2}
    assert(TouchMenu.init(menu)==1)
    assert(#menu.tab_item_table==2 and menu.tab_item_table[1]==reader and menu.tab_item_table[2]==stock)
    assert(#tabs==3,"native registry indices remain stable")
    menu={tab_item_table=tabs,last_index=3}
    assert(TouchMenu.init(menu)==2)
    local home={tab_item_table={desktop,stock},last_index=2}
    assert(TouchMenu.init(home)==2 and #home.tab_item_table==2 and home.tab_item_table[1]==desktop)
    package.loaded[name]=old
end)
