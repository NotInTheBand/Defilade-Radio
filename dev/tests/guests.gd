extends "res://help.gd"
## Stations of other mods and of missions on the dial, as other mods hand them over.

var door: Node
var guests: RefCounted


class Guest extends Node:
	var api: Object
	var radio: RefCounted


func begin() -> void:
	start_radio()
	door = radio.door
	guests = radio.guests
	await until(func() -> bool: return radio.player.song != "")


func end() -> void:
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


## A mod says where in a sound its song begins and ends, and how loud it is.
func test_part() -> void:
	await begin()
	radio.player.fade = 0.5
	radio.player.rises = 0.01
	var a := guest("other")
	var how := {"title": "A piece of it", "from": 5.0, "to": 9.0, "gain": -6.0}
	var piece: RefCounted = a.load_bytes(tone("low-sun.ogg"), how)
	var other: RefCounted = a.load_bytes(tone("first-frost.ogg"))
	a.add_station({"name": "Pieces", "dial": 60.0, "songs": [piece, other]})
	await wait(0.3)
	radio.tuner.tune("other/Pieces")
	check(await until(func() -> bool: return radio.player.song == "other/Pieces/0"), "tuned in, its first song plays")
	var p: Node = radio.player
	await wait(1.0)
	check(is_equal_approx(p.length, 4.0) and p.at() < 2.0 and p._now.get_playback_position() > 5.0, "it begins at second 5 of the sound and counts from 0: %.1f of %.1f" % [p.at(), p.length])
	check(absf(p._now.volume_linear - db_to_linear(-6.0)) < 0.02, "and is 6 dB softer: %.2f" % p._now.volume_linear)
	var was: AudioStreamPlayer = p._now
	var furthest := 0.0
	var end_ := Time.get_ticks_msec() + 5000
	while is_instance_valid(was) and Time.get_ticks_msec() < end_:
		if was.volume_linear > 0.01: furthest = was.get_playback_position()
		await get_tree().process_frame
	check(p.song == "other/Pieces/1" and furthest > 8.3 and furthest < 9.1, "at second 9 it is over, and the next one plays (heard up to %.1f)" % furthest)
	# Music of a mission turns round and round. The same sound on a station doesn't
	var take: RefCounted = a.take_over({"title": "Rough", "lists": {"a": [other]}})
	radio.desk.decide(true)
	take.play("a")
	await wait(0.5)
	check(p._now.stream.loop == false, "a mission plays the same sound round and round, and the station's still ends")
	take.end()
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
	# From here on: opening 40 files at once, above, is the work of this check and not of the radio.
	var slowest := 0
	for i in 30:
		var began := Time.get_ticks_msec()
		await get_tree().process_frame
		slowest = maxi(slowest, Time.get_ticks_msec() - began)
	await wait(0.2)
	var places := {}
	for id in s.dial():
		places[s.place_of(id)] = true
	check(places.size() == s.dial().size() and s.dial().size() > 60, "160 stations for the same place: %d find room, each a place of its own" % s.dial().size())
	check(slowest < 100, "longest picture %d ms" % slowest)
	for i in 30:
		radio.tuner.turn(0.7)
		many[i % 40].add_station({"name": "more", "songs": [many[i % 40].load_bytes(tone("low-sun.ogg"))]})
		if i % 5 == 0:
			door.close(many[i]._n)
		await get_tree().process_frame
	await wait(0.5)
	check(radio.player.song == "" or s.fits(radio.player.song), "coming and going while somebody turns: what plays fits the needle")
	await end()
