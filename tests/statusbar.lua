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
    local settings={status_text="223E55",status_background="DFEBF4"}
    require("moonflow_home.statusbar").install({config=function()return settings end},
        function(obj,key,value)obj[key]=value end)
    screen.isColorEnabled=function()return false end
    assert(bar:build()==plain and bar.label==plain)
    screen.isColorEnabled=function()return true end
    local canvas=Kit.canvas()
    local built=bar:build()
    assert(bar.label~=plain and bar.metric("09:00")==plain)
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
    local engine={config=function()return {status_text="223E55"}end,
        set=function(key,value)assert(key=="status_text");selected=value end}
    require("moonflow_home.statusbar").rows(engine)[1](600).callback()
    assert(list.current=="223E55" and list.items[2].value=="223E55")
    list.on_select("");assert(selected=="")
    list.on_select("custom")
    assert(not input.validate("AB") and input.validate("#123abc"))
    input.callback("#123abc");assert(selected=="123ABC")
    Row.widget,List.new,Input.new=widget,listNew,inputNew
end)
