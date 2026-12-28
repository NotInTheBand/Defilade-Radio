extends "res://help.gd"
## The radio itself: it plays by itself, follows the match only on Auto, reads the player's files, and hears its keys and buttons.
## First written with the trial of the radio's inside.


func begin() -> void:
	start_radio()
	radio.player.fade = 0.4
	radio.player.rises = 0.1


func end() -> void:
	stop_radio()


func bus(name_: String) -> int:
	return AudioServer.get_bus_index(name_)


func title() -> String:
	return radio.stations.songs.get(radio.player.song, {}).get("title", "")


## A library of two songs and two stations, and Radio running.
func _with_stations() -> void:
	add_song("mine.mp3")
	add_song("short.mp3")
	write("library.json", {"songs": [{"id": "a1", "file": "mine.mp3", "title": "Mine"}, {"id": "b2", "file": "short.mp3", "title": "Short"}]})
	write("playlists/11111111.json", {"place": 1, "dial": 49.5, "name": "Winter road", "songs": ["a1", "b2"]})
	write("playlists/22222222.json", {"place": 2, "dial": 50.0, "name": "Loud ones", "songs": ["b2"]})
	begin()
	await until(func() -> bool: return radio.stations.dial().size() == 4 and radio.player.song != "")


func test_put_away() -> void:
	begin()
	await until(func() -> bool: return radio.player.song != "")
	var tap := func() -> void:
		key(KEY_J, true); await get_tree().process_frame; key(KEY_J, false)
	check(radio.window.is_open, "the first time the radio is open in the menu")
	game.cfg = Game.Settings.new(); game.arena = RefCounted.new()
	await wait(0.4)
	check(not radio.window.is_open, "and put away in a battle")
	await tap.call()
	game.cfg = Game.Settings.new(); game.cfg.backdrop = true
	await wait(0.4)
	await tap.call()
	check(not radio.window.is_open, "put away in the menu by hand")
	await wait(0.6)
	end(); begin()
	await until(func() -> bool: return radio.player.song != "" and not radio.window.is_open)     # a slow computer reads the files later
	await wait(0.3)
	check(not radio.window.is_open, "after a restart, too")
	game.cfg = Game.Settings.new(); game.arena = RefCounted.new()
	await wait(0.4)
	check(radio.window.is_open, "and in a battle it is open, as it was left there")
	game.cfg = Game.Settings.new(); game.cfg.backdrop = true
	await wait(0.4)
	await tap.call()

func test_begins() -> void:
	begin()
	check(await until(func() -> bool: return radio.player.song != ""), "plays by itself, without any file of the player")
	check(title() == "Low Sun", "main menu: the song made for it (%s)" % title())
	check(bus("DefiladeRadioPlayer") == _buses, "our channel stands behind all others")
	check(radio.stations.dial() == ["auto", "ambience"], "the dial: Auto, Ambience")

func test_match() -> void:
	begin()
	await until(func() -> bool: return radio.player.song != "")
	await wait(1.6)
	game.cfg = Game.Settings.new(); game.arena = RefCounted.new()
	for i in 250:
		var m := Game.Man.new(); m.team = i % 2; game.soldiers.append(m)
	check(await until(func() -> bool: return title() == "First Frost"), "a match begins: before the first shots")
	game.soldiers[1].fired_ms = 5
	game.soldiers[3].dead = true
	await wait(1.5)
	check(title() == "First Frost", "shots of others change nothing")
	get_tree().paused = true
	await wait(0.5)
	check(not radio.player._now.stream_paused and radio.player.at() > 1.0, "it plays on in a pause")
	get_tree().paused = false
	game.soldiers[200]._pose._shots[0] = 77
	check(await until(func() -> bool: return title() == "Sallow Bridge"), "one of ours fires, as a joined window sees it: in the battle")
	await wait(1.0)
	game.soldiers[200]._pose._shots[0] = -10000
	await wait(0.6)
	check(title() == "Sallow Bridge", "never back")
	game.match_over = true
	check(await until(func() -> bool: return title() == "The Chapel"), "after the battle")
	await wait(1.5)
	game.soldiers.clear(); game.match_over = false; game._round_t = 500.0
	check(await until(func() -> bool: return title() == "First Frost"), "the same mission once more on the same ground: a new match")
	await wait(1.6)
	check(title() == "First Frost", "although the game has counted on, nobody has fired yet")
	game.match_over = true
	check(await until(func() -> bool: return title() == "The Chapel") and radio.player.at() < 1.0, "it ends again, and that song begins anew (%.1f)" % radio.player.at())
	game.match_over = false
	game.cfg = Game.Settings.new(); game.cfg.backdrop = true
	check(await until(func() -> bool: return title() == "Low Sun"), "back in the menu")
	await wait(0.3)
	check(radio.player.at() > 1.0, "and the song goes on where it was (%.1f s)" % radio.player.at())

func test_files() -> void:
	begin()
	await until(func() -> bool: return radio.player.song != "")
	DirAccess.make_dir_recursive_absolute(folder + "/songs")
	add_song("mine.mp3")
	add_song("short.mp3")
	write("songs/broken.mp3", "this is no sound at all, only words that go on for a while and then stop")
	await wait(2.2)
	check(radio.stations.dial() == ["auto", "ambience"], "songs put there by hand, without the manager's list: they don't play")
	write("library.json", {"format": 1, "number": 1, "songs": [
		{"id": "a1", "file": "mine.mp3", "title": "Mine", "gain": -3.5}, {"id": "b2", "file": "short.mp3", "title": "Short"},
		{"id": "c3", "file": "broken.mp3", "title": "Broken"}, {"id": "d4", "file": "../../../secret.mp3", "title": "Outside"}, {"id": "e5", "file": "gone.mp3", "title": "Gone"}, 7, {"id": 3}]})
	write("playlists/11111111.json", {"format": 1, "number": 1, "place": 1, "dial": 49.5, "name": "Winter road", "songs": ["a1", "b2", "zz"], "shuffle": false, "repeat": "all", "color": "red"})
	write("playlists/22222222.json", {"format": 1, "number": 1, "place": 2, "dial": 49.5, "name": "Loud ones", "songs": ["c3", "e5", "b2"], "shuffle": false})
	write("playlists/33333333.json", "{ broken")
	check(await until(func() -> bool: return radio.stations.dial().size() == 4), "two stations beside Auto and Ambience: %s" % [radio.stations.dial()])
	check(not radio.stations.songs.has("d4"), "a song outside of the folder isn't taken")
	check(radio.stations.stations["11111111"].dial == 49.5 and radio.stations.stations["22222222"].dial == 50.0, "two with one frequency: the second gets the next free one")
	check(title() == "Low Sun", "none of that disturbed the song that plays")
	write("ask.json", {"number": 5, "at": Time.get_unix_time_from_system(), "do": "tune", "playlist": "11111111"})
	check(await until(func() -> bool: return title() == "Mine"), "the manager tunes to a station")
	await wait(1.5)
	write("ask.json", {"number": 6, "at": Time.get_unix_time_from_system() - 60.0, "do": "next"})
	await wait(1.5)
	check(title() == "Mine", "an old wish counts for nothing")
	write("moments.json", {"format": 1, "number": 1, "moments": {"menu": {"playlist": "22222222"}}})
	write("ask.json", {"number": 7, "at": Time.get_unix_time_from_system(), "do": "tune", "playlist": "auto"})
	check(await until(func() -> bool: return title() == "Short"), "a broken and a missing song are passed over")
	check(radio.tuner.bad.size() == 2, "and named: %s" % [radio.tuner.bad.values().map(func(b: Dictionary) -> String: return b.file + " " + b.why)])
	var at_mine: float = radio.stations.kept["11111111"].at
	check(at_mine > 1.0, "where the other station stopped is kept (%.1f s)" % at_mine)
	# A busy PC makes a picture late now and then. What Radio itself does comes back each time, so the best of three counts.
	var best := INF
	for i in 3:
		radio.tuner.tune("auto")
		await until(func() -> bool: return title() == "Short")
		radio.stations.kept["11111111"].at = 30.0
		radio.player.forget_resting()
		longest = 0.0
		radio.tuner.tune("11111111")
		if not await until(func() -> bool: return title() == "Mine"): break
		best = minf(best, longest)
		if best < 40.0: break
	check(title() == "Mine", "back to it, from the middle of an .mp3")
	check(absf(radio.player.at() - 30.0) < 1.0 and absf(radio.player.length - 60.0) < 0.3, "it plays at %.1f of %.1f s" % [radio.player.at(), radio.player.length])
	check(best < 40.0, "without holding up the picture, longest %.0f ms" % best)
	# Both change a list
	var got: bool = radio.s.songs.change(folder + "/playlists/11111111.json", func(x: Dictionary) -> void: x.name = "Night")
	check(got and read("playlists/11111111.json").color == "red" and read("playlists/11111111.json").number == 2.0, "a small step on a station keeps what others wrote")
	check(not radio.s.songs.change(folder + "/playlists/99999999.json", func(x: Dictionary) -> void: x.name = "x"), "a station that is gone doesn't come back")
	check(await until(func() -> bool: return radio.stations.stations["11111111"].name == "Night"), "and the radio sees it, within two seconds")
	check(title() == "Mine", "the song goes on meanwhile")
	radio._write_state()
	await wait(0.4)
	var state: Dictionary = read("state.json")
	check(state.playing == "a1" and state.playlist == "11111111" and state.tuned == "11111111" and state.problems.size() >= 1 and state.at > 20.0, "state.json says so: %s" % [state])
	end()
	begin()
	check(await until(func() -> bool: return title() == "Mine") and radio.player.at() > 28.0, "after a restart: the same station, the same song, at %.0f s" % radio.player.at())
	end()
	write("ask.json", {"number": 8, "at": Time.get_unix_time_from_system() - 9000.0, "do": "tune", "playlist": "ambience"})
	begin()
	check(await until(func() -> bool: return radio.stations.tuned == "ambience" and title() != ""), "a station chosen in the manager while the game was closed: on at the next start")
	radio.tuner.tune("11111111")
	await wait(0.8)
	end(); begin()
	await until(func() -> bool: return title() != "")
	await wait(1.3)
	check(title() == "Mine", "and only once")
	# Its file is taken away while it plays, and then its entry
	DirAccess.remove_absolute(folder + "/songs/mine.mp3")
	await wait(1.2)
	check(title() == "Mine" and radio.player._now.playing, "its file deleted: it plays on")
	# The end of a song brings the next one
	radio.tuner.play("b2")
	await until(func() -> bool: return title() == "Short")
	var t := Time.get_ticks_msec()
	add_song("mine.mp3")
	check(await until(func() -> bool: return title() == "Mine", 11.0), "a song ends, the next one comes after %.1f of 9 s" % ((Time.get_ticks_msec() - t) / 1000.0))

func test_keys() -> void:
	await _with_stations()
	radio.tuner.tune("11111111")
	await until(func() -> bool: return title() == "Mine")
	radio.window.set_open(false)
	game.heard.clear()
	var wheel := func(up: bool) -> void:
		for down in [true, false]: mouse(MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN, down, Vector2(300, 300))
	key(KEY_J, true); await get_tree().process_frame; key(KEY_J, false)
	check(radio.window.is_open, "J tapped: the window opens")
	key(KEY_J, true); await get_tree().process_frame; key(KEY_J, false)
	check(not radio.window.is_open, "and closes")
	var loud: float = radio.player.volume
	key(KEY_J, true)
	wheel.call(false); wheel.call(false)
	await wait(0.4)
	key(KEY_J, false)
	check(absf(loud - 0.1 - radio.player.volume) < 0.001 and not radio.window.is_open, "J held and the wheel: softer, and the window stays closed")
	await wait(0.7)
	check(se.settings["defilade_radio/volume"] == 30 and se.wrote == 1, "and the setting under F9 says so")
	check(game.heard.is_empty(), "the camera and the orders heard nothing of it")
	wheel.call(true)
	check(game.heard.size() == 2, "without J the wheel is the camera's")
	game.heard.clear()
	var song: String = radio.player.song
	key(KEY_J, true, true); key(KEY_J, false, true)
	check(await until(func() -> bool: return radio.player.song != song), "Shift and J: the next song")
	var on: String = radio.stations.tuned
	key(KEY_J, true); key(KEY_LEFT, true); key(KEY_LEFT, false); key(KEY_J, false)
	check(radio.stations.tuned == "ambience" and on == "11111111", "J and left: one station further left")
	key(KEY_J, true); key(KEY_LEFT, true); key(KEY_LEFT, false); key(KEY_LEFT, true); key(KEY_LEFT, false); key(KEY_J, false)
	check(radio.stations.tuned == "auto", "to the left end, and no further")
	game.heard.clear()
	var field := LineEdit.new(); add_child(field); field.grab_focus()
	key(KEY_J, true); key(KEY_J, false)
	check(not radio.window.is_open, "while somebody types, J is a letter")
	field.free()
	key(KEY_J, true)
	radio.hands.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	game.heard.clear()
	wheel.call(true)
	check(game.heard.size() == 2, "Alt+Tab with J held: the wheel isn't stuck")
	key(KEY_J, false)
	loud = radio.player.volume
	key(KEY_J, true)
	for i in 2:
		key(KEY_UP, true); key(KEY_UP, false)
	key(KEY_J, false)
	check(absf(radio.player.volume - loud - 0.1) < 0.001 and not radio.window.is_open, "J held and up: louder")
	game.heard.clear()
	key(KEY_J, true); key(KEY_1, true); key(KEY_1, false); key(KEY_J, false)
	check(game.heard.size() == 2 and not radio.window.is_open, "J held and 1 while nobody asks: the 1 is the game's")
	game.heard.clear()
	var said := []
	radio.hands.answered.connect(func(yes: bool) -> void: said.append(yes))
	var asks := [true]
	radio.hands.is_asked = func() -> bool: return asks[0]
	key(KEY_J, true); key(KEY_2, true)
	asks[0] = false
	key(KEY_2, false); key(KEY_J, false)
	check(said == [false] and game.heard.is_empty() and not radio.window.is_open, "J held and 2 while a mission asks: no, and the game hears nothing of it")
	key(KEY_2, true); key(KEY_2, false)
	check(game.heard.size() == 2, "afterwards the 2 is the game's again")

func test_clicks() -> void:
	get_window().size = Vector2i(1600, 900)          # without a screen it would be 64 x 64
	await _with_stations()
	radio.window.set_open(true); radio._show()
	await get_tree().process_frame
	await get_tree().process_frame
	game.heard.clear()
	var tin: Control = radio.window.tin
	var middle: Vector2 = tin.position + Vector2(150, 262) * tin.k          # on the tin, where there is nothing to press
	mouse(MOUSE_BUTTON_RIGHT, true, middle); mouse(MOUSE_BUTTON_RIGHT, false, middle)
	mouse(MOUSE_BUTTON_LEFT, true, middle); mouse(MOUSE_BUTTON_LEFT, false, middle)
	mouse(MOUSE_BUTTON_WHEEL_UP, true, middle); mouse(MOUSE_BUTTON_WHEEL_UP, false, middle)
	check(game.heard.is_empty(), "clicks and the wheel on the window give no orders and don't zoom %s" % [game.heard])
	var c: Vector2 = tin.position + tin.rect_of("dial").get_center()
	radio.tuner.tune("ambience")
	mouse(MOUSE_BUTTON_LEFT, true, c + Vector2(30, 0))
	for i in 19: move(c + Vector2.from_angle(i * PI / 36.0) * (30.0 + i * 12.0))      # leaves the knob and the window meanwhile
	mouse(MOUSE_BUTTON_LEFT, false, c + Vector2.from_angle(PI / 2.0) * 246.0)
	check(absf(radio.stations.at - 45.0 - 90.0 / radio.window.dial.BAND * 21.5) < 0.01, "a quarter turn of the knob: from 45.0 to %.1f" % radio.stations.at)
	check(game.heard.filter(func(e: InputEvent) -> bool: return e is InputEventMouseButton).is_empty(), "even when the hand slips off the window, no order is given")
	mouse(MOUSE_BUTTON_WHEEL_DOWN, true, c); mouse(MOUSE_BUTTON_WHEEL_DOWN, false, c)
	check(absf(radio.stations.at - 53.0) < 0.01, "the wheel on the knob: a small step back")
	# A frame drawn around men, over our window
	game.heard.clear()
	mouse(MOUSE_BUTTON_LEFT, true, Vector2(200, 200)); move(Vector2(400, 300)); move(middle); mouse(MOUSE_BUTTON_LEFT, false, middle)
	check(game.heard.size() == 4, "a frame that ends over the window reaches the game (%d of 4)" % game.heard.size())
	game.heard.clear()
	mouse(MOUSE_BUTTON_LEFT, true, middle); mouse(MOUSE_BUTTON_LEFT, false, middle)
	check(game.heard.is_empty(), "and afterwards the window is there again")
	radio.window.set_open(false)
	game.heard.clear()
	mouse(MOUSE_BUTTON_LEFT, true, middle); mouse(MOUSE_BUTTON_LEFT, false, middle)
	check(game.heard.size() == 2, "closed, it catches nothing")

func test_dial() -> void:
	await _with_stations()
	var s: RefCounted = radio.stations
	radio.tuner.tune("ambience")
	await until(func() -> bool: return radio.tuner.station() == "ambience" and radio.player.song.begins_with("ambience"))
	await wait(0.7)
	radio._do("turn_to", radio.stations.at + 0.25)
	check(s.tuned == "ambience" and s.strength > 0.3 and s.strength < 0.9, "0.25 beside a station: heard through static (%.2f)" % s.strength)
	await wait(0.5)
	check(radio.player._static != null and radio.player._static.volume_linear > 0.05 and radio.player._now.volume_linear < 0.95, "both are there: song %.2f, static %.2f" % [radio.player._now.volume_linear, radio.player._static.volume_linear])
	radio._do("turn_to", radio.stations.at + 1.6)
	await wait(1.0)
	check(s.tuned == "" and radio.player.song == "" and radio.player._static.volume_linear > 0.2, "between two stations: only static")
	radio._do("turn_to", radio.stations.at + 0.1); check(s.tuned == "", "a little further: still nothing")
	radio._do("forward", null)
	check(s.at == 49.5 and s.strength == 1.0, "forward: the nearest station to the right, %.1f" % s.at)
	check(await until(func() -> bool: return radio.player.song in ["a1", "b2"]), "it plays")
	await wait(0.6)
	check(radio.player._static == null, "and the static is gone")
	radio._do("turn_to", radio.stations.at + -0.2); radio._do("forward", null)
	check(s.tuned == "22222222", "forward again, although the needle stands a hair off: not the same station")
	radio._do("turn_to", radio.stations.at + -0.4); radio._do("back", null)
	check(s.tuned == "ambience", "0.4 left of 50.0, so nearer to 49.5: back passes both (%s)" % s.tuned)
	radio._do("forward", null)
	check(s.tuned == "11111111", "forward doesn't jump over a close neighbour"); radio._do("back", null)
	radio._do("back", null); radio._do("back", null)
	check(s.tuned == "auto", "Auto is the left end")
	# A quick turn over everything fetches nothing on the way
	await until(func() -> bool: return radio.tuner._fetching == "")
	var played: int = radio.stations._past.size()
	var late := 0                         # a busy PC makes one late now and then, turning may not make many late
	for i in 50:
		longest = 0.0
		radio._do("turn_to", radio.stations.at + 1.2)
		await get_tree().process_frame
		late += int(longest >= 40.0)
	check(radio.stations._past.size() == played and radio.tuner._fetching == "" and late <= 3, "a quick turn over the whole dial fetches no song, %d of 50 pictures late" % late)
	check(s.at == 88.0 and s.tuned == "", "the right end")
	# A slow one is heard while the hand still turns
	s.turn_to(48.9); radio._do("turn_to", radio.stations.at + 0.0)
	await wait(0.3)
	var heard := false
	for i in 80:
		radio._do("turn_to", radio.stations.at + 0.015)
		await get_tree().process_frame
		heard = heard or s.tuned == "11111111" and radio.player.song in ["a1", "b2"]
	check(heard, "turning slowly over a station, one hears it without letting go")
	s.turn_to(88.0); radio._do("turn_to", radio.stations.at + 0.0); await wait(0.3)
	radio.window.set_open(true)
	await wait(5.5)
	check(radio.player._static != null and radio.player._static.volume_linear > 0.3, "the radio is open: the static stays")
	radio.window.set_open(false)
	check(await until(func() -> bool: return radio.player._static == null or radio.player._static.volume_linear < 0.1), "left alone between stations, the static goes away by itself")
	radio._write_state(); await wait(0.3)
	end(); begin()
	await until(func() -> bool: return radio.tuner._is_ready)
	check(radio.stations.at == 88.0, "after a restart the needle stands where it was")
	radio._do("back", null)
	check(radio.stations.tuned == "22222222", "and back finds the last station")

func test_voices() -> void:
	begin()
	await until(func() -> bool: return radio.player.song != "")
	var p := AudioStreamPlayer.new()
	var g := AudioStreamWAV.new(); g.format = AudioStreamWAV.FORMAT_8_BITS; g.mix_rate = 8000
	var b := PackedByteArray()
	for i in 12000: b.append(60 if i % 20 < 10 else 196)
	g.data = b; p.stream = g; p.bus = "HqVoice"; add_child(p)
	await wait(1.0)
	var usual: float = radio.player.loudness()
	p.play()
	await wait(0.7)
	check(radio.player.loudness() < usual * 0.35, "High Command speaks: the music steps aside (%.2f to %.2f)" % [usual, radio.player.loudness()])
	check(await until(func() -> bool: return is_equal_approx(radio.player.loudness(), usual), 5.0), "and comes back")
	AudioServer.set_bus_mute(bus("HqVoice"), true)
	p.play(); await wait(0.7)
	check(is_equal_approx(radio.player.loudness(), usual), "muted by the player: nothing steps aside")
	AudioServer.set_bus_mute(bus("HqVoice"), false)
	p.free()

## Another mod, as DefiladeSE knows it, that has asked for the radio.
func another_mod(id := "scenario_box") -> RefCounted:
	if not se.mods.has(id):
		var its := Se.Api.new()
		its._se = se
		its.mod_id = id
		se.mods[id] = {"dir": "", "manifest": {"id": id}, "instance": null, "api": its, "status": "loaded"}
	var ask := {"api": se.mods[id].api, "mod": id, "version": 1}
	se.mods[id].api.emit("defilade_radio_connect", ask)
	return ask.get("radio")


func test_mission() -> void:
	begin()
	await until(func() -> bool: return radio.player.song != "")
	var there: RefCounted = another_mod()
	check(there != null and there.is_open(), "another mod finds the radio")
	if there == null: return
	var bytes := FileAccess.get_file_as_bytes(tones.path_join("mine.mp3"))
	var one: RefCounted = there.load_bytes(bytes, {"title": "Night on the Ridge"})
	radio.tuner.tune("ambience"); await wait(1.0)
	var state := func() -> String: return radio.window._view.mission.get("state", "")
	var how := {"title": "Cold Engine", "key": "p/cold", "hide_widget": true, "lists": {"night": [one]}}
	var take: RefCounted = there.take_over(how)
	take.play("night")
	check(take.answer() == "asking" and radio.desk.asks(), "a mission begins and asks")
	check(radio.window.is_seen() and state.call() == "asks" and radio.window.tin.paper == "ask", "the question stands on the screen")
	await wait(1.2)
	check(radio.player.loudness() > 0.1, "until the answer the player's music goes on")
	radio._do("let it", null)
	check(take.answer() == "yes" and state.call() == "steers" and not radio.window.is_seen(), "yes: the mission hears it, and the window is away as it wished")
	await wait(1.3)
	var at: float = radio.player.at()
	await wait(0.4)
	check(radio.player.loudness() < 0.001 and radio.player.at() == at, "ours is silent and waits")
	await tap(KEY_J)
	await wait(0.4)
	var song: Dictionary = radio.window.tin.view.song
	check(radio.window.is_seen() and radio.window.tin.paper == "steers" and song.get("title") == "Night on the Ridge", "the key brings it back, with the mission's song (%s)" % [song])
	take.lend(true); await wait(1.2)
	check(radio.player.loudness() > 0.1 and radio.player.at() > at, "the mission gives the music back for a while: ours goes on where it was")
	take.lend(false); await wait(1.2)
	radio._do("take back", null)
	check(take.answer() == "no", "taken back: the mission hears it")
	await wait(1.2)
	check(radio.player.loudness() > 0.1 and state.call() == "given", "ours is there again, and the player could still let it")
	radio._do("let it", null)
	await wait(0.2)
	check(state.call() == "steers", "and lets it")
	radio._write_state()
	await wait(0.4)
	check(read("state.json").get("mission") == "Cold Engine" and read("state.json").get("title") == "Night on the Ridge", "the manager's page learns who steers")
	radio._do("turn_to", 45.0)
	await wait(0.2)
	check(take.answer() == "no" and state.call() == "given", "who turns the knob takes the radio back")
	radio._do("let it", null)
	var number := 100
	for locked in [false, true]:
		take.widget("locked" if locked else "shown")
		number += 1
		write("ask.json", {"number": number, "at": Time.get_unix_time_from_system(), "do": "tune", "playlist": "auto" if locked else "ambience"})
		var tuned: String = radio.stations.tuned
		await until(func() -> bool: return radio._heard_ask == number)
		if locked:
			check(take.answer() == "yes" and radio.stations.tuned == tuned, "locked: a station from the manager's page changes nothing")
		else:
			check(take.answer() == "no" and radio.stations.tuned == "ambience", "a station from the manager's page takes it back, too")
			radio._do("let it", null)
	take.widget("shown")
	radio._do("take back", null)
	take.end(); check(not radio.desk.can_give(), "over: nothing of the mission stays")
	take = there.take_over(how); radio._do("let it", true)
	check(radio.desk.rule == "always" and se.settings["defilade_radio/missions"] == "Always let them", "for every mission: the setting under F9 says so"); take.end()
	radio._setting_changed({"mod_id": "defilade_radio", "key": "missions", "value": "Keep mine"})
	take = there.take_over(how); check(take.answer() == "no" and not radio.desk.asks(), "Keep mine: no question"); take.end()
	radio._setting_changed({"mod_id": "defilade_radio", "key": "missions", "value": "Ask me"})
	there.rest(true); await wait(1.2)
	check(radio.player.loudness() < 0.001, "silent while another mod asks for silence")
	there.rest(false); await wait(0.2)
	# Room on the screen
	there.make_room(true)
	await wait(0.3)
	check(not radio.window.is_seen(), "a mod fills the screen: the radio is away")
	await tap(KEY_J)
	await wait(0.4)
	check(radio.window.is_seen() and radio.window.is_open, "the key brings it back, and it stays")
	there.make_room(false)
	await wait(0.3)
	var was := Rect2(radio.window.tin.position, radio.window.tin.size)
	there.make_room([was])
	await wait(0.4)
	check(radio.window.is_seen() and not Rect2(radio.window.tin.position, radio.window.tin.size).intersects(was), "a mod needs its place: it stands somewhere else")
	there.make_room(false)
	# A station of its own
	var list: RefCounted = there.add_station({"name": "Cold Engine soundtrack", "songs": [one], "mission": "Cold Engine", "dial": 54.5})
	var id := "scenario_box/Cold Engine soundtrack"
	await until(func() -> bool: return radio.stations.stations.has(id))
	check(radio.stations.dial().back() == id and radio.stations.stations[id].dial == 54.5, "its station stands at 54.5: %s" % [radio.stations.dial()])
	radio._do("turn_to", 54.5)
	check(await until(func() -> bool: return title() == "Night on the Ridge"), "tuned in, it plays")
	radio._write_state()
	await wait(0.4)
	check(read("state.json").get("name") == "Cold Engine soundtrack" and read("state.json").get("title") == "Night on the Ridge", "and the manager's page can name it")
	list.remove()
	await until(func() -> bool: return not radio.stations.stations.has(id))
	check(not radio.stations.stations.has(id) and radio.stations.tuned == "ambience", "taken away: the station is gone, and the dial is where it was before")
	check(await until(func() -> bool: return title() != "Night on the Ridge" and title() != ""), "and the radio plays its own again")
	radio._write_state(); await wait(0.5)
	check(not id in str(read("kept.json")), "and nothing of it is remembered")
	# Volumes
	radio._setting_changed({"mod_id": "defilade_radio", "key": "sounds", "value": 40.0})
	check(is_equal_approx(there.volume("sounds"), 0.4) and there.volume("voices") == 1.0, "Mission sounds: set on their own")
	for x in [null, 7, {}, {"mod": 3}, {"mod": "x", "version": "y"}, {"mod": "x", "version": 99}]: se.mods.scenario_box.api.emit("defilade_radio_connect", x)
	how.key = "p/other"
	take = there.take_over(how)
	there = null; list = null; take = null
	await wait(0.7)
	check(not radio.desk.asks() and state.call() == "", "the mod is gone without a word: so is its question")

func test_rough() -> void:
	await _with_stations()
	game.music = null
	seed(4)
	var guest: RefCounted = null
	var taken: RefCounted = null
	var bytes := FileAccess.get_file_as_bytes(tones.path_join("short.mp3"))
	for i in 400:
		match randi() % 11:
			0: radio._do("next", null)
			1: radio._do("tune", randf_range(-9.0, 9.0)); radio._do(["forward", "back"].pick_random(), null)
			2: radio._do("pause", null)
			3: game.cfg = Game.Settings.new(); game.cfg.backdrop = randf() < 0.5; game.arena = RefCounted.new()
			4: game.match_over = randf() < 0.3
			5: radio.set_volume(randf())
			6: radio._write_state()
			7: radio.tuner.play(radio.stations.songs.keys().pick_random() if not radio.stations.songs.is_empty() else "")
			8: se.game = null if randf() < 0.3 else game
			9: radio._do(["let it", "take back"].pick_random(), null)
			10:
				if guest == null:
					guest = another_mod("rough")
				else:
					match randi() % 5:
						0: taken = guest.take_over({"title": "Rough", "hide_widget": randf() < 0.5, "lists": {"a": [guest.load_bytes(bytes)]}})
						1:
							if taken != null:
								taken.end()
						2: guest.add_station({"name": "Rough %d" % (randi() % 3), "songs": [guest.load_bytes(bytes)]})
						3: guest = null
						4: guest.rest(randf() < 0.3)
		if randf() < 0.3: await get_tree().process_frame
	guest = null
	taken = null
	radio.player.pause(false)
	await until(func() -> bool: return songs_there() <= 3)
	var n := songs_there()
	check(n <= 3, "after 400 random turns at most three songs are in memory (%d)" % n)
	se.game = game
	for x in 6:
		end(); begin()
	check(await until(func() -> bool: return radio.player.song != "" or radio.stations.station() == ""), "switched off and on six times in a row")
	var gone := Game.new(); se.game = gone; gone.free()
	await wait(0.5)
	check(true, "the game's main object deleted: still running")
	radio.stations.tuned = radio.stations.AUTO; radio.window._notes.clear(); radio.window.tin.paper = ""
	var other := Node.new(); add_child(other); se.game = other; se.log.clear()
	await wait(0.5)
	check(se.log.size() == 1 and "cfg" in se.log[0], "an update took names away: said once (%s)" % [se.log])
	var told: Array = ([radio.window.tin.note] if radio.window.tin.paper == "note" else [] as Array) + radio.window._notes
	told = told.map(func(one: Dictionary) -> String: return one.head)
	check(told == [radio.words.say("note.auto_off")], "and so does the radio on the screen, once: %s" % [told])
	se.log.clear()
	se.game = game


func songs_there() -> int:
	return radio.player.get_children().filter(func(p: Node) -> bool: return p != radio.player._static).size()


## Songs that wait in memory: the third that rests pushes out the first, although nobody hears that one any more.
func test_rests() -> void:
	begin()
	await until(func() -> bool: return radio.player.song != "")
	radio.player.fade = 0.1
	for i in 6:
		radio.player.play("tone %d" % i, AudioStreamOggVorbis.load_from_file(tones.path_join("ambience/low-sun.ogg")), 0.0, 0.0, false, 0.0, true)
		await wait(0.4)
	same(songs_there(), 3, "six songs one after the other: one plays, two wait")


## A drive that slept, or another program that held the files: the songs are there again, and the player presses something.
func test_another_try() -> void:
	add_song("mine.mp3")
	write("library.json", {"songs": [{"id": "a1", "file": "mine.mp3", "title": "Mine"}]})
	write("playlists/11111111.json", {"place": 1, "dial": 49.5, "name": "Winter road", "songs": ["a1"]})
	begin()
	await until(func() -> bool: return radio.stations.dial().has("11111111") and radio.player.song != "")
	var songs := folder.path_join("songs")
	for way in ["next song", "the station again"]:
		DirAccess.rename_absolute(songs, songs + "_away")
		radio.tuner.tune("ambience")
		await until(func() -> bool: return title() != "Mine" and radio.player.song != "")
		radio.player.forget_resting()
		radio.tuner.tune("11111111")
		check(await until(func() -> bool: return radio.player.song == "" and radio.tuner.bad.has("a1")), "its only song can't be read")
		DirAccess.rename_absolute(songs + "_away", songs)
		await wait(0.3)
		same(radio.player.song, "", "by itself it doesn't try for ever")
		if way == "next song":
			radio.tuner.next_song()
		else:
			radio.tuner.tune("11111111")
		check(await until(func() -> bool: return title() == "Mine"), "%s: it plays" % way)
		same(radio.tuner.bad, {}, "and is no problem any more")


func test_one_song_on_two_stations() -> void:
	add_song("mine.mp3")
	write("library.json", {"songs": [{"id": "a1", "file": "mine.mp3", "title": "Mine"}]})
	for i in 2:
		write("playlists/%d1111111.json" % (i + 1), {"place": i + 1, "dial": 49.5 + 5.0 * i, "name": "Road %d" % i, "songs": ["a1"]})
	begin()
	await until(func() -> bool: return radio.stations.dial().size() == 4 and radio.player.song != "")
	radio.tuner.tune("11111111")
	await until(func() -> bool: return title() == "Mine")
	await wait(0.6)
	radio.tuner.tune("21111111")
	await wait(3.5)
	radio.tuner.tune("ambience")
	await wait(0.6)
	radio.tuner.tune("11111111")
	await until(func() -> bool: return title() == "Mine")
	await wait(0.2)
	check(radio.player.at() < 2.0, "the first goes on where it was itself, not the second: %.1f s" % radio.player.at())


## Whoever hears nothing, or something else than expected, reads why. Once, and never at a normal start.
func test_told_why() -> void:
	var heads := func() -> Array:
		var all: Array = ([radio.window.tin.note] if radio.window.tin.paper == "note" else [] as Array) + radio.window._notes
		return all.map(func(one: Dictionary) -> String: return one.head)
	begin()
	await wait(3.8)
	same(heads.call(), [], "a normal start: nothing to tell")
	end()
	add_song("mine.mp3")
	write("playlists/11111111.json", {"place": 1, "dial": 49.5, "name": "Winter road", "songs": ["a1", "b2", "c3"], "shuffle": false})
	write("library.json", {"songs": [{"id": "a1", "file": "gone.mp3", "title": "Gone"}, {"id": "b2", "file": "gone_too.mp3", "title": "Gone, too"}, {"id": "c3", "file": "mine.mp3", "title": "Mine"}]})
	begin()
	await until(func() -> bool: return radio.stations.dial().has("11111111"))
	radio.tuner.tune("11111111")
	check(await until(func() -> bool: return title() == "Mine"), "two songs are passed over, the third plays")
	await wait(0.3)
	same(heads.call(), [radio.words.say("note.skipped", {"song": "Gone"})], "the first of them is told, and no more")
	end()
	var f := FileAccess.open(folder.path_join("library.json"), FileAccess.WRITE); f.store_string("{ not one"); f.close()
	begin()
	check(await until(func() -> bool: return radio.words.say("note.library") in heads.call()), "the player's songs can't be read: told")
	end()
	DirAccess.remove_absolute(folder.path_join("library.json"))
	DirAccess.remove_absolute(folder.path_join("playlists/11111111.json"))
	begin()
	radio.songs.ambience = folder.path_join("nothing_here")
	check(await until(func() -> bool: return radio.words.say("note.no_music") in heads.call()), "no Ambience and no station: told")
	end()


func test_first_start() -> void:
	start_radio()
	same(se.settings["defilade_radio/volume"], 40, "at first not loud")
	await until(func() -> bool: return radio.player.song != "")
	await wait(1.0)
	var early: float = radio.player.loudness()
	check(early > 0.05 and early < 0.25, "and it comes up slowly (%.2f)" % early)
	await wait(2.6)
	same(snappedf(radio.player.loudness(), 0.01), 0.4, "then as set")
	radio._write_state()
	await wait(0.4)
	check(read("state.json").written > 0.0, "the manager sees that the game runs")
	stop_radio()
	same(int(read("state.json").written), 0, "and at once that it doesn't")
	write("ask.json", {"number": 9, "at": 5, "do": 7})
	start_radio()
	await wait(1.5)
	check(radio.player.song != "", "a wish that is none does no harm")
