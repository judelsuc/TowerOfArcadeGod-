extends "res://tests/bots/_dodge.gd"
## Chasse le char le plus proche du drapeau ; tire dès qu'une cible est dans l'axe.

func _free(a: Vector2i, b: Vector2i) -> bool:
	var d := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
	var c := a + d
	while c != b:
		if g.at(c) == 2 or c == g.BASE:
			return false
		c += d
	return true

func _path(from: Vector2i, to: Vector2i) -> Vector2i:
	var dist := {to: 0}
	var todo := [to]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_front()
		for d in g.DIRS:
			var n: Vector2i = c + d
			if g.at(n) in [2, 5] or n == g.BASE or n == g.BASE + Vector2i(0, -1):
				continue
			var k: int = dist[c] + (4 if g.at(n) in [1, 4] else 1)
			if k < dist.get(n, 999):
				dist[n] = k
				todo.append(n)
	var best := Vector2i.ZERO
	var bd := 999
	for d in g.DIRS:
		if dist.get(from + d, 999) < bd:
			bd = dist[from + d]
			best = d
	return best

func tick(f: int) -> void:
	info = "lives %d kills %d/%d flag %d" % [g.lives, g.kills, g.total, g.flag]
	if f % 4:
		return
	var here: Vector2i = g.cell(g.me.p)
	var move := Vector2i.ZERO
	var shoot := false
	# Obus qui arrive dans l'axe : lui tirer dessus.
	for s in g.shells:
		var to: Vector2 = g.me.p - s.p
		if not s.mine and to.dot(s.d) > 0.0 and absf(to.dot(s.d.orthogonal())) < 24.0 and to.length() < 230.0:
			move = -Vector2i(s.d)
			shoot = true
	if not shoot:
		var best = null
		var bc := INF
		for e in g.foes:
			var ec: Vector2i = g.cell(e.p)
			var c: float = g.field.get(ec, 40) + e.p.distance_to(g.me.p) / 40.0
			if (ec.x == here.x or ec.y == here.y) and _free(here, ec):
				c -= 30.0
			if c < bc:
				bc = c
				best = ec
		if g.rules.goal == "steal" and bc > -18.0:
			best = g.BASE if g.carry else g.loot
		if best != null and best != here:
			if (best.x == here.x or best.y == here.y) and _free(here, best) and best != g.BASE and not (g.rules.goal == "steal" and best == g.loot):
				move = Vector2i(signi(best.x - here.x), signi(best.y - here.y))
				shoot = true
			else:
				move = _path(here, best)
				shoot = g.at(here + move) in [1, 4] or g.at(here + move * 2) == 1
		elif g.star != null:
			move = _path(here, g.cell(g.star))
		if move == Vector2i(0, 1) and here.x == g.BASE.x:
			shoot = false  # jamais vers son propre drapeau
	for e in g.foes:
		if e.p.distance_to(g.me.p) < 60.0:
			var to: Vector2 = e.p - g.me.p
			move = Vector2i(int(signf(to.x)), 0) if absf(to.x) > absf(to.y) else Vector2i(0, int(signf(to.y)))
			shoot = true
	if shoot and g.me.d == move and g.foes.any(func(e): return e.p.distance_to(g.me.p) < 170):
		move = Vector2i.ZERO
	# N'entre pas dans une rue où un obus va passer.
	for s in g.shells:
		var next := Vector2(g.me.p) + Vector2(move) * 24.0
		var to: Vector2 = next - s.p
		if not s.mine and move != Vector2i.ZERO and absf(Vector2(move).dot(s.d)) < 0.1 and to.dot(s.d) > -10.0 and to.dot(s.d) < 190.0 and absf(to.dot(s.d.orthogonal())) < 26.0:
			move = Vector2i.ZERO
	if g.rules.map == "ice" and shoot and g.me.d == move:
		move = Vector2i.ZERO
	go(Vector2(move))
	hold("accept", shoot and (g.me.d == move or move == Vector2i.ZERO))
