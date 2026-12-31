extends "res://tests/bots/_dodge.gd"
## Prévoit la chute des bulles : évite, puis tire quand une bulle croisera le fil.

var dir := 0

func _at(b: Dictionary, s: float) -> Vector2:
	var r: float = g.R[b.s]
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

func _risk(d: int) -> float:
	var c := 0.0
	for b in g.balls:
		var s := 0.0
		while s < 0.9:
			var x := clampf(g.x + d * 265.0 * minf(s, 0.55), 24, 936)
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
	if g.hooks.size() == 0:
		for b in g.balls:
			var s := 0.05
			while s < 0.75:
				var p := _at(b, s)
				if absf(p.x - g.x - dir * 10.0) < g.R[b.s] and absf(p.y - (g.FLOOR - 60.0 - 640.0 * s)) < g.R[b.s] + 12.0:
					hold("accept")
					return
				s += 0.04
