-- Lifecycle observations only: no page-turn hooks, timers or hardware polling.
local M={}
function M.enabled()
    local companion=package.loaded["moonflow_home.companion"]
    if companion and next(companion.live)then return true end
    return require("moonflow_home.options").get("critter_panel")
end
local function summary(ui)
    local ds=ui and ui.doc_settings
    if not ds or not ds.readSetting then return nil end
    local value=ds:readSetting("summary")or{}
    return value.status
end
local function title(ui)
    local props=ui and ui.doc_props
    local name=props and props.title
    local plugin=ui and(ui.book or ui.moon)
    local identity=plugin and(plugin.identity or(plugin.session and plugin.session.identity))
    local book=identity and identity.book
    return book and book.title or name
end
local function identity(ui)
    local path=ui and ui.document and ui.document.file
    if not path then return nil end
    local ok,id=pcall(function()return require("book.store").identityFor(path)end)
    return ok and id or nil
end
function M.open(ui)
    if not M.enabled()then return end
    local now=os.time();M.current={at=now,paused=0,status=summary(ui),title=title(ui),ui=ui}
    local Session=package.loaded["reader.session"]
    M.current.snapshot=Session and Session.current()
    -- Moon has already resolved the path in ReaderReady, including misses for
    -- books opened outside its library. Only older hosts need a separate lookup.
    if Session then
        local snapshot=M.current.snapshot
        if snapshot and (not snapshot.ui or snapshot.ui==ui)then
            M.current.identity=snapshot.identity
        else
            M.current.snapshot=nil
        end
    else
        M.current.identity=identity(ui)
    end
    local id=M.current.identity
    if id and id.book then
        M.current.title=id.book.title or M.current.title
        if id.book.read_state==1 then M.current.status="complete"end
    end
    require("moonflow_home.store").afterPaint(function()
        local Challenge=require("moonflow_home.vendor.challenge")
        local state=Challenge.read(now)
        local next=Challenge.sessionStarted(state,now)
        if next and next~=state then Challenge.write(next)end
    end)
end
function M.pause()
    if M.current and not M.current.pause_at then M.current.pause_at=os.time()end
    local ai=package.loaded["moonflow_home.reading_ai"]
    if ai then ai.cancelVisible() end
    local window=package.loaded["moonflow_home.talk_window"];if window then window.close()end
end
function M.resume()
    local session=M.current
    if session and session.pause_at then session.paused=session.paused+os.time()-session.pause_at;session.pause_at=nil end
end
function M.close(ui)
    local session=M.current;M.current=nil
    if not session then return end
    if require("moonflow_home.options").get("critter_ai")then require("moonflow_home.reading_ai").capture(ui or session.ui,session.snapshot)end
    if session.pause_at then session.paused=session.paused+os.time()-session.pause_at end
    require("moonflow_home.store").afterPaint(function()
        local R=require("moonflow_home.vendor.reactions")
        local status=summary(ui or session.ui)
        local id=session.identity
        if id then
            local ok,book=pcall(function()return require("book.books_db").get(id.source_id,id.stable_id)end)
            if ok and book then
                if book.read_state==1 then status="complete"end
                session.title=book.title or session.title
            end
        end
        for _,r in ipairs(R.closeReactions(session,status,session.title or title(ui or session.ui),os.time()))do R.record(r.kind,r.data)end
    end)
    require("moonflow_home.facts").invalidate()
end
return M
