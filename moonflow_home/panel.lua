-- Scoped optional compatibility adapter: only Moon's quick-panel body.
local M={}
function M.attach(load)
    local O=require("moonflow_home.options")
    local Body=package.loaded["features.panel.widget.body"]
    if not Body and load and O.get("critter_panel")then Body=require("features.panel.widget.body")end
    if not Body or M.body==Body then return end
    local update=Body.updateView
    if type(update)~="function"then return end
    function Body:updateView(...)
        local result=update(self,...)
        if not O.get("critter_panel")or self.editing then return result end
        local Theme=require("ui.themes")
        local h=Theme.px(104*O.get("critter_panel_scale")/100)
        local old=self[1]:getSize()
        if old.h+h>require("device").screen:getHeight()-Theme.px(100)then return result end
        local c=require("moonflow_home.critter"):new{panel=true}
        c.facts=require("moonflow_home.facts").last or require("moonflow_home.facts").blank()
        local UI=package.loaded["apps/reader/readerui"]
        local FM=package.loaded["apps/filemanager/filemanager"]
        local ui=UI and UI.instance or(FM and FM.instance)
        local owner=ui and(ui.book or ui.moon)
        local ctx={desktop=owner and owner.desktop,plugin=owner}
        if ctx.desktop then ctx.source=ctx.desktop.source end
        local slot=c:build(ctx,{width=self.width,height=h})
        c.desktop=self.show_parent
        -- No stats request, no activation work. Live instance follows chat replies.
        c.active=true
        local free=slot.free
        function slot:free(...)
            c.active=false;c:onDestroy()
            if free then return free(self,...)end
        end
        self[1][#self[1]+1]=slot;self[1]:resetLayout()
        self.dimen.h=self[1]:getSize().h
        return result
    end
    M.body=Body
end
return M
