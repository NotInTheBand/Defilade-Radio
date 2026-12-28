extends RefCounted
## The only file that touches the game. It reads a few numbers, and holds the game's own music back while ours plays.

const MUSIC := "res://scripts/fx/menu_music.gd"
const LEVELS := "res://scripts/fx/sound_levels.gd"
const CHAT := "res://scripts/ui/chat_box.gd"
const LOG := "res://scripts/core/play_log.gd"
const NEEDS := ["cfg", "match_over", "winner", "player_team", "soldiers", "vehicles", "music", "owns", "arena", "sim_time"]     # of the game's main object
const LOOKS := 100                   # men in one look
const VOICES := {"RadioSpk": -7.0, "HqVoice": -12.0}     # channel -> dB that the music steps back. Soldiers talk every few seconds, so only a little for them
const LATE := 120.0                  # seconds a battle has run before we came: too long for "before the first shots"
const FINDS_OUT := [1.0, 15.0]       # seconds after our coming in which that is asked

var _music: GDScript
var _levels: GDScript
var _held := false                   # we hold the game's music back
var _typing := []
var _at := -1
var _place := []                     # the battle that is there: its settings and its ground
var _had_ground := false             # since we came there was a ground to fight on
var _was_over := false
var _ran := 0.0                      # how long it had run at the last look
var _is_again := false
var _again := 0                      # how often one has begun anew on the same ground with the same settings
var _came := 0.0                     # the battle's clock when we first saw it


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


## Which battle is there: another list means another one, an empty one the menu. Settings and ground both count, so that
## a battle started again is another one, too. A mission played again may keep both: then the end is over, or the clock starts anew.
func battle(game: Object) -> Array:
	var now := []
	if in_battle(game):
		var ground: Variant = game.get("arena")
		var over: bool = game.get("match_over") == true
		var ran: Variant = game.get("_round_t")
		if _was_over and not over or ran is float and ran < _ran - 1.0:
			_again += 1
		_was_over = over
		_ran = ran if ran is float else 0.0
		now = [game.cfg.get_instance_id(), ground.get_instance_id() if is_instance_valid(ground) else 0, _again]
	else:
		_was_over = false
		_ran = 0.0
	if now != _place:
		_is_again = _place.size() == 3 and now.size() == 3 and now[2] != _place[2]
		_place = now
		_came = game.sim_time
	return now


## Whether its clock has moved since we first saw it. Before that nobody is asked about shots, so that nothing left over from the
## last battle counts for this one.
func runs(game: Object) -> bool:
	return game.sim_time != _came


## Whether the battle had been going on for a while when we came: joined late, came back, loaded a save, or switched the radio on.
## A joined window can't know who has fired before, only for how long the battle has run.
func was_under_way(game: Object) -> bool:
	var seen: float = game.sim_time - _came
	if _is_again or seen < FINDS_OUT[0] or seen > FINDS_OUT[1]:
		return false
	var ran: Variant = game.get("_round_t")
	return ran is float and ran - seen >= LATE


## The settings alone don't tell: at the first main menu, before any battle, they look like those of one. So it takes a ground, too.
## Once there was one, the settings do: between two battles it is gone for a moment.
func in_battle(game: Object) -> bool:
	var cfg: Variant = game.get("cfg")
	if not is_instance_valid(cfg) or cfg.get("backdrop") == true:
		return false
	_had_ground = _had_ground or is_instance_valid(game.get("arena"))
	return _had_ground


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
