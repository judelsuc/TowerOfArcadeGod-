extends "res://tests/grid_bot.gd"
## Va à l'or le plus proche en évitant les gardes, creuse un trou devant celui qui approche sur le même étage.

func _bfs(from: Vector2i, goal: Callable, free: Callable) -> Vector2i:
	var first := {from: Vector2i.ZERO}
	var todo: Array = [from]
	var i := 0
	while i < todo.size():
		var c: Vector2i = todo[i]
		i += 1
		if c != from and goal.call(c):
			return first[c]
		for d in g.moves(c):
			var n: Vector2i = g.looped(c + d)
			if not first.has(n) and free.call(n):
				first[n] = d if c == from else first[c]
				todo.append(n)
	return Vector2i.ZERO

func _dx(d: int) -> int:
	var k := posmod(d, g.COLS)
	return mini(k, g.COLS - k)

func _guard_gap(c: Vector2i) -> int:
	var best := 99
	for e in g.guards:
		if e.trap <= 0.8:
			best = mini(best, _dx(e.cell.x - c.x) + 2 * absi(e.cell.y - c.y))
	return best

func tick(_f: int) -> void:
	hold("accept", false)
	hold("b", false)
	var here: Vector2i = g.player.cell
	if g.player.t < 0.85 or g.dig_t > 0.0:
		return
	for e in g.guards:
		var gap: Vector2i = e.cell - here
		if e.trap <= 0.0 and gap.y == 0 and absi(gap.x) >= 2 and absi(gap.x) <= 5 and g.can_dig(here, signi(gap.x)):
			go(Vector2i.ZERO)
			hold("accept" if signi(gap.x) == g.face else "b")
			return
		# Un trou nous sépare : attendre qu'il y tombe.
		if e.trap <= 0.0 and gap.y == 0 and absi(gap.x) <= 5 and g.holes.has(here + Vector2i(signi(gap.x), 1)) and _others_far(e, here):
			go(Vector2i.ZERO)
			return
	var free := func(c): return not g.holes.has(c) and not (g.holes.has(c + Vector2i.DOWN) and g.passable(c + Vector2i.DOWN) and not g.supported(c)) and _guard_gap(c) > 2
	var want := func(c): return g.gold.has(c)
	if g.exit_open:
		want = func(c): return c == Vector2i(g.exit_x, 0)
	var bait: bool = not g.exit_open and (g.rules.goal == "trap" or g.gold.is_empty())
	if bait:
		# attirer un garde : attendre à un endroit où l'on peut creuser des deux côtés
		var good := func(c): return g.can_dig(c, 1) and g.can_dig(c, -1) and g.can_dig(c + Vector2i(1, 0), 1) and g.can_dig(c + Vector2i(-1, 0), -1)
		if good.call(here) and _guard_gap(here) > 2 and (g.rules.foes != "patrol" or g.guards.any(func(e): return absi(e.cell.y - here.y) < 2)):
			go(Vector2i.ZERO)
			return
		want = good
		if g.rules.foes == "patrol":
			want = func(c): return good.call(c) and g.guards.any(func(e): return e.cell.y == c.y)
	var d := _bfs(here, want, free)
	if d == Vector2i.ZERO or _guard_gap(here) <= 2:
		d = _bfs(here, func(c): return _guard_gap(c) >= 9, free)
	if d == Vector2i.ZERO:
		var best := _guard_gap(here)
		for m in g.moves(here):
			if _guard_gap(here + m) > best:
				best = _guard_gap(here + m)
				d = m
	go(d)

func _others_far(e: Dictionary, c: Vector2i) -> bool:
	return g.guards.all(func(o): return o == e or o.trap > 0.0 or _dx(o.cell.x - c.x) + absi(o.cell.y - c.y) > 3)
