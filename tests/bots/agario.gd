extends BotBase
## Glisse le doigt vers la meilleure direction : pastilles et proies attirent, gros et virus repoussent.

func tick(f: int) -> void:
	if g.finished or g.dead > 0.0:
		if mouse_down:
			button(false)
		return
	if f % 4 != 0:
		return
	var p: Vector2 = g.center()
	var big := 0.0
	var small := INF
	for c in g.cells:
		big = maxf(big, c.m)
		small = minf(small, c.m)
	var best := -INF
	var dir := Vector2.RIGHT
	for i in 24:
		var d := Vector2.from_angle(i * TAU / 24.0)
		var q := p + d * 130.0
		var s := d.dot(g.face) * 0.6
		for o in g.food:
			var l: float = o.p.distance_to(q)
			if l < 230.0:
				s += 60.0 / (l + 50.0)
		for o in g.foes:
			var gap: float = o.p.distance_to(q) - g.radius(o.m)
			if o.m > small * 1.12:
				if gap < 260.0:
					s -= (260.0 - gap) * 0.25
			elif big > o.m * 1.3 and gap < 420.0:
				s += (420.0 - gap) * 0.02 * (1.0 + o.m / 30.0)
		if big > 75.0:
			for o in g.virus:
				var l: float = o.p.distance_to(q)
				if l < g.radius(big) + 80.0:
					s -= 14.0
		var m: Vector2 = q.clamp(Vector2(90, 90), g.WORLD - Vector2(90, 90))
		s -= m.distance_to(q) * 0.12
		if s > best:
			best = s
			dir = d
	var at := Vector2(480, 284) + dir * 150.0
	move_mouse(at)
	if not mouse_down:
		button(true, at)
	# se diviser pour attraper une proie juste devant, si aucun gros n'est proche
	for o in g.foes:
		var d: Vector2 = o.p - p
		if g.cells.size() == 1 and big > o.m * 2.7 and big > 45.0 and d.length() < 250.0 and d.length() > 120.0 and d.normalized().dot(g.face) > 0.97:
			if not g.foes.any(func(x): return x.m > big * 0.55 and x.p.distance_to(p) < 520.0):
				tap("accept")
