# Defilade - Radio: guide for AI programs

You are helping somebody write a mod for the Steam game Defilade that uses the mod "Defilade - Radio". This one file is all you need about Radio. It is a draft of 28 December 2026: Radio isn't published yet, and nothing here has run in the real game. Don't tell the person that something works in the game before they have tried it there.

Radio puts a radio on the player's screen in place of the game's music, and plays the sound of other mods. A mod can bring a station, play voices and sounds, or ask to play its own music during a mission.

## Choose the smallest way

1. **The person only wants their songs on the radio:** write no code. Two text files, see "A station without code".
2. **Voices, sounds in the world, tones:** connect, `load_sound`, `say` or `play`. See "Example 1".
3. **Own music during a mission:** `take_over`. See "Example 2".

Ask the person for the names of their sound files if you don't know them, and never make names up. Only .ogg, .mp3, .wav and .qoa work. They have to lie in the mod's own folder.

## Rules

1. A mod is a folder in `mods` with a `mod.json`. The folder's name is the `id` in it. Scripts are GDScript for Godot 4.7, `main.gd` first. DefiladeSE, the mod loader, calls `_mod_init(api)`, later `_mod_ready(api)`, and `_mod_unload()` at the end.
2. In `mod.json` write `"requires": ["defilade_radio"]`. **Never `"depends"`:** then the mod doesn't load at all without Radio and can't say why.
3. **Never use `preload` or `class_name`.** DefiladeSE compiles scripts from text, and both fail.
4. Find Radio only by the event `defilade_radio_connect`, as in the examples. Never look for its node, never load a file of Radio's.
5. **Keep `radio` in a member variable.** In a local one, everything it began ends when the function does.
6. Check `radio != null` before each use. After that you need no other check: no call crashes or stops the mod, also when Radio is gone. Don't write `is_instance_valid(radio)` around every call.
7. Connect again when `defilade_radio_here` comes, and load the sounds again there. Objects from before do nothing any more.
8. Tell the player about a missing Radio in `_mod_ready`, once, with `api.notify`. Not in `_mod_init`: Radio may load later.
9. If `why` is `"no_screen"`, do nothing and say nothing: the mod is running in a process without a window.
10. Never wait for a sound or for the player's answer. Use a sound at once after `load_sound`, and steer the music at once after `take_over`.
11. No part of a mission may depend on a sound being heard. The player can say no, turn the volume down, or have no Radio. Music is heard at the volume they gave their radio, 40 of 100 at first.
12. Don't call `say`, `play`, `load_sound` or `take_over` in `_process` without a condition. Load once, play once.
13. Only call `reply` from a button that the player has pressed. Never answer for them.
14. Call `radio.close()` in `_mod_unload`.
15. Call `take_over` when your own mission begins, not in every battle: one mod after the other gets its turn, so you would push in front of the mission that the player really started. Call `end()` as soon as it is over.
16. Don't invent calls or options. What isn't in the list below doesn't exist.

## A station without code

`mod.json` needs no `entry` and there is no `main.gd`:

```json
{ "id": "my_station", "name": "My station", "version": "0.1.0", "author": "you",
  "description": "A station for Defilade - Radio.", "requires": ["defilade_radio"],
  "battle_process": "works", "lobby_mods": "visual" }
```

`radio_station.json` beside it:

```json
{
  "format": 1,
  "name": "Example station",
  "dial": 71.5,
  "songs": [
    { "file": "music/first.wav", "title": "The first one", "artist": "Nobody" },
    "music/second.wav"
  ]
}
```

`"battle_process": "works"` tells DefiladeSE that your mod works with solo battles in a program of their own. A mod without code always does. With code it is a promise: write it only after a try.

`"lobby_mods": "visual"` tells our mod manager's modded lobbies that nobody else needs this mod. Without it, the mod counts as needed by everybody, and whoever joins such a lobby is told that it's missing. Write it only if your mod changes nothing but picture and sound: one that also changes the battle must not claim it. The same goes for mods with code.

A mod with code may have this file, too, and then needs no `add_station`. `format` is always 1. `dial` is a wish from 30.0 to 87.5 in steps of 0.5, and may be left out. A song is a file inside the mod's folder, or an object with `file`, `title`, `artist`, `gain`, `from` and `to`.

## Example 1: a voice at a key

`mod.json` of every example with code, with an `id` and a folder name of your own:

```json
{ "id": "my_mod", "name": "My mod", "version": "0.1.0", "author": "you",
  "description": "What it does.", "entry": "main.gd", "requires": ["defilade_radio"] }
```

```gdscript
extends Node
# The smallest mod that uses Radio: F8 plays a voice.

var api
var radio                          # keep it here: when nobody holds it any more, everything it plays ends
var why := "radio_missing"
var hello


func _mod_init(the_api) -> void:
	api = the_api
	api.on("defilade_radio_here", _connect_radio)     # Radio starts after us, or again
	_connect_radio()                                  # Radio is there already
	api.register_hotkey("hello", KEY_F8, "Say hello", _say_hello)


# All mods are there now, so this is the time to tell the player what is missing.
func _mod_ready(_the_api) -> void:
	match why:
		"radio_missing": api.notify("This mod needs Defilade - Radio. Get it on Nexus Mods, or turn it on under F9.", "warn", 8.0)
		"radio_too_old": api.notify("This mod needs a newer version of Defilade - Radio.", "warn", 8.0)


func _connect_radio(_about = null) -> void:
	var ask := {"api": api, "version": 1}
	api.emit("defilade_radio_connect", ask)
	radio = ask.get("radio")
	why = ask.get("why", "radio_missing")
	if radio != null:
		hello = radio.load_sound("sounds/hello.wav")


func _say_hello() -> void:
	if radio != null:
		radio.say(hello, {"by": "radio"})


func _mod_unload() -> void:
	if radio != null:
		radio.close()
```

## Example 2: a mission with music of its own

```gdscript
extends Node
# A mission with music of its own. It asks for the radio once a battle begins, and steers the music without waiting for the answer.
# Somebody who says no hears their own radio, and still every voice.
# This example takes every battle for its own. A real mission calls `begin` when it starts, or it would push in front of others.

var api
var radio
var orders
var music                          # what take_over gave, while the mission runs


func _mod_init(the_api) -> void:
	api = the_api
	api.on("defilade_radio_here", _connect_radio)
	_connect_radio()
	api.register_hotkey("fight", KEY_F7, "Fighting begins", fight_begins)


func _connect_radio(_about = null) -> void:
	var ask := {"api": api, "version": 1, "needs": ["music", "voices"]}
	api.emit("defilade_radio_connect", ask)
	radio = ask.get("radio")
	music = null
	if radio != null:
		orders = radio.load_sound("music/orders.wav")


func _process(_seconds: float) -> void:
	if radio == null:
		return
	if music == null and api.is_in_match():
		begin()
	elif music != null and not api.is_in_match():
		music.end()                    # the player's radio goes on where it was
		music = null


func begin() -> void:
	music = radio.take_over({
		"title": "The Long Night",      # the player reads this in the question
		"hide_widget": true,
		"lists": {
			"quiet": {"songs": ["music/quiet_1.wav", "music/quiet_2.wav"], "shuffle": true, "fade": 1.0},
			"fight": ["music/fight.wav"],
		},
	})
	if music == null:
		api.log_warn("No music: " + radio.last_problem())
		return
	music.play("quiet")
	radio.say(orders, {"by": "radio"})


func fight_begins() -> void:
	if music != null:
		music.play("fight", {"fade": 0.5})


func _mod_unload() -> void:
	if radio != null:
		radio.close()
```

## Sounds in the world

```gdscript
extends Node
# Sounds around: rain everywhere, a siren that is heard near one place, guns now and then far away. They stop in a pause and end with
# the battle.

var api
var radio
var rain
var siren
var guns := []
var playing := false


func _mod_init(the_api) -> void:
	api = the_api
	api.on("defilade_radio_here", _connect_radio)
	_connect_radio()


func _connect_radio(_about = null) -> void:
	var ask := {"api": api, "version": 1}
	api.emit("defilade_radio_connect", ask)
	radio = ask.get("radio")
	playing = false
	if radio == null:
		return
	rain = radio.load_sound("sounds/rain.wav", {"gain": -6.0})
	siren = radio.load_sound("sounds/siren.wav")
	guns = [radio.load_sound("sounds/bang_1.wav"), radio.load_sound("sounds/bang_2.wav")]


func _process(_seconds: float) -> void:
	if radio == null or api.is_in_match() == playing:
		return
	playing = not playing
	if not playing:
		radio.stop_all(2.0)
		return
	radio.play(rain, {"pauses": true, "repeat": true, "fade": 3.0, "loudness": 0.5})
	radio.play(siren, {"pauses": true, "at": Vector3(40, 0, 25), "reach": 250.0, "repeat": 6, "pause": 1.5})
	# One of the two at a time, with 4 to 15 seconds between them.
	radio.play(guns, {"pauses": true, "one": true, "repeat": true, "pause": 4.0, "pause_up_to": 15.0, "loudness": 0.4})


func _mod_unload() -> void:
	if radio != null:
		radio.close()
```

## Somebody talks without a recording

`noises` makes a sound out of a text, and the text stands on the screen until it has been said.

```gdscript
extends Node

var api
var radio
var voices := {}
var label := Label.new()


func _mod_init(the_api) -> void:
	api = the_api
	api.on("defilade_radio_here", _connect_radio)
	_connect_radio()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(label)


func _connect_radio(_about = null) -> void:
	var ask := {"api": api, "version": 1}
	api.emit("defilade_radio_connect", ask)
	radio = ask.get("radio")
	if radio != null:
		voices = radio.noise_voices({"Falcon": {}, "Post": {"kind": "teletype"}})     # no two sound alike


func talk(who: String, text: String) -> void:
	label.text = who + ": " + text                     # always show the text: the player may hear nothing
	if radio == null:
		return
	var how: Dictionary = voices[who].duplicate()      # {"kind", "pitch"}, ready for `noises`
	how["by"] = "radio"
	var said = radio.say(radio.noises(text, how), {"by": "radio", "pauses": true})
	if said != null:
		said.finished.connect(func() -> void:
			if label.text == who + ": " + text:        # nobody has said anything since
				label.text = "")


func _mod_unload() -> void:
	if radio != null:
		radio.close()
```

## The question in a window of your own

Only if the mod shows a briefing before the mission. Otherwise leave `own_question` out, and Radio asks. A page like this goes before another mod that Radio is just asking about.

```gdscript
extends Node

var api
var radio
var music


func _mod_init(the_api) -> void:
	api = the_api
	api.on("defilade_radio_here", _connect_radio)
	_connect_radio()


func _connect_radio(_about = null) -> void:
	var ask := {"api": api, "version": 1}
	api.emit("defilade_radio_connect", ask)
	radio = ask.get("radio")
	music = null


# `row` is the line in the briefing with the two buttons.
func open_briefing(row: Control, let_it: Button, keep_mine: Button) -> void:
	row.visible = false
	if radio == null:
		return
	music = radio.take_over({"title": "The Long Night", "own_question": true, "lists": {"quiet": ["music/quiet_1.ogg"]}})
	if music == null:
		return
	music.play("quiet")                          # not heard before a yes
	row.visible = music.answer() == "asking"     # the player may have decided for every mission already
	music.changed.connect(func() -> void:
		if is_instance_valid(row):               # the briefing may be closed by then
			row.visible = music.answer() == "asking")
	let_it.pressed.connect(func() -> void: music.reply(true))
	keep_mine.pressed.connect(func() -> void: music.reply(false))


func _mod_unload() -> void:
	if radio != null:
		radio.close()
```

## The same music for everybody in a match

Radio sends nothing to other players. If your mod plays in a match and everybody has it, your mod tells the others what to play, in the way it sends everything else, and each player's Radio works out the rest from a number that you choose:

```gdscript
var music = radio.take_over({"title": "Cold Engine", "lists": {"quiet": {"songs": ["music/orders.wav"], "shuffle": true}}})
# On the host: make the number once, and send list and number to the others.
var number := randi()
music.play("quiet", {"seed": number})
# At a player who joined 40 seconds later: the same call, and how long ago it was.
music.play("quiet", {"seed": number, "gone": 40.0})
```

- Without `seed` every computer mixes in an order of its own.
- For somebody who joins late, repeat every call since the last `play` without `after` that began another list, in the same order, each with its own `gone`. Leave out a `play` of the list that was playing already, because it changed nothing. If that list shares a song with the one before it, begin one `play` earlier: a song that plays already goes on.
- Two computers may be a tenth of a second apart. So `next` close to the end of a song can lead to different songs. `stop()` and then `play` with a new `seed` brings everybody to the same one again. `play` alone changes nothing if that list plays already.
- The answer, the volume and "Take back" belong to each player alone. Never send them, and never wait for them.

## What the examples use of DefiladeSE

`api.on(event, function)`, `api.emit(event, Dictionary)`, `api.notify(text, "warn", seconds)` for the player, `api.log_info(text)` and `api.log_warn(text)` for the log, `api.register_hotkey(id, KEY_F8, "What it does", function)`, `api.is_in_match()`. For anything else read DefiladeSE's own guide, don't guess.

## Common mistakes

| Wrong | What happens | Right |
| --- | --- | --- |
| `var radio = ask.get("radio")` inside of the function only | silence: everything ends with the function | a member variable `radio` |
| `"depends": ["defilade_radio"]` | the mod doesn't load without Radio, without a word | `"requires"` |
| `{"mod": api.mod_id, "version": 1}` | `why` is `wrong_request` | `{"api": api, "version": 1}` |
| `load("res://sounds/x.ogg")` or an `AudioStream` given to `say` | `no_sound` | `radio.load_sound("sounds/x.ogg")` |
| `load_sound(api.mod_dir + "/sounds/x.ogg")` | `bad_path` | only the part inside of the mod's folder |
| `await sound.ready` before `say` | waits for ever if it was ready before | just call `say` |
| `if music.answer() == "yes": music.play("quiet")` | silence when the player says yes later | `music.play("quiet")` at once |
| `sound.ready.connect(func(sound): ...)` | an error: signals have no arguments | `sound.ready.connect(func(): ...)` |
| `radio.play(rain)` in every frame | `too_many` after 120 | once, with `"repeat": true` |
| `"volume": 80` | named in the log and left out | `"loudness": 0.8`, 0 to 1 |
| using `hello` from before after Radio came back | nothing is heard | load again in the function that connects |
| showing a message for every code | the player can't do anything about most | only for `radio_missing` and `radio_too_old`. The rest is for the log |

## When it doesn't work

Ask the person for DefiladeSE's log, `defiladese_runtime.log`. Radio writes one sentence there for each mistake, with the mod's name. `"debug": true` beside `"version"` writes all of them, not only the first 20 in a minute.

## Every call

### radio

What you get when you connect, one for each mod. **Keep it in a variable of your mod:** once nobody holds it, everything it began ends.

- signal `closed`: Radio is gone, or your connection was ended.
- signal `volume_changed`: The player moved a volume. Radio applies it by itself, so few mods need this.
- `is_open()` → bool: Whether it still works.
- `info()` → Dictionary: `{"version", "minor", "radio_version", "parts"}`, or `{}` without Radio.
- `has(part)` → bool: Whether this Radio has a part.
- `last_problem()` → String: Why the last call did nothing, as a code, or "".
- `volume(kind)` → float: What the player hears of `"music"`, `"voices"`, `"noises"`, `"sounds"` or `"signals"`, 0 to 1. Only for a mod that shows it: Radio has applied it already.
- `load_sound(file, options = {})` → sound: A file inside of your mod's folder, such as `"sounds/rain.ogg"`. Always gives a sound, which may be used at once, before it has been read.
  - `gain` (a number, -24 to 12; usual 0): Decibels louder or softer.
  - `from` (a number, 0 to 36000; usual 0): Second at which it begins.
  - `to` (a number, 0 to 36000; usual 0): Second at which it ends. 0 is the end of the file.
  - `seconds` (a number, 0 to 36000; usual 0): How long it is heard, if you know. A list of long songs then begins as soon as its first song is read, not all of them.
  - `now` (true or false; usual false): Read it at once, in this picture. Only for a short sound that has to be there now.
  - `title` (a text): What the player reads when it is music. Usually the file's name.
  - `artist` (a text): Who made it, beside the title.
- `load_bytes(bytes, options = {})` → sound: The same from the bytes of a file, a `PackedByteArray`. For many long songs you may give a function instead that reads and returns the bytes. It runs beside the game, perhaps several times: it may touch nothing but the file, and it has to come to an end.
  - options as for `load_sound`
- `check_bytes(bytes)` → Dictionary: Looks through a sound without playing it: `{"why", "kind", "seconds", "rate", "channels"}`. `why` is "" for a good one, or a sentence.
- `say(sound, options = {})` → playing: Somebody says something. Each mod has one voice: a new one ends the one before. Music and sounds get softer meanwhile, by themselves.
  - `by` (one of `near`, `radio`, `shout`, `thought`; usual near): `near` is plain, `radio` sounds like a field radio, `shout` and `thought` are louder and softer.
  - `from` (a number, 0 to 36000; usual 0): Begin at this second.
  - `pauses` (true or false; usual false): Waits while the battle is paused.
  - `loudness` (a number, 0 to 1; usual 1): Of what the player has set.
- `play(sounds, options = {})` → playing: Anything else: a click, rain, a siren in a town. One sound, or an Array of them that play one after the other. At most 16 are heard at a time, the quietest wait.
  - `loudness` (a number, 0 to 1; usual 1): Of what the player has set.
  - `fade` (a number, 0 to 600; usual 0): Seconds until it is that loud.
  - `at` (a Vector3): Where it is. Without it, it is everywhere.
  - `radius` (a number, 0 to 100000; usual 0): Metres around `at` in which it is as loud as at `at` itself.
  - `reach` (a number, 1 to 100000; usual 200): Metres from there until nothing is heard any more.
  - `repeat` (a number or true, 1 to 1000; usual 1): How often, or `true` for until you stop it.
  - `shuffle` (true or false; usual false): Several sounds in another order each time.
  - `one` (true or false; usual false): One of the sounds each time, not all of them.
  - `pause` (a number, 0 to 36000; usual 0): Seconds of silence between two of them.
  - `pause_up_to` (a number, 0 to 36000; usual 0): With it, the silence is as long as chance wants, from `pause` to this.
  - `seed` (a number, from 0; usual -1): The same number gives the same order and silences on every PC. -1: chance.
  - `pauses` (true or false; usual false): Waits while the battle is paused.
  - `starts` (a number, from 0; usual -1): The second of your `clock` at which it began, for a player who joins late. -1: now.
  - `speed` (a number, 0.8 to 1.25; usual 1): Since 1.1. 1.25 is a quarter faster and higher, 0.8 a fifth slower and lower, so that ten steps out of three files don't sound alike. It is over sooner or later with it. An older Radio leaves it out and names it in the log.
- `chime(kind, urgent = false)` → bool: A short tone of Radio's own: `"new"`, `"done"`, `"failed"` or `"ask"`. Never two within a second, except with `urgent`.
- `clock(seconds)`: Only for a mod with a battle time of its own: call it in every step. What has `pauses` then waits while this stands still, and `starts` counts by it. Without it, `pauses` follows the pause of the game.
- `listen_from(where)`: From where sounds with a place are heard, if not from the game's camera: a function that gives `{"at": Vector3, "high": metres above it}`, or null for nowhere. Radio calls it in every picture, so it may follow somebody who walks, and should be quick. Without `side`, nobody hears whether a sound is left or right. Since 1.1 it may also give `"side": true`: left and right are as on the screen then, and `"wide"` is how many metres away a sound comes fully from one side (1 to 10000, usual 60, about 15 for somebody on foot). An older Radio leaves both out. Without an argument the camera counts again.
- `stop_all(fade = 0.0)`: Ends all voices and sounds that your mod began. Not the music of `take_over`.
- `close()`: Ends everything at once. Call it in `_mod_unload`. To go on, connect again.
- `noises(text, options = {})` → sound: A sound that talks this text in short noises, as in an old game, to give to `say`. Ready at once. Null for a text without a letter.
  - `kind` (one of `blip`, `soft`, `mumble`, `gruff`, `squeak`, `robot`, `teletype`, `whisper`): Which noise. Without it, `who` decides.
  - `pitch` (a number, 50 to 200; usual 0): 100 is usual, 50 is low, 200 is high. 0: `who` decides.
  - `who` (a text): A name. The same name always gets the same voice.
  - `by` (one of `near`, `radio`, `shout`, `thought`; usual near): As in `say`. Give both the same.
  - `seconds` (a number, 0 to 600; usual 0): The text has to be done after this time. 0: as long as it takes.
- `noise_times(text, seconds = 0.0)` → PackedFloat32Array: When each letter should appear, in seconds, so that text and noises go together.
- `prepare_noises(options = {})`: These noises will be needed soon. They are made bit by bit, so that the first line doesn't hold up a picture.
  - options as for `noises`
- `noise_voices(people)` → Dictionary: Voices for several people, so that no two sound alike. Give `{"anna": {}, "ben": {"kind": "robot"}}`, get `{"anna": {"kind", "pitch"}, ...}`.
- `take_over(options)` → takeover: Asks the player whether your music may play in place of theirs. For a mission. Don't wait for the answer: steer at once, and your music goes on unheard until there is a yes.
  - `title` (a text): Needed. What the player reads in the question, such as the mission's name.
  - `lists` (a Dictionary): Your music: `{"quiet": ["music/a.ogg", sound], "fight": {"songs": [...], "shuffle": true}}`. See "A list of songs". Without a song that can be played nobody is asked, and `take_over` gives null. A list without any, `{"none": []}`, is silence.
  - `music` (true or false; usual true): false: only the widget is meant, not the music.
  - `hide_widget` (true or false; usual false): Asks to hide the radio on the screen, too. The player's key (J, if they haven't changed it) brings it back at any time.
  - `own_question` (true or false; usual false): You show the question in your own window, such as a briefing, and pass the answer on with `reply`. Then Radio doesn't ask as well.
- `add_station(options)` → station: A station of your own on the player's dial. It asks for nothing, because nobody has to tune in. At most 10 for each mod. Without any code: see "A station without code".
  - `name` (a text): Needed. What stands on the dial.
  - `songs` (an Array): Needed. Up to 100: a file, a sound, or `{"file", "title", "artist", "gain", "from", "to"}`. A file is only read once somebody listens.
  - `dial` (a number, 30 to 87.5; usual 0): The place you would like, in steps of 0.5. If it is taken, the station gets the next free one. 0: anywhere.
  - `mission` (a text): The title of the mission it belongs to. Then the player sees that it goes away with it.
  - `shuffle` (true or false; usual false): In another order each time.
- `rest(on)`: The player's own music waits, for a film or while somebody listens to something in your window. Say `rest(false)` afterwards. The player can go on with their music at any time.
- `make_room(what)` → bool: The radio is in the way of your own window. `true`: your window fills the screen, and the radio stays away until `make_room(false)`. Or an Array of up to 8 `Rect2`, in pixels of the screen, that have to stay free: the radio then stands somewhere else. The music goes on, and the player's key brings a hidden radio back. A mission that wants it hidden asks with `hide_widget` instead.

### A sound

From `load_sound`, `load_bytes` and `noises`. Give it to `say`, `play`, `take_over` and `add_station`, also before it is ready and as often as you like.

- signal `ready`: It has been read, or can't be. Ask `why()`.
- `is_ready()` → bool: It can be played.
- `is_loading()` → bool: It is still being read.
- `why()` → String: Why it can't be played, as a code, or "".
- `seconds()` → float: How long it is heard. Until it is ready, what you said with `seconds`, or 0.
- `kind()` → String: `"ogg"`, `"mp3"`, `"wav"` or `"qoa"`, by what is in it.

### What plays

From `say` and `play`. You don't have to keep it.

- signal `finished`: Once, however it ended: by itself, by `stop`, by the next voice, or because Radio is gone.
- `is_playing()` → bool: It goes on, also while it is still being read, waits for the battle, or is too far away.
- `is_heard()` → bool: It can be heard right now.
- `at()` → float: Seconds into a voice. -1 for anything else.
- `stop(fade = 0.0)`: A voice stops at once.
- `set_loudness(value, fade = 0.0)`: 0 to 1, for a sound from `play`.
- `move_to(place)`: Where a sound with `at` is now. Call it about once a second, it glides there.

### A takeover

From `take_over`. **Call everything at once, without asking for the answer first.** Until a yes and after a no the music goes on unheard, so a later yes finds it where it should be. One for each mod: a new one ends the one before. Of several mods, one after the other has its turn.

- signal `changed`: Another answer. Ask `answer()`.
- signal `song_changed`: Another song, or silence. Ask `playing()`.
- `answer()` → String: `"waiting"` (another mod has its turn), `"asking"`, `"yes"`, `"no"` or `"over"`. No answer counts as no. The player can change their mind at any time.
- `by_setting()` → bool: Whether the answer is the player's setting for every mission, so nobody was asked this time. An editor can then say why its maker hears nothing.
- `is_heard()` → bool: Whether your music can be heard now.
- `hides_widget()` → bool: Whether the radio is hidden for you now.
- `reply(yes)` → bool: Only after `own_question`: what the player pressed in your window. Counts once, while `answer()` is `"asking"`. Never call it by yourself. Where the player has just taken the radio back for the third time or more, a yes counts for nothing for a minute. The same goes for `rest` and for hiding the radio, each by itself.
- `play(list, options = {})` → bool: Plays one of your `lists` in place of what played before. A list that plays already goes on, also with another `seed`: call `stop` first to begin it anew.
  - `fade` (a number, 0 to 60; usual 2): Seconds for the change.
  - `after` (true or false; usual false): Only at the end of the song that plays.
  - `back` (true or false; usual false): Once, and then back to the list that played before.
  - `seed` (a number, from 0; usual -1): The same number gives the same order on every PC. -1: chance.
  - `turn` (a number, 0 to 99; usual 0): With which song a list begins that isn't shuffled, counted from 0.
  - `gone` (a number, 0 to 360000; usual -1): It was asked this many seconds ago, for a player who joins late. -1: now.
- `next(options = {})` → bool: The next song, or what waits for the end of this one.
  - `fade` (a number, 0 to 60; usual 2): Seconds for the change.
  - `gone` (a number, 0 to 360000; usual -1): It was asked this many seconds ago, for a player who joins late. -1: now.
- `stop(options = {})` → bool: Silence, also for the player's own radio. To let that play, use `lend`.
  - options as for `next`
- `set_loudness(value, options = {})` → bool: 0 to 1 of what the player has set, never louder.
  - options as for `next`
- `lend(on = true, options = {})` → bool: The player's own radio plays for a while, your music goes on unheard. `false`: you are back. Meanwhile a `play` with `back` is heard once, and then the player's radio goes on.
  - `after` (true or false; usual false): Only at the end of the song that plays.
- `widget(how)` → bool: `"shown"`, `"hidden"` (only with `hide_widget`) or `"locked"`: no next song and no turning. The volume and "Take back" always work. Without it, a player who turns the knob takes the radio back, and `answer()` is `"no"`.
- `change_list(list_name, list)` → bool: Puts another list in the place of one, or adds one. If it plays, it goes on where it is. For editors.
- `near_end(song, seconds = 4.0)` → bool: To the last seconds of a song of the list that plays, to hear how it goes on. `song` is its `place` in `playing()`. For editors.
- `playing(pauses = false)` → Dictionary: `{"list", "song", "place", "title", "at", "seconds", "since", "rests"}`, also while it isn't heard. `song` counts from 0 in your list, `place` in the order they play now, and `since` is how long the list has played. `{}` is silence. With `true` you also get it in a pause between two songs: then it is about the song that comes, and `rests` says in how many seconds.
- `end()`: The mission is over. The player's radio goes on where it was.

### A station

From `add_station`.

- signal `removed`: It is gone, by you or with Radio.
- `is_there()` → bool: Whether it is on the dial.
- `remove()`: Takes it off the dial.

### A list of songs

An Array of songs, or a Dictionary with `"songs"` and these. A song is a file, a sound, or `{"file", "title", ...}` with the options of `load_sound`.

- `shuffle` (true or false; usual false): In another order each time.
- `once` (true or false; usual false): Once through, then silence.
- `loudness` (a number, 0.01 to 1; usual 1): Of what the player has set.
- `fade` (a number, 0 to 60; usual 0): Seconds in which one song goes over into the next.
- `pause` (a number, 0 to 3600; usual 0): Seconds of silence between two songs.

### Codes of `last_problem()`, `why()` and `why`

- `closed`: Radio or your mod's connection is gone. Connect again when `defilade_radio_here` comes.
- `wrong_value`: Something you gave has the wrong kind, or a name that doesn't exist. The log says which.
- `wrong_request`: `connect` without your own `api` or a version, or a call without something it needs, such as a title or, for `take_over`, a song that can be played. The log says what.
- `radio_too_old`: Only for `why`: this Radio doesn't know the version or a part in `needs`. The log names it, in case it is only misspelled.
- `no_screen`: Only for `why`: this process has no window, such as the one that works out a battle. Nobody would hear anything.
- `bad_path`: The file isn't named as one inside of your mod's folder.
- `wrong_kind`: Neither .ogg, .mp3, .wav nor .qoa, by its name or by what is in it.
- `no_file`: It isn't there or can't be read.
- `too_large`: More than 100 MB, or a text of more than 2,000 letters.
- `damaged`: It can't be played, or isn't an ordinary sound.
- `no_sound`: `say` or `play` got no sound.
- `too_many`: 120 sounds go on already, or there are 10 stations of your mod. Mostly a call that runs in every frame.
- `nothing_to_say`: A text without a single letter, for `noises`.
- `over`: This takeover has ended.
