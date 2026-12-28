extends Node
## Runs one test: <this project> -- <file in dev/tests> <its function> <folder with mods>. dev/check.py calls it for each of them.
## The test is read from text, as DefiladeSE does it with mods, so the same file runs in a released Godot too.


func _ready() -> void:
	Engine.max_fps = 60
	get_tree().root.size = Vector2i(1280, 720)     # without a screen it would be 64 x 64, and the radio would fill it
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		print("FAILED  it needs a test, its function and the folder with the mods")
		get_tree().quit(1)
		return
	var script := GDScript.new()
	script.source_code = FileAccess.get_file_as_string(args[0])
	if script.reload() != OK:
		print("FAILED  %s can't be read" % args[0])
		get_tree().quit(1)
		return
	var test: Node = script.new()
	test.name = "Test"
	test.process_mode = Node.PROCESS_MODE_ALWAYS
	test.mods = args[2]
	test.tones = args[0].get_base_dir().path_join("../tones").simplify_path()
	add_child(test)
	await test.prepare()
	await test.call(args[1])
	await test.clear_away()
	print("%d checks, %d failed%s" % [test.checks, test.failed, "" if OS.is_debug_build() else ", in a released Godot"])
	get_tree().quit(1 if test.failed > 0 or test.checks == 0 else 0)
