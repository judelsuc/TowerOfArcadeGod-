extends "res://tests/bots/_dodge.gd"
## Va au point le plus proche de la planète suivante et saute ; saute aussi piques et ennemis.

func tick(f: int) -> void:
	info = "hp %d pl %d hole %d x %d" % [g.hp, g.cur, g.hole, g.pos.x]
	if OS.has_environment("DBG") and f % 30 == 0:
		print(f, info, " g=", g.ground, " v=", g.vel, " u=", g.up)
	if f % 3:
		return
	var pl: Dictionary = g.planets[g.cur]
	var to: Vector2 = g.goal if g.cur == g.LAST else g.planets[g.cur + 1].p
	var a: float = (g.pos - pl.p).angle()
	var d := angle_difference(a, (to - pl.p).angle()) * float(pl.r)
	var s := signf(d)
	var sx := s * (-1.0 if g.up.y > 0.35 else 1.0) if g.held == 0.0 else s * float(g.way)
	if not g.ground:
		# En l'air : garde le cap, sans dépasser.
		axis_x(sx if absf(d) > 14.0 else 0.0)
		hold("jump", g.vel.dot(g.up) > 0.0)
		return
	hold("jump", false)
	axis_x(sx if absf(d) > 14.0 else 0.0)
	var danger := false
	var near_back: bool = g.cur > 0 and absf(angle_difference(a, (g.planets[g.cur - 1].p - pl.p).angle())) < 0.5
	for q in pl.spikes:
		var e := angle_difference(a, q) * float(pl.r) * s
		danger = danger or (e > 0.0 and e < 60.0)
	for q in g.foes:
		if q.i == g.cur and q.flat == 0.0:
			var e := angle_difference(a, q.a) * float(pl.r)
			danger = danger or (absf(e) < 34.0 or (e * s > 0.0 and absf(e) < 80.0 and not near_back))
	if danger or absf(d) < 16.0:
		hold("jump")
