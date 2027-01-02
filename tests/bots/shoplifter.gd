extends BotBase
## Va de passage en passage, descend chercher le butin, attend que les lasers s'éteignent. Sait aussi revenir :
## tout est calculé dans un repère où l'on avance toujours vers la droite (m = -1 au retour).

var m := 1.0

func tick(_f: int) -> void:
	m = -1.0 if g.rules.goal == "back" and g.got >= g.need else 1.0
	var p := Vector2(g.p.x * m, g.p.y)
	var v := Vector2(g.v.x * m, g.v.y)
	var goal := Vector2(g.length + 40.0 if m > 0.0 else -60.0, 300)
	var next: Variant = null
	var nx := INF
	for r in g.racks:
		var x: float = r.x if m > 0.0 else -r.x - g.RACK
		if x + g.RACK + 34.0 > p.x and x < nx:
			next = r
			nx = x
	if next != null:
		var inside: bool = p.x > nx - 40.0
		goal = Vector2(nx - 44.0, next.c) if not inside and absf(p.y - next.c) > 40.0 else Vector2(nx + g.RACK + 60.0, next.c)
		var best: Variant = null
		for l in g.loot:
			if l.got or m < 0.0:
				continue
			if inside:
				if absf(l.p.x - nx - g.RACK / 2.0) < 70.0 and l.p.y < g.FLOOR - 40.0:
					best = l
			elif l.p.y > g.FLOOR - 40.0 and l.p.x < nx and l.p.x > p.x - 160.0:
				best = l
		if best != null and (g.rules.goal != "chase" or g.police < best.p.x - 260.0):
			goal = best.p + Vector2(0, -78 if not inside else -84)
			if inside:
				goal.y = minf(goal.y, next.bot - 34.0)
			elif absf(p.x - goal.x) > 40.0:
				goal.y = minf(goal.y, p.y)
	for l in g.lasers:
		var d: float = l.x * m - p.x
		if d > 20.0 and d < 150.0 and goal.x > l.x * m - 40.0:
			if g.laser_on(l) or g.laser_wait(l) < 1.1:
				goal.x = l.x * m - 80.0
	for o in g.drones:
		var d: float = o.x * m - p.x
		if g.rules.trouble == "hunters":
			# L'attirer vers le haut ou le bas, puis passer de l'autre côté.
			if d > -40.0 and d < 250.0 and (next == null or p.x < nx - 46.0) and not g.racks.any(func(r): return g.p.x > r.x - 46.0 and g.p.x < r.x + g.RACK + 46.0):
				goal = _dodge(p, Vector2(o.x * m, o.y), d, goal)
		elif d > 30.0 and d < 140.0 and absf(o.y - p.y) < 105.0:
			goal.x = o.x * m - 125.0
	for c in g.crates:
		var q: Vector2 = g.crate_pos(c) + Vector2(0, 20)
		var d: float = c.x * m - p.x
		if d > 30.0 and d < 190.0 and p.y < q.y + 95.0 and (next == null or p.x < nx - 34.0):
			# passer dessous
			goal.y = maxf(goal.y, g.ROOF + c.l + 110.0)
			if p.y < g.ROOF + c.l + 85.0:
				goal.x = minf(goal.x, c.x * m - 145.0)
	for s in g.shots:
		var to := Vector2(s.p.x * m, s.p.y) - p
		var sv := Vector2(s.v.x * m, s.v.y)
		var t: float = clampf(-to.dot(sv - v) / maxf(1.0, (sv - v).length_squared()), 0.0, 0.9)
		var miss: Vector2 = to + (sv - v) * t
		if t > 0.0 and absf(miss.x) < 56.0 and absf(miss.y) < 42.0 and (next == null or p.x < nx - 40.0):
			goal += Vector2(-signf(miss.x) * 60.0, -signf(miss.y) * 80.0)
	for f in g.fans:
		if absf(f.x * m - p.x) < 75.0:
			goal.y += 70.0 if f.up else -70.0
	match g.rules.craft:
		"balloon":
			goal.y += 30.0
		"heavy":
			goal.y -= 4.0 * g.got
	var e: Vector2 = goal - p - v * (0.75 if g.rules.craft == "soap" else 0.32)
	axis_x(signf(e.x) * m if absf(e.x) > 9.0 else 0.0)
	axis_y(signf(e.y) if absf(e.y) > 9.0 else 0.0)

var side := 0.0
func _dodge(p: Vector2, o: Vector2, d: float, goal: Vector2) -> Vector2:
	if absf(o.y - p.y) > 62.0:
		return Vector2(goal.x if absf(goal.x - p.x) > 30.0 else p.x + 120.0, p.y + signf(p.y - o.y) * 30.0) if d > 0.0 else goal
	if side == 0.0 or p.y < 110.0 or p.y > 420.0:
		side = 1.0 if p.y < 270.0 else -1.0
	return Vector2(o.x - 130.0, p.y + side * 120.0)
