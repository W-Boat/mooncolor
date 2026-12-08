-- Condense Moon's selection toolbar while retaining its native ButtonDialog,
-- anchors, selection handles, and every registered button's behavior.
local M={}
local _=require("moonflow_home.l10n")
local primary={
    ["02_highlight"]=true,["03_copy"]=true,["04_add_note"]=true,["06_dictionary"]=true,
}

local function condense(opts,keys,highlight,Dialog,UI)
    local pinned,extra={},{}
    for _,row in ipairs(opts.buttons)do
        for _,button in ipairs(row)do
            local target=primary[keys[button]]and pinned or extra
            target[#target+1]=button
        end
    end
    if #extra<=1 then return end
    if #pinned+#extra<=5 then return end
    for _idx=1,4-#pinned do pinned[#pinned+1]=table.remove(extra,1)end
    pinned[#pinned+1]={text=_("更多"),callback=function()
        local original=highlight.highlight_dialog
        local selected=highlight.selected_text
        if not original or not selected then return end
        local open
        local rows={{}}
        for _,button in ipairs(extra)do
            local entry={}
            for key,value in pairs(button)do entry[key]=value end
            for _,key in ipairs{"callback","hold_callback"}do
                local callback=button[key]
                if callback then
                    entry[key]=function(...)
                        UI:close(open)
                        if highlight.highlight_dialog==original and highlight.selected_text==selected then
                            return callback(...)
                        end
                    end
                end
            end
            if #rows[#rows]==2 then rows[#rows+1]={}end
            rows[#rows][#rows[#rows]+1]=entry
        end
        open=Dialog:new{title=_("更多选中操作"),buttons=rows}
        -- Keep the extra tap from flashing the whole page on e-ink.
        function open:onCloseWidget()
            UI:setDirty(nil,"ui",self.movable.dimen)
        end
        UI:show(open,function()return "[ui]",open.movable.dimen end)
    end}
    opts.buttons={pinned}
end

function M.attach(highlight,enabled)
    if not highlight or highlight._moonflow_selection then return end
    local host=package.loaded["reader.highlight_menu"]
    if not host or not host.orderedFactories or not highlight._book_popup_patched then return end
    local show=highlight.onShowHighlightMenu
    if type(show)~="function"then return end
    local Dialog=require("ui/widget/buttondialog")
    local UI=require("ui/uimanager")
    function highlight:onShowHighlightMenu(index)
        if not enabled()or not self.selected_text then return show(self,index)end
        local ordered=host.orderedFactories
        local new=Dialog.new
        local keys={}
        local is_selection
        host.orderedFactories=function(owner)
            local factories=ordered(owner)
            if owner~=self then return factories end
            is_selection=true
            for _,item in ipairs(factories)do
                local factory,key=item.factory,item.index
                item.factory=function(...)
                    local button=factory(...)
                    if button then keys[button]=key end
                    return button
                end
            end
            return factories
        end
        Dialog.new=function(class,opts)
            if class==Dialog and is_selection and opts and opts.buttons and opts.anchor then
                Dialog.new=new
                condense(opts,keys,self,Dialog,UI)
            end
            return new(class,opts)
        end
        local result={pcall(show,self,index)}
        Dialog.new,host.orderedFactories=new,ordered
        if not result[1]then error(result[2],0)end
        return unpack(result,2)
    end
    highlight._moonflow_selection=true
end

return M
