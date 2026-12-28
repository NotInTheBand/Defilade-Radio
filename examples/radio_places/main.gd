extends Node
# Sounds around: rain everywhere, a siren that is heard near one place, guns now and then far away. They stop in a pause and end with
# the battle.

var api
var radio
var rain
var siren
var guns := []
var playing := false


func _mod_init(the_api) -> void:
	api = the_api
	api.on("defilade_radio_here", _connect_radio)
	_connect_radio()


func _connect_radio(_about = null) -> void:
	var ask := {"api": api, "version": 1}
	api.emit("defilade_radio_connect", ask)
	radio = ask.get("radio")
	playing = false
	if radio == null:
		return
	rain = radio.load_sound("sounds/rain.wav", {"gain": -6.0})
	siren = radio.load_sound("sounds/siren.wav")
	guns = [radio.load_sound("sounds/bang_1.wav"), radio.load_sound("sounds/bang_2.wav")]


func _process(_seconds: float) -> void:
	if radio == null or api.is_in_match() == playing:
		return
	playing = not playing
	if not playing:
		radio.stop_all(2.0)
		return
	radio.play(rain, {"pauses": true, "repeat": true, "fade": 3.0, "loudness": 0.5})
	radio.play(siren, {"pauses": true, "at": Vector3(40, 0, 25), "reach": 250.0, "repeat": 6, "pause": 1.5})
	# One of the two at a time, with 4 to 15 seconds between them.
	radio.play(guns, {"pauses": true, "one": true, "repeat": true, "pause": 4.0, "pause_up_to": 15.0, "loudness": 0.4})


func _mod_unload() -> void:
	if radio != null:
		radio.close()
