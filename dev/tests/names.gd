extends SceneTree
## Which names of song files Radio takes. What our manager writes has to be among them, and nothing that leads out of the folder.
## godot --headless --path . --script dev/tests/names.gd

const GOOD := ["100% Pure.mp3", "%20.ogg", "it's #1 & more!.mp3", "Ünïcödé 日本語.qoa", "[x] {y} ~.ogg", "a.b.c.mp3"]
const BAD := ["", "%", "../a.mp3", "%/../a.mp3", "a/b.mp3", "\\\\server\\a.mp3", "%\\a.mp3", "C:a.mp3", ".a.mp3", "a?.mp3", "a|b.mp3"]


func _initialize() -> void:
	var songs: GDScript = load("res://defilade_radio/songs.gd")
	var wrong := GOOD.filter(func(name_: String) -> bool: return not _takes(songs, name_))
	print("%s  a song with such a name is taken: %s" % ["ok " if wrong.is_empty() else "BAD", GOOD if wrong.is_empty() else wrong])
	var let_in := BAD.filter(func(name_: String) -> bool: return _takes(songs, name_))
	print("%s  nothing leads out of the folder %s" % ["ok " if let_in.is_empty() else "BAD", let_in])
	quit(0 if wrong.is_empty() and let_in.is_empty() else 1)


func _takes(songs: GDScript, file: String) -> bool:
	var to := {}
	songs._take_songs([{"id": "a1", "file": file}], "/songs", to)
	return to.has("a1")
