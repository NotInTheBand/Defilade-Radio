# The files between Radio and our mod manager

For whoever works on Radio or on the Radio page of Defilade Mod Management. A mod that wants to bring music needs none of this, only [quick-start.md](quick-start.md).

They lie in the player's folder, `user://mod_music/defilade_radio/`, outside of every mods folder. So updating or removing Radio never touches a song. The name of the folder can never change after the first release.

| File | Who writes it | What |
| --- | --- | --- |
| `songs/` | the manager | the sounds: `.mp3`, `.ogg` or `.qoa` |
| `covers/<song>.png` | the manager | for its own page |
| `library.json` | the manager | the songs |
| `playlists/<station>.json` | the manager | one station each |
| `moments.json` | the manager | the four parts of Auto, and songs to skip |
| `ask.json` | the manager | "play this now", for a running game |
| `manager.json` | the manager | says that it is there |
| `state.json` | Radio | what is playing, and what went wrong |
| `kept.json` | Radio | where the needle stands, and where each station stopped |
| `removed/` | the manager | what the player took out. Radio never reads it |

- Every file is written beside its place and then renamed, so nobody reads half of one. `format` is 1, and `number` goes up by one with each write.
- Whoever changes a file reads it anew, does one small step on it and keeps the fields it doesn't know.
- Radio looks at time and size about once a second, also during a battle. A change never cuts off the song that is playing, unless that song was taken out.
- Nobody trusts what is in there: names stay inside the folder, texts and lists have limits, and each sound goes through `media.gd`.

## library.json

```json
{"format": 1, "number": 12, "songs": [
  {"id": "3f9a0c1d2e4b5a69", "file": "Night Drive.mp3", "kind": "mp3", "title": "Night Drive", "artist": "", "seconds": 252.4, "gain": -3.5}
]}
```

`id` is the beginning of the file's SHA-256, `file` only a name, `gain` the decibels that make all songs about equally loud.

The station Ambience has a file of the same shape in the mod, `ambience/library.json`, with its `playlist` in it. A song there may have a `moment`: in that part of Auto only those play. Tuned in by hand, all of them do.

## playlists/<station>.json

```json
{"format": 1, "number": 4, "id": "9c1e77ab", "place": 2, "dial": 49.5, "name": "Long nights", "songs": ["3f9a0c1d2e4b5a69"], "shuffle": true, "repeat": "all"}
```

`repeat` is `all`, `one` or `off`. A song that isn't there stays in the list and is skipped, so it is back in its place once somebody puts it back.

## Places on the dial

From 30.0 to 87.5 in steps of 0.5. Ambience has 45.0 for good, and 51.5 to 52.5 stay free. Radio and the manager work the places out in the same way, each time, and never write down a place that had to give way:

1. The player's own stations, in the order of `place`, then `id`. A place that is free is kept, otherwise the next free one above counts, and after 87.5 it goes on at 30.0.
2. Stations of other mods: first all whose wish is free, then the others, each in the order of their ids. So nothing that a mod brings moves a station of the player's.
3. A station of a mission, because it stays only for a while.

Radio can't see a mod that is switched off. So the manager keeps its place free when the player makes or moves a station.

## moments.json

```json
{"format": 1, "number": 2, "moments": {"menu": {"playlist": "9c1e77ab"}, "battle": {"playlist": ""}}, "skip": ["ambience-low-sun"]}
```

The parts are `menu`, `before` (until the first shots), `battle` and `end`. An empty `playlist` is silence. A missing part means Ambience, and so does a station that is gone: once it is back, it plays there again. A station of another mod is named `<id of the mod>/<name of the station>`.

Whether Auto is there at all is a normal setting of the mod, `auto`. Switched off, its parts are kept.

## ask.json and state.json

```json
{"number": 7, "at": 1798426000, "do": "tune", "song": "", "playlist": "9c1e77ab"}
```

`do` is `play`, `pause`, `resume`, `next`, `back` or `tune` (with `auto` for Auto). Each number counts once, and nothing that is older than 15 seconds or than the start of the game. Only `tune` waits for the next start.

`state.json` has `playing`, `playlist`, `tuned`, `dial`, `paused`, `at`, `length`, `moment` and `problems`. `written` is the time, and 0 once the game has closed. `heard` is the last number from `ask.json`. With a mission or another mod there are also `mission`, `title` and `name`, which are strangers' text.
