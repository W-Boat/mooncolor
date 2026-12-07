local M={}
local REPO="W-Boat/moonflow"
local DIRECTORY="moonflow.koplugin"
local ENDPOINTS={
    "https://api.github.com/repos/"..REPO.."/releases/latest",
    "https://api.ankio.net/gh/repos/"..REPO.."/releases/latest",
}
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
    if type(data.assets)~="table"then return end
    for _,asset in ipairs(data.assets)do
        if type(asset)=="table"and asset.name==name and asset.browser_download_url==url then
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
    local function attempt(index, previous)
        request.index=index
        local function done(body,err,res)
            if desktop.moonflow_market_request~=request or request.index~=index then return end
            if desktop.closed or require("ui.exit_windows").exiting then
                desktop.moonflow_market_request=nil
                return
            end
            local release
            local reason
            if body then
                local ok,data=pcall(function()return require("json").decode(body)end)
                release=ok and M.release(data)
                reason=ok and _("发布信息里没有匹配的安装包")or _("发布信息格式无效")
            else
                local status=res and tonumber(res.code)
                reason=status and status>0 and ("HTTP "..status)or tostring(err or _("未收到响应"))
            end
            if not release and ENDPOINTS[index+1]then return attempt(index+1,reason)end
            desktop.moonflow_market_request=nil
            if not release then
                toast(string.format(_("moonflow 更新检查失败\nGitHub：%s\n月读代理：%s"),previous or "",reason))
                return
            end
            if Catalog.isNewer(release.version,require("moonflow_engine").VERSION)then
                require("features.marketplace.page").installPlugin(desktop,release)
            else
                local locals=require("features.marketplace.installed").index(desktop.plugin.path)
                if locals[DIRECTORY]then
                    require("features.marketplace.page").manage(desktop,
                        {plugin=release,local_plugin=locals[DIRECTORY]},locals)
                else toast("moonflow 已是最新版。")end
            end
        end
        local ok,handle=pcall(function()
            return require("http.request").get(ENDPOINTS[index],{
                timeout=12,max_bytes=256*1024,allow_redirects=true,
                headers={Accept="application/vnd.github+json",["X-GitHub-Api-Version"]="2022-11-28",["User-Agent"]="moonflow"},
            },done)
        end)
        if not ok or not handle then done(nil,ok and nil or _("请求未能启动"))end
    end
    attempt(1)
end
return M
