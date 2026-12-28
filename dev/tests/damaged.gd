extends SceneTree
## Every file of the player's folder, damaged at random: no mistake in a script, and the dial stays somewhere.
## godot --headless --path . --script dev/tests/damaged.gd

const MOD := "res://defilade_radio/"
const ROUNDS := 6000

var dice := RandomNumberGenerator.new()


class Catcher extends Logger:
	var seen := {}
	func _log_error(_f, file, line, code, why, _e, _t, _b) -> void:
		seen["%s:%d %s %s" % [str(file).get_file(), line, code, why]] = true


func _initialize() -> void:
	dice.seed = 5
	var catcher := Catcher.new()
	OS.add_logger(catcher)
	var scripts := {}
	for name_ in ["songs", "stations", "kept"]:
		scripts[name_] = load(MOD + name_ + ".gd")
	var lost := 0
	for i in ROUNDS:
		lost += 0 if _once(scripts) else 1
	OS.remove_logger(catcher)
	print("%s  no mistake in a script in %d rounds" % ["ok " if catcher.seen.is_empty() else "BAD", ROUNDS])
	for what in catcher.seen.keys().slice(0, 5):
		print("     " + what)
	print("%s  the dial is always somewhere" % ("ok " if lost == 0 else "BAD"))
	quit(0 if catcher.seen.is_empty() and lost == 0 else 1)


func _once(scripts: Dictionary) -> bool:
	var songs := []
	for i in 6:
		songs.append({"id": "s%d" % i, "file": "s%d.ogg" % i, "title": "T", "artist": "A", "gain": 1.0, "seconds": 90.0, "moment": "battle"})
	var one := {"name": "One", "songs": ["s0", "s1", "s2"], "shuffle": true, "repeat": "all", "dial": 88.0, "place": 1.0}
	var disk: RefCounted = scripts.songs.new()
	disk.folder = "/player"
	disk.ambience = "/ours"
	disk._kept = {"/player/library.json": _harm({"format": 1.0, "songs": songs}), "/ours/library.json": _harm({"songs": songs.slice(0, 2), "playlist": one}), "/player/playlists/one.json": _harm(one),
		"/player/playlists/two.json": _harm(one), "/player/moments.json": _harm({"moments": {"menu": {"playlist": "one"}, "battle": {"playlist": "two"}}, "skip": ["s1"]})}
	var there: Dictionary = disk._put_together(["/player/playlists/one.json", "/player/playlists/two.json"])
	var kept: RefCounted = scripts.kept.new()
	kept.read(_harm({"tuned": "one", "dial": 88.0, "heard": 1.0, "lines": {"one": {"song": "s1", "at": 3.0}}, "left": {"one": ["s2"]}, "missions": {"m": true}, "open": {"menu": false}}))
	kept.to_write()
	var dial: RefCounted = scripts.stations.new()
	dial.use(there)
	dial.return_to(kept.tuned, kept.dial)
	for i in 12:
		match dice.randi() % 8:
			0: dial.seek(1)
			1: dial.seek(-1)
			2: dial.turn(dice.randf_range(-40.0, 40.0))
			3: dial.tune(str(_odd()))
			4: dial.next()
			5: dial.before()
			6: dial.use(there)
			7: dial.coming("")
	return is_finite(dial.at)


func _harm(what: Variant) -> Variant:
	if dice.randf() < 0.04:
		return _odd()
	if what is Array:
		return what.map(_harm)
	if not what is Dictionary:
		return what
	var out := {}
	for key in what:
		if dice.randf() > 0.03:
			out[key if dice.randf() > 0.02 else str(_odd())] = _harm(what[key])
	return out


func _odd() -> Variant:
	var all := [null, true, -1.0, 1e308, -1e308, 0.0, 87.5, "", "a", "auto", "x".repeat(5000), "[b]\n", "../x", [], {}, [[]], {"a": 1.0}, [null, 3.0, "a"], "one", "ambience"]
	return all[dice.randi() % all.size()]
