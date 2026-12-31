extends BotBase
## Construit le mot magique à plat, les intruses vont dans les colonnes de droite.

var goal := -1
var wait := 0

func _height(c: int) -> int:
	var h := 0
	while h < g.ROWS and g.grid[g.ROWS - 1 - h][c] != "":
		h += 1
	return h

func _pick() -> int:
	var n: int = g.magic.length()
	# Un mot fini tout de suite, n'importe où ?
	for c in g.COLS:
		var h := _height(c)
		if h < g.ROWS:
			var grid: Array = g.grid.duplicate(true)
			grid[g.ROWS - 1 - h][c] = g.cur
			if g.find_words(grid).any(func(e): return e.word == g.magic):
				return c
	# Rangée la plus basse où les colonnes du mot peuvent encore se compléter.
	for level in g.ROWS:
		var r: int = g.ROWS - 1 - level
		var ok := true
		for c in n:
			if g.grid[r][c] != "" and g.grid[r][c] != g.magic[c]:
				ok = false
		if not ok:
			continue
		for c in n:
			if g.magic[c] == g.cur and _height(c) == level:
				return c
		for c in n:
			if _height(c) < level:
				return c  # bouche-trou
		break
	var best: int = g.COLS - 1
	for c in range(n, g.COLS):
		if _height(c) < _height(best):
			best = c
	return best

func tick(f: int) -> void:
	if g.clear_t > 0.0 or f < wait:
		goal = -1
		hold("down", false)
		return
	if goal < 0:
		goal = _pick()
	if f % 6 != 0:
		return
	if g.cur_x != goal:
		tap("right" if g.cur_x < goal else "left")
	elif g.cur_y < 4 and g.made % 2 == 0:
		hold("down")
	else:
		hold("down", false)
		tap("accept")
		goal = -1
		wait = f + 5
