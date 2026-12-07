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
        assert(opts.max_tokens==550 and opts.localize)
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
    assert(not Reading.snapshot and not Reading.request(c,false)and request_count==0)
end)
check("ai-reuses-moon-provider-read-position-and-prior-summaries",function()
    O.set("critter_ai",true);Reading.capture({},snapshot)
    assert(Reading.snapshot.title=="月读真实书名"and Reading.snapshot.percent==45)
    assert(Reading.request(c,false));assert(request_count==1 and Window.current)
    assert(prompt.title=="月读真实书名"and prompt.current_page:find("已经相遇",1,true)and prompt.prior_chapter_summaries=="仅2至3章的摘要")
    pending(payload)
    assert(Window.current and Window.current.lay.opener)
    assert(#Window.current.lay.rows==3)
    Window.current.focus=1;Window.current:onTalkPress()
    assert(Companion.shown.phrase.text==payload.options[1].reply)
end)
check("ai-unchanged-position-cache-and-single-passive-generation",function()
    local before=request_count
    assert(Reading.request(c,false));assert(request_count==before)
    Window.close();assert(Reading.request(c,false,true));assert(request_count==before)
    assert(Companion.ai_exchange and Companion.shown.phrase.text==payload.opener)
    c:interact();assert(Window.current)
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
    assert(second.ai_request==second_request and saved.critter_ai_day==os.date("%Y-%m-%d"))
    local before=request_count
    local reloaded=dofile(PLUGIN_ROOT.."/moonflow_home/reading_ai.lua")
    assert(not reloaded.request(third,false,true)and request_count==before)
    Reading.cancel(second)
    assert(not second.ai_request)
    O.set("critter_ai_day","")
end)
check("ai-cancelled-popup-drops-late-response-and-hides-background-answers",function()
    assert(Reading.request(c,true));local cb=pending;local before=cancelled
    Window.current:onClose();assert(cancelled==before+1)
    cb(payload);assert(not Window.current)
    assert(Reading.request(c,true));cb=pending;c:onDeactivate();cb(payload);assert(not Window.current)
end)
check("ai-malformed-or-unconfigured-results-degrade-without-changing-phrase",function()
    assert(not Reading.normalize({opener="bad",options={{text="only one",reply="x"}}}))
    configured=false;local before=request_count;assert(not Reading.request(c,true)and request_count==before)
    configured=true;c.active=true
    assert(Reading.request(c,true));pending({unexpected=true});assert(not Window.current)
    O.set("critter_ai",false);O.set("critter_ai_auto",false);c:destroy()
end)
check("anchored-original-popup-keeps-critter-and-bubble-coordinates",function()
    local theme=require("ui.themes")
    local c=require("moonflow_home.critter"):new()
    c:build({source={id="local"}},{width=580,height=160});c.slot:paintTo(Kit.canvas(),10,200)
    local anchor=c.bubble.anchor;assert(anchor and c.critter_rect and anchor.y>=200)
    c:interact();local window=Window.current
    assert(window.lay.bubble_y==anchor.y and window.lay.bubble_rect.x==anchor.x)
    assert(window.lay.mark and window.lay.panel_y~=window.lay.bubble_y)
    assert(not window.items and not window.title,"conversation must not be a Sheet")
    local Modal=require("ui.themes.widgets.modal")
    assert(window.paintTo==Modal.paintTo and window.handleEvent==Modal.handleEvent)
    assert(not window.covers_fullscreen and not window._mask)
    Window.close();c:destroy()
end)
check("narrow-companion-opens-a-native-dialogue-on-first-tap",function()
    local picked,closed=0,0
    local owner={}
    local phone=Window.open{owner=owner,anchor={x=0,y=80,w=42,h=80},opener="一起读书",
        options={{text="好",on_pick=function()picked=picked+1 end}},
        on_close=function()closed=closed+1 end}
    assert(phone and phone.modal and Window.fallback.window==phone)
    phone.items[2].callback()
    assert(picked==1)
    Window.close({})
    assert(Window.fallback.window==phone)
    Window.close(owner)
    assert(closed==1 and not Window.fallback)
end)
check("all-companion-options-are-native-moon-settings-rows",function()
    local desc=dofile(PLUGIN_ROOT.."/moon_source.lua")
    local desktop={updateView=function()end}
    local sections=desc.provides.features.setting.entries(desktop)[1].page.sections()
    local Row=require("ui.themes.widgets.row");local widget=Row.widget
    Row.widget=function(opts)return opts end
    local titles={};local sourceRow,aiRow
    for _,section in ipairs(sections)do
        for _,make in ipairs(section.rows)do
            local row=make(600)
            if row.title then titles[row.title]=true end
            if row.title=="台词来源"then sourceRow=row end
            if row.title=="启用 AI 读书对话"then aiRow=row end
        end
    end
    for _,title in ipairs{"角色","气泡样式","你的称呼","左侧装饰","台词来源","整体对齐","主文字体","副文字体","主文加粗","每日阅读分钟数（0 关闭）","在快捷面板显示伴侣","启用 AI 读书对话"}do assert(titles[title],title)end
    local Sheet=require("ui.themes.widgets.sheet");local new=Sheet.new;local choices
    Sheet.new=function(_,opts)choices=opts.items;return {show=function()end}end
    sourceRow.callback();assert(#choices==3)
    choices[3].callback();assert(require("moonflow_home.vendor.settings").source()=="custom")
    aiRow.callback();assert(O.get("critter_ai"))
    O.set("critter_ai",false);require("moonflow_home.vendor.settings").setSource("both")
    Sheet.new=new;Row.widget=widget
end)
check("conversation-reserves-home-space-hides-old-frame-and-restores-height",function()
    local C=require("moonflow_home.critter"):new()
    local home={};local updates=0;local ctx={source={id="local"}}
    local desktop={tab="home",updateView=function()
        updates=updates+1
        C:build(ctx,{width=600,height=C:heightRange().height}):paintTo(Kit.canvas(),0,100)
    end}
    ctx.desktop=desktop;C.home=home;C.active=true;desktop:updateView()
    local normal=C:heightRange().height
    C:interact();local popup=Window.current
    assert(C.dialog_reserve and C:heightRange().height>normal and C.bubble.suppress)
    assert(popup.lay.panel_y+popup.lay.panel_h<=100+C.opts.height)
    local canvas=Kit.canvas();C.bubble:paintTo(canvas,C.bubble.anchor.x,C.bubble.anchor.y)
    assert(#canvas.ops==1,"old bubble border should not be painted")
    Window.close();assert(not C.dialog_reserve and not C.bubble.suppress and C:heightRange().height==normal)
    assert(updates==3);C:destroy()
end)
check("moon-home-layout-keeps-following-component-outside-answers",function()
    local Geom=require("ui/geometry")
    local Layout=require("desktop.pages.home.layout")
    local Registry=require("desktop.pages.home.registry")
    local oldWidgets=Registry.widgets
    local oldSlack=Layout.OVERFLOW_SLACK
    local Base=require("desktop.pages.home.base")
    local Critter=require("moonflow_home.critter")
    local home={page=1}
    local owner=Critter:new{home=home}
    local Next=setmetatable({id="fixture.heatmap"},Base);Next.__index=Next
    function Next:heightRange()return {height=190}end
    function Next:createWidget()
        return require("ui/widget/container/widgetcontainer"):new{dimen=Geom:new{w=self.opts.width,h=self.opts.height}}
    end
    local next=Next:new()
    local placements={{id=owner.id,height=120,page=1,order=1},{id=next.id,height="default",page=1,order=2}}
    Registry.widgets=function()return placements end
    local desktop={tab="home"}
    local ctx={desktop=desktop,source={id="local"},width=600,height=640}
    local canvas
    function desktop:updateView()
        local body,page,pages,visible=Layout.build(ctx,{[owner.id]=owner,[next.id]=next},home.page,{focus=home.focus})
        home.page,home.pages,home.visible=page,pages,visible
        home.focus=nil
        canvas=Kit.canvas()
        body:paintTo(canvas,0,35)
    end
    local function talk()
        return Window.open{owner=owner,anchor=owner.bubble.anchor,critter_rect=owner.critter_rect,
            opener="这段读起来怎么样？",style="pixel",side="left",unit=2,
            faces={message=require("moonflow_home.fonts").face(false)},
            options={{text="很喜欢",on_pick=function()end},{text="想再读一遍",on_pick=function()end}},
            other={text="换一句",on_pick=function()end}}
    end
    owner.active=true
    desktop:updateView()
    local oldY=next.slot.painted.y
    local popup=assert(talk())
    assert(home.visible[next.id] and next.slot.painted.y>oldY)
    assert(popup.lay.panel_rect.y+popup.lay.panel_rect.h<=next.slot.painted.y)
    assert(owner.bubble.suppress and placements[1].height==120)
    popup:paintTo(canvas,0,0)
    Window.close()
    assert(next.slot.painted.y==oldY and not owner.bubble.suppress and home.page==1)

    ctx.height=435
    desktop:updateView()
    popup=assert(talk())
    assert(home.pages>1 and not home.visible[next.id])
    assert(popup.lay.panel_rect.y+popup.lay.panel_rect.h<=owner.slot.painted.y+owner.slot.painted.h)
    Window.close()
    assert(home.page==1 and home.visible[next.id])
    assert(Layout.OVERFLOW_SLACK==oldSlack and Registry.widgets() == placements)
    Registry.widgets=oldWidgets
    owner:destroy()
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
    Copilot.actions()[1].run{ui={document={},annotation={annotations={{text="摘录内容"}}}}}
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
