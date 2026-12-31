extends BotBase
## Saute les obstacles, monte sur les barres, place une figure à chaque saut, s'équilibre.

func tick(_f: int) -> void:
	if g.state == "grind":
		var lean: float = g.bal + g.bal_v * 0.35
		axis_x(-signf(lean) if absf(lean) > 0.12 else 0.0)
		if g.px > g.grind.b.x - 25.0:
			tap("accept")
		return
	if g.state == "ride":
		axis_x(1.0)
		var jump := false
		for r in g.rails:
			var d: float = r.a.x - g.px
			if d > 0.0 and d < g.vx * 0.36 and d > g.vx * 0.2:
				jump = true
		for o in g.obs:
			var d: float = o.x - g.px
			if o.hit == 0.0 and d > 40.0 and d < g.vx * 0.36:
				jump = true
		# rien devant : figure sur le plat
		if not jump and int(g.time * 10.0) % 14 == 0 and g.slope(g.px + 200.0) == 0.0 and g.slope(g.px) == 0.0:
			var free := true
			for o in g.obs:
				if o.x > g.px and o.x < g.px + g.vx * 1.3:
					free = false
			for r in g.rails:
				if r.b.x > g.px and r.a.x < g.px + g.vx * 1.3:
					free = false
			jump = free
		if jump:
			tap("accept", 12)
		return
	if g.state == "air" and g.trick == "" and g.vy < -150.0:
		axis_x(0.0)
		tap("b")
