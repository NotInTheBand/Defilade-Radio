extends Node
## The channels for sound that all mods share, how loud the player wants each of them, and how far the others go down while
## somebody speaks. They stand behind all of the game's own, so that none of those gets another number or changes.

const NAMES := {"music": "DefiladeRadioMusic", "voices": "DefiladeRadioVoices", "radio": "DefiladeRadioFar", "noises": "DefiladeRadioNoises", "sounds": "DefiladeRadioSounds", "signals": "DefiladeRadioSignals"}
const USUAL := {"music": 70.0, "voices": 100.0, "noises": 60.0, "sounds": 80.0, "signals": 25.0}      # what a player hears who has set nothing
const UNDER_VOICES := {"music": 0.4, "sounds": 0.5}     # how loud these stay while somebody speaks
const FOR_NOISES := 0.8              # noises need no more than this part of it: nobody has to make out words in them
const STAYS_DOWN := 1.2              # seconds until the others come back, or they would swell up between two lines
const SILENT := 0.0001

signal volumes_changed

var volumes := USUAL.duplicate()     # 0 to 100, the player's
var _speak := {}                     # who speaks -> how much
var _quiet := 0.0                    # 0 to 1: how far the others have gone down
var _since := INF


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## What isn't in `values` stays.
func use(values: Dictionary) -> void:
	var before := volumes.duplicate()
	for what in volumes:
		var value: Variant = values.get(what)
		if (value is float or value is int) and is_finite(value):
			volumes[what] = clampf(float(value), 0.0, 100.0)
	if volumes != before:
		_set_volumes()
		volumes_changed.emit()


## The three that the player sees. Noises go with the voices and signals with the sounds, always in the same share.
func use_three(values: Dictionary) -> void:
	var out := {}
	for what in ["music", "voices", "sounds"]:
		var value: Variant = values.get(what)
		if (value is float or value is int) and is_finite(value):
			out[what] = value
			for other: String in {"voices": ["noises"], "sounds": ["signals"]}.get(what, []):
				out[other] = value * USUAL[other] / USUAL[what]
	use(out)


func speaks(who: Object, how_much: float) -> void:
	if how_much > 0.0:
		_speak[who.get_instance_id()] = how_much
	else:
		_speak.erase(who.get_instance_id())


func open() -> void:
	if AudioServer.get_bus_index(NAMES.signals) > 0:
		return
	AudioServer.lock()                 # nothing is mixed while channels come or go
	for what in ["music", "voices", "noises", "sounds", "radio", "signals"]:
		var i := _add(NAMES[what])
		if what == "radio":
			AudioServer.set_bus_send(i, NAMES.voices)
			# What a radio leaves of a voice: neither the deep nor the high.
			for cut in [AudioEffectHighPassFilter.new(), AudioEffectLowPassFilter.new()]:
				cut.cutoff_hz = 380.0 if cut is AudioEffectHighPassFilter else 3400.0
				cut.db = AudioEffectFilter.FILTER_12DB
				AudioServer.add_bus_effect(i, cut)
			AudioServer.set_bus_volume_db(i, 3.0)       # about what a voice loses by that
	# Nothing is louder than the player's volume. Noises and signals are made here and stay as they are.
	for name_ in [NAMES.music, NAMES.voices, NAMES.radio, NAMES.sounds]:
		for k in 3:                         # one alone doesn't hold back everything
			AudioServer.add_bus_effect(AudioServer.get_bus_index(name_), AudioEffectHardLimiter.new())
	for what in volumes:
		_can_glide(AudioServer.get_bus_index(NAMES[what]), volumes[what] / 100.0)
	AudioServer.unlock()
	_set_volumes()


## The channel of one mod's music, inside of the one for all music. Silent until somebody lets it be heard.
func own(name_: String) -> String:
	open()
	if AudioServer.get_bus_index(name_) < 0:
		AudioServer.lock()
		var i := _add(name_)
		AudioServer.set_bus_send(i, NAMES.music)
		AudioServer.set_bus_mute(i, true)
		_can_glide(i)
		AudioServer.unlock()
	return name_


func set_own(name_: String, loud: float) -> void:
	var i := AudioServer.get_bus_index(own(name_))
	AudioServer.set_bus_mute(i, loud <= 0.0)
	_set_loud(i, loud)


func drop_own(name_: String) -> void:
	var i := AudioServer.get_bus_index(name_)
	if i > 0:
		AudioServer.lock()
		AudioServer.remove_bus(i)
		AudioServer.unlock()


func let_go() -> void:
	_speak.clear()
	_quiet = 0.0
	for name_ in NAMES.values():
		drop_own(name_)


func _add(name_: String) -> int:
	var i := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(i, name_)
	return i


# The volume of a channel itself jumps, and each jump is a click. An effect glides from one to the next. It has to come after the
# limiter, or that would work against it. `from`: how loud it is at first, or the very first sound would begin too quietly.
func _can_glide(i: int, from := SILENT) -> void:
	var loud := AudioEffectAmplify.new()
	loud.volume_linear = maxf(from, SILENT)
	AudioServer.add_bus_effect(i, loud)


func _set_loud(i: int, to: float) -> void:
	var loud: AudioEffectAmplify = AudioServer.get_bus_effect(i, AudioServer.get_bus_effect_count(i) - 1)
	loud.volume_linear = maxf(to, SILENT)


func _process(seconds: float) -> void:
	_since = 0.0 if not _speak.is_empty() else _since + seconds
	var wanted: float = _speak.values().max() if not _speak.is_empty() else _quiet if _since < STAYS_DOWN else 0.0
	if _quiet != wanted:
		_quiet = move_toward(_quiet, wanted, seconds * (3.3 if wanted > _quiet else 1.2))
		_set_volumes()


func _set_volumes() -> void:
	for what in volumes:
		var i := AudioServer.get_bus_index(NAMES[what])
		if i > 0:
			var now: float = volumes[what] / 100.0 * lerpf(1.0, UNDER_VOICES.get(what, 1.0), _quiet)
			AudioServer.set_bus_mute(i, now <= 0.0)
			_set_loud(i, now)
