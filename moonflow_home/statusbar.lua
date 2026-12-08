local M={}
function M.supported()
    local device=require("device")
    return device.hasColorScreen and device:hasColorScreen() or false
end
local colors={
    {"","跟随月读"}, {"223E55","深海蓝"}, {"24564A","松绿"}, {"633C53","梅紫"},
    {"262B30","墨黑"}, {"FFFFFF","白色"}, {"DFEBF4","冰蓝"}, {"DCEBE3","浅松绿"},
    {"EDE1EA","浅梅紫"}, {"F5EBD9","暖纸色"},
}

local function rgb(hex)
    if type(hex)~="string" or not hex:match("^%x%x%x%x%x%x$") then return end
    return tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16)
end

local function luminance(r,g,b)
    local function linear(v)
        v=v/255
        return v<=0.04045 and v/12.92 or ((v+0.055)/1.055)^2.4
    end
    return .2126*linear(r)+.7152*linear(g)+.0722*linear(b)
end

local function fromTheme(value)
    if value<=255 then return value,value,value end
    return math.floor(value/65536),math.floor(value/256)%256,value%256
end

local function palette(engine)
    local config=engine.config()
    if config.status_text=="" and config.status_background=="" then return end
    local screen=require("device").screen
    if not (M.supported() and screen.isColorEnabled and screen:isColorEnabled()) then return end
    local Theme=require("ui.themes")
    local BB=require("ffi/blitbuffer")
    local color=Theme.current().color
    local br,bg,bb=rgb(config.status_background)
    local tr,tg,tb=rgb(config.status_text)
    if not br then br,bg,bb=fromTheme(color.page) end
    if not tr and config.status_background~="" then
        tr,tg,tb=fromTheme(color.ink)
        local base,ink=luminance(br,bg,bb),luminance(tr,tg,tb)
        if (math.max(base,ink)+.05)/(math.min(base,ink)+.05)<4.5 then
            tr=base>=.179 and 0 or 255
            tg,tb=tr,tr
        end
    end
    return tr and BB.ColorRGB32(tr,tg,tb,255),
        config.status_background~="" and BB.ColorRGB32(br,bg,bb,255) or nil
end

function M.install(engine,assign)
    local ok,Topbar=pcall(require,"desktop.topbar")
    if not ok or type(Topbar.metric)~="function" or type(Topbar.row)~="function" then return end
    local metric,row=Topbar.metric,Topbar.row
    local active_ink,active_bg,active_radius
    local build=Topbar.build
    if type(build)~="function" then return end
    assign(Topbar,"build",function(self,...)
        local radius=engine.config().status_radius or 0
        local ink,bg=palette(engine)
        if not ink and not bg and radius==0 then return build(self,...) end
        if radius>0 and not bg then
            local Theme=require("ui.themes")
            local colors=Theme.current().color
            bg=Theme.color(Theme.mix(colors.page,colors.ink,.07))
        end
        active_ink,active_bg,active_radius=ink,bg,radius
        local built,widget=pcall(build,self,...)
        active_ink,active_bg,active_radius=nil,nil,nil
        if not built then error(widget,0) end
        return widget
    end)
    assign(Topbar,"metric",function(text,icon,max_width)
        local ink=active_ink
        if not ink then return metric(text,icon,max_width) end
        local Theme=require("ui.themes")
        local Icon=require("ui.themes.widgets.icon")
        local t=Theme.current()
        if text and icon then
            return Icon.label{name=icon,text=text,size=14,color=ink,text_color=ink,
                font_size=t.font.caption,gap=Theme.px(t.space.xs),max_width=max_width}
        end
        if icon then return Icon.widget{name=icon,size=14,color=ink} end
        local Text=require("ui.themes.widgets.text")
        return Text.line("caption",text,{color=ink,width=max_width})
    end)
    assign(Topbar,"row",function(w,h,left,right)
        local widget=row(w,h,left,right)
        if active_bg then
            local color,paint=active_bg,widget.paintTo
            local radius=math.min(require("ui.themes").px(active_radius),math.floor(math.min(w,h)/2))
            local rgb=not require("ffi/blitbuffer").isColor8(color)
            local rounded=rgb and "paintRoundedRectRGB32" or "paintRoundedRect"
            local rectangle=rgb and "paintRectRGB32" or "paintRect"
            function widget:paintTo(bb,x,y)
                local rect=bb[rectangle]
                local draw=radius>0 and bb[rounded]
                if draw then
                    draw(bb,x,y,w,h,color,radius)
                    rect(bb,x,y,w,radius,color)
                else
                    rect(bb,x,y,w,h,color)
                end
                return paint(self,bb,x,y)
            end
        end
        return widget
    end)
end

function M.rows(engine,desktop)
    local _=require("moonflow_home.l10n")
    local function edit(key,title,icon)
        return function(width)
            local Row=require("ui.themes.widgets.row")
            local value=engine.config()[key]
            return Row.widget{width=width,title=_(title),icon=icon,status=value=="" and _("跟随月读") or "#"..value,status_on=true,
                callback=function()
                    local function set(hex)engine.set(key,hex,desktop)end
                    local items={}
                    for _idx,item in ipairs(colors)do
                        items[#items+1]={text=_(item[2]),value=item[1]}
                    end
                    items[#items+1]={text=_("输入 HEX 色值"),value="custom"}
                    local function selectColor(hex)
                        if hex~="custom"then if hex~=nil then set(hex)end;return end
                        require("ui.themes.widgets.input"):new{title=_(title),
                            fields={{label="RRGGBB",text=value}},
                            validate=function(v)return rgb((v or ""):gsub("^#",""))~=nil end,
                            callback=function(v)
                                local hex=(v or ""):gsub("^#",""):upper()
                                if rgb(hex) then set(hex) end
                            end}:show()
                    end
                    require("ui.themes.widgets.list"):new{title=_(title),items=items,current=value,centered=true,on_select=selectColor}:show()
                end}
        end
    end
    local rows={}
    if M.supported()then
        rows={edit("status_text","文字与图标颜色","format_color_text"),edit("status_background","背景颜色","palette")}
    end
    rows[#rows+1]=function(width)
        local Row=require("ui.themes.widgets.row")
        local radius=engine.config().status_radius or 0
        return Row.widget{width=width,title=_("背景底部圆角"),icon="rounded_corner",status=radius==0 and _("关闭")or tostring(radius),
            status_on=true,callback=function()
                require("moonflow_home.options").spin(_("背景底部圆角"),engine.config().status_radius or 0,0,24,nil,function(value)
                    engine.set("status_radius",value,desktop)
                end)
            end}
    end
    return rows
end

return M
