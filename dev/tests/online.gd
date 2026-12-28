extends "res://help.gd"
## What the radio makes of matches with others, seen from one player's window: rematches, joining late, a host who leaves, loading.


func moment() -> String:
	return radio.moments.now


func goes_to(what: String, at_most := 6.0) -> bool:
	return await until(func() -> bool: return moment() == what, at_most)


## A battle comes, part after part. `again`: with the same settings.
func load_battle(again := false) -> void:
	get_tree().paused = true
	if not again:
		game.cfg = Game.Settings.new()
	game.match_over = false
	await wait(0.4)
	game.arena = null
	await wait(0.4)
	game.arena = RefCounted.new()
	game._round_t = 0.0
	await wait(0.4)
	game.soldiers = []
	for i in 40:
		var man := Game.Man.new()
		man.team = i % 2
		game.soldiers.append(man)
	get_tree().paused = false


func begin() -> void:
	start_radio()
	await until(func() -> bool: return radio.player.song != "")


func test_first_menu() -> void:
	await begin()
	await wait(1.0)
	same(moment(), "menu", "the first main menu, before any battle: the part for the menu")
	var at: Vector2 = radio.window.tin.position
	await load_battle()
	check(await goes_to("before"), "the first battle")
	game.arena = null
	await wait(1.0)
	same(moment(), "before", "without a ground for a moment it is still a battle")
	game.begin(false)
	check(await goes_to("menu"), "back at the menu")
	await wait(1.0)
	same(radio.window.tin.position, at, "and the tin stands there as at the first one")


func test_rematch() -> void:
	await begin()
	await load_battle()
	check(await goes_to("before"), "a match begins")
	game.soldiers[0]._pose._shots[0] = 9
	check(await goes_to("battle"), "a shot")
	game.match_over = true
	check(await goes_to("end"), "over")
	await load_battle(true)
	await wait(1.0)
	same(moment(), "before", "a rematch with the same settings begins anew")
	game.soldiers[0].dead = true
	check(await goes_to("battle"), "and goes on with its own first shot")


func test_loading() -> void:
	await begin()
	await load_battle()
	await goes_to("before")
	game.soldiers[0].dead = true
	await goes_to("battle")
	game.match_over = true
	await goes_to("end")
	get_tree().paused = true
	game.cfg = Game.Settings.new()
	game.match_over = false
	await wait(1.0)
	same(moment(), "before", "while a map loads, the men of the last battle count for nothing")
	get_tree().paused = false
	await load_battle()
	await wait(1.0)
	same(moment(), "before", "nor once the battle runs")


func test_song_goes_on_while_loading() -> void:
	await begin()
	for order in 2:                          # it is held first, or the pause comes first
		if order == 0:
			get_tree().paused = true
		for node in [radio, radio.player]:
			node.process_mode = Node.PROCESS_MODE_PAUSABLE
		get_tree().paused = true
		await wait(0.2)
		var at: float = radio.player.at()
		await wait(0.6)
		check(radio.player.at() > at + 0.3, "the song plays on while a map loads")
		for node in [radio, radio.player]:
			node.process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().paused = false


func test_joined_late() -> void:
	await begin()
	await load_battle()
	game._round_t = 600.0                    # the host says so
	check(await goes_to("battle", 3.0), "joined after ten minutes: in the battle, although nobody here knows who has fired")
	await load_battle()
	game._round_t = 60.0
	await wait(2.0)
	same(moment(), "before", "joined after one minute: before the first shots")
	game.sim_time += 700.0
	game._round_t += 700.0
	await wait(0.6)
	same(moment(), "before", "twelve minutes without a shot: still before the first shots")


func test_switched_on_in_the_middle() -> void:
	game.begin(true)
	game._round_t = 900.0
	await begin()
	check(await goes_to("battle", 4.0), "in the battle")
	stop_radio()
	await begin()
	check(await goes_to("battle", 4.0), "and once more after a reload")


func test_host_gone() -> void:
	await begin()
	var ground := Node.new()
	game.begin(true)
	game.arena = ground
	await goes_to("before")
	ground.free()
	await wait(0.5)
	same(moment(), "before", "the ground deleted: nothing happens")
	game.begin(false)
	check(await goes_to("menu"), "back in the menu")


## The battle's own program has no screen. Nobody hears it, so the radio does nothing there.
func test_battle_in_its_own_program() -> void:
	se.has_screen = false
	start_radio()
	game.begin(true)
	await wait(1.0)
	same(AudioServer.bus_count, _buses, "no sound channel")
	same(radio.get_children(), [radio.door], "no part of the radio but the door, which tells other mods that nothing is heard here")
	check(not DirAccess.dir_exists_absolute(folder), "no file of the player is touched")
