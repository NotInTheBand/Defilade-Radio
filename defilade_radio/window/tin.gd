extends Control
## Draws the radio and says what lies under the mouse. It decides nothing: window.gd tells it what to show, and nobody else asks it.
##
## Everything is measured in the frame of art/tin.json and drawn `k` times as large, so that letters stay sharp. Each piece is a
## layer of its own and is drawn anew only when something on it has changed.

const INK := Color("1d2a4a")         # handwriting
const RED := Color("a81f14")
const PENCIL := Color("55514a")
const PAPER := Color("ece3cd")
const LINE := Color("cbc1a6")
const DARK := Color("25231d")
const SOFT := Color("4e4737")
const BLUE := Color("2f5f9e")
const GREEN_GLASS := Color("a9c68b")
const GREEN_INK := Color("16240f")
const GOLD_GLASS := Color("e6b64a")
const GOLD_INK := Color("3d2900")
const LAYERS := ["body", "keys", "knob", "strips", "cap", "glass", "paper", "tag", "slip", "tip"]
const ROW := 21.0                    # of the card with the stations
const MOST_ROWS := 4                 # so the card leaves the three keys free, and pausing goes on as before
const RIM := 63.0                    # further out than this lie the marks of the stations, inside of it their names
const MARK := 5.0                    # degrees beside a mark that still count as it
const NEAR := 1.0                      # so close to a station the needle asks for its name
const LONGEST := 84.0                # a name on the dial, or it would go around to Auto

var look: RefCounted                 # look.gd
var dial: RefCounted                 # dial.gd
var say := Callable()                # words.gd
var k := 1.0
var pixels := 1.0                    # of the screen for each unit of the window
var view := {}
var is_open := true
var out := 1.0                       # 0: only the handle and its tag look out, 1: the whole tin
var drop := 0.0                      # how far it sinks when it is put away, in units of the frame
var is_quiet := false                # nobody answered the question for a while, so it waits for the tin to come up
var room := 1000.0                   # to its left on the screen. What doesn't fit there stands on the right
var slip := ""                       # beside the handle while it is put away: the new song
var needle := -130.0                 # degrees, where the pointer is drawn
var glass_mode := ""                 # "" or "volumes"
var which := "music"                 # the volume that is chosen there
var paper := ""                      # list, ask, steers, given, note
var note := {"head": "", "body": ""}
var first_row := 0
var every := false                   # the tick "for every mission"
var hover := ""
var pressed := ""
var tip := ""
var hiss_step := 0

var _layers := {}
var _seen := {}                      # what each layer showed last
var _names := []
var _names_first := ""
var _names_for := []
var _places := []                    # what stands on the dial
var _on := ""                        # which of them is on
var _paper_parts := []               # [{id, rect}], from the last time the paper was laid out
var _paper_rect := Rect2()
var _laid_out := ""                  # the paper that they belong to
var _fitted := {}                    # the last sentence with a mission's name that was made to fit
var _through := false


func build(the_look: RefCounted, the_dial: RefCounted, words: Callable) -> void:
	look = the_look
	dial = the_dial
	say = words
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false       # or the camera zooms while the wheel turns over the radio
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	set_meta("glass_ui_skip", true)
	for name_ in LAYERS:
		var layer := Control.new()
		layer.name = name_
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		layer.draw.connect(Callable(self, "_draw_" + name_).bind(layer))
		add_child(layer)
		_layers[name_] = layer


func frame() -> Vector2:
	return Vector2(look.spots.frame[0], look.spots.frame[1])


## Draws whatever isn't as it was. Asked in each picture in which something may have changed; comparing costs next to nothing.
func refresh() -> void:
	size = frame() * k
	_find_names()
	var rests := _is_locked()
	_show("body", [k, pixels, look.is_plain, _names, _places, _on, view.has_auto])
	_show("strips", [k, look.is_plain, pressed == "stations", hover == "stations"])
	_show("keys", [k, view.paused, pressed, rests, hover if hover in ["back", "pause", "forward"] else ""])
	_show("knob", [k, view.volumes[which] if glass_mode == "volumes" else view.volumes.music])
	_show("cap", [k, snappedf(needle, 0.05), view.at if view.tuned != _on else 0.0, dial.low, dial.high])
	_show("glass", [k, _glass_text(), glass_mode, which, hover == "next", _has_song(), hiss_step if _hiss() > 0.0 else 0])
	_lay_paper()
	_show("paper", [k, look.is_plain, is_open, paper, note, first_row, every, _paper_parts, view.mission.get("title", ""), hover, pressed, view.places, _on, view.has_auto])
	_show("tip", [k, tip])
	_show("tag", [k, look.is_plain, is_open, view.key, hover in ["tag", "handle"], pressed in ["tag", "handle"]])
	_show("slip", [k, slip])
	var gone := (1.0 - out) * drop * k
	for name_ in ["body", "keys", "knob", "strips", "cap", "glass", "paper", "tag"]:
		_layers[name_].position.y = gone
	for name_ in ["body", "keys", "knob", "strips", "cap", "glass"]:
		_layers[name_].visible = name_ == "body" or out > 0.0
	_layers.paper.visible = _paper_is_there()
	_layers.slip.position.y = drop * k
	_layers.slip.visible = slip != "" and not is_open


# Put away, only a question still shows its paper.
func _paper_is_there() -> bool:
	return paper != "" and (is_open or paper == "ask" and not is_quiet)


func _show(name_: String, now: Array) -> void:
	if _seen.get(name_) != now:
		_seen[name_] = now.duplicate(true)
		_layers[name_].queue_redraw()


# --- What lies where -----------------------------------------------------------------------------------------

## What is under a point of this control: "" for nothing of ours, so the battle has it.
func part_at(at: Vector2) -> String:
	var p := at / k
	if look.spots.is_empty() or view.is_empty():
		return ""
	p.y -= (1.0 - out) * drop
	if _tag_rect().has_point(p):
		return "tag"
	if _paper_is_there() and _paper_rect.has_point(p):
		for part in _paper_parts:
			if part.rect.has_point(p):
				return part.id
		return "paper"
	if look.rect("handle").has_point(p) and _is_near_body(p):
		return "handle"
	if not is_open:
		return ""
	var glass: Rect2 = look.rect("glass")
	if look.rect("glass_frame").has_point(p):
		if glass_mode == "volumes" and glass.has_point(p):
			return "volume " + _volumes()[mini(int((p.y - glass.position.y) / glass.size.y * 3.0), _volumes().size() - 1)]
		return "next" if _next_rect().has_point(p) and _has_song() else "glass"
	for name_ in ["back", "pause", "forward"]:
		if look.rect("key_" + name_).grow(2.0).has_point(p):
			return name_
	if look.rect("stations").grow(2.0).has_point(p):
		return "stations"
	if p.distance_to(look.point("knob")) < look.spots.knob[2]:
		return "volume"
	var middle: Vector2 = look.point("dial")
	var away := p.distance_to(middle)
	if away < look.spots.dial[2]:
		if away > RIM:
			var there := _mark_at(_degrees(p))
			if there != "":
				return "name " + there
		if away > look.spots.cap[2] + 12.0:
			for one in _names:
				if absf(wrapf(_degrees(p) - one.angle, -180.0, 180.0)) < one.half:
					return "name " + one.id
		return "dial"
	if p.y < look.spots.top:
		return ""                        # through the handle one sees the battle, and reaches it
	if not look.is_body(p):
		return ""
	return "tin"


## Whether a point is on the paper that lies over the radio.
func is_on_paper(at: Vector2) -> bool:
	return _paper_is_there() and _paper_rect.has_point(Vector2(at.x / k, at.y / k - (1.0 - out) * drop))


# The station whose mark is nearest, also one whose name has no room on the dial.
func _mark_at(degrees_: float) -> String:
	var out_ := ""
	var least := MARK
	for one in rows():
		var away := absf(wrapf(dial.angle(one.dial) - degrees_, -180.0, 180.0))
		if away < least:
			least = away
			out_ = one.id
	return out_


# The wire of the handle is thin, so a few steps beside it count, too.
func _is_near_body(p: Vector2) -> bool:
	for by in [Vector2.ZERO, Vector2(0, 4), Vector2(0, -4), Vector2(4, 0), Vector2(-4, 0)]:
		if look.is_body(p + by) and p.y + by.y < look.spots.top:
			return true
	return not is_open and p.y >= look.spots.top - 4.0


func _has_point(at: Vector2) -> bool:
	return not _through and part_at(at) != ""


func let_through(yes: bool) -> void:
	_through = yes


## The angle of a point around the middle of the dial, clockwise from the top.
func degrees(at: Vector2) -> float:
	return _degrees(at / k)


## The dotted mark for the game's own radio, at the edge of the cardboard.
func is_at_game_mark(at: Vector2) -> bool:
	return _has_game_mark(dial) and (at / k).distance_to(look.point("dial")) > 58.0 and absf(wrapf(degrees(at) - dial.angle(dial.GAME), -180.0, 180.0)) < 4.0


func _degrees(p: Vector2) -> float:
	var from: Vector2 = p - look.point("dial")
	return rad_to_deg(atan2(from.x, -from.y))


func knob_degrees(at: Vector2) -> float:
	var from: Vector2 = at / k - look.point("knob")
	return rad_to_deg(atan2(from.x, -from.y))


## Where a part is, in the coordinates of this control. For the tip, and for whoever leads through it with the keys.
func rect_of(part: String) -> Rect2:
	var r := Rect2()
	for one in _paper_parts:
		if one.id == part:
			r = one.rect
	if r.size == Vector2.ZERO:
		match part:
			"back", "pause", "forward": r = look.rect("key_" + part)
			"stations": r = look.rect("stations")
			"next": r = _next_rect()
			"glass": r = look.rect("glass")
			"volume": r = Rect2(look.point("knob") - Vector2(24, 24), Vector2(48, 48))
			"tag": r = _tag_rect()
			"handle": r = Rect2(look.rect("handle").position.x, look.spots.top - 5.0, 10.0, 4.0)
			_: r = Rect2(look.point("dial") - Vector2(76, 76), Vector2(152, 152))
	r.position.y += (1.0 - out) * drop
	return Rect2(r.position * k, r.size * k)


func _volumes() -> Array:
	return ["music", "voices", "sounds"].filter(func(one: String) -> bool: return view.volumes.has(one))


func _next_rect() -> Rect2:
	var glass: Rect2 = look.rect("glass")
	return Rect2(glass.end - Vector2(24, 18), Vector2(24, 18))


func _has_song() -> bool:
	return view.song.has("title") and glass_mode == "" and _hiss() < 0.7 and not _is_locked()


func _is_locked() -> bool:
	return view.mission.get("state") == "steers" and view.mission.get("locked") == true


# How much static: 1 between two stations.
func _hiss() -> float:
	return 0.0 if view.mission.get("state") == "steers" else 1.0 - view.strength if view.tuned != "" else 1.0


# --- The dial --------------------------------------------------------------------------------------------------

# While the needle turns, names stay where they are, or they would jump about. Only a station without room gets its name once the needle comes near.
func _find_names() -> void:
	# While a mission steers, it is the one that is on, also without a station of its own.
	_on = view.tuned
	_places = view.places
	if view.mission.get("state") == "steers" and view.mission.has("at"):
		_on = ""
		for one in _places:
			if one.from == "mission" and one.dial == view.mission.at:
				_on = one.id
		if _on == "":
			_on = "mission"
			_places = _places + [{"id": _on, "name": view.mission.title, "dial": view.mission.at, "from": "mission"}]
	var now := [_places, look.is_plain, k, view.has_auto]
	var first := _on if _on != "" else _near()
	if now == _names_for and (first == _names_first or _on == "" and (first == "" or _names.any(func(one: Dictionary) -> bool: return one.id == first))):
		return
	_names_for = now.duplicate(true)
	_names_first = first
	dial.use(view.places, view.has_auto)
	_names = dial.names(_places.map(func(one: Dictionary) -> Dictionary: return one.merged({"name": _cut("hand", one.name, 12.8, LONGEST)}, true)), first, say.call("auto"), func(name_: String) -> float:
		return rad_to_deg(_wide("hand", name_, 13.2) / 56.0) + 7.0, view.tuned)     # as wide as it is drawn, and a little air


# The station that the needle is about to reach or has just left.
func _near() -> String:
	var out_ := ""
	var least := NEAR
	for one in _places:
		if absf(one.dial - view.at) < least:
			least = absf(one.dial - view.at)
			out_ = one.id
	return out_


func _draw_body(c: Control) -> void:
	_picture(c, "body")
	var middle: Vector2 = look.point("dial")
	var step := 0.5 if dial.high - dial.low < 30.0 else 1.0
	for i in int((dial.high - ceilf(dial.low)) / step) + 1:
		var f: float = ceilf(dial.low) + i * step
		_ray(c, middle, dial.angle(f), 75.0, 70.5 if fmod(f, step * (2.0 if step < 1.0 else 5.0)) == 0.0 else 72.5, 0.9, Color(INK, 0.38))
	if _has_game_mark(dial):
		for piece in 3:
			_ray(c, middle, dial.angle(dial.GAME), 75.0 - piece * 3.6, 73.2 - piece * 3.6, 1.6, Color(INK, 0.8))
	var all := [{"id": "auto", "dial": dial.AUTO_AT}] if dial.has_auto else []
	all.append_array(_places)
	for one in all:
		var on: bool = one.id == _on
		_ray(c, middle, dial.angle(one.dial), 76.0, 66.0, 3.0 if on else 2.4, RED if on else INK)
	for one in _names:
		_around(c, one.name, one.angle, 56.0, 12.8, INK)
		if one.id == _on:                    # not by its colour alone
			_around(c, one.name, one.angle + 0.45, 56.0, 12.8, INK)
			var half := rad_to_deg(_wide("hand", one.name, 12.8) / 2.0 / 56.0) + 1.0
			c.draw_arc(middle * k, (66.0 if _is_below(one.angle) else 53.0) * k, deg_to_rad(one.angle - half - 90.0), deg_to_rad(one.angle + half - 90.0), 24, RED, 1.8 * k, true)
		if one.id != "auto" and 11.5 * k * pixels >= 12.0:     # on a small screen nobody could read them, and the glass has the number
			_around(c, "%.1f" % one.dial, one.angle, 40.0 if one.id == _on else 43.0, 11.5, INK)


func _draw_strips(c: Control) -> void:
	_strip(c, "stations", -1.5, 14.5, Vector2(0, 1) if pressed == "stations" else Vector2.ZERO, hover == "stations")
	_strip(c, "volume", 1.0, 13.0)


# A strip of paper tape with a word on it.
func _strip(c: Control, name_: String, turn: float, size_: float, by := Vector2.ZERO, over := false) -> void:
	var strip: Rect2 = look.rect(name_)
	c.draw_set_transform((strip.get_center() + by) * k, deg_to_rad(turn))
	var half_size := strip.size * k / 2.0
	c.draw_rect(Rect2(-half_size + Vector2(k, 1.6 * k), half_size * 2.0), Color(0, 0, 0, 0.35))
	_sheet(c, Rect2(-half_size, half_size * 2.0), Color("e6dfc6") if over else Color("d6cfb4"))
	var word: String = say.call("label." + name_)
	size_ = minf(size_, size_ * (strip.size.x - 5.0) / maxf(_wide("hand", word, size_), 1.0))     # a longer word is written smaller
	if name_ == "volume" and size_ * k * pixels < 11.0:              # nobody could read it any more
		_loudspeaker(c)
		c.draw_set_transform(Vector2.ZERO)
		return
	_text(c, "hand", word, Vector2(-half_size.x / k, size_ * 0.3), size_, INK, strip.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	c.draw_set_transform(Vector2.ZERO)


func _loudspeaker(c: Control) -> void:
	var body := PackedVector2Array()
	for one in [[-7.0, -1.8], [-4.0, -1.8], [-0.5, -4.8], [-0.5, 4.8], [-4.0, 1.8], [-7.0, 1.8]]:
		body.append(Vector2(one[0], one[1]) * k)
	_shape(c, body, INK)
	for r in [3.0, 6.0]:
		c.draw_arc(Vector2(0.5, 0) * k, r * k, -0.8, 0.8, 10, INK, 1.3 * k, true)


static func _has_game_mark(d: RefCounted) -> bool:
	return d.low < d.GAME and d.GAME < d.high


func _ray(c: Control, middle: Vector2, degrees_: float, from: float, to: float, width: float, color: Color) -> void:
	var way := Vector2.from_angle(deg_to_rad(degrees_ - 90.0))
	c.draw_line((middle + way * from) * k, (middle + way * to) * k, color, width * k, true)


# Writing along the edge. On the lower half it stands the other way round, so that it can be read there, too.
# There the words stand on their heads for the dial, so that they can be read.
static func _is_below(degrees_: float) -> bool:
	return absf(wrapf(degrees_, -180.0, 180.0)) > 100.0


func _around(c: Control, text: String, degrees_: float, radius: float, size_: float, color: Color) -> void:
	var font: Font = look.fonts.hand
	var px := _px(size_ * look.size_of("hand"))
	var whole := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var below := _is_below(degrees_)
	var r := (radius + (7.0 if below else 0.0)) * k
	var way := -1.0 if below else 1.0
	var at := -whole / 2.0
	var middle: Vector2 = look.point("dial") * k
	for i in text.length():
		var letter := text[i]
		# With its neighbour, so that pairs of letters stand as close as the font wants them.
		var step := font.get_string_size(text.substr(i, 2), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x - (font.get_string_size(text[i + 1], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if i + 1 < text.length() else 0.0)
		var wide := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var turn := deg_to_rad(degrees_) + way * (at + wide / 2.0) / r
		var spot := middle + Vector2.from_angle(turn - PI / 2.0) * r
		c.draw_set_transform(spot, turn + (PI if below else 0.0))
		c.draw_string(font, Vector2(-wide / 2.0, 0), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
		at += step
	c.draw_set_transform(Vector2.ZERO)


func _draw_cap(c: Control) -> void:
	# The picture turns only within one tooth. So all teeth seem to turn, and the light on them stays where it is.
	_turned(c, "cap", "cap", fposmod(needle, 360.0 / look.spots.cap_teeth))
	var middle: Vector2 = look.point("cap")
	_ray(c, middle, needle, 8.0, 23.0, 3.4, Color("fff4dc"))
	if view.tuned != _on:                    # in pencil, where the player was and will be again
		c.draw_polyline(_arrow(middle, dial.angle(view.at)), PENCIL, 1.3 * k, true)
	var red := _arrow(middle, needle)
	_shape(c, red.slice(0, 3), RED)
	c.draw_polyline(red, RED, 0.8 * k, true)


# The tip on the cap, as a closed line.
func _arrow(middle: Vector2, degrees_: float) -> PackedVector2Array:
	var out_ := PackedVector2Array()
	for one in [[37.0, 0.0], [28.0, -8.0], [28.0, 8.0], [37.0, 0.0]]:
		out_.append((middle + Vector2.from_angle(deg_to_rad(degrees_ + one[1] - 90.0)) * one[0]) * k)
	return out_


func _draw_knob(c: Control) -> void:
	var volume: float = view.volumes[which] if glass_mode == "volumes" else view.volumes.music
	var degrees_ := volume_degrees(volume)
	_turned(c, "knob", "knob", fposmod(degrees_, 360.0 / look.spots.knob_teeth))
	_ray(c, look.point("knob"), degrees_, 11.0, 17.0, 3.4, Color.WHITE)


static func volume_degrees(volume: float) -> float:
	return -135.0 + volume / 100.0 * 270.0


func _turned(c: Control, picture: String, spot: String, degrees_: float) -> void:
	if not look.pictures.has(picture):
		c.draw_circle(look.point(spot) * k, look.spots[spot][2] * k, Color("30343a"))
		return
	var middle: Vector2 = look.point(spot)
	c.draw_set_transform(middle * k, deg_to_rad(degrees_))
	var r: Rect2 = look.where[picture]
	c.draw_texture_rect(look.pictures[picture], Rect2((r.position - middle) * k, r.size * k), false)
	c.draw_set_transform(Vector2.ZERO)


# --- Keys -------------------------------------------------------------------------------------------------------

func _draw_keys(c: Control) -> void:
	var rests := _is_locked()
	for name_ in ["back", "pause", "forward"]:
		var down := Vector2(0, 1.2) if pressed == name_ else Vector2.ZERO
		_picture(c, "key_" + name_, down, Color(0.82, 0.82, 0.82) if pressed == name_ else Color(1.12, 1.12, 1.12) if hover == name_ else Color.WHITE)
		var r: Rect2 = look.rect("key_" + name_)
		var middle: Vector2 = r.get_center() + down - Vector2(0, 0.6)
		var color := Color("23262b") if name_ == "pause" else Color("eef1ee")
		if rests and name_ != "pause":
			color.a = 0.35
		match name_:
			"pause":
				if view.paused:
					_sign(c, [[-3.5, -5.5], [6, 0], [-3.5, 5.5]], middle, 1.0, color)
				else:
					c.draw_rect(Rect2((middle + Vector2(-4.4, -5.0)) * k, Vector2(3.2, 10) * k), color)
					c.draw_rect(Rect2((middle + Vector2(1.2, -5.0)) * k, Vector2(3.2, 10) * k), color)
			_:
				var way := -1.0 if name_ == "back" else 1.0
				_sign(c, [[-7, -5], [0, 0], [-7, 5]], middle, way, color)
				_sign(c, [[0, -5], [7, 0], [0, 5]], middle, way, color)


func _sign(c: Control, points: Array, middle: Vector2, way: float, color: Color) -> void:
	var all := PackedVector2Array()
	for one in points:
		all.append((middle + Vector2(one[0] * way, one[1])) * k)
	_shape(c, all, color)


# --- The glass ---------------------------------------------------------------------------------------------------

# What stands on it, also to notice whether anything has changed.
func _glass_text() -> Dictionary:
	var out_ := {"gold": false, "top": "", "number": "", "big": "", "time": "", "share": 0.0, "left": "", "right": "", "faint": 1.0, "why": "", "hiss": snappedf(_hiss(), 0.05), "rows": []}
	if glass_mode == "volumes":
		for one in _volumes():
			out_.rows.append([say.call("volume." + one), roundi(view.volumes[one])])
		return out_
	var mission: Dictionary = view.mission
	var steers: bool = mission.get("state") == "steers"
	out_.gold = steers
	var on := {}
	for place in view.places:
		if place.id == view.on:
			on = place
	if steers:
		out_.top = mission.title
	elif view.tuned == "":
		out_.top = "%.1f" % view.at
		out_.left = _neighbour(-1)
		out_.right = _neighbour(1)
		return out_
	elif view.tuned == "auto":
		out_.top = say.call("part." + view.part)
	elif view.strength < 0.7:
		out_.top = "%.1f" % view.at
		out_.big = on.get("name", "")
		out_.faint = 0.35 + view.strength * 0.5
		return out_
	else:
		out_.top = say.call("list.mission") if on.get("from") == "mission" else on.get("name", "")
		if on.get("from") != "mission":
			out_.number = " %.1f" % on.get("dial", view.at)
	if view.song.has("title") and (view.tuned != "auto" or view.get("others", "") == ""):
		out_.big = view.song.title
		out_.time = "%d:%02d" % [int(view.song.at) / 60, int(view.song.at) % 60]
		out_.share = snappedf(view.song.at / maxf(view.song.seconds, 1.0), 0.02)
		if view.paused:
			out_.faint = 0.6
			out_.why = say.call("glass.paused")
		elif view.volumes.music <= 0.0 and not steers:
			out_.why = say.call("glass.volume_off")
	elif steers:                         # it has the radio, but its music has no name
		out_.big = say.call("mission.music")
	else:
		out_.big = view.others if view.tuned == "auto" and view.get("others", "") != "" else say.call("glass.silence" if view.on == "" else "glass.empty")
	return out_


func _neighbour(way: int) -> String:
	var best := {}
	for place in view.places:
		if (place.dial - view.at) * way > 0.0 and (best.is_empty() or absf(place.dial - view.at) < absf(best.dial - view.at)):
			best = place
	return best.get("name", say.call("auto") if way < 0 and view.has_auto else "")


func _draw_glass(c: Control) -> void:
	var g: Rect2 = look.rect("glass")
	var t := _glass_text()
	var ink := GOLD_INK if t.gold else GREEN_INK
	c.draw_rect(Rect2(g.position * k, g.size * k), GOLD_GLASS if t.gold else GREEN_GLASS)
	for edge in [[Rect2(0, 0, g.size.x, 1.4), 0.32], [Rect2(0, 1.4, g.size.x, 1.6), 0.12], [Rect2(0, 0, 1.2, g.size.y), 0.16]]:
		c.draw_rect(Rect2((g.position + edge[0].position) * k, edge[0].size * k), Color(0, 0, 0, edge[1]))
	if t.hiss > 0.0:                     # behind the letters, so that they stay readable
		var shift := Vector2(hiss_step * 37 % 64, hiss_step * 23 % 32)
		c.draw_texture_rect_region(look.noise, Rect2(g.position * k, g.size * k), Rect2(shift, Vector2(64, 28)), Color(ink, t.hiss * 0.6))
	var x := g.position.x + 5.0
	var wide := g.size.x - 9.0
	if not t.rows.is_empty():
		for i in t.rows.size():
			var y: float = g.position.y + 0.8 + i * 13.9
			var on: bool = _volumes()[i] == which
			if on:
				c.draw_rect(Rect2(Vector2(g.position.x, y) * k, Vector2(g.size.x, 13.9) * k), ink)
			var color := Color("c4dfa8") if on else ink
			var number := str(t.rows[i][1])
			var size_ := _fit("glass", t.rows[i][0], 11.0, wide - 16.0)
			_text(c, "glass", _cut("glass", t.rows[i][0], size_, wide - 16.0), Vector2(x, y + 10.9), size_, color)
			_text(c, "glass", number, Vector2(x, y + 10.9), 11.0, color, wide, HORIZONTAL_ALIGNMENT_RIGHT)
	elif t.left != "" or t.right != "" or view.tuned == "" and not t.gold:
		_text(c, "glass", t.top, Vector2(x, g.position.y + 14.5), 15.0, ink)
		_text(c, "glass", say.call("glass.static"), Vector2(x, g.position.y + 14.5), 15.0, ink, wide, HORIZONTAL_ALIGNMENT_RIGHT)
		if t.left != "":
			_text(c, "glass", _cut("glass", "‹ " + t.left, 10.8, wide), Vector2(x, g.position.y + 27.5), 10.8, ink)
		if t.right != "":
			_text(c, "glass", _cut("glass", t.right + " ›", 10.8, wide), Vector2(x, g.position.y + 39.5), 10.8, ink, wide, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_text(c, "glass", _cut("glass", t.top, 10.8, wide - _wide("glass", t.number, 10.8)) + t.number, Vector2(x, g.position.y + 11.0), 10.8, ink)
		var soft := Color(ink, t.faint)
		var size_ := 15.0 if look.fonts.glass.get_string_size(t.big, HORIZONTAL_ALIGNMENT_LEFT, -1, _px(15.0)).x <= wide * k else 13.0
		_text(c, "glass", _cut("glass", t.big, size_, wide), Vector2(x, g.position.y + 26.0), size_, soft)
		if t.why != "":
			_text(c, "glass", _cut("glass", t.why, 11.0, wide - 12.0), Vector2(x, g.position.y + 39.3), 11.0, ink)
		if t.time != "":
			if t.why == "":
				_text(c, "glass", t.time, Vector2(x, g.position.y + 39.3), 10.6, soft)
				var from: float = x + look.fonts.glass.get_string_size(t.time, HORIZONTAL_ALIGNMENT_LEFT, -1, _px(10.5)).x / k + 5.0
				var bar := Rect2(from, g.position.y + 34.8, g.end.x - 20.0 - from, 2.0)
				c.draw_rect(Rect2(bar.position * k, bar.size * k), Color(ink, 0.25))
				c.draw_rect(Rect2(bar.position * k, Vector2(bar.size.x * clampf(t.share, 0.0, 1.0), 2.0) * k), soft)
			var arrow := Vector2(g.end.x - 10.0, g.position.y + 35.8)
			if hover == "next":
				c.draw_rect(Rect2((arrow - Vector2(8, 6.5)) * k, Vector2(16, 13) * k), Color(ink, 0.18))
			if _has_song():
				_sign(c, [[-4.5, -4], [2, 0], [-4.5, 4]], arrow, 1.0, ink)
				c.draw_rect(Rect2((arrow + Vector2(2.4, -4)) * k, Vector2(2, 8) * k), ink)


# --- Papers --------------------------------------------------------------------------------------------------------

## The rows of the card: Auto first, then by frequency.
func rows() -> Array:
	var out_ := [{"id": "auto", "name": say.call("auto").capitalize(), "dial": 0.0, "from": ""}] if view.has_auto else []
	out_.append_array(view.places)
	return out_


# The player has kept their own music in a mission that would play some, and may change their mind.
func _can_give() -> bool:
	return view.mission.get("state") in ["no", "given"]


## How many stations the card shows at once.
func rows_shown() -> int:
	return mini(rows().size(), MOST_ROWS - (1 if _can_give() else 0))


# How to add songs of one's own, for whoever has no manager. Only where all stations fit above it, or it would look as if there were no more.
func _has_hint() -> bool:
	return not view.has_manager and rows().size() + (1 if _can_give() else 0) <= 3


# Where everything on the paper is. The drawing below goes by it, and so does the mouse.
func _lay_paper() -> void:
	var x: float = look.spots.paper[0]
	var wide: float = look.spots.paper[1]
	var bottom: float = look.spots.paper[2]
	if not is_open:                      # beside the handle, with nothing but the battle behind it
		x = _beside(look.spots.handle[0], wide)
		bottom = look.spots.looks_out - 7.0
	_paper_parts = []
	_laid_out = paper
	var text: Font = look.fonts.text
	var bold: Font = look.fonts.bold
	var inner := wide - 18.0
	match paper:
		"list":
			var all := rows()
			var above := 1 if _can_give() else 0      # stays there while the stations move
			var shown := rows_shown()
			first_row = clampi(first_row, 0, all.size() - shown)
			var extra := _high(text, say.call("list.own"), 10.8, inner) + 9.0 if _has_hint() else 0.0
			var top := bottom - 8.0 - (shown + above) * ROW - extra
			_paper_rect = Rect2(x, top, wide, bottom - top)
			if above > 0:
				_paper_parts.append({"id": "let it again", "rect": Rect2(x, top + 4.0, wide, ROW)})
			for i in shown:
				_paper_parts.append({"id": "row " + all[first_row + i].id, "rect": Rect2(x, top + 4.0 + (i + above) * ROW, wide, ROW)})
		"ask":
			var head := _high(bold, _with_mission("mission.asks", 12.0, inner, 2), 12.0, inner)
			var body := _high(text, say.call("mission.asks.about"), 11.0, inner)
			var yes := _wide("bold", say.call("mission.yes"), 11.0) + 14.0
			var no := _wide("bold", say.call("mission.no"), 11.0) + 10.0
			var beside := yes + 4.0 + no <= inner            # in some languages one stands below the other
			var buttons := 24.0 if beside else 46.0
			var tick := _high(text, say.call("mission.every"), 11.0, inner - 17.0) + 6.0
			var top := bottom - (8.0 + head + 1.0 + body + 6.0 + buttons + 2.0 + tick + 1.0)
			_paper_rect = Rect2(x, top, wide, bottom - top)
			var y := top + 8.0 + head + 1.0 + body + 6.0
			_paper_parts.append({"id": "let it", "rect": Rect2(x + 9.0, y, yes if beside else inner, 24.0 if beside else 22.0)})
			_paper_parts.append({"id": "keep my music", "rect": Rect2(x + 13.0 + yes, y, inner - yes - 4.0, 24.0) if beside else Rect2(x + 9.0, y + 24.0, inner, 22.0)})
			_paper_parts.append({"id": "every", "rect": Rect2(x + 5.0, y + buttons + 2.0, wide - 10.0, tick)})
		"steers":
			# As wide as the strip below it, and the volume knob beside it stays free.
			var high := maxf(82.0, 8.0 + minf(_high(bold, _with_mission("mission.steers", 11.0, 103.0, 3), 11.0, 103.0), 45.0) + 6.0 + 32.0)
			_paper_rect = Rect2(x, bottom - high, 117.0, high)
			_paper_parts.append({"id": "take back", "rect": Rect2(x + 8.0, bottom - 32.0, 101.0, 24.0)})
		"given":
			var body := _high(text, say.call("mission.taken_back.about"), 11.0, inner)
			var top := bottom - (8.0 + 15.0 + body + 6.0 + 24.0 + 8.0)
			_paper_rect = Rect2(x, top, wide, bottom - top)
			_paper_parts.append({"id": "let it again", "rect": Rect2(x + 9.0, bottom - 32.0, inner, 24.0)})
		"note":
			var head := _high(bold, note.head, 12.0, inner)
			var top := bottom - (8.0 + head + 2.0 + _high(text, note.body, 11.0, inner) + 9.0)
			_paper_rect = Rect2(x, top, wide, bottom - top)
			_paper_parts.append({"id": "note", "rect": _paper_rect})


func _draw_paper(c: Control) -> void:
	if paper == "" or paper != _laid_out:
		return                               # another one came while nobody saw the radio. It is laid out and drawn once it is seen
	var r := _paper_rect
	var under := StyleBoxFlat.new()
	under.bg_color = PAPER
	under.set_corner_radius_all(roundi(k))
	under.shadow_color = Color(0, 0, 0, 0.45)
	under.shadow_size = roundi(5 * k)
	under.shadow_offset = Vector2(0, 2 * k)
	c.draw_set_transform(r.get_center() * k, deg_to_rad(-0.6))
	c.draw_style_box(under, Rect2(-r.size * k / 2.0, r.size * k))
	c.draw_set_transform(Vector2.ZERO)
	var x := r.position.x + 9.0
	var inner := r.size.x - 18.0
	match paper:
		"list":
			var above := 1 if _can_give() else 0
			for part in _paper_parts:
				if part.id == "let it again":
					_draw_give(c, part.rect)
				for one in rows():
					if "row " + one.id == part.id:
						_draw_row(c, one, part.rect)
			var shown := _paper_parts.size() - above
			if rows().size() > shown:
				# How far one has come. The wheel moves on.
				var high := shown * ROW
				var share := float(shown) / rows().size()
				c.draw_rect(Rect2(Vector2(r.end.x - 5.0, r.position.y + 4.0 + above * ROW) * k, Vector2(5.0, high) * k), LINE)      # also seen beside the blue row
				c.draw_rect(Rect2(Vector2(r.end.x - 5.0, r.position.y + 4.0 + above * ROW + high * first_row / rows().size()) * k, Vector2(4.0, high * share) * k), Color("6d6653"))
			if _has_hint():
				var y := r.position.y + 4.0 + _paper_parts.size() * ROW + 5.0
				_lines(c, "text", say.call("list.own"), Vector2(x, y), 10.8, SOFT, inner)
		"ask":
			var y := r.position.y + 8.0
			y += _lines(c, "bold", _with_mission("mission.asks", 12.0, inner, 2), Vector2(x, y), 12.0, DARK, inner) + 1.0
			_lines(c, "text", say.call("mission.asks.about"), Vector2(x, y), 11.0, SOFT, inner)
			_button(c, "let it", say.call("mission.yes"), true)
			_button(c, "keep my music", say.call("mission.no"), false)
			var tick: Rect2 = _paper_parts[2].rect
			var box := Rect2(x + 0.5, tick.position.y + 3.5, 11.0, 11.0)
			c.draw_rect(Rect2(box.position * k, box.size * k), Color.WHITE if hover == "every" else Color("f6f0df"))
			c.draw_rect(Rect2(box.position * k, box.size * k), Color("6d6653"), false, 1.2 * k)
			if every:
				c.draw_polyline(PackedVector2Array([(box.position + Vector2(2.2, 5.6)) * k, (box.position + Vector2(4.6, 8.2)) * k, (box.position + Vector2(9.0, 2.6)) * k]), BLUE, 2.0 * k, true)
			_lines(c, "text", say.call("mission.every"), Vector2(x + 17.0, tick.position.y + 2.0), 11.0, DARK, inner - 17.0)
		"steers":
			c.draw_rect(Rect2(r.position * k, Vector2(r.size.x, 3.0) * k), Color("d9a93f"))
			_lines(c, "bold", _with_mission("mission.steers", 11.0, r.size.x - 14.0, 3), Vector2(x - 1.0, r.position.y + 8.0), 11.0, Color("7d5a10"), r.size.x - 14.0, 3)
			_button(c, "take back", say.call("mission.take_back"), true)
		"given":
			_text(c, "bold", _cut("bold", say.call("mission.taken_back"), 12.0, inner), Vector2(x, r.position.y + 19.0), 12.0, DARK)
			_lines(c, "text", say.call("mission.taken_back.about"), Vector2(x, r.position.y + 23.0), 11.0, SOFT, inner)
			_button(c, "let it again", say.call("mission.again"), false)
		"note":
			var y := r.position.y + 8.0
			y += _lines(c, "bold", note.head, Vector2(x, y), 12.0, DARK, inner) + 2.0
			_lines(c, "text", note.body, Vector2(x, y), 11.0, SOFT, inner)


func _draw_row(c: Control, one: Dictionary, r: Rect2) -> void:
	var on: bool = one.id == view.tuned
	var over: bool = hover == "row " + one.id
	if on:
		c.draw_rect(Rect2(r.position * k, r.size * k), BLUE)
	elif over or one.from == "mission":
		c.draw_rect(Rect2(r.position * k, r.size * k), Color("efd290") if one.from == "mission" else Color("dfd3b4"))
	if not on:
		c.draw_line(Vector2(r.position.x, r.end.y) * k, r.end * k, LINE, k)
	var right: String = say.call("auto.about") if one.id == "auto" else "%.1f" % one.dial
	var wide := r.size.x - 20.0
	var taken: float = look.fonts.text.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, _px(11.0)).x / k
	_text(c, "hand", _cut("hand", one.name, 17.0, wide - taken - 6.0), Vector2(r.position.x + 9.0, r.position.y + 15.6), 17.0, Color.WHITE if on else INK)
	_text(c, "text", right, Vector2(r.position.x + 9.0, r.position.y + 14.8), 11.0, Color.WHITE if on else Color("5d5644"), wide, HORIZONTAL_ALIGNMENT_RIGHT)


# The mission that may have the radio after all, above the stations.
func _draw_give(c: Control, r: Rect2) -> void:
	c.draw_rect(Rect2(r.position * k, r.size * k), Color("e6c274") if hover == "let it again" else Color("efd290"))
	c.draw_line(Vector2(r.position.x, r.end.y) * k, r.end * k, LINE, k)
	var wide := r.size.x - 20.0
	var answer: String = say.call("mission.yes")
	_text(c, "hand", _cut("hand", view.mission.title, 17.0, wide - _wide("bold", answer, 11.0) - 6.0), Vector2(r.position.x + 9.0, r.position.y + 15.6), 17.0, INK)
	_text(c, "bold", answer, Vector2(r.position.x + 9.0, r.position.y + 14.8), 11.0, BLUE, wide, HORIZONTAL_ALIGNMENT_RIGHT)


func _button(c: Control, id: String, text: String, main: bool) -> void:
	for part in _paper_parts:
		if part.id == id:
			var r := Rect2(part.rect.position * k, part.rect.size * k)
			var back := BLUE if main else Color(PAPER, 0.0)
			if hover == id:
				back = BLUE.lightened(0.12) if main else Color("dfd3b4")
			if pressed == id:
				back = back.darkened(0.15)
			c.draw_rect(r, back)
			if not main:
				c.draw_rect(r, Color("8d8469"), false, 1.2 * k)
			var size_ := _fit("bold", text, 11.0, part.rect.size.x - 6.0)
			_text(c, "bold", _cut("bold", text, size_, part.rect.size.x - 6.0), Vector2(part.rect.position.x, part.rect.get_center().y + 4.0), size_, Color.WHITE if main else DARK, part.rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)


# --- The tag on the handle ----------------------------------------------------------------------------------------------

func _tag_rect() -> Rect2:
	return look.rect("tag")


func _tag_word() -> String:
	return say.call("tag.hide" if is_open else "tag.show")


func _key_wide() -> float:
	return maxf(_wide("bold", str(view.key), 11.0) + 8.0, 15.0)


func _draw_tag(c: Control) -> void:
	var r := _tag_rect()
	var over: bool = hover in ["tag", "handle"]
	var down := 1.0 if pressed in ["tag", "handle"] else 0.0
	_picture(c, "tag", Vector2(0, down), Color(1.12, 1.12, 1.1) if over else Color.WHITE)
	c.draw_set_transform((r.get_center() + Vector2(0, down)) * k, deg_to_rad(-2.0))
	# Behind the hole: the word, the arrow and the key. What isn't needed stays free on both sides.
	var left := -r.size.x / 2.0 + 14.0
	var room := r.size.x - 14.0 - 4.0 - 21.0 - _key_wide()
	var size_ := _fit("hand", _tag_word(), 16.0, room)
	var word_wide := minf(_wide("hand", _tag_word(), size_), room)
	var x := left + (room - word_wide) / 2.0
	_text(c, "hand", _cut("hand", _tag_word(), size_, room + 0.5), Vector2(x, 5.0), size_, INK)
	x += word_wide + 5.0
	var way := 1.0 if is_open else -1.0
	c.draw_polyline(PackedVector2Array([Vector2(x + 1.0, -2.4 * way) * k, Vector2(x + 5.5, 2.6 * way) * k, Vector2(x + 10.0, -2.4 * way) * k]), RED, 2.4 * k, true)
	x += 16.0
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = INK
	box.set_border_width_all(maxi(1, roundi(k)))
	box.set_corner_radius_all(roundi(3.0 * k))
	c.draw_style_box(box, Rect2(Vector2(x, -7.5) * k, Vector2(_key_wide(), 15.0) * k))
	_text(c, "bold", str(view.key), Vector2(x, 4.0), 11.0, INK, _key_wide(), HORIZONTAL_ALIGNMENT_CENTER)
	c.draw_set_transform(Vector2.ZERO)


# The new song's name, for a moment. The mouse goes through it.
func _draw_slip(c: Control) -> void:
	if slip == "":
		return
	var text := _cut("bold", slip, 11.5, 300.0)
	var wide := _wide("bold", text, 11.5) + 18.0
	var middle := Vector2(_beside(look.spots.handle[0], wide) + wide / 2.0, look.spots.looks_out - 16.0)
	c.draw_set_transform(middle * k, deg_to_rad(-0.6))
	c.draw_rect(Rect2(Vector2(-wide / 2.0 + 0.8, -9.0) * k, Vector2(wide, 21.0) * k), Color(0, 0, 0, 0.35))
	_sheet(c, Rect2(Vector2(-wide / 2.0, -11.0) * k, Vector2(wide, 21.0) * k), PAPER)
	_text(c, "bold", text, Vector2(-wide / 2.0 + 9.0, 3.5), 11.5, DARK)
	c.draw_set_transform(Vector2.ZERO)


# --- What a part is for, beside it -------------------------------------------------------------------------------------

func _draw_tip(c: Control) -> void:
	if tip == "" or hover == "":
		return
	var font: Font = look.fonts.text
	var px := _px(11.0)
	var most := 190.0 * k
	var wide := minf(font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 1.0, most)
	var high := font.get_multiline_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, wide, px).y
	var box := Vector2(wide + 16.0 * k, high + 10.0 * k)
	var by := rect_of(hover)
	# Beside the radio, so that it never hides what it speaks of.
	var at := Vector2(_beside(0.0, box.x / k) * k, clampf(by.get_center().y - box.y / 2.0, 0.0, size.y - box.y))
	c.draw_rect(Rect2(at + Vector2(0.8, 2.0) * k, box), Color(0, 0, 0, 0.35))
	_sheet(c, Rect2(at, box), PAPER)
	c.draw_multiline_string(font, at + Vector2(8.0 * k, 5.0 * k + font.get_ascent(px)), tip, HORIZONTAL_ALIGNMENT_LEFT, wide, px, -1, DARK)


# Where something so wide begins: left of `edge`, or right of the whole tin if the screen ends before that.
func _beside(edge: float, wide: float) -> float:
	return edge - wide - 6.0 if room + edge >= wide + 6.0 else frame().x + 6.0


# --- Small helpers ------------------------------------------------------------------------------------------------------

func _px(size_: float) -> int:
	return maxi(1, roundi(size_ * k))


# A word that is a little too long for its place is written a little smaller, before it is cut.
func _fit(font: String, text: String, size_: float, width: float) -> float:
	return size_ * clampf(width / maxf(_wide(font, text, size_) + 0.5, 1.0), 0.86, 1.0)


func _cut(font: String, text: String, size_: float, width: float) -> String:
	return look.cut(look.fonts[font], text, _px(size_ * look.size_of(font)), width * k)


func _text(c: Control, font: String, text: String, at: Vector2, size_: float, color: Color, width := -1.0, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	c.draw_string(look.fonts[font], at * k, text, side, width * k if width > 0.0 else -1.0, _px(size_ * look.size_of(font)), color)


# Filled, with a soft edge: Godot smooths only lines.
func _shape(c: Control, points: PackedVector2Array, color: Color) -> void:
	c.draw_colored_polygon(points, color)
	if color.a == 1.0:
		var edge := points.duplicate()
		edge.append(points[0])
		c.draw_polyline(edge, color, 1.0, true)


func _sheet(c: Control, r: Rect2, color: Color) -> void:
	_shape(c, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), color)


# A sentence with the mission's name in it. A long name is cut, so that the rest of the sentence stays and the paper doesn't grow.
func _with_mission(key: String, size_: float, width: float, most: int) -> String:
	var title: String = view.mission.title
	var asked := [key, title, size_, width, most, k]
	if _fitted.get("asked") == asked:
		return _fitted.text                  # measuring it letter by letter once is enough
	var font: Font = look.fonts.bold
	var room := most * _high(font, "A", size_, width) + 0.5
	var all: String = say.call(key, {"mission": title})
	var kept := title.length()
	while kept > 1 and (_high(font, all, size_, width) > room or Array(all.split(" ")).any(func(word: String) -> bool: return _wide("bold", word, size_) > width)):
		kept -= 1
		all = say.call(key, {"mission": title.left(kept).strip_edges() + "…"})
	_fitted = {"asked": asked, "text": all}
	return all


func _wide(font: String, text: String, size_: float) -> float:
	return look.fonts[font].get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _px(size_ * look.size_of(font))).x / k


func _high(font: Font, text: String, size_: float, width: float) -> float:
	return font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width * k, _px(size_)).y / k


# Several lines from their upper edge. Gives back how high they are.
func _lines(c: Control, font: String, text: String, at: Vector2, size_: float, color: Color, width: float, most := -1) -> float:
	var f: Font = look.fonts[font]
	c.draw_multiline_string(f, at * k + Vector2(0, f.get_ascent(_px(size_))), text, HORIZONTAL_ALIGNMENT_LEFT, width * k, _px(size_), most, color)
	return _high(f, text, size_, width)


func _picture(c: Control, name_: String, by := Vector2.ZERO, color := Color.WHITE) -> void:
	if look.pictures.has(name_):
		var r: Rect2 = look.where[name_]
		c.draw_texture_rect(look.pictures[name_], Rect2((r.position + by) * k, r.size * k), false, color)
	elif name_ != "body" or look.spots.has("frame"):
		# A picture is missing: a plain shape, and everything still works.
		var plain: Rect2 = Rect2(3, look.spots.top, frame().x - 6.0, frame().y - look.spots.top - 4.0) if name_ == "body" else look.rect("glass_frame" if name_ == "glass" else name_)
		c.draw_rect(Rect2((plain.position + by) * k, plain.size * k), Color("5c573f") if name_ == "body" else Color("30343a"))
