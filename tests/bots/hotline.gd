extends "res://tests/bots/_dodge.gd"
## Avance vers l'ennemi le plus proche ; en vue, s'arrête, vise au doigt et tire en se décalant.

var seen := 0

func tick(f: int) -> void:
	info = "hp %d lvl %d foes %d" % [g.hp, g.level, g.foes.size()]
	if f % 4:
		return
	var best = null
	var bd := 460.0
	for e in g.foes:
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
	if g.foes.is_empty():
		way = g.path(g.pos, goal)
	if way.is_empty():
		go((goal - g.pos).sign() if g.foes.is_empty() else Vector2.ZERO)
		return
	# Se recentre dans la case avant de tourner.
	var to: Vector2 = way[0] - g.pos
	var here: Vector2 = g.center(g.cell(g.pos)) - g.pos
	var step: Vector2 = way[0] - g.center(g.cell(g.pos))
	if absf(step.x) > absf(step.y):
		to.y = here.y
	else:
		to.x = here.x
	go(Vector2(signf(to.x) if absf(to.x) > 5.0 else 0.0, signf(to.y) if absf(to.y) > 5.0 else 0.0))
