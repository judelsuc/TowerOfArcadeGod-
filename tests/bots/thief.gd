extends "res://tests/topdown_bot.gd"
## Va au trésor le plus proche en contournant les lampes ; s'écarte et attend quand un garde arrive.

var route: Array = []
var danger := {}

func tick(f: int) -> void:
	var me: Vector2i = g.cell_at(g.pos)
	var chased: bool = g.guards.any(func(q): return q.mode == "chase")
	if f % 6 == 0:
		_mark()
		route = _plan(me, chased)
	while route and g.pos.distance_to(g.center(route[0])) < 12.0:
		route.pop_front()
	var near: float = 999.0
	for q in g.guards:
		near = minf(near, q.pos.distance_to(g.pos))
	hold("c", near < 260.0 and near > 120.0 and not chased and not danger.has(me))
	if route:
		var to: Vector2 = g.center(route[0]) - g.pos
		axis_x(to.x if absf(to.x) > 5.0 else 0.0)
		axis_y(to.y if absf(to.y) > 5.0 else 0.0)
	else:
		steer(Vector2.ZERO)

func _mark() -> void:
	danger = {}
	for q in g.guards:
		var c: Vector2i = g.cell_at(q.pos)
		for y in range(-6, 7):
			for x in range(-6, 7):
				var n := c + Vector2i(x, y)
				var d: Vector2 = g.center(n) - q.pos
				if g.solid(n) or d.length() > 310.0:
					continue
				if (d.length() < 100.0 or absf(angle_difference(q.a, d.angle())) < 0.8) and g.sight(q.pos, g.center(n)):
					danger[n] = true

func _plan(me: Vector2i, chased: bool) -> Array:
	var free := func(c, _n): return not g.solid(c)
	var safe := func(c, _n): return not g.solid(c) and not danger.has(c)
	if danger.has(me) and not chased:
		return path(me, func(c): return not danger.has(c), free)
	var goals := {}
	if g.stolen >= g.target:
		goals[g.home] = true
	else:
		for l in g.loot:
			goals[l.cell] = true
	var p := path(me, func(c): return goals.has(c), safe)
	if p.is_empty() and chased:
		p = path(me, func(c): return goals.has(c), free)
	return p
