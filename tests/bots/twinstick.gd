extends "res://tests/bots/_dodge.gd"
## Recule devant la foule et tire à la souris sur l'ennemi le plus proche ; va au rond, aux spectateurs ou aux portails.

func tick(f: int) -> void:
	info = "hp %d/%d vague %d rond %.0f sauvés %d ennemis %d" % [g.hp, g.max_hp, g.wave, g.held, g.saved, g.foes.size() + g.queue.size()]
	var gun: String = g.rules.gun
	var th: Array = []
	var near := {}
	for e in g.foes:
		var r: float = g.KINDS[e.kind][2]
		var room := 50.0 if g.rules.foes != "boom" else 70.0
		if gun in ["pump", "gates"]:
			room = 30.0
		th.append([e.p, (g.pos - e.p).normalized() * g.KINDS[e.kind][0], r + room])
		if near.is_empty() or e.p.distance_to(g.pos) < near.p.distance_to(g.pos):
			near = e
	for s in g.shots:
		th.append([s.p, s.v, 26.0])
	for q in g.tomatoes:
		th.append([q.p, Vector2.ZERO, 50.0])
	for b in g.barrels:
		if b.off <= 0.0 and not near.is_empty() and near.p.distance_to(b.p) < 110.0:
			th.append([b.p, Vector2.ZERO, 90.0])
	if g.rules.stage == "arm":
		var u: Vector2 = g.arm()
		for s in [-1, 1]:
			for k in 6:
				var q: Vector2 = u * s * (20.0 + k * 38.0)
				th.append([g.MID + q, q.orthogonal() * -0.55, 34.0])
	var want := Vector2(480, 285) if g.rules.stage != "arm" else Vector2(480, 440)
	if g.rules.goal == "king":
		want = g.ring
	for q in g.fans:
		if q.p.distance_to(g.pos) < want.distance_to(g.pos) or want == g.MID:
			want = q.p
	if gun == "gates" and not g.foes.is_empty():
		# Le portail qui a le plus d'ennemis autour, sans aller trop loin.
		var best := INF
		for q in g.gates:
			var n: int = g.foes.filter(func(e): return e.p.distance_to(q.p) < 165.0).size()
			var c: float = q.p.distance_to(g.pos) - n * 130.0
			if c < best and q.t > 0.2:
				best = c
				want = q.p
				if n == 0 and q.p.distance_to(g.pos) < 110.0:
					want = q.p + (g.pos - q.p).normalized() * 90.0  # attend qu'ils approchent
	for i in g.items:
		if i.p.distance_to(g.pos) < 260.0 and g.rules.goal != "king":
			want = i.p
	go(best_dir(f, g.pos, 230.0, want, th, g.ARENA.grow(-14), 0.9))
	if near.is_empty() or gun == "gates":
		if mouse_down:
			button(false)
		hold("accept", false)
		return
	if f % 6 == 0:
		move_mouse(at(near.p))
		if not mouse_down:
			button(true)
	hold("accept", near.p.distance_to(g.pos) < 120.0)
