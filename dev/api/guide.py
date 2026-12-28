#!/usr/bin/env python3
"""Makes docs/api.md and docs/for-ai.md out of docs/api.json, dev/api/text/ and the examples. With --check it only says whether they are up to date."""
import json
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
LIST = json.loads((ROOT / "docs/api.json").read_text(encoding="utf-8"))


def value(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if v is None:
        return "none"
    if isinstance(v, float) and v == int(v):
        v = int(v)
    return '""' if v == "" else str(v)


def kind(o):
    if "one_of" in o:
        return "one of " + ", ".join(f"`{x}`" for x in o["one_of"])
    if o["to"] >= 1e8 if "to" in o else False:
        return o["kind"] + f", from {value(o['from'])}"
    return o["kind"] + (f", {value(o['from'])} to {value(o['to'])}" if "to" in o else "")


def usual(o):
    return value(o["usual"]) if "usual" in o else ""


def text(o):
    return (f"Since {o['since']}. " if o.get("since", "1.0") != "1.0" else "") + o["text"]


def options(all_, head="Option"):
    out = [f"| {head} | Kind | Usual | |", "| --- | --- | --- | --- |"]
    return out + [f"| `{o['name']}` | {kind(o)} | {usual(o)} | {text(o)} |" for o in all_]


def api_md():
    out = ["# Every call of Radio's API", "", f"Version {LIST['version']}.{LIST['minor']}. **Draft, 28 December 2026: Radio isn't published yet.** Made from [api.json](api.json) by `dev/api/guide.py`, so change it there. "
           "Begin with [quick-start.md](quick-start.md).", "",
           "No call ever stops your mod. What can't be done gives `null`, `false` or 0, and `radio.last_problem()` says why. Every signal comes without arguments. "
           "Numbers outside of their range are brought back into it, and what is unknown is left out; both are named in DefiladeSE's log.", "",
           "- [Finding Radio](#finding-radio)"]
    for ob in LIST["objects"]:
        out.append(f"- [{ob['title']}](#{ob['title'].lower().replace(' ', '-')})")
    out += ["- [A list of songs](#a-list-of-songs)", "- [A station without code](#a-station-without-code)", "- [Codes](#codes)", "", "## Finding Radio", "", "Through DefiladeSE's events, in the window's process.", "",
            "| Event | | With it | |", "| --- | --- | --- | --- |"]
    out += [f"| `{e['name']}` | {e['way']} | `{e['with']}` | {e['text']} |" for e in LIST["events"]]
    out += ["", "In your Dictionary afterwards:", "", "| Field | |", "| --- | --- |"] + [f"| `{a['name']}` | {a['text']} |" for a in LIST["answer"]]
    out += ["", "Parts for `needs` and `has`: " + ", ".join(f"`{p}`" for p in LIST["parts"]) + "."]
    for ob in LIST["objects"]:
        out += ["", f"## {ob['title']}", "", ob["text"], ""]
        out += [f"- signal `{s[0]}`: {s[1]}" for s in ob["signals"]]
        for c in ob["calls"]:
            since = "" if c["since"] == "1.0" else f" (since {c['since']})"
            out += ["", f"### `{c['call']}`" + (f" → {c['gives']}" if c["gives"] else "") + since, "", c["text"]]
            if "options" in c:
                out += [""] + options(c["options"])
    s = LIST["list_of_songs"]
    f = LIST["station_file"]
    out += ["", "## A list of songs", "", s["text"], ""] + options(s["options"], "Field")
    out += ["", "## A station without code", "", f"`{f['name']}`, at most {f['largest_kb']} KB. {f['text']}", "", "```json",
            (ROOT / "examples/radio_station/radio_station.json").read_text(encoding="utf-8").strip(), "```"]
    out += ["", "## Codes", "", "| Code | |", "| --- | --- |"] + [f"| `{c[0]}` | {c[1]} |" for c in LIST["codes"]]
    return "\n".join(out) + "\n"


def short_list():
    out = []
    seen = {}
    for ob in LIST["objects"]:
        out += [f"### {ob['title']}", "", ob["text"], ""]
        out += [f"- signal `{s[0]}`: {s[1]}" for s in ob["signals"]]
        for c in ob["calls"]:
            out.append(f"- `{c['call']}`" + (f" → {c['gives']}" if c["gives"] else "") + f": {text(c)}")
            if "options" in c:
                key = json.dumps(c["options"])
                if key in seen:
                    out.append(f"  - options as for `{seen[key]}`")
                    continue
                seen[key] = c["call"].split("(")[0]
                out += [f"  - `{o['name']}` ({kind(o)}" + (f"; usual {usual(o)}" if usual(o) not in ("", "none", '""') else "") + f"): {text(o)}" for o in c["options"]]
        out.append("")
    s = LIST["list_of_songs"]
    out += ["### A list of songs", "", s["text"], ""] + [f"- `{o['name']}` ({kind(o)}; usual {usual(o)}): {o['text']}" for o in s["options"]]
    out += ["", "### Codes of `last_problem()`, `why()` and `why`", ""] + [f"- `{c[0]}`: {c[1]}" for c in LIST["codes"]]
    return "\n".join(out)


def for_ai_md():
    text = (HERE / "text/for-ai.md").read_text(encoding="utf-8")
    for name in ("hello", "mission", "places"):
        text = text.replace(f"<<{name}>>", (ROOT / f"examples/radio_{name}/main.gd").read_text(encoding="utf-8").strip())
    return text.replace("<<station>>", (ROOT / "examples/radio_station/radio_station.json").read_text(encoding="utf-8").strip()).replace("<<list>>", short_list())


old = []
for file, text in (("docs/api.md", api_md()), ("docs/for-ai.md", for_ai_md())):
    path = ROOT / file
    if not path.exists() or path.read_text(encoding="utf-8") != text:
        old.append(file)
        if "--check" not in sys.argv:
            path.write_text(text, encoding="utf-8", newline="\n")
if "--check" in sys.argv and old:
    sys.exit("Run dev/api/guide.py: " + ", ".join(old))
print("up to date" if not old else "written: " + ", ".join(old))
