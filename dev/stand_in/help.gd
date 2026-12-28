extends Node
## What every test in dev/tests stands on: a made-up game, a made-up DefiladeSE, and hands for keys and the mouse.
## A test is a function test_... in a file that begins with: extends "res://help.gd". Each one runs in a program of its own.

const RADIO := "defilade_radio"
const Se := preload("res://se.gd")
const Game := preload("res://game.gd")

var mods := ""                           # folder with the mods: defilade_radio with test tones as Ambience, and the examples
var tones := ""                          # dev/tones
var folder := ""                         # the player's own: mod_music/defilade_radio
var se: Node
var game: Node
var radio: Node
var checks := 0
var failed := 0
var longest := 0.0                       # the longest picture since a test set it to 0, in ms
var _last := 0
var _buses := 0


func prepare() -> void:
	folder = ProjectSettings.globalize_path("user://mod_music/" + RADIO)
	for bus in ["RadioSpk", "HqVoice"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	_buses = AudioServer.bus_count
	game = Game.new()
	add_child(game)
	se = Se.new()
	se.name = "DefiladeSE"
	se.game = game
	get_tree().root.add_child.call_deferred(se)
	await get_tree().process_frame


func clear_away() -> void:
	for id in se.mods.keys():
		if se.mods[id].instance != null:
			se.stop(id)
	await wait(0.2)
	same(AudioServer.bus_count, _buses, "with every mod switched off, no sound channel stays")
	for line in se.log:
		if " ERROR: " in line:
			check(false, "nothing in the log: " + line)


func start_radio() -> Node:
	radio = se.start(mods.path_join(RADIO))
	check(radio != null, "Radio starts")
	return radio


func stop_radio() -> void:
	se.stop(RADIO)
	radio = null


func check(yes: bool, what: String) -> bool:
	checks += 1
	if not yes:
		failed += 1
	print(("ok      " if yes else "FAILED  ") + what)
	return yes


func same(is_: Variant, should: Variant, what: String) -> bool:
	return check(is_ == should, what if is_ == should else "%s: it is %s and should be %s" % [what, is_, should])


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func until(what: Callable, at_most := 6.0) -> bool:
	var end := Time.get_ticks_msec() + at_most * 1000.0
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		await get_tree().process_frame
	return false


func _process(_seconds: float) -> void:
	var now := Time.get_ticks_usec()
	if _last > 0:
		longest = maxf(longest, (now - _last) / 1000.0)
	_last = now


# --- Files of the player ------------------------------------------------------------------------------

## As the manager does it: written beside its place, then renamed.
func write(file: String, what: Variant) -> void:
	var path := folder.path_join(file)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	f.store_string(what if what is String else JSON.stringify(what))
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)


func read(file: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(file)))


func add_song(tone: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder.path_join("songs"))
	DirAccess.copy_absolute(tones.path_join(tone), folder.path_join("songs").path_join(tone))


# --- Hands ----------------------------------------------------------------------------------------------

func key(code: Key, down: bool, shift := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	e.shift_pressed = shift
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func tap(code: Key, shift := false) -> void:
	key(code, true, shift)
	await get_tree().process_frame
	key(code, false, shift)


func mouse(button: MouseButton, down: bool, at: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = at
	e.global_position = at
	get_viewport().push_input(e)


func click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	mouse(button, true, at)
	mouse(button, false, at)


func move(to: Vector2, held := MOUSE_BUTTON_MASK_LEFT) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to
	e.global_position = to
	e.button_mask = held
	get_viewport().push_input(e)
