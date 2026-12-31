extends BotBase
## Essaie chaque colonne et chaque rotation, garde la pile la plus propre.

var goal := []
var wait := 0

func _cost(s: Array, x: int) -> float:
	var y: int = 0
	if g.collides(s, x, y):
		return INF
	while not g.collides(s, x, y + 1):
		y += 1
	var grid: Array = g.grid.duplicate(true)
	for r in s.size():
		for c in s[r].size():
			if s[r][c] == 1:
				grid[y + r][x + c] = 1
	var full := 0
	for r in range(g.ROWS - 1, -1, -1):
		if not grid[r].has(-1):
			grid.remove_at(r)
			full += 1
	while grid.size() < g.ROWS:
		grid.insert(0, g._empty_row())
	var h := []
	var holes := 0
	for c in g.COLS:
		var top := 0
		for r in g.ROWS:
			if grid[r][c] >= 0:
				if top == 0:
					top = g.ROWS - r
			elif top > 0:
				holes += 1
		h.append(top)
	var bump := 0
	var total := 0
	for c in g.COLS:
		total += h[c]
		if c > 0:
			bump += absi(h[c] - h[c - 1])
	return 0.51 * total - 0.76 * full + 0.9 * holes + 0.18 * bump

func tick(f: int) -> void:
	if g.flash_t > 0.0 or f < wait:
		goal = []
		return
	if goal.is_empty():
		var best := INF
		var s: Array = g.shape
		for i in 4:
			for x in g.COLS:
				var c := _cost(s, x)
				if c < best:
					best = c
					goal = [s, x]
			s = g.rotated(s)
		return
	if f % 5 != 0:
		return
	if g.shape != goal[0]:
		tap("up")
	elif g.px != goal[1]:
		tap("right" if g.px < goal[1] else "left")
	elif g.py < 5 and g.lines % 2 == 1:
		hold("down")
	else:
		hold("down", false)
		tap("accept")
		goal = []
		wait = f + 4
