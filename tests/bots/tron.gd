extends "res://tests/grid_bot.gd"
## Prend la direction qui lui laisse le plus de cases atteignables avant les rivaux ; va aux disques, saute ou perce s'il est coincé.

var info := ""
var last := Vector2i(-1, -1)

func tick(_f: int) -> void:
	info = "vies %d rivales %d disques %d reste %.0f bord %d" % [g.lives, g.bikes.filter(func(b): return b.id > 0 and b.alive).size(), g.got, g.stay, g.inset]
	if g.ready_t > 0.0 or g.turbo < 0.2:
		hold("accept", false)
	if g.ready_t > 0.0:
		return
	var b: Dictionary = g.bikes[0]
	if not b.alive or g.turns or (b.cell == last and b.jam <= 0.0):
		return
	var front: int = g._ahead(b.cell, b.dir, 8)
	last = b.cell
	if g.rules.tool == "turbo":
		hold("accept", front >= 8 and g.turbo > 0.5 and not _near(b))
	var disks: bool = not g.disks.is_empty()
	if front > 4 and (b.cell.x + b.cell.y) % (6 if not disks else 3) and not _near(b):
		return
	var here: int = g.room(g.norm(b.cell + b.dir), 120)
	if g.rules.tool != "turbo" and g.turbo >= 1.0 and g.inside(g.norm(b.cell + b.dir * 5)) and maxi(here, maxi(g.room(b.cell + Vector2i(-b.dir.y, b.dir.x), 120), g.room(b.cell + Vector2i(b.dir.y, -b.dir.x), 120))) < 110:
		# Coincé : saute si l'on retombe dans plus grand, ou perce le mur d'en face.
		var land: bool = g.open_cell(b.cell + b.dir * 4) and g.room(g.norm(b.cell + b.dir * 4), 120) >= 110 and front < 3
		if land and g.rules.tool == "jump" or g.rules.tool == "shot" and front in [2, 3]:
			tap("accept")
			return
	var best: Vector2i = b.dir
	var top := -1.0
	var at: Vector2i = b.cell
	for d: Vector2i in [b.dir, Vector2i(-b.dir.y, b.dir.x), Vector2i(b.dir.y, -b.dir.x)]:
		if not g.open_cell(at + d):
			continue
		var v: float = _mine(at + d) + g._ahead(at, d, 6) * 2.0 + (12.0 if d == b.dir else 0.0)
		if disks and v > 150.0:
			v = 150.0
			var near := INF
			for q in g.disks:
				near = minf(near, Vector2(q - at - d * 3).length())
			v += 90.0 - near
		if v > top:
			top = v
			best = d
	if best != b.dir:
		tap(NAMES[best], 2)

func _near(b: Dictionary) -> bool:
	return g.bikes.any(func(o): return o.id > 0 and o.alive and Vector2(o.cell - b.cell).length() < 12.0)

## Cases que j'atteins avant tous les rivaux.
func _mine(from: Vector2i) -> float:
	from = g.norm(from)
	var who := {from: 0}
	var todo: Array[Vector2i] = [from]
	for o in g.bikes:
		if o.id > 0 and o.alive:
			for d in DIRS:
				var c: Vector2i = g.norm(o.cell + d)
				if g.open_cell(c) and not who.has(c):
					who[c] = 1
					todo.append(c)
	var n := 0.0
	var i := 0
	while i < todo.size():
		var c := todo[i]
		i += 1
		var w: int = who[c]
		if w == 0:
			n += 1.0
		for d: Vector2i in DIRS:
			var q: Vector2i = g.norm(c + d)
			if not who.has(q) and g.open_cell(q):
				who[q] = w
				todo.append(q)
	return n
