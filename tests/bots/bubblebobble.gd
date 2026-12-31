extends "res://tests/bots/nav_bot.gd"
## Éclate les bulles pleines, sinon va souffler sur le monstre le plus proche.

func tick(_f: int) -> void:
	var p: Vector2 = g.feet
	# Menace proche au même étage : se tourner et souffler.
	for e in g.foes:
		var d: Vector2 = e.pos - p
		if e.dead or absf(d.y) > 34 or absf(d.x) > 165:
			continue
		if signf(d.x) == g.face:
			axis_x(0 if absf(d.x) > 60 else -signf(d.x))
			if absf(d.x) <= 60:
				axis_x(0)
			if g.blow_cd <= 0.0:
				tap("accept")
		else:
			axis_x(signf(d.x))
		return
	var goal := Vector2.INF
	for b in g.bubbles:
		if b.foe != null and b.go <= 0 and b.pos.distance_to(p) < goal.distance_to(p):
			goal = b.pos
	if goal != Vector2.INF:
		if go_to(goal + Vector2(0, -20) if goal.y > 420 else goal + Vector2(0, 30)) and absf(goal.x - p.x) < 20 and goal.y < p.y - 60:
			tap("jump", 22)
		return
	for e in g.foes:
		if e.pos.distance_to(p) < goal.distance_to(p):
			goal = e.pos
	if goal == Vector2.INF:
		if not g.fruits.is_empty():
			go_to(g.fruits[0].pos)
		return
	go_to(goal + Vector2(0, -4))
