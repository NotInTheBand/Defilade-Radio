extends CanvasLayer
## The radio on the game's screen: what is open, what the mouse does to it, and where it stands. What it looks like is in tin.gd, and
## what any of it means for the music is in main.gd, which hears `said` and answers with the next `show_(view)`.
##
## show_ gets, as often as anybody likes (the same view again costs next to nothing):
##   part: "menu", "before", "battle" or "end"      at: the needle's place      tuned: "auto", a station's id, or "" for static
##   strength: 0 to 1      places: [{id, name, dial, from: "", "mission" or the name of a mod}]      on: the station that plays, also on Auto
##   song: {} or {title, at, seconds}      paused      volumes: {music, voices, sounds}, 0 to 100. Only those that are there are shown
##   mission: {} or {state: "asks", "steers", "given" (taken back) or "no", title, locked, hides, at (its place on the dial while it steers)}      has_manager      key: "J"
##   has_auto: false once the player has switched Auto off
##   missing: "" or the name of the station that Auto should play and that is gone (on is the one that plays instead)
##   others: "" or the mod whose own music plays instead of Auto
##
## said: turn_to (a place, 29.0 is Auto), station (id), back, forward, next, pause, volume ({which, to}), let it and keep my music (true:
## for every mission), take back, opened (true or false).

signal said(what: String, value: Variant)

const LAYER := 50                    # above the game's menus, below the pages of our other mods and every question about mods
const SIZE := 1.045                  # on a screen of 1600 x 900. With it the tin fits below three rows of the game's panel for building
const LARGEST := 1.23                # on a small one. Where it doesn't fit, beside.gd finds a place next to the panel
const WIDEST := 0.298                # of the screen. A larger one would lie over the words in the middle of its lower edge
const ABOVE := 7.0                   # so far the tag reaches above the frame
const SLIDE := 0.18                  # seconds
const TURN := 0.25                   # seconds the needle takes to a station that was chosen by a key
const VOLUMES_STAY := 2.0
const NOTE_STAYS := 6.0
const GIVEN_STAYS := 8.0
const ASKS_FOR := 45.0               # beside a radio that is put away a question goes after that. No answer is no
const SLIP_STAYS := 4.0
const READABLE := 1.045              # smaller than this, in pixels for each unit of the frame, nobody could read it
const TIP_AFTER := 0.6
const PAPER_RESTS := 0.5             # seconds in which a paper that has just come takes no press: that one was meant for what lay there before
const MISSING_FOR := 8.0            # seconds. At the start the mods with stations come after us
const SAME_PLACE := 8.0
const MIDDLE := 6.0                  # around the middle of cap and volume knob, where nothing can be turned
const WHEEL := 0.1                   # on the dial, with Shift five times as much
const LOUDER := 5.0
const HISS := 0.12                   # seconds between two pictures of static
const PARTS_SAY := {"back": "tip.back", "forward": "tip.forward", "next": "tip.next", "volume": "tip.volume", "stations": "tip.stations", "dial": "tip.knob"}     # the tag on the handle says by itself what it does

var is_open := true
var is_calm := false                 # nothing slides
var size := 1.0                      # the player's own wish, 0.8 to 1.5
var has_slips := true                # put away, a new song shows its name for a moment
var place_of := Callable()           # (size, screen, margin) -> where its upper left corner goes. Without one: the lower right corner

var tin: Control
var look: RefCounted
var dial: RefCounted
var say := Callable()
var _view := {}
var _song_at := -1.0
var _rest_from := 0.0                # seconds since the last view, for the time of the song
var _held := ""                      # the part the mouse went down on
var _mouse_at := Vector2.ZERO         # on the tin
var _last := 0.0
var _last_at := Vector2.ZERO         # the same as a place in the tin
var _turned_to := 0.0                # degrees, while the cap is held
var _louder_to := 0.0
var _moved := false
var _volumes_left := 0.0
var _paper_left := 0.0
var _paper_rests := 0.0
var _pressed_paper := Vector2(-100, -100)     # where a paper was pressed or called up. A second press there means the same as the first
var _missing_for := 0.0
var _told_missing := ""
var _notes := []
var _asked_for := 0.0
var _slip_left := 0.0
var _brought_back := false           # the player wants to see it although a mission hides it
var _given_seen := false
var _is_aside := false
var _hover_for := 0.0
var _hissed := 0.0
var _is_ready := false


## `scripts` has "look", "dial" and "tin", because DefiladeSE loads them. `words` says a text by its key.
func build(scripts: Dictionary, folder: String, words: Callable) -> void:
	layer = LAYER
	say = words
	look = scripts.look.new()
	look.load_from(folder)
	if look.spots.is_empty():
		return                           # without its measures there is no tin. The radio plays on, and J still tunes
	dial = scripts.dial.new()
	tin = scripts.tin.new()
	add_child(tin)
	tin.build(look, dial, words)
	tin.gui_input.connect(_mouse)
	tin.mouse_exited.connect(_leave)
	get_viewport().size_changed.connect(place)
	_is_ready = true
	visible = false
	set_process(false)


func show_(view: Dictionary) -> void:
	if not _is_ready:
		return
	var first := _view.is_empty()
	view.merge({"has_auto": true})           # whoever says nothing about it has Auto
	var before: Dictionary = _view.get("mission", {})
	if not first and not is_open and _now_playing(view) != _now_playing(_view):
		_show_slip(_now_playing(view))
	_view = view
	if not view.song.has("at") or view.song.at != _song_at:     # whoever says the same second twice hasn't looked again
		_song_at = view.song.get("at", -1.0)
		_rest_from = 0.0
	tin.view = view.duplicate()
	tin.view.song = view.song.duplicate()
	if not view.volumes.has(tin.which):
		tin.which = "music"
	var band := [dial.low, dial.high, dial.has_auto]
	var held_at: float = dial.at(_turned_to)
	dial.use(view.places, view.has_auto)
	if _held == "dial" and band != [dial.low, dial.high, dial.has_auto]:
		_turned_to = dial.angle(held_at)     # the dial grew under the hand: it keeps its number
	if first:
		tin.needle = _wanted_needle()
		tin.is_open = is_open
		tin.out = 1.0 if is_open else 0.0
		visible = true
		set_process(true)
	_mission(before)
	place()


# --- Open and away ---------------------------------------------------------------------------------------------

## The key. A radio that a mission hides comes back by it, too.
func toggle() -> void:
	if _hidden_by_mission():
		_brought_back = true
		open()
	elif is_open:
		put_away()
	else:
		open()


func open() -> void:
	if not is_open:
		is_open = true
		said.emit("opened", true)
	_paint()


func put_away() -> void:
	_let_go()
	if tin != null and tin.paper == "list":
		_set_paper("")
	if is_open:
		is_open = false
		said.emit("opened", false)
	_paint()


## The way it was left, when the game starts or a battle begins. Tells nobody.
func set_open(yes: bool) -> void:
	is_open = yes
	_paint()


func _hidden_by_mission() -> bool:
	return _view.get("mission", {}).get("hides") == true and not _brought_back


## Another mod needs the whole screen for a while. The music plays on.
func make_room(yes: bool) -> void:
	if yes == _is_aside:
		return                               # said again and again, also while the hand turns the cap
	_is_aside = yes
	_let_go()
	_paint()


## Whether anything of it is on the screen.
func is_seen() -> bool:
	return visible and tin != null and tin.visible


## Whether a point of the screen is on the radio, exactly: beside its edges everything belongs to the game.
func covers(at: Vector2) -> bool:
	return is_seen() and tin.part_at(at - tin.position) != ""


## Lets the mouse through to the battle, and takes it again. While a button is down that went down beside the radio, the radio isn't there.
func set_through(yes: bool) -> void:
	if tin == null:
		return
	if yes:
		close_paper()
	tin.let_through(yes)


## Closes the card with the stations. True if it was there, so that Esc isn't the game's this once.
func close_paper() -> bool:
	if tin == null or not is_open or tin.paper != "list":
		return false
	_set_paper("")
	_paint()
	return true


## Asked again and again, because the game's panel beside it grows and goes.
func place() -> void:
	if not is_inside_tree():
		return                               # the game closes. There is no screen any more, and asking for it would crash
	if not _is_ready or _held != "" or _view.is_empty():
		return
	var screen := get_viewport().get_visible_rect().size
	# On a small screen everything of the game shrinks. The radio shrinks less, or nobody could read it.
	var pixels := get_viewport().get_screen_transform().get_scale().y
	tin.pixels = pixels
	var normal := clampf(1.0 / maxf(pixels, 0.1), SIZE, LARGEST)
	tin.k = minf(maxf(normal * size, minf(normal, READABLE / maxf(pixels, 0.1))), minf(maxf(normal, screen.x * WIDEST / 300.0), screen.y / 280.0 * 0.9))
	var above := Vector2(0, ABOVE * tin.k)
	var whole: Vector2 = tin.frame() * tin.k + above
	var edge := Vector2(24, 62) if _view.get("part") == "menu" else Vector2(6, 2)
	var at := screen - whole - edge
	if place_of.is_valid():
		var wish: Variant = place_of.call(whole, screen, edge)
		if wish is Vector2:
			at = wish
	tin.position = at.clamp(Vector2.ZERO, (screen - whole).max(Vector2.ZERO)).round() + above.round()
	tin.room = tin.position.x / tin.k
	tin.drop = maxf((screen.y - tin.position.y) / tin.k - look.spots.looks_out, 0.0)
	_paint()


## Whether what lies on a paper came only just now, also for an answer by key.
func is_paper_new() -> bool:
	return _paper_rests > 0.0


# --- What a mission wants ------------------------------------------------------------------------------------------

func _mission(before: Dictionary) -> void:
	var now: Dictionary = _view.mission
	var state: String = now.get("state", "")
	if state != before.get("state", "") or now.get("title") != before.get("title"):
		tin.every = false
		_given_seen = false
		_paper_rests = PAPER_RESTS           # another question on the same paper is a new one, too
		if state == "asks":
			_asked_for = 0.0
			tin.is_quiet = false             # put away, the question comes up as its paper alone
	if state == "":
		_brought_back = false
	match state:
		"asks": _set_paper("ask")
		"steers":
			if tin.paper != "list":
				_set_paper("steers")
		"given":
			if not _given_seen:
				_given_seen = true
				_set_paper("given", GIVEN_STAYS)
		_:
			if tin.paper in ["ask", "steers", "given"]:
				_set_paper("")


## One quiet line on a paper. It waits while a mission asks something, and goes by itself.
func note(head: String, body: String) -> void:
	if _is_ready and not is_open:
		_show_slip(head, true)               # the rest of it waits until the radio is brought up
	if _notes.size() < 3 and not _notes.any(func(one: Dictionary) -> bool: return one.head == head):
		_notes.append({"head": head, "body": body})


# What a radio that is put away has to tell: "Winter road 49.5 · The Chapel".
func _now_playing(view: Dictionary) -> String:
	var out := ""
	if view.mission.get("state") == "steers":
		out = view.mission.title
	elif view.tuned == "":
		return ""
	elif view.tuned == "auto":
		out = say.call("auto")
	else:
		for place in view.places:
			if place.id == view.tuned:
				out = "%s %.1f" % [place.name, place.dial]
	return out + (" · " + view.song.title if view.song.has("title") else "")


func _show_slip(text: String, always := false) -> void:
	if tin.paper == "ask" and not is_open and not tin.is_quiet and not always:
		return                               # the question lies there
	if text != "" and (has_slips or always):
		tin.slip = text
		_slip_left = SLIP_STAYS


func _set_paper(which: String, stays := 0.0) -> void:
	if which == "" and _view.get("mission", {}).get("state") == "steers":
		which = "steers"                 # as long as it steers
	if tin.paper != which:
		tin.paper = which
		_paper_left = stays
		_paper_rests = PAPER_RESTS


# --- The mouse --------------------------------------------------------------------------------------------------------

func _mouse(e: InputEvent) -> void:
	if e is InputEventMouse:
		_mouse_at = e.position
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press(tin.part_at(e.position), e.position)
			else:
				_release(tin.part_at(e.position))
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_wheel(tin.part_at(e.position), 1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1, e.shift_pressed)
		tin.accept_event()
	elif e is InputEventMouseMotion:
		if _held != "" and not e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_let_go()                        # it was let go somewhere we didn't hear of
		if _held == "dial":
			_turn(e.position)
		elif _held == "volume":
			_louder(e.position)
		else:
			_hover(tin.part_at(e.position))
		tin.accept_event()


func _press(part: String, at: Vector2) -> void:
	_moved = false
	var again: bool = at.distance_to(_pressed_paper) < SAME_PLACE * tin.k
	if _paper_rests > 0.0 and (again or tin.is_on_paper(at)):
		if tin.paper == "list" and again:
			_set_paper("")                   # the same press again closes the card that it opened
			_paint()
		return
	_pressed_paper = at if part == "stations" or tin.is_on_paper(at) else Vector2(-100, -100)
	_held = part
	tin.pressed = part
	tin.tip = ""
	if part == "dial" or part.begins_with("name "):
		_last = tin.degrees(at)
		_last_at = at
		_turned_to = _wanted_needle()         # it may still be on its way there
		if part.begins_with("name "):
			_held = "dial"                   # a press on a name tunes it in, and dragging from there turns the cap
	elif part.begins_with("volume"):
		_show_volumes(part.trim_prefix("volume").strip_edges())
		_last = tin.knob_degrees(at)
		_last_at = at
		_louder_to = _view.volumes[tin.which]
	_paint()


func _release(part: String) -> void:
	var was: String = tin.pressed
	_held = ""
	tin.pressed = ""
	if was != "" and was == part and not _moved:
		_do(part)
	_hover(part)
	_paint()


## The game was left, or the radio went away while something was held.
func _let_go() -> void:
	_held = ""
	if tin != null:
		tin.pressed = ""
		tin.hover = ""
		tin.tip = ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_let_go()


## What a press on a part does. The keys can call it, too.
func _do(part: String) -> void:
	if part.begins_with("name ") or part.begins_with("row "):
		if part.begins_with("row "):
			_set_paper("")
		said.emit("station", part.substr(part.find(" ") + 1))
	match part:
		"back", "forward", "next", "pause", "take back": said.emit(part, null)
		"let it", "keep my music": said.emit(part, tin.every)
		"let it again":
			_set_paper("")
			said.emit("let it", false)
		"every": tin.every = not tin.every
		"stations": _set_paper("list" if tin.paper != "list" else "")
		"note": _set_paper("")
		"tag", "handle": toggle()
		"tin", "glass":
			if tin.paper == "list":
				_set_paper("")
	if part == "stations" and tin.paper == "list":
		_to_tuned()
	_paint()


# The card begins at the top, with Auto, as long as the station that is on can be seen there. Otherwise just above that one.
func _to_tuned() -> void:
	var all: Array = tin.rows()
	for i in all.size():
		if all[i].id == _view.tuned:
			tin.first_row = 0 if i < tin.rows_shown() else i - 1


func _turn(at: Vector2) -> void:
	var now: float = tin.degrees(at)
	var by := wrapf(now - _last, -180.0, 180.0)
	if _is_across("dial", at):
		by = 0.0
		_last = now
	if not _moved and absf(by) < 1.5:
		return                               # a press on a name isn't a turn
	_moved = true
	_last = now
	_turned_to = clampf(_turned_to + by, dial.stop() - 30.0, dial.FIRST + dial.BAND + 30.0)
	if _view.mission.get("state") == "steers" and _view.mission.get("locked") == true:
		return
	# Past the ends the hand goes on and the cap doesn't. Turned back, it takes hold where it stopped.
	_turned_to = clampf(_turned_to, dial.stop() - 1.0, dial.FIRST + dial.BAND + 1.0)
	tin.needle = clampf(_turned_to, dial.stop(), dial.FIRST + dial.BAND)
	var to: float = dial.caught(tin.needle, _view.places)
	tin.needle = dial.angle(to)
	said.emit("turn_to", to)


# Close to the middle a hair's breadth is half a turn. So a hand that goes across it turns nothing, and takes hold again on the other side.
func _is_across(what: String, at: Vector2) -> bool:
	var middle: Vector2 = look.point(what) * tin.k
	var near := Geometry2D.get_closest_point_to_segment(middle, _last_at, at)
	_last_at = at
	return near.distance_to(middle) < MIDDLE * tin.k


func _louder(at: Vector2) -> void:
	var now: float = tin.knob_degrees(at)
	if tin.pressed != "volume":
		return
	var by := wrapf(now - _last, -180.0, 180.0)
	if _is_across("knob", at):
		by = 0.0
		_last = now
	if not _moved and absf(by) < 2.0:
		return
	_moved = true
	_last = now
	_louder_to = clampf(_louder_to + by / 270.0 * 100.0, 0.0, 100.0)
	_set_volume(_louder_to)


func _wheel(part: String, way: int, fast: bool) -> void:
	if tin.paper != "list" and tin.is_on_paper(_mouse_at):
		part = "volume"                      # the knob may lie below it, and the volume always works
	if tin.paper == "list" and (part.begins_with("row ") or part in ["paper", "let it again"]):
		tin.first_row -= way
	elif part == "dial" or part.begins_with("name "):
		if not (_view.mission.get("state") == "steers" and _view.mission.get("locked") == true):
			var to := clampf(snappedf(_at() + way * WHEEL * (5.0 if fast else 1.0), 0.1), dial.left_end(), dial.high)
			if to < dial.low:                # nothing lies between Auto and the band, so one step takes the needle across
				to = dial.low if way > 0 else dial.left_end()
			said.emit("turn_to", to)
	elif part.begins_with("volume"):
		_show_volumes(part.trim_prefix("volume").strip_edges())
		_set_volume(_view.volumes[tin.which] + way * LOUDER)
	_paint()


## The three volumes on the glass, for a moment. Also when somebody holds the key and turns the wheel.
func _show_volumes(which := "") -> void:
	if tin.glass_mode != "volumes":
		tin.which = "music"
	tin.glass_mode = "volumes"
	if which != "":
		tin.which = which
	_volumes_left = VOLUMES_STAY


## The volume was changed by a key.
func volume_changed() -> void:
	if _is_ready:
		_show_volumes()
		if not is_open:
			_show_slip("%s %d" % [say.call("volume." + tin.which), roundi(_view.volumes[tin.which])], true)
		_paint()


func _set_volume(to: float) -> void:
	to = clampf(to, 0.0, 100.0)
	_volumes_left = VOLUMES_STAY
	_view.volumes[tin.which] = to
	tin.view.volumes = _view.volumes.duplicate()
	said.emit("volume", {"which": tin.which, "to": roundi(to)})


func _hover(part: String) -> void:
	if part != tin.hover:
		tin.hover = part
		tin.tip = ""
		_hover_for = 0.0
		tin.mouse_default_cursor_shape = Control.CURSOR_ARROW if part in ["", "tin", "paper", "glass"] else Control.CURSOR_POINTING_HAND
		_paint()


func _leave() -> void:
	if _held == "":
		_hover("")


# --- As time goes by ----------------------------------------------------------------------------------------------------

func _wanted_needle() -> float:
	return dial.angle(_at())


# The needle shows what is heard: a mission that steers has a place of its own.
func _at() -> float:
	return _view.mission.get("at", _view.at) if _view.mission.get("state") == "steers" else _view.at


func _process(seconds: float) -> void:
	_rest_from += seconds
	_paper_rests = maxf(_paper_rests - seconds, 0.0)
	var paint := false
	# Slide in and out.
	var out := 1.0 if is_open else 0.0
	if tin.out != out:
		tin.out = out if is_calm else move_toward(tin.out, out, seconds / SLIDE)
		paint = true
	# The needle follows the hand at once, and a key in a quarter of a second.
	var wanted := _wanted_needle()
	if _held != "dial" and not is_equal_approx(tin.needle, wanted):
		tin.needle = wanted if is_calm or absf(tin.needle - wanted) < 0.2 else lerpf(tin.needle, wanted, 1.0 - pow(0.02, seconds / TURN))
		paint = true
	if tin.glass_mode != "":
		_volumes_left -= 0.0 if _held.begins_with("volume") else seconds
		if _volumes_left <= 0.0:
			tin.glass_mode = ""
			paint = true
	_tell_missing(seconds)
	if _paper_left > 0.0 and is_open:
		_paper_left -= seconds
		if _paper_left <= 0.0:
			_set_paper("")
			paint = true
	if not _notes.is_empty() and tin.paper == "" and is_open:
		tin.note = _notes.pop_front()
		_set_paper("note", NOTE_STAYS)
		paint = true
	if tin.paper == "ask" and not is_open and not tin.is_quiet:
		_asked_for += seconds
		if _asked_for > ASKS_FOR and tin.hover == "":
			tin.is_quiet = true
			paint = true
	if tin.slip != "":
		_slip_left -= seconds
		if _slip_left <= 0.0:
			tin.slip = ""
			paint = true
	if tin.hover != "" and _held == "":
		_hover(tin.part_at(_mouse_at))       # a paper came over it, or the tin went down under a hand that stands still
	if tin.hover != "" and _held == "" and tin.tip == "":
		_hover_for += seconds
		if _hover_for > TIP_AFTER:
			tin.tip = _tip(tin.hover)
			paint = tin.tip != ""
	var static_: bool = _view.tuned == "" or _view.strength < 1.0
	if static_ and not is_calm:
		_hissed += seconds
		if _hissed > HISS:
			_hissed = 0.0
			tin.hiss_step += 1
			paint = true
	# The song's clock, between two views.
	if _view.song.has("at") and not _view.paused:
		var at: float = minf(_view.song.at + _rest_from, maxf(_view.song.seconds, _view.song.at))
		if int(at) != int(tin.view.song.at):
			tin.view.song.at = at
			paint = true
	if paint:
		_paint()


# Once for each station, or it would come back with every match.
func _tell_missing(seconds: float) -> void:
	var gone: String = _view.get("missing", "")
	_missing_for = _missing_for + seconds if gone != "" and gone != _told_missing else 0.0
	if _missing_for < MISSING_FOR:
		return
	_told_missing = gone
	for one in _view.places:
		if one.id == _view.on:
			note(say.call("note.no_station", {"station": gone}), say.call("note.no_station.about", {"other": one.name}))


func _tip(part: String) -> String:
	if part == "pause":
		return say.call("tip.play" if _view.paused else "tip.pause")
	if part == "dial" and tin.is_at_game_mark(_mouse_at):
		return say.call("tip.game")
	return say.call(PARTS_SAY[part], {"key": _view.key}) if PARTS_SAY.has(part) else ""


func _paint() -> void:
	if not _is_ready or _view.is_empty():
		return
	tin.is_open = is_open
	tin.visible = not _is_aside and not _hidden_by_mission()
	if tin.visible:
		tin.refresh()
	elif _held != "":
		_let_go()                            # it went away under the hand, so nobody will tell us when that lets go
