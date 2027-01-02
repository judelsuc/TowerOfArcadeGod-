extends "res://tests/bots/_dodge.gd"
## Prévoit la chute des bulles : évite, puis tire quand une bulle croisera le fil.

var dir := 0

func _at(b: Dictionary, s: float) -> Vector2:
	var r: float = g.R[b.s]
	if g.rules.balls == "hex":
		var q: Vector2 = b.p + b.v * s
		q.x = _fold(q.x, r, 960.0 - r)
		q.y = _fold(q.y, 34.0 + r, g.FLOOR - r)
		return q
	var p: Vector2 = b.p + b.v * s + Vector2(0, 0.5 * g.GRAV * s * s)
	if p.y > g.FLOOR - r:
		# Rebond : temps du choc, puis nouvelle parabole.
		var h: float = g.FLOOR - r - b.p.y
		var th: float = (-b.v.y + sqrt(maxf(0.0, b.v.y * b.v.y + 2.0 * g.GRAV * h))) / g.GRAV
		var u: float = s - th
		p.y = g.FLOOR - r - sqrt(2.0 * g.GRAV * g.HIGH[b.s]) * u + 0.5 * g.GRAV * u * u
	if p.x < r:
		p.x = 2.0 * r - p.x
	elif p.x > 960 - r:
		p.x = 2.0 * (960 - r) - p.x
	return p

## Repli d'une ligne droite entre deux murs.
func _fold(v: float, lo: float, hi: float) -> float:
	if v < lo:
		return 2.0 * lo - v
	return 2.0 * hi - v if v > hi else v

## Où sera le joueur dans s secondes s'il tient la direction d.
func _me(d: int, s: float) -> float:
	var run := minf(s, 0.55)
	var go_x: float = d * 265.0 * run
	if g.rules.place == "ice":
		go_x = g.vx * s + clampf(d * 300.0 - g.vx, -430.0 * s, 430.0 * s) * s * 0.5
	return clampf(g.x + go_x + g.gust * 95.0 * s, 24, 936)

func _risk(d: int) -> float:
	var c := 0.0
	for b in g.balls:
		var s := 0.0
		while s < 0.9:
			var x := _me(d, s)
			var p := _at(b, s)
			var q := Vector2(clampf(p.x, x - 7, x + 7), clampf(p.y, g.FLOOR - 70, g.FLOOR))
			var gap = q.distance_to(p) - g.R[b.s]
			if gap < 10.0:
				c += (1.3 - s) * 30.0
			elif gap < 30.0:
				c += (30.0 - gap) * 0.1
			s += 0.06
	return c

func tick(f: int) -> void:
	info = "land %d lives %d balls %d" % [g.land, g.lives, g.balls.size()]
	if f % 5:
		return
	hold("accept", false)
	if g.balls.is_empty() or g.ready_t > 0.0:
		axis_x(0)
		return
	# Bulle la plus proche, et où passer sous elle.
	var want := 480.0
	var best := INF
	for b in g.balls:
		var p := _at(b, 0.45)
		var c = absf(p.x - g.x) + b.p.y * -0.1
		if c < best:
			best = c
			want = p.x
	for q in g.gifts:
		if absf(q.p.x - g.x) < 200.0:
			want = q.p.x
	var low := INF
	var pick := 0
	for d in [0, -1, 1]:
		var c := _risk(d) + absf(clampf(g.x + d * 60.0, 24, 936) - want) * 0.02 + (0.3 if d != dir else 0.0)
		if c < low:
			low = c
			pick = d
	dir = pick
	axis_x(dir)
	if g.hooks.size() < g._max_hooks() and g.fire_cd <= 0.0:
		for b in g.balls:
			var s := 0.05
			while s < 0.75:
				var p := _at(b, s)
				var lean: float = 0.24 * (g.FLOOR - 60.0 - p.y) if g.rules.gun == "fork" else 0.0
				if minf(absf(p.x - g.x - dir * 10.0 - lean), absf(p.x - g.x - dir * 10.0 + lean)) < g.R[b.s] and absf(p.y - (g.FLOOR - 60.0 - g.SHOT[g.rules.gun] * s)) < g.R[b.s] + 12.0:
					hold("accept")
					return
				s += 0.04
		# Aucune bulle à portée sous le mur : ouvrir une brèche.
		if g.rules.place == "bricks" and g.balls.all(func(b: Dictionary) -> bool: return b.p.y < 300.0) and g.blocks.any(func(r: Rect2) -> bool: return g.x > r.position.x and g.x < r.end.x):
			hold("accept")
