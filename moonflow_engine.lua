-- Small extension runtime. Theme and color rendering belong to Moon itself.
local root=require("moonflow_home.paths").getPluginDir()
local Engine={ID="ext.moonflow",VERSION=dofile(root.."_meta.lua").version,installed=false,coverage={}}
local defaults={enabled=true,navbar_style="pill",navbar_labels=true,navbar_compact=false,
    sidebar_style="pill",sidebar_labels=true,sidebar_compact=false,status_text="",status_background="",status_radius=0,
    loading_screen=true,selection_compact=true,reading_rhythm=false}
local styles={native=true,pill=true,line=true,tonal=true,top=true,dot=true,simpleui=true,floating=true}
local config,Settings
function Engine.reload()config=nil end
function Engine.config()
    if config then return config end
    Settings=Settings or require("utils.settings")
    local saved=Settings.getSource(Engine.ID)
    config={}
    for key,value in pairs(defaults)do
        if type(saved[key])==type(value)then config[key]=saved[key]else config[key]=value end
    end
    local radius=config.status_radius
    if radius<0 or radius>24 or radius~=math.floor(radius)then config.status_radius=0 end
    if not styles[config.navbar_style]then config.navbar_style="pill"end
    for _,key in ipairs{"style","labels","compact"}do
        if saved["sidebar_"..key]==nil then config["sidebar_"..key]=config["navbar_"..key]end
    end
    if not styles[config.sidebar_style]then config.sidebar_style="pill"end
    return config
end
function Engine.status()
    if not Engine.installed then return Engine.error or "尚未接入月读"end
    return Engine.config().enabled and "底栏增强已启用" or "已关闭"
end
local function installHooks(hooks)
    local undo={}
    local function assign(object,key,value)
        undo[#undo+1]={object=object,key=key,old=object[key]}
        object[key]=value
    end
    local ok,err=pcall(hooks,assign)
    if not ok then
        for i=#undo,1,-1 do local item=undo[i];item.object[item.key]=item.old end
    end
    return ok,err
end
function Engine.installNavbar()
    if Engine.coverage.navbar then return true end
    local ok,err=installHooks(function(assign)
        Settings=require("utils.settings")
        assert(type(Settings.getSource)=="function"and type(Settings.saveSource)=="function","请更新月读")
        require("moonflow_migrate").run()
        Engine.reload()
        require("moonflow_nav").install(Engine,assign)
    end)
    if not ok then Engine.error="moonflow 未启用："..tostring(err) end
    return ok
end
function Engine.install()
    if Engine.installed then return true end
    if not Engine.installNavbar()then return false end
    local ok,err=installHooks(function(assign)
        require("moonflow_home.statusbar").install(Engine,assign)
        local ok,Ext=pcall(require,"utils.extension")
        if ok and Ext.POINTS and Ext.POINTS["reader.chapter_variant"] then
            require("moonflow_home.reading_style").attach(assign)
        end
        if ok and Ext.POINTS and Ext.POINTS["highlight.buttons"]then
            require("moonflow_home.selection_menu").register(Ext,function()
                return Engine.config().selection_compact
            end)
        end
        if ok and Ext.POINTS and Ext.POINTS["desktop.opened"] then
            Ext.add("desktop.opened",function()
                local loading=package.loaded["moonflow_home.loading"]
                if loading then loading.observeLibrary()end
            end)
        end
        local options=require("moonflow_home.options")
        if options.get("role_chat")then Engine.attachRoleChat()end
        if options.get("ime_clean_style")~="native"then Engine.attachIME()end
        if Engine.config().loading_screen then Engine.attachLoading()end
        require("moonflow_home.panel").attachReaderMenu()
    end)
    if not ok then
        Engine.error="moonflow 未启用："..tostring(err)
        return false
    end
    Engine.installed,Engine.error=true,nil
    require("ui/uimanager"):nextTick(function()
        local ok,err=pcall(function()require("moonflow_home.story_clock").registerBar()end)
        if not ok then require("logger").warn("moonflow reader bar",err)end
    end)
    return true
end
function Engine.attachReflow()
    local installed,reflow_error=pcall(function()require("moonflow_home.reflow").install()end)
    if not installed then require("logger").warn("moonflow reflow",reflow_error)end
end
function Engine.attachLoading()
    if Engine.coverage.loading_screen then return true end
    local ok,installed=pcall(function()
        return require("moonflow_home.loading").install(function()return Engine.config().loading_screen end)
    end)
    if ok and installed then
        require("moonflow_home.loading").observeLibrary()
        Engine.coverage.loading_screen=true
        return true
    end
    require("logger").warn("moonflow opening view unavailable",installed)
    return false
end
function Engine.attachIME()
    if Engine.ime_attached then return end
    Engine.ime_attached=require("moonflow_home.ime_style").install(function(object,key,value)object[key]=value end)
end
function Engine.attachRoleChat()
    if Engine.role_chat_attached then return end
    Engine.role_chat_attached=require("moonflow_home.role_chat").attach(function(object,key,value)object[key]=value end)
end
function Engine.refresh(desktop)
    if not desktop or desktop.closed then return end
    desktop._shell=nil
    desktop:updateView()
    -- Desktop.updateView owns its dirty regions; do not enqueue another refresh.
end
function Engine.set(key,value,desktop)
    if not Engine.install()then return false end
    if defaults[key]==nil or type(defaults[key])~=type(value)then return false end
    if key=="status_radius" and (value<0 or value>24 or value~=math.floor(value))then return false end
    local status_color=key=="status_text" or key=="status_background"
    if status_color and value~="" and not value:match("^%x%x%x%x%x%x$") then return false end
    if(key=="navbar_style"or key=="sidebar_style")and not styles[value]then return false end
    if Engine.config()[key]==value then return true end
    if key=="loading_screen" and value and not Engine.attachLoading()then
        require("ui.themes.widgets.toast"):new{text="当前月读版本无法接入全屏加载页"}:show()
        return false
    end
    Settings.getSource(Engine.ID)[key]=value
    Settings.saveSource(Engine.ID)
    Engine.reload()
    if key=="reading_rhythm" then
        local reader=package.loaded["apps/reader/readerui"]
        local ui=reader and reader.instance
        if ui then
            if value then
                require("moonflow_home.reading_rhythm").attach(ui, true)
            elseif ui.moonflow_rhythm then
                ui.moonflow_rhythm:detach(true)
            end
        end
        if desktop and desktop.settings_overlay then desktop.settings_overlay:updateView()end
    elseif key=="loading_screen"or key=="selection_compact"or key:sub(1,8)=="sidebar_"then
        if desktop and desktop.settings_overlay then desktop.settings_overlay:updateView()end
    elseif status_color or key=="status_radius" then
        if desktop and not desktop.closed then
            if desktop.topbar and desktop.updateTopbar then
                desktop:updateTopbar()
                if desktop.settings_overlay then desktop.settings_overlay:updateView()end
            else
                desktop:updateView()
            end
        end
    else
        Engine.refresh(desktop)
    end
    return true
end
return Engine
