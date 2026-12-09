-- A different opening view on the same Moon/KOReader lifecycle.
local M={}
local _=require("moonflow_home.l10n")
local function closeOnReaderExit(Reader,close)
    for _,method in ipairs{"showFileManager","unlockDocumentWithPassword"}do
        local original=Reader[method]
        if type(original)=="function"then
            Reader[method]=function(self,...)
                close()
                return original(self,...)
            end
        end
    end
end

local function clean(value)
    if type(value)=="table"then
        local names={}
        for _,part in ipairs(value)do if type(part)=="string"then names[#names+1]=part end end
        value=table.concat(names," · ")
    end
    if type(value)~="string"then return nil end
    value=value:match("^%s*(.-)%s*$")
    if value~=""then return value end
end

local function fileTitle(file)
    local name=file:match("([^/\\]+)$")or file
    return (name:gsub("%.[^.]+$",""))
end

local function metadata(file,title)
    local book,cover
    local Paths=require("utils.paths")
    local lfs=require("libs/libkoreader-lfs")
    local function localCover(path)
        if type(path)~="string" or path:find("://",1,true)then return end
        if lfs.attributes(path,"mode")=="file" then return path end
    end
    if type(title)=="table" then
        book=title
        if book.stable_id and book.source_id and Paths and Paths.coverPath then
            cover=localCover(Paths.coverPath(book.stable_id,book.source_id))
        end
        title=book.title
    end
    book=book or {}
    if not cover then
        local path=book.cover_url or book.cover
        local Download=package.loaded["ui.themes.widgets.image.download"]
        cover=localCover(path)or (path and Download and Download.cached and localCover(Download.cached(path)))
    end
    if not cover and not book.source_id and Paths.coverPath then
        cover=localCover(Paths.coverPath(file,"local"))
    end
    return clean(title)or clean(book.title)or fileTitle(file),clean(book.authors or book.author),cover
end

local quote_day,quotation
local function dailyQuote()
    local day=os.date("%Y-%j")
    if day~=quote_day then
        local ok,quote=pcall(function()
            local Hitokoto=package.loaded["online.hitokoto"]
            if not Hitokoto then return end
            if Hitokoto.stable then return Hitokoto.stable()end
            return (Hitokoto.current and Hitokoto:current())or Hitokoto.fallback()
        end)
        if ok and type(quote)=="table"then quotation=quote;quote_day=day end
    end
    if quote_day==day then return quotation end
    return {text=_("读书破万卷，下笔如有神。"),source=_("杜甫")}
end

local function make(file,title)
    local UI=require("ui/uimanager")
    local Theme=require("ui.themes")
    local Geom=require("ui/geometry")
    local Box=require("ui.themes.widgets.box")
    local Text=require("ui.themes.widgets.text")
    local Center=require("ui/widget/container/centercontainer")
    local Group=require("ui/widget/verticalgroup")
    local Span=require("ui/widget/verticalspan")
    local Modal=require("ui.themes.widgets.modal")
    local Progress=require("ui.themes.widgets.progress")
    local page=Modal:new{covers_fullscreen=true,close_on_tap=false,dismissable=false,swipe_dismiss="off"}
    page._moonflow_opening=true
    local screen=page.dimen
    local colors=page.theme.color
    local theme=page.theme
    local gap=math.max(2,math.min(Theme.px(theme.space.sm),math.floor(screen.h/32)))
    local padding=math.min(Theme.px(theme.space.lg),math.floor(screen.w/12))
    local max_width=Modal.dialogWidth and Modal.dialogWidth() or screen.w
    local width=math.max(1,math.min(max_width,math.floor(screen.w*.86))-2*padding)
    local content=Group:new{align="center"}
    local shown,cover_widget=false,nil
    local function add(widget,space)
        if #content>0 then content[#content+1]=Span:new{width=space or gap}end
        content[#content+1]=widget
    end
    local ok,name,author,file_cover=pcall(metadata,file,title)
    if not ok then name,author,file_cover=clean(title)or fileTitle(file),nil,nil end
    if file_cover then
        local cover_h=math.max(1,math.min(Theme.px(180),math.floor(screen.h*.24)))
        local cover_w=math.max(1,math.min(width,math.floor(cover_h*.72)))
        local Device=require("device")
        local Image=require("ui.themes.widgets.image")
        cover_widget=Image.widget{src=file_cover,width=cover_w,height=cover_h,stretch=true,
            fallback=name,
            style=theme.raised or theme.image,on_ready=function()
                -- Moon decodes covers on the next tick. Opening the book can
                -- immediately block the next normal repaint.
                local rect=cover_widget and cover_widget.dimen
                if not (shown and page.panel_x and rect and Device.screen.bb)then return end
                if pcall(cover_widget.paintTo,cover_widget,Device.screen.bb,rect.x,rect.y)then
                    Device.screen:refreshFast(rect.x,rect.y,rect.w,rect.h)
                end
            end}
        add(cover_widget)
    end
    add(Text.box("title",name,width,{align="center",max_lines=2,color=colors.ink}))
    if author then add(Text.line("caption",author,{width=width,color=colors.muted}),math.floor(gap/2))end
    if not cover_widget then
        local quote=dailyQuote()
        local line=quote and clean(quote.text)
        if line then
            add(Text.box("body",line,width,{align="center",max_lines=3,color=colors.muted}),gap*2)
            local source=clean(quote.source)
            if source then add(Text.line("caption",source,{width=width,color=colors.muted}),math.floor(gap/2))end
        end
    end
    add(Text.line("caption",_("正在打开书籍"),{width=width,color=colors.muted}),gap*2)
    local bar=Progress:new{width=width}
    add(bar)
    local surface=Box:new{style=theme.dialog,keep_bg=true,padding=padding,width=width+2*padding,content}
    local panel=Box:new{style={bg=colors.page},keep_bg=true,width=screen.w,height=screen.h,
        Center:new{dimen=Geom:new{w=screen.w,h=screen.h},surface}}
    local percent=0
    -- Native Moon's engine updates only dialog[1]. Give it the real progress
    -- widget there, while the modal continues to own the full first frame.
    local strip={}
    function strip:paintTo(bb,x,y)
        self.dimen=nil
        if not shown or not x or not page.progress_dirty then return end
        page.progress_dirty=false
        if pcall(bar.paintTo,bar,bb,x,y)then self.dimen=bar.dimen end
    end
    page[1]=strip
    local function fullPaint(self,bb,x,y)
        self.dimen.x,self.dimen.y=x,y
        panel:paintTo(bb,x,y)
        self.panel_x,self.panel_y=bar.dimen.x,bar.dimen.y
        self.progress_dirty=false
    end
    function page:paintTo(bb,x,y)
        if shown and not self.paint_failed then
            local ok,err=pcall(fullPaint,self,bb,x,y)
            if not ok then
                self.paint_failed=true
                require("logger").warn("moonflow opening paint",err)
            end
        end
    end
    function page:set(_,value)
        if type(value)~="number"then return end
        local step=math.min(100,math.floor(value/10)*10)
        if step<=percent then return end
        percent=step
        bar:setPercent(step)
        self.progress_dirty=true
    end
    function page:getVisibleArea()return self.dimen end
    function page:onTapModal()return true end
    function page:onShow()shown=true end
    function page:show()
        if not require("ui.exit_windows").exiting then UI:show(self,"ui",screen)end
    end
    function page:close()
        if shown then UI:close(self)end
    end
    function page:onCloseWidget()
        shown=false
        if panel then panel:free();panel=nil end
    end
    -- Rotation while opening is handled by the reader's first frame.
    function page:relayout()end
    -- Modal can query its children for focus/size even with no action rows.
    function strip:getSize()return page.dimen end
    function strip:handleEvent()end
    function strip:free()end
    return page
end

local function scopeFactory(class,selected,factory,open,...)
    local old=class.new
    class.new=function(self,opts)
        if selected(opts)then
            class.new=old
            local ok,page=pcall(factory)
            if ok then return page end
            require("logger").warn("moonflow opening view",page)
        end
        return old(self,opts)
    end
    local result={pcall(open,...)}
    class.new=old
    if not result[1]then error(result[2],0)end
    return unpack(result,2)
end

local modern_hooks=setmetatable({},{__mode="k"})
local function attachModern(Reader,enabled)
    local open=Reader.showReaderCoroutine
    if type(open)~="function" or open==modern_hooks[Reader]then return end
    local function close()
        local page=Reader._book_open_dialog
        if page and page._moonflow_opening then
            Reader._book_open_dialog=nil
            page:close()
        end
    end
    local function wrapped(self,file,provider,seamless)
        local book=M.opening_book
        M.opening_book=nil
        if seamless or not enabled()then return open(self,file,provider,seamless)end
        local UI=require("ui/uimanager")
        local show=UI.show
        local host=package.loaded["reader.engine_progress"]
        local title=host and host.opening_name
        if book and (not title or title==book.title) then title=book end
        function UI:show(widget,...)
            -- Moon assigns this slot before showing the dialog.
            if widget and Reader._book_open_dialog==widget then
                UI.show=show
                local ok,page=pcall(make,file,title)
                if ok then
                    Reader._book_open_dialog=page
                    if widget.free then widget:free()end
                    return page:show()
                end
                require("logger").warn("moonflow opening view",page)
            end
            return show(self,widget,...)
        end
        local result={pcall(open,self,file,provider,seamless)}
        UI.show=show
        if not result[1]then close();error(result[2],0)end
        return unpack(result,2)
    end
    Reader.showReaderCoroutine=wrapped
    modern_hooks[Reader]=wrapped
    if not Reader._moonflow_open_exit then
        closeOnReaderExit(Reader,close)
        Reader._moonflow_open_exit=true
    end
end

local legacy_hooks=setmetatable({},{__mode="k"})
local function attachLegacy(Reader,enabled)
    local open=Reader.showReaderCoroutine
    if type(open)~="function" or legacy_hooks[Reader]==open then return end
    local Info=require("ui/widget/infomessage")
    local Rolling=require("apps/reader/modules/readerrolling")
    local screen=require("device").screen
    local time=require("ui/time")
    local view,path,next_update
    local function close()
        local old=view
        view,path,next_update=nil,nil,nil
        if old then old:close()end
    end
    local progress=Rolling.showEngineProgress
    function Reader:showReaderCoroutine(file,provider,seamless)
        close()
        if seamless or not enabled()then return open(self,file,provider,seamless)end
        local result={pcall(scopeFactory,Info,function(opts)return opts and opts.timeout==0 and not opts.invisible end,
            function()
                local book=M.opening_book
                M.opening_book=nil
                view=make(file,book);path=file;return view
            end,open,self,file,provider,seamless)}
        if not result[1]then close();error(result[2],0)end
        return unpack(result,2)
    end
    legacy_hooks[Reader]=Reader.showReaderCoroutine
    function Rolling:showEngineProgress(fraction)
        if not(view and self.ui and self.ui.document and self.ui.document.file==path)then return progress(self,fraction)end
        if fraction==nil then next_update=nil;return end
        if G_reader_settings and G_reader_settings.isFalse and G_reader_settings:isFalse("cre_show_progress")then return end
        local now=time.now()
        if next_update and now<next_update then return end
        next_update=now+time.ms(500)
        view:set(nil,fraction*100)
        local strip=view[1]
        strip:paintTo(screen.bb,view.panel_x,view.panel_y)
        local rect=strip.dimen
        if rect then screen:refreshFast(rect.x,rect.y,rect.w,rect.h)end
    end
    closeOnReaderExit(Reader,close)
    local doShow=Reader.doShowReader
    if type(doShow)=="function"then
        function Reader:doShowReader(...)
            if not view then return doShow(self,...)end
            local result={pcall(doShow,self,...)}
            close()
            if not result[1]then error(result[2],0)end
            return unpack(result,2)
        end
    end
end

function M.install(enabled)
    local function attach()
        local Reader=package.loaded["apps/reader/readerui"]
        if not Reader then return end
        if Reader._book_open_patched then attachModern(Reader,enabled)
        else attachLegacy(Reader,enabled)end
    end
    local UI=require("ui/uimanager")
    local broadcast=UI.broadcastEvent
    if type(broadcast)~="function"then return false end
    -- Moon can replace ReaderUI's opening coroutine on its first book.
    -- ShowingReader is sent after that replacement and before it is invoked.
    function UI:broadcastEvent(event)
        if event.handler=="onShowingReader" and enabled()then
            local ok,err=pcall(attach)
            if not ok then require("logger").warn("moonflow opening hook",err)end
        end
        return broadcast(self,event)
    end
    return true
end

function M.observeLibrary()
    local DesktopOpen=package.loaded["desktop.open"]
    if not DesktopOpen or DesktopOpen._moonflow_metadata or type(DesktopOpen.book)~="function"then return end
    DesktopOpen._moonflow_metadata=true
    local open=DesktopOpen.book
    function DesktopOpen.book(plugin,book,...)
        M.opening_book=book
        return open(plugin,book,...)
    end
end

return M
