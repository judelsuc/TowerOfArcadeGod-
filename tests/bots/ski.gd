extends BotBase
## Vise la prochaine porte (ou le prochain tremplin s'il faut vriller), contourne les obstacles et les yétis.

func tick(_f: int) -> void:
	var p: Vector2 = g.p
	if g.z > 10.0:
		hold("right", g.spun >= 0.0 and g.vz > -100.0)
		hold("left", false)
		return
	var aim: float = 480.0
	for q in g.gates:
		if q.y > p.y + 20.0:
			aim = q.x
			break
	if g.rules.aim == "flips" and g.spins < g.SPINS:
		for q in g.ramps:
			if q.y > p.y + 20.0 and q.y < p.y + 900.0:
				aim = q.x
				break
	# sur la glace ou en snowboard, on raisonne avec l'élan
	p.x += g.v.x * (0.28 if g.rules.snow == "ice" else 0.05)
	var best := INF
	var go := p.x
	for i in 37:
		var x := 40.0 + i * 24.0
		var t := absf(x - p.x) / 285.0
		var c := absf(x - aim) * 0.004 + t * 0.6
		if x < g.left_at(p.y + 150.0) + 20.0 or x > g.right_at(p.y + 150.0) - 20.0:
			c += 5.0
		for o in g.obs:
			var dy: float = o.y - p.y
			if dy < -20.0:
				continue
			if dy > 330.0:
				break
			var r: float = g.OB[o.k][2] + 20.0
			if absf(o.x - x) < r:
				c += 5.0 - dy / 90.0
			if dy < absf(x - p.x) / 285.0 * g.v.y + 30.0 and o.x > minf(x, p.x) - r and o.x < maxf(x, p.x) + r:
				c += 3.0
		for s in g.skiers:
			var dy: float = s.y - p.y
			if dy > -30.0 and dy < 260.0 and absf(s.x - x) < 60.0:
				c += 4.0 - dy / 90.0
		for h in g.hunters:
			var dy: float = h.y - p.y
			if dy > -20.0 and dy < 340.0:
				var hx: float = h.x + h.dir * g.AMBUSH_V * (dy / maxf(120.0, g.v.y))
				if absf(hx - x) < 62.0:
					c += 4.5 - dy / 120.0
		if c < best:
			best = c
			go = x
	var still: float = 10.0 if g.rules.gear != "board" else 3.0
	axis_x(signf(go - p.x) if absf(go - p.x) > still else 0.0)
	hold("down", best < 2.0)
	hold("up", best > 5.0)
	for o in g.obs:
		if o.y - p.y > 0.0 and o.y - p.y < 60.0 and absf(o.x - g.p.x) < 24.0 and g.OB[o.k][3] < 38.0:
			tap("accept")
