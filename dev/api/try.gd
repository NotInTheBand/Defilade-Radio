extends SceneTree
## Tries the API and all examples without the game and without loudspeakers.
##   python3 dev/check.py --only api

const SILENT := {"none": []}          # a list without a song: a takeover that only wants silence
var se: Node
var radio_mod: Node
var checks := 0
var failed := 0
var home := OS.get_environment("RADIO_HOME")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var only: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else ""
	for m in get_method_list().map(func(x): return x.name).filter(func(n): return n.begins_with("test_") and (only == "" or n == only)):
		var before := failed
		DirAccess.remove_absolute("user://mod_music/defilade_radio/missions.json")
		se = load("res://se.gd").new()
		root.add_child(se)
		await call(m)
		for line in se.log:
			if "ERROR" in line:
				check(false, line)
		se.queue_free()
		await wait(0.1)
		check(range(AudioServer.bus_count).all(func(i): return not AudioServer.get_bus_name(i).begins_with("Defilade")), "no channel of ours stays")
		print("%s  %s" % ["ok  " if failed == before else "FAIL", m.trim_prefix("test_").replace("_", " ")])
	print("%d checks, %d failed" % [checks, failed])
	quit(1 if failed > 0 else 0)


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("  FAIL: ", what)


func same(is_: Variant, should: Variant, what: String) -> void:
	check(is_ == should, "%s\n    is:     %s\n    should: %s" % [what, is_, should])


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func until(what: Callable, seconds := 4.0) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000
	while not what.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func start_radio() -> void:
	radio_mod = se.start(home + "/mod")


func desk() -> Node:
	return radio_mod.door.desk


func example(name_: String) -> Node:
	return se.start(home + "/examples/" + name_)


# A mod that does nothing by itself, and its radio.
func plain(id := "radio_hello", more := {}) -> RefCounted:
	if not se.mods.has(id) or se.mods[id].instance == null:
		var holder := Node.new()
		se.add_child(holder)
		se.mods[id] = {"dir": home + "/examples/radio_mission" if id != "radio_hello" else home + "/examples/radio_hello", "instance": holder, "manifest": {}, "status": "loaded", "api": se.api_of(id)}
	var ask := {"api": se.mods[id].api, "version": 1}
	ask.merge(more, true)
	emit_to_radio(ask)
	return ask.get("radio")


func emit_to_radio(ask: Dictionary) -> void:
	for e in se.events.duplicate():
		if e[1] == "defilade_radio_connect":
			e[2].call(ask)


# --- Matches with others: each "player" is a mod of its own in one Radio, which hears what the host's story says --------------

# A quiet .wav of so many seconds.
func quiet(seconds: float) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(int(seconds * 8000))
	data.fill(128)
	var b := StreamPeerBuffer.new()
	b.put_data("RIFF".to_ascii_buffer())
	b.put_u32(36 + data.size())
	b.put_data("WAVEfmt ".to_ascii_buffer())
	for number in [16, 0x00010001, 8000, 8000, 0x00080001]:      # one channel, 8,000 samples a second, 8 bits
		b.put_u32(number)
	b.put_data("data".to_ascii_buffer())
	b.put_u32(data.size())
	b.put_data(data)
	return b.data_array


# Songs by their lengths in seconds.
const LONG := {"a": [2.0, 3.0, 2.5, 4.0], "b": [3.5, 2.2], "c": [2.7]}


func player(id: String, slow := 0, without := "") -> RefCounted:
	var r := plain(id)
	var lists := {}
	for name_ in LONG:
		var songs := []
		for i in LONG[name_].size():
			var bytes := quiet(LONG[name_][i])
			var key: String = name_ + str(i)
			songs.append(r.load_bytes(func() -> PackedByteArray:
				OS.delay_msec(slow)
				return PackedByteArray() if key == without else bytes, {"title": key}))
		lists[name_] = {"songs": songs, "shuffle": name_ == "a", "pause": 0.4 if name_ == "b" else 0.0}
	var t: RefCounted = r.take_over({"title": id, "lists": lists})
	r.set_meta("take", t)
	return r


func where(r: RefCounted) -> Array:
	var p: Dictionary = r.get_meta("take").playing()
	return [p.get("title", "silence"), snappedf(p.get("at", 0.0), 0.01)]


# Two of them may change the track a tenth of a second apart, so it may take a moment.
func together(players: Array, what: String) -> void:
	var same_ := func() -> bool:
		var all := players.map(where)
		return all.all(func(w: Array) -> bool: return w[0] == all[0][0] and absf(w[1] - all[0][1]) < 0.35)
	check(await until(same_, 0.6), "%s: %s" % [what, players.map(where)])


# What the host's story said, and when. Whoever comes later gets all of it since the last music that began at once, with `gone`.
var told := []


func tell(players: Array, call_: String, list := "", o := {}) -> void:
	told.append([Time.get_ticks_msec(), call_, list, o])
	for r in players:
		say_to(r, told[-1], -1.0)


func say_to(r: RefCounted, one: Array, gone: float) -> void:
	var o: Dictionary = one[3].duplicate()
	if gone >= 0.0:
		o["gone"] = gone
	var t: RefCounted = r.get_meta("take")
	if one[1] == "play":
		t.play(one[2], o)
	else:
		t.call(one[1], o)


func comes_late(r: RefCounted) -> void:
	for one in told:
		say_to(r, one, (Time.get_ticks_msec() - one[0]) / 1000.0)


func test_online_all_hear_the_same() -> void:
	start_radio()
	told.clear()
	var host := player("host")
	var guest := player("guest")
	await wait(0.6)
	tell([host, guest], "play", "a", {"seed": 11, "fade": 0.2})
	await wait(2.6)
	await together([host, guest], "from the beginning")
	var late := player("late")
	await wait(0.6)
	comes_late(late)
	await wait(0.4)
	await together([host, late], "joined late")
	# Not beside the end of a track: there a tenth of a second between two computers decides, as it does in the Box today.
	check(await until(func() -> bool: return host.get_meta("take").playing().get("at", 9.0) < 0.8 and late.get_meta("take").playing().get("at", 9.0) < 0.8, 9.0), "a track has just begun")
	tell([host, guest, late], "play", "b", {"after": true, "seed": 3})
	await wait(0.2)
	var later := player("later")
	comes_late(later)                        # at once: nothing of it is read yet
	for i in 4:
		await wait(1.3)
		await together([host, guest, late, later], "all four, %d" % i)
	# All four, not only the host: whoever is still in the last hundredths of the song before would skip to another one.
	var has_begun := func(r: RefCounted) -> bool: return r.get_meta("take").playing().get("title", "") == "b0" and r.get_meta("take").playing().at < 1.0
	check(await until(func() -> bool: return [host, guest, late, later].all(has_begun), 9.0), "all four have begun with b0")
	tell([host, guest, late, later], "next", "", {"fade": 0.1})
	await wait(0.6)
	await together([host, guest, late, later], "after a skip")
	var last := player("last", 250)
	comes_late(last)                         # a slow disk: a quarter of a second for each file
	await wait(3.0)
	await together([host, last], "a slow disk")


# What the guide says: one is a song ahead, and `stop` and `play` with a new number bring both together again.
func test_online_together_again() -> void:
	start_radio()
	told.clear()
	var host := player("host")
	var ahead := player("ahead")
	await wait(0.6)
	tell([host, ahead], "play", "a", {"seed": 11, "fade": 0.2})
	await wait(0.6)
	ahead.get_meta("take").next({"fade": 0.0})
	await wait(0.4)
	check(where(host)[0] != where(ahead)[0], "one is a song ahead: %s %s" % [where(host), where(ahead)])
	tell([host, ahead], "stop")
	tell([host, ahead], "play", "a", {"seed": 12, "fade": 0.2})
	await wait(0.6)
	await together([host, ahead], "a new number")


func test_online_yes_and_no() -> void:
	start_radio()
	told.clear()
	var host := player("host")
	await wait(0.4)
	tell([host], "play", "a", {"seed": 5})
	await wait(0.3)
	same([desk().asks(), desk().has_music()], [true, false], "asked, and nothing is heard yet")
	var before := where(host)
	await wait(1.0)
	check(where(host) != before, "the mission's music runs on unheard")
	desk().decide(false)
	await wait(0.5)
	same(desk().has_music(), false, "no: still the player's own")
	desk().decide(true)
	await wait(0.2)
	same(desk().has_music(), true, "a change of mind")
	var expect := player("other")
	comes_late(expect)
	await wait(0.8)
	await together([host, expect], "and it is where it is for the others")


func test_online_one_file_missing() -> void:
	start_radio()
	told.clear()
	var host := player("host")
	var poor := player("poor", 0, "b0")
	await wait(0.6)
	tell([host, poor], "play", "b", {"seed": 1})
	await wait(0.5)
	await wait(4.0)
	tell([host, poor], "play", "c", {"seed": 1})
	await wait(0.4)
	await together([host, poor], "the next music brings them together again")


# Sounds around: the host says number, seed and start, and everybody works out the rest.
func test_online_sounds_around() -> void:
	start_radio()
	var host := plain("host")
	var late := plain("late")
	var sounds := {}
	for r: RefCounted in [host, late]:
		r.listen_from(func() -> Dictionary: return {"at": Vector3.ZERO, "high": 2.0})
		sounds[r] = [0.7, 1.1, 0.9].map(func(seconds: float) -> RefCounted: return r.load_bytes(quiet(seconds)))
	var how := {"seed": 77, "starts": 10.0, "pauses": true, "repeat": true, "shuffle": true, "pause": 0.2, "pause_up_to": 0.6}
	await wait(0.3)
	host.clock(10.0)
	host.play(sounds[host], how)
	var differ := 0
	for i in 240:
		host.clock(10.0 + i * 0.05)
		if i >= 100:
			late.clock(10.0 + i * 0.05)
		if i == 100:
			late.play(sounds[late], how)
		await wait(0.03)
		differ += int(i > 110 and around(host) != around(late))
	check(differ < 13, "whoever comes later hears the same (%d of 129 looks differ)" % differ)


# What plays there now, by its length.
func around(r: RefCounted) -> Array:
	return radio_mod.door.entry(r._n).around.get_children().filter(func(c: Node) -> bool: return c is AudioStreamPlayer or c is AudioStreamPlayer3D).map(func(c: Node) -> Array: return [snappedf(c.stream.get_length(), 0.1), c.playing])


# --- Finding Radio ------------------------------------------------------------------------------------

func test_hello_in_every_order() -> void:
	var hello := example("radio_hello")
	await wait(0.05)
	check(hello.radio == null and "needs Defilade - Radio" in "\n".join(se.log), "without Radio it says so")
	se.keys["radio_hello/hello"].call()
	start_radio()
	check(hello.radio != null, "Radio came later, and is found")
	check(await until(hello.hello.is_ready), "its sound is read")
	same([hello.hello.why(), hello.hello.kind(), snappedf(hello.hello.seconds(), 0.1)], ["", "wav", 1.0], "what it knows of the sound")
	se.keys["radio_hello/hello"].call()
	await wait(0.1)
	check(desk().speaks, "it speaks")
	var old: RefCounted = hello.radio
	var closed := []
	old.closed.connect(func() -> void: closed.append(1))
	se.stop("defilade_radio")
	same(closed.size(), 1, "it hears that Radio is gone")
	same([old.is_open(), old.info(), old.say(hello.hello), old.last_problem(), old.volume("music"), old.has("music")], [false, {}, null, "closed", 0.0, false], "nothing crashes afterwards")
	await wait(0.1)
	same([old.is_open(), old.play(hello.hello), old.take_over({"title": "x"}), old.noises("Hi"), old.load_sound("a.ogg")], [false, null, null, null, null], "also when its parts are deleted")
	old.stop_all()
	old.clock(1.0)
	old.rest(true)
	start_radio()
	check(hello.radio != old and hello.radio.is_open(), "Radio is back, and found again")


func test_who_gets_what() -> void:
	start_radio()
	var first := plain()
	check(first != null and plain() == first, "one for each mod, however often it asks")
	check(plain("other") != first, "another mod has its own")
	for bad in [[{"version": 2}, "radio_too_old"], [{"version": 0}, "wrong_request"], [{"version": "1"}, "wrong_request"], [{"api": null}, "wrong_request"], [{"api": 3}, "wrong_request"], [{"api": se.api_of("radio_hello")}, "wrong_request"], [{"needs": ["films"]}, "radio_too_old"], [{"needs": "music"}, "wrong_request"]]:
		var ask := {"api": se.mods.radio_hello.api, "version": 1}
		ask.merge(bad[0], true)
		emit_to_radio(ask)
		same([ask.radio, ask.why], [null, bad[1]], str(bad[0]))
	for e in se.events:
		if e[1] == "defilade_radio_connect":
			e[2].call(null)
			e[2].call("music")
	same(first.info().version, 1, "info")
	check(first.has("music") and not first.has("films"), "has")


func test_a_mod_that_goes_leaves_nothing() -> void:
	start_radio()
	var mission := example("radio_mission")
	se.in_match = true
	check(await until(desk().asks), "it asks")
	desk().decide(true)
	check(await until(func(): return desk().has_music() and not desk().track.is_empty()), "its music plays")
	se.stop("radio_mission")
	await wait(0.7)
	same([desk().has_music(), desk().hides(), desk().title, radio_mod.door._all.size()], [false, false, "", 0], "all of it has ended")
	# Somebody who lets go of its radio, too.
	var r := plain()
	r.play(r.load_sound("sounds/hello.wav", {"now": true}), {"repeat": true})
	r.rest(true)
	check(desk().rests(), "the player's music waits")
	r = null
	await wait(0.1)
	same([desk().rests(), radio_mod.door._all.size()], [false, 0], "not held any more, so it ends")


# --- Sounds -------------------------------------------------------------------------------------------

func test_files_that_cant_be_played() -> void:
	start_radio()
	var r := plain()
	for bad in ["", "/etc/passwd.ogg", "../radio_mission/music/fight.wav", "C:/x.ogg", "\\\\server\\x.ogg", "//server/x.ogg", "user://x.ogg", "http://x/y.ogg", "sounds\\hello.wav"]:
		same(r.load_sound(bad).why(), "bad_path", bad)
	same(r.load_sound("mod.json").why(), "wrong_kind", "no sound by its name")
	same(r.load_sound("sounds/none.ogg", {"now": true}).why(), "no_file", "a file that isn't there")
	same(r.load_bytes("OggS and then nothing".to_utf8_buffer(), {"now": true}).why(), "damaged", "a damaged one")
	same(r.load_bytes("hello".to_utf8_buffer(), {"now": true}).why(), "wrong_kind", "none at all")
	same([r.load_bytes("text"), r.last_problem()], [null, "wrong_value"], "no bytes")
	var bad: RefCounted = r.load_sound("sounds/none.ogg")
	var early: RefCounted = r.play(bad)
	var over := []
	early.finished.connect(func(): over.append(1))
	check(await until(func(): return over.size() == 1), "what was begun with a sound that can't be read ends")
	same([r.play(bad), r.last_problem()], [null, "no_file"], "and later it says so at once")
	same([r.play(null), r.last_problem(), r.play([]), r.play(3), r.play([null, "x"])], [null, "no_sound", null, null, null], "no sound at all")
	var file := home + "/examples/radio_hello/sounds/hello.wav"
	var there: RefCounted = r.load_bytes(func() -> PackedByteArray: return FileAccess.get_file_as_bytes(file))
	check(await until(there.is_ready), "bytes from a function")
	same(r.check_bytes(FileAccess.get_file_as_bytes(file)).why, "", "check_bytes")
	check(r.check_bytes("x".to_utf8_buffer()).why != "", "check_bytes of nonsense")


func test_wrong_options() -> void:
	start_radio()
	var r := plain()
	var s: RefCounted = r.load_sound("sounds/hello.wav", {"now": true})
	var p: RefCounted = r.play(s, {"loudnes": 1, "loudness": 7, "at": "here", "repeat": "yes", "fade": NAN})
	check(p != null and p.is_playing(), "it plays all the same")
	for text in ["no option \"loudnes\"", "\"loudness\" goes from", "\"at\" has to be a Vector3", "\"repeat\" has to be", "\"fade\" has to be"]:
		check(text in "\n".join(se.log), "the log says: " + text)
	var before: int = se.log.size()
	r.play(s, {"seed": -1, "starts": -1.0, "repeat": 1})
	same(se.log.size(), before, "the usual values may be given")
	r.play(s, 5)
	check("have to be a Dictionary" in "\n".join(se.log), "options that are none")
	for i in 200:
		r.play(s, {"x": 1})
	check(se.log.size() < 40, "the log isn't flooded: %d" % se.log.size())
	same([r.play(s), r.last_problem()], [null, "too_many"], "played in every frame")
	r.stop_all()
	await wait(0.1)
	check(r.play(s) != null, "and after that again")


func test_voices() -> void:
	start_radio()
	var r := plain()
	var s: RefCounted = r.load_sound("sounds/hello.wav", {"from": 0.2, "to": 0.7})
	var over := []
	var one: RefCounted = r.say(s)
	one.finished.connect(func(): over.append("one"))
	check(one.is_playing(), "said before it was read")
	check(await until(func(): return one.at() > 0.05), "and heard once it is")
	check(await until(func(): return desk().speaks, 0.5), "the player's music steps aside")
	var two: RefCounted = r.say(s, {"by": "radio"})
	same(over, ["one"], "a new one ends the one before")
	two.finished.connect(func(): over.append("two"))
	check(await until(func(): return over.size() == 2, 1.5), "it ends by itself, at its cut")
	check(await until(func(): return not desk().speaks), "nobody speaks any more")
	r.clock(0.0)
	var clocked: RefCounted = r.say(s, {"pauses": true})
	await wait(1.0)
	check(clocked.is_playing() and clocked.at() < 0.45, "it waits while the clock stands still")
	for i in 100:
		r.clock(i * 0.02)
		await process_frame
	await wait(0.05)
	check(await until(func(): r.clock(Time.get_ticks_msec() / 1000.0); return not clocked.is_playing(), 2.0), "and ends when it goes on")


func test_noises() -> void:
	start_radio()
	var r := plain()
	r.prepare_noises({"who": "anna", "by": "radio"})
	var line: RefCounted = r.noises("Hold the bridge until dawn.", {"who": "anna", "by": "radio"})
	check(line != null and line.is_ready() and line.seconds() > 0.5, "there at once")
	var p: RefCounted = r.say(line, {"by": "radio"})
	check(p != null and p.is_playing(), "it is said")
	await wait(0.1)
	check(radio_mod.door._all.values()[0].deck.is_noise(), "as noises")
	r.stop_all()
	var silent := PackedByteArray([0xff, 0xfb, 0x90, 0xc0])          # one silent piece of an .mp3
	silent.resize(417)
	var song := PackedByteArray()
	for i in 80:
		song.append_array(silent)
	var other: RefCounted = r.load_bytes(song)
	await until(func(): return not other.is_loading())
	other.set_meta("noises", true)
	r.say(other)
	await wait(0.1)
	check(other.is_ready() and not radio_mod.door._all.values()[0].deck.is_noise(), "a recording never passes for noises")
	same(r.noise_times("abc").size(), 3, "one time for each letter")
	same([r.noises("..."), r.last_problem()], [null, "nothing_to_say"], "a text without a letter")
	var voices: Dictionary = r.noise_voices({"anna": {}, "ben": {"kind": "robot"}, "carl": {}})
	check(voices.ben.kind == "robot" and voices.anna != voices.carl, "voices for several: %s" % voices)


func test_places() -> void:
	start_radio()
	var camera := Camera3D.new()
	se.add_child(camera)
	camera.make_current()
	var there := example("radio_places")
	se.in_match = true
	var around: Node = radio_mod.door._all.values()[0].around
	check(await until(func(): return around.heard().size() == 3), "rain, siren and guns are heard: %s" % [around.heard()])
	var r: RefCounted = there.radio
	var far: RefCounted = r.play(there.siren, {"at": Vector3(5000, 0, 0), "repeat": true, "reach": 100.0})
	await wait(0.2)
	check(far.is_playing() and around.heard().size() <= 3, "too far away to be heard, but it goes on")
	far.move_to(Vector3(10, 0, 0))
	check(await until(func(): return around.heard().size() >= 3), "it came here")
	far.set_loudness(0.0)
	await wait(0.1)
	check(far.is_playing(), "silent, and goes on")
	far.stop(0.2)
	check(await until(func(): return not far.is_playing(), 1.0), "stopped, softly")
	se.in_match = false
	await wait(2.3)
	same(around.names(), [], "the battle is over")


func test_volumes() -> void:
	start_radio()
	var r := plain()
	var heard := []
	r.volume_changed.connect(func(): heard.append(r.volume("music")))
	radio_mod.door.channels.use({"music": 30})
	same(heard, [0.3], "the player's volume")
	desk().set_volumes({"voices": 50, "sounds": 0, "film": 3})
	same([r.volume("voices"), r.volume("noises"), r.volume("sounds"), r.volume("signals"), r.volume("music")], [0.5, 0.3, 0.0, 0.0, 0.3], "three of the player's for five kinds")
	r.volume("music")
	same([r.volume("film"), r.last_problem()], [0.0, "wrong_value"], "one that doesn't exist")
	check(r.chime("done") and not r.chime("bell"), "chimes")


# --- The radio ----------------------------------------------------------------------------------------

func test_yes_no_and_back() -> void:
	start_radio()
	var m := example("radio_mission")
	se.in_match = true
	check(await until(desk().asks), "a question for the player")
	same([desk().title, desk().wants(), desk().has_music(), m.music.answer()], ["The Long Night", ["music", "hide"], false, "asking"], "what it says")
	check(await until(func(): return not m.music.playing().is_empty()), "its music goes on already")
	same(m.music.is_heard(), false, "but isn't heard")
	var bus := AudioServer.get_bus_index("DefiladeRadioMod1")
	check(AudioServer.is_bus_mute(bus), "its channel is silent")
	var said := []
	m.music.changed.connect(func(): said.append(m.music.answer()))
	desk().decide(true)
	same([said, desk().has_music(), desk().hides()], [["yes"], true, true], "one yes for everything")
	await wait(0.2)
	check(not AudioServer.is_bus_mute(bus), "its channel is open")
	desk().show_again()
	same([desk().has_music(), desk().hides(), m.music.hides_widget()], [true, false, false], "the player brings the hidden radio back, the music goes on")
	desk().decide(true)
	m.fight_begins()
	check(await until(func(): return m.music.playing().get("list") == "fight"), "the music follows the mission")
	same([desk().track.title, m.music.playing().song], ["fight", 0], "what the widget shows")
	desk().take_back()
	same([m.music.answer(), desk().has_music(), desk().hides(), desk().can_give()], ["no", false, false, true], "the player takes the radio back")
	await wait(1.2)
	check(AudioServer.is_bus_mute(bus) and not m.music.playing().is_empty(), "it goes on without being heard")
	desk().give_again()
	check(m.music.is_heard(), "and gives it again")
	m.music.widget("locked")
	check(desk().is_locked, "locked")
	m.music.lend()
	same([desk().has_music(), desk().is_locked, m.music.answer()], [false, false, "yes"], "the player's radio for a while")
	m.music.lend(false)
	check(desk().has_music(), "back")
	se.in_match = false
	await wait(0.1)
	same([m.music, desk().title, desk().has_music(), desk().hides()], [null, "", false, false], "over")


func test_for_every_mission() -> void:
	start_radio()
	var r := plain()
	var t: RefCounted = r.take_over({"title": "One", "lists": SILENT, "hide_widget": true})
	desk().decide(false)
	t = r.take_over({"title": "One b", "lists": SILENT})
	same([desk().asks(), t.answer()], [true, "asking"], "an answer is for one mission")
	desk().decide(false, true)
	t = r.take_over({"title": "Two", "lists": SILENT})
	same([desk().asks(), t.answer(), desk().rule], [false, "no", "never"], "unless it is for all")
	se.stop("defilade_radio")
	await wait(0.1)
	start_radio()
	r = plain()
	t = r.take_over({"title": "One", "lists": SILENT})
	same(t.answer(), "no", "also after a restart")
	same([t.reply(true), t.answer(), desk().rule], [false, "no", "never"], "a mod can't get around it")
	desk().rule = "ask"
	var two: RefCounted = r.take_over({"title": "Two", "lists": SILENT})
	same([t.answer(), two.answer()], ["over", "asking"], "a new one ends the one before, and is asked about")
	desk().rule = "always"
	same([two.answer(), r.take_over({"title": "Four", "lists": SILENT}).answer()], ["yes", "yes"], "always")
	same([r.take_over({}), r.last_problem()], [null, "wrong_request"], "without a title")
	same([r.take_over({"title": "x", "music": false}), r.last_problem()], [null, "wrong_request"], "wants nothing")
	for wrong in [{"title": "x"}, {"title": "x", "list": {"a": ["music/fight.wav"]}}, {"title": "x", "lists": {}}, {"title": "x", "lists": "a"}, {"title": "x", "lists": {"a": ["music/none.ogg"], "b": "music/fight.wav", "c": []}}, {"title": "x", "lists": {"a": ["../x.ogg"]}}]:
		same([r.take_over(wrong), r.last_problem(), desk().asks()], [null, "wrong_request", false], "nothing that could be heard, so nobody is asked: %s" % wrong)


func test_question_in_the_mods_own_window() -> void:
	start_radio()
	var r := plain()
	var t: RefCounted = r.take_over({"title": "Briefing", "lists": SILENT, "own_question": true})
	same([t.answer(), desk().asks(), desk().has_music()], ["asking", false, false], "Radio doesn't ask as well, and no answer is no")
	var other: RefCounted = plain("other").take_over({"title": "Other", "lists": SILENT})
	same([t.reply(true), t.answer(), desk().rule], [true, "yes", "ask"], "answered there")
	check(other == null or not other.reply(true), "not by one that waits")
	desk().take_back()
	same(t.answer(), "no", "and taken back")
	same([t.reply(true), t.answer()], [false, "no"], "which the mod can't undo")


func test_gone_and_here_again() -> void:
	var heard := []
	se.events.append(["x", "defilade_radio_here", func(about): heard.append(["here", about.version])])
	se.events.append(["x", "defilade_radio_gone", func(about): heard.append(["gone", about.version])])
	start_radio()
	se.stop("defilade_radio")
	await wait(0.1)
	start_radio()
	same(heard, [["here", 1], ["gone", 1], ["here", 1]], "said each time, once")


# A mission whose page with the question is open goes before a mod that Radio is asking about.
func test_own_question_goes_first() -> void:
	start_radio()
	var of_first := plain("first")
	var first := of_first.take_over({"title": "First", "lists": {"a": ["music/fight.wav"]}}) as RefCounted
	same([first.answer(), desk().asks(), desk().title], ["asking", true, "First"], "Radio asks about the first one")
	var of_page := plain("page")
	var page := of_page.take_over({"title": "Page", "own_question": true, "lists": {"a": ["music/fight.wav"]}}) as RefCounted
	same([page.answer(), first.answer(), desk().asks(), desk().title], ["asking", "waiting", false, "Page"], "the page that is open goes first")
	var of_second := plain("second")
	var second := of_second.take_over({"title": "Second", "own_question": true, "lists": {"a": ["music/fight.wav"]}}) as RefCounted
	same([page.answer(), second.answer()], ["asking", "waiting"], "but not before another page")
	check(page.reply(true), "yes")
	same([page.answer(), first.answer(), desk().asks()], ["yes", "waiting", false], "nobody is asked meanwhile")
	var of_late := plain("late")
	var late := of_late.take_over({"title": "Late", "own_question": true, "lists": {"a": ["music/fight.wav"]}}) as RefCounted
	same([page.answer(), late.answer()], ["yes", "waiting"], "whoever has a yes keeps the radio")
	page.end()
	same([first.answer(), desk().asks(), desk().title], ["asking", true, "First"], "then the first one is asked about again")


func test_two_mods_want_it() -> void:
	start_radio()
	var a: RefCounted = plain("a").take_over({"title": "A", "lists": SILENT})
	var other := plain("b")
	var b: RefCounted = other.take_over({"title": "B", "lists": SILENT})
	same([a.answer(), b.answer()], ["closed" if a == null else a.answer(), "asking"], "a let go of its radio at once") if radio_mod.door._all.size() == 1 else null
	var first := plain("c")
	var c: RefCounted = first.take_over({"title": "C", "lists": SILENT})
	await wait(0.1)
	same([b.answer(), c.answer(), desk().title], ["asking", "waiting", "B"], "one after the other")
	desk().decide(true)
	b.end()
	same([c.answer(), desk().title], ["asking", "C"], "then it is the next one's turn")


func test_steering() -> void:
	start_radio()
	var r := plain("m")
	desk().rule = "always"
	var t: RefCounted = r.take_over({"title": "T", "lists": {"two": {"songs": ["music/quiet_1.wav", "music/quiet_2.wav"]}, "one": ["music/fight.wav"], "gone": ["music/none.wav"], "odd": 3}})
	check("list \"odd\"" in "\n".join(se.log), "a list that is none")
	check(await until(func(): return t._songs.two.all(func(s): return s.is_ready())), "read")
	var songs := []
	t.song_changed.connect(func(): songs.append([t.playing().get("list", ""), t.playing().get("song", -1)]))
	check(t.play("two"), "play")
	check(await until(func(): return songs == [["two", 0]]), "the first")
	t.next({"fade": 0.0})
	t.play("one", {"after": true, "back": true})
	check(await until(func(): return songs.size() == 3, 5.0), "%s" % [songs])
	same(songs, [["two", 0], ["two", 1], ["one", 0]], "next, then the other one at the end of the track")
	check(await until(func(): return songs.size() == 4, 6.0), "and back")
	same(songs[-1][0], "two", "to where it was")
	t.stop({"fade": 0.0})
	check(await until(func(): return t.playing().is_empty()), "silence")
	check(desk().has_music(), "which is still the mission's")
	same([t.play("three"), r.last_problem()], [false, "wrong_value"], "a list that doesn't exist")
	same([t.widget("hidden"), r.last_problem()], [false, "wrong_value"], "hiding without having asked for it")
	t.play("two", {"gone": 4.0, "seed": 1})
	check(await until(func(): return not t.playing().is_empty()), "somebody who comes later")
	same([t.playing().song, int(t.playing().at)], [1, 1], "begins where the others are")
	check(t.play("gone"), "a list of which nothing can be read")
	await wait(0.3)
	same(t.playing(), {}, "is silence")
	t.end()
	same([t.play("two"), r.last_problem(), t.answer()], [false, "over", "over"], "after its end")


func test_long_lists_begin_at_once() -> void:
	start_radio()
	var r := plain("m")
	desk().rule = "always"
	var slow := func(file: String) -> Callable: return func() -> PackedByteArray:
		OS.delay_msec(400)
		return FileAccess.get_file_as_bytes(file)
	var home_of: String = r._folder()
	var songs := []
	for i in 6:
		songs.append(r.load_bytes(slow.call(home_of + "/music/fight.wav"), {"seconds": 2.0 if i < 5 else 3.0}))
	var t: RefCounted = r.take_over({"title": "Long", "lists": {"long": songs}})
	same(songs[5].seconds(), 3.0, "what the mod said counts until it is read")
	t.play("long", {"fade": 0.0})
	check(await until(func(): return songs[0].is_ready()), "the first is there")
	await wait(0.1)
	check(songs[5].is_loading() and t.playing().get("song", -1) == 0 and t.playing().at < 0.5, "and plays from its beginning, the others aren't read yet: %s" % [t.playing()])


func test_joining_late_goes_through_all() -> void:
	start_radio()
	var r := plain("m")
	desk().rule = "always"
	var home_of: String = r._folder()
	var slow: RefCounted = r.load_bytes(func() -> PackedByteArray:
		OS.delay_msec(500)
		return FileAccess.get_file_as_bytes(home_of + "/music/fight.wav"))
	var t: RefCounted = r.take_over({"title": "Late", "lists": {"a": ["music/quiet_1.wav", "music/quiet_2.wav"], "b": [slow]}})
	t.play("a", {"gone": 1.0, "seed": 1})
	t.play("b", {"gone": 0.5, "back": true})
	await wait(0.2)
	same(t.playing(), {}, "it waits for both")
	check(await until(func(): return t.playing().get("list", "") == "b"), "the second one plays")
	check(await until(func(): return t.playing().get("list", "") == "a", 8.0), "and then what it was put in front of")


func test_lending() -> void:
	start_radio()
	var r := plain("m")
	desk().rule = "always"
	var t: RefCounted = r.take_over({"title": "L", "lists": {"two": {"songs": ["music/quiet_1.wav", "music/quiet_2.wav"], "pause": 1.0}, "one": ["music/fight.wav"]}})
	check(t.by_setting(), "the setting said yes")
	t.play("two")
	check(await until(func(): return t.playing().get("song", -1) == 0), "the first")
	t.lend(true, {"after": true})
	check(t.is_heard(), "not before the end of the song")
	check(await until(func(): return not t.is_heard(), 6.0), "then the player's radio")
	var now: Dictionary = t.playing(true)
	check(t.playing().is_empty() and now.rests > 0.0 and now.place == 1, "a pause isn't the end: %s" % [now])
	t.play("one", {"back": true})
	check(await until(func(): return t.is_heard()), "one piece is heard")
	check(await until(func(): return not t.is_heard(), 6.0), "and then the player's radio again")
	same(t.playing(true).get("list", ""), "two", "while the list goes on unheard")
	t.play("one", {"back": true})
	await until(func(): return t.is_heard())
	t.lend(false)
	check(await until(func(): return t.playing(true).get("list", "") == "two", 6.0) and t.is_heard(), "whoever comes back in between stays")


func test_same_piece_in_between() -> void:
	start_radio()
	var r := plain("m")
	desk().rule = "always"
	var t: RefCounted = r.take_over({"title": "L", "lists": {"one": ["music/fight.wav"], "same": ["music/fight.wav"]}})
	for name: String in ["one", "same"]:
		t.play("one", {"fade": 0.0})
		await until(func(): return t.playing(true).get("at", 0.0) > 0.5, 6.0)
		t.lend()
		t.play(name, {"back": true, "fade": 0.0})
		await wait(0.1)
		check(t.is_heard() and t.playing(true).at < 0.4, "a piece in between begins at its beginning, also if it lies below (%s)" % name)
	t.end()


func test_coming_late_while_it_is_lent() -> void:
	start_radio()
	var r := plain("m")
	desk().rule = "always"
	for one in [[0.5, true], [30.0, false]]:
		var t: RefCounted = r.take_over({"title": "L", "lists": {"one": ["music/fight.wav"]}})
		t.play("one", {"gone": 60.0})
		t.lend()
		t.play("one", {"gone": one[0], "back": true})
		await until(func(): return not t.playing().is_empty())
		await wait(0.1)
		same(t.is_heard(), one[1], "the piece in between began %s s ago" % one[0])
		t.end()


func test_near_end_while_reading() -> void:
	start_radio()
	var r := plain("m")
	desk().rule = "always"
	var bytes := FileAccess.get_file_as_bytes(se.mods.m.dir + "/music/fight.wav")
	var long: float = r.check_bytes(bytes).seconds
	var slow := func() -> PackedByteArray:
		OS.delay_msec(900)     # longer than what is left to play
		return bytes
	var t: RefCounted = r.take_over({"title": "T", "lists": {"a": [r.load_bytes(slow, {"seconds": long}), r.load_bytes(slow, {"seconds": long})]}})
	t.play("a")
	# Its time goes on while it is read, so a slow PC needs more than one second before the end
	check(t.near_end(1, 3.0), "the song is known, although it is still being read")
	await until(func(): return not t._songs.a[1].is_loading())
	await wait(0.1)
	check(t.playing().get("place") == 1 and t.playing().at > long - 3.1, "it plays near its end: %s" % [t.playing()])


func test_changing_what_plays() -> void:
	start_radio()
	var r := plain("m")
	desk().rule = "always"
	var t: RefCounted = r.take_over({"title": "Editor", "lists": {"a": ["music/quiet_1.wav", "music/fight.wav"]}})
	t.play("a")
	check(await until(func(): return t.playing().get("at", 0.0) > 0.4), "plays")
	check(t.playing().since > 0.35, "since %s" % t.playing())
	check(t.change_list("a", {"songs": ["music/quiet_1.wav"], "loudness": 0.5}) and t.change_list("b", ["music/fight.wav"]), "changed")
	same([t.playing().get("song"), t.change_list("a", 4)], [0, false], "goes on")
	check(await until(func(): return t.play("b") and t.playing().get("list") == "b"), "a new one")
	t.near_end(0, 1.0)
	check(t.playing().at > 2.5, "near its end")
	t.set_loudness(0.2)
	r.close()
	same([r.is_open(), t.answer(), radio_mod.door._all.size(), desk().title], [false, "over", 0, ""], "closed by the mod")


func test_pause_and_ear() -> void:
	start_radio()
	var r := plain()
	var s: RefCounted = r.load_sound("sounds/hello.wav", {"now": true})
	var p: RefCounted = r.say(s, {"pauses": true})
	var free_: RefCounted = r.play(s)
	paused = true
	se.process_mode = Node.PROCESS_MODE_ALWAYS
	await wait(1.4)
	same([p.is_playing(), free_.is_playing()], [true, false], "one waits in the game's pause, the other doesn't")
	paused = false
	check(await until(func(): return not p.is_playing(), 1.5), "and goes on")
	r.listen_from(func(): return {"at": Vector3(1000, 0, 0), "high": 0.0})
	p = r.play(s, {"at": Vector3(1000, 0, 0), "repeat": true})
	check(await until(p.is_heard), "heard from there")
	r.listen_from(func(): return null)
	check(await until(func(): return not p.is_heard()), "and from nowhere")
	var fast: RefCounted = r.play(s, {"speed": 1.25, "repeat": true})
	check(await until(fast.is_heard) and radio_mod.door.find_children("*", "AudioStreamPlayer", true, false).any(func(a): return a.pitch_scale == 1.25), "a little faster")
	fast.stop()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var players := func(): return radio_mod.door.find_children("*", "AudioStreamPlayer3D", true, false).filter(func(a): return a.playing)
	r.listen_from(func(): return {"at": Vector3(990, 0, 0), "high": 0.0, "side": true, "wide": 10.0})
	check(await until(func(): return p.is_heard() and players.call().size() == 1 and players.call()[0].position.x > 9.0), "to the right, although the camera is far away")
	r.listen_from()
	check(await until(func(): return not p.is_heard()), "the camera counts again")
	camera.free()


func test_station_without_a_script() -> void:
	example("radio_station")
	start_radio()
	same(desk().lists.size(), 1, "it is in the radio")
	var list: Dictionary = desk().lists[0]
	same([list.name, list.mod, list.dial, list.mission, list.shuffle, list.songs[0].title, list.songs[1].title], ["Example station", "radio_station", 71.5, "", false, "The first one", "second"], "what it says")
	await wait(0.3)
	same(desk().lists[0].songs[0].seconds, 0.0, "nothing is read before somebody listens")
	check(await until(func(): return desk().stream_of(list.id, 1) != null), "its song can be played")
	check(desk().lists[0].songs[1].seconds > 0.0, "and then says how long it is")
	se.stop("radio_station")
	same([desk().lists, radio_mod.door._all.size()], [[], 0], "gone with its mod")
	example("radio_station")
	same(desk().lists.size(), 1, "and back")


func test_station_files_with_mistakes() -> void:
	start_radio()
	var dir := OS.get_user_data_dir() + "/made"
	DirAccess.make_dir_recursive_absolute(dir)
	var wrong := {"{": "line 1", "[]": "has to begin", "{\"name\": \"x\"}": "has to begin", "{\"format\": 9}": "newer", "{\"format\": 1, \"name\": \"x\"}": "at least one song", "": "line",
		"{\"format\": 1, \"name\": \"x\", \"songs\": [\"../a.ogg\", {\"file\": 3}, 4], \"volume\": 2}": "no option \"volume\"", "[".repeat(300000): "larger than"}
	for text in wrong:
		FileAccess.open(dir + "/radio_station.json", FileAccess.WRITE).store_string(text)
		se.log.clear()
		se.mods["made"] = {"dir": dir, "instance": null, "manifest": {}, "status": "loaded"}
		se.mods_changed.emit()
		check(wrong[text] in "\n".join(se.log), "%s says %s: %s" % [text.left(60), wrong[text], se.log])
		var lines: int = se.log.size()
		se.mods_changed.emit()
		same(se.log.size(), lines, "said once")
		se.mods.erase("made")
		se.mods_changed.emit()
	same(radio_mod.door._all, {}, "nothing stays")


func test_station_with_a_song_missing() -> void:
	start_radio()
	var dir := OS.get_user_data_dir() + "/made"
	DirAccess.make_dir_recursive_absolute(dir + "/songs")
	FileAccess.open(dir + "/songs/there.wav", FileAccess.WRITE).store_string("x")
	FileAccess.open(dir + "/radio_station.json", FileAccess.WRITE).store_string('{"format": 1, "name": "x", "songs": ["songs/there.wav", "songs/forgotten.ogg", "../out.ogg"]}')
	se.log.clear()
	se.mods["made"] = {"dir": dir, "instance": null, "manifest": {}, "status": "loaded"}
	se.mods_changed.emit()
	var said := "\n".join(se.log)
	check("radio_station.json: songs/forgotten.ogg isn't there." in said, "named at the start: %s" % said)
	check(not "there.wav" in said and not "out.ogg isn't there" in said, "and only that one: %s" % said)
	same(desk().lists.size(), 1, "the station is there all the same")


# Godot refuses a wrong kind before our code runs if the call names a type. Then nobody would hear why.
func test_a_wrong_kind_is_named() -> void:
	start_radio()
	var r := plain("m")
	var t: RefCounted = r.take_over({"title": "T", "own_question": true, "lists": {"a": ["music/fight.wav"]}})
	var rain: RefCounted = r.play(r.load_sound("music/fight.wav"), {"repeat": true, "at": Vector3.ZERO})
	var odd := [null, [1], Vector2.ONE, RefCounted.new()]
	var n := 0
	for call_ in [[r, "has"], [r, "volume"], [r, "load_sound"], [r, "load_bytes"], [r, "check_bytes"], [r, "say"], [r, "play"], [r, "chime"], [r, "clock"], [r, "listen_from"], [r, "stop_all"], [r, "noises"], [r, "noise_times"], [r, "noise_voices"],
			[r, "add_station"], [r, "rest"], [r, "make_room"], [t, "reply"], [t, "play"], [t, "set_loudness"], [t, "lend"], [t, "widget"], [t, "change_list"], [t, "near_end"], [rain, "move_to"], [rain, "set_loudness"]]:
		for value in odd:
			if call_[1] == "make_room" and value is Array:
				continue
			radio_mod.door._lines.clear()
			se.log.clear()
			r.chime("ask")
			call_[0].callv(call_[1], [value, []] if call_[1] == "change_list" else [value])
			n += 1
			check(r.last_problem() != "" and se.log.size() == 1 and call_[1] in se.log[0], "%s(%s): %s, %s" % [call_[1], value, r.last_problem(), se.log])
	same([r.has("music"), r.has(&"music"), r.has("musik"), r.volume(&"music") > 0.0, t.reply(true), t.play(&"a"), rain.is_playing()], [true, true, false, true, true, true, true], "the right kinds go on (%d wrong ones)" % n)
	r.load_sound("music/fight.wav")
	same(r.last_problem(), "", "and a good call empties it")


func test_a_refused_connection_is_named() -> void:
	start_radio()
	var its_api: RefCounted = se.api_of("m")
	se.mods["m"] = {"dir": home + "/examples/radio_mission", "instance": null, "manifest": {}, "status": "loaded", "api": its_api}
	for wrong in [[{"version": 1}, "\"api\" has to be"], [{"api": its_api}, "\"version\" has to be"], [{"api": its_api, "version": "1"}, "\"version\" has to be"], [{"api": its_api, "version": 0}, "\"version\" has to be"],
			[{"api": its_api, "version": 2}, "asks for version 2"], [{"api": its_api, "version": 1, "needs": "music"}, "has to be an Array"], [{"api": its_api, "version": 1, "needs": ["musik"]}, "names \"musik\""], [{"api": its_api, "version": 1, "needs": [null]}, "names \"<null>\""]]:
		se.log.clear()
		its_api.emit("defilade_radio_connect", wrong[0])
		check(wrong[0].why != "" and wrong[0].radio == null and se.log.size() == 1 and wrong[1] in se.log[0], "%s: %s" % [wrong[1], se.log])
	var good := {"api": its_api, "version": 1, "needs": ["music"]}
	se.log.clear()
	its_api.emit("defilade_radio_connect", good)
	same([good.why, good.radio != null, se.log.size()], ["", true, 0], "a good one says nothing")


func test_station_by_code() -> void:
	start_radio()
	var r := plain("m")
	var s: RefCounted = r.add_station({"name": "Bad\u202e[b]\nname" + "x".repeat(200), "mission": "The Long Night", "dial": 54.3, "songs": ["music/fight.wav", {"file": "music/quiet_1.wav", "title": "Low sun"}]})
	var list: Dictionary = desk().lists[0]
	same([list.name.length(), list.mission, list.dial, list.songs[1].title], [100, "The Long Night", 54.5, "Low sun"], "a long name is cut")
	check(not "\n" in list.name and not "\u202e" in list.name, "and harmless")
	s.remove()
	same([desk().lists.size(), s.is_there()], [0, false], "gone")
	same([r.add_station({"name": "x"}), r.last_problem()], [null, "wrong_request"], "without songs")


# --- Careless and hostile mods ------------------------------------------------------------------------

# With LOUD=<folder> of sounds that say they are far louder than a sound can be. They aren't in the repository.
func test_loud_files() -> void:
	start_radio()
	var folder := OS.get_environment("LOUD")
	if folder == "":
		check(true, "")
		return
	var cap := AudioEffectCapture.new()
	cap.buffer_length = 3.0
	AudioServer.add_bus_effect(0, cap)
	var r := plain()
	desk().set_volumes({"sounds": 10.0, "voices": 10.0})
	for f in ["up10.ogg", "up60.mp3", "up1000.ogg"]:
		for how in ["play", "say"]:
			var s: RefCounted = r.load_bytes(FileAccess.get_file_as_bytes(folder.path_join(f)))
			await until(func(): return not s.is_loading())
			cap.clear_buffer()
			r.call(how, s)
			await wait(0.6)
			var most := 0.0
			for v in cap.get_buffer(cap.get_frames_available()):
				most = maxf(most, absf(v.x)) if is_finite(v.x) else INF
			check(most <= 0.15, "%s with %s at a tenth of the volume is at most %.3f loud" % [how, f, most])
			r.stop_all()
			await wait(0.4)
	AudioServer.remove_bus_effect(0, 0)


func test_a_no_is_a_no() -> void:
	start_radio()
	var r := plain()
	r.take_over({"title": "Nag", "lists": SILENT})
	desk().decide(false)
	var t: RefCounted = r.take_over({"title": "Nag", "lists": SILENT})
	same([desk().asks(), t.answer(), desk().can_give()], [false, "no", true], "not asked again, but the player can still give it")
	for i in 5:
		t = r.take_over({"title": "Nag %d" % i, "lists": SILENT})
		if desk().asks():
			desk().decide(false)
	r.take_over({"title": "Another", "lists": SILENT})
	check(not desk().asks(), "also not under ever new names")
	plain("other").take_over({"title": "Other", "lists": SILENT})
	var kept := plain("third")
	t = kept.take_over({"title": "Third", "lists": SILENT})
	if desk().title == "Other":
		desk().decide(false)
	same([desk().asks(), desk().title, t.answer()], [true, "Third", "asking"], "who got a no doesn't keep others waiting")


func test_rest_for_ever() -> void:
	start_radio()
	var r := plain()
	for i in 3:
		r.rest(true)
		same(desk().rests(), i == 0, "rest in every frame")
		desk().take_back()
	r.rest(false)
	r.rest(true)
	check(desk().rests(), "a new wish counts")


class Reader extends RefCounted:
	func read() -> PackedByteArray:
		OS.delay_msec(400)
		return PackedByteArray([1, 2, 3])


func test_make_room() -> void:
	start_radio()
	var r := plain()
	r.make_room(true)
	check(desk().hides() and not desk().has_music(), "out of the way, and nothing else")
	desk().show_again()
	check(not desk().hides(), "the player brings it back")
	same([r.make_room([Rect2(10, 10, 50, 20), Rect2(), 3]), desk().room(), desk().hides()], [true, [Rect2(10, 10, 50, 20)], false], "only some places")
	same([r.make_room("all"), r.last_problem()], [false, "wrong_value"], "nonsense")
	r.make_room(true)
	same([desk().room(), desk().kept_free()], [true, []], "all of it")
	r.close()
	same(desk().room(), [], "over")
	check(not desk().hides(), "and nobody forgets it")


func test_slow_reader() -> void:
	start_radio()
	var r := plain()
	var other := plain("other")
	var reader := Reader.new()
	var slow: RefCounted = r.load_bytes(reader.read)
	await wait(0.05)
	var quick: RefCounted = other.load_sound("music/orders.wav")
	check(await until(quick.is_ready, 0.3) and slow.is_loading(), "a slow one holds up only itself")
	var n: int = r._n
	r.close()
	check(not radio_mod.door.loader._jobs.has(n), "nothing of a closed mod runs on")


func test_many_loads() -> void:
	start_radio()
	var r := plain()
	var all := []
	var t := Time.get_ticks_msec()
	for i in 5000:
		all.append(r.load_sound("sounds/hello.wav"))
	check(Time.get_ticks_msec() - t < 1500, "5,000 loads in one picture took %d ms" % (Time.get_ticks_msec() - t))


# --- The list of names --------------------------------------------------------------------------------

# docs/api.json is what the guides are made from, so it has to say the same as the code.
func test_list_of_names() -> void:
	var list: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(home + "/docs/api.json"))
	var radio: GDScript = load(home + "/mod/api/radio.gd")
	var takeover: GDScript = load(home + "/mod/api/takeover.gd")
	var door: GDScript = load(home + "/mod/api/door.gd")
	same([list.version, list.minor, list.parts], [float(door.VERSION), float(door.MINOR), door.PARTS], "version and parts")
	for object in list.objects:
		var script: GDScript = load(home + "/mod/api/" + object.file)
		var there := script.get_script_method_list().filter(func(m): return not m.name.begins_with("_") and not m.name.begins_with("@")).map(func(m): return [m.name, m.args.map(func(a): return a.name), m.default_args.size()])
		var said: Array = object.calls.map(func(c): return _parts_of(c.call))
		if object.name == "radio":            # an empty Callable has no way to be written
			said = said.map(func(c): return [c[0], c[1], 1] if c[0] == "listen_from" else c)
			there = there.map(func(c): return [c[0], c[1], 0] if c[0] in ["take_over"] else c)
		there.sort()
		said.sort()
		same(said, there, "the calls of " + object.name)
		same(object.signals.map(func(s): return s[0]), script.get_script_signal_list().map(func(s): return s.name), "its signals")
	var options := {"load_sound": radio.CLIP, "load_bytes": radio.CLIP, "say": radio.SAY, "play": radio.PLAY, "noises": radio.NOISES, "prepare_noises": radio.NOISES, "take_over": radio.TAKE, "add_station": radio.STATION}
	var of_takeover := {"play": takeover.PLAY, "next": takeover.HOW, "stop": takeover.HOW, "set_loudness": takeover.HOW, "lend": takeover.LEND}
	for object in list.objects:
		var known: Dictionary = options if object.name == "radio" else (of_takeover if object.name == "takeover" else {})
		for c in object.calls:
			var name_: String = _parts_of(c.call)[0]
			_same_options(c.get("options", []), known.get(name_, {}), "%s.%s" % [object.name, name_])
	_same_options(list.list_of_songs.options, takeover.LIST, "a list of songs")
	var codes: Array = list.codes.map(func(c): return c[0])
	for file in ["radio", "door", "loader", "stations", "takeover"]:
		for found in RegEx.create_from_string("(?:_wrong\\(.*, |why = |return |_problem = )\"([a-z]+(?:_[a-z]+)*)\"\\)?\\n").search_all(FileAccess.get_file_as_string(home + "/mod/api/%s.gd" % file)):
			check(found.get_string(1) in codes or found.get_string(1) in ["waiting"], "the code %s is explained" % found.get_string(1))


func _parts_of(text: String) -> Array:
	var args := Array(text.get_slice("(", 1).trim_suffix(")").split(", ", false))
	return [text.get_slice("(", 0), args.map(func(a): return a.get_slice(" =", 0)), args.filter(func(a): return "=" in a).size()]


func _same_options(said: Array, known: Dictionary, where: String) -> void:
	for o in said:
		if known.has(o.name):
			var kind: Array = known[o.name]
			var is_: Array = [o.kind, o.usual] + ([o.from, o.to] if o.has("from") else []) + ([o.one_of] if o.has("one_of") else [])
			same(is_, kind, "%s, %s" % [where, o.name])
		else:
			check(o.name in ["lists", "songs"], "%s has no option %s" % [where, o.name])
	for name_ in known:
		check(said.any(func(o): return o.name == name_), "%s: %s isn't in the list" % [where, name_])


# Whatever stands in the guides as code has to be code.
func test_code_in_the_guides() -> void:
	start_radio()
	var whole := 0
	var parts := 0
	for file in ["quick-start.md", "for-ai.md", "api.md"]:
		var text := FileAccess.get_file_as_string(home + "/docs/" + file).replace("\r", "")     # Git on Windows writes other line ends
		for found in RegEx.create_from_string("(?s)```(gdscript|json)\\n(.*?)\\n```").search_all(text):
			var code := found.get_string(2)
			if found.get_string(1) == "json":
				check(JSON.parse_string(code) is Dictionary, "%s: %s" % [file, code.left(60)])
				continue
			var script := GDScript.new()
			script.source_code = code if code.begins_with("extends") else "extends Node\nvar radio\nfunc x():\n\t" + code.replace("\n", "\n\t")
			check(script.reload() == OK, "%s: %s" % [file, code.left(60)])
			if code.begins_with("extends"):
				whole += 1
				var id := "made_%d" % whole
				var mod: Node = script.new()
				se.mods[id] = {"dir": home + "/examples/radio_hello", "instance": mod, "manifest": {}, "status": "loaded", "api": se.api_of(id)}
				se.add_child(mod)
				mod._mod_init(se.mods[id].api)
				check(mod.radio != null, "%s: the mod finds Radio" % file)
				mod._mod_unload()
				check(mod.radio.is_open() == false, "and lets go of it")
			else:
				parts += 1
				var holder: Node = script.new()
				holder.radio = plain("m")
				holder.x()
				holder.free()
	check(whole >= 4 and parts >= 3, "%d whole mods and %d parts were found" % [whole, parts])
	for line in se.log:
		check(not "option" in line and not "has to be" in line and not "needs a" in line, line)
