local M={}
function M.face(detail)
    local Options=require("moonflow_home.options")
    local Theme=require("ui.themes")
    local Font=require("ui/font")
    local selected=Options.get(detail and "critter_detail_font"or "critter_font")
    local size=Theme.fontSize(detail and 12 or 15)*Options.get(detail and "critter_detail_size"or "critter_text_size")/100
    if selected=="pixel"then
        selected=require("moonflow_home.paths").getPluginDir().."moonflow_home/fonts/GeistPixel-Regular.ttf"
        if not M.registered then
            local ok,list=pcall(function()return require("fontlist"):getFontList()end)
            if ok and type(list)=="table"then
                local found=false;for _,file in ipairs(list)do if file==selected then found=true;break end end
                if not found then list[#list+1]=selected end
                M.registered=true
            end
        end
    end
    if selected=="system"then return Theme.face(detail and "xx_smallinfofont"or "cfont",size*100/Theme.scale())end
    local ok,face=pcall(Font.getFace,Font,selected,math.max(10,math.floor(size)))
    return ok and face or require("ui.themes.widgets.text").face(detail and "caption"or "body")
end
function M.choices()
    local choices={{"pixel","Geist Pixel（原版像素字体）"},{"system","月读界面字体"}}
    local ok,fonts=pcall(function()return require("fontlist"):getFontList()end)
    if ok and type(fonts)=="table"then
        local bundled=require("moonflow_home.paths").getPluginDir().."moonflow_home/fonts/GeistPixel-Regular.ttf"
        local seen={}
        for _,file in ipairs(fonts)do
            if type(file)=="string"and file~=bundled and not seen[file]then
                seen[file]=true
                choices[#choices+1]={file,file:match("([^/]+)$")or file}
            end
        end
    end
    return choices
end
return M
