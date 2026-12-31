extends BotBase
## Suit le passage, s'écarte des balles, tire dans l'axe le plus proche d'une cible.

const DIRS := [Vector2.ZERO, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2(1, -1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]
var _i := 0
var _dir := Vector2.ZERO

func _score(d: Vector2, goal: Vector2, prey) -> float:
	var p: Vector2 = g.feet
	var s := 0.0
	var near := INF
	for i in 8:
		var t := (i + 1) / 15.0
		p = g.walk(p, d.normalized() * g.SPEED, 1.0 / 15.0)
		near = minf(near, p.distance_to(goal) + i * 4.0)
		for b in g.ebullets:
			var o: Vector2 = b.pos + b.vel * t
			if Rect2(p - Vector2(10, 40), Vector2(20, 42)).grow(9).has_point(o):
				s += 500.0
		for e in g.foes:
			if i < 3 and not e.dead and e.pos.distance_to(p) < 60:
				s += 100.0
	s += near * 0.8
	if prey != null:
		var look: Vector2 = g.aim if d == Vector2.ZERO else d
		var to: Vector2 = prey.pos - Vector2(0, 18) - (p - Vector2(0, 22))
		if to.length() < 420 and absf(look.angle_to(to)) < 0.38:
			s -= 130.0
	return s

## Rien entre le joueur et la cible ?
func _clear(a: Vector2, b: Vector2) -> bool:
	for i in range(1, 12):
		var q := a.lerp(b, i / 12.0) - Vector2(0, 20)
		for o in g.rocks:
			if Rect2(o.r.position - Vector2(0, 26), o.r.size + Vector2(0, 20)).has_point(q):
				return false
	return true

func tick(f: int) -> void:
	var p: Vector2 = g.feet
	while _i < g.lane.size() - 1 and (p.distance_to(g.lane[_i]) < 36 or p.y < g.lane[_i].y - 30):
		_i += 1
	var prey = null
	var near := 400.0
	for e in g.foes + g.tanks:
		var d: float = e.pos.distance_to(p)
		if not e.dead and d < near and e.pos.y > g.cam.y - 5 and _clear(p, e.pos):
			near = d
			prey = e
	var goal: Vector2 = g.lane[_i]
	if not g.gate_open and _i == g.lane.size() - 1:
		goal = g.lane[_i - 1]
	if f % 4 == 0:
		var best := INF
		for d in DIRS:
			var s := _score(d, goal, prey)
			if s < best:
				best = s
				_dir = d
	axis_x(_dir.x)
	axis_y(_dir.y)
	hold("accept", prey != null)
	if prey != null and g.grenades > 0 and f % 40 == 0 and (g.feet + g.aim * 185.0).distance_to(prey.pos) < 60:
		tap("b")
