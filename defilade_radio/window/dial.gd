extends RefCounted
## Where everything stands on the round dial. Only numbers: it knows no picture, no window and no station's songs.
##
## Angles are in degrees, clockwise from the top. Auto is a stop at the left end, below. After a gap the band begins, true to its numbers,
## so that turning feels the same everywhere.

const AUTO := "auto"
const AUTO_AT := 29.0                # as in stations.gd
const RIGHT_END := 88.0
const STOP := -130.0                 # Auto
const FIRST := -104.0                # where the band begins
const BAND := 240.0
const CATCH := 7.0                   # so near to the stop the cap clicks into it
const NOTCH := 2.0                   # the same for a station
const LOW := 42.5                    # the band that is always there. It grows for stations beyond it
const HIGH := 64.0
const GAME := 52.1                   # the game's own radio: a mark, never a stop
const ASIDE := [0.0, 2.0, -2.0, 4.0, -4.0, 6.0, -6.0, 8.0, -8.0, 10.0, -10.0, 12.0, -12.0]     # how far a name may stand beside its mark if that gives it room

var low := LOW
var high := HIGH
var has_auto := true                  # the player can switch Auto off. Then the band is all there is


func use(places: Array, with_auto := true) -> void:
	has_auto = with_auto
	low = LOW
	high = HIGH
	for one in places:
		low = minf(low, one.dial - 1.5)
		high = maxf(high, one.dial + 1.5)
	low = maxf(low, AUTO_AT + 0.5)
	high = minf(high, RIGHT_END)


## The stop at the left, in degrees and as a number.
func stop() -> float:
	return STOP if has_auto else FIRST


func left_end() -> float:
	return AUTO_AT if has_auto else low


func angle(at: float) -> float:
	if at < low and not has_auto:
		return FIRST
	if at <= AUTO_AT:
		return STOP
	if at < low:
		return remap(at, AUTO_AT, low, STOP, FIRST)
	return FIRST + (minf(at, high) - low) / (high - low) * BAND


## The number under an angle.
func at(degrees: float) -> float:
	if degrees < FIRST and not has_auto:
		return low
	if degrees < STOP + CATCH:
		return AUTO_AT
	if degrees < FIRST:
		return remap(degrees, STOP, FIRST, AUTO_AT, low)
	return low + minf(degrees - FIRST, BAND) / BAND * (high - low)


## The same for a hand that turns: right beside a station the cap clicks in. Over a wide dial a station is less than a pixel wide otherwise.
func caught(degrees: float, places: Array) -> float:
	var here := at(degrees)
	if here < low:
		return here
	var near := []
	for one in places:
		near.append([absf(angle(one.dial) - degrees), one.dial])
	near.sort()
	if near.is_empty() or near[0][0] > NOTCH:
		return here
	# Where two stand close together, there is something between them all the same.
	return near[0][1] if near.size() < 2 or near[0][0] < absf(angle(near[1][1]) - angle(near[0][1])) * 0.3 else here


## Which names there is room for: [{id, name, dial, angle: where the name stands}]. The station that is on comes first, then Auto, then
## whatever is near it. `wide` says how many degrees a name takes. `places` are the stations, `tuned` the id of the one that is on,
## `own` the one the player had before a mission came.
func names(places: Array, tuned: String, auto_name: String, wide: Callable, own := "") -> Array:
	var all := [{"id": AUTO, "name": auto_name, "dial": AUTO_AT}] if has_auto else []
	all.append_array(places)
	var middle := LOW
	for one in all:
		if one.id == tuned:
			middle = one.dial
	var rank := func(one: Dictionary) -> float: return -2.0 if one.id == tuned else -1.5 if one.id == own else -1.0 if one.id == AUTO else absf(one.dial - middle)
	var order := all.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return rank.call(a) < rank.call(b))
	var out := []
	for one in order:
		var here := angle(one.dial)
		var gap := 360.0
		for other in all:
			if other.id != one.id:
				gap = minf(gap, absf(angle(other.dial) - here))
		var half: float = wide.call(one.name) / 2.0
		for aside in ASIDE:
			if absf(aside) < gap * 0.4 or aside == 0.0:
				var spot: float = here + aside
				if out.all(func(there: Dictionary) -> bool: return _apart(there.angle, spot) > there.half + half):
					out.append({"id": one.id, "name": one.name, "dial": one.dial, "angle": spot, "half": half})
					break
	return out


static func _apart(a: float, b: float) -> float:
	return absf(wrapf(a - b, -180.0, 180.0))
