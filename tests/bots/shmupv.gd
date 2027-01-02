extends "res://tests/bots/_dodge.gd"
## Se place sous les avions, esquive, et fait un looping quand un choc est inévitable. Va chercher l'essence, fuit la foudre annoncée.

func tick(f: int) -> void:
	var th: Array = []
	var want := Vector2(480, 430)
	var near := -INF
	var panic := false
	for e in g.foes:
		if e.t < 0.0:
			if e.kind == 4:
				th.append([Vector2(e.x, 500), Vector2(0, -60), 45.0])
			continue
		var v: Vector2 = (g._path(e, e.t + 0.1) - e.p) * 10.0 if e.kind < 5 else e.v
		th.append([e.p, v, 62.0 if e.kind == 3 else 42.0])
		panic = panic or (e.p + v * 0.15).distance_to(g.ship) < 55.0
		if e.p.y < g.ship.y - 60 and (e.p.y > near or e.kind == 6):
			near = e.p.y if e.kind != 6 else INF
			want.x = e.p.x + v.x * 0.4
			if g.rules.gun == "fan":
				want.y = clampf(e.p.y + 210.0, 200, 440)
	if not g.ship_boss.is_empty() and near < 200.0:
		for i in 4:
			if g.ship_boss.hp[i] > 0:
				want.x = g.ship_boss.p.x + g.TURRETS[i].x
				want.y = 330.0 if g.rules.gun == "fan" else 430.0
				break
	for s in g.shots:
		th.append([s.p, s.v, 24.0])
		panic = panic or (s.p + s.v * 0.1).distance_to(g.ship) < 45.0
	if not g.bolt.is_empty() and g.bolt.t > 0.0:
		for y in [-60.0, 0.0, 60.0]:
			th.append([Vector2(g.bolt.x, g.ship.y + y), Vector2.ZERO, 62.0])
		panic = panic or g.bolt.t < 0.12 and absf(g.bolt.x - g.ship.x) < 50.0
	for p in g.pows:
		want = Vector2(p.x, maxf(p.y, 150))
	for c in g.cans:
		want = Vector2(c.x, clampf(c.y, 200, 480))
		break
	if panic and g.invuln <= 0.0 and g.loop_t <= 0.0:
		tap("b")
	go(best_dir(f, g.ship, 280.0, want, th, Rect2(30, 90, 900, 415)))
	hold("accept")
	info = "hits %d loops %d" % [g.hits, g.loops]
