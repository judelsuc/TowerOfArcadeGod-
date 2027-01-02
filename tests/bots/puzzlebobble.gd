extends BotBase
## Suit la ligne de tir pour une centaine d'angles et garde le meilleur point de chute,
## en pensant aussi à la bulle suivante.

var want := INF
var next_f := 20
var last_way := 0.0
var spots := {}  # case -> angle de tir

## Note la case où tombe un tir à l'angle a.
func _reach(a: float) -> void:
	var p: Vector2 = g.SHOOTER
	var v: Vector2 = Vector2(sin(a), -cos(a)) * g.SPEED
	var touched := false
	for i in 420:
		var s: Dictionary = g.step_ball(p, v, 1.0 / 180.0)
		p = s.pos
		v = s.vel
		if s.lost:
			return
		if s.hit:
			touched = true
			break
	if not touched:
		return
	var at: Vector2i = g.landing(p)
	if at.x < 0:
		return
	spots[at] = a

## Meilleure case pour la bulle v : toutes celles qu'on peut atteindre par en dessous.
func _best_next(grid: Array, v: int) -> float:
	var best := -INF
	for r in g.ROWS:
		for c in g.COLS:
			var at := Vector2i(c, r)
			if grid[r][c] != g.EMPTY:
				continue
			var near: Array = g._neighbors(at)
			if r > 0 and not near.any(func(n: Vector2i) -> bool: return n.y <= r and grid[n.y][n.x] != g.EMPTY):
				continue
			if r + 1 < g.ROWS and not near.any(func(n: Vector2i) -> bool: return n.y > r and grid[n.y][n.x] == g.EMPTY):
				continue
			best = maxf(best, _play(grid, at, v)[0])
	return best

func _play(from: Array, at: Vector2i, v: int) -> Array:
	var grid: Array = from.duplicate(true)
	var out: Array = g.resolve(grid, at, v)
	var bonus: float = 5.0 * out[1].size() if g.rules.goal == "drop" else 0.0
	for row: Array in grid:  # les caméléons changent après chaque tir
		for c in g.COLS:
			if row[c] >= g.SHIFTY:
				row[c] = g.SHIFTY + (row[c] - g.SHIFTY + 1) % g.n_colors
	return [_board(grid) + bonus, grid, bonus]

func _think() -> void:
	spots.clear()
	for i in 131:
		_reach(-1.3 + i * 0.02)
	var tries: Array = []
	for at: Vector2i in spots:
		var t := _play(g.grid, at, g.current)
		t.append(spots[at])
		tries.append(t)
	tries.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	want = 0.0
	var best := -INF
	for t in tries.slice(0, 7):
		var v: float = 0.4 * t[0] + 0.6 * (t[2] + _best_next(t[1], g.next))
		if v > best:
			best = v
			want = t[3]

## Note d'un plateau : peu de bulles, rien de bas, des paires à portée, des poussins mal accrochés.
func _board(grid: Array) -> float:
	var note := 0.0
	var seen := {}
	var pets: Array = []
	for r in g.ROWS:
		for c in g.COLS:
			var v: int = grid[r][c]
			if v == g.EMPTY:
				continue
			var at := Vector2i(c, r)
			note -= 1.0 + 0.12 * r + (4.0 * (r - 6) if r > 6 else 0.0) + (60.0 if r >= g.ROWS - 2 else 0.0)
			if v == g.PET:
				pets.append(at)
				note -= 40.0
			if g.hue(v) == g.EMPTY or seen.has(at):
				continue
			var group: Array = g.group_at(grid, at)
			for p in group:
				seen[p] = true
			var open := group.any(func(p: Vector2i) -> bool: return p.y + 1 < g.ROWS and g._neighbors(p).any(func(n: Vector2i) -> bool: return n.y > p.y and grid[n.y][n.x] == g.EMPTY))
			if open and group.size() > 1:
				note += group.size() * (0.7 if g.hue(v) == g.next else 0.45)
			elif open and g.hue(v) == g.next:
				note += 0.3
	# Ce qui retient un poussin : les bulles au-dessus de lui, dans son cône.
	for p: Vector2i in pets:
		for r in p.y:
			for c in range(maxi(0, p.x - 1), mini(g.COLS, p.x + 2)):
				if grid[r][c] != g.EMPTY:
					note -= 3.0
	return note

func tick(f: int) -> void:
	if g.flying or f < next_f:
		return
	if want == INF:
		_think()
		return
	if g.shots % 2 == 0:
		var at: Vector2 = g.SHOOTER + Vector2(sin(want), -cos(want)) * 200
		if not mouse_down:
			move_mouse(at)
			button(true)
			return
		button(false)
	elif absf(g.angle - want) > 0.008:
		var way := signf(want - g.angle)
		axis_x(way if way != -last_way else 0.0)  # relâcher avant de repartir dans l'autre sens, pour viser fin
		last_way = way if way != -last_way else 0.0
		return
	else:
		axis_x(0)
		tap("accept")
	last_way = 0.0
	want = INF
	next_f = f + 10
