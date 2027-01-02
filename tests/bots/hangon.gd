extends BotBase
## Reste au milieu, double par la voie libre, freine avant les virages serrés.
## Lève le pied plus tôt sans freins, évite le gravier, garde son turbo pour les lignes droites.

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
		if g.rules.land == "gravel":
			for i in range(0, 40, 8):
				var k: float = g.curve[mini(s + i, g.curve.size() - 1)]
				if absf(k) > 1.6 and l * -signf(k) > 0.05:
					cost += 1.6 * (l * -signf(k) + 0.3)
		if cost < best:
			best = cost
			pick = l
	want = pick
	var err: float = want - g.x + g.curve[mini(s + 4, g.curve.size() - 1)] * 0.02
	axis_x(signf(err) if absf(err) > 0.06 else 0.0)
	var worst := 0.0
	var look := 30
	if g.rules.bike == "brakeless":
		look = 75
	elif g.rules.bike == "hot":
		look = 45
	for i in look:
		worst = maxf(worst, absf(g.curve[mini(s + i, g.curve.size() - 1)]))
	var vmax: float = g.VMAX * clampf((1.25 if g.rules.land != "rain" else 1.13) - worst * 0.075, 0.5, 1.0)
	hold("up", g.speed < vmax)
	hold("down", g.speed > vmax * 1.04 and g.heat < 0.85)
	if g.rules.bike == "knee" and g.charge > 0.6 and worst < 1.5:
		tap("accept")
