local M={minimum="5.31.0"}
local function version(value)
    local a,b,c=tostring(value):match("^v?(%d+)%.(%d+)%.(%d+)$")
    return a and tonumber(a)*1000000+tonumber(b)*1000+tonumber(c)or 0
end
function M.status(ui)
    local ok,Loader=pcall(require,"pluginloader")
    if not ok then return nil,"请安装并启用 Bookends "..M.minimum end
    local installed
    for _,item in ipairs(Loader.enabled_plugins or {})do
        if item.name=="bookends"then installed=item;break end
    end
    if not installed then return nil,"请安装并启用 Bookends "..M.minimum end
    if version(installed.version)<version(M.minimum)then
        return nil,"请更新 Bookends 至 "..M.minimum
    end
    local reader=package.loaded["apps/reader/readerui"]
    ui=ui or reader and reader.instance
    local instance=ui and ui.document and (ui.bookends or Loader.getPluginInstance and Loader:getPluginInstance("bookends"))
    if not instance or instance.ui~=ui or type(instance.buildMainMenu)~="function"then
        return nil,"打开一本书后，从阅读快捷面板进入"
    end
    return instance,"Bookends "..installed.version
end
local function restore(ui)
    local entry=ui._moonflow_bookends_bars
    if not entry then return end
    ui._moonflow_bookends_bars=nil
    local modules=ui.view and ui.view.view_modules
    if modules and not modules.book_bars then modules.book_bars=entry end
    if ui.document then
        if entry.applyPreferences then entry.applyPreferences(ui)end
        if entry.startClock then entry:startClock()end
    end
end
function M.sync(ui)
    if not ui or not ui.document then return end
    local instance=M.status(ui)
    if not instance or not instance.enabled or not require("moonflow_home.options").get("bookends_managed")then
        restore(ui)
        return
    end
    local modules=ui.view and ui.view.view_modules
    local bars=modules and modules.book_bars
    if not bars then return end
    ui._moonflow_bookends_bars=bars
    modules.book_bars=nil
    if bars.stopClock then bars:stopClock()end
    if bars.setSystemTop then
        local event=bars.events and bars.events.SetStatusLine
        if event then bars.events.SetStatusLine=function()end end
        local ok,err=pcall(bars.setSystemTop,ui,false)
        if event then bars.events.SetStatusLine=event end
        if not ok then require("logger").warn("moonflow Bookends header:",err)end
    end
    if bars.setSystemBottom then
        local footer_mode=G_reader_settings:readSetting("reader_footer_mode")
        bars.setSystemBottom(ui,false)
        if footer_mode==nil then G_reader_settings:delSetting("reader_footer_mode")
        else G_reader_settings:saveSetting("reader_footer_mode",footer_mode)end
    end
    if ui.document._book_bars_top_reserve and ui.document._book_bars_top_reserve~=0
            and ui.typeset then
        ui.document._book_bars_top_reserve=0
        ui:handleEvent(require("ui/event"):new("SetPageMargins",ui.typeset.unscaled_margins))
    end
end
local function observe(instance)
    if instance._moonflow_bookends_observed then return end
    local markDirty=instance.markDirty
    if type(markDirty)~="function"then return end
    instance._moonflow_bookends_observed=true
    instance.markDirty=function(self,...)
        if self.enabled~=self._moonflow_bookends_enabled then
            self._moonflow_bookends_enabled=self.enabled
            M.sync(self.ui)
        end
        return markDirty(self,...)
    end
end
function M.readerReady(ui)
    local UI=require("ui/uimanager")
    UI:nextTick(function()
        local instance=M.status(ui)
        if instance then observe(instance);M.sync(ui);instance:markDirty()end
    end)
end
local function value(item,key)
    local fn=item[key.."_func"]
    if not fn then return item[key]end
    local ok,v=pcall(fn)
    if ok then return v end
end
function M.open(ui,desktop)
    local instance,reason=M.status(ui)
    if not instance then
        require("ui.themes.widgets.toast"):new{text=reason}:show()
        return
    end
    ui=instance.ui
    observe(instance)
    local Overlay=require("desktop.pages.setting.overlay")
    desktop=desktop or require("desktop.pages.setting").host(nil)
    local O=require("moonflow_home.options")
    local Row=require("ui.themes.widgets.row")
    local function open(title,build,is_root)
        local spec={title=title}
        spec.sections=function()
            local rows={}
            local function update()
                M.sync(ui)
                if desktop.settings_overlay then desktop.settings_overlay:updateView()end
            end
            if is_root then rows[1]=function(width)
                return Row.widget{width=width,title="由 Bookends 接管阅读栏",
                    subtitle="Bookends 开启时暂停月读页眉页脚",toggle=O.get("bookends_managed"),
                    callback=function()
                        O.set("bookends_managed",not O.get("bookends_managed"))
                        update()
                        instance:markDirty()
                    end}
            end end
            local bridge={updateItems=update}
            function bridge:onClose()
                if desktop.settings_overlay then desktop.settings_overlay:close()end
            end
            local ok,items=pcall(build)
            if not ok then
                rows[#rows+1]=function(width)return Row.widget{width=width,title="无法加载 Bookends 设置",enabled=false}end
                return {{rows=rows}}
            end
            for _,item in ipairs(items or {})do
                local label=value(item,"text")
                if type(label)=="string"and label~="" then rows[#rows+1]=function(width)
                    local enabled=value(item,"enabled")~=false
                    local sub=item.sub_item_table_func or item.sub_item_table
                    local callback=item.callback
                    local function invoke(fn)
                        return function()
                            local acted,err=pcall(fn,bridge)
                            if not acted then
                                require("logger").warn("moonflow Bookends:",err)
                                require("ui.themes.widgets.toast"):new{text="此设置请从 Bookends 原生菜单打开"}:show()
                            end
                            update()
                        end
                    end
                    return Row.widget{width=width,title=label,enabled=enabled and (sub~=nil or callback~=nil),
                        status=value(item,"checked")and "✓"or nil,status_on=true,kind=sub and "nav"or nil,
                        hold_callback=item.hold_callback and invoke(item.hold_callback),
                        callback=sub and function()
                            open(label,type(sub)=="function"and sub or function()return sub end)
                        end or callback and invoke(callback)}
                end end
            end
            return {{rows=rows}}
        end
        Overlay.push(desktop,spec)
    end
    open("Bookends 页眉页脚",function()return instance:buildMainMenu()end,true)
end
function M.row(width,desktop)
    local instance,reason=M.status()
    return require("ui.themes.widgets.row").widget{width=width,title="Bookends 页眉页脚",
        icon="view_agenda",kind="nav",enabled=instance~=nil,subtitle=reason,
        callback=instance and function()M.open(instance.ui,desktop)end}
end
return M
