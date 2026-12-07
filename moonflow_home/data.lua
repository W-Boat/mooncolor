-- Read-only compatibility boundary for Moon's statistics; never runs in paint.
local M={}
function M.range(weeks,now)
    local d=os.date("*t",now or os.time())
    local today=os.time{year=d.year,month=d.month,day=d.day,hour=12}
    local start=os.time{year=d.year,month=d.month,day=d.day-(d.wday+5)%7-(weeks-1)*7,hour=0}
    local finish=os.time{year=d.year,month=d.month,day=d.day+1,hour=0}
    return start,finish,today
end
function M.collect(ctx,weeks,hours)
    local source=ctx.source or(ctx.desktop and ctx.desktop.source)
    local day=os.date("%Y-%m-%d")
    local key=tostring(source and source.id)..":"..day..":"..weeks..":"..tostring(hours)
    ctx.moonflow_memo=ctx.moonflow_memo or{}
    if ctx.moonflow_memo[key]then return ctx.moonflow_memo[key]end
    local start,finish,today=M.range(weeks)
    local result={daily={},hours={},weekdays={},total=0,today_secs=0,start=start,finish=finish,today=today,day=day}
    for i=1,7 do result.weekdays[i]={};for h=1,24 do result.weekdays[i][h]=0 end end
    for h=1,24 do result.hours[h]=0 end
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
    local out={data.day,tostring(data.total),data.error or ""}
    local keys={};for k in pairs(data.daily)do keys[#keys+1]=k end;table.sort(keys)
    for _,k in ipairs(keys)do out[#out+1]=k..":"..data.daily[k]end
    for _,row in ipairs(data.weekdays)do for _,n in ipairs(row)do out[#out+1]=tostring(n)end end
    return table.concat(out,"|")
end
return M
