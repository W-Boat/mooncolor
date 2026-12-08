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

check("life-journal-play-restore-and-finish",function()
    local Life=require("moonflow_home.life_journal")
    local picks=Life.offer(function()return 1 end)
    assert(picks[1]==1 and picks[2]==2 and picks[3]==3)
    local state=Life.new(picks[1],function()return 1 end)
    assert(Life.valid(state) and not Life.step(state,0))
    local locked=Life.new(1,function()return 1 end)
    assert(Life.step(locked,1) and Life.step(locked,1))
    assert(not Life.step(locked,1) and locked.turn==3)
    while Life.event(state)do
        local event=Life.event(state)
        for index,choice in ipairs(event[3])do
            if Life.canChoose(state,choice) then assert(Life.step(state,index));break end
        end
        assert(Life.valid(state))
    end
    assert(#state.log==11 and Life.ending(state) and not Life.step(state,1))
    local game=require("moonflow_home.life_screen")
    saved.life_journal=state
    local view=game.open()
    assert(view.state==state and view.mode=="play")
    view.history=#state.log
    view:change("history")
    view:change("restart")
    view:close()
    assert(game.open()~=view)
    game.open():close()
    saved.life_journal=nil
end)
