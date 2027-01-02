extends "res://tests/bots/_dodge.gd"
## S'aligne sur l'ennemi le plus proche en esquivant, vise par ricochet avec les tirs en biais, passe les portes.

func tick(f: int) -> void:
	var th: Array = []
	var want := Vector2(150, 270)
	var near := INF
	for e in g.foes:
		var v := Vector2(-g.speed, 0)
		if e.kind == 4:
			v = e.v if e.v != Vector2.ZERO else (g.ship - e.p).normalized() * (300.0 if e.cd < 0.5 else 1.0)
		elif e.kind == 5:
			v = e.v
		th.append([e.p, v, 45.0])
		if e.p.x > g.ship.x + 40 and e.p.x < near:
			near = e.p.x
			want.y = aim(e.p)
	var wall: Array = g.foes.filter(func(e: Dictionary) -> bool: return e.kind == 6 and e.p.x > g.ship.x - 30 and e.p.x < g.ship.x + 380)
	if not wall.is_empty():
		want.y = hole(wall)
	for s in g.shots:
		th.append([s.p, s.v, 26.0])
	for r in g.rocks:
		th.append([r.p, r.v, r.r + 22.0])
	if not g.boss.is_empty():
		want.y = aim(g.boss.p)
		if g.rules.field == "rocks":
			want.x = 420.0
	for c in g.capsules:
		want = c
	for q in g.gates:
		if q.ok == 0 and q.p.x > g.ship.x and q.p.x < g.ship.x + 520.0:
			want = Vector2(150, q.p.y)
			break
	var here: Vector2 = g.gap(g.ship.x)
	var next: Vector2 = g.gap(g.ship.x + 40)
	var a := Vector2(maxf(50, maxf(here.x, next.x) + 34), minf(510, minf(here.y, next.y) - 34))
	if g.ship.y < a.x or g.ship.y > a.y:
		go(Vector2(0, signf((a.x + a.y) * 0.5 - g.ship.y)))
	else:
		go(best_dir(f, g.ship, 270.0, want, th, Rect2(30, a.x, 900, a.y - a.x)))
	hold("accept")

## Milieu de la plus grande brèche du mur le plus proche.
func hole(wall: Array) -> float:
	var x := INF
	for e in wall:
		x = minf(x, e.p.x)
	var room: Vector2 = g.gap(x)
	var ys: Array = wall.filter(func(e: Dictionary) -> bool: return e.p.x < x + 20).map(func(e: Dictionary) -> float: return e.p.y)
	ys.append_array([maxf(room.x, 15), minf(room.y, 525)])
	ys.sort()
	var best := 0
	for i in ys.size() - 1:
		if ys[i + 1] - ys[i] > ys[best + 1] - ys[best]:
			best = i
	return (ys[best] + ys[best + 1]) * 0.5

## Hauteur d'où le tir touche la cible : en face, ou à côté si les tirs partent en biais.
func aim(p: Vector2) -> float:
	if g.rules.gun != "bounce" or g.power % 2 == 0:
		return p.y
	var d: float = tan(0.5) * (p.x - g.ship.x - 30.0)
	var room: Vector2 = g.gap(g.ship.x)
	var ys: Array = [p.y - d, p.y + d, -p.y + d, 1080.0 - p.y - d].filter(func(y: float) -> bool: return y > maxf(60, room.x + 40) and y < minf(500, room.y - 40))
	ys.sort_custom(func(x: float, y: float) -> bool: return absf(x - g.ship.y) < absf(y - g.ship.y))
	return ys[0] if not ys.is_empty() else p.y
