extends "res://tests/bots/search_bot.gd"
## Simule le cube sur quelques obstacles devant lui et rejoue la meilleure suite d'appuis.

const LOOK := 1000.0

var _try := -1
var _n := 0
var _from := 0.0

func _step(s: Dictionary, a: int, _first: bool, _prev: int) -> bool:
	g.step_cube(s, a == 1, 1.0 / 60.0)
	if s.dead or s.pos.x > _from + LOOK + 20.0:
		return false
	if g.need > 0:
		for i in range(s.orb, g.orbs.size()):
			var o: Dictionary = g.orbs[i]
			if o.pos.x > s.pos.x + 40.0:
				break
			if o.on and o.pos.distance_to(s.pos + Vector2(0, -17)) < 32.0:
				s.orb = i + 1
			elif o.pos.x < s.pos.x - 36.0:
				s.orb = i + 1
				s.cost += 300.0 if o.on else 0.0
	return true

func _heur(s: Dictionary) -> float:
	var left: float = _from + LOOK - s.pos.x
	return 0.0 if left <= 0.0 and s.cost < 300.0 else maxf(left, 1.0) + s.cost

func _id(s: Dictionary) -> Array:
	return [int(s.pos.x / 8), int(s.pos.y / 8), int(s.vy / 80), s.g, s.air, int(s.fuel * 20), s.orb, s.was]

func tick(_f: int) -> void:
	if g.dead_t > 0.0:
		plan = []
		return
	if _try != g.tries or _n >= plan.size() * slice / 2:
		_try = g.tries
		_n = 0
		slice = 3
		limit = 5000
		_from = g.cube.pos.x
		var s: Dictionary = g.cube.duplicate()
		s.merge({"orb": 0, "cost": 0.0})
		for i in g.orbs.size():
			if g.orbs[i].pos.x < s.pos.x - 36.0:
				s.orb = i + 1
		plan = search(s, 2, _step, _heur, _id)
	hold("accept", _n / slice < plan.size() and plan[_n / slice] == 1)
	_n += 1
