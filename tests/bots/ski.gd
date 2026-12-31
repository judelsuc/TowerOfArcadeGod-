extends BotBase
## Vise la prochaine porte, contourne les obstacles, prend les tremplins et tourne en l'air.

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
		if c < best:
			best = c
			go = x
	axis_x(signf(go - p.x) if absf(go - p.x) > 10.0 else 0.0)
	hold("down", best < 2.0)
	hold("up", best > 5.0)
	for o in g.obs:
		if o.y - p.y > 0.0 and o.y - p.y < 60.0 and absf(o.x - p.x) < 24.0 and g.OB[o.k][3] < 38.0:
			tap("accept")
