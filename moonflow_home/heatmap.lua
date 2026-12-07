-- SimpleUI heatmap geometry adapted to Moon's component lifecycle and palette.
local Base=require("desktop.pages.home.base")
local Container=require("ui/widget/container/widgetcontainer")
local Center=require("ui/widget/container/centercontainer")
local Geom=require("ui/geometry")
local Theme=require("ui.themes")
local Text=require("ui.themes.widgets.text")
local Tap=require("ui.themes.widgets.tap")
local Data=require("moonflow_home.data")
local Options=require("moonflow_home.options")
local HW=require("moonflow_home.vendor.heatmap")
local Paint=require("moonflow_home.paint")
local M=setmetatable({id="ext.moonflow.heatmap",label="阅读热力图 · SimpleUI",icon="calendar_view_month",category="stats",
    hint="日历 / 星期时段 / 小时柱图，保留月读原生组件"},Base)
M.__index=M
local Plot=Container:extend{}
function Plot:init()
    self.dimen=Geom:new{w=self.width,h=self.height};self.rects={};self.positions={}
end
function Plot:label(text,x,y,width,role)
    local label=Text.line(role or "caption",text,{width=math.max(1,width),color=Theme.current().color.muted})
    self[#self+1]=label;self.positions[#self.positions+1]={x=x,y=y}
end
function Plot:rect(x,y,w,h,color)
    if w>0 and h>0 then self.rects[#self.rects+1]={x=x,y=y,w=w,h=h,color=color}end
end
function Plot:paintTo(bb,x,y)
    self.dimen.x,self.dimen.y=x,y
    for _,r in ipairs(self.rects)do Paint.rect(bb,x+r.x,y+r.y,r.w,r.h,r.color)end
    for i,child in ipairs(self)do local p=self.positions[i];child:paintTo(bb,x+p.x,y+p.y)end
end
function M:heightRange()return {height=Theme.px(220),min=Theme.px(180)}end
function M:createWidget()
    self.pending=nil
    local mode=Options.get("heatmap_mode");local weeks=Options.get("heatmap_weeks")
    local data=self.collected or Data.collect(self.ctx,weeks,mode~="calendar");self.collected=nil
    self.key,self.day=Data.signature(data),data.day
    self.mode,self.weeks=mode,weeks
    local w,h=self.opts.width,self.opts.height
    local heading=string.format("最近 %d 周 · %d 分钟",weeks,math.floor(data.total/60))
    local plot=M.plot(data,mode,w,h,heading)
    return Tap.wrap(Center:new{dimen=Geom:new{w=w,h=h},plot},
        function()require("moonflow_home.heatmap_detail").open(self.ctx)end,function()self:showSettings()end)
end
function M.plot(data,mode,w,h,heading,detail)
    local t=Theme.current()
    local plot=Plot:new{width=w,height=h}
    local lh=Text.line("caption","0"):getSize().h;local gap=math.max(1,Theme.px(2))
    plot:label(data.error and "统计暂不可用"or heading,0,0,w)
    local top=lh+gap*3;local bottom=Options.get("heatmap_legend")and lh+gap*3 or lh
    local available=math.max(7,h-top-bottom-lh-gap*2)
    local colors={[0]=t.color.page}
    for level,strength in ipairs{.34,.52,.70,.90}do colors[level]=Theme.mix(t.color.page,t.color.accent,strength)end
    local function cell(x,y,size,level)
        plot:rect(x,y,size,size,t.color.rule)
        local border=size>=4 and 1 or 0
        plot:rect(x+border,y+border,size-2*border,size-2*border,colors[level])
    end
    local foot_y=math.max(top,h-lh)
    if mode=="calendar"or mode=="hours"then
        local columns,count
        if mode=="calendar"then columns,count=HW.buildRangeGrid(data.daily,data.start,data.today)
        else
            count=24;columns={}
            for hour=1,24 do columns[hour]={}
                for day=1,7 do columns[hour][day]={in_range=true,seconds=data.weekdays[day][hour]}end
            end
        end
        local gutter=math.min(Theme.px(28),math.floor(w*.13))
        local max_cell=math.min(Theme.px(24),math.floor((w-gutter-gap*(count-1))/count),math.floor((available-gap*6)/7))
        local size=math.max(1,math.floor(max_cell*Options.get("heatmap_scale")/100))
        -- At very narrow widths shrink gaps too, keeping every cell in bounds.
        local stride=size+gap
        if gutter+(count-1)*stride+size>w then gap=0;stride=size;gutter=math.max(0,w-count*size)end
        if detail then foot_y=math.min(foot_y,top+lh+gap+7*stride+Theme.px(t.space.sm))end
        local peak=0;for _,col in ipairs(columns)do for _,d in ipairs(col)do if d.in_range then peak=math.max(peak,d.seconds)end end end
        local last_label=-10000
        for column,col in ipairs(columns)do
            local x=gutter+(column-1)*stride
            for day,d in ipairs(col)do
                if d.in_range then cell(x,top+lh+gap+(day-1)*stride,size,HW.classify(d.seconds,peak))end
                if mode=="calendar"and d.is_month_start and x-last_label>=Theme.px(34)then
                    plot:label(d.month.."月",x,top,math.min(Theme.px(40),w-x));last_label=x
                end
            end
            if mode=="hours"and(column-1)%6==0 then plot:label(tostring(column-1),x,top,math.min(Theme.px(28),w-x))end
        end
        for _,day in ipairs{1,3,5,7}do
            plot:label(({"一","二","三","四","五","六","日"})[day],0,top+lh+gap+(day-1)*stride,
                math.max(1,gutter-gap))
        end
    else
        local chart_h=math.max(1,available-lh-gap)
        local peak=0;for _,n in ipairs(data.hours)do peak=math.max(peak,n)end
        for hour=0,23 do
            local left=math.floor(hour*w/24);local right=math.floor((hour+1)*w/24)
            local n=data.hours[hour+1];local bh=peak>0 and math.floor(chart_h*n/peak)or 0
            plot:rect(left,top+chart_h,math.max(1,right-left-gap),1,t.color.rule)
            plot:rect(left,top+chart_h-bh,math.max(1,right-left-gap),bh,colors[HW.classify(n,peak)])
            if hour%6==0 then plot:label(tostring(hour),left,top+chart_h+gap,math.min(Theme.px(28),w-left))end
        end
    end
    local legend=Options.get("heatmap_legend")and w>=Theme.px(220)
    local size=math.max(3,math.min(Theme.px(12),lh-2))
    local label_width=legend and w-5*(size+gap)-Theme.px(50)or w
    local caption=mode=="calendar"and "每天阅读时长"or "可定位到小时的会话记录"
    if mode~="calendar"and data.hours_error then caption="此月读版本没有分时汇总"end
    plot:label(caption,0,foot_y,label_width)
    if legend then
        local x=w-5*(size+gap)-Theme.px(24)
        plot:label("少",x-Theme.px(22),foot_y,Theme.px(20))
        for level=0,4 do cell(x+level*(size+gap),foot_y+1,size,level)end
        plot:label("多",w-Theme.px(20),foot_y,Theme.px(20))
    end
    return plot
end
function M.settings(changed)
    require("ui.themes.widgets.sheet"):new{title="阅读热力图 · SimpleUI",items={
        {text="热力图样式",callback=function()Options.choose("热力图样式","heatmap_mode",Options.modes,changed)end},
        {text="显示周数 · "..Options.get("heatmap_weeks"),callback=function()
            Options.number("显示周数（6–26）","heatmap_weeks",6,26,changed)
        end},
        {text="方格大小 · "..Options.get("heatmap_scale").."%",callback=function()
            Options.number("方格大小（50–100%）","heatmap_scale",50,100,changed)
        end},
        {text=(Options.get("heatmap_legend")and "✓ "or "").."显示图例",callback=function()
            if Options.set("heatmap_legend",not Options.get("heatmap_legend"))and changed then changed()end
        end},
    }}:show()
end
function M:showSettings()
    M.settings(function()Data.invalidate(self.ctx);if self.slot then self:refresh()end end)
end
function M:onActivate()
    if self.slot and(self.pending or self.day~=os.date("%Y-%m-%d"))then
        self.pending=nil;Data.invalidate(self.ctx);self:refresh()
    end
end
function M:onEvent(event)
    if event~="stats_changed"or not self.slot then return end
    Data.invalidate(self.ctx)
    if not self.active then self.pending=true;return end
    local data=Data.collect(self.ctx,self.weeks,self.mode~="calendar")
    if Data.signature(data)==self.key then return end
    self.collected=data;self:refresh()
end
return M
