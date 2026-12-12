-- GPL-3.0-or-later. Optional companion observations; no network or polling.
local Moonflow=require("ui/widget/container/widgetcontainer"):extend{name="moonflow",is_doc_only=false}
function Moonflow:init()
    if self.ui and self.ui.menu then self.ui.menu:registerToMainMenu(self)end
    if self.ui and self.ui.rolling then self:onDispatcherRegisterActions()end
    -- Moon builds its desktop after plugin init and keeps that navigation widget.
    if package.loaded["ui.themes.widgets.tabbar"] then
        local Engine=require("moonflow_engine")
        if Engine.installNavbar() and Engine.config().loading_screen then Engine.attachLoading()end
    end
    local UI=require("ui/uimanager")
    local after_paint=UI.tickAfterNext or UI.nextTick
    after_paint(UI,function()require("moonflow_engine").install()end)
end
function Moonflow:onNetworkConnected()
    local companion=package.loaded["moonflow_home.companion"]
    if not companion or not next(companion.live)then return end
    local options=require("moonflow_home.options")
    if options.get("critter_ai") and options.get("critter_ai_auto") then
        require("ui/uimanager"):nextTick(function()
            require("moonflow_home.reading_ai").prepareVisible()
        end)
    end
end
function Moonflow:onDispatcherRegisterActions()
    require("dispatcher"):registerAction("moonflow_reading_style",{
        category="none",event="MoonflowReadingStyle",title="Moonflow · 正文样式",rolling=true,
    })
end
function Moonflow:onMoonflowReadingStyle()
    local engine=require("moonflow_engine")
    if engine.install() and self.ui and self.ui.rolling then
        require("moonflow_home.reading_style").open(self.ui)
        return true
    end
end
function Moonflow:addToMainMenu(items)
    items.moonflow={text="moonflow",sorting_hint="more_tools",callback=function()
        local Engine=require("moonflow_engine")
        local _=require("moonflow_home.l10n")
        local installed=Engine.install()
        local ok,Viewer=pcall(require,"ui.themes.widgets.text_viewer")
        if ok then
            Viewer:new{title="moonflow "..Engine.VERSION,fullscreen=false,
                text=_(Engine.status()).."\n\n".._("月读 → 设置 → 桌面 → moonflow。")
                    .."\n".._("在首页编辑中可添加像素伴侣与热力图。")}:show()
        elseif not installed then
            require("ui/uimanager"):show(require("ui/widget/infomessage"):new{
                text=_("moonflow 需要安装并启用月读。")})
        end
    end}
end
function Moonflow:onDocSettingsLoad(docSettings,document)
    local loading=package.loaded["moonflow_home.loading"]
    if loading then loading.readSavedMetadata(docSettings,document)end
    local settings=package.loaded["utils.settings"]
    if settings and settings.getSource and settings.getSource("ext.moonflow").layout_default then
        require("moonflow_home.layout_presets").seed(docSettings,document)
    end
    local css=docSettings and docSettings:readSetting("book_style_tweak")
    if type(css)=="string" and css:find("/* moonflow:typeset */",1,true) and css:find("font_id=",1,true)then
        require("moonflow_home.typeset_detail").registerDialogueFont(css)
    end
end
function Moonflow:onReaderReady()
    local loading=package.loaded["moonflow_home.loading"]
    local ui=self.ui
    if loading and ui and ui.document then loading.fillMetadata(ui.document.file,ui.doc_props)end
    local Engine=require("moonflow_engine")
    if not Engine.install()then return end
    if Engine.attachSidebar then Engine.attachSidebar()end
    if Engine.attachLookup then Engine.attachLookup()end
    local file=self.ui and self.ui.document and self.ui.document.file
    if type(file)=="string" and file:find("/moonflow-reading-style-custom",1,true) then
        require("moonflow_home.reading_style").checkDeletedEdition(self.ui)
    end
    require("moonflow_home.panel").attachReaderMenu()
    require("moonflow_home.session").open(self.ui)
    local clock=require("moonflow_home.story_clock")
    if clock.supports(self.ui) then
        require("ui/uimanager"):nextTick(function()
            if clock.supports(self.ui) then clock.attach(self.ui) end
        end)
    end
    if Engine.config().reading_rhythm then
        require("moonflow_home.reading_rhythm").attach(self.ui)
    end
    if require("moonflow_home.options").get("bookends_managed")then
        require("moonflow_home.bookends").readerReady(self.ui)
    end
end
function Moonflow:onPageUpdate(page)
    local rhythm=self.ui and self.ui.moonflow_rhythm
    if rhythm then rhythm:turn(page)end
    if self.ui and self.ui.moonflow_story_clock then require("moonflow_home.story_clock").update(self.ui) end
end
function Moonflow:onPosUpdate(_,page)
    self:onPageUpdate(page)
end
function Moonflow:onDocumentRerendered()
    if self.ui then self.ui.moonflow_ai_excerpt=nil end
    if self.ui and self.ui.moonflow_story_clock then require("moonflow_home.story_clock").update(self.ui, true) end
end
local function closeRoleChat(ui)
    local chat=package.loaded["moonflow_home.role_chat"]
    if chat then chat.cancel(ui)end
end
function Moonflow:onSuspend()
    local rhythm=self.ui and self.ui.moonflow_rhythm
    if rhythm then rhythm:pause()end
    local clock=package.loaded["moonflow_home.story_clock"];if clock then clock.cancel(self.ui)end
    local Sigil=package.loaded["moonflow_home.sigil"]
    if Sigil then Sigil.cancel()end
    closeRoleChat(self.ui)
    local S=package.loaded["moonflow_home.session"];if S then S.pause()end
    local Store=package.loaded["moonflow_home.store"];if Store then Store.flush()end
end
function Moonflow:onResume()
    local rhythm=self.ui and self.ui.moonflow_rhythm
    if rhythm then rhythm:resume()end
    local S=package.loaded["moonflow_home.session"];if S then S.resume()end
end
function Moonflow:onCloseDocument()
    local rhythm=self.ui and self.ui.moonflow_rhythm
    if rhythm then rhythm:detach()end
    local clock=package.loaded["moonflow_home.story_clock"]
    if clock then
        clock.cancel(self.ui)
        if self.ui then clock.syncFooter(self.ui,true) end
    end
    if self.ui then self.ui.moonflow_story_clock=nil end
    closeRoleChat(self.ui)
    local S=package.loaded["moonflow_home.session"];if S then S.close(self.ui)end
    if self.ui then self.ui.moonflow_ai_excerpt=nil end
end
function Moonflow:onExit()
    local rhythm=self.ui and self.ui.moonflow_rhythm
    if rhythm then rhythm:detach()end
    local clock=package.loaded["moonflow_home.story_clock"];if clock then clock.cancel(self.ui)end
    local Sigil=package.loaded["moonflow_home.sigil"]
    if Sigil then Sigil.cancel()end
    closeRoleChat(self.ui)
    local S=package.loaded["moonflow_home.session"];if S then S.close(self.ui)end
    local W=package.loaded["moonflow_home.talk_window"];if W then W.close()end
    local Store=package.loaded["moonflow_home.store"];if Store then Store.flush()end
end
return Moonflow
