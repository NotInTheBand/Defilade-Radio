extends "res://help.gd"
## Radio beside other mods while it runs. What beside.gd works out by itself is in beside.gd.


func _tap(code: int) -> void:
	key(code, true)
	await get_tree().process_frame
	key(code, false)


func test_make_room() -> void:
	get_window().size = Vector2i(1280, 648)
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	var at: Vector2 = radio.window.tin.position
	var goals: Array[Rect2] = [Rect2(900, 300, 380, 300)]
	radio.beside.kept_free = func() -> Array[Rect2]: return goals
	await wait(0.4)
	check(radio.window.tin.position != at and not Rect2(radio.window.tin.position, radio.window.tin.size).intersects(goals[0]), "a list of goals at the right: the radio goes aside")
	radio.window.make_room(true)
	check(not radio.window.is_seen(), "somebody needs the whole screen: nothing of it is there")
	radio.window.make_room(false)
	check(radio.window.is_seen() and radio.window.is_open, "and it comes back as it was")
	stop_radio()


func test_key_below_a_page() -> void:
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	var page := CanvasLayer.new()
	page.layer = 52
	var ground := ColorRect.new()
	page.add_child(ground)
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(page)
	for i in 3:
		await _tap(KEY_J)
		check(radio.window.is_open, "a page lies above the radio: the key leaves it as it is")
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	await _tap(KEY_J)
	check(not radio.window.is_open, "one can see through it: the key puts the radio away")
	ground.mouse_filter = Control.MOUSE_FILTER_STOP
	await _tap(KEY_J)
	check(not radio.window.is_open, "covered again: it stays away")
	ground.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	ground.size.y = 100
	await _tap(KEY_J)
	check(radio.window.is_open, "a page somewhere else on the screen doesn't matter")
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.hide()
	await _tap(KEY_J)
	check(not radio.window.is_open, "and neither does one that is closed")
	page.free()
	stop_radio()


func test_every_size() -> void:
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	var w: Node = radio.window
	var aside := 0
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(2560, 1080)]:
		get_window().size = screen
		await get_tree().process_frame
		var on := get_viewport().get_visible_rect()
		var panel: Array[Rect2] = [Rect2(on.end.x - 312, 60, 300, on.size.y * 0.7)]
		radio.beside.kept_free = func() -> Array[Rect2]: return panel
		for size: float in [0.8, 1.0, 1.25, 1.5]:
			w.size = size
			w.open()
			w.place()
			await until(func() -> bool: return w.tin.out == 1.0)
			var open := Rect2(w.tin.position, w.tin.frame() * w.tin.k)
			var what := "%s at %d%%" % [screen, size * 100]
			check(on.encloses(open), "%s: all of it is on the screen, %s" % [what, open])
			check(not open.intersects(panel[0]), "%s: beside the panel" % what)
			aside += int(open.end.x < panel[0].position.x)
			w.put_away()
			await until(func() -> bool: return w.tin.out == 0.0)
			w.place()
			check(w.tin.position == open.position, "%s: put away, it slid straight down" % what)
			var out: float = on.size.y - w.tin.position.y - w.tin.drop * w.tin.k
			check(out > 20.0 and out < 70.0, "%s: only its handle looks out, %.0f high" % [what, out])
	check(aside > 2, "the large ones had to go aside")
	stop_radio()


func test_key_setting() -> void:
	se.settings["defilade_radio/key"] = "O"
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	await _tap(KEY_J)
	check(radio.window.is_open, "J does nothing any more")
	await _tap(KEY_O)
	check(not radio.window.is_open, "the chosen key does")
	stop_radio()


func test_music_of_others() -> void:
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	var theirs := AudioStreamPlayer.new()
	theirs.name = "MenuMusic"
	theirs.stream = AudioStreamOggVorbis.load_from_file(tones.path_join("noise.ogg"))     # an AudioStreamGenerator can crash when it is deleted while it plays
	theirs.stream.loop = true
	add_child(theirs)
	theirs.play()
	se.mods["another"] = {"manifest": {"name": "Another mod"}, "nodes": [theirs], "instance": null}
	check(await until(func() -> bool: return radio.player.mute_to == 1.0), "another mod plays in the menu: on Auto the radio rests")
	radio._do("station", "ambience")
	check(await until(func() -> bool: return radio.player.mute_to == 0.0), "a station tuned in by hand is heard")
	radio._do("station", "auto")
	check(await until(func() -> bool: return radio.player.mute_to == 1.0), "back on Auto it rests again")
	radio.api.set_setting("auto", false)
	check(radio.stations.tuned == "ambience" and radio.player.mute_to == 1.0, "Auto switched off: on Ambience by itself, it still rests")
	stop_radio(); start_radio()
	check(await until(func() -> bool: return radio.stations.tuned == "ambience" and radio.player.mute_to == 1.0), "also after a restart")
	radio._do("station", "ambience")
	check(radio.player.mute_to == 0.0, "Ambience chosen by hand is heard")
	stop_radio(); start_radio()
	await until(func() -> bool: return radio.player.song != "")
	await wait(1.2)
	check(radio.player.mute_to == 0.0 and radio.stations.tuned == "ambience", "after a restart, too")
	radio.api.set_setting("auto", true)
	check(radio.stations.tuned == "ambience" and radio.stations.dial()[0] == "auto", "Auto switched on: it is back, and the needle stays")
	radio._do("station", "auto")
	check(await until(func() -> bool: return radio.player.mute_to == 1.0), "on Auto it rests")
	game.begin(true)
	check(await until(func() -> bool: return radio.player.mute_to == 0.0), "in a battle nobody is asked")
	se.mods.erase("another")
	stop_radio()


## Switched on in a running game, by our manager or under F9, the radio still hears a key after the mods that go first in a normal start.
func test_started_late() -> void:
	var ids := {"early": 10, "with_page": 100}
	for id: String in ids:
		var dir := OS.get_user_data_dir().path_join("late").path_join(id)
		DirAccess.make_dir_recursive_absolute(dir)
		FileAccess.open(dir.path_join("mod.json"), FileAccess.WRITE).store_string(JSON.stringify({"id": id, "name": id, "version": "1", "priority": ids[id]}))
		FileAccess.open(dir.path_join("main.gd"), FileAccess.WRITE).store_string(
				"extends Node\nvar open := false\nvar heard := 0\nfunc _input(e: InputEvent) -> void:\n" +
				"\tif open and e is InputEventKey:\n\t\theard += int(e.pressed)\n\t\tget_viewport().set_input_as_handled()\n")
		check(se.start(dir) != null, "%s starts" % id)
	var page: Node = se.mods.with_page.instance
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	check(se.mods.early.instance.get_index() < radio.get_index() and radio.get_index() < page.get_index(), "the radio stands where a normal start puts it")
	var was: bool = radio.window.is_open
	page.open = true
	await _tap(KEY_J)
	await wait(0.2)
	check(page.heard == 1 and radio.window.is_open == was, "J belongs to the open page")
	page.open = false
	await _tap(KEY_J)
	await wait(0.2)
	check(page.heard == 1 and radio.window.is_open != was, "and to the radio once that is closed")
	stop_radio()
