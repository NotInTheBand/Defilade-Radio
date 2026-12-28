extends RefCounted
## Stations of other mods and of missions on the dial, for as long as they are there. The API has them (`lists` in api/desk.gd), the
## dial gets them through tuner.gd. Nothing of a mission's is written down. Of a mod's, only which one was tuned in and how far it was.

const MOST_SONGS := 500              # of one station
const AT_ONCE := 8                   # stations in one picture

var desk: Node
var tuner: RefCounted

var _here := {}                      # station -> the API's number of it
var _is_old := true                  # something has changed since the last look


func setup(the_desk: Node, the_tuner: RefCounted) -> void:
	desk = the_desk
	tuner = the_tuner
	desk.changed.connect(func() -> void: _is_old = true)


## In every picture. Not at once with each change: a mod that takes its station away and brings a new one keeps its listener.
func tick() -> void:
	if not _is_old:
		return
	_is_old = false
	var there := {}
	for one in desk.lists:
		var id := "%s/%s" % [one.mod, one.name]
		var n := 2
		while there.has(id):
			id = "%s/%s %d" % [one.mod, one.name, n]
			n += 1
		there[id] = one
	for id in _here.keys():
		if not there.has(id):
			_here.erase(id)
			tuner.send_away(id)
	var new := there.keys().filter(func(id: String) -> bool: return _here.get(id) != there[id].id)
	new.sort_custom(func(a: String, b: String) -> bool: return _here.has(a) and not _here.has(b))     # somebody may be listening to those
	var now := new.slice(0, AT_ONCE)
	var there_was_room: int = tuner.bring_all(now.map(func(id: String) -> Array: return _as_ours(id, there[id])))
	for i in there_was_room:
		_here[now[i]] = there[now[i]].id
	# The rest in the next picture. If the dial is full, as soon as somebody goes.
	_is_old = there_was_room == now.size() and new.size() > now.size()


## "mission", the name of the mod, or "" for a station of the player's.
func from(id: String) -> String:
	if not _here.has(id):
		return ""
	return "mission" if tuner.stations.is_mission(id) else id.get_slice("/", 0)


# A station of the API as tuner.gd takes it.
func _as_ours(id: String, one: Dictionary) -> Array:
	var songs := {}
	for i in mini(one.songs.size(), MOST_SONGS):
		var song := "%s/%d" % [id, i]
		var its: Dictionary = one.songs[i]
		songs[song] = {"id": song, "path": "", "file": its.title, "title": its.title, "artist": its.artist, "gain": 0.0, "seconds": its.seconds, "moment": "",
			"stream": desk.stream_of.bind(one.id, i), "why": desk.why_not.bind(one.id, i)}
	return [{"id": id, "name": one.name, "songs": songs.keys(), "shuffle": one.shuffle, "repeat": "all", "dial": one.dial if one.dial > 0.0 else tuner.stations.MISSION if one.mission != "" else 0.0, "place": 1000}, songs, one.mission != ""]
