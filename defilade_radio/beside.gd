extends RefCounted
## The radio beside others: whose key it is, where on the screen there is room, and whether another mod already plays music in the main menu.
## It only looks and answers. It never changes another mod or a setting of the game.

const KEYS := {"J": KEY_J, "I": KEY_I, "O": KEY_O, "F5": KEY_F5, "Insert": KEY_INSERT}     # what a player can choose, all free as the game comes
const ACTION := "radio"
const HOTKEYS := "res://scripts/core/hotkeys.gd"
const MODIFIERS := KEY_MASK_SHIFT | KEY_MASK_ALT | KEY_MASK_CTRL
const MARGIN := 24.0                 # to the edge of the screen: at the very edge the mouse moves the camera
const GAP := 12.0                    # to what others have there
const MOST_PLACES := 8               # of one mod
const MOST := 3000                   # nodes of other mods in one look for their music
const MARK := "glass_ui_skip"        # Glass UI (Nexus Mods) leaves whatever has it as it is

var api: Object
var key: int = KEY_J

var _hotkeys: Variant = null         # the game's own keys
var _stamp := -1
var _of_game := {}                   # the keys with an order of the game on them
var _told := {}
var _aside := {}                     # mod -> the places it wants to keep free
var _all_of_it := {}                 # mods that fill the screen
var _at := Vector2.INF               # where the radio stands, for this size and screen
var _for := [Vector2.ZERO, Vector2.ZERO]


func setup(the_api: Object) -> void:
	api = the_api
	if ResourceLoader.exists(HOTKEYS):
		var s: Variant = load(HOTKEYS)
		if s is GDScript and "stamp" in s and s.has_method("ids") and s.has_method("slots"):
			_hotkeys = s
	# DefiladeSE gets to know the key, so that the manager and other mods see it. It has nothing to call: hands.gd listens by itself, because a key
	# that is held means something, too.
	if api.has_method("register_hotkey"):
		api.register_hotkey(ACTION, KEY_J, "Radio", Callable())
	choose(str(api.register_setting("key", {"type": "choice", "label": "Key for the radio", "options": ["J", "I", "O", "F5", "Insert"], "default": "J"})))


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
		_tell("%s is also the key of the mod %s, which was there first. Choose another key for the radio under F9." % [OS.get_keycode_string(now), other])
		return false
	if _game_uses(e):
		_tell("The game has an order on %s, so the radio leaves the key alone. Choose another key for the radio under F9." % OS.get_keycode_string(now))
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


func _tell(what: String) -> void:
	if _told.has(what):
		return
	_told[what] = true
	if api.has_method("log_warn"):
		api.log_warn(what)
	if api.has_method("show_toast"):
		api.show_toast(what)


# --- The place -------------------------------------------------------------------------------------------

## Where a window of this size stands: at the bottom right, or at the free place nearest to it if the game's panels or something of another mod is
## there. It stays where it is as long as that is free, so that it doesn't jump each time a panel shows something else. Without a free place it
## stands where it covers least.
func place(size: Vector2, screen: Vector2, game: Variant = null) -> Vector2:
	var taken := _panels(game)
	for places in _aside.values():
		taken.append_array(places)
	if _for[0] == size and _for[1] == screen and _at != Vector2.INF and _covered(Rect2(_at, size), taken) == 0.0:
		return _at
	_for = [size, screen]
	var corner := (screen - size - Vector2(MARGIN, MARGIN)).max(Vector2.ZERO)
	var xs := [corner.x]
	var ys := [corner.y]
	for r in taken:
		xs.append_array([r.position.x - GAP - size.x, r.end.x + GAP])
		ys.append_array([r.position.y - GAP - size.y, r.end.y + GAP])
	var least := INF
	_at = corner
	for x: float in xs:
		for y: float in ys:
			var at := Vector2(x, y)
			if at != corner and (x < GAP or y < GAP or x > corner.x or y > corner.y):
				continue
			var worth := _covered(Rect2(at, size), taken) * 1000.0 + at.distance_to(corner)
			if worth < least:
				least = worth
				_at = at
	return _at


## A new battle: the corner may be free again.
func new_battle() -> void:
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


## Another mod needs the screen: true for all of it (Gods Eye View, an editor), or a list of Rect2 that it wants to keep free, such as its list of
## goals. false or [] when it is over. The music goes on. False if `what` is none of these.
func make_room(who: String, what: Variant) -> bool:
	if what is bool:
		if what:
			_all_of_it[who] = true
		else:
			_all_of_it.erase(who)
			_aside.erase(who)
		return true
	if not what is Array:
		return false
	var places: Array[Rect2] = []
	for r in what.slice(0, MOST_PLACES):
		if r is Rect2 and r.is_finite() and r.has_area():
			places.append(r)
	_all_of_it.erase(who)
	_aside.erase(who)
	if not places.is_empty():
		_aside[who] = places
	return places.size() == what.size()


## Whether the radio puts itself away for now.
func has_to_make_room() -> bool:
	return not _all_of_it.is_empty()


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
