extends "res://tests/grid_bot.gd"
## À chaque case, imagine les trajets possibles sur DEPTH cases et la réponse des fantômes, puis prend le meilleur.

const DEPTH := 16
var last := Vector2i(-1, -1)
var pick := Vector2i.ZERO
var to_food := {}

func tick(_f: int) -> void:
	if g.pause > 0.0:
		return
	var a: Dictionary = g.player
	var here: Vector2i = a.cell if a.p == 0.0 else g._wrap(a.cell + a.dir)
	if here == last and a.dir != Vector2i.ZERO:
		if pick != g.want:
			tap(NAMES[pick])
		return
	last = here
	to_food = _food_map()
	var gs: Array = []
	for gh in g.ghosts:
		if gh.state == "exit" or gh.state == "out":
			var out: bool = gh.state == "out"
			gs.append({"i": gh.index, "c": gh.cell if out else g.door + Vector2i.UP, "d": gh.dir if out else Vector2i.LEFT, "p": gh.p if out else 0.0, "f": g.fright * 6.0 if gh.fright else 0.0, "a": gh.awake * 6.0})
	# Le temps de finir la case en cours, les fantômes avancent aussi.
	var wait: float = 1.0 - a.p if a.p > 0.0 else 0.0
	for e in gs:
		_move_ghost(e, wait, here, a.dir, gs[0].c)
	var best := -INF
	for d in DIRS:
		if g.can_go(here, d):
			var s := _explore(here, d, gs, 1, {}) - (6.0 if d == -a.dir else 0.0)
			if s > best:
				best = s
				pick = d
	if pick != g.want:
		tap(NAMES[pick])

func _food_map() -> Dictionary:
	var dist := {}
	var todo: Array = g.meals()
	if g.rules.goal == "hunt" and g.fright > 1.0:
		todo = g.ghosts.filter(func(e): return e.fright and e.state == "out").map(func(e): return e.cell)
	for c in todo:
		dist[c] = 0
	var i := 0
	while i < todo.size():
		var c: Vector2i = todo[i]
		i += 1
		for d in DIRS:
			var n: Vector2i = g._wrap(c + d)
			if not dist.has(n) and n.y >= 0 and n.y < g.rows and not g.grid[n.y][n.x] and g.oneway.get(n, -d) == -d and g.oneway.get(c, -d) == -d:
				dist[n] = dist[c] + 1
				todo.append(n)
	return dist

func _move_ghost(e: Dictionary, steps: float, pc: Vector2i, face: Vector2i, first: Vector2i) -> void:
	e.f -= steps
	e.a = g.AWAKE * 6.0 if g.wakes(e.c, pc) else e.a - steps
	e.p += steps * g.pace(e.c, e.d, e.a, e.f > 0.0, pc) / g.PLAYER_SPEED
	if e.p >= 1.0:
		e.p -= 1.0
		e.c = g._wrap(e.c + e.d)
		e.d = g.ghost_choice(e.c, e.d, false, g.target(e.i, e.c, pc, face, first))

## Note d'un trajet : pastilles mangées, la mort coûte d'autant plus cher qu'elle est proche.
func _explore(c: Vector2i, d: Vector2i, gs: Array, n: int, eaten: Dictionary) -> float:
	var to: Vector2i = g._wrap(c + d)
	var next: Array = []
	var score := 0.0
	for gh in gs:
		var e: Dictionary = gh.duplicate()
		var before: Vector2i = e.c
		_move_ghost(e, 1.0, to, d, gs[0].c)
		var ahead: Vector2i = g._wrap(e.c + e.d)
		if e.c == to or (e.p > 0.2 and ahead == to) or (before == to and e.c == c):
			if e.f <= 1.0:
				return -1000.0 + n * 20.0
			score += 40.0 * pow(0.93, n) if g.rules.goal == "hunt" else 6.0
			continue
		next.append(e)
	if not eaten.has(to):
		if g.pellets.has(to):
			score += 3.0 * pow(0.93, n)
		elif g.power_pellets.has(to):
			score += 4.0
			if g.rules.power == "blast":
				next = next.filter(func(e): return (e.c - to).length() > g.BLAST)
			elif g.rules.power != "warp":
				for e in next:
					e.f = 42.0 if g.rules.power == "fright" else 30.0
	if g.rules.goal == "fruits" and to == g.fruit:
		score += 30.0 * pow(0.93, n)
	if n >= DEPTH:
		return score - to_food.get(to, 60) * 0.5
	var seen := eaten.duplicate()
	seen[to] = true
	var best := -INF
	for nd in DIRS:
		if nd != -d and g.can_go(to, nd):
			best = maxf(best, _explore(to, nd, next, n + 1, seen))
	return score + best
