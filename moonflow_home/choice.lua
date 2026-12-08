local M={}
function M.row(opts)
    local Row=require("ui.themes.widgets.row")
    if Row.choice then return Row.choice(opts)end
    for _,item in ipairs(opts.items)do
        if item.value==opts.current then opts.status=item.text;break end
    end
    opts.kind="nav"
    opts.status_on=true
    opts.callback=function()
        require("ui.themes.widgets.list"):new{
            title=opts.title,items=opts.items,current=opts.current,centered=true,
            on_select=function(value)
                if value~=nil and value~=opts.current then opts.on_select(value)end
            end,
        }:show()
    end
    return Row.widget(opts)
end
return M
