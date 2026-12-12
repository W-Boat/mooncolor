-- SimpleUI integer pixel-art scaling, adapted to a bounded Moon bitmap cache.
local M={cache={},order={},bytes=0}
local LIMIT,MAX_BYTES=12,2*1024*1024
local SOURCES=16
local source_cache,source_order={},{}
local BB=require("ffi/blitbuffer")
local ffi=require("ffi")

-- Work in source pixels, before expanding a small PNG for the display.
local function footprint(bb,w,h)
    local kind=bb.getType and bb:getType()
    local step
    if kind and kind==BB.TYPE_BB8A then step=2
    elseif kind and kind==BB.TYPE_BBRGB32 then step=4 end
    if not step then return h,0,w end
    local pixels=ffi.cast("const uint8_t *",bb.data)
    local visible,left,right
    for y=h-1,0,-1 do
        local row=pixels+y*bb.stride+step-1
        for x=0,w-1 do
            if row[x*step]>0 then
                visible=visible or y+1
                left=math.min(left or x,x)
                right=math.max(right or x+1,x+1)
            end
        end
        if visible and y<=visible-2 then break end
    end
    return visible or h,left or 0,right or 0
end

local Ground=require("ui/widget/container/widgetcontainer"):extend{}
function Ground:paintTo(bb,x,y)
    self.dimen.x,self.dimen.y=x,y
    for _,r in ipairs(self.shadow)do
        self.paint.rect(bb,x+r.x,y+r.y,r.w,r.h,self.color)
    end
    self[1]:paintTo(bb,x,y)
end

local function ground(image,entry,box_h)
    local Theme=require("ui.themes")
    local unit=entry.pixel or math.max(1,Theme.px(2))
    local height=math.min(box_h,entry.h+unit)
    local l=math.max(0,entry.base_l-2*unit)
    local r=math.min(entry.w,entry.base_r+2*unit)
    local shadow={}
    if entry.base_r>entry.base_l and r-l>=unit*2 then
        for row=0,2 do
            local inset=row==1 and 0 or math.floor((r-l)/unit*.125+.5)*unit
            local y=math.max(0,height-(3-row)*unit)
            shadow[#shadow+1]={x=l+inset,y=y,w=r-l-2*inset,h=math.min(unit,height-y)}
        end
    end
    local color=Theme.current().color
    return Ground:new{dimen=require("ui/geometry"):new{w=entry.w,h=height},
        shadow=shadow,paint=require("moonflow_home.paint"),color=Theme.mix(color.page,color.ink,.22),
        pixel=entry.pixel,image}
end
function M.clear()
    M.cache,M.order,M.bytes={},{},0 -- live widgets retain their own BB references
    source_cache,source_order={},{}
end

local function decode(file,w,h,key)
    local svg=file:lower():sub(-4)==".svg"
    local cached=not svg and source_cache[key]
    if cached then return cached,true end
    local Render=require("ui/renderimage")
    local bb,straight
    if svg then bb,straight=Render:renderSVGImageFile(file,w,h)
    else bb=Render:renderImageFile(file,false)end
    if not bb then return end
    local iw,ih=bb:getWidth(),bb:getHeight()
    local visible,left,right=footprint(bb,iw,ih)
    if visible<ih then
        local cropped=BB.new(iw,visible,bb:getType())
        cropped:blitFrom(bb,0,0,0,0,iw,visible)
        bb:free()
        bb=cropped
    end
    local small=not svg and math.max(iw,ih)<=64
    local source={bb=bb,w=iw,h=ih,visible=visible,left=left,right=right,straight=straight,small=small}
    if small then
        source_cache[key]=source
        source_order[#source_order+1]=key
        if #source_order>SOURCES then source_cache[table.remove(source_order,1)]=nil end
    end
    return source,small
end

function M.file(file,w,h,max_pixel,shadow,selected)
    w,h=math.max(1,math.floor(w)),math.max(1,math.floor(h))
    local stamp=not selected and require("libs/libkoreader-lfs").attributes(file,"modification")or 0
    local source_key=file.."\0"..stamp
    local key=table.concat({source_key,w,h,max_pixel or ""},"\0")
    local entry=M.cache[key]
    if entry and M.order[#M.order]~=key then
        for i,cached_key in ipairs(M.order)do
            if cached_key==key then
                table.remove(M.order,i)
                M.order[#M.order+1]=key
                break
            end
        end
    end
    if not entry then
        entry={bytes=0}
        local ok=pcall(function()
            local source,shared=decode(file,w,h,source_key)
            if not source then return end
            local bb,iw,ih=source.bb,source.w,source.h
            local factor=math.min(w/iw,h/ih)
            local nw,nh
            if source.small and factor>=1 then
                local k=math.max(1,math.min(math.floor(factor),max_pixel or math.huge))
                nw,nh,entry.pixel=iw*k,ih*k,k
            else nw,nh=math.max(1,math.floor(iw*factor)),math.max(1,math.floor(ih*factor))end
            if source.visible<ih then nh=math.max(1,math.floor(nh*source.visible/ih+.5))end
            if nw~=iw or nh~=source.visible then
                local scaled=bb:scale(nw,nh)
                if not shared then bb:free()end
                bb=scaled
            end
            entry.bb,entry.w,entry.h,entry.straight=bb,nw,nh,source.straight
            entry.base_l=math.floor(source.left*nw/iw)
            entry.base_r=math.ceil(source.right*nw/iw)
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
    return shadow and ground(image,entry,h)or image
end
function M.widget(character,mood,w,h)
    local Assets=require("moonflow_home.vendor.assets")
    local entry=Assets.selected(character)
    if not entry then return require("ui.themes.widgets.text").line("title","♡")end
    return M.file(Assets.imagePath(entry,mood),w,h,nil,true,true)
end
return M
