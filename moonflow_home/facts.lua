-- Deferred read-only Moon facts. A visible component asks once; paint never asks.
local M={cache={},revision=0,last=nil,flights={}}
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
function M.invalidate()
    M.cache={}
    for _,flight in pairs(M.flights)do flight.dirty=true end
end
function M.blank()
    local now=os.date("*t")
    local daily,annual=M.goals()
    return {period=require("moonflow_home.vendor.phrases").period(now.hour),weekday=now.wday,
        weekday_name=require("moonflow_home.vendor.datenames").weekdayFull()[now.wday],month=now.month,day=now.day,
        daily_goal_secs=daily,goal=annual,stats_fresh=false,
        user_name=require("moonflow_home.vendor.settings").userName(),critter_id=require("moonflow_home.vendor.settings").pick()}
end
function M.cached(ctx)
    local source=ctx.source or(ctx.desktop and ctx.desktop.source)
    local key=tostring(source and source.id)
    local entry=M.cache[key]
    return entry and entry.day==os.date("%Y-%m-%d")and entry.facts or nil
end
local function read(ctx,alive,callback)
    local UI=require("ui/uimanager")
    local revision=M.revision
    local function live()return alive()and revision==M.revision end
    local defer=UI.tickAfterNext or UI.nextTick
    local function tick(fn)defer(UI,function()if live()then fn()end end)end
    local scope,source_key,daily,stats,memo,scope_key
    tick(function()
        local ok,err=pcall(function()
            scope=scopeOf(ctx);source_key=tostring((ctx.source or(ctx.desktop and ctx.desktop.source)or{}).id)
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
                local days={};for _,r in ipairs(daily)do
                    if r.ymd and r.ymd<=day and(tonumber(r.seconds)or 0)>0 then days[r.ymd]=tonumber(r.seconds)end
                end
                f.today_secs=days[day]or 0
                local dates={};for date in pairs(days)do dates[#dates+1]=date end;table.sort(dates)
                local longest,run,prev=0,0,nil
                local Mood=require("moonflow_home.vendor.mood")
                for _,date in ipairs(dates)do
                    run=prev and Mood.daysBetween(prev,date)==1 and run+1 or 1
                    longest=math.max(longest,run);prev=date
                end
                local cursor=days[day]and day or os.date("%Y-%m-%d",os.time{year=now.year,month=now.month,day=now.day-1,hour=12})
                local streak=0
                while days[cursor]do
                    streak=streak+1
                    local y,m,d=cursor:match("^(%d+)-(%d+)-(%d+)$")
                    cursor=os.date("%Y-%m-%d",os.time{year=tonumber(y),month=tonumber(m),day=tonumber(d)-1,hour=12})
                end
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
                tick(function()
                    local readable,book=pcall(function()
                        return require("moonflow_home.vendor.book").current(os.time(),ctx)
                    end)
                    if readable then facts.book=book end
                    facts.stats_fresh=true
                    local count=0;for _ in pairs(M.cache)do count=count+1 end
                    if not M.cache[source_key]and count>=4 then M.cache={}end
                    M.cache[source_key]={day=os.date("%Y-%m-%d"),facts=facts};M.last=facts
                    callback(facts)
                end)
            end)
        end)
    end)
end
function M.load(ctx,alive,callback)
    local source=ctx.source or(ctx.desktop and ctx.desktop.source)
    local key=tostring(source and source.id)
    local flight=M.flights[key]
    if flight then flight.waiters[#flight.waiters+1]={alive=alive,callback=callback};return end
    flight={waiters={{alive=alive,callback=callback}}};M.flights[key]=flight
    local function anyAlive()
        for _,w in ipairs(flight.waiters)do if w.alive()then return true end end
        M.flights[key]=nil;return false
    end
    local function complete(facts,err)
        if flight.dirty and anyAlive()then
            flight.dirty=false;M.cache[key]=nil;read(ctx,anyAlive,complete);return
        end
        M.flights[key]=nil
        for _,w in ipairs(flight.waiters)do if w.alive()then w.callback(facts,err)end end
    end
    read(ctx,anyAlive,complete)
end
return M
