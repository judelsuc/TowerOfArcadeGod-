extends "res://tests/bots/_dodge.gd"
## Se place sous les avions, esquive, et fait un looping quand un choc est inévitable.

func tick(f: int) -> void:
	var th: Array = []
	var want := Vector2(480, 430)
	var near := -INF
	var panic := false
	for e in g.foes:
		if e.t < 0.0:
			continue
		var v: Vector2 = (g._path(e, e.t + 0.1) - e.p) * 10.0
		th.append([e.p, v, 62.0 if e.kind == 3 else 42.0])
		panic = panic or (e.p + v * 0.15).distance_to(g.ship) < 55.0
		if e.p.y < g.ship.y - 60 and e.p.y > near:
			near = e.p.y
			want.x = e.p.x + v.x * 0.4
	for s in g.shots:
		th.append([s.p, s.v, 24.0])
		panic = panic or (s.p + s.v * 0.1).distance_to(g.ship) < 45.0
	for p in g.pows:
		want = Vector2(p.x, maxf(p.y, 150))
	if panic and g.invuln <= 0.0:
		tap("b")
	go(best_dir(f, g.ship, 280.0, want, th, Rect2(30, 90, 900, 415)))
	hold("accept")
	info = "hits %d loops %d" % [g.hits, g.loops]
