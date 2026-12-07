-- GPL-3.0-or-later. Bottom navigation only; no document or network hooks.
local Moonflow=require("ui/widget/container/widgetcontainer"):extend{name="mooncolor",is_doc_only=false}
function Moonflow:init()
    if self.ui and self.ui.menu then self.ui.menu:registerToMainMenu(self)end
    require("ui/uimanager"):nextTick(function()
        local Engine=require("mooncolor_engine")
        local first=not Engine.installed
        if not Engine.install()then return end
        local owner=self.ui and(self.ui.book or self.ui.moon)
        if first then Engine.refresh(owner and owner.desktop)end
    end)
end
function Moonflow:addToMainMenu(items)
    items.mooncolor={text="moonflow",sorting_hint="more_tools",callback=function()
        local Engine=require("mooncolor_engine");Engine.install()
        require("ui/uimanager"):show(require("ui/widget/infomessage"):new{
            text="moonflow "..Engine.VERSION.."\n"..Engine.status()
                .."\n\n月读 → 设置 → 桌面 → moonflow。\n像素伴侣与热力图：在首页编辑中按需添加。"})
    end}
end
function Moonflow:onReaderReady()
    local Engine=package.loaded.mooncolor_engine
    if Engine and Engine.attachSidebar then Engine.attachSidebar()end
end
return Moonflow
