--[[
moon_source.lua — 月读（moon reader）扩展入口

事实依据：docs/HOST_INTEGRATION.md §13 / §15
- 月读**不是装载器**：我们的插件仍是普通 KOReader 插件，月读扫插件目录里的
  `moon_source.lua`，取这个表就有首页卡片与快捷面板动作。
- 没有注册函数、没有 onCreate/onExit；只有 `provides.home_widgets` /
  `provides.features.panel.actions()`。
- `build(ctx, w, h)` **不得**调 `UIManager:show`，只返回控件。
- 顶部同样要打 package.path 补丁（KOReader/月读不会一直把插件目录留在 path 里）。
- 月读缺失时本文件依然可被 dofile（纯数据 + 惰性 require），不会影响 KOReader 侧。
--]]

local PLUGIN_DIR = ((debug.getinfo(1, "S").source:sub(2):match("(.*)[/\\]")) or "")
if PLUGIN_DIR ~= "" then
    local init_path = PLUGIN_DIR .. "/?/init.lua"
    if not package.path:find(init_path, 1, true) then
        package.path = init_path .. ";" .. package.path
    end
end

local function build_card(ctx,w,h)
    local Center=require("ui/widget/container/centercontainer")
    local Geom=require("ui/geometry")
    local Button=require("ui.themes.widgets.button")
    return Center:new{dimen=Geom:new{w=w,h=h},Button:new{
        text="人生重开",icon="sports_esports",width=w,
        callback=function() require("lr.host").open{from="moon"} end,
    }}
end

return {
    api = 1,
    id = "ext.liferestart",
    provides = {
        -- 我们不是"资源源"（不提供书源/漫画源）
        source = false,

        home_widgets = {
            {
                id = "liferestart",
                title = "人生重开",
                icon = "sports_esports",
                -- 月读按 heightRange 挑选可用格子；给一个温和范围
                heightRange = function()
                    local theme=require("ui.themes")
                    return {height=theme.px(theme.current().control.height+12)}
                end,
                build = function(ctx, w, h)
                    local ok, card = pcall(build_card, ctx, w, h)
                    if ok then return card end
                    return nil
                end,
                settings = {},
            },
        },

        features = {
            panel = {
                actions = function()
                    return {
                        {
                            id = "liferestart_open",
                            title = "人生重开",
                            icon = "sports_esports",
                            scope = "desktop",
                            run = function()
                                return require("lr.host").open{from="quick"}
                            end,
                        },
                    }
                end,
            },
        },
    },
}
