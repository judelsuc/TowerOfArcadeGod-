extends BotBase
## Va de passage en passage, descend chercher le butin, attend que les lasers s'éteignent.

func tick(_f: int) -> void:
	var p: Vector2 = g.p
	var goal := Vector2(g.length + 40.0, 300)
	var next: Variant = null
	for r in g.racks:
		if r.x + g.RACK + 34.0 > p.x:
			next = r
			break
	if next != null:
		var inside: bool = p.x > next.x - 40.0
		goal = Vector2(next.x - 44.0, next.c) if not inside and absf(p.y - next.c) > 40.0 else Vector2(next.x + g.RACK + 60.0, next.c)
		var best: Variant = null
		for l in g.loot:
			if l.got:
				continue
			if inside:
				if absf(l.p.x - next.x - g.RACK / 2.0) < 70.0 and l.p.y < g.FLOOR - 40.0:
					best = l
			elif l.p.y > g.FLOOR - 40.0 and l.p.x < next.x and l.p.x > p.x - 160.0:
				best = l
		if best != null:
			goal = best.p + Vector2(0, -78 if not inside else -84)
			if inside:
				goal.y = minf(goal.y, next.bot - 34.0)
			elif absf(p.x - goal.x) > 40.0:
				goal.y = minf(goal.y, p.y)
	for l in g.lasers:
		var d: float = l.x - p.x
		if d > 20.0 and d < 130.0 and goal.x > l.x - 40.0:
			if g.laser_on(l) or g.laser_wait(l) < 1.1:
				goal.x = l.x - 80.0
	for o in g.drones:
		var d: float = o.x - p.x
		if d > 30.0 and d < 140.0 and absf(o.y - p.y) < 105.0:
			goal.x = o.x - 125.0
	for c in g.crates:
		var q: Vector2 = g.crate_pos(c) + Vector2(0, 20)
		var d: float = c.x - p.x
		if d > 30.0 and d < 190.0 and p.y < q.y + 95.0 and (next == null or p.x < next.x - 34.0):
			# passer dessous
			goal.y = maxf(goal.y, g.ROOF + c.l + 110.0)
			if p.y < g.ROOF + c.l + 85.0:
				goal.x = minf(goal.x, c.x - 145.0)
	var e: Vector2 = goal - p - g.v * 0.32
	axis_x(signf(e.x) if absf(e.x) > 9.0 else 0.0)
	axis_y(signf(e.y) if absf(e.y) > 9.0 else 0.0)
