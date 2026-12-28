#!/usr/bin/env python3
"""Runs every check of this repository: python3 dev/check.py [--only part of a name] [--list] [--released [release template]]

It needs Python 3 and Godot 4.7.1, as "godot" or in the variable GODOT. --released also runs the tests in the kind of Godot that
players have, which skips mistakes without a word and crashes on others. For that it needs Linux and fetches the template (70 MB)
once, unless you name one. Nothing here touches a real game. The exit code is 0 only if everything passed, and a mistake inside a
script counts, even if the test itself says that all is well. What passes here worked with a made-up game, which says little about
the real one."""
import hashlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HOME = Path(__file__).resolve().parent.parent
MOD = HOME / "defilade_radio"
STAND_IN = HOME / "dev/stand_in"
GODOT = os.environ.get("GODOT") or shutil.which("godot") or "godot"
WRONG = re.compile(r"SCRIPT ERROR|Parse Error|Failed to load script|SHADER ERROR|^\s*(BAD|WRONG|FAIL|FAILED)\b", re.M)
FOR_PLAYERS = ["README.md", "README-players.txt", "README-station.txt", "CHANGELOG.md", "defilade_radio/mod.json", "defilade_radio/text/en.json"]
LIMIT = 120        # seconds for one test
TEMPLATES = "https://github.com/godotengine/godot/releases/download/4.7.1-stable/Godot_v4.7.1-stable_export_templates.tpz"
TEMPLATE_SUM = "2cb27aee3f7fdf763d0ae16972f6975606959a071f4cd33f6ef1429eb8385049"


def files():
    """What is in the repository, and above all in the folder that players get."""
    bad = []
    for path in HOME.rglob("*.json"):
        if not {".git", ".godot", "build"} & set(path.relative_to(HOME).parts):
            try:
                json.loads(path.read_text("utf-8"))
            except ValueError as why:
                bad.append(f"{path.relative_to(HOME)}: {why}")
    for path in sorted([*MOD.rglob("*.gd"), *(HOME / "examples").rglob("*.gd")]):
        for number, line in enumerate(path.read_text("utf-8").splitlines(), 1):
            code = line.split("#")[0]
            at = f"{path.relative_to(HOME)}:{number}"
            if re.match(r"\s*class_name\b", code) or re.search(r"\bpreload\(", code):
                bad.append(f"{at}: DefiladeSE loads scripts from text, so no class_name and no preload.")
            if re.search(r"\bis (Object|Node\w*|RefCounted)\b.*is_instance_valid", code):
                bad.append(f"{at}: ask is_instance_valid first. With a deleted object, `is` ends the function silently.")
            if re.search(r"\bOS\.(execute|create_process|shell_open|kill)\b|\bHTTP(Client|Request)\b|\b(StreamPeer|PacketPeer)", code):
                bad.append(f"{at}: the mod starts no programs and doesn't go online.")
    for name in FOR_PLAYERS:
        if (HOME / name).exists() and "\u2014" in (HOME / name).read_text("utf-8"):
            bad.append(f"{name}: a dash as long as an m. Players' texts go without.")
    return bad


class FarFile(io.RawIOBase):
    """A file on a server, of which only the parts that somebody reads are fetched."""

    def __init__(self, url):
        with urllib.request.urlopen(urllib.request.Request(url, headers={"Range": "bytes=0-0"})) as got:
            self.url, self.size, self.at = got.geturl(), int(got.headers["Content-Range"].split("/")[1]), 0

    def seekable(self):
        return True

    def readable(self):
        return True

    def tell(self):
        return self.at

    def seek(self, to, whence=0):
        self.at = to + (0, self.at, self.size)[whence]
        return self.at

    def readinto(self, into):
        if self.at >= self.size:
            return 0
        to = min(self.at + len(into), self.size) - 1
        with urllib.request.urlopen(urllib.request.Request(self.url, headers={"Range": f"bytes={self.at}-{to}"})) as got:
            data = got.read()
        into[:len(data)] = data
        self.at += len(data)
        return len(data)


def template():
    """Godot's own release template for Linux, out of its 1.3 GB package."""
    after = sys.argv[sys.argv.index("--released") + 1:]
    if after and not after[0].startswith("--"):
        return Path(after[0]).resolve()
    path = HOME / "build/godot-released"
    if not path.exists() or hashlib.sha256(path.read_bytes()).hexdigest() != TEMPLATE_SUM:
        with zipfile.ZipFile(io.BufferedReader(FarFile(TEMPLATES), 8 << 20)) as z:
            data = z.read("templates/linux_release.x86_64")
        if hashlib.sha256(data).hexdigest() != TEMPLATE_SUM:
            sys.exit("Godot's release template isn't the one we know. Nothing was run with it.")
        path.parent.mkdir(exist_ok=True)
        path.write_bytes(data)
    path.chmod(0o755)
    return path


def made_ready(folder):
    """The mods as a player has them, with test tones where the songs will be, and the made-up game."""
    mods = folder / "mods"
    if MOD.exists():
        shutil.copytree(MOD, mods / MOD.name)
        if not list((mods / MOD.name / "ambience").glob("*.ogg")):
            shutil.copytree(HOME / "dev/tones/ambience", mods / MOD.name / "ambience", dirs_exist_ok=True)
        if not (mods / MOD.name / "sounds/static.ogg").exists():
            (mods / MOD.name / "sounds").mkdir(exist_ok=True)
            shutil.copy2(HOME / "dev/tones/noise.ogg", mods / MOD.name / "sounds/static.ogg")
    for path in sorted((HOME / "examples").glob("*/mod.json")):
        shutil.copytree(path.parent, mods / path.parent.name)
    mods.mkdir(exist_ok=True)
    shutil.copytree(STAND_IN, folder / "game", ignore=shutil.ignore_patterns(".godot"))
    return mods, folder / "game"


def for_the_api(folder):
    """The API alone, without the rest of the radio, and the example mods with test tones: what dev/api/try.gd needs."""
    home = folder / "api"
    shutil.copytree(MOD, home / "mod")
    shutil.copy2(HOME / "dev/api/main.gd", home / "mod/main.gd")
    for part in ("examples", "docs"):
        shutil.copytree(HOME / part, home / part)
    shutil.copytree(HOME / "dev/api", home / "dev", ignore=shutil.ignore_patterns(".godot"))
    subprocess.run([GODOT, "--headless", "--no-header", "--path", str(home / "dev"), "--script", "tones.gd", "--", str(home / "examples")], capture_output=True, timeout=LIMIT)
    os.environ["RADIO_HOME"] = home.as_posix()
    return home / "dev"


def released(folder, game):
    """The made-up game, packed for the released Godot."""
    env = {**os.environ, "HOME": str(folder), "XDG_DATA_HOME": str(folder), "XDG_CONFIG_HOME": str(folder)}
    player = folder / "released/game"
    player.parent.mkdir()
    shutil.copy2(template(), player)
    said = ""
    for what in (["--import"], ["--export-pack", "Linux", str(player) + ".pck"]):
        done = subprocess.run([GODOT, "--headless", "--path", str(game), *what], capture_output=True, text=True, env=env, timeout=LIMIT)
        said += done.stdout + done.stderr
    if not Path(str(player) + ".pck").exists():
        sys.exit("The made-up game can't be packed:\n" + said[-2000:])
    return player


def every_check(mods, game, player, api):
    """Name and command of each."""
    out = [("files", files)]
    if (HOME / "README-players.txt").exists():
        out.append(("download", [sys.executable, str(HOME / "pack.py"), "--look"]))
        out.append(("download stations", [sys.executable, str(HOME / "dev/pack_try.py")]))
    window = HOME / "dev/window"
    for test in re.findall(r"^func test_(\w+)", (window / "tries.gd").read_text("utf-8"), re.M):
        out.append((f"window {test}", [GODOT, "--headless", "--no-header", "--path", str(window), "--", "--try", f"--only=test_{test}", "--exactly"]))
    kinds = [("", [GODOT, "--headless", "--no-header", "--path", str(game)])]
    if player:
        kinds.append(("released ", [str(player), "--headless", "--no-header"]))
    for path in sorted((HOME / "dev/tests").glob("*.gd")):
        text = path.read_text("utf-8")
        if re.search(r"^extends SceneTree", text, re.M):         # a test that brings everything itself
            out.append((path.stem, [GODOT, "--headless", "--no-header", "--script", str(path)]))
            continue
        for name in re.findall(r"^func (test_\w+)", text, re.M):
            for kind, how in kinds:
                out.append((f"{kind}{path.stem} {name}", [*how, "--", str(path), name, str(mods)]))
    for name in re.findall(r"^func (test_\w+)", (HOME / "dev/api/try.gd").read_text("utf-8"), re.M):
        out.append((f"api {name}", [GODOT, "--headless", "--no-header", "--path", str(api), "--script", "try.gd", "--", name]))
    out.append(("api guides are up to date", [sys.executable, str(HOME / "dev/api/guide.py"), "--check"]))
    return out


def run(check):
    name, what = check
    if callable(what):
        bad = what()
        return name, not bad, "\n".join(bad)
    with tempfile.TemporaryDirectory() as own:
        env = {**os.environ, "XDG_DATA_HOME": own, "XDG_CONFIG_HOME": own, "HOME": own, "APPDATA": own, "LOCALAPPDATA": own}
        try:
            done = subprocess.run(what, capture_output=True, text=True, errors="replace", timeout=LIMIT, cwd=HOME, env=env)
        except subprocess.TimeoutExpired as why:
            return name, False, f"{(why.stdout or b'').decode(errors='replace')}\nNot done after {LIMIT} seconds."
        except FileNotFoundError as why:
            return name, False, str(why)
    said = done.stdout + done.stderr
    good = done.returncode == 0 and not WRONG.search(said)
    return name, good, said if done.returncode in (0, 1) else f"{said}\nIt ended with {done.returncode}."


def short(said):
    """Each line once: a mistake in every picture would fill the screen."""
    seen = dict.fromkeys(line for line in said.strip().splitlines() if "GDScript backtrace" not in line)
    return list(seen)[:80]


def main():
    only = sys.argv[sys.argv.index("--only") + 1] if "--only" in sys.argv else ""
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
        folder = Path(folder)
        mods, game = made_ready(folder)
        player = released(folder, game) if "--released" in sys.argv and "--list" not in sys.argv else None
        checks = [c for c in every_check(mods, game, player, for_the_api(folder)) if only in c[0]]
        if "--list" in sys.argv:
            print("\n".join(c[0] for c in checks))
            return
        failed = 0
        with ThreadPoolExecutor(min(12, 2 * (os.cpu_count() or 1))) as pool:
            for name, good, said in pool.map(run, checks):
                print(f"{'ok    ' if good else 'FAILED'}  {name}", flush=True)
                if not good or "--say" in sys.argv:
                    failed += not good
                    print("    " + "\n    ".join(short(said)))
    print(f"{len(checks) - failed} of {len(checks)} passed.")
    sys.exit(1 if failed or not checks else 0)


main()
