extends "res://help.gd"
## Radio beside other mods while it runs. What beside.gd works out by itself is in beside.gd.


func _tap(code: int) -> void:
	key(code, true)
	await get_tree().process_frame
	key(code, false)


func test_make_room() -> void:
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	check(radio.window.visible, "open in the menu")
	radio.beside.make_room("editor", true)
	await wait(0.4)
	check(not radio.window.visible and radio.player.song != "" and not radio.player.is_paused(), "another mod fills the screen: put away, and it plays on")
	await _tap(KEY_J)
	check(radio.window.visible, "the key brings it back all the same")
	await _tap(KEY_J)
	radio.beside.make_room("editor", false)
	await wait(0.4)
	check(radio.window.visible, "afterwards it is open as before")
	var at: Vector2 = radio.window.box.position
	radio.beside.make_room("goals", [Rect2(900, 300, 370, 300)])
	await wait(0.4)
	check(radio.window.box.position != at and not radio.window.rect().intersects(Rect2(900, 300, 370, 300)), "a list of goals at the right: it goes aside")
	stop_radio()


func test_key_setting() -> void:
	se.settings["defilade_radio/key"] = "O"
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	await _tap(KEY_J)
	check(radio.window.visible, "J does nothing any more")
	await _tap(KEY_O)
	check(not radio.window.visible, "the chosen key does")
	stop_radio()


func test_music_of_others() -> void:
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	var theirs := AudioStreamPlayer.new()
	theirs.name = "MenuMusic"
	theirs.stream = AudioStreamGenerator.new()
	add_child(theirs)
	theirs.play()
	se.mods["another"] = {"manifest": {"name": "Another mod"}, "nodes": [theirs], "instance": null}
	check(await until(func() -> bool: return radio.player.mute_to == 1.0), "another mod plays in the menu: on Auto the radio rests")
	radio.stations.tune("ambience")
	check(await until(func() -> bool: return radio.player.mute_to == 0.0), "a station tuned in by hand is heard")
	radio.stations.tune("auto")
	check(await until(func() -> bool: return radio.player.mute_to == 1.0), "back on Auto it rests again")
	game.begin(true)
	check(await until(func() -> bool: return radio.player.mute_to == 0.0), "in a battle nobody is asked")
	se.mods.erase("another")
	stop_radio()
