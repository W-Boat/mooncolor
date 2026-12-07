-- Keep all dialogue in the companion’s anchored pixel window.
local Original=require("moonflow_home.vendor.talk_window")
local Theme=require("ui.themes")
local _=require("moonflow_home.l10n")
local M={}

function M.close(owner)Original.close(owner)end
function M.open(opts)
    M.close()
    if require("ui.exit_windows").exiting then return nil end
    local owner=opts.owner
    local function unavailable()
        if owner and owner.bubble and owner.bubble.showPlaceholder then
            owner.bubble:showPlaceholder(_("空间不足，伴侣无法显示"))
            owner:dirty()
        end
    end
    local t=Theme.current()
    local slot=owner and not owner.panel and owner.home and owner.slot and owner.slot.painted
    if slot then
        opts.bounds=slot
        local anchor=opts.anchor
        local left=opts.side=="left"and anchor.x or slot.x
        local right=opts.side=="right"and anchor.x+anchor.w or slot.x+slot.w
        opts.anchor={x=left,y=anchor.y,w=right-left,h=anchor.h}
    end
    local min_width=Theme.px(t.control.height*2+t.space.sm)
    local lay=opts.anchor.w>=min_width and Original.layout(opts)
    if not lay and slot then
        opts.compact=true
        opts.anchor={x=slot.x,y=opts.anchor.y,w=slot.w,h=opts.anchor.h}
        if slot.w>=min_width then lay=Original.layout(opts)end
    end
    if not lay then unavailable();return nil end
    local function restore()
        if not owner or not opts.opener then return end
        owner.conversation_open=false
        if owner.bubble then owner.bubble.suppress=false;owner:dirty()end
    end
    if owner and opts.opener then
        owner.conversation_open=true
        if owner.bubble then owner.bubble.suppress=true;owner:dirty()end
    end
    local previous_reply=owner and owner.phrase
    local on_close=opts.on_close
    opts.on_close=function()
        if opts.opener and previous_reply and owner.phrase==previous_reply then
            require("moonflow_home.companion").retireReply(owner,previous_reply)
        end
        restore()
        if on_close then on_close()end
    end
    local ok, popup = pcall(Original.open, opts, lay)
    if not ok then restore();error(popup, 0) end
    if not popup then restore()end
    return popup
end
return setmetatable(M,{__index=function(_,key)return Original[key]end})
