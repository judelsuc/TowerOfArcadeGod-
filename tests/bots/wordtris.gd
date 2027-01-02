extends BotBase
## Construit le mot magique à plat, là où il est le plus avancé ; les intruses vont ailleurs.

var goal := -1
var wait := 0
var useful := false        # la lettre en main sert-elle au mot ?

func _height(c: int) -> int:
	var h := 0
	while h < g.ROWS and g.grid[g.ROWS - 1 - h][c] != "":
		h += 1
	return h

func _pick() -> int:
	var n: int = g.magic.length()
	useful = true
	# Un mot qui avance le but tout de suite, n'importe où ?
	for c in g.COLS:
		var h := _height(c)
		if h < g.ROWS:
			var grid: Array = g.grid.duplicate(true)
			grid[g.ROWS - 1 - h][c] = g.cur
			if g.find_words(grid).any(func(e: Dictionary) -> bool: return e.word == g.magic):
				return c
	# Meilleur emplacement du mot : le plus de lettres en place, le plus bas, le moins de trous à boucher.
	var plan: Array = []
	var level := 0
	var best := -INF
	for h in g.ROWS - 2:
		for o in g.COLS if g.rules.well != "still" else g.COLS - n + 1:
			var cells: Array = range(n).map(func(i: int) -> int: return (o + i) % g.COLS)
			var v: float = -4.0 * h
			for i in n:
				var l: String = g.grid[g.ROWS - 1 - h][cells[i]]
				if l == "":
					v -= 1.5 * (h - _height(cells[i]))
				elif l == g.magic[i] or l == g.WILD:
					v += 10.0
				else:
					v = -INF
				# Passer contre les caisses, à côté ou juste au-dessus.
				if h > 0 and g.grid[g.ROWS - h][cells[i]] == g.CRATE:
					v += 3.0
				for side in [cells[i] - 1, cells[i] + 1]:
					if side >= 0 and side < g.COLS and g.grid[g.ROWS - 1 - h][side] == g.CRATE:
						v += 3.0
			if v > best:
				best = v
				plan = cells
				level = h
	for i in plan.size():
		if (g.magic[i] == g.cur or g.cur == g.WILD) and _height(plan[i]) == level:
			return plan[i]
	useful = false
	for c in plan:
		if _height(c) < level:
			return c  # bouche-trou
	var low := -1
	for c in g.COLS:
		if not plan.has(c) and (low < 0 or _height(c) < _height(low)):
			low = c
	return maxi(low, 0)

func tick(f: int) -> void:
	if g.clear_t > 0.0 or f < wait:
		goal = -1
		hold("down", false)
		return
	if goal < 0:
		goal = _pick()
		if g.rules.helper == "hold" and not useful and (g.kept == "" or g.kept in g.magic) and g.cur != g.kept:
			tap("up")
			goal = -1
			wait = f + 5
			if g.kept != "" and f % 3 == 0:  # ne pas échanger sans fin
				goal = _pick()
			return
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
