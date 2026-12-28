extends RefCounted
## Songs of a mod that the player may choose in their radio, as long as the mod wants or runs. Nothing of it gets into the player's library.

signal removed

var _door
var _n := 0
var _name := ""
var _songs := []
var _mission := ""                   # the title of the mission it belongs to, or ""
var _dial := 0.0                     # the place it would like on the dial, 0 for any
var _shuffle := false
var _gone := false


func is_there() -> bool:
	return not _gone


func remove() -> void:
	_over()


func _over() -> void:
	if _gone:
		return
	_gone = true
	var one: Dictionary = _door.entry(_n) if is_instance_valid(_door) else {}
	if not one.is_empty():
		one.lists.erase(self)
	removed.emit()
	if is_instance_valid(_door):
		_door.desk.look()
