-- Moon / KOReader drawing backend for SimpleUI's original bubble geometry.
local Paint=require("moonflow_home.paint")
local M={}
function M.fillRoundedRect(bb,x,y,w,h,r,color)
    Paint.round(bb,x,y,w,h,color,r);return true
end
function M.strokeRoundedRect(bb,x,y,w,h,r,border,color)
    Paint.border(bb,x,y,w,h,border,color,r);return true
end
function M.buildMask(w,h,build)
    local BB=require("ffi/blitbuffer");local mask=BB.new(w,h,BB.TYPE_BB8)
    mask:fill(BB.Color8(0));build(mask);return mask
end
function M.blendPixel(mask,x,y,coverage)
    if coverage<=0 then return end
    mask:setPixel(x,y,require("ffi/blitbuffer").Color8(math.floor(math.min(1,coverage)*255+.5)))
end
return M
