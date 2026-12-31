extends "res://tests/bots/search_bot.gd"
## Planifie chaque salle depuis le départ, scies comprises, puis exécute le plan.

const ACTS := [[1, false], [0, false], [-1, false], [1, true], [0, true], [-1, true]]
var _for := [-1, -1]
var _n := 0
const DT := 1.0 / 60.0

func _step(s: Dictionary, a: int, first: bool, prev: int) -> bool:
	var held: bool = ACTS[a][1]
	g.step_body(s, ACTS[a][0], held and first and not ACTS[prev][1], held, DT)
	s.t += DT
	var route: Array = g.rooms[g.room].route
	while s.wi < route.size() and s.pos.distance_to(route[s.wi]) < 46:
		s.wi += 1
	return not g.deadly(s.pos, s.t, 3.0)

func _heur(s: Dictionary) -> float:
	var route: Array = g.rooms[g.room].route
	var p: Vector2 = s.pos
	var h := 0.0
	for i in range(s.wi, route.size()):
		h += p.distance_to(route[i])
		p = route[i]
	return h + p.distance_to(g.rooms[g.room].goal) - (14.0 if s.wi >= route.size() else 0.0)

func _id(s: Dictionary) -> Array:
	return [int(s.pos.x / 14), int(s.pos.y / 14), int(s.vel.x / 120), int(s.vel.y / 120), int(s.t * 4), s.wi]

func tick(_f: int) -> void:
	if g.dead_t > 0.0 or g.next_t > 0.0:
		release_all()
		return
	if _for != [g.room, g.deaths]:
		_for = [g.room, g.deaths]
		_n = 0
		var s: Dictionary = g.body.duplicate()
		s.t = g.t
		s.wi = 0
		_step(s, 1, false, 1)
		plan = search(s, ACTS.size(), _step, _heur, _id)
	var a: Array = ACTS[plan[_n / slice]] if _n / slice < plan.size() else ACTS[1]
	_n += 1
	axis_x(a[0])
	hold("jump", a[1])
	if _n / slice > plan.size() + 5:
		_for = [-1, -1]
