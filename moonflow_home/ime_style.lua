local M={}
function M.install(assign)
    local ok,Strip=pcall(require,"features.ime.strip")
    if not ok or type(Strip.new)~="function"or type(Strip.paintTo)~="function"then return end
    local BB=require("ffi/blitbuffer")
    local Geometry=require("ui/geometry")
    local original=Strip.new
    local function arrow(bb,x,y,size,direction,color)
        local draw=not BB.isColor8(color)and bb.paintRectRGB32 or bb.paintRect
        for row=-size,size do
            local at=x+direction*(size-math.abs(row))
            draw(bb,at-1,y+row,2,1,color)
        end
    end
    assign(Strip,"new",function(class,opts)
        local strip=original(class,opts)
        local style=require("moonflow_home.options").get("ime_clean_style")
        if style=="native"then return strip end
        local bg,ink,muted,focus,focus_ink=BB.COLOR_WHITE,BB.COLOR_BLACK,BB.COLOR_GRAY,BB.COLOR_BLACK,BB.COLOR_WHITE
        if style=="theme"then
            local Theme=require("ui.themes")
            local t=Theme.current()
            bg,ink,muted=Theme.color(t.color.page),Theme.color(t.color.ink),Theme.color(t.color.muted)
            focus,focus_ink=Theme.color(t.color.ink),Theme.color(t.color.page)
            if Theme.face and opts.face and opts.face.orig_size then
                strip.face=Theme.face("cfont",opts.face.orig_size*100/Theme.scale()) or strip.face
            end
        end
        local function rect(bb,x,y,w,h,color)
            local draw=not BB.isColor8(color) and bb.paintRectRGB32 or bb.paintRect
            draw(bb,x,y,w,h,color)
        end
        function strip:paintTo(bb,x,y)
            local d=self.dimen
            d.x,d.y=x,y
            self.painted=true
            rect(bb,x,y,d.w,d.h,bg)
            local cx=x
            for index,cell in ipairs(self.cells)do
                local bounds=cell.dimen or Geometry:new{}
                bounds.x,bounds.y,bounds.w,bounds.h=cx,y,cell.w,d.h
                cell.dimen=bounds
                local focused=cell.role~=nil and cell.role==self.focus_role
                if focused and cell.w>0 then
                    local round=not BB.isColor8(focus)and bb.paintRoundedRectRGB32 or bb.paintRoundedRect
                    local h=math.max(1,d.h-4)
                    if round then round(bb,cx,y+2,cell.w,h,focus,math.floor(math.min(6,h/2,cell.w/2)))
                    else rect(bb,cx,y+2,cell.w,h,focus)end
                end
                if index==1 or index==#self.cells then
                    local color=focused and focus_ink or cell.callback and ink or muted
                    arrow(bb,cx+math.floor(cell.w/2),y+math.floor(d.h/2),
                        math.max(1,math.min(6,math.floor(cell.w/5),math.floor(d.h/5))),
                        index==1 and -1 or 1,color)
                elseif cell.tw and cell.w>0 then
                    local size=cell.tw:getSize()
                    cell.tw.fgcolor=focused and focus_ink or ink
                    cell.tw:paintTo(bb,cx+math.floor((cell.w-size.w)/2),y+math.floor((d.h-size.h)/2))
                end
                cx=cx+cell.w+self.gap
            end
        end
        return strip
    end)
    return true
end
return M
