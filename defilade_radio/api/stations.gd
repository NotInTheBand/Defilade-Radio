extends Node
## Stations that a mod brings without a line of code: a file `radio_station.json` beside its mod.json, and the songs in its folder.
## Each goes the same way as `add_station`, with the same rules and limits. docs/api.md describes the file.

const FILE := "radio_station.json"
const LARGEST := 256 * 1024          # of that file

var door: Node
var _held := {}                      # mod -> its radio.gd, which holds the station


func begin() -> void:
	var se = door.api.get_se()
	if is_instance_valid(se) and se.has_signal("mods_changed") and not se.mods_changed.is_connected(look):
		se.mods_changed.connect(look)
	look()


## Takes in what came and lets go of what went.
func look() -> void:
	var se = door.api.get_se()
	var mods: Variant = se.get("mods") if is_instance_valid(se) else null
	if not mods is Dictionary:
		return
	var there := {}
	for mod in mods:
		if mod is String and mods[mod] is Dictionary and mods[mod].get("status", "loaded") == "loaded":
			var file := str(mods[mod].get("dir", "")).path_join(FILE)
			if FileAccess.file_exists(file):
				there[mod] = file
	for mod in _held.keys():
		if not there.has(mod):
			_held[mod].close()
			_held.erase(mod)
	for mod in there:
		if not _held.has(mod):
			_take_in(mod, there[mod])


func let_go() -> void:
	var se = door.api.get_se()
	if is_instance_valid(se) and se.has_signal("mods_changed") and se.mods_changed.is_connected(look):
		se.mods_changed.disconnect(look)
	_held.clear()


func _take_in(mod: String, file: String) -> void:
	var radio: RefCounted = door.make(mod, 0, false, true)
	_held[mod] = radio                 # also with a mistake in it, or it would be named again and again
	var open := FileAccess.open(file, FileAccess.READ)
	if open == null or open.get_length() > LARGEST:
		radio._wrong("%s can't be read, or is larger than %d KB." % [FILE, LARGEST / 1024], null)
		return
	var json := JSON.new()
	if json.parse(open.get_buffer(open.get_length()).get_string_from_utf8()) != OK:
		radio._wrong("%s, line %d: %s." % [FILE, json.get_error_line() + 1, json.get_error_message()], null)
		return
	var read: Variant = json.data
	if not read is Dictionary or not read.get("format") is float or read.format < 1.0:
		radio._wrong("%s has to begin with { \"format\": 1, ..." % FILE, null)
		return
	if read.format >= 2.0:
		radio._wrong("%s is made for a newer Radio." % FILE, null)
		return
	read.erase("format")
	radio._station_call = FILE
	radio.add_station(read)
