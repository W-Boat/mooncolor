local Base=require("desktop.pages.home.base")
local Theme=require("ui.themes")
local Button=require("ui.themes.widgets.button")
local Center=require("ui/widget/container/centercontainer")
local Geom=require("ui/geometry")
local _=require("moonflow_home.l10n")

local M=setmetatable({hint=_("离线文字游戏，支持自动存档")},Base)
M.__index=M

function M:heightRange()
    local height=Theme.px(Theme.current().control.height)
    return {height=height+Theme.px(12),min=height}
end

function M:createWidget()
    local w,h=self.opts.width,self.opts.height
    return Center:new{dimen=Geom:new{w=w,h=h},Button:new{
        text=_("人生岔路"),icon="sports_esports",width=w,
        callback=function()require("moonflow_home.life_screen").open()end,
    }}
end

return M
