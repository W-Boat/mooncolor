-- Layout only: use Moon's public theme, Box, Icon, Text and Tap components.
local Nav={}
function Nav.install(Engine,assign)
    local Theme=require("ui.themes")
    local Tabbar=require("ui.themes.widgets.tabbar")
    local Box=require("ui.themes.widgets.box")
    local Icon=require("ui.themes.widgets.icon")
    local Text=require("ui.themes.widgets.text")
    local Tap=require("ui.themes.widgets.tap")
    local Center=require("ui/widget/container/centercontainer")
    local Geom=require("ui/geometry")
    local HG=require("ui/widget/horizontalgroup")
    local VG=require("ui/widget/verticalgroup")
    local Span=require("ui/widget/verticalspan")
    local GestureRange=require("ui/gesturerange")
    local color=Theme.color or require("ffi/blitbuffer").Color8
    local height,widget=Tabbar.height,Tabbar.widget
    local nativePlainHeight=Tabbar.plainHeight
    assert(type(height)=="function"and type(widget)=="function","月读底栏接口不兼容")
    local context="navbar"
    local function readingBar()
        return context=="sidebar" or context=="lookup"
    end
    local function options()
        local c=Engine.config()
        local prefix=readingBar() and "sidebar" or "navbar"
        return c[prefix.."_labels"],c[prefix.."_style"],c[prefix.."_compact"]
    end
    local function barHeight()
        local labels,style,compact=options()
        if style=="native"then
            return readingBar()and nativePlainHeight and nativePlainHeight()or height()
        end
        return Theme.px(labels and(compact and 56 or 64)or(compact and 40 or 48))
    end
    local wrapped=setmetatable({},{__mode="k"})
    local function scope(target,method,kind)
        if type(target)~="table"or type(target[method])~="function"or wrapped[target]then return end
        local render=target[method]
        assign(target,method,function(self,...)
            if not Engine.config().enabled then return render(self,...)end
            local previous=context;context=kind
            local result={pcall(render,self,...)};context=previous
            if not result[1]then error(result[2],0)end
            return unpack(result,2)
        end)
        wrapped[target]=true
    end
    Engine.attachSidebar=function()
        scope(package.loaded["features.sidebar"],"render","sidebar")
    end
    Engine.attachLookup=function()
        scope(package.loaded["features.rare.lookup"],"rebuild","lookup")
    end
    Engine.attachSidebar()
    local function build(opts)
        local t=Theme.current()
        local total_h=(context~="lookup" and opts.height) or barHeight()
        local rule=math.max(1,Theme.px(t.row.divider))
        local show_labels,style,compact=options()
        local inset=style=="floating"and math.min(Theme.px(12),math.floor(opts.width/10))or 0
        local vertical=style=="floating"and Theme.px(4)or 0
        local row_width=opts.width-2*inset
        local cell_h=math.max(1,total_h-rule-2*vertical)
        local labels=show_labels and opts.show_labels~=false
        local accent=t.color.navigation or t.color.accent or t.color.ink
        local fill=Theme.mix and Theme.mix(t.color.page,accent,.16)or 0xEE
        local row=HG:new{align="top"}
        for i,tab in ipairs(opts.tabs)do
            local current=tab
            local active=current.id==opts.active
            local width=math.floor(i*row_width/#opts.tabs)-math.floor((i-1)*row_width/#opts.tabs)
            local ink=style=="simpleui" and t.color.ink or (active and accent or(opts.plain and t.color.ink or t.color.faint))
            local badge_w=math.max(1,math.min(Theme.px(64),width-Theme.px(8)))
            local mark_h=Theme.px(style=="dot"and 5 or 3)
            local indicator=style=="line"or style=="top"or style=="dot"or style=="simpleui"or style=="floating"
            local marker_room=indicator and(Theme.px(3)+mark_h)or 0
            local inner_h=style=="tonal"and math.max(1,cell_h-Theme.px(6))or cell_h
            local icon_h=math.min(Theme.px(compact and 28 or 32),cell_h)
            local label
            if labels then
                label=Text.line("caption",current.text,{
                    width=math.max(1,width-Theme.px(6)),bold=active,color=ink})
                -- Reserve indicator and measured font height before fitting icons.
                icon_h=math.max(1,math.min(icon_h,inner_h-label:getSize().h-Theme.px(3)-marker_room))
            else icon_h=math.max(1,math.min(icon_h,inner_h-marker_room))end
            local icon_size=math.min(t.control.icon+(compact and 0 or 2),28)
            -- Theme.fontSize and Theme.px share UI scale. A tiny explicit height
            -- must not draw a glyph outside its click cell.
            if Theme.px(icon_size)>icon_h then
                icon_size=math.max(1,math.floor(icon_size*icon_h/Theme.px(icon_size)))
            end
            local pill=active and style=="pill"
            local stack=VG:new{align="center"}
            local function marker()
                return Center:new{dimen=Geom:new{w=width,h=marker_room},
                    active and Box:new{keep_bg=true,style={bg=style=="simpleui"and t.color.ink or accent,radius=style=="dot"and 999 or 0},
                        width=style=="dot"and mark_h or(style=="simpleui"and width or math.min(badge_w,Theme.px(28))),height=mark_h}
                    or Span:new{width=mark_h}}
            end
            if style=="top"or style=="simpleui"or style=="floating"then stack[#stack+1]=marker()end
            stack[#stack+1]=Box:new{width=badge_w,height=icon_h,
                style={bg=pill and fill or nil,border=pill and 1 or 0,
                    border_color=accent,radius=pill and 999 or 0},
                Icon.widget{name=current.icon,file=current.icon_file,size=icon_size,color=color(ink)}}
            if label then
                stack[#stack+1]=Span:new{width=Theme.px(3)}
                stack[#stack+1]=label
            end
            if style=="line"or style=="dot"then stack[#stack+1]=marker()end
            local content=Center:new{dimen=Geom:new{w=width,h=cell_h},stack}
            if active and style=="tonal"then
                -- border=0 keeps this selected background when a wallpaper
                -- adapter strips ordinary page surfaces.
                content=Center:new{dimen=Geom:new{w=width,h=cell_h},
                    Box:new{keep_bg=true,style={bg=fill,border=0,radius=8},
                        width=math.max(1,width-Theme.px(8)),height=math.max(1,cell_h-Theme.px(6)),stack}}
            end
            local tap
            tap=Tap.wrap(content,function()
                if not active and opts.on_tab then opts.on_tab(current.id,tap.dimen)end
            end)
            if not labels or opts.on_hold then
                tap.ges_events.MoonNavHold={
                    GestureRange:new{ges="hold",range=function()return tap.dimen end},args=tap}
                function tap:onMoonNavHold(owner)
                    if owner and owner~=self then return end
                    if opts.on_hold then opts.on_hold(current.id)
                    else require("ui.themes.widgets.toast"):new{text=current.text}:show()end
                    return true
                end
            end
            row[#row+1]=tap
        end
        if style=="floating"then
            return Center:new{dimen=Geom:new{w=opts.width,h=total_h},
                Box:new{keep_bg=true,style={bg=t.color.page,border=1,border_color=t.color.rule,radius=12},
                    width=row_width,height=cell_h+rule,row}}
        end
        return VG:new{align="left",Box:new{style={bg=t.color.rule},width=opts.width,height=rule},row}
    end
    assign(Tabbar,"height",function()
        if not Engine.installed or not Engine.config().enabled then return height()end
        return barHeight()
    end)
    local function renderBar(native,opts,plain)
        if not Engine.installed or not Engine.config().enabled or #opts.tabs==0 then return native(opts)end
        if context=="navbar"then
            local tabs=opts.tabs
            -- Lookup can be loaded and opened before ReaderReady attaches its
            -- rebuild hook. Both Moon variants use these four IDs in order.
            if #tabs==4 and tabs[1].id=="dict" and tabs[2].id=="translate" and tabs[3].id=="ai" and tabs[4].id=="baike"then
                Engine.attachLookup()
                if Engine.config().sidebar_style=="native"then return native(opts)end
                context="lookup"
                local ok,bar=pcall(build,opts)
                context="navbar"
                if not ok then error(bar,0)end
                return bar
            end
        end
        local _,style=options()
        if style=="native"or (plain and not readingBar())then return native(opts)end
        return build(opts)
    end
    assign(Tabbar,"widget",function(opts)
        return renderBar(widget,opts,false)
    end)
    -- Moon uses plain tabs for reading overlays and other nested page controls.
    local plain,plainHeight=Tabbar.plain,Tabbar.plainHeight
    if type(plain)=="function"and type(plainHeight)=="function"then
        assign(Tabbar,"plainHeight",function()
            if readingBar()and Engine.installed and Engine.config().enabled then return barHeight()end
            return plainHeight()
        end)
        assign(Tabbar,"plain",function(opts)
            return renderBar(plain,opts,true)
        end)
    end
    Engine.coverage.navbar=true
end
return Nav
