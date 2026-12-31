extends "res://tests/bots/_dodge.gd"
## Tire en continu, saute cratères, mines et rochers trop proches, s'écarte des bombes.

func tick(_f: int) -> void:
	info = "hits %d" % g.hits
	hold("accept")
	for it in g.items:
		var d: float = it.x - g.bx()
		if d < 0.0:
			continue
		var lead: float = 62.0 + it.w * 0.35
		if g.ground and d < lead:
			tap("jump")
		break
	# Rejoint l'endroit le plus proche où aucune bombe ne va tomber.
	var lands: Array = []
	for b in g.bombs:
		var tt: float = (-b.v.y + sqrt(b.v.y * b.v.y + 240.0 * maxf(0.0, g.y - 20 - b.p.y))) / 120.0
		if tt < 1.6:
			lands.append(b.p.x + b.v.x * tt)
	var best := INF
	var want: float = 230.0
	for x in range(120, 440, 20):
		var c: float = absf(x - g.sx) + absf(x - 230) * 0.1
		for l in lands:
			c += maxf(0.0, 55.0 - absf(l - x)) * 20.0
		if c < best:
			best = c
			want = x
	axis_x(signf(want - g.sx) if absf(want - g.sx) > 8 else 0.0)
