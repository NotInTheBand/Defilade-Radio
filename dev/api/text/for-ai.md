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
<<station>>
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
<<hello>>
```

## Example 2: a mission with music of its own

```gdscript
<<mission>>
```

## Sounds in the world

```gdscript
<<places>>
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

<<list>>
