extends SceneTree
## Tries beside.gd and hands.gd with a made-up loader and game: godot --headless --path . --script dev/tests/beside.gd
## Every line has to say ok.

var bad := 0
var toasts := []


class Loader extends Node:
	var registered_hotkeys := []
	var mods := {}


class Door extends RefCounted:
	var mod_id := "defilade_radio"
	var se: Node
	var told: Array
	var settings := {}
	func get_se() -> Node: return se
	func register_hotkey(action: String, code: int, what: String, c: Callable) -> void:
		se.registered_hotkeys.append({"mod_id": mod_id, "action_id": action, "keycode": code, "description": what, "callable": c})
	func register_setting(id: String, about: Dictionary) -> Variant: return settings.get(id, about.default)
	func show_toast(text: String) -> void: told.append(text)


class Command extends Node:
	var rects: Array[Rect2] = []
	func panel_rects(_foot := true) -> Array[Rect2]: return rects


class Game extends Node:
	var command: Variant


func check(yes: bool, what: String) -> void:
	print(("ok   " if yes else "BAD  ") + what)
	bad += 0 if yes else 1


func script_of(path: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = FileAccess.get_file_as_string("res://defilade_radio/" + path)
	return s if s.reload() == OK else null


func press(code: int, physical := -1) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code if physical < 0 else physical
	e.pressed = true
	return e


func made(settings := {}) -> Array:
	var se := Loader.new()
	root.add_child(se)
	var door := Door.new()
	door.se = se
	door.told = toasts
	door.settings = settings
	var b: RefCounted = script_of("beside.gd").new()
	return [se, door, b]


func _initialize() -> void:
	await process_frame                      # until then nothing is in the tree
	_keys()
	_places()
	_music()
	_hands()
	print("%s" % ("all ok" if bad == 0 else "%d BAD" % bad))
	quit(1 if bad else 0)


func _keys() -> void:
	var m := made()
	var se: Node = m[0]
	var b: RefCounted = m[2]
	b.setup(m[1])
	check(b.is_ours(press(KEY_J)) and not b.is_ours(press(KEY_K)), "J is ours, K isn't")
	check(se.registered_hotkeys.size() == 1 and not se.registered_hotkeys[0].callable.is_valid(), "the loader knows the key and has nothing to call")
	check(b.is_ours(press(KEY_J, KEY_C)), "another keyboard: the letter J counts, wherever it is")
	se.registered_hotkeys[0].keycode = KEY_F7
	check(b.is_ours(press(KEY_F7)) and not b.is_ours(press(KEY_J)) and b.key_name() == "F7", "the manager has moved it to F7")
	b.choose("O")
	check(b.is_ours(press(KEY_O)) and not b.is_ours(press(KEY_F7)), "another one chosen under F9")
	b.choose("nonsense")
	check(b.is_ours(press(KEY_J)), "a setting that makes no sense gives J")
	# Another mod.
	se.registered_hotkeys.append({"mod_id": "late", "action_id": "x", "keycode": KEY_J, "callable": _keys})
	check(b.is_ours(press(KEY_J)), "a mod that comes later doesn't take it")
	se.registered_hotkeys.push_front({"mod_id": "early", "action_id": "x", "keycode": KEY_J, "callable": _keys})
	toasts.clear()
	check(not b.is_ours(press(KEY_J)) and not b.is_ours(press(KEY_J)), "a mod that was there first keeps it")
	check(toasts.size() == 1 and "early" in toasts[0], "and the player hears of it once")
	var slips := []
	b.note = func(head: String, body: String) -> void: slips.append([head, body])
	b.say = func(key: String, about: Dictionary) -> String: return "%s %s" % [key, about]
	b._told.clear()
	b.is_ours(press(KEY_J))
	check(slips.size() == 1 and slips[0][0].begins_with("note.key_mod ") and slips[0][1].begins_with("note.key_mod.about ") and "early" in slips[0][1] and toasts.size() == 1, "with the radio's words on the radio's own slip, %s" % [slips])
	b.note = Callable()
	b.say = Callable()
	b._told.clear()
	se.registered_hotkeys = [7, {}, {"mod_id": "early", "keycode": "J"}]
	check(b.is_ours(press(KEY_J)), "a list with nonsense in it does no harm")
	se.free()
	check(b.is_ours(press(KEY_J)), "without the loader J stays")
	# The game's own keys.
	var g := made()
	g[2].setup(g[1])
	var keys := GDScript.new()
	keys.source_code = "static var stamp := 1\nstatic var on_it := 0\nstatic func ids() -> Array: return [&\"a\"]\nstatic func slots(_id: StringName) -> Array: return [KEY_A, on_it]\n"
	keys.reload()
	g[2]._hotkeys = keys
	check(g[2].is_ours(press(KEY_J)), "no order of the game on J")
	keys.set("on_it", KEY_J)
	keys.set("stamp", 2)
	toasts.clear()
	check(not g[2].is_ours(press(KEY_J)) and toasts.size() == 1, "the player has put an order on J: the game goes first, and says so")
	keys.set("on_it", KEY_J | KEY_MASK_SHIFT)
	keys.set("stamp", 3)
	check(g[2].is_ours(press(KEY_J)), "an order on Shift with J leaves J alone")
	g[0].free()


func _places() -> void:
	var b: RefCounted = script_of("beside.gd").new()
	var game := Game.new()
	var command := Command.new()
	game.command = command
	var size := Vector2(300, 280)
	for screen: Vector2 in [Vector2(1600, 900), Vector2(1280, 720), Vector2(1920, 1080)]:
		var corner := screen - size - Vector2(24, 24)
		b.new_battle()
		check(b.place(size, screen) == corner, "%s without a battle: the corner" % screen)
		command.rects = [Rect2(screen.x - 308, 8, 300, 300)]
		check(b.place(size, screen, game) == corner, "%s, a short panel: the corner" % screen)
		command.rects = [Rect2(screen.x - 308, 8, 300, screen.y - 200), Rect2(8, screen.y - 200, 420, 192)]
		var at: Vector2 = b.place(size, screen, game)
		check(at.x > 420 and not command.rects.any(func(r: Rect2) -> bool: return r.intersects(Rect2(at, size))), "%s, a long panel and a squad's card: beside both" % screen)
		command.rects = [Rect2(screen.x - 308, 8, 300, 300)]
		check(b.place(size, screen, game) == at, "%s, the panel gets shorter: it doesn't jump back" % screen)
		b.new_battle()
		check(b.place(size, screen, game) == corner, "%s, the next battle: the corner again" % screen)
	game.command = null
	check(b.place(size, Vector2(1600, 900), game) == Vector2(1276, 596), "a game without that panel: the corner")
	command.free()
	game.command = command
	check(b.place(size, Vector2(1600, 900), game) == Vector2(1276, 596), "a panel that was deleted: the corner")
	game.free()
	check(b.place(size, Vector2(1600, 900), game) == Vector2(1276, 596), "a game that was deleted: the corner")
	check(b.place(size, Vector2(200, 200)) == Vector2.ZERO, "a tiny window: never outside of it")
	var on := Vector2(1600, 900)
	var goals := Rect2(1288, 292, 300, 400)
	var talk := Rect2(480, 446, 640, 316)
	var kept := []                       # filled anew each time, because a function written in line keeps the list it saw first
	b.kept_free = func() -> Array: return kept
	kept.assign([goals])
	var free: Vector2 = b.place(size, on)
	check(Rect2(Vector2.ZERO, on).encloses(Rect2(free, size)) and not kept.any(func(r: Rect2) -> bool: return r.intersects(Rect2(free, size))), "another mod keeps a place free: the radio stands beside it, at %s" % free)
	check(free.y == 596.0, "and still on the lower edge")
	kept.assign([goals, talk])
	check(b.place(size, on) == Vector2(168, 596), "two of them: beside both, at %s" % b.place(size, on))
	check(b.place(size, on, null, Vector2(8, 5)).y == 615.0, "with another distance to the edges")
	# The corner is taken for good, and in the place beside it a panel comes and goes.
	b.new_battle()
	var stood := []
	for i in 12:
		kept.assign([goals, talk] if i % 2 == 0 else [goals, talk, Rect2(12, 640, 400, 250)])
		if stood.is_empty() or b.place(size, on) != stood.back():
			stood.append(b.place(size, on))
	check(stood.size() <= 2, "a panel that comes and goes: it makes way once and then stays, %s" % [stood])
	b.new_battle()
	kept.assign([Rect2(0, 0, 1600, 700)])
	check(b.place(size, on).y == 596.0, "nothing is free: where it covers least")
	b.new_battle()
	kept.assign([Rect2(968, 292, 300, 404), Rect2(320, 432, 640, 150)])
	check(b.place(Vector2(320, 299), Vector2(1280, 720), null, Vector2(6, 2)).x == 6.0, "a small screen, goals at the right, words in the middle: the left edge")
	b.new_battle()
	kept.assign([])
	b.kept_free = Callable()
	b.new_battle()
	check(b.place(size, on) == Vector2(1276, 596), "nothing kept free any more: the corner")


func _music() -> void:
	var m := made()
	var se: Node = m[0]
	var b: RefCounted = m[2]
	b.setup(m[1])
	check(b.other_music() == "", "nobody plays")
	var layer := CanvasLayer.new()
	var music := AudioStreamPlayer.new()
	var tone := AudioStreamWAV.new()
	tone.data.resize(88200)
	tone.loop_mode = AudioStreamWAV.LOOP_FORWARD
	tone.loop_end = 44100
	music.stream = tone
	music.name = "MenuMusic"
	layer.add_child(music)
	se.add_child(layer)
	se.mods = {"defilade_radio": {"nodes": [layer]}, "undone": 3, "other": {"manifest": {"name": "Another mod"}, "nodes": [layer, null], "instance": null}}
	check(b.other_music() == "", "a player that stands still doesn't count")
	music.play()
	check(b.other_music() == "Another mod", "another mod's music in the menu")
	check(b.other_music(["other"]) == "", "not if it is one we let play")
	music.volume_db = -60.0
	check(b.other_music() == "", "nor if nobody can hear it")
	music.volume_db = 0.0
	music.name = "Rain"
	check(b.other_music() == "", "rain isn't music")
	layer.free()
	check(b.other_music() == "", "its nodes were deleted")
	se.free()


func _hands() -> void:
	var h: Node = script_of("hands.gd").new()
	var ours := [true]
	h.is_ours = func(e: InputEventKey) -> bool: return ours[0] and e.keycode == KEY_J
	h.window = null
	root.add_child(h)
	var taps := []
	h.tapped.connect(func() -> void: taps.append(1))
	var up := press(KEY_J)
	up.pressed = false
	h._input(press(KEY_J)); h._input(up)
	check(taps.size() == 1, "a tap")
	ours[0] = false
	h._input(press(KEY_J)); h._input(up)
	check(taps.size() == 1, "somebody else's key: no tap")
	ours[0] = true
	h._input(press(KEY_J))
	ours[0] = false
	h._input(up)
	check(taps.size() == 2 and not h._down, "the key went to somebody else while it was held: it still comes up")
	h.free()
