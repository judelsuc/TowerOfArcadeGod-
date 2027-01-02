extends BotBase
## Cherche la voie la plus sûre prise par prise, souffle sur les corniches, plante un piton quand il fatigue.

const DIRS := [Vector2(0, -1), Vector2(1, -1), Vector2(-1, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1), Vector2(0, 1)]

func _route() -> Vector2:
	var goal: int = g._summit()
	if g.rules.goal == "crystals" and g.got < 4:
		for i in g.crystals:
			if goal == g._summit() or g.holds[i].pos.y > g.holds[goal].pos.y:
				goal = i
	# À bout de souffle : viser la corniche la plus proche.
	var tired: bool = g.stamina < 20.0 + 5.0 * g.cost and g.pitons == 0 and g.rules.hands != "gecko" and g.holds[g.cur].kind != "ledge"
	var cost := {g.cur: 0.0}
	var first := {}
	var open := [g.cur]
	while not open.is_empty():
		var i: int = open[0]
		for o in open:
			if cost[o] < cost[i]:
				i = o
		open.erase(i)
		if i == goal or tired and i != g.cur and g.holds[i].kind == "ledge":
			return first[i]
		for d in DIRS:
			var n: int = g.pick(i, d.normalized())
			if n < 0:
				continue
			var c: float = cost[i] + 4.0 + {"rock": 0.0, "ledge": -2.0, "crimp": 4.0, "loose": 5.0 if g.rules.hands == "soap" else 3.0}[g.holds[n].kind]
			if not cost.has(n) or c < cost[n] - 0.001:
				cost[n] = c
				first[n] = d if i == g.cur else first[i]
				if not open.has(n):
					open.append(n)
	return Vector2.UP

var _go := Vector2.ZERO
var _at := -1
var _n := 0
var _rest := false

func tick(_f: int) -> void:
	if g.fall.on:
		release_all()
		return
	var hold_on: bool = g.gust() or g.wind.t < 0.35 and g.rules.weather == "gusts"
	var loose: bool = g.holds[g.cur].kind == "loose" or g.slick() and g.hold_t > 0.5
	# Foudre, aigle, pierre ou eau : ne pas rester là.
	var b: Vector2 = g.body_at
	var flee: bool = g.rules.weather == "storm" and g.bolt.t < 1.5 and b.distance_to(g.bolt.pos + Vector2(0, 20)) < 60
	for q in g.birds:
		flee = flee or not q.hit and absf(q.pos.y - b.y) < 40 and (b.x - q.pos.x) * q.d > 0
	for q in g.rocks:
		flee = flee or absf(q.pos.x - b.x) < 34 and q.pos.y < b.y and q.wait < 0.3
	flee = flee or g.rules.goal == "flood" and g.water - b.y < 200
	if flee and g.move_t <= 0.0 and g.stamina > 18.0:
		if g.rules.weather == "stones" or g.rules.weather == "gusts" and not hold_on:
			for d: Vector2 in [_go, Vector2(1, -1), Vector2(-1, -1), Vector2(1, 0), Vector2(-1, 0)]:
				var n: int = g.pick(g.cur, d.normalized()) if d != Vector2.ZERO else -1
				if n >= 0 and g.holds[n].kind != "loose" and not g.rocks.any(func(q): return absf(q.pos.x - g.holds[n].pos.x) < 36):
					axis_x(d.x)
					axis_y(d.y)
					_at = -1
					return
		loose = true
	if g.on_ledge() and not flee and (g.stamina < 92.0 or hold_on) or hold_on and not loose or g.move_t > 0.0:
		axis_x(0)
		axis_y(0)
		return
	if g.rules.hands == "gecko" and not loose and not g.holds[g.cur].kind == "crimp":
		_rest = g.stamina < 35.0 or _rest and g.stamina < 75.0
		if _rest and not flee:
			axis_x(0)
			axis_y(0)
			return
	if g.stamina < 38.0 and not loose and g.pitons > 0 and not g.placed.has(g.cur):
		axis_x(0)
		axis_y(0)
		tap("accept")
		return
	if g.cur != _at or _n != g.got:
		_n = g.got
		_at = g.cur
		_go = _route()
	axis_x(_go.x)
	axis_y(_go.y)
