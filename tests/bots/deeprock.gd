extends "res://tests/topdown_bot.gd"
## Creuse vers le cristal le plus proche, tire sur ce qui approche, puis rejoint la capsule.

var way: Array = []

func tick(f: int) -> void:
	var near := Vector2.INF
	var close := 0
	for b in g.bugs:
		var d: float = b.pos.distance_to(g.pos)
		close += int(d < 150.0)
		if d < near.distance_to(g.pos) and g.sight(g.pos, b.pos):
			near = b.pos
	var far: float = near.distance_to(g.pos)
	hold("accept", far < 420.0)
	if close >= 3 and g.bombs.is_empty():
		tap("b")
	if far < (260.0 if not g.pod_here else 190.0):
		var to: Vector2 = g.pos.direction_to(near)
		steer(to if absf(g.face.angle_to(to)) > 0.45 else (-to if far < 60.0 and not g._hits(g.pos - to * 30.0, 15.0) else Vector2.ZERO))
		return
	var here: Vector2i = g.cell_at(g.pos)
	if f % 20 == 0 or way.is_empty():
		var free := func(c, _n): return g._inner(c)
		if g.hp < 55.0 and g.health:
			way = path(here, func(c): return c in g.health, free)
		elif g.got < g.target:
			way = path(here, func(c): return g.gems.has(c), free)
		else:
			way = path(here, func(c): return c == g.home, free)
	while way and (way[0] == here and g.pos.distance_to(g.center(here)) < 10.0):
		way.pop_front()
	if way.is_empty():
		steer(Vector2.ZERO)
		return
	var to: Vector2 = g.center(way[0]) - g.pos
	axis_x(to.x if absf(to.x) > 6.0 else 0.0)
	axis_y(to.y if absf(to.y) > 6.0 else 0.0)
