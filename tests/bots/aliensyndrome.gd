extends "res://tests/topdown_bot.gd"
## Otages du plus proche au plus loin, puis la reine : tirer de loin et tourner autour, puis la capsule.

func tick(_f: int) -> void:
	var near := Vector2.INF
	for a in g.aliens:
		if a.pos.distance_to(g.pos) < near.distance_to(g.pos) and g.sight(g.pos, a.pos):
			near = a.pos
	if g.boss and g.boss.awake and near.distance_to(g.pos) > 120.0:
		_duel()
		return
	hold("accept", near.distance_to(g.pos) < 420.0)
	if near.distance_to(g.pos) < 190.0:
		var to: Vector2 = g.pos.direction_to(near)
		steer(to if absf(g.face.angle_to(to)) > 0.38 else Vector2.ZERO)
		return
	var goal: Vector2i = g.cell_at(g.exit)
	if g.captives:
		var field: Dictionary = g.flow
		var best := 9999.0
		for c in g.captives:
			var d: float = field.get(g.cell_at(c.pos), 20.0 + c.pos.distance_to(g.pos) / g.cs)
			if d < best:
				best = d
				goal = g.cell_at(c.pos)
	for i in g.items:
		if g.flow.get(i.cell, 99) < 7 and (i.kind == "spread" or (i.kind == "laser" and g.weapon == "gun") or (i.kind == "heart" and g.hp < 5)):
			goal = i.cell
	steer(toward(g.pos, goal))

func _duel() -> void:
	hold("accept")
	var to: Vector2 = g.boss.pos - g.pos
	for b in g.acid:
		var d: Vector2 = g.pos - b.pos
		if d.length() < 130.0 and b.vel.dot(d) > 0.0:
			var side: Vector2 = b.vel.orthogonal().normalized()
			steer(side if side.dot(d) >= 0.0 else -side)
			return
	if not g.sight(g.pos, g.boss.pos) or not g.rooms[g.exit_room].rect.has_point(g.cell_at(g.pos)):
		steer(toward(g.pos, g.room_center(g.exit_room)))
	elif to.length() < 125.0:
		# Contourner la reine par le côté libre.
		var away: Vector2 = -to.normalized()
		for a in [0.0, 0.8, -0.8, 1.5, -1.5]:
			if not g._hits(g.pos + away.rotated(a) * 50.0, g.RADIUS):
				away = away.rotated(a)
				break
		steer(away)
	else:
		steer(to.normalized() if absf(g.face.angle_to(to)) > 0.38 else Vector2.ZERO)
