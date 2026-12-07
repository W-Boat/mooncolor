-- Style only the keyboard instance built by KOReader and Moon's IME wrappers.
local M={}
local ID="ext.moonflow"
-- Base, letter keys, modifier keys, and active modifiers. The last three
-- surfaces stay light enough for KOReader's existing dark key labels.
local themes={
    {id="steel_blue",label="钢蓝",0xD9E1E8,0xF5F9FC,0xCADDEE,0xA6C5DF},
    {id="paper",label="纸白",0xDADADA,0xFFFFFF,0xE8E8E8,0xBDBDBD},
    {id="pine",label="松绿",0xDFE5DF,0xF7FAF7,0xCEE1D3,0xABCAB5},
    {id="sand",label="暖砂",0xE5DED0,0xFDF9F0,0xEDE0C4,0xDCC394},
    {id="plum",label="雾紫",0xE3DCE8,0xFAF7FC,0xE2D4EC,0xC8B2DC},
}
local palette={}
for _,theme in ipairs(themes)do palette[theme.id]=theme end

local function settings()
    return require("utils.settings").getSource(ID)
end

local function apply(kb,theme)
    local frame=kb[1] and kb[1][1]
    if not frame or not frame.getSize or not frame.paintTo or not kb.layout then return end
    local BB=require("ffi/blitbuffer")
    local screen=require("device").screen
    local base,keycap,modifier,active
    if screen.isColorEnabled and screen:isColorEnabled() and theme.id~="paper"then
        local function color(value)
            return BB.ColorRGB32(math.floor(value/65536),math.floor(value/256)%256,value%256,255)
        end
        base,keycap,modifier,active=color(theme[1]),color(theme[2]),color(theme[3]),color(theme[4])
    else
        base,keycap,modifier,active=BB.Color8(208),BB.Color8(255),BB.Color8(232),BB.Color8(186)
    end
    frame.background=base
    for index,row in ipairs(kb.layout)do
        local layout=kb.KEYS and kb.KEYS[index]
        for _,key in ipairs(row)do
            local face=key[1]
            if not (layout and layout._ime_bar)and key.keyboard==kb and face and face.background and face.paintTo then
                local fill_color=keycap
                if face.background==BB.COLOR_LIGHT_GRAY then fill_color=active
                elseif key.icon or key.key==" " or (type(key.key)=="string" and key.key:match("^[%a_][%a_]+$"))then
                    fill_color=modifier
                end
                face.background=fill_color
            end
        end
    end
end

function M.install()
    if not palette[settings().keyboard_skin] or M.installed then return true end
    local ok,keyboard=pcall(require,"ui/widget/virtualkeyboard")
    if not ok or type(keyboard.addKeys)~="function" then return false end
    local add=keyboard.addKeys
    function keyboard:addKeys(...)
        local result=add(self,...)
        local theme=palette[settings().keyboard_skin]
        if theme then
            local styled,err=pcall(apply,self,theme)
            if not styled then require("logger").warn("moonflow keyboard skin",err)end
        end
        return result
    end
    M.installed=true
    return true
end

function M.rows()
    local Row=require("ui.themes.widgets.row")
    local _=require("moonflow_home.l10n")
    local items={{text=_("原生键盘"),value="native"}}
    for _idx,theme in ipairs(themes)do items[#items+1]={text=_(theme.label),value=theme.id}end
    local current=settings().keyboard_skin
    if not palette[current]then current="native"end
    local function choose(value)
        if value~="native"and not palette[value]then return end
        if settings().keyboard_skin==value then return end
        settings().keyboard_skin=value
        require("utils.settings").saveSource(ID)
        if not M.install() then
            require("ui.themes.widgets.toast"):new{text=_("当前键盘版本不支持皮肤。")}:show()
        end
    end
    return {
        function(width)
            local opts={width=width,title=_("键盘皮肤"),items=items,current=current,on_select=choose}
            if Row.choice then return Row.choice(opts)end
            opts.status=palette[current]and _(palette[current].label)or items[1].text
            opts.callback=function()require("ui.themes.widgets.list"):new{
                title=opts.title,items=items,current=current,on_select=choose,centered=true,
            }:show()end
            return Row.widget(opts)
        end,
        function(width)
            return Row.widget{width=width,title=_("试用键盘"),icon="keyboard",callback=function()
                require("ui.themes.widgets.input"):new{title=_("试用键盘"),
                    fields={{label=_("随便输入几个字"),text=""}},callback=function()end}:show()
            end}
        end,
    }
end
return M
