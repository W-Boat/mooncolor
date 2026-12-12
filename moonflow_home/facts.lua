-- Deferred read-only Moon facts. A visible component asks once; paint never asks.
local M={cache={},flights={}}
function M.goals()
    local O=require("moonflow_home.options")
    local annual=O.get("critter_annual_goal")
    if O.get("critter_moon_goal")then
        local ok,goals=pcall(require("utils.settings").get,"desktop.pages.insight")
        if ok and goals and tonumber(goals.year_goal_books)then annual=tonumber(goals.year_goal_books)end
    end
    return O.get("critter_goal")*60,annual
end
local function scopeOf(ctx)
    local source=ctx.source or(ctx.desktop and ctx.desktop.source)
    if not source then return nil end
    return require("book.catalog").libraryScope(source.id)
end
local function keyOf(scope)
    return type(scope)=="table"and table.concat(scope,"\0")or tostring(scope)
end
local function sourceKey(ctx)
    local source=ctx.source or(ctx.desktop and ctx.desktop.source)
    return tostring(source and source.id)
end
function M.invalidate(ctx,shelf_only)
    local key=ctx and sourceKey(ctx)
    for id,entry in pairs(M.cache)do
        if not key or key==id then
            if shelf_only then entry.book_stale=true else M.cache[id]=nil end
        end
    end
    for id,flight in pairs(M.flights)do
        if not key or key==id then
            if shelf_only then flight.shelf_dirty=true else flight.dirty=true end
        end
    end
end
function M.blank()
    local now=os.date("*t")
    local daily,annual=M.goals()
    local DateNames=require("moonflow_home.vendor.datenames")
    return {period=DateNames.period(now.hour),weekday=now.wday,
        weekday_name=DateNames.weekdayFull()[now.wday],month=now.month,day=now.day,
        daily_goal_secs=daily,goal=annual,stats_fresh=false,
        user_name=require("moonflow_home.vendor.settings").userName(),critter_id=require("moonflow_home.vendor.settings").pick()}
end
local function entryFor(ctx)
    local entry=M.cache[sourceKey(ctx)]
    return entry and entry.day==os.date("%Y-%m-%d")and entry or nil
end
function M.cached(ctx,allow_stale_book)
    local entry=entryFor(ctx)
    return entry and (allow_stale_book or not entry.book_stale) and entry.facts or nil
end
function M.cachedBook(ctx)
    local entry=entryFor(ctx)
    if entry and not entry.book_stale and entry.book_loaded then return entry.book,true end
end
local function read(ctx,alive,callback)
    local UI=require("ui/uimanager")
    local defer=UI.tickAfterNext or UI.nextTick
    local function tick(fn)defer(UI,function()if alive()then fn()end end)end
    local source_key=sourceKey(ctx)
    local function readBook(facts)
        tick(function()
            local readable,book=pcall(function()
                local current=require("moonflow_home.library").current(ctx)
                facts.book=require("moonflow_home.vendor.book").fromBook(current,os.time())
                return current
            end)
            facts.stats_fresh=true
            local count=0;for _ in pairs(M.cache)do count=count+1 end
            if not M.cache[source_key]and count>=4 then M.cache={}end
            M.cache[source_key]={day=os.date("%Y-%m-%d"),facts=facts,book=readable and book or nil,book_loaded=readable}
            callback(facts)
        end)
    end
    local cached=entryFor(ctx)
    if cached then
        if not cached.book_stale then tick(function()callback(cached.facts)end);return end
        local facts={}
        for key,value in pairs(cached.facts)do facts[key]=value end
        readBook(facts)
        return
    end
    local scope,daily,stats,memo,scope_key
    tick(function()
        local ok,err=pcall(function()
            scope=scopeOf(ctx)
            stats=require("book.stats_db")
            -- Reuse Moon's own already-collected table. Full history is needed
            -- for the exact longest streak; only this opt-in component requests it.
            memo=ctx.stats_memo
            scope_key=keyOf(scope)
            daily=memo and memo.scope_key==scope_key and memo.daily or nil
            if not daily then
                daily=scope and stats.dailyBySource(scope)or{}
                if memo and scope and (not memo.scope_key or memo.scope_key==scope_key)then
                    memo.scope_key,memo.daily=scope_key,daily
                end
            end
        end)
        if not ok then callback(nil,tostring(err));return end
        tick(function()
            local ok,facts=pcall(function()
                local f=M.blank();local day=os.date("%Y-%m-%d");local now=os.date("*t")
                local longest,run,prev,prev_day=0,0,nil,nil
                f.today_secs=0
                for _,r in ipairs(daily)do
                    -- Moon returns one row per day in ascending order.
                    local date,seconds=r.ymd,tonumber(r.seconds)or 0
                    if date and date<=day and seconds>0 then
                        local y,m,d=date:match("^(%d+)-(%d+)-(%d+)$")
                        local noon=os.time{year=tonumber(y),month=tonumber(m),day=tonumber(d),hour=12}
                        local gap=prev and noon-prev
                        run=gap and gap>43200 and gap<129600 and run+1 or 1
                        longest=math.max(longest,run)
                        prev,prev_day=noon,date
                        if date==day then f.today_secs=seconds end
                    end
                end
                local yesterday=os.date("%Y-%m-%d",os.time{year=now.year,month=now.month,day=now.day-1,hour=12})
                local streak=(prev_day==day or prev_day==yesterday) and run or 0
                f.streak,f.longest_streak=streak,longest
                local midnight=os.time{year=now.year,month=now.month,day=now.day,hour=0}
                local tomorrow=os.time{year=now.year,month=now.month,day=now.day+1,hour=0}
                if scope and stats.periodSummary then f.today_pages=stats.periodSummary(scope,midnight,tomorrow).pages
                elseif not scope then f.today_pages=0 end
                return f
            end)
            if not ok then callback(nil,tostring(facts));return end
            tick(function()
                local ok,err=pcall(function()
                    local year=os.date("*t").year
                    if memo and memo.scope_key==scope_key and memo.finished_year_for==year then
                        facts.books_year=memo.finished_year
                    elseif scope and stats.finishedCountSince then
                        facts.books_year=stats.finishedCountSince(scope,os.time{year=year,month=1,day=1,hour=0})
                        if memo and memo.scope_key==scope_key then
                            memo.finished_year_for,memo.finished_year=year,facts.books_year
                        end
                    elseif not scope then facts.books_year=0 end
                end)
                if not ok then callback(nil,tostring(err));return end
                readBook(facts)
            end)
        end)
    end)
end
function M.load(ctx,alive,callback)
    local key=sourceKey(ctx)
    local flight=M.flights[key]
    if flight then flight.waiters[#flight.waiters+1]={alive=alive,callback=callback};return end
    flight={waiters={{alive=alive,callback=callback}}};M.flights[key]=flight
    local function anyAlive()
        for _,w in ipairs(flight.waiters)do if w.alive()then return true end end
        M.flights[key]=nil;return false
    end
    local function complete(facts,err)
        if flight.dirty and anyAlive()then
            flight.dirty,flight.shelf_dirty=false,false;M.cache[key]=nil;read(ctx,anyAlive,complete);return
        end
        if flight.shelf_dirty and facts and anyAlive()then
            flight.shelf_dirty=false;M.cache[key].book_stale=true;read(ctx,anyAlive,complete);return
        end
        M.flights[key]=nil
        for _,w in ipairs(flight.waiters)do if w.alive()then w.callback(facts,err)end end
    end
    read(ctx,anyAlive,complete)
end
return M
