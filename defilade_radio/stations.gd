extends RefCounted
## Which station is on, and which song comes next. Knows no file, no sound and no game, only lists and numbers.
##
## The radio plays the station it is tuned to, and nothing else changes that. "auto" is the first place on the dial. Only there does the
## match decide: each of its lines names a station. The knob turns freely, with static between the stations. The two buttons go to the
## nearest station in their direction.

const AUTO := "auto"
const LOWEST := 60                   # 30.0, in steps of 0.5
const HIGHEST := 175                 # 87.5
const AUTO_AT := 29.0                # the left end
const RIGHT_END := 88.0
const REACH := 1.5                   # how far from its place a station is still heard. Less, if the next one is near: half the way to it
const CLEAN := 0.25                  # the part of that in which there is no static
const BUFFER := 0.3                  # for the buttons: a station so near is the one that is tuned already. Less, if the next one is near: half the way to it
const TAKEN := [103, 104, 105]       # around the game's own 52.1

var songs := {}
var stations := {}
var moments := {}                    # line -> station, "" for silence
var skip := []
var tuned := AUTO                    # the station in reach, "" for only static
var at := AUTO_AT                    # where the needle stands
var strength := 1.0                  # 0 to 1: how clearly the station is heard
var moment := "menu"
var extra := []                      # stations of a mission, only while it runs
var kept := {}                       # station -> {"song", "at"}: where it stopped

var _bags := {}                      # station -> songs that haven't had their turn
var _past := []                      # [station, song], the last ones
var _dice := RandomNumberGenerator.new()     # our own: the game's shared one mustn't move


func _init() -> void:
	_dice.randomize()


func use(what: Dictionary) -> void:
	songs = what.songs
	stations = what.stations
	moments = what.moments
	skip = what.skip
	_bags.clear()
	_give_places()
	if tuned == "":
		turn_to(at)
	else:
		tune(tuned)                      # it may have another frequency now, or be gone


# Two with one frequency: whoever comes first by place and id keeps it, the other gets the next free one. The manager does the same.
func _give_places() -> void:
	var taken := {}
	if stations.has("ambience"):
		stations.ambience.dial = 45.0
		taken[90] = true
	var all := stations.values().filter(func(s: Dictionary) -> bool: return s.id != "ambience")
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [a.place, a.id] < [b.place, b.id])
	for s in all:
		var at := roundi(s.dial * 2.0)
		if at < LOWEST or at > HIGHEST:
			at = LOWEST
		for i in HIGHEST - LOWEST + 1:
			if at not in TAKEN and not taken.has(at):
				break
			at = at + 1 if at < HIGHEST else LOWEST
		taken[at] = true
		s.dial = at / 2.0


## The station that plays, "" for silence.
func station() -> String:
	if tuned != AUTO:
		return tuned                     # "" between two stations
	var id: Variant = moments.get(moment)
	if id == "":
		return ""
	return id if id != null and stations.has(id) else "ambience" if stations.has("ambience") else ""


## Right onto a station.
func tune(id: String) -> void:
	tuned = id if stations.has(id) else AUTO
	at = stations[tuned].dial if tuned != AUTO else AUTO_AT
	strength = 1.0


## The places on the dial, from left to right.
func dial() -> Array:
	var all := stations.values()
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dial < b.dial)
	return [AUTO] + all.map(func(s: Dictionary) -> String: return s.id)


func place_of(id: String) -> float:
	return AUTO_AT if id == AUTO else stations[id].dial


## The knob: anywhere.
func turn_to(place: float) -> void:
	at = clampf(place, AUTO_AT, RIGHT_END)
	tuned = ""
	strength = 0.0
	var all := dial()
	for i in all.size():
		var here := place_of(all[i])
		var other := i + (1 if at > here else -1)
		var reach := minf(REACH, absf(place_of(all[other]) - here) / 2.0) if other >= 0 and other < all.size() else REACH
		var away := absf(at - here) / reach
		if away < 1.0:
			tuned = all[i]
			strength = clampf((1.0 - away) / (1.0 - CLEAN), 0.0, 1.0)
			return


## The buttons: the nearest station to the right (1) or left (-1). At the end of the dial nothing happens.
func seek(way: int) -> bool:
	var all := dial()
	if way < 0:
		all.reverse()
	for i in all.size():
		var here := place_of(all[i])
		var buffer := BUFFER
		for other in [i - 1, i + 1]:
			if other >= 0 and other < all.size():
				buffer = minf(buffer, absf(place_of(all[other]) - here) / 2.0)
		if (here - at) * way >= buffer:
			tune(all[i])
			return true
	return false


# The songs that are there. In a line of Auto only those made for it, if the station has any with such a mark.
func fitting(id: String) -> Array:
	var all: Array = stations[id].songs.filter(func(s: String) -> bool: return songs.has(s) and s not in skip) if stations.has(id) else []
	if tuned != AUTO:
		return all
	var some := all.filter(func(s: String) -> bool: return songs[s].moment in ["", moment])
	return some if not some.is_empty() else all


## The song after `last` on this station, "" for the end.
func next(id: String, last := "", by_hand := false) -> String:
	var list := fitting(id)
	if list.is_empty():
		return ""
	var s: Dictionary = stations[id]
	if s.repeat == "one" and last in list and not by_hand:
		return last
	if not s.shuffle:
		var i := list.find(last) + 1
		return "" if i >= list.size() and s.repeat == "off" and not by_hand else list[i % list.size()]
	var bag: Array = _bags.get(id, []).filter(func(one: String) -> bool: return one in list)
	if bag.is_empty():
		if _bags.has(id) and s.repeat == "off" and not by_hand:
			return ""
		bag = list.duplicate()
		for i in range(bag.size() - 1, 0, -1):
			var j := _dice.randi_range(0, i)
			var x: String = bag[i]
			bag[i] = bag[j]
			bag[j] = x
	if bag[0] == last and bag.size() > 1:
		bag.append(bag.pop_front())
	elif bag[0] == last and list.size() > 1:
		bag = list.filter(func(one: String) -> bool: return one != last)
	var out: String = bag.pop_front()
	_bags[id] = bag
	return out


## What will come, for the window. Changes nothing.
func coming(id: String, last: String, count := 3) -> Array:
	var bags := _bags.duplicate(true)
	var state := _dice.state
	var out := []
	for i in count:
		last = next(id, last)
		if last == "":
			break
		out.append(last)
	_bags = bags
	_dice.state = state
	return out


func played(id: String, song: String) -> void:
	_past.append([id, song])
	if _past.size() > 50:
		_past.pop_front()


## The one before, or "".
func back() -> String:
	if _past.size() < 2:
		return ""
	_past.pop_back()
	return _past.pop_back()[1]
