extends "res://tests/bots/_dodge.gd"
## Chasse l'ennemi le plus utile (ravisseur d'abord), rattrape les humains, fait le taxi, esquive les tirs et la lave.

func tick(f: int) -> void:
	info = "hits %d humains %d bombes %d reste %d dôme %d mère %s %s" % [g.hits, g.humans.size(), g.bombs, g.foes.size() + g.to_spawn, g.brought, g.mother.get("hp"), g.gap(g.pos, g.mother.get("p", g.pos))]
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
	if not g.mother.is_empty() and cost > 210.0:
		best = g.mother
	if not g.mother.is_empty() and absf(g.dx(g.pos.x, g.mother.p.x)) < 200.0:
		th.append([g.gap(g.pos, g.mother.p), Vector2.ZERO, 120.0])
	for v in g.vents:
		if v.t > 2.6 and absf(g.dx(g.pos.x, v.x)) < 130.0:
			th.append([Vector2(g.dx(g.pos.x, v.x), maxf(0.0, 250.0 - g.pos.y)), Vector2.ZERO, 70.0])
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
	var d := INF
	if g.rules.goal == "taxi" and want == Vector2.ZERO:
		var full: int = g.humans.filter(func(h): return h.st == "safe").size()
		for h in g.humans:
			if h.st == "walk" and absf(g.dx(h.x, g.DOME)) > 130.0 and absf(g.dx(g.pos.x, h.x)) < d:
				d = absf(g.dx(g.pos.x, h.x))
				want = Vector2(g.dx(g.pos.x, h.x), 420.0 - g.pos.y if d < 300.0 else 0.0)
		if full >= 2 or g.brought + full >= 8 or want == Vector2.ZERO:
			var x: float = g.dx(g.pos.x, g.DOME)
			want = Vector2(x, 400.0 - g.pos.y if absf(x) < 400.0 else 0.0)
		if not best.is_empty():
			var q: Vector2 = g.gap(g.pos, best.p)
			hold("accept", absf(q.y) < 40 and absf(q.x) < 520 and signf(q.x) == g.facing)
	if want == Vector2.ZERO and not best.is_empty():
		var d2: Vector2 = g.gap(g.pos, best.p)
		want = aim(d2, 130.0 if best == g.mother else 0.0)
	var y := best_dir(f - f % 6, Vector2.ZERO, 290.0, want, th, Rect2(-9999, g.TOP + 20 - g.pos.y, 19998, g.GROUND - 44 - g.TOP), 0.7).y
	axis_x(signf(want.x) if absf(want.x) > 25 else 0.0)
	axis_y(y)
	if (close >= 3 or not g.mother.is_empty() and close >= 2 and absf(g.dx(g.pos.x, g.mother.p.x)) < 450.0) and f > 300:
		tap("b")
	if g.invuln <= 0.0 and g.rules.goal != "taxi" and g.shots.any(func(s): return g.gap(g.pos, s.p + s.v * 0.12).length() < 42):
		tap("c")

## Se place à bonne distance de tir et tire quand la cible est dans l'axe.
func aim(d: Vector2, more: float) -> Vector2:
	var far: float = {"wave": 190.0, "homing": 280.0}.get(g.rules.gun, 230.0) + more
	var tall: float = {"wave": 70.0, "homing": 190.0}.get(g.rules.gun, 30.0)
	var reach: float = {"wave": 330.0}.get(g.rules.gun, 520.0) + more * 0.4
	hold("accept", absf(d.y) < tall and absf(d.x) < reach and (signf(d.x) == g.facing or g.rules.gun == "both"))
	if signf(d.x) != g.facing and absf(d.x) < far and g.rules.gun != "both":
		return d
	return Vector2(d.x - signf(d.x) * far, d.y)
