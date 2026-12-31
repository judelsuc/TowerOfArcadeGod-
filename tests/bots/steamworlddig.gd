extends "res://tests/grid_bot.gd"
## Mine les filons du haut, remonte vendre, puis perce la roche jusqu'à l'étoile.

## Chemin qui tient compte de la gravité : on ne monte que le long d'un mur, ou d'une case en creusant.
func _way(from: Vector2i, goal: Callable) -> Array:
	var prev := {from: from}
	var dist := {from: 0.0}
	var todo := [from]
	while todo:
		var bi := 0
		for i in todo.size():
			if dist[todo[i]] < dist[todo[bi]]:
				bi = i
		var c: Vector2i = todo.pop_at(bi)
		if c != from and goal.call(c):
			var out: Array = []
			while c != from:
				out.push_front(c)
				c = prev[c]
			return out
		for d: Vector2i in DIRS:
			var n := c + d
			if n.x < 0 or n.x >= g.w or n.y < 0 or n.y >= g.h:
				continue
			var full: bool = g.solid(n)
			if full and not g.can_break(n):
				continue
			if d == Vector2i.UP and not _wall(c) and not (full and g.solid(c + Vector2i.DOWN)):
				continue
			if d.x and not g.solid(c + Vector2i.DOWN) and not g.solid(n + Vector2i.DOWN) and c.y > g.SKY:
				continue
			var cost: float = dist[c] + (3.0 if full else 1.0)
			if cost < dist.get(n, 1e9):
				if not dist.has(n) or not n in todo:
					todo.append(n)
				dist[n] = cost
				prev[n] = c
	return []

func _wall(c: Vector2i) -> bool:
	return g.solid(c + Vector2i.LEFT) or g.solid(c + Vector2i.RIGHT)

var way: Array = []

func tick(f: int) -> void:
	var here: Vector2i = g.cell_at(g.pos)
	for b in g.beetles:
		var d: Vector2 = b.pos - g.pos
		if absf(d.x) < 90.0 and absf(d.y) < 30.0:
			hold("down", false)
			hold("up", false)
			hold("accept")
			axis_x(signf(d.x) if g.facing != int(signf(d.x)) else 0.0)
			return
	if f % 12 == 0 or way.is_empty() or here == way[0]:
		if g.steel:
			way = _way(here, func(c): return c == g.star)
		elif g.money + g.bag >= g.PRICE:
			way = _way(here, func(c): return c.y == g.SHOP.y and absi(c.x - g.SHOP.x) <= 1)
		else:
			way = _way(here, func(c): return g.ore.has(c) and c.y < g.band)
	if way.is_empty():
		go(Vector2i.ZERO)
		return
	var n: Vector2i = way[0]
	var d := n - here
	var dx: float = g.center(here).x - g.pos.x
	var full: bool = g.solid(n)
	hold("accept", full)
	if d.x:
		hold("down", false)
		hold("up", g.pos.y > g.center(here).y + 8.0 and not g.floor_ok)
		axis_x(d.x)
	elif d.y > 0:
		hold("up", false)
		hold("down")
		axis_x(signf(dx) if absf(dx) > 9.0 else 0.0)
	elif full:
		hold("down", false)
		axis_x(0.0)
		hold("up", f % 30 > 2)
	else:
		hold("down", false)
		hold("up")
		var side := 1 if g.solid(here + Vector2i.RIGHT) else (-1 if g.solid(here + Vector2i.LEFT) else 0)
		axis_x(side if absf(g.pos.x + side * 13.0 - (g.center(here).x + side * 24.0)) > 2.0 else 0.0)
