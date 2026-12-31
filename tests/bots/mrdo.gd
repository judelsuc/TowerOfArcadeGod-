extends "res://tests/grid_bot.gd"
## Va à l'orange la plus proche loin des monstres, lance la balle quand un monstre est dans l'axe.

func _reach() -> Dictionary:
	# Distance (en pas de monstre) de chaque case de galerie au monstre le plus proche.
	var out := {}
	for f in g.foes:
		var d := distances(f.cell, func(c, _n): return g.open.has(c) and not g.cake_at(c), 7)
		for c in d:
			out[c] = mini(out.get(c, 99), d[c])
		if f.digger:
			for y in range(-2, 3):
				for x in range(-2, 3):
					out[f.cell + Vector2i(x, y)] = mini(out.get(f.cell + Vector2i(x, y), 99), absi(x) + absi(y))
	return out

func _under_cake(c: Vector2i) -> bool:
	for k in g.cakes:
		if k.cell.x == c.x and c.y > k.cell.y and k.state != "rest":
			return true
		if k.cell == c - Vector2i(0, 2) and g.open.has(c - Vector2i(0, 1)):
			return true
	return false

func tick(_f: int) -> void:
	if g.dead_t > 0.0:
		go(Vector2i.ZERO)
		return
	var here: Vector2i = g.near_cell(g.me)
	var foe := _reach()
	if g.ball.is_empty() and g.ball_cd <= 0.0 and g.freeze_t <= 0.0:
		for d in DIRS:
			for i in range(1, 6):
				var c: Vector2i = here + d * i
				if not g.open.has(c) or g.cake_at(c):
					break
				if g.foes.any(func(f): return f.cell == c or f.from == c):
					if g.face == d:
						go(Vector2i.ZERO)
						tap("accept")
					else:
						go(d)
					return
	var safe := func(c, n):
		return g.inside(c) and not g.cake_at(c) and not _under_cake(c) and (g.freeze_t > 0.0 or foe.get(c, 99) > n * 0.7 + 1.5)
	var way := path(here, func(c): return g.fruits.has(c), safe)
	if way.is_empty() or (foe.get(here, 99) <= 2 and g.freeze_t <= 0.0):
		# Fuir vers la case la plus sûre des environs.
		var best := here
		var top := -1.0
		var reach := distances(here, safe, 6)
		for c in reach:
			var v: float = foe.get(c, 12) - reach[c] * 0.2
			if v > top:
				top = v
				best = c
		way = path(here, func(c): return c == best, safe) if best != here else way
	if way and g.me.t < 1.0 and g.me.cell != here:
		return
	go(way[0] - here if way else Vector2i.ZERO)
