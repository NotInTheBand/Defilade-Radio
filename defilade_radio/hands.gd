extends Node
## The radio's key. Tapped it opens the window. Held: the wheel, up and down are the volume, left and right the station. With Shift: the
## next song. While a mission asks for the radio, held with 1 it says yes and with 2 no.
## It hears before the game's camera and commands do, and keeps from them only what was meant for the radio.

signal tapped
signal next_song
signal louder(steps: int)
signal tuned(steps: int)
signal held(yes: bool)
signal answered(yes: bool)           # to a mission's question

const TAP := 0.25

var is_ours := func(e: InputEventKey) -> bool: return e.keycode == KEY_J     # beside.gd knows better: another key, or somebody else's
var is_typing := Callable()
var is_asked := Callable()           # whether a mission waits for an answer
var window: CanvasLayer              # window/window.gd

var _down := false
var _held_key := KEY_NONE            # which one it was: letting go counts, whoever the key belongs to by then
var _since := 0
var _used := false                   # something was done meanwhile, so letting go isn't a tap
var _is_held := false
var _esc := false                    # this press of Esc was ours, so letting go is, too
var _answered := 0                   # 1 or 2, until that key is up again
var _drag := false                   # a button went down beside our window


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_seconds: float) -> void:
	if _down and not _is_held and Time.get_ticks_msec() - _since > TAP * 1000.0:
		_is_held = true
		held.emit(true)


func _notification(what: int) -> void:
	# Whoever goes to another window lets go of the key there, and we never hear of it.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_answered = 0
		_let_go(true)


func _input(e: InputEvent) -> void:
	if _down and e is InputEventKey and e.keycode == _held_key:
		if not e.pressed:
			_let_go(false)
		_take()                              # it also repeats itself while it is held
		return
	if e is InputEventKey and e.pressed and not (e.echo or e.ctrl_pressed or e.alt_pressed or e.meta_pressed) \
			and not (is_typing.is_valid() and is_typing.call()) and is_ours.call(e):
		_take()
		if e.shift_pressed:
			next_song.emit()
			return
		_down = true
		_held_key = e.keycode
		_used = false
		_since = Time.get_ticks_msec()
	elif _down and e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_used = true
		_take()
		if e.pressed:
			louder.emit(1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
	elif _down and e is InputEventKey and e.keycode in [KEY_LEFT, KEY_RIGHT]:
		_used = true
		_take()
		if e.pressed and not e.echo:
			tuned.emit(1 if e.keycode == KEY_RIGHT else -1)
	elif _down and e is InputEventKey and e.keycode in [KEY_UP, KEY_DOWN]:
		_used = true
		_take()
		if e.pressed:
			louder.emit(1 if e.keycode == KEY_UP else -1)
	elif _answered > 0 and e is InputEventKey and _digit(e) == _answered and (e.echo or not e.pressed):
		_take()                              # the rest of that press, although nobody asks any more
		if not e.pressed:
			_answered = 0
	elif _down and e is InputEventKey and _digit(e) > 0:
		_used = true                         # also a moment too late for an answer, that wasn't a tap
		if not is_asked.is_valid() or not is_asked.call():
			return                           # the game's
		_take()
		if e.pressed and not e.echo:
			_answered = _digit(e)
			if not window.is_paper_new():        # nobody can have read a question that has just come
				answered.emit(_answered == 1)
	elif e is InputEventKey and e.keycode == KEY_ESCAPE:
		# Closes the card with the stations, if it is there. Otherwise Esc is the game's.
		if e.pressed and not e.echo and window.close_paper():
			_esc = true
		if _esc:
			_take()
			_esc = e.pressed
	elif e is InputEventMouseButton and e.button_index <= MOUSE_BUTTON_MIDDLE:
		# A frame drawn around soldiers mustn't get stuck on our window: while a button is down that went down beside it, it isn't there.
		if e.pressed and not window.covers(e.position):
			_drag = true
		elif not e.pressed:
			_drag = false
		window.set_through(_drag)


# 1 or 2, else 0. By its place: a French keyboard has other signs there.
static func _digit(e: InputEventKey) -> int:
	for i in [1, 2]:
		if e.physical_keycode == KEY_0 + i or e.physical_keycode == 0 and e.keycode == KEY_0 + i or e.keycode == KEY_KP_0 + i:
			return i
	return 0


func _take() -> void:
	get_viewport().set_input_as_handled()


func _let_go(quietly: bool) -> void:
	if not _down:
		return
	_down = false
	if _is_held:
		held.emit(false)
	elif not _used and not quietly:
		tapped.emit()
	_is_held = false
