local Life=require("moonflow_home.life_journal")
local Modal=require("ui.themes.widgets.modal")
local Theme=require("ui.themes")
local Text=require("ui.themes.widgets.text")
local Box=require("ui.themes.widgets.box")
local UI=require("ui/uimanager")
local Vertical=require("ui/widget/verticalgroup")
local Span=require("ui/widget/verticalspan")
local Top=require("ui/widget/container/topcontainer")
local Geom=require("ui/geometry")
local Settings=require("utils.settings")
local _=require("moonflow_home.l10n")
local ID="ext.moonflow"
local Screen=Modal:extend{covers_fullscreen=true,swipe_dismiss="off"}
local current

function Screen:init()
    Modal.init(self)
    local saved=Settings.getSource(ID).life_journal
    self.state=Life.valid(saved) and saved or nil
    self.mode=self.state and "play" or "talents"
    self.offer=Life.offer()
    self:updateView()
end

function Screen:save()
    Settings.getSource(ID).life_journal=self.state
    Settings.saveSource(ID)
end

function Screen:change(mode)
    self.mode=mode or self.mode
    self:updateView()
    UI:setDirty(self,"ui",self.content_region)
end

function Screen:updateView()
    local w,h=self.dimen.w,self.dimen.h
    local compact=w>h
    local pad=math.max(1,math.min(Theme.px(14),math.floor(w*.04),math.floor(h*.035)))
    local gap=math.max(1,math.floor(pad/3))
    local width=w-2*pad
    local group=Vertical:new{align="left"}
    local function add(widget)
        group[#group+1]=widget
        group[#group+1]=Span:new{width=gap}
    end
    local function line(text,role)
        add(Text.line(role or "caption",text,{width=width}))
    end
    local function prose(text)
        add(Text.box("body",text,width,{max_lines=compact and 3 or 6}))
    end
    local function action(label,fn,enabled)
        return {text=_(label),callback=fn,enabled=enabled}
    end
    local function buttons(items)
        add(self:buttonRow(items,width))
    end
    local state=self.state
    line(_("人生岔路"),"title")
    if self.mode=="talents" then
        line(_("选一个天赋，开始这一生。"))
        for _,id in ipairs(self.offer)do
            local talent=Life.talents[id]
            buttons({action(talent.name.." · "..talent.desc,function()
                if self.mode~="talents" then return end
                self.state=Life.new(id)
                self.result=nil
                self:save()
                self:change("play")
            end)})
        end
        buttons({action("换一组",function()self.offer=Life.offer();self:change()end),
            action("关闭",function()self:close()end)})
    elseif self.mode=="restart" then
        prose(_("重开会替换当前存档。"))
        buttons({action("取消",function()self:change("play")end),
            action("确认重开",function()self.offer=Life.offer();self:change("talents")end)})
    elseif self.mode=="history" then
        local entry=state.log[self.history]
        line(string.format(_("%d 岁 · %d / %d"),entry.age,self.history,#state.log),"body")
        prose(entry.text)
        buttons({action("前一页",function()self.history=self.history-1;self:change()end,self.history>1),
            action("后一页",function()self.history=self.history+1;self:change()end,self.history<#state.log),
            action("返回",function()self:change("play")end)})
    else
        local event=Life.event(state)
        local summary={}
        for i,label in ipairs(Life.attributes)do summary[i]=_(label).." "..state.stats[i] end
        line(table.concat(summary,"   "))
        if self.result or not event then
            local entry=state.log[#state.log]
            line(event and string.format(_("%d 岁"),entry.age) or _("结局").." · ".._(Life.ending(state)),"body")
            prose(entry.text)
            if event then buttons({action("继续",function()self.result=nil;self:change()end)}) end
        else
            line(string.format(_("%d 岁 · 第 %d 次选择"),event[1],state.turn),"body")
            prose(event[2])
            local turn=state.turn
            for index,choice in ipairs(event[3])do
                local choice_index=index
                local enabled=Life.canChoose(state,choice)
                local need=choice[4]
                local label=enabled and choice[1] or string.format(_("%s（需%s %d）"),choice[1],Life.attributes[need[1]],need[2])
                buttons({action(label,function()
                    if self.mode~="play" or state.turn~=turn or self.result then return end
                    if Life.step(state,choice_index) then
                        self.result=true
                        self:save()
                        self:change()
                    end
                end,enabled)})
            end
        end
        buttons({action("回顾",function()self.history=#state.log;self:change("history")end),
            action("重开",function()self:change("restart")end),
            action("关闭",function()self:close()end)})
    end
    local old=self.content_region
    local used=math.min(h,group:getSize().h+2*pad)
    if self[1] then self[1]:free() end
    self:setPanel(Box:new{width=w,height=h,style={bg=Theme.current().color.page},
        Top:new{dimen=Geom:new{w=width,h=h},Vertical:new{align="left",
            Span:new{width=pad},group}}})
    self.content_region=Geom:new{x=0,y=0,w=w,h=math.max(used,old and old._used or 0)}
    self.content_region._used=used
end

function Screen:onCloseWidget()
    if current==self then current=nil end
    local on_exit=self.on_exit
    self.on_exit=nil
    local result=Modal.onCloseWidget(self)
    if on_exit then
        UI:nextTick(function()
            if not require("ui.exit_windows").exiting then on_exit()end
        end)
    end
    return result
end

local M={}
function M.open(on_exit)
    if current then return current end
    current=Screen:new{on_exit=on_exit}
    current:show()
    return current
end
return M
