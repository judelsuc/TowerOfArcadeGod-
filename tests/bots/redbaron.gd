extends "res://tests/bots/_dodge.gd"
## Poursuit l'avion le plus proche, tire quand il est dans l'axe, remonte près du sol.

func steer(goal: float) -> void:
	var diff := angle_difference(g.me.a, goal)
	if absf(diff) < 0.08:
		go(Vector2.ZERO)
		return
	# Un joueur appuie vers la direction voulue, ou vers le côté où tourner.
	var a: float = goal if absf(diff) > 0.5 else g.me.a + signf(diff) * 0.8
	var q := Vector2.from_angle(roundf(a / (PI / 4)) * PI / 4)
	go(Vector2(signf(snappedf(q.x, 0.1)), signf(snappedf(q.y, 0.1))))

func tick(f: int) -> void:
	info = "hp %d" % g.me.hp
	if f % 5 != 0:
		return
	var best := {}
	var d := INF
	for e in g.foes:
		var l: float = g.delta_to(g.me.p, e.p).length()
		if l < d:
			d = l
			best = e
	if g.me.p.y > g.GROUND - 100:
		steer(-0.8 if cos(g.me.a) >= 0 else PI + 0.8)
	elif best.is_empty():
		steer(0.0)
	else:
		var to: Vector2 = g.delta_to(g.me.p, best.p) + Vector2.from_angle(best.a) * best.s * d / 850.0
		steer(to.angle())
		hold("accept", absf(angle_difference(g.me.a, to.angle())) < 0.25 and d < 480)
		return
	hold("accept", false)
