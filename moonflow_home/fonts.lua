local M={}
local ascii="GeistPixel-Regular.ttf"
local chinese="fusion-pixel-12px-proportional-zh_hans.ttf"
local function bundled(name)
    return require("moonflow_home.paths").getPluginDir().."moonflow_home/fonts/"..
        (name==chinese and "fusion/" or "")..name
end
local function register(name)
    local ok,list=pcall(function()return require("fontlist"):getFontList()end)
    if not ok or type(list)~="table" then return end
    local file=bundled(name)
    for _,path in ipairs(list)do if path==file then return end end
    table.insert(list,1,file)
end
function M.face(detail)
    local Options=require("moonflow_home.options")
    local Theme=require("ui.themes")
    local Font=require("ui/font")
    local host=package.loaded["ui.fonts"]
    local selected=Options.get(detail and "critter_detail_font"or "critter_font")
    local size=Theme.fontSize(detail and 12 or 15)*Options.get(detail and "critter_detail_size"or "critter_text_size")/100
    if selected=="pixel"or selected=="geist"then
        local name=selected=="pixel"and chinese or ascii
        if host and host.getFace then
            -- Moon can open bundled files by absolute path, skipping the font catalog.
            local ok,face=pcall(host.getFace,bundled(name),math.max(10,math.floor(size)))
            if ok and face then return face end
        end
        if not M.registered or not M.registered[name]then
            register(name)
            M.registered=M.registered or {}
            M.registered[name]=true
        end
        selected=name
    end
    if selected=="system"then return Theme.face(detail and "xx_smallinfofont"or "cfont",size*100/Theme.scale())end
    size=math.max(10,math.floor(size))
    if host and host.getFace then
        local ok,face=pcall(host.getFace,selected,size)
        if ok and face then return face end
    end
    local ok,face=pcall(Font.getFace,Font,selected,size)
    return ok and face or require("ui.themes.widgets.text").face(detail and "caption"or "body")
end
local presets={
    {key="pixel",id=chinese,name="融合像素（内置中文）",kind="system",category="other"},
    {key="system",id="system",name="月读界面字体",kind="system",category="other"},
    {key="geist",id=ascii,name="Geist Pixel（内置拉丁）",kind="system",category="other"},
}
local function basename(id)return id and (id:match("([^/\\]+)$") or id)end
function M.label(id)
    for _,item in ipairs(presets)do
        if id==item.key or basename(id)==item.id then return item.name end
    end
    return basename(id)
end
function M.pick(title,current,on_select,documentOnly)
    local Picker=require("ui.widgets.fontpicker")
    local Catalog=require("ui.fonts.catalog")
    if not documentOnly then
        register(chinese)
        register(ascii)
    end
    local selected_id=basename(current)
    local items,seen={},{}
    for _,item in ipairs(presets)do
        if not documentOnly or item.key=="system"then
            items[#items+1]=documentOnly and {key="system",id="system",name="跟随原书",kind="system",category="other"} or item
            seen[item.id]=true
            if current==item.key then selected_id=item.id end
        end
    end
    local function show(fonts)
        for _,item in ipairs(fonts or {})do
            if item.id and not seen[item.id] then
                seen[item.id]=true
                items[#items+1]=item
            end
        end
        Picker.show({title=title,current_id=function()return selected_id end,
            on_select=function(item,id)on_select(item.key or id)end},items)
    end
    if Catalog.listLocalAsync then
        local Progress=require("ui.themes.widgets.progress_dialog")
        local loading=Progress:new{title=title,text="正在加载字体列表…",dismissable=false}
        loading:show()
        Catalog.listLocalAsync(function(fonts)
            if require("ui.exit_windows").exiting then return end
            loading:close()
            show(fonts)
        end)
        return
    end
    -- Legacy Moon only exposes a catalog that fetches online fonts.
    -- Feed its same picker from KOReader's already available local font list.
    local list={}
    for _,path in ipairs(require("fontlist"):getFontList())do
        local id=basename(path)
        list[#list+1]={id=id,name=id,kind="system"}
    end
    show(list)
end
return M
