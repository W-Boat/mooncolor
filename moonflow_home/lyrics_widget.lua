local Base=require("desktop.pages.home.base")
local Theme=require("ui.themes")
local Lyrics=require("moonflow_home.lyrics")
local M=setmetatable({id="ext.moonflow.lyrics",label="正在播放 · InkLyrics",icon="music_note",category="daily"},Base)
M.__index=M
local live=setmetatable({},{__mode="k"})
local messages={unset="点按设置 InkLyrics 电脑地址",connecting="正在连接电脑…",offline="电脑端暂不可达",
    idle="等待电脑播放音乐",loading="正在获取歌词…",metadata="这首歌暂无同步歌词"}

function M:heightRange()
    return {height=Theme.px(110)}
end

function M:showSettings()
    Lyrics.settings()
end

function M:createWidget()
    local Text=require("ui.themes.widgets.text")
    local Icon=require("ui.themes.widgets.icon")
    local VG=require("ui/widget/verticalgroup")
    local Span=require("ui/widget/verticalspan")
    local Tap=require("ui.themes.widgets.tap")
    local Center=require("ui/widget/container/centercontainer")
    local Geom=require("ui/geometry")
    local ThemeState=Theme.current()
    local state=self.lyrics_state or {status=Lyrics.config()=="" and "unset" or "connecting"}
    local w,h=self.opts.width,self.opts.height
    local padding=math.min(Theme.px(12),math.floor(w/8))
    local content=math.max(1,w-2*padding)
    local group=VG:new{align="center"}
    local remaining=h
    local function add(widget,gap)
        local height=widget:getSize().h
        if height+gap>remaining then widget:free();return end
        if gap>0 then group[#group+1]=Span:new{width=gap} end
        group[#group+1]=widget
        remaining=remaining-height-gap
    end
    local title=state.title and state.title~="" and state.title or "InkLyrics"
    if content >= Theme.px(42) and h >= Theme.px(22) then
        add(Icon.label{name=state.playing and "play_arrow" or "music_note",text=title,size=16,
            color=Theme.color(ThemeState.color.ink),max_width=content-Theme.px(20),font_size=ThemeState.font.caption},0)
    end
    local line=state.status=="lyrics" and state.line or messages[state.status]
    if content >= Theme.px(24) and line and line~="" then
        local size=Theme.px(ThemeState.font.body)
        local gap=Theme.px(3)
        local lyric=state.status=="lyrics" and remaining>=size*3 and
            Text.box("body",line,content,{bold=true,align="center",max_lines=2,transparent=true})
            or Text.line("body",line,{width=content,bold=true})
        if lyric:getSize().h+gap>remaining then
            lyric:free()
            lyric=Text.line("body",line,{width=content,bold=true})
        end
        add(lyric,gap)
    end
    if content >= Theme.px(24) and state.status=="lyrics" and state.translation and state.translation~="" then
        add(Text.line("caption",state.translation,{width=content}),Theme.px(3))
    end
    if content >= Theme.px(24) and (state.artist or state.album) then
        local artist=state.artist or ""
        local album=state.album or ""
        local meta=artist~="" and album~="" and artist.." · "..album or artist..album
        if meta~="" then add(Text.line("caption",meta,{width=content,color=ThemeState.color.muted}),Theme.px(4))end
    end
    local area=Center:new{dimen=Geom:new{w=w,h=h},group}
    return Tap.wrap(area,function()
        if Lyrics.config()=="" then self:showSettings() else self:connect() end
    end,function()self:showSettings()end)
end

function M:connect()
    if not self.active then return end
    local address=Lyrics.config()
    if address~=self.lyrics_address then self.lyrics_state=nil end
    self.lyrics_address=address
    Lyrics.subscribe(self,address,function(state)
        if state.status=="connecting" and self.lyrics_state and self.lyrics_state.title then return end
        if Lyrics.same(self.lyrics_state,state) then return end
        self.lyrics_state=state
        self:refresh()
    end)
end

function M:onActivate()
    live[self]=true
    self:connect()
end

function M:onDeactivate()
    live[self]=nil
    Lyrics.unsubscribe(self)
end

function M.reconnect()
    for widget in pairs(live) do widget:connect() end
end

return M
