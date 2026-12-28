extends Node
## Defilade - Radio. Puts the parts together: what the game does (game.gd, moments.gd), which song comes
## (stations.gd), where it lies (songs.gd), how it sounds (player.gd), the key and the window, and missions (missions.gd).

const PARTS := ["media", "jobs", "songs", "stations", "moments", "player", "game", "hands", "knob", "window", "missions", "beside"]
const EVERY := 0.2                   # seconds between two looks at the game
const LOOKS := 1.0                   # and at the files
const WRITES := 5.0
const RESTS := 0.12                  # seconds the needle stands before a station's song is fetched

var folder := "user://mod_music/defilade_radio"
var api: Object
var s := {}                          # the scripts
var jobs: Node
var songs: RefCounted
var stations: RefCounted
var moments: RefCounted
var player: Node
var game: RefCounted
var hands: Node
var window: CanvasLayer
var missions: RefCounted
var beside: RefCounted
var problems := []
var _bad := {}                       # songs that can't be played, until their file is another one
var _since_look := 0.0
var _since_files := 99.0
var _since_wrote := 0.0
var _looking := false
var _asked := 0                      # which request for a song counts
var _station := ""                   # the one that plays
var _song_line := ""                 # what the song that plays belongs to: another one may still be on its way
var _line_now := ""                  # it, or the line of Auto: what `kept` remembers a place for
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
	for name_ in PARTS:
		s[name_] = api.load_script(name_ + ".gd")
		if s[name_] == null:
			api.log_error("The radio stays off: %s.gd can't be read." % name_)
			_is_off = true
			set_process(false)
			return
	jobs = _add("jobs")
	songs = s.songs.new()
	songs.media = s.media
	songs.folder = ProjectSettings.globalize_path(folder)
	songs.ambience = api.resolve_path("ambience")
	stations = s.stations.new()
	moments = s.moments.new()
	game = s.game.new()
	player = _add("player")
	player.voices = s.game.VOICES
	jobs.run(func() -> Variant:
		var got: AudioStream = s.media.sound_from(FileAccess.get_file_as_bytes(api.resolve_path("sounds/static.ogg"))) if FileAccess.file_exists(api.resolve_path("sounds/static.ogg")) else null
		if got != null and "loop" in got:
			got.loop = true
		return got, func(got: Variant) -> void: player.static_sound = got)
	player.over.connect(func() -> void: _play(stations.next(_station, player.song)))
	missions = s.missions.new()
	missions.say.connect(func(m: Dictionary) -> void: api.emit("defilade_radio", m))
	missions.changed.connect(_mission_changed)
	beside = s.beside.new()
	beside.setup(api)
	hands = _add("hands")
	hands.is_ours = beside.is_ours
	hands.is_typing = func() -> bool: return game.is_typing(get_viewport())
	hands.tapped.connect(func() -> void:
		window.visible = not window.visible
		_show())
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
	missions.choice = str(api.register_setting("missions", {"type": "choice", "label": "Missions with their own music", "options": [missions.ASK, missions.ALWAYS, missions.NEVER], "default": missions.ASK}))
	missions.volume = player.volume
	api.on("scenario_box_music", missions.hear)
	api.on("setting_changed", _setting_changed)
	missions.here()
	jobs.run(_read_kept.bind(s.songs, songs.folder + "/kept.json"), func(kept: Variant) -> void:
		stations.kept = kept.stations
		missions.remembered = kept.missions
		_tune_first = kept.tuned
		_dial_first = kept.dial)


func _add(name_: String) -> Node:
	var made: Node = s[name_].new()
	add_child(made)
	return made


# --- What the player does -----------------------------------------------------------------------------

func _do(what: String, value: Variant) -> void:
	match what:
		"tune":
			if missions.has_music() and missions.is_locked:
				return
			var before: float = stations.at
			stations.turn_to(before + value)
			player.turned(stations.strength)
			_since_turned = 0.0          # the song is only fetched once the needle has rested there for a moment
			_turning = true
		"forward", "back":
			if missions.has_music() and missions.is_locked:
				return
			if stations.seek(1 if what == "forward" else -1):
				player.turned(1.0)
				_tuned()
		"next":
			if not (missions.has_music() and missions.is_locked):
				_play(stations.next(stations.station(), player.song, true))
		"pause": player.pause(not player.is_paused())
		"let it": missions.decide(true)
		"keep my music", "take back": missions.decide(false)
	_show()
	_write_state()


var _turning := false
var _since_louder := 99.0
var _since_turned := 0.0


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
	elif key == "key":
		beside.choose(str(value))


# --- What plays ----------------------------------------------------------------------------------------

# The dial or the match has moved: another station, or the same one with other songs. Each line of Auto remembers its own song.
func _tuned() -> void:
	var to: String = stations.station()
	var line: String = "auto " + stations.moment if stations.tuned == stations.AUTO else to
	if line == _line_now and to == _station and player.song in stations.fitting(to):
		return
	_keep()
	var fits: Array = stations.fitting(to)
	_line_now = line
	if to == _station and player.song in fits:
		_song_line = line
		return                           # the next line of Auto has the same song: it just goes on
	_station = to
	if to == "":
		player.stop()
		return
	var was: Dictionary = stations.kept.get(line, {})
	if was.get("song", "") in fits:
		_play(was.song, float(was.get("at", 0.0)), true)
	else:
		_play(stations.next(to, player.song, true), 0.0, true)


func _keep() -> void:
	if player.song != "" and _song_line != "":
		stations.kept[_song_line] = {"song": player.song, "at": player.at()}


func _play(id: String, from := 0.0, keep := false) -> void:
	_asked += 1
	var mine := _asked
	if id == "":
		player.stop()
		return
	if keep and player.go_on(id, true):
		_song_line = _line_now
		return
	var song: Dictionary = stations.songs[id]
	jobs.run(songs.prepare.bind(song, from), func(got: Variant) -> void:
		if mine != _asked:
			return                       # somebody has turned on meanwhile
		if not got is Dictionary or got.has("why"):
			_bad[id] = {"file": song.file, "why": got.why if got is Dictionary else "damaged"}
			stations.songs.erase(id)
			_play(stations.next(_station, id, true))
			return
		player.play(id, got.stream, song.gain, got.from, got.cut, got.length, keep)
		_song_line = _line_now
		stations.played(_station, id)
		_show()
		_write_state())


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
	if not stations.songs.is_empty():
		game.hold_music(g)
	else:
		game.give_music_back(g)
	player.is_open = window.visible
	_since_turned += seconds
	if _turning and _since_turned > RESTS:
		_turning = false
		_tuned()
		_write_state()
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
	if _since_wrote >= WRITES and player.song != "" and not player.is_paused():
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
	if window.visible:
		window.place()
	var battle: bool = g != null and s.game.in_battle(g)
	var ground: int = g.cfg.get_instance_id() if battle else 0
	if ground != _ground:
		_ground = ground
		moments.begin(battle)
		beside.new_battle()
		_hear_others()
		_line()
	elif battle and moments.step(moments.now == "before" and game.first_shot(g), g.get("match_over") == true):
		_line()


func _line() -> void:
	stations.moment = moments.now
	_tuned()
	_show()


var _ground := 0                         # the battle that runs, by its settings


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
		_bad.clear()
		_files_problems = got.new.problems
		var tuned: String = stations.tuned
		stations.use(got.new)
		if not _is_ready:
			_is_ready = true
			if _tune_first == "":
				stations.turn_to(_dial_first)
				player.strength = stations.strength
			else:
				stations.tune(_tune_first)
		if player.song != "" and not stations.songs.has(player.song):
			_station = ""                # it was taken out: fade over to another one now
		if stations.station() != _station or player.song == "" or tuned != stations.tuned:
			_tuned()
	if got.ask is Dictionary:
		_hear(got.ask)


var _is_ready := false
var _tune_first := "auto"
var _dial_first := 29.0


func _hear(ask: Dictionary) -> void:
	var number: int = int(ask.number) if ask.get("number") is float else 0
	var at: float = ask.at if ask.get("at") is float else 0.0
	if number == _heard_ask or at < _began or at < Time.get_unix_time_from_system() - 15.0:
		return
	_heard_ask = number
	match ask.get("do"):
		"play":
			if ask.get("playlist") is String and stations.stations.has(ask.playlist):
				stations.tune(ask.playlist)
				player.turned(1.0)
				_station = stations.station()
			if ask.get("song") is String and stations.songs.has(ask.song):
				_play(ask.song)
			else:
				_play(stations.next(_station, player.song, true))
			player.pause(false)
		"tune":
			if ask.get("playlist") is String:
				stations.tune(ask.playlist)
				player.turned(1.0)
				_tuned()
		"pause": player.pause(true)
		"resume": player.pause(false)
		"next": _do("next", null)
		"back":
			var before: String = stations.back()
			if before != "":
				_play(before)
	_write_state()


static func _read_kept(reader: GDScript, path: String) -> Dictionary:
	var got: Variant = reader.read_json(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var out := {"tuned": "auto", "dial": 29.0, "stations": {}, "missions": {}}
	if got is Dictionary:
		if got.get("tuned") is String:
			out.tuned = got.tuned
		if got.get("dial") is float and is_finite(got.dial):
			out.dial = got.dial
		if got.get("stations") is Dictionary:
			for id in got.stations:
				var one: Variant = got.stations[id]
				if one is Dictionary and one.get("song") is String and one.get("at") is float and is_finite(one.at) and one.at >= 0.0:
					out.stations[id] = {"song": one.song, "at": one.at}
		if got.get("missions") is Dictionary:
			for id in got.missions:
				if got.missions[id] is bool:
					out.missions[id] = got.missions[id]
	return out


func _write_state() -> void:
	_since_wrote = 0.0
	_keep()
	var state := {"written": int(Time.get_unix_time_from_system()), "heard": _heard_ask, "playing": player.song, "playlist": _station, "tuned": stations.tuned, "dial": stations.at,
		"paused": player.is_paused(), "at": player.at(), "length": player.length, "moment": stations.moment, "problems": _files_problems + _bad.values()}
	var kept := {"format": 1, "tuned": stations.tuned, "dial": stations.at, "stations": stations.kept.duplicate(true), "missions": missions.remembered.duplicate()}
	var to: String = songs.folder
	jobs.run(func() -> void:
		s.songs.write(to + "/state.json", state)
		s.songs.write(to + "/kept.json", kept))


# --- The window ----------------------------------------------------------------------------------------------

func _show() -> void:
	if window == null or not window.visible and not missions.asks():
		return
	var song: Dictionary = stations.songs.get(player.song, {})
	var on: Dictionary = stations.stations.get(_station, {})
	var name_: String = on.get("name", "Silence")
	var can := ["back", "forward", "next", "pause"]
	var question := ""
	if missions.asks():
		window.visible = true
		question = "%s has its own music." % missions.title
		can.append_array(["let it", "keep my music"])
	elif missions.has_music():
		question = "Steered by %s" % missions.title
		can = ["take back"]
	elif _others != "":
		question = "%s plays its own music here. Tune in a station to hear the radio." % _others
	elif missions.run > 0 and missions.wants:
		can.append("let it")
	window.show_({"station": ("AUTO, " + name_) if stations.tuned == stations.AUTO else "%.1f %s" % [stations.at, on.get("name", "")],
		"title": missions.track.get("title", "") if missions.has_music() else song.get("title", ""), "question": question, "buttons": can})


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
