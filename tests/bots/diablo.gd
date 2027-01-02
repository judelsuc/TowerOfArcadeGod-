extends "res://tests/topdown_bot.gd"
## Gagne des niveaux sur les meutes proches, ramasse le butin, puis va tuer le boss en esquivant ses tirs.

func tick(_f: int) -> void:
	if g.hp < g.hp_max * 0.5 and g.potions > 0:
		tap("c")
	var near := Vector2.INF
	for p in g._targets():
		if p.distance_to(g.pos) < near.distance_to(g.pos) and g.sight(g.pos, p):
			near = p
	var far: float = near.distance_to(g.pos)
	for b in g.bolts:
		var d: Vector2 = g.pos - b.pos
		if b.foe and d.length() < 100.0 and b.vel.dot(d) > 0.0:
			var side: Vector2 = b.vel.orthogonal().normalized()
			steer(side if side.dot(d) >= 0.0 else -side)
			return
	for q in g.fuses:
		var d: Vector2 = g.pos - q.pos
		if d.length() < 88.0:
			steer(d.normalized() if d.length() > 1.0 else Vector2.RIGHT)
			return
	hold("accept", far < 80.0)
	if g.rules.spell == "raise" and g.allies.size() < 3 and g.mana > 18.0 and g.hp > 40.0 and _f % 20 == 0 and g.graves.any(func(q: Dictionary) -> bool: return q.t > 0.0 and q.pos.distance_to(g.pos) < 300.0):
		tap("b")
	elif g.rules.spell == "nova":
		if far < 150.0 and g.mana > 18.0 and g.hp > 30.0 and _f % 200 < 10:
			tap("b")
	elif g.rules.pact == "blood" and g.hp < g.hp_max * 0.6 or g.rules.spell == "raise":
		pass
	elif far < 300.0 and far > 90.0 and g.mana > 14.0 and absf(g.face.angle_to(near - g.pos)) < 0.4:
		tap("b")
	var rushing: bool = g.carrying
	if far < (230.0 if not rushing else 60.0):
		steer(g.pos.direction_to(near) if far > 50.0 else Vector2.ZERO)
		return
	var best := 999
	var goal: Vector2i = g.room_center(g.boss_room)
	var ready: bool = g.level >= 4 or g.time_left < (80.0 if g.rules.quest != "amulet" else 110.0)
	if g.seals and (g.level >= 3 or g.time_left < 130.0):
		ready = true
		goal = g.cell_at(g.seals[0])
	elif rushing:
		ready = true
		goal = g.start_cell
	elif g.rules.quest == "hunt":
		for m in g.monsters:
			if m.elite:
				goal = g.cell_at(m.pos)
	elif g.rules.quest == "amulet":
		goal = g.cell_at(g.amulet)
	var field: Dictionary = g.flow
	for i in g.items:
		if rushing:
			break
		if i.pos.distance_to(g.pos) < 60.0 and g.sight(g.pos, i.pos):
			steer(g.pos.direction_to(i.pos))
			return
		var d: int = field.get(g.cell_at(i.pos), 900)
		if d < 8 and not rushing and d < best:
			best = d
			goal = g.cell_at(i.pos)
	if best == 999 and not ready:
		for m in g.monsters:
			var d: int = field.get(g.cell_at(m.pos), 100 + int(m.pos.distance_to(g.pos) / 48.0))
			if d < best:
				best = d
				goal = g.cell_at(m.pos)
	steer(toward(g.pos, goal))
