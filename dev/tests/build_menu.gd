extends "res://help.gd"
## The open tin and the game's panel for building, at the top right. Nothing of the tin may lie over it, its tag neither.


func test_nothing_lies_over_it() -> void:
	start_radio()
	await until(func() -> bool: return radio.player.song != "")
	game.begin(true)
	await until(func() -> bool: return radio.window._view.part != "menu")
	var panel: Array[Rect2] = []
	radio.beside.kept_free = func() -> Array[Rect2]: return panel
	var w: Node = radio.window
	w.open()
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS       # as the game draws: 1600 x 900 places, whatever the screen
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_window().content_scale_size = Vector2i(1600, 900)
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		get_window().size = screen
		await get_tree().process_frame
		var on := get_viewport().get_visible_rect()
		for end: float in [593, 673, 753]:                 # with three, four and five rows, on 900 lines
			panel.assign([Rect2(on.end.x - 312, 60, 300, end - 60)])
			radio.beside.new_battle()
			w.place()
			var tag: Vector2 = Vector2(0, w.ABOVE * w.tin.k)
			var all := Rect2(w.tin.position - tag, w.tin.frame() * w.tin.k + tag)
			var what := "%s, panel down to %d" % [screen, end]
			check(on.encloses(all) and not all.intersects(panel[0]), "%s: free, the tin is at %s" % [what, all])
			if end == 593 and screen.y >= 900:
				check(all.position.x > on.end.x - 330, "%s: the tin has room below it" % what)
	stop_radio()
