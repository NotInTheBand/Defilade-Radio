extends RefCounted
## Presses, turns and scrolls through the radio like a player, and looks at what it says and at what reached the battle below it.

var m: Control
var bad := 0
var good := 0


func run(main: Control) -> int:
	m = main
	for one in get_script().get_script_method_list():
		if one.name.begins_with("test_") and _is_asked(one.name):
			m.anew()
			m.window.is_calm = true
			m.show_()
			await _frames(3)
			m.heard.clear()
			m.battle.clear()
			await call(one.name)
			_button(MOUSE_BUTTON_LEFT, false, _at)
	if good + bad == 0:
		bad = 1
	print("%d ok, %d wrong" % [good, bad])
	return 1 if bad > 0 else 0


func _is_asked(name_: String) -> bool:
	return not m.asked.has("only") or (name_ == m.asked.only if m.asked.has("exactly") else str(m.asked.only) in name_)


func same(is_: Variant, should: Variant, what: String) -> void:
	if is_ == should:
		good += 1
	else:
		bad += 1
		print("WRONG   %s: it is %s and should be %s" % [what, is_, should])


# --- Hands ---------------------------------------------------------------------------------------------

var _at := Vector2(5, 5)
var _is_down := false


func _frames(n := 1) -> void:
	for i in n:
		await m.get_tree().process_frame


func _wait(seconds: float) -> void:
	await m.get_tree().create_timer(seconds).timeout


func _move(to: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to
	e.global_position = to
	e.relative = to - _at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if _is_down else 0 as MouseButtonMask
	_at = to
	m.get_viewport().push_input(e, true)


func _button(which: MouseButton, down: bool, at: Vector2, shift := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = which
	e.pressed = down
	e.position = at
	e.global_position = at
	e.shift_pressed = shift
	if which == MOUSE_BUTTON_LEFT:
		_is_down = down
	m.get_viewport().push_input(e, true)


func _click(at: Vector2) -> void:
	_move(at)
	_button(MOUSE_BUTTON_LEFT, true, at)
	_button(MOUSE_BUTTON_LEFT, false, at)


func _roll(at: Vector2, way: int, shift := false) -> void:
	_move(at)
	var which := MOUSE_BUTTON_WHEEL_UP if way > 0 else MOUSE_BUTTON_WHEEL_DOWN
	_button(which, true, at, shift)
	_button(which, false, at, shift)


func _on(part: String) -> Vector2:
	return m.window.tin.position + m.window.tin.rect_of(part).get_center()


func _dial(degrees: float, out := 60.0) -> Vector2:
	return m.window.tin.position + (m.window.look.point("dial") + Vector2.from_angle(deg_to_rad(degrees - 90.0)) * out) * m.window.tin.k


func _said() -> Array:
	return m.heard.map(func(one: Array) -> String: return one[0])


# Presses and wheel turns that reached the battle.
func _reached() -> int:
	return m.battle.filter(func(e: InputEvent) -> bool: return e is InputEventMouseButton).size()


# --- Tries ---------------------------------------------------------------------------------------------

func test_buttons() -> void:
	for part in ["back", "forward", "pause", "next"]:
		m.heard.clear()
		_click(_on(part))
		same(_said(), [part], "a press on " + part)
	same(_reached(), 0, "none of it reached the battle")


func test_let_go_beside() -> void:
	_move(_on("pause"))
	_button(MOUSE_BUTTON_LEFT, true, _on("pause"))
	_move(Vector2(300, 300))
	_button(MOUSE_BUTTON_LEFT, false, Vector2(300, 300))
	same(_said(), [], "whoever slides off a key and lets go has pressed nothing")
	same(m.window.tin.pressed, "", "and no key stays down")


func test_battle_gets_its_own() -> void:
	var tin: Control = m.window.tin
	for at in [Vector2(300, 300), tin.position + Vector2(-3, 100), tin.position + Vector2(150, 30) * tin.k, tin.position + Vector2(2, 2)]:
		m.battle.clear()
		_click(at)
		same(_reached(), 2, "a click at %s belongs to the battle" % at)
		m.battle.clear()
		_roll(at, 1)
		same(_reached(), 2, "so does the wheel")
	m.battle.clear()
	for part in ["tin", "tag", "glass", "volume", "stations"]:
		_roll(_on(part), 1)
	same(_reached(), 0, "over the radio the wheel never reaches the battle")
	_move(_on("dial"))
	_button(MOUSE_BUTTON_RIGHT, true, _at)
	_button(MOUSE_BUTTON_RIGHT, false, _at)
	same(_reached(), 0, "nor does the right button")


func test_frame_over_it() -> void:
	# A frame is drawn around soldiers and ends on the radio: hands.gd lets it through.
	_move(Vector2(900, 500))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	m.window.set_through(true)
	_move(_on("pause"))
	_button(MOUSE_BUTTON_LEFT, false, _at)
	m.window.set_through(false)
	same([_reached(), _said()], [2, []], "a frame that ends on the radio ends in the battle")
	_click(_on("pause"))
	same(_said(), ["pause"], "afterwards the radio is there again")


func test_turning() -> void:
	var from: float = m.window.tin.needle
	_move(_dial(100.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	for i in 20:
		_move(_dial(100.0 + i + 1.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, false, _at)
	same(absf(m.window.tin.needle - from - 20.0) < 0.5, true, "the cap turns as far as the hand, wherever it took hold (%s)" % (m.window.tin.needle - from))
	same(_said().count("turn_to"), 19, "each step is said, apart from the first small one")
	same(m.heard.back()[1] > 51.0 and m.heard.back()[1] < 51.6, true, "the place on the dial (%s)" % m.heard.back()[1])
	# Twice around to the left: it stops at Auto.
	_button(MOUSE_BUTTON_LEFT, true, _at)
	for i in 72:
		_move(_dial(120.0 - i * 10.0, 40.0))
	same([m.heard.back()[1], m.player.tuned], [29.0, "auto"], "far to the left is Auto")
	for i in 160:
		_move(_dial(120.0 - 710.0 + i * 5.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, false, _at)
	same(is_equal_approx(m.heard.back()[1], 64.0), true, "far to the right is the end (%s)" % m.heard.back()[1])


func test_names() -> void:
	var names: Array = m.window.tin._names
	same(names.size() >= 3, true, "there are names on the dial")
	for one in names.duplicate(true):
		m.heard.clear()
		_click(_dial(one.angle, 58.0))
		same([_said(), m.player.tuned], [["station"], one.id], "a press on the name %s" % one.name)
		m.show_({"tuned": "winter", "at": 49.5})
		await _frames(2)


func test_wheel_on_dial() -> void:
	_roll(_on("dial"), 1)
	same(m.heard, [["turn_to", 49.6]], "one step of the wheel")
	_roll(_on("dial"), -1, true)
	same(m.heard.back(), ["turn_to", 49.1], "five times as much with Shift")
	m.show_({"at": 29.0, "tuned": "auto"})
	_roll(_on("dial"), -1)
	same(m.heard.back(), ["turn_to", 29.0], "nothing left of Auto")
	_roll(_on("dial"), 1)
	same(m.heard.back()[1] >= 42.5, true, "one step right of Auto is the band (%s)" % m.heard.back()[1])


func test_volumes() -> void:
	_roll(_on("volume"), 1)
	same(m.heard.back(), ["volume", {"which": "music", "to": 70}], "the wheel over the knob")
	same(m.window.tin.glass_mode, "volumes", "all three volumes on the glass")
	var glass: Rect2 = m.window.tin.rect_of("glass")
	var voices: Vector2 = m.window.tin.position + glass.position + glass.size * Vector2(0.5, 0.5)
	_roll(voices, -1)
	same(m.heard.back(), ["volume", {"which": "voices", "to": 95}], "the wheel over a row")
	_click(m.window.tin.position + glass.position + glass.size * Vector2(0.5, 0.9))
	same(m.window.tin.which, "sounds", "a press on a row chooses it")
	var knob := _on("volume")
	_move(knob + Vector2(0, -15))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	same(m.window.tin.which, "sounds", "the knob turns the chosen row")
	for i in 12:
		_move(knob + Vector2(0, -15).rotated(deg_to_rad(-i * 30.0)))
	same(m.heard.back(), ["volume", {"which": "sounds", "to": 0}], "down to nothing and not further")
	_button(MOUSE_BUTTON_LEFT, false, _at)
	await _wait(2.3)
	same(m.window.tin.glass_mode, "", "they go after two seconds")


func test_list() -> void:
	_click(_on("stations"))
	same(m.window.tin.paper, "list", "the card opens")
	same(m.window.tin.rows().map(func(r: Dictionary) -> String: return r.id), ["auto", "ambience", "winter", "waiting", "trench"], "with every station")
	await _wait(0.6)
	_click(_on("row ambience"))
	same([m.heard, m.window.tin.paper], [[["station", "ambience"]], ""], "a press on a row tunes it in and closes the card")
	await _wait(0.6)
	_click(_on("stations"))
	same(m.window.close_paper(), true, "Esc closes it")
	same(m.window.close_paper(), false, "and the next Esc is the game's")
	_click(_on("stations"))
	_click(_on("tag"))
	same([m.window.is_open, m.window.tin.paper], [false, ""], "put away, the card goes too")


# A paper that has just come takes no press that was meant for what lay there before, and a hasty second press means what the first did.
func test_hasty_presses() -> void:
	for wait in [0.0, 0.1, 0.3]:
		var strip := _on("stations")
		_click(strip)
		await _wait(wait)
		_click(strip)
		same([m.heard, m.window.tin.paper], [[], ""], "\"stations\" twice closes the card again (%s s)" % wait)
		await _wait(0.6)
	var mission := {"state": "asks", "title": "The Last Truck", "locked": false, "hides": false}
	var knob := _on("volume")
	_move(knob)
	m.show_({"mission": mission.duplicate()})
	_click(knob)
	same([m.heard, m.window.tin.paper, m.window.tin.every, _reached()], [[], "ask", false, 0], "a press on the knob just as the question comes answers nothing")
	await _wait(0.6)
	var yes := _on("let it") + Vector2(0, 8)
	_click(yes)
	await _frames(2)
	_click(yes)
	same([_said(), m.window.tin.paper], [["let it"], "steers"], "\"Let it\" twice is one answer")
	await _wait(0.6)
	m.heard.clear()
	var back := _on("take back")
	_click(back)
	await _frames(2)
	_click(back)
	same([_said(), m.window.tin.paper], [["take back"], "given"], "\"Take back\" twice, too")
	m.heard.clear()
	for i in 3:
		_click(_on("forward"))
	same(_said(), ["forward", "forward", "forward"], "the keys aren't slowed down")


func test_volume_below_a_paper() -> void:
	var knob := _on("volume")
	for state in ["asks", "steers"]:
		m.show_({"mission": {"state": state, "title": "The Last Truck", "locked": false, "hides": false}})
		m.heard.clear()
		_roll(knob, 1)
		same(_said(), ["volume"], "the wheel over the knob while a mission %s" % state)


func test_card_leaves_the_keys_free() -> void:
	_click(_on("stations"))
	await _wait(0.6)
	for part in ["back", "pause", "forward"]:
		m.heard.clear()
		_click(_on(part) + Vector2(0, 11) * m.window.tin.k)
		same(_said(), [part], "the lower edge of %s below the open card" % part)


func test_marks_at_the_rim() -> void:
	m.show_({"tuned": "winter", "at": 49.5})
	await _frames(2)
	for one in m.window.tin.rows():
		m.heard.clear()
		_click(_dial(m.window.dial.angle(one.dial), 70.0))
		same([_said(), m.player.tuned], [["station"], one.id], "a press on the mark of %s" % one.name)
		m.show_({"tuned": "winter", "at": 49.5})
		await _frames(2)


func test_button_that_was_never_let_go() -> void:
	_move(_dial(-60.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	_is_down = false                         # nobody told us
	_move(_dial(-20.0, 40.0))
	same([_said(), m.window._held], [[], ""], "a mouse without a button turns nothing")


func test_hidden_under_the_hand() -> void:
	_move(_dial(-60.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	m.show_({"mission": {"state": "steers", "title": "The Last Truck", "locked": false, "hides": true}})
	await _frames(2)
	_button(MOUSE_BUTTON_LEFT, false, Vector2(300, 300))
	same(m.window._held, "", "a mission hides the radio, and the hand is empty")
	m.show_({"mission": {"state": "asks", "title": "The Last Truck", "locked": false, "hides": true}})
	m.window.tin._layers.paper.queue_redraw()
	await _frames(2)
	m.window.toggle()
	await _frames(2)
	same([m.window.tin._laid_out, m.window.tin._paper_parts.size()], ["ask", 3], "a question that came meanwhile is whole")
	m.show_({"mission": {}})
	m.heard.clear()
	_move(_dial(-20.0, 40.0))
	same(_said(), [], "and nothing turns afterwards")


# Whoever kept their music in a mission finds the way back in the list.
func test_change_of_mind() -> void:
	var many := []
	for i in 9:
		many.append(m._place("s%d" % i, "Station %d" % i, 43.0 + i * 1.4))
	for state in ["no", "given"]:
		m.show_({"places": many, "tuned": "s8", "at": 54.2, "mission": {"state": state, "title": "The Last Truck", "locked": false, "hides": false}})
		if m.window.tin.paper == "given":
			m.window._set_paper("")
		_click(_on("stations"))
		await _wait(0.6)
		var ids: Array = m.window.tin._paper_parts.map(func(p: Dictionary) -> String: return p.id)
		same([ids[0], ids.size(), "row s8" in ids], ["let it again", 4, true], "%s: the mission stands above the stations" % state)
		_roll(_on("let it again"), 1)
		same(m.window.tin._paper_parts[0].id, "let it again", "and stays there while they move")
		for part in ["back", "pause", "forward"]:
			same(m.window.tin.part_at(m.window.tin.rect_of(part).get_center() + Vector2(0, 11) * m.window.tin.k), part, "%s stays free" % part)
		m.heard.clear()
		_click(_on("let it again"))
		await _frames(2)
		same([_said(), m.window.tin.paper], [["let it"], "steers"], "a press gives it the radio")
		await _wait(0.6)
	m.show_({"mission": {}})
	_click(_on("stations"))
	same(m.window.tin._paper_parts[0].id.begins_with("row "), true, "without a mission there are only stations")


func test_long_list() -> void:
	var many := []
	for i in 15:
		many.append(m._place("s%d" % i, "Station %d" % i, 43.0 + i * 1.4))
	m.show_({"places": many, "tuned": "s14", "at": 62.6})
	_click(_on("stations"))
	var first: int = m.window.tin.first_row
	same(m.window.tin._paper_parts.any(func(p: Dictionary) -> bool: return p.id == "row s14"), true, "it opens where the needle is")
	_roll(_on("row s14"), 1)
	same(m.window.tin.first_row, first - 1, "the wheel moves it")
	for i in 40:
		_roll(m.window.tin.position + m.window.tin._paper_rect.get_center() * m.window.tin.k, 1)
	same(m.window.tin.first_row, 0, "not past the beginning")
	for i in 40:
		_roll(m.window.tin.position + m.window.tin._paper_rect.get_center() * m.window.tin.k, -1)
	same(m.window.tin.first_row, 12, "nor past the end")
	same(_reached(), 0, "none of it zooms the battle")
	m.window._set_paper("")
	m.show_({"places": many, "tuned": "s2", "at": 45.8})
	await _wait(0.6)
	_click(_on("stations"))
	same(m.window.tin.first_row, 0, "Auto stays in sight while the station that is on fits below it")
	m.window._set_paper("")
	m.show_({"tuned": "s3", "at": 47.2})
	await _wait(0.6)
	_click(_on("stations"))
	same(m.window.tin.first_row, 3, "the next one is shown with the one above it")
	m.show_({"has_manager": false})
	same([m.window.tin._has_hint(), m.window.tin._paper_parts.size()], [false, 4], "with more stations than fit, the hint about own songs makes room for them")
	m.show_({"places": many.slice(0, 2)})
	same([m.window.tin._has_hint(), m.window.tin._paper_parts.size()], [true, 3], "with two of them it is there")
	# Whatever else stands on the card, the station that is on can be seen.
	for mission in [{}, {"state": "no", "title": "The Last Truck", "locked": false, "hides": false}]:
		for id in ["s0", "s7", "s13", "s14"]:
			m.window._set_paper("")
			m.show_({"places": many, "tuned": id, "has_manager": false, "mission": mission})
			await _wait(0.6)                 # a mission that has just answered keeps a hasty press away
			_click(_on("stations"))
			await _wait(0.6)
			same([m.window.tin.paper, m.window.tin._paper_parts.any(func(p: Dictionary) -> bool: return p.id == "row " + id)], ["list", true], "without the manager it shows %s, too" % id)
	m.show_({"has_manager": true, "mission": {}})


func test_put_away() -> void:
	var before := _on("tag")
	_click(before)
	same([m.window.is_open, m.heard], [false, [["opened", false]]], "a press on the tag puts it away")
	await _frames(3)
	var after := _on("tag")
	same([after.x < before.x + 12.0, after.x > before.x - 12.0, after.y > before.y + 200.0], [true, true, true], "the tag goes down with it, in the same place on the tin (%s, %s)" % [before, after])
	var screen: Vector2 = m.get_viewport().get_visible_rect().size
	var tag: Rect2 = m.window.tin.rect_of("tag")
	same([tag.size.y >= 24.0, m.window.tin.position.y + tag.end.y <= screen.y - 5.0, m.window.tin.position.x + tag.end.x <= screen.x - 5.0], [true, true, true], "easy to hit, and not where the camera moves")
	m.battle.clear()
	_click(m.window.tin.position + Vector2(60, 200))
	_roll(m.window.tin.position + Vector2(200, 150), 1)
	same(_reached(), 4, "where the tin was is the battle again")
	_move(after)
	await _wait(0.8)
	same([m.window.is_open, m.window.tin.tip], [false, ""], "nothing comes up only because the mouse passes")
	_click(after)
	same(m.window.is_open, true, "a press on the tag brings it back")
	await _frames(2)
	_click(_on("handle"))
	same(m.window.is_open, false, "the handle does the same (%s)" % m.window.tin.part_at(_on("handle") - m.window.tin.position))
	await _frames(2)
	_click(_on("handle"))
	same(m.window.is_open, true, "and back")
	m.window.toggle()
	m.window.toggle()
	same(m.window.is_open, true, "J twice")


func test_slip() -> void:
	m.show_({"song": {"title": "Low sun", "at": 0.0, "seconds": 100.0}})
	same(m.window.tin.slip, "", "open, a new song needs no slip")
	m.window.set_open(false)
	m.show_({"song": {"title": "Low sun", "at": 1.0, "seconds": 100.0}})
	same(m.window.tin.slip, "", "nor does the same song")
	m.show_({"song": {"title": "The Chapel", "at": 0.0, "seconds": 100.0}})
	same(m.window.tin.slip, "Winter road 49.5 · The Chapel", "put away, it says its name")
	await _frames(2)
	_click(m.window.tin.position + Vector2(-60, 0) + Vector2(0, _on("tag").y - m.window.tin.position.y))
	same(_reached(), 2, "a click goes through the slip")
	m.window.tin.slip = ""
	m.show_({"mission": {"state": "asks", "title": "The Last Truck", "locked": false, "hides": false}})
	m.show_({"song": {"title": "Low sun", "at": 0.0, "seconds": 100.0}})
	same(m.window.tin.slip, "", "no new song's name over a question")
	m.show_({"mission": {}})
	m.show_({"song": {"title": "The Chapel", "at": 0.0, "seconds": 100.0}})
	await _wait(4.2)
	same(m.window.tin.slip, "", "for four seconds")
	m.window.has_slips = false
	m.show_({"song": {"title": "Low sun", "at": 0.0, "seconds": 100.0}})
	same(m.window.tin.slip, "", "unless the player doesn't want it")
	m.window.volume_changed()
	same(m.window.tin.slip, "Your music 65", "the volume by a key")


func test_mission() -> void:
	var mission := {"state": "asks", "title": "The Last Truck", "locked": false, "hides": false}
	m.window.set_open(false)
	m.show_({"mission": mission.duplicate()})
	await _frames(3)
	same([m.window.is_open, m.window.tin.paper, m.heard], [false, "ask", []], "a question comes up as its paper alone")
	same(m.window.covers(_on("let it")), true, "and can be pressed")
	same(m.window.tin.paper, "ask", "a question stays")
	m.window.note("Something", "else")
	same(m.window.close_paper(), false, "Esc isn't an answer")
	m.window.tin.every = false
	await _wait(0.6)
	_click(_on("every"))
	same(m.window.tin.every, true, "the tick")
	m.heard.clear()
	_click(_on("let it"))
	same(m.heard, [["let it", true]], "Let it, for every mission")
	await _frames(3)
	same([m.window.is_open, m.window.tin._paper_is_there()], [false, false], "then the paper goes")
	m.window.toggle()
	await _wait(0.6)
	m.heard.clear()
	_click(_on("take back"))
	same([_said(), m.window.tin.paper], [["take back"], "given"], "Take back")
	await _wait(0.6)
	_click(_on("let it again"))
	same(_said(), ["take back", "let it"], "and once more")


func test_locked() -> void:
	m.show_({"mission": {"state": "steers", "title": "The Last Truck", "locked": true, "hides": false}})
	await _frames(2)
	_roll(_on("dial"), 1)
	_move(_dial(-60.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	_move(_dial(-30.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, false, _at)
	same(_said(), [], "the dial rests while a mission holds it")
	_roll(_on("volume"), 1)
	same(_said(), ["volume"], "the volume always works")


func test_hidden() -> void:
	m.show_({"mission": {"state": "steers", "title": "The Last Truck", "locked": false, "hides": true}})
	await _frames(2)
	same(m.window.is_seen(), false, "a mission can hide it")
	_click(_on("pause"))
	same([_said(), _reached()], [[], 2], "and then it is really gone")
	m.window.toggle()
	same([m.window.is_seen(), m.window.is_open], [true, true], "J brings it back all the same")


func test_notes() -> void:
	m.window.note("One", "first")
	m.window.note("Two", "second")
	await _frames(3)
	same([m.window.tin.paper, m.window.tin.note.head], ["note", "One"], "a note")
	await _wait(0.6)
	_click(_on("note"))
	await _frames(3)
	same(m.window.tin.note.head, "Two", "a press closes it, and the next one comes")
	m.show_({"mission": {"state": "asks", "title": "The Last Truck", "locked": false, "hides": false}})
	same(m.window.tin.paper, "ask", "a question goes before it")


func test_station_that_is_gone() -> void:
	m.show_({"tuned": "auto", "at": 29.0, "on": "ambience", "missing": "Gravel Rock"})
	await _wait(1.0)
	same(m.window.tin.paper, "", "at first nothing is said, its mod may still be loading")
	m.window._missing_for = 7.9
	await _wait(0.3)
	same([m.window.tin.paper, m.window.tin.note], ["note", {"head": "Gravel Rock isn't there", "body": "Auto plays Ambience instead."}], "then once")
	m.window._missing_for = 7.9
	await _wait(0.3)
	same(m.window._notes, [], "and not again")


func test_needle_by_key() -> void:
	m.window.is_calm = false
	m.show_({"tuned": "trench", "at": 57.7})
	await _frames(2)
	var on_the_way: float = m.window.tin.needle
	await _wait(0.5)
	same([on_the_way < m.window.dial.angle(57.7) - 1.0, is_equal_approx(m.window.tin.needle, m.window.dial.angle(57.7))], [true, true], "the needle takes a moment")


func test_dial_numbers() -> void:
	var dial: RefCounted = m.window.dial
	for f in [29.0, 42.5, 43.1, 50.0, 57.7, 64.0]:
		same(absf(dial.at(dial.angle(f)) - f) < 0.001, true, "%.1f there and back" % f)
	dial.use([m._place("x", "Far", 87.5), m._place("y", "Low", 30.0)])
	same([dial.angle(87.5) <= 136.0, dial.angle(30.0) >= -104.0], [true, true], "stations far out have a place, too")


func test_sizes() -> void:
	for size_ in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(2560, 1440), Vector2i(1024, 768), Vector2i(2560, 1080)]:
		for larger in [0.8, 1.0, 1.5]:
			m.get_window().size = size_
			m.window.size = larger
			m.window.place()
			await _frames(2)
			var screen: Vector2 = m.get_viewport().get_visible_rect().size
			var tin: Control = m.window.tin
			same(Rect2(Vector2.ZERO, screen).encloses(Rect2(tin.position, tin.size)), true, "all of it on the screen at %s, size %s" % [size_, larger])
			m.heard.clear()
			_click(_on("pause"))
			same(_said(), ["pause"], "and it can be pressed")


func test_rough() -> void:
	# Anything at any moment: what is shown changes in the middle of a press, too. A mistake in a script fails the check.
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	m.window.is_calm = false
	var down := false
	for i in 1500:
		match dice.randi() % 12:
			0: m.window.toggle()
			1: m.window.note("Note %d" % i, "with a line below it that is long enough for two")
			2: m.show_({"mission": [{}, {"state": ["asks", "steers", "given", "no"][dice.randi() % 4], "title": "Mission", "locked": dice.randf() < 0.3, "hides": dice.randf() < 0.2}][dice.randi() % 2]})
			3:
				var places := []
				for n in dice.randi() % 9:
					places.append(m._place("p%d" % n, "Station %d" % n, 31.0 + n * 7.0 * dice.randf(), ["", "mission", "Another mod"][dice.randi() % 3]))
				m.show_({"places": places, "tuned": ["auto", "", "p0"][dice.randi() % 3] if places.size() > 0 else "auto", "on": "p1", "strength": dice.randf()})
			4: m.show_({"song": [{}, {"title": "Song %d" % i, "at": dice.randf() * 100.0, "seconds": dice.randf() * 100.0}][dice.randi() % 2], "paused": dice.randf() < 0.5, "volumes": [{"music": 0.0}, {"music": 40.0, "voices": 90.0, "sounds": 10.0}][dice.randi() % 2]})
			5: m.window.set_through(dice.randf() < 0.3)
			6: m.window.close_paper()
			7: m.window.volume_changed()
			_:
				var to: Vector2 = m.window.tin.position + Vector2(dice.randf_range(-20, 320), dice.randf_range(-10, 300)) * m.window.tin.k
				if dice.randf() < 0.3:
					_roll(to, 1 if dice.randf() < 0.5 else -1)
				else:
					_move(to)
					if dice.randf() < 0.7:
						down = not down
						_button(MOUSE_BUTTON_LEFT, down, to)
		if i % 6 == 0:
			await _frames()
	m.window.set_through(false)
	_button(MOUSE_BUTTON_LEFT, false, _at)
	m.window.make_room(false)
	m.show_({"mission": {}, "volumes": {"music": 50.0}})
	m.window.set_open(true)
	await _wait(0.4)
	m.heard.clear()
	_click(_on("pause"))
	same(_said(), ["pause"], "after 1500 random things the keys still work")


func test_mission_music_without_a_name() -> void:
	m.show_({"mission": {"state": "steers", "title": "The Last Truck"}, "song": {}})
	same(m.window.tin._glass_text().big, m.words.say("mission.music"), "a mission's music without a name isn't called a station without songs")


func test_few_stations_all_have_names() -> void:
	var places := [m._place("a", "Ambience", 45.0), m._place("b", "Winter road", 49.5), m._place("c", "Old brass", 55.5)]
	for on in ["auto", "a", "b", "c"]:
		m.show_({"places": places, "tuned": on, "on": "a"})
		await _frames()
		same(m.window.tin._names.size(), 4, "with %s on, Auto and three stations all stand on the dial" % on)


func test_middle_of_the_cap() -> void:
	var middle: Vector2 = m.window.tin.position + m.window.look.point("dial") * m.window.tin.k
	var from: float = m.window.tin.needle
	_move(_dial(90.0, 30.0))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	for x in [20.0, 10.0, 3.0, 1.0]:
		_move(middle + Vector2(x, 0) * m.window.tin.k)
	for y in [1.0, 3.0, 5.0]:
		_move(middle + Vector2(-2.0, y) * m.window.tin.k)
	_move(middle + Vector2(-20.0, 0) * m.window.tin.k)
	_button(MOUSE_BUTTON_LEFT, false, _at)
	same(absf(m.window.tin.needle - from) < 1.0, true, "straight across the middle turns nothing")


func test_at_the_left_edge() -> void:
	m.window.place_of = func(_size: Vector2, screen: Vector2, _edge: Vector2) -> Vector2: return Vector2(4, screen.y - _size.y - 2)
	m.show_({"mission": {"state": "asks", "title": "The Last Truck", "locked": false, "hides": false}})
	m.window.place()
	m.window.set_open(false)
	await _wait(0.7)
	var yes := _on("let it")
	same(yes.x > m.window.tin.position.x + 300.0 * m.window.tin.k, true, "with no room on the left, the question stands on the right")
	m.heard.clear()
	_click(yes)
	same(_said(), ["let it"], "and can be answered")


func test_mark_of_the_game() -> void:
	var tin: Control = m.window.tin
	var mark: float = tin.dial.angle(tin.dial.GAME)
	same([tin.is_at_game_mark(_dial(mark, 70.0) - tin.position), tin.is_at_game_mark(_dial(mark + 10.0, 70.0) - tin.position)], [true, false], "the dotted mark says what it is")


func test_told_the_same_while_turning() -> void:
	_move(_dial(20.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	_move(_dial(25.0, 40.0))
	m.window.make_room(false)
	m.show_({"mission": {"state": "given", "title": "The Last Truck"}})
	_move(_dial(40.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, false, _at)
	same(_said(), ["turn_to", "turn_to"], "the hand keeps the cap, whatever is told meanwhile")


func test_tip_goes_with_its_part() -> void:
	_move(_on("stations"))
	await _wait(1.2)
	same(m.window.tin.tip != "", true, "the strip says what it is for")
	m.window.toggle()
	await _wait(0.4)
	same([m.window.tin.hover, m.window.tin.tip], ["", ""], "put away by the key, its tip goes, too")


func test_needle_shows_the_mission() -> void:
	var dial_: RefCounted = m.window.dial
	m.show_({"mission": {"state": "steers", "title": "The Last Truck", "at": 53.0}})
	await _wait(0.05)
	same(is_equal_approx(m.window.tin.needle, dial_.angle(53.0)), true, "while a mission steers, the needle stands at its place")
	same(m.window.tin._names.any(func(one: Dictionary) -> bool: return one.name == "The Last Truck"), true, "with its name on the dial")
	same(m.window.tin.rows().size(), 5, "but not among the stations, if it brought none")
	_do_turn(5.0)
	same(m.heard[0][1] > 53.0 and m.heard[0][1] < 54.0, true, "the hand turns on from there (%s)" % m.heard[0][1])
	m.show_({"mission": {"state": "given", "title": "The Last Truck"}, "at": 49.5})
	await _wait(0.05)
	same(is_equal_approx(m.window.tin.needle, dial_.angle(49.5)), true, "taken back, it stands where the player had it")


func _do_turn(by: float) -> void:
	m.heard.clear()
	_move(_dial(150.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	_move(_dial(150.0 + by, 40.0))
	_button(MOUSE_BUTTON_LEFT, false, _at)


func test_without_auto() -> void:
	m.window.open()
	m.show_({"has_auto": false})
	await _wait(0.05)
	var named := func() -> bool: return m.window.tin._names.any(func(one: Dictionary) -> bool: return one.id == "auto")
	same([named.call(), m.window.tin.rows().size()], [false, 4], "switched off, Auto is neither on the dial nor in the list")
	m.heard.clear()
	_move(_dial(0.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	for i in 12:
		_move(_dial(-15.0 * (i + 1), 40.0))
	_button(MOUSE_BUTTON_LEFT, false, _at)
	same(is_equal_approx(m.heard[-1][1], m.window.dial.low), true, "all the way to the left the band ends, at %s" % m.heard[-1][1])
	m.show_({"has_auto": false, "at": 42.6, "tuned": "", "on": ""})
	m.heard.clear()
	_roll(_dial(150.0, 40.0), -1, true)
	same(m.heard[-1][1] >= m.window.dial.low, true, "and the wheel doesn't go further")
	same(m.window.tin._glass_text().get("left", ""), "", "on the glass, nothing is named to the left")
	m.show_({"has_auto": true})
	await _wait(0.05)
	same(named.call(), true, "switched on again, it is back")


func test_name_when_the_needle_is_near() -> void:
	var many := range(15).map(func(i: int) -> Dictionary: return m._place("s%d" % i, "Station %d" % i, 43.0 + i * 1.4))
	m.show_({"places": many, "tuned": "s5", "on": "s5", "at": 50.0})
	await _wait(0.05)
	var named := func() -> Array: return m.window.tin._names.map(func(one: Dictionary) -> String: return one.id)
	var without: Array = many.filter(func(one: Dictionary) -> bool: return not one.id in named.call())
	same(without.size() > 3, true, "with fifteen stations not every name has room")
	var there: Array = named.call()
	var with: Dictionary = many.filter(func(one: Dictionary) -> bool: return one.id in there)[0]
	m.show_({"places": many, "tuned": "", "on": "", "at": with.dial + 0.4})
	await _wait(0.05)
	same(named.call(), there, "the needle passes one with a name: nothing moves")
	for one in without:
		m.show_({"places": many, "tuned": "", "on": "", "at": one.dial - 0.5})
		await _wait(0.02)
		same(one.id in named.call(), true, "near %s its name appears" % one.name)


func test_catching_a_station_by_hand() -> void:
	var many := range(15).map(func(i: int) -> Dictionary: return m._place("s%d" % i, "Station %d" % i, 31.5 + i * 4.0))
	m.show_({"places": many, "tuned": "", "on": "", "at": 45.0})
	await _wait(0.05)
	var dial_: RefCounted = m.window.dial
	for off: float in [-1.8, 1.8]:
		same(dial_.caught(dial_.angle(47.5) + off, many), 47.5, "a little beside a station (%s degrees) the cap clicks in" % off)
	same(dial_.caught(dial_.angle(45.5), many) == 45.5, true, "between two it doesn't")
	m.heard.clear()
	_move(_dial(0.0, 40.0))
	_button(MOUSE_BUTTON_LEFT, true, _at)
	for i in 90:                             # slowly, degree by degree
		_move(_dial(float(i + 1), 40.0))
	_button(MOUSE_BUTTON_LEFT, false, _at)
	var places: Array = many.map(func(one: Dictionary) -> float: return one.dial)
	var clean := places.filter(func(place: float) -> bool: return m.heard.any(func(one: Array) -> bool: return one[1] == place))
	same(clean.size() >= 5, true, "turned slowly by hand, every station on the way is heard clean (%s)" % clean.size())


# However long its name is, the question leaves the glass alone and both sentences stay whole.
func test_long_mission_name() -> void:
	var glass: Rect2 = m.window.look.rect("glass")
	for title in ["The Long Way Home Across the Frozen River at the Edge of the Map", "Donaudampfschifffahrtsgesellschaftskapitänswitwenrente", "Д".repeat(60)]:
		for state in ["asks", "steers"]:
			m.show_({"mission": {"state": state, "title": title, "locked": false, "hides": false}})
			await _frames(2)
			var tin: Control = m.window.tin
			same(tin._paper_rect.position.y >= glass.end.y, true, "%s, %s: the glass stays free (%.0f)" % [state, title.left(12), tin._paper_rect.position.y])
			var text: String = tin._with_mission("mission." + state, 12.0 if state == "asks" else 11.0, 103.0, 3)
			same(["…" in text, text.ends_with("music.") or text.begins_with("Steered by")], [true, true], "dots where the name is cut: " + text)
	m.show_({"mission": {"state": "asks", "title": "The Last Truck", "locked": false, "hides": false}})
	same(m.window.tin._with_mission("mission.asks", 12.0, 152.0, 2), "The Last Truck has its own music.", "a short one stays whole")
