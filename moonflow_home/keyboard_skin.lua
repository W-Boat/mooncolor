-- Style only the keyboard instance built by KOReader and Moon's IME wrappers.
local M={}
local ID="ext.moonflow"
local SETTING="keyboard_skin_v2"
-- The alpha keys use native grayscale fills. The panel and function keys carry the accent.
local themes={
    {id="steel_blue",label="雪线蓝（纯色）",panel=0xD5E0E7,modifier=0xB6CAD7,active=0x9EBACC,key=250},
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

local imported
local function selected(id)
    if type(id)=="string" and id:match("^kbskin_")then
        imported=imported or require("moonflow_home.kbskin_assets").catalog()
        return imported[id]
    end
    return palette[id]
end

local function colorize(BB,value,rgb)
    local r,g,b=math.floor(value/65536),math.floor(value/256)%256,value%256
    if rgb then return BB.ColorRGB32(r,g,b,255)end
    return BB.Color8(math.floor((299*r+587*g+114*b)/1000))
end

local function apply(kb,theme,saved)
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
    local art=theme.path and require("moonflow_home.kbskin_assets")
    local fg=theme.fg and colorize(BB,theme.fg,rgb)
    local mod_fg=theme.mod_fg and colorize(BB,theme.mod_fg,rgb)
    local snowline=theme.id=="kbskin_snowline"
    if art and (saved.keyboard_skin_strip==true or snowline and saved.keyboard_skin_strip~=false)then
        art.decorateStrip(kb,frame,theme)
    end
    local candidate_bar=kb.KEYS and kb.KEYS[1] and kb.KEYS[1]._ime_bar
    if art and not candidate_bar and saved.keyboard_skin_texture~=false then art.backdrop(frame,theme)end
    for index,row in ipairs(kb.layout)do
        local layout=kb.KEYS and kb.KEYS[index]
        if not (layout and layout._ime_bar)then
            for _,key in ipairs(row)do
                local face=key[1]
                if key.keyboard==kb and face and face.background then
                    local special=key.icon or key.key==" " or key.key=="\n"
                        or (key.label and key.label~=key.key and not key.key_chars)
                    local selected_key=face.background==BB.COLOR_LIGHT_GRAY
                    if selected_key then
                        face.background=active
                    else
                        face.background=special and modifier or keycap
                    end
                    -- Native tap calls yieldToEPDC before delivering the character when flashing.
                    key.flash_keyboard=false
                    if art and special and not selected_key
                            and (saved.keyboard_skin_stickers==true or snowline and saved.keyboard_skin_stickers~=false)then
                        art.keycap(key,theme,true,true,mod_fg or fg)
                    end
                end
            end
        end
    end
end

function M.install()
    if M.installed then return true end
    local ok,keyboard=pcall(require,"ui/widget/virtualkeyboard")
    if not ok or type(keyboard.addKeys)~="function" then return false end
    -- Moon replaces the candidate row inside addKeys, using the original tree.
    -- Styling after initLayer returns lets every addKeys wrapper finish first.
    local method=type(keyboard.initLayer)=="function" and "initLayer" or "addKeys"
    local build=keyboard[method]
    keyboard[method]=function(self,...)
        local result=build(self,...)
        local saved=settings()
        local theme=selected(saved[SETTING] or "native")
        local kbskin_active=keyboard._kbskin_hooked and G_reader_settings
            and G_reader_settings:isTrue("kbskin_enabled")
        local frame=self[1] and self[1][1]
        if frame and not kbskin_active and theme and self.moonflow_skin_frame~=frame then
            self.moonflow_skin_frame=frame
            local styled,err=pcall(apply,self,theme,saved)
            if not styled then require("logger").warn("moonflow keyboard skin",err)end
        elseif not kbskin_active and not theme then
            -- On e-ink leave the native appearance intact but skip the
            -- synchronous tap flash before a character reaches the IME.
            local Device=require("device")
            if Device.hasEinkScreen and Device:hasEinkScreen()then
                for _,row in ipairs(self.layout or {})do
                    for _,key in ipairs(row)do
                        if key.keyboard==self then key.flash_keyboard=false end
                    end
                end
            end
        end
        return result
    end
    M.installed=true
    return true
end

function M.rows()
    local Row=require("ui.themes.widgets.row")
    local _=require("moonflow_home.l10n")
    local function choose(value)
        if value~="native"and not selected(value)then return end
        if settings()[SETTING]==value then return end
        settings()[SETTING]=value
        require("utils.settings").saveSource(ID)
        if not M.install() then
            require("ui.themes.widgets.toast"):new{text=_("当前键盘版本不支持皮肤。")}:show()
        end
    end
    local rows={
        function(width)
            imported=require("moonflow_home.kbskin_assets").catalog()
            local items={{text=_("原生键盘"),value="native"}}
            for _idx,theme in ipairs(themes)do items[#items+1]={text=_(theme.label),value=theme.id}end
            local extra={}
            for id,theme in pairs(imported)do extra[#extra+1]={text=theme.label,value=id}end
            table.sort(extra,function(a,b)return a.text==b.text and a.value<b.value or a.text<b.text end)
            for _,item in ipairs(extra)do items[#items+1]=item end
            local current=settings()[SETTING] or "native"
            if not selected(current)then current="native"end
            local opts={width=width,title=_("键盘皮肤"),items=items,current=current,on_select=choose}
            if Row.choice then return Row.choice(opts)end
            opts.status=selected(current) and _(selected(current).label) or items[1].text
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
    for _idx,entry in ipairs{
        {"keyboard_skin_strip","顶部装饰栏","保留拼音候选栏",false},
        {"keyboard_skin_stickers","功能键贴纸","使用主题提供的贴纸",false},
        {"keyboard_skin_texture","键盘底纹","仅应用于没有候选栏的键盘",true},
    }do
        local key,title,subtitle,default=unpack(entry)
        rows[#rows+1]=function(width)
            local saved=settings()
            local theme=selected(saved[SETTING])
            local enabled=saved[key]
            if enabled==nil then enabled=default or saved[SETTING]=="kbskin_snowline"end
            if not (theme and theme.path)then
                return Row.widget{width=width,title=_(title),subtitle=_("选择装饰皮肤后可用"),chevron=false}
            end
            return Row.widget{width=width,title=_(title),subtitle=_(subtitle),toggle=enabled,callback=function()
                saved[key]=not enabled
                require("utils.settings").saveSource(ID)
            end}
        end
    end
    return rows
end
return M
