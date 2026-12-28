extends "res://help.gd"
## Stations of other mods and of missions on the dial, with the real API, tuner and player.

var door: Node
var guests: RefCounted


class Guest extends Node:
	var api: Object
	var radio: RefCounted


func begin() -> void:
	start_radio()
	door = radio.api.load_script("api/door.gd").new()
	add_child(door)
	door.without_screen_too = true
	door.setup(radio.api)
	guests = radio.api.load_script("guests.gd").new()
	guests.setup(door.desk, radio.tuner)
	door.open()
	get_tree().process_frame.connect(guests.tick)
	await until(func() -> bool: return radio.player.song != "")


func end() -> void:
	get_tree().process_frame.disconnect(guests.tick)
	door.let_go()
	door.free()
	stop_radio()


## A mod's own radio, as the door gives it.
func guest(id: String) -> RefCounted:
	return door.make(id, 0)


func tone(file: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(tones.path_join("ambience/" + file))


func test_guests() -> void:
	await begin()
	var files := ["low-sun.ogg", "first-frost.ogg"]
	var s: RefCounted = radio.stations
	var a := guest("other")
	var good: RefCounted = a.load_bytes(tone(files[0]), {"title": "From a mod"})
	var broken: RefCounted = a.load_bytes("not a sound at all, but long enough to be looked at".to_utf8_buffer())
	var list: RefCounted = a.add_station({"name": "Night", "dial": 60.0, "songs": [broken, good]})
	check(list != null, "a mod adds a station")
	await wait(0.3)
	check("other/Night" in s.dial() and s.place_of("other/Night") == 60.0, "it stands on the dial where the mod wants it")
	check(guests.from("other/Night") == "other" and guests.from("ambience") == "", "and the window can say whose it is")
	var before: float = Time.get_ticks_msec()
	radio.tuner.tune("other/Night")
	check(await until(func() -> bool: return radio.player.song == "other/Night/1"), "tuned in: the damaged song is passed over")
	check(Time.get_ticks_msec() - before < 2000, "at once, after %.1f s" % ((Time.get_ticks_msec() - before) / 1000.0))
	check(radio.stations.songs["other/Night/1"].title == "From a mod", "and its title is known")
	# The mod changes its station
	list.remove()
	a.add_station({"name": "Night", "dial": 60.0, "songs": [good]})
	await wait(0.3)
	check(s.tuned == "other/Night" and radio.player.song != "", "taken away and brought anew in one go: whoever listens stays")
	a.add_station({"name": "Night", "dial": 60.0, "songs": [good]})
	await wait(0.2)
	check(s.place_of("other/Night 2") == 60.5, "two with one name and one place: both are there")
	# A mission
	var m := guest("box")
	var own: RefCounted = m.load_bytes(tone(files[1]))
	var its: RefCounted = m.add_station({"name": "Night watch", "mission": "Night watch", "songs": [own]})
	await wait(0.2)
	check(s.place_of("box/Night watch") == 54.5 and guests.from("box/Night watch") == "mission", "a mission's station stands at 54.5")
	radio.tuner.tune("box/Night watch")
	check(await until(func() -> bool: return radio.player.song == "box/Night watch/0"), "and plays")
	await wait(0.2)
	its.remove()
	check(await until(func() -> bool: return s.tuned == "other/Night"), "the mission is over: the needle is back where it was")
	var kept: Dictionary = radio.tuner.to_keep()
	check(not "box" in JSON.stringify(kept) and "other/Night" in JSON.stringify(kept), "nothing of the mission is written down, of the mod's only what was on")
	# The mod goes while its song plays
	door.close(a._n)
	check(await until(func() -> bool: return s.tuned == s.AUTO and radio.player.song.begins_with("amb") or radio.player.song != "" and not radio.player.song.begins_with("other")), "the mod is switched off: Auto")
	check(s.dial().size() == 2, "and the dial is as before")
	await end()


## Mods that do too much.
func test_too_much() -> void:
	await begin()
	var s: RefCounted = radio.stations
	var many := []
	for i in 40:
		var one := guest("mod%d" % i)
		var song: RefCounted = one.load_bytes(tone("low-sun.ogg"))
		many.append(one)
		for j in 4:
			one.add_station({"name": "S%d" % j, "dial": 60.0, "songs": [song]})
	longest = 0.0
	await wait(0.5)
	var places := {}
	for id in s.dial():
		places[s.place_of(id)] = true
	check(places.size() == s.dial().size() and s.dial().size() > 60, "160 stations for the same place: %d find room, each a place of its own" % s.dial().size())
	check(longest < 100.0, "longest picture %.0f ms" % longest)
	for i in 30:
		radio.tuner.turn(0.7)
		many[i % 40].add_station({"name": "more", "songs": [many[i % 40].load_bytes(tone("low-sun.ogg"))]})
		if i % 5 == 0:
			door.close(many[i]._n)
		await get_tree().process_frame
	await wait(0.5)
	check(radio.player.song == "" or s.fits(radio.player.song), "coming and going while somebody turns: what plays fits the needle")
	await end()
