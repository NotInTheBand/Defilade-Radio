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
