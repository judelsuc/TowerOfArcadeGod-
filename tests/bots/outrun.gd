extends BotBase
## Reste sur la route, double par une voie libre et freine avant les virages serrés.

const LANES := [-0.66, 0.0, 0.66]
var want := 0.0

func tick(_f: int) -> void:
	var s: int = g.my_seg()
	var d: float = g.fork[s]
	var sg := -1.0 if g.stage % 2 == 0 else 1.0
	# choix d'une voie : la première sans voiture proche, au plus près
	var best := INF
	var pick := want
	for l in LANES:
		var cost: float = absf(l - want) * 0.6
		for c in g.cars:
			var dz: float = c.z - g.pos - g.PZ
			if dz > -400.0 and dz < 9000.0 and absf(g.car_x(c) - (l + sg * d)) < 0.4:
				cost += 4.0 - dz / 3000.0
		if cost < best:
			best = cost
			pick = l
	want = pick
	var c: float = g.curve[mini(s + 4, g.curve.size() - 1)]
	var err: float = want + sg * d - g.x + c * 0.02
	axis_x(signf(err) if absf(err) > 0.07 else 0.0)
	var worst := 0.0
	for i in 25:
		worst = maxf(worst, absf(g.curve[mini(s + i, g.curve.size() - 1)]))
	var vmax: float = g.VMAX * (1.0 if worst < 3.0 else 0.92 if worst < 4.0 else 0.82)
	hold("up", g.speed < vmax)
	hold("down", g.speed > vmax * 1.05 or (absf(g.rel()) > 0.95 and g.speed > 7000.0))
