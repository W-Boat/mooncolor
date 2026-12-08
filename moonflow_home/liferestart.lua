local M={}

function M.available()
    local ok, loader=pcall(require,"pluginloader")
    if not ok then return false end
    for _,plugin in ipairs(loader.enabled_plugins or {}) do
        if plugin.name=="liferestart" then return true end
    end
    return false
end

function M.open(from)
    local ok,host=pcall(require,"lr.host")
    if ok and type(host.open)=="function" then
        return host.open{from=from or "moon"}
    end
    require("ui.themes.widgets.toast"):new{text="人生重开插件无法加载"}:show()
end

function M.registerGame()
    if not M.available() then return end
    local ok, registry=pcall(require,"kogames.registry")
    if not ok or type(registry.LIST)~="table" or type(registry.load)~="function" then return end
    local id="moonflow_life_journal"
    for _,name in ipairs(registry.LIST) do
        if name==id then return end
    end
    local module="kogames.games."..id..".main"
    if package.preload[module] or package.loaded[module] then return end
    package.preload[module]=function()
        return {id=id,title="人生重开",tier="A",desc="墨水屏离线文字游戏",
            new=function()
                -- The game opens its own modal above the lobby.
                return {start=function() M.open("games") end}
            end}
    end
    local game=registry.load(id)
    if game then
        game.art=require("moonflow_home.paths").getPluginDir().."moonflow_home/liferestart.svg"
        registry.LIST[#registry.LIST+1]=id
    else
        package.preload[module]=nil
    end
end

return M
