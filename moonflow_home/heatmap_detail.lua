-- Opened from the optional home card; no history is kept after closing.
local Modal=require("ui.themes.widgets.modal")
local Box=require("ui.themes.widgets.box")
local Text=require("ui.themes.widgets.text")
local Theme=require("ui.themes")
local UI=require("ui/uimanager")
local Vertical=require("ui/widget/verticalgroup")
local Horizontal=require("ui/widget/horizontalgroup")
local VSpan=require("ui/widget/verticalspan")
local HSpan=require("ui/widget/horizontalspan")
local Center=require("ui/widget/container/centercontainer")
local Geom=require("ui/geometry")
local Data=require("moonflow_home.data")
local Heatmap=require("moonflow_home.heatmap")
local _=require("moonflow_home.l10n")

local Detail=Modal:extend{covers_fullscreen=true,swipe_dismiss="off",page=0}

function Detail:init()
    Modal.init(self)
    self:updateView()
end

function Detail:updateView()
    local w,h=self.dimen.w,self.dimen.h
    local pad=math.min(Theme.px(self.theme.space.lg),math.floor(w*.045),math.floor(h*.045))
    local inner=w-2*pad
    local group=Vertical:new{align="left",
        Text.line("title",_("阅读热力图"),{width=inner}),
        VSpan:new{width=pad},
    }
    local message=_("正在读取阅读记录…")
    local data=self.snapshot and Data.historyPage(self.snapshot,self.page)
    if data then
        message=string.format(_("%s 至 %s · %d 分钟"),
            os.date("%Y-%m-%d",data.start),data.day,math.floor(data.total/60))
        if data.error then message=_("部分阅读统计暂不可用")end
    end
    group[#group+1]=Text.line("body",message,{width=inner})
    group[#group+1]=VSpan:new{width=pad}
    local buttons=self:buttonRow({
        {text=_("更早"),enabled=data and data.has_older or false,callback=function()self:turn(1)end},
        {text=_("较新"),enabled=self.page>0,callback=function()self:turn(-1)end},
        {text=_("关闭"),callback=function()self:close()end},
    },inner)
    local height=math.max(1,h-2*pad-group:getSize().h-buttons:getSize().h-pad)
    local charts
    if data then
        if w>h then
            local left=math.floor((inner-pad)/2)
            charts=Horizontal:new{align="top",
                Heatmap.plot(data,"calendar",left,height,_("每日阅读"),true),
                HSpan:new{width=pad},
                Heatmap.plot(data,"hours",inner-pad-left,height,_("星期 × 时段"),true),
            }
        else
            local top=math.floor((height-pad)/2)
            charts=Vertical:new{align="left",
                Heatmap.plot(data,"calendar",inner,top,_("每日阅读"),true),
                VSpan:new{width=pad},
                Heatmap.plot(data,"hours",inner,height-pad-top,_("星期 × 时段"),true),
            }
        end
    else
        charts=VSpan:new{width=height}
    end
    group[#group+1]=charts
    group[#group+1]=VSpan:new{width=pad}
    group[#group+1]=buttons
    group:resetLayout()
    if self[1] then self[1]:free()end
    self:setPanel(Box:new{style={bg=Theme.current().color.page},width=w,height=h,
        Center:new{dimen=Geom:new{w=w,h=h},group}})
    self.data=data
end

function Detail:turn(delta)
    if not self.data or(delta>0 and not self.data.has_older)or self.page+delta<0 then return end
    self.page=self.page+delta
    self:updateView()
    UI:setDirty(self,"ui")
end

function Detail:onBookWindowPage(direction)
    if direction==-1 or direction==1 then self:turn(-direction)end
    return true
end

function Detail:onCloseWidget()
    self.closed=true
    self.snapshot,self.data=nil,nil
    return Modal.onCloseWidget(self)
end

local M={}
function M.open(ctx)
    local detail=Detail:new{}
    detail:show()
    UI:nextTick(function()
        if detail.closed then return end
        detail.snapshot=Data.history(ctx)
        detail:updateView()
        UI:setDirty(detail,"ui")
    end)
    return detail
end
return M
