extends "res://tests/bots/_dodge.gd"
## Tire sur les bandits après un temps de réaction humain, d'abord sur la dynamite et les voleurs. Recharge aux moments calmes, attend le signal des duels.

var next := 0

func shoot(p: Vector2, f: int) -> void:
	move_mouse(at(p))
	button(true)
	next = f + 26

func tick(f: int) -> void:
	info = "hp %d" % g.hp
	if mouse_down:
		button(false)
	if f < next:
		return
	var clip: int = g.CLIP[g.rules.gun]
	if g.ammo == 0 or (g.targets.is_empty() and g.ammo < clip and g.dynas.is_empty()):
		tap("accept")
		next = f + 10 + int(g.RELOAD[g.rules.gun] * 60.0)
		return
	if not g.duel.is_empty():
		if g.duel.t > g.duel.go + 0.3 and g.targets and g.targets[0].down < 0.0:
			shoot(g.body_pos(g.targets[0]) + Vector2(0, -32), f)
		return
	for d in g.dynas:
		if d.t > 0.45:
			shoot(g.dyna_pos(d), f)
			return
	var best := {}
	for t in g.targets:
		if t.bandit and t.down < 0.0 and t.t > 0.45 and (best.is_empty() or t.dur - t.t < best.dur - best.t):
			best = t
			if t.s.k == "run":
				break
	if best.is_empty():
		return
	var p: Vector2 = g.body_pos(best) + Vector2(0, -34)
	if best.hostage:
		p.x += best.side * (4 if g.rules.gun != "shotgun" else 40)
	elif g.rules.gun == "shotgun":  # s'écarte des innocents voisins
		for t in g.targets:
			if not t.bandit and t.down < 0.0 and absf(g.body_pos(t).x - p.x) < 110.0:
				p.x += 20.0 * signf(p.x - g.body_pos(t).x)
	shoot(p, f)
