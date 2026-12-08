local M={}
local SOURCE="ext.moonflow"
local encode_limit=65536
local defaultKey="moonflow_layout_initialized"

local function settings()
    local Settings=require("utils.settings")
    return Settings.getSource(SOURCE),Settings
end

local function toast(text)
    require("ui.themes.widgets.toast"):new{text=text}:show()
end

local function name(value,limit)
    if type(value)=="string" and #value<=limit and not value:find("[%c<>]")
        and require("utils.text").isValidUtf8(value)then
        value=value:match("^%s*(.-)%s*$")
        if value~=""then return value end
    end
end

local limits={font_size={8,160},font_base_weight={-1,3},line_spacing={50,300},t_page_margin={0,140},
    b_page_margin={0,140},view_mode={0,1},status_line={0,1},render_dpi={0,1200},embedded_css={0,1},
    embedded_fonts={0,1},word_expansion={0,20},block_rendering_mode={0,3},visible_pages={1,2},
    sync_t_b_page_margins={0,1},font_gamma={0,90}}
local pairsLimits={h_page_margins={0,140,0,140},word_spacing={10,500,25,100}}

function M.validate(data)
    if type(data)~="table" then return end
    local title=name(data.name,100)
    if not title then return end
    local out={name=title,parts={}}
    if type(data.copt)=="table"then
        out.copt={}
        for key,range in pairs(limits)do
            local value=data.copt[key]
            if type(value)=="number" and value>=range[1] and value<=range[2] then out.copt[key]=value end
        end
        for key,range in pairs(pairsLimits)do
            local value=data.copt[key]
            if type(value)=="table" and #value==2 and type(value[1])=="number" and value[1]>=range[1] and value[1]<=range[2]
                and type(value[2])=="number" and value[2]>=range[3] and value[2]<=range[4] then out.copt[key]={value[1],value[2]}end
        end
    end
    out.font_face=name(data.font_face,180)
    if out.font_face and type(data.font_id)=="string" and not data.font_id:find("[/\\]") then
        out.font_id=name(data.font_id,180)
        out.font_name=name(data.font_name,180)
    end
    local parts=type(data.parts)=="table" and data.parts or {}
    if type(parts.typeset)=="table"then
        local ok,groups=pcall(require,"features.typeset.styles")
        if ok then
            local values={}
            for _,group in ipairs(groups)do for _,dimension in ipairs(group.dimensions)do
                for _,item in ipairs(dimension.options)do
                    if parts.typeset[dimension.key]==item.value then values[dimension.key]=item.value;break end
                end
            end end
            out.parts.typeset=values
        end
    end
    local detail=require("moonflow_home.typeset_detail").validate(data.details)
    if next(detail)then out.details=detail end
    return out
end

function M.export(preset)
    local valid=M.validate(preset)
    if valid then return require("json").encode{format="moonflow.layout",version=1,preset=valid}end
end

function M.import(text)
    if type(text)~="string" or #text>encode_limit then return end
    local ok,data=pcall(require("json").decode,text)
    if ok and type(data)=="table" and data.format=="moonflow.layout" and data.version==1 then return M.validate(data.preset)end
end

local function repo()
    local native=require("reader.presets")
    return native,native.list() or {}
end

local function store(preset)
    local _,list=repo()
    if #list>=64 then return false end
    list[#list+1]=preset
    require("utils.settings").save("reader")
    return true
end

function M.apply(ui,preset)
    local native=repo()
    if not (ui and ui.document and ui.rolling and ui.doc_settings and ui.reloadDocument and not ui.tearing_down)then return false end
    if preset.copt and not require("ui.fonts.reader").supports(ui)then return false end
    if preset.font_id and preset.font_id~="" then
        local ok,face=pcall(function()return require("ui.fonts").faceForId(preset.font_id)end)
        if not ok or not face then
            toast("预设字体在本机不可用，继续应用其他排版")
            preset=setmetatable({font_id="",font_face=ui.font and ui.font.font_face or false},{__index=preset})
        end
    end
    if ui.styletweak then
        require("moonflow_home.typeset_detail").set(ui,preset.details,true,true,preset.parts and preset.parts.typeset)
    end
    local extraParts={}
    for id,part in pairs(preset.parts or {})do
        if id~="typeset" then extraParts[id]=part end
    end
    local ok=native.apply(ui,setmetatable({parts=extraParts},{__index=preset}))
    if ok and not preset.copt then
        if ui.handleEvent then ui:handleEvent(require("ui/event"):new("ApplyStyleSheet"))end
    end
    return ok
end

local platforms={
    {name="舒展屏读",font=24,leading=155,margin=22,top=28,bottom=28,parts={spacing="half",align="left",heading="left"},details={heading="bottom"}},
    {name="紧凑出版",font=22,leading=140,margin=12,top=22,bottom=22,parts={spacing="none",align="justify",heading="left",pagebreak="chapter"}},
    {name="留白书页",font=23,leading=150,margin=24,top=30,bottom=30,parts={spacing="half",align="justify",heading="left"},details={heading="left",heading_width=3}},
}

local function builtins()
    local out={}
    for i,p in ipairs(platforms)do out[i]={name=p.name,copt={font_size=p.font,line_spacing=p.leading,
        h_page_margins={p.margin,p.margin},t_page_margin=p.top,b_page_margin=p.bottom},parts={typeset=p.parts},details=p.details}end
    return out
end

function M.seed(doc,document)
    local path=document and document.file
    if type(path)~="string" or not path:lower():match("%.epub$") then return end
    if not doc or doc:readSetting(defaultKey) or doc:readSetting("doc_props") or doc:readSetting("last_xpointer")
        or (tonumber(doc:readSetting("last_percent")) or 0)>0 or doc:readSetting("font_face")
        or doc:readSetting("book_style_tweak") or doc:readSetting("copt_font_size") then return end
    local chosen=settings().layout_default
    if not chosen then return end
    local ok,native=pcall(require,"reader.presets")
    if not ok then return end
    for _,preset in ipairs(native.list() or {})do
        if preset.name==chosen then
            require("reader.prefs").write(doc,preset)
            local style=require("moonflow_home.typeset_detail").presetStyle(preset.details,preset.parts and preset.parts.typeset)
            if style and doc:readSetting("style_tweaks_enabled")~=false then
                doc:saveSetting("book_style_tweak",style)
                doc:saveSetting("book_style_tweak_enabled",true)
            end
            doc:saveSetting(defaultKey,true)
            return true
        end
    end
end

local function input(title,description,text,apply)
    require("ui.themes.widgets.input"):new{title=title,fields={{hint=description,text=text or "",height=80}},callback=apply}:show()
end

local function copy(text)
    if text then require("device").input.setClipboardText(text);toast("已复制排版预设 JSON")end
end

local function transferDirectory()
    local dir=require("moonflow_home.paths").userRoot().."/presets"
    if require("utils.paths").ensureDir(dir) then return dir end
end

function M.saveFile(preset,directory)
    local payload=M.export(preset)
    if not payload then return end
    local dir=directory or transferDirectory()
    if not dir then return end
    local lfs=require("libs/libkoreader-lfs")
    local stem=os.date("layout-%Y%m%d-%H%M%S")
    for i=0,99 do
        local path=dir.."/"..stem..(i>0 and "-"..i or "")..".moonflow.json"
        if not lfs.attributes(path,"mode") then
            if require("utils.fs").write(path,payload) then return path end
            return
        end
    end
end

function M.loadFile(path)
    local file=io.open(path,"rb")
    if not file then return end
    local content=file:read(encode_limit+1)
    file:close()
    return M.import(content)
end

local function reset(ui)
    if ui and ui.styletweak and ui.doc_settings then
        require("moonflow_home.typeset_detail").set(ui,{},false,true)
    end
end

function M.open(ui,desktop)
    local Overlay=require("desktop.pages.setting.overlay")
    local Row=require("ui.themes.widgets.row")
    local native,presets=repo()
    local function refresh()if desktop.settings_overlay then desktop.settings_overlay:updateView()end end
    local function row(title,icon,callback,status)
        return function(width)return Row.widget{width=width,title=title,icon=icon,callback=callback,status=status,status_on=status~=nil}end
    end
    local function default(title)
        local conf,storage=settings()
        conf.layout_default=title
        storage.saveSource(SOURCE)
    end
    local function importPreset(preset)
        if not preset then toast("预设格式无效");return end
        for _,old in ipairs(presets)do
            if old.name==preset.name then toast("已有同名预设，请先重命名");return end
        end
        local copt=preset.copt or {}
        local summary={preset.name}
        if copt.font_size then summary[#summary+1]="字号 "..copt.font_size end
        if copt.line_spacing then summary[#summary+1]="行距 "..copt.line_spacing.."%"end
        if copt.h_page_margins then summary[#summary+1]="左右边距 "..table.concat(copt.h_page_margins," / ")end
        local detail=table.concat(summary,"\n")
        require("ui.themes.widgets.confirm"):new{text=detail,ok_text="导入",ok_callback=function()
            if store(preset)then refresh()else toast("预设数量已达上限")end
        end}:show()
    end
    local function details(preset)
        Overlay.push(desktop,{title=preset.name,sections=function()
            local conf=settings()
            return {{rows={row("应用到本书","check",function()
                if not (ui and ui.document and ui.rolling)then toast("请先打开一本排版书籍");return end
                Overlay.closeAll(desktop)
                M.apply(ui,preset)
            end),row("复制预设 JSON","content_copy",function()copy(M.export(preset))end),
            row("导出预设文件","file_upload",function()
                local path=M.saveFile(preset)
                toast(path and "已保存至 "..path or "无法写入预设文件")
            end),
            row(conf.layout_default==preset.name and "取消新书默认" or "设为新书默认","star",function()
                if conf.layout_default==preset.name then default(nil)else default(preset.name)end;refresh()
            end),row("重命名","edit",function()
                input("重命名排版预设","预设名称",preset.name,function(value)
                    local clean=name(value,100)
                    if not clean or clean==preset.name then return end
                    for _,other in ipairs(presets)do if other.name==clean then toast("已有同名预设");return end end
                    if conf.layout_default==preset.name then default(clean)end
                    preset.name=clean;require("utils.settings").save("reader");refresh()
                end)
            end),row("删除预设","delete",function()
                    require("ui.themes.widgets.confirm"):new{text="删除这个排版预设？",ok_text="删除",ok_callback=function()
                    for i,p in ipairs(presets)do if p==preset then native.remove(i);break end end
                    if conf.layout_default==preset.name then default(nil)end
                    Overlay.closeAll(desktop)
                end}:show()
            end)}}}
        end})
    end
    Overlay.push(desktop,{title="整套排版预设",sections=function()
        local builtin,mine={},{}
        for _,preset in ipairs(builtins())do builtin[#builtin+1]=row(preset.name,"auto_stories",function()
            if not (ui and ui.document and ui.rolling)then toast("请先打开一本排版书籍");return end
            Overlay.closeAll(desktop);M.apply(ui,preset)
        end)end
        local conf=settings()
        for _,preset in ipairs(presets)do mine[#mine+1]=row(preset.name,"bookmarks",function()details(preset)end,
            conf.layout_default==preset.name and "新书默认" or nil)end
        return {{title="内置排版",rows=builtin},{title="我的排版",rows=mine},{title="管理",rows={
            row("还原本书排版扩展","undo",function()reset(ui)end),row("保存当前排版","save",function()
                if not (ui and ui.rolling and ui.document)then toast("请先打开一本排版书籍");return end
                input("保存排版预设","预设名称",nil,function(value)
                    local clean=name(value,100)
                    if not clean then return end
                    if #presets>=64 then toast("预设数量已达上限");return end
                    for _,preset in ipairs(presets)do if preset.name==clean then toast("已有同名预设");return end end
                    native.save(ui,clean)
                    for _,preset in ipairs(presets)do if preset.name==clean then
                        preset.details=require("moonflow_home.typeset_detail").current(ui)
                        require("utils.settings").save("reader");break end end
                    refresh()
                end)
            end),row("粘贴排版预设","content_paste",function()
                input("导入排版预设","粘贴预设 JSON",nil,function(text)
                    importPreset(M.import(text))
                end)
            end),row("导入排版预设文件","file_download",function()
                local directory=transferDirectory()
                if not directory then return end
                local items={}
                for _,file in ipairs(require("utils.fs").list(directory))do
                    if file:match("%.moonflow%.json$") then
                        items[#items+1]={text=file,callback=function()importPreset(M.loadFile(directory.."/"..file))end}
                    end
                end
                if #items==0 then toast("将预设文件放入 "..directory);return end
                require("ui.themes.widgets.sheet"):new{title="导入排版预设文件",items=items}:show()
            end),
        }}}
    end})
end

return M
