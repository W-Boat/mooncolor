local M={}
local begin,ending="/* moonflow:typeset */","/* /moonflow:typeset */"
local defaultBegin,defaultEnd="/* moonflow:layout-default */","/* /moonflow:layout-default */"
local Fonts=require("moonflow_home.fonts")
local function option(value,text,css)return {value=value,text=text,css=css}end
local original=option("off","跟随原书")
local selectors={title="h1, h2, h3, .chapter-title",quote="blockquote",paragraph="p",
    dialogue="[data-moonflow-dialogue], .moonflow-dialogue, .dialogue"}
local groups={
    {id="dialogue",title="对白",icon="chat",dimensions={
        {key="ink",title="文字颜色",selector="dialogue",items={original,option("ink","墨黑","color:#181818"),option("gray","石灰","color:#515151")}},
        {key="paper",title="衬底",selector="dialogue",items={original,option("clear","无衬底","background-color:transparent"),option("gray","浅灰","background-color:#f0f0f0"),option("blue","浅蓝","background-color:#e9f0f5"),option("yellow","暖纸黄","background-color:#f4ebd2")}},
        {key="face_style",title="字形",selector="dialogue",items={original,option("bold","加粗","font-weight:bold"),option("italic","斜体","font-style:italic"),option("both","粗斜体","font-style:italic !important; font-weight:bold")}},
    }},
    {id="title",title="章节细节",icon="menu_book",dimensions={
        {key="heading",title="标题线位置",selector="title",items={original,option("top","上方","border-top:var"),option("bottom","下方","border-bottom:var"),option("both","上下","border-top:var; border-bottom:var"),option("left","左侧","border-left:var")}},
        {key="heading_stroke",title="标题线笔触",items={original,option("solid","实线"),option("dashed","短虚线"),option("dotted","圆点线")}},
        {key="opening",title="章首标记",items={original,option("line","单线"),option("double","双线"),option("dots","点线")}},
        {key="ending",title="章末标记",items={original,option("line","单线"),option("double","双线"),option("dots","点线")}},
    }},
    {id="text",title="段落与引用",icon="format_quote",dimensions={
        {key="paragraph_rule",title="段落底线",selector="paragraph",items={original,option("line","实线","border-bottom:1px solid #929292"),option("dash","短虚线","border-bottom:1px dashed #929292"),option("dot","圆点线","border-bottom:1px dotted #707070")}},
        {key="quote_bg",title="引用衬底",selector="quote",items={original,option("gray","浅灰","background-color:#eeeeee"),option("warm","暖纸","background-color:#f4ead7")}},
        {key="quote_italic",title="引用字形",selector="quote",items={original,option("italic","斜体","font-style:italic")}},
        {key="initial",title="首字细节",items={original,option("bold","加粗首字"),option("plain","正常字重")}},
    }},
}
local fields={heading_width={1,5,1},quote_width={0,8,0},paragraph_spacing={0,30,0},initial_size={0,7,0}}
local numericOptions={
    title={{key="heading_width",title="标题线宽",suffix=" px"}},
    text={{key="quote_width",title="引用线宽",suffix=" px"},
        {key="paragraph_spacing",title="段间距",format=function(n)return n==0 and "跟随月读" or string.format("%.2f em",(n-1)*.05)end},
        {key="initial_size",title="首字字号",format=function(n)return n==0 and "跟随月读" or string.format("%.1f em",1+n*.5)end}},
}
local markers={line="1px solid",double="3px double",dots="2px dotted"}
local byKey={}
for _,group in ipairs(groups)do
    for _,dimension in ipairs(group.dimensions)do
        local options={}
        for _,item in ipairs(dimension.items)do options[item.value]=item end
        byKey[dimension.key]=options
    end
end

local function fontName(value)
    if type(value)=="string" and #value>0 and #value<=180 and not value:find('[%c<>"\\]')
        and require("utils.text").isValidUtf8(value)then return value end
end

function M.validate(values)
    if type(values)~="table" then return {} end
    local result={}
    for key,items in pairs(byKey)do
        local item=items[values[key]]
        if item and item.value~="off"then result[key]=item.value end
    end
    for key,limit in pairs(fields)do
        local value=values[key]
        if type(value)=="number" and value%1==0 and value>=limit[1] and value<=limit[2] and value~=limit[3] then result[key]=value end
    end
    result.font=fontName(values.font)
    if result.font and type(values.font_id)=="string" and not values.font_id:find("[/\\]") then
        result.font_id=fontName(values.font_id)
    end
    return result
end

local function css(values)
    local rules={}
    local function append(selector,body)
        rules[#rules+1]=selector.." { "..body.." !important; }"
    end
    local stroke=(values.heading_width or 1).."px "..(values.heading_stroke or "solid").." #595959"
    for _,group in ipairs(groups)do
        for _,item in ipairs(group.dimensions)do
            local option=byKey[item.key][values[item.key]]
            if option and option.css then
                append(selectors[item.selector],(option.css:gsub("var;",stroke.." !important;"):gsub("var",stroke)))
            end
        end
    end
    if values.font then append(selectors.dialogue,'font-family:"'..values.font..'"')end
    if values.quote_width then append(selectors.quote,"border-left:"..values.quote_width.."px solid #595959")end
    if values.paragraph_spacing then append("p",string.format("margin-bottom:%.2fem",(values.paragraph_spacing-1)*.05))end
    local first="h1 + p::first-letter, h2 + p::first-letter"
    if values.initial then append(first,"font-weight:"..(values.initial=="bold" and "bold" or "normal"))end
    if values.initial_size then append(first,string.format("font-size:%.1fem",1+values.initial_size*.5))end
    if values.opening then append('body > p:first-of-type, section[type~="chapter"] > p:first-of-type', "border-top:"..markers[values.opening].." #666")end
    if values.ending then append('body > p:last-of-type, section[type~="chapter"] > p:last-of-type', "border-bottom:"..markers[values.ending].." #666")end
    return table.concat(rules,"\n")
end

local function block(values)
    if not next(values)then return end
    -- Sorted metadata for stable sidecar text and exact ownership on removal.
    local keys,metadata={},{}
    for key in pairs(values)do keys[#keys+1]=key end
    table.sort(keys)
    for _,key in ipairs(keys)do
        local value=tostring(values[key]):gsub("(.)",function(c)return string.format("%02x",c:byte())end)
        metadata[#metadata+1]=key.."="..value
    end
    return begin.."\n/* "..table.concat(metadata," ").." */\n"..css(values).."\n"..ending
end

function M.presetStyle(details,typeset)
    local result={}
    if type(typeset)=="table" then
        local ok,native=pcall(require,"features.typeset.styles")
        if ok then
            local rules={}
            for _,group in ipairs(native)do
                for _,dimension in ipairs(group.dimensions)do
                    for _,item in ipairs(dimension.options)do
                        if item.css and item.value==typeset[dimension.key]then rules[#rules+1]=item.css;break end
                    end
                end
            end
            if #rules>0 then result[#result+1]=defaultBegin.."\n"..table.concat(rules,"\n").."\n"..defaultEnd end
        end
    end
    local extra=block(M.validate(details))
    if extra then result[#result+1]=extra end
    if #result>0 then return table.concat(result,"\n\n")end
end

local function split(style)
    if type(style)~="string" then return style,{} end
    local a,b=style:find(begin,1,true)
    local c,d
    if b then c,d=style:find(ending,b+1,true)end
    if not c or c-b>4096 then return style,{}end
    local metadata=style:sub(b+1,c-1):match("^\n/%* ([^\n]*) %*/")
    if not metadata then return style,{}end
    local values={}
    for key,hex in metadata:gmatch("([%w_]+)=(%x+)")do
        local value=hex:gsub("(%x%x)",function(pair)return string.char(tonumber(pair,16))end)
        values[key]=fields[key] and tonumber(value) or value
    end
    values=M.validate(values)
    if block(values)~=style:sub(a,d) then return style,{}end
    local prefix=style:sub(1,a-1)
    if prefix:sub(-2)=="\n\n" then prefix=prefix:sub(1,-3)end
    local before=prefix..style:sub(d+1)
    return before~="" and before or nil,values
end

local function stripPresetRules(style)
    if not style then return end
    local start,header=style:find(defaultBegin,1,true)
    local _,finish
    if header then _,finish=style:find(defaultEnd,header+1,true)end
    if not finish then return style end
    local prefix=style:sub(1,start-1)
    if prefix:sub(-2)=="\n\n"then prefix=prefix:sub(1,-3)end
    local suffix=style:sub(finish+1)
    if prefix=="" and suffix:sub(1,2)=="\n\n"then suffix=suffix:sub(3)end
    local rest=prefix..suffix
    return rest:find("%S") and rest or nil
end

function M.current(ui)
    local _,values=split(ui and ui.styletweak and ui.styletweak.book_style_tweak)
    return values
end

function M.set(ui,values,defer,clearDefault,typeset)
    if not (ui and ui.styletweak and ui.doc_settings and ui.document and not ui.tearing_down)then return false end
    local tweak=ui.styletweak
    local before=split(tweak.book_style_tweak)
    if clearDefault then before=stripPresetRules(before)end
    local extra=M.presetStyle(values,typeset)
    local nextStyle=extra and (before and before.."\n\n"..extra or extra) or before
    if tweak.book_style_tweak==nextStyle then return false end
    if extra and (tweak.enabled==false or before and not tweak.book_style_tweak_enabled)then
        require("ui.themes.widgets.toast"):new{text="请先启用 KOReader 样式微调与本书微调"}:show()
        return false
    end
    tweak.book_style_tweak=nextStyle
    tweak.book_style_tweak_enabled=extra~=nil or before~=nil and tweak.book_style_tweak_enabled
    ui.doc_settings:saveSetting("book_style_tweak",nextStyle)
    ui.doc_settings:saveSetting("book_style_tweak_enabled",tweak.book_style_tweak_enabled)
    ui.doc_settings:flush()
    tweak:updateCssText(not defer)
    return true
end

function M.registerDialogueFont(style)
    local _,values=split(style)
    if values.font_id then pcall(function()require("ui.fonts").faceForId(values.font_id)end)end
end

function M.open(ui,annotate,showReader)
    local draft=M.current(ui)
    local page
    local function items()
        local rows={}
        for _,group in ipairs(groups)do
            rows[#rows+1]={group=group.title}
            for _,item in ipairs(group.dimensions)do
                rows[#rows+1]={title=item.title,icon=group.icon,items=item.items,current=draft[item.key] or "off",
                    on_select=function(value)draft[item.key]=value end}
            end
            for _,spec in ipairs(numericOptions[group.id] or {})do
                local limits=fields[spec.key]
                local value=draft[spec.key] or limits[3]
                local format=spec.format or function(n)return n==0 and "跟随原书" or n..spec.suffix end
                rows[#rows+1]={title=spec.title,icon="line_weight",status=format(value),callback=function()
                    require("ui.themes.widgets.spin"):new{title=spec.title,
                        fields={{value=value,min=limits[1],max=limits[2],step=1,format=format}},
                        callback=function(updated)
                            draft[spec.key]=updated
                            if page then page:updateView()end
                        end}:show()
                    return false
                end}
            end
            if group.id=="dialogue"then
                if annotate then rows[#rows+1]={title="生成或更新对白样式版",icon="chat",callback=function()
                    if page then page:close()end
                    M.set(ui,draft,true)
                    annotate()
                    return false
                end} end
                rows[#rows+1]={title="对白字体",icon="text_fields",status=draft.font or "跟随原书",callback=function()
                    Fonts.pick("对白字体",draft.font_id or "system",function(id)
                        if id=="system" then draft.font,draft.font_id=nil,nil
                        else
                            local ok,face=pcall(function()return require("ui.fonts").faceForId(id)end)
                            if ok and fontName(face)then draft.font,draft.font_id=face,id
                            else require("ui.themes.widgets.toast"):new{text="当前字体无法用于正文"}:show()end
                        end
                        if page then page:updateView()end
                    end,true)
                    return false
                end}
            end
        end
        return rows
    end
    page=require("ui.themes.widgets.settings"):new{title="本书排版细节",items=items,buttons=function(dialog)
        return {{text="取消",callback=function()dialog:close()end},
            {text="应用并查看",variant="primary",callback=function()
                dialog:close()
                if showReader then showReader()end
                M.set(ui,draft)
            end}}
    end}
    page:show()
end

return M
