extends "res://tests/topdown_bot.gd"
## Clé, grille, sortie ; mange quand la santé baisse et tire sur ce qui est en vue.

func tick(_f: int) -> void:
	var near: Dictionary = {}
	var best := 250.0
	var close := 0
	for m in g.monsters:
		var d: float = m.pos.distance_to(g.pos)
		close += int(d < 130.0)
		if d < best and g.sight(g.pos, m.pos):
			best = d
			near = m
	if g.potions > 0 and close >= 4:
		tap("b")
	hold("accept", not near.is_empty() or g.nests.any(func(n): return g.center(n.cell).distance_to(g.pos) < 330.0 and g.sight(g.pos, g.center(n.cell))))
	if near and best < 170.0:
		# Faire face et tirer sans avancer dans le monstre.
		var to: Vector2 = g.pos.direction_to(near.pos)
		steer(to if absf(g.face.angle_to(to)) > 0.35 else Vector2.ZERO)
		return
	var goal: Vector2i = g.exit
	if g.keys == 0 and not g.gates.is_empty():
		for i in g.items:
			if i.kind == "key":
				goal = i.cell
	elif not g.gates.is_empty():
		goal = _gate()
	if g.hp < g.hp_max * 0.6:
		var food: Array = g.items.filter(func(i): return i.kind == "food")
		var field: Dictionary = g.field(g.cell_at(g.pos))
		food.sort_custom(func(a, b): return field.get(a.cell, 999) < field.get(b.cell, 999))
		if food:
			goal = food[0].cell
	if goal in g.gates or g.cell(goal) == g.GATE:
		return
	steer(toward(g.pos, goal))

## Case libre devant la grille la plus proche ; ensuite on pousse dedans.
func _gate() -> Vector2i:
	var field: Dictionary = g.field(g.cell_at(g.pos))
	var best := 9999
	var out: Vector2i = g.cell_at(g.pos)
	for c in g.gates:
		for d in DIRS:
			if field.get(c + d, 9999) < best:
				best = field[c + d]
				out = c + d
				if best == 0:
					steer(g.pos.direction_to(g.center(c)))
					return c
	return out
