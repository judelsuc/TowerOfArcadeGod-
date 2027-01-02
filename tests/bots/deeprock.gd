extends "res://tests/topdown_bot.gd"
## Creuse vers le cristal le plus proche, tire sur ce qui approche, puis rejoint la capsule.

var way: Array = []
var _cool := false

func tick(f: int) -> void:
	# L'ombre d'un rocher : en sortir d'abord.
	for q in g.falls:
		if g._overlaps(q.c) and q.t < 1.25:
			var out: Vector2 = g.pos - g.center(q.c)
			var best := Vector2.ZERO
			for d: Vector2i in DIRS:
				var c: Vector2i = g.cell_at(g.pos) + d
				if not g.solid(c) and not g.falls.any(func(o): return o.c == c) and (best == Vector2.ZERO or Vector2(d).dot(out) > best.dot(out)):
					best = Vector2(d)
			if best != Vector2.ZERO:
				way = []
				steer(best)
				return
	for q in g.clouds:
		if q.pos.distance_to(g.pos) < 84.0:
			var best := Vector2.ZERO
			for a in 8:
				var d := Vector2.from_angle(a * PI / 4.0)
				if not g._hits(g.pos + d * 22.0, 15.0) and (best == Vector2.ZERO or d.dot(g.pos - q.pos) > best.dot(g.pos - q.pos)):
					best = d
			if best != Vector2.ZERO:
				way = []
				steer(best)
				return
	var near := Vector2.INF
	var close := 0
	for b in g.bugs:
		var d: float = b.pos.distance_to(g.pos)
		close += int(d < 150.0)
		if d < near.distance_to(g.pos) and g.sight(g.pos, b.pos):
			near = b.pos
	var far: float = near.distance_to(g.pos)
	_cool = g.heat > 0.86 or _cool and g.heat > 0.35
	hold("accept", far < (230.0 if g.rules.gun == "shotgun" else 420.0) and not _cool)
	if (close >= 3 or g.bugs.any(func(b): return b.kind == "queen" and b.pos.distance_to(g.pos) < 260.0 and g.sight(g.pos, b.pos))) and g.bombs.is_empty():
		tap("b")
	if far < (260.0 if not g.pod_here else 190.0):
		var to: Vector2 = g.pos.direction_to(near)
		steer(to if absf(g.face.angle_to(to)) > 0.45 else (-to if far < 60.0 and g.rules.bugs != "diggers" and not g._hits(g.pos - to * 30.0, 15.0) else Vector2.ZERO))
		return
	var here: Vector2i = g.cell_at(g.pos)
	if f % 20 == 0 or way.is_empty():
		var free := func(c, _n): return g._inner(c) and not g.gas.has(c)
		if g.hp < 55.0 and g.health:
			way = path(here, func(c): return c in g.health, free)
		elif g.rules.hazard == "air" and g.air < 45.0:
			way = path(here, func(c): return c in g.vents, free)
		elif g.rules.goal == "queen" and g.got < 1:
			var q: Array = g.bugs.filter(func(b): return b.kind == "queen")
			way = path(here, func(c): return g.gems.has(c) if g.grenades < 5 and g.gems else c == g.cell_at(q[0].pos), free) if q else []
		elif g.got < g.target:
			way = path(here, func(c): return g.gems.has(c), free)
		else:
			way = path(here, func(c): return c == g.home, free)
	while way and (way[0] == here and g.pos.distance_to(g.center(here)) < 10.0):
		way.pop_front()
	if way.is_empty():
		steer(Vector2.ZERO)
		return
	var to: Vector2 = g.center(way[0]) - g.pos
	axis_x(to.x if absf(to.x) > 6.0 else 0.0)
	axis_y(to.y if absf(to.y) > 6.0 else 0.0)
