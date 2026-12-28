#!/usr/bin/env python3
"""Makes the songs of Ambience ready for the download: python3 dev/ambience.py <folder with the songs> <new folder> [--quality 5]

Then: python3 pack.py --songs <new folder>

It takes .wav, .flac, .mp3, .ogg, .m4a and .opus. The name of a file is the song's title, a number in front of it ("07 Name.wav")
only gives the order. A song in a folder called menu, before, battle or end is played on Auto at that time, any other always. A
picture with the same name beside it becomes its cover.

Each song loses the silence at both ends and becomes as loud as the manager makes a player's own songs, so that nobody reaches for
the volume when the station changes. What a file says about itself stays, and library.json says with what the songs were made. That
is never hidden. It never writes over a folder, and neither the songs nor the result belong into this repository. It needs ffmpeg
with libvorbis."""
import argparse
import json
import re
import subprocess
import sys
import unicodedata
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HOME = Path(__file__).resolve().parent.parent
KINDS = {".wav", ".flac", ".mp3", ".ogg", ".m4a", ".opus"}
PICTURES = (".png", ".jpg", ".jpeg", ".webp")
MOMENTS = ("menu", "before", "battle", "end")
WANTED, HIGHEST_PEAK, LEAST, MOST = -18.0, -1.0, -24.0, 9.0       # the same four numbers as in the manager
SHORT, LONG = 120, 720                                            # seconds outside of which a song is mentioned
# Silence at the start, then at the end by turning the song round. A little is left, or a soft ending sounds cut.
TRIM = ",".join(["aformat=channel_layouts=stereo", "silenceremove=start_periods=1:start_threshold=-60dB:start_silence=0.1", "areverse",
                 "silenceremove=start_periods=1:start_threshold=-60dB:start_silence=0.6", "areverse"])


def ffmpeg(*what):
    done = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-y", *map(str, what)], capture_output=True, text=True, errors="replace")
    if done.returncode:
        raise ValueError(done.stderr.strip().splitlines()[-1] if done.stderr.strip() else "ffmpeg failed")
    return done.stderr


def measured(path, change="anull"):
    """How loud a song is (LUFS), its highest peak (dB) and its length in seconds."""
    said = ffmpeg("-i", path, "-map", "0:a:0", "-af", f"{change},ebur128=peak=sample:framelog=quiet", "-f", "null", "-")
    end = said[said.rindex("Summary:"):]
    hours, minutes, seconds = re.findall(r"time=(\d+):(\d+):([\d.]+)", said)[-1]
    return (float(re.search(r"I:\s+(-?[\d.]+) LUFS", end)[1]), float(re.search(r"Peak:\s+(-?[\d.]+|-inf) dBFS", end)[1]),
            int(hours) * 3600 + int(minutes) * 60 + float(seconds))


def plain(title):
    """A title as part of a file's name: "Dust & Rotors" is dust-rotors."""
    letters = unicodedata.normalize("NFKD", title).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", "-", letters).strip("-") or "song"


def make(path, title, name, to, quality):
    loud, peak, _ = measured(path, TRIM)
    if loud < -60:
        raise ValueError("there is hardly any sound in it")
    gain = max(LEAST, min(MOST, WANTED - loud, HIGHEST_PEAK - peak))
    out = to / f"{name}.ogg"
    ffmpeg("-i", path, "-map", "0:a:0", "-map_metadata", "0", "-map_chapters", "-1", "-af", f"{TRIM},volume={gain:.2f}dB", "-ar", 44100,
           "-ac", 2, "-c:a", "libvorbis", "-q:a", quality, "-fflags", "+bitexact", "-flags:a", "+bitexact", out)
    now, highest, seconds = measured(out)
    say = []
    if not SHORT <= seconds <= LONG:
        say.append("short" if seconds < SHORT else "long")
    if now < WANTED - 1:
        why = f"nothing is made louder by more than {MOST:.0f} dB" if gain == MOST else "its loudest moments leave no more room"
        say.append(f"{WANTED - now:.0f} dB quieter than the others, because {why}")
    if peak > -0.05:
        say.append("the source may be distorted, it reaches the very top")
    picture = next((path.with_suffix(end) for end in PICTURES if path.with_suffix(end).is_file()), None)
    if picture:
        (to / "covers").mkdir(exist_ok=True)
        ffmpeg("-i", picture, "-map_metadata", "-1", "-frames:v", 1, "-vf",
               "scale=256:256:force_original_aspect_ratio=increase,crop=256:256", "-fflags", "+bitexact", to / "covers" / f"{name}.png")
    song = {"id": name, "file": out.name, "title": title, "artist": "Ambience", "seconds": round(seconds, 1)}
    if path.parent.name in MOMENTS:
        song["moment"] = path.parent.name
    return song, f"{loud:6.1f} {now:6.1f} {highest:5.1f} {int(seconds) // 60:3d}:{int(seconds) % 60:02d} {out.stat().st_size / 1e6:5.1f} MB", say


def main():
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("songs", type=Path)
    ask.add_argument("to", type=Path)
    ask.add_argument("--quality", type=float, default=5, help="of the .ogg, 0 to 10. 5 is about 160 kbit/s")
    ask.add_argument("--made-with", default="Suno, an AI music program", help="stands in library.json")
    told = ask.parse_args()
    songs, to = told.songs.resolve(), told.to.resolve()
    if to.exists() and any(to.iterdir()):
        sys.exit(f"{to} isn't empty. Name a new folder.")
    if HOME in to.parents and (HOME / "build") not in to.parents:
        sys.exit("Songs don't belong into this repository. Name a folder outside of it, or one in build/.")
    found = sorted((path for path in songs.rglob("*") if path.is_file() and path.suffix.lower() in KINDS), key=lambda path: path.name.lower())
    if not found:
        sys.exit(f"There are no songs in {songs}.")
    work, names = [], set()
    for path in found:
        title = re.sub(r"^\d{1,3}[\s._-]+", "", path.stem).replace("_", " ").strip() or path.stem
        name = "ambience-" + plain(title)
        if name in names:
            sys.exit(f"Two songs are called {title}.")
        names.add(name)
        work.append((path, title, name))
    to.mkdir(parents=True, exist_ok=True)
    done, failed = [], []
    print("before    now  peak  length     size  title   (loudness in LUFS, peak in dB)")
    with ThreadPoolExecutor() as many:
        for (path, title, _), job in zip(work, [many.submit(make, *one, to, told.quality) for one in work]):
            try:
                song, line, say = job.result()
            except (ValueError, IndexError, TypeError) as why:
                failed.append(f"{path.name}: {why}")
                continue
            done.append(song)
            print(f"{line}  {title}  {song.get('moment', '')}", *(f"\n        look at it: {one}" for one in say))
    if failed:
        sys.exit("No library written, because these failed:\n- " + "\n- ".join(failed))
    library = json.loads((HOME / "defilade_radio/ambience/library.json").read_text("utf-8"))
    library["made_with"] = told.made_with
    library["songs"] = done
    library["playlist"]["songs"] = [song["id"] for song in done]
    (to / "library.json").write_text(json.dumps(library, ensure_ascii=False, indent="\t") + "\n", "utf-8")
    size = sum(path.stat().st_size for path in to.rglob("*") if path.is_file())
    print(f"{len(done)} songs, {sum(song['seconds'] for song in done) / 60:.0f} minutes, {size / 1e6:.0f} MB in {to}")


main()
