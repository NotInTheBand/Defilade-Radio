extends RefCounted
## The songs and stations on the disk . Everything here is called on another core through jobs.gd, except `choose` and `station_of`.
## It trusts nothing in these files: names stay inside the folder, numbers have limits, a song goes through media.gd before the engine gets it.

const MOST_LIST := 4 * 1024 * 1024
const MOST_SONG := 100 * 1024 * 1024
const MOST_SONGS := 2000
const MOST_STATIONS := 100
const KINDS := ["mp3", "ogg", "qoa"]
const MOMENTS := ["menu", "before", "battle", "end"]

var folder := "user://mod_music/defilade_radio"     # the player's. Never empty, or this would be about the top of the disk
var ambience := folder               # the mod's own, once main.gd has said where that is
var media: GDScript
var _seen := {}                      # path -> [time, size, when it was read]
var _kept := {}                      # path -> what was in it


## What is there now, or null if nothing has changed: {"songs": {id: song}, "stations": {id: station}, "moments": {}, "problems": []}
func look(anew := false) -> Variant:
	var changed := anew
	var paths := [ambience + "/library.json", folder + "/library.json", folder + "/moments.json"]
	var stations := []
	for file in _files(folder + "/playlists"):
		if file.ends_with(".json") and stations.size() < MOST_STATIONS:
			stations.append(folder + "/playlists/" + file)
	paths.append_array(stations)
	for path in _seen.keys():
		if path not in paths:
			_seen.erase(path)
			_kept.erase(path)
			changed = true
	for path in paths:
		changed = _read_if_new(path) or changed
	return _put_together(stations) if changed else null


# Two writes in one second with the same size look alike. So what was read right after it was written is read once more.
func _read_if_new(path: String) -> bool:
	if not FileAccess.file_exists(path):
		if _seen.erase(path):
			_kept.erase(path)
			return true
		return false
	var time := FileAccess.get_modified_time(path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false                     # somebody is writing. Next time
	var size := file.get_length()
	var before: Array = _seen.get(path, [])
	if not before.is_empty() and before[0] == time and before[1] == size and before[2] > time + 2:
		return false
	var now := int(Time.get_unix_time_from_system())
	var text := file.get_as_text() if size <= MOST_LIST else ""
	file.close()
	var is_new: bool = before.is_empty() or before.size() < 4 or before[3] != text.hash()
	_seen[path] = [time, size, now, text.hash()]
	if is_new:
		_kept[path] = read_json(text)
	return is_new


func _put_together(stations: Array) -> Dictionary:
	var out := {"songs": {}, "stations": {}, "moments": {}, "skip": [], "problems": []}
	var own := folder + "/library.json"
	var ours: Variant = _kept.get(ambience + "/library.json")
	if ours is Dictionary:
		_take_songs(ours.get("songs"), ambience, out.songs)
		if ours.get("playlist") is Dictionary:
			_take_station(ours.playlist, "ambience", out.stations)
	if _kept.get(own) is Dictionary:
		_take_songs(_kept[own].get("songs"), folder + "/songs", out.songs)
		if _kept[own].get("songs") is Array and _kept[own].songs.size() > MOST_SONGS:
			out.problems.append({"file": "library.json", "why": "too_many"})
	elif FileAccess.file_exists(own):
		out.problems.append({"file": "library.json", "why": "damaged"})
	for path in stations:
		var id: String = path.get_file().get_basename()
		if _kept.get(path) is Dictionary and _is_id(id):
			_take_station(_kept[path], id, out.stations)
		else:
			out.problems.append({"file": path.get_file(), "why": "damaged"})
	var moments: Variant = _kept.get(folder + "/moments.json")
	if moments is Dictionary and moments.get("moments") is Dictionary:
		for moment in MOMENTS:
			var one: Variant = moments.moments.get(moment)
			if one is Dictionary and one.get("playlist") is String:
				out.moments[moment] = one.playlist
		if moments.get("skip") is Array:
			out.skip = moments.skip.filter(func(id: Variant) -> bool: return id is String)
	elif FileAccess.file_exists(folder + "/moments.json"):
		out.problems.append({"file": "moments.json", "why": "damaged"})
	return out


static func _take_songs(from: Variant, where: String, to: Dictionary) -> void:
	if not from is Array:
		return
	for song in from.slice(0, MOST_SONGS):
		if not song is Dictionary or not song.get("id") is String or not _is_id(song.id) or not song.get("file") is String or not _is_name(song.file):
			continue
		to[song.id] = {"id": song.id, "path": where + "/" + song.file, "file": song.file,
			"title": _text(song.get("title"), song.file.get_basename()), "artist": _text(song.get("artist"), ""),
			"gain": clampf(_number(song.get("gain"), 0.0), -24.0, 12.0), "seconds": maxf(_number(song.get("seconds"), 0.0), 0.0),
			"moment": song.moment if song.get("moment") is String and song.moment in MOMENTS else ""}


static func _take_station(from: Dictionary, id: String, to: Dictionary) -> void:
	var songs := []
	if from.get("songs") is Array:
		for song in from.songs.slice(0, MOST_SONGS):
			if song is String and _is_id(song):
				songs.append(song)
	to[id] = {"id": id, "name": _text(from.get("name"), id), "songs": songs, "shuffle": not is_same(from.get("shuffle", true), false),
		"repeat": from.repeat if from.get("repeat") is String and from.repeat in ["all", "one", "off"] else "all",
		"dial": clampf(_number(from.get("dial"), 0.0), 0.0, 999.0), "place": _number(from.get("place"), 0.0)}


static func _is_id(id: String) -> bool:
	return id != "" and id.length() <= 64 and id.validate_filename() == id and not id.begins_with(".")


static func _is_name(file: String) -> bool:
	var other := file.replace("%", "")          # Godot counts it as forbidden, but every system takes it, and so do the player's songs
	return other != "" and file.length() <= 255 and other.validate_filename() == other and not file.begins_with(".")


static func _text(value: Variant, otherwise: String) -> String:
	return value.strip_edges().replace("\n", " ").left(200) if value is String and value.strip_edges() != "" else otherwise


static func _number(value: Variant, otherwise: float) -> float:
	return float(value) if (value is float or value is int) and is_finite(float(value)) else otherwise


static func _files(where: String) -> PackedStringArray:
	return DirAccess.get_files_at(where) if DirAccess.dir_exists_absolute(where) else PackedStringArray()


## A song ready to play from `from` seconds on: {"stream", "from", "length"} or {"why"}.
## An .mp3 is cut there, because the engine needs a quarter of a second to find a place in one, and the picture would stand still.
func prepare(song: Dictionary, from := 0.0) -> Dictionary:
	var file := FileAccess.open(song.path, FileAccess.READ)
	if file == null:
		return {"why": "missing"}
	if file.get_length() > MOST_SONG:
		return {"why": "too large"}
	var bytes := file.get_buffer(file.get_length())
	file.close()
	var x: Dictionary = media.look_through(bytes)
	if x.why != "":
		return {"why": "damaged", "more": x.why}
	from = from if from < x.seconds - 5.0 else 0.0
	if x.kind == "mp3" and from > 0.0:
		bytes = _rest_of(x.data, from)
	var stream: AudioStream = media.sound_from(bytes)
	if stream == null:
		return {"why": "damaged"}
	return {"stream": stream, "from": from, "cut": x.kind == "mp3" and from > 0.0, "length": x.seconds}


# `b` has been looked through: whole pieces of one kind, nothing between them.
func _rest_of(b: PackedByteArray, seconds: float) -> PackedByteArray:
	var is_first := b[1] & 0x18 == 0x18
	var sizes: PackedInt32Array = media._sizes_of(b[1], b[2])
	var rate: int = media.RATES[b[2] >> 2 & 3] >> (0 if is_first else 1 if b[1] & 0x18 == 0x10 else 2)
	var one := (1152.0 if is_first else 576.0) / rate
	var at := 0
	var gone := 0.0
	while at + 4 <= b.size() and gone < seconds:
		at += sizes[b[at + 2] >> 4] + (b[at + 2] >> 1 & 1)
		gone += one
	return b.slice(at)


## One small step on a file that the manager may write, too: read anew, change, raise the number, write beside, rename.
## `step` gets what is there. False if the file is gone or can't be read: then nothing is written.
static func change(path: String, step: Callable, may_be_new := false) -> bool:
	var now: Variant = {"format": 1, "number": 0}
	if FileAccess.file_exists(path):
		now = read_json(FileAccess.get_file_as_string(path))
	elif not may_be_new:
		return false
	if not now is Dictionary:
		return false
	step.call(now)
	now["number"] = int(_number(now.get("number"), 0.0)) + 1
	return write(path, now)


static func write(path: String, what: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path + ".new", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(what, "\t"))
	file.close()
	return DirAccess.rename_absolute(path + ".new", path) == OK


## What the text says, or null. Without a word in the game's log, unlike `JSON.parse_string`.
static func read_json(text: String) -> Variant:
	var reader := JSON.new()
	return reader.data if reader.parse(text) == OK else null
