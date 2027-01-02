extends "res://tests/bots/_dodge.gd"
## Reste sous une cible et esquive tirs, piqués, rayon, mines et météorites. En miroir, surveille aussi le second vaisseau.

var _last := {}    ## position des cibles à l'image d'avant

var _hole_x := 480.0

## D'où tirer pour que le trou noir courbe le tir vers une cible : on regarde où passent les tirs, et on prend la place utile la plus proche.
func bend() -> float:
	var best := INF
	var pick := 480.0
	var v0: float = {"pierce": -900.0, "boomerang": -790.0}.get(g.rules.gun, -680.0)
	for i in 31:
		var from := 30.0 + i * 30.0
		var b := {"p": Vector2(from, g.SHIP_Y - 18), "v": Vector2(0, v0)}
		var miss := INF
		for k in 50:
			g._pull(b, 1.0 / 60.0)
			b.p += b.v / 60.0
			if b.p.y < 30.0 or b.p.y > 540.0:
				break
			for e in g.foes:
				if e.state != "wait" and e.p.y > 20.0:
					miss = minf(miss, (b.p as Vector2).distance_to(e.p + e.v * (k / 60.0) * float(e.state == "dive")))
		var at: float = from if g.rules.crew != "mirror" or absf(from - g.x) < absf(960.0 - from - g.x) else 960.0 - from
		var d: float = maxf(0.0, miss - 15.0) * 3.0 + absf(at - g.x) * 0.1
		if d < best:
			best = d
			pick = at
	return pick

func tick(f: int) -> void:
	var pos := Vector2(g.x, g.SHIP_Y)
	var th: Array = []
	var want := pos
	var best := INF
	var mirror: bool = g.rules.crew == "mirror"
	for e in g.foes:
		if e.state == "wait":
			continue
		if e.state == "dive":
			th.append([e.p, e.v, 42.0 if not g.dual else 66.0])
			if e.beam > 0.0:
				for y in [380.0, 440.0, 496.0]:
					th.append([Vector2(e.p.x, y), Vector2.ZERO, 75.0])
		if e.p.y < 0:
			continue
		var tx: float = e.p.x + (e.v.x * 0.4 if e.state == "dive" else 0.0)
		if e.state == "slot" and g.rules.form != "grid":
			tx += (e.p.x - _last.get(e.i, e.p.x)) * 24.0  # où sera-t-il quand le tir arrivera ?
		for sx: float in ([tx, 960.0 - tx] if mirror else [tx]):
			var d: float = absf(sx - g.x) - e.p.y * (0.3 if g.rules.form != "march" else 1.5)
			if d < best:
				best = d
				want.x = sx
	if g.rules.field == "hole" and best < INF and f % 6 == 0:
		_hole_x = bend()
	if g.rules.field == "hole" and best < INF:
		want.x = _hole_x
	for e in g.foes:
		_last[e.i] = e.p.x
	for s in g.shots:
		th.append([s.p, s.v, 28.0 if not g.dual else 46.0])
	for q in g.junk:
		th.append([q.p, q.v, q.r + 20.0])
	if mirror:
		for i in th.size():
			th.append([Vector2(960.0 - th[i][0].x, th[i][0].y), Vector2(-th[i][1].x, th[i][1].y), th[i][2]])
	var d := best_dir(f, pos, 320.0, want, th, Rect2(30, 496, 900, 0), 0.7)
	axis_x(d.x if d.x != 0 else 0.0)
	hold("accept")
	info = "hits %d dual %s" % [g.hits, g.dual]
