-- Original SimpleUI popup plus Moon home reflow to keep other widgets visible.
local Original=require("moonflow_home.vendor.talk_window")
local UI=require("ui/uimanager")
local Theme=require("ui.themes")
local M={}

function M.close(owner)
    local fallback=M.fallback
    if fallback and(not owner or fallback.owner==owner)then fallback.window:close()end
    Original.close(owner)
end
function M.open(opts)
    M.close()
    if require("ui.exit_windows").exiting then return nil end
    local owner=opts.owner
    local desktop=owner and owner.ctx and owner.ctx.desktop
    local hosted=owner and owner.home and desktop and type(desktop.updateView)=="function"and not owner.panel
    local previous_page = hosted and owner.home.page
    local prepared_layout,reflowed
    local function openSheet()
        local items={}
        if opts.opener then
            items[1]={widget=function(width)
                return require("ui.themes.widgets.text").box("body",opts.opener,width,{max_lines=4})
            end}
        end
        local function add(entry)
            if entry then items[#items+1]={text=entry.text,callback=function()
                require("moonflow_home.store").transaction(entry.on_pick)
            end}end
        end
        for _,entry in ipairs(opts.options)do add(entry)end
        add(opts.extra)
        add(opts.other)
        local sheet=require("ui.themes.widgets.sheet"):new{items=items,modal=true,close_callback=opts.on_close}
        M.fallback={owner=owner,window=sheet}
        local after=sheet.close_callback
        sheet.close_callback=function()
            if M.fallback and M.fallback.window==sheet then M.fallback=nil end
            if after then after()end
        end
        sheet:show()
        return sheet
    end
    local t=Theme.current()
    if opts.anchor.w < Theme.px(t.control.height*2+t.space.sm)then return openSheet()end
    local function restore()
        if not owner then return end
        owner.conversation_open=false
        owner.dialog_reserve=nil
        if owner.bubble then owner.bubble.suppress=false;owner:dirty()end
        if reflowed and not desktop.closed and (desktop.tab==nil or desktop.tab=="home") then
            owner.home.page=previous_page
            desktop:updateView()
        end
    end
    if owner and opts.opener then
        owner.conversation_open=true
        if owner.bubble then owner.bubble.suppress=true;owner:dirty()end
    end
    if hosted then
        opts.flow_below=true
        local lay=Original.layout(opts)
        local slot=owner.slot and owner.slot.painted
        if slot and lay.panel_y+lay.panel_h<=slot.y+slot.h then
            prepared_layout=lay
        else
            local reserve=lay.panel_h+math.max(2*lay.unit,lay.pad)+math.max(0,lay.bubble_h-opts.anchor.h)
            Original.freeLayout(lay)
            owner.dialog_reserve=reserve
            -- Moon reads placements while laying out the page. Return a copied
            -- placement only for this reflow, keeping persisted settings untouched.
            local registry = require("desktop.pages.home.registry")
            local widgets = registry.widgets
            local layout = require("desktop.pages.home.layout")
            local overflow_slack = layout.OVERFLOW_SLACK
            if widgets then
                registry.widgets = function(...)
                    local source = widgets(...)
                    local placements = {}
                    for i, placement in ipairs(source) do
                        if placement.id == owner.id then
                            local copy = {}
                            for key, value in pairs(placement) do copy[key] = value end
                            copy.height = "default"
                            placements[i] = copy
                        else
                            placements[i] = placement
                        end
                    end
                    return placements
                end
            end
            -- Move rows that no longer fit to the next page. Moon normally
            -- squeezes an overfull page, which would erase the answer reservation.
            if type(overflow_slack)=="number" then layout.OVERFLOW_SLACK=1 end
            owner.home.focus=owner.id
            reflowed=true
            local rebuilt, err = pcall(desktop.updateView, desktop)
            registry.widgets = widgets
            layout.OVERFLOW_SLACK=overflow_slack
            if not rebuilt then
                restore()
                error(err, 0)
            end
            if owner.slot and not owner.slot.painted and UI.forceRePaint then UI:forceRePaint()end
            opts.anchor=owner.bubble and owner.bubble.anchor or opts.anchor
            opts.critter_rect=owner.critter_rect
            opts.flow_below=true
            prepared_layout = Original.layout(opts)
            local slot = owner.slot and owner.slot.painted
            local limit = slot and math.min(slot.y + slot.h, require("device").screen:getHeight()) or 0
            if prepared_layout.panel_y + prepared_layout.panel_h > limit then
                Original.freeLayout(prepared_layout)
            restore()
            return openSheet()
            end
        end
    end
    local on_close=opts.on_close
    opts.on_close=function()
        restore()
        if on_close then on_close()end
    end
    local ok, popup = pcall(Original.open, opts, prepared_layout)
    if not ok then restore();error(popup, 0) end
    if not popup then restore()end
    return popup
end
return setmetatable(M,{__index=function(_,key)return Original[key]end})
