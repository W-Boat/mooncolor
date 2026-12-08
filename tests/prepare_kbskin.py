"""Convert a user-supplied kbskin ZIP into a Moonflow bitmap-only theme pack."""

import argparse
import re
from pathlib import PurePosixPath
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = "plugins/kbskin.koplugin/"
SAFE_NAME = re.compile(r"(?:bg|strip|(?:key|mod)_[0-9]+_[0-9]+|s_[a-z0-9_]+)\.png")


def themes(source):
    # Read only the fields needed for the asset catalog. Never run skins.lua.
    text = source.read(ROOT + "skins.lua").decode("utf-8")
    for entry in re.findall(r"\{\s*id\s*=\s*.*?\n\s*\},", text, re.S):
        fields = dict(re.findall(r'(\w+)\s*=\s*"([^"]*)"', entry))
        theme = fields["id"]
        if not re.fullmatch("[a-z0-9_]+", theme):
            raise ValueError(f"Invalid theme id {theme!r}")
        stickers = re.search(r"stickers\s*=\s*\{([^}]*)", entry)
        names = re.findall(r'"([a-z0-9_]+)"', stickers[1]) if stickers else []
        label = fields["name"]
        colors = [fields[k].lstrip("#") for k in ("bg_color", "mod", "fg", "mod_fg")]
        if any(not re.fullmatch("[0-9a-fA-F]{6}", c) for c in colors) or "\t" in label:
            raise ValueError(f"Invalid theme metadata for {theme}")
        yield theme, label, colors, names


def add_theme(source, output, entry, theme_id):
    original, label, colors, stickers = entry
    prefix = ROOT + "skins/" + original + "/"
    copied = 0
    for item in source.infolist():
        if not item.filename.startswith(prefix) or item.is_dir():
            continue
        leaf = item.filename[len(prefix):]
        if not SAFE_NAME.fullmatch(leaf):
            continue
        data = source.read(item)
        if not data.startswith(b"\x89PNG\r\n\x1a\n"):
            raise ValueError(f"Invalid PNG {item.filename}")
        output.writestr(str(PurePosixPath("keyboard-skins", theme_id, leaf)), data)
        copied += 1
    if copied == 0:
        raise ValueError(f"No bitmaps for {theme_id}")
    return "\t".join([theme_id, label, *colors, ",".join(stickers)])


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("original")
    cli.add_argument("output")
    cli.add_argument("--snowline", help="Optional kbskin archive with the replacement snow theme")
    args = cli.parse_args()
    with ZipFile(args.original) as source, ZipFile(args.output, "w", ZIP_DEFLATED) as out:
        rows = [add_theme(source, out, entry, entry[0]) for entry in themes(source)]
        if args.snowline:
            with ZipFile(args.snowline) as modified:
                entry = next(e for e in themes(modified) if e[0] == "snow_pavilion")
                rows.append(add_theme(modified, out, entry, "snowline_blue"))
        out.writestr("keyboard-skins/themes.tsv", "\n".join(rows) + "\n")
        out.writestr("keyboard-skins/NOTICE.txt",
                     "kbskin v2.1.0 © 小红书 @番茄大王\n"
                     "Theme bitmaps were imported from the archive supplied by the reader.\n"
                     "Original author credit must be preserved on modification and redistribution.\n"
                     "雪线蓝 uses locally replaced bitmaps based on the original theme's asset layout.\n")
    with ZipFile(args.output) as out:
        if out.testzip() is not None or len(set(out.namelist())) != len(out.namelist()):
            raise ValueError("The output theme pack failed validation")
    print(f"{len(rows)} themes written to {args.output}")


if __name__ == "__main__":
    main()
