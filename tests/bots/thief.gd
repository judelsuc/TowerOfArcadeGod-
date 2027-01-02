extends "res://tests/topdown_bot.gd"
## Va au trésor le plus proche en contournant les lampes ; s'écarte et attend quand un garde arrive.

var route: Array = []
var danger := {}
var frozen := 0
var bored := 0        # images sans avancer : au bout d'un moment, il prend plus de risques
var had := 0

func tick(f: int) -> void:
	var me: Vector2i = g.cell_at(g.pos)
	var chased: bool = g.guards.any(func(q): return q.mode == "chase")
	bored = (bored + 1) % 1700
	if g.stolen != had:
		had = g.stolen
		bored = 0
	if f % 6 == 0:
		_mark()
		route = _plan(me, chased)
	while route and g.pos.distance_to(g.center(route[0])) < 12.0:
		route.pop_front()
	var near: float = 999.0
	for q in g.guards:
		if not q.cam:
			near = minf(near, q.pos.distance_to(g.pos))
	var awake: float = 999.0
	for q in g.guards:
		if not q.cam and not q.asleep:
			awake = minf(awake, q.pos.distance_to(g.pos))
	match g.rules.gadget:
		"cape", "coin":
			if g.gadget_wait <= 0.0 and (chased or danger.has(me) or near < (110.0 if g.rules.gadget == "cape" else 230.0)) and f % 10 == 0:
				tap("c")
		_:
			var ear: float = 300.0 if g.rules.guards == "dogs" else 260.0
			hold("c", near < ear and near > (0.0 if g.rules.guards in ["dogs", "sleepers"] else 120.0) and not chased and (not danger.has(me) or g.rules.guards in ["dogs", "sleepers"]))
	# Le carton : ne plus bouger tant qu'un garde regarde par ici.
	if g.rules.gadget == "box" and (awake < 130.0 and frozen < 900 or awake < 330.0 and (chased or danger.has(me)) and frozen < (420 if bored < 700 else 150)):
		frozen += 1
		steer(Vector2.ZERO)
		return
	frozen = maxi(0, frozen - 2)
	if route:
		var to: Vector2 = g.center(route[0]) - g.pos
		axis_x(to.x if absf(to.x) > 5.0 else 0.0)
		axis_y(to.y if absf(to.y) > 5.0 else 0.0)
	else:
		steer(Vector2.ZERO)

func _mark() -> void:
	danger = {}
	for q in g.guards:
		# Une caméra ne fait qu'appeler : on finit par passer vite devant.
		if q.cam and bored > 260:
			continue
		var c: Vector2i = g.cell_at(q.pos)
		var around: float = (62.0 if bored < 420 else 44.0) if q.asleep else 50.0 if q.cam else (130.0 if bored < 700 else 95.0) if g.rules.guards == "dogs" else 100.0
		for y in range(-6, 7):
			for x in range(-6, 7):
				var n := c + Vector2i(x, y)
				var d: Vector2 = g.center(n) - q.pos
				if g.solid(n) or d.length() > (310.0 if bored < 560 else 190.0 if bored < 1100 else 120.0):
					continue
				if (d.length() < around or (absf(angle_difference(q.a, d.angle())) < (0.62 if q.cam else 0.8) and not q.asleep and g.rules.guards != "dogs")) and g.sight(q.pos, g.center(n)):
					danger[n] = true

func _plan(me: Vector2i, chased: bool) -> Array:
	var free := func(c, _n): return not g.solid(c)
	# Loin d'ici, les gardes auront bougé avant qu'on arrive.
	var safe := func(c, n): return not g.solid(c) and (n > 13 or not danger.has(c))
	if danger.has(me) and not chased:
		return path(me, func(c): return not danger.has(c), free)
	var goals := {}
	if g.stolen >= g.target:
		goals[g.home] = true
	else:
		for l in g.loot:
			if g.wanted(l):
				goals[l.cell] = true
	var p := path(me, func(c): return goals.has(c), func(c, n): return safe.call(c, n) and not g.creaks.has(c))
	if p.is_empty():
		p = path(me, func(c): return goals.has(c), safe)
	if p.is_empty() and chased:
		# Repéré et le chemin est coupé : on le sème, sans jamais lui passer dans les pattes.
		var apart := func(c, d): return g.guards.all(func(q): return q.cam or q.asleep or g.center(c).distance_to(q.pos) > d)
		p = path(me, func(c): return not danger.has(c) and apart.call(c, 330.0), func(c, _n): return not g.solid(c) and apart.call(c, 75.0))
	if p.is_empty() and chased:
		p = path(me, func(c): return goals.has(c), free)
	return p
