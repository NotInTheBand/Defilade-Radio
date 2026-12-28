extends Node3D
## A made-up game with the few names that the radio asks for. Written by us, with our own simple behaviour. It notes which mouse
## and key events get past the radio, because in the real one those would move the camera or give orders.

class Settings extends RefCounted:
	var backdrop := false                # true: only the picture behind the main menu. At the first one, before any battle, it is false, too
	var spectator := false

class Pose extends RefCounted:
	var _shots := PackedInt64Array([-10000, -10000, -10000, -10000])

class Man extends RefCounted:
	var team := 0
	var dead := false
	var fired_ms := -100000
	var _pose := Pose.new()

class Hull extends RefCounted:
	var team := 0
	var fired_at := -1000000000.0

var cfg := Settings.new()
var arena: Variant = null                # the ground. None before the first battle, then another one for each, also for one that is started again
var sim_time := 0.0                      # the battle's clock. It never goes back
var _round_t := 0.0                      # how long this battle has run
var match_over := false
var winner := -1
var player_team := 0
var soldiers := []
var vehicles := []
var music: Node
var heard := []


func _process(seconds: float) -> void:
	if not get_tree().paused:
		sim_time += seconds
		_round_t += seconds


func owns(o: Variant) -> bool:
	return is_instance_valid(o) and o.team == player_team


func _unhandled_input(e: InputEvent) -> void:
	heard.append(e)


## A new battle, or the main menu.
func begin(battle: bool, men := 40) -> void:
	cfg = Settings.new()
	cfg.backdrop = not battle
	arena = RefCounted.new()
	_round_t = 0.0
	match_over = false
	winner = -1
	soldiers = []
	vehicles = []
	for i in men if battle else 0:
		var man := Man.new()
		man.team = i % 2
		soldiers.append(man)
