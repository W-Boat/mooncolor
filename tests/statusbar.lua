check("statusbar-color-is-scoped-and-gray-follows-moon",function()
    local name="desktop.topbar"
    local previous=package.loaded[name]
    local screen=Device.screen
    local previous_color=screen.isColorEnabled
    local hasColorScreen=Device.hasColorScreen
    Device.hasColorScreen=function()return true end
    local plain={getSize=function()return {w=100,h=20} end,paintTo=function()end}
    local bar={row=function()return plain end,metric=function()return plain end}
    function bar:build()
        self.label=self.metric("09:00")
        return self.row(100,20,{}, {})
    end
    package.loaded[name]=bar
    local settings={status_text="EDE1EA",status_background="DFEBF4"}
    require("moonflow_home.statusbar").install({config=function()return settings end},
        function(obj,key,value)obj[key]=value end)
    screen.isColorEnabled=function()return false end
    assert(bar:build()==plain and bar.label==plain)
    screen.isColorEnabled=function()return true end
    local canvas=Kit.canvas()
    local built=bar:build()
    assert(bar.label~=plain and bar.metric("09:00")==plain and bar.label.fgcolor==0xEDE1EA)
    built:paintTo(canvas,0,0)
    local op=canvas.ops[#canvas.ops]
    assert(op and op.w==100 and op.h==20)
    package.loaded[name]=previous
    Device.hasColorScreen=hasColorScreen
    screen.isColorEnabled=previous_color
end)
check("statusbar-settings-use-native-selection-and-validate-custom-hex",function()
    local Row=require("ui.themes.widgets.row")
    local List=require("ui.themes.widgets.list")
    local Input=require("ui.themes.widgets.input")
    local widget,listNew,inputNew=Row.widget,List.new,Input.new
    local list,input,selected
    Row.widget=function(opts)return opts end
    List.new=function(_,opts)list=opts;return {show=function()end}end
    Input.new=function(_,opts)input=opts;return {show=function()end}end
    local hasColor=Device.hasColorScreen
    Device.hasColorScreen=function()return true end
    local engine={config=function()return {status_text="223E55"}end,
        set=function(key,value)assert(key=="status_text");selected=value end}
    require("moonflow_home.statusbar").rows(engine)[1](600).callback()
    assert(list.current=="223E55" and list.items[2].value=="223E55")
    list.on_select("");assert(selected=="")
    list.on_select("custom")
    assert(not input.validate("AB") and input.validate("#123abc"))
    input.callback("#123abc");assert(selected=="123ABC")
    Device.hasColorScreen=hasColor
    Row.widget,List.new,Input.new=widget,listNew,inputNew
end)
check("statusbar-setting-refreshes-overlay-without-rebuilding-desktop",function()
    local topbar,overlay=0,0
    local desktop={topbar={},updateTopbar=function()topbar=topbar+1 end,
        settings_overlay={updateView=function()overlay=overlay+1 end},
        updateView=function()error("statusbar should not rebuild the desktop")end}
    local old=Engine.config().status_background
    local value=old=="345678" and "456789" or "345678"
    assert(Engine.set("status_background",value,desktop))
    assert(Engine.config().status_background==value and topbar==1 and overlay==1)
    assert(Engine.set("status_radius",12,desktop))
    assert(Engine.config().status_radius==12 and topbar==2 and overlay==2)
    assert(not Engine.set("status_radius",25,desktop))
    Engine.set("status_radius",0)
    Engine.set("status_background",old)
end)
check("monochrome-statusbar-uses-rounded-gray-background",function()
    local name="desktop.topbar"
    local previous=package.loaded[name]
    local bar={metric=function()end,row=function()return {paintTo=function()end}end}
    function bar:build()return self.row(100,20,{}, {})end
    package.loaded[name]=bar
    local settings={status_text="",status_background="",status_radius=24}
    require("moonflow_home.statusbar").install({config=function()return settings end},
        function(obj,key,value)obj[key]=value end)
    local painted
    bar:build():paintTo({paintRoundedRect=function(_,x,y,w,h,color,radius)
        assert(w==100 and h==20 and radius<=10 and BB.isColor8(color));painted=true
    end,paintRect=function(_,x,y,w,h,color,setter)
        assert(painted and x==0 and y==0 and w==100 and h>0 and h<=10 and BB.isColor8(color) and setter==nil)
        painted="top squared"
    end},0,0)
    assert(painted=="top squared")
    package.loaded[name]=previous
end)
check("square statusbar does not pass a numeric setter to Blitbuffer",function()
    local name="desktop.topbar"
    local previous=package.loaded[name]
    local colorScreen,colorEnabled=Device.hasColorScreen,Device.screen.isColorEnabled
    Device.hasColorScreen=function()return true end
    Device.screen.isColorEnabled=function()return true end
    local bar={metric=function()end,row=function()return {paintTo=function()end}end}
    function bar:build()return self.row(100,20,{}, {})end
    package.loaded[name]=bar
    local config={status_text="",status_background="DFEBF4",status_radius=0}
    require("moonflow_home.statusbar").install({config=function()return config end},
        function(object,key,v)object[key]=v end)
    local draws=0
    local bb={paintRectRGB32=function(_,x,y,w,h,color,setter)
        assert(w==100 and h==20 and setter==nil)
        draws=draws+1
    end}
    bar:build():paintTo(bb,0,0)
    config.status_radius=9
    bar:build():paintTo(bb,0,0) -- rounded drawing unavailable, rectangular fallback
    assert(draws==2)
    package.loaded[name]=previous
    Device.hasColorScreen,Device.screen.isColorEnabled=colorScreen,colorEnabled
end)
