extends "res://tests/bots/_dodge.gd"
## Avance vers l'ennemi le plus proche ; en vue, s'arrête, vise au doigt et tire en se décalant.

var seen := 0

func tick(f: int) -> void:
	var melee: bool = g.rules.tool == "bat" or g.rules.tool == "ammo" and g.ammo <= 0
	info = "hp %d lvl %d foes %d" % [g.hp, g.level, g.foes.size()]
	if f % 4:
		return
	var best = null
	var bd := 460.0 if not melee else 130.0
	if g.rules.tool == "shotgun":
		bd = 190.0
	for e in g.foes:
		if g.rules.house == "dark" and not g.lit(e.p) and e.alert <= 0.0:
			continue
		if g.sees(g.pos, e.p) and g.pos.distance_to(e.p) < bd:
			bd = g.pos.distance_to(e.p)
			best = e
	if best != null and (seen < 25 or f % 120 > 60):
		seen += 1
		if seen >= 4:  # environ 0,25 s de réaction
			move_mouse(at(best.p))
			button(true)
		# Pas de côté pour éviter les balles.
		var side: Vector2 = (best.p - g.pos).orthogonal().normalized() * (1.0 if (f / 40) % 2 else -1.0)
		var threat: bool = g.bullets.any(func(b): return not b.mine and b.p.distance_to(g.pos) < 190.0)
		if melee:
			# la batte : on fonce dessus, elle renvoie ce qui arrive
			go((best.p - g.pos).normalized().round() if bd > 40.0 else Vector2.ZERO)
			return
		for e in g.foes:
			if e.sniper and e.lock > 0.5:
				threat = true
		go(Vector2(roundf(side.x), roundf(side.y)) if threat else Vector2.ZERO)
		return
	if best == null:
		seen = 0
	if mouse_down:
		button(false)
	var goal: Vector2 = g.exit
	var low := INF
	var way: Array = []
	for e in g.foes:
		var w: Array = g.path(g.pos, e.p)
		if not w.is_empty() and w.size() < low:
			low = w.size()
			way = w
	match g.rules.job:
		"boss":
			for e in g.foes:
				if e.has("boss"):
					way = g.path(g.pos, e.p)
		"rescue":
			if not g.hostage.free:
				goal = g.hostage.p
				way = g.path(g.pos, goal)
		"docs":
			var near := INF
			for c in g.cases:
				var w: Array = g.path(g.pos, c)
				if w.size() < near:
					near = w.size()
					way = w
	var near_drop := 7
	for d in g.drops:
		if g.ammo >= 8:
			break
		if g.cell(d) == g.cell(g.pos):
			var gap: Vector2 = d - g.pos - g.drift * g.drift.length() / 920.0
			go(Vector2(signf(gap.x) if absf(gap.x) > 4.0 else 0.0, signf(gap.y) if absf(gap.y) > 4.0 else 0.0))
			return
		var w: Array = g.path(g.pos, d)
		if not w.is_empty() and w.size() < near_drop:
			near_drop = w.size()
			way = w
	if g.job_done():
		way = g.path(g.pos, goal)
	if way.is_empty():
		go((goal - g.pos).sign() if g.job_done() or g.rules.job == "rescue" else Vector2.ZERO)
		return
	# Un fil d'alarme actif : attendre qu'il s'éteigne.
	for w in g.wires:
		if g.cell(way[0]) in [w.a, w.b] and w.on and g.cell(g.pos) not in [w.a, w.b] and (g.wire_live(w) or g.wire_live(w, g.t + 0.45)):
			go(Vector2.ZERO)
			return
	# Se recentre dans la case avant de tourner.
	# Sur le parquet ciré, il vise là où il s'arrêtera.
	var slip: Vector2 = g.drift * g.drift.length() / 920.0
	var to: Vector2 = way[0] - g.pos - slip
	var here: Vector2 = g.center(g.cell(g.pos)) - g.pos - slip
	var step: Vector2 = way[0] - g.center(g.cell(g.pos))
	if absf(step.x) > absf(step.y):
		to.y = here.y
	else:
		to.x = here.x
	go(Vector2(signf(to.x) if absf(to.x) > 5.0 else 0.0, signf(to.y) if absf(to.y) > 5.0 else 0.0))
