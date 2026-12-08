-- Style only the keyboard instance built by KOReader and Moon's IME wrappers.
local M={}
local ID="ext.moonflow"
local SETTING="keyboard_skin_v2"
-- The alpha keys use native grayscale fills. The panel and function keys carry the accent.
local themes={
    {id="steel_blue",label="雪线蓝",panel=0xD5E0E7,modifier=0xB6CAD7,active=0x9EBACC,key=250},
    {id="paper",label="纸白",panel=0xE4E4E4,modifier=0xD5D5D5,active=0xBBBBBB,key=255,gray=true},
    {id="pine",label="松绿",panel=0xDCE6DE,modifier=0xBFD3C6,active=0xA7C4B2,key=249},
    {id="sand",label="暖砂",panel=0xEBE4D8,modifier=0xDACDB7,active=0xCDB996,key=250},
    {id="plum",label="雾紫",panel=0xE5E0E9,modifier=0xCCBED5,active=0xB9A7C8,key=250},
}
local palette={}
for _,theme in ipairs(themes)do palette[theme.id]=theme end

local function settings()
    return require("utils.settings").getSource(ID)
end

local function colorize(BB,value,rgb)
    local r,g,b=math.floor(value/65536),math.floor(value/256)%256,value%256
    if rgb then return BB.ColorRGB32(r,g,b,255)end
    return BB.Color8(math.floor((299*r+587*g+114*b)/1000))
end

local function apply(kb,theme)
    local frame=kb[1] and kb[1][1]
    if not frame or not frame.getSize or not kb.layout then return end
    local BB=require("ffi/blitbuffer")
    local screen=require("device").screen
    local rgb=not theme.gray and screen.isColorEnabled and screen:isColorEnabled()
    local modifier=colorize(BB,theme.modifier,rgb)
    local active=colorize(BB,theme.active,rgb)
    local keycap=BB.Color8(theme.key)
    frame.background=colorize(BB,theme.panel,rgb)
    -- Blend the native frame edge into the panel without changing its layout insets.
    frame.color=rgb and colorize(BB,theme.panel,false) or frame.background
    for index,row in ipairs(kb.layout)do
        local layout=kb.KEYS and kb.KEYS[index]
        if not (layout and layout._ime_bar)then
            for _,key in ipairs(row)do
                local face=key[1]
                if key.keyboard==kb and face and face.background then
                    local special=key.icon or key.key==" " or key.key=="\n"
                        or (key.label and key.label~=key.key and not key.key_chars)
                    if face.background==BB.COLOR_LIGHT_GRAY then
                        face.background=active
                    else
                        face.background=special and modifier or keycap
                    end
                    -- Native tap calls yieldToEPDC before delivering the character when flashing.
                    key.flash_keyboard=false
                end
            end
        end
    end
end

function M.install()
    if not palette[settings()[SETTING]] or M.installed then return true end
    local ok,keyboard=pcall(require,"ui/widget/virtualkeyboard")
    if not ok or type(keyboard.addKeys)~="function" then return false end
    local add=keyboard.addKeys
    function keyboard:addKeys(...)
        local result=add(self,...)
        local theme=palette[settings()[SETTING]]
        local kbskin_active=keyboard._kbskin_hooked and G_reader_settings
            and G_reader_settings:isTrue("kbskin_enabled")
        if theme and not kbskin_active then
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
    local current=settings()[SETTING]
    if not palette[current]then current="native"end
    local function choose(value)
        if value~="native"and not palette[value]then return end
        if settings()[SETTING]==value then return end
        settings()[SETTING]=value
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
