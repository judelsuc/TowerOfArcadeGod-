extends BotBase
## Suit la route, évite les civils, tire sur les espions alignés, huile derrière lui.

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
		for s in g.shots:
			if s.v > 0.0 and absf(s.p.x - x) < 30.0 and s.p.y < g.py:
				cost += 1.5
		for b in g.bombs:
			if absf(b.x - x) < 62.0:
				cost += 5.0
		if cost < best:
			best = cost
			goal_x = x
	# percute le blindé quand il est à côté et que le bord est proche derrière lui
	for c in g.cars:
		if c.k in ["lord", "switch"] and c.stun <= 0.0 and absf(c.d - g.dist) < 50.0 and absf(g.car_x(c) - g.px) < 85.0:
			goal_x = g.car_x(c) if absf(c.x) < g.half(c.d) - 10.0 else goal_x
	axis_x(signf(goal_x - g.px) if absf(goal_x - g.px) > 9.0 else 0.0)
	var block := false
	for c in g.cars:
		var dy: float = c.d - g.dist
		if dy > 0.0 and dy < 190.0 and absf(g.car_x(c) - g.px) < 40.0 and c.v < g.speed - 40.0:
			block = true
	hold("up", not block and g.speed < 480.0)
	hold("down", block)
	var target: Variant = null
	for c in g.cars:
		var dy: float = c.d - g.dist
		if dy > 30.0 and dy < 480.0 and absf(g.car_x(c) - g.px) < 30.0 and (target == null or c.d < target.d):
			target = c
	hold("accept", target != null and target.k in ["switch", "limo"])
	for c in g.cars:
		var dy: float = g.dist - c.d
		if c.k in ["lord", "switch"] and dy > 60.0 and dy < 170.0 and absf(g.car_x(c) - g.px) < 30.0:
			tap("b")
