extends BotBase
## Essaie chaque colonne et chaque rotation, puis la pièce suivante si on la voit, et garde la pile la plus propre.

const LOOK := 5  # placements prometteurs étudiés avec la pièce suivante

var goal := []
var wait := 0

func _hits(grid: Array, s: Array, x: int, y: int) -> bool:
	for r in s.size():
		for c in s[r].size():
			if s[r][c] == 1:
				var at: int = g.col_at(x + c)
				if at < 0 or at >= g.cols or y + r >= g.ROWS or grid[y + r][at] >= 0:
					return true
	return false

## Pile après avoir lâché la pièce : [grille, lignes], vide si elle n'entre pas.
func _after(from: Array, s: Array, x: int, bomb: bool) -> Array:
	if _hits(from, s, x, 0):
		return []
	var y := 0
	while not _hits(from, s, x, y + 1):
		y += 1
	var grid: Array = from.duplicate(true)
	for r in s.size():
		for c in s[r].size():
			if s[r][c] == 1:
				grid[y + r][g.col_at(x + c)] = 1
	if bomb:
		for r in range(maxi(0, y - 1), mini(g.ROWS, y + 2)):
			for k in range(x - 1, x + 2):
				if g.col_at(k) >= 0 and g.col_at(k) < g.cols:
					grid[r][g.col_at(k)] = -1
	var full := 0
	for r in range(g.ROWS - 1, -1, -1):
		if not grid[r].has(-1):
			grid.remove_at(r)
			full += 1
	while grid.size() < g.ROWS:
		grid.insert(0, g._empty_row())
	return [grid, full]

func _cost(grid: Array, full: int) -> float:
	var h := []
	var holes := 0
	for c in g.cols:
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
	for c in g.cols:
		total += h[c]
		if c > 0:
			bump += absi(h[c] - h[c - 1])
		var pit: int = mini(h[c - 1] if c > 0 else 99, h[c + 1] if c < g.cols - 1 else 99) - h[c]
		if pit > 2:
			bump += pit * 2
	return _dig_cost(grid) + 0.51 * total * 10.0 / g.cols - 0.76 * full + 0.9 * holes + 0.18 * bump

## Creuser : ne rien laisser au-dessus du trou de la première rangée de roche, et l'atteindre.
func _dig_cost(grid: Array) -> float:
	if g.rules.goal != "dig":
		return 0.0
	for r in g.ROWS:
		if grid[r].has(g.ROCK):
			var v: float = 2.0 * (g.ROWS - r)
			for c in g.cols:
				if grid[r][c] < 0:
					for up in r:
						v += 0.5 if grid[up][c] >= 0 else 0.0
			return v
	return 0.0

## Tous les placements d'une pièce : [coût, forme, colonne, grille].
func _places(grid: Array, s: Array, bomb: bool) -> Array:
	var out: Array = []
	var seen: Array = []
	for i in 4:
		if not seen.has(s):
			seen.append(s)
			for x in g.cols:
				var a := _after(grid, s, x, bomb)
				if not a.is_empty():
					out.append([_cost(a[0], a[1]), s, x, a[0], a[1]])
		s = g.rotated(s)
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out

func _think() -> void:
	var all := _places(g.grid, g.shape, g.bomb)
	if all.is_empty():
		goal = [g.shape, g.px]
		return
	var pick: Array = all[0]
	if g.rules.twist != "blind":
		var best := INF
		for p in all.slice(0, LOOK):
			var then := _places(p[3], g.SHAPES[g.next_type], g.next_bomb)
			var v: float = INF if then.is_empty() else then[0][0] - 0.76 * p[4]
			if v < best:
				best = v
				pick = p
	goal = [pick[1], pick[2]]

func tick(f: int) -> void:
	if g.flash_t > 0.0 or f < wait:
		goal = []
		return
	if goal.is_empty():
		_think()
		return
	if f % 5 != 0:
		return
	if g.shape != goal[0]:
		tap("up")
	elif g.px != goal[1]:
		var d: int = goal[1] - g.px
		if g.rules.well == "loop":
			d = posmod(d + g.cols / 2, g.cols) - g.cols / 2
		tap("right" if d > 0 else "left")
	elif g.py < 5 and g.lines % 2 == 1:
		hold("down")
	else:
		hold("down", false)
		tap("accept")
		goal = []
		wait = f + 4
