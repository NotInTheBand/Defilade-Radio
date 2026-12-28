extends RefCounted
## Which station is on, and which song comes next. Knows no file, no sound and no game, only lists and numbers.
##
## The radio plays the station it is tuned to, and nothing else changes that. "auto" is the first place on the dial. Only there does the
## match decide: each of its lines names a station. The knob turns freely, with static between the stations. The two buttons go to the
## nearest station in their direction.
## Guests are stations that are only there for a while: a mission's, or another mod's.

const AUTO := "auto"
const AMBIENCE := "ambience"
const LOWEST := 60                   # 30.0, in steps of 0.5
const HIGHEST := 175                 # 87.5
const AUTO_AT := 29.0                # the left end
const RIGHT_END := 88.0
const NO_AUTO_AT := 29.5             # the left end while Auto is switched off
const ROOMY := Vector2(42.5, 64.0)   # the part of the dial that is always there. It grows with the outermost stations
const BESIDE := 1.5                  # so far beyond them
const HAND := 5.0 / 240.0            # of the whole band: how far beside a station the hand still catches it. 5 degrees on the round dial
const REACH := 0.5                   # at least so far from its place a station is still heard. Less, if the next one is near: half the way to it
const CLEAN := 0.25                  # the part of that in which there is no static
const BUFFER := 0.3                  # for the buttons: a station so near is the one that is tuned already. Less, if the next one is near: half the way to it
const TAKEN := [103, 104, 105]       # around the game's own 52.1
const MISSION := 54.5                # where a mission's station would like to be
const MOST_PAST := 50
const INSTEAD := " instead"

var songs := {}
var stations := {}                   # all that are on the dial, guests too
var moments := {}                    # line -> station, "" for silence
var tuned := AUTO                    # the station in reach, "" for only static
var at := AUTO_AT                    # where the needle stands
var band := ROOMY                    # from where to where the dial shows numbers. The window draws exactly this
var strength := 1.0                  # 0 to 1: how clearly the station is heard
var moment := "menu"
var has_auto := true                 # the player can switch it off. Its lines are kept meanwhile
var kept := {}                       # line -> {"song", "at"}: where it stopped
var left := {}                       # line -> songs that haven't had their turn. Kept too, or a restart would begin with the same ones
var wish := ""                       # the station that was on and is gone. If it comes back before anybody turns the knob, it is on again

var _own := {}                       # the player's and Ambience, as they stand in the files
var _own_songs := {}
var _guests := {}                    # id -> {"station", "songs", "is_mission"}
var _skip := {}
var _home := {"tuned": AUTO, "at": AUTO_AT}      # where to go when a mission's station goes away
var by_itself := false               # the radio went to this station, not the player
var _waits := false                  # Auto is off, and there was no station to go to
var _past := []                      # [line, song], the last ones
var _dice := RandomNumberGenerator.new()     # our own: the game's shared one mustn't move


func _init() -> void:
	_dice.randomize()


# --- What there is ------------------------------------------------------------------------------------------

## What the files say now. The needle stays where it is, unless its own station has moved or is gone.
func use(what: Dictionary) -> void:
	_own = what.stations
	_own_songs = what.songs
	moments = what.moments
	_skip = {}
	for id in what.skip:
		_skip[id] = true
	_put_together()


## A station for a while. `dial` is a wish. False if there is no room for it, or if its id is one of the player's.
## `more`: others follow at once, so the dial is only put together with the last one.
func bring(station: Dictionary, its_songs: Dictionary, is_mission := false, more := false) -> bool:
	if station.id in [AUTO, AMBIENCE, ""] or _own.has(station.id) or not _guests.has(station.id) and _own.size() + _guests.size() >= HIGHEST - LOWEST + 1 - TAKEN.size():
		return false
	_guests[station.id] = {"station": station.duplicate(true), "songs": its_songs, "is_mission": is_mission}
	if not more:
		_put_together()
	return true


## The last of several is there.
func all_brought() -> void:
	_put_together()


## It goes. Whoever listens to a mission's is back where they were before it.
func send_away(id: String) -> void:
	if not _guests.has(id):
		return
	var was_mission: bool = _guests[id].is_mission
	var was_on := tuned == id
	_guests.erase(id)
	if was_mission:
		_forget(id)
		if was_on:
			go_home()
	_put_together()


func is_mission(id: String) -> bool:
	return _guests.has(id) and _guests[id].is_mission


## A mission that may steer has its station tuned in. `go_home` ends that.
func lend(id: String) -> void:
	if not is_mission(id) or tuned == id:
		return
	if not is_mission(tuned):
		_home = {"tuned": tuned, "at": at}
	_onto(id)


func go_home() -> void:
	return_to(_home.tuned, _home.at)


## Auto on or off. Whoever stands on it when it goes stands on the station that plays there, and hears the same song. When it comes back,
## the needle stays where it is.
func switch_auto(yes: bool) -> void:
	if yes == has_auto:
		return
	has_auto = yes
	if yes:
		if tuned == "":
			turn_to(at)
		return
	if _home.tuned == AUTO:
		_home = _a_home()
	if tuned == AUTO:
		_land()
	at = maxf(at, NO_AUTO_AT)


## Whether nobody chose what is on: Auto, or where the radio went by itself. Another mod's music for the main menu goes before that.
func is_unchosen() -> bool:
	return tuned == AUTO or by_itself


# Where to go when nobody says: Auto. Without it the station that would play there, Ambience, or the player's first one with songs.
# "" if there is none. Never a mod's or a mission's.
func _refuge() -> String:
	if has_auto:
		return AUTO
	var all := dial().filter(func(id: String) -> bool: return _own.has(id))
	var full := all.filter(func(id: String) -> bool: return stations[id].songs.any(func(song: String) -> bool: return songs.has(song) and not _skip.has(song)))
	for id in [_of_auto(), AMBIENCE]:
		if id in full:
			return id
	return full[0] if not full.is_empty() else AMBIENCE if AMBIENCE in all else all[0] if not all.is_empty() else ""


func _a_home() -> Dictionary:
	var to := _refuge()
	return {"tuned": to, "at": place_of(to) if to != "" else NO_AUTO_AT}


# There, by itself. Without Auto there may be nothing at all. Then the first station that comes is on.
func _land() -> void:
	var to := _refuge()
	if to != "":
		_onto(to)
	else:
		tuned = ""
		strength = 0.0
		at = maxf(at, NO_AUTO_AT)
		_waits = true
	by_itself = to != AUTO


## Exactly to where the needle was. If its station has moved, there, and if it is gone, to Auto.
func return_to(id: String, place: float) -> void:
	wish = ""
	turn_to(place)
	if id != tuned:
		if id == AUTO and has_auto or stations.has(id):
			_onto(id)
		elif id != "":
			_land()
			wish = id if id != AUTO else ""
	_note_home()


## Where to begin the next time: [station, place]. Never a mission's.
func place_to_keep() -> Array:
	if wish != "":
		return [wish, at]
	return [_home.tuned, _home.at] if is_mission(tuned) else [tuned, at]


func _put_together() -> void:
	var before := {}                     # station -> its songs
	for id in stations:
		before[id] = stations[id].songs
	var place := place_of(tuned) if tuned == AUTO or stations.has(tuned) else at
	stations = {}
	songs = {}
	for id in _guests:
		stations[id] = _guests[id].station.duplicate()
		songs.merge(_guests[id].songs)
	stations.merge(_own, true)
	songs.merge(_own_songs, true)
	_give_places()
	band = ROOMY
	for id in stations:
		band = Vector2(minf(band.x, stations[id].dial - BESIDE), maxf(band.y, stations[id].dial + BESIDE))
	band = band.clamp(Vector2.ONE * NO_AUTO_AT, Vector2.ONE * RIGHT_END)
	for id in stations:
		if before.has(id) and before[id] != stations[id].songs:
			_mix_in(id, before[id])
	if tuned == "":
		turn_to(at)
	elif not (tuned == AUTO and has_auto) and not stations.has(tuned):
		var gone := tuned
		_land()
		wish = gone if gone != AUTO else ""
	elif place_of(tuned) != place:
		_onto(tuned)
	else:
		var was := tuned
		turn_to(at)                      # a neighbour may be nearer now
		if tuned != was:
			_onto(was)
	if wish != "" and stations.has(wish):
		by_itself = false
		_onto(wish)
	if _waits and _refuge() != "":
		_land()
	if _home.tuned != "" and not (_home.tuned == AUTO and has_auto) and not stations.has(_home.tuned):
		_home = _a_home()


# The player's come first, and nothing that others bring moves one of them. Two with one frequency: whoever comes first by place and id
# keeps it, the other gets the next free one. The manager does the same.
# Then the guests: each gets the place it wishes for, if that is free, and only then those that found theirs taken. So a mod that is
# switched off and on again stands where it stood, and so do the others. A mission's comes last, because it stays only for a while.
func _give_places() -> void:
	var taken := {}
	if stations.has(AMBIENCE):
		stations[AMBIENCE].dial = 45.0
		taken[90] = true
	var first := func(a: Dictionary, b: Dictionary) -> bool: return a.place < b.place or a.place == b.place and a.id < b.id
	var own := _own.values().filter(func(s: Dictionary) -> bool: return s.id != AMBIENCE)
	own.sort_custom(first)
	for s in own:
		_give_place(s, taken)
	var guests := []
	for id in _guests:
		if not _own.has(id):
			guests.append(stations[id])
	guests.sort_custom(first)
	for of_mission in [false, true]:
		var late := []
		for s in guests:
			if is_mission(s.id) == of_mission:
				var wish_ := roundi(s.dial * 2.0)
				if wish_ < LOWEST or wish_ > HIGHEST or wish_ in TAKEN or taken.has(wish_):
					late.append(s)
				else:
					_give_place(s, taken)
		for s in late:
			_give_place(s, taken)


# The one it wishes for, or the next free one above it.
func _give_place(s: Dictionary, taken: Dictionary) -> void:
	var to := roundi(s.dial * 2.0)
	if to < LOWEST or to > HIGHEST:
		to = LOWEST
	for i in HIGHEST - LOWEST + 1:
		if to not in TAKEN and not taken.has(to):
			break
		to = to + 1 if to < HIGHEST else LOWEST
	taken[to] = true
	s.dial = to / 2.0


## Where the needle belongs while a mission has the music: at the mission's own station, or where one would stand.
func mission_place() -> float:
	var taken := {}
	for id in stations:
		if is_mission(id):
			return stations[id].dial
		taken[roundi(stations[id].dial * 2.0)] = true
	var to := roundi(MISSION * 2.0)
	while to < HIGHEST and (taken.has(to) or to in TAKEN):
		to += 1
	return to / 2.0


# --- The dial -----------------------------------------------------------------------------------------------

## The places on the dial, from left to right.
func dial() -> Array:
	var all := stations.values()
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dial < b.dial)
	return ([AUTO] if has_auto else []) + all.map(func(s: Dictionary) -> String: return s.id)


func place_of(id: String) -> float:
	return AUTO_AT if id == AUTO else stations[id].dial


## Right onto a station, chosen from the list.
func tune(id: String) -> void:
	if stations.has(id) or has_auto:
		wish = ""
		by_itself = false
		_onto(id if stations.has(id) else AUTO)


func _onto(id: String) -> void:
	tuned = id
	at = place_of(id)
	strength = 1.0
	_waits = false
	if wish == id:
		wish = ""
	_note_home()


func _note_home() -> void:
	if tuned != "" and not is_mission(tuned):
		_home = {"tuned": tuned, "at": at}


## The knob: anywhere.
func turn_to(place: float) -> void:
	at = clampf(place, AUTO_AT if has_auto else NO_AUTO_AT, RIGHT_END)
	tuned = ""
	strength = 0.0
	var all := dial()
	for i in all.size():
		var here := place_of(all[i])
		var reach := reach_of(all, i)
		var away := absf(at - here) / reach
		if away < 1.0:
			tuned = all[i]
			strength = clampf((1.0 - away) / (1.0 - CLEAN), 0.0, 1.0)
			_note_home()
			return


func turn(by: float) -> void:
	wish = ""
	_waits = false
	by_itself = false
	turn_to(at + by)


## How far beside its place the station at `i` of the dial is heard. The more numbers stand on the dial, the more of them the hand passes
## with the same turn, so it reaches further.
func reach_of(all: Array, i: int) -> float:
	return _half_way(all, i, REACH if all[i] == AUTO else maxf(REACH, (band.y - band.x) * HAND))


# `most`, or half the way to the nearer neighbour.
func _half_way(all: Array, i: int, most: float) -> float:
	for other in [i - 1, i + 1]:
		if other >= 0 and other < all.size():
			most = minf(most, absf(place_of(all[other]) - place_of(all[i])) / 2.0)
	return most


## The buttons: the nearest station to the right (1) or left (-1). At the end of the dial nothing happens.
func seek(way: int) -> bool:
	var to := to_seek(way)
	if to != "":
		tune(to)
	return to != ""


## Where a button would go, "" for nowhere.
func to_seek(way: int) -> String:
	var all := dial()
	for i in all.size():
		var n := i if way > 0 else all.size() - 1 - i
		if (place_of(all[n]) - at) * way >= _half_way(all, n, BUFFER):
			return all[n]
	return ""


# --- What plays ---------------------------------------------------------------------------------------------

## The station that plays, "" for silence.
func station() -> String:
	return _of_auto() if tuned == AUTO else tuned      # "" between two stations


# The station of the line that is on.
func _of_auto() -> String:
	var id: Variant = moments.get(moment)
	if id == "":
		return ""
	return id if id != null and stations.has(id) else AMBIENCE if stations.has(AMBIENCE) else ""


## What remembers a song of its own: each station, and each line of Auto.
func line() -> String:
	if tuned != AUTO:
		return tuned
	return "auto " + moment + ("" if missing() == "" else INSTEAD)


## The station that the player wants in this part of Auto and that isn't there: its mod is switched off, or the file is gone. Ambience
## plays instead, and remembers its songs apart, so that everything is as it was once the station is back. "" if nothing is missing.
func missing() -> String:
	var id: Variant = moments.get(moment)
	return id if tuned == AUTO and id is String and id != "" and not stations.has(id) else ""


## A new match: its lines begin with a new song, not in the middle of the last match's.
func new_match() -> void:
	for one in ["before", "battle", "end"]:
		kept.erase("auto " + one)
		kept.erase("auto " + one + INSTEAD)


## The songs that can be played now. In a line of Auto only those made for it, if the station has any with such a mark.
func fitting() -> Array:
	var id := station()
	if not stations.has(id):
		return []
	var all: Array = stations[id].songs.filter(func(s: String) -> bool: return songs.has(s) and not _skip.has(s))
	if tuned != AUTO:
		return all
	var some := all.filter(func(s: String) -> bool: return songs[s].moment in ["", moment])
	return some if not some.is_empty() else all


func fits(song: String) -> bool:
	return song != "" and song in fitting()


## The song after `last`, "" for the end.
func next(last := "", by_hand := false) -> String:
	var list := fitting()
	if list.is_empty():
		return ""
	var s: Dictionary = stations[station()]
	if s.repeat == "one" and last in list and not by_hand:
		return last
	if not s.shuffle:
		var i := list.find(last) + 1
		return "" if i >= list.size() and s.repeat == "off" and not by_hand else list[i % list.size()]
	var there := {}
	for one in list:
		there[one] = true
	var bag: Array = left.get(line(), []).filter(func(one: String) -> bool: return there.has(one))
	if bag.is_empty():
		if left.has(line()) and s.repeat == "off" and not by_hand:
			left.erase(line())           # whoever presses "next song" afterwards hears all of them again
			return ""
		bag = _mixed(list)
	if bag[0] == last and list.size() > 1:
		if bag.size() == 1:
			bag = _mixed(list.filter(func(one: String) -> bool: return one != last))
		else:
			bag.append(bag.pop_front())
	var out: String = bag.pop_front()
	left[line()] = bag
	return out


func _mixed(list: Array) -> Array:
	var bag := list.duplicate()
	for i in range(bag.size() - 1, 0, -1):
		var j := _dice.randi_range(0, i)
		var x: String = bag[i]
		bag[i] = bag[j]
		bag[j] = x
	return bag


# Songs that were just added don't have to wait until all others have had their turn.
func _mix_in(id: String, before: Array) -> void:
	var old := {}
	for one in before:
		old[one] = true
	var new: Array = stations[id].songs.filter(func(s: String) -> bool: return not old.has(s))
	for one in left:
		if one == id or one.begins_with("auto ") and moments.get(one.trim_prefix("auto "), AMBIENCE) == id:
			for song in new:
				if song not in left[one]:
					left[one].insert(_dice.randi_range(0, left[one].size()), song)


## What will come, for the window. Changes nothing.
func coming(last: String, count := 3) -> Array:
	var here := line()
	var was: Variant = left[here].duplicate() if left.has(here) else null
	var state := _dice.state
	var out := []
	for i in count:
		last = next(last)
		if last == "":
			break
		out.append(last)
	# What was mixed for the look ahead comes just like that later: the dice stand where they stood.
	_dice.state = state
	if was == null:
		left.erase(here)
	else:
		left[here] = was
	return out


func played(on_line: String, song: String) -> void:
	_past.append([on_line, song])
	if _past.size() > MOST_PAST:
		_past.pop_front()


## The one before on this station, or "".
func before() -> String:
	var there := fitting()
	var here := _past.filter(func(p: Array) -> bool: return p[0] == line() and p[1] in there)
	if here.size() < 2:
		return ""
	_past.erase(here[-1])
	_past.erase(here[-2])
	return here[-2][1]


func _forget(id: String) -> void:
	kept.erase(id)
	left.erase(id)


## Whether the radio has the music. Between two stations, paused or on a silent line it still does: whoever turned it there doesn't want
## to hear the game's. Only a radio without a single song gives it back.
func has_the_music() -> bool:
	return not songs.is_empty()
