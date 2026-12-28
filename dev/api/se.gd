extends Node
## A small stand-in for DefiladeSE with the few things that Radio's API and the examples use. Our own code. Events are heard at once,
## and a mod that is taken out loses its node and its events, as with the real one.

class Api extends RefCounted:
	var _se
	var mod_id := ""
	var mod_dir := ""
	var manifest := {}

	func get_se() -> Node: return _se
	func on(what: String, callback: Callable) -> void: _se.events.append([mod_id, what, callback])
	func emit(what: String, payload: Variant = null) -> void:
		for e in _se.events.duplicate():
			if e[1] == what and e[2].is_valid():
				e[2].call(payload)
	func load_script(file: String) -> GDScript: return _se.compile(mod_dir.path_join(file))
	func is_in_match() -> bool: return _se.in_match
	func notify(text: String, _kind := "info", _seconds := 3.0) -> void: _se.log.append("%s says: %s" % [mod_id, text])
	func log_info(text: String) -> void: _se.log.append("%s: %s" % [mod_id, text])
	func log_warn(text: String) -> void: _se.log.append("%s WARN: %s" % [mod_id, text])
	func log_error(text: String) -> void: _se.log.append("%s ERROR: %s" % [mod_id, text])
	func register_hotkey(id: String, _key: int, _text: String, callback: Callable) -> void: _se.keys["%s/%s" % [mod_id, id]] = callback

signal mods_changed

var mods := {}
var events := []
var keys := {}
var log := []
var in_match := false


func compile(file: String) -> GDScript:
	if not FileAccess.file_exists(file):
		return null
	var made := GDScript.new()
	made.source_code = FileAccess.get_file_as_string(file)
	return made if made.reload() == OK else null


func api_of(id: String) -> Api:
	var api := Api.new()
	api._se = self
	api.mod_id = id
	return api


func start(dir: String) -> Node:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("mod.json")))
	var api := api_of(manifest.id)
	api.mod_dir = dir
	api.manifest = manifest
	var script := compile(dir.path_join(manifest.get("entry", "main.gd")))
	var made: Node = script.new() if script != null else null
	mods[manifest.id] = {"dir": dir, "manifest": manifest, "instance": made, "api": api, "status": "loaded"}
	if made == null:
		mods_changed.emit()                # a mod without a script, as with the real one
		return null
	add_child(made)
	if made.has_method("_mod_init"):
		made._mod_init(api)
	if made.has_method("_mod_ready"):
		made._mod_ready.call_deferred(api)
	mods_changed.emit()
	return made


func stop(id: String) -> void:
	var made = mods[id].instance
	if made != null:
		if made.has_method("_mod_unload"):
			made._mod_unload()
		made.queue_free()
	mods[id].instance = null
	mods[id].status = "unloaded"
	events = events.filter(func(e: Array) -> bool: return e[0] != id)
	mods_changed.emit()
