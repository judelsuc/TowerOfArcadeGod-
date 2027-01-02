extends BotBase
## Cherche le plus court chemin de case en case vers le prochain joyau (ou la base) et le suit prudemment.
## Évite les boules en patrouille et son propre fantôme, saute ou freine selon la toupie.

var route: Array = []

func _next(q: Vector2i) -> Array:
	var out: Array = []
	var h: Array = g.cells[q].h
	for e in [[Vector2i(1, 0), 1, 2, 0, 3], [Vector2i(-1, 0), 0, 3, 1, 2], [Vector2i(0, 1), 3, 2, 0, 1], [Vector2i(0, -1), 0, 1, 3, 2]]:
		var n: Variant = g.cells.get(q + e[0])
		if n != null and n.h[e[3]] - h[e[1]] < 0.3 and n.h[e[4]] - h[e[2]] < 0.3 and h[e[1]] - n.h[e[3]] < 2.0:
			out.append(q + e[0])
	return out

func _cost(q: Vector2i) -> float:
	var c := 1.0
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if not g.cells.has(q + d):
			c += 0.6
	for p in g.props:
		if Vector2i(p.p.floor()) == q:
			c += 20.0
	for b in g.balls:
		if b.p.distance_to(Vector2(q) + Vector2(0.5, 0.5)) < 1.3:
			c += 3.0
	return c

func _plan() -> void:
	var start := Vector2i(g.me.p.floor())
	if not g.cells.has(start):
		return
	var dist := {start: 0.0}
	var from := {}
	var open: Array = [start]
	var goals := {}
	for j in g.jewels:
		if not j.got and g.wanted(j):
			goals[Vector2i(j.p.floor())] = true
	if g.heading_home():
		goals[Vector2i(g.base.floor())] = true
	while open.size() > 0:
		var bi := 0
		for i in open.size():
			if dist[open[i]] < dist[open[bi]]:
				bi = i
		var q: Vector2i = open[bi]
		open.remove_at(bi)
		if goals.has(q):
			route = [q]
			while from.has(q):
				q = from[q]
				route.push_front(q)
			return
		for n in _next(q):
			var d: float = dist[q] + _cost(n)
			if not dist.has(n) or d < dist[n]:
				dist[n] = d
				from[n] = q
				if not n in open:
					open.append(n)

func tick(f: int) -> void:
	if g.dead > 0.0 or g.finished:
		axis_x(0)
		axis_y(0)
		return
	if f % 12 == 0 and not g.me.air:
		_plan()
	if route.is_empty():
		return
	var p: Vector2 = g.me.p
	var to := Vector2(route[-1]) + Vector2(0.5, 0.5)
	for i in route.size():
		if i > 0 and (p.distance_to(Vector2(route[i]) + Vector2(0.5, 0.5)) > 0.55 or i == route.size() - 1):
			to = Vector2(route[i]) + Vector2(0.5, 0.5)
			break
	for j in g.jewels:
		if not j.got and g.wanted(j) and j.p.distance_to(p) < 1.6 and absf(j.z - g.me.z) < 0.7:
			to = j.p
	var want: Vector2 = (to - p).normalized() * (4.2 if g.rules.land != "ice" else 3.2)
	# s'écarte de ce qui barre la route
	var threats: Array = g.balls.map(func(b: Dictionary) -> Vector2: return b.p)
	if g.rules.foe == "ghost" and g.path.size() > 100:
		threats.append(g.path[mini(12, g.path.size() - 1)][1])
	for t in threats:
		var d: Vector2 = p - t
		if d.length() < 1.5 and d.length() > 0.01 and g.time > 3.5:
			want += d.normalized() * 3.0 * (1.5 - d.length())
	var e: Vector2 = want - g.me.v
	var s := Vector2(e.x - e.y, e.x + e.y)
	axis_x(signf(s.x) if absf(s.x) > 0.7 else 0.0)
	axis_y(signf(s.y) if absf(s.y) > 0.7 else 0.0)
	match g.rules.top:
		"turbo":
			hold("accept", s.length() > 4.5)
		"crazy":
			hold("accept", g.me.v.length() > 4.8 or g.me.v.dot(want) < 0.0 and g.me.v.length() > 1.5)
		"jump":
			for t in threats:
				if p.distance_to(t) < 1.2 and g.cells.has(Vector2i((p + g.me.v * 0.6).floor())):
					tap("accept")
