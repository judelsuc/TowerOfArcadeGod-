extends "res://tests/bots/_dodge.gd"
## Suit le couloir, s'aligne sur les cibles, bombarde les réservoirs.

func tick(f: int) -> void:
	info = "hits %d fuel %d" % [g.hits, g.fuel]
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
		if d > 90 and d < near and (e.k != "rocket" or not e.go):
			near = d
			want.y = clampf(c.y, g.ceil_y(ahead) + 45, g.floor_y(ahead) - 45)
			if e.k == "core":
				want = Vector2(330, c.y - 40)
		# Portée d'une bombe lâchée maintenant.
		var fall := maxf(0.0, box.position.y - me.y - 14)
		var tt := (-60.0 + sqrt(3600.0 + 1040.0 * fall)) / 520.0
		if e.k in ["tank", "turret", "rocket"] and not e.go and absf(me.x + (g.SCROLL + 70) * tt - 30 * tt * tt - c.x) < 14:
			tap("b")
	for s in g.shots:
		th.append([s.p, s.v - scroll, 28.0])
	for q in th:
		q[0] -= Vector2(g.cam, 0)
	go(best_dir(f, g.pos, 250.0, want, th, Rect2(50, 40, 470, 460), 0.9))
