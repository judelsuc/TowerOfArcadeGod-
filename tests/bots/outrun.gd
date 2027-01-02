extends BotBase
## Reste sur la route, double par une voie libre et freine avant les virages serrés.
## Prend la bonne branche, ramasse les cœurs et les tremplins, évite l'huile, frôle si ça plaît.

const LANES := [-0.66, 0.0, 0.66]
var want := 0.0

func tick(_f: int) -> void:
	var s: int = g.my_seg()
	var d: float = g.fork[s]
	var sg := -1.0 if g.stage % 2 == 0 else 1.0
	if g.rules.fork != "free" and g.stage < g.STAGES - 1:
		sg = g.good[g.stage]
	# choix d'une voie : la première sans voiture proche, au plus près
	var best := INF
	var pick := want
	var lanes: Array = LANES.duplicate()
	if g.rules.girl == "thrill" and d == 0.0:
		for c in g.cars:
			var dz: float = c.z - g.pos - g.PZ
			if dz > 0.0 and dz < 9000.0 and c.get("kind", "") == "":
				for k in [-0.48, 0.48]:
					if absf(c.off + k) < 0.9:
						lanes.append(c.off + k)
	for l in lanes:
		var cost: float = absf(l - want) * 0.6
		for c in g.cars:
			var dz: float = c.z - g.pos - g.PZ
			if dz > -400.0 and dz < 9000.0 and absf(g.car_x(c) - (l + sg * d)) < 0.4:
				cost += 4.0 - dz / 3000.0
			elif dz > 0.0 and dz < 9000.0 and absf(absf(c.off - l) - 0.48) < 0.03 and g.rules.girl == "thrill":
				cost -= 0.8
		for it in g.items:
			var dz: float = it.z - g.pos - g.PZ
			if dz > 0.0 and dz < 12000.0 and absf(it.off - l) < (0.45 if it.k == "oil" else 0.2):
				cost += 3.0 if it.k == "oil" else -1.0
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
	if g.rules.girl == "seasick":
		# ménage sa passagère : lève le pied derrière une voiture
		for car in g.cars:
			var dz: float = car.z - g.pos - g.PZ
			if dz > 0.0 and dz < 3500.0 and absf(g.car_x(car) - g.x) < 0.45:
				vmax = minf(vmax, car.v)
	hold("up", g.speed < vmax)
	hold("down", g.speed > vmax * 1.05 or (absf(g.rel()) > 0.95 and g.speed > 7000.0))
