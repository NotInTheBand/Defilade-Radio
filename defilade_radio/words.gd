extends RefCounted
## Every word that players read in the game. The texts stand in text/en.json, and a translation beside it, such as de.json, goes
## over it key by key. Whatever a translation leaves out or gets wrong is shown in English.
## The labels under F9 are not in here: they stand in main.gd in English, because mod managers read them there as plain text.

const MOST := 256 * 1024             # bytes of a file

var words := {}
var now := "en"


## `folder` is text/ of the mod, `locale` such as "de_DE".
func setup(folder: String, locale: String) -> void:
	words = read(folder.path_join("en.json"))
	now = "en"
	for code in codes(locale):
		var theirs := read(folder.path_join(code + ".json")) if code != "en" else {}
		if not theirs.is_empty():
			now = code
			for key in theirs:
				if words.has(key) and theirs[key] != "" and blanks(words[key]) == blanks(theirs[key]):
					words[key] = theirs[key]
			return
		if code == "en":
			return


## The text of a key, with its blanks filled in: say("tip.away", {"key": "J"}). An unknown key is shown as it is, so that it gets noticed.
## What is filled in may come from a stranger, so show the result in a plain Label only.
func say(key: String, values := {}) -> String:
	var text: String = words.get(key, key)
	if values.is_empty():
		return text
	# In one go, so that a "{key}" in the title of a song stays what it is.
	var out := ""
	var at := 0
	for found in _blank().search_all(text):
		out += text.substr(at, found.get_start() - at) + str(values.get(found.get_string(1), found.get_string()))
		at = found.get_end()
	return out + text.substr(at)


## "de_DE" -> ["de_de", "de"]. Anything that isn't a language gives nothing, because a file is looked up by it.
static func codes(locale: String) -> Array:
	var whole := locale.to_lower().replace("-", "_").left(12)
	if RegEx.create_from_string("^[a-z][a-z0-9_]*\\z").search(whole) == null:
		return []
	return [whole, whole.get_slice("_", 0)]


static func blanks(text: String) -> Array:
	var out := {}
	for found in _blank().search_all(text):
		out[found.get_string(1)] = true
	var names := out.keys()
	names.sort()
	return names


static func _blank() -> RegEx:
	return RegEx.create_from_string("\\{([a-z_]+)\\}")


static func read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MOST:
		return {}
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK or not json.data is Dictionary:
		return {}
	var out := {}
	for key in json.data:
		if json.data[key] is String:
			out[key] = json.data[key]
	return out
