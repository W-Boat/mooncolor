"""Merge a verified Moonflow archive and the supplied Lua game distribution."""
from pathlib import Path, PurePosixPath
import re
import sys
from zipfile import ZIP_DEFLATED, ZipFile

from lupa.luajit21 import LuaRuntime

moonflow, game, license_dir, output = map(Path, sys.argv[1:])
root = "liferestart.koplugin/"
compile_lua = LuaRuntime().eval("function(source, name) assert(loadstring(source, name)) end")
with ZipFile(moonflow) as plugin, ZipFile(game) as original:
    files = {name: plugin.read(name) for name in plugin.namelist()}
    for item in original.infolist():
        name = item.filename
        if item.is_dir():
            continue
        assert name.startswith(root) and ".." not in PurePosixPath(name).parts and "\\" not in name
        source = original.read(item)
        if name == root + "moon_source.lua":
            source = Path(__file__).with_name("liferestart_moon_source.lua").read_bytes()
        if name.startswith(root + "ui/"):
            name = root + "lr/ui/" + name.removeprefix(root + "ui/")
        if name.endswith(".lua"):
            # The game originally used ui.* names also owned by the host.
            lua = re.sub(r'"ui[.](pick|alloc|play|summary|pages|base|textutil|logview|theme)"',
                         r'"lr.ui.\1"', source.decode("utf-8"))
            # KOReader restores package.path after each plugin's main.lua.
            if name == root + "lr/host.lua":
                lua = '''local root = debug.getinfo(1, "S").source:sub(2):gsub("\\\\","/"):match("^(.*)/lr/host%.lua$")
if root then
    package.path = root .. "/?.lua;" .. root .. "/?/init.lua;" .. package.path
end
''' + lua
            compile_lua(lua, name)
            source = lua.encode("utf-8")
        assert name not in files, name
        files[name] = source
for name in ("LICENSE", "NOTICE"):
    files[root + name] = (license_dir / name).read_bytes()
files[root + "LICENSE-upstream"] = (license_dir / "remake" / "LICENSE").read_bytes()
assert all(root + path in files for path in (
    "moon_source.lua", "lr/host.lua", "lr/ui/pick.lua", "lr/ui/alloc.lua",
    "lr/ui/play.lua", "lr/ui/summary.lua", "lr/engine/original/data/init.lua",
))
with ZipFile(output, "w", ZIP_DEFLATED, compresslevel=9) as bundle:
    for name, source in sorted(files.items()):
        bundle.writestr(name, source)
with ZipFile(output) as bundle:
    assert bundle.testzip() is None
print(output)
