extends Node
## Where other mods find Radio. It hears `defilade_radio_connect`, hands out one radio.gd for each mod, and ends everything a mod
## began once that mod is gone. The calls themselves are in radio.gd, takeover.gd, playing.gd, sound.gd and playlist.gd.
## docs/api.md describes them. Whatever is public there never changes its meaning within one VERSION.

const VERSION := 1                   # goes up only if something that worked would stop working
const MINOR := 0                     # goes up with every new call or option
const PARTS := ["sounds", "voices", "noises", "places", "chimes", "music", "widget", "stations"]
const CONNECT := "defilade_radio_connect"
const HERE := "defilade_radio_here"
const GONE := "defilade_radio_gone"
const LOOK_EVERY := 0.5              # seconds between two looks at which mods are still there
const MOST_LINES := 20               # in the log for one mod in a minute, so that a mistake in every frame doesn't fill it
const FILES := {"radio": "api/radio.gd", "stations": "api/stations.gd", "takeover": "api/takeover.gd", "playing": "api/playing.gd", "sound": "api/sound.gd", "playlist": "api/playlist.gd", "desk": "api/desk.gd",
	"loader": "api/loader.gd", "options": "api/options.gd", "channels": "engine/channels.gd", "deck": "engine/deck.gd", "music": "engine/music.gd", "music_queue": "engine/music_queue.gd",
	"around": "engine/around.gd", "noises": "engine/noises.gd", "chime": "engine/chime.gd", "media": "media.gd"}

var api                              # DefiladeSE's, of Radio itself
var scripts := {}
var channels: Node
var desk: Node                       # what Radio's own window needs: who has the radio, what it asks the player
var loader: Node
var stations: Node                   # the ones that mods bring as a file, without a script
var options: RefCounted
var noises: RefCounted
var chime: RefCounted
var without_screen_too := false       # only a try sets it: answer although nothing can be heard
var broken := ""                     # what is missing, if a file is damaged
var _lines := {}                     # mod -> [lines in the log, since when]. It outlives the connection, or a mod that connects anew all the time would fill it
var _all := {}                       # number -> {"ref", "mod", "owner", "deck", "around", "music", "playing", "lists", "debug", "rests"}
var _last := 0
var _look := 0.0
var _open := false
var _refused := ""                   # why the last connection was refused, as a sentence for the log
var _screen := true


## `kept`: the file in which the player's setting for missions lies, "" if Radio keeps it itself (`desk.rule`). Nothing is heard by other mods before `open`.
func setup(the_api, kept := "") -> void:
	api = the_api
	process_mode = Node.PROCESS_MODE_ALWAYS
	_screen = DisplayServer.get_name() != "headless" or without_screen_too
	for name_ in FILES:
		scripts[name_] = api.load_script(FILES[name_])
		if scripts[name_] == null:
			broken = FILES[name_]
			return
	channels = scripts.channels.new()
	desk = scripts.desk.new()
	loader = scripts.loader.new()
	stations = scripts.stations.new()
	stations.door = self
	options = scripts.options.new()
	noises = scripts.noises.new()
	chime = scripts.chime.new()
	loader.media = scripts.media
	loader.door = self
	desk.door = self
	desk.kept = kept
	for part in [channels, loader, desk, stations]:
		add_child(part)
	channels.volumes_changed.connect(_volumes_changed)


func open() -> void:
	_open = true
	api.on(CONNECT, _connect_mod)
	api.emit(HERE, {"version": VERSION, "minor": MINOR})
	if _screen:
		stations.begin()


# `ask` belongs to the mod that asks. The answer goes into it, because events are heard at once.
func _connect_mod(ask: Variant) -> void:
	if not ask is Dictionary or not _open:
		return
	ask["radio"] = null
	ask["radio_version"] = str(api.manifest.get("version", ""))
	ask["version_there"] = VERSION
	ask["minor_there"] = MINOR
	ask["why"] = _why_not(ask)
	if ask.why != "":
		if _refused != "":
			_write(ask.api.mod_id if _is_known(ask.get("api")) else "A mod", "%s: %s" % [CONNECT, _refused], is_same(ask.get("debug"), true))
		return
	var mod: String = ask.api.mod_id
	var owner_ = _owner(mod)
	var owner_id: int = owner_.get_instance_id() if is_instance_valid(owner_) else 0
	for n in _all.keys():
		if _all[n].mod == mod and not _all[n].found:
			var there: Object = _all[n].ref.get_ref()
			if there != null and _all[n].owner == owner_id:
				ask.radio = there                  # one for each mod, however often it asks
				return
			close(n)
	ask.radio = make(mod, owner_id, is_same(ask.get("debug"), true))


## A radio for one mod. `found`: for a station without a script, which Radio itself holds.
func make(mod: String, owner_id: int, debug := false, found := false) -> RefCounted:
	_last += 1
	var made: RefCounted = scripts.radio.new()
	made._door = self
	made._n = _last
	var one := {"ref": weakref(made), "mod": mod, "owner": owner_id, "deck": scripts.deck.new(), "around": scripts.around.new(), "music": scripts.music.new(), "playing": [], "lists": [],
		"debug": debug, "found": found, "rests": false, "room": false, "rests_refused": false, "room_refused": false, "next": 0, "time": 0.0, "own_clock": false}
	one.deck.channels = channels
	one.deck.own_channel = "DefiladeRadioMod%d" % _last
	one.around.bus = channels.NAMES.sounds
	one.around.before = channels.open
	one.music.queue = scripts.music_queue.new()
	one.music.sound = one.deck
	for part in ["deck", "around", "music"]:
		one[part].name = "%s_%d" % [part, _last]
		add_child(one[part])
	_all[_last] = one
	return made


func _why_not(ask: Dictionary) -> String:
	_refused = ""
	var version: Variant = ask.get("version")
	if not _is_known(ask.get("api")):
		_refused = "\"api\" has to be the object that DefiladeSE gave to the mod in _mod_init."
		return "wrong_request"
	if not (version is int or version is float) or not is_finite(version) or version < 1:
		_refused = "\"version\" has to be a number, %d for now." % VERSION
		return "wrong_request"
	if not _screen:
		return "no_screen"
	if version >= VERSION + 1:
		_refused = "it asks for version %d, and this Radio has %d." % [version, VERSION]
		return "radio_too_old"
	var needs: Variant = ask.get("needs", [])
	if not needs is Array:
		_refused = "\"needs\" has to be an Array, such as [\"music\"]."
		return "wrong_request"
	for part in needs:
		if not part in PARTS:
			_refused = "\"needs\" names \"%s\", which this Radio doesn't have. It has: %s." % [str(part).left(40), ", ".join(PARTS)]
			return "radio_too_old"
	return ""


# Whether this is the `api` that DefiladeSE gave to the mod with that name. So nobody passes for another mod.
func _is_known(its_api: Variant) -> bool:
	if not is_instance_valid(its_api) or not its_api.get("mod_id") is String:
		return false
	var se = api.get_se()
	var mods: Variant = se.get("mods") if is_instance_valid(se) else null
	return mods is Dictionary and mods.get(its_api.mod_id) is Dictionary and is_same(mods[its_api.mod_id].get("api"), its_api)


# What DefiladeSE runs for this mod, or null. It may have been deleted.
func _owner(mod: String) -> Variant:
	var se = api.get_se()
	if not is_instance_valid(se):
		return null
	var mods: Variant = se.get("mods")
	return mods[mod].get("instance") if mods is Dictionary and mods.get(mod) is Dictionary else null


## Everything about the mod with this number, or {} if it is over.
func entry(n: int) -> Dictionary:
	return _all.get(n, {})


## Ends all that one mod began, at once.
func close(n: int) -> void:
	var one: Dictionary = _all.get(n, {})
	if one.is_empty():
		return
	loader.forget(n)
	_all.erase(n)                      # first, so that nothing below can begin something new for it
	for list in one.lists.duplicate():
		list._over()
	desk.forget(n)
	for playing in one.playing.duplicate():
		playing._over()
	for part in ["music", "around", "deck"]:
		one[part].let_go()
		one[part].queue_free()
	var there: Object = one.ref.get_ref()
	if there != null:
		there._close()
	desk.look()


## Radio itself ends. Every mod hears `closed`, and then the event, for whoever only listens to those.
func let_go() -> void:
	var was_open := _open
	_open = false
	if stations != null:
		stations.let_go()
	for n in _all.keys():
		close(n)
	if loader != null:
		loader.let_go()
	if desk != null:
		desk.let_go()
	if channels != null:
		channels.let_go()
	if was_open and is_instance_valid(api.get_se()):
		api.emit(GONE, {"version": VERSION, "minor": MINOR})


func _exit_tree() -> void:
	let_go()


func _process(seconds: float) -> void:
	if noises != null:
		noises.make_some()
	_look -= seconds
	var look := _look <= 0.0
	if look:
		_look = LOOK_EVERY
	var speaks := false
	for n in _all.keys():
		var one: Dictionary = _all.get(n, {})
		if one.is_empty():
			continue
		if one.ref.get_ref() == null or look and _is_gone(one):
			close(n)
			continue
		if not one.own_clock and not get_tree().paused:
			one.time += seconds            # nobody tells the time, so it is the game's own pause that counts
			one.deck.step(one.time)
			one.around.step(one.time)
		speaks = speaks or one.deck.is_talking()
		for playing in one.playing.duplicate():
			playing._look()
	desk.speaks = speaks


func _is_gone(one: Dictionary) -> bool:
	if one.owner == 0:
		return false                   # nobody DefiladeSE knows, such as a try
	var now: Variant = _owner(one.mod)
	return not is_instance_valid(now) or now.get_instance_id() != one.owner


## One line in the log about a mistake of a mod. The first twenty in a minute, or all of them with `debug`.
func tell(n: int, text: String) -> void:
	var one: Dictionary = _all.get(n, {})
	if not one.is_empty():
		_write(one.mod, text, one.debug)


func _write(mod: String, text: String, all: bool) -> void:
	var now := Time.get_ticks_msec()
	if now - _lines.get(mod, [0, -60000])[1] >= 60000:
		_lines[mod] = [0, now]
	_lines[mod][0] += 1
	var lines: int = _lines[mod][0]
	if all or lines <= MOST_LINES:
		api.log_warn("%s: %s" % [mod, text])
	elif lines == MOST_LINES + 1:
		api.log_warn("%s: more of these aren't written down. Connect with \"debug\": true to see all." % mod)


func _volumes_changed() -> void:
	for n in _all.keys():
		var there: Object = _all[n].ref.get_ref() if _all.has(n) else null
		if there != null:
			there.volume_changed.emit()
