extends SceneTree
## Makes the test tones for the examples: godot --headless --script tones.gd -- <folder with the examples>
## They are only there so that something can be played. They aren't music, and nobody should have to listen to them.

const RATE := 22050
const ALL := {
	"radio_hello/sounds/hello.wav": [1.0, 440.0], "radio_places/sounds/rain.wav": [2.0, 0.0], "radio_places/sounds/siren.wav": [1.5, 700.0],
	"radio_places/sounds/bang_1.wav": [0.4, 60.0], "radio_places/sounds/bang_2.wav": [0.4, 50.0], "radio_mission/music/quiet_1.wav": [3.0, 220.0],
	"radio_mission/music/quiet_2.wav": [3.0, 262.0], "radio_mission/music/fight.wav": [4.0, 330.0], "radio_mission/music/orders.wav": [1.2, 520.0],
	"radio_station/music/first.wav": [3.0, 294.0], "radio_station/music/second.wav": [3.0, 349.0]}


func _init() -> void:
	var to: String = OS.get_cmdline_user_args()[0]
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	for file in ALL:
		var data := PackedByteArray()
		var most := int(ALL[file][0] * RATE)
		data.resize(most * 2)
		for i in most:
			var loud := 0.2 * minf(1.0, minf(i, most - i) / 500.0)
			var value := sin(TAU * ALL[file][1] * i / RATE) if ALL[file][1] > 0.0 else dice.randf_range(-1.0, 1.0)
			data.encode_s16(i * 2, int(value * loud * 32767.0))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = RATE
		wav.data = data
		DirAccess.make_dir_recursive_absolute(to.path_join(file).get_base_dir())
		wav.save_to_wav(to.path_join(file))
	quit()
