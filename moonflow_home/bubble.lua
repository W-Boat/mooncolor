-- Pixel geometry from SimpleUI; theme and text rendering use Moon widgets.
local Container=require("ui/widget/container/widgetcontainer")
local Geom=require("ui/geometry")
local Theme=require("ui.themes")
local Text=require("ui.themes.widgets.text")
local Shapes=require("moonflow_home.vendor.shapes")
local Bubble=Container:extend{}
function Bubble:init()
    local unit=math.max(1,Theme.px(2))
    self.shape=Shapes.box(self.width,self.height-unit*3,unit)
    self.tail=Shapes.tail(4,unit,self.side or "left")
    self.dimen=Geom:new{w=self.width,h=self.height}
    local t=Theme.current()
    self.ink=Theme.color(t.color.navigation or t.color.ink)
    self.fill=Theme.color(t.color.page)
    local width=self.shape and self.shape.w or self.width
    local room=math.max(1,self.height-Theme.px(36))
    self[1]=Text.box("body",self.text,math.max(1,width-Theme.px(24)),{
        max_lines=3,color=t.color.ink,transparent=true})
    if self[1]:getSize().h>room then
        self[1]:free()
        self[1]=Text.box("body",self.text,math.max(1,width-Theme.px(24)),{
            height=room,ellipsis=true,color=t.color.ink,transparent=true})
    end
end
function Bubble:paintTo(bb,x,y)
    self.dimen.x,self.dimen.y=x,y
    local function draw(rects,dx,dy,color)
        for _,r in ipairs(rects)do bb:paintRect(x+dx+r.x,y+dy+r.y,r.w,r.h,color)end
    end
    if self.shape then
        draw(self.shape.border,0,0,self.ink);draw(self.shape.fill,0,0,self.fill)
        local tx=self.side=="right"and self.shape.w-self.tail.w*2 or self.tail.w
        local ty=self.shape.h-math.max(1,Theme.px(2))
        draw(self.tail.border,tx,ty,self.ink);draw(self.tail.fill,tx,ty,self.fill)
    end
    local height=self.shape and self.shape.h or self.height
    self[1]:paintTo(bb,x+Theme.px(12),y+math.max(0,math.floor((height-self[1]:getSize().h)/2)))
end
return Bubble
