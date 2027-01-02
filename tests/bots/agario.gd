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
	# Une proie à traquer quand il faut avaler des rivales : la plus proche, sans grosse à côté.
	var prey := Vector2.ZERO
	if f % 840 < 540 and (g.rules.goal == "hunt" or big > 45.0):
		var close := 900.0
		for o in g.foes:
			var l: float = o.p.distance_to(p) - o.m * 1.5
			if big > o.m * 1.25 and l < close and not g.foes.any(func(x): return x.m > big * 1.15 and x.p.distance_to(o.p) < g.radius(x.m) + 260.0):
				close = l
				prey = p.direction_to(o.p + o.v * 0.35)
	var best := -INF
	var dir := Vector2.RIGHT
	for i in 24:
		var d := Vector2.from_angle(i * TAU / 24.0)
		var q := p + d * 130.0
		var s := d.dot(g.face) * 0.6 + d.dot(prey) * 7.0
		for o in g.food:
			var l: float = o.p.distance_to(q)
			if l < 230.0:
				s += 60.0 / (l + 50.0)
		for o in g.foes:
			var gap: float = o.p.distance_to(q) - g.radius(o.m)
			var far: float = 340.0 if g.hunts(o) or g.rules.foes == "lunge" or g.rules.body == "slick" else 260.0
			if o.m > small * 1.12:
				if gap < far:
					s -= (far - gap) * 0.25
			elif big > o.m * 1.3 and gap < 420.0:
				s += (420.0 - gap) * 0.02 * (1.0 + o.m / 30.0)
			if o.name == "TITAN" and big > o.m * 1.25:
				s += d.dot(p.direction_to(o.p)) * 30.0
		if big > 75.0:
			for o in g.virus:
				var l: float = o.p.distance_to(q)
				if l < g.radius(big) + 80.0:
					s -= 14.0
		for o in g.stones:
			var gap: float = o.p.distance_to(q) - o.r - g.radius(big) * 0.8
			if gap < 0.0:
				s += gap * 0.3
		var m: Vector2 = q.clamp(Vector2(90, 90), g.WORLD - Vector2(90, 90))
		s -= m.distance_to(q) * 0.12
		if s > best:
			best = s
			dir = d
	var at := Vector2(480, 284) + dir * 150.0
	move_mouse(at)
	if not mouse_down:
		button(true, at)
	if g.rules.body == "jet":
		# filer quand une grosse s'approche
		if f % 40 == 0 and g.foes.any(func(x): return x.m > big * 1.2 and x.p.distance_to(p) - g.radius(x.m) < 150.0 and (x.p - p).dot(g.face) < 0.0):
			tap("accept")
		# ou pour rattraper une proie droit devant
		elif f % 40 == 20 and big > 30.0 and g.foes.any(func(x): return big > x.m * 1.4 and x.m > big * 0.3 and p.direction_to(x.p).dot(g.face) > 0.94 and x.p.distance_to(p) - g.radius(big) < 190.0):
			tap("accept")
		return
	# se diviser pour attraper une proie juste devant, si aucun gros n'est proche
	for o in g.foes:
		var d: Vector2 = o.p - p
		if g.cells.size() == 1 and big > o.m * 2.6 and big > 45.0 and d.length() < 250.0 and d.length() > 120.0 and d.normalized().dot(g.face) > 0.97:
			if not g.foes.any(func(x): return x.m > big * 0.55 and x.p.distance_to(p) < 520.0):
				tap("accept")
