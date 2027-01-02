extends "res://tests/topdown_bot.gd"
## Clé, grille, sortie ; mange quand la santé baisse et tire sur ce qui est en vue.

## Attend qu'un pic rentre avant d'y poser le pied.
func walk(goal: Vector2i) -> void:
	var v := toward(g.pos, goal)
	var c: Vector2i = g.cell_at(g.pos + v * 34.0)
	if c != g.cell_at(g.pos) and not g.spike_up(g.cell_at(g.pos), g.anim_t + 0.3) and (g.spike_up(c) or g.spike_up(c, g.anim_t + 0.35)):
		v = Vector2.ZERO
	steer(v)

func tick(_f: int) -> void:
	var melee: bool = g.rules.hero == "axe"
	var near: Dictionary = {}
	var best := 250.0
	var close := 0
	for m in g.monsters:
		var d: float = m.pos.distance_to(g.pos)
		close += int(d < 130.0)
		if d < best and g.sight(g.pos, m.pos):
			best = d
			near = m
	var stalked: bool = g.reaper and g.reaper.gone <= 0.0 and g.reaper.pos.distance_to(g.pos) < 75.0
	if g.potions > 0 and (close >= 4 or stalked):
		tap("b")
	var reach := 330.0 if not melee else 76.0
	hold("accept", (not near.is_empty() and best < (250.0 if not melee else 80.0)) or g.nests.any(func(n): return g.center(n.cell).distance_to(g.pos) < reach and g.sight(g.pos, g.center(n.cell))) or g.thief and g.thief.pos.distance_to(g.pos) < reach)
	if near and best < (170.0 if not melee else 95.0) and not stalked:
		# Faire face et tirer sans avancer dans le monstre.
		var to: Vector2 = g.pos.direction_to(near.pos)
		steer(to if absf(g.face.angle_to(to)) > 0.35 or melee and best > 66.0 or g.spike_up(g.cell_at(g.pos), g.anim_t + 0.3) else Vector2.ZERO)
		return
	var goal: Vector2i = g.exit
	if g.keys == 0 and not g.gates.is_empty():
		for i in g.items:
			if i.kind == "key":
				goal = i.cell
	elif not g.gates.is_empty():
		goal = _gate()
	if g.gates and g.keys == 0:
		var field: Dictionary = g.field(g.cell_at(g.pos))
		var low := 9999
		for q in ([{"cell": g.cell_at(g.thief.pos)}] if g.thief else []) + (g.nests if g.rules.gate == "nests" else []) + g.items.filter(func(i: Dictionary) -> bool: return g.rules.gate == "gold" and i.kind == "chest"):
			if field.get(q.cell, 9999) < low:
				low = field[q.cell]
				goal = q.cell
	if g.hp < g.hp_max * 0.6:
		var food: Array = g.items.filter(func(i): return i.kind == "food")
		var field: Dictionary = g.field(g.cell_at(g.pos))
		food.sort_custom(func(a, b): return field.get(a.cell, 999) < field.get(b.cell, 999))
		if food:
			goal = food[0].cell
	if goal in g.gates or g.cell(goal) == g.GATE:
		return
	walk(goal)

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
