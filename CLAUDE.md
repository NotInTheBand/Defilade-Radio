# Defilade - Radio

A mod for the Steam game Defilade: a radio on the game's screen in place of the game's music. Every playlist is a station with a frequency. It also plays the sound of The Scenario Box's missions.

**State (28 December 2026): being built, not published. Nothing of it has run in the real game.** It was only tried in a made-up game, with test tones. Only the static and a recording of turning the knob were listened to.

**This repository is public.** Never commit any of these, or put them in an issue or pull request:

- Anything from inside the game's files: code, data, sounds, or descriptions of how it works inside. The only names from the game allowed here are those the mod itself has to use. A comment says what our code does, not how the game does it.
- Songs. The station Ambience gets its songs only in the download. Test tones and other placeholders stay out of `defilade_radio/`, too.
- Faults of the game or of other people's mods.
- Names of players, logs, or anybody's private email address. Commit with a noreply address.

A release, a tag, a download, or a page anywhere else needs the user's yes each time.

## Layout

`defilade_radio/` is the mod, exactly as players copy it into `mods`. The folder's name has to match the `id` in `mod.json`, and players' settings are kept under it, so don't change it.

| File | Does |
| --- | --- |
| `main.gd` | puts the parts together, looks at game and files, puts everything back at the end |
| `stations.gd` | the dial: which station is on, which song comes next, also with a mission's or another mod's station on it. Knows no file, no sound, no game |
| `tuner.gd` | whoever turns, presses or starts a match says it here. It decides which song is fetched and played |
| `guests.gd` | stations of other mods and of missions, from the API onto the dial |
| `kept.gd` | what is still known after a restart: `kept.json`, written only by the mod and trusted by nobody |
| `moments.gd` | the four lines of Auto: `menu`, `before`, `battle`, `end`, each once in a match, only forward |
| `songs.gd` | reads songs and stations from the disk and makes a song ready, always on another core |
| `player.gd` | plays, on two channels of its own: fades, static, softer while somebody speaks. Never set the loudness of a channel itself in each picture: it jumps there and clicks. Players and `AudioEffectAmplify` glide |
| `game.gd` | the only file that touches the game |
| `api/` | the part for other mods. `door.gd` answers them, `desk.gd` holds what they want from the radio and the player's answer |
| `hands.gd` | the key J, and what the arrows, the wheel, 1 and 2 mean while it is held |
| `window/window.gd` | the radio on the screen, an ammunition tin: what is open, what the mouse does, where it stands. Its top says what it gets to show (`show_`) and what it says (`said`) |
| `window/view.gd` | the only one that puts together what the window shows, from the parts of the radio |
| `window/tin.gd`, `look.gd`, `dial.gd` | draws it and says what lies under the mouse; pictures, fonts and measures; numbers of the dial. No logic knows the size of a picture |
| `art/` | one picture for each piece, all in one frame, and `tin.json` with the places. `dev/art` draws them; an image program painted over those drawings and kept outlines and places |
| `text/`, `words.gd` | every word that players read in the game |
| `beside.gd` | the radio beside others: whose key J is, where on the screen there is room, whether another mod already plays music in the main menu. Only looks, changes nothing of others |
| `jobs.gd` | work beside the picture, one job after another |
| `media.gd` | looks through every sound before the engine gets it: the player's songs, missions and other mods. The same as in The Scenario Box |
| `engine/` | plays what missions and other mods hand over. Its sounds go through `media.gd`, too |
| `manager_page.json` | tells our mod manager to show its page for songs and stations. Without it the manager shows nothing for Radio |

The player's own songs and stations lie in `user://mod_music/defilade_radio/`, which our mod manager writes. `docs/files.md` has every file, field and rule of it. Change it together with the manager's side, and read on with what older versions wrote.

## Checks

`godot --path dev/window` shows the window without game and music, `-- --pictures=<folder>` saves a picture of each state, and `-- --try` presses everything (`dev/check.py` does that, too). After a change to `window/`, look at the pictures, also with `--resolution 1280x720`.

`python3 dev/check.py` runs all of them in about a minute, `--only radio` those with that in their name, and `--released` also runs them in the kind of Godot that players have. Run it before pushing. GitHub runs it for every pull request, on Windows too.

- `dev/tests/*.gd`: a file begins with `extends "res://help.gd"`, and each function `test_...` in it runs in a program of its own, with a folder of its own for the player's files. `help.gd` says what a test can do: start Radio, write what the manager writes, press keys, wait. A file with `extends SceneTree` brings everything itself.
- `dev/tests/dial.gd` turns the tin with the mouse and does everything else at random, with other mods, battles and restarts. `SEED=<number>` gives another order. Run it after changes to the dial, the tuner, the guests or the window.
- `dev/tests/noises.gd` and `around.gd` are the tests from The Scenario Box for the files that came from there. `noises.gd` also compares the talking noises and tones with how they were on 28 December 2026, bit by bit: they were heard and liked, so change them only on purpose.
- `dev/stand_in/`: the made-up game and a made-up DefiladeSE. When a part starts to use something new of the game, add the name there with our own simple behaviour.
- `defilade_radio/api/`, `defilade_radio/engine/`: what other mods use, and the players behind it. `api/door.gd` lets them in, `api/desk.gd` is for our own window. Every public name, option and code stands in `docs/api.json`: change it there together with the code, then run `python3 dev/api/guide.py`, which makes `docs/api.md` and `docs/for-ai.md` (its text is in `dev/api/text/`). Within version 1 nothing changes its meaning or goes away. A new call raises `MINOR` and gets its `since`. No guide goes into `defilade_radio/`: mod managers read code in it as a script.
- `dev/api/`: tries of the API with a small stand-in of its own, `python3 dev/check.py --only api`. They also run the examples and the code in the guides.
- `dev/tones/`: test tones. In a check they stand where the songs of Ambience will be.
- `dev/static.py` made `defilade_radio/sounds/static.ogg`, the noise between stations. It is plain noise of our own.
- `examples/`: small mods that use Radio's API. The checks copy them beside Radio: `se.start(mods.path_join("<folder>"))`.
- `pack.py` makes the download in `build/`, with `--songs <folder>` the one with Ambience. `--stations <folder>` packs further stations of ours, too, each a mod of its own without code: one .zip for each, and one with everything. `README-station.txt` becomes their `README.txt`. After a change run `dev/pack_try.py`.
- `dev/ambience.py <folder with songs> <new folder>` makes that folder, or with `--station`, `--style` and `--dial` any other station of ours as a mod without code (`defilade_radio_<style>`): equally loud, without silence at the ends, as .ogg, with `library.json`. Its four numbers for loudness are the manager's, so change them only together.
- `dev/tests/clicks.gd` listens for clicks. The volume of a channel jumps, so whatever changes loudness while something plays does it with a player's own volume or an `AudioEffectAmplify` behind the limiter.

What passes there worked in a made-up game. Say so, and never that it works in Defilade.

## Rules

- **The radio plays the station it is tuned to. Only Auto follows the match.** The knob turns freely, with static between the stations. Forward and back go to the nearest station in that direction.
- **Who may move the needle:** the player. The radio moves it by itself only if its station is gone or Auto is switched off, and goes back once that station is there again (`wish`, `by_itself` in `stations.gd`). A choice of the player's always ends that.
- How far the hand reaches and how wide the dial is comes from one place, `reach_of` and `band` in `stations.gd`, for sound and picture alike. The dial grows by itself with the outermost station.
- Everything that turns, tunes or plays goes through `tuner.gd`, also in a test. Whoever changes `stations.gd` past it leaves music, window and `state.json` behind.
- Only the player hears their radio. Send nothing, and leave the game's online checks alone. Advise, never block.
- The mod works without our mod manager. Only own songs and stations need it.
- Every name of the game goes into `NEEDS` in `game.gd`, because the released game skips a missing one and says nothing.
- A value read from the game may have been deleted: `is_instance_valid(v)` comes before `is`, `as` and any call.
- No `class_name` and no `preload`: DefiladeSE loads the scripts from text.
- Everything in a file or a message from another mod can be wrong or hostile. A sound goes through `media.gd` before the engine gets it. Never `load()` what somebody else names.
- Reading a file, checking a sound and writing go through `jobs.gd`, never into a picture. An .mp3 is cut where it goes on (`_rest_of`), because looking for a place in one makes the picture stand still.
- The game's own music is held back in every picture and given back in `_mod_unload`, at once. Channels of ours stand behind all of the game's.
- Use our own dice (`_dice`), never the game's shared random numbers.
- `"battle_process": "works"` goes into `mod.json` only after a try in the real game.
- The key goes through `is_ours` in `beside.gd`: an order that the player has put on it in the game, or a mod that had it first, goes before the radio. A window of ours lies on layer 50 and gets its place from `place` there.
- Texts say only what was tried, and where. Plain words, no long dashes.
- Version: 0.1.0 until it is published, then the smallest step each time.
- Licence: GPL 3.0 only. `defilade_radio/LICENSE` is a copy of `LICENSE`.
