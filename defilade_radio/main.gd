extends Node
## Defilade - Radio. Puts the parts together: what the game does (game.gd, moments.gd), what is tuned in and played (tuner.gd,
## stations.gd), where it lies (songs.gd), how it sounds (player.gd), the key (hands.gd), and missions (missions.gd).
## What the player sees is in window/: main.gd hands it a view and hears what was pressed.

const PARTS := ["media", "jobs", "songs", "stations", "kept", "tuner", "moments", "player", "game", "hands", "missions", "beside", "words"]
const OF_WINDOW := ["window", "look", "dial", "tin", "view"]     # in window/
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
var view: RefCounted
var words: RefCounted
var missions: RefCounted
var beside: RefCounted
var problems := []
var _since_look := 0.0
var _since_files := 99.0
var _since_wrote := 0.0
var _looking := false
var _heard_ask := 0
var _began := 0.0
var _files_problems := []
var _is_off := false
var without_sound_too := false        # only a try sets it: run although nothing can be heard


func _mod_init(the_api: Object) -> void:
	api = the_api
	if DisplayServer.get_name() == "headless" and not without_sound_too:
		_is_off = true                   # the battle's own process: nobody hears it, and it has no files to touch
		set_process(false)
		return
	_began = Time.get_unix_time_from_system()
	process_mode = Node.PROCESS_MODE_ALWAYS
	for file in PARTS + OF_WINDOW.map(func(one: String) -> String: return "window/" + one):
		var name_: String = file.get_file()
		s[name_] = api.load_script(file + ".gd")
		if s[name_] == null:
			api.log_error("The radio stays off: %s.gd can't be read." % file)
			_is_off = true
			set_process(false)
			return
	jobs = _add("jobs")
	songs = s.songs.new()
	songs.media = s.media
	songs.folder = ProjectSettings.globalize_path(folder)
	songs.ambience = api.resolve_path("ambience")
	stations = s.stations.new()
	kept = s.kept.new()
	moments = s.moments.new()
	game = s.game.new()
	player = _add("player")
	player.voices = s.game.VOICES
	jobs.run(func() -> Variant:
		var got: AudioStream = s.media.sound_from(FileAccess.get_file_as_bytes(api.resolve_path("sounds/static.ogg"))) if FileAccess.file_exists(api.resolve_path("sounds/static.ogg")) else null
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
	missions = s.missions.new()
	missions.say.connect(func(m: Dictionary) -> void: api.emit("defilade_radio", m))
	missions.changed.connect(_mission_changed)
	beside = s.beside.new()
	beside.setup(api)
	hands = _add("hands")
	hands.is_ours = beside.is_ours
	hands.is_asked = func() -> bool: return missions.asks()
	hands.answered.connect(func(yes: bool) -> void: _do("let it" if yes else "keep my music", false))
	hands.is_typing = func() -> bool: return game.is_typing(get_viewport())
	hands.tapped.connect(func() -> void: window.toggle())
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
	for problem in window.look.problems:
		api.log_error(problem)
	window.said.connect(_do)
	hands.window = window
	player.volume = clampf(float(api.register_setting("volume", {"type": "float", "label": "Your music", "min": 0, "max": 100, "step": 5, "default": 70})) / 100.0, 0.0, 1.0)
	missions.choice = str(api.register_setting("missions", {"type": "choice", "label": "Missions with their own music", "options": [missions.ASK, missions.ALWAYS, missions.NEVER], "default": missions.ASK}))
	missions.volume = player.volume
	_fit_window("size", api.register_setting("size", {"type": "float", "label": "Size of the radio in %", "min": 80, "max": 150, "step": 5, "default": 100}))
	_fit_window("slips", api.register_setting("slips", {"type": "bool", "label": "While the radio is hidden, show the name of a new song", "default": true}))
	_fit_window("calm", api.register_setting("calm", {"type": "bool", "label": "Less motion", "default": false}))
	_fit_window("plain", api.register_setting("plain", {"type": "bool", "label": "Printed letters on the radio instead of handwriting", "default": false}))
	api.on("scenario_box_music", missions.hear)
	api.on("setting_changed", _setting_changed)
	missions.here()
	jobs.run(_read_kept, func(got: Variant) -> void:
		tuner.remember(got)
		missions.remembered = kept.missions
		_heard_ask = kept.heard
		_open_as_left())


func _add(name_: String) -> Node:
	var made: Node = s[name_].new()
	add_child(made)
	return made


# --- What the player does -----------------------------------------------------------------------------

func _do(what: String, value: Variant) -> void:
	match what:
		"tune", "turn_to", "forward", "back", "next", "station":
			if missions.has_music() and missions.is_locked:
				return
			match what:
				"tune": tuner.turn(value)
				"turn_to": tuner.turn_to(value)
				"forward": tuner.seek(1)
				"back": tuner.seek(-1)
				"next": tuner.next_song()
				"station": tuner.tune(value)
		"pause": player.pause(not player.is_paused())
		"volume":
			if value.which == "music":
				set_volume(value.to / 100.0)
			return
		"opened": kept.open[_where()] = value
		"let it": missions.decide(true, value == true)
		"keep my music": missions.decide(false, value == true)
		"take back": missions.decide(false)
	_show()
	_to_write = true


var _to_write := false                # something has changed since state and memory were written
var _since_louder := 99.0


func set_volume(to: float) -> void:
	player.volume = clampf(to, 0.0, 1.0)
	missions.volume = player.volume
	_since_louder = 0.0                  # the setting is written once the wheel rests: DefiladeSE writes its file each time
	missions.say.emit({"do": "volume", "run": missions.run, "volume": player.volume})
	_show()


func _write_volume() -> void:
	api.set_setting("volume", roundi(player.volume * 100.0))


func _setting_changed(mod_id: Variant, key: Variant = null, value: Variant = null) -> void:
	if mod_id is Dictionary:
		key = mod_id.get("key")
		value = mod_id.get("value")
		mod_id = mod_id.get("mod_id")
	if str(mod_id) != str(api.mod_id):
		return
	if key == "volume" and roundi(player.volume * 100.0) != roundi(float(value)):
		set_volume(float(value) / 100.0)
	elif key == "missions":
		missions.choice = str(value)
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


# --- Missions ---------------------------------------------------------------------------------------------

func _mission_changed() -> void:
	player.others_speak = missions.speaks
	_silence()
	_show()


func _silence() -> void:
	player.mute_to = 1.0 if missions.has_music() or missions.rests or _others != "" else 0.0


# A mod that brings music of its own for the main menu goes first there, as long as the radio is on Auto. Whoever tunes in a station hears the radio.
func _hear_others() -> void:
	var now := ""
	if stations.tuned == stations.AUTO and moments.now == "menu":
		now = beside.other_music()
	if now == _others:
		return
	_others = now
	if now != "":
		window.note(words.say("note.others", {"mod": now}), words.say("note.others.about"))
	_silence()
	_show()


var _others := ""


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
	player.is_open = window.is_open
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
	missions.look()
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
	return {"new": songs.look(), "ask": ask}


func _files_seen(got: Dictionary) -> void:
	_looking = false
	if got.new is Dictionary:
		_files_problems = got.new.problems
		tuner.use(got.new)
	if got.ask is Dictionary:
		_hear(got.ask)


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
		"next": tuner.next_song()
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
	var to: String = songs.folder
	jobs.run(func() -> void:
		s.songs.write(to + "/state.json", state)
		if not memory.is_empty():
			s.songs.write(to + "/kept.json", memory))


# --- The window ----------------------------------------------------------------------------------------------

func _show() -> void:
	if window != null:
		window.show_(view.of(self, _others))


# --- The end -------------------------------------------------------------------------------------------------

## Switched off, reloaded or taken out: everything back at once.
func _mod_unload() -> void:
	if _is_off or jobs == null:
		return
	_is_off = true
	set_process(false)
	if _since_louder < 0.5:
		_write_volume()
	_write_state()
	jobs.let_go()
	missions.say.emit({"do": "gone"})
	player.let_go()
	var g: Variant = api.get_game()
	game.give_music_back(g if is_instance_valid(g) else null)
