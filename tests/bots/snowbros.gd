extends "res://tests/bots/nav_bot.gd"
## Enneige le monstre le plus proche, puis lance la boule ; évite les monstres libres.

## Le plus proche d'abord, les monstres déjà englués ensuite.
func _risk(e: Dictionary, p: Vector2) -> float:
	return absf(e.pos.x - p.x) + (90.0 if e.snow > 0.6 else 0.0)

func tick(_f: int) -> void:
	var p: Vector2 = g.feet
	hold("accept", false)
	var ball = g.near_ball()
	if ball != null:
		axis_x(0)
		tap("accept")
		return
	var aim = null
	for e in g.foes:
		var d: Vector2 = e.pos - p
		if absf(d.y) < 30 and absf(d.x) < 150 and (aim == null or _risk(e, p) < _risk(aim, p)):
			aim = e
	if aim != null:
		var d: Vector2 = aim.pos - p
		if signf(d.x) != g.face:
			axis_x(signf(d.x))
			return
		axis_x(-signf(d.x) if absf(d.x) < 24 and aim.snow < 1.0 else 0.0)
		hold("accept")
		return
	var goal := Vector2.INF
	for b in g.balls:
		if not b.roll and b.pos.distance_to(p) < goal.distance_to(p):
			goal = b.pos
	if goal == Vector2.INF:
		for e in g.foes:
			if e.pos.distance_to(p) < goal.distance_to(p):
				goal = e.pos
	if goal == Vector2.INF:
		if not g.fruits.is_empty():
			go_to(g.fruits[0].pos)
		else:
			axis_x(0)
		return
	go_to(goal + Vector2(0, -4))
