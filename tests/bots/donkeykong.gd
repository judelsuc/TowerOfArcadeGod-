extends BotBase
## Quatre tableaux. Poutres : va d'échelle en échelle, saute les tonneaux au bon moment, attend si un tonneau tombe sur l'échelle.

func _danger(r: Rect2) -> bool:
	for b in g.barrels:
		if r.has_point(b.pos):
			return true
	return false

## Banane à prendre à cet étage, ou rien.
func _banana(all := false):
	var best = null
	for b in g.bananas:
		if (b.f == g.level or all) and (best == null or absf(b.pos.x - g.feet.x) < absf(best.pos.x - g.feet.x)):
			best = b
	return best

func _near_foe() -> bool:
	if g.board == null:
		return g.barrels.any(func(b): return absf(b.pos.x - g.feet.x) < 90 and absf(b.pos.y - g.feet.y) < 50)
	return _foes().any(func(q): return absf(q.pos.x - g.feet.x) < 90 and absf(q.pos.y - g.feet.y) < 50)

func tick(_f: int) -> void:
	# Une noix de coco ou le feu follet arrive là où l'on attend : faire un pas de côté.
	if g.ladder == null and g.on_ground and g.hammer <= 0.0 and g.board == null or g.board != null and g.board.kind != "lifts" and g.ladder == null and g.on_ground:
		for c in g.cocos:
			if absf(c.x - g.feet.x) < 26 and c.t < 0.5 and absf(g.vel.x) < 60:
				var d := -1.0 if c.x > g.feet.x else 1.0
				if g.on_floor(g.level, g.feet.x + d * 40.0):
					axis_y(0)
					axis_x(d)
					return
	if g.wisp != Vector2.INF and g.ladder == null and g.on_ground and g.hammer <= 0.0 and not _near_foe():
		var w: Vector2 = g.wisp - g.feet
		if absf(w.x) < 56 and w.y > -66 and w.y < 20:
			var d := signf(w.x) if w.x != 0.0 else 1.0
			if w.y > -24 and g.on_floor(g.level, g.feet.x + d * 84.0):
				axis_y(0)
				axis_x(d)
				if g.vel.x * d > 100 or absf(w.x) < 34:
					tap("b", 3)
				return
			elif g.on_floor(g.level, g.feet.x - d * 20.0):
				axis_y(0)
				axis_x(-d)
				return
	if g.wisp != Vector2.INF and g.ladder != null and absf(g.wisp.x - g.feet.x) < 40 and absf(g.wisp.y - g.feet.y + 12) < 70:
		axis_x(0)
		axis_y(1 if g.wisp.y < g.feet.y - 12 else -1)   # sur l'échelle : s'éloigner du feu follet
		return
	if g.board == null:
		_girders()
	elif g.board.kind == "lifts":
		_lifts()
	else:
		_floors()

func _girders() -> void:
	var p: Vector2 = g.feet
	axis_y(0)
	if g.ladder != null:
		axis_x(0)
		# Un tonneau en haut : redescendre un peu ou attendre.
		var top: float = g.fy(g.ladder.f + 1, p.x)
		var wait := false
		for b in g.barrels:
			if b.f == g.ladder.f + 1 and not b.fall and p.y - top < 62:
				var d: float = 1.0 if b.f % 2 == 0 else -1.0
				var dist: float = (p.x - b.pos.x) * d
				if dist > -16 and dist < 100:
					wait = true
		axis_y(0 if wait and p.y - top > 22 else -1)
		if wait and p.y - top > 22 and p.y - top < 38:
			axis_y(1)
		return
	if g.level == 5:
		axis_x(signf(g.lady.x - p.x))
		return
	var best = null
	for l in g.ladders:
		if l.f == g.level and not l.broken and (best == null or absf(l.x - p.x) < absf(best.x - p.x)):
			best = l
	var dir := signf(best.x - p.x)
	var fruit = _banana()
	if fruit != null:
		best = {"x": fruit.pos.x}
		dir = signf(best.x - p.x)
	if not g.on_ground:
		axis_x(signf(g.vel.x) if absf(g.vel.x) > 20 else 0.0)
		return
	if g.hammer > 0.0:
		axis_x(dir if absf(best.x - p.x) > 8 else 0.0)
		return
	for b in g.barrels:
		if b.fall and b.to == g.level and absf(b.pos.x - p.x) < 40:
			axis_x(-signf(b.pos.x - p.x) if b.pos.x != p.x else 1.0)
			return
		if b.f != g.level or b.fall:
			continue
		var v: float = 140.0 * (1.0 if b.f % 2 == 0 and b.f > 0 else -1.0)
		var dx: float = b.pos.x - p.x
		var close: float = -(v - g.vel.x) * signf(dx)
		if close <= 0:
			continue
		# Le milieu du saut doit tomber sur le tonneau.
		var t := absf(dx) / close
		if t < 0.3:
			tap("b", 3)
			return
	if absf(best.x - p.x) < 9 and fruit == null:
		axis_x(0)
		var bar := Rect2(p.x - 16, g.fy(g.level + 1, p.x) - 40, 32, 90)
		if not _danger(bar):
			axis_y(-1)
	else:
		axis_x(dir)

# --- Tapis et rivets : plus court chemin d'échelle en échelle ---

func _foes() -> Array:
	var r: Array = g.board.fires.duplicate()
	if g.board.kind == "belts":
		r += g.board.pans
	if g.board.kind == "lifts":
		r += g.board.springs
	return r

## Vitesse horizontale d'un piège.
func _speed(q: Dictionary) -> float:
	if q.has("ladder"):
		return q.d * 45.0 if q.ladder == null else 0.0
	return g.board.belt(q.f, q.pos.x) if g.board.kind == "belts" else 150.0

## Kong barre le dernier étage des rivets.
func _blocked(f: int, a: float, b: float) -> bool:
	return g.board.kind == "rivets" and f == 4 and signf(a - 480) != signf(b - 480)

## Renvoie [coût, échelle à prendre ou null] pour aller de (f, x) à (tf, tx).
func _route(f: int, x: float, tf: int, tx: float) -> Array:
	var dist := [{"f": f, "x": x, "c": 0.0, "first": null}]
	var seen := []
	while not dist.is_empty():
		dist.sort_custom(func(a, b): return a.c < b.c)
		var n: Dictionary = dist.pop_front()
		if n.get("goal", false):
			return [n.c, n.first]
		if n.f == tf and not _blocked(tf, n.x, tx):
			dist.append({"goal": true, "f": tf, "x": tx, "c": n.c + absf(n.x - tx), "first": n.first})
		for l in g.ladders:
			if l.broken or (l.f != n.f and l.to != n.f) or _blocked(n.f, n.x, l.x):
				continue
			var key := [l.f, l.x, n.f]
			if key in seen:
				continue
			seen.append(key)
			var other: int = l.to if l.f == n.f else l.f
			dist.append({"f": other, "x": l.x, "c": n.c + absf(n.x - l.x) + 140.0, "first": n.first if n.first != null else l})
	return [INF, null]

func _floors() -> void:
	var p: Vector2 = g.feet
	axis_y(0)
	if g.ladder != null:
		_on_ladder(p)
		return
	if not g.on_ground:
		axis_x(signf(g.vel.x) if absf(g.vel.x) > 20 else 0.0)
		return
	var best := [INF, null]
	var tx := 0.0
	if g.board.kind == "rivets":
		for r in g.board.rivets:
			if r.on and not r.loose:
				var way := _route(g.level, p.x, r.f, r.x)
				if way[0] < best[0]:
					best = way
					tx = r.x
	else:
		best = _route(g.level, p.x, g.goal_f, g.lady.x)
		tx = g.lady.x
	if not g.bananas.is_empty():
		for f in g.bananas:
			if g.rules.goal == "bananas" or f.f == g.level:
				var way := _route(g.level, p.x, f.f, f.pos.x)
				if way[0] < best[0] or g.rules.goal == "bananas" and not f.get("x", false) and tx == g.lady.x:
					best = way
					tx = f.pos.x
	if best[1] == null:
		_walk(tx, 2.0)
		return
	var l: Dictionary = best[1]
	if absf(l.x - p.x) > 9:
		_walk(l.x, 8.0)
		return
	axis_x(0)
	if g.hammer > 0.0 or l.get("off", false):
		_dodge()
		return
	# Personne sur l'échelle ni à son autre bout ?
	var up: bool = l.f == g.level
	var y: float = g.fy(l.to if up else l.f, l.x)
	for q in _foes():
		var dx: float = q.pos.x - l.x
		if q.get("ladder") == l or (absf(q.pos.y - y) < 30 and absf(dx + _speed(q) * 0.8) < 60) or (absf(q.pos.y - y) < 30 and absf(dx) < 40):
			_dodge()
			return
	_up = up
	axis_y(-1 if up else 1)

func _on_ladder(p: Vector2) -> void:
	axis_x(0)
	var l: Dictionary = g.ladder
	var up := _up
	var y: float = g.fy(l.to if up else l.f, l.x)
	for q in _foes():
		if q.f != (l.to if up else l.f):
			continue
		var dx: float = q.pos.x - l.x
		if absf(q.pos.y - y) < 30 and absf(p.y - y) < 66 and absf(p.y - y) > 18:
			var coming := absf(dx) < 34 or (dx * _speed(q) < 0 and absf(dx) < 34 + absf(_speed(q)))
			if coming:
				axis_y((1 if up else -1) if absf(p.y - y) < 48 else 0)
				return
	axis_y(-1 if up else 1)

var _up := true

## Attend sur place en évitant ce qui arrive.
func _dodge() -> void:
	for q in _foes():
		if q.f == g.level and q.get("ladder") == null and not q.get("fall", false):
			var dx: float = q.pos.x - g.feet.x
			if absf(dx) < 62 and dx * _speed(q) <= 0.0:
				axis_x(signf(dx))
				if absf(dx) < 52:
					tap("b", 3)
				return
			if absf(dx) < 40:
				axis_x(-signf(dx))
				return

## Marche vers x : saute les trous et les pièges.
func _walk(x: float, near: float) -> void:
	var p: Vector2 = g.feet
	var dir := signf(x - p.x)
	if absf(x - p.x) <= near:
		axis_x(0)
		return
	axis_x(dir)
	for q in _foes():
		if q.f != g.level or q.get("ladder") != null or q.get("fall", false):
			continue
		var dx: float = q.pos.x - p.x
		if signf(dx) != dir or g.hammer > 0.0:
			continue
		var own: float = g.board.belt(g.level, p.x) if g.board.kind == "belts" else 0.0
		var rel: float = 145.0 + own * dir - _speed(q) * dir
		if absf(dx) < 80 and _speed(q) * dir > 0.0 and q.has("ladder"):
			axis_x(0 if absf(dx) > 45 else -dir)   # il s'éloigne : le laisser partir
			return
		if absf(dx) < rel * 0.31:
			# Pas de saut qui retomberait dans un trou.
			if g.on_floor(g.level, p.x + dir * 87.0):
				tap("b", 3)
			else:
				axis_x(-dir)
			return
	for q in _foes():
		if q.get("ladder") != null and q.to == g.level and (q.pos.x - p.x) * dir > 0 and absf(q.pos.x - p.x) < 62 and absf(q.pos.y - p.y) < 75 and g.hammer <= 0.0:
			axis_x(0 if absf(q.pos.x - p.x) > 42 else -dir)
			return
	if not g.on_floor(g.level, p.x + dir * 12.0) and p.x + dir * 12.0 > 20 and p.x + dir * 12.0 < 940:
		for q in _foes():
			if q.f == g.level and absf(q.pos.x - p.x - dir * 90.0) < 55:
				axis_x(0)
				return
		tap("b", 3)

# --- Ascenseurs ---

## Étage mobile de la colonne x dont la hauteur est entre a et b.
func _car(x: float, a: float, b: float) -> int:
	for i in g.floors.size():
		var o: Dictionary = g.floors[i]
		if o.has("lift") and o.x0 < x and o.x1 > x and o.y0 > a and o.y0 < b:
			return i
	return -1

func _lifts() -> void:
	var p: Vector2 = g.feet
	axis_y(0)
	if g.ladder != null:
		_up = true
		_on_ladder(p)
		return
	if not g.on_ground:
		axis_x(_air if _aim == 0.0 or absf(_aim - p.x) > 10 else 0.0)
		return
	_aim = 0.0
	_air = 0.0
	var o: Dictionary = g.floors[g.level]
	if g.level == 0:
		_board(1.0, 182.0, 122.0)
	elif o.has("lift") and o.x0 < 200:
		# Première colonne : descendre à la nacelle voisine, île du bas ou du haut.
		var y: float = g.floors[2].y0
		var y1: float = g.floors[1].y0
		if p.x < 204:
			axis_x(1)
		elif (absf(p.y - y) < 14 or absf(p.y - y1) < 14) and not _busy(262.0, p.y):
			_leap(1.0)
		else:
			axis_x(0)
	elif g.level in [1, 2]:
		if _busy(p.x, p.y) and p.x < 300:
			_dodge()
		_board(1.0, 398.0, 332.0)
	elif o.has("lift"):
		if p.x < 420:
			axis_x(1)
		elif p.y > 378 and p.y < 434:
			_leap(1.0)
		else:
			axis_x(0)
	elif g.level in [3, 4, 5]:
		var next: int = g.level + 1
		if p.x < o.x1 - 4:
			var stop := false
			if g.level == 4 and p.x > o.x1 - 14:
				stop = _spring_soon()
			axis_x(0 if stop else 1)
		elif g.level == 5 and _busy(836.0, g.floors[next].y0):
			axis_x(0)
			if p.x > 740:
				axis_x(1 if p.x < 764 else 0)
		else:
			_leap(1.0)
	elif g.level == 6:
		_floors_to(8)
	else:
		# Étage du haut : franchir le trou juste après un ressort.
		if p.x > 766:
			axis_x(-1)
		elif p.x > 750:
			var clear := true
			for q in g.board.springs:
				if q.pos.y < 200 and q.pos.x > 330:
					clear = false
			axis_x(0)
			if clear:
				_leap(-1.0)
		else:
			_floors_to(8)

func _floors_to(tf: int) -> void:
	var way := _route(g.level, g.feet.x, tf, g.lady.x)
	if way[1] == null:
		_walk(g.lady.x, 2.0)
	elif absf(way[1].x - g.feet.x) > 9:
		_walk(way[1].x, 8.0)
	else:
		axis_x(0)
		axis_y(-1)

func _busy(x: float, y: float) -> bool:
	return g.board.fires.any(func(q): return absf(q.pos.x - x) < 60 and absf(q.pos.y - y) < 40)

func _spring_soon() -> bool:
	return g.board.springs.any(func(q): return (q.fall and q.pos.y < 400) or (q.pos.x > 560 and not q.fall))

var _air := 0.0
var _aim := 0.0     # colonne visée en l'air
func _leap(d: float) -> void:
	_air = d
	axis_x(d)
	tap("b", 3)

## Se place au bord (edge) puis saute sur une nacelle à bonne hauteur dans la colonne x.
func _board(d: float, x: float, edge: float) -> void:
	if g.feet.x < edge:
		axis_x(1)
		return
	axis_x(0)
	var down := x > 300.0
	if _car(x, g.feet.y - (40.0 if down else 16.0), g.feet.y + (0.0 if down else 26.0)) >= 0:
		_leap(d)
		_aim = x
