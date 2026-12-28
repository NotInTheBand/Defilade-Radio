extends RefCounted
## What the window has to show, put together from the parts of the radio. It only reads. What each field means stands at the top of window.gd.

const MISSION := 54.5                # as in stations.gd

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
		mission["at"] = _place_of_mission(places)
	var song := {}
	if mission.get("state") == "steers":
		var track: Dictionary = radio.desk.track
		if track.get("title", "") != "":
			song = {"title": track.title, "at": float(track.get("at", 0.0)), "seconds": float(track.get("seconds", 0.0))}
	elif stations.songs.has(player.song):
		song = {"title": stations.songs[player.song].title, "at": player.at(), "seconds": player.length}
	return {"part": radio.moments.now, "at": stations.at, "tuned": stations.tuned, "strength": stations.strength, "places": places, "on": radio.tuner.station(),
		"song": song, "paused": player.is_paused(), "volumes": radio.volumes(), "mission": mission,
		"has_manager": radio.has_manager or places.any(func(one: Dictionary) -> bool: return one.id != stations.AMBIENCE and one.from == ""), "key": radio.beside.key_name(), "others": others, "has_auto": stations.has_auto}


# "mission", the mod as the player knows it, or "" for a station of their own.
func _from(radio: Node, id: String) -> String:
	var mod: String = radio.guests.from(id)
	return mod if mod in ["", "mission"] else radio.name_of(mod)


# Its own station, or else a free place near where that would be.
func _place_of_mission(places: Array) -> float:
	for one in places:
		if one.from == "mission":
			return one.dial
	for step in 40:
		for at: float in [MISSION + step * 0.5, MISSION - step * 0.5]:
			if at > 43.0 and at < 63.5 and places.all(func(one: Dictionary) -> bool: return absf(one.dial - at) >= 1.0):
				return at
	return MISSION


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
