local Text = require("utils.text")
local M = {}
local SOURCE = "ext.moonflow"
local MAX_BODY = 16 * 1024

function M.address(value)
    if type(value) ~= "string" then return end
    value = Text.trim(value)
    if value == "" then return "" end
    local ip, port = value:match("^(%d+%.%d+%.%d+%.%d+):(%d+)$")
    if not ip then ip, port = value, "18923" end
    if #ip > 15 or #port > 5 then return end
    local a,b,c,d = ip:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
    if not d then return end
    a,b,c,d,port = tonumber(a),tonumber(b),tonumber(c),tonumber(d),tonumber(port)
    if a > 255 or b > 255 or c > 255 or d > 255 or port < 1 or port > 65535 then return end
    if not (a==10 or a==192 and b==168 or a==172 and b>=16 and b<=31 or a==169 and b==254) then return end
    return string.format("%d.%d.%d.%d:%d",a,b,c,d,port)
end

local function field(value,limit)
    if type(value) ~= "string" then return "" end
    value = Text.truncateUtf8(value,limit)
    if not Text.isValidUtf8(value) then return "" end
    return Text.trim(value:gsub("%c"," "):gsub(" +"," "))
end

function M.decode(body)
    if type(body)~="string" or #body > MAX_BODY then return end
    local ok, raw = pcall(require("json").decode,body)
    if not ok or type(raw) ~= "table" or type(raw.seq) ~= "number" or raw.seq < 0
        or raw.seq > 9007199254740991 or raw.seq % 1 ~= 0 or type(raw.has_session) ~= "boolean" then return end
    if not raw.has_session then return {seq=raw.seq,status="idle"} end
    local status = raw.has_lyrics==true and "lyrics"
        or raw.lyric_status=="正在匹配歌词..." and "loading" or "metadata"
    return {seq=raw.seq,status=status,title=field(raw.title,240),artist=field(raw.artist,180),album=field(raw.album,180),
        playing=raw.playing==true,line=status=="lyrics" and field(raw.curr_line,420) or "",
        translation=status=="lyrics" and field(raw.curr_trans,420) or ""}
end

local function request(address,seq,done)
    local url="http://"..address..(seq and ("/wait?seq="..string.format("%.0f",seq)) or "/state")
    local HTTP=require("http.request")
    return HTTP.request({url=url,timeout=seq and 17 or 5,connect_timeout=3,proxy="",
        headers={Connection="close",Accept="application/json"}}, function(response,err)
        local body=not err and response and response.code==200 and response.body
        done(type(body)=="string" and M.decode(body) or nil)
    end)
end

local fields={"title","artist","album","playing","line","translation"}
function M.same(old,new)
    if not old or old.status ~= new.status then return false end
    for _, key in ipairs(fields) do
        if old[key] ~= new[key] then return false end
    end
    return true
end

function M.unsubscribe(owner)
    local run = owner.lyric_run
    owner.lyric_run = nil
    if not run then return end
    if run.job then run.job:cancel() end
    require("ui/uimanager"):unschedule(run.poll)
end

function M.subscribe(owner,address,changed)
    M.unsubscribe(owner)
    address=M.address(address)
    if not address or address == "" then changed({status="unset"});return end
    local UI = require("ui/uimanager")
    local run = {delay=4}
    owner.lyric_run = run
    local function deliver(state)
        local old=run.last
        run.last=state
        if not M.same(old,state) then changed(state) end
    end
    function run.poll()
        if owner.lyric_run ~= run then return end
        local completed
        local function done(state)
            completed=true
            if owner.lyric_run ~= run then return end
            run.job=nil
            local delay
            if state then
                run.seq,run.delay=state.seq,4
                delay=state.status=="idle" and 2 or 1
                deliver(state)
            else
                run.seq=nil
                delay=run.delay
                run.delay=math.min(60,delay*2)
                deliver({status="offline"})
            end
            if owner.lyric_run==run then UI:scheduleIn(delay,run.poll) end
        end
        local ok,task=pcall(request,address,run.seq,done)
        if not ok and not completed then done() end
        if not completed and owner.lyric_run==run then run.job=task end
    end
    deliver({status="connecting"})
    UI:nextTick(run.poll)
end

function M.config()
    return M.address(require("utils.settings").getSource(SOURCE).lyrics_address) or ""
end

local function save(address,changed)
    if address==M.config() then return end
    local settings=require("utils.settings")
    settings.getSource(SOURCE).lyrics_address=address
    settings.saveSource(SOURCE)
    local widget=package.loaded["moonflow_home.lyrics_widget"]
    if widget then widget.reconnect() end
    if changed then changed() end
end

local function notice(text)
    require("ui.themes.widgets.toast"):new{text=text}:show()
end

local function discover()
    local socket=require("socket")
    local udp=assert(socket.udp())
    local ok,host=pcall(function()
        assert(udp:setoption("broadcast",true))
        assert(udp:settimeout(.95))
        assert(udp:sendto("INKLYRICS_DISCOVER","255.255.255.255",18924))
        local message,ip=udp:receivefrom(128)
        local port=message and message:match("^INKLYRICS_HERE:(%d+)%s*$")
        return port and M.address(ip..":"..port)
    end)
    udp:close()
    return ok and host or nil
end

function M.configure(changed,suggestion)
    require("ui.themes.widgets.input"):new{
        title="InkLyrics 电脑地址", ok_text="保存",
        fields={{text=suggestion or M.config(),hint="例如 192.168.1.20:18923，留空断开"}},
        validate=function(input)
            if M.address(input) then return true end
            notice("请输入电脑的局域网 IPv4 地址和可选端口")
            return false
        end,
        callback=function(input)
            local address=M.address(input)
            if address then save(address,changed)end
        end,
    }:show()
end

function M.find(changed)
    if M.discovery then return end
    if not require("ui/network/manager"):isConnected() then notice("请先连接 Wi-Fi");return end
    local Dialog=require("ui.themes.widgets.progress_dialog")
    local state={pending=true}
    local dialog
    local function cancel()
        if not state.pending then return end
        state.pending,M.discovery=false,nil
        if state.job then state.job:cancel()end
    end
    dialog=Dialog:new{title="查找 InkLyrics",text="正在搜索同一局域网的电脑…",close_callback=cancel,on_cancel=cancel}
    M.discovery=state
    dialog:show()
    local function done(address)
        if not state.pending then return end
        state.pending,M.discovery=false,nil
        dialog:close()
        if address then
            M.configure(changed,address)
        else
            notice("未找到 InkLyrics，可手动输入电脑地址")
        end
    end
    local ok,task=pcall(function()
        return require("workers.job").run(discover,{name="moonflow.inklyrics.discovery",kind="light",timeout=4,
            on_done=done,on_failed=function()done()end})
    end)
    if ok then state.job=task else done()end
end

function M.settings(changed)
    require("ui.themes.widgets.sheet"):new{title="InkLyrics 歌词",items={
        {text="查找局域网电脑",icon="wifi_find",callback=function()M.find(changed)end},
        {text="手动设置电脑地址",icon="computer",callback=function()M.configure(changed)end},
    }}:show()
end

return M
