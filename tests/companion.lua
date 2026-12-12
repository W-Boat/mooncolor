-- Execute upstream rules AND every adapted UI boundary; no device claims.
local O=require("moonflow_home.options")
local Store=require("moonflow_home.store")
local Settings=require("moonflow_home.vendor.settings")
local Assets=require("moonflow_home.vendor.assets")
local Mood=require("moonflow_home.vendor.mood")
local Challenge=require("moonflow_home.vendor.challenge")
local R=require("moonflow_home.vendor.reactions")
local Phrases=require("moonflow_home.vendor.phrases")
local Dialog=require("moonflow_home.vendor.dialog")
local Games=require("moonflow_home.vendor.games")
local Talk=require("moonflow_home.vendor.talk")
local Window=require("moonflow_home.talk_window")
local Companion=require("moonflow_home.companion")
local Facts=require("moonflow_home.facts")
local Catalog=package.loaded["book.catalog"]
local Stats=package.loaded["book.stats_db"]
local day=os.date("%Y-%m-%d")
local now=os.date("*t")
local function write(path,text)local f=assert(io.open(path,"wb"));f:write(text);f:close()end
local function make(path)require("util").makePath(path)end
local function plainFacts()
    return {period="morning",weekday=2,weekday_name="星期一",month=4,day=23,streak=7,longest_streak=7,
        streak_record=true,streak_milestone=true,books_year=5,today_secs=900,today_pages=20,stats_fresh=true,
        daily_goal_secs=900,goal=5,user_name="读者",critter_id="suey",book={title="月读书名",percent=45,days=3},
        challenge={offer={kind="minutes",target=10},active=false,text="挑战"}}
end
check("all-model-imports-isolated-from-simpleui-and-network",function()
    for name in pairs(package.loaded)do assert(not name:match("^infra/sui_")and not name:match("^modules/critter/"),name)end
    assert(not package.loaded["http.request"]and not package.loaded["online.hitokoto"])
    assert(require("moonflow_engine").ID=="ext.moonflow")
end)
check("all-custom-asset-forms-decor-anchors-and-neutral-fallback",function()
    Assets.ensureUserDir();local dir=Assets.userDir();make(dir.."/my_dog")
    write(dir.."/my_dog/neutral.png","fixture");write(dir.."/my_dog/happy.svg","fixture")
    write(dir.."/loose.svg","fixture");make(dir.."/decor/wall");make(dir.."/decor/ceiling")
    write(dir.."/decor/desk.png","fixture");write(dir.."/decor/wall/custom_wall.svg","fixture")
    write(dir.."/decor/ceiling/custom_top.png","fixture")
    Assets.rescan();local dog=Assets.get("my_dog")
    assert(dog.id=="my_dog"and Assets.imagePath(dog,"happy"):match("happy.svg$"))
    assert(Assets.imagePath(dog,"sad"):match("neutral.png$"))
    assert(Assets.get("loose").id=="loose"and Assets.imagePath(Assets.get("loose"),"party"):match("loose.svg$"))
    assert(Assets.get("missing").id=="suey")
    local anchors={};for _,entry in ipairs(Assets.decorList())do anchors[entry.id]=entry.anchor end
    assert(anchors.desk=="floor"and anchors.custom_wall=="wall"and anchors.custom_top=="ceiling")
    assert(#Assets.decorList()==16)
end)
check("custom-phrases-placeholder-filter-and-empty-environment",function()
    write(Assets.phrasesFile(),'return {{text="{name} 今天读了 {minutes} 分钟",sub="{weekday}",mood="happy",period="morning"},{text="skip",min_streak="bad"}}')
    local list=Phrases.loadCustom(Assets.phrasesFile());assert(#list==1)
    local f=plainFacts();local phrase=Phrases.pick(f,{builtin=false,custom=list,enabled={}})
    assert(phrase.text=="读者 今天读了 15 分钟"and phrase.mood=="happy")
    f.period="night";assert(not list[1].when(f))
    local unsafe=Assets.userDir().."/unsafe.lua"
    write(unsafe,'return {{text=tostring(os.time())}}')
    assert(#Phrases.loadCustom(unsafe)==0)
end)
check("persistent-shuffle-decks-exhaust-before-repeat",function()
    local Deck=require("moonflow_home.vendor.deck");Deck.reset("test_deck")
    local seen={};local last
    for i=1,8 do
        local id=Deck.pick("test_deck",{"a","b","c","d"})
        if i==5 then seen={};assert(id~=last)end
        assert(not seen[id]);seen[id]=true;last=id
    end
    assert(Store:get("test_deck")and not saved.test_deck)
end)
for _,character in ipairs(O.characters)do
 check("all-character-phrases-and-reactive-lines/"..character[1],function()
    local f=plainFacts();f.critter_id=character[1]
    local enabled={};for _,c in ipairs(Phrases.CATEGORIES)do enabled[c.id]=true end
    for i=1,40 do local phrase=Phrases.pick(f,{builtin=true,enabled=enabled},i==1);assert(phrase and type(phrase.text)=="string"and #phrase.text>0)end
    local Lines=require("moonflow_home.vendor.reaction_lines")
    for kind in pairs(R.PRIORITY)do
        for _,tier in ipairs{"grumpy","meh","okay","happy","radiant"}do
            local line=Lines.pick(kind,{title="月读书名",minutes=15,capacity=10,days=5,month=12,which="book_day",years=1,kind="minutes"},tier,character[1])
            assert(line and type(line.text)=="string",kind)
        end
    end
 end)
end
check("every-eligible-dialog-option-and-mood-tier-renders",function()
    local exchanges=Dialog.EXCHANGES
    local sampled,total=0,0
    for _,tier in ipairs{"grumpy","meh","okay","happy","radiant"}do
        for _,exchange in ipairs(exchanges)do
            local facts=plainFacts()
            if exchange.when(facts,tier)then
                Dialog.EXCHANGES={exchange}
                local eligible={};for _,o in ipairs(exchange.options)do if not o.when or o.when(facts,tier)then eligible[o.id]=true end end
                local seen={}
                for i=1,50 do
                    local drawn=Dialog.pick(facts,tier)
                    if drawn then
                        assert(type(drawn.opener)=="string")
                        for _,o in ipairs(drawn.options)do
                            assert(type(o.text)=="string"and type(o.delta)=="number")
                            if not o.play and not o.quote then
                                local reply=o.reply(tier);assert(type(reply.text)=="string"and type(reply.mood)=="string")
                            end
                            seen[o.id]=true
                        end
                    end
                end
                local count=0;for id in pairs(eligible)do count=count+1 end
                if count>=2 then for id in pairs(eligible)do assert(seen[id],exchange.id..":"..id);sampled=sampled+1 end end
            end
            total=total+1
        end
    end
    Dialog.EXCHANGES=exchanges
    assert(sampled>100 and total>50)
end)
check("conversation-routes-games-quotes-recommendation-and-challenge",function()
    local open=Window.open;local pick=Dialog.pick;local shown;local accepted,replies,opened=0,0,0
    Window.open=function(opts)shown=opts;return opts end
    local opts={facts=plainFacts(),on_reply=function(r)assert(type(r.text)=="string");replies=replies+1 end,
        on_other=function()end,on_accept=function(offer)assert(offer.kind=="minutes");accepted=accepted+1 end,
        library={next=function(skip)return skip and nil or{fp="id",title="月读元数据书名",authors="作者"}end,
            open=function(fp)assert(fp=="id");opened=opened+1;return true end}}
    local function route(flag)
        Dialog.pick=function()return {opener="fixture",options={{text="action",delta=1,[flag]=true,reply=function()return {text="reply",mood="happy"}end}}}end
        Talk.open(opts);assert(#shown.options==1);shown.options[1].on_pick()
    end
    route("accept");assert(accepted==1 and replies==1)
    route("recommend");assert(shown.opener:find("月读元数据书名",1,true));shown.options[1].on_pick();assert(opened==1)
    route("recommend");shown.options[2].on_pick();assert(replies==2)
    route("play");local games=shown.options;assert(#games==3)
    for i,game in ipairs(games)do
        game.on_pick();local choices=shown.options;assert(#choices==(i==2 and 2 or 3))
        for _,choice in ipairs(choices)do
            choice.on_pick();assert(type(shown.opener)=="string"and #shown.options==2)
            local result=shown;result.options[1].on_pick();assert(#shown.options>0)
            result.options[2].on_pick()
        end
    end
    route("quote");assert(type(shown.opener)=="string");local quote=shown
    quote.options[1].on_pick();shown.options[2].on_pick();assert(replies>3)
    Dialog.pick=pick;Window.open=open
end)
check("all-four-daily-challenges-and-midnight-expiry",function()
    local at=os.time{year=2026,month=12,day=7,hour=8}
    local baseline={today_secs=300,today_pages=5}
    for _,offer in ipairs{{kind="minutes",target=10},{kind="pages",target=10},{kind="streak"},{kind="before",hour=12}}do
        local state=Challenge.accept(offer,baseline,at,nil);assert(state)
        assert(not Challenge.progress(state,baseline).done)
        if offer.kind=="before"then state=Challenge.sessionStarted(state,at+60)end
        local next=Challenge.evaluated(state,{today_secs=1000,today_pages=15})
        assert(next.done and Challenge.credited(next).credited)
        assert(not Challenge.normalize(next,"2026-12-08"))
        assert(type(Challenge.offerText(offer))=="string"and type(Challenge.progressText(state,Challenge.progress(state,baseline)))=="string")
    end
    assert(not Challenge.accept({kind="before",hour=8},baseline,at,nil))
end)
check("reaction-priority-expiry-battery-charge-comeback-and-calendar",function()
    local state=R.normalize({});local at=os.time()
    state=R.visited(state,"2026-04-01",at)
    state=R.visited(state,"2026-04-23",at+1);assert(state.pending.kind=="special_date")
    state=R.recorded(state,"session",{minutes=10},at+2);assert(state.pending.kind=="session")
    state=R.recorded(state,"book_finished",{title="书名"},at+3)
    state=R.recorded(state,"charging",{},at+4);assert(state.pending.kind=="book_finished")
    local clear,reaction=R.taken(state,at+R.TTL+10);assert(not clear.pending and not reaction)
    state=R.visitedDevice(R.normalize({}),10,false,at);assert(state.pending.kind=="battery_low")
    state=R.visitedDevice(state,40,true,at+1);assert(state.pending.kind=="charging")
    local visited=R.visited(R.visited(R.normalize({}),"2026-12-01",at),"2026-12-06",at+1)
    assert(visited.pending.kind=="comeback")
end)
check("full-statistics-facts-current-book-and-no-query-in-paint",function()
    local oldDaily,oldSummary,oldFinished=Stats.dailyBySource,Stats.periodSummary,Stats.finishedCountSince
    Stats.dailyBySource=function(scope,start,finish)
        db_calls.daily=db_calls.daily+1
        if start then return oldDaily(scope,start,finish)end
        local rows={};for i=6,0,-1 do rows[#rows+1]={ymd=os.date("%Y-%m-%d",os.time{year=now.year,month=now.month,day=now.day-i,hour=12}),seconds=900}end
        return rows
    end
    Stats.periodSummary=function()return {pages=20}end;Stats.finishedCountSince=function()return 3 end
    Catalog.recentShelf=function()return {title="月读首页名称",percent=45,read_at=os.time()-2*86400-30},{}end
    Facts.invalidate();local ctx={source={id="local"}};local loaded
    Facts.load(ctx,function()return true end,function(data,err)assert(not err,err);loaded=data end)
    assert(loaded.stats_fresh and loaded.streak==7 and loaded.longest_streak==7 and loaded.today_pages==20 and loaded.books_year==3)
    assert(loaded.book.title=="月读首页名称"and loaded.book.percent==45 and loaded.book.days==2)
    local c=require("moonflow_home.critter"):new();c:build(ctx,{width=600,height=200});c:activate()
    assert(c.facts.stats_fresh)
    local count=db_calls.daily;local before=saves;local timers=#Kit.scheduled
    for i=1,100 do c.slot:paintTo(Kit.canvas(),0,0)end
    assert(count==db_calls.daily and before==saves and timers==#Kit.scheduled)
    c:deactivate();count=db_calls.daily;c:onEvent("stats_changed");assert(count==db_calls.daily)
    c:destroy();Stats.dailyBySource,Stats.periodSummary,Stats.finishedCountSince=oldDaily,oldSummary,oldFinished
end)
check("deferred-work-cancelled-when-home-is-hidden-or-destroyed",function()
    local UI=require("ui/uimanager");local nextTick=UI.nextTick;local queue={}
    UI.nextTick=function(_,fn)queue[#queue+1]=fn end
    Facts.invalidate();local c=require("moonflow_home.critter"):new()
    c:build({source={id="local"}},{width=600,height=180});c:activate();assert(#queue==1)
    local before=db_calls.daily;c:deactivate();c:destroy()
    for _,fn in ipairs(queue)do fn()end
    assert(before==db_calls.daily)
    UI.nextTick=nextTick
end)
check("real-talk-window-keyboard-actions-and-close-on-suspend-resize",function()
    local n=0;local function open()
        return Window.open{opener="读书吗？",anchor={x=160,y=120,w=400,h=100},style="pixel",unit=2,
            faces={message=require("moonflow_home.fonts").face(false)},options={{text="好",on_pick=function()n=n+1 end},{text="稍后",on_pick=function()n=n+2 end}},other={text="换一句",on_pick=function()n=n+3 end}}
    end
    local w=open();w.focus=1;w:onTalkDown();w:onTalkPress();assert(n==2 and not Window.current)
    w=open();w:onSuspend();assert(not Window.current)
    w=open();w:onScreenResize();assert(not Window.current)
    w=open();Window.close();assert(not Window.current)
end)
check("cancelled-new-question-does-not-resurface-previous-reply",function()
    local C=require("moonflow_home.companion")
    local shown,ai_exchange=C.shown,C.ai_exchange
    local visible
    local owner={slot={},dirty=function()end,bubble={setSpeech=function(_,text)visible=text end}}
    local function open()
        return Window.open{owner=owner,opener="下一问",anchor={x=160,y=120,w=400,h=100},
            style="pixel",unit=2,faces={message=require("moonflow_home.fonts").face(false)},
            options={{text="回答",on_pick=function()C.reply({text="新回复"},owner)end}}}
    end
    C.reply({text="旧回复"},owner)
    local w=assert(open())
    assert(owner.bubble.suppress)
    w:close()
    assert(not owner.bubble.suppress and owner.phrase.idle and visible==nil)
    assert(C.phrase({},false)==owner.phrase)
    C.reply({text="旧回复"},owner)
    w=assert(open())
    w:pick(w.lay.rows[1])
    assert(visible=="新回复" and C.shown.phrase==owner.phrase)
    C.shown,C.ai_exchange=shown,ai_exchange
end)
check("native-settings-callbacks-fonts-goals-and-validation",function()
    local Row=require("ui.themes.widgets.row");local widget=Row.widget
    local Sheet=require("ui.themes.widgets.sheet");local new=Sheet.new
    local Input=require("ui.themes.widgets.input");local inputNew=Input.new
    local List=require("ui.themes.widgets.list");local listNew=List.new
    local shown,input,spin;Row.widget=function(opts)return opts end
    local Spin=require("ui.themes.widgets.spin")
    local spinNew=Spin.new
    Spin.new=function(_,opts)spin=opts;return {show=function()end}end
    local choice=Row.choice
    local function captureList(opts)
        shown={items={}}
        for i,item in ipairs(opts.items)do shown.items[i]={callback=function()opts.on_select(item.value)end}end
    end
    Row.choice=function(opts)opts.callback=function()
        captureList(opts)
    end;return opts end
    List.new=function(_,opts)captureList(opts);return {show=function()end}end
    Sheet.new=function(_,opts)shown=opts;return {show=function()end}end
    Input.new=function(_,opts)input=opts;return {show=function()end}end
    local rows={};local changed=0
    local list=Assets.list
    local scans=0
    Assets.list=function()scans=scans+1;return list()end
    for _,section in ipairs(require("moonflow_home.menu").sections(nil,function()changed=changed+1 end))do
        for _,make in ipairs(section.rows)do local row=make(600);if row.title then rows[row.title]=row end end
    end
    assert(scans==0)
    rows["角色"].callback();assert(#shown.items>=10 and scans==1)
    Assets.list=list
    for _,item in ipairs(shown.items)do item.callback()end
    rows["气泡样式"].callback();shown.items[2].callback();assert(Settings.bubbleStyle()=="smooth")
    rows["你的称呼"].callback();assert(input.validate("小读者")and not input.validate(string.rep("字",21)));input.callback("小读者")
    assert(Settings.userName()=="小读者")
    rows["台词来源"].callback();shown.items[1].callback();assert(Settings.source()=="builtin")
    rows["对事件作出反应"].callback();assert(not Settings.reactionsOn());Settings.setReactions(true)
    rows["角色位置"].callback();shown.items[2].callback();assert(O.get("critter_side")=="right")
    rows["整体对齐"].callback();shown.items[3].callback();assert(O.get("critter_align")=="right")
    rows["整体缩放"].callback();assert(spin.fields[1].min==50 and spin.fields[1].max==200);spin.callback(125)
    local fontPicker=package.loaded["ui.widgets.fontpicker"]
    local fontCatalog=package.loaded["ui.fonts.catalog"]
    local progress=package.loaded["ui.themes.widgets.progress_dialog"]
    local fontOptions,fontItems
    package.loaded["ui.widgets.fontpicker"]={show=function(opts,items)fontOptions,fontItems=opts,items end}
    package.loaded["ui.fonts.catalog"]={listLocalAsync=function(cb)cb({{id="Local.ttf",kind="user"}})end}
    package.loaded["ui.themes.widgets.progress_dialog"]={new=function()
        return {show=function()end,close=function()end}
    end}
    rows["发言字体"].callback();assert(fontOptions.current_id():match("zh_hans.ttf$") and #fontItems==4)
    fontOptions.on_select(fontItems[2],fontItems[2].id);assert(O.get("critter_font")=="system")
    rows["副文字体"].callback()
    fontOptions.on_select(fontItems[4],fontItems[4].id)
    assert(O.get("critter_detail_font")=="Local.ttf" and O.get("critter_font")=="system")
    O.set("critter_detail_font","pixel")
    package.loaded["ui.widgets.fontpicker"]=fontPicker
    package.loaded["ui.fonts.catalog"]=fontCatalog
    package.loaded["ui.themes.widgets.progress_dialog"]=progress
    rows["发言字号"].callback();spin.callback(115);rows["副文大小"].callback();spin.callback(90)
    rows["发言加粗"].callback();rows["副文加粗"].callback();assert(not O.get("critter_text_bold")and O.get("critter_detail_bold"))
    rows["每日阅读分钟数（0 关闭）"].callback();spin.callback(25)
    rows["年度读完本数（0 关闭）"].callback();spin.callback(20)
    assert(O.get("critter_goal")==25 and O.get("critter_annual_goal")==20)
    rows["重新扫描素材"].callback();rows["素材、台词与引言目录"].callback();assert(shown.title=="自定义素材")
    assert(changed>20)
    Sheet.new=new;Input.new=inputNew;Row.widget=widget;Row.choice=choice;Spin.new=spinNew;List.new=listNew
    for _,cat in ipairs(Phrases.CATEGORIES)do Settings.setCategory(cat.id,true)end
    Settings.setPick("suey");O.set("critter_scale",100);O.set("critter_font","pixel")
end)
check("one-time-old-settings-and-home-placement-migration",function()
    local S=require("utils.settings");local getSource,saveSource=S.getSource,S.saveSource
    local current,old={}, {navbar_style="line",navbar_labels=false,loading_screen=true,companion_simpleui_critter_mood={score=65}}
    local home={home_widgets={{id="ext.mooncolor.critter",height=170},{id="ext.mooncolor.heatmap"},{id="clock"}}}
    local get,save=S.get,S.save;local writes=0
    S.getSource=function(id)return id=="ext.moonflow"and current or old end
    S.saveSource=function()writes=writes+1 end
    S.get=function()return home end;S.save=function()writes=writes+1 end
    local migration=dofile(PLUGIN_ROOT.."/moonflow_migrate.lua");migration.run()
    assert(current.navbar_style=="line"and current.navbar_labels==false and not current.loading_screen)
    assert(home.home_widgets[1].id=="ext.moonflow.critter"and home.home_widgets[1].height==170 and home.home_widgets[2].id=="ext.moonflow.heatmap")
    assert(current.companion_simpleui_critter_mood.score==65 and old.navbar_style=="line")
    local before=writes;migration.run();assert(writes==before)
    S.getSource,S.saveSource,S.get,S.save=getSource,saveSource,get,save
end)
check("decoration-add-reorder-remove-and-panel-setting-callbacks",function()
    local Sheet=require("ui.themes.widgets.sheet");local new=Sheet.new;local shown
    Sheet.new=function(_,opts)shown=opts;return {show=function()end}end
    local Menu=require("moonflow_home.menu");local changed=function()end
    local Row=require("ui.themes.widgets.row");local widget=Row.widget;Row.widget=function(opts)return opts end
    local sections=Menu.sections(nil,changed)
    Settings.setDecorIds("right",{})
    sections[1].rows[5](600).callback()
    shown.items[1].callback();local choices=shown.items;choices[1].callback()
    assert(#Settings.decorIds("right")==1)
    shown.items[2].callback();choices=shown.items
    for _,choice in ipairs(choices)do if choice.enabled then choice.callback();break end end
    local ids=Settings.decorIds("right");assert(#ids==2)
    shown.items[2].callback();shown.items[2].callback()
    local moved=Settings.decorIds("right");assert(moved[1]==ids[2]and moved[2]==ids[1])
    shown.items[1].callback();shown.items[1].callback();assert(#Settings.decorIds("right")==1)
    -- Reach all panel layout setters without requiring a particular Moon menu.
    local originalChoice=Row.choice
    Row.choice=function(opts)return opts end
    sections[7].rows[2](600).on_select("right");assert(O.get("critter_panel_side")=="right")
    sections[7].rows[3](600).on_select("left");assert(O.get("critter_panel_align")=="left")
    Row.choice=originalChoice
    Sheet.new=new;Row.widget=widget
end)
check("Moonflow opens the companion only after entering its submenu",function()
    local Copilot=require("moonflow_home.copilot")
    local Sheet=require("ui.themes.widgets.sheet")
    local new=Sheet.new
    local modules={"features.panel.reader","features.panel.actions.registry"}
    local old={package.loaded[modules[1]],package.loaded[modules[2]]}
    local ui={document={}}
    local run
    package.loaded[modules[1]]={executeAction=function(id,view)run=id;assert(view==ui)end}
    package.loaded[modules[2]]={get=function(id)return id end,available=function(id)return id=="reflow"end}
    local dialog,owner
    O.set("critter_panel",true)
    local before=db_calls.daily
    Sheet.new=function(_,spec)
        dialog=spec
        local slot=spec.items[1].widget(600)
        owner=slot[1]._owner
        assert(owner and owner.active)
        return {show=function()end}
    end
    local actions=Copilot.actions()
    assert(#actions==1 and actions[1].id=="tools")
    actions[1].run({ui=ui})
    assert(dialog.title=="Moonflow" and db_calls.daily==before)
    for _index,item in ipairs(dialog.items)do
        if item.text=="转为 EPUB"then item.callback()end
    end
    assert(run=="reflow")
    dialog.close_callback()
    assert(not owner.active and not owner.slot)
    Sheet.new=new
    O.set("critter_panel",false)
    package.loaded[modules[1]],package.loaded[modules[2]]=unpack(old)
end)
check("recommendation-closes-native-menu-before-open-on-next-tick",function()
    local UI=require("ui/uimanager")
    local Base=require("desktop.pages.home.base")
    local registry=package.loaded["source.registry"]
    local open,tick,list=Base.openBook,UI.nextTick,Catalog.listBooks
    local queued,events=nil,{}
    local ctx={plugin={},closePanel=function()events[#events+1]="close"end}
    package.loaded["source.registry"]={current=function()return {id="local"}end}
    Catalog.listBooks=function(scope)
        assert(scope=="local")
        return {{source_id="local",stable_id="test",title="推荐书籍"}}
    end
    Base.openBook=function(actual,book)
        assert(actual==ctx and book.stable_id=="test")
        events[#events+1]="open"
    end
    UI.nextTick=function(_,fn)queued=fn end
    local controller=require("moonflow_home.library").controller(ctx)
    assert(not controller.open("unknown") and not queued)
    assert(controller.open(controller.next().fp) and #events==1 and events[1]=="close")
    queued();assert(events[2]=="open")
    Base.openBook,UI.nextTick,Catalog.listBooks=open,tick,list
    package.loaded["source.registry"]=registry
end)
check("session-close-reads-moon-title-pauses-sleep-and-credits-deadline",function()
    local Session=require("moonflow_home.session")
    local clock=os.time;local at=clock();local tick=at
    os.time=function(t)return t and clock(t)or tick end
    local status="reading";local ui={doc_props={title="原生名"},document={file="/book.epub"},doc_settings={readSetting=function()return {status=status}end}}
    package.loaded["book.store"]={identityFor=function()return {source_id="local",stable_id="id",book={title="月读名称",read_state=0}}end}
    package.loaded["book.books_db"]={get=function()return {title="月读最终名称",read_state=status=="complete"and 1 or 0}end}
    local companion=Companion.live;Companion.live={[{}]=true}
    Store:delNoFlush("simpleui_critter_reactions")
    Session.open(ui);assert(Session.current.title=="月读名称")
    tick=tick+60;Session.pause();tick=tick+3600;Session.resume();tick=tick+60
    Session.close(ui);local reaction=R.peek();assert(reaction.kind=="session"and reaction.data.minutes==2)
    Store:delNoFlush("simpleui_critter_reactions");Session.open(ui);status="complete";tick=tick+100
    Session.close(ui);reaction=R.peek();assert(reaction.kind=="book_finished"and reaction.data.title=="月读最终名称")
    assert(not Session.current)
    os.time=clock;Companion.live=companion
end)
check("native reader session reuses resolved book identity and library misses",function()
    local Session=require("moonflow_home.session")
    local old_session,old_store=package.loaded["reader.session"],package.loaded["book.store"]
    local ui={document={file="/outside.epub"},doc_props={title="本地书"}}
    local snapshot
    package.loaded["reader.session"]={current=function()return snapshot end}
    package.loaded["book.store"]={identityFor=function()error("duplicate native identity lookup")end}
    local companion=Companion.live;Companion.live={[{}]=true}
    Session.open(ui)
    assert(not Session.current.identity and Session.current.title=="本地书")
    snapshot={ui=ui,identity={source_id="local",stable_id="book",book={title="月读书名"}}}
    Session.open(ui)
    assert(Session.current.identity==snapshot.identity and Session.current.title=="月读书名")
    Session.current=nil
    Companion.live=companion
    package.loaded["reader.session"],package.loaded["book.store"]=old_session,old_store
end)
check("concurrent-home-facts-are-coalesced-without-idle-jobs",function()
    local UI=require("ui/uimanager");local nextTick=UI.nextTick;local queue={}
    UI.nextTick=function(_,fn)queue[#queue+1]=fn end
    local daily=Stats.dailyBySource;local count=0
    Stats.dailyBySource=function()count=count+1;return {{ymd=day,seconds=60}}end
    Facts.invalidate();local replies=0;local ctx={source={id="local"}}
    for i=1,5 do Facts.load(ctx,function()return true end,function(f,err)assert(f,err);replies=replies+1 end)end
    assert(#queue==1)
    while #queue>0 do table.remove(queue,1)()end
    assert(count==1 and replies==5 and not next(Facts.flights))
    Stats.dailyBySource=daily;UI.nextTick=nextTick
end)
check("opening companion skips dialogue, filesystem scan and warm asset lookup",function()
    local Assets=require("moonflow_home.vendor.assets")
    local Companion=require("moonflow_home.companion")
    local C=require("moonflow_home.critter")
    local lfs=require("libs/libkoreader-lfs")
    local oldPhrase,oldDir,oldAttr=Companion.phrase,lfs.dir,lfs.attributes
    local oldShown=Companion.shown
    Companion.shown=nil
    Assets.rescan()
    local calls,before=0,saves
    Companion.phrase=function()error("dialogue on the first frame")end
    lfs.dir=function()error("directory scan on the first frame")end
    lfs.attributes=function(...)
        calls=calls+1
        return oldAttr(...)
    end
    local function open(panel)
        local pet=C:new{panel=panel}
        local slot=pet:build({}, {width=600,height=pet:heightRange().height})
        slot:paintTo(Kit.canvas(),0,0)
        pet:destroy();slot:free()
    end
    open(false);open(true)
    calls=0
    for _idx=1,10 do open(false);open(true)end
    assert(calls==0 and saves==before)
    Companion.phrase,Companion.shown,lfs.dir,lfs.attributes=oldPhrase,oldShown,oldDir,oldAttr
end)
check("warm home defers new speech until after the first paint",function()
    local Facts=require("moonflow_home.facts")
    local Companion=require("moonflow_home.companion")
    local ctx={}
    Facts.invalidate()
    Facts.load(ctx,function()return true end,function(facts,err)assert(facts,err)end)
    local UI=require("ui/uimanager")
    local oldTick,oldShown,oldPhrase=UI.nextTick,Companion.shown,Companion.phrase
    local queued,calls={},0
    UI.nextTick=function(_,fn)queued[#queued+1]=fn end
    Companion.shown=nil
    Companion.phrase=function()calls=calls+1;return {text="已更新",mood="neutral"}end
    local pet=require("moonflow_home.critter"):new()
    pet:build(ctx,{width=600,height=200})
    pet:activate()
    assert(calls==0 and #queued==1)
    queued[1]()
    assert(calls==1 and pet.phrase.text=="已更新")
    pet:destroy()
    UI.nextTick,Companion.shown,Companion.phrase=oldTick,oldShown,oldPhrase
end)
check("shelf change refreshes the book without running the reading stats query again",function()
    local ctx={source={id="local"}}
    local current=Catalog.recentShelf
    local daily=Stats.dailyBySource
    local title,daily_calls,shelf_calls="上次阅读",0,0
    Stats.dailyBySource=function()daily_calls=daily_calls+1;return {{ymd=day,seconds=600}}end
    Catalog.recentShelf=function(_,limit)
        assert(limit==4)
        shelf_calls=shelf_calls+1
        return {title=title,percent=23},{}
    end
    Facts.invalidate()
    local function load()
        local result
        Facts.load(ctx,function()return true end,function(facts)result=facts end)
        return result
    end
    assert(load().book.title==title and daily_calls==1)
    local Library=require("moonflow_home.library")
    for _index=1,10 do assert(Library.current(ctx,true).title==title)end
    assert(shelf_calls==1)
    title="这次阅读";Facts.invalidate(ctx,true)
    assert(load().book.title==title and daily_calls==1)
    assert(Library.current(ctx,true).title==title and shelf_calls==2)
    Facts.invalidate();Stats.dailyBySource,Catalog.recentShelf=daily,current
end)
check("color-rectangles-use-rgb-method-and-pixel-font-is-registered",function()
    Kit.color_enabled=true;Kit.display.theme_preset="ocean"
    local bb=Kit.canvas();require("moonflow_home.bubble"):new{width=400,height=160,text="测试",style="smooth"}:paintTo(bb,0,0)
    require("moonflow_home.paint").rect(bb,0,0,20,20,Theme.current().color.accent)
    local colored=false;for _,op in ipairs(bb.ops)do if op.rgb then colored=true end end;assert(colored)
    local FontList=package.loaded.fontlist;local Fonts=require("moonflow_home.fonts")
    local old=FontList.getFontList;local list={};FontList.getFontList=function()return list end
    Fonts.registered=nil;O.set("critter_font","pixel");Fonts.face(false)
    assert(#list==1 and list[1]:match("fusion%-pixel%-12px%-proportional%-zh_hans.ttf$"));Fonts.face(false);assert(#list==1)
    FontList.getFontList=old;Kit.color_enabled=false
end)
check("compact-home-cards-keep-heatmap-and-companion-inside-their-slots",function()
    local Heatmap=require("moonflow_home.heatmap")
    local data=require("moonflow_home.data").collect({},26,false)
    local Cr=require("moonflow_home.critter")
    for _,width in ipairs{85,150,240,480}do
        local height=Theme.px(125)
        local plot=Heatmap.plot(data,"calendar",width,height,"阅读热力图")
        assert(#plot.rects>0)
        for _,rect in ipairs(plot.rects)do
            assert(rect.x>=0 and rect.y>=0 and rect.x+rect.w<=width and rect.y+rect.h<=height)
        end
        plot:free()
        local companion=Cr:new()
        companion:build({},{width=width,height=height}):paintTo(Kit.canvas(),0,0)
        local pet,bubble=companion.critter_rect,companion.bubble.dimen
        assert(pet.x>=0 and pet.x+pet.w<=width and pet.y+pet.h<=height)
        assert(bubble.x>=0 and bubble.x+bubble.w<=width and bubble.y+bubble.h<=height)
        companion:destroy()
    end
end)
check("companion's default height fits narrow cards and centers content in taller custom slots",function()
    local Cr=require("moonflow_home.critter")
    local old=O.get("critter_scale")
    O.set("critter_scale",100)
    local home=Cr:new()
    local h=home:heightRange(nil,{width=600}).height
    assert(h==Theme.px(92) and home:heightRange(nil,{width=100}).height<h)
    assert(home:heightRange(nil,{width=600,height=30}).height==30)
    local Layout=require("desktop.pages.home.layout")
    local range=home:heightRange(nil,{width=600})
    local _,heights=Layout.allocate({range},h*2,0)
    assert(heights[1]==h)
    range.placement={height=h+40}
    _,heights=Layout.allocate({range},h*2,0)
    assert(heights[1]==h+40)
    local extra=40
    home:build({},{width=600,height=h+extra}):paintTo(Kit.canvas(),0,0)
    assert(home.bubble.dimen.y==extra/2 and home.bubble.dimen.h==h)
    assert(home.critter_rect.y+home.critter_rect.h==h+extra/2)
    assert(home.bubble[1]:getSize().h>1)
    home:destroy()
    O.set("critter_scale",old)
end)
