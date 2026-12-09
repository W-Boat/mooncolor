local Style=require("moonflow_home.reading_style")
local Role=require("moonflow_home.role_chat")
check("chapter styling keeps original text and DOM outside marked plain paragraphs",function()
    local html='<html><head><style>x</style></head><body><p>普通正文。</p><p>【聊天】甲：你好</p>'
        ..'<p>【系统提示】发现装备</p><p>“去吧。”</p><p id="a">原有排版</p>'
        ..'<pre><p>【系统提示】代码示例</p></pre><!-- <p>【系统提示】注释</p> -->'
        ..'<p>【系统提示】&lt;保留&gt;</p></body></html>'
    local marked,n=Style.transform(html,"marked")
    assert(n==3 and marked:find('border:',1,true))
    assert(marked:gsub(' style="[^"]+"','')==html)
    local quoted,m=Style.transform(html,"quotes")
    assert(m==4 and quoted:gsub(' style="[^"]+"','')==html)
    assert(Style.classify(" 　【弹幕】加油","marked")=="note")
    assert(not Style.classify("前文【系统提示】","quotes"))
    assert(not Style.classify("“你好”他说","quotes"))
end)
check("chapter variants reuse disk cache and respect Moon's existing variant",function()
    local folder=TEST_SETTINGS.."/story"
    host_mkdir(folder)
    local path=folder.."/1.html"
    local f=assert(io.open(path,"wb"));f:write("<html><body><p>【系统提示】完成</p></body></html>");f:close()
    local lfs=require("libs/libkoreader-lfs")
    local attr=lfs.attributes
    lfs.attributes=function(file,field)
        if field then return attr(file,field)end
        local fd=io.open(file,"rb");if not fd then return nil end
        local size=fd:seek("end");fd:close()
        return {mode="file",size=size,modification=1}
    end
    local target=assert(Style.generate(path,"marked"))
    assert(target~=path and Style.generate(path,"marked")==target)
    local paths=require("utils.paths")
    local extension=package.loaded["utils.extension"]
    local origin=paths.chapterOrigin
    paths.chapterOrigin=function(file)return file end
    local variants
    local native
    package.loaded["utils.extension"]={POINTS={["reader.chapter_variant"]=true,["note.chapter_variants"]=true},
        call=function()return native end,add=function(_,fn)variants=fn end}
    Style.attach(function(object,key,value)object[key]=value end)
    assert(paths.chapterOrigin(target)==path and variants({},path)[1]==target)
    local id={source_id="local",stable_id="story"}
    saved.reading_styles={["5:localstory"]="marked"}
    assert(package.loaded["utils.extension"].call("reader.chapter_variant",id,1,path)==target)
    native="moon-bilingual.html"
    assert(package.loaded["utils.extension"].call("reader.chapter_variant",id,1,path)==native)
    saved.reading_styles=nil
    paths.chapterOrigin=origin
    package.loaded["utils.extension"]=extension
    lfs.attributes=attr
end)
check("role chat sends only bounded read context and drops canceled replies",function()
    local mods={"reader.session","reader.context","ai","json","ui.themes.widgets.text_viewer","ui/network/manager"}
    local old={}
    for _,name in ipairs(mods)do old[name]=package.loaded[name]end
    local doc={}
    local ui={document=doc}
    local session={identity={source_id="local",stable_id="story",chapter_idx=3,book={title="示例书"}}}
    package.loaded["reader.session"]={current=function()return session end}
    package.loaded["reader.context"]={visibleText=function()return "当前页：道别。",9 end,
        priorText=function(_,page,limit)assert(page==9 and limit==1500);return "前文：初遇。"end}
    local material,callback,calls,cancelled= nil,nil,0,0
    package.loaded.json={encode=function(value)material=value;return "encoded"end}
    package.loaded["ui/network/manager"]={is_wifi_on=true}
    package.loaded.ai={isConfigured=function()return true end,
        priorSummaries=function(_,index,n)assert(index==3 and n==2);return "前章摘要"end,
        chat=function(messages,opts,cb)
            assert(opts.max_tokens==300 and #messages<=9)
            calls=calls+1;callback=cb;return {cancel=function()cancelled=cancelled+1 end}
        end}
    package.loaded["ui.themes.widgets.text_viewer"]={new=function(_,opts)
        return {show=function()end,close=function()opts.close_callback()end}
    end}
    Role.start(ui,{name="甲",aliases={"小甲"},description="未读结局"},"采访")
    local chat=assert(Role.active)
    assert(calls==0 and Role.ask(chat,"你怎么看？") and not Role.ask(chat,"重复"))
    assert(material.character=="甲" and not material.description and material.passages:find("初遇",1,true))
    callback("我记得那次初遇。")
    assert(#chat.turns==2)
    assert(Role.ask(chat,"后来你说了什么？"))
    Role.cancel(ui)
    callback("迟到结果")
    assert(cancelled==1 and not Role.active and #chat.turns==2)
    for _,name in ipairs(mods)do package.loaded[name]=old[name]end
end)
check("Bookends version gate and reversible Moon toolbar takeover",function()
    local B=require("moonflow_home.bookends")
    local O=require("moonflow_home.options")
    local old=package.loaded.pluginloader
    local original=G_reader_settings
    local restored,stopped=0,0
    local bars={stopClock=function()stopped=stopped+1 end,startClock=function()restored=restored+1 end,
        applyPreferences=function()end}
    local ui={document={},view={view_modules={book_bars=bars}}}
    local instance={enabled=true,ui=ui,buildMainMenu=function()return {}end,markDirty=function()end}
    local entry={name="bookends",version="5.30.0"}
    package.loaded.pluginloader={enabled_plugins={entry},getPluginInstance=function()return instance end}
    assert(not B.status(ui))
    entry.version="5.31.0"
    assert(B.status(ui)==instance)
    O.set("bookends_managed",true)
    B.sync(ui)
    assert(ui.view.view_modules.book_bars==nil and stopped==1)
    B.sync(ui)
    assert(stopped==1)
    instance.enabled=false
    B.sync(ui)
    assert(ui.view.view_modules.book_bars==bars and restored==1)
    O.set("bookends_managed",false)
    package.loaded.pluginloader=old
    G_reader_settings=original
end)
check("IME appearance is confined to Moon candidate strip and keeps original cells",function()
    local name="features.ime.strip"
    local previous=package.loaded[name]
    local O=require("moonflow_home.options")
    local Strip={}
    function Strip:new(opts)return setmetatable(opts,{__index=self})end
    function Strip:paintTo()end
    package.loaded[name]=Strip
    local Style=require("moonflow_home.ime_style")
    Style.install(function(object,key,value)object[key]=value end)
    assert(Strip:new{}.paintTo==Strip.paintTo)
    O.set("ime_clean_style","white")
    local word={role=1,w=48,callback=function()end,tw={
        getSize=function()return {w=20,h=10}end,paintTo=function()end,
    }}
    local strip=Strip:new{dimen={w=90,h=22},gap=1,cells={{w=20},word,{w=20}}}
    local bb=Kit.canvas()
    strip:paintTo(bb,0,0)
    assert(bb.ops[1].w==90 and word.dimen.x==21 and word.callback)
    O.set("ime_clean_style","native")
    package.loaded[name]=previous
end)
check("native preset manager opens from desktop with six usable preset previews",function()
    local overlayName="desktop.pages.setting.overlay"
    local oldOverlay=package.loaded[overlayName]
    local Row=require("ui.themes.widgets.row")
    local oldWidget=Row.widget
    local page,preview
    local oldPreview=Style.preview
    Row.widget=function(opts)return opts end
    package.loaded[overlayName]={push=function(_,spec)page=spec end}
    Style.preview=function(_,mode,sample)preview=mode;assert(Style.classify(sample:match("[^\n]+"),mode))end
    Style.open(nil,{})
    local sections=page.sections()
    assert(page.title=="正文样式"and #sections[2].rows==6)
    for _,row in ipairs(sections[2].rows)do
        row(600).callback()
        page.sections()[1].rows[1](600).callback()
        assert(preview)
    end
    Style.preview,Row.widget=oldPreview,oldWidget
    package.loaded[overlayName]=oldOverlay
end)
check("independent dialogue preset and book-only emphasis preserve unrelated styling",function()
    local input='<html><body><p>她说：“你好。”</p><p>“我们走吧。”</p><p>【系统】附近有人。</p></body></html>'
    local styled,count=Style.transform(input,"spoken")
    assert(count==3 and styled:find('#eef1f4',1,true) and styled:find('她说：<span class="moonflow-dialogue"',1,true))
    local original=styled:gsub(' style="[^"]+"',''):gsub(' data%-moonflow%-dialogue="1"','')
        :gsub('<span class="moonflow%-dialogue">',''):gsub('</span>','')
    assert(original==input)
    local chapter,applied=Style.transform(input,"spoken",nil,true)
    assert(applied==1 and chapter:find('data-moonflow-dialogue="1"',1,true) and not chapter:find("<span",1,true))
    local writes,applies,flushed={},0,0
    local base='body { line-height: 1.5; }'
    local ui={rolling={},document={},styletweak={enabled=true,book_style_tweak=base,book_style_tweak_enabled=true,
        updateCssText=function(_,apply)assert(apply);applies=applies+1 end},
        doc_settings={saveSetting=function(_,key,value)writes[key]=value end,flush=function()flushed=flushed+1 end}}
    local emphasis=require("moonflow_home.emphasis")
    assert(emphasis.set(ui,"amber") and not emphasis.set(ui,"amber"))
    assert(writes.book_style_tweak:find('p em',1,true) and writes.book_style_tweak:find(base,1,true))
    assert(emphasis.set(ui,"underline") and not writes.book_style_tweak:find("#f0e6c9",1,true))
    assert(emphasis.set(ui,"off") and writes.book_style_tweak==base and writes.book_style_tweak_enabled)
    assert(applies==3 and flushed==3)
end)
check("dialogue annotation preserves entities, nested markup and original punctuation",function()
    local wrapper=require("moonflow_home.dialogue_markup")
    local input='她说：&ldquo;<em>你好</em>&rdquo; <em title="«不可见»">「再见」</em> 与“未结束。'
    local output,n=wrapper.inline(input)
    assert(n==2 and output:find('title="«不可见»"',1,true))
    assert(output:gsub('<span class="moonflow%-dialogue"[^>]+>',''):gsub('</span>','')==input)
    local again,repeated=wrapper.inline(output)
    assert(again==output and repeated==0)
end)
check("native CSS details round trip and apply once while preserving other tweaks",function()
    local Detail=require("moonflow_home.typeset_detail")
    local original='body { color: black; }'
    local calls,apply={},0
    local ui={document={},doc_settings={saveSetting=function()end,flush=function()end},
        styletweak={enabled=true,book_style_tweak=original,book_style_tweak_enabled=true,
            updateCssText=function(_,now)calls[#calls+1]=now;if now then apply=apply+1 end end}}
    local options={heading="both",heading_width=3,heading_stroke="dashed",opening="double",ending="dots",
        quote_width=4,font='Noto Serif',ink="ink",paper="gray",face_style="both",initial="bold"}
    assert(Detail.set(ui,options) and not Detail.set(ui,options))
    local css=ui.styletweak.book_style_tweak
    assert(css:find('border-top:3px dashed #595959 !important;',1,true))
    assert(css:find('font-family:"Noto Serif"',1,true))
    assert(css:find('body > p:last-of-type',1,true))
    assert(Detail.current(ui).heading_width==3 and Detail.current(ui).font=='Noto Serif')
    assert(Detail.set(ui,{},true) and ui.styletweak.book_style_tweak==original and #calls==2 and apply==1)
    local bad=Detail.validate{font='";} body {display:none}',heading_width=6,heading="invalid"}
    assert(not next(bad))
end)
check("layout preset import bounds CRE values and ignores executable or arbitrary CSS fields",function()
    local P=require("moonflow_home.layout_presets")
    local json=package.loaded.json
    local payload
    package.loaded.json={encode=function(data)payload=data;return "fixture"end,
        decode=function(value)assert(value=="fixture");return payload end}
    local raw={name="书页",copt={font_size=24,font_base_weight=-.5,h_page_margins={22,25},t_page_margin=999,unknown=1},
        details={heading="top",font="Noto Serif"},css="body {display:none}"}
    local text=P.export(raw)
    local loaded=assert(P.import(text))
    assert(loaded.copt.font_base_weight==-.5 and loaded.copt.h_page_margins[2]==25 and not loaded.copt.t_page_margin)
    assert(not loaded.copt.unknown and not loaded.css and loaded.details.heading=="top")
    payload.version=2
    assert(not P.import("fixture"))
    package.loaded.json=json
end)
check("reader bar presets reuse Moon's setter and preserve the other bar",function()
    local P=require("moonflow_home.bar_presets")
    local oldLayout,oldBars=package.loaded["features.bars.layout"],package.loaded["features.bars"]
    local changes,synced={},{}
    package.loaded["features.bars.layout"]={set=function(which,slots) changes[which]=slots end}
    package.loaded["features.bars"]={syncTopMargin=function()synced.top=true end,syncBottomHeight=function()synced.bottom=true end}
    assert(P.apply(3,"bottom",{document={}}))
    assert(changes.bottom[3].id=="progress_bar" and changes.bottom[3].row=="down" and synced.bottom)
    assert(not changes.top and not synced.top and not P.apply(0,"both"))
    package.loaded["features.bars.layout"],package.loaded["features.bars"]=oldLayout,oldBars
end)
check("new book defaults use Moon preferences before the first render and respect already configured books",function()
    local L=require("moonflow_home.layout_presets")
    local savedDefault=saved.layout_default
    local oldPresets,oldPrefs=package.loaded["reader.presets"],package.loaded["reader.prefs"]
    local preset={name="测试预设",copt={font_size=26},details={heading="left"},parts={}}
    local data,writes={},0
    local doc={readSetting=function(_,key)return data[key]end,saveSetting=function(_,key,value)data[key]=value end}
    saved.layout_default=preset.name
    package.loaded["reader.presets"]={list=function()return {preset}end}
    package.loaded["reader.prefs"]={write=function(settings,values)
        writes=writes+1;settings:saveSetting("copt_font_size",values.copt.font_size)
    end}
    assert(L.seed(doc,{file="新书.epub"}) and writes==1 and data.copt_font_size==26)
    assert(data.book_style_tweak:find("border-left",1,true) and data.book_style_tweak_enabled)
    assert(not L.seed(doc,{file="新书.epub"}) and writes==1)
    data={doc_props={title="旧书"}}
    assert(not L.seed(doc,{file="旧书.epub"}) and writes==1)
    saved.layout_default=savedDefault
    package.loaded["reader.presets"],package.loaded["reader.prefs"]=oldPresets,oldPrefs
end)
check("whole-book presets use a single native reload with per-book typesetting rules",function()
    local P=require("moonflow_home.layout_presets")
    local oldPresets,oldFont,oldDetail=package.loaded["reader.presets"],package.loaded["ui.fonts.reader"],package.loaded["moonflow_home.typeset_detail"]
    local writes,reloads=0,0
    local ui={rolling={},document={},doc_settings={},styletweak={},
        reloadDocument=function()reloads=reloads+1 end,handleEvent=function()error("extra reflow")end}
    package.loaded["ui.fonts.reader"]={supports=function(owner)return owner==ui end}
    package.loaded["moonflow_home.typeset_detail"]={set=function(owner,details,defer,clear,typeset)
        assert(owner==ui and details.heading=="left" and defer and clear and typeset.leading=="wide")
        writes=writes+1
    end}
    package.loaded["reader.presets"]={list=function()return {}end,apply=function(owner,preset)
        assert(owner==ui and preset.copt.font_size==28 and not preset.parts.typeset and preset.parts.example==true)
        owner:reloadDocument()
        return true
    end}
    assert(P.apply(ui,{details={heading="left"},copt={font_size=28},parts={example=true,typeset={leading="wide"}}}))
    assert(writes==1 and reloads==1)
    package.loaded["reader.presets"],package.loaded["ui.fonts.reader"],package.loaded["moonflow_home.typeset_detail"]=oldPresets,oldFont,oldDetail
end)
check("AI preset validation, revision, literal matching and saved reuse", function()
    local Custom=require("moonflow_home.style_presets")
    local original,serial=saved.reading_style_presets,saved.reading_style_next_id
    saved.reading_style_presets=nil
    saved.reading_style_next_id=nil
    assert(not Custom.validate{title="<script>",layout="card",palette="blue",prefixes={},quotation=true})
    assert(not Custom.validate{title="引用",layout="url()",palette="blue",prefixes={},quotation=true})
    assert(not Custom.validate{title="引用",layout="card",palette="blue",prefixes={},quotation=false})
    local data={title="任务卡片",layout="card",palette="blue",prefixes={"[任务]"},quotation=false,
        css="display:none",html="<script>"}
    local record=assert(Custom.save(data))
    assert(record.id=="custom1" and record.revision==1 and record.css:find("#E9F0F6",1,true))
    assert(not saved.reading_style_presets[record.id].css and #Custom.list()==1)
    local html='<html><body><p><span>&#91;任务]</span> 去北门。</p><p>无标记段落。</p>'
        ..'<div title=" style=提示" style="margin: 0">[任务] 复核</div><p><i>普通内容</i></p></body></html>'
    local output,count=Style.transform(html,record.id,"无标记段落。")
    assert(count==3 and output:find('<span>&#91;任务]</span> 去北门。',1,true))
    assert(output:find('title=" style=提示" style="margin: 0; border:',1,true))
    assert(output:find('<p><i>普通内容</i></p>',1,true) and not output:find("display:none",1,true))
    data.palette="green"
    local edited=assert(Custom.save(data,record))
    assert(edited.id==record.id and edited.revision==2 and not Custom.save(data,record))
    assert(Custom.get(record.id).css:find("#E9F1EC",1,true))
    local renamed=assert(Custom.rename(edited,"新名称"))
    assert(renamed.revision==edited.revision and Custom.remove(renamed))
    assert(not Custom.get(renamed.id) and Custom.save(data).id=="custom2")
    saved.reading_style_presets,saved.reading_style_next_id=original,serial
end)
check("Moon selection AI preview saves an offline preset and reopens the chapter at the original location",function()
    local Custom=require("moonflow_home.style_presets")
    local modules={"reader.session","reader.context","reader.prefs","ai","json","ui.themes.widgets.input",
        "ui.themes.widgets.text_viewer","ui.themes.widgets.progress_dialog","utils.extension","book.store","docsettings"}
    local previous={}
    for _,name in ipairs(modules)do previous[name]=package.loaded[name]end
    local settings={saved.reading_styles,saved.reading_style_presets,saved.reading_style_anchors,saved.reading_style_next_id}
    saved.reading_styles,saved.reading_style_presets,saved.reading_style_anchors=nil,nil,nil
    saved.reading_style_next_id=nil
    local file=TEST_SETTINGS.."/1.html"
    local fd=assert(io.open(file,"wb"));fd:write('<html><body><p><strong>北门有守卫。</strong></p></body></html>');fd:close()
    local paths=require("utils.paths")
    local oldOrigin,oldAvailable=paths.chapterOrigin,Style.chapter_available
    paths.chapterOrigin=function(path)return path end
    local lfs=require("libs/libkoreader-lfs")
    local oldAttributes=lfs.attributes
    lfs.attributes=function(path,key)
        if key then return oldAttributes(path,key)end
        local f=io.open(path,"rb")
        if f then local size=f:seek("end");f:close();return {mode="file",size=size,modification=1}end
    end
    local hooks={}
    package.loaded["utils.extension"]={POINTS={['reader.chapter_variant']=true,['note.chapter_variants']=true,
        ['note.derived_dirs']=true,['highlight.buttons']=true},call=function()end,
        add=function(key,value)hooks[key]=value end}
    local snapshot={identity={source_id="local",stable_id="book",source={type="chapter"},chapter_idx=1}}
    package.loaded["reader.session"]={current=function()return snapshot end}
    package.loaded["reader.context"]={selection=function()return {paragraph="北门有守卫。"}end}
    package.loaded["reader.prefs"]={capture=function()end}
    package.loaded["book.store"]={touch=function()return true end}
    local position={}
    package.loaded.docsettings={open=function()return {saveSetting=function(_,key,value)position[key]=value end,flush=function()end}end}
    local input,waiting,preview,reply,payload,switched,closed,cancelled
    package.loaded["ui.themes.widgets.input"]={new=function(_,opts)input=opts;return {show=function()end}end}
    package.loaded["ui.themes.widgets.progress_dialog"]={new=function(_,opts)
        waiting=opts;return {show=function()end,close=function()opts.close_callback()end}
    end}
    package.loaded["ui.themes.widgets.text_viewer"]={setContent=function()end,new=function(_,opts)
        preview=opts;return {show=function()end,close=function()end}
    end}
    package.loaded.json={encode=function(data)payload=data;return "encoded"end}
    package.loaded.ai={isConfigured=function()return true end,jsonExtract=function(messages,opts,callback)
        assert(#messages==2 and opts.max_tokens==420)
        reply=callback
        return {cancel=function()cancelled=true end}
    end}
    local ui={document={file=file,getXPointer=function()return "/body/p[1]"end},
        rolling={getLastPercent=function()return .4 end},switchDocument=function(_,path)switched=path end}
    Style.attach(function(object,key,value)object[key]=value end)
    local factory=hooks["highlight.buttons"].factory
    local selection=factory{ui=ui,selected_text={text="北门"},onClose=function()closed=true end}
    assert(selection.show_in_highlight_dialog_func());selection.callback()
    assert(closed and input.validate(""));input.callback("")
    assert(payload.excerpt=="北门有守卫。" and payload.description=="")
    waiting.close_callback()
    local data={title="场景框",layout="card",palette="green",prefixes={"场景："},quotation=false}
    reply(data);assert(cancelled and not preview and #Custom.list()==0)
    selection.callback();input.callback("用绿色")
    reply(data)
    assert(preview.html:find(' style=',1,true) and #Custom.list()==0)
    preview.buttons[1].callback()
    assert(#Custom.list()==1 and saved.reading_styles["5:localbook"]=="custom1")
    assert(switched and switched~=file and position.last_xpointer=="/body/p[1]" and position.last_percent==.4)
    local styled=assert(io.open(switched,"rb"));local html=styled:read("*a");styled:close()
    assert(html:find(' style=',1,true) and html:find('<strong>北门有守卫。</strong>',1,true))
    assert(paths.chapterOrigin(switched)==file and hooks["note.derived_dirs"]:match("custom1$"))
    for _,name in ipairs(modules)do package.loaded[name]=previous[name]end
    saved.reading_styles,saved.reading_style_presets,saved.reading_style_anchors,saved.reading_style_next_id=unpack(settings,1,4)
    paths.chapterOrigin,Style.chapter_available,lfs.attributes=oldOrigin,oldAvailable,oldAttributes
end)
check("EPUB edition preserves resources, stores mimetype first, and writes only a derived file",function()
    local zip,fs,json=package.loaded["ffi/archiver"],package.loaded["utils.fs"],package.loaded.json
    local folder=TEST_SETTINGS.."/epub"
    host_mkdir(folder)
    local entries={{path="mimetype",mode="file",size=20},{path="OPS/story.xhtml",mode="file",size=60},
        {path="OPS/cover.png",mode="file",size=3}}
    local output,closed={},0
    package.loaded["ffi/archiver"]={
        Reader={new=function()return {
            open=function(_,path)assert(path=="original.epub");return true end,
            iterate=function()local i=0;return function()i=i+1;return entries[i]end end,
            extractToMemory=function(_,name)
                return name=="OPS/cover.png"and "PNG"or '<html><body><p class="story">【系统提示】钥匙</p></body></html>'
            end,close=function()closed=closed+1 end,
        }end},
        Writer={new=function()return {
            open=function(_,path,kind)
                assert(kind=="epub"and path==folder.."/book.epub.part")
                local f=assert(io.open(path,"wb"));f:write("archive");f:close();return true
            end,
            setZipCompression=function(_,value)output[#output+1]=value end,
            addFileFromMemory=function(_,key,value)output[#output+1]={key,value};return true end,
            close=function()closed=closed+1 end,
        }end},
    }
    local meta
    package.loaded.json={encode=function(value)meta=value;return "meta"end}
    package.loaded["utils.fs"]={write=function(path)assert(path==folder.."/meta.json");return true end}
    local result=require("moonflow_home.style_epub").build("original.epub",folder,"signature",function(html)
        return Style.transform(html,"system")
    end)
    assert(result.file==folder.."/book.epub"and result.count==1 and closed==2)
    assert(output[1]=="store"and output[2][1]=="mimetype"and output[3]=="deflate")
    assert(output[4][2]:find('class="story" style=',1,true)and output[5][2]=="PNG")
    assert(meta.origin=="original.epub"and meta.signature=="signature")
    package.loaded["ffi/archiver"],package.loaded["utils.fs"],package.loaded.json=zip,fs,json
end)
check("Moon IME themes style actual letter keys without touching native keyboard layouts", function()
    local stripModule, keyboardModule = "features.ime.strip", "ui/widget/virtualkeyboard"
    local oldStrip, oldKeyboard = package.loaded[stripModule], package.loaded[keyboardModule]
    local oldColor, oldColorEnabled = Device.hasColorScreen, Device.screen.isColorEnabled
    local oldTheme, oldFace = Theme.current, Theme.face
    local oldLightGray = BB.COLOR_LIGHT_GRAY
    local ffi=require("ffi")
    local Color=ffi.metatype("struct { unsigned char gray; }",{__eq=function(a,b)return a.gray==b.gray end})
    BB.COLOR_LIGHT_GRAY = Color(204)
    local O = require("moonflow_home.options")
    local oldStyle = O.get("ime_clean_style")
    local Strip, Keyboard = {}, {}
    local originalFace, themedFace, updatedFace = {orig_size=18}, {orig_size=18}, {orig_size=18}
    local Font=require("ui/font")
    local oldFontmap=Font.fontmap
    Font.fontmap={cfont="first"}
    local faceLookups=0
    function Strip:new(opts) return setmetatable(opts, {__index=self}) end
    function Strip:paintTo() end
    local function paintFrame(self)
        assert(not self.background,"native slow background path called")
        self.paints=(self.paints or 0)+1
    end
    function Keyboard:initLayer(moon)
        local letter={text="a",face=originalFace,free=function(self)self.remeasured=true end}
        local icon={text="",face=originalFace,free=function()error("reshaped symbol font")end}
        self.letter,self.iconLabel=letter,icon
        self.key={keyboard=self,key="a",width=25,height=36,flash_keyboard=true,{background=255,paintTo=paintFrame,{letter}}}
        self.shift={keyboard=self,key="shift",width=28,height=36,flash_keyboard=true,{background=Color(204),paintTo=paintFrame,{icon}}}
        self.strip=moon and Strip:new{face=originalFace,dimen={w=250,h=30},gap=1,cells={}} or {}
        local panel={background=255,{{self.strip}}}
        self[1]={panel}
        self.layout={{self.strip},{self.key,self.shift}}
    end
    package.loaded[stripModule], package.loaded[keyboardModule] = Strip, Keyboard
    require("moonflow_home.ime_style").install(function(object,key,value)object[key]=value end)
    Theme.face=function()
        faceLookups=faceLookups+1
        return Font.fontmap.cfont=="first" and themedFace or updatedFace
    end
    Device.hasColorScreen=function()return true end
    Device.screen.isColorEnabled=function()return true end
    Theme.current=function()
        local native=oldTheme()
        return setmetatable({color={page=255,ink=0,muted=95,accent=0x304F87},
            button={primary={ink=255}}},{__index=native})
    end
    O.set("ime_clean_style","theme")
    O.set("ime_key_radius",4)
    local kb=setmetatable({}, {__index=Keyboard})
    kb:initLayer(true)
    assert(kb.letter.face==themedFace and kb.letter.remeasured)
    assert(kb.iconLabel.face==originalFace)
    assert(kb.key[1].background==0xF7F8FA and kb.shift[1].background==0xB0BCD1)
    assert(kb.letter.fgcolor==28 and kb.iconLabel.fgcolor==28)
    assert(kb[1][1].background>255 and kb.key[1].radius==Theme.px(4) and kb.shift[1].radius==Theme.px(4))
    O.set("ime_key_radius",0);kb:initLayer(true)
    assert(kb.key[1].radius==0 and kb.shift[1].radius==0)
    O.set("ime_key_radius",16);kb:initLayer(true)
    assert(kb.key[1].radius==12 and kb.shift[1].radius<=14)
    local frame=kb.key[1]
    local background=frame.background
    local fills=0
    frame:paintTo({
        paintRectRGB32=function(_,x,y,w,h,color)
            assert(x>=0 and y>=0 and x+w<=25 and y+h<=36 and w>0 and h>0 and color==background)
            fills=fills+1
        end,
        paintRoundedRectRGB32=function()error("per-pixel background called")end,
    },0,0)
    assert(frame.paints==1 and frame.background==background and fills<2*frame.radius+1)
    O.set("ime_key_radius",0)
    assert(not kb.key.flash_keyboard and not kb.shift.flash_keyboard and kb.strip.face==themedFace and faceLookups==1)
    local bb=Kit.canvas()
    kb.strip:paintTo(bb,0,0)
    assert(kb.strip.moonflow_hint and bb.ops[1].rgb)
    local arrow,word=0,0
    local function label(paint)
        return {getSize=function()return {w=8,h=12}end,paintTo=paint}
    end
    kb.strip.cells={{w=20,role="prev",callback=function()end,tw=label(function()arrow=arrow+1 end)},
        {w=60,role=1,tw=label(function()word=word+1 end)},{w=20}}
    kb.strip.focus_role="prev"
    local fills=0
    kb.strip:paintTo({paintRectRGB32=function()fills=fills+1 end,
        paintRoundedRectRGB32=function()error("rounded candidate paint")end},0,0)
    assert(arrow==1 and word==1 and fills==2)
    local day=Theme.current
    Theme.current=function()
        return setmetatable({color={page=22,ink=255,muted=170,accent=0x87A8CE}},{__index=day()})
    end
    kb:initLayer(true)
    assert(kb.letter.fgcolor==245 and kb.key[1].background==0x1B1C1D)
    Theme.current=day
    Font.fontmap.cfont="second"
    kb:initLayer(true)
    assert(kb.strip.face==updatedFace and kb.letter.face==updatedFace and faceLookups<4)
    O.set("ime_clean_style","white")
    kb:initLayer(true)
    assert(kb.strip.face==updatedFace)
    O.set("ime_clean_style","theme")
    Device.screen.isColorEnabled=function()return false end
    kb:initLayer(true)
    assert(BB.isColor8(kb.key[1].background) and BB.isColor8(kb[1][1].background))
    kb:initLayer(false)
    assert(kb.key[1].background==255 and kb.letter.face==originalFace and kb.key.flash_keyboard)
    O.set("ime_clean_style","native")
    kb:initLayer(true)
    assert(kb.strip.paintTo==Strip.paintTo and kb.letter.face==originalFace and kb.key.flash_keyboard)
    O.set("ime_clean_style",oldStyle)
    Device.hasColorScreen,Device.screen.isColorEnabled=oldColor,oldColorEnabled
    Theme.current,Theme.face=oldTheme,oldFace
    Font.fontmap=oldFontmap
    BB.COLOR_LIGHT_GRAY=oldLightGray
    package.loaded[stripModule],package.loaded[keyboardModule]=oldStrip,oldKeyboard
end)
