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
M.live=setmetatable({},{__mode="k"})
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
    M.live[self]=true
    local mode=Options.get("heatmap_mode");local weeks=Options.get("heatmap_weeks")
    local data=self.collected or Data.collect(self.ctx,weeks,mode~="calendar");self.collected=nil
    self.key,self.day=Data.signature(data),data.day
    self.mode,self.weeks=mode,weeks
    local w,h=self.opts.width,self.opts.height
    local heading=mode=="calendar"and "阅读热力图"or M.styleName()
    local plot=M.plot(data,mode,w,h,heading)
    return Tap.wrap(Center:new{dimen=Geom:new{w=w,h=h},plot},
        function()require("moonflow_home.heatmap_detail").open(self.ctx)end,function()self:showSettings()end)
end
function M.plot(data,mode,w,h,heading,detail)
    local t=Theme.current()
    local plot=Plot:new{width=w,height=h}
    local measure=Text.line("caption","0")
    local lh=measure:getSize().h
    measure:free()
    local gap=math.max(1,Theme.px(2))
    local summary_width=not detail and mode=="calendar"and w>=Theme.px(175)and Theme.px(58)or 0
    plot:label(data.error and "统计暂不可用"or heading,0,0,w-summary_width,not detail and "body"or nil)
    if summary_width>0 then
        plot:label(string.format("%d 周",math.ceil((data.finish-data.start)/604800-.01)),w-summary_width,0,summary_width)
    end
    local legend=Options.get("heatmap_legend")and w>=Theme.px(220)and h>=4*lh
    local top=lh+gap*3
    local foot_y=math.max(0,h-lh)
    local available=math.max(7,h-top-(legend and lh+gap*3 or lh)-lh-gap*2)
    local colors={[0]=t.color.page}
    for level,strength in ipairs{.34,.52,.70,.90}do colors[level]=Theme.mix(t.color.page,(mode=="calendar"and t.color.ink or t.color.accent),strength)end
    local function cell(x,y,size,level)
        plot:rect(x,y,size,size,t.color.rule)
        local border=size>=4 and 1 or 0
        plot:rect(x+border,y+border,size-2*border,size-2*border,colors[level])
    end
    if mode=="calendar"or mode=="hours"then
        local columns,count
        if mode=="calendar"then columns,count=HW.buildRangeGrid(data.daily,data.start,data.today)
        else
            count=24;columns={}
            for hour=1,24 do columns[hour]={}
                for day=1,7 do columns[hour][day]={in_range=true,seconds=data.weekdays[day][hour]}end
            end
        end
        if count>w then return plot end
        local gutter=math.max(0,math.min(Theme.px(28),math.floor(w*.13),w-count))
        local cell_gap=math.min(gap,math.floor((w-gutter-count)/math.max(1,count-1)),
            math.floor((available-7)/6))
        local max_cell=math.min(Theme.px(24),math.floor((w-gutter-cell_gap*(count-1))/count),
            math.floor((available-cell_gap*6)/7))
        local size=math.max(1,math.floor(max_cell*Options.get("heatmap_scale")/100))
        local stride=size+cell_gap
        local grid_y=top+lh+gap
        if grid_y+6*stride+size>h then return plot end
        if mode=="calendar"or detail then
            foot_y=math.min(foot_y,grid_y+6*stride+size+Theme.px(t.space.sm))
        end
        local peak=0;for _,col in ipairs(columns)do for _,d in ipairs(col)do if d.in_range then peak=math.max(peak,d.seconds)end end end
        local last_label=-10000
        for column,col in ipairs(columns)do
            local x=gutter+(column-1)*stride
            for day,d in ipairs(col)do
                if d.in_range then cell(x,grid_y+(day-1)*stride,size,HW.classify(d.seconds,peak))end
                if mode=="calendar"and d.is_month_start and x-last_label>=Theme.px(34)then
                    plot:label(d.month.."月",x,top,math.min(Theme.px(40),w-x));last_label=x
                end
            end
            if mode=="hours"and(column-1)%6==0 then plot:label(tostring(column-1),x,top,math.min(Theme.px(28),w-x))end
        end
        if gutter>=Theme.px(16)then
            for i,text in ipairs{"周一","周三","周五"}do
                plot:label(text,0,grid_y+(i-1)*2*stride,gutter-gap)
            end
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
    local size=math.max(3,math.min(Theme.px(12),lh-2))
    local label_width=legend and w-5*(size+gap)-Theme.px(50)or w
    local caption=mode=="calendar"and "每天阅读时长"or "可定位到小时的会话记录"
    if mode~="calendar"and data.hours_error then caption="此月读版本没有分时汇总"end
    if detail or mode~="calendar"then plot:label(caption,0,foot_y,label_width)end
    if legend then
        local x=mode=="calendar" and math.floor((w-5*(size+gap))/2) or w-5*(size+gap)-Theme.px(24)
        plot:label("少",x-Theme.px(22),foot_y,Theme.px(20))
        for level=0,4 do cell(x+level*(size+gap),foot_y+1,size,level)end
        plot:label("多",w-Theme.px(20),foot_y,Theme.px(20))
    end
    return plot
end
function M.styleName()
    local mode=Options.get("heatmap_mode")
    for _,item in ipairs(Options.modes)do if item[1]==mode then return item[2]end end
end
function M.settings(changed,desktop)
    local Row=require("ui.themes.widgets.row")
    local Overlay=require("desktop.pages.setting.overlay")
    desktop=desktop or require("desktop.pages.setting").host(nil)
    local function set(key,value)
        if Options.set(key,value) and changed then changed()end
        if desktop.settings_overlay then desktop.settings_overlay:updateView()end
    end
    local function numeric(key,title,icon,min,max,suffix)
        return function(width)
            return Row.widget{width=width,title=title,icon=icon,status=tostring(Options.get(key))..suffix,
                callback=function()
                    Options.number(title,key,min,max,function()
                        if changed then changed()end
                        if desktop.settings_overlay then desktop.settings_overlay:updateView()end
                    end,suffix)
                end}
        end
    end
    Overlay.push(desktop,{id="feature:ext.moonflow:heatmap",title="阅读热力图",sections=function()
        return {{title="显示",rows={
            function(width)
                local items={}
                for _,mode in ipairs(Options.modes)do
                    items[#items+1]={value=mode[1],text=mode[2],subtitle=mode[3]}
                end
                return require("moonflow_home.choice").row{width=width,title="热力图样式",icon="calendar_view_month",items=items,
                    current=Options.get("heatmap_mode"),on_select=function(value)set("heatmap_mode",value)end}
            end,
            numeric("heatmap_weeks","显示周数","date_range",6,26," 周"),
            numeric("heatmap_scale","方格大小","grid_view",50,100,"%"),
            function(width)
                return Row.widget{width=width,title="显示图例",icon="legend_toggle",toggle=Options.get("heatmap_legend"),
                    callback=function()set("heatmap_legend",not Options.get("heatmap_legend"))end}
            end,
        }}}
    end})
end
function M.refreshVisible()
    for card in pairs(M.live)do
        if card.active then card:refresh()else card.pending=true end
    end
end
function M:showSettings()
    M.settings(M.refreshVisible,self.ctx.desktop)
end
function M:onDestroy()
    M.live[self]=nil
end
function M:onActivate()
    if self.slot and(self.pending or self.day~=os.date("%Y-%m-%d"))then
        self:refresh()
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
