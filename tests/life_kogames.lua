check("real-game-lobby-pin-launch-save-and-return",function()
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
    local Life=require("moonflow_home.life_journal")
    saved.life_journal=Life.new(1)
    local previous=saved.life_journal
    shown.cards.items[1].callback()
    local game=require("moonflow_home.life_screen")
    local view=game.open()
    assert(closed and view.state==previous and type(view.on_exit)=="function")
    shown=nil
    view:close()
    assert(shown and shown.cards.items[1].title==def.title)
    lobby:togglePin(id)
    assert(not lobby:pinned()[id])
    saved.life_journal=nil
end)
