extends "res://tests/bots/_dodge.gd"
## Tire, saute cratères et obstacles trop proches, s'écarte des bombes et des météores, attend les geysers, saute le pirate.

func tick(_f: int) -> void:
	info = "hits %d got %d/%d thief %s at %d/%d" % [g.hits, g.got, g.need, g.thief.get("hp"), g.bx(), g.goal]
	hold("accept", g.rules.gun != "beam" or not g.jam and g.heat < 0.85)
	# Durée d'un saut : sert à retomber après l'obstacle.
	var fly: float = 2.0 * g.JUMP / g.GRAVITY * g.SCROLL
	var hop := false
	for it in g.items:
		var d: float = it.x - g.bx()
		if it.k == "spring" or d < -20.0:
			continue
		var lead: float = minf(fly * 0.5, 62.0 + it.w * 0.35) * g.SCROLL / 235.0
		if it.k == "geyser":
			# Saute-t-on pendant qu'il souffle ? On n'y peut rien ; sinon on passe dessous ou dessus.
			lead = 0.0 if calm(it, d) else 95.0
		if g.rules.gun == "stomp" and it.k in ["rock", "boulder", "mole"]:
			lead = fly * 0.44
		if d < lead:
			hop = true
		break
	if not g.tail.is_empty() and g.tail.t > 1.3 and g.sx - g.tail.x < 130.0 and g.sx > g.tail.x:
		hop = true
	for q in g.gems:
		var d: float = q.x - g.bx()
		if d > 0.0 and q.y > 60.0:
			hop = hop or d < fly * 0.32
			break
	if hop and g.ground:
		tap("jump")
	elif g.rules.car == "double" and not g.ground and g.vy > 200.0 and g.air > 0 and landing_bad():
		tap("jump")
	# Rejoint l'endroit le plus proche où rien ne va tomber.
	var lands: Array = []
	for b in g.bombs:
		var a: float = 660.0 if b.has("low") else 240.0
		var tt: float = (-b.v.y + sqrt(b.v.y * b.v.y + a * maxf(0.0, g.y - 20 - b.p.y))) / (a / 2.0)
		if tt < 1.6:
			lands.append(b.p.x + b.v.x * tt)
	for m in g.meteors:
		lands.append(m.x - g.cam - g.SCROLL * m.t)
	var best := INF
	var home: float = 230.0 if g.thief.is_empty() else 410.0  # le voleur n'est à portée que de près
	var want: float = home
	for x in range(120, 441, 20):
		var c: float = absf(x - g.sx) + absf(x - home) * 0.1
		for l in lands:
			c += maxf(0.0, 62.0 - absf(l - x)) * 20.0
		for it in g.items:
			if it.k == "geyser" and it.x > g.bx() and it.x - g.bx() < 260.0 and not calm(it, it.x - g.bx()):
				c -= (230.0 - x) * 0.9
		if c < best:
			best = c
			want = x
	axis_x(signf(want - g.sx) if absf(want - g.sx) > 8 else 0.0)

## Le geyser sera-t-il au repos quand le buggy passera ?
func calm(it: Dictionary, d: float) -> bool:
	for off in [-34.0, 0.0, 34.0]:
		var q: float = fposmod(g.t + it.ph + maxf(0.0, d + off) / g.SCROLL, 3.0)
		if q > 1.95:
			return false
	return true

## Va-t-on retomber sur un cratère ou un obstacle ?
func landing_bad() -> bool:
	var h: float = g.ground_y(g.bx()) - g.y
	var tt: float = (-g.vy + sqrt(g.vy * g.vy + 2.0 * g.GRAVITY * maxf(0.0, h))) / g.GRAVITY
	var x: float = g.bx() + g.SCROLL * tt
	return h < 40.0 and g.items.any(func(it): return it.k != "spring" and absf(it.x - x) < it.w / 2.0 + 22.0)
