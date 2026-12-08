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
            if name == root + "_meta.lua":
                lua = re.sub(r'^\s*name\s*=\s*"liferestart",', '', lua, flags=re.M)
                version = re.search(r'version="([^"]+)"', files["moonflow.koplugin/_meta.lua"].decode())[1]
                lua = lua.replace("return {", f'return {{\n    version = "{version}",', 1)
            # Keep the failed module and its loader error in the device log.
            if name == root + "lr/host.lua":
                lua = lua.replace(
                    '    local mod = pcall_require(name)\n    return mod',
                    '    local ok, mod = pcall(require, name)\n'
                    '    if ok then return mod end\n'
                    '    require("logger").warn("liferestart screen:", name, mod)\n'
                    '    return nil, tostring(mod)', 1)
                lua = lua.replace(
                    '    local mod = screen_module(stage)',
                    '    local mod, load_error = screen_module(stage)', 1)
                lua = lua.replace(
                    'iface.notify(T("engines_none"), "error")',
                    'iface.notify("LifeRestart: " .. tostring(load_error or stage), "error")', 1)
                lua = lua.replace(
                    'message = "missing screen module for " .. tostring(stage)',
                    'message = load_error or ("missing screen module for " .. tostring(stage))', 1)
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
