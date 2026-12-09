local M={}
local _=require("moonflow_home.l10n")
local MAX_BYTES=64*1024*1024
local DISCOVERY_PORT=18926

local function toast(text)
    require("ui.themes.widgets.toast"):new{text=text}:show()
end

local function address(value)
    if type(value)~="string" or not value:match(":%d+%s*$")then return end
    return require("moonflow_home.lyrics").address(value)
end

local function discover()
    local socket=require("socket")
    local udp=assert(socket.udp())
    local ok,sessions=pcall(function()
        assert(udp:setoption("broadcast",true))
        assert(udp:sendto("MOONFLOW_SIGIL_DISCOVER/1","255.255.255.255",DISCOVERY_PORT))
        local deadline=socket.gettime()+1.15
        local seen,found={},{}
        while #found<12 do
            local left=deadline-socket.gettime()
            if left<=0 then break end
            udp:settimeout(left)
            local message,ip,port=udp:receivefrom(128)
            if not message then break end
            local endpoint=port==DISCOVERY_PORT and message:match("^MOONFLOW_SIGIL/1:(%d+)$")
            local host=endpoint and address(ip..":"..endpoint)
            if host and not seen[host]then
                found[#found+1]=host
                seen[host]=true
            end
        end
        table.sort(found)
        return found
    end)
    udp:close()
    if not ok then error(sessions,0)end
    return sessions
end

local function filename(raw)
    local Text=require("utils.text")
    if type(raw)~="string" or #raw>2048 then return "Sigil.epub"end
    local title=raw:gsub("%%(%x%x)",function(hex)return string.char(tonumber(hex,16))end)
    if not Text.isValidUtf8(title)then return "Sigil.epub"end
    title=Text.truncateUtf8(title:gsub('[%c/\\:*?"<>|]',' '),50):gsub("^[%s.]+",""):gsub("[%s.]+$","")
    return title~="" and title..".epub"or "Sigil.epub"
end

local function validate(path)
    local reader=require("ffi/archiver").Reader:new()
    local ok,result=pcall(function()
        assert(reader:open(path),reader.err)
        local names,count,total={},0,0
        for entry in reader:iterate()do
            local name,size=entry.path,tonumber(entry.size)or 0
            count,total=count+1,total+size
            assert(count<=12000 and size>=0 and total<=256*1024*1024,"EPUB 超出读取范围")
            assert(name:sub(1,1)~="/" and not name:find("[\\:]") and not ("/"..name.."/"):find("/../",1,true),
                "EPUB 含无效路径")
            if entry.mode=="file"then
                assert(not names[name],"EPUB 条目重复")
                names[name]=size
            else
                assert(entry.mode=="directory"or entry.mode=="dir","EPUB 含非普通文件条目")
            end
        end
        assert(not reader.err and names.mimetype==20 and names["META-INF/container.xml"]
            and names["META-INF/container.xml"]<=65536,"无效 EPUB")
        assert(reader:extractToMemory("mimetype")=="application/epub+zip","无效 EPUB")
        local xml=reader:extractToMemory("META-INF/container.xml")or ""
        local opf=xml:match([[full%-path%s*=%s*"([^"]+)"]])or xml:match([[full%-path%s*=%s*'([^']+)']])
        if opf then opf=require("utils.text").xmlDecode(opf)end
        assert(opf and names[opf] and names[opf]>0,"EPUB 缺少书籍清单")
        return true
    end)
    reader:close()
    return ok and result or false
end

local function finish(run)
    if M.active~=run then return end
    M.active=nil
    if run.temp then os.remove(run.temp);os.remove(run.temp..".part")end
    run.dialog:close()
    return true
end

local function abort(run)
    if M.active~=run then return end
    M.active=nil
    if run.job then run.job.cancel(run.job)end
    if run.temp then os.remove(run.temp);os.remove(run.temp..".part")end
end

function M.cancel()
    local run=M.active
    if not run then return end
    abort(run)
    run.dialog:close()
end

local function begin(title,text)
    if M.active then return end
    local run={}
    local Dialog=require("ui.themes.widgets.progress_dialog")
    run.dialog=Dialog:new{title=title,text=text,on_cancel=function()abort(run)end,
        close_callback=function()abort(run)end}
    M.active=run
    run.dialog:show()
    return run
end

-- Moon's HTTP request may complete before returning its handle.
local function stage(run,start,complete)
    if M.active~=run then return end
    local synchronous=false
    local ok,job=pcall(start,function(...)
        synchronous=true
        if M.active~=run then return end
        run.job=nil
        local ok,err=pcall(complete,...)
        if not ok then
            require("logger").warn("moonflow sigil",err)
            if finish(run)then toast(_("连接 Sigil 失败"))end
        end
    end)
    if not ok and not synchronous then
        if finish(run)then toast(_("连接 Sigil 失败"))end
    elseif not synchronous and M.active==run then
        run.job=job
    end
end

local function download(desktop,host,code)
    if M.active then return end
    local source=require("source.registry").resolve("local")
    if not source or not source.importBookAsync or (source.configured and not source:configured())then
        return toast(_("请先配置月读本地书库"))
    end
    local Paths=require("utils.paths")
    local dir=Paths.cacheDir().."/moonflow-sigil"
    if not Paths.ensureDir(dir)then return toast(_("无法创建导入缓存"))end
    local temp=dir.."/incoming.epub"
    if Paths.tmpname then
        local ok,path=pcall(Paths.tmpname,".epub")
        if ok and type(path)=="string" and path~=""then temp=path end
    end
    local HTTP=require("http.request")
    local run=begin(_("连接 Sigil"),_("正在接收 EPUB…"))
    if not run then return end
    run.temp=temp
    local function fail(message)
        if finish(run)then toast(message)end
    end
    local function import(name)
        run.dialog:set(_("正在导入月读书库…"),100)
        stage(run,function(done)
            return source:importBookAsync(run.temp,name,done)
        end,function(ok,_err,path)
            if not ok or type(path)~="string"then return fail(_("月读导入失败"))end
            local book=require("book.books_db").get("local",path)
            if not finish(run)then return end
            if desktop.closed or require("ui.exit_windows").exiting then return end
            if desktop.onEvent then desktop:onEvent("shelf_changed")end
            local ui=desktop.moonflow_reader
            local Reader=package.loaded["apps/reader/readerui"]
            if ui then
                if not (Reader and Reader.instance==ui and ui.document and book and source.openBookAsync)then
                    return toast(_("已导入月读书库"))
                end
                local document=ui.document
                source:openBookAsync({source_id="local",stable_id=path,book=book,source=source},nil,function(file,err)
                    if file and Reader.instance==ui and ui.document==document then ui:switchDocument(file)
                    elseif not file then toast(err or _("已导入月读书库"))end
                end)
            elseif book and desktop.plugin then
                require("desktop.open").book(desktop.plugin,book)
            else
                toast(_("已导入月读书库"))
            end
        end)
    end
    local last=-1
    stage(run,function(done)
        return HTTP.download({url="http://"..host.."/epub",timeout=60,connect_timeout=4,proxy="",
            headers={["X-Moonflow-Code"]=code,Connection="close",Accept="application/epub+zip"},
            on_progress=function(bytes,total)
                if bytes>MAX_BYTES or total and total>MAX_BYTES then
                    M.cancel()
                    toast(_("Sigil 快照超过 64 MiB"))
                    return
                end
                local step=total and total>0 and math.floor(bytes*20/total)*5 or 0
                if step>last then last=step;run.dialog:set(_("正在接收 EPUB…"),step)end
            end,
        },run.temp,done)
    end,function(ok,_err,res)
        if res and tonumber(res.code)==403 then return fail(_("配对码错误或会话暂时锁定"))end
        local size=require("libs/libkoreader-lfs").attributes(run.temp,"size")
        if not (ok and res and tonumber(res.code)==200 and size and size>0 and size<=MAX_BYTES)then
            return fail(_("无法接收 Sigil 快照"))
        end
        local name=filename(HTTP.header(res,"X-Moonflow-Title"))
        run.dialog:set(_("正在检查 EPUB…"),100)
        stage(run,function(done)
            return require("workers.job").run(function()return validate(run.temp)end,
                {name="moonflow.sigil.verify",kind="light",timeout=20,on_done=done,on_failed=function()done(false)end})
        end,function(valid)
            if valid then import(name)else fail(_("收到的文件不是可导入的 EPUB"))end
        end)
    end)
end

local function pair(desktop,host)
    require("ui.themes.widgets.input"):new{title=_("Sigil 配对码"),ok_text=_("导入并打开"),
        fields={{text="",hint=_("Sigil 显示的 8 位数字"),input_type="number"}},
        validate=function(code)
            if type(code)=="string" and #code==8 and code:match("^%d+$")then return true end
            toast(_("请输入 8 位配对码"))
            return false
        end,
        callback=function(code)download(desktop,host,code)end,
    }:show()
end

local function manual(desktop)
    require("ui.themes.widgets.input"):new{title=_("Sigil 会话地址"),ok_text=_("连接"),
        fields={{text="",hint="192.168.1.20:端口"}},
        validate=function(value)
            if address(value)then return true end
            toast(_("请输入 Sigil 显示的局域网地址及端口"))
            return false
        end,
        callback=function(value)pair(desktop,address(value))end,
    }:show()
end

function M.open(desktop)
    if M.active or not desktop or desktop.closed then return end
    if not require("ui/network/manager"):isConnected()then return toast(_("请先连接 Wi-Fi"))end
    require("ui.themes.widgets.sheet"):new{title=_("连接 Sigil"),items={
        {text=_("搜索局域网会话"),icon="wifi_find",callback=function()
            local run=begin(_("连接 Sigil"),_("正在搜索局域网会话…"))
            if not run then return end
            stage(run,function(done)
                return require("workers.job").run(discover,{name="moonflow.sigil.discovery",kind="light",
                    timeout=4,on_done=done,on_failed=function()done({})end})
            end,function(sessions)
                if not finish(run) or desktop.closed then return end
                local items={}
                for _,host in ipairs(sessions or {})do
                    local endpoint=host
                    items[#items+1]={text=host,icon="computer",callback=function()pair(desktop,endpoint)end}
                end
                items[#items+1]={text=_("手动输入地址"),icon="edit",callback=function()manual(desktop)end}
                require("ui.themes.widgets.list"):new{title=#items>1 and _("选择 Sigil 会话")or _("未发现 Sigil 会话"),
                    centered=true,items=items}:show()
            end)
        end},
        {text=_("手动输入地址"),icon="computer",callback=function()manual(desktop)end},
    }}:show()
end

return M
