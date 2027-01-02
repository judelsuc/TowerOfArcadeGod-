extends "res://tests/grid_bot.gd"
## Va à l'orange la plus proche loin des monstres, lance la balle quand un monstre est dans l'axe.

func _reach() -> Dictionary:
	# Distance (en pas de monstre) de chaque case de galerie au monstre le plus proche.
	var out := {}
	for f in g.foes:
		var d := distances(f.cell, func(c, _n): return g.open.has(c) and not g.cake_at(c), 7)
		for c in d:
			out[c] = mini(out.get(c, 99), d[c])
		if f.digger:
			for y in range(-5, 6):
				for x in range(-5, 6):
					out[f.cell + Vector2i(x, y)] = mini(out.get(f.cell + Vector2i(x, y), 99), absi(x) + absi(y))
	return out

var still := 0        # images passées dans la même case : au-delà, il ose davantage
var last := Vector2i.ZERO
var left := 0
var bold := false
var hungry := 0      # images depuis la dernière orange

func _under_cake(c: Vector2i) -> bool:
	for k in g.cakes:
		if g.rules.cakes == "boom" and k.state != "rest":
			var land: Vector2i = k.cell
			while g.inside(land + Vector2i.DOWN) and g.open.has(land + Vector2i.DOWN):
				land.y += 1
			if Vector2(c - land).length() < 2.4:
				return true
		if k.cell.x == c.x and c.y > k.cell.y and k.state != "rest":
			return true
		if not bold and k.cell == c - Vector2i(0, 2):
			return true
	return false

func _gap(c: Vector2i) -> float:
	var out := 99.0
	for f in g.foes:
		out = minf(out, minf(Vector2(c - f.cell).length(), Vector2(c - f.from).length() + 0.5))
	return out

func tick(_f: int) -> void:
	if g.dead_t > 0.0:
		go(Vector2i.ZERO)
		return
	var here: Vector2i = g.near_cell(g.me)
	var foe := _reach()
	still = (still + 1) % 260 if here == last else 0
	last = here
	hungry = (hungry + 1) % 900 if g.fruits.size() == left else 0
	left = g.fruits.size()
	bold = still > 80 or hungry > 280
	var daring: float = 0.35 if bold else 0.5 if g.rules.foes == "diggers" else 0.7
	var margin: float = 0.6 if bold else 1.5
	if hungry > 560:
		daring = 0.0
	if g.me.t < 1.0 and here == g.me.cell and g.fruits.has(here):
		return   # finir le pas : l'orange n'est cueillie qu'à l'arrivée
	if g.ball_ready() and g.freeze_t <= 0.0 and (hungry < 280 or foe.get(here, 99) < 3):
		for d in DIRS:
			for i in range(1, 6):
				var c: Vector2i = here + d * i
				if not g.inside(c) or g.cake_at(c) or (not g.open.has(c) and (g.rules.ball != "drill" or i > 4)):
					break
				if g.foes.any(func(f): return f.cell == c or f.from == c):
					if g.face == d:
						go(Vector2i.ZERO)
						tap("accept")
					elif _under_cake(here + d):
						break   # se tourner ferait un pas sous un gâteau qui tremble
					else:
						go(d)
					return
	var safe := func(c, n):
		if g.rules.ball == "none" and g.cream.has(c):
			n += 2
		return g.inside(c) and not g.cake_at(c) and not _under_cake(c) and (g.freeze_t > 0.0 or foe.get(c, 99) > n * daring + margin)
	var hunt: bool = g.rules.goal == "hunt" and g.ball_ready()
	# Sans oranges : se poster dans l'axe d'un monstre.
	var post := func(c):
		for d in DIRS:
			for i in range(2, 6):
				if not g.open.has(c + d * i) or not g.open.has(c + d * (i - 1)) or g.cake_at(c + d * i):
					break
				if g.foes.any(func(f): return f.cell == c + d * i):
					return true
		return false
	var way := path(here, post if hunt else func(c): return g.fruits.has(c), safe)
	if way.is_empty() or _under_cake(here) or not bold and (foe.get(here, 99) <= 2 and g.freeze_t <= 0.0):
		# Fuir vers la case la plus sûre des environs.
		var best := here
		var top := -1.0
		var reach := distances(here, safe, 6)
		for c in reach:
			var v: float = foe.get(c, 12) - reach[c] * 0.2
			if v > top:
				top = v
				best = c
		way = path(here, func(c): return c == best, safe) if best != here else way
	if way.is_empty() and (foe.get(here, 99) <= 3 or _under_cake(here)):
		# Acculé : un pas, même en creusant, du côté qui éloigne le plus.
		var top := _gap(here) - (5.0 if _under_cake(here) else 0.0)
		for d in DIRS:
			var c: Vector2i = here + d
			if g.inside(c) and not g.cake_at(c) and not _under_cake(c) and _gap(c) > top:
				top = _gap(c)
				way = [c]
	if way.is_empty() and g.rules.foes == "mimes" and still > 60:
		# Ils ne bougent que si l'on bouge : un pas de côté pour débloquer la partie.
		var opts := DIRS.filter(func(d): return g.inside(here + d) and not g.cake_at(here + d) and not _under_cake(here + d))
		if opts:
			way = [here + opts[hungry % opts.size()]]
	if way and g.me.t < 1.0 and g.me.cell != here:
		return
	go(way[0] - here if way else Vector2i.ZERO)
