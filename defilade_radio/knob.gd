extends Control
## The tuning knob: turned freely by the mouse around its middle, or by the wheel in small steps.

signal turned(by: float)             # on the dial

const ONE_TURN := 12.0               # how much of the dial goes by in a full turn
const WHEEL := 0.25

var angle := 0.0
var _last := 0.0
var _held := false


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE      # the arrows and the space bar belong to the game
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_held = e.pressed
			_last = (e.position - size / 2.0).angle()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_turn(WHEEL if e.button_index == MOUSE_BUTTON_WHEEL_UP else -WHEEL)
		accept_event()
	elif e is InputEventMouseMotion and _held:
		var now: float = (e.position - size / 2.0).angle()
		_turn(angle_difference(_last, now) / TAU * ONE_TURN)
		_last = now
		accept_event()


func _turn(by: float) -> void:
	angle = wrapf(angle + by / ONE_TURN * TAU, 0.0, TAU)
	queue_redraw()
	turned.emit(by)


func _draw() -> void:
	var r := minf(size.x, size.y) / 2.0
	draw_circle(size / 2.0, r, Color("2a3038"))
	draw_line(size / 2.0, size / 2.0 + Vector2.from_angle(angle - PI / 2.0) * r * 0.85, Color("f0f2f5"), 3.0, true)
