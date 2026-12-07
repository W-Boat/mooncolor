local M={}
local REPO="W-Boat/moonflow"
local DIRECTORY="moonflow.koplugin"
local _=require("moonflow_home.l10n")

local function toast(text)
    require("ui.themes.widgets.toast"):new{text=_(text)}:show()
end

function M.release(data)
    if type(data)~="table"or type(data.tag_name)~="string"or data.draft or data.prerelease then return end
    local version=data.tag_name:match("^v(%d+%.%d+%.%d+)$")
    if not version then return end
    local name=DIRECTORY.."-"..version..".zip"
    local url="https://github.com/"..REPO.."/releases/download/"..data.tag_name.."/"..name
    for _,asset in ipairs(data.assets or {})do
        if asset.name==name and asset.browser_download_url==url then
            return {type="github",host="github.com",owner="W-Boat",repo="moonflow",kind="moon",
                title="moonflow",version=version,release_tag=data.tag_name,
                meta={plugin=DIRECTORY},release_assets={{name=name,url=url}}}
        end
    end
end

function M.open(desktop)
    local ok,Catalog=pcall(require,"features.marketplace.catalog")
    if not ok or not desktop or not desktop.plugin or not desktop.plugin.path then
        toast("当前月读版本没有插件市场。")
        return
    end
    local item=Catalog.byPluginDir and Catalog.byPluginDir(DIRECTORY)
    if item and type(item.owner)=="string"and item.owner:lower()=="w-boat"
        and type(item.repo)=="string"and item.repo:lower()=="moonflow"then
        local Page=require("features.marketplace.page")
        local Installed=require("features.marketplace.installed")
        local locals=Installed.index(desktop.plugin.path)
        local local_plugin=locals[DIRECTORY]
        if local_plugin then Page.manage(desktop,{plugin=item,local_plugin=local_plugin},locals)
        else Page.openPlugin(desktop,item,"browse",locals)end
        return
    end
    if desktop.moonflow_market_request then return end
    local request={}
    desktop.moonflow_market_request=request
    local ok_request,handle=pcall(function()
        return require("http.request").get("https://api.github.com/repos/"..REPO.."/releases/latest",
            {timeout=12,max_bytes=256*1024},function(body)
                if desktop.moonflow_market_request~=request then return end
                desktop.moonflow_market_request=nil
                if desktop.closed or require("ui.exit_windows").exiting then return end
                local decoded,data=pcall(function()return require("json").decode(body or "")end)
                local release=decoded and M.release(data)
                if not release then toast("暂时无法读取 moonflow 的更新。");return end
                if not Catalog.isNewer(release.version,require("moonflow_engine").VERSION)then
                    local Installed=require("features.marketplace.installed")
                    local locals=Installed.index(desktop.plugin.path)
                    if locals[DIRECTORY]then
                        require("features.marketplace.page").manage(desktop,
                            {plugin=release,local_plugin=locals[DIRECTORY]},locals)
                    else toast("moonflow 已是最新版。")end
                    return
                end
                require("features.marketplace.page").installPlugin(desktop,release)
            end)
    end)
    if not ok_request or(not handle and desktop.moonflow_market_request==request)then
        desktop.moonflow_market_request=nil
        toast("暂时无法读取 moonflow 的更新。")
    end
end
return M
