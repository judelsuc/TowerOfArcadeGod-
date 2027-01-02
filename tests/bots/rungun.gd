extends BotBase
## Suit le passage, s'écarte des balles, tire dans l'axe le plus proche d'une cible.

const DIRS := [Vector2.ZERO, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2(1, -1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]
const REACH := {"shotgun": 190.0, "flame": 130.0, "nades": 250.0}
var info := ""
var _i := 0
var _dir := Vector2.ZERO

## turn : un pas pour se tourner, puis on reste sur place.
func _score(d: Vector2, goal: Vector2, prey, turn := false) -> float:
	var p: Vector2 = g.feet
	var s := 0.0
	var near := INF
	for i in 8:
		var t := (i + 1) / 15.0
		if i == 0 or not turn:
			p = g.walk(p, d.normalized() * g.speed_at(p), 1.0 / 15.0)
		near = minf(near, p.distance_to(goal) + i * 4.0)
		for b in g.ebullets:
			var o: Vector2 = b.pos + b.vel * t
			if Rect2(p - Vector2(10, 40), Vector2(20, 42)).grow(9).has_point(o):
				s += 500.0
		for m in g.mines:
			if p.distance_to(m.pos) < (74.0 if m.t > 0.0 else 30.0):
				s += 250.0
		for w in g.roads:
			if absf(p.y - w.y) < 44.0:
				s += 4.0
				if is_nan(w.x):
					if w.cd < t + 0.3 and minf(p.x, 960.0 - p.x) < 200.0:
						s += 150.0
				elif Rect2(w.x + w.dir * g.TRUCK * t - 62, w.y - 26, 124, 50).grow(24).has_point(p):
					s += 300.0
		for o in g.shells:
			if p.distance_to(o.to) < 76.0 and t > (1.0 - o.t) * 1.15 - 0.35:
				s += 250.0
		for e in g.foes:
			if i < 3 and not e.dead and e.pos.distance_to(p) < 44:
				s += 100.0
			if e.kind == "sniper" and not e.dead and e.aim > 0.0 and e.aim < 0.55 and t < e.aim + 0.5:
				var a: Vector2 = e.pos + Vector2(0, -24)
				var z: Vector2 = a + (e.spot - a).normalized() * 900.0
				if Geometry2D.get_closest_point_to_segment(p + Vector2(0, -19), a, z).distance_to(p + Vector2(0, -19)) < 30.0:
					s += 60.0
	s += near * 0.8
	if prey != null:
		var look: Vector2 = g.aim if d == Vector2.ZERO else d
		var to: Vector2 = prey.pos - Vector2(0, 18) - (p - Vector2(0, 22))
		var far: float = REACH.get(g.rules.gun, 400.0)
		if to.length() < far + 20.0 and absf(look.angle_to(to)) < 0.41:
			# De près, se retourner et tirer vaut mieux que fuir.
			s -= 450.0 if to.length() < 110.0 and g.rules.gun != "nades" and g.fire_cd < 0.25 else 130.0
		s += maxf(0.0, p.distance_to(prey.pos) - far) * 0.9
	return s

func _captive(y: float) -> bool:
	return g.hostages.any(func(h): return not h.free and absf(h.pos.y - y) < 3.0 and h.pos.y < g.cam.y + 500.0)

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
	while _i < g.lane.size() - 1 and (p.distance_to(g.lane[_i]) < 36 or (p.y < g.lane[_i].y - 30 and not _captive(g.lane[_i].y))):
		_i += 1
	var prey = null
	var near := 400.0
	for e in g.foes + g.tanks:
		var d: float = e.pos.distance_to(p)
		if not e.dead and e.get("air", 0.0) <= 0.0 and d < near and e.pos.y > g.cam.y - 5 and (g.rules.gun == "nades" or _clear(p, e.pos)):
			near = d
			prey = e
	if prey == null:
		for m in g.mines:
			var d: float = m.pos.distance_to(p)
			if d > 95.0 and d < 200.0 and m.pos.y < p.y + 20.0 and _clear(p, m.pos):
				prey = m
	var goal: Vector2 = g.lane[_i]
	if not g.gate_open and _i == g.lane.size() - 1:
		goal = g.lane[_i - 1]
	if g.boss != null and not g.boss.dead and goal.y < g.boss.pos.y + 190.0:
		goal = Vector2(g.boss.pos.x, g.boss.pos.y + 190.0)
	if f % 4 == 0:
		var best := INF
		for d in DIRS:
			for turn in [false, true]:
				var s := _score(d, goal, prey, turn)
				if s < best:
					best = s
					_dir = d
	axis_x(_dir.x)
	axis_y(_dir.y)
	hold("accept", prey != null)
	if prey != null and g.grenades > 0 and f % 40 == 0 and (g.feet + g.aim * 185.0).distance_to(prey.pos) < 60:
		tap("b")
	info = "pv %d pos %s garnison %d but %s" % [g.hp, p.round(), g.garrison, goal.round()]
