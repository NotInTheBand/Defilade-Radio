extends RefCounted
## A picture of each state, by its name.

var m: Control
var folder := ""


func run(main: Control, to: String) -> void:
	m = main
	folder = to
	DirAccess.make_dir_recursive_absolute(to)
	if m.asked.has("film"):
		await film()
		return
	var many := []
	for i in 15:
		many.append(m._place("s%d" % i, ["Rain", "Long way home", "Winter road", "Old brass", "Kitchen", "Wire", "Slow ones", "Before dawn", "Radio play", "Mud", "Letters", "Only drums", "Night watch", "Harvest", "Last train"][i], 43.0 + i * 1.45))
	# A full radio over a wide dial: stations of ours and of the player. --places=<file.json> shows others: [[name, dial, mod], ...]
	var full := []
	var given: Variant = JSON.parse_string(FileAccess.get_file_as_string(m.asked.places)) if m.asked.has("places") else null
	for one in given if given is Array else many.map(func(place: Dictionary) -> Array: return [place.name, 33.5 + (place.dial - 43.0) * 2.5, ""]):
		full.append(m._place(one[0].to_lower(), one[0], snappedf(one[1], 0.5), one[2]))
	var mid: Dictionary = full[full.size() / 2]
	var on_mid := {"places": full, "tuned": mid.id, "on": mid.id, "at": mid.dial}
	var asks := {"state": "asks", "title": "The Last Truck", "locked": false, "hides": false}
	await _one("station")
	await _one("auto", {"tuned": "auto", "at": 29.0, "on": "ambience"})
	await _one("static", {"tuned": "", "strength": 0.0, "at": 52.6, "on": "", "song": {}})
	await _one("nearly", {"strength": 0.4, "at": 49.1})
	await _one("paused", {"paused": true})
	await _one("volume-off", {"volumes": {"music": 0.0}})
	await _one("no-songs", {"song": {}})
	await _one("volumes", {}, func() -> void: m.window._show_volumes("voices"))
	await _one("stations", {}, func() -> void: m.window._do("stations"))
	await _one("stations-15", {"places": many, "tuned": "s9", "on": "s9", "at": 56.05}, func() -> void: m.window._do("stations"))
	await _one("no-manager", {"places": [m._place("ambience", "Ambience", 47.2)], "tuned": "ambience", "on": "ambience", "at": 47.2, "has_manager": false}, func() -> void: m.window._do("stations"))
	await _one("full-on", on_mid)
	await _one("full-auto", {"places": full, "tuned": "auto", "on": mid.id, "at": 29.0})
	await _one("full-between", {"places": full, "tuned": "", "on": "", "at": mid.dial + 0.6, "strength": 0.0, "song": {}})
	await _one("full-list", on_mid, func() -> void: m.window._do("stations"))
	await _one("full-mission", on_mid.merged({"places": full + [m._place("mission", "The Last Truck", 54.5, "mission")], "mission": asks.merged({"state": "steers", "at": 54.5}, true)}, true))
	await _one("asks", {"mission": asks})
	var far := "The Long Way Home Across the Frozen River at Night"
	await _one("list-many", {"places": full, "tuned": "auto", "at": 29.0, "has_manager": false}, func() -> void: m.window._do("stations"))
	await _one("list-after-a-no", {"mission": asks.merged({"state": "no"}, true)}, func() -> void: m.window._do("stations"))
	await _one("asks-long", {"mission": asks.merged({"title": far}, true)})
	await _one("steers-long", {"mission": asks.merged({"title": far, "state": "steers", "at": 53.5}, true)})
	await _one("steers", {"mission": asks.merged({"state": "steers", "at": 54.5}, true), "places": m.player.places + [m._place("mission", "The Last Truck", 54.5, "mission")]})
	await _one("steers-no-station", {"mission": asks.merged({"state": "steers", "at": 53.5}, true)})
	await _one("given", {"mission": asks.merged({"state": "given"}, true)})
	await _one("note", {}, func() -> void: m.window.note(m.words.say("note.key_mod", {"key": "J"}), m.words.say("note.key_mod.about", {"mod": "Another Mod"})))
	await _one("no-auto", {"has_auto": false})
	await _one("no-auto-stations", {"has_auto": false}, func() -> void: m.window._do("stations"))
	await _one("tip", {}, func() -> void: _tip("volume"))
	await _one("away", {}, func() -> void: m.window.set_open(false))
	await _one("away-song", {}, func() -> void:
		m.window.set_open(false)
		m.show_({"song": {"title": "The Chapel", "at": 0.0, "seconds": 200.0}}))
	await _one("away-asks", {"mission": asks}, func() -> void: m.window.set_open(false))
	await _one("one-station", {"places": [m._place("ambience", "Ambience", 47.2)], "tuned": "ambience", "on": "ambience", "at": 47.2})
	await _one("long-names", {"places": [m._place("a", "Everything I sang in the shower", 47.2), m._place("b", "Songs for a very long winter road", 50.0)], "tuned": "a", "on": "a", "at": 47.2, "song": {"title": "A song whose title goes on and on for ever", "at": 3661.0, "seconds": 4000.0}})


## Hiding and showing as it moves, one picture after another. For this, start Godot with --fixed-fps 30.
func film() -> void:
	m.anew()
	m.show_()
	RenderingServer.render_loop_enabled = true
	var n := 0
	for i in 60:
		if i in [8, 34]:
			m.window.toggle()
		if i == 20:
			m.show_({"song": {"title": "The Chapel", "at": 0.0, "seconds": 200.0}})
		await RenderingServer.frame_post_draw
		m.get_viewport().get_texture().get_image().get_region(Rect2i(1000, 560, 600, 340)).save_png("%s/film-%02d.png" % [folder, n])
		n += 1


func _tip(part: String) -> void:
	m.window._mouse_at = m.window.tin.rect_of(part).get_center()
	m.window.tin.hover = part
	m.window.tin.tip = m.window._tip(part)
	m.window.tin.refresh()


func _one(name_: String, view := {}, then := Callable()) -> void:
	if m.asked.has("only") and not str(m.asked.only) in name_:
		return
	m.anew()
	m.window.is_calm = true
	m.show_(view)
	if then.is_valid():
		then.call()
	await m.get_tree().process_frame
	RenderingServer.render_loop_enabled = true       # drawn only for the picture: without a graphics card each frame takes long
	for i in 2:
		await RenderingServer.frame_post_draw
	m.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, name_])
	RenderingServer.render_loop_enabled = false
