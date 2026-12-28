extends RefCounted
## The only file that touches the game. It reads a few numbers, and holds the game's own music back while ours plays.

const MUSIC := "res://scripts/fx/menu_music.gd"
const LEVELS := "res://scripts/fx/sound_levels.gd"
const CHAT := "res://scripts/ui/chat_box.gd"
const LOG := "res://scripts/core/play_log.gd"
const NEEDS := ["cfg", "match_over", "winner", "player_team", "soldiers", "vehicles", "music", "owns"]     # of the game's main object
const LOOKS := 100                   # men in one look
const VOICES := {"RadioSpk": -7.0, "HqVoice": -12.0}     # channel -> dB that the music steps back. Soldiers talk every few seconds, so only a little for them

var _music: GDScript
var _levels: GDScript
var _held := false                   # we hold the game's music back
var _typing := []
var _at := -1


func _init() -> void:
	_music = _script(MUSIC, "enabled")
	_levels = _script(LEVELS, "music")
	for path in [CHAT, LOG]:
		var s := _script(path, "typing")
		if s != null:
			_typing.append(s)


static func _script(path: String, has: String) -> GDScript:
	if not ResourceLoader.exists(path):
		return null
	var s: Variant = load(path)
	return s if s is GDScript and has in s else null


func missing(game: Variant) -> Array:
	return NEEDS.filter(func(name_: String) -> bool: return not name_ in game and not game.has_method(name_)) if is_instance_valid(game) else []


## Whether one of the player's own men or vehicles has fired, or a man has fallen. It asks each man, a few at a time, until it is
## true. For somebody who only watches, any shot counts.
func first_shot(game: Object) -> bool:
	var watches: bool = game.cfg.get("spectator") == true
	for list in ["soldiers", "vehicles"]:
		var all: Variant = game.get(list)
		if not all is Array or all.is_empty():
			continue
		for i in mini(LOOKS, all.size()):
			_at = (_at + 1) % all.size()
			var one: Variant = all[_at]
			if is_instance_valid(one) and (watches or game.owns(one)) and _has_fought(one):
				return true
	return false


static func _has_fought(one: Object) -> bool:
	if "fired_at" in one:
		return one.fired_at >= 0.0
	if one.get("dead") == true or "fired_ms" in one and one.fired_ms > -100000:
		return true
	var pose: Variant = one.get("_pose")
	return is_instance_valid(pose) and "_shots" in pose and pose._shots[0] > -10000


static func in_battle(game: Object) -> bool:
	var cfg: Variant = game.get("cfg")
	return is_instance_valid(cfg) and not cfg.get("backdrop") == true


## In every picture while ours has something to play: the player can move the game's own slider, and that would let its music in again.
func hold_music(game: Variant) -> void:
	if _music == null:
		return
	if not _held or _music.get("enabled") == true:
		_held = true
		_music.set("enabled", false)
		var music: Variant = game.get("music") if is_instance_valid(game) else null
		if is_instance_valid(music):
			music.stop(true)


## The game's own rule counts again, at once.
func give_music_back(game: Variant) -> void:
	if not _held:
		return
	_held = false
	_music.set("enabled", _levels == null or float(_levels.get("music")) > 0.0)
	var music: Variant = game.get("music") if is_instance_valid(game) else null
	if is_instance_valid(music) and not in_battle(game) and _music.get("enabled") == true:
		music.play()


func is_typing(view: Viewport) -> bool:
	var focus := view.gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit or _typing.any(func(s: GDScript) -> bool: return s.get("typing") == true)
