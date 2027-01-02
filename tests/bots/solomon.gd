extends BotBase
## Cherche le trajet le moins cher (marcher, monter d'un bloc, créer, casser) jusqu'à la clé puis la porte, et refait son plan à chaque pas.

var plan := {}
var wait := 0
var centering := false
var climbing := false
var stuck := 0
var old := Vector2.ZERO

func _solid(c: Vector2i) -> bool:
	return g.cell(c) != g.EMPTY

func _fall(c: Vector2i) -> Vector2i:
	while not _solid(c + Vector2i.DOWN):
		c.y += 1
	return c

## Une case posée au sol brûlant ne se traverse pas.
func _hot(c: Vector2i) -> bool:
	return g.lava.has(c.x) and c.y == g.ROWS - 2

func _peril(c: Vector2i) -> float:
	var s := 400.0 if _hot(c) else 0.0
	for q in g.shots:
		var dx: float = c.x - q.pos.x / g.CELL + 0.5
		if g.cell_of(q.pos).y == c.y and dx * q.dir > -0.6 and absf(dx) < 3.5:
			s += 14.0
	for e in g.enemies:
		var d: Vector2 = Vector2(g.cell_of(e.pos) - c).abs()
		if d.y <= 1.0 and d.x <= 2.0:
			s += 14.0
	return s

## Actions depuis une case posée : [direction, action, case d'arrivée, coût].
func _options(c: Vector2i) -> Array:
	var out := []
	var up := Vector2i.UP
	for d in [Vector2i.LEFT, Vector2i.RIGHT]:
		var n: Vector2i = c + d
		var head: bool = not _solid(c + up) and not _solid(n + up)
		var no_cast: bool = n == g.door or (n == g.key and not g.has_key)
		if not _solid(n):
			out.append([d, "walk", _fall(n), 1.0])
			if head and not no_cast:
				out.append([d, "build", n + up, 4.0])
			if not _solid(n + Vector2i.DOWN) and n + Vector2i.DOWN != g.door and (n + Vector2i.DOWN != g.key or g.has_key):
				out.append([d, "bridge", n, 3.0])
		else:
			if head:
				out.append([d, "climb", n + up, 2.0])
			if g.cell(n) == g.ORANGE:
				out.append([d, "break", _fall(n), 3.0])
	if g.cell(c + up) == g.ORANGE:
		out.append([Vector2i.ZERO, "head", c, 3.0])
	return out

func _search(from: Vector2i, goal: Vector2i) -> Array:
	var cost := {from: 0.0}
	var first := {}
	var todo := [from]
	while todo:
		var best := 0
		for i in todo.size():
			if cost[todo[i]] < cost[todo[best]]:
				best = i
		var c: Vector2i = todo.pop_at(best)
		if c == goal or (c.x == goal.x and c.y == goal.y + 1 and not _solid(goal)):
			if c == from:
				return [Vector2i.ZERO, "jump"]
			return first[c]
		for o in _options(c):
			var k: float = cost[c] + o[3] + _peril(o[2])
			# Un but survolé pendant une chute compte aussi.
			if k < cost.get(o[2], INF):
				cost[o[2]] = k
				first[o[2]] = o if c == from else first[c]
				if not o[2] in todo:
					todo.append(o[2])
	return []

func tick(_f: int) -> void:
	if wait > 0:
		wait -= 1
		return
	hold("down", false)
	var c: Vector2i = g.here()
	if not g.on_ground:
		if not climbing:
			# Tomber droit dans la colonne.
			var gap: float = (c.x + 0.5) * g.CELL - g.feet.x
			axis_x(gap if absf(gap) > 3.0 else 0.0)
		return
	climbing = false
	# Un ennemi arrive sur la même ligne : poser un bloc entre nous.
	for e in g.enemies:
		if e.kind == "hunter" and e.pos.distance_to(g.feet - Vector2(0, 20)) < 88 and absf(e.pos.y - g.feet.y + 20) < 46:
			var way: int = int(signf(e.pos.x - g.feet.x)) if absf(e.pos.x - g.feet.x) > 4 else g.face
			axis_x(0 if g.face == way else way)
			if g.face == way:
				tap("accept")
				wait = 3
			return
	for e in g.enemies + g.shots:
		if e.get("kind", "") == "hunter":
			continue
		var gap: float = e.pos.x - g.feet.x
		if absf(e.pos.y - g.feet.y + 24) < 40 and absf(gap) < 130 and signf(gap) == e.dir * -1.0:
			var side := int(signf(gap))
			var n := c + Vector2i(side, 0)
			if not _solid(n) and absf(gap) > (66 if g.face == side else 92) and (g.rules.wand != "mana" or g.mana > 0) and n != g.door and (n != g.key or g.has_key):
				if g.face == side:
					axis_x(0)
					tap("accept")
					wait = 3
				else:
					axis_x(side)
				return
			if not _solid(n):
				axis_x(-side)
				return
	if not _solid(c + Vector2i.DOWN):
		# Pieds au bord du vide : finir le pas commencé.
		axis_x(g.face)
		return
	var goal: Vector2i = g.door if g.has_key else g.key
	if g.rules.goal == "hour" and g.time_left < 30.0 and not g.gems.is_empty():
		for m: Vector2i in g.gems:
			if not goal in g.gems or Vector2(m - c).length() < Vector2(goal - c).length():
				goal = m
	var o := _search(c, goal)
	if o.is_empty():
		axis_x(0)
		return
	if o[1] in ["climb", "walk", "jump"] and _peril(o[2] if o.size() > 2 else c + Vector2i.UP) > 0.0 and _peril(c) == 0.0 and stuck < 150:
		stuck += 1
		axis_x(0)
		return
	stuck = maxi(0, stuck - 1)
	var mid: float = (c.x + 0.5) * g.CELL
	var off: float = g.feet.x - mid
	# Se recentrer franchement avant d'agir, sans hésiter autour du seuil.
	if o[1] != "walk":
		if absf(off) > (6.0 if o[1] in ["head", "jump", "bridge"] else 17.0):
			centering = true
		elif absf(off) < 4.0:
			centering = false
		if centering:
			axis_x(-off)
			return
	match o[1]:
		"walk":
			axis_x(o[0].x)
		"climb":
			axis_x(o[0].x)
			tap("jump", 6)
			climbing = true
			wait = 4
		"jump", "head":
			axis_x(0)
			tap("jump", 6)
			wait = 8
		_:
			if g.rules.wand == "mana" and g.mana == 0 and o[1] != "break":
				axis_x(0)
				return
			if g.face != o[0].x:
				axis_x(o[0].x)
				return
			axis_x(0)
			if o[1] == "bridge":
				hold("down")
			tap("accept")
			wait = 3
