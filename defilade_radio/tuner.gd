extends RefCounted
## The radio's memory and its hand on the player: whoever turns, presses or starts a match says it here, and here it is decided which song
## is fetched and heard. What there is and what comes next is worked out in stations.gd, how it sounds in player.gd.

signal changed                       # another station, song or place on the dial: to show, and to write down

const PATIENCE := 10.0               # seconds until a guest's song has to be there
const RESTS := 0.12                  # seconds the needle stands before a station's song is fetched

var stations: RefCounted
var kept: RefCounted
var player: Node
var jobs: Node
## (song, seconds) -> {"stream", "from", "cut", "length"} or {"why"}. Runs on another core.
var prepare := Callable()
var bad := {}                        # songs that can't be played, until the files change

var _is_ready := false               # the files were read once
var _is_known := false               # what was kept has been read
var _asked := 0                      # which request for a song counts
var _fetching := ""                  # the song that is on its way
var _station := ""                   # the one that plays
var _line := ""                      # it, or the line of Auto
var _song_line := ""                 # what the song that plays belongs to: another one may still be on its way
var _waiting := {}                   # a guest's song that isn't ready yet
var _is_turning := false
var _since_turned := 0.0
var _is_over := false                # the song ended while the needle was moving


func begin() -> void:
	player.over.connect(_song_over)


func remember(got: Variant) -> void:
	kept.read(got)
	stations.kept = kept.lines
	stations.left = kept.left
	_is_known = true


# --- The player's hand -------------------------------------------------------------------------------------

func turn(by: float) -> void:
	player.pause(false)
	stations.turn(by)
	player.turned(stations.strength)
	_since_turned = 0.0                  # the song is only fetched once the needle has rested for a moment
	_is_turning = true
	changed.emit()


## Forward (1) and back (-1). False at the end of the dial.
func seek(way: int) -> bool:
	if not stations.seek(way):
		return false
	_landed()
	return true


## A station from the list.
func tune(id: String) -> void:
	stations.tune(id)
	_landed()


func next_song() -> void:
	player.pause(false)
	_settle()
	_play(stations.next(player.song, true))


func song_before() -> void:
	var id: String = stations.before()
	if id != "":
		player.pause(false)
		_play(id)


## One certain song, chosen on the manager's page.
func play(song: String, on := "") -> void:
	if on != "" and stations.stations.has(on):
		stations.tune(on)
		player.turned(1.0)
		_settle(false)
	player.pause(false)
	if stations.songs.has(song):
		_play(song)
	else:
		_play(stations.next(player.song, true))


func _landed() -> void:
	player.pause(false)
	player.turned(stations.strength)
	_settle()
	changed.emit()


# --- The match, the files, a mission -----------------------------------------------------------------------

func moment(now: String, is_new_match: bool) -> void:
	if is_new_match:
		_keep()
		stations.new_match()
		if _song_line.begins_with("auto ") and _song_line != "auto menu":
			_song_line = ""              # the last match's song isn't kept for this one
	stations.moment = now
	_settle()
	changed.emit()


func use(what: Dictionary) -> void:
	if not _is_known:
		remember(null)
	bad.clear()
	_keep()
	stations.use(what)
	if not _is_ready:
		_is_ready = true
		stations.return_to(kept.tuned, kept.dial)
		player.strength = stations.strength
	_look_again()


func bring(station: Dictionary, songs: Dictionary, is_mission := false) -> bool:
	var could: bool = stations.bring(station, songs, is_mission)
	_look_again()
	return could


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
	_settle()
	changed.emit()


# --- What plays --------------------------------------------------------------------------------------------

func tick(seconds: float) -> void:
	_since_turned += seconds
	if not _waiting.is_empty():
		_ask_the_guest(seconds)
	if _is_turning and _since_turned > RESTS:
		_settle()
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
		_play(was.song, was.at, true)
	else:
		_play(stations.next(player.song, true), 0.0, true)


func _song_over() -> void:
	if _is_turning:
		_is_over = true                  # perhaps the needle goes on to another station
		return
	_is_over = false
	stations.kept.erase(_song_line)
	_song_line = ""
	_play(stations.next(player.song))


## Notes where the song is that plays now.
func _keep() -> void:
	if player.song != "" and _song_line != "":
		stations.kept[_song_line] = {"song": player.song, "at": player.at()}


func _stop() -> void:
	_asked += 1
	_fetching = ""
	_song_line = ""
	player.stop()


func _play(id: String, from := 0.0, keep := false) -> void:
	if id == "":
		_stop()
		changed.emit()
		return
	_asked += 1
	_fetching = ""
	if keep and player.go_on(id, true):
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
	one["for"] += seconds
	if stream is AudioStream:
		_waiting = {}
		# A place in an .mp3 can't be found without the picture standing still, so such a song begins anew.
		var from: float = one.from if not stream is AudioStreamMP3 and one.from < stream.get_length() - 5.0 else 0.0
		_got({"stream": stream, "from": from, "cut": false, "length": stream.get_length()}, one.asked, one.song, one.keep)
	elif one["for"] > PATIENCE or not one.song.stream.is_valid():
		_waiting = {}
		_got({"why": "missing"}, one.asked, one.song, one.keep)


func _got(got: Variant, asked: int, song: Dictionary, keep: bool) -> void:
	if asked != _asked:
		return                           # somebody has turned on meanwhile
	_fetching = ""
	if not got is Dictionary or got.has("why"):
		bad[song.id] = {"file": song.file, "why": got.why if got is Dictionary else "damaged"}
		stations.songs.erase(song.id)
		_play(stations.next(song.id, true), 0.0, keep)
		return
	player.play(song.id, got.stream, song.gain, got.from, got.cut, got.length, keep)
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
	kept.lines = {}
	kept.left = {}
	for line in stations.kept:
		if not stations.is_mission(line):
			kept.lines[line] = stations.kept[line]
	for line in stations.left:
		if not stations.is_mission(line) and stations.left[line].size() <= kept.MOST_LEFT:
			kept.left[line] = stations.left[line]
	return kept.to_write()
