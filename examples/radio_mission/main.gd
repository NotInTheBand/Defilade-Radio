extends Node
# A mission with music of its own. It asks for the radio once a battle begins, and steers the music without waiting for the answer.
# Somebody who says no hears their own radio, and still every voice.
# This example takes every battle for its own. A real mission calls `begin` when it starts, or it would push in front of others.

var api
var radio
var orders
var music                          # what take_over gave, while the mission runs


func _mod_init(the_api) -> void:
	api = the_api
	api.on("defilade_radio_here", _connect_radio)
	_connect_radio()
	api.register_hotkey("fight", KEY_F7, "Fighting begins", fight_begins)


func _connect_radio(_about = null) -> void:
	var ask := {"api": api, "version": 1, "needs": ["music", "voices"]}
	api.emit("defilade_radio_connect", ask)
	radio = ask.get("radio")
	music = null
	if radio != null:
		orders = radio.load_sound("music/orders.wav")


func _process(_seconds: float) -> void:
	if radio == null:
		return
	if music == null and api.is_in_match():
		begin()
	elif music != null and not api.is_in_match():
		music.end()                    # the player's radio goes on where it was
		music = null


func begin() -> void:
	music = radio.take_over({
		"title": "The Long Night",      # the player reads this in the question
		"hide_widget": true,
		"lists": {
			"quiet": {"songs": ["music/quiet_1.wav", "music/quiet_2.wav"], "shuffle": true, "fade": 1.0},
			"fight": ["music/fight.wav"],
		},
	})
	if music == null:
		api.log_warn("No music: " + radio.last_problem())
		return
	music.play("quiet")
	radio.say(orders, {"by": "radio"})


func fight_begins() -> void:
	if music != null:
		music.play("fight", {"fade": 0.5})


func _mod_unload() -> void:
	if radio != null:
		radio.close()
