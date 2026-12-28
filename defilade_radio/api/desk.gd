extends Node
## Who has the radio. One mod at a time may take it over, in the order in which they asked, and only after the player's yes. The player
## stands above all of them. Radio's own window reads and answers this file; it draws nothing.

signal changed                       # ask again what holds now

const MOST_NOES := 3                 # from then on this mod isn't asked about until the game closes. The player can still give it the radio
const REST_MS := 60000               # and what it does without asking counts for nothing for so long after each further no
const RULES := ["ask", "always", "never"]

var door: Node
var kept := ""                       # the file in which the setting lies
var rule := "ask":                   # the player's setting for all mods
	set(value):
		value = value if value in RULES else "ask"
		if value == rule:
			return
		rule = value
		_write()
		for take in _line:
			if take._state == "asking":
				take._state = "waiting"
		look()
var speaks := false                  # somebody talks, so the player's own music steps aside
var title := "":                     # what the one that asks or has the radio is called
	get: return _line[0]._title if not _line.is_empty() else ""
var is_locked := false:              # no next and no choosing
	get: return has_music() and _line[0]._widget == "locked"
var track := {}:                     # {"title", "list", "at", "seconds"} of a mod's music that is heard, or {}
	get: return _line[0].playing() if has_music() else {}
var lists := []:                     # [{"id", "mod", "name", "mission", "dial", "shuffle", "songs": [{"title", "artist", "seconds"}]}], the stations of mods
	get: return _lists()

var _said := {}                      # "mod title" -> the player's last answer, until the game closes
var _noes := {}                      # mod -> how often the player has said no
var _undone := {}                    # "mod what" -> [how often the player undid that, when last], for "music", "rest" and "hide"
var _line := []                      # takeover.gd, the first one has its turn
var _was := []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if kept != "" and FileAccess.file_exists(kept):
		var open := FileAccess.open(kept, FileAccess.READ)
		var read: Variant = JSON.parse_string(open.get_buffer(mini(open.get_length(), 1 << 20)).get_string_from_utf8()) if open != null else null
		open = null                    # Windows doesn't put a new file in the place of an open one
		if read is Dictionary and read.get("rule") in RULES:
			rule = read.rule


func _process(_seconds: float) -> void:
	for take in _line.duplicate():
		take._tick()


# --- For the window -----------------------------------------------------------------------------------

## Whether a mod's music is heard, so that the player's own has to be silent.
func has_music() -> bool:
	return not _line.is_empty() and _line[0].is_heard()


## Whether the player's own music waits because a mod asked for silence (`rest`).
func rests() -> bool:
	return door._all.values().any(func(one: Dictionary) -> bool: return one.rests)


## Whether a question waits for the player. `title` says from whom, `wants` for what.
func asks() -> bool:
	return not _line.is_empty() and _line[0]._state == "asking" and not _line[0]._asks_itself


## The player pressed the button for the next song while a mod's music is heard.
func next() -> void:
	if has_music() and not is_locked:
		_line[0].next()


## The player's key brought the hidden radio back. The mod's music goes on.
func show_again() -> void:
	for one in door._all.values():
		if is_same(one.room, true):
			one.room = false
			one.room_refused = true
			_undo(one.mod, "hide")
	if hides():
		_undo(door.entry(_line[0]._n).get("mod", ""), "hide")
		_line[0]._is(_line[0]._state, false)
	look()


## What the player set for "music", "voices" (with talking noises) and "sounds" (with signals), 0 to 100. What isn't there stays.
func set_volumes(values: Dictionary) -> void:
	door.channels.use_three(values)


## What the first one wants: "music", "hide" or both.
func wants() -> Array:
	return [] if _line.is_empty() else ["music"].slice(0, int(_line[0]._wants_music)) + ["hide"].slice(0, int(_line[0]._wants_hidden))


## The player's answer, also when they change their mind later. `for_all`: the same for every mission from now on.
func decide(yes: bool, for_all := false) -> void:
	if _line.is_empty():
		return
	var take: RefCounted = _line[0]
	_answer(take, yes)
	_said[_key_of(take)] = yes
	if not yes:
		var mod: String = door.entry(take._n).get("mod", "")
		_noes[mod] = _noes.get(mod, 0) + 1
		_undo(mod, "music")
	if for_all:
		rule = "always" if yes else "never"
	look()


## The same from the mod's own window, for its own question only, and only while that is open.
func reply(take: RefCounted, yes: bool) -> bool:
	if _line.is_empty() or _line[0] != take or not take._asks_itself or take._state != "asking" or yes and is_enough(take._n, "music"):
		return false
	_answer(take, yes)                 # for this one time, so nothing of it is remembered
	look()
	return true


## The player has their radio again, now. The mod's music goes on without being heard.
func take_back() -> void:
	for one in door._all.values():
		if one.rests:
			one.rests_refused = true
			_undo(one.mod, "rest")
		one.rests = false
	decide(false)
	look()


## Whether the player has undone this of the mod again and again, the last time just now. Then it can't be the player who wants it back.
func is_enough(n: int, what: String) -> bool:
	var undone: Array = _undone.get("%s %s" % [door.entry(n).get("mod", ""), what], [0, 0])
	return undone[0] >= MOST_NOES and Time.get_ticks_msec() - undone[1] < REST_MS


func give_again() -> void:
	decide(true)


## Whether there is a mod that the player could give the radio to.
func can_give() -> bool:
	return not _line.is_empty() and _line[0]._state == "no"


## Whether the widget has to be away. The player's key brings it back all the same.
func hides() -> bool:
	return not _line.is_empty() and _line[0].hides_widget() or door._all.values().any(func(one: Dictionary) -> bool: return is_same(one.room, true))


## What mods need of the screen: true for all of it, or the places (Rect2) that have to stay free, as beside.gd takes it.
func room() -> Variant:
	var out := []
	for one in door._all.values():
		if is_same(one.room, true):
			return true
		if one.room is Array:
			out.append_array(one.room)
	return out


## Only the places, for `kept_free` in beside.gd.
func kept_free() -> Array:
	var what: Variant = room()
	return what if what is Array else []


## The prepared stream of a song out of `lists`, or null while it is being read: then ask again in the next picture.
func stream_of(list_id: int, song: int) -> AudioStream:
	for one in door._all.values():
		for list in one.lists:
			if list.get_instance_id() == list_id and song >= 0 and song < list._songs.size():
				var stream: AudioStream = door.loader.stream_of(list._songs[song])
				return door.scripts.deck.not_for_music(stream) if stream != null else null      # a mission's own music may turn round and round, and this mustn't
	return null


## Why that song can't be played, or "" as long as it can or is still being read.
func why_not(list_id: int, song: int) -> String:
	for one in door._all.values():
		for list in one.lists:
			if list.get_instance_id() == list_id and song >= 0 and song < list._songs.size():
				return list._songs[song].why()
	return "gone"


func let_go() -> void:
	_line.clear()
	speaks = false


# --- Inside -------------------------------------------------------------------------------------------

func add(take: RefCounted) -> void:
	for other in _line.duplicate():
		if other._n == take._n:
			other.end()                    # one for each mod
	# Its page with the question is in front of the player right now. The one that asked in our window asks again afterwards.
	if take._asks_itself and asks():
		_line[0]._is("waiting", false)
		_line.push_front(take)
	else:
		_line.append(take)
	look()


func drop(take: RefCounted) -> void:
	_line.erase(take)
	var one: Dictionary = door.entry(take._n)
	if not one.is_empty() and not _line.any(func(t: RefCounted) -> bool: return t._n == take._n):
		one.deck.hear_music(false, 1.0)
	look()


func forget(n: int) -> void:
	for take in _line.filter(func(t: RefCounted) -> bool: return t._n == n):
		take.end()


## Gives the first one its turn, lets the right music be heard, and tells the window if anything is different now.
func look() -> void:
	# Who got a no doesn't keep the others waiting.
	if not _line.is_empty() and _line[0]._state == "no" and _line.any(func(t: RefCounted) -> bool: return t._state == "waiting"):
		var first: RefCounted = _line.pop_front()
		_line.append(first)
		while _line[0]._state != "waiting":
			_line.append(_line.pop_front())
	if not _line.is_empty() and _line[0]._state == "waiting":
		var take: RefCounted = _line[0]
		if rule != "ask":
			_answer(take, rule == "always", true)
		elif _said.has(_key_of(take)):
			_answer(take, _said[_key_of(take)])
		elif _noes.get(door.entry(take._n).get("mod", ""), 0) >= MOST_NOES and not take._asks_itself:
			_answer(take, false)
		else:
			take._is("asking", false)
	for take in _line:
		var one: Dictionary = door.entry(take._n)
		if not one.is_empty():
			one.deck.hear_music(take == _line[0] and take.is_heard(), 1.0)
	var now := [has_music(), rests(), asks(), hides(), room(), is_locked, title, can_give(), door._all.values().map(func(one: Dictionary) -> Array: return one.lists.map(func(l: RefCounted) -> int: return l.get_instance_id()))]
	if now != _was:
		_was = now
		changed.emit()


# One answer for everything that it wants.
func _answer(take: RefCounted, yes: bool, by_setting := false) -> void:
	take._by_setting = by_setting
	take._is("yes" if yes else "no", yes and take._wants_hidden and not is_enough(take._n, "hide"))


func _undo(mod: String, what: String) -> void:
	var key := "%s %s" % [mod, what]
	_undone[key] = [_undone.get(key, [0, 0])[0] + 1, Time.get_ticks_msec()]


func _key_of(take: RefCounted) -> String:
	return "%s %s" % [door.entry(take._n).get("mod", ""), take._title]


func _lists() -> Array:
	var out := []
	for one in door._all.values():
		for list in one.lists:
			out.append({"id": list.get_instance_id(), "mod": one.mod, "name": list._name, "mission": list._mission, "dial": list._dial, "shuffle": list._shuffle, "songs": list._songs.map(func(s: RefCounted) -> Dictionary: return {"title": s._title, "artist": s._artist, "seconds": s.seconds()})})
	return out


# Beside its place first, so that nobody ever reads half of it.
func _write() -> void:
	if kept == "":
		return
	DirAccess.make_dir_recursive_absolute(kept.get_base_dir())
	var open := FileAccess.open(kept + ".new", FileAccess.WRITE)
	if open == null:
		return
	open.store_string(JSON.stringify({"format": 1, "rule": rule}, "\t"))
	open.close()
	DirAccess.rename_absolute(kept + ".new", kept)
