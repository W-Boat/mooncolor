check("compact selection keeps native actions, selection and the disabled path",function()
    local reader_config=Kit.sections.reader
    Kit.sections.reader={reader_popup_button_order={},reader_popup_buttons={},reader_popup_seen={}}
    local name,dialogName="reader.highlight_menu","ui/widget/buttondialog"
    local host,oldDialog=package.loaded[name],package.loaded[dialogName]
    local Dialog={}
    function Dialog:new(opts)
        opts.movable={dimen={w=90,h=40}}
        return opts
    end
    package.loaded[dialogName]=Dialog
    local ids={"01_select","02_highlight","03_copy","04_add_note","06_dictionary","07_translate","moonflow_style_preset"}
    local item_calls,called,compact=0,nil,true
    local lookup_opts,kept
    local rare="features.rare.lookup"
    local oldRare=package.loaded[rare]
    package.loaded[rare]={open=function(opts)lookup_opts=opts end}
    local Menu={}
    function Menu.orderedFactories(owner)
        local entries={}
        for _,id in ipairs(ids)do
            entries[#entries+1]={index=id,factory=function()
                item_calls=item_calls+1
                return {text=id,callback=function()called=id end,hold_callback=function()called="hold "..id end}
            end}
        end
        if owner.factory then entries[#entries+1]={index="moonflow_lookup",factory=owner.factory}end
        return entries
    end
    package.loaded[name]=Menu
    local highlight={_book_popup_patched=true,selected_text={text="测试"}}
    function highlight:onClose(keep)kept=keep end
    function highlight:addToHighlightDialog(_,factory)self.factory=factory end
    function highlight:onShowHighlightMenu(index)
        local buttons={{}}
        for _,item in ipairs(Menu.orderedFactories(self))do
            local button=item.factory(self,index)
            if not button.show_in_highlight_dialog_func or button.show_in_highlight_dialog_func()then
                buttons[1][#buttons[1]+1]=button
            end
        end
        self.highlight_dialog=Dialog:new{buttons=buttons,anchor=function()end}
        return true
    end
    local selection=require("moonflow_home.selection_menu")
    local registered=selection.registered
    selection.registered=nil
    selection.attach(highlight,function()return compact end)
    selection.registered=registered
    assert(highlight:onShowHighlightMenu(3)and item_calls==7)
    local main=highlight.highlight_dialog
    assert(#main.buttons[1]==5 and main.buttons[1][1].text=="02_highlight"and main.buttons[1][4].text=="06_dictionary")
    assert(main.buttons[1][2].text=="月读")
    main.buttons[1][2].callback()
    assert(kept and lookup_opts.index==3 and lookup_opts.text=="测试" and lookup_opts.from_highlight)
    main.buttons[1][5].callback()
    local sub=Kit.shown[#Kit.shown]
    -- The Moon test kits expose the stack entry either directly or as .widget.
    sub=sub.widget or sub
    assert(sub.buttons[1][1].text=="01_select"and sub.buttons[1][2].text=="03_copy")
    assert(sub.buttons[2][2].text=="moonflow_style_preset")
    sub.buttons[2][1].hold_callback()
    assert(called=="hold 07_translate" and highlight.highlight_dialog==main and highlight.selected_text.text=="测试")
    local originalPlaces=saved.selection_button_places
    saved.selection_button_places={copy="main",moonflow_lookup="more",dictionary="more"}
    highlight:onShowHighlightMenu()
    assert(highlight.highlight_dialog.buttons[1][2].text=="03_copy")
    assert(#highlight.highlight_dialog.buttons[1]==4)
    saved.selection_button_places=originalPlaces
    Kit.sections.reader.reader_popup_button_order={"dictionary","moonflow_lookup","highlight"}
    table.insert(ids,1,table.remove(ids,5))
    highlight:onShowHighlightMenu()
    assert(highlight.highlight_dialog.buttons[1][1].text=="06_dictionary")
    assert(highlight.highlight_dialog.buttons[1][4].text=="月读")
    compact=false;highlight:onShowHighlightMenu();assert(#highlight.highlight_dialog.buttons[1]==7)
    package.loaded[name],package.loaded[dialogName]=host,oldDialog
    package.loaded[rare]=oldRare
    Kit.sections.reader=reader_config
end)

check("selection settings reuse Moon button ordering and visibility",function()
    local reader_config=Kit.sections.reader
    Kit.sections.reader={reader_popup_button_order={},reader_popup_buttons={},reader_popup_seen={}}
    local old_places=saved.selection_button_places
    saved.selection_button_places=nil
    local Overlay=require("desktop.pages.setting.overlay")
    local Host=require("reader.highlight_menu")
    local Row=require("ui.themes.widgets.row")
    local Button=require("ui.themes.widgets.button")
    local push,widget,choice,new=Overlay.push,Row.widget,Row.choice,Button.new
    local page,refreshes=nil,0
    Overlay.push=function(_,spec)page=spec end
    Row.widget=function(opts)return opts end
    Row.choice=function(opts)return opts end
    Button.new=function(_,opts)opts.getSize=function()return {w=36,h=36}end;return opts end
    local desktop={settings_overlay={updateView=function()refreshes=refreshes+1 end}}
    local function find(rows,title)
        for _,row in ipairs(rows)do
            local opts=row(400)
            if opts.title==title then return opts end
        end
        error("missing selection setting: "..title)
    end
    require("moonflow_home.selection_menu").settings(desktop)
    local placement=page.sections()
    local lookup=find(placement[2].rows,"月读")
    assert(lookup.current=="main")
    lookup.on_select("more")
    assert(saved.selection_button_places.moonflow_lookup=="more")
    find(placement[1].rows,"按钮顺序与显示").callback()
    local management=page.sections()[1]
    local order=Host.order()
    assert(order[#order]=="moonflow_lookup")
    find(management.rows,"月读").status[3].callback()
    order=Host.order()
    assert(order[#order-1]=="moonflow_lookup")
    find(page.sections()[1].rows,"月读").status[1].callback()
    assert(not Host.isEnabled("moonflow_lookup") and refreshes==3)
    Overlay.push,Row.widget,Row.choice,Button.new=push,widget,choice,new
    Kit.sections.reader,saved.selection_button_places=reader_config,old_places
end)

check("native and legacy book openings share one full frame and strip-only progress",function()
    local Reader,RD,Host,Hit="apps/reader/readerui","apps/reader/modules/readerrolling","reader.engine_progress","online.hitokoto"
    local stored={package.loaded[Reader],package.loaded[RD],package.loaded[Host],package.loaded[Hit]}
    local modal="ui/widget/infomessage"
    local oldInfo=package.loaded[modal]
    local UI=require("ui/uimanager")
    local shown,first,updates,fallback,quote_calls,native_progress
    local oldShow,oldClose,oldForce,oldTick=UI.show,UI.close,UI.forceRePaint,UI.nextTick
    local oldBroadcast=UI.broadcastEvent
    local screen=Device.screen
    local oldbb,oldRefresh=screen.bb,screen.refreshFast
    local oldPartial,oldColor,oldDither=screen.refreshPartial,screen.isColorEnabled,screen.hw_dithering
    local Time=package.loaded["ui/time"]
    local savedOpen=saved.loading_screen
    local original=package.preload["moonflow_home.loading"]
    local oldOpen=package.loaded["desktop.open"]
    local oldLoading=package.loaded["moonflow_home.loading"]
    local oldOverlap=package.loaded["ui/widget/overlapgroup"]
    if KOREADER_ROOT then
        package.loaded["ui/widget/overlapgroup"]=assert(loadfile(KOREADER_ROOT.."/ui/widget/overlapgroup.lua"))()
    end
    local Text=require("ui.themes.widgets.text")
    local oldLine,oldBox=Text.line,Text.box
    local labels={}
    Text.line=function(role,value,opts)
        labels[value]=opts or {}
        return oldLine(role,value,opts)
    end
    Text.box=function(role,value,width,opts)
        labels[value]=opts or {}
        return oldBox(role,value,width,opts)
    end
    local Paths=require("utils.paths")
    local oldCoverPath=Paths.coverPath
    local cover_path=TEST_SETTINGS.."/opening-cover.png"
    local cover_file=assert(io.open(cover_path,"wb"))
    cover_file:write(string.rep("c",280*1024));cover_file:close()
    local has_cover,ready,cover_rect
    Paths.coverPath=function(file,source)
        assert((file=="book.epub" or file=="book-id") and source=="local")
        return has_cover and cover_path or cover_path..".missing"
    end
    local Image=require("ui.themes.widgets.image")
    local oldImage=Image.widget
    Image.widget=function(opts)
        assert(opts.src==cover_path and opts.style==(Theme.current().raised or Theme.current().image))
        ready=opts.on_ready
        return require("ui.themes.widgets.box"):new{width=opts.width,height=opts.height,style={},{
            getSize=function()return {w=opts.width,h=opts.height}end,
            paintTo=function(_,_,x,y)cover_rect={x=x,y=y,w=opts.width,h=opts.height}end,
        }}
    end
    package.preload["moonflow_home.loading"]=nil
    local Loading=assert(loadfile(PLUGIN_ROOT.."/moonflow_home/loading.lua"))()
    package.loaded["moonflow_home.loading"]=Loading
    package.preload["moonflow_home.loading"]=original
    package.loaded[Hit]={stable=function()
        quote_calls=quote_calls+1;return {text="缓存一言",source="月读"}
    end}
    local enabled=true
    local pending,full_region
    local function paint()
        assert(shown.covers_fullscreen)
        first=Kit.canvas()
        shown:paintTo(first,0,0)
        assert(shown.panel_x and shown.panel_y and not shown.paint_failed and #first.ops>0)
        local bg=first.ops[1]
        assert(bg.x==0 and bg.y==0 and bg.w==screen:getWidth() and bg.h==screen:getHeight())
        if full_region then assert(full_region.w==bg.w and full_region.h==bg.h)end
    end
    UI.show=function(_,widget,_,region)
        shown=widget
        full_region=region
        if widget.onShow then widget:onShow()end
    end
    UI.close=function(_,widget)
        assert(widget==shown)
        if widget.onCloseWidget then widget:onCloseWidget()end
        shown=nil
    end
    local function exercise(legacy)
        if not legacy and not package.searchpath(Host,package.path)then return false end
        UI.broadcastEvent=function()end
        local R,Rolling={},{}
        quote_calls=quote_calls or 0
        local previous_quotes=quote_calls
        updates,fallback,native_progress,labels={},0,0,{}
        local now=0
        local cover_refreshes,metadata_refreshes=0,0
        has_cover=not legacy
        screen.isColorEnabled=function()return not legacy end
        screen.hw_dithering=true
        package.loaded["ui/time"]={now=function()return now end,ms=function(n)return n end,s=function(n)return n*1000 end}
        screen.refreshFast=function(_,x,y,w,h)
            assert(not (cover_rect and cover_rect.x==x and cover_rect.y==y and cover_rect.w==w and cover_rect.h==h),
                "cover must not use the progress waveform")
            if h>Theme.px(20)then
                metadata_refreshes=metadata_refreshes+1
            else updates[#updates+1]={x=x,y=y,w=w,h=h} end
        end
        screen.refreshPartial=function(_,x,y,w,h,dither)
            assert(cover_rect and cover_rect.x==x and cover_rect.y==y and cover_rect.w==w and cover_rect.h==h and dither)
            cover_refreshes=cover_refreshes+1
        end
        screen.bb=Kit.canvas()
        package.loaded[Reader],package.loaded[RD]=R,Rolling
        function Rolling:showEngineProgress()native_progress=native_progress+1 end
        local rolling=setmetatable({ui={document={file="book.epub"}}},{__index=Rolling})
        local function progress()
            for _,step in ipairs{.04,.12,.15,.10,.28}do
                now=now+600
                rolling:showEngineProgress(step)
            end
        end
        local function native()fallback=fallback+1;return {}end
        function R:showReader(seamless)
            UI:broadcastEvent{handler="onShowingReader"}
            return self:showReaderCoroutine("book.epub",nil,seamless)
        end
        if not legacy then
            local H=assert(loadfile(package.searchpath(Host,package.path)))()
            H.opening_name="月读书名"
            package.loaded[Host]={patchOpen=function()error("wrong Moon progress module")end}
            local function info(_,opts)
                opts.onShow=function()fallback=fallback+1 end
                return opts
            end
            package.loaded[modal]={new=info}
            local originalFalse=G_reader_settings.isFalse
            G_reader_settings.isFalse=function()return false end
            UI.forceRePaint=function()if shown and shown.covers_fullscreen then paint()else fallback=fallback+1 end end
            UI.nextTick=function(_,fn)pending=fn end
            function R:doShowReader()
                if not shown or not shown.covers_fullscreen then return end
                for _,step in ipairs{.04,.12,.15,.10,.28}do
                    now=now+600;rolling:showEngineProgress(step)
                end
            end
            Loading.install(function()return enabled end)
            package.loaded[Host]=H
            H.patchOpen()
            package.loaded["desktop.open"]={book=function(_,_,done)done(true)end}
            Loading.observeLibrary()
            package.loaded["desktop.open"].book(nil,{stable_id="book-id",source_id="local",
                title="月读书名",authors="月读作者"})
            local function open(seamless)
                R:showReader(seamless)
                if enabled and not seamless then
                    assert(ready and cover_rect)
                    ready()
                end
                pending()
            end
            open()
            assert(shown==nil and #updates==2 and cover_refreshes==1)
            assert(labels["缓存一言"].transparent and labels["“"].face)
            assert(labels["月读书名"] and labels["月读作者"])
            ready()
            assert(cover_refreshes==1,"closed load screen must not repaint the cover")
            for _,r in ipairs(updates)do assert(r.w*r.h<first:getWidth()*first:getHeight()/100)end
            enabled=false;open();enabled=true
            open(true)
            assert(fallback==2 and #updates==2)
            shown=nil
            G_reader_settings.isFalse=originalFalse
            UI.forceRePaint,UI.nextTick=oldForce,oldTick
            return true
        else
            package.loaded[Host]={}
            local Info={new=native}
            package.loaded[modal]=Info
            function R:doShowReader()
                Loading.fillMetadata("different.epub",{title="别的书"})
                Loading.fillMetadata("book.epub",{title="原始元数据书名",authors={"甲","乙"}})
                progress()
            end
            function R:showReaderCoroutine(_,_,seamless)
                local page=Info:new{timeout=0,invisible=seamless}
                if page.covers_fullscreen then UI:show(page);paint();self:doShowReader()end
            end
            Loading.install(function()return enabled end)
        end
        R:showReader()
        assert(shown==nil and #updates==2)
        assert(metadata_refreshes==1 and labels["原始元数据书名"] and labels["甲 · 乙"])
        assert(not labels["国\n国"],"opening height must reuse the real title's line metrics")
        assert(not labels["别的书"] and labels["缓存一言"].transparent and labels["“"].face)
        assert((quote_calls or 0)==math.max(1,previous_quotes))
        for _,r in ipairs(updates)do assert(r.w*r.h<first:getWidth()*first:getHeight()/100)end
        enabled=false;R:showReader();enabled=true
        R:showReader(true)
        assert(fallback==2 and #updates==2)
        if legacy then rolling:showEngineProgress(.4);assert(native_progress==1)end
    end
    if exercise(false)then assert(quote_calls==1)end
    exercise(true)
    assert(quote_calls==1)
    UI.show,UI.close,UI.broadcastEvent=oldShow,oldClose,oldBroadcast
    screen.bb,screen.refreshFast=oldbb,oldRefresh
    screen.refreshPartial,screen.isColorEnabled,screen.hw_dithering=oldPartial,oldColor,oldDither
    package.loaded[Reader],package.loaded[RD],package.loaded[Host],package.loaded[Hit]=unpack(stored,1,4)
    package.loaded[modal],package.loaded["ui/time"]=oldInfo,Time
    Paths.coverPath,Image.widget=oldCoverPath,oldImage
    package.loaded["desktop.open"]=oldOpen
    package.loaded["moonflow_home.loading"]=oldLoading
    package.loaded["ui/widget/overlapgroup"]=oldOverlap
    Text.line,Text.box=oldLine,oldBox
    os.remove(cover_path)
    saved.loading_screen=savedOpen
end)
