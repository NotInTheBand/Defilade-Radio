extends RefCounted
## What the window has to show, put together from the parts of the radio. It only reads. What each field means stands at the top of window.gd.

var _steered := 0                    # the run of the mission that has had the radio: whoever took it back can give it again


## `others` is the mod that plays music of its own at the moment, so that Auto keeps quiet.
func of(radio: Node, others := "") -> Dictionary:
	var stations: RefCounted = radio.stations
	var player: Node = radio.player
	var places := []
	for id in stations.dial():
		if id != stations.AUTO:
			var one: Dictionary = stations.stations[id]
			places.append({"id": id, "name": one.name, "dial": stations.place_of(id), "from": "mission" if stations.is_mission(id) else str(one.get("from", ""))})
	var mission := _mission(radio.missions)
	var song := {}
	if mission.get("state") == "steers":
		var track: Dictionary = radio.missions.track
		if track.get("title", "") != "":
			song = {"title": track.title, "at": float(track.get("at", 0.0)), "seconds": float(track.get("seconds", 0.0))}
	elif stations.songs.has(player.song):
		song = {"title": stations.songs[player.song].title, "at": player.at(), "seconds": player.length}
	return {"part": radio.moments.now, "at": stations.at, "tuned": stations.tuned, "strength": stations.strength, "places": places, "on": radio.tuner.station(),
		"song": song, "paused": player.is_paused(), "volumes": {"music": player.volume * 100.0}, "mission": mission,
		"has_manager": places.any(func(one: Dictionary) -> bool: return one.id != stations.AMBIENCE and one.from == ""), "key": radio.beside.key_name(), "others": others}


func _mission(missions: RefCounted) -> Dictionary:
	if missions.run == 0:
		return {}
	var state := "no"
	if missions.asks():
		state = "asks"
	elif missions.has_music():
		state = "steers"
		_steered = missions.run
	elif missions.answer == false and missions.wants and _steered == missions.run:
		state = "given"
	return {"state": state, "title": missions.title, "locked": missions.is_locked, "hides": missions.hides()}
