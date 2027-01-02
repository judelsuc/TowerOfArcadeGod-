extends "res://tests/grid_bot.gd"
## Creuse vers le monstre le plus proche, s'aligne à portée de pompe et gonfle.

func _calm(e: Dictionary) -> bool:
	return e.air > 0.0

func _risky(c: Vector2i) -> bool:
	for e in g.enemies:
		if e.air <= 0.0 and (Vector2(e.cell - c).length() < 2.0 or Vector2(e.from - c).length() < 1.5):
			return true
		if e.kind == "fygar" and (e.fire > 0.0 or e.get("warn", 0.0) > 0.0) and e.air <= 0.0 and c in g.fire_cells(e):
			return true
	for b in g.bombs:
		if Vector2(b.cell - c).length() < g.BLAST + 0.8:
			return true
	for r in g.rocks:
		if r.state in ["shake", "fall"] and r.cell.x == c.x and c.y > r.cell.y:
			return true
	return false

func _target(c: Vector2i) -> Vector2i:
	if g.rules.tool == "bomb":
		return Vector2i.ZERO
	for d in DIRS:
		for i in range(1, g.reach + 1):
			if not g.open.has(c + d * i):
				break
			for e in g.enemies:
				if not e.ghost and not (e.kind == "fygar" and e.air <= 0.0 and (e.get("warn", 0.0) > 0.4 or e.fire > 0.0)) and (e.cell == c + d * i or e.from == c + d * i):
					return d
	return Vector2i.ZERO

func _dig(c: Vector2i) -> bool:
	return g.inside(c) and not g.rock_at(c) and not g.hard.has(c)

## Un monstre arrive : poser le pétard et filer.
func _bomb(here: Vector2i) -> bool:
	hold("accept", false)
	if g.bomb_wait <= 0.0 and g.open.has(here) and g.enemies.any(func(e): return Vector2(e.cell - here).length() < 3.1):
		tap("accept")
		return true
	if _risky(here):
		_leave(here)
		return true
	return false

func tick(f: int) -> void:
	var here: Vector2i = g.cell_at(g.player)
	if g.rules.tool == "bomb" and _bomb(here):
		return
	var near: Array = g.enemies.filter(func(e): return e.air <= 0.0 and g.pos_of(e).distance_to(g.pos_of(g.player)) < g.CELL * 1.9)
	if near.size() > int(not g.hose) or (g.hose and near):
		# Trop de monde : reculer.
		hold("accept", false)
		_leave(here)
		return
	if g.rocks.any(func(r): return r.state in ["shake", "fall"] and r.cell.x == here.x and here.y > r.cell.y):
		hold("accept", false)
		_leave(here)
		return
	if g.hose and g.hose in g.enemies and g.hose.air > 0.0:
		go(Vector2i.ZERO)
		hold("accept")
		return
	var d := _target(here)
	if d != Vector2i.ZERO:
		if g.face != d:
			hold("accept", false)
			go(d)
		else:
			go(Vector2i.ZERO)
			hold("accept")
		return
	hold("accept", false)
	if g.player.t < 0.9:
		return
	var free := func(c, _n): return _dig(c) and not _risky(c)
	var way: Array = []
	if _risky(here):
		_leave(here)
		return
	elif g.rules.goal != "kill":
		var goal := func(c): return g.gems.has(c) if g.rules.goal == "gems" else c.y == 0 if g.carry else c in g.chests
		way = path(here, goal, free)
	else:
		way = path(here, func(c): return _target(c) != Vector2i.ZERO, free)
		if way.is_empty():
			# Rejoindre le voisinage d'un monstre enfermé.
			var solid: Array = g.enemies.filter(func(e): return not e.ghost)
			if not solid.is_empty():
				way = path(here, func(c): return solid.any(func(e): return Vector2(e.cell - c).length() <= 2.5), free)
	go(way[0] - here if way else Vector2i.ZERO)

func _leave(here: Vector2i) -> void:
	if g.player.t < 0.9:
		return
	var way := path(here, func(c): return not _risky(c), func(c, _n): return _dig(c) and not g.enemies.any(func(e): return e.air <= 0.0 and (e.cell == c or e.from == c)))
	go(way[0] - here if way else Vector2i.ZERO)
