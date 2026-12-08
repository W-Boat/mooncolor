-- Exact SimpleUI bubble builder, hosted in a fixed Moon home-component slot.
local Container=require("ui/widget/container/widgetcontainer")
local Geom=require("ui/geometry")
local Theme=require("ui.themes")
local Original=require("moonflow_home.vendor.bubble")
local paint=require("moonflow_home.paint").rect
local Bubble=Container:extend{}
function Bubble:init()
    self:setSpeech(self.text,self.detail)
end
function Bubble:setSpeech(text,detail)
    local O=require("moonflow_home.options")
    self.style=self.style or require("moonflow_home.vendor.settings").bubbleStyle()
    self.unit=math.max(1,self.unit or Theme.px(2))
    self.dimen=Geom:new{w=self.width,h=self.height}
    local scale=self.scale or Theme.scale()/100*O.get("critter_scale")/100
    if self[1]then self[1]:free()end
    self[1],self.placeholder,self.placeholder_message,self.idle=nil,nil,nil,nil
    if not text or text==""then
        self.idle=true
        return
    end
    self[1]=Original.build{w=self.width,h=self.height,message=text,detail=detail,
        msg_face=self.face or require("moonflow_home.fonts").face(false),msg_bold=O.get("critter_text_bold"),
        det_face=require("moonflow_home.fonts").face(true),det_bold=O.get("critter_detail_bold"),
        side=self.side,style=self.style,scale=scale,unit=self.unit}
    if not self[1]then self[1]=require("ui/widget/container/widgetcontainer"):new{dimen=Geom:new{w=1,h=1}}end
end
function Bubble:showPlaceholder(message)
    if self.placeholder_message==message then return end
    if self[1]then self[1]:free()end
    self.placeholder_message=message
    self.placeholder=require("ui.themes.widgets.text").box("caption",message,self.width,{
        height=self.height,max_lines=3,align="center",
    })
    self[1]=self.placeholder
end
-- A small stepped speech bubble with eyes and a smile, painted without decoding images.
local idle_rows={
    {2,0,9},{1,1,1},{11,1,1},{0,2,1},{12,2,1},
    {0,3,1},{3,3,1},{9,3,1},{12,3,1},
    {0,4,1},{5,4,1},{7,4,1},{12,4,1},
    {0,5,1},{6,5,1},{12,5,1},{1,6,1},{11,6,1},
    {2,7,2},{7,7,4},{4,8,1},{6,8,1},{5,9,1},
}
function Bubble:paintTo(bb,x,y)
    self.dimen.x,self.dimen.y=x,y
    local size=self[1] and not self.placeholder and self[1]:getSize() or self.dimen
    local y0=y+math.floor((self.height-size.h)/2)
    local anchor=self.anchor or Geom:new{}
    anchor.x,anchor.y,anchor.w,anchor.h=x,y0,size.w,size.h
    self.anchor=anchor
    if not self.suppress and self[1] and not self.placeholder then
        self[1]:paintTo(bb,x,y0)
    else
        local colors=Theme.current().color
        paint(bb,x,y,self.width,self.height,colors.page)
        if not self.suppress and self.placeholder then
            self.placeholder:paintTo(bb,x,y)
        elseif not self.suppress and self.idle then
            local unit=math.floor(math.min(self.width/13,self.height/10,self.unit*2))
            if unit<1 then return end
            local ink=colors.ink
            local left=x+math.floor((self.width-13*unit)/2)
            local top=y+math.floor((self.height-10*unit)/2)
            for _,row in ipairs(idle_rows)do paint(bb,left+row[1]*unit,top+row[2]*unit,row[3]*unit,unit,ink)end
        end
    end
end
return Bubble
