#!/usr/bin/env python3
"""Makes the download in build/: python3 pack.py [--songs <folder with library.json and the songs of Ambience>] [--look]

With --look it only checks what would go in. It needs only Python 3 and publishes nothing. The same files always give the same
zip, byte for byte. The songs aren't in this repository, so without --songs the download is one for trying, and says so."""
import hashlib
import json
import sys
import zipfile
from pathlib import Path

HOME = Path(__file__).resolve().parent
MOD = HOME / "defilade_radio"
KINDS = {".gd", ".json", ".png", ".ogg", ".svg", ".txt", ".woff2"}
STORED = {".png", ".ogg", ".mp3", ".woff2"}          # already small


def the_mod(songs):
    """What players get: the version and {name inside of the mod's folder: bytes}."""
    about = json.loads((MOD / "mod.json").read_text("utf-8"))
    wrong, files = [], {}
    if about["id"] != MOD.name:
        wrong.append("The id in mod.json has to match the name of the mod's folder.")
    for path in sorted(MOD.rglob("*")):
        name = path.relative_to(MOD).as_posix()
        if path.is_symlink():
            wrong.append(f"{name} is a link. Links don't belong into the mod.")
        elif path.is_file() and path.suffix not in (".uid", ".import") and name != "ambience/README.md":
            if path.suffix not in KINDS and name != "LICENSE":
                wrong.append(f"{name} doesn't belong into the mod.")
            files[name] = path.read_bytes()
    if files.get("LICENSE") != (HOME / "LICENSE").read_bytes():
        wrong.append("defilade_radio/LICENSE has to be a copy of LICENSE.")
    if songs:
        listed = json.loads((songs / "library.json").read_text("utf-8"))["songs"]
        for name in ["library.json", *(song["file"] for song in listed)]:
            if Path(name).name != name or not (songs / name).is_file():
                wrong.append(f"The song {name} isn't in {songs}.")
            else:
                files[f"ambience/{name}"] = (songs / name).read_bytes()
        for cover in sorted((songs / "covers").glob("*.png")):
            files[f"ambience/covers/{cover.name}"] = cover.read_bytes()
    if (HOME / "CHANGELOG.md").exists() and about["version"] not in (HOME / "CHANGELOG.md").read_text("utf-8"):
        wrong.append(f"CHANGELOG.md doesn't name the version {about['version']}.")
    if wrong:
        sys.exit("Not packed:\n- " + "\n- ".join(wrong))
    for name, there in {"README-players.txt": "README.txt", "LIESMICH.txt": "LIESMICH.txt"}.items():
        files[there] = (HOME / name).read_text("utf-8").replace("\n", "\r\n").encode()
    return about["version"], files


def main():
    songs = Path(sys.argv[sys.argv.index("--songs") + 1]).resolve() if "--songs" in sys.argv else None
    version, files = the_mod(songs)
    if "--look" in sys.argv:
        print(f"Radio {version}: {len(files)} files, nothing wrong.")
        return
    build = HOME / "build"
    build.mkdir(exist_ok=True)
    path = build / f"defilade-radio-{version}{'' if songs else '-without-songs'}.zip"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for name in sorted(files):
            # A fixed date, so that the same files make the same zip everywhere.
            entry = zipfile.ZipInfo(f"{MOD.name}/{name}", (2026, 1, 1, 0, 0, 0))
            entry.compress_type = zipfile.ZIP_STORED if Path(name).suffix in STORED else zipfile.ZIP_DEFLATED
            entry.create_system, entry.external_attr = 3, 0o644 << 16
            z.writestr(entry, files[name])
    print(f"{path}  {path.stat().st_size // 1000} KB  SHA-256 {hashlib.sha256(path.read_bytes()).hexdigest()}")


main()
