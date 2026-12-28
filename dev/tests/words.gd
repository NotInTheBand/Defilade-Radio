extends SceneTree
## Tries words.gd and looks through the texts for players: godot --headless --script dev/tests/words.gd
## It needs nothing from the game. The last line has to say that nothing is wrong.

const TEXT := "res://defilade_radio/text"
const MOST := {"glass.": 18, "volume.": 18, "part.": 22, "label.": 12, "mission.yes": 14, "mission.no": 24, "mission.take_back": 16}      # letters that have room

var _wrong := 0


func _init() -> void:
	var script: GDScript = load("res://defilade_radio/words.gd")
	var english: Dictionary = script.read(TEXT + "/en.json")
	_ok("the English texts are there", not english.is_empty())
	for file in DirAccess.get_files_at(TEXT):
		_look_through(file, script.read(TEXT.path_join(file)), english, script)

	var words: RefCounted = script.new()
	words.setup(TEXT, "de_DE")
	_ok("German is picked for de_DE", words.now == "de" and words.say("tip.back") == "Voriger Sender")
	words.setup(TEXT, "fr_FR")
	_ok("a language that isn't there gives English", words.now == "en" and words.say("tip.back") == "Station before")
	words.setup(TEXT, "../../x")
	_ok("a strange name of a language gives English", words.now == "en" and words.say("tip.back") == "Station before")
	_ok("blanks are filled in", words.say("tip.away", {"key": "J"}) == "Put away (J)")
	_ok("what is filled in isn't filled in again", words.say("note.skipped", {"song": "{song} {key}", "key": "J"}) == "Skipped: {song} {key}")
	_ok("an unknown text shows its name", words.say("no.such.text") == "no.such.text")

	var folder := OS.get_cache_dir().path_join("radio_words_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	_write(folder + "/en.json", '{"a": "One {key}", "b": "Two", "c": "Three"}')
	_write(folder + "/de.json", '{"a": "Eins", "b": "Zwei", "c": "", "d": "Vier", "e": 5}')
	_write(folder + "/pt.json", "[broken")
	words.setup(folder, "de_AT")
	_ok("a translation without its blank is shown in English", words.say("a", {"key": "J"}) == "One J")
	_ok("what a translation leaves out is shown in English", words.say("b") == "Zwei" and words.say("c") == "Three" and not words.words.has("d"))
	words.setup(folder, "pt_BR")
	_ok("a broken translation gives English", words.now == "en" and words.say("b") == "Two")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)

	print("Nothing is wrong." if _wrong == 0 else "WRONG: %d" % _wrong)
	quit(1 if _wrong else 0)


func _look_through(file: String, texts: Dictionary, english: Dictionary, script: GDScript) -> void:
	for key: String in english:
		if not texts.has(key):
			_ok("%s has %s" % [file, key], false)
			continue
		var text: String = texts[key]
		if script.blanks(text) != script.blanks(english[key]):
			_ok("%s, %s has the same blanks" % [file, key], false)
		for letter in ["\u2014", "\u2013", "!", "  "]:
			if text.contains(letter):
				_ok("%s, %s goes without \"%s\"" % [file, key, letter], false)
		for start: String in MOST:
			if key.begins_with(start) and text.length() > MOST[start]:
				_ok("%s, %s fits (%d letters, there is room for %d)" % [file, key, text.length(), MOST[start]], false)
	for key in texts:
		if not english.has(key):
			_ok("%s, %s is still used in English" % [file, key], false)
	_ok("%s was looked through" % file, true)


func _write(path: String, text: String) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


func _ok(what: String, good: bool) -> void:
	print(("ok     " if good else "WRONG  ") + what)
	if not good:
		_wrong += 1
