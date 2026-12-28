#!/usr/bin/env python3
"""Makes the downloads in build/: python3 pack.py [--songs <folder>] [--stations <folder>] [--manager <version>] [--to <folder>] [--look]

--songs     library.json and the songs of Ambience, from dev/ambience.py. Without them the download is one for trying, and says so.
--stations  a folder with further stations of ours, each a mod of its own without code: defilade_radio_<style>/ with mod.json,
            radio_station.json and the songs it names. Each gets a .zip of its own, and one more .zip holds Radio and all of them.
--manager   the first version of Defilade Mod Management with the radio's page. It takes the place of VERSION in the README. Without
            it the download isn't for players, and pack.py says so.
--to        another folder than build/
--look      only checks what would go in

In every .zip the folders lie at the top, as they belong into mods. It needs only Python 3 and publishes nothing. The same files
always give the same .zip, byte for byte. Songs are never in this repository."""
import argparse
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path

HOME = Path(__file__).resolve().parent
MOD = HOME / "defilade_radio"
KINDS = {".gd", ".json", ".png", ".ogg", ".svg", ".txt", ".woff2"}
STORED = {".png", ".ogg", ".mp3", ".woff2"}          # already small
STATION = re.compile(r"defilade_radio_[a-z0-9]+(_[a-z0-9]+)*")
SONGS = {".ogg", ".mp3"}
FIRST, LAST, APART = 30.0, 87.5, 2.0                 # places on the dial, and the least between two stations of ours
TAKEN = (51.5, 52.0, 52.5)                           # Radio keeps these free


def refuse(wrong):
    if wrong:
        sys.exit("Not packed:\n- " + "\n- ".join(wrong))


def the_mod(songs, manager=None):
    """Radio itself: the version and {name inside of the mod's folder: bytes, or the file they are in}."""
    about = json.loads((MOD / "mod.json").read_text("utf-8"))
    wrong, files = [], {}
    if about["id"] != MOD.name:
        wrong.append("The id in mod.json has to match the name of the mod's folder.")
    for path in sorted(MOD.rglob("*")):
        name = path.relative_to(MOD).as_posix()
        if path.is_symlink():
            wrong.append(f"{name} is a link. Links don't belong into the mod.")
        elif path.is_file() and path.suffix not in (".uid", ".import") and path.name != "README.md":
            if path.suffix not in KINDS and name != "LICENSE":
                wrong.append(f"{name} doesn't belong into the mod.")
            files[name] = path
    if not (MOD / "LICENSE").is_file() or (MOD / "LICENSE").read_bytes() != (HOME / "LICENSE").read_bytes():
        wrong.append("defilade_radio/LICENSE has to be a copy of LICENSE.")
    if songs:
        listed = json.loads((songs / "library.json").read_text("utf-8"))["songs"]
        for name in ["library.json", *(song["file"] for song in listed)]:
            if Path(name).name != name or not (songs / name).is_file():
                wrong.append(f"The song {name} isn't in {songs}.")
            else:
                files[f"ambience/{name}"] = songs / name
        for cover in sorted((songs / "covers").glob("*.png")):
            files[f"ambience/covers/{cover.name}"] = cover
    if (HOME / "CHANGELOG.md").exists() and about["version"] not in (HOME / "CHANGELOG.md").read_text("utf-8"):
        wrong.append(f"CHANGELOG.md doesn't name the version {about['version']}.")
    refuse(wrong)
    for name, there in {"README-players.txt": "README.txt", "LIESMICH.txt": "LIESMICH.txt"}.items():
        text = (HOME / name).read_text("utf-8")
        files[there] = for_windows(text.replace("VERSION", manager) if manager else text)
    return about["version"], files


def for_windows(text):
    return text.replace("\n", "\r\n").encode()


def a_station(folder):
    """One of ours: its mod.json, its place on the dial and its files, as in the_mod. Then what is wrong with it."""
    wrong, files = [], {}
    try:
        about = json.loads((folder / "mod.json").read_text("utf-8"))
        plan = json.loads((folder / "radio_station.json").read_text("utf-8"))
        songs = [one if isinstance(one, str) else one["file"] for one in plan["songs"]]
        titles = [Path(one).stem if isinstance(one, str) else one.get("title") or Path(one["file"]).stem for one in plan["songs"]]
        dial = float(plan["dial"])
    except (OSError, ValueError, KeyError, TypeError) as why:
        return {}, 0.0, {}, [f"{folder.name}: mod.json or radio_station.json can't be used ({type(why).__name__}: {why})."]
    if not STATION.fullmatch(folder.name) or about.get("id") != folder.name:
        wrong.append("the folder has to be called defilade_radio_<style>, and its mod.json has to have the same id.")
    for key in ("name", "version", "author", "description", "made_with"):
        if not isinstance(about.get(key), str) or not about[key].strip():
            wrong.append(f"mod.json has no {key}.")
    if "defilade_radio" not in about.get("requires", []):
        wrong.append('mod.json has to say "requires": ["defilade_radio"].')
    if about.get("lobby_mods") != "visual":        # or modded lobbies tell everybody that they need this station
        wrong.append('mod.json has to say "lobby_mods": "visual".')
    if "entry" in about or "packs" in about:
        wrong.append("a station has no code, so its mod.json names none.")
    if plan.get("format") != 1 or not plan.get("name") or not songs:
        wrong.append("radio_station.json needs format 1, a name and songs.")
    if not FIRST <= dial <= LAST or dial * 2 != int(dial * 2) or dial in TAKEN:
        wrong.append(f"{dial} is no place on the dial for a station.")
    for path in sorted(folder.rglob("*")):
        name = path.relative_to(folder).as_posix()
        if path.is_symlink():
            wrong.append(f"{name} is a link.")
        elif path.is_file():
            if name not in ("mod.json", "radio_station.json") and (name not in songs or path.suffix not in SONGS):
                wrong.append(f"{name} isn't one of its songs (.ogg or .mp3).")
            files[name] = path
    wrong += [f"the song {name} isn't there." for name in songs if name not in files]
    if not wrong:
        readme = (HOME / "README-station.txt").read_text("utf-8")
        for blank, words in {"STATION": plan["name"], "PLACE": f"{dial:.1f}", "SONGS": "\n".join(f"  {title}" for title in titles), "FOLDER": folder.name, "MADE_WITH": about["made_with"]}.items():
            readme = readme.replace("{" + blank + "}", words)
        files["README.txt"] = for_windows(readme)
    return about, dial, files, [f"{folder.name}: {one}" for one in wrong]


def the_stations(folder):
    """{name of the folder: (its mod.json, its files)} for all of them."""
    found = sorted(path for path in folder.iterdir() if not path.name.startswith("."))
    wrong = [] if found else [f"There are no stations in {folder}."]
    library = json.loads((MOD / "ambience/library.json").read_text("utf-8"))
    places, out = {"Ambience": library["playlist"]["dial"]}, {}
    for path in found:
        if not path.is_dir():
            wrong.append(f"{path.name} isn't a station.")
            continue
        about, dial, files, bad = a_station(path)
        wrong += bad
        if not bad:
            wrong += [f"{path.name}: {dial} is too near to {other} at {place}." for other, place in places.items() if abs(place - dial) < APART]
            places[path.name] = dial
            out[path.name] = about, files
    refuse(wrong)
    return out


def write(path, mods):
    """`mods`: {name of the folder: its files}."""
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for folder in sorted(mods):
            for name in sorted(mods[folder]):
                # A fixed date, so that the same files make the same zip everywhere.
                entry = zipfile.ZipInfo(f"{folder}/{name}", (2026, 1, 1, 0, 0, 0))
                entry.compress_type = zipfile.ZIP_STORED if Path(name).suffix in STORED else zipfile.ZIP_DEFLATED
                entry.create_system, entry.external_attr = 3, 0o644 << 16
                what = mods[folder][name]
                z.writestr(entry, what.read_bytes() if isinstance(what, Path) else what)
    with path.open("rb") as made:
        print(f"{path}  {path.stat().st_size // 1000} KB  SHA-256 {hashlib.file_digest(made, 'sha256').hexdigest()}")


def main():
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("--songs", type=Path)
    ask.add_argument("--stations", type=Path)
    ask.add_argument("--manager", help="the first version of Defilade Mod Management with the radio's page, for the README")
    ask.add_argument("--to", type=Path, default=HOME / "build")
    ask.add_argument("--look", action="store_true")
    told = ask.parse_args()
    version, files = the_mod(told.songs and told.songs.resolve(), told.manager)
    if not told.manager:
        print("Not for players yet: the README has VERSION where the manager's number belongs. Give it with --manager.")
    stations = the_stations(told.stations.resolve()) if told.stations else {}
    if told.look:
        print(f"Radio {version}: {len(files)} files and {len(stations)} further stations, nothing wrong.")
        return
    told.to.mkdir(parents=True, exist_ok=True)
    end = f"{version}{'' if told.songs else '-without-songs'}.zip"
    write(told.to / f"defilade-radio-{end}", {MOD.name: files})
    for name, (about, its) in stations.items():
        write(told.to / f"{name.replace('_', '-')}-{about['version']}.zip", {name: its})
    if stations:
        write(told.to / f"defilade-radio-everything-{end}", {MOD.name: files, **{name: its for name, (_, its) in stations.items()}})


main()
