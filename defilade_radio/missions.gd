extends RefCounted
## What a mission of The Scenario Box and the radio say to each other. Decides nothing about sound: main.gd asks it.

signal changed
signal say(message: Dictionary)

const ASK := "Ask me"
const ALWAYS := "Always let them"
const NEVER := "Keep mine"

var choice := ASK                    # the player's setting
var remembered := {}                 # mission -> bool
var volume := 0.7
var run := 0                         # 0: none
var title := ""
var id := ""
var wants := false
var wants_hidden := false
var answer: Variant = null           # null: not yet, else bool
var is_shown := true                 # what the mission says about our window
var is_locked := false
var speaks := false
var rests := false                   # the editor plays something
var track := {}
var lists := []
var _yours := false                  # it has given the music back for a while
var _stream_of := Callable()


func here() -> void:
	say.emit({"do": "here", "v": 1, "run": run, "volume": volume})


## Whether the mission's music is heard and ours is silent.
func has_music() -> bool:
	return run > 0 and wants and answer == true and not _yours


func asks() -> bool:
	return run > 0 and (wants or wants_hidden) and answer == null


func hides() -> bool:
	return run > 0 and answer == true and (wants_hidden and is_shown == true and not _said_shown or not is_shown)


var _said_shown := false


func hear(m: Variant) -> void:
	if not m is Dictionary or not m.get("do") is String:
		return
	if m.do == "rest":
		rests = m.get("on") == true
		changed.emit()
		return
	var its: int = int(m.run) if m.get("run") is int or m.get("run") is float else 0
	if m.do == "begin":
		if its <= 0 or not (m.get("v") is int and m.v == 1):
			return
		_clear()
		run = its
		title = _text(m.get("title"))
		id = _text(m.get("id"))
		wants = m.get("take_over") == true
		wants_hidden = m.get("hide_widget") == true
		_stream_of = m.stream_of if m.get("stream_of") is Callable else Callable()
		if m.get("playlists") is Array:
			for one in m.playlists.slice(0, 8):
				if one is Dictionary and one.get("songs") is Array:
					lists.append({"name": _text(one.get("name")), "songs": one.songs.slice(0, 100).filter(func(s: Variant) -> bool: return s is Dictionary).map(
						func(s: Dictionary) -> Dictionary: return {"title": _text(s.get("title")), "seconds": float(s.seconds) if s.get("seconds") is float or s.get("seconds") is int else 0.0})})
		here()
		if m.get("test") == true or choice == ALWAYS:
			_answer(true)
		elif choice == NEVER:
			_answer(false)
		elif id != "" and remembered.has(id):
			_answer(remembered[id])
		elif not wants and not wants_hidden:
			_answer(false)
		changed.emit()
		return
	if its != run or run == 0:
		return
	match m.do:
		"playing": track = {"title": _text(m.get("title")), "at": m.get("at", 0.0), "seconds": m.get("seconds", 0.0)}
		"widget":
			if m.get("shown") is bool:
				is_shown = m.shown
				_said_shown = m.shown
			is_locked = m.get("locked") == true
		"yours": _yours = m.get("on") == true
		"speaking": speaks = m.get("on") == true
		"over": _clear()
		_: return
	changed.emit()


## The player decides, at any time.
func decide(yes: bool, remember := false) -> void:
	if run == 0:
		return
	if remember and id != "":
		remembered[id] = yes
	_answer(yes)
	changed.emit()


func _answer(yes: bool) -> void:
	answer = yes
	say.emit({"do": "answer", "run": run, "take_over": yes and wants, "hide_widget": yes and wants_hidden})


## A song of the mission's own playlist, or null. If the mod behind it is gone, so is the mission.
func stream(list: int, song: int) -> AudioStream:
	if run == 0:
		return null
	if not _stream_of.is_valid():
		_clear()
		changed.emit()
		return null
	var got: Variant = _stream_of.call(list, song)
	return got if got is AudioStream else null


func look() -> void:
	if run > 0 and not _stream_of.is_null() and not _stream_of.is_valid():
		_clear()
		changed.emit()


func _clear() -> void:
	run = 0
	title = ""
	id = ""
	wants = false
	wants_hidden = false
	answer = null
	is_shown = true
	_said_shown = false
	is_locked = false
	speaks = false
	track = {}
	lists = []
	_yours = false
	_stream_of = Callable()


static func _text(value: Variant) -> String:
	return value.strip_edges().replace("\n", " ").left(120) if value is String else ""
