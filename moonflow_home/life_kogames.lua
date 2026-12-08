-- Preserve the existing registry ID so pinned entries survive the upgrade.
local M={}
local ID="moonflow_life_journal"
local MODULE="kogames.games."..ID..".main"
local ART="moonflow_home/life_icon.svg"

function M.attach()
    local ok,registry=pcall(require,"kogames.registry")
    if not ok or type(registry)~="table" or type(registry.LIST)~="table"
        or type(registry.load)~="function" then return false end
    for _,name in ipairs(registry.LIST)do
        if name==ID then return true end
    end
    if package.preload[MODULE] or package.loaded[MODULE] then return false end
    local _=require("moonflow_home.l10n")
    local art=require("moonflow_home.paths").getPluginDir()..ART
    package.preload[MODULE]=function()
        return {
            id=ID,title=_("人生重开模拟器"),tier="A",desc=_("原版网页 · 浏览器或扫码"),
            new=function(ctx)
                return {start=function()
                    ctx.host:closeScreen()
                    require("moonflow_home.life_restart").open(function()ctx:exit()end)
                end}
            end,
        }
    end
    -- A lazy registry load also invalidates the host's cached full list.
    local def=registry.load(ID)
    if not def then
        package.preload[MODULE]=nil
        return false
    end
    def.art=art
    registry.LIST[#registry.LIST+1]=ID
    return true
end

return M
