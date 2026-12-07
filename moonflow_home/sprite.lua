-- SimpleUI integer pixel-art scaling, adapted to a bounded Moon bitmap cache.
local M={cache={},order={},bytes=0}
local LIMIT,MAX_BYTES=12,2*1024*1024
function M.clear()
    M.cache,M.order,M.bytes={},{},0 -- live widgets retain their own BB references
end
function M.file(file,w,h,max_pixel)
    w,h=math.max(1,math.floor(w)),math.max(1,math.floor(h))
    local stamp=require("libs/libkoreader-lfs").attributes(file,"modification")or 0
    local key=table.concat({file,stamp,w,h,max_pixel or ""},":")
    local entry=M.cache[key]
    if not entry then
        entry={bytes=0}
        local ok=pcall(function()
            local Render=require("ui/renderimage")
            local bb,straight
            if file:lower():sub(-4)==".svg"then bb,straight=Render:renderSVGImageFile(file,w,h)
            else bb=Render:renderImageFile(file,false)end
            if not bb then return end
            local iw,ih=bb:getWidth(),bb:getHeight()
            local factor=math.min(w/iw,h/ih)
            local pixel=math.max(iw,ih)<=64 and factor>=1 and file:lower():sub(-4)~=".svg"
            local nw,nh
            if pixel then
                local k=math.max(1,math.min(math.floor(factor),max_pixel or math.huge))
                nw,nh,entry.pixel=iw*k,ih*k,k
            else nw,nh=math.max(1,math.floor(iw*factor)),math.max(1,math.floor(ih*factor))end
            if nw~=iw or nh~=ih then local scaled=bb:scale(nw,nh);bb:free();bb=scaled end
            entry.bb,entry.w,entry.h,entry.straight=bb,nw,nh,straight
            entry.bytes=nw*nh*4
        end)
        if not ok then entry={bytes=0}end
        M.cache[key]=entry;M.order[#M.order+1]=key;M.bytes=M.bytes+entry.bytes
        while #M.order>LIMIT or(M.bytes>MAX_BYTES and #M.order>1)do
            local oldest=table.remove(M.order,1);local old=M.cache[oldest]
            M.bytes=M.bytes-old.bytes;M.cache[oldest]=nil
        end
    end
    if not entry.bb then return require("ui.themes.widgets.text").line("title","♡")end
    local image=require("ui/widget/imagewidget"):new{image=entry.bb,image_disposable=false,
        width=entry.w,height=entry.h,scale_factor=1,alpha=true,original_in_nightmode=true,
        _is_straight_alpha=entry.straight==true}
    image.pixel=entry.pixel
    return image
end
function M.widget(character,mood,w,h)
    local Assets=require("moonflow_home.vendor.assets")
    local entry=Assets.get(character)
    if not entry then return require("ui.themes.widgets.text").line("title","♡")end
    return M.file(Assets.imagePath(entry,mood),w,h)
end
return M
