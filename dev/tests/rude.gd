extends "res://help.gd"
## A rude mod and a damaged folder against the whole radio: no mistake in a script, and afterwards the player has their music back.

const LEAVE_OUT := ["close"]             # it would end the rudeness early

var dice := RandomNumberGenerator.new()


func begin() -> void:
	dice.seed = 12
	start_radio()
	await until(func() -> bool: return radio.player.song != "")


## Everything the API offers, called at random with values that nobody should use, while the player presses buttons.
func test_every_call() -> void:
	await begin()
	var r: RefCounted = radio.door.make("rude", 0)
	var good: RefCounted = r.load_bytes(FileAccess.get_file_as_bytes(tones.path_join("ambience/low-sun.ogg")), {"title": "Rude"})
	await until(func() -> bool: return not good.is_loading())
	var things := [r, good]
	var calls := 0
	longest = 0.0
	var end := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < end:
		for i in 12:
			var on: RefCounted = things[dice.randi() % things.size()]
			var all: Array = on.get_script().get_script_method_list().filter(func(m: Dictionary) -> bool: return not m.name.begins_with("_") and not m.name.begins_with("@") and m.name not in LEAVE_OUT)
			var m: Dictionary = all[dice.randi() % all.size()]
			var given := []
			for a in m.args:
				given.append(_odd(a.type, things))
			var got: Variant = on.callv(m.name, given)
			calls += 1
			if got is RefCounted and things.size() < 60:
				things.append(got)
		if dice.randf() < 0.2:
			match dice.randi() % 5:
				0: radio.door.desk.decide(true)
				1: radio.door.desk.decide(false)
				2: radio.door.desk.take_back()
				3: radio.tuner.turn(dice.randf_range(-9.0, 9.0))
				4: radio.tuner.seek(1)
		await get_tree().process_frame
	check(calls > 500, "%d calls, longest picture %.0f ms" % [calls, longest])
	check(is_finite(radio.stations.at) and is_finite(radio.player.volume), "dial and volume are still numbers")
	r.close()
	things.clear()
	radio.tuner.tune("ambience")
	check(await until(func() -> bool: return radio.player.song != "" and radio.player.loudness() > 0.1), "the mod is gone: the player's music is back (%.2f)" % radio.player.loudness())
	check(not radio.door.desk.asks() and not radio.door.desk.rests() and not radio.door.desk.has_music(), "and nothing of it is left")
	stop_radio()


## What the player has undone stays undone, whatever a mod tries.
func test_nagging() -> void:
	await begin()
	var desk: Node = radio.door.desk
	var r: RefCounted = radio.door.make("rude", 0)
	var asked := 0
	for i in 60:
		r.take_over({"title": "Please %d" % i, "lists": {"none": []}})
		if desk.asks():
			asked += 1
			desk.decide(false)
		await get_tree().process_frame
	check(asked == 3, "Radio asks for it %d times, then no more" % asked)
	r = radio.door.make("ruder", 0)
	var got := 0
	for i in 60:
		r.take_over({"title": "Mine %d" % i, "lists": {"none": []}, "own_question": true, "hide_widget": true}).reply(true)
		if desk.has_music():
			got += 1
			desk.take_back()
		await get_tree().process_frame
	check(got == 3, "a mod that answers its own question gets the radio %d times, not in every picture" % got)
	var silent := 0
	var hidden := 0
	r = radio.door.make("rudest", 0)
	for i in 60:
		if i % 7 == 0:
			r.close()
			r = radio.door.make("rudest", 0)
		r.rest(false)
		r.rest(true)
		r.make_room(i % 2 == 0)
		if desk.rests():
			silent += 1
			desk.take_back()
		if desk.hides():
			hidden += 1
			desk.show_again()
		await get_tree().process_frame
	check(silent <= 3 and hidden <= 3 and not desk.rests() and not desk.hides(), "silence and hiding, wanted again and again: %d and %d times" % [silent, hidden])
	check(await until(func() -> bool: return radio.player.loudness() > 0.1), "the player's music plays")
	# Mistakes in every picture, and connected anew all the time
	var before: int = _lines()
	for i in 60:
		r = radio.door.make("chatty", 0)
		r.play("nothing")
		r.close()
	check(_lines() - before in [20, 21], "its mistakes don't fill the log: %d lines" % (_lines() - before))
	# One that behaves isn't held to it
	r = radio.door.make("kind", 0)
	r.make_room(true)
	desk.show_again()
	r.make_room(true)
	check(not desk.hides(), "brought back by the player: the same wish again counts for nothing")
	r.make_room(false)
	r.make_room(true)
	check(desk.hides(), "a new window of that mod does")
	r.make_room(false)
	stop_radio()


## Files that are cut off, mixed up or full of rubbish, while the radio runs.
func test_damaged_folder() -> void:
	await begin()
	DirAccess.make_dir_recursive_absolute(folder + "/songs")
	DirAccess.make_dir_recursive_absolute(folder + "/playlists")
	var song := FileAccess.get_file_as_bytes(tones.path_join("short.mp3"))
	var good := {"library.json": {"format": 1, "number": 1, "songs": [{"id": "a1", "file": "a.mp3", "title": "A"}]},
		"playlists/11111111.json": {"format": 1, "number": 1, "place": 1, "dial": 49.5, "name": "One", "songs": ["a1"], "shuffle": false, "repeat": "all"},
		"moments.json": {"format": 1, "number": 1, "moments": {"menu": {"playlist": "11111111"}}}, "ask.json": {"number": 5, "at": Time.get_unix_time_from_system(), "do": "tune", "playlist": "11111111"}, "kept.json": {"tuned": "x"}}
	longest = 0.0
	for round_ in 14:
		for file in good:
			var bytes := JSON.stringify(good[file]).to_utf8_buffer()
			match dice.randi() % 4:
				0: bytes = bytes.slice(0, dice.randi() % bytes.size())
				1:
					for i in 5: bytes[dice.randi() % bytes.size()] = dice.randi() % 256
				2: bytes = PackedByteArray([0xff, 0xfe, 0x00, 0x5b, 0x7b])
				3: bytes = "[".repeat(30000).to_utf8_buffer()
			_put(file, bytes)
		var harmed := song.duplicate()
		for i in 200: harmed[dice.randi() % harmed.size()] = dice.randi() % 256
		_put("songs/a.mp3", harmed)
		await wait(0.35)
	check(radio.stations.dial().has("ambience") and radio.player.song != "", "Ambience is there and something plays, longest picture %.0f ms" % longest)
	_put("songs/a.mp3", song)
	for file in ["library.json", "playlists/11111111.json", "moments.json"]:
		good[file].number = 9
		_put(file, JSON.stringify(good[file], " ").to_utf8_buffer())
	check(await until(func() -> bool: return radio.stations.dial().has("11111111")), "whole files again: the station is there")
	radio.tuner.tune("11111111")
	check(await until(func() -> bool: return radio.player.song == "a1"), "and its song plays")
	stop_radio()


func _lines() -> int:
	return se.log.filter(func(l: String) -> bool: return "chatty" in l).size()


func _put(file: String, bytes: PackedByteArray) -> void:
	var out := FileAccess.open(folder + "/" + file, FileAccess.WRITE)
	out.store_buffer(bytes)
	out.close()


func _odd(type: int, things: Array) -> Variant:
	var number: float = [0.0, -1.0, 1e300, NAN, INF, -INF, 0.5, 87.5][dice.randi() % 8]
	var text: String = ["", "x", "near", "\u202e[b]\n", "../x.ogg", "a".repeat(3000), "ask", "one"][dice.randi() % 8]
	match type:
		TYPE_BOOL: return dice.randf() < 0.5
		TYPE_INT: return [0, -1, 1 << 62, 3][dice.randi() % 4]
		TYPE_FLOAT: return number
		TYPE_STRING: return text
		TYPE_VECTOR3: return Vector3(number, 0, number)
		TYPE_CALLABLE: return [Callable(), func() -> Variant: return number][dice.randi() % 2]
		TYPE_PACKED_BYTE_ARRAY: return text.to_utf8_buffer()
		TYPE_OBJECT: return things[dice.randi() % things.size()] if dice.randf() < 0.5 else null
		TYPE_ARRAY: return [number, text, null, things[dice.randi() % things.size()]]
		TYPE_DICTIONARY: return _options(number, text, things)
	return [null, number, text, true, [], [[number]], _options(number, text, things), things[dice.randi() % things.size()], Callable(), Rect2(number, 0, 1, 1), text.to_utf8_buffer(), Vector2.ONE][dice.randi() % 12]


func _options(number: float, text: String, things: Array) -> Dictionary:
	var out := {}
	for name_ in ["title", "name", "mission", "by", "fade", "loudness", "at", "radius", "reach", "repeat", "shuffle", "dial", "songs", "lists", "music", "hide_widget", "own_question", "from", "to", "gain", "starts", "seed", "pauses", "kind", "pitch", "who", "one", "station"]:
		if dice.randf() < 0.3:
			out[name_] = [number, text, null, true, [things[dice.randi() % things.size()]], {"one": [things[1]]}, things[1]][dice.randi() % 7]
	return out
