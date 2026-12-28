# Use Radio in your mod

**Draft, 28 December 2026. Radio isn't published yet.** What is in here runs outside the game, with DefiladeSE 1.2.1, 1.3.0 and 1.3.2. Nothing of it has run in the real game, and nobody has listened to it.

Defilade - Radio puts a radio on the player's screen and plays the sound of other mods. Your mod can bring a station, play voices and sounds, or ask to play its own music during a mission. Take the first of these three steps that does what you need.

| You want | You need |
| --- | --- |
| a station with your songs on the player's dial | one text file, no code: step 1 |
| voices, rain, sirens, short tones | a few lines: step 2 |
| your own music during a mission | a few more: step 3 |

[api.md](api.md) lists every call. [for-ai.md](for-ai.md) is one file to give to an AI program that writes the mod for you. The four small mods in [examples](../examples) do what is shown here; put sounds of your own in, they come without.

## 1. A station without code

Make a folder in `mods`:

```
my_station/
  mod.json
  radio_station.json
  songs/first.ogg
  songs/second.mp3
```

`mod.json`:

```json
{ "id": "my_station", "name": "My station", "version": "0.1.0", "author": "you",
  "description": "A station for Defilade - Radio.", "requires": ["defilade_radio"],
  "battle_process": "works", "lobby_mods": "visual" }
```

`radio_station.json`:

```json
{ "format": 1, "name": "Winter road", "dial": 71.5,
  "songs": [ { "file": "songs/first.ogg", "title": "The first one", "artist": "Nobody" }, "songs/second.mp3" ] }
```

That is all. The station stands on the dial while your mod is on. `dial` is a wish from 30.0 to 87.5: if the place is taken, the station gets the next free one. If something is wrong with the file, DefiladeSE's log says what and in which line. A song that isn't there is named, too. `"battle_process"` tells DefiladeSE that your mod works with solo battles in a program of their own. A mod without code always does. With code it is a promise: write it only after a try. `"lobby_mods": "visual"` tells our mod manager's modded lobbies that nobody else needs this mod. Without it, the mod counts as needed by everybody, and whoever joins such a lobby is told that it's missing. Write it only if your mod changes nothing but picture and sound: one that also changes the battle must not claim it.

Songs can be .ogg (Vorbis), .mp3, .wav or .qoa, up to 100 MB each and 100 in a station. Turn to your station once and look into the log: a damaged song is only noticed when it is its turn.

Only share songs that you may share.

## 2. Voices and sounds

Every mod finds Radio in the same way. `connect_radio` runs twice at most: once at your start, and again if Radio starts after you or comes back.

```gdscript
extends Node

var api
var radio                          # keep it here: when nobody holds it any more, everything it plays ends
var why := "radio_missing"
var hello


func _mod_init(the_api) -> void:
	api = the_api
	api.on("defilade_radio_here", connect_radio)
	connect_radio()


func _mod_ready(_the_api) -> void:
	if why == "radio_missing":
		api.notify("My mod needs Defilade - Radio. Get it on Nexus Mods, or turn it on under F9.", "warn", 8.0)
	elif why == "radio_too_old":
		api.notify("My mod needs a newer version of Defilade - Radio.", "warn", 8.0)


func connect_radio(_about = null) -> void:
	var ask := {"api": api, "version": 1}
	api.emit("defilade_radio_connect", ask)      # the answer is in `ask` now
	radio = ask.get("radio")
	why = ask.get("why", "radio_missing")
	if radio != null:
		hello = radio.load_sound("sounds/hello.ogg")
		say_hello()                # to hear it at once. Later call it where your mod needs it


func say_hello() -> void:
	if radio != null:
		radio.say(hello, {"by": "radio"})


func _mod_unload() -> void:
	if radio != null:
		radio.close()
```

Tell the player about a missing Radio in `_mod_ready`, not in `_mod_init`: Radio may load after your mod.

More sounds:

```gdscript
var rain = radio.load_sound("sounds/rain.ogg")
radio.play(rain, {"repeat": true, "fade": 3.0, "loudness": 0.5, "pauses": true})     # everywhere, waits in a pause
var siren = radio.load_sound("sounds/siren.ogg")
radio.play(siren, {"at": Vector3(40, 0, 25), "reach": 250.0, "repeat": 6})             # near one place
radio.chime("done")                                                                    # a tone of Radio's own
radio.say(radio.noises("Hold the bridge until dawn.", {"who": "anna"}))                # talks in noises, as in an old game
```

You don't have to wait until a sound is read. Music and sounds get softer by themselves while somebody speaks. The player's volumes count for everything, and you can't change them. Players hear your music at the volume they gave their radio, 40 of 100 at first, so try it at that.

## 3. Your own music during a mission

```gdscript
var music = radio.take_over({
	"title": "The Long Night",                 # the player reads this
	"hide_widget": true,                       # asks to hide the radio on the screen, too
	"lists": {
		"quiet": {"songs": ["music/quiet_1.ogg", "music/quiet_2.ogg"], "shuffle": true, "fade": 1.0},
		"fight": ["music/fight.ogg"],
	},
})
if music != null:
	music.play("quiet")
```

The player is asked once, in words of Radio's: let it, or keep my music. **Don't wait for the answer.** Call `play`, `next`, `stop` and `set_loudness` as your mission needs them. Until there is a yes your music goes on without being heard, and a yes finds it at the right place. After a no it stays silent, and only the music does: voices and sounds always come. So you write one way, not two, and no part of your story may depend on the music.

`music.end()` when the mission is over: the player's radio goes on where it was. If your mod goes away without saying so, Radio does it by itself.

Keep `music` in a member variable, too, to steer it later.

A briefing of your own can show the question itself. Ask with `"own_question": true` and call `music.reply(true)` or `music.reply(false)` when the player presses your button. Only then: an answer that nobody gave is worse than no music. Your open page goes before another mod that Radio is just asking about, and that one is asked about afterwards.

If your mission brings a station that the player may choose or not, no question is needed:

```gdscript
radio.add_station({"name": "Night patrol", "mission": "The Long Night", "dial": 54.5, "songs": ["music/quiet_1.ogg"]})
```

## What the player decides, always

- Yes or no to a takeover, and "Take back" at any time. A no counts until the game is closed.
- Three volumes: music, voices, sounds.
- The player's key (J, if they haven't changed it) brings a hidden radio back.
- In a match each player's radio is their own. Radio sends nothing to others, and nobody else needs your mod's sounds.

## When something goes wrong

- **No call stops your mod.** What can't be done gives `null`, `false` or 0. `radio.last_problem()` gives a code, and DefiladeSE's log has a sentence with your mod's name, also when Radio refuses to connect. Only calls after `close` and noises for a text without a letter say nothing there.
- Connect with `"debug": true` to get every mistake into the log, not only the first 20 in a minute.
- `sound.why()` says why a file can't be played.
- **Radio is switched off while you play:** what you hold goes on answering and does nothing. When Radio is back, `defilade_radio_here` comes and you connect again. Load your sounds anew then.
- **`why` is `no_screen`:** battles can be worked out in a second process without a window. Your mod runs there, too. Say nothing and play nothing there.
- **Radio is too old:** if you use something that is newer than version 1.0 of the API, name its part when you connect (`"needs": ["stations"]`), or ask `radio.info().minor`.

## Which versions fit

`"version": 1` in your question is the version of the API, not of the mod. Whatever is in [api.md](api.md) stays as it is as long as that number is 1. New calls raise the number behind it (`minor`) and carry a "since". Only if something had to work differently would there be a version 2.

## What you see in Defilade Mod Management

- **Write `"requires": ["defilade_radio"]` into your `mod.json`, never `"depends"`.** With `depends`, DefiladeSE doesn't load your mod at all when Radio is missing, so your mod can't tell anybody why. With `requires`, the manager says that your mod needs Radio and offers to turn it on or find it.
- Versions of the manager up to 0.6.1 advise in developer mode to write `depends` instead. Don't follow that here. A later version says it differently.
- For a station without code, developer mode says that there is no `main.gd`. That is on purpose and can stay.
- **Using Radio raises no question** for whoever installs your mod. Tried with the four examples. These would, and Radio doesn't need them: a file outside of your mod's folder, a script out of Radio's folder (nothing there has to be loaded), an address on the internet.
- The manager isn't needed for any of this. A mod that brings a station works without it.
