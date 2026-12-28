extends RefCounted
## How long the window keeps a picture: godot --headless --path dev/window -- --cost. Without a screen, so only the scripts' part.

func run(m: Control) -> void:
	var t := Time.get_ticks_usec()
	m.anew()
	print("building it, scripts and pictures: %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var look: RefCounted = m.script_of("window/look").new()
	t = Time.get_ticks_usec()
	look.load_from(m.radio + "art")
	print("of that pictures and fonts: %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	t = Time.get_ticks_usec()
	m.show_()
	print("the first view: %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var tin: Control = m.window.tin
	for what in ["the same view again", "nothing new", "static"]:
		t = Time.get_ticks_usec()
		for i in 200:
			match what:
				"the same view again": m.window.show_(m.player.duplicate(true))
				"nothing new": m.window._process(0.001)
				"static":
					tin.hiss_step += 1
					tin.refresh()
		print("%s: %.3f ms" % [what, (Time.get_ticks_usec() - t) / 200000.0])
