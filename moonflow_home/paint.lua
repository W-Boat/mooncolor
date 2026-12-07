-- KOReader paintRect converts to gray; color surfaces need the RGB32 method.
local M={}
local Theme=require("ui.themes")
local function rgb(color)
    if Theme.isRgb then return Theme.isRgb(color)end
    if type(color)=="number"then return color>255 end
    return not require("ffi/blitbuffer").isColor8(color)
end
function M.rect(bb,x,y,w,h,color)
    local method=rgb(color)and bb.paintRectRGB32 or bb.paintRect
    method(bb,x,y,w,h,Theme.color(color))
end
function M.round(bb,x,y,w,h,color,radius)
    local method=rgb(color)and bb.paintRoundedRectRGB32 or bb.paintRoundedRect
    method(bb,x,y,w,h,Theme.color(color),radius)
end
function M.border(bb,x,y,w,h,border,color,radius)
    local method=rgb(color)and bb.paintBorderRGB32 or bb.paintBorder
    method(bb,x,y,w,h,border,Theme.color(color),radius or 0,true)
end
return M
