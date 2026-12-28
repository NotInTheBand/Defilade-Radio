extends Node
## Defilade - Radio. Puts the parts together: what the game does (game.gd, moments.gd), what is tuned in and played (tuner.gd,
## stations.gd), where it lies (songs.gd), how it sounds (player.gd), the key and the window, and what other mods
## do with the radio (api/door.gd; api/desk.gd says who has it).

const PARTS := ["words", "jobs", "songs", "stations", "kept", "tuner", "moments", "player", "game", "hands", "knob", "window", "beside"]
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
var beside: RefCounted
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
	for name_ in PARTS:
		s[name_] = api.load_script(name_ + ".gd")
		if s[name_] == null:
			_stay_off(name_ + ".gd")
			return
	words = s.words.new()
	words.setup(api.resolve_path("text"), TranslationServer.get_locale())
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
	beside = s.beside.new()
	beside.setup(api)
	hands = _add("hands")
	hands.is_ours = beside.is_ours
	hands.is_typing = func() -> bool: return game.is_typing(get_viewport())
	hands.tapped.connect(func() -> void:
		window.visible = not window.visible
		if window.visible and _is_hidden:
			_is_hidden = false
			desk.show_again()            # brought back by the player, it stays, but only this time
		elif not _has_made_room:
			kept.open[_where()] = window.visible
		_show()
		_to_write = true)
	hands.next_song.connect(func() -> void: _do("next", null))
	hands.tuned.connect(func(way: int) -> void: _do("forward" if way > 0 else "back", null))
	hands.louder.connect(func(steps: int) -> void: set_volume(player.volume + steps * 0.05))
	window = _add("window")
	window.room = func(size: Vector2, screen: Vector2) -> Vector2: return beside.place(size, screen, _game_now())
	window.build(s.knob)
	beside.leave_alone(window)
	window.said.connect(_do)
	hands.window = window
	player.volume = clampf(float(api.register_setting("volume", {"type": "float", "label": "Your music", "min": 0, "max": 100, "step": 5, "default": 70})) / 100.0, 0.0, 1.0)
	for what in _others:
		_others[what] = float(api.register_setting(what, {"type": "float", "label": "Mission voices" if what == "voices" else "Mission sounds", "min": 0, "max": 100, "step": 5, "default": _others[what]}))
	_set_volumes()
	_written = _volumes()
	desk.rule = RULES.get(str(api.register_setting("missions", {"type": "choice", "label": "Missions with their own music", "options": RULES.keys(), "default": "Ask me"})), "ask")
	_rule = desk.rule
	desk.changed.connect(_desk_changed)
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
		"tune", "turn_to", "forward", "back", "station":
			if desk.is_locked:
				return
			match what:
				"tune": tuner.turn(value)
				"turn_to": tuner.turn(value - stations.at)
				"forward": tuner.seek(1)
				"back": tuner.seek(-1)
				"station": tuner.tune(value)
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
		"let it": desk.decide(true, value is bool and value)       # the value: for every mission
		"keep my music": desk.decide(false, value is bool and value)
		"take back": desk.take_back()
		"opened":
			kept.open[_where()] = value
	_show()
	_to_write = true


var _to_write := false                # something has changed since state and memory were written
var _since_louder := 99.0


var _others := {"voices": 100.0, "sounds": 80.0}      # what missions and other mods are heard with, 0 to 100


func _set_volumes() -> void:
	desk.set_volumes({"music": player.volume * 100.0, "voices": _others.voices, "sounds": _others.sounds})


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
	elif key == "key":
		beside.choose(str(value))


# --- Missions and other mods --------------------------------------------------------------------------------

# Another mod has asked for the radio, got it, let go of it, or put a station into it.
func _desk_changed() -> void:
	if desk.rule != _rule:               # the player said "for every mission"
		_rule = desk.rule
		api.set_setting("missions", RULES.find_key(_rule))
	_silence()
	if desk.hides() != _is_hidden:
		_is_hidden = desk.hides()
		window.visible = not _is_hidden and kept.open[_where()]
	var places: Variant = desk.room()
	beside.make_room(ROOM, places if places is Array else [])      # all of the screen: `hides` says so, too
	var there := {}
	for list in desk.lists:
		var id: String = "%s/%s" % [list.mod, list.name]
		while there.has(id):
			id += "+"
		there[id] = list
	for id in _guests.keys():
		if not there.has(id) or there[id].id != _guests[id].id:
			_guests.erase(id)
			tuner.send_away(id)
	for id in there:
		if not _guests.has(id):
			_bring(id, there[id])
	_show()


var _rule := "ask"
var _is_hidden := false                  # by a mission
var _guests := {}                        # id of a station -> what desk.gd says about it


func _bring(id: String, list: Dictionary) -> void:
	_guests[id] = list
	var ids := []
	var its_songs := {}
	for i in list.songs.size():
		ids.append("%s/%d" % [id, i])
		its_songs[ids[i]] = {"id": ids[i], "file": list.songs[i].title, "title": list.songs[i].title, "artist": list.songs[i].artist, "seconds": list.songs[i].seconds,
			"gain": 0.0, "moment": "", "stream": desk.stream_of.bind(list.id, i)}
	tuner.bring({"id": id, "name": list.name, "songs": ids, "shuffle": list.shuffle, "repeat": "all", "dial": list.dial if list.dial > 0.0 else stations.MISSION, "place": 0.0}, its_songs, list.mission != "")


# Ours is silent while a mission has the music, while a mod asks for silence, and while another mod plays in the main menu.
func _silence() -> void:
	player.mute_to = 1.0 if desk.has_music() or desk.rests() or _plays_too != "" else 0.0


# A mod that brings music of its own for the main menu goes first there, as long as the radio is on Auto. Whoever tunes in a station hears the radio.
func _hear_others() -> void:
	var now := ""
	if stations.tuned == stations.AUTO and moments.now == "menu":
		now = beside.other_music()
	if now == _plays_too:
		return
	_plays_too = now
	_silence()
	_show()


var _plays_too := ""                     # name of that mod
var _has_made_room := false
const ROOM := "for mods"                 # under this name beside.gd keeps free what they asked for


# --- The game --------------------------------------------------------------------------------------------

func _game_now() -> Variant:
	var g: Variant = api.get_game()
	return g if is_instance_valid(g) and _knows(g) else null


func _process(seconds: float) -> void:
	var g: Variant = _game_now()
	# Paused by the player counts as playing: whoever turns the radio down doesn't want the other music.
	# Static between two stations counts, too. Only without a single song is the game's own music there.
	if stations.has_the_music():
		game.hold_music(g)
	else:
		game.give_music_back(g)
	player.is_open = window.visible
	player.others_speak = desk.speaks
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


func _look(g: Variant) -> void:
	if beside.has_to_make_room() != _has_made_room:
		_has_made_room = not _has_made_room
		if _has_made_room:
			window.visible = false           # another mod fills the screen. The key brings the radio back all the same
		else:
			_open_as_left()
	if window.visible:
		window.place()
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
	if _has_made_room:
		return
	window.visible = kept.open[_where()] and not _is_hidden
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
	return {"new": songs.look(), "ask": ask, "manager": FileAccess.file_exists(songs.folder + "/manager.json")}


func _files_seen(got: Dictionary) -> void:
	_looking = false
	_has_manager = got.manager
	if got.new is Dictionary:
		_files_problems = got.new.problems
		tuner.use(got.new)
	if got.ask is Dictionary:
		_hear(got.ask)


var _has_manager := false


func _hear(ask: Dictionary) -> void:
	var number: int = int(ask.number) if ask.get("number") is float else 0
	var at: float = ask.at if ask.get("at") is float else 0.0
	if number == _heard_ask:
		return
	_heard_ask = number
	# What was pressed while the game was closed is over, only not the choice of a station: it counts for the next start.
	if ask.get("do") != "tune" and (at < _began or at < Time.get_unix_time_from_system() - 15.0):
		return
	match ask.get("do"):
		"play":
			tuner.play(ask.song if ask.get("song") is String else "", ask.playlist if ask.get("playlist") is String else "")
		"tune":
			if ask.get("playlist") is String:
				tuner.tune(ask.playlist)
		"pause": player.pause(true)
		"resume": player.pause(false)
		"next": _do("next", null)
		"back": tuner.song_before()
	_to_write = true


# On another core.
func _read_kept() -> Variant:
	var path: String = songs.folder + "/kept.json"
	return s.songs.read_json(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


func _write_state() -> void:
	_since_wrote = 0.0
	_to_write = false
	kept.heard = _heard_ask
	var memory: Dictionary = tuner.to_keep()
	var state := {"written": int(Time.get_unix_time_from_system()), "heard": _heard_ask, "playing": player.song, "playlist": tuner.station(), "tuned": stations.tuned, "dial": stations.at,
		"paused": player.is_paused(), "at": player.at(), "length": player.length, "moment": stations.moment, "problems": _files_problems + tuner.bad.values()}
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
	if window == null or not window.visible and not desk.asks():
		return
	if desk.asks():
		window.visible = true
	window.show_(view())


## All that the window needs to know, as plain values.
func view() -> Dictionary:
	var on: String = tuner.station()
	var steers: bool = desk.has_music()
	var song := {}
	if steers:
		if not desk.track.is_empty():
			song = {"title": desk.track.title, "at": desk.track.at, "seconds": desk.track.seconds}
	elif stations.songs.has(player.song):
		song = {"title": stations.songs[player.song].title, "at": player.at(), "seconds": player.length}
	var mission := {}
	if desk.title != "":
		mission = {"state": "asks" if desk.asks() else "steers" if steers else "no" if desk.can_give() else "given", "title": desk.title, "list": desk.track.get("list", ""), "locked": desk.is_locked, "hides": desk.hides()}
	return {"part": stations.moment, "at": stations.at, "tuned": stations.tuned, "strength": stations.strength, "on": on, "song": song, "paused": player.is_paused(),
		"places": stations.dial().slice(1).map(func(id: String) -> Dictionary: return {"id": id, "name": stations.stations[id].name, "dial": stations.stations[id].dial,
			"from": "" if not _guests.has(id) else "mission" if _guests[id].mission != "" else _guests[id].mod}),
		"volumes": {"music": player.volume * 100.0, "voices": _others.voices, "sounds": _others.sounds}, "mission": mission, "others": _plays_too, "has_manager": _has_manager, "key": beside.key_name()}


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
	_write_state()
	jobs.let_go()
	door.let_go()
	player.let_go()
	var g: Variant = api.get_game()
	game.give_music_back(g if is_instance_valid(g) else null)
