extends "res://tests/bots/_dodge.gd"
## Chasse l'ennemi le plus utile (ravisseur d'abord), rattrape les humains, esquive les tirs.

func tick(f: int) -> void:
	info = "hits %d humains %d bombes %d" % [g.hits, g.humans.size(), g.bombs]
	if f % 4 != 0:
		return
	var best := {}
	var cost := INF
	for e in g.foes:
		var d: Vector2 = g.gap(g.pos, e.p)
		var c: float = d.length() - (900.0 if e.human != null and e.human.st == "held" else 0.0)
		if c < cost:
			cost = c
			best = e
	var th: Array = []
	var close := 0
	for e in g.foes:
		var d: Vector2 = g.gap(g.pos, e.p)
		if d.length() < 260:
			th.append([d, (-d.normalized() * 175.0) if e.mut else Vector2.ZERO, 60.0])
		if absf(g.sx(e.p.x) - 480) < 460:
			close += 1
	for s in g.shots:
		th.append([g.gap(g.pos, s.p), s.v, 34.0])
	var want := Vector2.ZERO
	for h in g.humans:
		if h.st == "fall" and g.gap(g.pos, Vector2(h.x, h.y)).length() < 700:
			want = g.gap(g.pos, Vector2(h.x, h.y + 40))
	if want == Vector2.ZERO and not best.is_empty():
		var d: Vector2 = g.gap(g.pos, best.p)
		want = Vector2(d.x - signf(d.x) * 230.0, d.y)
		hold("accept", absf(d.y) < 30 and absf(d.x) < 520 and signf(d.x) == g.facing)
		if signf(d.x) != g.facing and absf(d.x) < 230:
			want.x = d.x
	var y := best_dir(f - f % 6, Vector2.ZERO, 290.0, want, th, Rect2(-9999, g.TOP + 20 - g.pos.y, 19998, g.GROUND - 44 - g.TOP), 0.7).y
	axis_x(signf(want.x) if absf(want.x) > 25 else 0.0)
	axis_y(y)
	if close >= 3 and f > 300:
		tap("b")
	if g.invuln <= 0.0 and g.shots.any(func(s): return g.gap(g.pos, s.p + s.v * 0.12).length() < 42):
		tap("c")
