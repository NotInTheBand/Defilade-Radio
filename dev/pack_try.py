#!/usr/bin/env python3
"""Tries pack.py with made-up stations of test tones: python3 dev/pack_try.py [--keep <new folder>]

Each .zip has to come apart into folders that can lie in mods as they are, the one with everything has to hold the same as the
single ones, and a station with a mistake may not be packed. With --keep the stations and the .zip files stay there, to try them
beside Radio or with a mod manager. dev/check.py runs this. The songs are test tones and nothing for players."""
import json
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

HOME = Path(__file__).resolve().parent.parent
TONES = sorted((HOME / "dev/tones/ambience").glob("*.ogg"))
STATIONS = {"gravel_rock": ("Gravel Rock", 60.0), "furnace_metal": ("Furnace Metal", 66.5), "dirt_road": ("Dirt Road", 39.0)}
failed = 0


def check(yes, what):
    global failed
    failed += not yes
    print(f"{'ok     ' if yes else 'FAILED '} {what}")


def pack(*what):
    return subprocess.run([sys.executable, HOME / "pack.py", *map(str, what)], capture_output=True, text=True)


def make(to, style, name, dial):
    folder = to / f"defilade_radio_{style}"
    (folder / "songs").mkdir(parents=True)
    songs = []
    for i, tone in enumerate(TONES[:3]):
        shutil.copy(tone, folder / f"songs/{style}-{i}.ogg")
        songs.append({"file": f"songs/{style}-{i}.ogg", "title": f"{name}, test tone {i + 1}", "artist": "Nobody"})
    about = {"id": folder.name, "name": f"Radio: {name}", "version": "0.1.0", "author": "NotInTheBand", "description": "Test tones, nothing for players.",
             "requires": ["defilade_radio"], "lobby_mods": "visual", "made_with": "a tone generator"}
    (folder / "mod.json").write_text(json.dumps(about, indent="\t"), "utf-8")
    (folder / "radio_station.json").write_text(json.dumps({"format": 1, "name": name, "dial": dial, "songs": songs}, indent="\t"), "utf-8")
    return folder


def change(file, **what):
    file.write_text(json.dumps({**json.loads(file.read_text("utf-8")), **what}), "utf-8")


def unpacked(path, to):
    with zipfile.ZipFile(path) as z:
        z.extractall(to)
    return {file.relative_to(to).as_posix(): file.read_bytes() for file in to.rglob("*") if file.is_file()}


def main():
    if "--keep" in sys.argv:
        keep = Path(sys.argv[sys.argv.index("--keep") + 1]).resolve()
        keep.mkdir(parents=True)
        everything(keep)
    else:
        with tempfile.TemporaryDirectory() as folder:
            everything(Path(folder))
    sys.exit(1 if failed else 0)


def everything(here):
    stations, out = here / "stations", here / "downloads"
    for style, (name, dial) in STATIONS.items():
        make(stations, style, name, dial)
    done = pack("--stations", stations, "--to", out)
    check(done.returncode == 0, f"Radio and three stations are packed {done.stderr}")
    zips = sorted(path.name for path in out.glob("*.zip"))
    check(zips == [f"defilade-radio-{version()}-without-songs.zip", "defilade-radio-dirt-road-0.1.0.zip",
                   f"defilade-radio-everything-{version()}-without-songs.zip", "defilade-radio-furnace-metal-0.1.0.zip", "defilade-radio-gravel-rock-0.1.0.zip"], f"five files: {zips}")
    with tempfile.TemporaryDirectory() as apart:
        single, all_of_it = {}, {}
        for path in sorted(out.glob("*.zip")):
            files = unpacked(path, Path(apart) / path.stem)
            tops = {name.split("/")[0] for name in files}
            if "everything" in path.name:
                all_of_it = files
                continue
            single.update(files)
            top = next(iter(tops))
            check(len(tops) == 1 and json.loads(files[f"{top}/mod.json"])["id"] == top, f"{path.name}: one folder, called like the mod in it")
        check(all_of_it == single and len(all_of_it) > 60, "the file with everything holds exactly the same")
        readme = all_of_it["defilade_radio_gravel_rock/README.txt"].decode()
        check("GRAVEL ROCK" in readme.upper() and "60.0" in readme and "  Gravel Rock, test tone 2" in readme and "made with a tone generator" in readme and "{" not in readme, "each station says what it is, where it stands and what its songs were made with")
    again = here / "again"
    pack("--stations", stations, "--to", again)
    check(all((again / name).read_bytes() == (out / name).read_bytes() for name in zips), "the same files make the same .zip")
    shutil.rmtree(again)

    mistakes = {
        "another id": lambda s: change(s / "mod.json", id="defilade_radio"),
        "no word about what made the songs": lambda s: change(s / "mod.json", made_with=""),
        "not said that only its owner hears it": lambda s: change(s / "mod.json", lobby_mods="everyone"),
        "code": lambda s: (s / "main.gd").write_text("extends Node\n"),
        "a song that isn't there": lambda s: (s / "songs/dirt_road-1.ogg").unlink(),
        "a song from outside": lambda s: change(s / "radio_station.json", songs=["../defilade_radio_gravel_rock/songs/gravel_rock-0.ogg"]),
        "a file nobody plays": lambda s: shutil.copy(TONES[0], s / "songs/left-over.ogg"),
        "a place too near to Ambience": lambda s: change(s / "radio_station.json", dial=44.0),
        "a place too near to another": lambda s: change(s / "radio_station.json", dial=61.5),
        "a place that Radio keeps free": lambda s: change(s / "radio_station.json", dial=52.0),
        "a list that is no list": lambda s: change(s / "radio_station.json", songs=7),
        "a broken file": lambda s: (s / "radio_station.json").write_text("{", "utf-8"),
    }
    with tempfile.TemporaryDirectory() as bad:
        for i, (what, harm) in enumerate(mistakes.items()):
            broken = Path(bad) / str(i)
            shutil.copytree(stations, broken)
            harm(broken / "defilade_radio_dirt_road")
            done = pack("--stations", broken, "--to", Path(bad) / "out")
            check(done.returncode == 1 and "defilade_radio_dirt_road" in done.stderr and "Traceback" not in done.stderr, f"not packed: {what}")
        check(not (Path(bad) / "out").exists(), "and nothing was written then")


def version():
    return json.loads((HOME / "defilade_radio/mod.json").read_text("utf-8"))["version"]


main()
