extends "res://help.gd"
## The game closes while the radio plays and another mod uses it. Nobody is told beforehand then: everything is only deleted.


func test_closing() -> void:
	start_radio()
	var guest: Node = se.start(mods.path_join("radio_hello"))
	check(await until(func() -> bool: return radio.player.song != "" and guest.radio != null), "the radio plays, and another mod has it")
	se.mods[RADIO].instance = null
	radio.queue_free()                       # as everything is deleted when the game closes
	radio = null
	await wait(0.3)
	check(guest.radio == null or not guest.radio.is_open(), "the other mod heard of it")
