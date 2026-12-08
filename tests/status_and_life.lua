check("statusbar-color-is-scoped-and-gray-follows-moon",function()
    local name="desktop.topbar"
    local previous=package.loaded[name]
    local screen=Device.screen
    local previous_color=screen.isColorEnabled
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
    screen.isColorEnabled=previous_color
end)

check("life-restart-opens-browser-and-falls-back-to-qr",function()
    local game=require("moonflow_home.life_restart")
    local old_open,old_can=Device.openLink,Device.canOpenLink
    local qr="ui.themes.widgets.qr"
    local old_qr=package.loaded[qr]
    local opened,shown,returned
    package.loaded[qr]={new=function(_,opts)
        shown=opts
        return {show=function()end}
    end}
    Device.canOpenLink=function()return true end
    Device.openLink=function(_,url)opened=url;return true end
    local function leave()returned=true end
    game.open(leave)
    assert(opened==game.url and returned and not shown)
    returned=nil
    Device.openLink=function()return false end
    game.open(leave)
    assert(shown.text==game.url and not returned)
    shown.close_callback()
    assert(returned)
    Device.canOpenLink=function()return false end
    shown=nil
    game.open()
    assert(shown.title==game.title and not shown.close_callback)
    Device.openLink,Device.canOpenLink=old_open,old_can
    package.loaded[qr]=old_qr
end)
