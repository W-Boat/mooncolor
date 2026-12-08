-- Read-only compatibility boundary for Moon's statistics; never runs in paint.
local M={}
local HISTORY_WEEKS=26
local function atDay(d,offset,hour)
    return os.time{year=d.year,month=d.month,day=d.day+offset,hour=hour}
end
function M.range(weeks,now)
    local d=os.date("*t",now or os.time())
    local today=os.time{year=d.year,month=d.month,day=d.day,hour=12}
    local start=os.time{year=d.year,month=d.month,day=d.day-(d.wday+5)%7-(weeks-1)*7,hour=0}
    local finish=os.time{year=d.year,month=d.month,day=d.day+1,hour=0}
    return start,finish,today
end
local function empty(start,finish,today)
    local result={daily={},hours={},weekdays={},total=0,today_secs=0,start=start,finish=finish,today=today,
        day=os.date("%Y-%m-%d",today)}
    for i=1,7 do result.weekdays[i]={};for h=1,24 do result.weekdays[i][h]=0 end end
    for h=1,24 do result.hours[h]=0 end
    return result
end
function M.collect(ctx,weeks,hours)
    local source=ctx.source or(ctx.desktop and ctx.desktop.source)
    local day=os.date("%Y-%m-%d")
    local key=tostring(source and source.id)..":"..day..":"..weeks..":"..tostring(hours)
    ctx.moonflow_memo=ctx.moonflow_memo or{}
    if ctx.moonflow_memo[key]then return ctx.moonflow_memo[key]end
    local start,finish,today=M.range(weeks)
    local result=empty(start,finish,today)
    if source and source.id then
        local ok,err=pcall(function()
            local scope=require("book.catalog").libraryScope(source.id)
            local db=require("book.stats_db")
            assert(type(db.dailyBySource)=="function","请更新月读以读取统计")
            for _,r in ipairs(db.dailyBySource(scope,start,finish))do
                local n=math.max(0,tonumber(r.seconds)or 0)
                if type(r.ymd)=="string"and r.ymd<=day then
                    result.daily[r.ymd]=(result.daily[r.ymd]or 0)+n;result.total=result.total+n
                end
            end
            result.today_secs=result.daily[day]or 0
            if hours then
                assert(type(db.sessionRows)=="function","此月读版本不提供时段统计")
                M.splitSessions(db.sessionRows(scope,start),result,start,math.min(finish,os.time()))
            end
        end)
        if not ok then result.error="统计暂不可用："..tostring(err)end
    end
    ctx.moonflow_memo[key]=result
    return result
end

-- All-time access is reserved for the opened report. Use the host's aggregate
-- rows, including synced hours, and release the snapshot when the report closes.
function M.history(ctx,now)
    local snapshot={daily={},hours={},now=now or os.time()}
    local source=ctx.source or(ctx.desktop and ctx.desktop.source)
    if not source or not source.id then return snapshot end
    local ok,err=pcall(function()
        local scope=require("book.catalog").libraryScope(source.id)
        local db=require("book.stats_db")
        local key=type(scope)=="table"and table.concat(scope,"\0")or tostring(scope)
        local memo=ctx.stats_memo
        local rows=memo and memo.scope_key==key and memo.daily or db.dailyBySource(scope)
        local today=os.date("%Y-%m-%d",snapshot.now)
        for _,row in ipairs(rows)do
            if type(row.ymd)=="string"and row.ymd<=today then
                local seconds=math.max(0,tonumber(row.seconds)or 0)
                snapshot.daily[row.ymd]=(snapshot.daily[row.ymd]or 0)+seconds
                if seconds>0 and(not snapshot.oldest or row.ymd<snapshot.oldest)then snapshot.oldest=row.ymd end
            end
        end
        if db.hourlyBySource then
            snapshot.hours=db.hourlyBySource(scope)
            for date in pairs(snapshot.hours)do
                if date<=today and(not snapshot.oldest or date<snapshot.oldest)then snapshot.oldest=date end
            end
        else snapshot.hours_error=true end
    end)
    if not ok then
        require("logger").warn("moonflow reading history:",err)
        snapshot.error=true
    end
    return snapshot
end

function M.historyPage(snapshot,page)
    local d=os.date("*t",snapshot.now)
    local offset=-((d.wday+5)%7)-page*HISTORY_WEEKS*7
    local start_offset=offset-(HISTORY_WEEKS-1)*7
    local end_offset=page==0 and 0 or offset+6
    local result=empty(atDay(d,start_offset,0),atDay(d,end_offset+1,0),atDay(d,end_offset,12))
    result.error=snapshot.error
    result.hours_error=snapshot.hours_error
    for i=start_offset,end_offset do
        local date=os.date("%Y-%m-%d",atDay(d,i,12))
        local seconds=snapshot.daily[date]
        if seconds then result.daily[date]=seconds;result.total=result.total+seconds end
        local hours=snapshot.hours[date]
        if hours then
            local wd=(d.wday+i+5)%7+1
            for hour=1,24 do
                local n=hours[hour]or 0
                result.weekdays[wd][hour]=result.weekdays[wd][hour]+n
                result.hours[hour]=result.hours[hour]+n
            end
        end
    end
    result.has_older=snapshot.oldest~=nil and snapshot.oldest<os.date("%Y-%m-%d",result.start)
    return result
end
function M.splitSessions(rows,result,start,finish)
    for _,r in ipairs(rows)do
        local at=tonumber(r.start_time)or 0
        local duration=math.max(0,tonumber(r.duration)or 0)
        local stop=math.min(finish,at+duration);at=math.max(start,at)
        -- Split at actual local hour boundaries, including DST transitions.
        while at<stop do
            local d=os.date("*t",at)
            local step=math.min(stop-at,3600-d.min*60-d.sec)
            if step<=0 then break end
            local wd=(d.wday+5)%7+1;local hour=d.hour+1
            result.weekdays[wd][hour]=result.weekdays[wd][hour]+step
            result.hours[hour]=result.hours[hour]+step
            at=at+step
        end
    end
end
function M.invalidate(ctx)ctx.moonflow_memo=nil end
function M.signature(data)
    if data.signature then return data.signature end
    local out={data.day,tostring(data.total),data.error or ""}
    local keys={};for k in pairs(data.daily)do keys[#keys+1]=k end;table.sort(keys)
    for _,k in ipairs(keys)do out[#out+1]=k..":"..data.daily[k]end
    for _,row in ipairs(data.weekdays)do for _,n in ipairs(row)do out[#out+1]=tostring(n)end end
    data.signature=table.concat(out,"|")
    return data.signature
end
return M
