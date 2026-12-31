extends BotBase
## Essaie chaque position de la paire et garde celle qui groupe le mieux, sans monter trop haut.

var goal := []
var wait := 0

func _score(x: int, r: int) -> float:
	var x2: int = x + g.OFFSETS[r].x
	if x2 < 0 or x2 >= g.COLS:
		return -INF
	var grid: Array = g.grid.duplicate(true)
	var low := 99
	for i in ([1, 0] if r == 2 else [0, 1]):
		var c: int = [x, x2][i]
		var y := -1
		while y + 1 < g.ROWS and grid[y + 1][c] == g.EMPTY:
			y += 1
		if y < 0:
			return -INF
		grid[y][c] = g.pair[i]
		low = mini(low, y)
	var v := 0.0
	for group in g.groups_of(grid):
		var n: int = group.size()
		v += 12.0 + n if n >= 4 else n * n
	if low < 4:
		v -= (4 - low) * 6
	if grid[0][g.START] != g.EMPTY:
		v -= 60
	return v + low * 0.4

func tick(f: int) -> void:
	if g.state != g.S.DROP or f < wait:
		hold("down", false)
		goal = []
		return
	if goal.is_empty():
		var best := -INF
		for x in g.COLS:
			for r in 4:
				var v := _score(x, r)
				if v > best:
					best = v
					goal = [x, r]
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
