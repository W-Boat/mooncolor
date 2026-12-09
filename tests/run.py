"""Native Moon widget integration tests; no emulator or hardware claims."""
from pathlib import Path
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
scratch=tempfile.TemporaryDirectory(prefix='moonflow-tests-',dir=ROOT.parent)
lua.globals().TEST_SETTINGS=scratch.name.replace('\\','/')
lua.globals().host_attr=lambda p,key: ('directory'if Path(p).is_dir()else 'file'if Path(p).is_file()else None)if key=='mode'else (int(Path(p).stat().st_mtime)if Path(p).exists()else None)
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
Theme=require("ui.themes");Tabbar=require("ui.themes.widgets.tabbar")
original={theme=Theme.current,bb=BB.Color8,box=require("ui.themes.widgets.box").paintTo,
    dirty=UI.setDirty,close=UI.close,widget=Tabbar.widget,height=Tabbar.height,
    plain=Tabbar.plain,plainHeight=Tabbar.plainHeight}
Engine=require("moonflow_engine");assert(Engine.install(),Engine.error)
assert(not package.loaded["moonflow_home.loading"])
saved.loading_screen=nil;Engine.reload()
results={}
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
lua.execute((ROOT/'tests/reading_rhythm.lua').read_text(encoding='utf-8'))
lua.execute((ROOT/'tests/lunar_lock.lua').read_text(encoding='utf-8'))
lua.execute((ROOT/'tests/story_clock.lua').read_text(encoding='utf-8'))
results=[dict(x.items())for x in lua.globals().results.values()]
assert lua.eval('Engine.VERSION') == lua.eval('dofile(PLUGIN_ROOT.."/_meta.lua").version')
report={'version':lua.eval('Engine.VERSION'),'passed':len(results),'moon_source':MOON.as_posix(),'koreader_layout_source':KOREADER.as_posix()if KOREADER.exists()else None,'cases':results,
    'limitations':'Real Moon widgets with device/font/canvas stubs; no on-device timing or waveform measurements.'}
(ROOT/'test-results.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(f'{len(results)} navigation and home integration checks passed')
