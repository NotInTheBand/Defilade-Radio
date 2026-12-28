extends "res://help.gd"
## Auto in matches with others: rematches, joining late, a map that loads, a host who is gone. As one window sees it, not two.
## First written by the one who looks after Radio in online matches.


func begin() -> void:
	start_radio()
	radio.player.fade = 0.4


# What a match with others, a save or a rematch looks like from the player's own window.
func world(over := false) -> void:
	get_tree().paused = true
	game.arena = null; game.match_over = over; game._round_t = 0.0
	await wait(0.5)
	game.arena = RefCounted.new()
	await wait(0.5)
	game.soldiers.clear()
	for i in 40:
		var m := Game.Man.new(); m.team = i % 2; game.soldiers.append(m)
	get_tree().paused = false

func moment() -> String: return radio.moments.now

func test_with_others() -> void:
	begin()
	game.cfg = Game.Settings.new(); await world()
	check(await until(func() -> bool: return moment() == "before"), "a match for the tries with others")
	game.soldiers[0]._pose._shots[0] = 9
	check(await until(func() -> bool: return moment() == "battle"), "shots")
	game.match_over = true
	check(await until(func() -> bool: return moment() == "end"), "over")
	await world()
	await wait(1.0)
	check(moment() == "before", "a rematch with the same settings begins anew, whatever the men of the last one did (%s)" % moment())
	game.soldiers[0].dead = true
	check(await until(func() -> bool: return moment() == "battle"), "and goes on with its own first shot")
	game.match_over = true
	await until(func() -> bool: return moment() == "end")
	# The next battle loads while the men of the last are still there.
	get_tree().paused = true
	game.cfg = Game.Settings.new(); game.match_over = false
	await wait(1.0)
	check(moment() == "before", "while a map loads: before the first shots, although men of the last battle have fired (%s)" % moment())
	await world()
	await wait(1.0)
	check(moment() == "before", "and still once it runs")
	# Joined late: nobody here knows who has fired.
	game.cfg = Game.Settings.new(); await world()
	game._round_t = 600.0
	check(await until(func() -> bool: return moment() == "battle", 3.0), "joined after ten minutes: in the battle")
	game.cfg = Game.Settings.new(); await world()
	game._round_t = 60.0
	await wait(2.0)
	check(moment() == "before", "joined after one minute without a shot: before the first shots")
	game.sim_time += 700.0; game._round_t += 700.0
	await wait(0.6)
	check(moment() == "before", "twelve quiet minutes: still before the first shots")
	# Switched on, or mods reloaded, in the middle.
	stop_radio(); game._round_t = 900.0; begin()
	check(await until(func() -> bool: return moment() == "battle", 4.0), "switched on in the middle of a battle: in the battle")
	# The host is gone: back in the menu, the ground deleted.
	var ground := Node.new(); game.arena = ground; await wait(0.5); ground.free(); await wait(0.5)
	game.cfg = Game.Settings.new(); game.cfg.backdrop = true
	check(await until(func() -> bool: return moment() == "menu"), "the host is gone: the menu again")
	# Somebody else makes the radio wait.
	await until(func() -> bool: return radio.player.song != "")
	for order in 2:
		if order == 0: get_tree().paused = true
		radio.process_mode = Node.PROCESS_MODE_PAUSABLE; radio.player.process_mode = Node.PROCESS_MODE_PAUSABLE
		if order == 1: get_tree().paused = true
		await wait(0.2)
		var at: float = radio.player.at()
		await wait(0.6)
		check(radio.player.at() > at + 0.3, "the song plays on while a map loads")
		radio.process_mode = Node.PROCESS_MODE_ALWAYS; radio.player.process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().paused = false
	game.soldiers.clear(); await wait(1.0)
