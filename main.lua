-- GPL-3.0-or-later. Optional companion observations; no network or polling.
local Moonflow=require("ui/widget/container/widgetcontainer"):extend{name="moonflow",is_doc_only=false}
function Moonflow:init()
    if self.ui and self.ui.menu then self.ui.menu:registerToMainMenu(self)end
    if self.ui and self.ui.rolling then self:onDispatcherRegisterActions()end
    require("ui/uimanager"):nextTick(function()
        local Engine=require("moonflow_engine")
        local first=not Engine.installed
        if not Engine.install()then return end
        local owner=self.ui and(self.ui.book or self.ui.moon)
        if first then Engine.refresh(owner and owner.desktop)end
    end)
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
    local Engine=require("moonflow_engine")
    if not Engine.install()then return end
    if Engine.attachSidebar then Engine.attachSidebar()end
    if Engine.attachLookup then Engine.attachLookup()end
    local file=self.ui and self.ui.document and self.ui.document.file
    if type(file)=="string" and file:find("/moonflow-reading-style-custom",1,true) then
        require("moonflow_home.reading_style").checkDeletedEdition(self.ui)
    end
    require("moonflow_home.panel").attach(false)
    require("moonflow_home.session").open(self.ui)
    if require("moonflow_home.options").get("bookends_managed")then
        require("moonflow_home.bookends").readerReady(self.ui)
    end
end
local function closeRoleChat(ui)
    local chat=package.loaded["moonflow_home.role_chat"]
    if chat then chat.cancel(ui)end
end
function Moonflow:onSuspend()
    local Sigil=package.loaded["moonflow_home.sigil"]
    if Sigil then Sigil.cancel()end
    closeRoleChat(self.ui)
    local S=package.loaded["moonflow_home.session"];if S then S.pause()end
    local Store=package.loaded["moonflow_home.store"];if Store then Store.flush()end
end
function Moonflow:onResume()local S=package.loaded["moonflow_home.session"];if S then S.resume()end end
function Moonflow:onCloseDocument()
    closeRoleChat(self.ui)
    local S=package.loaded["moonflow_home.session"];if S then S.close(self.ui)end
end
function Moonflow:onExit()
    local Sigil=package.loaded["moonflow_home.sigil"]
    if Sigil then Sigil.cancel()end
    closeRoleChat(self.ui)
    local S=package.loaded["moonflow_home.session"];if S then S.close(self.ui)end
    local W=package.loaded["moonflow_home.talk_window"];if W then W.close()end
    local Store=package.loaded["moonflow_home.store"];if Store then Store.flush()end
end
return Moonflow
