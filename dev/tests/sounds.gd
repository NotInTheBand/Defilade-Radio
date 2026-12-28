extends SceneTree
## Tries what media.gd says about unusual files, and that every channel holds back: godot --headless --path . --script dev/tests/sounds.gd
## Every line has to say ok.

const MOD := "res://defilade_radio/"

var bad := 0
var media: GDScript


func check(yes: bool, what: String) -> void:
	print(("ok   " if yes else "BAD  ") + what)
	bad += 0 if yes else 1


func _initialize() -> void:
	media = load(MOD + "media.gd")
	_tables()
	_channels()
	quit(1 if bad else 0)


## What stands at the head of an .ogg, with one table: how it is packed, as the Vorbis description lays it out.
func head(least: int, step: int, curve := 1) -> PackedByteArray:
	var bits := []
	for x in [[1, 8], [0, 48], [0, 8], [0x564342, 24], [1, 16], [1, 24], [0, 2], [0, 5], [1, 4], [least, 32], [step, 32], [3, 4], [0, 1], [0, 4], [0, 6], [0, 16], [0, 6], [curve, 16], [0, 5], [0, 2], [8, 4], [0, 40]]:
		for i in x[1]:
			bits.append(x[0] >> i & 1)
	var b := PackedByteArray()
	b.resize(ceili(bits.size() / 8.0))
	for i in bits.size():
		b[i >> 3] |= bits[i] << (i & 7)
	return b


func _tables() -> void:
	var one := 788 << 21 | 1
	check(media._table_value(788 << 21 | 5) == 5.0 and media._table_value(1 << 31 | 787 << 21 | 5) == 2.5, "numbers in tables are read as they are meant")
	check(media._tables_are_usual(head(one, one)), "an ordinary table")
	check(not media._tables_are_usual(head(one, 820 << 21 | 1)) and not media._tables_are_usual(head(1 << 31 | 1023 << 21 | 1, one)), "one with numbers that no program writes")
	check(not media._tables_are_usual(head(one, one, 0)), "a kind of curve that nobody uses any more")


func _channels() -> void:
	var channels: Object = load(MOD + "engine/channels.gd").new()
	channels.open()
	for what in ["music", "voices", "radio", "sounds"]:          # the others only carry what is made here
		var name_: String = channels.NAMES[what]
		var i := AudioServer.get_bus_index(name_)
		var last := AudioServer.get_bus_effect_count(i) - 1
		if AudioServer.get_bus_effect(i, last) is AudioEffectAmplify:     # the player's volume, which only makes it softer
			check(AudioServer.get_bus_effect(i, last).volume_linear <= 1.0, "%s: nothing gets louder behind the limiter" % name_)
			last -= 1
		check(i > 0 and last >= 0 and AudioServer.get_bus_effect(i, last) is AudioEffectHardLimiter, "%s ends with a limiter" % name_)
	if channels is Node:
		channels.free()
