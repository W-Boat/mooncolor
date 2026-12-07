-- Style only the keyboard instance built by KOReader and Moon's IME wrappers.
local M={}
local ID="ext.moonflow"
-- Color and silhouette share a theme. Native frames retain their geometry.
local themes={
    {id="steel_blue",label="钢蓝",radius=4,detail="ticket",outline=0x496680,0xDFE8ED,0xF6FAFC,0xCFDFEA,0xA9C6DE},
    {id="paper",label="纸白",radius=2,detail="double",outline=0x606060,0xE8E8E8,0xFFFFFF,0xECECEC,0xC6C6C6},
    {id="pine",label="松绿",radius=12,detail="dot",outline=0x4E6B60,0xE1EBE4,0xF7FAF6,0xD1E3D7,0xAFCCB9},
    {id="sand",label="暖砂",radius=7,detail="double",outline=0x796448,0xEEE6D8,0xFFFBF4,0xF0E1C6,0xDDC59E},
    {id="plum",label="雾紫",radius=18,detail="dot",outline=0x685476,0xEAE2EE,0xFDF9FD,0xE8D7EB,0xCCB7D9},
}
local palette={}
for _,theme in ipairs(themes)do palette[theme.id]=theme end

local function settings()
    return require("utils.settings").getSource(ID)
end

local function decorate(frame,detail,color,unit,base,rgb)
    local paint=frame.paintTo
    function frame:paintTo(bb,x,y)
        paint(self,bb,x,y)
        local size=self.dimen
        if not size or size.w<12*unit or size.h<10*unit then return end
        local w,h=size.w,size.h
        local bottom=y+h-4*unit
        if self.bordersize==0 then
            bb:paintBorder(x,y,w,h,unit,color,self.radius,true)
        end
        if detail=="double"then
            local inset=3*unit
            bb:paintBorder(x+inset,y+inset,w-2*inset,h-2*inset,unit,color,math.max(0,self.radius-inset),true)
        elseif detail=="dot"then
            bb:paintRect(x+math.floor((w-3*unit)/2),bottom,3*unit,unit,color)
        elseif detail=="ticket"then
            local fill=rgb and bb.paintRectRGB32 or bb.paintRect
            local middle=y+math.floor((h-3*unit)/2)
            fill(bb,x,middle,2*unit,3*unit,base)
            fill(bb,x+w-2*unit,middle,2*unit,3*unit,base)
            bb:paintRect(x+2*unit,middle,unit,3*unit,color)
            bb:paintRect(x+w-3*unit,middle,unit,3*unit,color)
        end
    end
end

local function apply(kb,theme)
    local frame=kb[1] and kb[1][1]
    if not frame or not frame.getSize or not frame.paintTo or not kb.layout then return end
    local BB=require("ffi/blitbuffer")
    local screen=require("device").screen
    local unit=math.max(1,screen:scaleBySize(1))
    local outline=BB.Color8(math.floor(((math.floor(theme.outline/65536)+
        math.floor(theme.outline/256)%256+theme.outline%256)/3)))
    local base,keycap,modifier,active
    local rgb=screen.isColorEnabled and screen:isColorEnabled() and theme.id~="paper"
    if rgb then
        local function color(value)
            return BB.ColorRGB32(math.floor(value/65536),math.floor(value/256)%256,value%256,255)
        end
        base,keycap,modifier,active=color(theme[1]),color(theme[2]),color(theme[3]),color(theme[4])
    else
        base,keycap,modifier,active=BB.Color8(208),BB.Color8(255),BB.Color8(232),BB.Color8(186)
    end
    frame.background=base
    frame.color=outline
    for index,row in ipairs(kb.layout)do
        local layout=kb.KEYS and kb.KEYS[index]
        for _,key in ipairs(row)do
            local face=key[1]
            if layout and layout._ime_bar and key.cells and key.dimen and key.paintTo then
                local paint=key.paintTo
                function key:paintTo(bb,x,y)
                    paint(self,bb,x,y)
                    local d=self.dimen
                    if d and d.h>=3*unit and d.w>=3*unit then
                        bb:paintBorder(x,y,d.w,d.h,unit,outline,0)
                    end
                end
            end
            if not (layout and layout._ime_bar)and key.keyboard==kb and face and face.background and face.paintTo then
                local fill_color=keycap
                local special=key.icon or key.key==" " or key.key=="\n"
                    or (key.label and key.label~=key.key and not key.key_chars)
                    or (type(key.key)=="string" and key.key:match("^[%a_][%a_]+$"))
                if face.background==BB.COLOR_LIGHT_GRAY then fill_color=active
                elseif special then fill_color=modifier end
                face.background=fill_color
                face.color=outline
                face.radius=math.min(screen:scaleBySize(theme.radius),math.floor((key.height or 40)/4))
                local detail=(special or theme.detail=="double")and theme.detail
                if detail or face.bordersize==0 then decorate(face,detail,outline,unit,base,rgb)end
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
