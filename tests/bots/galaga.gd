extends "res://tests/bots/_dodge.gd"
## Reste sous une cible et esquive tirs, piqués et rayon.

func tick(f: int) -> void:
	var pos := Vector2(g.x, g.SHIP_Y)
	var th: Array = []
	var want := pos
	var best := INF
	for e in g.foes:
		if e.state == "dive":
			th.append([e.p, e.v, 42.0 if not g.dual else 66.0])
			if e.beam > 0.0:
				for y in [380.0, 440.0, 496.0]:
					th.append([Vector2(e.p.x, y), Vector2.ZERO, 75.0])
		if e.p.y < 0:
			continue
		var tx: float = e.p.x + (e.v.x * 0.4 if e.state == "dive" else 0.0)
		var d: float = absf(tx - g.x) - e.p.y * 0.3
		if d < best:
			best = d
			want.x = tx
	for s in g.shots:
		th.append([s.p, s.v, 28.0 if not g.dual else 46.0])
	var d := best_dir(f, pos, 320.0, want, th, Rect2(30, 496, 900, 0), 0.7)
	axis_x(d.x if d.x != 0 else 0.0)
	hold("accept")
	info = "hits %d dual %s" % [g.hits, g.dual]
