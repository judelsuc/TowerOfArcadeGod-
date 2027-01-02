extends "res://tests/bots/search_bot.gd"
## Planifie quelques étapes de la salle, scies comprises, les joue, puis planifie la suite.
## Après une mort, il regarde plus loin.

const ACTS := [[1, false], [0, false], [-1, false], [1, true], [0, true], [-1, true]]
var _for := [-1, -1]
var _n := 0
var route: Array = []
var gate := -1
var upto := 99      # étape à atteindre, debout, avant de replanifier
var _wi := 0        # étapes franchies
var _stuck := -1
var _same := 0      # plans de suite sans nouvelle étape
const DT := 1.0 / 60.0

func _step(s: Dictionary, a: int, first: bool, prev: int) -> bool:
	var held: bool = ACTS[a][1]
	g.step_body(s, ACTS[a][0], held and first and not ACTS[prev][1] and not s.kept, held, DT)
	s.kept = false
	while s.wi < route.size() and _reached(s.pos, route[s.wi]) and (s.wi != gate or s.done):
		s.wi += 1
	return not g.deadly(s, 3.0)

## Pas par en dessous : une étape sous une plateforme ne compte pas.
func _reached(p: Vector2, q: Vector2) -> bool:
	return p.distance_to(q) < 46 and p.y < q.y + 18

## Coincé : on le reprend une étape plus tôt que la plus proche.
func _nearest() -> int:
	var low := gate + 1 if g.body.done and gate >= 0 else 0
	var best := low
	for i in range(low, route.size() if gate < 0 or g.body.done else gate + 1):
		if g.body.pos.distance_to(route[i]) < g.body.pos.distance_to(route[best]):
			best = i
	return best if best < _wi else maxi(low, _wi - 1)

## Passages obligés : le chemin, l'objet à prendre, et le retour s'il y en a un.
func _plan_route() -> void:
	var r: Dictionary = g.rooms[g.room]
	route = r.route.duplicate()
	gate = -1
	if g.rules.goal == "key":
		gate = r.key[1]
		route.insert(gate, r.key[0] + Vector2(0, 20))
	elif g.rules.goal == "back":
		gate = route.size()
		var home := route.duplicate()
		home.reverse()
		route = route + [r.goal] + home

func _heur(s: Dictionary) -> float:
	if s.wi >= upto and s.wi < route.size() and (s.ground or s.wt > 0.05):
		return 0.0
	var p: Vector2 = s.pos
	var h := 0.0
	for i in range(s.wi, route.size()):
		h += p.distance_to(route[i])
		p = route[i]
	return h + p.distance_to(g.exit_at()) - (14.0 if s.wi >= route.size() and s.done else 0.0)

func _id(s: Dictionary) -> Array:
	return [int(s.pos.x / 14), int(s.pos.y / 14), int(s.vel.x / 120), int(s.vel.y / 120), int(s.t * 4), s.wi, s.air, s.done]

func tick(_f: int) -> void:
	if g.dead_t > 0.0 or g.next_t > 0.0:
		release_all()
		return
	if _for != [g.room, g.deaths] or _n / slice >= plan.size() + (0 if _wi < route.size() else 5):
		if _for != [g.room, g.deaths]:
			_wi = 0
			_plan_route()
			_same = 0
		_same = _same + 1 if _wi == _stuck else 0
		if _same >= 2:
			_wi = _nearest()
			_same = 0
		_stuck = _wi
		_for = [g.room, g.deaths]
		_n = 0
		var s: Dictionary = g.body.duplicate()
		s.wi = _wi
		s.kept = g.was_held
		upto = _wi + 2 + g.deaths % 4
		limit = 7000
		plan = search(s, ACTS.size(), _step, _heur, _id)
		if plan.is_empty():
			plan = [1, 1, 1]
	while _wi < route.size() and _reached(g.body.pos, route[_wi]) and (_wi != gate or g.body.done):
		_wi += 1
	var a: Array = ACTS[plan[_n / slice]] if _n / slice < plan.size() else ACTS[1]
	_n += 1
	axis_x(a[0])
	hold("jump", a[1])

