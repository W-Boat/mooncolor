local M={}
local start, stop="/* moonflow:emphasis */","/* /moonflow:emphasis */"
local selector="p em, p strong, p b, p mark"
local choices={
    {value="off",text="原书样式"},
    {value="underline",text="墨线",css="text-decoration: underline !important;"},
    {value="gray",text="浅灰底",css="background-color: #e6e6e6 !important; color: #171717 !important;"},
    {value="amber",text="暖纸黄",css="background-color: #f0e6c9 !important; color: #211b10 !important;"},
}
local byId={}
for _,item in ipairs(choices)do byId[item.value]=item end

function M.supported(ui)
    local tweak=ui and ui.rolling and ui.styletweak
    return tweak and type(tweak.updateCssText)=="function" and ui.document and not ui.tearing_down
end

local function block(value)
    local item=byId[value]
    if not item or not item.css then return end
    return start.."\n/* "..value.." */\n"..selector.." { "..item.css.." }\n"..stop
end

local function split(css)
    if type(css)~="string" then return css end
    local a,b=css:find(start,1,true)
    if not a then return css end
    local c,d=css:find(stop,b+1,true)
    if not c then return css end
    local value=css:sub(b+1,c-1):match("^\n/%* (%a+) %*/")
    if not value or css:sub(a,d)~=block(value) then return css end
    local prefix=css:sub(1,a-1)
    if prefix:sub(-2)=="\n\n" then prefix=prefix:sub(1,-3) end
    local rest=prefix..css:sub(d+1)
    return rest~="" and rest or nil,value
end

function M.set(ui,value)
    if not M.supported(ui) or not byId[value] then return false end
    local tweak=ui.styletweak
    local css,previous=split(tweak.book_style_tweak)
    if value==(previous or "off") then return false end
    local add=block(value)
    if add then
        if tweak.enabled==false or (css and not tweak.book_style_tweak_enabled) then
            require("ui.themes.widgets.toast"):new{text="请先启用 KOReader 的样式微调与本书微调"}:show()
            return false
        end
        css=css and css.."\n\n"..add or add
        tweak.book_style_tweak_enabled=true
    elseif not css then
        tweak.book_style_tweak_enabled=false
    end
    tweak.book_style_tweak=css
    if ui.doc_settings then
        ui.doc_settings:saveSetting("book_style_tweak",css)
        ui.doc_settings:saveSetting("book_style_tweak_enabled",tweak.book_style_tweak_enabled)
        ui.doc_settings:flush()
    end
    tweak:updateCssText(true)
    return true
end

function M.row(ui,width,refresh)
    local available=M.supported(ui)
    local _,current=split(available and ui.styletweak.book_style_tweak)
    if not available then
        return require("ui.themes.widgets.row").widget{width=width,title="强调词样式",icon="format_underlined",enabled=false}
    end
    return require("moonflow_home.choice").row{width=width,title="强调词样式",icon="format_underlined",
        items=choices,current=current or "off",on_select=function(value)
            if M.set(ui,value) then refresh()end
        end}
end

return M
