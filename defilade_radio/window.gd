extends CanvasLayer
## A plain window for the trial: what plays, a knob, next, pause, and what a mission asks. The finished one, the ammunition tin, takes its place.

signal said(what: String, value: Variant)

var box: Panel
var knob: Control
var title := Label.new()
var station := Label.new()
var question := Label.new()
var rows := VBoxContainer.new()
var buttons := {}
var room := Callable()                   # beside.gd: where there is room for a window of this size


func build(knob_script: GDScript) -> void:
	layer = 50                           # above the game's own menus (up to 48), below the pages of our other mods (from 51) and questions about mods
	box = Panel.new()
	box.size = Vector2(300, 230)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_force_pass_scroll_events = false       # or the camera zooms while the wheel turns over the window
	add_child(box)
	knob = knob_script.new()
	knob.position = Vector2(210, 14)
	knob.size = Vector2(76, 76)
	knob.turned.connect(func(by: float) -> void: said.emit("tune", by))
	box.add_child(knob)
	rows.position = Vector2(14, 14)
	rows.size = Vector2(190, 0)
	box.add_child(rows)
	for label in [station, title, question]:
		label.clip_text = true
		label.custom_minimum_size.x = 190
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		rows.add_child(label)
	for what in ["back", "forward", "next", "pause", "let it", "keep my music", "take back"]:
		var b := Button.new()
		b.text = what
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: said.emit(what, null))
		rows.add_child(b)
		buttons[what] = b
	visible = false
	get_viewport().size_changed.connect(place)
	place()


func place() -> void:
	# The camera moves when the mouse is at the very edge of the screen, so nothing to press lies there.
	var screen := box.get_viewport_rect().size
	var to: Vector2 = room.call(box.size, screen) if room.is_valid() else screen - box.size - Vector2(24, 24)
	if box.position != to:
		box.position = to


## `view`: see `view` in main.gd.
func show_(view: Dictionary) -> void:
	var on := ""
	for place_ in view.places:
		if place_.id == view.on:
			on = place_.name
	station.text = "AUTO, " + on if view.tuned == "auto" else "%.1f %s" % [view.at, on]
	title.text = view.song.get("title", "")
	var state: String = view.mission.get("state", "")
	question.text = {"asks": "%s has its own music.", "steers": "Steered by %s"}.get(state, "%s") % view.mission.title if state in ["asks", "steers"] else ""
	if question.text == "" and view.others != "":
		question.text = "%s plays its own music here. Tune in a station to hear the radio." % view.others
	var can: Array = {"asks": ["back", "forward", "next", "pause", "let it", "keep my music"], "steers": ["next", "take back"], "no": ["back", "forward", "next", "pause", "let it"]}.get(state, ["back", "forward", "next", "pause"])
	for what in buttons:
		buttons[what].visible = what in can


func rect() -> Rect2:
	return box.get_global_rect() if visible else Rect2()


## Lets the mouse through to the battle, and takes it again.
func set_through(yes: bool) -> void:
	for c in [box] + box.find_children("*", "Control", true, false):
		if yes and not c.has_meta("mouse"):
			c.set_meta("mouse", c.mouse_filter)
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		elif not yes and c.has_meta("mouse"):
			c.mouse_filter = c.get_meta("mouse")
			c.remove_meta("mouse")
