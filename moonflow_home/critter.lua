-- Moon lifecycle adapter for SimpleUI Tiny Critter sprites and pure mood rules.
local Base=require("desktop.pages.home.base")
local Theme=require("ui.themes")
local Text=require("ui.themes.widgets.text")
local Tap=require("ui.themes.widgets.tap")
local Center=require("ui/widget/container/centercontainer")
local HG=require("ui/widget/horizontalgroup")
local HS=require("ui/widget/horizontalspan")
local Geom=require("ui/geometry")
local Options=require("moonflow_home.options")
local Data=require("moonflow_home.data")
local Mood=require("moonflow_home.vendor.mood")
local Challenge=require("moonflow_home.vendor.challenge")
local M=setmetatable({id="ext.mooncolor.critter",label="像素读书伴侣",icon="pets",category="daily",
    hint="SimpleUI Tiny Critter · 点按互动，无定时动画"},Base)
M.__index=M
local phrases={"书页翻过去，今天也向前了一点。","我就在这里，陪你读下一章。", "读累了就歇一下，故事不会跑掉。",
    "这一页里，有没有一句想记住的话？","慢慢读，不用赶。","你读书，我负责陪着。"}
function M:heightRange()return {height=Theme.px(148),min=Theme.px(120)}end
function M:collect()
    local data=Data.collect(self.ctx,1,false)
    local state=Mood.update(data.day,data.today_secs,Options.get("critter_goal")*60)
    local challenge=Challenge.read()
    if challenge then
        local next=Challenge.evaluated(challenge,{today_secs=data.today_secs})
        if next.done and not next.credited then
            state=Mood.reward(state,5);Mood.write(state);next=Challenge.credited(next)
            self.message,self.face="挑战完成！我们又一起读完了一小段。","party"
        end
        if not require("moonflow_home.vendor.state").same(next,challenge)then Challenge.write(next)end
        challenge=next
    end
    self.data,self.mood,self.challenge=data,state,challenge
    self.key=Data.signature(data)
    return data,state
end
function M:createWidget()
    self.pending=nil
    local data,state=self:collect()
    local w,h=self.opts.width,self.opts.height
    local t=Theme.current()
    local face=self.face or({grumpy="grumpy",meh="sad",okay="neutral",happy="happy",radiant="cheer"})[Mood.tier(state.score)]
    if not self.face and tonumber(os.date("%H"))<6 then face="sleepy"end
    local phrase=self.message or(data.today_secs>0 and string.format("今天已经读了 %d 分钟。\n%s",math.floor(data.today_secs/60),phrases[(tonumber(os.date("%j"))%#phrases)+1])
        or phrases[(tonumber(os.date("%j"))%#phrases)+1])
    if data.error then phrase="阅读统计暂不可用，我先陪你坐一会儿。"end
    local petw=math.max(1,math.min(Theme.px(120),math.floor(w*.32)))
    local gap=Theme.px(8);local speechw=math.max(1,w-petw-gap)
    local pet=Center:new{dimen=Geom:new{w=petw,h=h},require("moonflow_home.sprite").widget(Options.get("critter"),face,petw,h-Theme.px(8))}
    local bubble=require("moonflow_home.bubble"):new{width=speechw,height=math.min(h,Theme.px(130)),text=phrase,side=Options.get("critter_side")}
    local speech=Center:new{dimen=Geom:new{w=speechw,h=h},bubble}
    local row=HG:new{align="center"}
    local left=Options.get("critter_side")=="left"
    row[1]=left and pet or speech;row[2]=HS:new{width=gap};row[3]=left and speech or pet
    return Tap.wrap(row,function()self:interact()end)
end
function M:interact()
    local challenge=self.challenge
    local title=string.format("读书伴侣 · 心情 %d / 100",self.mood.score)
    local text=challenge and(challenge.done and "今日挑战已完成 ✓"or string.format("今日挑战：%d / %d 分钟",Challenge.progress(challenge,{today_secs=self.data.today_secs}).have,challenge.target))
        or "接受挑战：接下来一起读 10 分钟"
    require("ui.themes.widgets.sheet"):new{title=title,items={
        {text="摸摸脑袋",callback=function()
            self.mood=Mood.applyChoice(self.mood,2);Mood.write(self.mood)
            self.message,self.face="收到！我会一直陪你读下去。","love";self:refresh()
        end},
        {text="聊一句",callback=function()
            self.phrase_index=(self.phrase_index or tonumber(os.date("%j")))%#phrases+1
            self.message,self.face=phrases[self.phrase_index],"curious";self:refresh()
        end},
        {text=text,enabled=not challenge,callback=function()
            local accepted=Challenge.accept({kind="minutes",target=10},{today_secs=self.data.today_secs},os.time(),Challenge.read())
            if accepted then Challenge.write(accepted);self.message,self.face="约好了，接下来一起读 10 分钟！","playful";self:refresh()end
        end},
        {text="伴侣设置",callback=function()self:showSettings()end},
    }}:show()
end
function M:showSettings()
    local function changed()if self.slot then self:refresh()end end
    require("ui.themes.widgets.sheet"):new{title="像素读书伴侣",items={
        {text="选择角色（8 种）",callback=function()Options.choose("选择角色","critter",Options.characters,changed)end},
        {text="角色位置",callback=function()Options.choose("角色位置","critter_side",{{"left","左侧"},{"right","右侧"}},changed)end},
        {text="每日阅读目标",callback=function()Options.choose("每日目标","critter_goal",{{10,"10 分钟"},{15,"15 分钟"},{20,"20 分钟"},{30,"30 分钟"}},changed)end},
    }}:show()
end
function M:onActivate()
    if self.slot and self.data and(self.pending or self.data.day~=os.date("%Y-%m-%d"))then
        self.pending=nil
        self.message,self.face=nil,nil;Data.invalidate(self.ctx);self:refresh()
    end
end
function M:onEvent(event)
    if event~="stats_changed"or not self.slot then return end
    Data.invalidate(self.ctx)
    if not self.active then self.pending=true;return end
    local data=Data.collect(self.ctx,1,false)
    if Data.signature(data)==self.key then return end
    self.message,self.face=nil,nil;self:refresh()
end
return M
