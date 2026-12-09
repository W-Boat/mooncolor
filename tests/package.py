"""Build and verify the installable KOReader directory."""

from hashlib import sha256
from pathlib import Path
import re
import sys
from xml.etree import ElementTree
from zipfile import ZIP_DEFLATED, ZipFile

root = Path(__file__).resolve().parents[1]
output = Path(sys.argv[1]).resolve()
version = re.search(r'version="([^"]+)"', (root / "_meta.lua").read_text(encoding="utf-8"))[1]
files = [*root.glob("*.lua"), *(root / "moonflow_home").rglob("*")]
files += [root / name for name in ("LICENSE", "THIRD_PARTY.md", "README.md", "CHANGELOG.md")]
files = sorted(path for path in files if path.is_file())

from lupa.luajit21 import LuaRuntime

compile_lua = LuaRuntime().eval("function(source, name) assert(loadstring(source, name)) end")
for path in files:
    if path.suffix == ".lua":
        compile_lua(path.read_text(encoding="utf-8"), path.relative_to(root).as_posix())
        assert "mooncolor" not in path.name

assert len(list((root / "moonflow_home/assets").rglob("*.png"))) == 96
assert len(list((root / "moonflow_home/decor").rglob("*.png"))) == 13
assert (root / "moonflow_home/fonts/OFL.txt").is_file()
assert (root / "moonflow_home/fonts/GeistPixel-Regular.ttf").is_file()

assert (root / "moonflow_home/fonts/fusion/fusion-pixel-12px-proportional-zh_hans.ttf").is_file()

output.mkdir(parents=True, exist_ok=True)
archive = output / f"moonflow.koplugin-{version}.zip"
with ZipFile(archive, "w", ZIP_DEFLATED, compresslevel=9) as zipped:
    for path in files:
        name = f"moonflow.koplugin/{path.relative_to(root).as_posix()}"
        payload = path.read_bytes()
        if path.suffix in {".lua", ".md", ".txt"}:
            payload = payload.replace(b"\r\n", b"\n")
        zipped.writestr(name, payload)

with ZipFile(archive) as zipped:
    assert zipped.testzip() is None
    assert len(set(zipped.namelist())) == len(files)
    assert "moonflow.koplugin/moon_source.lua" in zipped.namelist()
    assert "moonflow.koplugin/_meta.lua" in zipped.namelist()

digest = sha256(archive.read_bytes()).hexdigest()
(output / f"{archive.stem}.sha256").write_text(f"{digest}  {archive.name}\n", encoding="ascii")
print(f"{archive.name}: {len(files)} files, SHA-256 {digest}")

sigil = root / "desktop" / "SigilMoonflow"
manifest = ElementTree.parse(sigil / "plugin.xml").getroot()
assert manifest.findtext("name") == sigil.name and manifest.findtext("type") == "output"
compile((sigil / "plugin.py").read_bytes(), "plugin.py", "exec")
sigil_archive = output / f"{sigil.name}-{manifest.findtext('version')}.zip"
with ZipFile(sigil_archive, "w", ZIP_DEFLATED) as zipped:
    for filename in ("plugin.xml", "plugin.py"):
        zipped.write(sigil / filename, f"{sigil.name}/{filename}")
    zipped.write(root / "LICENSE", f"{sigil.name}/LICENSE")
with ZipFile(sigil_archive) as zipped:
    assert zipped.testzip() is None
digest = sha256(sigil_archive.read_bytes()).hexdigest()
(output / f"{sigil_archive.stem}.sha256").write_text(f"{digest}  {sigil_archive.name}\n", encoding="ascii")
print(f"{sigil_archive.name}: SHA-256 {digest}")
