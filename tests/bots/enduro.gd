extends BotBase
## Roule vite, se glisse dans la voie libre de la prochaine voiture, lève le pied dans les virages.
## Selon les règles : frôle, chasse les dorées, ramasse les bidons, prend l'aspiration.

var want := 0.0

func tick(_f: int) -> void:
	var s: int = g.my_seg()
	var best := INF
	var pick := want
	var spots := [-0.62, -0.3, 0.0, 0.3, 0.62]
	var next: Variant = null        # prochaine voiture à dépasser
	for c in g.cars:
		var dz: float = c.z - g.pos - g.PZ
		if dz > 0.0 and c.kind != "wrong" and (next == null or c.z < next.z):
			next = c
	if g.rules.count == "close" and next != null:
		spots = [next.to - 0.4, next.to + 0.4, -0.62, 0.0, 0.62]
	for l in spots:
		if absf(l) > 0.95:
			continue
		var cost: float = absf(l - want) * 0.7 + absf(l) * 0.2
		for c in g.cars:
			var dz: float = c.z - g.pos - g.PZ
			var t: float = dz / maxf(600.0, g.speed - c.v)
			if dz > -300.0 and t < 1.3 and t > -0.1 and (absf(c.off - l) < 0.36 or absf(c.to - l) < 0.36):
				cost += 4.0 - t * 2.4
		for c in g.cans:
			var dz: float = c.z - g.pos - g.PZ
			if dz > 0.0 and dz < 16000.0 and absf(c.off - l) < 0.2:
				cost -= 1.6
		if g.rules.count == "close" and next != null and absf(absf(next.to - l) - 0.4) < 0.02:
			cost -= 1.0
		if cost < best:
			best = cost
			pick = l
	want = pick
	var c: float = g.curve[mini(s + 4, g.curve.size() - 1)]
	var err: float = want - g.x + c * 0.02
	axis_x(signf(err) if absf(err) > 0.07 else 0.0)
	var worst := 0.0
	for i in 25:
		worst = maxf(worst, absf(g.curve[mini(s + i, g.curve.size() - 1)]))
	var vmax: float = g.VMAX * (0.8 if g.grip < 0.7 else 0.9 if worst > 3.0 else 1.0)
	hold("up", g.speed < vmax)
	hold("down", g.speed > vmax * 1.05)
