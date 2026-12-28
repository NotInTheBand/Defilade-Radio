extends RefCounted
## The radio beside others: whose key it is, where on the screen there is room, and whether another mod already plays music in the main menu.
## It only looks and answers. It never changes another mod or a setting of the game.

const KEYS := {"J": KEY_J, "I": KEY_I, "O": KEY_O, "Insert": KEY_INSERT}     # what a player can choose. All are free as the game comes
const ACTION := "radio"
const HOTKEYS := "res://scripts/core/hotkeys.gd"
const MODIFIERS := KEY_MASK_SHIFT | KEY_MASK_ALT | KEY_MASK_CTRL
const MARGIN := 24.0                 # to the edge of the screen: at the very edge the mouse moves the camera
const GAP := 12.0                    # to what others have there
const MOST_SEEN := 24
const MOST := 3000                   # nodes of other mods in one look for their music
const MARK := "glass_ui_skip"        # Glass UI (Nexus Mods) leaves whatever has it as it is

var api: Object
var key: int = KEY_J
var kept_free := Callable()           # gives the places that other mods want to keep free, a list of Rect2 (`room` in api/desk.gd, unless it is true)

var _hotkeys: Variant = null         # the game's own keys
var _stamp := -1
var _of_game := {}                   # the keys with an order of the game on them
var _told := {}
var say := Callable()                 # words.gd: (key, values) -> text in the player's language
var note := Callable()                # window.gd: (head, body), a slip beside the radio
var _at := Vector2.INF               # where the radio stands, for this size and screen
var _for := []
var _seen: Array[Rect2] = []         # what was in the way in this battle, see `place`


func setup(the_api: Object) -> void:
	api = the_api
	_hear_in_turn()
	if ResourceLoader.exists(HOTKEYS):
		var s: Variant = load(HOTKEYS)
		if s is GDScript and "stamp" in s and s.has_method("ids") and s.has_method("slots"):
			_hotkeys = s
	# DefiladeSE gets to know the key, so that the manager and other mods see it. It has nothing to call: hands.gd listens by itself, because a key
	# that is held means something, too.
	if api.has_method("register_hotkey"):
		api.register_hotkey(ACTION, KEY_J, "Radio", Callable())
	choose(str(api.register_setting("key", {"type": "choice", "label": "Key for the radio", "options": ["J", "I", "O", "Insert"], "default": "J"})))


# Whoever stands last hears a key first. Started late (switched on under F9, or by our manager), the radio would hear its key before
# mods that go first in a normal start, and take it from a page of theirs. So it goes to where it stands then.
func _hear_in_turn() -> void:
	var se: Variant = api.get_se() if api.has_method("get_se") else null
	var mods: Variant = se.get("mods") if is_instance_valid(se) else null
	if not mods is Dictionary:
		return
	var ours: Variant = null
	for one: Variant in mods.values():
		if one is Dictionary and is_same(one.get("api"), api):
			ours = one
	var node: Variant = ours.get("instance") if ours != null else null
	if not is_instance_valid(node) or not node is Node or node.get_parent() == null:
		return
	var at: int = node.get_index()
	for one: Variant in mods.values():
		var other: Variant = one.get("instance") if one is Dictionary else null
		if is_instance_valid(other) and other is Node and other.get_parent() == node.get_parent() and _place_in_line(one) > _place_in_line(ours):
			at = mini(at, other.get_index())
	if at < node.get_index():
		node.get_parent().move_child(node, at)


static func _place_in_line(one: Dictionary) -> float:
	var about: Variant = one.get("manifest")
	var place: Variant = about.get("priority", 100) if about is Dictionary else 100
	return float(place) if place is float or place is int else 100.0


# --- The key --------------------------------------------------------------------------------------------

## The player has chosen another one under F9.
func choose(name_: String) -> void:
	key = KEYS.get(name_, KEY_J)
	var mine := _entry()
	if not mine.is_empty():
		mine.keycode = key


## Our key's name, for texts.
func key_name() -> String:
	return OS.get_keycode_string(_key_now())


## Whether this press is meant for the radio. If it has our key but belongs to somebody else, the player hears of it once.
func is_ours(e: InputEventKey) -> bool:
	var now := _key_now()
	if now == KEY_NONE or _code(e) != now:
		return false
	var other := _mod_before(now)
	if other != "":
		_tell("note.key_mod", {"key": OS.get_keycode_string(now), "mod": _name_of(other)})
		return false
	if _game_uses(e):
		_tell("note.key_game", {"key": OS.get_keycode_string(now)})
		return false
	return true


static func _code(e: InputEventKey) -> int:
	return e.keycode if e.keycode != KEY_NONE else e.physical_keycode


# The manager can move keys of mods: it writes the new one into our entry.
func _key_now() -> int:
	var mine := _entry()
	return int(mine.keycode) if mine.get("keycode") is int else key


func _entries() -> Array:
	var se: Variant = api.get_se() if api.has_method("get_se") else null
	var all: Variant = se.get("registered_hotkeys") if is_instance_valid(se) else null
	return all if all is Array else []


func _entry() -> Dictionary:
	for one in _entries():
		if one is Dictionary and str(one.get("mod_id")) == str(api.mod_id) and str(one.get("action_id")) == ACTION:
			return one
	return {}


# The mod that registered this key before us, or "".
func _mod_before(code: int) -> String:
	for one in _entries():
		if not one is Dictionary:
			continue
		if str(one.get("mod_id")) == str(api.mod_id):
			return ""
		if one.get("keycode") is int and one.keycode == code and one.get("callable") is Callable and one.callable.is_valid():
			return str(one.get("mod_id"))
	return ""


func _game_uses(e: InputEventKey) -> bool:
	if _hotkeys == null:
		return false
	var stamp: Variant = _hotkeys.get("stamp")
	if not stamp is int or stamp != _stamp:
		_stamp = stamp if stamp is int else -1
		_of_game.clear()
		for id in _hotkeys.ids():
			var both: Variant = _hotkeys.slots(id)
			if both is Array:
				for code in both:
					if code is int and code & MODIFIERS == 0:
						_of_game[code] = true
	return _of_game.has(int(e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode))


# Once for each key and mod. On the radio's own slip if we have it, or as a message of DefiladeSE's.
func _tell(key: String, about: Dictionary) -> void:
	if _told.has([key, about]):
		return
	_told[[key, about]] = true
	var head := str(say.call(key, about)) if say.is_valid() else "%s belongs to %s" % [about.key, about.get("mod", "the game")]
	var body := str(say.call(key + ".about", about)) if say.is_valid() else "Choose another key for the radio under F9."
	if api.has_method("log_warn"):
		api.log_warn("%s. %s" % [head, body])
	if note.is_valid():
		note.call(head, body)
	elif api.has_method("show_toast"):
		api.show_toast("%s. %s" % [head, body])


# As players know it.
func _name_of(id: String) -> String:
	var se: Variant = api.get_se() if api.has_method("get_se") else null
	var mods: Variant = se.get("mods") if is_instance_valid(se) else null
	var one: Variant = mods.get(id) if mods is Dictionary else null
	var about: Variant = one.get("manifest") if one is Dictionary else null
	return about.name.left(40) if about is Dictionary and about.get("name") is String and about.name != "" else id


# --- The place -------------------------------------------------------------------------------------------

## Where a window of this size stands: on the lower edge at the right, or at the free place on that edge nearest to it if the game's panels or
## something of another mod is there. It stays where it is as long as that is free, so that it doesn't jump each time a panel shows something
## else. Without a free place it stands where it covers least. The open radio's size counts for the hidden one too, so that it slides straight down.
func place(size: Vector2, screen: Vector2, game: Variant = null, margin := Vector2(MARGIN, MARGIN)) -> Vector2:
	var taken := _panels(game)
	if kept_free.is_valid():
		taken.append_array(kept_free.call())
	if _for != [size, screen, margin]:
		_seen.clear()
	_see(taken)
	if _for == [size, screen, margin] and _at != Vector2.INF and _covered(Rect2(_at, size), taken) == 0.0:
		return _at
	_for = [size, screen, margin]
	var corner := (screen - size - margin).max(Vector2.ZERO)
	var least := INF
	_at = corner
	var xs := [corner.x, minf(margin.x, corner.x)]       # on a small screen the left edge may cover the least, though nothing is free
	for r in _seen:
		xs.append_array([r.position.x - GAP - size.x, r.end.x + GAP])
	for x: float in xs:
		if x < minf(margin.x, corner.x) or x > corner.x:
			continue
		var spot := Rect2(Vector2(x, corner.y), size)
		# What is there now counts first, then what was there before in this battle. Without that it would go to and fro
		# each time a panel comes and goes.
		var worth := (_covered(spot, taken) + _covered(spot, _seen)) * 1000.0 + corner.x - x
		if worth < least:
			least = worth
			_at = Vector2(x, corner.y)
	return _at


# Notes what has been on the screen. One place inside another counts once, and there is an end to how many are kept.
func _see(taken: Array[Rect2]) -> void:
	for r in taken:
		if _seen.any(func(old: Rect2) -> bool: return old.encloses(r)):
			continue
		_seen = _seen.filter(func(old: Rect2) -> bool: return not r.encloses(old))
		if _seen.size() >= MOST_SEEN:
			_seen.pop_front()
		_seen.append(r)


## A new battle: the corner may be free again.
func new_battle() -> void:
	_seen.clear()
	_at = Vector2.INF


static func _covered(mine: Rect2, taken: Array[Rect2]) -> float:
	var all := 0.0
	for r in taken:
		all += mine.intersection(r).get_area()
	return all


static func _panels(game: Variant) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not is_instance_valid(game):
		return out
	var command: Variant = game.get("command")
	if not is_instance_valid(command) or not command.has_method("panel_rects"):
		return out
	var all: Variant = command.panel_rects()
	if all is Array:
		for r in all:
			if r is Rect2 and r.has_area():
				out.append(r)
	return out


## Whether a window above ours lies over the radio's place. It counts if it takes the mouse there, so a picture with a hole in it doesn't.
func is_covered(ours: CanvasLayer) -> bool:
	if _at == Vector2.INF or not ours.is_inside_tree():
		return false
	var middle: Vector2 = _at + _for[0] / 2.0
	var root := ours.get_viewport()
	for layer: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		if layer.layer <= ours.layer or not layer.visible or layer.get_viewport() != root:
			continue
		for c: Control in layer.find_children("*", "Control", true, false):
			if c.mouse_filter == Control.MOUSE_FILTER_STOP and c.is_visible_in_tree() and Rect2(Vector2.ZERO, c.size).has_point(c.get_global_transform_with_canvas().affine_inverse() * middle):
				return true
	return false


## So that mods which restyle every window leave ours as it is.
static func leave_alone(node: Node) -> void:
	node.set_meta(MARK, true)


# --- Music of others ---------------------------------------------------------------------------------------

## The name of a mod that plays music of its own, or "". Only for the main menu, about once a second: in a battle it isn't asked.
func other_music(but: Array = []) -> String:
	var se: Variant = api.get_se() if api.has_method("get_se") else null
	var mods: Variant = se.get("mods") if is_instance_valid(se) else null
	if not mods is Dictionary:
		return ""
	var left := MOST
	for id in mods:
		if str(id) == str(api.mod_id) or str(id) in but or not mods[id] is Dictionary:
			continue
		var todo := []
		var nodes: Variant = mods[id].get("nodes")
		if nodes is Array:
			todo.append_array(nodes)
		todo.append(mods[id].get("instance"))
		while not todo.is_empty() and left > 0:
			var n: Variant = todo.pop_back()
			left -= 1
			if not is_instance_valid(n) or not n is Node:
				continue
			if n is AudioStreamPlayer and n.playing and not n.stream_paused and n.volume_db > -50.0 and "music" in str(n.name).to_lower():
				var about: Variant = mods[id].get("manifest")
				return str(about.name) if about is Dictionary and about.get("name") is String else str(id)
			todo.append_array(n.get_children())
	return ""
