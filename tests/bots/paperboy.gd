extends BotBase
## Roule sur le trottoir ou la chaussée, évite les dangers, lance quand la cible (porte, boîte ou vitre) est alignée.

func tick(_f: int) -> void:
	var goal: float = g.pv
	var best := INF
	for i in 14:
		var v: float = -50.0 + i * 16.0
		var c: float = absf(v - g.pv) * 0.01 + absf(v + 10.0) * 0.004 + (maxf(0.0, v + 12.0) * 0.03 if g.rules.paper == "heavy" else 0.0)
		for o in g.objs:
			if o.k in ["gone", "hedge"]:
				continue
			var du: float = o.u - g.pu
			var ov: float = o.v
			var r := 38.0
			var back := -30.0
			if o.k == "car":
				ov += 26.0
				r = 52.0
				back = -130.0
			if o.k == "dog" and o.on:
				ov += 135.0 * clampf(du / 170.0, 0.0, 2.0)
				r = 46.0
			if du > back and du < 300.0 and absf(ov - v) < r:
				c += -1.0 if o.k == "bundle" else 4.0 - du / 100.0
		if c < best:
			best = c
			goal = v
	axis_x(signf(goal - g.pv) if absf(goal - g.pv) > 7.0 else 0.0)
	var danger := best > 1.5
	hold("down", danger and (g.rules.bike != "bees" or g.bees < g.pu - 200.0))
	hold("up", false)
	for h in g.houses:
		if h.sub and not h.ok:
			var wall: float = g.V_MAIL if g.rules.order == "mail" else g.V_HOUSE + 8.0
			var t: float = (g.pv - 10.0 - wall) / g.flight[0]
			var z: float = 48.0 + g.flight[1] * t - 0.5 * g.flight[2] * t * t
			if t < 0.0 or z < 3.0 or (g.rules.order == "mail" and z > 70.0):
				continue
			var x: float = g.pu + 14.0 + g.speed * 0.45 * t + 0.5 * g.wind * t * t - h.u
			var at: Array = {"mail": [18.0, 42.0], "grudge": [122.0, 154.0]}.get(g.rules.order, [72.0, 98.0])
			if x > at[0] and x < at[1] and not g.flying.any(func(p): return p.rest == 0.0):
				tap("accept")
