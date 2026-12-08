-- Exact SimpleUI bubble builder, hosted in a fixed Moon home-component slot.
local Container=require("ui/widget/container/widgetcontainer")
local Geom=require("ui/geometry")
local Theme=require("ui.themes")
local Original=require("moonflow_home.vendor.bubble")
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
    self[1],self.placeholder,self.placeholder_message=nil,nil,nil
    if not text or text==""then
        self:showPlaceholder(require("moonflow_home.l10n")("点击与伴侣聊天"))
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
function Bubble:paintTo(bb,x,y)
    self.dimen.x,self.dimen.y=x,y
    local size=self[1] and not self.placeholder and self[1]:getSize() or self.dimen
    local y0=y+math.floor((self.height-size.h)/2)
    self.anchor=Geom:new{x=x,y=y0,w=size.w,h=size.h}
    if not self.suppress and self[1] and not self.placeholder then
        self[1]:paintTo(bb,x,y0)
    else
        require("moonflow_home.paint").rect(bb,x,y,self.width,self.height,Theme.current().color.page)
        if not self.suppress and self.placeholder then self.placeholder:paintTo(bb,x,y)end
    end
end
return Bubble
