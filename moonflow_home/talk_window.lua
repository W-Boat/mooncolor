-- Original SimpleUI popup plus Moon home reflow to keep other widgets visible.
local Original=require("moonflow_home.vendor.talk_window")
local UI=require("ui/uimanager")
local Theme=require("ui.themes")
local M={}
local _=require("moonflow_home.l10n")

function M.close(owner)Original.close(owner)end
function M.open(opts)
    Original.close()
    local owner=opts.owner
    local desktop=owner and owner.ctx and owner.ctx.desktop
    local hosted=owner and owner.home and desktop and type(desktop.updateView)=="function"and not owner.panel
    local previous_page = hosted and owner.home.page
    local prepared_layout
    local t=Theme.current()
    if opts.anchor.w < Theme.px(t.control.height*2+t.space.sm) then
        require("ui.themes.widgets.toast"):new{text=_("伴侣区域太窄，增大组件宽度后可展开对话。")}:show()
        return nil
    end
    local function restore()
        if not owner then return end
        owner.conversation_open=false
        owner.dialog_reserve=nil
        if owner.bubble then owner.bubble.suppress=false;owner:dirty()end
        if hosted and not desktop.closed and (desktop.tab==nil or desktop.tab=="home") then
            owner.home.page=previous_page
            desktop:updateView()
        end
    end
    if owner and opts.opener then
        owner.conversation_open=true
        if owner.bubble then owner.bubble.suppress=true;owner:dirty()end
    end
    if hosted then
        local lay=Original.layout(opts)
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
        local rebuilt, err = pcall(desktop.updateView, desktop)
        registry.widgets = widgets
        layout.OVERFLOW_SLACK=overflow_slack
        if not rebuilt then
            restore()
            error(err, 0)
        end
        if UI.forceRePaint then UI:forceRePaint()end
        opts.anchor=owner.bubble and owner.bubble.anchor or opts.anchor
        opts.critter_rect=owner.critter_rect
        opts.flow_below=true
        prepared_layout = Original.layout(opts)
        local slot = owner.slot and owner.slot.painted
        local limit = slot and math.min(slot.y + slot.h, require("device").screen:getHeight()) or 0
        if prepared_layout.panel_y + prepared_layout.panel_h > limit then
            Original.freeLayout(prepared_layout)
            restore()
            require("ui.themes.widgets.toast"):new{text=_("当前首页空间不足，请增大伴侣可用区域或减小文字。")}:show()
            return nil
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
