check("InkLyrics bridge opens the native endpoints, coalesces duplicate updates, and stops when hidden",function()
    local Lyrics=require("moonflow_home.lyrics")
    local Widget=require("moonflow_home.lyrics_widget")
    local oldHttp,oldJson=package.loaded["http.request"],package.loaded.json
    local oldAddress=saved.lyrics_address
    assert(Lyrics.address(" 192.168.2.3 ")=="192.168.2.3:18923")
    assert(Lyrics.address("10.3.2.1:5678")=="10.3.2.1:5678")
    assert(not Lyrics.address("8.8.8.8") and not Lyrics.address("192.168.1.1/other") and not Lyrics.address("192.168.1.1:99999"))
    local raw={seq=7,has_session=true,has_lyrics=true,title="一封信",artist="歌手",album="唱片",
        playing=true,curr_line="正在唱的句子",curr_trans="同步译文"}
    package.loaded.json={decode=function(value)assert(value=="fixture");return raw end}
    local calls,cancelled={},0
    package.loaded["http.request"]={request=function(opts,done)
        assert(opts.proxy=="" and opts.connect_timeout==3)
        calls[#calls+1]={url=opts.url,done=done}
        return {cancel=function()cancelled=cancelled+1 end}
    end}
    local function respond(number)
        calls[number].done({code=200,body="fixture"})
    end
    saved.lyrics_address="192.168.2.3:18923"
    local widget=Widget:new()
    widget:build({desktop={}},{width=400,height=widget:heightRange().height}):paintTo(Kit.canvas(),0,0)
    widget:activate()
    assert(calls[1].url=="http://192.168.2.3:18923/state")
    respond(1)
    assert(widget.lyrics_state.line=="正在唱的句子")
    widget.slot:paintTo(Kit.canvas(),0,0)
    local before=#Kit.dirty
    Kit.scheduled[#Kit.scheduled].fn()
    assert(calls[2].url:match("/wait%?seq=7$"))
    raw.seq=8
    respond(2)
    assert(#Kit.dirty==before)
    local again=Kit.scheduled[#Kit.scheduled].fn
    again()
    assert(calls[3].url:match("/wait%?seq=8$"))
    widget:deactivate()
    assert(cancelled==1 and not widget.lyric_run)
    raw.curr_line="迟到的回调"
    respond(3);again()
    assert(#calls==3 and widget.lyrics_state.line=="正在唱的句子")
    widget:destroy()
    saved.lyrics_address=oldAddress
    package.loaded["http.request"],package.loaded.json=oldHttp,oldJson
end)
check("InkLyrics retries with capped backoff and falls back to now-playing metadata",function()
    local Lyrics=require("moonflow_home.lyrics")
    local oldHttp,oldJson=package.loaded["http.request"],package.loaded.json
    local calls=0
    package.loaded["http.request"]={request=function(_,done)calls=calls+1;done(nil,"offline")end}
    package.loaded.json={decode=function()return {seq=4,has_session=true,title="夜曲",playing=false,
        lyric_status="正在匹配歌词...",curr_line="不显示占位歌词"}end}
    local state,count,owner=nil,0,{}
    Lyrics.subscribe(owner,"10.0.0.2:18923",function(value)state=value;count=count+1 end)
    assert(state.status=="offline" and calls==1 and count==2)
    for _,seconds in ipairs{4,8,16,32,60,60}do
        local timer=Kit.scheduled[#Kit.scheduled]
        assert(timer.delay==seconds);timer.fn()
    end
    assert(count==2 and not owner.lyric_run.job)
    local song=Lyrics.decode("fixture")
    assert(song.status=="loading" and song.title=="夜曲" and song.line=="")
    assert(not Lyrics.decode(string.rep("a",16385)))
    Lyrics.unsubscribe(owner)
    package.loaded["http.request"],package.loaded.json=oldHttp,oldJson
end)
