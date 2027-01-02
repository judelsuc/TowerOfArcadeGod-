extends BotBase
## Descend par le couloir central, ramasse, remonte quand le sac est plein ou que l'air baisse. Contourne les dangers.

func tick(f: int) -> void:
	var goal := Vector2(480, g.SEA + 30)
	var depth: float = g.pos.y - g.SEA
	var slow: float = 0.66 if g.rules.cargo == "heavy" else 1.0
	var need: float = depth / (180.0 * slow) * 100.0 / g.breath + 32.0
	var full: bool = g.bag.size() >= g.bag_max or g.brought + g.bag.size() >= g.goal
	var breathing: bool = g.rules.gear in ["apnea", "bubbles"]
	if breathing:
		need = 42.0
	if g.at_boat() and g.air < 95.0 and g.rules.gear != "bubbles":
		pass
	elif not full and g.air > need:
		var best := INF
		for t in g.loot:
			var d: float = g.pos.distance_to(t.p)
			if d < best:
				best = d
				goal = t.p + Vector2(0, -14)
				if g.rules.cargo == "clams" and d < 170.0 and (not g.clam_open(t) or g.clam_left(t) > 1.1 and d > 80.0):
					goal = t.p + Vector2(0, -85)
	elif breathing and g.air < 75.0 and not (g.rules.gear == "apnea" and depth < 200.0):
		# Une bulle sur la route plutôt que la surface.
		var best := 420.0
		for b in g.bubbles:
			if b.r > 10.0:
				var at: Vector2 = b.p + Vector2(0, -g.pos.distance_to(b.p) * 0.3)
				var d: float = g.pos.distance_to(at)
				if d < best and not g.ledges.any(func(l): return l.grow(20).has_point(at)):
					best = d
					goal = at
	var to: Vector2 = goal - g.pos
	# passer par le couloir quand il faut changer d'étage
	if absf(to.y) > 50.0 and (g.pos.x < 290.0 or g.pos.x > 670.0) and g.ledges.any(func(l): return l.position.y > minf(goal.y, g.pos.y) - 70.0 and l.position.y < maxf(goal.y, g.pos.y) + 20.0):
		to = Vector2(480 - g.pos.x, 0)
	elif absf(to.y) > 50.0 and absf(to.x) > 20.0 and (goal.x < 290.0 or goal.x > 670.0):
		to = Vector2(0, to.y)
	# S'écarter de ce qui pique.
	var push := Vector2.ZERO
	for h in g.mines + g.jellies.filter(func(j): return j.gone <= 0.0) + g.sharks.filter(func(s): return s.away <= 0.0):
		var d: Vector2 = g.pos - h.p
		if d.length() < 105.0:
			var side: Vector2 = d.orthogonal().normalized()
			if side.dot(to) < 0.0:
				side = -side
			push += (d.normalized() * 1.1 + side * 0.9) * (1.0 - d.length() / 130.0) * 3.0
	if g.rules.gear == "jet" and g.reload <= 0.1 and g.jet <= 0.0 and g.air > 20.0:
		for s in g.sharks:
			if s.away <= 0.0 and s.p.distance_to(g.pos) < 140.0:
				to = (s.p - g.pos).normalized() * 60.0
				push = Vector2.ZERO
	if push != Vector2.ZERO:
		to = (to.normalized() + push) * 40.0
	if g.rules.sea == "stream" and g.pos.y > g.SEA + 90.0:
		to.x -= g.flow * 0.15
	axis_x(0.0 if absf(to.x) < 12.0 else signf(to.x))
	axis_y(0.0 if absf(to.y) < 12.0 else signf(to.y))
	if f % 6 == 0:
		if g.rules.gear == "jet":
			# foncer dans ce qui est juste devant
			if g.air > 20.0 and (g.sharks.filter(func(s): return s.away <= 0.0) + g.jellies.filter(func(j): return j.gone <= 0.0)).any(func(s): return s.p.distance_to(g.pos) < 150.0 and absf((s.p - g.pos).angle_to(g.aim)) < 0.3):
				tap("accept")
			return
		for s in g.sharks + g.jellies + g.mines:
			var d: Vector2 = s.p - g.pos
			if d.length() < 280.0 and (d.length() > 100.0 or not s in g.mines) and absf(d.angle_to(g.aim)) < 0.22:
				tap("accept")
