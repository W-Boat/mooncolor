"""Native Moon widget integration tests; no emulator or hardware claims."""
from pathlib import Path
from xml.etree import ElementTree
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile
import os,json,tempfile
from lupa.luajit21 import LuaRuntime
ROOT=Path(__file__).resolve().parents[1]
MOON=Path(os.environ['MOON_TEST_SOURCE']).resolve()
lua=LuaRuntime(unpack_returned_tuples=True)
standalone=LuaRuntime()
standalone.globals().PLUGIN_ROOT=ROOT.as_posix()
standalone.execute('''
package.path=PLUGIN_ROOT.."/?.lua;"..package.path
package.loaded["ui/widget/container/widgetcontainer"]={extend=function(_,class)return class end}
package.loaded["ui/uimanager"]={nextTick=function(_,fn)fn()end}
local plugin=dofile(PLUGIN_ROOT.."/main.lua")
plugin:init()
plugin:onReaderReady()
plugin:onSuspend()
plugin:onResume()
plugin:onCloseDocument()
plugin:onExit()
assert(not package.loaded["moonflow_home.panel"] and not package.loaded["moonflow_home.session"])
''')
paths=[MOON/'tests/?.lua',MOON/'book.koplugin/?.lua',MOON/'book.koplugin/?/init.lua',ROOT/'?.lua']
lua.execute('package.path='+json.dumps(';'.join(p.as_posix()for p in paths)+';')+'..package.path')
lua.globals().PLUGIN_ROOT=ROOT.as_posix()
scratch=tempfile.TemporaryDirectory(prefix='moonflow-tests-')
lua.globals().TEST_SETTINGS=scratch.name.replace('\\','/')
def host_attr(path, key):
    path = Path(path)
    if not path.exists():
        return None
    if key == 'mode':
        return 'directory' if path.is_dir() else 'file'
    fields = {'size': 'st_size', 'modification': 'st_mtime'}
    return int(getattr(path.stat(), fields.get(key, 'st_mtime')))

lua.globals().host_attr = host_attr
lua.globals().host_list=lambda p: lua.table_from([x.name for x in Path(p).iterdir()])
lua.globals().host_mkdir=lambda p: Path(p).mkdir(parents=True,exist_ok=True)
KOREADER=Path(os.environ.get('KOREADER_TEST_SOURCE',ROOT.parent/'koreader-2026.07/frontend')).resolve()
lua.globals().KOREADER_ROOT=KOREADER.as_posix()if KOREADER.exists()else None
lua.execute('''
Kit=require("support.widget_stubs");Kit.install("paper")
Kit.sections.home={}
-- Use KOReader's real centering and group layout when source is available.
if KOREADER_ROOT then
    require("ui/bidi").mirroredUILayout=function()return false end
    package.loaded.util=package.loaded.util or {arrayReverse=function()error("unexpected RTL in fixture")end}
    for _,name in ipairs{"ui/widget/horizontalgroup","ui/widget/verticalgroup","ui/widget/container/centercontainer"}do
        package.loaded[name]=assert(loadfile(KOREADER_ROOT.."/"..name..".lua"))()
    end
end
local canvas=Kit.canvas
Kit.canvas=function()
    local bb=canvas()
    bb.paintRect=bb.paintRect or function(self,x,y,w,h,color)
        self.ops[#self.ops+1]={op="rect",x=x,y=y,w=w,h=h,color=color}
    end
    bb.paintRectRGB32=bb.paintRectRGB32 or function(self,x,y,w,h,color)
        self.ops[#self.ops+1]={op="rect",x=x,y=y,w=w,h=h,c=color,rgb=true}
    end
    return bb
end
BB=require("ffi/blitbuffer");Device=require("device")
Device.hasColorScreen=function()return false end
BB.new=BB.new or function()
    return {fill=function()end,setPixel=function()end}
end
BB.Color8=function(v)assert(type(v)=="number"and v>=0 and v<=255,"RGB leaked to gray");return v end
saved={navbar_labels=false,navbar_style="line",auto_update_check=true};saves=0
saved.loading_screen=false
local Settings=require("utils.settings")
Settings.getSource=function(id)if id=="ext.mooncolor"then return {}end;assert(id=="ext.moonflow");return saved end
Settings.saveSource=function(id)assert(id=="ext.moonflow");saves=saves+1 end
package.loaded["utils.night"]={on=function()return test_night==true end}
package.loaded["utils.paths"]={root=function()return TEST_SETTINGS.."/.moon"end,
    ensureDir=function(path)host_mkdir(path);return true end}
package.loaded["libs/libkoreader-lfs"]={currentdir=function()return "/test"end,
    attributes=function(path,key)return host_attr(path,key)end,
    dir=function(path)local list=host_list(path);local i=0;return function()i=i+1;return list[i]end end}
package.loaded.datastorage={getSettingsDir=function()return TEST_SETTINGS end}
local util=package.loaded.util or {};package.loaded.util=util
util.makePath=function(path)host_mkdir(path)end
package.loaded.random={}
package.loaded.logger={warn=function()end}
package.loaded["ui/widget/imagewidget"]={new=function(_,opts)
    opts.getSize=function(self)return {w=self.width,h=self.height}end
    opts.paintTo=function()end
    return opts
end}
package.loaded["ui.exit_windows"]={exiting=false}
package.loaded["ui.guard"]={call=function(_,fn,...)local ok,a=pcall(fn,...);assert(ok,a);return ok,a end}
-- Detect accidental reintroduction of removed features during installation.
local blocked={"moonflow_home.loading","moonflow_update","moonflow_install","moonflow_tools",
    "apps/reader/readerui","apps/reader/modules/readerrolling","online.hitokoto","http.request","workers.job"}
for _,name in ipairs(blocked)do package.preload[name]=function()error("removed dependency: "..name)end end
local UI=require("ui/uimanager")
package.loaded["ui/time"]=package.loaded["ui/time"] or {now=function()return 0 end}
Theme=require("ui.themes");Tabbar=require("ui.themes.widgets.tabbar")
original={theme=Theme.current,bb=BB.Color8,box=require("ui.themes.widgets.box").paintTo,
    dirty=UI.setDirty,close=UI.close,widget=Tabbar.widget,height=Tabbar.height,
    plain=Tabbar.plain,plainHeight=Tabbar.plainHeight}
Engine=require("moonflow_engine")
local afterPaint=UI.tickAfterNext
local delayed
UI.tickAfterNext=function(_,fn)delayed=fn end
dofile(PLUGIN_ROOT.."/main.lua"):init()
assert(delayed and not Engine.installed and Engine.coverage.navbar)
local firstBar=Tabbar.widget{width=600,tabs={{id="home",text="首页",icon="home"}},active="home"}
assert(firstBar:getSize().h==Theme.px(48),"first desktop frame must use saved style")
assert(saves==0,"first frame must not rewrite navigation settings")
delayed()
UI.tickAfterNext=afterPaint
assert(Engine.installed,Engine.error)
assert(not package.loaded["moonflow_home.loading"])
saved.loading_screen=nil;Engine.reload()
results={}
results[1]={name="First desktop frame uses persisted navigation before deferred hooks",passed=true}
function check(name,fn)
    local ok,err=pcall(fn);assert(ok,name..": "..tostring(err))
    results[#results+1]={name=name,passed=true}
end
function test_find(root,predicate)
    local out={}
    local function walk(w)
        if type(w)~="table"then return end
        if predicate(w)then out[#out+1]=w end
        for _,child in ipairs(w)do walk(child)end
    end
    walk(root);return out
end
''')
lua.execute((ROOT/'tests/navigation.lua').read_text(encoding='utf-8'))
lua.execute((ROOT/'tests/home.lua').read_text(encoding='utf-8'))
lua.execute((ROOT/'tests/companion.lua').read_text(encoding='utf-8'))
lua.execute((ROOT/'tests/reading_ai.lua').read_text(encoding='utf-8'))
lua.execute('assert(not package.loaded["moonkeys.skin"] and not package.loaded["lr.integration"])')
lua.execute((ROOT/'tests/statusbar.lua').read_text(encoding='utf-8'))
lua.execute((ROOT/'tests/reading_extensions.lua').read_text(encoding='utf-8-sig'))
lua.execute((ROOT/'tests/selection_and_loading.lua').read_text(encoding='utf-8'))
lua.execute((ROOT/'tests/lyrics.lua').read_text(encoding='utf-8'))
lua.execute((ROOT/'tests/reflow.lua').read_text(encoding='utf-8'))
def check_epub_conversion():
    """Bridge the archive API to real ZIP files, then validate package and XHTML."""
    folder = Path(scratch.name)
    chapter = ('<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">'
               '<head><title>Book</title><style>p{color:red}</style></head><body>'
               '<p style="color:red">正文<img src="media/a.png"/><a epub:type="noteref" href="#n">1</a></p>'
               '<aside epub:type="footnote" id="n"><p>注释</p></aside></body></html>')
    origin = folder / 'source.epub'
    entries = {
        'mimetype': 'application/epub+zip',
        'META-INF/container.xml': '<container><rootfiles><rootfile full-path="OEBPS/content.opf"/></rootfiles></container>',
        'OEBPS/content.opf': '<package><manifest><item id="chap" href="chapter.xhtml" media-type="application/xhtml+xml"/>'
                             '<item id="art" href="media/a.png" media-type="image/png"/></manifest>'
                             '<spine><itemref idref="chap"/></spine></package>',
        'OEBPS/chapter.xhtml': chapter,
        'OEBPS/toc.ncx': '<ncx><navMap><navPoint id="chapter"><content src="chapter.xhtml"/></navPoint></navMap></ncx>',
        'OEBPS/media/a.png': b'\x89PNG\r\n\x1a\n',
    }
    with ZipFile(origin, 'w') as archive:
        for name, data in entries.items():
            archive.writestr(name, data)
    html = folder / 'local.html'
    html.write_text(chapter.replace('media/a.png', 'local.png').replace('<body>', '<body class="book">'), encoding='utf-8')
    (folder / 'local.png').write_bytes(entries['OEBPS/media/a.png'])
    lua.globals().epub_open = lambda path, mode: ZipFile(path, mode)
    lua.globals().epub_close = lambda archive: archive.close()
    lua.globals().epub_names = lambda archive: lua.table_from(archive.namelist())
    lua.globals().epub_size = lambda archive, name: archive.getinfo(name).file_size
    lua.globals().epub_read = lambda archive, name: archive.read(name).hex()
    lua.globals().epub_write = lambda archive, name, data, store: archive.writestr(
        name, bytes.fromhex(data), ZIP_STORED if store else ZIP_DEFLATED)
    previous = lua.eval('package.loaded["ffi/archiver"]')
    lua.execute(r'''
    local Reader, Writer = {}, {}
    function Reader:new() return setmetatable({}, {__index=self}) end
    function Reader:open(path) self.handle=epub_open(path,"r");return true end
    function Reader:close() epub_close(self.handle) end
    function Reader:iterate()
        local names,index=epub_names(self.handle),0
        return function()
            index=index+1
            local path=names[index]
            if path then return {path=path,mode="file",size=epub_size(self.handle,path)} end
        end
    end
    function Reader:extractToMemory(name)
        return (epub_read(self.handle,name):gsub("%x%x",function(pair)return string.char(tonumber(pair,16))end))
    end
    function Writer:new() return setmetatable({}, {__index=self}) end
    function Writer:open(path) self.handle=epub_open(path,"w");return true end
    function Writer:close() epub_close(self.handle) end
    function Writer:setZipCompression(mode)self.store=mode=="store"end
    function Writer:addFileFromMemory(name,data)
        local hex=data:gsub(".",function(char)return string.format("%02x",char:byte())end)
        epub_write(self.handle,name,hex,self.store)
        return true
    end
    package.loaded["ffi/archiver"]={Reader=Reader,Writer=Writer}
    function convert_fixture(source,dest,config)
        local result=require("moonflow_home.reflow").convert(nil,{source=source,dest=dest},config,function()end)
        assert(not result.err,result.err)
    end
    ''')
    try:
        for source in (origin, html):
            for images, notes in ((True, True), (True, False), (False, True), (False, False)):
                dest = folder / f'{source.stem}-{images}-{notes}.epub'
                repack = source == origin
                lua.globals().convert_fixture(str(source), str(dest), lua.table_from({
                    'archive': repack, 'html': not repack, 'style': 'paper',
                    'css': 'p{color:#222}', 'images': images, 'notes': notes,
                }))
                with ZipFile(dest) as archive:
                    assert archive.testzip() is None
                    assert archive.infolist()[0].filename == 'mimetype'
                    assert archive.infolist()[0].compress_type == ZIP_STORED
                    assert archive.read('mimetype') == b'application/epub+zip'
                    for item in archive.namelist():
                        if item.endswith(('.xml', '.opf', '.xhtml', '.ncx')):
                            ElementTree.fromstring(archive.read(item))
                    opf = archive.read('OEBPS/content.opf')
                    chapter_path = 'chapter.xhtml' if repack else 'chapter_001.xhtml'
                    xhtml = archive.read('OEBPS/' + chapter_path).decode()
                    assert '正文' in xhtml and 'color:red' not in xhtml
                    assert ('注释' in xhtml and '#n' in xhtml) == notes
                    assert ('<img ' in xhtml and b'image/png' in opf) == images
                    if repack:
                        assert 'p{color:#222}' in xhtml
                        assert archive.read('OEBPS/toc.ncx').decode() == entries['OEBPS/toc.ncx']
                    else:
                        assert archive.read('OEBPS/moonflow.css') == b'p{color:#222}'
        dest = folder / 'source-style.epub'
        lua.globals().convert_fixture(str(html), str(dest), lua.table_from({
            'html': True, 'style': 'source', 'images': False, 'notes': True,
        }))
        with ZipFile(dest) as archive:
            xhtml = archive.read('OEBPS/chapter_001.xhtml').decode()
            ElementTree.fromstring(xhtml)
            assert 'color:red' in xhtml and 'text-indent:2em' not in xhtml and '<body class="book">' in xhtml
    finally:
        lua.globals().package.loaded['ffi/archiver'] = previous

check_epub_conversion()
lua.execute('results[#results+1]={name="EPUB ZIP and XHTML with all resource choices",passed=true}')
lua.execute((ROOT/'tests/reading_rhythm.lua').read_text(encoding='utf-8'))
lua.execute((ROOT/'tests/lunar_lock.lua').read_text(encoding='utf-8'))
lua.execute((ROOT/'tests/story_clock.lua').read_text(encoding='utf-8'))
results=[dict(x.items())for x in lua.globals().results.values()]
assert lua.eval('Engine.VERSION') == lua.eval('dofile(PLUGIN_ROOT.."/_meta.lua").version')
report={'version':lua.eval('Engine.VERSION'),'passed':len(results),'moon_source':MOON.as_posix(),'koreader_layout_source':KOREADER.as_posix()if KOREADER.exists()else None,'cases':results,
    'limitations':'Real Moon widgets with device/font/canvas stubs; no on-device timing or waveform measurements.'}
report_path=Path(os.environ.get('MOON_TEST_REPORT',ROOT/'test-results.json'))
report_path.write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(f'{len(results)} navigation and home integration checks passed')
