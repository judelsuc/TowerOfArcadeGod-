extends BotBase
## Se met à la hauteur de l'ennemi le plus proche et frappe ; ramasse, lance, saute un peu.

func tick(f: int) -> void:
	var p = g.player
	var goal = null
	var best := INF
	var foe := false
	for e in g.foes:
		if e.hp > 0.0 and not e.m.down:
			var d: float = Vector2(e.m.feet.x, e.m.ground).distance_to(Vector2(p.feet.x, p.ground))
			if d < best:
				best = d
				goal = Vector2(e.m.feet.x, e.m.ground)
				foe = true
	if goal == null or best > 260.0:
		for it in g.items:
			if it.pos.x < g.cam + 50.0:
				continue
			if it.type != "food" and g.held == "" or it.type == "food" and g.player_hp < g.player_max_hp * 0.8:
				goal = it.pos
				foe = false
		if goal == null:
			for c in g.crates:
				if absf(c.pos.x - p.feet.x) < 300.0 and c.pos.x > g.cam + 60.0:
					goal = c.pos
					foe = true
	if goal == null:
		axis_x(1.0 if g.cam_goal > g.cam else 0.0)
		axis_y(0)
		if f % 200 == 0:
			tap("b")
		return
	var d: Vector2 = goal - Vector2(p.feet.x, p.ground)
	axis_y(d.y if absf(d.y) > 8.0 else 0.0)
	var reach := 60.0 if foe else 6.0
	if absf(d.x) > reach or signf(d.x) != p.facing:
		axis_x(d.x)
	else:
		axis_x(0)
	if foe and absf(d.y) < 20.0 and f % 5 == 0:
		if g.held != "" and absf(d.x) > 150.0 and g.held_hits <= 2:
			tap("c")
		elif absf(d.x) < 80.0 and signf(d.x) == p.facing:
			tap("c" if f % 4 == 0 and g.held == "" else "accept")
	# une caisse barre le chemin : on la casse
	if f % 20 == 0:
		for c in g.crates:
			if absf(c.pos.x - p.feet.x) < 70.0 and absf(c.pos.y - p.ground) < 20.0 and signf(c.pos.x - p.feet.x) == p.facing:
				tap("accept")
