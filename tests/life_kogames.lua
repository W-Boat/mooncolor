check("real-game-lobby-pin-launch-and-return",function()
    package.path=KOGAMES_ROOT.."/?.lua;"..package.path
    local Registry=require("kogames.registry")
    local Lobby=require("kogames.lobby")
    local Launcher=require("kogames.launcher")
    local id="moonflow_life_journal"
    local before=#Registry.all()
    local adapter=require("moonflow_home.life_kogames")
    assert(adapter.attach() and adapter.attach() and #Registry.all()==before+1)
    local def=assert(Registry.get(id))
    assert(def.id==id and def.art:match("life_icon%.svg$"))
    local settings={}
    local shown,closed
    local host={
        getSetting=function(_,key,default)return settings[key] or default end,
        setSetting=function(_,key,value)settings[key]=value end,
        showScreen=function(_,screen)shown=screen end,
        closeScreen=function()closed=true end,
        now=function()return 0 end,
    }
    package.loaded["kogames.host.moon"]={new=function()return host end}
    local lobby=Lobby.new(host)
    lobby:togglePin(id)
    lobby:show()
    assert(shown.cards.items[1].title==def.title and shown.cards.items[1].pin.on)
    assert(Launcher.picks("moon",1)[1]==def)
    local game=require("moonflow_home.life_restart")
    local original=game.open
    local leave
    game.open=function(on_exit)leave=on_exit end
    shown.cards.items[1].callback()
    assert(closed and type(leave)=="function")
    shown=nil
    leave()
    assert(shown and shown.cards.items[1].title==def.title)
    game.open=original
    lobby:togglePin(id)
    assert(not lobby:pinned()[id])
end)
