-- Full Tiny Critter controller on Moon's optional home lifecycle.
local Base=require("desktop.pages.home.base")
local Theme=require("ui.themes")
local Geom=require("ui/geometry")
local Container=require("ui/widget/container/widgetcontainer")
local GestureRange=require("ui/gesturerange")
local Tap=require("ui.themes.widgets.tap")
local O=require("moonflow_home.options")
local Settings=require("moonflow_home.vendor.settings")
local Facts=require("moonflow_home.facts")
local Companion=setmetatable({},{__index=function(_,key)return require("moonflow_home.companion")[key]end,
    __newindex=function(_,key,value)require("moonflow_home.companion")[key]=value end})
local M=setmetatable({id="ext.moonflow.critter",label="像素读书伴侣",icon="pets",category="daily",
    hint="SimpleUI Tiny Critter · 完整对话、小游戏、挑战与自定义素材"},Base)
M.__index=M
local Stage=Container:extend{}
function Stage:init()self.dimen=Geom:new{w=self.width,h=self.height};self.positions={}end
function Stage:add(widget,x,y)
    self[#self+1]=widget;self.positions[#self.positions+1]={x=x,y=y}
end
function Stage:paintTo(bb,x,y)
    self.dimen.x,self.dimen.y=x,y
    for i,widget in ipairs(self)do local p=self.positions[i];widget:paintTo(bb,x+p.x,y+p.y)end
end
function M:heightRange()
    return {height=Theme.px(104*O.get("critter_scale")/100)+(self.dialog_reserve or 0),min=Theme.px(52)}
end
function M:createWidget()
    Companion.live[self]=true
    self.facts=self.facts or Facts.cached(self.ctx)or Facts.blank()
    local f=self.facts
    -- Settings can change while facts remain cached.
    f.critter_id,f.user_name=Settings.pick(),Settings.userName()
    f.daily_goal_secs,f.goal=O.get("critter_goal")*60,O.get("critter_annual_goal")
    local phrase=Companion.phrase(f,false)or{text="我在这里，陪你读下一页。",mood="neutral"}
    self.phrase=phrase
    local w,h=self.opts.width,self.opts.height
    local row_h=math.max(1,h-(self.dialog_reserve or 0))
    local scale=O.get(self.panel and "critter_panel_scale"or "critter_scale")/100
    local side=O.get(self.panel and "critter_panel_side"or "critter_side")
    local align=O.get(self.panel and "critter_panel_align"or "critter_align")
    local gap=Theme.px(6);local bubble_gap=Theme.px(12)
    local petw=math.max(1,math.min(Theme.px(104*scale),math.floor(w*.45)))
    local pet=require("moonflow_home.sprite").widget(Settings.pick(),phrase.mood or "neutral",petw,math.max(1,row_h-Theme.px(8)))
    local psize=pet:getSize()
    local budget=math.max(0,w-psize.w-math.min(w*.45,Theme.px(280*scale))-bubble_gap*2)
    local Assets=require("moonflow_home.vendor.assets")
    local catalog={};for _,entry in ipairs(Assets.decorList())do catalog[entry.id]=entry end
    local left,right={},{}
    local function decorations(ids,out)
        for _,id in ipairs(ids)do
            local entry=catalog[id]
            if entry and #out<2 and budget>Theme.px(12)then
                local image=require("moonflow_home.sprite").file(entry.path,math.min(budget,Theme.px(52*scale)),math.max(1,row_h-Theme.px(12)),pet.pixel)
                local size=image:getSize()
                if size.w<=budget then
                    out[#out+1]={widget=image,anchor=entry.anchor};budget=budget-size.w-gap
                elseif image.free then image:free()end
            end
        end
    end
    decorations(Settings.decorIds("left"),left);decorations(Settings.decorIds("right"),right)
    local decor_width=0
    for _,list in ipairs{left,right}do for _,d in ipairs(list)do decor_width=decor_width+d.widget:getSize().w+gap end end
    local speechw=math.max(1,math.min(Theme.px(280*scale),w-psize.w-decor_width-bubble_gap))
    local bubble=require("moonflow_home.bubble"):new{width=speechw,height=math.max(1,math.min(row_h,Theme.px(104*scale))),
        text=phrase.text,detail=phrase.sub,side=side,style=Settings.bubbleStyle(),unit=pet.pixel or Theme.px(2),scale=Theme.scale()/100*scale}
    self.bubble=bubble
    bubble.suppress=self.conversation_open
    local total=psize.w+speechw+bubble_gap+decor_width
    local x=align=="left"and 0 or(align=="right"and w-total or math.floor((w-total)/2))
    local stage=Stage:new{width=w,height=h}
    local function addDecor(list)
        for _,d in ipairs(list)do
            local size=d.widget:getSize();local y=d.anchor=="ceiling"and 0 or(d.anchor=="wall"and math.floor((row_h-size.h)/2)or row_h-size.h)
            stage:add(d.widget,x,y);x=x+size.w+gap
        end
    end
    addDecor(left)
    local pet_position
    local function addPet()pet_position={x=x,y=row_h-psize.h,w=psize.w,h=psize.h};stage:add(pet,x,row_h-psize.h);x=x+psize.w end
    local function addBubble()stage:add(bubble,x,math.floor((row_h-bubble:getSize().h)/2));x=x+speechw end
    if side=="left"then addPet();x=x+bubble_gap;addBubble()else addBubble();x=x+bubble_gap;addPet()end
    addDecor(right)
    local paint=stage.paintTo
    function stage:paintTo(bb,px,py)
        paint(self,bb,px,py)
        local rect=self.owner.critter_rect or Geom:new{}
        rect.x,rect.y,rect.w,rect.h=px+pet_position.x,py+pet_position.y,pet_position.w,pet_position.h
        self.owner.critter_rect=rect
    end
    stage.owner=self
    local tap=Tap.wrap(stage,function()self:interact()end,function()self:showSettings()end)
    -- Leave the decorative gaps and empty answer reservation to the home view.
    local function interactionRect()
        local pet_rect=self.critter_rect
        local speech=bubble.anchor
        if pet_rect and speech and pet_rect.combine then return pet_rect:combine(speech) end
        return pet_rect or speech or tap.dimen
    end
    tap.ges_events.TapThemeArea[1]=GestureRange:new{ges="tap",range=interactionRect}
    tap.ges_events.HoldThemeArea[1]=GestureRange:new{ges="hold",range=interactionRect}
    tap.key_events=tap.key_events or{}
    tap.key_events.MoonflowTalk={{"Press"},{"Enter"}}
    function tap:onMoonflowTalk()self._owner:interact();return true end
    tap._owner=self
    return tap
end
function M:interact()return Companion.talk(self)end
function M:showSettings(desktop)
    desktop=desktop or self.ctx and self.ctx.desktop
    return require("moonflow_home.menu").open(desktop,function()
        self.facts=nil;Companion.shown=nil;Companion.notify()
        if desktop then require("moonflow_engine").refresh(desktop)end
    end)
end
function M:requestFacts()
    if self.panel then return end -- quick panel only uses already known facts
    self.generation=(self.generation or 0)+1
    local generation=self.generation
    Facts.load(self.ctx,function()return self.active and self.slot~=nil and self.generation==generation end,function(facts,err)
        if not facts then self.stats_error=err;return end
        self.pending=nil
        local previous=self.phrase
        self.facts=Companion.prepare(facts,true)
        local next=Companion.phrase(self.facts,false)
        if not previous or not next or previous.text~=next.text or previous.sub~=next.sub or previous.mood~=next.mood then self:refresh()end
        if O.get("critter_ai")and O.get("critter_ai_auto")then require("moonflow_home.reading_ai").request(self,false,true)end
    end)
end
function M:onActivate()
    if self.panel then return end
    local cached=Facts.cached(self.ctx)
    if self.pending or not cached or self.day~=os.date("%Y-%m-%d")then
        self.pending=nil;self.day=os.date("%Y-%m-%d");self:requestFacts()
    elseif self.facts~=cached then
        self.facts=Companion.prepare(cached,true);self:refresh()
    end
end
function M:onDeactivate()
    self.generation=(self.generation or 0)+1
    require("moonflow_home.talk_window").close()
    local ai=package.loaded["moonflow_home.reading_ai"];if ai then ai.cancel()end
end
function M:onDestroy()Companion.live[self]=nil end
function M:onEvent(event)
    if event~="stats_changed"and event~="shelf_changed"then return end
    if event=="shelf_changed"and self.ctx.shelf_memo then self.ctx.shelf_memo.key=nil end
    Facts.invalidate()
    if self.active then self:requestFacts()else self.pending=true end
end
return M
