extends Node
## Reads sounds beside the game, one after the other, and has media.gd look through each before the engine gets it. Keeps what was
## used last in memory.

const MOST_KEPT := 96 * 1024 * 1024      # of sounds in memory, all mods together. What plays holds on to its own
const LARGEST := 100 * 1024 * 1024       # one file
const KINDS := ["ogg", "mp3", "wav", "qoa"]

var media: GDScript                  # engine/media.gd
var door: Node
var _kept := {}                      # key -> {"stream", "bytes"}, what was used last stands at the end
var _wait := []                      # sounds to read
var _job := -1
var _now: RefCounted
var _done := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Why this path isn't read, or "".
static func why_no_path(file: String) -> String:
	# Only a file inside of the mod's own folder. On Windows, already looking at \\server\file signs in to that server.
	if file == "" or file.contains(":") or file.contains("\\") or file.begins_with("/") or ".." in file.split("/"):
		return "bad_path"
	return "" if file.get_extension().to_lower() in KINDS else "wrong_kind"


func want(sound: RefCounted) -> void:
	if not sound in _wait and sound != _now:
		_wait.append(sound)


## The prepared sound, or null if it isn't in memory. Then it is read again, unless it can't be.
func stream_of(sound: RefCounted) -> AudioStream:
	var key := sound.get_instance_id()
	if _kept.has(key):
		var one: Dictionary = _kept[key]
		_kept.erase(key)
		_kept[key] = one
		return one.stream
	if sound._state != sound.BAD:
		want(sound)
	return null


## Whether it is on its way.
func is_coming(sound: RefCounted) -> bool:
	return sound == _now or sound in _wait


## Now, in this picture. For a short sound that has to be there at once.
func read_now(sound: RefCounted) -> void:
	_wait.erase(sound)
	var out := {}
	_read(sound._file, sound._bytes, sound._reader, media, out)
	_take(sound, out)


## A stream that we made ourselves.
func keep(sound: RefCounted, stream: AudioStream, bytes: int) -> void:
	_take(sound, {"stream": stream, "bytes": bytes, "kind": "wav", "why": ""})


func forget(n: int) -> void:
	_wait = _wait.filter(func(s: RefCounted) -> bool: return s._n != n)


func let_go() -> void:
	_wait.clear()
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	_now = null
	_kept.clear()


func _process(_seconds: float) -> void:
	if _job >= 0:
		if not WorkerThreadPool.is_task_completed(_job):
			return
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
		var sound := _now
		_now = null
		_take(sound, _done)
	# Whoever is dropped by their mod has nobody left but us.
	while _job < 0 and not _wait.is_empty():
		_now = _wait.pop_front()
		if _now.get_reference_count() <= 1:
			_now = null
			continue
		_done = {}
		_job = WorkerThreadPool.add_task(_read.bind(_now._file, _now._bytes, _now._reader, media, _done))


# Runs beside the game: touches nothing but what it is given.
static func _read(file: String, bytes: PackedByteArray, reader: Callable, how: GDScript, out: Dictionary) -> void:
	out["stream"] = null
	out["why"] = ""
	if file != "":
		var open := FileAccess.open(file, FileAccess.READ)
		if open == null:
			out.why = "no_file"
			return
		if open.get_length() > LARGEST:
			out.why = "too_large"
			return
		bytes = open.get_buffer(open.get_length())
		open.close()
	elif not reader.is_null():
		var got: Variant = reader.call() if reader.is_valid() else null
		if not got is PackedByteArray or got.is_empty():
			out.why = "no_file"
			return
		bytes = got
	if bytes.size() > LARGEST:
		out.why = "too_large"
		return
	out["bytes"] = bytes.size()
	out["kind"] = how.kind_of(bytes)
	out.stream = how.sound_from(bytes)
	if out.stream == null:
		out.why = "damaged" if out.kind != "" else "wrong_kind"


func _take(sound: RefCounted, out: Dictionary) -> void:
	if out.get("stream") == null:
		sound._why = out.get("why", "damaged")
		sound._state = sound.BAD
		_kept.erase(sound.get_instance_id())
		door.tell(sound._n, "%s can't be played: %s." % [sound._title if sound._title != "" else "A sound", sound._why])
		sound.ready.emit()
		return
	var stream: AudioStream = out.stream
	for part in sound._clip:
		stream.set_meta(part, sound._clip[part])
	var all: int = out.bytes
	for other in _kept:
		all += _kept[other].bytes
	for other in _kept.keys():
		if all > MOST_KEPT or not is_instance_valid(instance_from_id(other)):
			all -= _kept[other].bytes
			_kept.erase(other)
	_kept[sound.get_instance_id()] = {"stream": stream, "bytes": out.bytes}
	var first: bool = sound._state == sound.LOADING
	sound._kind = out.kind
	sound._seconds = maxf(minf(stream.get_meta("to", INF), stream.get_length()) - stream.get_meta("from", 0.0), 0.0)
	sound._state = sound.GOOD
	if sound._seconds <= 0.0:
		sound._why = "damaged"
		sound._state = sound.BAD
	if first:
		sound.ready.emit()
