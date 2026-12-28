extends "res://help.gd"
## The dial with everything around it: the tin on the screen, turned with the mouse, stations of missions and other mods that come and go,
## matches, and the game closed in between. Whatever was done, needle, station and music have to agree afterwards.

const Tone := "short.mp3"


func begin() -> void:
	get_window().size = Vector2i(1600, 900)
	start_radio()
	radio.player.fade = 0.1


func end() -> void:
	stop_radio()


func _with_stations() -> void:
	add_song("mine.mp3")
	add_song("short.mp3")
	write("library.json", {"songs": [{"id": "a1", "file": "mine.mp3", "title": "Mine"}, {"id": "b2", "file": "short.mp3", "title": "Short"}]})
	write("playlists/11111111.json", {"place": 1, "dial": 49.5, "name": "Winter road", "songs": ["a1", "b2"]})
	write("playlists/22222222.json", {"place": 2, "dial": 50.0, "name": "Loud ones", "songs": ["b2"]})
	begin()
	await until(func() -> bool: return radio.stations.dial().size() == 4 and radio.player.song != "")


func another_mod(id: String) -> RefCounted:
	if not se.mods.has(id):
		var its := Se.Api.new()
		its._se = se
		its.mod_id = id
		se.mods[id] = {"dir": "", "manifest": {"id": id}, "instance": null, "api": its, "status": "loaded"}
	var ask := {"api": se.mods[id].api, "mod": id, "version": 1}
	se.mods[id].api.emit("defilade_radio_connect", ask)
	return ask.get("radio")


func battle() -> void:
	game.match_over = false
	game.cfg = Game.Settings.new(); game.arena = RefCounted.new()


func menu() -> void:
	battle()
	game.cfg.backdrop = true


# --- The cap ---------------------------------------------------------------------------------------------

## A point on the cap, `degrees` clockwise from the top, `away` from its middle.
func on_cap(degrees: float, away := 20.0) -> Vector2:
	var tin: Control = radio.window.tin
	return tin.position + (radio.window.look.point("dial") + Vector2.UP.rotated(deg_to_rad(degrees)) * away) * tin.k


## Takes the cap where it is, turns it by so many degrees and lets go.
func turn(by: float, steps := 12, away := 20.0) -> void:
	var from := randf_range(-180.0, 180.0)
	mouse(MOUSE_BUTTON_LEFT, true, on_cap(from, away))
	for i in steps:
		move(on_cap(from + by * (i + 1) / steps, away))
		if randf() < 0.3: await get_tree().process_frame
	mouse(MOUSE_BUTTON_LEFT, false, on_cap(from + by, away))


# --- What has to agree -------------------------------------------------------------------------------------

## What doesn't agree, "" if everything does.
func wrong() -> String:
	var s: RefCounted = radio.stations
	var at: float = s.at
	if not is_finite(at) or at < 29.0 or at > 88.0:
		return "the needle is off the dial: %s" % at
	if s.tuned not in ["", "auto"] and not s.stations.has(s.tuned):
		return "tuned to %s, which isn't there" % s.tuned
	if s.tuned == "auto" and not s.has_auto:
		return "on Auto, and that is switched off"
	if radio.tuner.station() != s.station():
		return "%s plays, and the needle is on %s" % [radio.tuner.station(), s.station()]
	if s.station() == "" and radio.player.song != "":
		return "static, and a song plays"
	if s.station() != "" and s.fitting().is_empty():
		if radio.player.song != "": return "%s plays, and %s has no songs" % [radio.player.song, s.station()]
	elif s.station() != "" and not s.fits(radio.player.song):
		return "%s doesn't belong to %s" % [radio.player.song, s.station()]
	var window: CanvasLayer = radio.window
	var heard_at: float = window._view.mission.get("at", at)       # a mission that steers has a place of its own
	if absf(window.tin.needle - window.dial.angle(heard_at)) > 0.5:
		return "the picture's needle is at %.1f instead of %.1f degrees" % [window.tin.needle, window.dial.angle(heard_at)]
	if window._view.tuned != s.tuned or window._view.at != at:
		return "the window shows %s at %s instead of %s at %s" % [window._view.tuned, window._view.at, s.tuned, at]
	return ""


func agrees(what: String) -> bool:
	radio.player.pause(false)
	await until(func() -> bool: return wrong() == "", 3.0)
	return check(wrong() == "", what + ("" if wrong() == "" else ": " + wrong()))


func test_cap() -> void:
	await _with_stations()
	radio._do("station", "11111111")
	await wait(0.4)
	var before: float = radio.stations.at
	await turn(30.0)
	check(radio.stations.at > before, "turned to the right, the needle goes right")
	await turn(-30.0)
	check(absf(radio.stations.at - before) < 0.05, "and as far back again")
	await agrees("the station there plays")
	# Across the middle of the cap the angle jumps from one side to the other
	var tin: Control = radio.window.tin
	before = radio.stations.at
	mouse(MOUSE_BUTTON_LEFT, true, on_cap(90.0, 20.0))
	for i in 41:
		move(on_cap(90.0, 20.0 - i))
	mouse(MOUSE_BUTTON_LEFT, false, on_cap(90.0, -20.0))
	check(absf(radio.stations.at - before) < 0.5, "straight across the middle nothing turns: from %.1f to %.1f" % [before, radio.stations.at])
	var knob: Vector2 = tin.position + radio.window.look.point("knob") * tin.k
	var loud: float = radio.player.volume
	mouse(MOUSE_BUTTON_LEFT, true, knob + Vector2(15, 0) * tin.k)
	for i in 31:
		move(knob + Vector2(15 - i, 0) * tin.k)
	mouse(MOUSE_BUTTON_LEFT, false, knob + Vector2(-15, 0) * tin.k)
	check(absf(radio.player.volume - loud) < 0.05, "nor does the volume: from %.2f to %.2f" % [loud, radio.player.volume])
	mouse(MOUSE_BUTTON_LEFT, true, knob + Vector2(0, -15) * tin.k)
	for i in 10:
		move(knob + Vector2.UP.rotated(deg_to_rad(-6.0 * i)) * 15.0 * tin.k)
	mouse(MOUSE_BUTTON_LEFT, false, knob)
	check(radio.player.volume < loud - 0.1, "turned around it, it gets softer: %.2f" % radio.player.volume)
	await turn(-900.0, 60)
	check(radio.stations.tuned == "auto" and is_equal_approx(tin.needle, radio.window.dial.STOP), "far to the left: Auto")
	await agrees("and it plays")
	await turn(900.0, 60)
	check(radio.stations.tuned == "" and radio.stations.at > 60.0, "far to the right: the end, static")
	await agrees("nothing plays there")


## J and 1 were already on their way when a mission begins to ask: that is no answer.
func test_answer_by_key() -> void:
	await _with_stations()
	var its := another_mod("asks")
	var take: RefCounted = its.take_over({"title": "Rough", "key": "rough", "lists": {"a": [its.load_bytes(FileAccess.get_file_as_bytes(tones.path_join(Tone)))]}})
	await until(func() -> bool: return radio.window.tin.paper == "ask", 2.0)
	game.heard.clear()
	key(KEY_J, true); key(KEY_1, true); key(KEY_1, false); key(KEY_J, false)
	check(radio.desk.asks() and game.heard.is_empty(), "the first moment: no answer, and the game hears nothing of it")
	await wait(0.6)
	key(KEY_J, true); key(KEY_1, true); key(KEY_1, false); key(KEY_J, false)
	check(not radio.desk.asks() and take.answer() == "yes", "a moment later it is one: %s" % take.answer())


## Somebody has the cap in the hand while a station beyond the band comes and the whole dial gets narrower.
func test_dial_grows() -> void:
	await _with_stations()
	radio._do("station", "22222222")
	await wait(0.4)
	var there: RefCounted = another_mod("far")
	mouse(MOUSE_BUTTON_LEFT, true, on_cap(0.0))
	move(on_cap(6.0))
	var before: float = radio.stations.at
	var far: RefCounted = there.add_station({"name": "Far", "songs": [there.load_bytes(FileAccess.get_file_as_bytes(tones.path_join(Tone)))], "dial": 85.0})
	await until(func() -> bool: return radio.stations.stations.has("far/Far"))
	await get_tree().process_frame
	move(on_cap(7.0))
	check(absf(radio.stations.at - before) < 0.6, "the needle stays in the hand: from %.2f to %.2f" % [before, radio.stations.at])
	far.remove()
	await until(func() -> bool: return not radio.stations.stations.has("far/Far"))
	before = radio.stations.at
	move(on_cap(8.0))
	check(absf(radio.stations.at - before) < 0.6, "and when it goes: from %.2f to %.2f" % [before, radio.stations.at])
	mouse(MOUSE_BUTTON_LEFT, false, on_cap(8.0))
	await agrees("let go, everything agrees")


## Our eight and six of the player's: each can be caught by hand, and what the needle shows is heard.
func test_full_dial() -> void:
	add_song("short.mp3")
	write("library.json", {"songs": [{"id": "b2", "file": "short.mp3", "title": "Short"}]})
	var at := [33.5, 39.0, 60.0, 66.5, 73.0, 80.0, 85.5, 36.0, 42.0, 48.0, 57.0, 63.0, 70.0]
	for i in at.size():
		write("playlists/%08d.json" % (i + 1), {"place": i, "dial": at[i], "name": "Station %d" % i, "songs": ["b2"]})
	begin()
	check(await until(func() -> bool: return radio.stations.dial().size() == 15), "Auto and fourteen stations")
	await wait(0.3)
	var dial: RefCounted = radio.window.dial
	check(Vector2(dial.low, dial.high).is_equal_approx(radio.stations.band), "the window draws the same band: %.1f to %.1f" % [dial.low, dial.high])
	var narrowest := 999.0
	var all: Array = radio.stations.dial()
	for i in range(1, all.size()):
		var here: float = radio.stations.place_of(all[i])
		var reach: float = radio.stations.reach_of(all, i)
		narrowest = minf(narrowest, dial.angle(here + reach) - dial.angle(here - reach))
	check(narrowest > 6.0, "the narrowest station is %.1f degrees wide" % narrowest)
	# With the mouse from Auto to the right end, half a degree at a time
	radio._do("station", "auto")
	await wait(0.4)
	var met := {}
	mouse(MOUSE_BUTTON_LEFT, true, on_cap(0.0))
	for i in 560:
		move(on_cap(i * 0.5))
		met[radio.stations.tuned] = true
	mouse(MOUSE_BUTTON_LEFT, false, on_cap(280.0))
	check(met.size() == 16, "a slow turn from end to end meets all of them (%d)" % met.size())
	await agrees("at the end everything agrees")


## Everything at random, and looked at whenever it comes to rest.
func test_everything_at_once() -> void:
	await _with_stations()
	game.music = null
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 11)
	var bytes := FileAccess.get_file_as_bytes(tones.path_join(Tone))
	var mods_there := {}
	var lists := []
	var takes := []
	var all_well := true
	var slowest := 0.0
	longest = 0.0
	for round_ in 24:
		var did := []
		for i in randi_range(3, 12):
			var what: int = randi() % 17
			did.append(what)
			match what:
				0, 1: await turn(randf_range(-200.0, 200.0), randi_range(3, 14))
				2: radio._do("forward", null)
				3: radio._do("back", null)
				4: radio._do("station", radio.stations.dial().pick_random())
				5: radio._do("next", null)
				6: battle()
				7: menu()
				8: radio.window.toggle()
				9:
					var id: String = ["one", "two"].pick_random()
					if not mods_there.has(id): mods_there[id] = another_mod(id)
					var how := {"name": "Station %d" % (randi() % 3), "songs": [mods_there[id].load_bytes(bytes)]}
					if randf() < 0.5: how["dial"] = snappedf(randf_range(43.0, 87.0), 0.1)
					if randf() < 0.4: how["mission"] = "Rough"
					lists.append(mods_there[id].add_station(how))
				10:
					if not lists.is_empty():
						var list: RefCounted = lists.pop_at(randi() % lists.size())
						if list != null: list.remove()
				11:
					if not mods_there.is_empty():
						var mod: RefCounted = mods_there.values().pick_random()
						takes.append(mod.take_over({"title": "Rough", "key": str(randi()), "locked": randf() < 0.3, "hide_widget": randf() < 0.3, "lists": {"a": [mod.load_bytes(bytes)]}}))
				12: radio._do(["let it", "take back", "keep my music"].pick_random(), null)
				13:
					if not takes.is_empty():
						var take: RefCounted = takes.pop_at(randi() % takes.size())
						if take != null: take.end()
				14: radio.api.set_setting("auto", randf() < 0.5)
				15: write("moments.json", _some_lines())
				16: write("playlists/22222222.json", {"place": 2, "dial": snappedf(randf_range(43.0, 64.0), 0.1), "name": "Loud ones", "songs": [["b2"], ["a1", "b2"], []].pick_random()})
			if randf() < 0.4: await get_tree().process_frame
		if not await agrees("round %d" % round_):
			print("        after ", did)
			all_well = false
		slowest = maxf(slowest, longest)
		if round_ % 6 == 5:
			await _again(mods_there, lists, takes)
		longest = 0.0                    # a start may take longer
	check(all_well, "after everything at random, needle, station and music agree")
	check(slowest < 200.0 or OS.has_environment("CI"), "longest picture %.0f ms" % slowest)
	mods_there.clear(); lists.clear(); takes.clear()


## Lines of Auto as the manager writes them: some with a station, some silent, some left out.
func _some_lines() -> Dictionary:
	var out := {}
	for line in ["menu", "before", "battle", "end"]:
		if randf() < 0.8: out[line] = {"playlist": ["ambience", "11111111", "22222222", "", "gone"].pick_random()}
	return {"moments": out}


## The game closed and started again: the radio is where the player left it. A mission's station isn't there any more.
func _again(mods_there: Dictionary, lists: Array, takes: Array) -> void:
	radio.api.set_setting("auto", true)
	mods_there.clear(); lists.clear(); takes.clear()
	menu()
	await wait(0.5)                      # until the radio has seen it
	await until(func() -> bool: return radio.stations.dial().size() == 4)
	await until(func() -> bool: return is_equal_approx(radio.stations.stations["22222222"].dial, read("playlists/22222222.json").dial))     # the files are read about once a second
	await agrees("the other mods are gone")
	var was: Array = [radio.stations.tuned, snappedf(radio.stations.at, 0.01), radio.window.is_open]
	end(); begin()
	await until(func() -> bool: return radio.stations.dial().size() == 4 and radio.tuner._is_ready and radio.tuner._is_known)
	await wait(0.4)
	same([radio.stations.tuned, snappedf(radio.stations.at, 0.01), radio.window.is_open], was, "after a restart everything is as it was left")
	await agrees("and it plays")


## One movement of the hand that takes the radio back from a mission goes on to its end, although the question of who has the radio is settled anew in the middle of it.
func test_turned_away_from_a_mission() -> void:
	await _with_stations()
	battle()
	await wait(0.5)
	radio.window.set_open(true)
	radio.tuner.tune("11111111")
	await wait(0.5)
	var there := another_mod("m")
	var one: RefCounted = there.load_bytes(FileAccess.get_file_as_bytes(tones.path_join(Tone)), {"title": "Night"})
	there.take_over({"title": "The Last Truck", "lists": {"night": [one]}}).play("night")
	await wait(0.3)
	radio._do("let it", false)
	await wait(0.5)
	check(radio.desk.has_music(), "the mission steers")
	check(is_equal_approx(radio.window.tin.needle, radio.window.dial.angle(radio.stations.mission_place())), "the needle shows its place")
	var before: float = radio.stations.at
	await turn(80.0)
	check(not radio.desk.has_music() and radio.stations.at > before + 6.0, "turned by 80 degrees, all of it counts (%.1f, then %.1f)" % [before, radio.stations.at])
	end()


## The player switches Auto off and on while the radio is there.
func test_without_auto() -> void:
	await _with_stations()
	radio.window.set_open(true)
	radio.tuner.tune("auto")
	await agrees("on Auto")
	radio.tuner.use_auto(false)
	await agrees("switched off, the needle stands on the station that played there")
	check(radio.stations.tuned != "auto" and not radio.window.tin.rows().any(func(one: Dictionary) -> bool: return one.id == "auto"), "Auto is gone from the list")
	await turn(-300.0)
	await agrees("turned all the way to the left")
	check(is_equal_approx(radio.window.tin.needle, radio.window.dial.FIRST), "there the band ends")
	radio.tuner.use_auto(true)
	await agrees("switched on again")
	check(radio.window.tin.rows()[0].id == "auto", "Auto is back in the list")
