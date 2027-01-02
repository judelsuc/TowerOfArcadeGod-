extends "res://tests/bots/_dodge.gd"
## Se met en face des ennemis, des anneaux et des étoiles, et sort de la trajectoire de tout ce qui arrive. Laisse refroidir son canon.

func tick(f: int) -> void:
	info = "hits %d" % g.hits
	hold("accept", not g.jammed)
	if f % 6 != 0:
		return
	var h: Vector2 = g.hero
	var want := Vector2(0, 90)
	var near := INF
	for e in g.foes:
		if e.z < near and e.z > 0.8:
			near = e.z
			want = Vector2(e.x, e.y - 60)
	for b in g.bosses:
		want = Vector2(b.x + cos(b.t * 0.9) * 60.0, b.y - 60)
	for s in g.stars:
		if s.z < 6.0:
			want = Vector2(s.x, s.y - 45)
	for r in g.rings:
		if r.z > -0.1:
			want = Vector2(r.x, r.y - 45)
			break
	var push := Vector2(g.gust, 0)
	if g.rules.field == "lava":
		push.y = -70.0
		want.y = maxf(want.y, 70)
	var best := INF
	var pick := Vector2.ZERO
	for x in [0, -1, 1]:
		for y in [0, -1, 1]:
			var d := Vector2(x, y).normalized()
			var next := h + (Vector2(d.x * 430, -d.y * 340) + push) * 0.12
			var cost := next.distance_to(want) * 0.02
			if g.rules.field == "lava":
				cost += maxf(0.0, 50.0 - next.y) * 2.0
			for p in g.props:
				var tt: float = p.z / g.RUN
				if tt < 1.0 and tt > -0.05:
					var q := _at(h, d, minf(tt, 0.45), push)
					match p.kind:
						"low": cost += maxf(0.0, 145.0 - q.y)
						"high": cost += maxf(0.0, q.y - 55.0)
						"stal":
							if absf(q.x - p.x) < 66.0 and q.y > 40.0:
								cost += minf(60.0 - absf(q.x - p.x) * 0.4, q.y - 20.0)
						_:
							var tree: bool = p.kind == "tree"
							if absf(q.x - p.x) < 62.0 and q.y < (360.0 if tree else 75.0):
								cost += 60.0 - absf(q.x - p.x) * 0.4
			for s in g.shots:
				var tt: float = s.p.z / -s.v.z
				if tt > -0.05:
					var q := _at(h, d, minf(tt, 0.45), push)
					var hit := Vector2(s.p.x + s.v.x * tt - q.x, s.p.y + s.v.y * tt - q.y - 45).length()
					cost += maxf(0.0, 66.0 - hit)
			for e in g.foes:
				if e.rush and e.z < 4.0 and e.z > -0.2 and g.star_t <= 0.5:
					var q := _at(h, d, minf(e.z / 4.6, 0.45), push)
					cost += maxf(0.0, 80.0 - Vector2(e.get("tx", e.x) - q.x, e.get("ty", e.y) - q.y - 45).length())
			if cost < best:
				best = cost
				pick = Vector2(x, y)
	go(pick)

func _at(h: Vector2, d: Vector2, tt: float, push: Vector2) -> Vector2:
	return Vector2(clampf(h.x + (d.x * 430 + push.x) * tt, -400, 400), clampf(h.y + (push.y - d.y * 340) * tt, 0, 300))
