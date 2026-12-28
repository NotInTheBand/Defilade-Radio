extends RefCounted
## What the window has to show, put together from the parts of the radio. It only reads. What each field means stands at the top of window.gd.

var _steered := ""                   # the mission that has had the radio: whoever took it back can give it again


## `others` is the mod that plays music of its own at the moment, so that Auto keeps quiet.
func of(radio: Node, others := "") -> Dictionary:
	var stations: RefCounted = radio.stations
	var player: Node = radio.player
	var places := []
	for id in stations.dial():
		if id != stations.AUTO:
			var one: Dictionary = stations.stations[id]
			places.append({"id": id, "name": one.name, "dial": stations.place_of(id), "from": _from(radio, id)})
	var mission := _mission(radio.desk)
	if mission.get("state") == "steers":
		mission["at"] = stations.mission_place()
	var song := {}
	if mission.get("state") == "steers":
		var track: Dictionary = radio.desk.track
		if track.get("title", "") != "":
			song = {"title": track.title, "at": float(track.get("at", 0.0)), "seconds": float(track.get("seconds", 0.0))}
	elif stations.songs.has(player.song):
		song = {"title": stations.songs[player.song].title, "at": player.at(), "seconds": player.length}
	return {"part": radio.moments.now, "at": stations.at, "tuned": stations.tuned, "strength": stations.strength, "places": places, "on": radio.tuner.station(),
		"song": song, "paused": player.is_paused(), "volumes": radio.volumes(), "mission": mission,
		"has_manager": radio.has_manager or places.any(func(one: Dictionary) -> bool: return one.id != stations.AMBIENCE and one.from == ""), "key": radio.beside.key_name(), "others": others, "has_auto": stations.has_auto,
		"missing": _missing(stations)}


# The station that Auto should play now and that isn't there, by its name. Only one from a mod: its id ends with the name.
func _missing(stations: RefCounted) -> String:
	var id: String = stations.missing()
	return id.get_slice("/", 1) if "/" in id else ""


# "mission", the mod as the player knows it, or "" for a station of their own.
func _from(radio: Node, id: String) -> String:
	var mod: String = radio.guests.from(id)
	return mod if mod in ["", "mission"] else radio.name_of(mod)


func _mission(desk: Node) -> Dictionary:
	if desk.title == "":
		_steered = ""
		return {}
	var state := ""
	if desk.asks():
		state = "asks"
	elif desk.has_music():
		state = "steers"
		_steered = desk.title
	elif desk.can_give():
		state = "given" if _steered == desk.title else "no"
	return {"state": state, "title": desk.title, "locked": desk.is_locked, "hides": desk.hides() and not is_same(desk.room(), true)}
