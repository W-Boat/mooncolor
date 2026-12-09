-- Keep Moon's single reader tab and native frontlight sliders.
local M={}

local function addSliders(menu)
    local group=menu.item_group
    for _,panel in ipairs(group or {})do
        local body=panel[1]
        if body and body.name=="book_quick_panel_body" and not body.editing and not body.sliders then
            local lights=require("features.panel.desktop")
            local sliders=lights.sliders()
            if #sliders==0 then return end
            local Theme=require("ui.themes")
            local Slider=require("features.panel.widget.slider")
            local content=body[1]
            local height=Theme.px(Theme.current().control.height)
            local gap=Theme.px(10)
            content[#content+1]=require("ui/widget/verticalspan"):new{width=gap}
            local added=gap
            for _index,slider in ipairs(sliders)do
                content[#content+1]=Slider:new{width=body.width,height=height,kind=slider.kind,
                    min=slider.min,max=slider.max,floor=slider.floor,value=slider.value,
                    show_parent=body.show_parent,on_level=lights.setLevel}
                added=added+height
            end
            body.sliders=sliders
            content:resetLayout()
            group:resetLayout()
            body.dimen.h=body.dimen.h+added
            panel.dimen.h=panel.dimen.h+added
            panel.box_h=panel.box_h+added
            menu.dimen.h=menu.dimen.h+added
            return
        end
    end
end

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
    local update=TouchMenu.updateItems
    if type(update)=="function"then
        function TouchMenu:updateItems(...)
            if not (self.item_table and self.item_table._book_reader_panel)then return update(self,...)end
            local UI=require("ui/uimanager")
            local dirty,parent=UI.setDirty,self.show_parent
            -- Moon requests flashui on every fresh menu. Keep its dirty region
            -- while letting the device use the normal UI waveform.
            function UI:setDirty(widget,mode,...)
                if type(mode)=="function" and widget==parent then
                    local refresh=mode
                    mode=function()
                        local kind,rect,dither=refresh()
                        return kind=="flashui" and "ui" or kind,rect,dither
                    end
                end
                return dirty(self,widget,mode,...)
            end
            local ok,result=pcall(update,self,...)
            UI.setDirty=dirty
            if not ok then error(result,0)end
            addSliders(self)
            return result
        end
    end
    M.touch_menu=TouchMenu
end

return M
