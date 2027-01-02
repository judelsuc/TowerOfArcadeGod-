extends BotBase
## Saute les obstacles, monte sur les barres, place des figures à chaque saut, s'équilibre.
## Suit la liste imposée, change de figure si le jury se lasse, attrape les lettres.

const WAYS := {"flip": "", "shove": "left", "heel": "right", "back": "up", "grab": "down"}
var n := 0

func tick(_f: int) -> void:
	for k in ["up", "down", "left"]:
		hold(k, false)
	if g.state == "grind":
		var lean: float = g.bal + g.bal_v * 0.35
		axis_x(-signf(lean) if absf(lean) > 0.12 else 0.0)
		if g.px > g.grind.b.x - 25.0:
			tap("accept")
		return
	if g.state == "ride":
		axis_x(1.0)
		var jump := false
		for r in g.rails:
			var d: float = r.a.x - g.px
			if d > 0.0 and d < g.vx * 0.36 and d > g.vx * 0.2:
				jump = true
		for o in g.obs:
			var d: float = o.x - g.px
			if o.hit == 0.0 and d > 40.0 and d < g.vx * 0.36:
				jump = true
		for l in g.letters:
			var d: float = l.x - g.px
			jump = jump or (not l.got and d > 0.0 and absf(d - g.vx * 0.4) < 12.0)
		# rien devant : figure sur le plat
		if not jump and int(g.time * 10.0) % 14 == 0 and g.slope(g.px + 200.0) == 0.0 and g.slope(g.px) == 0.0:
			var free := true
			for o in g.obs:
				if o.x > g.px and o.x < g.px + g.vx * 1.3:
					free = false
			for r in g.rails:
				if r.b.x > g.px and r.a.x < g.px + g.vx * 1.3:
					free = false
			for l in g.letters:
				if not l.got and l.x > g.px and l.x < g.px + g.vx * 1.3:
					free = false
			jump = free
		if jump:
			tap("accept", 12)
		return
	if g.state != "air":
		return
	# temps avant de toucher le sol
	var drop: float = maxf(0.0, g.gy(g.px + 120.0) - g.py)
	var land: float = (sqrt(g.vy * g.vy + 2.0 * g.grav * drop) - g.vy) / g.grav
	for r in g.rails:
		var at: float = g.px + g.vx * maxf(land, 0.1)
		if at > r.a.x and g.px < r.b.x and g.py < r.a.y:
			land -= 0.08
	if g.trick != "":
		return
	if g.spare and g.vy > 60.0 and land > 0.12 and g.grind.is_empty() and g.rules.rule in ["pairs", "list"]:
		tap("accept", 3)
		return
	var way := ""
	if g.rules.rule == "list" and g.done < g.orders.size():
		way = g.orders[g.done]
	else:
		way = ["flip", "heel", "grab"][n % 3]
	if land > g.TRICKS[way][2] + 0.06:
		hold("right", way == "heel")
		if WAYS[way] != "":
			hold(WAYS[way], true)
		tap("b")
		n += 1
