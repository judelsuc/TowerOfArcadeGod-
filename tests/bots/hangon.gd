extends BotBase
## Reste au milieu, double par la voie libre, freine avant les virages serrés.

var want := 0.0

func tick(_f: int) -> void:
	var s: int = g.my_seg()
	var best := INF
	var pick := want
	for l in [-0.6, -0.3, 0.0, 0.3, 0.6]:
		var cost: float = absf(l - want) * 0.6 + absf(l) * 0.2
		for c in g.cars:
			var dz: float = c.z - g.pos - g.PZ
			if dz > -300.0 and dz < 8000.0 and c.now < g.speed + 500.0 and absf(c.off - l) < 0.28:
				cost += 4.0 - dz / 3000.0
		if cost < best:
			best = cost
			pick = l
	want = pick
	var err: float = want - g.x + g.curve[mini(s + 4, g.curve.size() - 1)] * 0.02
	axis_x(signf(err) if absf(err) > 0.06 else 0.0)
	var worst := 0.0
	for i in 30:
		worst = maxf(worst, absf(g.curve[mini(s + i, g.curve.size() - 1)]))
	var vmax: float = g.VMAX * clampf(1.25 - worst * 0.075, 0.6, 1.0)
	hold("up", g.speed < vmax)
	hold("down", g.speed > vmax * 1.04)
