extends Node
## Plays songs on a channel of its own: one, and during a change two. Knows no list and no file.

signal over                          # the song has reached its end, or is about to: the next one may begin
signal soon                          # the song ends in a while: time to fetch the next one, so that no silence comes between

const CHANNEL := "DefiladeRadioPlayer"
const TUNER := "DefiladeRadioTuner"       # the songs alone, without the static: a station that isn't quite in reach sounds dull
const SILENT := 0.0001
const HEARD := -45.0                 # dB on a channel of voices that count as speaking
const RESTS := 2                     # songs that wait in memory to go on
const SOON := 20.0                   # seconds before the end
const OPEN := 20500.0                # Hz that a clear station is let through up to

# How long one song takes to give way to another, by hand. By itself it takes `fade`.
const BY_BUTTON := 0.45              # back, forward, next song
const BY_KNOB := 0.15                # the hand itself does the fading

const PAUSE_FADES := 0.05            # seconds to silence at pause and back
const PAUSE_AFTER := 0.1             # only then the sound stands still. Stopped while it is heard, it can click on a busy PC

const STATIC_LASTS := 4.0
const STATIC_LOUD := 0.5             # about 8 dB below a song of the usual loudness
const CRACKLE := 0.3                 # seconds of static between two stations, by button

const DEEP := -12.0                  # dB that the music steps back while a mission speaks
const DOWN := 48.0                   # dB a second
const UP := 5.0
const WAITS := 1.2                   # seconds of silence before it comes back

var volume := 0.4                    # the player's, 0 to 1
var rises := 3.0                     # seconds for the very first song after the start, so that nobody is startled
var fade := 2.5                      # seconds, when a song has ended or the match has gone on to another line of Auto
var voices := {}                     # channel -> dB that we step back while something is heard there
var others_speak := false            # another mod lets somebody speak through the radio
var is_open := false                 # while the radio is open, the static stays

## How clearly the station is heard, 0 to 1. The rest is static.
var strength := 1.0
var static_sound: AudioStream        # nothing: silence between the stations

var song := ""
var length := 0.0
var _now: AudioStreamPlayer
var _offset := 0.0                   # seconds that were cut off in front
var _rests := {}                     # song -> [player, offset, length, where it stopped]
var _ways := {}                      # player -> [how far it is in, 0 to 1, where that goes, seconds for the whole way, what comes then]
var _said_over := false
var _said_soon := false
var _back := 0.0                     # dB, how far we have stepped back
var _back_to := 0.0
var _since_said := 10.0
var _held := false
var _holds := 0.0                    # seconds on the way to standing still, up to PAUSE_AFTER
var _static: AudioStreamPlayer
var _static_now := 0.0
var _since_turned := 99.0
var _crackles := 0.0
var _clear := 1.0                    # `strength`, a moment later, so that nothing clicks
var _dulled := 1.0
var _mute := 0.0                     # 0 to 1: the way to silence, for a mission that has the music
var mute_to := 0.0
var _risen := 0.0                    # 0 to 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# The music plays on while a map loads.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	let_go()


func has_resting(id: String) -> bool:
	return _rests.has(id)


## `keep`: the song that plays now waits in memory, to go on there later. `takes`: seconds for the change, 0 for what fits.
## `part`: from where to where in the sound the song lies, if that isn't all of it. `from` is then counted from there.
func play(id: String, stream: AudioStream, gain := 0.0, from := 0.0, is_cut := false, whole := 0.0, keep := false, takes := 0.0, part := Vector2.ZERO) -> void:
	_channel()
	if _rests.has(id):
		_let_rest_go(id)                 # it begins anew
	_go(keep, takes)
	song = id
	length = whole if whole > 0.0 else stream.get_length()
	_offset = from if is_cut else -part.x
	_now = AudioStreamPlayer.new()
	_now.stream = stream
	_now.bus = TUNER
	_now.volume_linear = SILENT
	_now.set_meta("loud", db_to_linear(gain))
	_now.set_meta("ends", part.y > 0.0 and part.y < stream.get_length() - 0.05)      # before the sound does
	_now.finished.connect(_is_over.bind(_now))
	add_child(_now)
	_said_over = false
	_said_soon = false
	_turn(_now, 1.0, takes)
	_now.play(0.0 if is_cut else from + part.x)
	_now.stream_paused = _held


## `from`: where it stopped. Two stations can have the same song, and what rests may belong to the other one. Then it is false.
func go_on(id: String, keep := false, takes := 0.0, from := -1.0) -> bool:
	if not _rests.has(id) or from >= 0.0 and absf(_rests[id][3] - from) > 1.0:
		return false
	var one: Array = _rests[id]
	_rests.erase(id)
	_go(keep, takes)
	song = id
	_now = one[0]
	_offset = one[1]
	length = one[2]
	_now.stream_paused = _held
	_said_over = false
	_said_soon = false
	_turn(_now, 1.0, takes)            # from where it is: it may still be on its way out
	return true


func _go(keep: bool, takes := 0.0) -> void:
	if _now == null:
		return
	var old := _now
	_now = null
	if keep and not _said_over:
		_rests[song] = [old, _offset, length, old.get_playback_position() + _offset]
		_turn(old, 0.0, takes, func() -> void: old.stream_paused = true)
		while _rests.size() > RESTS:
			_let_rest_go(_rests.keys()[0])
	else:
		_turn(old, 0.0, takes, _remove.bind(old))
	song = ""


func _let_rest_go(id: String) -> void:
	var gone: AudioStreamPlayer = _rests[id][0]
	_rests.erase(id)
	_turn(gone, 0.0, BY_KNOB, _remove.bind(gone))     # it may still be heard


func _turn(player: AudioStreamPlayer, to: float, takes: float, then := Callable()) -> void:
	if takes <= 0.0:
		takes = minf(BY_BUTTON, fade) if _since_turned < 1.0 else fade
	_ways[player] = [_ways[player][0] if _ways.has(player) else 0.0, to, maxf(takes, 0.01), then]


func stop(takes := 0.0) -> void:
	_go(false, takes)


func turned(how_clearly: float) -> void:
	strength = how_clearly
	_since_turned = 0.0


## The needle has jumped from one station to the next.
func crackle() -> void:
	_crackles = CRACKLE


# Fades are on the players. What counts for all of them is in the last effect of the channel. Both glide from one value to the next,
# while the channel's own volume jumps, and that clicks.
func _set_loudness(seconds: float) -> void:
	_since_turned += seconds
	_crackles -= seconds
	_clear = move_toward(_clear, strength, seconds * 10.0)
	for player: AudioStreamPlayer in _ways.keys():
		var way: Array = _ways[player]
		if player.stream_paused and way[0] == way[1] and not way[3].is_valid():
			continue
		way[0] = move_toward(way[0], way[1], seconds / way[2])
		# As one goes down along a quarter of a circle, the other comes up along it. So both together stay about as loud.
		player.volume_linear = maxf(sin(way[0] * PI / 2.0) * player.get_meta("loud") * _clear * (clampf(1.0 - _holds / PAUSE_FADES, 0.0, 1.0) if player == _now else 1.0), SILENT)
		if way[0] == way[1] and way[3].is_valid():
			var then: Callable = way[3]
			way[3] = Callable()
			then.call()
	_dull()
	_set_static(seconds)
	var i := AudioServer.get_bus_index(CHANNEL)
	AudioServer.get_bus_effect(i, AudioServer.get_bus_effect_count(i) - 1).volume_linear = maxf(loudness(), SILENT)


# The closer to the station, the clearer: from the sound of a telephone to everything. The filter is never switched off: that clicks.
func _dull() -> void:
	var i := AudioServer.get_bus_index(TUNER)
	if i >= 0 and _clear != _dulled:
		_dulled = _clear
		AudioServer.get_bus_effect(i, 0).cutoff_hz = minf(900.0 * pow(OPEN / 900.0, _clear), AudioServer.get_mix_rate() * 0.45)


func _set_static(seconds: float) -> void:
	var stays := is_open or _since_turned < STATIC_LASTS
	var to := sqrt(1.0 - _clear) if stays else 0.0
	if _crackles > 0.0:
		to = maxf(to, 0.7)
	if _held or _back_to < 0.0:
		to = 0.0
	if to > 0.0 and _static == null and static_sound != null:
		_channel()
		_static = AudioStreamPlayer.new()
		_static.stream = static_sound
		_static.bus = CHANNEL
		_static.volume_linear = SILENT
		add_child(_static)
		_static.play(randf() * _static.stream.get_length())
	if _static == null:
		return
	_static_now = move_toward(_static_now, to, seconds * (8.0 if stays or to > 0.0 else 0.8))
	_static.volume_linear = maxf(_static_now * STATIC_LOUD, SILENT)
	if to == 0.0 and _static_now == 0.0:
		_remove(_static)
		_static = null


func pause(yes: bool) -> void:
	_held = yes                          # `_process` does the rest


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
	seconds = minf(seconds / Engine.time_scale, 0.1) if Engine.time_scale > 0.0 else 1.0 / 60.0     # the battle may run faster, music doesn't
	if _now != null and not _said_soon and at() > length - SOON:
		_said_soon = true
		soon.emit()
	if _now != null and not _said_over and not _held:
		var ends: bool = _now.get_meta("ends")
		var goes := fade if length > 3.0 * fade else length / 3.0
		if at() > length - goes and (ends or length > 3.0 * fade):
			_said_over = true
			if ends:
				_turn(_now, 0.0, length - at())      # nothing behind its end is heard, even if the next one is late
			over.emit()
	var wanted := _spoken()
	_since_said = 0.0 if wanted < 0.0 else _since_said + seconds
	if wanted < 0.0:
		_back_to = minf(wanted, _back_to)
	elif _since_said > WAITS:
		_back_to = 0.0
	_back = move_toward(_back, _back_to, seconds * (DOWN if _back_to < _back else UP))
	_mute = move_toward(_mute, mute_to, seconds)
	if (_now != null or _static != null) and not _held:
		_risen = move_toward(_risen, 1.0, seconds / rises)
	_holds = move_toward(_holds, PAUSE_AFTER if _held else 0.0, minf(seconds, PAUSE_FADES))     # silent in one picture, still in a later one
	var stands := (_held and _holds >= PAUSE_AFTER) or _mute >= 1.0
	if _now != null and _now.stream_paused != stands:
		_now.stream_paused = stands      # it goes on where it was
	_set_loudness(seconds)


func _spoken() -> float:
	var out := DEEP if others_speak else 0.0
	for name_: String in voices:
		var i := AudioServer.get_bus_index(name_)
		if i >= 0 and voices[name_] < out and not AudioServer.is_bus_mute(i) and _peak(i) > HEARD:
			out = voices[name_]
	return out


# How loud a channel is right now, over all pairs of loudspeakers: in surround a sound from behind isn't in the first one.
static func _peak(i: int) -> float:
	var out := -200.0
	for pair in AudioServer.get_bus_channels(i):
		out = maxf(out, maxf(AudioServer.get_bus_peak_volume_left_db(i, pair), AudioServer.get_bus_peak_volume_right_db(i, pair)))
	return out


func loudness() -> float:
	return volume * db_to_linear(_back) * (1.0 - _mute) * _risen


# Behind all of the game's, so that none of those gets another number.
func _channel() -> void:
	if AudioServer.get_bus_index(TUNER) >= 0:
		return
	AudioServer.lock()                   # or a sound that is being mixed right now could meet half a channel
	for name_ in [CHANNEL, TUNER]:
		var i := AudioServer.get_bus_index(name_)
		if i < 0:
			i = AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(i, name_)
	var clear := AudioEffectLowPassFilter.new()
	clear.resonance = 0.7
	# A headset can run at 8,000 or 16,000 samples. A filter above half of that gives numbers that aren't any.
	clear.cutoff_hz = minf(OPEN, AudioServer.get_mix_rate() * 0.45)
	AudioServer.add_bus_effect(AudioServer.get_bus_index(TUNER), clear)
	_dulled = 1.0
	# First nothing is louder than a sound can be, whatever a file says about itself. Only then comes how loud the player wants it.
	var i := AudioServer.get_bus_index(CHANNEL)
	for k in 3:                          # one alone doesn't hold back everything
		AudioServer.add_bus_effect(i, AudioEffectHardLimiter.new())
	var loud := AudioEffectAmplify.new()
	loud.volume_linear = maxf(loudness(), SILENT)
	AudioServer.add_bus_effect(i, loud)
	AudioServer.set_bus_send(AudioServer.get_bus_index(TUNER), CHANNEL)
	AudioServer.unlock()


func _remove(player: AudioStreamPlayer) -> void:
	_ways.erase(player)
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
	_ways.clear()
	_rests.clear()
	song = ""
	for name_ in [TUNER, CHANNEL]:
		var i := AudioServer.get_bus_index(name_)
		if i >= 0:
			AudioServer.remove_bus(i)
