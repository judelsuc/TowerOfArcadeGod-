extends BotBase
## Chaque jour : chasse les intrus, récolte, sème selon les jours restants, arrose, puis dort. Clavier les jours pairs, clics sinon.

var wait := 0

func _left() -> int:
	return g.max_days - g.day

## Ce qu'il reste à semer d'un légume commandé.
func _missing(crop: int) -> int:
	return g.order.get(crop, 0) - g.cells.filter(func(x): return x.crop == crop).size()

func _seed() -> int:
	if g.rules.market == "mystery":
		return g.seed_idx
	if g.rules.market == "order":
		var ks: Array = g.order.keys()
		ks.sort_custom(func(a, b): return a > b)
		for k: int in ks:
			if _missing(k) > 0 and g.gold >= g.cost(k):
				return k
	return 2 if _left() >= 4 and g.gold >= 25 else (1 if _left() >= 3 and g.gold >= 15 else 0)

func _job(i: int) -> bool:
	var c: Dictionary = g.cells[i]
	if c.canal or c.rock > 0:
		return false
	if g.ripe(c):
		return g.rules.market != "daily" or c.crop == g.deal or _left() <= 1 or g.gold < 40 or g.gold + g.price(c.crop) >= g.target
	if c.crop >= 0:
		return c.weed or (not c.wet and g.water > 0)
	var used: int = g.cells.filter(func(x): return x.crop >= 0).size()
	return _left() >= (4 if g.rules.market == "mystery" else 2) and used < 13 and g.gold >= g.cost(_seed())

## Case la plus proche, mais un bord de canal vaut un détour.
func _far(i: int) -> float:
	var c: Dictionary = g.cells[i]
	return g.cell_center(i).distance_to(g.man) + (0.0 if g.rules.land != "canal" or c.crop >= 0 or c.wet else 400.0)

func tick(_f: int) -> void:
	wait -= 1
	if g.fade > 0.0 or wait > 0:
		if g.fade > 0.0:
			axis_x(0)
			axis_y(0)
		return
	var best := -1
	if g.bolt >= 0 and g.cells[g.bolt].crop >= 0 and g.cell_center(g.bolt).distance_to(g.man) < g.bolt_t * g.SPEED:
		_walk_to(g.cell_center(g.bolt), false)
		return
	if g.pest >= 0:
		_walk_to(g.cell_center(g.pest), g.rules.pest == "mole")
		return
	for i in g.cells.size():
		if _job(i) and (best < 0 or _far(i) < _far(best)):
			best = i
	if g.rules.sky == "drought" and (g.water <= 0 or (best < 0 and g.water < 3)) and g.cells.any(func(c): return c.crop >= 0 and not c.wet):
		_walk_to(g.WELL + Vector2(0, -30), false)
		return
	if best < 0:
		axis_x(0)
		axis_y(0)
		if not g.eggs.is_empty() and g.goal == Vector2.INF:
			click(g.eggs[0])
			wait = 30
		elif g.eggs.is_empty():
			tap("b")
			wait = 30
		return
	var c: Dictionary = g.cells[best]
	var want := _seed()
	if c.crop < 0 and g.seed_idx != want:
		tap("c")
		wait = 6
		return
	_walk_to(g.cell_center(best), true)

func _walk_to(p: Vector2, act: bool) -> void:
	var d: Vector2 = p - g.man
	if g.day % 2 == 1:
		if g.goal.distance_to(p) > 30.0 and g.busy <= 0.0 and (act or d.length() > 12.0):
			click(p)
			wait = 6
		return
	axis_x(0.0 if absf(d.x) < 10 else d.x)
	axis_y(0.0 if absf(d.y) < 10 else d.y)
	if act and absf(d.x) < 10 and absf(d.y) < 10 and g.busy <= 0.0:
		tap("accept")
		wait = 14
