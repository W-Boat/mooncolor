-- GPL-3.0-or-later. Optional companion observations; no network or polling.
local Moonflow=require("ui/widget/container/widgetcontainer"):extend{name="moonflow",is_doc_only=false}
function Moonflow:init()
    if self.ui and self.ui.menu then self.ui.menu:registerToMainMenu(self)end
    require("ui/uimanager"):nextTick(function()
        local Engine=require("moonflow_engine")
        local first=not Engine.installed
        if not Engine.install()then return end
        local owner=self.ui and(self.ui.book or self.ui.moon)
        if first then Engine.refresh(owner and owner.desktop)end
    end)
end
function Moonflow:addToMainMenu(items)
    items.moonflow={text="moonflow",sorting_hint="more_tools",callback=function()
        local Engine=require("moonflow_engine");Engine.install()
        require("ui/uimanager"):show(require("ui/widget/infomessage"):new{
            text="moonflow "..Engine.VERSION.."\n"..Engine.status()
                .."\n\n月读 → 设置 → 桌面 → moonflow。\n像素伴侣与热力图：在首页编辑中按需添加。"})
    end}
end
function Moonflow:onReaderReady()
    local Engine=package.loaded.moonflow_engine
    if Engine and Engine.attachSidebar then Engine.attachSidebar()end
    require("moonflow_home.panel").attach(false)
    require("moonflow_home.session").open(self.ui)
end
function Moonflow:onSuspend()local S=package.loaded["moonflow_home.session"];if S then S.pause()end end
function Moonflow:onResume()local S=package.loaded["moonflow_home.session"];if S then S.resume()end end
function Moonflow:onCloseDocument()local S=package.loaded["moonflow_home.session"];if S then S.close(self.ui)end end
function Moonflow:onExit()
    local S=package.loaded["moonflow_home.session"];if S then S.close(self.ui)end
    local W=package.loaded["moonflow_home.talk_window"];if W then W.close()end
end
return Moonflow
