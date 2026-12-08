check("compact selection keeps native actions, selection and the disabled path",function()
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
    local Menu={}
    function Menu.orderedFactories()
        local entries={}
        for _,id in ipairs(ids)do
            entries[#entries+1]={index=id,factory=function()
                item_calls=item_calls+1
                return {text=id,callback=function()called=id end,hold_callback=function()called="hold "..id end}
            end}
        end
        return entries
    end
    package.loaded[name]=Menu
    local highlight={_book_popup_patched=true,selected_text={text="测试"}}
    function highlight:onShowHighlightMenu(index)
        local buttons={{}}
        for _,item in ipairs(Menu.orderedFactories(self))do buttons[1][#buttons[1]+1]=item.factory(self,index)end
        self.highlight_dialog=Dialog:new{buttons=buttons,anchor=function()end}
        return true
    end
    require("moonflow_home.selection_menu").attach(highlight,function()return compact end)
    assert(highlight:onShowHighlightMenu()and item_calls==7)
    local main=highlight.highlight_dialog
    assert(#main.buttons[1]==5 and main.buttons[1][1].text=="02_highlight"and main.buttons[1][4].text=="06_dictionary")
    main.buttons[1][5].callback()
    local sub=Kit.shown[#Kit.shown]
    -- The Moon test kits expose the stack entry either directly or as .widget.
    sub=sub.widget or sub
    assert(sub.buttons[1][1].text=="01_select"and sub.buttons[2][1].text=="moonflow_style_preset")
    sub.buttons[1][2].hold_callback()
    assert(called=="hold 07_translate" and highlight.highlight_dialog==main and highlight.selected_text.text=="测试")
    compact=false;highlight:onShowHighlightMenu();assert(#highlight.highlight_dialog.buttons[1]==7)
    package.loaded[name],package.loaded[dialogName]=host,oldDialog
end)

check("native and legacy book openings share one full frame and strip-only progress",function()
    local Reader,RD,Host,Hit="apps/reader/readerui","apps/reader/modules/readerrolling","reader.engine_progress","online.hitokoto"
    local stored={package.loaded[Reader],package.loaded[RD],package.loaded[Host],package.loaded[Hit]}
    local modal="ui/widget/infomessage"
    local oldInfo=package.loaded[modal]
    local UI=require("ui/uimanager")
    local shown,first,updates,fallback,quote_calls,native_progress
    local oldShow,oldClose=UI.show,UI.close
    local screen=Device.screen
    local oldbb,oldRefresh=screen.bb,screen.refreshFast
    local Time=package.loaded["ui/time"]
    local savedOpen=saved.loading_screen
    local original=package.preload["moonflow_home.loading"]
    package.preload["moonflow_home.loading"]=nil
    local Loading=require("moonflow_home.loading")
    package.preload["moonflow_home.loading"]=original
    package.loaded[Hit]={stable=function()
        quote_calls=quote_calls+1;return {text="缓存一言",source="月读"}
    end}
    local enabled=true
    local function paint()
        assert(shown.covers_fullscreen)
        first=Kit.canvas()
        shown:paintTo(first,0,0)
        assert(shown.panel_x and shown.panel_y and not shown.paint_failed and #first.ops>0)
    end
    UI.show=function(_,widget)
        shown=widget
        if widget.onShow then widget:onShow()end
    end
    UI.close=function(_,widget)
        assert(widget==shown)
        widget:onCloseWidget();shown=nil
    end
    local function exercise(legacy)
        local R,Rolling={},{}
        local Dialog=require("ui.themes.widgets.progress_dialog")
        local oldNew=Dialog.new
        quote_calls,updates,fallback,native_progress=0,{},0,0
        local now=0
        package.loaded["ui/time"]={now=function()return now end,ms=function(n)return n end}
        screen.refreshFast=function(_,x,y,w,h)updates[#updates+1]={x=x,y=y,w=w,h=h}end
        screen.bb=Kit.canvas()
        package.loaded[Reader],package.loaded[RD]=R,Rolling
        function Rolling:showEngineProgress()native_progress=native_progress+1 end
        local rolling=setmetatable({ui={document={file="book.epub"}}},{__index=Rolling})
        local function progress()
            for _,step in ipairs{.04,.12,.15,.10,.28}do
                now=now+600
                if legacy then rolling:showEngineProgress(step)
                else
                    shown:set(nil,100*step)
                    shown[1]:paintTo(screen.bb,shown.panel_x,shown.panel_y)
                    local dimen=shown[1].dimen
                    if dimen then screen:refreshFast(dimen.x,dimen.y,dimen.w,dimen.h)end
                end
            end
        end
        local function native()fallback=fallback+1;return {}end
        if not legacy then
            local H={opening_name="月读书名"}
            function H.patchOpen()
                if R._book_open_patched then return end
                R._book_open_patched=true
                function R:showReaderCoroutine(_,_,seamless)
                    if seamless then return native()end
                    local page=Dialog:new{title=H.opening_name,dismissable=false}
                    if page.covers_fullscreen then page:show();paint();progress();page:close()end
                end
            end
            package.loaded[Host]=H
            Dialog.new=native
            Loading.install(function()return enabled end)
            H.patchOpen()
        else
            package.loaded[Host]={}
            local Info={new=native}
            package.loaded[modal]=Info
            function R:doShowReader()progress()end
            function R:showReaderCoroutine(_,_,seamless)
                local page=Info:new{timeout=0,invisible=seamless}
                if page.covers_fullscreen then UI:show(page);paint();self:doShowReader()end
            end
            Loading.install(function()return enabled end)
        end
        R:showReaderCoroutine("book.epub")
        assert(shown==nil and #updates==2)
        for _,r in ipairs(updates)do assert(r.w*r.h<first:getWidth()*first:getHeight()/100)end
        enabled=false;R:showReaderCoroutine("book.epub");enabled=true
        R:showReaderCoroutine("book.epub",nil,true)
        assert(fallback==2 and #updates==2)
        if legacy then rolling:showEngineProgress(.4);assert(native_progress==1)end
        Dialog.new=oldNew
    end
    exercise(false);assert(quote_calls==1)
    exercise(true)
    UI.show,UI.close=oldShow,oldClose
    screen.bb,screen.refreshFast=oldbb,oldRefresh
    package.loaded[Reader],package.loaded[RD],package.loaded[Host],package.loaded[Hit]=unpack(stored,1,4)
    package.loaded[modal],package.loaded["ui/time"]=oldInfo,Time
    saved.loading_screen=savedOpen
end)
