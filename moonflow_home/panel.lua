-- Scoped optional compatibility adapter: only Moon's quick-panel body.
local M={}

function M.attachReaderMenu()
    local TouchMenu=package.loaded["ui/widget/touchmenu"]
    if not TouchMenu or M.touch_menu==TouchMenu then return end
    local init=TouchMenu.init
    if type(init)~="function"then return end
    function TouchMenu:init(...)
        local tabs=self.tab_item_table
        local reader,desktop
        for index,tab in ipairs(tabs or {})do
            if tab._book_reader_panel then reader=index end
            if tab._book_quick_panel then desktop=index end
        end
        if reader and desktop then
            local visible={}
            for index,tab in ipairs(tabs)do
                if index~=desktop then visible[#visible+1]=tab end
            end
            self.tab_item_table=visible
            local selected=self.last_index or reader
            if selected==desktop then selected=reader end
            self.last_index=selected>desktop and selected-1 or selected
        end
        return init(self,...)
    end
    M.touch_menu=TouchMenu
end

function M.attach(load)
    local O=require("moonflow_home.options")
    local Body=package.loaded["features.panel.widget.body"]
    if not Body and load and O.get("critter_panel")then Body=require("features.panel.widget.body")end
    if not Body or M.body==Body then return end
    local update=Body.updateView
    if type(update)~="function"then return end
    function Body:updateView(...)
        if self._moonflow_slot then
            self._moonflow_slot:free()
            self._moonflow_slot=nil
        end
        local result=update(self,...)
        if self.editing or not O.get("critter_panel")then return result end
        local Theme=require("ui.themes")
        local c=require("moonflow_home.critter"):new{panel=true}
        local h=c:heightRange(nil,{width=self.width}).height
        local group=self[1]
        if group:getSize().h+h>require("device").screen:getHeight()-Theme.px(100)then return result end
        local UI=package.loaded["apps/reader/readerui"]
        local FM=package.loaded["apps/filemanager/filemanager"]
        local ui=UI and UI.instance or(FM and FM.instance)
        local owner=ui and(ui.book or ui.moon)
        local ctx={desktop=owner and owner.desktop,plugin=owner}
        if ctx.desktop then ctx.source=ctx.desktop.source end
        local session=package.loaded["reader.session"]
        local reading=session and session.current and session.current()
        local identity=reading and reading.identity
        if identity and identity.source_id then
            ctx.source=identity.source or {id=identity.source_id}
        end
        local Facts=require("moonflow_home.facts")
        c.facts=Facts.cached(ctx,true)or Facts.blank()
        if identity and identity.book and reading.fraction then
            local now=os.time()
            local book=require("moonflow_home.vendor.book").facts(
                identity.book.title or identity.stable_id,reading.fraction,now,now)
            if book then
                local facts={}
                for key,value in pairs(c.facts)do facts[key]=value end
                facts.book=book
                c.facts=facts
            end
        end
        local parent=self.show_parent
        c.panel_host=parent
        if parent then
            ctx.closePanel=function()
                local menu=parent.closeMenu and parent or parent[1]
                if menu and type(menu.closeMenu)=="function"then menu:closeMenu()end
            end
        end
        local slot=c:build(ctx,{width=self.width,height=h})
        -- No stats request, no activation work. Live instance follows chat replies.
        c.active=true
        local free=slot.free
        function slot:free(...)
            if not c.active then return end
            c:destroy()
            if free then return free(self,...)end
        end
        function slot:onCloseWidget()self:free()end
        -- Reader places it below the book header. Desktop keeps actions above the
        -- companion and the lighting controls below it.
        local sliders=#(self.sliders or {})
        local index=self.header and 3 or (sliders==0 and #group+1 or #group-sliders)
        table.insert(group,index,slot)
        self._moonflow_slot=slot
        group:resetLayout()
        self.dimen.h=group:getSize().h
        return result
    end
    M.body=Body
end
return M
