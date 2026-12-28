extends Node
## Stands in for DefiladeSE with what Radio, its API and the example mods use of it. Written by us. As with the real one, events are
## heard at once, scripts are compiled from text, a lower priority is loaded first, and a mod that is taken out loses its events.

class Api extends RefCounted:
	var _se: Node
	var mod_id := ""
	var mod_dir := ""
	var manifest := {}

	func get_se() -> Node: return _se
	func get_game() -> Variant: return _se.game
	func get_tree() -> SceneTree: return _se.get_tree()
	func get_root() -> Window: return _se.get_tree().root
	func is_in_match() -> bool: return is_instance_valid(_se.game) and not _se.game.cfg.backdrop
	func is_online_mp() -> bool: return _se.online
	func get_ui_language() -> String: return _se.language
	func resolve_path(file: String) -> String: return file if file.is_absolute_path() else mod_dir.path_join(file)
	func load_script(file: String) -> GDScript: return _se.compile(resolve_path(file))
	func on(what: String, callback: Callable) -> void: _se.events.append([mod_id, what, callback])

	func emit(what: String, payload: Variant = null) -> void:
		for e in _se.events.duplicate():
			if e[1] == what and e[2].is_valid():
				e[2].call(payload)

	func register_setting(key: String, spec: Dictionary) -> Variant:
		_se.specs["%s/%s" % [mod_id, key]] = spec
		return _se.settings.get_or_add("%s/%s" % [mod_id, key], spec.get("default"))

	func get_setting(key: String, default_val: Variant = null) -> Variant:
		return _se.settings.get("%s/%s" % [mod_id, key], default_val)

	func set_setting(key: String, value: Variant) -> void:
		_se.settings["%s/%s" % [mod_id, key]] = value
		_se.wrote += 1
		emit("setting_changed", {"mod_id": mod_id, "key": key, "value": value})

	func register_hotkey(id: String, _key: int, _text: String, callback: Callable) -> void: _se.keys["%s/%s" % [mod_id, id]] = callback
	func register_quick_button(id: String, _label: String, _hotkey: String, callback: Callable, _order := 100) -> void: _se.keys["%s/%s" % [mod_id, id]] = callback
	func unregister_quick_button(id: String) -> void: _se.keys.erase("%s/%s" % [mod_id, id])
	func notify(text: String, _kind := "info", _seconds := 3.0) -> void: _se.log.append("%s says: %s" % [mod_id, text])
	func log_info(text: String) -> void: _se.log.append("%s: %s" % [mod_id, text])
	func log_warn(text: String) -> void: _se.log.append("%s WARN: %s" % [mod_id, text])
	func log_error(text: String) -> void: _se.log.append("%s ERROR: %s" % [mod_id, text])

var mods := {}
var events := []
var keys := {}
var settings := {}                       # "mod/key": value, also set by a test before a mod starts
var specs := {}
var log := []
var wrote := 0                           # how often the settings file would have been written
var online := false
var has_screen := true                   # false: like the program that only works out a battle
var language := "en"
var game: Variant = null


func compile(file: String) -> GDScript:
	if not FileAccess.file_exists(file):
		return null
	var made := GDScript.new()
	made.source_code = FileAccess.get_file_as_string(file)
	return made if made.reload() == OK else null


## Starts the mod in this folder and returns its node, or null.
func start(dir: String) -> Node:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("mod.json")))
	var api := Api.new()
	api._se = self
	api.mod_id = manifest.id
	api.mod_dir = dir
	api.manifest = manifest
	var script := compile(dir.path_join(manifest.get("entry", "main.gd")))
	if script == null:
		api.log_error("its script can't be read")
		return null
	var made: Node = script.new()
	mods[manifest.id] = {"dir": dir, "manifest": manifest, "instance": made, "api": api, "status": "loaded"}
	if "without_screen_too" in made:
		made.without_screen_too = has_screen    # the checks have no screen, and Radio would rest
	add_child(made)
	if made.has_method("_mod_init"):
		made._mod_init(api)
	if made.has_method("_mod_ready"):
		made._mod_ready.call_deferred(api)
	return made


## Switched off, as under F9.
func stop(id: String) -> void:
	var made: Variant = mods[id].instance
	mods[id].instance = null
	mods[id].status = "disabled"
	if is_instance_valid(made):
		if made.has_method("_mod_unload"):
			made._mod_unload()
		made.free()
	events = events.filter(func(e: Array) -> bool: return e[0] != id)
