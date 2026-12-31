extends BotBase
## Roule vite, se glisse dans la voie libre de la prochaine voiture, lève le pied dans les virages.

var want := 0.0

func tick(_f: int) -> void:
	var s: int = g.my_seg()
	var best := INF
	var pick := want
	for l in [-0.62, -0.3, 0.0, 0.3, 0.62]:
		var cost: float = absf(l - want) * 0.7 + absf(l) * 0.2
		for c in g.cars:
			var dz: float = c.z - g.pos - g.PZ
			if dz > -300.0 and dz < 7000.0 and absf(c.off - l) < 0.36:
				cost += 4.0 - dz / 2500.0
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
