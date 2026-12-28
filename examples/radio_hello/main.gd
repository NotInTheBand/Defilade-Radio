extends Node
# The smallest mod that uses Radio: F8 plays a voice.

var api
var radio                          # keep it here: when nobody holds it any more, everything it plays ends
var why := "radio_missing"
var hello


func _mod_init(the_api) -> void:
	api = the_api
	api.on("defilade_radio_here", _connect_radio)     # Radio starts after us, or again
	_connect_radio()                                  # Radio is there already
	api.register_hotkey("hello", KEY_F8, "Say hello", _say_hello)


# All mods are there now, so this is the time to tell the player what is missing.
func _mod_ready(_the_api) -> void:
	match why:
		"radio_missing": api.notify("This mod needs Defilade - Radio. Get it on Nexus Mods, or turn it on under F9.", "warn", 8.0)
		"radio_too_old": api.notify("This mod needs a newer version of Defilade - Radio.", "warn", 8.0)


func _connect_radio(_about = null) -> void:
	var ask := {"api": api, "version": 1}
	api.emit("defilade_radio_connect", ask)
	radio = ask.get("radio")
	why = ask.get("why", "radio_missing")
	if radio != null:
		hello = radio.load_sound("sounds/hello.wav")


func _say_hello() -> void:
	if radio != null:
		radio.say(hello, {"by": "radio"})


func _mod_unload() -> void:
	if radio != null:
		radio.close()
