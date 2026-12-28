extends RefCounted
## What a mod gets from Radio, one for each mod. Keep it in a variable of your mod: once nobody holds it, everything it began ends.
##
## No call ever crashes or stops your mod, also after Radio is gone. What can't be done gives null, false or 0, and `last_problem`
## says why. Every signal comes without arguments. docs/api.md describes all of it.

signal closed                        # Radio is gone, or your mod is. Nothing here does anything any more
signal volume_changed                # the player moved one of the volumes

const KINDS := ["music", "voices", "noises", "sounds", "signals"]
const MOST_PLACES := 8
const CLIP := {"gain": ["a number", 0.0, -24.0, 12.0], "from": ["a number", 0.0, 0.0, 36000.0], "to": ["a number", 0.0, 0.0, 36000.0], "seconds": ["a number", 0.0, 0.0, 36000.0], "now": ["true or false", false], "title": ["a text", ""], "artist": ["a text", ""]}
const SAY := {"by": ["a text", "near", ["near", "radio", "shout", "thought"]], "from": ["a number", 0.0, 0.0, 36000.0], "pauses": ["true or false", false], "loudness": ["a number", 1.0, 0.0, 1.0]}
const PLAY := {"loudness": ["a number", 1.0, 0.0, 1.0], "fade": ["a number", 0.0, 0.0, 600.0], "at": ["a Vector3", null], "radius": ["a number", 0.0, 0.0, 100000.0], "reach": ["a number", 200.0, 1.0, 100000.0],
	"repeat": ["a number or true", 1.0, 1.0, 1000.0], "shuffle": ["true or false", false], "one": ["true or false", false], "pause": ["a number", 0.0, 0.0, 36000.0], "pause_up_to": ["a number", 0.0, 0.0, 36000.0],
	"seed": ["a number", -1.0, 0.0, 9.0e15], "pauses": ["true or false", false], "starts": ["a number", -1.0, 0.0, 1.0e9], "speed": ["a number", 1.0, 0.8, 1.25]}
const NOISES := {"kind": ["a text", "", ["blip", "soft", "mumble", "gruff", "squeak", "robot", "teletype", "whisper"]], "pitch": ["a number", 0.0, 50.0, 200.0], "who": ["a text", ""], "by": ["a text", "near", ["near", "radio", "shout", "thought"]],
	"seconds": ["a number", 0.0, 0.0, 600.0]}
const TAKE := {"title": ["a text", ""], "music": ["true or false", true], "hide_widget": ["true or false", false], "own_question": ["true or false", false]}
const STATION := {"name": ["a text", ""], "mission": ["a text", ""], "dial": ["a number", 0.0, 30.0, 87.5], "shuffle": ["true or false", false]}
const TEXTS := [TYPE_STRING, TYPE_STRING_NAME]
const NUMBERS := [TYPE_FLOAT, TYPE_INT]
const MOST_PLAYING := 120             # as many as around.gd takes
const MOST_LISTS := 10
const MOST_SONGS := 100              # in one playlist

var _door                            # door.gd. May be gone
var _n := 0
var _problem := ""
var _station_call := "add_station"     # what the log calls it: the name of the file, for a station without a script


## False once Radio or your mod is gone. Then ask Radio again when `defilade_radio_here` comes.
func is_open() -> bool:
	return not _one().is_empty()


## {"version", "minor", "radio_version", "parts"}, or {} without Radio.
func info() -> Dictionary:
	return {} if _one().is_empty() else {"version": _door.VERSION, "minor": _door.MINOR, "radio_version": str(_door.api.manifest.get("version", "")), "parts": _door.PARTS.duplicate()}


## Whether this Radio has a part, such as "music". Ask for parts that came after version 1.0.
func has(part: Variant) -> bool:
	return _takes("has", part, TEXTS, "a text") and str(part) in _door.PARTS


## Why the last call did nothing, as a code, or "". A call that worked empties it.
func last_problem() -> String:
	return _problem


## What the player has set for "music", "voices", "noises", "sounds" or "signals", 0 to 1. Radio applies it by itself.
func volume(kind: Variant) -> float:
	if not _takes("volume", kind, TEXTS, "a text"):
		return 0.0
	if not str(kind) in KINDS:
		return _wrong("volume: \"%s\" is none of %s." % [str(kind).left(40), ", ".join(KINDS)], 0.0)
	return _door.channels.volumes[kind] / 100.0


# --- Sounds -------------------------------------------------------------------------------------------

## A file inside of your mod's folder, such as "sounds/rain.ogg". Always gives a sound; ask its `why()` if nothing is heard.
func load_sound(file: Variant, options: Variant = null) -> RefCounted:
	return _load("load_sound", str(file), null, options) if _takes("load_sound", file, TEXTS, "the name of a file as a text") else null


## The same from the bytes of a file, for one that lies elsewhere. Better than the bytes: a function that reads and gives them. It runs
## beside the game, perhaps several times, so it may touch nothing but the file.
func load_bytes(bytes: Variant, options: Variant = null) -> RefCounted:
	if not bytes is PackedByteArray and not bytes is Callable:
		return _wrong("load_bytes: it needs a PackedByteArray, or a function that gives one.", null) if _may("load_bytes") else null
	return _load("load_bytes", "", bytes, options)


## Looks through the bytes of a sound file: {"why", "kind", "seconds", "rate", "channels"}. `why` is "" for one that can be played, else a sentence.
## Takes a moment with a large file, and works on a thread of your own, too.
func check_bytes(bytes: Variant) -> Dictionary:
	if not _takes("check_bytes", bytes, [TYPE_PACKED_BYTE_ARRAY], "a PackedByteArray"):
		return {}
	var x: Dictionary = _door.scripts.media.look_through(bytes)
	return {"why": x.why, "kind": x.get("kind", ""), "seconds": x.get("seconds", 0.0), "rate": x.get("rate", 0), "channels": x.get("channels", 0)}


## Somebody says something. One voice for each mod at a time: a new one ends the one before. Music and sounds get softer meanwhile.
func say(sound: Variant, options: Variant = null) -> RefCounted:
	if not _may("say"):
		return null
	var given := _sounds_of("say", sound)
	if given.is_empty():
		return null
	var o := _read("say", options, SAY)
	o["noises"] = given[0].has_meta("noises")
	return _begin(given.slice(0, 1), o, 0)


## Anything else: a click, rain, a siren in a town. One sound, or a list of them that play one after the other.
func play(sounds: Variant, options: Variant = null) -> RefCounted:
	if not _may("play"):
		return null
	var one := _one()
	var given := _sounds_of("play", sounds)
	if given.is_empty():
		return null
	if one.playing.filter(func(p: RefCounted) -> bool: return p._id > 0).size() >= MOST_PLAYING:
		return _wrong("play: %d are playing already. Is this called in every frame?" % MOST_PLAYING, null, "too_many")
	var o := _read("play", options, PLAY)
	one.next += 1
	o.seed = int(o.seed) if o.seed >= 0.0 else randi()
	if o.starts < 0.0:
		o.starts = maxf(one.deck._battle_time, 0.0)
	return _begin(given, o, one.next)


## A short tone of Radio's own: "new", "done", "failed" or "ask". Never two within a second, except with `urgent`.
func chime(kind: Variant, urgent: Variant = false) -> bool:
	if not _takes("chime", kind, TEXTS, "a text"):
		return false
	var stream: AudioStream = _door.chime.of(str(kind))
	if stream == null:
		return _wrong("chime: \"%s\" is none of %s." % [str(kind).left(40), ", ".join(_door.chime.NOTES.keys())], false)
	_one().deck.signal_with(stream, is_same(urgent, true))
	return true


## Only for a mod with a battle time of its own: what it says, in seconds, in every step. Whatever has "pauses" then waits while this
## stands still, and "starts" counts by it. Without any call, "pauses" follows the pause of the game.
func clock(seconds: Variant) -> void:
	if _takes("clock", seconds, NUMBERS, "a number") and is_finite(seconds):
		_one().own_clock = true
		_one().deck.step(seconds)
		_one().around.step(seconds)


## From where sounds with a place are heard, if not from the game's camera: a function that gives {"at": Vector3, "high": metres above
## it}, or null for nowhere. Then no side is heard, except with "side": true in it (since 1.1): left and right as they are on the
## screen, fully from there at "wide" metres. Without an argument the camera counts again.
func listen_from(where: Variant = Callable()) -> void:
	if _takes("listen_from", where, [TYPE_CALLABLE], "a function"):
		_one().around.ear = where


## Ends all voices and sounds that your mod began. Not the music of `take_over`.
func stop_all(fade: Variant = 0.0) -> void:
	if _takes("stop_all", fade, NUMBERS, "a number"):
		for playing in _one().playing.duplicate():
			playing.stop(fade)


## Ends everything your mod began, at once. Call it in `_mod_unload`. Whoever wants to go on asks Radio again.
func close() -> void:
	if _may("close"):
		_door.close(_n)


# --- Talking noises -----------------------------------------------------------------------------------

## A sound that talks this text in short noises, as in an old game, for `say`. Null for a text without a letter.
func noises(text: Variant, options: Variant = null) -> RefCounted:
	if not _takes("noises", text, TEXTS, "a text"):
		return null
	text = str(text)
	var o := _read("noises", options, NOISES)
	if text.length() > 2000:
		return _wrong("noises: the text is longer than 2000 letters.", null, "too_large")
	var stream: AudioStreamWAV = _door.noises.line(text, _voice(o), o.seconds if o.seconds > 0.0 else INF, o.by)
	if stream == null:
		return _wrong("", null, "nothing_to_say")
	var sound := _new_sound()
	sound.set_meta("noises", true)
	_door.loader.keep(sound, stream, stream.data.size())
	return sound


## When each letter of the text should appear, in seconds, so that text and noises go together.
func noise_times(text: Variant, seconds: Variant = 0.0) -> PackedFloat32Array:
	if not _takes("noise_times", text, TEXTS, "a text") or not _takes("noise_times", seconds, NUMBERS, "a number as its second"):
		return PackedFloat32Array()
	return _door.scripts.noises.times(str(text).left(2000), seconds if seconds > 0.0 and is_finite(seconds) else INF)


## These noises will be needed soon. They are then made bit by bit, or the first line of a voice makes one picture late.
func prepare_noises(options: Variant = null) -> void:
	if _may("prepare_noises"):
		var o := _read("prepare_noises", options, NOISES)
		_door.noises.prepare(_voice(o), o.by)


## Voices for several people, so that no two sound alike: {"anna": {"kind", "pitch"}}. `people`: name -> {} or what you have chosen for them.
func noise_voices(people: Variant) -> Dictionary:
	if not _takes("noise_voices", people, [TYPE_DICTIONARY], "a Dictionary"):
		return {}
	var asked := {}
	for who in people:
		if who is String:
			var own: Dictionary = people[who] if people[who] is Dictionary else {}
			asked[who] = {"noise": own.get("kind"), "noise_pitch": own.get("pitch")}
	return _door.scripts.noises.voices_of(asked, [], null)


# --- The radio ----------------------------------------------------------------------------------------

## Asks to play your music in place of the player's. You may use what it gives at once, without waiting for the answer. See takeover.gd.
func take_over(options: Variant = null) -> RefCounted:
	if not _may("take_over"):
		return null
	var o := _read("take_over", _without(options, "lists"), TAKE, ["lists"])
	if o.title == "":
		return _wrong("take_over: it needs a \"title\", which the player reads.", null, "wrong_request")
	if not o.music and not o.hide_widget:
		return _wrong("take_over: neither music nor the widget is asked for.", null, "wrong_request")
	var made: RefCounted = _door.scripts.takeover.new()
	if not made._begin(self, o, options.get("lists") if options is Dictionary else null):
		return _wrong("take_over: \"lists\" has no song that can be played, so nobody was asked. It needs {\"quiet\": [\"music/quiet.ogg\"]}, or \"music\": false.", null, "wrong_request")
	_door.desk.add(made)
	return made


## A station of your own that the player finds on the dial while your mod wants it. It asks for nothing, because nobody has to tune in.
## {"name", "songs"}: each song a sound or a file. A file is only read once somebody listens.
func add_station(options: Variant) -> RefCounted:
	if not _takes(_station_call, options, [TYPE_DICTIONARY], "a Dictionary"):
		return null
	var o := _read(_station_call, _without(options, "songs"), STATION, ["songs"])
	var songs := _songs_of(_station_call, options.get("songs"), true)
	if o.name == "":
		return _wrong("%s: it needs a \"name\"." % _station_call, null, "wrong_request")
	if songs.is_empty():
		return _wrong("%s: it needs \"songs\" with at least one song." % _station_call, null, "wrong_request")
	if _one().lists.size() >= MOST_LISTS:
		return _wrong("add_station: there are %d already." % MOST_LISTS, null, "too_many")
	var made: RefCounted = _door.scripts.playlist.new()
	made._door = _door
	made._n = _n
	made._name = o.name
	made._songs = songs
	made._mission = o.mission
	made._dial = snappedf(o.dial, 0.5)
	made._shuffle = o.shuffle
	_one().lists.append(made)
	_door.desk.look()
	return made


## The player's music waits, for a film or while somebody listens to something in your window. The player can go on with it at any time.
func rest(on: Variant) -> void:
	if _takes("rest", on, [TYPE_BOOL], "true or false"):
		var one := _one()
		if not on:
			one.rests_refused = false      # the player has gone on with their music: only a new wish counts
		one.rests = on and not one.rests_refused and not _door.desk.is_enough(_n, "rest")
		_door.desk.look()


## The radio is in the way of your own window. `true`: your window fills the screen, so the radio stays away until `false`. Or an Array of up
## to 8 Rect2 in pixels of the screen that you need, and it stands somewhere else. The music goes on, and the player's key brings it back.
func make_room(what: Variant) -> bool:
	if not _may("make_room"):
		return false
	if what is Array:
		what = what.filter(func(r: Variant) -> bool: return r is Rect2 and r.is_finite() and r.has_area()).slice(0, MOST_PLACES) if what.size() <= MOST_PLACES * 10 else []
	elif not what is bool:
		return _wrong("make_room: it needs true, false or an Array of Rect2.", false)
	var one := _one()
	if is_same(what, true):
		what = not one.room_refused and not _door.desk.is_enough(_n, "hide")
	else:
		one.room_refused = false       # your window was closed, so the next one is a new wish
	one.room = what
	_door.desk.look()
	return true


# --- For Radio itself ---------------------------------------------------------------------------------

func _one() -> Dictionary:
	return _door.entry(_n) if is_instance_valid(_door) else {}


func _close() -> void:
	closed.emit()


func _may(_call: String) -> bool:
	_problem = "" if not _one().is_empty() else "closed"
	return _problem == ""


# Whether the call may go on with this value. A type in the call itself would let Godot refuse it before we could say a word.
func _takes(call_: String, value: Variant, kinds: Array, what: String) -> bool:
	if not _may(call_):
		return false
	if typeof(value) in kinds:
		return true
	return _wrong("%s: it needs %s, not %s." % [call_, what, "null" if value == null else type_string(typeof(value))], false)


func _wrong(text: String, out: Variant, code := "wrong_value") -> Variant:
	_problem = code
	if text != "":
		_door.tell(_n, text)
	return out


func _read(call_: String, options: Variant, known: Dictionary, also := []) -> Dictionary:
	return _door.options.read(call_, options, known, func(text: String) -> void: _wrong(text, null), also)


static func _without(options: Variant, name_: String) -> Variant:
	if not options is Dictionary:
		return options
	var out: Dictionary = options.duplicate()
	out.erase(name_)
	return out


# The folder of the mod, as DefiladeSE knows it.
func _folder() -> String:
	var se = _door.api.get_se() if is_instance_valid(_door) else null
	var mods: Variant = se.get("mods") if is_instance_valid(se) else null
	var one := _one()
	return str(mods[one.mod].get("dir", "")) if not one.is_empty() and mods is Dictionary and mods.get(one.mod) is Dictionary else ""


func _new_sound() -> RefCounted:
	var made: RefCounted = _door.scripts.sound.new()
	made._n = _n
	return made


func _load(call_: String, file: String, bytes: Variant, options: Variant, later := false) -> RefCounted:
	if not _may(call_):
		return null
	var o := _read(call_, options, CLIP)
	var sound := _new_sound()
	sound._file = _folder().path_join(file) if file != "" else ""
	if bytes is Callable:
		sound._reader = bytes
	elif bytes != null:
		sound._bytes = bytes
	sound._title = o.title if o.title != "" else _door.options.plain(file.get_file().get_basename())
	sound._artist = o.artist
	sound._given = file.left(200) if file != "" else sound._title
	sound._seconds = o.seconds
	sound._clip = {"gain": o.gain, "from": o.from}
	if o.to > 0.0:
		sound._clip["to"] = o.to
	var why: String = _door.loader.why_no_path(file) if call_ == "load_sound" else ""
	if why == "" and call_ == "load_sound" and _folder() == "":
		why = "bad_path"
	if why != "":
		sound._why = why
		sound._state = sound.BAD
		_wrong("%s: %s (%s)." % [call_, why, file.left(200)], null, why)
	elif o.now:
		_door.loader.read_now(sound)
		_problem = sound._why
	elif not later:
		_door.loader.want(sound)
	return sound


func _is_sound(what: Variant) -> bool:
	return is_instance_valid(what) and what is RefCounted and what.get_script() == _door.scripts.sound


func _sounds_of(call_: String, given: Variant) -> Array:
	var out: Array = given if given is Array else [given]
	out = out.filter(_is_sound)
	if out.is_empty():
		return _wrong("%s: it needs a sound from load_sound, load_bytes or noises." % call_, [], "no_sound")
	if out.all(func(s: RefCounted) -> bool: return s.why() != ""):
		return _wrong("%s: none of these can be played (%s)." % [call_, out[0].why()], [], out[0].why())
	return out.slice(0, MOST_SONGS)


# Songs may be sounds or files, or {"file", "title", ...}. `later`: a file is read once somebody asks for its stream.
func _songs_of(call_: String, given: Variant, later := false) -> Array:
	var out := []
	var problem := _problem              # the first thing that was wrong is what `last_problem` says in the end
	if given != null and not given is Array:
		_wrong("%s: \"songs\" has to be an Array." % call_, null)
	for song in given if given is Array else []:
		if song is String or song is Dictionary and song.get("file") is String:
			song = _load("load_sound", song if song is String else song.file, null, null if song is String else _without(song, "file"), later)
		if _is_sound(song):
			out.append(song)
			if later and song.is_loading() and not _is_there(song):
				_wrong("%s: %s isn't there." % [call_, song._given], null, "no_file")
		else:
			_wrong("%s: a song has to be a file or a sound from load_sound." % call_, null)
		if problem == "":
			problem = _problem
		if out.size() >= MOST_SONGS:
			break
	if problem != "":
		_problem = problem
	return out


# False if we know already that nothing will come of it. A path that was refused is never looked at.
func _is_there(sound: RefCounted) -> bool:
	return sound.is_ready() or sound.is_loading() and (sound._file == "" or FileAccess.file_exists(sound._file))


func _voice(o: Dictionary) -> Dictionary:
	var voice: Dictionary = _door.scripts.noises.voice_of({}, o.who)
	if o.kind != "":
		voice.kind = o.kind
	if o.pitch > 0.0:
		voice.pitch = int(o.pitch)
	return voice


func _begin(sounds: Array, o: Dictionary, id: int) -> RefCounted:
	var one := _one()
	if id == 0:
		for other in one.playing.duplicate():
			if other._id == 0:
				other.stop()
	var made: RefCounted = _door.scripts.playing.new()
	made._door = _door
	made._n = _n
	made._id = id
	made._sounds = sounds
	made._o = o
	one.playing.append(made)
	made._look()                         # at once, if it is ready
	return made
