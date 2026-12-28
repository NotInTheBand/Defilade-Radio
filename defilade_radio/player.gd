extends Node
## Plays songs on a channel of its own: one, and during a change two. Knows no list and no file.

signal over                          # the song has reached its end, or is about to: the next one may begin

const CHANNEL := "DefiladeRadioPlayer"
const SILENT := 0.0001
const STEPS_ASIDE := 0.25            # how loud the music stays while somebody speaks
const HEARD := -45.0                 # dB on a channel of voices that count as speaking
const RESTS := 2                     # songs that wait in memory to go on

var volume := 0.7                    # the player's, 0 to 1
var voices: Array = []               # names of the channels whose voices we make room for
var others_speak := false            # another mod lets somebody speak through the radio
var fade := 2.5
var field := false                   # sounds like an old field radio

## How clearly the station is heard, 0 to 1. The rest is static. It stays while the radio is open,
## and goes away by itself some seconds after the last turn once it is put away.
var strength := 1.0
var static_sound: AudioStream        # nothing: silence between the stations
const STATIC_LASTS := 4.0
const QUICK := 0.3                   # the fade while somebody turns the dial
var is_open := false
const STATIC_LOUD := 0.35

var song := ""
var length := 0.0
var _now: AudioStreamPlayer
var _offset := 0.0                   # seconds that were cut off in front
var _rests := {}                     # song -> [player, offset, length]
var _said_over := false
var _aside := 0.0
var _since_said := 10.0
var _held := false
var _static: AudioStreamPlayer
var _since_turned := 99.0
var _mute := 0.0                     # 0 to 1: the way to silence, for a mission that has the music
var mute_to := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	let_go()


func has_resting(id: String) -> bool:
	return _rests.has(id)


## `keep`: the song that plays now waits in memory, to go on there later.
func play(id: String, stream: AudioStream, gain := 0.0, from := 0.0, is_cut := false, whole := 0.0, keep := false) -> void:
	_channel()
	_go(keep)
	song = id
	length = whole if whole > 0.0 else stream.get_length()
	_offset = from if is_cut else 0.0
	_now = AudioStreamPlayer.new()
	_now.stream = stream
	_now.bus = CHANNEL
	_now.set_meta("loud", db_to_linear(gain))
	_now.finished.connect(_is_over.bind(_now))
	add_child(_now)
	_begin(_now)
	_now.play(0.0 if is_cut else from)
	_now.stream_paused = _held


func go_on(id: String, keep := false) -> bool:
	if not _rests.has(id):
		return false
	var one: Array = _rests[id]
	_rests.erase(id)
	_go(keep)
	song = id
	_now = one[0]
	_offset = one[1]
	length = one[2]
	_now.stream_paused = _held
	_begin(_now)
	return true


func _begin(player: AudioStreamPlayer) -> void:
	_said_over = false
	player.volume_linear = SILENT
	_turn(player, player.get_meta("loud") * strength)


func _go(keep: bool) -> void:
	if _now == null:
		return
	var old := _now
	_now = null
	if keep and not _said_over:
		_rests[song] = [old, _offset, length]
		_turn(old, SILENT, func() -> void:
			if _rests.values().any(func(r: Array) -> bool: return r[0] == old):
				old.stream_paused = true)
		while _rests.size() > RESTS:
			var first: String = _rests.keys()[0]
			_remove(_rests[first][0])
			_rests.erase(first)
	else:
		_turn(old, SILENT, _remove.bind(old))
	song = ""


# The louder one goes down as the other comes up, so that both together stay about as loud.
func _turn(player: AudioStreamPlayer, to: float, then := Callable()) -> void:
	if player.has_meta("turn") and player.get_meta("turn").is_valid():
		player.get_meta("turn").kill()
	var tween := player.create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if to > SILENT else Tween.EASE_IN)
	tween.tween_property(player, "volume_linear", to, minf(fade, QUICK) if _since_turned < 1.0 else fade)
	if then.is_valid():
		tween.tween_callback(then)
	player.set_meta("turn", tween)


func stop() -> void:
	_go(false)


func turned(how_clearly: float) -> void:
	strength = how_clearly
	_since_turned = 0.0
	if strength < 1.0 and _static == null and static_sound != null and not _held:
		_channel()
		_static = AudioStreamPlayer.new()
		_static.stream = static_sound
		_static.bus = CHANNEL
		_static.volume_linear = SILENT
		add_child(_static)
		_static.play()


# Follows the hand within a tenth of a second, so that nothing clicks.
func _tune_in(seconds: float) -> void:
	_since_turned += seconds
	if _now != null and not (_now.has_meta("turn") and _now.get_meta("turn").is_valid()):
		_now.volume_linear = maxf(move_toward(_now.volume_linear, _now.get_meta("loud") * strength, seconds * 10.0), SILENT)
	if _static != null:
		var lasts := is_open or _since_turned < STATIC_LASTS
		var to := STATIC_LOUD * sqrt(1.0 - strength) if lasts and not _held and _aside == 0.0 else 0.0
		_static.volume_linear = maxf(move_toward(_static.volume_linear, to, seconds * (4.0 if lasts else 0.3)), SILENT)
		if to == 0.0 and _static.volume_linear <= SILENT:
			_remove(_static)
			_static = null


func pause(yes: bool) -> void:
	_held = yes
	if _now != null:
		_now.stream_paused = yes


func is_paused() -> bool:
	return _held


func at() -> float:
	return _now.get_playback_position() + _offset if _now != null else 0.0


func forget_resting() -> void:
	for one in _rests.values():
		_remove(one[0])
	_rests.clear()


func _is_over(player: AudioStreamPlayer) -> void:
	if player == _now and not _said_over:
		_said_over = true
		over.emit()


func _process(seconds: float) -> void:
	if AudioServer.get_bus_index(CHANNEL) < 0:
		return
	if _now != null and not _said_over and not _held and length > 3.0 * fade and at() > length - fade:
		_said_over = true
		over.emit()
	_since_said = 0.0 if others_speak or _somebody_speaks() else _since_said + seconds
	_aside = move_toward(_aside, 1.0 if _since_said < 1.2 else 0.0, seconds * (4.0 if _since_said < 1.2 else 1.0))
	_tune_in(seconds)
	_mute = move_toward(_mute, mute_to, seconds)
	if _now != null and _now.stream_paused != (_held or _mute >= 1.0):
		_now.stream_paused = _held or _mute >= 1.0       # it goes on where it was
	_volume()


func _somebody_speaks() -> bool:
	for name_ in voices:
		var i := AudioServer.get_bus_index(name_)
		if i >= 0 and not AudioServer.is_bus_mute(i) and maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0)) > HEARD:
			return true
	return false


func loudness() -> float:
	return volume * lerpf(1.0, STEPS_ASIDE, _aside) * (1.0 - _mute)


func _volume() -> void:
	var i := AudioServer.get_bus_index(CHANNEL)
	var now := loudness()
	AudioServer.set_bus_mute(i, now <= SILENT)
	AudioServer.set_bus_volume_linear(i, maxf(now, SILENT))
	if AudioServer.is_bus_effect_enabled(i, 0) != field:
		AudioServer.set_bus_effect_enabled(i, 0, field)
		AudioServer.set_bus_effect_enabled(i, 1, field)


# Behind all of the game's, so that none of those gets another number.
func _channel() -> void:
	if AudioServer.get_bus_index(CHANNEL) >= 0:
		return
	var i := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(i, CHANNEL)
	for cut in [AudioEffectHighPassFilter.new(), AudioEffectLowPassFilter.new()]:
		# A headset can run at 8,000 or 16,000 samples. A filter above half of that gives numbers that aren't any.
		cut.cutoff_hz = minf(300.0 if cut is AudioEffectHighPassFilter else 3800.0, AudioServer.get_mix_rate() * 0.45)
		AudioServer.add_bus_effect(i, cut)
		AudioServer.set_bus_effect_enabled(i, AudioServer.get_bus_effect_count(i) - 1, false)
	# Effects come before the channel's volume, so that one always counts.
	AudioServer.add_bus_effect(i, AudioEffectHardLimiter.new())
	_volume()


func _remove(player: AudioStreamPlayer) -> void:
	if is_instance_valid(player):
		player.stop()
		player.queue_free()


## At once, without waiting for a picture.
func let_go() -> void:
	for child in get_children():
		child.stop()
		child.free()
	_now = null
	_static = null
	_rests.clear()
	song = ""
	var i := AudioServer.get_bus_index(CHANNEL)
	if i >= 0:
		AudioServer.remove_bus(i)
