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
            owner:dirty(true)
        end
    end
    local t=Theme.current()
    local slot=owner and not owner.panel and owner.home and owner.slot and owner.slot.painted
    if slot then
        opts.bounds=slot
        local anchor=opts.anchor
        local unit=math.max(1,opts.unit or 1)
        local scale=opts.scale or 1
        local minimum=require("moonflow_home.vendor.bubble").minWidth(scale,false,opts.style,unit)
        local w=math.min(slot.w,math.max(anchor.w,minimum))
        local edge=opts.side=="right"and (anchor.x+anchor.w-w) or anchor.x
        local x=math.max(slot.x,math.min(edge,slot.x+slot.w-w))
        opts.anchor={x=x,y=anchor.y,w=w,h=anchor.h}
        opts.compact=true
    end
    if not opts.faces or not opts.faces.message then
        opts.faces=opts.faces or {}
        opts.faces.message=require("moonflow_home.fonts").face(false)
    end
    local min_width=Theme.px(t.control.height+t.space.sm)
    local lay=opts.anchor.w>=min_width and Original.layout(opts)
    if not lay and slot and opts.anchor.w<slot.w and slot.w>=min_width then
        -- Long questions get one wider layout attempt before showing the space hint.
        opts.anchor.x,opts.anchor.w=slot.x,slot.w
        lay=Original.layout(opts)
    end
    if not lay then unavailable();return nil end
    local function restore()
        if not owner or not opts.opener then return end
        owner.conversation_open=false
        if owner.bubble then owner.bubble.suppress=false;owner:dirty(true)end
    end
    if owner and opts.opener then
        owner.conversation_open=true
        if owner.bubble then owner.bubble.suppress=true;owner:dirty(true)end
    end
    local previous_phrase=owner and owner.phrase
    local on_close=opts.on_close
    opts.on_close=function()
        if opts.opener and owner then
            require("moonflow_home.companion").clearSpeech(owner,previous_phrase)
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
