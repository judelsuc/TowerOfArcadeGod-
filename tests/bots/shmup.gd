extends "res://tests/bots/_dodge.gd"
## S'aligne sur l'ennemi le plus proche en esquivant.

func tick(f: int) -> void:
	var th: Array = []
	var want := Vector2(150, 270)
	var near := INF
	for e in g.foes:
		th.append([e.p, Vector2(-g.speed, 0), 45.0])
		if e.p.x > g.ship.x + 40 and e.p.x < near:
			near = e.p.x
			want.y = e.p.y
	for s in g.shots:
		th.append([s.p, s.v, 26.0])
	if not g.boss.is_empty():
		want.y = g.boss.p.y
	for c in g.capsules:
		want = c
	go(best_dir(f, g.ship, 270.0, want, th, Rect2(30, 50, 900, 460)))
	hold("accept")
