extends Node
## Reads sounds beside the game, for each mod one after the other, so that a slow one holds up only itself, and has media.gd look through each before the engine gets it. Keeps what was
## used last in memory.

const MOST_KEPT := 128 * 1024 * 1024     # of sounds in memory, all mods together. What plays holds on to its own
const LARGEST := 100 * 1024 * 1024       # one file
const WAITS := 2000                  # ms for a mod's function that still reads while its mod goes
const KINDS := ["ogg", "mp3", "wav", "qoa"]

var media: GDScript                  # engine/media.gd
var door: Node
var _kept := {}                      # key -> {"stream", "bytes"}, what was used last stands at the end
var _wait := {}                      # number of a mod -> sounds to read
var _jobs := {}                      # number of a mod -> [task, sound, result]
var _hangs := []                     # jobs of mods that are gone


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Why this path isn't read, or "".
static func why_no_path(file: String) -> String:
	# Only a file inside of the mod's own folder. On Windows, already looking at \\server\file signs in to that server.
	if file == "" or file.contains(":") or file.contains("\\") or file.begins_with("/") or ".." in file.split("/"):
		return "bad_path"
	return "" if file.get_extension().to_lower() in KINDS else "wrong_kind"


func want(sound: RefCounted) -> void:
	if not is_coming(sound):
		_wait.get_or_add(sound._n, []).append(sound)


## Before whatever else this mod has to have read.
func first(sound: RefCounted) -> void:
	var line: Array = _wait.get(sound._n, [])
	if sound in line and line[0] != sound:
		line.erase(sound)
		line.push_front(sound)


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
	return _jobs.has(sound._n) and _jobs[sound._n][1] == sound or sound in _wait.get(sound._n, [])


## Now, in this picture. For a short sound that has to be there at once.
func read_now(sound: RefCounted) -> void:
	if _wait.has(sound._n):
		_wait[sound._n].erase(sound)
	var out := {}
	_read(sound._file, sound._bytes, sound._reader, media, out)
	_take(sound, out)


## A stream that we made ourselves.
func keep(sound: RefCounted, stream: AudioStream, bytes: int) -> void:
	_take(sound, {"stream": stream, "bytes": bytes, "kind": "wav", "why": ""})


## The mod is gone: afterwards none of its functions runs any more, unless it hangs.
func forget(n: int) -> void:
	_wait.erase(n)
	if not _jobs.has(n):
		return
	var job: Array = _jobs[n]
	_jobs.erase(n)
	var end := Time.get_ticks_msec() + WAITS
	while not WorkerThreadPool.is_task_completed(job[0]):
		if Time.get_ticks_msec() > end:
			door.api.log_warn("A function that a mod gave to load_bytes doesn't come to an end.")
			_hangs.append(job)
			return
		OS.delay_msec(2)
	WorkerThreadPool.wait_for_task_completion(job[0])


func let_go() -> void:
	for n in _jobs.keys():
		forget(n)
	_wait.clear()
	_kept.clear()


func _process(_seconds: float) -> void:
	for n in _jobs.keys():
		var job: Array = _jobs[n]
		if WorkerThreadPool.is_task_completed(job[0]):
			WorkerThreadPool.wait_for_task_completion(job[0])
			_jobs.erase(n)
			_take(job[1], job[2])
	for job in _hangs.duplicate():
		if WorkerThreadPool.is_task_completed(job[0]):
			WorkerThreadPool.wait_for_task_completion(job[0])
			_hangs.erase(job)
	for n in _wait.keys():
		while not _jobs.has(n) and not _wait[n].is_empty():
			var sound: RefCounted = _wait[n].pop_front()
			# Whoever is dropped by their mod has nobody left but us.
			if sound.get_reference_count() > 1:
				var out := {}
				_jobs[n] = [WorkerThreadPool.add_task(_read.bind(sound._file, sound._bytes, sound._reader, media, out), true), sound, out]
		if _wait[n].is_empty():
			_wait.erase(n)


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
	elif how.is_far_too_loud(out.stream):
		out.stream = null
		out.why = "damaged"


func _take(sound: RefCounted, out: Dictionary) -> void:
	if out.get("stream") == null:
		sound._why = out.get("why", "damaged")
		sound._state = sound.BAD
		sound._seconds = 0.0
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
