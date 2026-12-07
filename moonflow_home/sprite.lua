-- Adapted from SimpleUI sui_sprite.lua; GPL-3.0-or-later. See THIRD_PARTY.md.
-- Integer nearest-neighbour enlargement; bounded cache, no decoding in paint.
local M={cache={},order={}}
local source=debug.getinfo(1,"S").source:sub(2):gsub("\\","/")
local root=source:match("^(.*)/[^/]+$")or "."
function M.widget(character,mood,w,h)
    local file=root.."/assets/"..character.."/"..mood..".png"
    local max=math.min(192,w,h)
    local key=file..":"..max
    local entry=M.cache[key]
    if not entry then
        entry={}
        local ok,bb=pcall(function()return require("ui/renderimage"):renderImageFile(file,false)end)
        if ok and bb then
            local iw,ih=bb:getWidth(),bb:getHeight()
            local k=math.floor(max/math.max(iw,ih))
            if k>=1 then
                if k>1 then local scaled=bb:scale(iw*k,ih*k);bb:free();bb=scaled end
                entry.bb,entry.w,entry.h=bb,iw*k,ih*k
            else bb:free()end
        end
        M.cache[key]=entry;M.order[#M.order+1]=key
        if #M.order>6 then
            -- Image widgets retain their own reference: never free a live BB.
            M.cache[table.remove(M.order,1)]=nil
        end
    end
    if not entry.bb then return require("ui.themes.widgets.text").line("title","♡")end
    return require("ui/widget/imagewidget"):new{image=entry.bb,image_disposable=false,
        width=entry.w,height=entry.h,scale_factor=1,alpha=true,original_in_nightmode=true}
end
return M
