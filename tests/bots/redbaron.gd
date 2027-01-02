extends "res://tests/bots/_dodge.gd"
## Poursuit la cible la plus utile (sac, caisse, moteur, avion), tire quand elle est dans l'axe (ou derrière), remonte près du sol, contourne ballons et cercles.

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
	var tail: bool = g.rules.gun == "tail"
	var best := Vector2.ZERO
	var fly := Vector2.ZERO
	var d := INF
	for e in g.foes:
		var l: float = g.delta_to(g.me.p, e.p).length()
		if l < d:
			d = l
			best = g.delta_to(g.me.p, e.p) + Vector2.from_angle(e.a) * e.s * l / 850.0
	if not g.zep.is_empty() and d > 190.0:
		for i in 3:
			if g.zep.hp[i] > 0.0:
				best = g.delta_to(g.me.p, g.zep.p + g.ENGINES[i])
				d = best.length()
				fly = pass_by(best, tail)
				break
	for q in g.drops:
		if q.k == "mail" or g.ammo < 25:
			fly = g.delta_to(g.me.p, q.p)
			break
	var aim := best.angle()
	hold("accept", d < 480 and absf(angle_difference(g.me.a + (PI if tail else 0.0), aim)) < 0.25)
	var goal := 0.0 if cos(g.me.a) >= 0.0 else PI
	if fly != Vector2.ZERO:
		goal = fly.angle()
	elif d < INF:
		goal = aim
		if tail:
			goal = aim + PI if d < 420.0 else aim
	# Dangers devant : tourne du côté libre.
	for off in [0.0, 0.6, -0.6, 1.2, -1.2]:
		if not danger(goal + off):
			goal += off
			break
	if g.me.p.y > g.GROUND - 110 - maxf(0.0, sin(g.me.a)) * 50.0 - (40 if g.rules.plane == "tank" else 0):
		goal = -0.8 if cos(g.me.a) >= 0 else PI + 0.8
	steer(goal)

## Passes sur un moteur : on arrive, on dégage, on revient. Avec le tir arrière, on tire en s'éloignant.
var out := false

func pass_by(to: Vector2, tail: bool) -> Vector2:
	if out and to.length() > 430.0:
		out = false
	elif not out and to.length() < (170.0 if tail else 130.0):
		out = true
	if not out:
		return to + Vector2(0, 40 if tail else 0)
	if tail and to.x * cos(g.me.a) < 0.0:
		return -to if g.me.p.y < 400.0 else Vector2(-to.x, 0)
	return Vector2(signf(cos(g.me.a)) * 200.0, clampf(330.0 - g.me.p.y, -80, 80))

func danger(a: float) -> bool:
	var u := Vector2.from_angle(a)
	for e in g.foes:
		for s in [0.15, 0.3, 0.45]:
			var q: Vector2 = e.p + Vector2.from_angle(e.a) * e.s * s
			if g.delta_to(q, g.me.p + u * g.me.s * s).length() < 44.0:
				return true
	for k in [30.0, 60.0, 90.0, 120.0, 180.0]:
		var p: Vector2 = g.me.p + u * k
		for b in g.balloons:
			var d: Vector2 = g.delta_to(b.p, p)
			if b.off <= 0.0 and (d.length() < 62.0 or absf(d.x) < 22.0 and d.y > 0.0):
				return true
		for q in g.flak:
			if g.delta_to(q.p, p).length() < 80.0 and q.t < 0.9:
				return true
		if not g.zep.is_empty():
			var d: Vector2 = g.delta_to(g.zep.p, p)
			if absf(d.x) < 190.0 and absf(d.y) < 62.0:
				return true
	return false
