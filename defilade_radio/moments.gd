extends RefCounted
## Where a match stands. Each line comes once in a match and only goes forward: menu, before (the first shots), battle, end.
## Knows no game.

const ORDER := ["menu", "before", "battle", "end"]

var now := "menu"


## A new match, or the menu again.
func begin(in_battle: bool) -> void:
	now = "before" if in_battle else "menu"


## True if it went on.
func step(shots_began: bool, is_over: bool) -> bool:
	var to := "end" if is_over else "battle" if shots_began else now
	if now == "menu" or ORDER.find(to) <= ORDER.find(now):
		return false
	now = to
	return true
