extends "res://help.gd"
## Whether something clicks when the loudness changes. A pure tone plays, and nothing of it is above 6 kHz. A jump is.

const ALLOWED := -70.0                   # dB. The jumps of a channel's own volume are at about -50 here, without them it is under -85

var _ear: AudioEffectCapture


func _tone() -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = 48000
	var data := PackedByteArray()
	data.resize(96000)
	for i in 48000:
		data.encode_s16(i * 2, int(sin(i / 48000.0 * TAU * 300.0) * 8000.0))
	wave.data = data
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_end = 48000
	return wave


func _listen() -> void:
	var high := AudioEffectHighPassFilter.new()
	high.cutoff_hz = 6000.0
	high.db = AudioEffectFilter.FILTER_24DB
	_ear = AudioEffectCapture.new()
	_ear.buffer_length = 5.0
	AudioServer.add_bus_effect(0, high)
	AudioServer.add_bus_effect(0, _ear)
	await wait(0.3)                      # beginning to listen in the middle of a tone is a jump of its own


## The loudest above 6 kHz while `what` happens, in dB.
func _clicks(what: Callable, seconds: float) -> float:
	_ear.clear_buffer()
	what.call()
	await wait(seconds)
	await until(func() -> bool: return _ear.get_frames_available() > 10000)     # on a busy PC the sound comes late
	var most := 0.0
	var heard := _ear.get_buffer(_ear.get_frames_available())
	check(heard.size() > 10000, "there was something to listen to")
	for sound in heard:
		most = maxf(most, absf(sound.x))
	return linear_to_db(maxf(most, 0.000001))


func _quiet(what: Callable, seconds: float, when: String) -> void:
	var loudest: float = await _clicks(what, seconds)
	check(loudest < ALLOWED, "no click %s (%.0f dB)" % [when, loudest])


func test_music_of_the_radio() -> void:
	var player: Node = load(mods.path_join(RADIO + "/player.gd")).new()
	add_child(player)
	player.voices = {"HqVoice": -12.0}
	player.volume = 0.8
	player.play("a", _tone())
	await wait(0.8)
	await _listen()
	var turn := create_tween()
	await _quiet(func() -> void: turn.tween_property(player, "volume", 0.2, 0.5), 0.8, "while the volume goes down")
	await _quiet(func() -> void: player.volume = 1.0, 0.5, "when it jumps up")
	await _quiet(func() -> void: player.pause(true), 0.5, "at pause")
	await _quiet(func() -> void: player.pause(false), 0.5, "when it goes on")
	await _quiet(func() -> void: player.play("b", _tone()), 1.0, "from one song to the next")
	player.queue_free()
	await get_tree().process_frame


## A sound that stands still while it can be heard clicks when the PC is busy just then. Seen once, on a slow Windows.
func test_silent_before_it_stands_still() -> void:
	var player: Node = load(mods.path_join(RADIO + "/player.gd")).new()
	add_child(player)
	player.fade = 0.1
	player.rises = 0.1
	player.play("a", _tone())
	for rate in [0, 60, 8]:
		Engine.max_fps = rate
		await wait(0.6)
		check(player._now.volume_linear > 0.9, "it is heard")
		player.pause(true)
		var before := 1.0
		while not player._now.stream_paused:
			before = player._now.volume_linear
			await get_tree().process_frame
		check(before < 0.001, "it was silent a picture before it stood still (%d pictures a second)" % rate)
		player.pause(false)
	Engine.max_fps = 0
	await wait(0.6)
	check(player._now.volume_linear > 0.9 and not player._now.stream_paused, "and it is all there again")
	player.queue_free()
	await get_tree().process_frame


func test_music_of_a_mission() -> void:
	var channels: Node = load(mods.path_join(RADIO + "/engine/channels.gd")).new()
	add_child(channels)
	channels.set_own("Try", 1.0)
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Try"), AudioEffectPanner.new())     # another mod's, which must not matter
	var one := AudioStreamPlayer.new()
	one.stream = _tone()
	one.bus = "Try"
	add_child(one)
	one.play()
	await wait(0.5)
	await _listen()
	await _quiet(func() -> void: channels.speaks(self, 1.0), 0.8, "when somebody speaks")
	channels.speaks(self, 0.0)
	Engine.time_scale = 0.0              # the battle stands still, and the voice was over before
	await _quiet(func() -> void: pass, 2.4, "when the music comes back")
	await until(func() -> bool: return channels._quiet == 0.0, 3.0)     # a slow computer needs longer
	same(channels._quiet, 0.0, "it is all there again, also while the battle stands still")
	Engine.time_scale = 1.0
	await _quiet(func() -> void: channels.use_three({"music": 30.0}), 0.5, "when the player turns it down")
	channels.game_voices = {"RadioSpk": -7.0}
	var soldier := AudioStreamPlayer.new()
	soldier.stream = _tone()
	soldier.bus = "RadioSpk"
	add_child(soldier)
	soldier.play()
	await wait(0.4)
	check(absf(channels._loud[channels.NAMES.music].volume_linear - 0.3 * db_to_linear(-7.0)) < 0.001, "it steps back for the game's soldiers, too")
	await _quiet(func() -> void: soldier.volume_db = -80.0, 3.0, "when they are done")
	check(absf(channels._loud[channels.NAMES.music].volume_linear - 0.3) < 0.001, "and comes back")
	soldier.queue_free()
	var fade := create_tween()
	await _quiet(func() -> void: fade.tween_method(func(loud: float) -> void: channels.set_own("Try", loud), 1.0, 0.1, 0.5), 0.8, "while one mod's music gets softer")
	one.queue_free()
	channels.drop_own("Try")
	channels.let_go()
	channels.queue_free()
	await get_tree().process_frame
