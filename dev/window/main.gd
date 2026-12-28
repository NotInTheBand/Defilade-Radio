extends Control
## The radio's window without the game and without music, with made-up stations: to look at, to press on, and to try.
##   godot --path dev/window                                   try it by hand
##   godot --path dev/window -- --pictures=<folder>            a picture of each state
##   godot --path dev/window -- --try                          presses everything and says what went wrong
##   godot --headless --path dev/window -- --cost              how long it takes
## More for all: --radio=<folder of the mod>, --back=<picture> (behind it), --only=<part of a state's name>, --language=de, --size=1.5, --places=<file.json> (other stations for the pictures of a full dial)

var radio: String = ProjectSettings.globalize_path("res://../../defilade_radio/")

var window: CanvasLayer
var words: RefCounted
var asked := {}
var back := ColorRect.new()
var heard := []                          # what the window said: [what, value]
var battle := []                         # every click, wheel and key that reached what lies below the radio
var player := {}                         # a made-up radio behind the window, as far as it needs one


func _ready() -> void:
	for one in OS.get_cmdline_user_args():
		asked[one.trim_prefix("--").get_slice("=", 0)] = one.get_slice("=", 1) if "=" in one else true
	if asked.has("radio"):
		radio = asked.radio + "/"
	back.color = Color("41462f")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.gui_input.connect(func(e: InputEvent) -> void: battle.append(e))
	add_child(back)
	if asked.has("back"):
		var picture := TextureRect.new()
		picture.texture = ImageTexture.create_from_image(Image.load_from_file(asked.back))
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(picture)
	await get_tree().process_frame
	anew()
	if asked.has("pictures"):
		await load_part("pictures").new().run(self, asked.pictures)
		get_tree().quit()
	elif asked.has("cost"):
		load_part("cost").new().run(self)
		get_tree().quit()
	elif asked.has("try"):
		get_tree().quit(await load_part("tries").new().run(self))
	else:
		show_()


func load_part(name_: String) -> GDScript:
	return load("res://%s.gd" % name_)


## As DefiladeSE loads the parts of a mod: from text.
func script_of(name_: String) -> GDScript:
	var made := GDScript.new()
	made.source_code = FileAccess.get_file_as_string(radio + name_ + ".gd")
	var wrong := made.reload()
	if wrong != OK:
		push_error("%s.gd doesn't compile" % name_)
	return made


## A new window and the made-up radio as it is at the start.
func anew(language := "") -> void:
	if window != null:
		window.free()
	words = script_of("words").new()
	words.setup(radio + "text", language if language != "" else asked.get("language", "en"))
	window = script_of("window/window").new()
	add_child(window)
	window.build({"look": script_of("window/look"), "dial": script_of("window/dial"), "tin": script_of("window/tin")}, radio + "art", words.say)
	window.size = float(asked.get("size", "1"))
	window.said.connect(_said)
	window.look.use_plain(asked.has("plain"))
	for problem in window.look.problems:
		push_error(problem)
	heard.clear()
	battle.clear()
	player = {"part": "battle", "at": 49.5, "tuned": "winter", "strength": 1.0, "on": "winter", "paused": false, "has_manager": true, "key": "J", "has_auto": true,
		"places": [_place("ambience", "Ambience", 47.2), _place("winter", "Winter road", 49.5), _place("waiting", "Waiting for shells", 55.4), _place("trench", "Trench songs", 57.7)],
		"song": {"title": "First frost", "at": 74.0, "seconds": 231.0}, "volumes": {"music": 65.0, "voices": 100.0, "sounds": 80.0}, "mission": {}}


func _place(id: String, name_: String, dial: float, from := "") -> Dictionary:
	return {"id": id, "name": name_, "dial": dial, "from": from}


func show_(what := {}) -> void:
	player.merge(what, true)
	window.show_(player.duplicate(true))


# The least that a radio does, so that the window can be tried by hand.
func _said(what: String, value: Variant) -> void:
	heard.append([what, value])
	var stops: Array = [{"id": "auto", "dial": 29.0}] + player.places
	match what:
		"turn_to":
			var near := {}
			for one in stops:
				if near.is_empty() or absf(one.dial - value) < absf(near.dial - value):
					near = one
			var off := absf(near.dial - value)
			player.strength = clampf(1.0 - (off - 0.1) / 0.4, 0.0, 1.0) if near.id != "auto" or value > 35.0 else 1.0
			player.tuned = near.id if player.strength > 0.0 else ""
			player.on = near.id if player.strength > 0.0 and near.id != "auto" else "ambience" if player.tuned == "auto" else ""
			player.at = value
		"station": _tune(value)
		"back", "forward":
			var way := 1 if what == "forward" else -1
			var best := {}
			for one in stops:
				if (one.dial - player.at) * way > 0.3 and (best.is_empty() or absf(one.dial - player.at) < absf(best.dial - player.at)):
					best = one
			if not best.is_empty():
				_tune(best.id)
		"pause": player.paused = not player.paused
		"next": player.song = {"title": "Low sun" if player.song.get("title") != "Low sun" else "First frost", "at": 0.0, "seconds": 198.0}
		"volume": player.volumes[value.which] = float(value.to)
		"let it": player.mission.merge({"state": "steers", "at": 53.0}, true)
		"keep my music": player.mission.state = "no"
		"take back": player.mission.state = "given"
	window.show_(player.duplicate(true))


func _tune(id: String) -> void:
	player.tuned = id
	player.strength = 1.0
	player.on = "ambience" if id == "auto" else id
	player.at = 29.0
	for one in player.places:
		if one.id == id:
			player.at = one.dial


func _unhandled_key_input(e: InputEvent) -> void:
	battle.append(e)
	if e.pressed and not asked.has("try") and e.physical_keycode == KEY_J:
		window.toggle()
