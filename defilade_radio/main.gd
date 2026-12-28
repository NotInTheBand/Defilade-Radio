extends Node
## Defilade - Radio. Puts the parts together: what the game does (game.gd, moments.gd), what is tuned in and played (tuner.gd,
## stations.gd), where it lies (songs.gd), how it sounds (player.gd), the key (hands.gd), and what other mods do with the
## radio (api/door.gd; api/desk.gd says who has it). What the player sees is in window/: main.gd hands it a view and hears what was pressed.

const PARTS := ["words", "jobs", "songs", "stations", "kept", "tuner", "moments", "player", "game", "hands", "beside", "guests"]
const OF_WINDOW := ["window", "look", "dial", "tin", "view"]     # in window/
const RULES := {"Ask me": "ask", "Always let them": "always", "Keep mine": "never"}      # what F9 shows
const EVERY := 0.2                   # seconds between two looks at the game
const LOOKS := 1.0                   # and at the files
const WRITES := 5.0
const WRITES_NOW := 0.3              # after a change: a knob that is turned doesn't write in every picture

var folder := "user://mod_music/defilade_radio"
var api: Object
var s := {}                          # the scripts
var jobs: Node
var songs: RefCounted
var stations: RefCounted
var kept: RefCounted
var tuner: RefCounted
var moments: RefCounted
var player: Node
var game: RefCounted
var hands: Node
var window: CanvasLayer
var door: Node                       # for all other mods, The Scenario Box among them
var desk: Node
var words: RefCounted
var view: RefCounted
var beside: RefCounted
var guests: RefCounted
var _since_look := 0.0
var _since_files := 99.0
var _since_wrote := 0.0
var _looking := false
var _heard_ask := 0
var _began := 0.0
var _files_problems := []
var _is_off := false
var without_screen_too := false       # only a try sets it: run although nothing can be heard


func _mod_init(the_api: Object) -> void:
	api = the_api
	var door_script: GDScript = api.load_script("api/door.gd")
	if door_script == null:
		_stay_off("api/door.gd")
		return
	door = door_script.new()
	door.without_screen_too = without_screen_too
	add_child(door)
	door.setup(api, "")
	if DisplayServer.get_name() == "headless" and not without_screen_too:
		_is_off = true                   # the battle's own process: nobody hears it, and it has no files to touch. Other mods only learn that
		set_process(false)
		door.open()
		return
	if door.broken != "":
		_stay_off(door.broken)
		return
	desk = door.desk
	_began = Time.get_unix_time_from_system()
	process_mode = Node.PROCESS_MODE_ALWAYS
	for file in PARTS + OF_WINDOW.map(func(one: String) -> String: return "window/" + one):
		var name_: String = file.get_file()
		s[name_] = api.load_script(file + ".gd")
		if s[name_] == null:
			_stay_off(file + ".gd")
			return
	jobs = _add("jobs")
	songs = s.songs.new()
	songs.media = door.scripts.media
	songs.folder = ProjectSettings.globalize_path(folder)
	songs.ambience = api.resolve_path("ambience")
	stations = s.stations.new()
	kept = s.kept.new()
	moments = s.moments.new()
	game = s.game.new()
	player = _add("player")
	player.voices = s.game.VOICES
	door.channels.game_voices = s.game.VOICES
	jobs.run(func() -> Variant:
		var got: AudioStream = door.scripts.media.sound_from(FileAccess.get_file_as_bytes(api.resolve_path("sounds/static.ogg"))) if FileAccess.file_exists(api.resolve_path("sounds/static.ogg")) else null
		if got != null and "loop" in got:
			got.loop = true
		return got, func(got: Variant) -> void: player.static_sound = got)
	tuner = s.tuner.new()
	tuner.stations = stations
	tuner.kept = kept
	tuner.player = player
	tuner.jobs = jobs
	tuner.prepare = songs.prepare
	tuner.begin()
	tuner.changed.connect(func() -> void:
		_show()
		_to_write = true)
	player.volume = clampf(float(api.register_setting("volume", {"type": "float", "label": "Your music", "min": 0, "max": 100, "step": 5, "default": 40})) / 100.0, 0.0, 1.0)
	tuner.use_auto(api.register_setting("auto", {"type": "bool", "label": "Auto changes the music with the match", "default": true}) != false)
	beside = s.beside.new()
	beside.setup(api)
	beside.kept_free = func() -> Array:
		var places: Variant = desk.room()
		return places if places is Array else []         # true, for all of the screen, is in `hides`
	hands = _add("hands")
	hands.is_ours = beside.is_ours
	hands.is_asked = desk.asks
	hands.answered.connect(func(yes: bool) -> void: _do("let it" if yes else "keep my music", false))
	hands.is_typing = func() -> bool: return game.is_typing(get_viewport())
	hands.tapped.connect(func() -> void:
		if beside.is_covered(window):
			return                       # below a page nobody would see what the key did, only later that the radio isn't as they left it
		if desk.hides():
			desk.show_again()            # brought back by the player, it stays, but only this time
			window.set_open(true)
		else:
			window.toggle())
	hands.next_song.connect(func() -> void: _do("next", null))
	hands.tuned.connect(func(way: int) -> void: _do("forward" if way > 0 else "back", null))
	hands.louder.connect(func(steps: int) -> void:
		set_volume(player.volume + steps * 0.05)
		window.volume_changed())
	words = s.words.new()
	words.setup(api.resolve_path("text"), TranslationServer.get_locale())
	view = s.view.new()
	window = _add("window")
	window.place_of = func(size: Vector2, screen: Vector2, edge: Vector2) -> Vector2: return beside.place(size, screen, _game_now(), edge)
	window.build(s, api.resolve_path("art"), words.say)
	beside.leave_alone(window)
	beside.say = words.say
	beside.note = window.note
	for problem in window.look.problems:
		api.log_error(problem)
	window.said.connect(_do)
	tuner.passed_over.connect(_tell_passed_over)
	hands.window = window
	# Our mod manager reads these lines as text, so every label and number stands there plainly.
	_others.voices = float(api.register_setting("voices", {"type": "float", "label": "Mission voices", "min": 0, "max": 100, "step": 5, "default": 100}))
	_others.sounds = float(api.register_setting("sounds", {"type": "float", "label": "Mission sounds", "min": 0, "max": 100, "step": 5, "default": 80}))
	_set_volumes()
	_written = _volumes()
	desk.rule = RULES.get(str(api.register_setting("missions", {"type": "choice", "label": "Missions with their own music", "options": ["Ask me", "Always let them", "Keep mine"], "default": "Ask me"})), "ask")
	_rule = desk.rule
	guests = s.guests.new()
	guests.setup(desk, tuner)
	desk.changed.connect(_desk_changed)
	_fit_window("size", api.register_setting("size", {"type": "float", "label": "Size of the radio in %", "min": 80, "max": 150, "step": 5, "default": 100}))
	_fit_window("slips", api.register_setting("slips", {"type": "bool", "label": "While the radio is hidden, show the name of a new song", "default": true}))
	_fit_window("calm", api.register_setting("calm", {"type": "bool", "label": "Less motion", "default": false}))
	_fit_window("plain", api.register_setting("plain", {"type": "bool", "label": "Printed letters on the radio instead of handwriting", "default": false}))
	api.on("setting_changed", _setting_changed)
	door.open()
	jobs.run(_read_kept, func(got: Variant) -> void:
		tuner.remember(got)
		_heard_ask = kept.heard
		_open_as_left())


func _stay_off(file: String) -> void:
	api.log_error("The radio stays off: %s can't be read." % file)
	_is_off = true
	set_process(false)


func _add(name_: String) -> Node:
	var made: Node = s[name_].new()
	add_child(made)
	return made


# --- What the player does -----------------------------------------------------------------------------

func _do(what: String, value: Variant) -> void:
	match what:
		"turn_to", "forward", "back", "station":
			if not _gets_it_back():
				return
			match what:
				"turn_to": tuner.turn_to(value)
				"forward": tuner.seek(1)
				"back": tuner.seek(-1)
				"station": tuner.tune(value)
			_hear_others()
		"next":
			if desk.has_music():
				desk.next()              # nothing, while the mission has locked it
			else:
				tuner.next_song()
		"pause": player.pause(not player.is_paused())
		"volume":
			if value.which == "music":
				set_volume(value.to / 100.0)
			else:
				_others[value.which] = clampf(value.to, 0.0, 100.0)
				_set_volumes()
				_since_louder = 0.0
				_show()
			return
		"let it": desk.decide(true, value is bool and value)       # the value: for every mission
		"keep my music": desk.decide(false, value is bool and value)
		"take back": desk.take_back()
		"opened":
			kept.open[_where()] = value
	_show()
	_to_write = true


# Whoever tunes in a station wants to hear it, so a mission that steers has to let go. "Let it steer again" stands on the radio
# afterwards. False: the mission has locked the radio, and only the button takes it back.
func _gets_it_back() -> bool:
	if desk.is_locked:
		return false
	if desk.has_music():
		desk.take_back()
	return true


var _to_write := false                # something has changed since state and memory were written
var _since_louder := 99.0


var _others := {"voices": 100.0, "sounds": 80.0}      # what missions and other mods are heard with, 0 to 100


func volumes() -> Dictionary:
	return {"music": player.volume * 100.0, "voices": _others.voices, "sounds": _others.sounds}


func _set_volumes() -> void:
	desk.set_volumes(volumes())


func set_volume(to: float) -> void:
	if not is_finite(to):
		return                           # clampf lets it through, and the channel would stay silent
	player.volume = clampf(to, 0.0, 1.0)
	_set_volumes()
	_since_louder = 0.0                  # the setting is written once the wheel rests: DefiladeSE writes its file each time
	_show()


func _volumes() -> Dictionary:
	return {"volume": roundi(player.volume * 100.0), "voices": roundi(_others.voices), "sounds": roundi(_others.sounds)}


func _write_volume() -> void:
	var now := _volumes()
	for key in now:
		if now[key] != _written.get(key):
			_written[key] = now[key]
			api.set_setting(key, now[key])


var _written := {}                       # the volumes as they stand under F9


func _setting_changed(mod_id: Variant, key: Variant = null, value: Variant = null) -> void:
	if mod_id is Dictionary:
		key = mod_id.get("key")
		value = mod_id.get("value")
		mod_id = mod_id.get("mod_id")
	if str(mod_id) != str(api.mod_id):
		return
	var is_number: bool = (value is float or value is int) and is_finite(float(value))
	if key == "volume" and is_number:
		_written[key] = roundi(float(value))
		if roundi(player.volume * 100.0) != roundi(float(value)):
			set_volume(float(value) / 100.0)
	elif _others.has(key) and is_number:
		_written[key] = roundi(float(value))
		_others[key] = clampf(float(value), 0.0, 100.0)
		_set_volumes()
	elif key == "missions" and value is String:
		desk.rule = RULES.get(value, "ask")
	elif key == "auto" and value is bool:
		tuner.use_auto(value)
		_hear_others()
		_show()
	elif key in ["size", "slips", "calm", "plain"]:
		_fit_window(key, value)
	elif key == "key":
		beside.choose(str(value))
		_show()                              # the tag on the handle names the key


func _fit_window(key: String, value: Variant) -> void:
	match key:
		"size":
			window.size = clampf(float(value) / 100.0, 0.8, 1.5) if value is float or value is int else 1.0
			window.place()
		"slips": window.has_slips = value != false
		"calm": window.is_calm = value == true
		"plain":
			window.look.use_plain(value == true)
			window.place()


# --- Missions and other mods --------------------------------------------------------------------------------

# Another mod has asked for the radio, got it, or let go of it. Its stations go through guests.gd.
func _desk_changed() -> void:
	if desk.rule != _rule:               # the player said "for every mission"
		_rule = desk.rule
		api.set_setting("missions", RULES.find_key(_rule))
	_silence()
	window.make_room(is_same(desk.room(), true))
	_show()


var _rule := "ask"


# As the player knows the mod.
func name_of(mod: String) -> String:
	var se: Variant = api.get_se()
	var mods: Variant = se.get("mods") if is_instance_valid(se) else null
	var about: Variant = mods[mod].get("manifest") if mods is Dictionary and mods.get(mod) is Dictionary else null
	return about.name if about is Dictionary and about.get("name") is String else mod


# Ours is silent while a mission has the music, while a mod asks for silence, and while another mod plays in the main menu.
func _silence() -> void:
	player.mute_to = 1.0 if desk.has_music() or desk.rests() or _plays_too != "" else 0.0


# A mod that brings music of its own for the main menu goes first there, as long as the radio is on Auto, or on a station where it
# went by itself. Whoever tunes in a station hears the radio.
func _hear_others() -> void:
	var now := ""
	if stations.is_unchosen() and moments.now == "menu":
		now = beside.other_music()
	if now == _plays_too:
		return
	_plays_too = now
	if now != "":
		window.note(words.say("note.others", {"mod": now}), words.say("note.others.about"))
	_silence()
	_show()


var _plays_too := ""                     # name of that mod


# --- The game --------------------------------------------------------------------------------------------

func _game_now() -> Variant:
	var g: Variant = api.get_game()
	return g if is_instance_valid(g) and _knows(g) else null


func _process(seconds: float) -> void:
	var g: Variant = _game_now()
	# Paused by the player counts as playing: whoever turns the radio down doesn't want the other music.
	# Static between two stations counts, too. Only without a single song is the game's own music there.
	if stations.has_the_music():
		game.hold_music(api.get_game())     # also when an update took away what Auto needs, or both would play
	else:
		game.give_music_back(g)
	player.is_open = window.is_open
	player.others_speak = desk.speaks
	guests.tick()
	tuner.tick(seconds)
	if _since_louder < 0.5 and _since_louder + seconds >= 0.5:
		_write_volume()
	_since_louder += seconds
	_since_look += seconds
	if _since_look >= EVERY:
		_since_look = 0.0
		_look(g)
	_since_files += seconds
	if _since_files >= LOOKS and not _looking:
		_since_files = 0.0
		_hear_others()
		_looking = true
		jobs.run(_look_at_files, _files_seen)
	_since_wrote += seconds
	if _to_write and _since_wrote >= WRITES_NOW or _since_wrote >= WRITES and player.song != "" and not player.is_paused():
		_write_state()


# After an update of the game a name we need may be gone. Then the radio plays on, and only Auto no longer follows the match.
func _knows(g: Object) -> bool:
	if g.get_instance_id() != _asked_game:
		_asked_game = g.get_instance_id()
		var gone: Array = game.missing(g)
		_game_fits = gone.is_empty()
		if not _game_fits:
			api.log_error("The radio plays, but Auto can't follow the match. This version of the game no longer has: %s." % ", ".join(gone))
	return _game_fits


var _asked_game := 0
var _game_fits := false
var _said_auto_off := false


# The player hears of it once, and only if they listen to Auto.
func _tell_auto_off() -> void:
	if _said_auto_off or _game_fits or _asked_game == 0 or stations.tuned != stations.AUTO:
		return
	_said_auto_off = true
	window.note(words.say("note.auto_off"), words.say("note.auto_off.about"))


var _told := {}                          # what the player has read since the start: each of these once


func _tell_once(key: String, about := key + ".about", values := {}) -> void:
	if not _told.has(key):
		_told[key] = true
		window.note(words.say(key, values), words.say(about))


# Why nothing is heard, or something else than the player expects. The stations of mods come a moment after the start, so it waits for them.
func _tell_missing() -> void:
	if not _has_files or Time.get_unix_time_from_system() < _began + 3.0:
		return
	if stations.songs.is_empty():
		_tell_once("note.no_music")
	if _files_problems.any(func(one: Dictionary) -> bool: return one.why == "damaged" and one.file != "moments.json"):
		_tell_once("note.library")


func _tell_passed_over(song: Dictionary, why: String) -> void:
	_tell_once("note.skipped", "note.gone.about" if why == "missing" else "note.skipped.about", {"song": song.title})


func _look(g: Variant) -> void:
	window.place()
	_tell_auto_off()
	_tell_missing()
	var ground: Array = game.battle(g) if g != null else []
	if ground != _ground:
		_ground = ground
		moments.begin(not ground.is_empty())
		beside.new_battle()
		tuner.moment(moments.now, not ground.is_empty())
		_hear_others()
		_open_as_left()
	elif not ground.is_empty() and game.runs(g):
		var shots: bool = moments.now == "before" and (game.was_under_way(g) or game.first_shot(g))
		if moments.step(shots, g.get("match_over") == true):
			tuner.moment(moments.now, false)


# The radio is open or put away as the player left it: in the menu, and in battles.
func _open_as_left() -> void:
	window.set_open(kept.open[_where()])
	_show()


func _where() -> String:
	return "menu" if moments.now == "menu" else "battle"


var _ground := []                        # the battle that is there


# --- Files -------------------------------------------------------------------------------------------------

# On another core.
func _look_at_files() -> Dictionary:
	var ask: Variant = null
	var path: String = songs.folder + "/ask.json"
	if FileAccess.file_exists(path):
		ask = s.songs.read_json(FileAccess.get_file_as_string(path))
	return {"new": songs.look(not _has_files), "ask": ask, "manager": FileAccess.file_exists(songs.folder + "/manager.json")}


func _files_seen(got: Dictionary) -> void:
	_looking = false
	has_manager = got.manager
	_has_files = true
	if got.new is Dictionary:
		_files_problems = got.new.problems
		tuner.use(got.new)
	if got.ask is Dictionary:
		_hear(got.ask)


var has_manager := false
var _has_files := false                  # they were read once


func _hear(ask: Dictionary) -> void:
	var number: int = int(ask.number) if ask.get("number") is float else 0
	var at: float = ask.at if ask.get("at") is float else 0.0
	if number == _heard_ask:
		return
	_heard_ask = number
	# What was pressed while the game was closed is over, only not the choice of a station: it counts for the next start.
	if not is_same(ask.get("do"), "tune") and (at < _began or at < Time.get_unix_time_from_system() - 15.0):
		return
	match ask.get("do"):
		"play":
			if _gets_it_back():
				tuner.play(ask.song if ask.get("song") is String else "", ask.playlist if ask.get("playlist") is String else "")
				_hear_others()
		"tune":
			if ask.get("playlist") is String and (ask.playlist != stations.AUTO or stations.has_auto) and _gets_it_back():
				tuner.tune(ask.playlist)
				_hear_others()
		"pause": player.pause(true)
		"resume": player.pause(false)
		"next": _do("next", null)
		"back":
			if not desk.has_music():
				tuner.song_before()
	_show()
	_to_write = true


# On another core.
func _read_kept() -> Variant:
	var path: String = songs.folder + "/kept.json"
	return s.songs.read_json(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


func _write_state(closes := false) -> void:
	_since_wrote = 0.0
	_to_write = false
	kept.heard = _heard_ask
	var memory: Dictionary = tuner.to_keep()
	var state := {"written": 0 if closes else int(Time.get_unix_time_from_system()), "heard": _heard_ask, "playing": player.song, "playlist": tuner.station(), "tuned": stations.tuned, "dial": stations.at,
		"paused": player.is_paused(), "at": player.at(), "length": player.length, "moment": stations.moment, "problems": _files_problems + tuner.bad.values()}
	if guests.from(state.playlist) != "":
		state["name"] = stations.stations[state.playlist].name     # the manager knows neither this station nor its songs
		state["title"] = stations.songs.get(player.song, {}).get("title", "")
	if desk.has_music():
		state["mission"] = desk.title
		state["title"] = desk.track.get("title", "")
	var to: String = songs.folder
	jobs.run(func() -> void:
		s.songs.write(to + "/state.json", state)
		if not memory.is_empty():
			s.songs.write(to + "/kept.json", memory))


# --- The window ----------------------------------------------------------------------------------------------

func _show() -> void:
	if window != null:
		window.show_(view.of(self, _plays_too))


# --- The end -------------------------------------------------------------------------------------------------

## Switched off, reloaded or taken out: everything back at once.
func _mod_unload() -> void:
	if _is_off or jobs == null:
		if door != null:
			door.let_go()
		return
	_is_off = true
	set_process(false)
	if _since_louder < 0.5:
		_write_volume()
	_write_state(true)                   # so that the manager knows at once
	jobs.let_go()
	door.let_go()
	player.let_go()
	var g: Variant = api.get_game()
	game.give_music_back(g if is_instance_valid(g) else null)
