extends "res://tests/bots/_dodge.gd"
## Tire sur le rocher le plus menaçant avec anticipation ; fuit en poussant ou par hyperespace.

func tick(f: int) -> void:
	info = "hits %d" % g.hits
	if f % 3 != 0:
		return
	var best := Vector2.ZERO
	var cost := INF
	var danger := INF
	var foes: Array = g.rocks.map(func(r): return [g.gap(g.pos, r.p), r.v - g.vel, g.RADII[r.size]])
	if not g.ufo.is_empty():
		foes.append([g.gap(g.pos, g.ufo.p), Vector2(g.ufo.vx, 0), 26.0])
	for q in foes:
		var d: Vector2 = q[0]
		var tt: float = d.length() / 560.0
		var lead: Vector2 = d + q[1] * tt
		var hit_t := clampf(-d.dot(q[1]) / maxf(1.0, q[1].length_squared()), 0.0, 3.0)
		var miss: float = (d + q[1] * hit_t).length() - q[2] - 14.0
		if miss < 0.0:
			danger = minf(danger, hit_t)
		var c: float = d.length() + absf(angle_difference(g.ang, lead.angle())) * 120.0 + (hit_t * 100.0 - 400.0 if miss < 10.0 else 0.0)
		if c < cost:
			cost = c
			best = lead
	for b in g.bullets:
		if b.foe and (g.gap(g.pos, b.p) + b.v * 0.2).length() < 20:
			danger = 0.2
	var diff := angle_difference(g.ang, best.angle())
	axis_x(signf(diff) if absf(diff) > 0.05 else 0.0)
	hold("accept", absf(diff) < 0.12 and best.length() < 520)
	hold("up", best.length() > 330 and absf(diff) < 0.3 and danger > 1.5)
	if danger < 0.45 and g.invuln <= 0.0:
		tap("c")
