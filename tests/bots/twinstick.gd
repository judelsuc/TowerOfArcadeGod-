extends "res://tests/bots/_dodge.gd"
## Recule devant la foule et tire à la souris sur l'ennemi le plus proche.

func tick(f: int) -> void:
	var th: Array = []
	var near := {}
	for e in g.foes:
		var r: float = g.KINDS[e.kind][2]
		th.append([e.p, (g.pos - e.p).normalized() * g.KINDS[e.kind][0], r + 50.0])
		if near.is_empty() or e.p.distance_to(g.pos) < near.p.distance_to(g.pos):
			near = e
	for s in g.shots:
		th.append([s.p, s.v, 26.0])
	var want := Vector2(480, 285)
	for i in g.items:
		want = i.p
	go(best_dir(f, g.pos, 230.0, want, th, g.ARENA.grow(-14), 0.9))
	if near.is_empty():
		if mouse_down:
			button(false)
		hold("accept", false)
		return
	if f % 6 == 0:
		move_mouse(at(near.p))
		if not mouse_down:
			button(true)
	hold("accept", near.p.distance_to(g.pos) < 120.0)
	info = "hp %d/%d" % [g.hp, g.max_hp]
