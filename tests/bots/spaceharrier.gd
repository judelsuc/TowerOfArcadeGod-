extends "res://tests/bots/_dodge.gd"
## Se met en face des ennemis et sort de la trajectoire de tout ce qui arrive.

func tick(f: int) -> void:
	info = "hits %d" % g.hits
	hold("accept")
	if f % 6 != 0:
		return
	var h: Vector2 = g.hero
	var want := Vector2(0, 90)
	var near := INF
	for e in g.foes:
		if e.z < near and e.z > 0.8:
			near = e.z
			want = Vector2(e.x, e.y - 60)
	if not g.boss.is_empty():
		want = Vector2(g.boss.x + cos(g.boss.t * 0.9) * 60.0, g.boss.y - 60)
	var best := INF
	var pick := Vector2.ZERO
	for x in [0, -1, 1]:
		for y in [0, -1, 1]:
			var d := Vector2(x, y).normalized()
			var cost := (h + Vector2(d.x * 430, -d.y * 340) * 0.12).distance_to(want) * 0.02
			for p in g.props:
				var tt: float = p.z / g.RUN
				if tt < 0.9 and tt > -0.05:
					var q := _at(h, d, minf(tt, 0.45))
					var tree: bool = p.kind == "tree"
					if absf(q.x - p.x) < 62.0 and q.y < (360.0 if tree else 75.0):
						cost += 60.0 - absf(q.x - p.x) * 0.4
			for s in g.shots:
				var tt: float = s.p.z / -s.v.z
				if tt > -0.05:
					var q := _at(h, d, minf(tt, 0.45))
					var hit := Vector2(s.p.x + s.v.x * tt - q.x, s.p.y + s.v.y * tt - q.y - 45).length()
					cost += maxf(0.0, 66.0 - hit)
			for e in g.foes:
				if e.rush and e.z < 4.0 and e.z > -0.2:
					var q := _at(h, d, minf(e.z / 4.6, 0.45))
					cost += maxf(0.0, 80.0 - Vector2(e.get("tx", e.x) - q.x, e.get("ty", e.y) - q.y - 45).length())
			if cost < best:
				best = cost
				pick = Vector2(x, y)
	go(pick)

func _at(h: Vector2, d: Vector2, tt: float) -> Vector2:
	return Vector2(clampf(h.x + d.x * 430 * tt, -400, 400), clampf(h.y - d.y * 340 * tt, 0, 300))
