extends RefCounted
## What the radio still knows after a restart: kept.json in the player's folder. Only this mod writes it, but it may be damaged or
## changed by anybody, so nothing in it is trusted.

const MOST_LINES := 300              # stations, and the four lines of Auto
const MOST_LEFT := 300               # a longer list is mixed anew after a restart, or the file would grow to megabytes
const LONGEST := 200                 # letters of a name

var tuned := "auto"
var chosen := "auto"                 # the station that the player tuned in by hand. Without Auto the needle may stand on another one by itself
var dial := 29.0
var heard := 0                       # the last wish from the manager's page that was done
var lines := {}                      # line -> {"song", "at"}
var left := {}                       # line -> songs still to come
## The radio is open or put away, for the menu and for battles apart: open at first in the menu, and out of the way in a battle.
var open := {"menu": true, "battle": false}


func read(got: Variant) -> void:
	if not got is Dictionary:
		return
	if got.get("tuned") is String and got.tuned.length() <= LONGEST:
		tuned = got.tuned
		chosen = got.chosen if got.get("chosen") is String and got.chosen.length() <= LONGEST else tuned
	if _is_number(got.get("dial")):
		dial = got.dial
	if _is_number(got.get("heard")):
		heard = int(got.heard)
	for id in _some(got.get("lines"), MOST_LINES):
		var one: Variant = got.lines[id]
		if one is Dictionary and _is_name(one.get("song")) and _is_number(one.get("at")) and one.at >= 0.0:
			lines[id] = {"song": one.song, "at": float(one.at)}
	for id in _some(got.get("left"), MOST_LINES):
		if got.left[id] is Array:
			left[id] = _once(got.left[id].slice(0, MOST_LEFT))
	if got.get("open") is Dictionary:
		for where in open:
			if got.open.get(where) is bool:
				open[where] = got.open[where]


## A copy that another core may write.
func to_write() -> Dictionary:
	return {"format": 1, "tuned": tuned, "chosen": chosen, "dial": dial, "heard": heard, "lines": lines.duplicate(true), "left": left.duplicate(true), "open": open.duplicate()}


static func _some(from: Variant, most: int) -> Array:
	return from.keys().filter(_is_name).slice(0, most) if from is Dictionary else []


static func _once(from: Array) -> Array:
	var seen := {}
	for one in from:
		if _is_name(one):
			seen[one] = true
	return seen.keys()


static func _is_name(x: Variant) -> bool:
	return x is String and x != "" and x.length() <= LONGEST


static func _is_number(x: Variant) -> bool:
	return (x is float or x is int) and is_finite(float(x))
