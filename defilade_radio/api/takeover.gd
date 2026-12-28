extends RefCounted
## A mod's music in the place of the player's. Everything here may be called at once and at any time: until the player says yes, and
## after a no, your music goes on without being heard, so that a later yes finds it where it should be.

signal changed                       # another answer. Ask `answer()`
signal song_changed                  # another track, or silence. Ask `playing()`

const HOW := {"fade": ["a number", 2.0, 0.0, 60.0], "gone": ["a number", -1.0, 0.0, 360000.0]}
const PLAY := {"fade": ["a number", 2.0, 0.0, 60.0], "gone": ["a number", -1.0, 0.0, 360000.0], "after": ["true or false", false], "back": ["true or false", false], "seed": ["a number", -1.0, 0.0, 9.0e15], "turn": ["a number", 0.0, 0.0, 99.0]}
const LEND := {"after": ["true or false", false]}
const LIST := {"shuffle": ["true or false", false], "once": ["true or false", false], "loudness": ["a number", 1.0, 0.01, 1.0], "fade": ["a number", 0.0, 0.0, 60.0], "pause": ["a number", 0.0, 0.0, 3600.0]}
const MOST_LISTS := 100

var _radio: WeakRef                  # the mod's radio.gd
var _door
var _n := 0
var _title := ""
var _wants_music := true
var _wants_hidden := false
var _asks_itself := false            # the mod shows the question in its own window
var _state := "waiting"              # waiting, asking, yes, no, over
var _hidden_too := false             # the player lets it hide the widget
var _lent := false                   # the mod lets the player's radio play for a while
var _lends_after := []               # the track at whose end the player's radio plays, [] for none
var _piece := {}                     # {"list", "before", "now"}: what is heard once while the radio is lent
var _by_setting := false             # the answer is the player's setting for every mission
var _begins := -1.0                  # the song that plays is still being read, and is to be heard from this second on. -1: its time runs
var _widget := "shown"
var _songs := {}                     # list -> its sounds
var _by_file := {}                   # name in the queue -> sound
var _since := 0                      # when the list that plays began, in ms of the computer's clock
var _later := []                     # [message, when]: what waits until its list is read
var _last := ["", -1]                    # what `song_changed` told last


## "waiting": another mod has the radio. "asking": the player hasn't said yet. "yes", "no": also when they change their mind. "over".
func answer() -> String:
	return _state


## Whether the player's setting for every mission gave the answer, so that nobody was asked this time.
func by_setting() -> bool:
	return _by_setting and _state in ["yes", "no"]


## Whether your music can be heard now.
func is_heard() -> bool:
	return _state == "yes" and _wants_music and not _lent


## Whether the widget is hidden for you now.
func hides_widget() -> bool:
	return _hidden_too and _widget == "hidden" and _state != "over"


## Only after `own_question`: what the player pressed in your own window. Once for each takeover, while `answer()` is "asking". Never your own
## idea: whoever has said no has said no. False if there is nothing to answer.
func reply(yes: Variant) -> bool:
	var radio := _open("reply")
	if radio == null or not radio._takes("reply", yes, [TYPE_BOOL], "true or false"):
		return false
	if not _asks_itself:
		return radio._wrong("reply: only after take_over with \"own_question\": true. Now Radio asks the player.", false, "wrong_request")
	return _door.desk.reply(self, yes)


## Plays one of your `lists` in place of what played before.
## A list that plays already goes on, also with another "seed": call `stop` first to begin it anew.
func play(list: Variant, options: Variant = null) -> bool:
	var radio := _open("play")
	if radio == null or not radio._takes("play", list, radio.TEXTS, "the name of a list"):
		return false
	list = str(list)
	if not _songs.has(list):
		return radio._wrong("play: there is no list \"%s\", only: %s." % [list.left(40), ", ".join(_songs.keys())], false)
	var o: Dictionary = radio._read("play", options, PLAY)
	return _send({"m": "music", "music": list, "fade": o.fade, "after": o.after, "back": o.back, "seed": int(o.seed) if o.seed >= 0.0 else randi(), "turn": int(o.turn)}, o.gone)


## The next track, or what waits for the end of this one.
func next(options: Variant = null) -> bool:
	var radio := _open("next")
	return false if radio == null else _how("next", options, {"m": "next_track"})


## Silence. The player's radio stays silent, too. To let it play use `lend`.
func stop(options: Variant = null) -> bool:
	var radio := _open("stop")
	return false if radio == null else _how("stop", options, {"m": "music", "music": ""})


## 0 to 1, of what the player has set. Never louder than that.
func set_loudness(value: Variant, options: Variant = null) -> bool:
	var radio := _open("set_loudness")
	if radio == null or not radio._takes("set_loudness", value, radio.NUMBERS, "a number") or not is_finite(value):
		return false
	return _how("set_loudness", options, {"m": "music_loudness", "loudness": clampf(value, 0.0, 1.0) * 100.0})


## True: the player's own radio plays for a while. Your music goes on without being heard. False: you are back.
## Meanwhile `play` with "back" is heard once, and then the player's radio goes on.
func lend(on: Variant = true, options: Variant = null) -> bool:
	var radio := _open("lend")
	if radio == null or not radio._takes("lend", on, [TYPE_BOOL], "true or false"):
		return false
	var o: Dictionary = radio._read("lend", options, LEND)
	_piece = {}
	_lends_after = _track() if on and o.after and not _lent else []
	if _lends_after.is_empty():
		_lent = on
	_door.desk.look()
	return true


## "shown", "hidden" (only if you asked with "hide_widget") or "locked" (no next and no choosing). Volume and taking the radio back always work.
func widget(how: Variant) -> bool:
	var radio := _open("widget")
	if radio == null or not radio._takes("widget", how, radio.TEXTS, "a text"):
		return false
	how = str(how)
	if not how in ["shown", "hidden", "locked"]:
		return radio._wrong("widget: \"%s\" is none of shown, hidden, locked." % how.left(40), false)
	if how == "hidden" and not _wants_hidden:
		return radio._wrong("widget: take_over was called without \"hide_widget\": true, so the player was never asked.", false)
	_widget = how
	_door.desk.look()
	return true


## Puts another list in the place of one, or adds one. If it plays, it goes on where it is, for an editor.
func change_list(list_name: Variant, list: Variant) -> bool:
	var radio := _open("change_list")
	if radio == null or not radio._takes("change_list", list_name, radio.TEXTS, "the name of a list"):
		return false
	list_name = str(list_name)
	var entry := _entry_of(radio, list_name, list)
	if entry.is_empty():
		return false
	var one := _one()
	one.music.queue.all[list_name] = entry
	if one.music.queue.now.get("name", "") == list_name:
		one.music.queue._known.clear()
		one.music.changed(entry)
	return true


## To the last seconds of a song of the list that plays, for whoever wants to hear how it goes on. `song` counts in the order they play now.
func near_end(song: Variant, seconds: Variant = 4.0) -> bool:
	var radio := _open("near_end")
	if radio == null or not radio._takes("near_end", song, radio.NUMBERS, "a number") or not radio._takes("near_end", seconds, radio.NUMBERS, "a number as its second") or playing(true).is_empty():
		return false
	_one().music.to_the_change(int(song), clampf(seconds, 0.0, 60.0) if is_finite(seconds) else 4.0)
	_begins = _one().music.queue.now.at
	return true


## {"list", "song" (from 0), "place" (in the order they play now), "title", "at", "seconds", "since": seconds since the list began, "rests"}, also
## while it isn't heard, or {} for silence. `pauses`: also in the pause between two songs. `rests` is what is left of it, and the rest is about
## the song that comes.
func playing(pauses := false) -> Dictionary:
	var one := _one()
	if one.is_empty() or _state == "over" or (one.music.queue.now.is_empty() if pauses else one.music.queue.is_silent()):
		return {}
	var now: Dictionary = one.music.queue.now
	return {"list": now.name, "song": now.order[now.i], "place": now.i, "rests": now.rests, "title": _by_file[now.file]._title if _by_file.has(now.file) else "", "at": now.at, "seconds": now.long, "since": (Time.get_ticks_msec() - _since) / 1000.0}


## Gives the radio back to the player for good. It goes on where it was.
func end() -> void:
	if _state == "over":
		return
	var one := _one()
	_state = "over"
	if not one.is_empty():
		one.music.let_go()
		one.deck.play_music(null, "", 100.0, false, 1.0)
	if is_instance_valid(_door):
		_door.desk.drop(self)
	changed.emit()


# --- For Radio itself ---------------------------------------------------------------------------------

# False if it asks for the music and has none that could be played. A list without a song is silence, and that may be all it wants.
func _begin(radio: RefCounted, o: Dictionary, lists: Variant) -> bool:
	_radio = weakref(radio)
	_door = radio._door
	_n = radio._n
	_title = o.title
	_wants_music = o.music
	_wants_hidden = o.hide_widget
	_asks_itself = o.own_question
	_widget = "hidden" if _wants_hidden else "shown"
	var entries := {}
	for name_ in lists if lists is Dictionary else {}:
		if not name_ is String or entries.size() >= MOST_LISTS:
			continue
		var entry := _entry_of(radio, name_, lists[name_])
		if not entry.is_empty():
			entries[name_] = entry
	var all := []
	for name_ in entries:
		all.append_array(_songs[name_])
	if _wants_music and (entries.is_empty() or not all.is_empty() and not all.any(radio._is_there)):
		return false
	var one := _one()
	one.music.begin(entries, func(file: String) -> AudioStream: return _door.loader.stream_of(_by_file[file]) if _by_file.has(file) and _by_file[file].is_ready() else null,
		func(file: String) -> float: return _by_file[file].seconds() if _by_file.has(file) else 0.0)
	one.music.is_coming = func(file: String) -> bool: return _by_file.has(file) and _by_file[file].why() == "" and _door.loader.stream_of(_by_file[file]) == null
	return true


# A list as the queue wants it, {} if it is none.
func _entry_of(radio: RefCounted, name_: String, given: Variant) -> Dictionary:
	if given is Array:
		given = {"songs": given}
	if not given is Dictionary:
		return radio._wrong("The list \"%s\" has to be an Array of songs or a Dictionary with \"songs\"." % name_.left(40), {})
	var before: Array = _songs.get(name_, [])
	var how: Dictionary = radio._read("list \"%s\"" % name_.left(40), radio._without(given, "songs"), LIST)
	_songs[name_] = radio._songs_of("list \"%s\"" % name_.left(40), given.get("songs"))
	# The same file as before stays the same sound, so that it goes on.
	for i in _songs[name_].size():
		for old: RefCounted in before:
			if old._file != "" and old._file == _songs[name_][i]._file and old._clip == _songs[name_][i]._clip:
				_songs[name_][i] = old
	var files := []
	for song in _songs[name_]:
		var file := "s%d" % song.get_instance_id()
		_by_file[file] = song
		files.append(file)
	return {"files": files, "shuffle": how.shuffle, "once": how.once, "loudness": how.loudness * 100.0, "fade": how.fade, "pause": how.pause}


func _one() -> Dictionary:
	return _door.entry(_n) if is_instance_valid(_door) else {}


# The mod's radio, or null if there is nothing to steer any more.
func _open(call_: String) -> RefCounted:
	var radio: RefCounted = _radio.get_ref() if _radio != null else null
	if radio == null or not radio._may(call_):
		return null
	return radio if _state != "over" else radio._wrong("%s: this takeover has ended." % call_, null, "over")


func _how(call_: String, options: Variant, message: Dictionary) -> bool:
	var o: Dictionary = _radio.get_ref()._read(call_, options, HOW)
	message["fade"] = o.fade
	return _send(message, o.gone)


func _send(message: Dictionary, gone: float) -> bool:
	if gone >= 0.0:
		message["gone"] = gone
	_later.append([message, Time.get_ticks_msec()])
	if gone < 0.0:                       # what somebody who joins late has missed is gone through together
		_tick()
	return true


func _is_read(message: Dictionary) -> bool:
	return not _songs.get(message.get("music", ""), []).any(func(s: RefCounted) -> bool: return s.is_loading() and s.seconds() <= 0.0)


# In every picture. In the order in which they were asked, so whatever comes behind a list that is still being read waits, too.
func _tick() -> void:
	var one := _one()
	while not _later.is_empty() and not one.is_empty() and _state != "over":
		var message: Dictionary = _later[0][0]
		# What somebody hears who comes later belongs together: gone through one by one, each would begin from nothing.
		if not _is_read(message) or message.has("gone") and not _later.all(func(l: Array) -> bool: return not l[0].has("gone") or _is_read(l[0])):
			break
		if message.has("gone"):
			message.gone += (Time.get_ticks_msec() - _later[0][1]) / 1000.0
		_later.pop_front()
		var was: String = one.music.queue.now.get("name", "")
		var before: Dictionary = one.music.queue.now
		if _lent and message.get("back", false):
			message["anew"] = true          # nobody hears what plays below, so it isn't gone on with
		one.music.hear(message)
		if not is_same(before, one.music.queue.now) and message.get("m") == "music":
			_begins = -1.0 if message.has("gone") else 0.0
		if _lent and message.get("back", false):
			_piece = {"list": message.music, "before": before, "now": {}}
		if one.music.queue.now.get("name", "") != was or message.has("gone"):
			_since = Time.get_ticks_msec() - int(message.get("gone", 0.0) * 1000.0)
	if one.is_empty() or _state == "over":
		return
	var plays: Dictionary = one.music.queue.now
	if _begins >= 0.0 and not plays.is_empty():
		# It counts from when it is there.
		if one.music.is_coming.call(plays.file):
			plays.at = _begins
			_since = Time.get_ticks_msec()
		else:
			_begins = -1.0
	_lend_by_itself(one.music.queue)
	var now := playing()
	var is_ := [now.get("list", ""), now.get("song", -1)]
	if not now.is_empty():
		# The one after it is ready before it is needed.
		var order: Array = one.music.queue.now.order
		var songs: Array = _songs.get(now.list, [])
		if songs.size() > order.max():
			var next_one: RefCounted = songs[order[(plays.i + 1) % order.size()]]
			_door.loader.stream_of(next_one)
			_door.loader.first(next_one)
			_door.loader.first(songs[now.song])
	if is_ != _last:
		if is_[0] != _last[0] and _last[0] != "" and is_[0] != "" and _since < Time.get_ticks_msec() - 200:
			_since = Time.get_ticks_msec()     # another list began by itself
		_last = is_
		song_changed.emit()


# What plays now, to notice when it is over.
func _track() -> Array:
	var one := _one()
	if one.is_empty() or one.music.queue.is_silent():
		return []
	var now: Dictionary = one.music.queue.now
	return [now.name, now.seed, now.round, now.i]


func _lend_by_itself(queue: RefCounted) -> void:
	var was := _lent
	if not _lends_after.is_empty() and _track() != _lends_after:
		_lends_after = []
		_lent = true
	if not _piece.is_empty():
		if _piece.now.is_empty():
			if queue.now.get("name", "") == _piece.list and queue.now.once and not is_same(queue.now, _piece.before):
				_piece.now = queue.now
				_lent = false
			elif not _piece.list in queue.waiting() and not _one().music.is_behind():      # over already, for somebody who came late
				_piece = {}
		elif not is_same(queue.now, _piece.now):
			_piece = {}
			_lent = true
	if _lent != was:
		_door.desk.look()


func _is(state: String, hidden: bool) -> void:
	if state == _state and hidden == _hidden_too:
		return
	_state = state
	_hidden_too = hidden
	changed.emit()
