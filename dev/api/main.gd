extends Node
## Stands in for main.gd of Radio in tries: only opens the API.

var api
var door


func _mod_init(the_api) -> void:
	api = the_api
	door = api.load_script("api/door.gd").new()
	add_child(door)
	door.without_screen_too = true
	door.setup(api, "user://mod_music/defilade_radio/missions.json")
	if door.broken != "":
		api.log_error("The file %s is missing or damaged." % door.broken)
		return
	door.open()


func _mod_unload() -> void:
	if door != null:
		door.let_go()
