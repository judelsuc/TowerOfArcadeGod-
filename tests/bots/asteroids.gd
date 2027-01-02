extends "res://tests/bots/_dodge.gd"
## Tire sur le rocher le plus menaçant avec anticipation ; fuit en poussant ou avec l'équipement ; va chercher les cristaux.

func tick(f: int) -> void:
	info = "hits %d rocks %d got %d station %d mother %d" % [g.hits, g.rocks.size(), g.got, g.station, g.mother_hp]
	if f % 3 != 0:
		return
	var best := Vector2.ZERO
	var cost := INF
	var danger := INF
	var foes: Array = g.rocks.map(func(r): return [g.gap(g.pos, r.p), r.v - g.vel, g.RADII[r.size]])
	if not g.ufo.is_empty():
		foes.append([g.gap(g.pos, g.ufo.p), Vector2(g.ufo.vx, 0), 26.0])
	for q in g.critters:
		foes.append([g.gap(g.pos, q.p), q.v - g.vel, 14.0])
	for q in foes:
		var d: Vector2 = q[0]
		var tt: float = d.length() / 560.0
		var lead: Vector2 = d + q[1] * tt
		var hit_t := clampf(-d.dot(q[1]) / maxf(1.0, q[1].length_squared()), 0.0, 3.0)
		var miss: float = (d + q[1] * hit_t).length() - q[2] - 14.0
		if miss < 0.0:
			danger = minf(danger, hit_t)
		if g.rules.goal == "base":
			d = d.lerp(g.gap(g.MID, g.pos + d), 0.5)
		var c: float = d.length() + absf(angle_difference(g.ang, lead.angle())) * 120.0 + (hit_t * 100.0 - 400.0 if miss < 10.0 else 0.0)
		if c < cost:
			cost = c
			best = lead
	for b in g.bullets:
		if b.foe and (g.gap(g.pos, b.p) + b.v * 0.2).length() < 20:
			danger = 0.2
	var diff := angle_difference(g.ang, best.angle())
	var reach: float = {"triple": 255.0, "boomerang": 330.0}.get(g.rules.gun, 520.0)
	if g.rules.rocks == "boom" and best.length() < 95.0:
		reach = 0.0
	var go_to := Vector2.ZERO
	for q in g.ores:
		var d: Vector2 = g.gap(g.pos, q.p + q.v * 0.5)
		if d.length() < 420.0 and (go_to == Vector2.ZERO or d.length() < go_to.length()):
			go_to = d
	# L'étoile : on s'en éloigne avant tout.
	var sun: Vector2 = g.gap(g.pos, g.MID)
	if g.rules.space == "star" and (sun + g.vel * 0.6).length() < 150.0:
		go_to = (-sun).normalized() * 200.0 - g.vel * 0.5
		danger = maxf(danger, 2.0)
	if go_to != Vector2.ZERO and danger > 1.2:
		var turn := angle_difference(g.ang, (go_to - g.vel * 0.7).angle())
		axis_x(signf(turn) if absf(turn) > 0.08 else 0.0)
		hold("up", absf(turn) < 0.35)
		hold("accept", absf(diff) < 0.12 and best.length() < reach and g.rules.gun != "recoil")
		return
	axis_x(signf(diff) if absf(diff) > 0.05 else 0.0)
	hold("accept", absf(diff) < 0.12 and best.length() < reach)
	hold("up", best.length() > reach * 0.64 and absf(diff) < 0.3 and danger > 1.5)
	if danger < 0.45 and g.invuln <= 0.0 and (g.rules.tool != "flip" or danger < 0.3 and g.vel.length() > 60.0):
		tap("c")
