extends "res://help.gd"
## A full radio: several stations that are mods without a line of code, beside the player's own.

const STYLES := {"rock": 48.0, "metal": 50.5, "brass": 56.0}


func begin() -> void:
	start_radio()
	radio.player.fade = 0.3


func end() -> void:
	stop_radio()


## A mod with nothing but a radio_station.json and a song, as DefiladeSE lists it.
func station_mod(style: String, dial: float) -> void:
	var id := "defilade_radio_" + style
	var dir := folder.path_join("../../made/" + id).simplify_path()
	DirAccess.make_dir_recursive_absolute(dir)
	DirAccess.copy_absolute(tones.path_join("ambience/low-sun.ogg"), dir + "/one.ogg")
	DirAccess.copy_absolute(tones.path_join("ambience/first-frost.ogg"), dir + "/two.ogg")
	var file := FileAccess.open(dir + "/radio_station.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"format": 1, "name": style.capitalize(), "dial": dial, "songs": [{"file": "one.ogg", "title": style + " one", "seconds": 38.5}, {"file": "two.ogg", "title": style + " two"}]}))
	file.close()
	se.mods[id] = {"dir": dir, "manifest": {"id": id, "name": style}, "instance": null, "status": "loaded"}


func switch_mod(style: String, yes: bool) -> void:
	se.mods["defilade_radio_" + style].status = "loaded" if yes else "disabled"
	radio.door.stations.look()


func id_of(style: String) -> String:
	return "defilade_radio_%s/%s" % [style, style.capitalize()]


func title() -> String:
	return radio.stations.songs.get(radio.player.song, {}).get("title", "")


func plays(what: String) -> bool:
	return await until(func() -> bool: return title().begins_with(what))


func test_full_radio() -> void:
	for style in STYLES:
		station_mod(style, STYLES[style])
	add_song("mine.mp3")
	write("library.json", {"songs": [{"id": "a1", "file": "mine.mp3", "title": "Mine"}]})
	write("playlists/11111111.json", {"place": 1, "dial": 50.5, "name": "Winter road", "songs": ["a1"]})
	write("moments.json", {"moments": {"menu": {"playlist": "ambience"}, "battle": {"playlist": id_of("rock")}}})
	begin()
	var s: RefCounted = radio.stations
	check(await until(func() -> bool: return s.dial().size() == 6 and radio.player.song != ""), "Auto, Ambience, one of the player's and three mods: %s" % [s.dial()])
	check(s.place_of(id_of("rock")) == 48.0 and s.place_of(id_of("brass")) == 56.0 and s.place_of("11111111") == 50.5 and s.place_of(id_of("metal")) == 51.0, "everybody stands where they wish, and the player's own goes first")
	radio._do("station", id_of("brass"))
	check(await plays("brass"), "tuned in, a mod's station plays")
	switch_mod("brass", false)
	check(await until(func() -> bool: return not s.stations.has(id_of("brass")) and s.tuned == "auto" and title() == "Low Sun"), "switched off while it plays: Auto goes on (%s, %s)" % [s.tuned, title()])
	switch_mod("brass", true)
	check(await plays("brass") and s.at == 56.0, "switched on again: the same place, and it plays again")
	# In a part of Auto
	radio._do("station", "auto")
	game.cfg = Game.Settings.new(); game.arena = RefCounted.new()
	await wait(0.5)
	game.soldiers.append(Game.Man.new()); game.soldiers[0].team = 0; game.soldiers[0].dead = true
	check(await plays("rock"), "in the battle Auto plays the mod's station (%s)" % title())
	await wait(1.0)
	var song: String = radio.player.song
	switch_mod("rock", false)
	check(await until(func() -> bool: return title() == "Sallow Bridge") and s.missing() == id_of("rock") and s.tuned == "auto", "its mod is gone: Ambience plays there, and it is known what is missing")
	await wait(1.0)
	switch_mod("rock", true)
	check(await until(func() -> bool: return radio.player.song == song) and s.missing() == "" and radio.player.at() > 0.8, "it is back: the same song goes on where it was (%.1f)" % radio.player.at())
	# After a restart, tuned to a mod's station
	radio._do("station", id_of("rock"))
	await until(func() -> bool: return radio.player.song != "")
	end()
	begin()
	var heard := {}
	var until_ := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < until_:
		if title() != "": heard[title().get_slice(" ", 0)] = true
		await get_tree().process_frame
	check(heard.keys() == ["rock"], "after a restart it plays at once, and nothing else before it: %s" % [heard.keys()])
	# And with Auto on it, set in the manager meanwhile
	game.cfg = Game.Settings.new(); game.cfg.backdrop = true
	radio._do("station", "auto")
	await wait(0.5)
	write("moments.json", {"moments": {"menu": {"playlist": id_of("metal")}}})
	check(await until(func() -> bool: return title().begins_with("metal")), "a part of Auto can be given to any of them")
