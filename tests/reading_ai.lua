local O=require("moonflow_home.options")
local Reading=require("moonflow_home.reading_ai")
local Window=require("moonflow_home.talk_window")
local Companion=require("moonflow_home.companion")
local L=require("moonflow_home.library")
local snapshot={identity={source_id="local",stable_id="ai-book",book={title="月读真实书名",authors="作者"}},reading_chapter_idx=4,page=30,fraction=.45}
package.loaded["reader.context"]={
    visibleText=function(ui,page)assert(page==30);return "当前可见页：已经相遇。",page end,
    priorText=function(ui,page,limit)assert(page==30 and limit==1050);return "此前正文：他们先读到一封信。"end,
}
local pending,request_count,cancelled,prompt= nil,0,0,nil
package.loaded.json={encode=function(materials)
    prompt=materials
    return materials.title.."|"..materials.current_page.."|"..materials.prior_text.."|"..materials.prior_chapter_summaries
end}
local configured=true
package.loaded.ai={isConfigured=function()return configured end,
    priorSummaries=function(id,index,count)assert(id.stable_id=="ai-book"and index==4 and count==2);return "仅2至3章的摘要"end,
    jsonExtract=function(messages,opts,cb)
        assert(opts.max_tokens==2400 and opts.localize)
        assert(messages[1].content:find("不推断后续剧情",1,true))
        request_count=request_count+1;pending=cb;return {cancel=function()cancelled=cancelled+1 end}
    end}
local payload={opener="读到这封信时，你有什么感受？",sub="只聊已经读过的部分。",mood="curious",
    options={{text="有些惊讶",reply="是啊，那封信让人想停一下。",mood="surprised"},{text="还想继续看看",reply="那就慢慢读下去，我陪着。",mood="happy"}}}
local c=require("moonflow_home.critter"):new()
local ctx={source={id="local"},shelf_memo={key="ai",recent={source_id="local",stable_id="ai-book",title="月读真实书名",authors="作者",chapter_idx=4,percent=45}}}
c:build(ctx,{width=600,height=180});c.active=true;c.slot:paintTo(Kit.canvas(),0,100)
check("ai-default-off-does-not-read-context-or-request",function()
    O.set("critter_ai",false);Reading.capture({},snapshot)
    assert(not Reading.snapshot and Reading.request(c,false) and Window.current and request_count==0)
    Window.close()
end)
check("ai-reuses-moon-context-and-refills-only-after-ten-questions",function()
    O.set("critter_ai",true);Reading.capture({},snapshot)
    assert(Reading.snapshot.title=="月读真实书名"and Reading.snapshot.percent==45)
    assert(Reading.request(c,false));assert(request_count==1 and not Window.current)
    assert(prompt.title=="月读真实书名"and prompt.current_page:find("已经相遇",1,true)and prompt.prior_chapter_summaries=="仅2至3章的摘要")
    local batch={questions={}}
    for i=1,10 do
        batch.questions[i]={opener=payload.opener..i,mood=payload.mood,options=payload.options}
    end
    pending(batch)
    assert(Window.current and Reading.cache[next(Reading.cache)].next==2)
    Window.close()
    for i=2,10 do
        assert(Reading.request(c,true)and request_count==1)
        local dialog=assert(Window.current)
        assert(#dialog.lay.rows==3)
        Window.close()
    end
    assert(Reading.request(c,true)and request_count==2)
    local count=request_count
    assert(not Reading.request(c,true)and request_count==count)
    pending(batch)
    assert(Window.current and request_count==count)
    Window.close()
end)
check("ai-daily-cap-survives-module-reload-and-cancellation-is-owner-scoped",function()
    local second={ctx={shelf_memo={key="other",recent={source_id="local",stable_id="ai-second",title="另一本书"}}},
        active=true,slot={}}
    local third={ctx={shelf_memo={key="third",recent={source_id="local",stable_id="ai-third",title="第三本书"}}},
        active=true,slot={}}
    assert(Reading.request(second,false,true))
    local second_request=second.ai_request
    Reading.cancel(c)
    assert(second.ai_request==second_request)
    pending({questions={payload}})
    assert(saved.critter_ai_day==os.date("%Y-%m-%d"))
    local before=request_count
    local reloaded=dofile(PLUGIN_ROOT.."/moonflow_home/reading_ai.lua")
    assert(not reloaded.request(third,false,true)and request_count==before)
    Reading.cancel(second)
    assert(not second.ai_request)
    O.set("critter_ai_day","")
end)
check("ai-cancelled-owner-drops-late-batches-and-malformed-results-do-not-retry-immediately",function()
    Reading.cache={};Reading.order={}
    local before=cancelled
    assert(Reading.request(c,true));local callback=pending
    c:onDeactivate()
    assert(cancelled==before+1 and not c.ai_request)
    callback({questions={payload}});assert(not next(Reading.cache))
    configured=false
    local count=request_count
    assert(Reading.request(c,true)and Window.current and request_count==count)
    Window.close()
    configured=true
    assert(Reading.request(c,true));pending({unexpected=true})
    count=request_count
    assert(Reading.request(c,true)and Window.current and request_count==count)
    Window.close()
    O.set("critter_ai",false);O.set("critter_ai_auto",false);c:destroy()
end)
check("network event preloads one Moon AI topic batch without showing a dialog",function()
    local UI=require("ui/uimanager")
    local network="ui/network/manager"
    local old=package.loaded[network]
    local tick=UI.nextTick
    local connected,queued=false
    package.loaded[network]={isConnected=function()return connected end}
    UI.nextTick=function(_,fn)queued=fn end
    local main=dofile(PLUGIN_ROOT.."/main.lua")
    local critter={active=true,slot={},ctx=ctx}
    Companion.live[critter]=true
    O.set("critter_ai",true);O.set("critter_ai_auto",true);O.set("critter_ai_day","")
    local count=request_count
    main:onNetworkConnected()
    assert(queued and count==request_count)
    queued()
    assert(count==request_count)
    connected=true
    main:onNetworkConnected();queued()
    assert(request_count==count)
    queued()
    assert(request_count==count+1 and not Window.current)
    main:onNetworkConnected();queued()
    assert(request_count==count+1)
    pending({questions={payload}})
    assert(not Window.current and not Reading.background)
    O.set("critter_ai",false);O.set("critter_ai_auto",false);O.set("critter_ai_day","")
    Companion.live[critter]=nil
    UI.nextTick,package.loaded[network]=tick,old
end)
check("reader AI skips text extraction for cached, offline and cancelled questions",function()
    local UI=require("ui/uimanager")
    local old_defer=UI.tickAfterNext
    local new_context=package.loaded["reader.context"]
    local old_visible,old_prior=new_context.visibleText,new_context.priorText
    local old_reader,old_session=package.loaded["apps/reader/readerui"],package.loaded["reader.session"]
    local reader={document={},view={view_mode="scroll"},rolling={current_pos=100}}
    snapshot.ui=reader
    package.loaded["apps/reader/readerui"]={instance=reader}
    package.loaded["reader.session"]={current=function()return snapshot end}
    local queued,reads=nil,0
    UI.tickAfterNext=function(_,fn)queued=fn end
    new_context.visibleText=function(...)reads=reads+1;return old_visible(...)end
    new_context.priorText=function(...)reads=reads+1;return old_prior(...)end
    local pet=require("moonflow_home.critter"):new{panel=true}
    pet:build({}, {width=600,height=220});pet.active=true
    pet.slot:paintTo(Kit.canvas(),0,100)
    local previous_cache,previous_order=Reading.cache,Reading.order
    Reading.cache,Reading.order={},{}
    O.set("critter_ai",true)
    local count=request_count
    assert(Reading.request(pet,true) and queued and reads==0 and request_count==count)
    Reading.cancel(pet);queued();assert(reads==0 and request_count==count)
    assert(Reading.request(pet,true))
    reader.rolling.current_pos=110
    queued();assert(reads==0 and request_count==count and not pet.ai_request)
    assert(Reading.request(pet,true));queued()
    assert(reads==2 and request_count==count+1)
    local followup={opener="有没有注意到另一处细节？",options=payload.options}
    pending({questions={payload,followup}})
    assert(Window.current);Window.close()
    assert(Reading.request(pet,true) and Window.current and reads==2 and request_count==count+1)
    Window.close()
    Reading.capture(reader,snapshot)
    assert(reads==2)
    reader.rolling.current_pos=120
    configured=false
    assert(Reading.request(pet,true) and Window.current and reads==2 and request_count==count+1)
    Window.close()
    configured=true
    assert(Reading.request(pet,true));queued()
    assert(reads==4 and request_count==count+2)
    Reading.cancel(pet);pet:destroy()
    O.set("critter_ai",false)
    Reading.cache,Reading.order=previous_cache,previous_order
    UI.tickAfterNext=old_defer
    new_context.visibleText,new_context.priorText=old_visible,old_prior
    package.loaded["apps/reader/readerui"],package.loaded["reader.session"]=old_reader,old_session
    snapshot.ui=nil
end)
check("anchored-original-popup-keeps-critter-and-bubble-coordinates",function()
    local theme=require("ui.themes")
    local c=require("moonflow_home.critter"):new()
    c:build({source={id="local"}},{width=580,height=160});c.slot:paintTo(Kit.canvas(),10,200)
    local anchor=c.bubble.anchor;assert(anchor and c.critter_rect and anchor.y>=200)
    c:interact();local window=Window.current
    assert(window.lay.bubble_rect.x>=10 and window.lay.bubble_rect.x+window.lay.bubble_rect.w<=590)
    assert(not window.lay.mark and window.lay.panel_y~=window.lay.bubble_y)
    assert(not window.items and not window.title,"conversation must not be a Sheet")
    local Modal=require("ui.themes.widgets.modal")
    assert(window.paintTo==Modal.paintTo and window.handleEvent==Modal.handleEvent)
    assert(not window.covers_fullscreen and not window._mask)
    Window.close();c:destroy()
end)
check("narrow-companion-shows-placeholder-without-opening-window",function()
    local message,dirty
    local owner={bubble={showPlaceholder=function(_,text)message=text end},dirty=function()dirty=true end}
    local result=Window.open{owner=owner,anchor={x=0,y=80,w=42,h=80},opener="一起读书",options={}}
    assert(not result and not Window.current and dirty and message=="空间不足，伴侣无法显示")
end)
check("all-companion-options-are-native-moon-settings-rows",function()
    local desc=dofile(PLUGIN_ROOT.."/moon_source.lua")
    local refreshed=0
    local desktop={updateView=function()end,settings_overlay={updateView=function()refreshed=refreshed+1 end}}
    local root=desc.provides.features.setting.entries(desktop)[1].page.sections()
    assert(#root==7)
    local sections=require("moonflow_home.menu").sections(desktop)
    local Row=require("ui.themes.widgets.row");local widget=Row.widget
    Row.widget=function(opts)return opts end
    local titles={};local sourceRow,aiRow
    for _,section in ipairs(sections)do
        for _,make in ipairs(section.rows)do
            local row=make(600)
            if row.title then titles[row.title]=true end
            if row.title=="台词来源"then sourceRow=row end
            if row.title=="启用 AI 话题"then aiRow=row end
        end
    end
    for _,title in ipairs{"角色","气泡样式","你的称呼","左侧装饰","台词来源","整体对齐","发言字体","副文字体","发言加粗","每日阅读分钟数（0 关闭）","在 Moonflow 菜单显示伴侣","启用 AI 话题","打开阅读副驾驶"}do assert(titles[title],title)end
    local List=require("ui.themes.widgets.list");local new=List.new;local choices
    List.new=function(_,opts)choices=opts;return {show=function()end}end
    sourceRow.callback();assert(#choices.items==3)
    choices.on_select(choices.items[3].value);assert(require("moonflow_home.vendor.settings").source()=="custom")
    aiRow.callback();assert(O.get("critter_ai") and refreshed==2)
    aiRow.callback();assert(not O.get("critter_ai") and refreshed==3)
    require("moonflow_home.vendor.settings").setSource("both")
    List.new=new;Row.widget=widget
end)
check("hosted-conversation-never-rebuilds-or-forces-a-repaint",function()
    local C=require("moonflow_home.critter"):new()
    local ctx={source={id="local"},desktop={tab="home",updateView=function()error("rebuild on click")end}}
    local UI=require("ui/uimanager")
    local old=UI.forceRePaint
    UI.forceRePaint=function()error("forced repaint on click")end
    C.home={page=1};C.active=true
    C:build(ctx,{width=600,height=C:heightRange().height}):paintTo(Kit.canvas(),0,100)
    C:interact()
    assert(not Window.current and C.bubble.placeholder and not C.bubble.suppress)
    assert(C.home.page==1)
    UI.forceRePaint=old
    C:destroy()
end)
check("anchored-conversation-refreshes-only-the-drawn-area",function()
    local C=require("moonflow_home.critter"):new()
    C:build({source={id="local"}},{width=580,height=160}):paintTo(Kit.canvas(),10,200)
    local UI=require("ui/uimanager")
    local show,close=UI.show,UI.close
    local requested
    UI.show=function(self,popup,mode,region)
        requested=region
        return show(self,popup,mode,region)
    end
    UI.close=function(self,popup,mode,region)
        assert(region==requested and mode=="ui")
        return close(self,popup,mode,region)
    end
    C:interact()
    local popup=assert(Window.current)
    assert(requested==popup.lay.region and requested.w<Kit.SCREEN_W)
    assert(requested.h<Kit.SCREEN_H and C.bubble.suppress)
    Window.close()
    UI.show,UI.close=show,close
    C:destroy()
end)
check("hosted-dialogue-fits-inside-slot-and-defers-answer-until-after-repaint",function()
    local U=require("ui/uimanager")
    local original=U.tickAfterNext
    local callback,picked
    U.tickAfterNext=function(_,fn)callback=fn end
    local Geom=require("ui/geometry")
    local owner={home={},slot={painted=Geom:new{x=40,y=50,w=510,h=550}}}
    local popup=assert(Window.open{owner=owner,anchor=Geom:new{x=100,y=150,w=330,h=75},
        opener="一起读书",faces={message=require("moonflow_home.fonts").face(false)},style="pixel",
        options={{text="好",on_pick=function()picked=true end}}})
    local bounds=owner.slot.painted
    assert(popup.lay.region.y>=bounds.y and popup.lay.region.y+popup.lay.region.h<=bounds.y+bounds.h)
    popup:pick(popup.lay.rows[1])
    assert(popup.closed and callback and not picked)
    callback();assert(picked)
    U.tickAfterNext=original
end)
check("compact-dialogue-uses-single-column-and-keeps-unclipped-text",function()
    local G=require("ui/geometry")
    local bounds=G:new{x=0,y=100,w=600,h=175}
    local owner={home={},slot={painted=bounds},dirty=function()end}
    local question="今天已经读了十八页。这本书把你带去了哪里？"
    local answer="去了很远的地方，一直到地图边上都找不到的地方。"
    local Text=require("ui.themes.widgets.text")
    local box=Text.box
    local seen={}
    Text.box=function(role,text,width,opts)
        assert(not opts.max_lines and not opts.height and not opts.ellipsis)
        seen[text]=width
        return box(role,text,width,opts)
    end
    local popup=Window.open{owner=owner,anchor=G:new{x=330,y=200,w=245,h=78},side="left",style="pixel",
        opener=question,faces={message=require("moonflow_home.fonts").face(false)},options={
            {text=answer,on_pick=function()end},{text="继续",on_pick=function()end},{text="换一句",on_pick=function()end},
            {text="还没读到那里",on_pick=function()end},{text="阅读副驾驶",on_pick=function()end},
        }}
    Text.box=box
    assert(popup and seen[question]>0 and seen[answer]>0)
    assert(#popup.lay.rows==5)
    for i=2,#popup.lay.rows do
        local first,second=popup.lay.rows[i-1].rect,popup.lay.rows[i].rect
        assert(first.x==second.x and first.w==second.w and first.y+first.h<=second.y)
    end
    assert(popup.lay.region.y+popup.lay.region.h<=bounds.y+bounds.h)
    Window.close()
    local text
    owner.bubble={setSpeech=function(_,value)text=value end}
    owner.refresh=function()error("reply rebuilt the companion")end
    Companion.reply({text="原地回复"},owner)
    assert(text=="原地回复"and owner.slot.painted==bounds)
end)
check("ai-does-not-reuse-another-librarys-last-book",function()
    local oldCurrent=L.current
    L.current=function()return nil end
    assert(Reading.snapshot and Reading.context({ctx={},panel=false})==nil)
    L.current=oldCurrent
end)
check("copilot-reuses-current-identity-annotations-and-host-reader-actions",function()
    local mocks={
        ["features.panel.actions.registry"]={get=function(id)return {title=id}end,available=function()return true end},
        ["features.panel.reader"]={executeAction=function(id,ui)assert(id=="ai_recap"and ui.document);return true end},
        ["reader.session"]={current=function()return snapshot end},
    }
    local originals={}
    for name,value in pairs(mocks)do originals[name]=package.loaded[name];package.loaded[name]=value end
    local Sheet=require("ui.themes.widgets.sheet")
    local Viewer=require("ui.themes.widgets.text_viewer")
    local Input=require("ui.themes.widgets.input")
    local sheetNew,viewerNew,inputNew=Sheet.new,Viewer.new,Input.new
    local items,view,input
    Sheet.new=function(_,opts)items=opts.items;return {show=function()end}end
    Viewer.new=function(_,opts)view=opts;return {show=function()end}end
    Input.new=function(_,opts)input=opts;return {show=function()end}end
    local Copilot=require("moonflow_home.copilot")
    Copilot.open{ui={document={},annotation={annotations={{text="摘录内容"}}}}}
    local actions={}
    for _,item in ipairs(items)do if item.text then actions[item.text]=item.callback end end
    actions["近期摘录"]();assert(view.text=="摘录内容")
    actions["待思考问题"]();input.callback("下一次继续想")
    actions["待思考问题"]();assert(input.fields[1].text=="下一次继续想")
    input.callback("")
    actions.ai_recap()
    Sheet.new,Viewer.new,Input.new=sheetNew,viewerNew,inputNew
    for name in pairs(mocks)do package.loaded[name]=originals[name]end
end)
check("market-release-adapter-accepts-only-the-published-moonflow-archive",function()
    local Market=require("moonflow_home.market")
    local name="moonflow.koplugin-3.5.0.zip"
    local release={tag_name="v3.5.0",assets={{name=name,browser_download_url=
        "https://github.com/W-Boat/moonflow/releases/download/v3.5.0/"..name}}}
    assert(Market.release(release).meta.plugin=="moonflow.koplugin")
    release.assets[1].browser_download_url="https://example.org/"..name
    assert(not Market.release(release))
end)
check("market-falls-back-after-http-error-and-forwards-a-valid-release",function()
    local path="https://github.com/W-Boat/moonflow/releases/download/v99.0.0/moonflow.koplugin-99.0.0.zip"
    local desktop={plugin={path="/koreader/plugins/book.koplugin"}}
    local calls,installed={},nil
    local mocks={
        ["features.marketplace.catalog"]={isNewer=function(version)return version=="99.0.0"end},
        ["features.marketplace.page"]={installPlugin=function(owner,release)
            assert(owner==desktop);installed=release
        end},
        ["http.request"]={get=function(url,opts,cb)
            assert(opts.headers["User-Agent"]=="moonflow" and opts.allow_redirects)
            calls[#calls+1]=url
            if #calls==1 then cb(nil,"rate limit",{code=403})
            else cb("release")end
        end},
        json={decode=function(body)
            assert(body=="release")
            return {tag_name="v99.0.0",assets={{name="moonflow.koplugin-99.0.0.zip",browser_download_url=path}}}
        end},
    }
    local saved_modules={}
    for name,value in pairs(mocks)do saved_modules[name]=package.loaded[name];package.loaded[name]=value end
    require("moonflow_home.market").open(desktop)
    assert(#calls==2 and calls[1]:find("api.github.com",1,true)and calls[2]:find("api.ankio.net",1,true))
    assert(installed and installed.release_assets[1].url==path and not desktop.moonflow_market_request)
    for name in pairs(mocks)do package.loaded[name]=saved_modules[name]end
end)
check("companion-topic-window-can-open-without-supplied-fonts",function()
    local popup=assert(Window.open{anchor={x=10,y=70,w=300,h=50},style="pixel",
        opener="聊点什么？",options={{text="趣味话题",on_pick=function()end}}})
    assert(popup.lay.faces.message and #popup.lay.rows==1)
    Window.close()
end)
