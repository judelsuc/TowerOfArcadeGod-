extends "res://tests/bots/_dodge.gd"
## Suit le couloir, s'aligne sur les cibles, bombarde les réservoirs, passe les portes, ramasse les colis.

func tick(f: int) -> void:
	info = "hits %d fuel %d colis %d/%d cam %d" % [g.hits, g.fuel, g.got, g.need, g.cam]
	hold("accept")
	var me: Vector2 = g.pos + Vector2(g.cam, 0)
	var still: bool = g.cam >= g.length
	var scroll := Vector2(0.0 if still else g.SCROLL, 0)
	var th: Array = []
	for i in range(-1, 9):
		var x: float = me.x + i * 32.0
		th.append([Vector2(x, g.floor_y(x) + 22), -scroll, 50.0])
		th.append([Vector2(x, g.ceil_y(x) - 22), -scroll, 50.0])
	var ahead: float = me.x + 130.0
	var want := Vector2(200, (g.floor_y(ahead) + g.ceil_y(ahead)) / 2.0)
	var near := INF
	for e in g.things:
		var box: Rect2 = g._box(e)
		var c := box.get_center()
		var d: float = c.x - me.x
		if e.k != "tank":
			th.append([c, e.v - scroll, 62.0 if e.k == "core" else 38.0])
		elif g.rules.fuel == "boom" and e.hp > 0:
			th.append([c, -scroll, 90.0])
		if d > 90 and d < near and (e.k != "rocket" or not e.go):
			near = d
			want.y = clampf(c.y, g.ceil_y(ahead) + 45, g.floor_y(ahead) - 45)
			if e.k == "core":
				want = Vector2(330, c.y - 40)
		if g.rules.gun == "vee" and e.k != "core" and absf(want.y - c.y) < 2.0:
			want.y = clampf(c.y + signf((g.floor_y(ahead) + g.ceil_y(ahead)) / 2.0 - c.y) * 60.0, g.ceil_y(ahead) + 45, g.floor_y(ahead) - 45)
		# Portée d'une bombe lâchée maintenant.
		var fall := maxf(0.0, box.position.y - me.y - 14)
		var tt := (-60.0 + sqrt(3600.0 + 1040.0 * fall)) / 520.0
		if e.k in ["tank", "turret", "rocket"] and not e.go and absf(me.x + (g.SCROLL + 70) * tt - 30 * tt * tt - c.x) < 14:
			tap("b")
	for d in g.doors:
		var dd: float = d.x - me.x
		if dd > -50.0 and dd < 330.0:
			var y: float = g.door_y(d)
			want = Vector2(180.0 if dd > 120.0 else 260.0, y)
			for k in 8:
				for s in [-1, 1]:
					th.append([Vector2(d.x, y + s * (122.0 + k * 40.0)), -scroll, 52.0])
	for q in g.parcels:
		var dd: float = q.p.x - me.x
		if dd > -20.0 and dd < 300.0:
			want.y = q.p.y
			break
	if g.rules.goal == "worm":
		want.x = maxf(want.x, g.maw + 150.0)
		th.append([Vector2(g.cam + g.maw - 50.0, me.y), Vector2.ZERO, 95.0])
	for s in g.shots:
		th.append([s.p, s.v - scroll, 28.0])
	for q in th:
		q[0] -= Vector2(g.cam, 0)
	go(best_dir(f, g.pos, 250.0, want, th, Rect2(50, 40, 470, 460), 0.9))
