extends BotBase
## Suit la route, évite les civils et les trous, tire sur les espions alignés (devant ou derrière selon l'arme),
## percute et huile quand il n'a plus de balles.

func tick(_f: int) -> void:
	var best := INF
	var goal_x: float = g.px
	var c0: float = g.center(g.dist + 130.0)
	var h: float = g.half(g.dist + 130.0) - 30.0
	for i in 13:
		var x: float = c0 + lerpf(-h, h, i / 12.0)
		var cost: float = absf(x - g.px) * 0.008 + absf(x - c0) * 0.004
		for c in g.cars:
			var cx: float = g.car_x(c)
			var dy: float = c.d - g.dist
			if c.k == "truck" and not c.used:
				if dy > 60.0 and dy < 500.0 and absf(cx - x) < 25.0:
					cost -= 1.5
				continue
			if c.k == "limo" and dy > 100.0:
				if absf(cx - x) < 20.0:
					cost -= 0.8
				continue
			if dy > -60.0 and dy < 330.0 and absf(cx - x) < 52.0:
				cost += 3.0 - dy / 200.0
			if absf(dy) < 80.0 and signf(cx - g.px) == signf(x - g.px) and absf(cx - g.px) < absf(x - g.px) + 40.0:
				cost += 2.0
		for ahead in [20.0, 120.0, 240.0, 360.0, 480.0]:
			var q: Dictionary = g.hole_at(g.dist + ahead)
			if not q.is_empty() and (x - g.center(g.dist + 130.0)) * q.side > -22.0:
				cost += 7.0
		for s in g.shots:
			if s.foe and absf(s.p.x - x) < 30.0 and (g.py - s.p.y) * s.v > 0.0:
				cost += 1.5
		for b in g.bombs:
			if absf(b.x - x) < 62.0:
				cost += 5.0
		if cost < best:
			best = cost
			goal_x = x
	# percute le blindé quand il est à côté et que le bord est proche derrière lui
	for c in g.cars:
		if c.k in ["lord", "switch", "biker"] and c.stun <= 0.0 and g.hole_at(g.dist + 150.0).is_empty() and absf(c.d - g.dist) < 50.0 and absf(g.car_x(c) - g.px) < 85.0:
			var crowd := false
			for o in g.cars:
				crowd = crowd or g.rules.mission == "clean" and o.k in ["civ", "moto"] and absf(o.d - g.dist) < 130.0
			if crowd:
				continue
			goal_x = g.car_x(c) if absf(c.x) < g.half(c.d) - 10.0 else goal_x
	# sur l'eau on glisse : il faut contrer avant d'arriver
	var now: float = g.px + (g.lat * absf(g.lat) / 1800.0 if g.rules.road == "sea" else 0.0)
	axis_x(signf(goal_x - now) if absf(goal_x - now) > 9.0 else 0.0)
	var block := false
	for c in g.cars:
		var dy: float = c.d - g.dist
		if dy > 0.0 and dy < 190.0 and absf(g.car_x(c) - g.px) < 40.0 and c.v < g.speed - 40.0:
			block = true
	hold("up", not block and g.speed < 480.0)
	hold("down", block)
	var target: Variant = null
	var way := -1.0 if g.rules.gun == "rear" else 1.0
	for c in g.cars:
		var dy: float = (c.d - g.dist) * way
		if dy > 30.0 and dy < 480.0 and absf(g.car_x(c) - g.px) < 30.0 and (target == null or (c.d - target.d) * way < 0.0):
			target = c
	hold("accept", target != null and target.k in ["switch", "limo", "biker"] and g.heat < 0.85 or not g.heli.is_empty() and absf(g.heli.p.x - g.px) < 46.0 and target == null)
	for c in g.cars:
		# jamais à travers la voiture à protéger ni, si c'est puni, un civil
		if (c.k == "vip" or g.rules.mission == "clean" and c.k in ["civ", "moto"]) and (c.d - g.dist) * way > 0.0 and absf(g.car_x(c) - g.px) < 42.0:
			hold("accept", false)
	for c in g.cars:
		var dy: float = g.dist - c.d
		if c.k in ["civ", "moto"] and g.rules.mission == "clean" and dy > 40.0 and dy < 330.0 and absf(g.car_x(c) - g.px) < 60.0:
			break
		if c.k in ["lord", "switch", "biker"] and dy > 60.0 and dy < 170.0 and absf(g.car_x(c) - g.px) < 30.0:
			tap("b")
