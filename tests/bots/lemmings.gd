extends BotBase
## Un puits au premier étage, un passage au deuxième, un pont sur l'eau : clique comme un joueur.

var next_f := 0
var todo: Dictionary = {}

func _u(l: Dictionary) -> int:
	return g.rx(l.x)

## Sens de marche dans le niveau non retourné.
func _d(l: Dictionary) -> int:
	return -l.dir if g.mirror else l.dir

func _floor(l: Dictionary) -> int:
	return 0 if l.y < g.floors[0] + 4 else (1 if l.y < g.floors[1] + 4 else 2)

func _open_at(x: int, y: int) -> bool:
	return not g.solid(g.rx(x), y)

func _give(l: Dictionary, job: String) -> void:
	if g.job != job:
		click(g.button_rect(g.JOBS.find(job)).get_center())
		next_f += 4
		return
	click(g.at(l))
	next_f += 20

func tick(f: int) -> void:
	hold("accept", g.lems.size() > 0 and _calm())
	if f < next_f:
		return
	next_f = f + 1
	var p: Dictionary = g.plan
	for l in g.lems:
		if l.st != "walk" or l.want:
			continue
		var x := _u(l)
		var d := _d(l)
		match _floor(l):
			0:
				if x > p.dig_from + 6 and x < p.dig_to - 8 and _solid_floor(p) and not _busy("dig"):
					_give(l, "dig")
					return
			1:
				if d > 0 and x < p.x and not _busy("bash") and not _busy("build"):
					if p.kind == "wall" and not _wall_open(p.x, p.wide, g.floors[1] - 4):
						_give(l, "bash")
						return
					if p.kind == "step" and _open_at(p.x - 2, g.floors[1] - 11) and x >= p.x - 26 and x <= p.x - 23:
						_give(l, "build")
						return
			2:
				if d < 0 and x > p.gap_x and x <= p.gap_x + p.gap + 2 and _open_at(p.gap_x + p.gap / 2, g.floors[2] - 5) and not _busy("build"):
					_give(l, "build")
					return
				if p.last and d < 0 and x < p.gap_x and not _busy("bash") and not _wall_open(p.last_x, 10, g.floors[2] - 4):
					_give(l, "bash")
					return

## Avance rapide tant qu'aucun lemming n'approche d'un endroit délicat.
func _calm() -> bool:
	for l in g.lems:
		var x := _u(l)
		if (_floor(l) == 1 and g.plan.kind == "step" and x > g.plan.x - 50 and x < g.plan.x) or (_floor(l) == 2 and x > g.plan.gap_x and x < g.plan.gap_x + 60) or (_floor(l) == 0 and _solid_floor(g.plan)):
			return false
	return true

func _solid_floor(p: Dictionary) -> bool:
	for x in range(p.dig_from - 4, p.dig_to + 4):
		if _open_at(x, g.floors[0] + 8):
			return false
	return true

func _wall_open(x: int, wide: int, y: int) -> bool:
	for i in wide:
		if not _open_at(x + i, y):
			return false
	return true

func _busy(job: String) -> bool:
	return g.lems.any(func(l): return l.st == job or l.want == job)
