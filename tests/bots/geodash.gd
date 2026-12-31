extends "res://tests/bots/search_bot.gd"
## Planifie les sauts d'un point de reprise au suivant, puis les rejoue.

var _try := -1
var _n := 0

func _step(s: Dictionary, a: int, _first: bool, _prev: int) -> bool:
	g.step_cube(s, a == 1, 1.0 / 60.0)
	return not s.dead

func _heur(s: Dictionary) -> float:
	return g.length + 60.0 - s.pos.x

func _id(s: Dictionary) -> Array:
	return [int(s.pos.x / 8), int(s.pos.y / 8), int(s.vy / 80)]

func tick(_f: int) -> void:
	if g.dead_t > 0.0:
		return
	if _try != g.tries:
		_try = g.tries
		_n = 0
		slice = 3
		var s: Dictionary = g.cube.duplicate()
		plan = search(s, 2, _step, _heur, _id)
	hold("accept", _n / slice < plan.size() and plan[_n / slice] == 1)
	_n += 1
