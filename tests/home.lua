local Options=require("moonflow_home.options")
local Data=require("moonflow_home.data")
local Mood=require("moonflow_home.vendor.mood")
local Challenge=require("moonflow_home.vendor.challenge")
local HW=require("moonflow_home.vendor.heatmap")
local Shapes=require("moonflow_home.vendor.shapes")
local today=os.date("%Y-%m-%d")
db_calls={daily=0,sessions=0};daily_rows={{ymd=today,seconds=900}};session_rows={}
package.loaded["book.catalog"]={libraryScope=function(id)return id=="mix"and {"local","remote"}or id end}
package.loaded["book.stats_db"]={
    dailyBySource=function(scope,start,finish)
        db_calls.daily=db_calls.daily+1;assert(start<finish and finish-start<190*86400)
        assert(scope=="local"or type(scope)=="table");return daily_rows
    end,
    sessionRows=function(scope,start)db_calls.sessions=db_calls.sessions+1;assert(start>os.time()-190*86400);return session_rows end,
}
check("native-style-delegates-desktop-and-sidebar",function()
    Engine.set("navbar_style","native");Engine.set("sidebar_style","native")
    assert(Tabbar.height()==original.height())
    local opts={width=600,tabs={{id="a",text="首页",icon="home"}},active="a"}
    assert(Tabbar.widget(opts):getSize().h==original.widget(opts):getSize().h)
    if original.plain then
        local sidebar={render=function()assert(Tabbar.plainHeight()==original.plainHeight())
            assert(Tabbar.plain(opts):getSize().h==original.plain(opts):getSize().h)end}
        package.loaded["features.sidebar"]=sidebar;Engine.attachSidebar();sidebar:render()
        package.loaded["features.sidebar"]=nil
    end
    Engine.set("navbar_style","pill")
end)
check("optional-settings-validate-and-do-not-load-stats",function()
    saved.critter="unknown";saved.heatmap_weeks=10000;saved.heatmap_legend="false"
    assert(Options.get("critter")=="unknown"and Options.get("heatmap_weeks")==12 and Options.get("heatmap_legend"))
    assert(not Options.set("critter","")and not Options.set("critter_goal",-1))
    local before=saves;assert(not Options.set("heatmap_weeks",12));assert(saves==before)
    assert(db_calls.daily==0 and db_calls.sessions==0)
end)
check("mood-reading-credit-and-chat-cap-persist-once",function()
    local state=Mood.creditReading(Mood.rollDay(Mood.normalize({}),today),today,60,900)
    assert(state.score==58)
    state=Mood.creditReading(state,today,900,900);assert(state.score==62)
    state=Mood.creditReading(state,today,1800,900);assert(state.score==62)
    for i=1,100 do state=Mood.applyChoice(state,2)end
    assert(state.score==72 and state.chat_gain==10)
    Mood.write(state);local before=saves
    for i=1,50 do assert(Mood.update(today,1800,900).score==72)end
    assert(before==saves and not saved.simpleui_critter_mood)
    assert(Mood.normalize({score=0/0}).score==50)
end)
check("challenge-baseline-one-per-day-and-once-only-reward",function()
    local at=os.time();local baseline={today_secs=900}
    local challenge=Challenge.accept({kind="minutes",target=10},baseline,at,nil)
    assert(challenge and not Challenge.progress(challenge,baseline).done)
    assert(not Challenge.accept({kind="minutes",target=10},baseline,at,challenge))
    assert(not Challenge.evaluated(challenge,{today_secs=1499}).done)
    local done=Challenge.evaluated(challenge,{today_secs=1500});assert(done.done and not done.credited)
    done=Challenge.credited(done);assert(done.credited)
    Challenge.write(done);assert(Challenge.read().credited)
end)
check("calendar-quarter-levels-and-future-cells",function()
    assert(HW.classify(0,100)==0 and HW.classify(25,100)==1 and HW.classify(26,100)==2)
    assert(HW.classify(75,100)==3 and HW.classify(76,100)==4)
    local start=os.time{year=2026,month=12,day=1,hour=0}
    local finish=os.time{year=2026,month=12,day=7,hour=12}
    local cols,count=HW.buildRangeGrid({["2026-12-01"]=100},start,finish)
    assert(count==2 and not cols[1][1].in_range and cols[1][2].seconds==100)
    assert(cols[1][2].is_month_start and cols[2][1].in_range and not cols[2][2].in_range)
end)
check("hour-buckets-split-midnight-and-exclude-out-of-range",function()
    local r={hours={},weekdays={}};for h=1,24 do r.hours[h]=0 end
    for d=1,7 do r.weekdays[d]={};for h=1,24 do r.weekdays[d][h]=0 end end
    local at=os.time{year=2026,month=12,day=6,hour=23,min=45}
    Data.splitSessions({{start_time=at,duration=5400},{start_time=at-10000,duration=-1}},r,at,at+2700)
    assert(r.weekdays[7][24]==900 and r.weekdays[1][1]==1800)
    assert(r.hours[24]==900 and r.hours[1]==1800)
end)
check("data-memo-bounds-source-isolation-and-event-invalidation",function()
    local ctx={source={id="local"}}
    local before=db_calls.daily;local a=Data.collect(ctx,12,false)
    assert(a.total==900 and a.today_secs==900 and db_calls.daily==before+1)
    for i=1,100 do assert(Data.collect(ctx,12,false)==a)end
    assert(db_calls.daily==before+1 and db_calls.sessions==0)
    ctx.source.id="mix";assert(Data.collect(ctx,12,false)~=a)
    Data.invalidate(ctx);Data.collect(ctx,12,true);assert(db_calls.sessions==1)
end)
check("pixel-bubble-geometry-is-precomputed-and-bounded",function()
    local box=Shapes.box(200,100,2);assert(box.w==200 and box.h==100)
    for _,rect in ipairs(box.border)do assert(rect.x>=0 and rect.y>=0 and rect.x+rect.w<=200 and rect.y+rect.h<=100)end
    assert(not Shapes.box(5,5,2))
    local bubble=require("moonflow_home.bubble"):new{width=300,height=130,text="今天一起读书",side="left"}
    local before=saves;local canvas=Kit.canvas();bubble:paintTo(canvas,0,0)
    assert(#canvas.ops>0 and saves==before)
end)
local sprite_decodes=0
package.loaded["ui/renderimage"]={renderImageFile=function(_,file)
    sprite_decodes=sprite_decodes+1;assert(file:match("assets/.+%.png$"))
    local function bitmap(w,h)
        return {getWidth=function()return w end,getHeight=function()return h end,
            free=function()end,scale=function(_,nw,nh)assert(nw%w==0 and nh%h==0);return bitmap(nw,nh)end}
    end
    return bitmap(32,40)
end}
check("sprite-integer-cache-is-bounded-and-never-decodes-in-paint",function()
    local Sprite=require("moonflow_home.sprite")
    for i=1,100 do assert(Sprite.widget("suey","neutral",110,130):getSize().w==96)end
    assert(sprite_decodes==1)
    for _,c in ipairs(Options.characters)do Sprite.widget(c[1],"happy",110,130)end
    assert(#Sprite.order<=12 and Sprite.bytes<=2*1024*1024)
    local before=sprite_decodes;Sprite.widget("hazel","happy",110,130):paintTo(Kit.canvas(),0,0)
    assert(sprite_decodes==before)
end)
local Critter=require("moonflow_home.critter")
local Heatmap=require("moonflow_home.heatmap")
local UI=require("ui/uimanager")
check("companion-lifecycle-no-idle-query-no-timer-no-repeat-writes",function()
    local ctx={source={id="local"},desktop={}}
    local c=Critter:new();c:build(ctx,{width=600,height=148});c:activate()
    c.slot:paintTo(Kit.canvas(),0,0)
    local count=db_calls.daily;local before=saves;local timers=#Kit.scheduled
    for i=1,100 do c.slot:paintTo(Kit.canvas(),0,0)end
    assert(count==db_calls.daily and before==saves and #Kit.scheduled==timers)
    local refresh=c.refresh;local rebuilt=0;c.refresh=function(self)rebuilt=rebuilt+1;return refresh(self)end
    c:onEvent("stats_changed");assert(rebuilt==0)
    c:deactivate();count=db_calls.daily;c:onEvent("stats_changed");assert(db_calls.daily==count)
    c:activate();assert(db_calls.daily==count+1)
    c:destroy();c:onEvent("stats_changed");assert(db_calls.daily==count+1)
end)
for _,mode in ipairs{"calendar","hours","bars"}do
 for _,width in ipairs{320,600,1264}do
  check("heatmap-layout-and-paint-cache/"..mode.."/"..width,function()
    Options.set("heatmap_mode",mode)
    local c=Heatmap:new();c:build({source={id="local"},desktop={}},{width=width,height=220});c:activate()
    local count=db_calls.daily+db_calls.sessions;local before=saves
    local plot=c.slot[1][1][1]
    for _,r in ipairs(plot.rects)do assert(r.x>=0 and r.y>=0 and r.x+r.w<=width and r.y+r.h<=220,"rectangle outside slot")end
    for i=1,20 do c.slot:paintTo(Kit.canvas(),0,0)end
    assert(count==db_calls.daily+db_calls.sessions and before==saves)
    local refresh=c.refresh;local rebuilt=0;c.refresh=function(self)rebuilt=rebuilt+1;return refresh(self)end
    c:onEvent("stats_changed");assert(rebuilt==0)
    c:deactivate();count=db_calls.daily+db_calls.sessions
    c:onEvent("stats_changed");assert(db_calls.daily+db_calls.sessions==count)
    c:destroy()
  end)
 end
end
check("statistics-failure-degrades-without-throwing-or-retrying-paint",function()
    local db=package.loaded["book.stats_db"];local original=db.dailyBySource
    db.dailyBySource=function()error("unavailable")end
    local c=Heatmap:new();c:build({source={id="local"}},{width=600,height=220})
    assert(Data.collect(c.ctx,Options.get("heatmap_weeks"),true).error)
    for i=1,10 do c.slot:paintTo(Kit.canvas(),0,0)end
    db.dailyBySource=original
end)
for _,scale in ipairs{100,130,180}do
 for _,mode in ipairs{"calendar","hours","bars"}do
  check("scaled-colored-home/"..scale.."/"..mode,function()
    Kit.display.ui_scale=scale;Kit.color_enabled=true;Kit.display.theme_preset="ocean"
    Options.set("heatmap_mode",mode)
    local h=Theme.px(220);local c=Heatmap:new()
    c:build({source={id="local"}},{width=600,height=h})
    local plot=c.slot[1][1][1]
    for _,r in ipairs(plot.rects)do assert(r.x>=0 and r.y>=0 and r.x+r.w<=600 and r.y+r.h<=h)end
    c.slot:paintTo(Kit.canvas(),0,0)
    local critter=Critter:new();critter:build({source={id="local"}},{width=600,height=Theme.px(148)}):paintTo(Kit.canvas(),0,0)
  end)
 end
end
Kit.display.ui_scale=130;Kit.color_enabled=false
check("real-moon-registry-accepts-lazy-home-classes-and-guards-lifecycle",function()
    local desc=dofile(PLUGIN_ROOT.."/moon_source.lua")
    package.loaded["source.registry"]={extensions=function()return {{id="ext.moonflow",home_widgets=desc.provides.home_widgets}}end}
    package.loaded["utils.log"]={error=function(...)error("registry rejected component")end}
    for _,name in ipairs{"clock","weather","clock_weather","weather_forecast","stats","tiles","heatmap","calendar","calendar_day",
        "hitokoto","excerpt","history","news","recent_hero","recent_list","recent_cards","random","shelf"}do
        local path="desktop.pages.home."..name
        package.loaded[path]={id=name}
    end
    local registry=require("desktop.pages.home.registry")
    for _,id in ipairs{"ext.moonflow.critter","ext.moonflow.heatmap"}do
        local class=registry.find(id);assert(class and type(class.new)=="function")
        local c=class:new();c:build({source={id="local"},desktop={}},{width=600,height=220})
        c:activate();c.slot:paintTo(Kit.canvas(),0,0);c:onEvent("stats_changed");c:deactivate();c:destroy()
    end
end)
