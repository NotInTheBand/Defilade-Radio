extends "res://help.gd"
## Radio is switched off or reloaded in the middle of something. Afterwards everything is as it was before, at once, and it starts again.

const NOTHING := "in the first picture"
const READING := "while the first song is read"

var _was := {}


func _everything() -> Dictionary:
	var names := []
	for n: Node in get_tree().root.get_children():
		if n != self and n != get_parent(): names.append(str(n.get_class(), " ", n.get_child_count()))
	names.sort()
	return {"channels": range(AudioServer.bus_count).map(func(i: int) -> String: return "%s %.2f %d" % [AudioServer.get_bus_name(i), AudioServer.get_bus_volume_db(i), AudioServer.get_bus_effect_count(i)]),
		"root": names, "mouse": Input.mouse_mode, "paused": get_tree().paused, "focus": get_viewport().gui_get_focus_owner(),
		"nodes": get_tree().get_node_count()}


func _guest(id: String) -> RefCounted:
	return radio.door.make(id, 0)


func _tone() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(tones.path_join("ambience/low-sun.ogg"))


func _take(id: String, yes: bool) -> RefCounted:
	var a := _guest(id)
	var take: RefCounted = a.take_over({"title": "Rough", "lists": {"a": [a.load_bytes(_tone())], "b": [a.load_bytes(_tone())]}})
	if yes: radio.desk.decide(true)
	take.play("a")
	return take


func test_in_the_middle() -> void:
	add_song("mine.mp3"); add_song("short.mp3")
	write("library.json", {"songs": [{"id": "a1", "file": "mine.mp3", "title": "Mine"}, {"id": "b2", "file": "short.mp3", "title": "Short"}]})
	write("playlists/11111111.json", {"place": 1, "dial": 49.5, "name": "Winter road", "songs": ["a1", "b2"]})
	await wait(0.3)
	_was = _everything()
	var held := []                       # what other mods keep, also after Radio has gone
	var moments := {
		NOTHING: func() -> void: pass,
		READING: func() -> void: await get_tree().process_frame,
		"while a song fades in": func() -> void: await until(func() -> bool: return radio.player.song != ""),
		"between two stations": func() -> void: await until(func() -> bool: return radio.player.song != ""); radio._do("turn_to", 47.0); await wait(0.2),
		"while the cap is held": func() -> void:
			await wait(0.3); radio._do("station", "auto")        # it was left between two stations. Put away, it is silent there
			await until(func() -> bool: return radio.player.song != ""); radio.window.set_open(true)
			mouse(MOUSE_BUTTON_LEFT, true, radio.window.tin.position + radio.window.look.point("dial") * radio.window.tin.k + Vector2(15, 0)); move(Vector2(900, 200)); await wait(0.1),
		"while J is held": func() -> void: await wait(0.3); key(KEY_J, true); await wait(0.2),
		"with the list open": func() -> void: await wait(0.3); radio.window.set_open(true); radio._do("stations", null); await wait(0.1),
		"in a pause": func() -> void: await until(func() -> bool: return radio.player.song != ""); radio._do("pause", null); await wait(0.1),
		"while two songs change over": func() -> void: await until(func() -> bool: return radio.player.song != ""); radio._do("next", null); await wait(0.15),
		"while a mission asks": func() -> void: await wait(0.3); held.append(_take("m1", false)); await wait(0.1),
		"while a mission steers": func() -> void: await wait(0.3); held.append(_take("m2", true)); await wait(0.6),
		"while its music changes": func() -> void: await wait(0.3); var t := _take("m3", true); held.append(t); await wait(0.6); t.play("b", {"fade": 2.0}); await wait(0.2),
		"while a mod's sound plays and one is read": func() -> void:
			await wait(0.3); var a := _guest("m4"); held.append(a)
			held.append(a.play(a.load_bytes(_tone()), {"loop": true})); await wait(0.2)
			held.append(a.say(a.load_bytes(func() -> PackedByteArray: OS.delay_msec(400); return _tone()))),
		"on a mod's station": func() -> void:
			await wait(0.3); var a := _guest("m5"); held.append(a); held.append(a.add_station({"name": "Night", "dial": 60.0, "songs": [a.load_bytes(_tone())]}))
			await wait(0.2); radio.tuner.tune("m5/Night"); await wait(0.2),
		"in a battle": func() -> void: game.begin(true); await wait(0.6),
		"while the game stands still": func() -> void: await wait(0.3); get_tree().paused = true; await wait(0.2)}
	for m: String in moments:
		start_radio()
		await moments[m].call()
		check(radio.is_processing() and (AudioServer.bus_count > _buses or m in [NOTHING, READING]), "%s: Radio is at work" % m)
		stop_radio()
		var at_once := _everything()
		same(at_once.channels, _was.channels, "%s: its channels are gone at once" % m)
		for what in held:                # nobody has told the others yet
			for call_ in ["is_open", "stop", "end", "remove", "playing", "close"]:
				if what != null and what.has_method(call_): what.call(call_)
		get_tree().paused = false
		key(KEY_J, false); mouse(MOUSE_BUTTON_LEFT, false, Vector2.ZERO)
		game.begin(false)
		await wait(0.5)
		same(_everything(), _was, "and half a second later nothing of it is left")
	held.clear()
	# And on again, many times, quickly
	for i in 20:
		start_radio()
		for j in i % 4: await get_tree().process_frame
		stop_radio()
	await wait(0.5)
	same(_everything(), _was, "twenty times on and off: nothing is left")
	start_radio()
	check(await until(func() -> bool: return radio.player.song != "" and radio.player.at() > 0.3), "and it plays")
	stop_radio()
