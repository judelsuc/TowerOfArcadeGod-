extends "res://tests/bots/search_bot.gd"
## Regarde trois obstacles devant lui, essaie des suites d'appuis, joue la meilleure, puis recommence.

const LOOK := 640.0

var _n := 0
var _last := -1.0
var _from := 0.0

func _step(s: Dictionary, a: int, first: bool, _prev: int) -> bool:
	g.step_bird(s, a == 1 and first, a == 1, 1.0 / 60.0)
	if s.hit or s.d > _from + LOOK + 14.0:
		return false
	for i in g.stars.size():
		if g.stars[i].on and i > s.star and absf(g.stars[i].x - s.d) < 30.0 and absf(g.stars[i].y - s.y) < 26.0:
			s.star = i
			s.got += 1
		elif g.stars[i].on and i > s.star and s.d > g.stars[i].x + 30.0:
			s.star = i
			s.cost += 200.0
	if s.t > s.calm:  # serre le milieu du passage
		s.calm = s.t + 0.1
		s.cost += absf(s.y - g.cave_mid(s.d)) * 0.02
	return true

func _heur(s: Dictionary) -> float:
	var left: float = _from + LOOK - s.d
	return 0.0 if left <= 0.0 and s.cost < 200.0 else maxf(left, 1.0) + s.cost

func _id(s: Dictionary) -> Array:
	return [int(s.d / 6), int(s.y / 7), int(s.vy / 60), s.g, s.got]

func tick(_f: int) -> void:
	if not g.started:
		tap("accept")
		return
	if g.turn_t > 0.0 or g.back_t > 0.0:
		plan = []
		return
	if g.bird.d < _last:
		plan = []
	_last = g.bird.d
	if _n >= mini(plan.size(), 16) * slice:
		slice = 4
		limit = 6000
		_n = 0
		_from = g.bird.d
		var s: Dictionary = g.bird.duplicate()
		s.merge({"star": -1, "got": 0, "cost": 0.0, "calm": 0.0})
		plan = search(s, 2, _step, _heur, _id)
	var a: bool = _n / slice < plan.size() and plan[_n / slice] == 1
	if g.rules.wings in ["jet", "wave"]:
		hold("accept", a)
	elif a and _n % slice == 0:
		tap("jump" if (_n / slice) % 2 else "accept", 2)
	_n += 1
