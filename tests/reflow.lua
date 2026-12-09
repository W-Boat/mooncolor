check("TXT rules split Chinese volumes, numeric headings and continuous text",function()
    local Rules=require("moonflow_home.chapter_rules")
    local sample="前面的正文\n第一卷 雨\n第一章 归家\n正文&字\n2. 风起\n第二卷 雾\n第二章 山路\n正文末尾"
    local opts={title="小说"}
    local book=Rules.parse(sample,opts,"numbered")
    assert(#book.chapters==6 and book.chapters[2].depth==1 and book.chapters[3].depth==2)
    assert(book.chapters[3].html:find("正文&amp;字",1,true))
    assert(book.chapters[4].title=="2. 风起")
    assert(#Rules.parse(sample,opts,"headings").chapters==5)
    local continuous=Rules.parse(sample,opts,"continuous")
    assert(#continuous.chapters==1 and continuous.chapters[1].html:find("第一章 归家",1,true))
    local volume,depth=Rules.heading("卷二：雨","headings")
    assert(volume=="卷二：雨" and depth==1)
    local long=Rules.parse(("甲"):rep(24000),opts,"continuous")
    assert(#long.chapters==2 and long.chapters[2].toc==false and not long.chapters[2].html:find("<h1>",1,true))
end)

check("rich reflow separates style, images and semantic notes",function()
    local Rich=require("moonflow_home.reflow_rich")
    local source=[=[<html><head><link rel="stylesheet" href="old.css"/><style>p{color:red}</style></head>
<body><p style="font-size:2em">Keep<a href="#note" epub:type="noteref">1</a><img src="a.png"/></p>
<div><aside epub:type="footnote" id="note"><div>Note</div></aside><p>Keep too</p></div></body></html>]=]
    local all=Rich.content(source,{style="paper",images=true,notes=true})
    assert(all:find("a.png",1,true) and all:find("Note",1,true) and all:find("#note",1,true))
    assert(not all:find("old.css",1,true) and not all:find("font-size",1,true))
    local notes=Rich.content(source,{style="source",images=false,notes=true})
    assert(notes:find("old.css",1,true) and notes:find("Note",1,true) and not notes:find("a.png",1,true))
    local text=Rich.content(source,{style="paper",images=false,notes=false})
    assert(not text:find("Note",1,true) and not text:find("#note",1,true)
        and text:find("<div><p>Keep too</p></div>",1,true))
end)

check("native convert action offers TXT rules and leaves other tasks on the host path",function()
    local Reflow=require("moonflow_home.reflow")
    local modules={"workers.ui.task_dialog","workers.job","apps/reader/readerui","reader.session","convert.text2epub"}
    local previous={}
    for _,name in ipairs(modules)do previous[name]=package.loaded[name]end
    local TaskDialog,Converter={},{}
    local pushed,list,handled
    local ui={document={file="/books/text.txt"}}
    local identity={source_id="local",stable_id="/books/text.txt"}
    local opts={dest="/fake/reflow/book.epub"}
    TaskDialog.start=function(spec)pushed=spec end
    function Converter.build(_,cb)handled="native";cb(true)end
    package.loaded[modules[1]]=TaskDialog
    package.loaded[modules[2]]={run=function(_,spec)spec.on_done({});handled="moonflow" end}
    package.loaded[modules[3]]={instance=ui}
    package.loaded[modules[4]]={current=function()return {identity=identity}end}
    package.loaded[modules[5]]=Converter
    local List=require("ui.themes.widgets.list")
    local Paths=require("utils.paths")
    local capture,new,workdir=Reflow.capture,List.new,Paths.bookWorkDir
    Reflow.capture=function()return {} end
    List.new=function(_,spec)list=spec;return {show=function()end}end
    Paths.bookWorkDir=function()return "/fake"end
    Reflow.install()
    local spec={key="reflow\0local\0"..identity.stable_id,
        run=function(_,done)Converter.build(opts,done)end}
    local unrelated={key="other"}
    TaskDialog.start(unrelated)
    assert(pushed==unrelated and not list)
    local different={key="reflow\0local\0/books/other.txt"}
    TaskDialog.start(different)
    assert(pushed==different and not list)
    TaskDialog.start(spec)
    assert(list.title=="TXT 分章规则" and #list.items>=4 and pushed==different)
    list.on_select("numbered")
    assert(list.title=="EPUB 排版样式" and pushed==different)
    list.on_select("paper")
    assert(pushed==spec)
    spec.run(function()end,function(ok)assert(ok)end)
    assert(handled=="moonflow")
    Converter.build(opts,function(ok)assert(ok)end)
    assert(handled=="native")
    local old_ask,old_embed=saved.reflow_ask_chapters,saved.reflow_embed_styles
    saved.reflow_ask_chapters,saved.reflow_embed_styles=false,false
    list=nil
    local unmodified={key=spec.key}
    TaskDialog.start(unmodified)
    assert(list.title=="EPUB 排版样式" and list.current=="native")
    list.on_select("native")
    assert(pushed==unmodified)
    ui.document.file="/books/novel.epub"
    TaskDialog.start({key=spec.key})
    assert(list.title=="EPUB 排版样式")
    for _,item in ipairs(list.items)do assert(item.value~="source")end
    list.on_select("paper")
    assert(list.title=="EPUB 保留内容" and #list.items==4)
    ui.document.file="/books/novel.html"
    TaskDialog.start({key=spec.key})
    assert(list.items[#list.items].value=="source")
    saved.reflow_ask_chapters,saved.reflow_embed_styles=old_ask,old_embed
    Reflow.capture,List.new,Paths.bookWorkDir=capture,new,workdir
    Reflow.installed=nil
    for _,name in ipairs(modules)do package.loaded[name]=previous[name]end
end)

check("reflow writes one CSS asset, links every chapter and preserves the NCX",function()
    local Reflow=require("moonflow_home.reflow")
    local old=package.loaded["ffi/archiver"]
    local files={}
    local Writer={}
    function Writer:new()
        return setmetatable({}, {__index=self})
    end
    function Writer:open(path)
        local file=assert(io.open(path,"wb"))
        file:close()
        return true
    end
    function Writer:addFileFromMemory(path,data)files[path]=data;return true end
    function Writer:setZipCompression()end
    function Writer:close()end
    local originalFactory=Writer.new
    package.loaded["ffi/archiver"]={Writer=Writer}
    local Converter=require("convert.text2epub")
    local dest=TEST_SETTINGS.."/reflow.epub"
    local config={chapters="headings",css="p { color: #222; }",mode="quotes"}
    local result=Reflow.convert(Converter,{dest=dest,title="书",text="第一章\n“你好。”\n第二章\n再见。"},config,function()end)
    assert(not result.err,result.err)
    assert(files["OEBPS/moonflow.css"]==config.css)
    assert(files["OEBPS/content.opf"]:find('href="moonflow.css"',1,true))
    assert(files["OEBPS/toc.ncx"]:find("第二章",1,true))
    assert(files["OEBPS/chapter_001.xhtml"]:find('style="border-left',1,true))
    for i=1,2 do assert(files[string.format("OEBPS/chapter_%03d.xhtml",i)]:find('href="moonflow.css"',1,true))end
    assert(Writer.new==originalFactory)
    if Reflow.markdownAvailable()then
        files={}
        config.chapters,config.mode="markdown",nil
        result=Reflow.convert(Converter,{dest=dest,title="Markdown",text=[[
# 一级标题

> **引用**

- 列表

~~~lua
## 代码
~~~

## 二级标题

| 词 | 义 |
| --- | --- |
| 一 | 二 |
]]},config,function()end)
        assert(not result.err,result.err)
        local first=files["OEBPS/chapter_001.xhtml"]
        local second=files["OEBPS/chapter_002.xhtml"]
        assert(first:find("<blockquote>",1,true) and first:find("<ul>",1,true) and first:find("<pre>",1,true))
        assert(second:find('<table class="md-table">',1,true))
        assert(not files["OEBPS/chapter_003.xhtml"])
        assert(files["OEBPS/moonflow.css"]:find("pre-wrap",1,true))
        assert(files["OEBPS/toc.ncx"]:find("<text>二级标题</text>",1,true))
    end
    os.remove(dest)
    package.loaded["ffi/archiver"]=old
end)
