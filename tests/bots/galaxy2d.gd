extends "res://tests/bots/_dodge.gd"
## Va au point le plus proche de la planète suivante et saute ; saute aussi piques et ennemis.

var here := 0
var stay := 0

func tick(f: int) -> void:
	info = "hp %d pl %d hole %d x %d etoiles %d" % [g.hp, g.cur, g.hole, g.pos.x, g.picked]
	if OS.has_environment("DBG") and f % 30 == 0:
		print(f, info, " g=", g.ground, " v=", g.vel, " u=", g.up)
	if f % 3:
		return
	var pl: Dictionary = g.planets[g.cur]
	var to: Vector2 = g.goal if g.cur == g.LAST else g.planets[g.cur + 1].p
	var a: float = (g.pos - pl.p).angle()
	var leave := true
	stay = stay + 1 if g.cur == here else 0
	here = g.cur
	if g.rules.goal == "keys" and g.picked < g.KEYS and (g.pos.x - g.hole > 420.0 or g.cur == g.LAST) and stay < 120:
		# Ramasse d'abord les étoiles de cette planète.
		var near := INF
		for q in g.stars:
			var l: float = q.p.distance_to(pl.p)
			if not q.got and l < pl.r + 70.0 and absf(angle_difference(a, (q.p - pl.p).angle())) < near:
				near = absf(angle_difference(a, (q.p - pl.p).angle()))
				to = q.p
				leave = false
	var d := angle_difference(a, (to - pl.p).angle()) * float(pl.r)
	var s := signf(d)
	var lead: float = pl.w * 0.45  # la planète tourne pendant le saut
	var sx := s * (-1.0 if g.up.y > 0.35 else 1.0) if g.held == 0.0 else s * float(g.way)
	if not g.ground:
		# En l'air : garde le cap, sans dépasser.
		var go_on := absf(d) > 14.0
		var turn := 1.0
		if g.rules.foes == "spiky" and not (leave and absf(d) < 60.0):
			# Un hérisson sous les pieds : allonge le saut, ou recule s'il est devant.
			for q in g.foes:
				if q.i != g.cur or q.flat > 0.0:
					continue
				var e := angle_difference(a, q.a + lead) * float(pl.r) * s
				if e > -46.0 and e < 10.0:
					go_on = true
				elif e >= 10.0 and e < 62.0 and g.vel.dot(g.up) < 0.0 and g.pos.distance_to(pl.p) - pl.r < 75.0:
					go_on = true
					turn = -1.0
		axis_x(sx * turn if go_on else 0.0)
		if g.rules.jump == "pogo":
			hold("jump", absf(d) < 60.0 and leave)  # grand rebond seulement face à la planète suivante
			return
		hold("jump", g.vel.dot(g.up) > 0.0)
		if g.air > 0 and g.vel.dot(g.up) < 20.0 and absf(d) < 60.0 and leave and g.pos.distance_to(pl.p) - pl.r < 125.0:
			tap("jump", 12)
		return
	hold("jump", false)
	axis_x(sx if absf(d) > 14.0 else 0.0)
	var danger := false
	var near_back: bool = g.cur > 0 and absf(angle_difference(a, (g.planets[g.cur - 1].p - pl.p).angle())) < 0.5
	for q in pl.spikes:
		var e := angle_difference(a, q + lead) * float(pl.r) * s
		danger = danger or (e > 0.0 and e < 60.0)
	for q in g.foes:
		if q.has("alt"):
			continue
		if q.i == g.cur and q.flat == 0.0:
			var e := angle_difference(a, q.a + lead) * float(pl.r)
			danger = danger or (absf(e) < 34.0 or (e * s > 0.0 and absf(e) < 80.0 and not near_back))
	# Abeilles : on attend qu'elles soient passées avant de sauter.
	var bee: bool = g.foes.any(func(q): return q.i == g.cur and q.has("alt") and q.flat == 0.0 and absf(angle_difference(a, q.a + q.dir * 0.15)) * pl.r < 62.0)
	if danger or absf(d) < 16.0 and leave and (not bee or stay > 90) or g.rules.goal == "keys" and g.cur == g.LAST and absf(d) < 16.0:
		hold("jump")
