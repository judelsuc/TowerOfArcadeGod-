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
			if full and not g.can_break(n) or g.gas.has(n):
				continue
			if g.rules.soil == "falling" and full and _bold <= 0 and _under(n, d):
				continue
			if d == Vector2i.UP and g.rules.tool != "jet" and not _wall(c) and not (full and g.solid(c + Vector2i.DOWN)):
				continue
			if d.x and not g.solid(c + Vector2i.DOWN) and not g.solid(n + Vector2i.DOWN) and c.y > (-1 if g.rules.tool == "wide" else g.SKY) and g.rules.tool != "jet" and not (_bold > 0 and g.solid(c - d) and g.solid(n + d)):
				continue
			var cost: float = dist[c] + (3.0 if full else 1.0)
			if cost < dist.get(n, 1e9):
				if not dist.has(n) or not n in todo:
					todo.append(n)
				dist[n] = cost
				prev[n] = c
	return []

## Creuser n ferait-il tomber un rocher sur moi ?
func _under(n: Vector2i, d: Vector2i) -> bool:
	if g.kind.get(n + Vector2i.UP) == "rock":
		return true
	return g.rules.tool == "wide" and d.x != 0 and g.kind.get(n + Vector2i.UP * 2) == "rock"

func _wall(c: Vector2i) -> bool:
	return g.solid(c + Vector2i.LEFT) or g.solid(c + Vector2i.RIGHT)

var way: Array = []
var _fleeing := false
var _bold := 0   # aucun autre chemin : creuser sous un rocher quand même

func tick(f: int) -> void:
	var here: Vector2i = g.cell_at(g.pos)
	for b in g.beetles:
		var d: Vector2 = b.pos - g.pos
		if b.has("bat") and d.length() < 80.0 and b.get("awake", 0.0) > 0.0:
			hold("up", d.y < -absf(d.x))
			hold("down", d.y > absf(d.x))
			hold("accept")
			axis_x(signf(d.x) if absf(d.x) >= absf(d.y) and g.facing != int(signf(d.x)) else 0.0)
			return
		if absf(d.x) < 90.0 and absf(d.y) < 30.0 and not b.has("bat"):
			hold("down", false)
			hold("up", false)
			hold("accept")
			axis_x(signf(d.x) if g.facing != int(signf(d.x)) else 0.0)
			return
	var flee := Callable()
	for q in g.clouds:
		if q.pos.distance_to(g.pos) < 74.0:
			flee = func(c): return g.center(c).distance_to(q.pos) > 76.0 and not g.solid(c)
	for r in g.rolling:
		if absf(r.pos.x - g.pos.x) < 40.0 and r.pos.y < g.pos.y and g.pos.y - r.pos.y < 420.0:
			flee = func(c): return absf(g.center(c).x - r.pos.x) > 40.0
	if g.worm.vel != Vector2.ZERO and (g.pos.x - g.worm.pos.x) * g.worm.vel.x > -250.0 * absf(g.worm.vel.x) and absf(g.worm.pos.y - g.pos.y) < 84.0:
		flee = func(c): return absf(g.center(c).y - g.worm.pos.y) > 88.0
	if flee.is_valid():
		if f % 12 == 0 or way.is_empty() or here == way[0] or not _fleeing:
			way = _way(here, flee)
		_fleeing = true
	elif _fleeing:
		_fleeing = false
		way = []
	if _fleeing:
		pass
	elif f % 12 == 0 or way.is_empty() or here == way[0]:
		if g.rules.goal == "relics":
			if g.relics.is_empty() or g.held > 0 and g.hp < 2:
				way = _way(here, func(c): return c.y == g.SHOP.y and absi(c.x - g.SHOP.x) <= 1)
			else:
				way = _way(here, func(c): return c in g.relics)
				if way.is_empty():
					way = _way(here, func(c): return g.ore.has(c) and c.y < g.band)
		elif g.rules.goal == "cash":
			if g.sold + g.bag >= 260 or g.hp < 2:
				way = _way(here, func(c): return c.y == g.SHOP.y and absi(c.x - g.SHOP.x) <= 1)
			else:
				way = _way(here, func(c): return g.ore.has(c))
		elif g.steel:
			way = _way(here, func(c): return c == g.star)
		elif g.money + g.bag >= g.PRICE:
			way = _way(here, func(c): return c.y == g.SHOP.y and absi(c.x - g.SHOP.x) <= 1)
		else:
			way = _way(here, func(c): return g.ore.has(c) and c.y < g.band)
	_bold = 150 if way.is_empty() else _bold - 1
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
		hold("up", g.pos.y > g.center(here).y + (-4.0 if g.rules.tool == "jet" and not g.solid(here + Vector2i.DOWN) else 8.0) and not g.floor_ok)
		axis_x(d.x)
	elif d.y > 0:
		hold("up", false)
		hold("down")
		axis_x(signf(dx) if absf(dx) > 9.0 else 0.0)
	elif full:
		hold("down", false)
		axis_x(signf(dx) if absf(dx) > 9.0 else 0.0)
		hold("up", f % 30 > 2)
	else:
		hold("down", false)
		hold("up")
		var side := 1 if g.solid(here + Vector2i.RIGHT) else (-1 if g.solid(here + Vector2i.LEFT) else 0)
		if g.rules.tool == "jet":
			axis_x(signf(dx) if absf(dx) > 7.0 else 0.0)
			return
		axis_x(side if absf(g.pos.x + side * 13.0 - (g.center(here).x + side * 24.0)) > 2.0 else 0.0)
