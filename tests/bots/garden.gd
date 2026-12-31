extends BotBase
## Chaque jour : récolte, sème selon les jours restants, arrose, puis dort. Clavier les jours pairs, clics sinon.

var wait := 0

func _job(c: Dictionary) -> bool:
	if g.ripe(c):
		return true
	if c.crop >= 0:
		return not c.wet
	var left: int = g.max_days - g.day
	var used: int = g.cells.filter(func(x): return x.crop >= 0).size()
	return left >= 2 and used < 12 and g.gold >= 10

func tick(_f: int) -> void:
	wait -= 1
	if g.fade > 0.0 or wait > 0:
		axis_x(0)
		axis_y(0)
		return
	var left: int = g.max_days - g.day
	var want := 2 if left >= 4 and g.gold >= 25 else (1 if left >= 3 and g.gold >= 15 else 0)
	if g.seed_idx != want:
		tap("c")
		wait = 6
		return
	var best := -1
	for i in g.cells.size():
		if _job(g.cells[i]) and (best < 0 or g.cell_center(i).distance_to(g.man) < g.cell_center(best).distance_to(g.man)):
			best = i
	if best < 0:
		axis_x(0)
		axis_y(0)
		if not g.eggs.is_empty() and g.day % 2 == 1:
			click(g.eggs[0])
			wait = 30
			return
		tap("b")
		wait = 30
		return
	var d: Vector2 = g.cell_center(best) - g.man
	if g.day % 2 == 1:
		if g.goal == Vector2.INF and g.busy <= 0.0:
			click(g.cell_center(best))
			wait = 6
		return
	axis_x(0.0 if absf(d.x) < 10 else d.x)
	axis_y(0.0 if absf(d.y) < 10 else d.y)
	if absf(d.x) < 10 and absf(d.y) < 10 and g.busy <= 0.0:
		tap("accept")
		wait = 14
