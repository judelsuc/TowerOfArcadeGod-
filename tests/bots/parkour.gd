extends "res://tests/bots/search_bot.gd"
## Simule la course sur un écran d'avance (sauter, glisser, rien) et joue la suite qui trébuche le moins.

const LOOK := 760.0

var _n := 0
var _from := 0.0
var _goods: Array = []

func _step(s: Dictionary, a: int, _first: bool, _prev: int) -> bool:
	if s.pos.x > _from + LOOK + 150.0:
		return false
	g.step_run(s, 1.0, a == 1, a == 2, 1.0 / 60.0)
	if s.trip:
		s.cost += 500.0
	while s.next < _goods.size() and _goods[s.next].position.x < s.pos.x + 20.0:
		if g.box(s.pos, g.hw, 50.0).grow(8).intersects(_goods[s.next]):
			s.next += 1
		elif _goods[s.next].end.x < s.pos.x - 20.0:
			s.next += 1
			s.cost += 260.0
		else:
			break
	return not s.fell and s.pos.y < 540.0

func _heur(s: Dictionary) -> float:
	var left: float = _from + LOOK - s.pos.x
	return 0.0 if left <= 0.0 and s.cost < 200.0 and (s.ground or left < -120.0) else maxf(left, 1.0) + s.cost

func _id(s: Dictionary) -> Array:
	return [int(s.pos.x / 12), int(s.pos.y / 10), int(s.vy / 90), s.air, s.flat, s.was, s.next, int(s.stun * 5)]

func tick(_f: int) -> void:
	if _n >= mini(plan.size(), 12) * slice or (g.me.shot < 0.02 and _n > 2):
		slice = 5
		limit = 900 if g.rules.move in ["run", "free"] else 2600
		_n = 0
		_from = g.feet.x
		_goods = []
		if g.rules.goal == "parcels":
			for o in g.things:
				if o.on and o.kind == "parcel" and o.r.position.x > _from and o.r.position.x < _from + LOOK:
					_goods.append(o.r)
		var s: Dictionary = g.me.duplicate()
		s.merge({"cost": 0.0, "next": 0, "flat": false})
		plan = search(s, 3, _step, _heur, _id)
	var a: int = plan[_n / slice] if _n / slice < plan.size() else 0
	if g.rules.move == "free":
		hold("right")
	hold("jump", a == 1)
	hold("down", a == 2)
	_n += 1
