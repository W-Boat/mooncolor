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
local HOME_HEIGHT, PANEL_HEIGHT, BASE_WIDTH=92,104,180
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
function M:scale()
    local screen=require("device").screen
    local w,h=screen:getWidth(),screen:getHeight()
    local scale=O.get(self.panel and "critter_panel_scale"or "critter_scale")/100
    if w<=h then return scale end
    local gap=Theme.px(14)
    return scale*math.floor((w-3*gap)/2)/math.max(1,h-2*gap)
end
local function rowHeight(self)
    return self.panel and PANEL_HEIGHT or HOME_HEIGHT
end
function M:heightRange(ctx, opts)
    local scale=self:scale()
    local width=opts and opts.width or ctx and ctx.width
    if width then scale=math.min(scale,width/math.max(1,Theme.px(BASE_WIDTH)))end
    local height=Theme.px(rowHeight(self)*scale)
    if opts and opts.height then height=math.min(height,opts.height)end
    return {height=math.max(1,height)}
end
function M:createWidget()
    Companion.live[self]=true
    self.facts=self.facts or Facts.cached(self.ctx)or Facts.blank()
    local f=self.facts
    -- Settings can change while facts remain cached.
    f.critter_id,f.user_name=Settings.pick(),Settings.userName()
    f.daily_goal_secs,f.goal=Facts.goals()
    local phrase=Companion.phrase(f,false)or{text="我在这里，陪你读下一页。",mood="neutral"}
    self.phrase=phrase
    local w,h=self.opts.width,self.opts.height
    -- Fit the requested scale to the slot, including short multi-column cards.
    local base_h=rowHeight(self)
    local scale=math.min(self:scale(),h/math.max(1,Theme.px(base_h)),w/math.max(1,Theme.px(BASE_WIDTH)))
    local row_h=math.max(1,math.min(h,Theme.px(base_h*scale)))
    local row_top=math.max(0,math.floor((h-row_h)/2))
    local side=O.get(self.panel and "critter_panel_side"or "critter_side")
    local align=O.get(self.panel and "critter_panel_align"or "critter_align")
    local gap=Theme.px(6*scale);local bubble_gap=Theme.px(12*scale)
    local petw=math.max(1,math.floor(w*.38))
    local sprite_h=row_h
    local Sprite=require("moonflow_home.sprite")
    local neutral=Sprite.widget(f.critter_id,"neutral",petw,sprite_h)
    local neutral_size=neutral:getSize()
    local pet=neutral
    local mood=phrase.mood or "neutral"
    local unit=neutral.pixel or Theme.px(2)
    local style=Settings.bubbleStyle()
    local available=math.max(1,w-neutral_size.w-gap)
    local target=Theme.px(280*scale)
    local min_speech=math.min(available,math.max(math.min(target,math.floor(w*.4)),
        require("moonflow_home.vendor.bubble").minWidth(Theme.scale()/100*scale,true,style,unit)))
    local budget=available-min_speech
    local Assets=require("moonflow_home.vendor.assets")
    if mood~="neutral"then
        local character=Assets.get(f.critter_id)
        if character and Assets.imagePath(character,mood)~=Assets.imagePath(character,"neutral")then
            pet=Sprite.widget(f.critter_id,mood,neutral_size.w,sprite_h)
            if neutral.free then neutral:free()end
        end
    end
    local psize=pet:getSize()
    local left,right={},{}
    local ids={left=Settings.decorIds("left"),right=Settings.decorIds("right")}
    local catalog={}
    if budget>=Theme.px(12) and (#ids.left>0 or #ids.right>0)then
        for _,entry in ipairs(Assets.decorList())do catalog[entry.id]=entry end
    end
    local decor_width,closed=0,{}
    local function addDecoration(which,list,id)
        local entry=catalog[id]
        if not entry or closed[which] then return end
        local spacing=#list==0 and which~=side and bubble_gap or gap
        local room=budget-decor_width-spacing
        if room<Theme.px(12)then closed[which]=true;return end
        local image=Sprite.file(entry.path,math.min(room,Theme.px(52*scale)),sprite_h,neutral.pixel,entry.anchor=="floor")
        local size=image:getSize()
        if size.w>room then
            if image.free then image:free()end
            closed[which]=true
            return
        end
        list[#list+1]={widget=image,anchor=entry.anchor,spacing=spacing}
        decor_width=decor_width+size.w+spacing
    end
    for rank=1,Settings.DECOR_PER_SIDE do
        addDecoration("left",left,ids.left[#ids.left+1-rank])
        addDecoration("right",right,ids.right[rank])
    end
    local speechw=math.max(1,math.min(target,available-decor_width))
    local bubble=require("moonflow_home.bubble"):new{width=speechw,height=sprite_h,
        text=phrase.text,detail=phrase.sub,side=side,style=style,unit=unit,scale=Theme.scale()/100*scale}
    self.bubble=bubble
    bubble.suppress=self.conversation_open
    local total=neutral_size.w+speechw+gap+decor_width
    local x=align=="left"and 0 or(align=="right"and w-total or math.floor((w-total)/2))
    local stage=Stage:new{width=w,height=h}
    local function placeDecor(d,before)
        local size=d.widget:getSize()
        local y=d.anchor=="ceiling"and 0 or(d.anchor=="wall"and math.floor((row_h-size.h)/2)or row_h-size.h)
        if not before then x=x+d.spacing end
        stage:add(d.widget,x,row_top+y);x=x+size.w
        if before then x=x+d.spacing end
    end
    for i=#left,1,-1 do placeDecor(left[i],true)end
    local pet_position
    local function addPet()
        local px=x+math.floor((neutral_size.w-psize.w)/2)
        pet_position={x=px,y=row_top+row_h-psize.h,w=psize.w,h=psize.h}
        stage:add(pet,px,pet_position.y);x=x+neutral_size.w
    end
    local speech_x
    local function addBubble()
        speech_x=x
        stage:add(bubble,x,row_top+math.floor((row_h-bubble:getSize().h)/2))
        x=x+speechw
    end
    if side=="left"then addPet();x=x+gap;addBubble()else addBubble();x=x+gap;addPet()end
    for _,d in ipairs(right)do placeDecor(d,false)end
    local paint=stage.paintTo
    function stage:paintTo(bb,px,py)
        paint(self,bb,px,py)
        local rect=self.owner.critter_rect or Geom:new{}
        rect.x,rect.y,rect.w,rect.h=px+pet_position.x,py+pet_position.y,pet_position.w,pet_position.h
        self.owner.critter_rect=rect
    end
    stage.owner=self
    local tap=Tap.wrap(stage,function()self:interact()end,function()self:showSettings()end)
    -- Use the assigned dialogue row, including the space around the lettering.
    -- A stats refresh can replace the text before the replacement is painted.
    local left_edge=math.min(pet_position.x,speech_x)
    local right_edge=math.max(pet_position.x+pet_position.w,speech_x+speechw)
    local hit=Geom:new{w=right_edge-left_edge,h=row_h}
    local function interactionRect()
        hit.x,hit.y=tap.dimen.x+left_edge,tap.dimen.y+row_top
        return hit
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
function M:dirty()
    if not self.panel then return Base.dirty(self)end
    local slot=self.slot
    if self.active and slot and slot.painted and self.panel_host then
        require("ui/uimanager"):setDirty(self.panel_host,"ui",slot.painted:copy())
    end
end
function M:showSettings(desktop)
    desktop=desktop or self.ctx and self.ctx.desktop
    return require("moonflow_home.menu").open(desktop)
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
        if not previous or not next or previous.mood~=next.mood then
            self:refresh()
        elseif previous.text~=next.text or previous.sub~=next.sub then
            self.phrase=next
            self.bubble:setSpeech(next.text,next.sub)
            self:dirty()
        end
        if O.get("critter_ai")and O.get("critter_ai_auto")and O.get("critter_ai_day")~=os.date("%Y-%m-%d")then
            local UI=require("ui/uimanager")
            local defer=UI.tickAfterNext or UI.nextTick
            defer(UI,function()
                if self.active and self.generation==generation then require("moonflow_home.reading_ai").request(self,false,true)end
            end)
        end
    end)
end
function M:onActivate()
    if self.panel then return end
    if self.layout_pending then
        self.layout_pending=nil
        self:refresh()
    end
    local cached=Facts.cached(self.ctx)
    if self.pending or not cached or self.day~=os.date("%Y-%m-%d")then
        self.pending=nil;self.day=os.date("%Y-%m-%d");self:requestFacts()
    elseif self.facts~=cached then
        self.facts=Companion.prepare(cached,true);self:refresh()
    end
end
function M:onDeactivate()
    self.generation=(self.generation or 0)+1
    require("moonflow_home.talk_window").close(self)
    local ai=package.loaded["moonflow_home.reading_ai"];if ai then ai.cancel(self)end
end
function M:onDestroy()
    Companion.live[self]=nil
    local ai=package.loaded["moonflow_home.reading_ai"];if ai then ai.cancel(self)end
end
function M:onEvent(event)
    if event~="stats_changed"and event~="shelf_changed"then return end
    if event=="shelf_changed"and self.ctx.shelf_memo then self.ctx.shelf_memo.key=nil end
    Facts.invalidate()
    if self.active then self:requestFacts()else self.pending=true end
end
return M
