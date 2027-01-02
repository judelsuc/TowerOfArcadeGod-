extends BotBase
## Essaie chaque position de la pièce, joue les éclatements dans sa tête et garde la meilleure, sans monter trop haut.

var goal := []
var wait := 0

func _score(x: int, r: int) -> float:
	for p: Vector2i in g.cells(x, 0, r):
		if p.x < 0 or p.x >= g.COLS:
			return -INF
	var grid: Array = g.grid.duplicate(true)
	var land: Array = g.landing(grid, x, 0, r)
	if land.size() < g.pair.size():
		return -INF
	for l in land:
		grid[l[0].y][l[0].x] = l[1]
	var v := 0.0
	var chain := 0
	while true:
		var pops: Array = g.pops_of(grid)
		if pops.is_empty():
			break
		chain += 1
		for p in pops:
			v += 3.0 + (25.0 if grid[p.y][p.x] == g.STAR else 2.0 if grid[p.y][p.x] == g.OJAMA else 0.0)
			grid[p.y][p.x] = g.EMPTY
		for c in g.COLS:
			var write: int = g.ROWS - 1
			for y in range(g.ROWS - 1, -1, -1):
				if grid[y][c] != g.EMPTY:
					var t: int = grid[y][c]
					grid[y][c] = g.EMPTY
					grid[write][c] = t
					write -= 1
	if chain > 1:
		v += 60.0 * (chain - 1)
	for group in g.groups_of(grid):
		v += group.size() * group.size()
	var low := 99
	for y in g.ROWS:
		for c in g.COLS:
			if grid[y][c] != g.EMPTY:
				low = mini(low, y)
				if grid[y][c] == g.STAR and y > 0:  # dégager les étoiles enfouies
					for up in y:
						v -= 1.5 if grid[up][c] != g.EMPTY else 0.0
	# Viser une chaîne demande d'empiler : on ne fait éclater seul que si la pile monte.
	if g.rules.goal == "chain" and chain == 1 and low > 4:
		v -= 22.0
	if low < 4:
		v -= (4 - low) * 8
	if grid[0][g.START] != g.EMPTY:
		v -= 200
	return v + low * 0.6

func tick(f: int) -> void:
	if g.state != g.S.DROP or f < wait:
		hold("down", false)
		goal = []
		return
	if goal.is_empty():
		var best := -INF
		for x in g.COLS:
			for r in 3 if g.rules.piece == "column" else 4:
				var v := _score(x, r)
				if v > best:
					best = v
					goal = [x, r]
		if goal.is_empty():
			goal = [g.px, g.rot]
	if f % 6 != 0:
		return
	if g.rot != goal[1]:
		tap("up")
	elif g.px != goal[0]:
		tap("right" if g.px < goal[0] else "left")
	elif g.pairs % 3 == 0:
		hold("down")
	else:
		tap("accept")
		goal = []
		wait = f + 4
