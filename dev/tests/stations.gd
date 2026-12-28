extends SceneTree
## Tries the dial, Auto, the order of songs and what is remembered, without a sound, a file of the player or a game:
##   godot --headless --script dev/tests/stations.gd
## Every line has to say ok.

const MOD := "res://defilade_radio/"

var bad := 0
var S: GDScript
var K: GDScript
var T: GDScript


class Player extends Node:
	signal over
	signal soon
	const BY_BUTTON := 0.45
	const BY_KNOB := 0.15
	var fade := 2.5
	var took := 0.0                      # seconds of the last change
	var crackles := 0
	var song := ""
	var strength := 1.0
	var paused := false
	var place := 0.0
	var began := []                      # every song that began
	var stops := 0
	func play(id: String, _stream: AudioStream, _gain := 0.0, from := 0.0, _cut := false, _whole := 0.0, _keep := false, takes := 0.0, _part := Vector2.ZERO) -> void:
		took = takes
		song = id
		place = from
		began.append(id)
	func go_on(_id: String, _keep := false, _takes := 0.0, _from := -1.0) -> bool: return false
	func crackle() -> void: crackles += 1
	func stop(_takes := 0.0) -> void:
		song = ""
		stops += 1
	func pause(yes: bool) -> void: paused = yes
	func turned(how: float) -> void: strength = how
	func at() -> float: return place


## Work that is done when the test says so.
class Jobs extends Node:
	var waiting := []
	func run(job: Callable, then := Callable()) -> void: waiting.append([job, then])
	func work() -> void:
		while not waiting.is_empty():
			var one: Array = waiting.pop_front()
			one[1].call(one[0].call())


func check(yes: bool, what: String) -> void:
	print(("ok   " if yes else "BAD  ") + what)
	if not yes:
		bad += 1


func script_of(file: String) -> GDScript:
	return load(MOD + file)


func song(id: String, moment := "") -> Dictionary:
	return {"id": id, "path": "", "file": id + ".ogg", "title": id, "artist": "", "gain": 0.0, "seconds": 100.0, "moment": moment}


func station(id: String, dial: float, its: Array, place := 0.0, shuffle := false, repeat := "all") -> Dictionary:
	return {"id": id, "name": id, "songs": its, "shuffle": shuffle, "repeat": repeat, "dial": dial, "place": place}


func library(all: Array, moments := {}, skip := []) -> Dictionary:
	var out := {"songs": {}, "stations": {}, "moments": moments, "skip": skip, "problems": []}
	for m in ["menu", "before", "battle", "end"]:
		out.songs["amb-" + m] = song("amb-" + m, m)
	out.stations.ambience = station("ambience", 45.0, ["amb-menu", "amb-before", "amb-battle", "amb-end"])
	for s in all:
		out.stations[s.id] = s
		for id in s.songs:
			if not out.songs.has(id):
				out.songs[id] = song(id)
	return out


func dial_of(all: Array) -> RefCounted:
	var s: RefCounted = S.new()
	s.use(library(all))
	return s


func _init() -> void:
	S = script_of("stations.gd")
	K = script_of("kept.gd")
	T = script_of("tuner.gd")
	knob()
	buttons()
	places()
	auto()
	order()
	guests()
	memory()
	hand()
	changes()
	without_auto()
	rough()
	speed()
	print("done, %d bad" % bad)
	quit(1 if bad else 0)


func knob() -> void:
	var s := dial_of([station("a", 49.5, ["1"]), station("b", 50.0, ["2"]), station("c", 62.0, ["3"])])
	check(s.tuned == "auto" and s.at == 29.0 and s.strength == 1.0, "a new radio stands on Auto, all the way left")
	s.turn_to(45.0)
	check(s.tuned == "ambience" and s.strength == 1.0, "on its frequency a station is clear")
	s.turn_to(45.3)
	check(s.tuned == "ambience" and s.strength > 0.3 and s.strength < 0.8, "a little beside it, through static (%.2f)" % s.strength)
	s.turn_to(45.5)
	check(s.tuned == "" and s.strength == 0.0 and s.station() == "", "0.5 beside it only static")
	s.turn_to(52.1)
	check(s.tuned == "", "nothing of ours at 52.1")
	s.turn_to(49.7)
	check(s.tuned == "a" and s.strength < 0.4, "between two close ones: the nearer")
	s.turn_to(49.8)
	check(s.tuned == "b", "and then the other")
	s.turn_to(500.0)
	check(s.at == 88.0 and s.tuned == "", "the right end")
	s.turn_to(-500.0)
	check(s.at == 29.0 and s.tuned == "auto", "the left end")
	# The song comes and goes evenly, wherever the hand is
	var steps := 0.0
	var before := 0.0
	for i in 5900:
		s.turn_to(29.0 + i * 0.01)
		steps = maxf(steps, absf(s.strength - before) if i > 0 else 0.0)
		before = s.strength
	check(steps < 0.06, "no jump in loudness over the whole dial, in steps of 0.01 (%.3f)" % steps)


func buttons() -> void:
	var s := dial_of([station("a", 49.5, ["1"]), station("b", 50.0, ["2"]), station("c", 61.5, ["3"])])
	var way := []
	while s.seek(1):
		way.append(s.tuned)
	check(way == ["ambience", "a", "b", "c"], "forward: every station once, left to right")
	check(not s.seek(1) and s.tuned == "c" and s.at == 61.5, "at the last one nothing happens")
	way.clear()
	while s.seek(-1):
		way.append(s.tuned)
	check(way == ["b", "a", "ambience", "auto"], "back: the same, and Auto at the end")
	check(not s.seek(-1), "and nothing left of it")
	s.turn_to(47.0)
	s.seek(1)
	check(s.tuned == "a", "from the static: the next one to the right")
	s.turn_to(47.0)
	s.seek(-1)
	check(s.tuned == "ambience", "from the static: the next one to the left")
	for off in [-0.29, -0.1, 0.1, 0.29]:
		s.turn_to(45.0 + off)
		s.seek(1)
		var right: String = s.tuned
		s.turn_to(45.0 + off)
		s.seek(-1)
		check(right == "a" and s.tuned == "auto", "%+.2f beside Ambience: never Ambience again" % off)
	s.turn_to(45.35)
	s.seek(-1)
	check(s.tuned == "ambience", "0.35 beside it, it is a station to go to")
	for off in [-0.2, -0.1, 0.0, 0.1, 0.2]:
		s.turn_to(49.5 + off)
		s.seek(1)
		check(s.tuned == "b", "%+.2f beside a station with a close neighbour: forward finds the neighbour" % off)
	s.turn_to(29.4)
	check(not s.seek(-1) or s.tuned == "auto", "a hair right of Auto, back is Auto")


func places() -> void:
	var s := dial_of([station("late", 57.0, ["1"], 2), station("first", 57.0, ["2"], 1), station("game", 52.0, ["3"], 3), station("far", 400.0, ["4"], 4), station("amb", 45.0, ["5"], 5)])
	var at := {}
	for id in s.stations:
		at[id] = s.place_of(id)
	check(at == {"ambience": 45.0, "first": 57.0, "late": 57.5, "game": 53.0, "far": 30.0, "amb": 45.5}, "one frequency for each: %s" % at)
	var many := []
	for i in 100:
		many.append(station("s%02d" % i, 80.0, ["x"], i))
	s = dial_of(many)
	var seen := {}
	for id in s.stations:
		seen[s.place_of(id)] = true
	check(seen.size() == 101 and not seen.has(51.5) and not seen.has(52.0) and not seen.has(52.5), "a hundred stations that all want 80.0: each gets a place of its own")
	var n := 0
	while s.seek(1):
		n += 1
	check(n == 101, "and forward passes every one of them")
	# Files change while the needle stands somewhere
	s = dial_of([station("a", 49.5, ["1"])])
	s.turn_to(49.7)
	s.use(library([station("a", 49.5, ["1", "2"])]))
	check(is_equal_approx(s.at, 49.7) and s.tuned == "a", "a changed list doesn't move the needle")
	s.use(library([station("a", 60.0, ["1"])]))
	check(s.at == 60.0 and s.tuned == "a", "the station moves: the needle goes along")
	s.use(library([]))
	check(s.tuned == "auto", "the station is taken out: Auto")
	s.use(library([station("a", 60.0, ["1"])]))
	check(s.tuned == "a", "it is put back: on again")
	s.use(library([]))
	s.seek(1)
	s.use(library([station("a", 60.0, ["1"])]))
	check(s.tuned == "ambience", "but not if somebody has turned the dial since")
	s.turn_to(70.0)
	s.use(library([station("a", 60.0, ["1"]), station("n", 70.0, ["2"])]))
	check(s.tuned == "n", "a new station right under a needle in the static is heard")


func auto() -> void:
	var s := dial_of([station("a", 49.5, ["1", "2"])])
	for m in ["menu", "before", "battle", "end"]:
		s.moment = m
		check(s.station() == "ambience" and s.fitting() == ["amb-" + m], "Auto, %s: Ambience, the song made for it" % m)
	s.tune("ambience")
	check(s.fitting().size() == 4, "Ambience tuned in by hand: all its songs")
	s.moment = "menu"
	check(s.station() == "ambience", "and the match changes nothing there")
	s.use(library([station("a", 49.5, ["1", "2"])], {"battle": "a", "end": "", "menu": "gone"}))
	s.tune("auto")
	s.moment = "battle"
	check(s.station() == "a" and s.fitting() == ["1", "2"], "a line with a station of one's own")
	s.moment = "end"
	check(s.station() == "" and s.next() == "" and s.has_the_music(), "a silent line stays silent, and the game's music away")
	s.moment = "menu"
	check(s.station() == "ambience", "a line whose station is gone: Ambience")
	s.use(library([station("a", 49.5, ["1", "2"])], {"menu": "a"}, ["1"]))
	check(s.fitting() == ["2"], "a song that is to be skipped never comes")
	s.kept = {"auto menu": {}, "auto battle": {}, "a": {}}
	s.new_match()
	check(s.kept.keys() == ["auto menu", "a"], "a new match begins with new songs, the menu and the stations go on where they were")


func order() -> void:
	var ten := range(10).map(func(i: int) -> String: return "s%d" % i)
	var s := dial_of([station("a", 49.5, ten, 0, true), station("b", 55.0, ["x", "y", "z"]), station("c", 60.0, ["x", "y"], 0, false, "off"), station("d", 65.0, ["x", "y"], 0, false, "one"), station("e", 70.0, ["x", "y", "z"], 0, true, "off"), station("f", 75.0, ["x"], 0, true)])
	s.tune("a")
	var last := ""
	var twice := false
	var whole := true
	for round_ in 20:
		var heard := {}
		for i in 10:
			var now: String = s.next(last)
			twice = twice or now == last
			heard[now] = true
			last = now
		whole = whole and heard.size() >= 9      # the first one of a round is put back if it was the last one before
	check(not twice, "mixed: never the same song twice in a row")
	check(whole, "mixed: every song has its turn before one comes again")
	s.tune("b")
	check([s.next(), s.next("x"), s.next("y"), s.next("z")] == ["x", "y", "z", "x"], "in order, from the beginning again")
	s.tune("c")
	check(s.next("x") == "y" and s.next("y") == "" and s.next("y", true) == "x", "once through: then it ends, and the button begins anew")
	s.tune("d")
	check(s.next("x") == "x" and s.next("x", true) == "y", "one song over and over, until the button")
	s.tune("e")
	var all := {}
	last = ""
	for i in 3:
		last = s.next(last)
		all[last] = true
	check(all.size() == 3 and s.next(last) == "" and s.next(last, true) != "", "mixed and once through")
	s.tune("f")
	check(s.next("x") == "x", "a station with one song")
	# Several stations keep their own order, also Auto's lines
	s.tune("a")
	s.left.clear()
	var first: String = s.next()
	var rest: Array = s.left.a.duplicate()
	s.tune("auto")
	s.next()
	s.tune("a")
	check(s.left.a == rest and first not in rest, "turning away and back doesn't mix anew")
	s.use(library([station("a", 49.5, ten + ["new"], 0, true)]))
	check("new" in s.left.a and s.left.a.size() == rest.size() + 1, "a song that was just added comes in this round")
	var before: Dictionary = s.left.duplicate(true)
	s.coming("s1", 5)
	check(s.left == before, "looking ahead changes nothing")


func guests() -> void:
	var s := dial_of([station("a", 54.5, ["1"])])
	s.turn_to(49.0)
	var m := station("m", S.MISSION, ["m1"])
	check(s.bring(m, {"m1": song("m1")}, true), "a mission brings its station")
	check(s.place_of("a") == 54.5 and s.place_of("m") == 55.0, "it takes the next free place and pushes nobody away")
	check(s.at == 49.0 and s.tuned == "", "and the needle stays")
	s.lend("m")
	check(s.tuned == "m" and s.place_to_keep() == ["", 49.0], "the mission steers. A restart would find the place before it")
	s.go_home()
	check(s.at == 49.0 and s.tuned == "", "taken back: where it was, also in the static")
	s.tune("a")
	s.tune("m")
	s.kept.m = {"song": "m1", "at": 3.0}
	s.send_away("m")
	check(s.tuned == "a" and not s.stations.has("m") and not s.songs.has("m1") and not s.kept.has("m"), "over: back at the last station, and nothing of the mission stays")
	s.send_away("m")
	check(s.tuned == "a", "twice does no harm")
	check(not s.bring(station("ambience", 40.0, []), {}) and not s.bring(station("a", 40.0, []), {}), "nobody can pass for Ambience or a station of the player's")
	s.bring(station("other mod/x", 70.0, ["o"]), {"o": song("o"), "1": song("1", "menu")})
	check(s.songs["1"].moment == "", "a guest's songs never replace the player's")
	s.tune("other mod/x")
	check(s.place_to_keep() == ["other mod/x", 70.0], "another mod's station is found again")
	s.send_away("other mod/x")
	check(s.tuned == "auto" and s.place_to_keep()[0] == "other mod/x", "its mod is switched off: Auto meanwhile")
	s.bring(station("other mod/x", 70.0, ["o"]), {"o": song("o")})
	check(s.tuned == "other mod/x", "and back on when it is there again")


func memory() -> void:
	var k: RefCounted = K.new()
	check(k.open == {"menu": true, "battle": false}, "at first: open in the menu, put away in a battle")
	k.read({"tuned": "a", "dial": 49.7, "heard": 5.0, "lines": {"a": {"song": "1", "at": 12.5}, "b": 3, "c": {"song": 1}, "d": {"song": "x", "at": -1.0}, "e": {"song": "x", "at": INF}},
		"left": {"a": ["1", "1", 2, "3"], "b": "x"}, "missions": {"p": true}, "open": {"battle": true, "menu": 1, "x": true}})
	check(k.tuned == "a" and k.dial == 49.7 and k.heard == 5 and k.lines == {"a": {"song": "1", "at": 12.5}} and k.left == {"a": ["1", "3"]} and not k.to_write().has("missions"), "only what makes sense is taken over")
	check(k.open == {"menu": true, "battle": true}, "open and put away, too")
	var again: RefCounted = K.new()
	again.read(JSON.parse_string(JSON.stringify(k.to_write())))
	check(again.to_write() == k.to_write(), "written and read: the same")
	for x in [null, 1, [], "x", {}, {"lines": []}, {"open": 3}, {"tuned": "x".repeat(5000)}, {"dial": NAN}]:
		var n: RefCounted = K.new()
		n.read(x)
		check(n.to_write() == K.new().to_write(), "nonsense: %s" % str(x).left(30))


func radio(all: Array, kept: Variant = null, moments := {}) -> RefCounted:
	var t: RefCounted = T.new()
	t.stations = S.new()
	t.kept = K.new()
	t.player = Player.new()
	t.jobs = Jobs.new()
	root.add_child(t.player)
	root.add_child(t.jobs)
	t.prepare = func(one: Dictionary, from: float) -> Dictionary: return {"why": "damaged"} if one.id.begins_with("bad") else {"stream": AudioStreamWAV.new(), "from": from, "cut": false, "length": 100.0}
	t.begin()
	t.remember(kept)
	t.use(library(all, moments))
	return t


func away(t: RefCounted) -> void:
	t.player.free()
	t.jobs.free()


func hand() -> void:
	var t := radio([station("a", 49.5, ["1", "2"]), station("b", 60.0, ["bad", "3"]), station("c", 65.0, ["bad", "bad2"])])
	var p: Player = t.player
	t.jobs.work()
	check(p.song == "amb-menu", "it begins by itself, in the menu's line of Auto")
	t.turn(20.5)
	check(p.song == "amb-menu" and t.jobs.waiting.is_empty(), "while the knob turns nothing is fetched")
	t.tick(0.2)
	t.jobs.work()
	check(p.song == "1" and t.station() == "a", "it rests on a station: that one plays")
	p.place = 33.0
	t.turn(2.0)
	t.tick(0.2)
	check(p.song == "" and p.strength == 0.0, "it rests in the static: nothing plays")
	t.seek(-1)
	t.jobs.work()
	check(p.song == "1" and p.place == 33.0, "back: the same song at the same second")
	p.pause(true)
	t.turn(0.1)
	check(not p.paused, "whoever turns a paused radio hears it again")
	t.tick(0.2)
	var n := p.began.size()
	check(p.song == "1" and t.jobs.waiting.is_empty(), "a hair beside the station the song just goes on")
	p.over.emit()
	t.jobs.work()
	check(p.song == "2" and p.began.size() == n + 1, "the song is over: the next one")
	p.soon.emit()
	t.jobs.work()
	n = p.began.size()
	p.over.emit()
	check(p.song == "1" and p.began.size() == n + 1 and t.jobs.waiting.is_empty() and p.took == p.fade, "the next song was fetched ahead: it begins at once, with the long fade")
	p.soon.emit()
	t.next_song()
	t.jobs.work()
	check(p.song == "2" and p.took == p.BY_BUTTON, "asked for the next song while one is still on its way: it comes once, quickly")
	t.next_song()
	t.jobs.work()
	check(p.song == "1", "next song, by hand")
	t.turn(0.1)
	p.over.emit()
	check(t.jobs.waiting.is_empty(), "the song ends while the knob turns: first see where it goes")
	t.tick(0.2)
	t.jobs.work()
	check(p.song == "2", "it stayed: the next song")
	t.song_before()
	t.jobs.work()
	check(p.song == "1", "the song before")
	t.seek(1)
	t.jobs.work()
	check(p.song == "3" and t.bad.has("bad"), "a broken song is passed over and named")
	t.seek(1)
	t.jobs.work()
	check(p.song == "" and t.station() == "c", "a station with nothing but broken songs is silent and does no harm")
	# Quick presses: only the last one counts
	t.tune("a")
	t.tune("ambience")
	t.tune("a")
	n = p.began.size()
	t.jobs.work()
	check(p.song == "1" and p.began.size() == n + 1, "three quick changes: one song begins")
	# A match
	t.tune("auto")
	t.jobs.work()
	p.place = 50.0
	t.moment("before", true)
	t.jobs.work()
	check(p.song == "amb-before" and p.place == 0.0, "a match begins")
	t.moment("battle", false)
	t.jobs.work()
	p.place = 44.0
	t.moment("end", false)
	t.jobs.work()
	check(p.song == "amb-end", "and ends")
	t.moment("menu", false)
	t.jobs.work()
	check(p.song == "amb-menu" and p.place == 50.0, "the menu's song goes on where it was")
	t.moment("before", true)
	t.moment("battle", false)
	t.jobs.work()
	check(p.song == "amb-battle" and p.place == 0.0, "the next match's song begins at its beginning")
	t.tune("a")
	t.jobs.work()
	n = p.began.size()
	for m in ["end", "menu", "before", "battle"]:
		t.moment(m, m == "before")
		t.jobs.work()
	check(p.began.size() == n and p.song == "1", "tuned to a station: a whole match changes nothing")
	t.use(library([station("a", 49.5, ["2"])]))
	t.jobs.work()
	check(p.song == "2", "the song that plays is taken out: another one")
	away(t)
	# The same station in all lines
	t = radio([station("a", 49.5, ["1", "2"])], null, {"menu": "a", "before": "a", "battle": "a", "end": "a"})
	p = t.player
	t.jobs.work()
	n = p.began.size()
	for m in ["before", "battle", "end", "menu", "before"]:
		t.moment(m, m == "before")
		t.jobs.work()
	check(p.began.size() == n, "the same station in all four lines: the song goes through the whole match")
	away(t)
	# Restart
	t = radio([station("a", 49.5, ["1", "2", "3"], 0, true)])
	t.play("2", "a")
	t.turn(0.2)
	t.tick(0.2)
	t.jobs.work()
	t.player.place = 70.0
	var kept: Dictionary = JSON.parse_string(JSON.stringify(t.to_keep()))
	away(t)
	t = radio([station("a", 49.5, ["1", "2", "3"], 0, true)], kept)
	t.jobs.work()
	check(t.player.song == "2" and t.player.place == 70.0 and is_equal_approx(t.stations.at, 49.7), "after a restart: the same place on the dial, song and second")
	check(t.stations.left.get("a", []) == kept.left.get("a", []), "and the same songs still to come")
	away(t)
	kept.tuned = "other mod/x"
	kept.dial = 70.0
	t = radio([], kept)
	t.jobs.work()
	check(t.player.song == "amb-menu", "the station's mod isn't there yet: Auto")
	check(t.to_keep().tuned == "other mod/x", "and it isn't forgotten")
	var file := [null]
	var o := song("o")
	o["stream"] = func() -> Variant: return file[0]
	t.bring(station("other mod/x", 70.0, ["o"]), {"o": o})
	t.tick(0.1)
	check(t.player.song == "amb-menu", "its song is still being read: the other one goes on")
	file[0] = AudioStreamWAV.new()
	t.tick(0.1)
	check(t.player.song == "o", "then it plays")
	t.send_away("other mod/x")
	t.jobs.work()
	check(t.player.song == "amb-menu", "the mod goes: Auto")
	away(t)
	t = radio([], {"tuned": "", "dial": 52.0})
	t.jobs.work()
	check(t.player.song == "" and t.player.strength == 0.0 and t.stations.at == 52.0, "left in the static: found there")
	away(t)
	t = T.new()
	t.kept = K.new()
	check(t.to_keep() == {}, "nothing is written before the old file was read")


## How long a change takes, a slow hand, and the song that is made ready before the old one ends.
func changes() -> void:
	var t := radio([station("a", 49.5, ["1", "2", "3"], 0, true), station("b", 52.0, ["4"]), station("c", 60.0, ["5"])])
	var p: Player = t.player
	t.jobs.work()
	t.tune("a")
	t.jobs.work()
	check(p.took == p.BY_BUTTON and p.crackles == 1, "from the list: a quick change with a crackle")
	t.tune("a")
	check(p.crackles == 1, "where the needle stands already: no crackle")
	t.seek(1)
	t.jobs.work()
	check(p.song == "4" and p.took == p.BY_BUTTON and p.crackles == 2, "by the buttons, too")
	# Turned slowly, without ever resting
	var n := p.began.size()
	for i in 90:
		t.turn(0.1)
		t.tick(0.1)
		t.jobs.work()
	check(p.began.slice(n) == ["5"] and p.took == p.BY_KNOB, "a slow hand hears the station while it goes over it: %s" % [p.began.slice(n)])
	t.turn_to(49.5)
	t.tick(0.2)
	t.jobs.work()
	check(p.song in ["1", "2", "3"] and t.stations.tuned == "a", "the hand sets the needle down on a station")
	n = p.began.size()
	for i in 30:
		t.turn(1.0)
		t.tick(0.02)
	check(t.jobs.waiting.is_empty() and p.began.size() == n, "a quick turn over everything fetches nothing")
	t.moment("menu", false)
	t.tune("a")
	t.jobs.work()
	# The next song, ready in time
	for i in 12:
		var coming: String = t.stations.coming(p.song, 1)[0]
		p.soon.emit()
		if i % 3 != 1:
			t.jobs.work()
		n = p.began.size()
		p.over.emit()
		if i % 3 != 1 and p.began.size() != n + 1:
			check(false, "the next song wasn't ready")
		t.jobs.work()
		if p.song != coming or p.began.size() != n + 1 or p.took != p.fade:
			check(false, "%s should have come next, once: %s" % [coming, p.began.slice(n)])
	check(true, "12 songs in a row came as foretold, each once, also when the disk was slow")
	p.soon.emit()
	t.jobs.work()
	t.tune("b")
	t.jobs.work()
	p.over.emit()
	t.jobs.work()
	check(p.song == "4", "somebody turned on after the next song was ready: it isn't played on the other station")
	t.tune("a")
	t.jobs.work()
	p.soon.emit()
	t.next_song()
	t.next_song()
	t.jobs.work()
	check(p.song == p.began[-1] and t.stations.fits(p.song), "next song pressed twice while one is on its way")
	away(t)


## Anything at any time. What plays always belongs to where the needle is.
## The player has switched Auto off, and on again.
func without_auto() -> void:
	var all := [station("a", 49.5, ["1", "2"]), station("b", 60.0, ["3"])]
	var t := radio(all, null, {"battle": "a", "end": ""})
	var s: RefCounted = t.stations
	t.jobs.work(); t.moment("battle", true); t.jobs.work()
	var song_: String = t.player.song
	check(song_ in ["1", "2"] and s.tuned == "auto", "Auto plays in a battle")
	t.use_auto(false); t.jobs.work()
	check(s.tuned == "a" and s.at == 49.5 and t.player.song == song_ and t.station() == "a", "switched off: the needle stands on the station that played there, and the song goes on")
	check(s.dial() == ["ambience", "a", "b"], "it is gone from the dial")
	t.moment("end", false); t.jobs.work()
	check(t.player.song == song_, "the match goes on and changes nothing")
	t.seek(-1); check(s.tuned == "ambience", "back: Ambience"); check(not t.seek(-1) and s.tuned == "ambience", "further back is nothing")
	t.turn(-60.0); check(s.tuned == "" and s.at == s.NO_AUTO_AT, "nor at the left end")
	t.tune("auto"); check(s.tuned == "", "nor for the manager's page")
	t.tick(0.2); check(t.player.song == "", "only static there")
	t.use_auto(true); check(s.tuned == "" and s.dial()[0] == "auto", "on again: it is back, and the needle stays where it was")
	t.tune("auto"); check(s.moments == {"battle": "a", "end": ""} and s.station() == "", "with its lines")
	t.use_auto(false); check(s.tuned == "ambience", "off on a line that is silent: Ambience")
	check(s.is_unchosen(), "nobody chose that: another mod's music in the menu goes first")
	t.seek(1); check(not s.is_unchosen(), "chosen by a button, it doesn't")
	# Behind a mission's station
	t.use_auto(true); t.tune("auto"); t.moment("battle", true)
	t.bring(station("m", 54.5, ["m1"]), {"m1": song("m1")}, true); t.lend("m")
	t.use_auto(false); check(s.tuned == "m", "a mission's station stays on"); t.send_away("m")
	check(s.tuned == "a", "and afterwards it is the station that would have played on Auto")
	t.send_away("m"); t.use(library([all[1]])); check(s.tuned == "ambience" and s.wish == "a", "a station that is gone: Ambience, until it comes back")
	t.use(library(all)); check(s.tuned == "a", "it is back, and on")
	var kept: Dictionary = t.to_keep()
	away(t)
	# After a restart, with Auto still off or off since then
	t = T.new(); t.stations = S.new(); t.kept = K.new(); t.player = Player.new(); t.jobs = Jobs.new(); root.add_child(t.player); root.add_child(t.jobs)
	t.prepare = func(_one: Dictionary, from: float) -> Dictionary: return {"stream": AudioStreamWAV.new(), "from": from, "cut": false, "length": 100.0}
	t.begin(); t.use_auto(false); t.remember(null); t.use(library(all)); t.jobs.work()
	check(t.stations.tuned == "ambience" and t.player.song != "", "the very first start without it: Ambience plays")
	check(t.stations.is_unchosen() and t.to_keep().by_itself, "and that is written down, too")
	away(t)
	# Auto was on when the game closed, and its menu line has a station
	t = radio(all, {"tuned": "auto", "dial": 29.0}, {"menu": "b"}); t.use_auto(false); check(t.stations.tuned == "b", "the station of the menu's line"); away(t)
	s = S.new(); s.switch_auto(false); s.use(library(all, {"menu": "b"})); s.return_to("auto", 29.0); check(s.tuned == "b", "the same if it was switched off meanwhile")
	# A line whose station is empty, and Ambience without a song
	s = S.new(); s.use({"songs": {"3": song("3")}, "stations": {"ambience": station("ambience", 45.0, ["gone"]), "e": station("e", 47.0, []), "b": station("b", 60.0, ["3"])}, "moments": {"menu": "e"}, "skip": []})
	s.bring(station("other/x", 46.0, ["x"]), {"x": song("x")}); s.return_to("auto", 29.0); s.switch_auto(false)
	check(s.tuned == "b", "never an empty station, nor another mod's (%s)" % s.tuned)
	t = radio(all)
	t.use_auto(false)
	# Not a single station
	t.use({"songs": {}, "stations": {}, "moments": {}, "skip": [], "problems": []})
	check(t.stations.tuned == "" and t.stations.dial() == [] and not t.seek(1), "without any station: nothing, and nothing breaks")
	t.use(library(all)); t.jobs.work(); check(t.stations.tuned == "ambience", "the first one that comes is on")
	away(t)
	t = radio(all, kept); check(t.stations.tuned == "a", "what was tuned in is there after a restart"); away(t)
	# Several mods: each where it wishes, whatever the others do. The player's own first, a mission's last
	s = dial_of([station("x", 48.5, ["1"])])
	for one in [["a/s", 48.5], ["b/s", 49.0], ["c/s", 49.5], ["z/s", 54.5]]: s.bring(station(one[0], one[1], ["g"], 1000), {"g": song("g")})
	s.bring(station("m/s", 54.5, ["g"], 1000), {"g": song("g")}, true)
	var places := func() -> Array: return ["x", "a/s", "b/s", "c/s", "z/s", "m/s"].map(func(id: String) -> float: return s.place_of(id) if s.stations.has(id) else 0.0)
	var was: Array = places.call()
	check(was == [48.5, 50.0, 49.0, 49.5, 54.5, 55.0], "only the one whose place is taken goes elsewhere: %s" % [was])
	s.send_away("b/s"); s.bring(station("b/s", 49.0, ["g"], 1000), {"g": song("g")})
	check(places.call() == was, "off and on again: all stand as before")
	# The more stands on the dial, the further the hand reaches
	var eight := [["r", 33.5], ["d", 39.0], ["g", 60.0], ["f", 66.5], ["n", 73.0], ["c", 80.0], ["j", 85.5]].map(func(one: Array) -> Dictionary: return station(one[0], one[1], ["1"]))
	s = dial_of(eight)
	check(s.band == Vector2(32.0, 87.0), "eight stations of ours: the band goes from %.1f to %.1f" % [s.band.x, s.band.y])
	s.turn_to(61.1); check(s.tuned == "g" and s.strength < 0.2, "1.1 beside a station is just heard, 5 degrees")
	s.turn_to(61.2); check(s.tuned == "", "a little further it isn't")
	s = dial_of(eight + [station("own", 61.0, ["1"])]); s.turn_to(60.6); check(s.tuned == "own", "a close neighbour: half the way"); s.turn_to(61.0 - 0.45); check(s.tuned == "own", "and it is that one")
	s = dial_of([]); check(s.band == s.ROOMY and s.reach_of(s.dial(), 1) == s.REACH, "only Ambience: a roomy dial, and the reach of before")
	# The place that a mission's needle turns to
	s = dial_of([station("x", 54.5, ["1"]), station("y", 55.0, ["1"])])
	check(dial_of([]).mission_place() == 54.5 and s.mission_place() == 55.5, "a mission without a station has its place on the dial, too")
	s.bring(station("m", 70.0, ["m1"]), {"m1": song("m1")}, true); check(s.mission_place() == 70.0, "with one, it is that")


func rough() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var wrong := 0
	var t := radio([station("a", 49.5, ["1", "2"], 0, true), station("b", 50.0, ["3"]), station("c", 60.0, ["bad", "4"], 0, true, "off")])
	for i in 4000:
		match dice.randi_range(0, 15):
			0, 1, 2: t.turn(dice.randf_range(-6.0, 6.0))
			3: t.seek(1)
			4: t.seek(-1)
			5: t.next_song()
			6: t.player.over.emit()
			7:
				var m: String = ["menu", "before", "battle", "end"][dice.randi_range(0, 3)]
				t.moment(m, m == "before")
			8:
				var some := []
				for one in [station("a", 49.5, ["1", "2"], 0, true), station("b", 50.0, ["3"]), station("c", 60.0, ["bad", "4"], 0, true, "off")]:
					if dice.randf() < 0.7:
						some.append(one)
				t.use(library(some, {"battle": "a"}))
			9: t.bring(station("m", 54.5, ["m1"]), {"m1": song("m1")}, true)
			10: t.send_away("m")
			11: t.lend("m")
			12: t.go_home()
			13: t.song_before()
			14: t.player.soon.emit()
			15: t.use_auto(dice.randf() < 0.5)
		if dice.randf() < 0.6:
			t.jobs.work()
		if dice.randf() < 0.5:
			t.tick(0.2)
		if dice.randf() < 0.1:
			var kept: Dictionary = t.to_keep()
			if kept.tuned == "m" or kept.lines.has("m") or kept.left.has("m"):
				wrong += 1
		if t.stations.tuned == "auto" and not t.stations.has_auto or t.stations._home.tuned == "auto" and not t.stations.has_auto:
			wrong += 1
		if i % 20 == 0:
			t.tick(0.2)
			t.jobs.work()
			if t.player.song != "" and not t.stations.fits(t.player.song) or t.player.song == "" and t.stations.station() in ["a", "b", "ambience", "m"]:
				wrong += 1
				if wrong < 4:
					print("     move %d: '%s' plays, tuned '%s', station '%s', line '%s', fitting %s, turning %s over %s" % [i, t.player.song, t.stations.tuned, t.stations.station(), t.stations.line(), t.stations.fitting(), t._is_turning, t._is_over])
	check(wrong == 0, "4,000 random moves: what plays always fits where the needle is, and no mission is written down (%d wrong)" % wrong)
	away(t)


func speed() -> void:
	var all := []
	for i in 2000:
		all.append("%016x" % i)
	var many := []
	for i in 100:
		many.append(station("s%03d" % i, 30.0 + i * 0.5, all, i, true))
	var t := radio(many)
	t.jobs.work()
	t.tune("s050")
	t.jobs.work()
	for one in many:
		t.stations.left[one.id] = all.duplicate()
		t.stations.kept[one.id] = {"song": all[0], "at": 1.0}
	var worst := {}
	var tries := {"next song": t.next_song, "turning": t.turn.bind(0.01), "a line of Auto": t.moment.bind("battle", false), "writing down": t.to_keep, "looking ahead": t.stations.coming.bind("", 3), "new files": t.use.bind(library(many))}
	for what in tries:
		var from := Time.get_ticks_usec()
		for i in 5:
			tries[what].call()
		worst[what] = snappedf((Time.get_ticks_usec() - from) / 5000.0, 0.1)
		t.jobs.work()
	print("     100 stations with 2,000 songs each, ms: ", worst)
	away(t)
