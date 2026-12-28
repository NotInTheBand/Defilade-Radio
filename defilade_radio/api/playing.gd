extends RefCounted
## One sound or voice that a mod has begun. Nobody has to keep it: it goes on without, and ends by itself or with the mod.

signal finished                      # once, however it ended: by itself, by `stop`, by the next voice, or because the mod or Radio is gone

var _door                            # may be gone
var _n := 0                          # of the mod
var _id := 0                         # its number in around.gd, 0 for a voice
var _sounds := []
var _o := {}
var _went := false                   # it was handed to the engine
var _is_over := false
var _asked := 0                      # when it should have begun, in ms of the computer's clock
var _loud := -1.0


## Whether it goes on, also while it is still being read, waits for the battle, or is too far away to be heard.
func is_playing() -> bool:
	return not _is_over


## Whether it can be heard at this moment.
func is_heard() -> bool:
	var one := _one()
	if one.is_empty() or _is_over or not _went:
		return false
	return one.deck.is_talking() if _id == 0 else str(_id) in one.around.heard()


## Seconds into a voice, -1 for anything else.
func at() -> float:
	var one := _one()
	return maxf(one.deck.voice_at() - _start(), 0.0) if not one.is_empty() and _id == 0 and _went and not _is_over else -1.0


func stop(fade: Variant = 0.0) -> void:
	var one := _one()
	if one.is_empty() or _is_over:
		return
	if not _takes("stop", fade, [TYPE_FLOAT, TYPE_INT], "a number"):
		fade = 0.0                     # it ends all the same
	if _id == 0:
		if _went:
			one.deck.stop_line()
	elif _went:
		one.around.end({"n": _id, "fade": maxf(fade, 0.0) if is_finite(fade) else 0.0})
		if fade > 0.0:
			return                     # over when it can't be heard any more
	_over()


## 0 to 1, for a sound begun with `play`. A voice keeps the loudness it began with.
func set_loudness(value: Variant, fade: Variant = 0.0) -> void:
	var one := _one()
	if one.is_empty() or _is_over or _id == 0 or not _takes("set_loudness", value, [TYPE_FLOAT, TYPE_INT], "a number") or not _takes("set_loudness", fade, [TYPE_FLOAT, TYPE_INT], "a number as its second") or not is_finite(value):
		return
	_o.loudness = clampf(value, 0.0, 1.0)
	if _went:
		_hand_over(one, maxf(fade, 0.0) if is_finite(fade) else 0.0)


## Where a sound with a place is now. Call it about once a second, it glides there.
func move_to(place: Variant) -> void:
	var one := _one()
	if one.is_empty() or _is_over or _id == 0 or _o.at == null or not _takes("move_to", place, [TYPE_VECTOR3], "a Vector3") or not place.is_finite():
		return
	_o.at = place
	if _went:
		one.around.move({"n": _id, "spot": [place.x, place.y, place.z]}) if _o.pauses else _hand_over(one, 0.0)


# --- For Radio itself -------------------------------------------------------------------------------

func _one() -> Dictionary:
	return _door.entry(_n) if is_instance_valid(_door) else {}


func _takes(call_: String, value: Variant, kinds: Array, what: String) -> bool:
	var radio: Object = _one().ref.get_ref()
	return radio != null and radio._takes(call_, value, kinds, what)


func _start() -> float:
	return _sounds[0]._clip.get("from", 0.0)


func _over() -> void:
	if _is_over:
		return
	_is_over = true
	var one := _one()
	if not one.is_empty():
		one.playing.erase(self)
	finished.emit()


# In every picture.
func _look() -> void:
	var one := _one()
	if one.is_empty() or _is_over:
		return
	if _went:
		if _id > 0 and not one.around.has(_id) or _id == 0 and not one.deck.is_talking():
			_over()
		return
	if _sounds.any(func(s: RefCounted) -> bool: return s.is_loading() or s.is_ready() and _door.loader.stream_of(s) == null):
		return
	_sounds = _sounds.filter(func(s: RefCounted) -> bool: return s.is_ready())
	if _sounds.is_empty():
		_over()
		return
	_went = true
	if _id > 0:
		_hand_over(one, _o.fade)
		if not one.around.has(_id):
			_over()
		return
	var from: float = _o.from
	var began: bool
	var stream: AudioStream = _door.loader.stream_of(_sounds[0])
	if _o.noises and stream is AudioStreamWAV:         # as ours are. Anything else goes where recordings go
		began = one.deck.say_noises(stream, _o.by, _o.pauses, from)
	else:
		began = one.deck.say_line(stream, _o.by, from, _o.pauses)
		if began:
			one.deck._voice.volume_linear *= _o.loudness
	if not began:
		_over()


func _hand_over(one: Dictionary, fade: float) -> void:
	var message := {"n": _id, "sound": str(_id), "seed": _o.seed, "loudness": _o.loudness * 100.0, "fade": fade, "speed": _o.speed}
	if _o.pauses:
		message["starts"] = _o.starts
	if _o.at != null:
		message["at"] = _id
		message["spot"] = [_o.at.x, _o.at.y, _o.at.z]
		message["radius"] = _o.radius
	one.around.play(message, {"reach": _o.reach, "repeat": _o.repeat, "one": _o.one, "shuffle": _o.shuffle, "pause": _o.pause, "pause_up_to": _o.pause_up_to},
		_sounds.map(func(s: RefCounted) -> AudioStream: return _door.loader.stream_of(s)), _o.pauses)
