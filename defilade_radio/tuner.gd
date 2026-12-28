extends RefCounted
## The radio's memory and its hand on the player: whoever turns, presses or starts a match says it here, and here it is decided which song
## is fetched and heard. What there is and what comes next is worked out in stations.gd, how it sounds in player.gd.

signal changed                       # another station, song or place on the dial: to show, and to write down
signal passed_over(song: Dictionary, why: String)     # it can't be played, and the next one follows

const PATIENCE := 10.0               # seconds until a guest's song has to be there
const RESTS := 0.12                  # seconds a station is in reach before its song is fetched: a quick turn over the dial fetches nothing

var stations: RefCounted
var kept: RefCounted
var player: Node
var jobs: Node
## (song, seconds) -> {"stream", "from", "cut", "length"} or {"why"}. Runs on another core.
var prepare := Callable()
var bad := {}                        # songs that can't be played, until the files change
var _passed := {}                    # those songs themselves, for another try

var _is_ready := false               # the files were read once
var _is_known := false               # what was kept has been read
var _asked := 0                      # which request for a song counts
var _fetching := ""                  # the song that is on its way
var _station := ""                   # the one that plays
var _line := ""                      # it, or the line of Auto
var _song_line := ""                 # what the song that plays belongs to: another one may still be on its way
var _waiting := {}                   # a guest's song that isn't ready yet
var _is_turning := false
var _in_reach := ""                  # the station under the needle, while it moves
var _since_reached := 0.0
var _is_over := false                # the song ended while the needle was moving
var _takes := 0.0                    # seconds the change to the next song takes: the hand is quicker than the match
var _next := {}                      # what comes after the song that plays, made ready before that ends: {"id", "got", "is_wanted"}


func begin() -> void:
	player.over.connect(_song_over)
	player.soon.connect(_song_soon)


func remember(got: Variant) -> void:
	kept.read(got)
	stations.kept = kept.lines
	stations.left = kept.left
	_is_known = true


# --- The player's hand -------------------------------------------------------------------------------------

func turn(by: float) -> void:
	player.pause(false)
	stations.turn(by)
	_turned()


## To a place on the dial, as the hand on the cap says it. The left end is Auto.
func turn_to(place: float) -> void:
	player.pause(false)
	stations.turn(place - stations.at)
	_turned()


func _turned() -> void:
	player.turned(stations.strength)
	if not _is_turning or stations.station() != _in_reach:
		_in_reach = stations.station()
		_since_reached = 0.0
	_is_turning = true
	changed.emit()


## Forward (1) and back (-1). False at the end of the dial.
func seek(way: int) -> bool:
	if not stations.seek(way):
		return false
	_landed(true)
	return true


## A station from the list.
func tune(id: String) -> void:
	var from: float = stations.at
	stations.tune(id)
	_landed(stations.at != from)


func next_song() -> void:
	player.pause(false)
	_try_again()
	_takes = player.BY_BUTTON
	_settle()
	_play_next(stations.next(player.song, true))


func song_before() -> void:
	var id: String = stations.before()
	if id != "":
		player.pause(false)
		_takes = player.BY_BUTTON
		_play(id)


## One certain song, chosen on the manager's page.
func play(song: String, on := "") -> void:
	_takes = player.BY_BUTTON
	if on != "" and stations.stations.has(on):
		stations.tune(on)
		player.turned(1.0)
		_settle(false)
	player.pause(false)
	if stations.songs.has(song):
		_play(song)
	else:
		_play(stations.next(player.song, true))


func _landed(has_jumped: bool) -> void:
	player.pause(false)
	player.turned(stations.strength)
	if has_jumped:
		player.crackle()
	_takes = player.BY_BUTTON
	_try_again()
	_settle()
	changed.emit()


# Nothing on this station could be read, and the player asks for it: perhaps the drive only slept, or another program held the files.
# Only by hand, or it would try for ever.
func _try_again() -> void:
	if _fetching != "" or not _is_ready or not stations.fitting().is_empty():
		return
	for id in stations.stations.get(stations.station(), {}).get("songs", []):
		if _passed.has(id):
			stations.songs[id] = _passed[id]
			_passed.erase(id)
			bad.erase(id)


# --- The match, the files, a mission -----------------------------------------------------------------------

func moment(now: String, is_new_match: bool) -> void:
	if is_new_match:
		_keep()
		stations.new_match()
		if _song_line.begins_with("auto ") and _song_line != "auto menu":
			_song_line = ""              # the last match's song isn't kept for this one
	stations.moment = now
	_takes = player.fade
	_settle()
	changed.emit()


func use(what: Dictionary) -> void:
	if not _is_known:
		remember(null)
	bad.clear()
	_passed.clear()
	_next = {}                           # the file may be another one now
	_keep()
	stations.use(what)
	if not _is_ready:
		_is_ready = true
		stations.by_itself = kept.by_itself
		stations.return_to(kept.tuned, kept.dial)
		player.strength = stations.strength
	_look_again()


## The player switches Auto on or off. Also before the files were read.
func use_auto(yes: bool) -> void:
	if yes == stations.has_auto:
		return
	_keep()
	stations.switch_auto(yes)
	_look_again()


func bring(station: Dictionary, songs: Dictionary, is_mission := false) -> bool:
	return bring_all([[station, songs, is_mission]]) == 1


## Several in one go: [[station, songs, is_mission], ...]. How many of them there was room for, from the first on.
func bring_all(all: Array) -> int:
	var n := 0
	for one in all:
		if not stations.bring(one[0], one[1], one[2], true):
			break
		n += 1
	if n > 0:
		stations.all_brought()
		_look_again()
	return n


func send_away(id: String) -> void:
	_keep()
	if stations.is_mission(id) and _song_line == id:
		_song_line = ""                  # where its song was isn't noted any more
	stations.send_away(id)
	_look_again()


func lend(id: String) -> void:
	stations.lend(id)
	_look_again()


func go_home() -> void:
	stations.go_home()
	_look_again()


func _look_again() -> void:
	if not _is_ready:
		return
	if player.strength != stations.strength:
		player.turned(stations.strength)
	_takes = player.fade
	_settle()
	changed.emit()


# --- What plays --------------------------------------------------------------------------------------------

func tick(seconds: float) -> void:
	_since_reached += seconds
	if not _waiting.is_empty():
		_ask_the_guest(seconds)
	if _is_turning and _since_reached > RESTS:
		var was := _station
		_takes = player.BY_KNOB
		_settle()
		if _station != was:
			changed.emit()


# The needle, the match or the files have moved. Whatever fits already just goes on.
func _settle(may_play := true) -> void:
	_is_turning = false
	if not _is_ready:
		return
	var to: String = stations.station()
	var line: String = stations.line()
	var same := to == _station
	if same and line == _line and _fetching != "" and stations.fits(_fetching):
		return
	if same and stations.fits(player.song):
		if line != _line:
			_asked += 1
			_fetching = ""
		_line = line
		_song_line = line                # the next line of Auto has the same song
		if _is_over:
			_song_over()
		return
	_is_over = false
	_keep()
	_station = to
	_line = line
	if to == "":
		_stop()
		return
	if not may_play:
		return
	var was: Dictionary = stations.kept.get(line, {})
	if stations.fits(was.get("song", "")):
		_play(was.song, was.at, true, true)
	else:
		_play(stations.next(player.song, true), 0.0, true)


func _song_over() -> void:
	if _is_turning:
		_is_over = true                  # perhaps the needle goes on to another station
		return
	_is_over = false
	stations.kept.erase(_song_line)
	_song_line = ""
	_takes = player.fade
	_play_next(stations.next(player.song))


# The song ends in a while. The next one is only looked up, not taken: until then somebody can still turn on, or the match go on.
func _song_soon() -> void:
	if _is_turning or _fetching != "" or _song_line == "":
		return
	var what: Array = stations.coming(player.song, 1)
	if what.is_empty():
		return
	var song: Dictionary = stations.songs[what[0]]
	if song.get("stream") is Callable:
		if song.stream.is_valid():
			song.stream.call()           # a guest's: the API begins to read it
		return
	var one := {"id": what[0], "got": null, "is_wanted": false, "asked": 0}
	_next = one
	jobs.run(prepare.bind(song, 0.0), func(got: Variant) -> void:
		one.got = got
		if one.is_wanted and got is Dictionary and got.has("why") and one.asked == _asked:
			_play(one.id)
		elif one.is_wanted:
			_got(got, one.asked, song, false))


# Plays what comes next, from its beginning. Mostly it is ready by now.
func _play_next(id: String) -> void:
	var one := _next
	_next = {}
	# If it couldn't be read before, it gets another try: a file may only just have been put back.
	if id == "" or one.get("id") != id or one.got is Dictionary and one.got.has("why"):
		_play(id)
		return
	_asked += 1
	_fetching = id
	if one.got == null:
		one.asked = _asked
		one.is_wanted = true
	else:
		_got(one.got, _asked, stations.songs[id], false)


## Notes where the song is that plays now.
func _keep() -> void:
	if player.song != "" and _song_line != "":
		stations.kept[_song_line] = {"song": player.song, "at": player.at()}


func _stop() -> void:
	_asked += 1
	_fetching = ""
	_song_line = ""
	player.stop(_takes)


# `keep`: the one that plays now waits in memory. `goes_on`: this one goes on where it waits, or else it begins anew.
func _play(id: String, from := 0.0, keep := false, goes_on := false) -> void:
	if id == "":
		_stop()
		changed.emit()
		return
	_asked += 1
	_fetching = ""
	if goes_on and player.go_on(id, keep, _takes, from):
		_song_line = _line
		changed.emit()
		return
	_fetching = id
	var song: Dictionary = stations.songs[id]
	if song.get("stream") is Callable:
		_waiting = {"song": song, "from": from, "keep": keep, "asked": _asked, "for": 0.0}
		_ask_the_guest(0.0)
		return
	jobs.run(prepare.bind(song, from), _got.bind(_asked, song, keep))


# A song of another mod's station is read by the API, not by us. It gives null until the song is ready.
func _ask_the_guest(seconds: float) -> void:
	if _waiting.asked != _asked:
		_waiting = {}
		return
	var one := _waiting
	var stream: Variant = one.song.stream.call() if one.song.stream.is_valid() else null
	var why: String = one.song.why.call() if one.song.get("why") is Callable and one.song.why.is_valid() else ""
	one["for"] += seconds
	if stream is AudioStream:
		_waiting = {}
		# The mod may have said where in the sound its song begins and ends, and how loud it is.
		var part := Vector2(stream.get_meta("from", 0.0), minf(stream.get_meta("to", INF), stream.get_length()))
		# A place in an .mp3 can't be found without the picture standing still, so such a song begins anew.
		var from: float = one.from if not stream is AudioStreamMP3 and one.from < part.y - part.x - 5.0 else 0.0
		_got({"stream": stream, "from": from, "cut": false, "length": part.y - part.x, "part": part, "gain": clampf(stream.get_meta("gain", 0.0), -24.0, 12.0)}, one.asked, one.song, one.keep)
	elif why != "":
		_waiting = {}
		_got({"why": why}, one.asked, one.song, one.keep)
	elif one["for"] > PATIENCE or not one.song.stream.is_valid():
		_waiting = {}
		_got({"why": "missing"}, one.asked, one.song, one.keep)


func _got(got: Variant, asked: int, song: Dictionary, keep: bool) -> void:
	if asked != _asked:
		return                           # somebody has turned on meanwhile
	_fetching = ""
	if not got is Dictionary or got.has("why"):
		bad[song.id] = {"file": song.file, "why": got.why if got is Dictionary else "damaged"}
		_passed[song.id] = song
		stations.songs.erase(song.id)
		passed_over.emit(song, bad[song.id].why)
		_play(stations.next(song.id, true), 0.0, keep)
		return
	player.play(song.id, got.stream, got.get("gain", song.gain), got.from, got.cut, got.length, keep, _takes, got.get("part", Vector2.ZERO))
	_song_line = _line
	stations.played(_line, song.id)
	changed.emit()


## The station that is on, "" for silence or static. The needle may be further already.
func station() -> String:
	return _station


## Everything that is to be written down, as it is now. Nothing before the file was read, or it would be lost.
func to_keep() -> Dictionary:
	if not _is_known:
		return {}
	_keep()
	var place: Array = stations.place_to_keep()
	if _is_ready:
		kept.tuned = place[0]
		kept.dial = place[1]
		kept.by_itself = stations.by_itself
	kept.lines = {}
	kept.left = {}
	for line in stations.kept:
		if not stations.is_mission(line):
			kept.lines[line] = stations.kept[line]
	for line in stations.left:
		if not stations.is_mission(line) and stations.left[line].size() <= kept.MOST_LEFT:
			kept.left[line] = stations.left[line]
	return kept.to_write()
