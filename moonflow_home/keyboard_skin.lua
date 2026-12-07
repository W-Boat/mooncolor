-- Style only the keyboard instance built by KOReader and Moon's IME wrappers.
local M={}
local ID="ext.moonflow"
local function settings()
    return require("utils.settings").getSource(ID)
end

local function colors(BB,screen)
    if screen.isColorEnabled and screen:isColorEnabled() then
        return BB.ColorRGB32(33,53,81,255),BB.ColorRGB32(207,226,244,255),
            BB.ColorRGB32(155,189,225,255),BB.ColorRGB32(114,163,219,255)
    end
    return BB.Color8(54),BB.Color8(225),BB.Color8(191),BB.Color8(158)
end

local function tintKey(frame,background,round)
    local paint=frame.paintTo
    frame.background=nil
    function frame:paintTo(bb,x,y)
        local size=self:getSize()
        local w,h=size.w,size.h
        if w>2 and h>2 then round(bb,x+1,y+1,w-2,h-2,background,3)end
        paint(self,bb,x,y)
    end
end

local function apply(kb)
    local frame=kb[1] and kb[1][1]
    if not frame or not frame.getSize or not frame.paintTo or not kb.layout then return end
    local BB=require("ffi/blitbuffer")
    local screen=require("device").screen
    local base,keycap,modifier,active=colors(BB,screen)
    local round=BB.isColor8(base) and "paintRoundedRect" or "paintRoundedRectRGB32"
    local function fill(bb,...)bb[round](bb,...)end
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
                tintKey(face,fill_color,fill)
            end
        end
    end
    local Image=require("ui/widget/imagewidget")
    local size=frame:getSize()
    local asset=require("moonflow_home.paths").getPluginDir().."moonflow_home/keyboard_skins/steel-blue.jpg"
    local image=Image:new{file=asset,width=size.w,height=size.h,alpha=false}
    local paint,free=frame.paintTo,frame.free
    frame.background=nil
    function frame:paintTo(bb,x,y)
        if image then
            local ok=pcall(image.paintTo,image,bb,x,y)
            if not ok then image:free();image=nil end
        end
        if not image then fill(bb,x,y,size.w,size.h,base,0)end
        paint(self,bb,x,y)
    end
    function frame:free(...)
        if image then image:free();image=nil end
        if free then return free(self,...)end
    end
end

function M.install()
    if settings().keyboard_skin~="steel_blue" or M.installed then return true end
    local ok,keyboard=pcall(require,"ui/widget/virtualkeyboard")
    if not ok or type(keyboard.addKeys)~="function" then return false end
    local add=keyboard.addKeys
    function keyboard:addKeys(...)
        local result=add(self,...)
        if settings().keyboard_skin=="steel_blue"then
            local styled,err=pcall(apply,self)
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
    local items={{text=_("原生键盘"),value="native"},{text=_("钢蓝"),value="steel_blue"}}
    local current=settings().keyboard_skin=="steel_blue" and "steel_blue" or "native"
    local function choose(value)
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
            opts.status=current=="steel_blue"and items[2].text or items[1].text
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
