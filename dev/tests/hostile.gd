extends "res://help.gd"
## Files that want to harm, and far too many of them, in the player's folder and in mods that are stations without code.

var OUT := ["../../out.ogg", "..\\..\\out.ogg", "a/../../../out.ogg", "/etc/hostname", "C:\\out.ogg", "C:/out.ogg", "\\\\nobody\\a\\out.ogg", "//nobody/a/out.ogg",
	"user://out.ogg", "res://project.godot", "file:///out.ogg", "..", ".", "", " ", "./.hidden.ogg", "one.ogg/", "x".repeat(4000) + ".ogg", "NUL", "con.ogg"]


func title() -> String:
	return radio.stations.songs.get(radio.player.song, {}).get("title", "")


func station_mod(id: String, what: Variant) -> String:
	var dir := folder.path_join("../../made/" + id).simplify_path()
	DirAccess.make_dir_recursive_absolute(dir)
	DirAccess.copy_absolute(tones.path_join("ambience/low-sun.ogg"), dir + "/one.ogg")
	var file := FileAccess.open(dir + "/radio_station.json", FileAccess.WRITE)
	file.store_string(what if what is String else JSON.stringify(what))
	file.close()
	se.mods[id] = {"dir": dir, "manifest": {"id": id, "name": id}, "instance": null, "status": "loaded"}
	return dir


func test_names_that_lead_out() -> void:
	DirAccess.make_dir_recursive_absolute(folder.path_join("songs"))
	for place in [folder.path_join("../out.ogg"), folder.path_join("../../out.ogg"), folder.path_join("../../made/out.ogg")]:
		DirAccess.make_dir_recursive_absolute(place.simplify_path().get_base_dir())
		DirAccess.copy_absolute(tones.path_join("ambience/low-sun.ogg"), place.simplify_path())
	var songs := []
	for i in OUT.size():
		songs.append({"id": "s%d" % i, "file": OUT[i], "title": "OUT %d" % i})
		songs.append({"id": OUT[i], "file": "mine.mp3", "title": "Mine"})
	add_song("mine.mp3")
	songs.append({"id": "good", "file": "mine.mp3", "title": "Mine"})
	write("library.json", {"songs": songs})
	write("playlists/11111111.json", {"name": "All", "songs": songs.map(func(one: Dictionary) -> String: return one.id), "shuffle": false})
	for i in OUT.size():
		station_mod("out%d" % i, {"format": 1, "name": "Out %d" % i, "songs": [{"file": OUT[i], "title": "OUT"}]})
	station_mod("mixed", {"format": 1, "name": "Mixed", "songs": OUT + ["one.ogg"]})
	start_radio()
	radio.player.fade = 0.1
	await until(func() -> bool: return radio.player.song != "")
	var bad := []
	for id in radio.stations.songs:
		var path: String = radio.stations.songs[id].get("path", "")
		# On Windows the folder for the test itself is written with backslashes, which simplify_path turns round.
		var written := path.replace("\\", "/")
		if path != "" and written.simplify_path() != written or path != "" and not path.begins_with(folder) and not path.contains("ambience"):
			bad.append(path.left(80))
	check(bad.is_empty(), "no song lies outside of its folder: %s" % [bad.slice(0, 4)])
	radio._do("station", "11111111")
	check(await until(func() -> bool: return title() == "Mine"), "of all these only the good one plays (%s)" % title())
	var seen := {}
	for i in 40:
		radio._do("forward", null)
		await wait(0.15)
		seen[title()] = true
	check(not seen.keys().any(func(one: String) -> bool: return one.begins_with("OUT")), "through all stations nothing from outside is heard: %s" % [seen.keys()])
	se.log.clear()                          # every mod has been told what is wrong, that is right
	stop_radio()


func test_things_that_are_no_files() -> void:
	for dir in ["library.json", "moments.json", "state.json", "kept.json", "ask.json", "songs/mine.mp3", "playlists/22222222.json", "manager.json"]:
		DirAccess.make_dir_recursive_absolute(folder.path_join(dir))
	write("playlists/11111111.json", {"name": "One", "songs": ["a1"]})
	start_radio()
	check(await until(func() -> bool: return radio.player.song != ""), "Ambience plays all the same (%s)" % title())
	await wait(2.0)
	check(radio.player.at() > 1.0, "and goes on")
	stop_radio()


func test_far_too_many() -> void:
	var songs := []
	DirAccess.make_dir_recursive_absolute(folder.path_join("songs"))
	for i in 2500:
		songs.append({"id": "s%d" % i, "file": "s%d.mp3" % i, "title": "Song %d" % i, "seconds": 200.0})
		if i % 50 == 0:
			DirAccess.copy_absolute(tones.path_join("mine.mp3"), folder.path_join("songs/s%d.mp3" % i))
	write("library.json", {"songs": songs})
	for i in 130:
		write("playlists/%08d.json" % (10000000 + i), {"name": "Station %d" % i, "dial": 40.0 + i % 60, "songs": songs.map(func(one: Dictionary) -> String: return one.id)})
	for i in 60:
		station_mod("many%d" % i, {"format": 1, "name": "Many %d" % i, "dial": 71.5, "songs": ["one.ogg"]})
	var began := Time.get_ticks_msec()
	start_radio()
	print("NOTE    started in %d ms" % (Time.get_ticks_msec() - began))
	check(await until(func() -> bool: return radio.player.song != "", 15.0), "something plays")
	await until(func() -> bool: return radio.stations.stations.size() > 50, 15.0)
	print("NOTE    %d ms until all is there, %d stations, %d songs, longest picture %.0f ms, %d MB" % [Time.get_ticks_msec() - began, radio.stations.stations.size(), radio.stations.songs.size(), longest, OS.get_static_memory_usage() / 1048576])
	await wait(1.0)
	longest = 0.0
	for i in 60:
		radio._do("forward", null)
		await wait(0.05)
	print("NOTE    sixty stations further, longest picture %.0f ms" % longest)
	longest = 0.0
	radio._do("station", "10000000")
	check(await until(func() -> bool: return title().begins_with("Song"), 30.0), "a station with 2,000 songs of which most are missing finds one that is there (%s)" % title())
	print("NOTE    longest picture %.0f ms" % longest)
	longest = 0.0
	write("playlists/10000001.json", {"name": "Lost", "dial": 90.0, "shuffle": false, "songs": range(1, 50).map(func(i: int) -> String: return "s%d" % i) + range(51, 100).map(func(i: int) -> String: return "s%d" % i) + ["s50"]})
	await wait(2.0)
	var asked := Time.get_ticks_msec()
	radio._do("station", "10000001")
	check(await until(func() -> bool: return title() == "Song 50", 30.0), "the last of 99 songs is the only one there, and it plays (%s)" % title())
	print("NOTE    after %d ms" % (Time.get_ticks_msec() - asked))
	write("library.json", {"songs": songs.slice(1)})
	await wait(3.0)
	print("NOTE    after the manager wrote, longest picture %.0f ms" % longest)
	se.log.clear()
	stop_radio()


func test_rubbish_while_it_plays() -> void:
	add_song("mine.mp3")
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var all := ["library.json", "moments.json", "ask.json", "kept.json", "playlists/11111111.json", "playlists/auto.json", "playlists/ambience.json", "playlists/.json", "songs/mine.mp3"]
	var good := {"songs": [{"id": "a1", "file": "mine.mp3", "title": "Mine\u202e\t\r"}], "name": "[url=x]One", "moments": {"menu": {"playlist": "auto"}, "battle": {"playlist": "11111111"}}, "number": 5, "do": "tune", "playlist": "auto", "at": 9e18}
	for i in 60:
		var path := folder.path_join(all[dice.randi() % all.size()])
		var text := JSON.stringify(good).to_utf8_buffer()
		match dice.randi() % 5:
			0: text = "[".repeat(100000).to_utf8_buffer()
			1:
				for k in 20:
					text[dice.randi() % text.size()] = dice.randi() % 256
			2: text = text.slice(0, dice.randi() % text.size())
			3: good.number = dice.randi() % 9
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(text)
		f.close()
		radio._do(["forward", "back", "next", "station"][dice.randi() % 4], "auto")
		await wait(0.1)
	check(await until(func() -> bool: return radio.player.song != "" or radio.stations.tuned != "auto"), "it still plays: %s %s" % [radio.stations.tuned, title()])
	for id in radio.stations.stations:
		check(id != "auto", "no file takes the name of Auto")
	stop_radio()
