extends "res://tests/grid_bot.gd"
## Prend la direction qui lui laisse le plus de cases atteignables avant les rivaux.

var last := Vector2i(-1, -1)

func tick(_f: int) -> void:
	if g.ready_t > 0.0 or g.turbo < 0.2:
		hold("accept", false)
	if g.ready_t > 0.0:
		return
	var b: Dictionary = g.bikes[0]
	if not b.alive or g.turns or (b.cell == last and b.jam <= 0.0):
		return
	var front: int = g._ahead(b.cell, b.dir, 8)
	last = b.cell
	hold("accept", front >= 8 and g.turbo > 0.5 and not _near(b))
	if front > 4 and (b.cell.x + b.cell.y) % 6 and not _near(b):
		return
	var best: Vector2i = b.dir
	var top := -1.0
	var at: Vector2i = b.cell
	for d: Vector2i in [b.dir, Vector2i(-b.dir.y, b.dir.x), Vector2i(b.dir.y, -b.dir.x)]:
		if not g.open_cell(at + d):
			continue
		var v: float = _mine(at + d) + g._ahead(at, d, 6) * 2.0 + (12.0 if d == b.dir else 0.0)
		if v > top:
			top = v
			best = d
	if best != b.dir:
		tap(NAMES[best], 2)

func _near(b: Dictionary) -> bool:
	return g.bikes.any(func(o): return o.id > 0 and o.alive and Vector2(o.cell - b.cell).length() < 12.0)

## Cases que j'atteins avant tous les rivaux.
func _mine(from: Vector2i) -> float:
	var who := {from: 0}
	var todo: Array[Vector2i] = [from]
	for o in g.bikes:
		if o.id > 0 and o.alive:
			for d in DIRS:
				var c: Vector2i = o.cell + d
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
			var q := c + d
			if not who.has(q) and g.open_cell(q):
				who[q] = w
				todo.append(q)
	return n
