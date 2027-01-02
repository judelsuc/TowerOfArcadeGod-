extends BotBase
## Cherche l'échange le plus utile à l'objectif (dalles, coffres, couleurs, score), puis y va au curseur ou à la souris.

var plan := []

## Gemme en c une fois a et b échangées.
func _at(c: Vector2i, a: Vector2i, b: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= g.COLS or c.y >= g.ROWS:
		return -9
	var from := b if c == a else a if c == b else c
	return g.grid[from.y][from.x]

func _value(a: Vector2i, b: Vector2i) -> float:
	if g.is_special(g.grid[a.y][a.x]) or g.is_special(g.grid[b.y][b.x]):
		return 8.0
	var cells := {}
	var bonus := 0.0
	for p: Vector2i in [a, b]:
		var t := _at(p, a, b)
		if t < 0 or t >= g.LINE_H:
			continue
		for axis: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var run := [p]
			for s in [-1, 1]:
				var c: Vector2i = p + axis * s
				while _at(c, a, b) == t:
					run.append(c)
					c += axis * s
			if run.size() >= 3:
				bonus += (run.size() - 3) * 3.0
				for c in run:
					cells[c] = t
	var total := bonus
	for m: Array in [[a, b], [b, a]]:  # ne pas faire reculer un coffre
		if _at(m[0], m[0], m[0]) == g.CHEST and not cells.is_empty():
			total += 6.0 * (g.to_exit(m[0]) - g.to_exit(m[1]))
	for c: Vector2i in cells:
		total += _worth(c, cells[c])
	return total

## Pousser un coffre vers la sortie, même sans alignement.
func _push(a: Vector2i, d: Vector2i) -> float:
	var b: Vector2i = g.chest_target(a, d)
	if not g._inside(b):
		return 0.0
	var gain: int = g.to_exit(a) - g.to_exit(b)
	return 0.0 if gain <= 0 else 6.0 + gain if g.can_move(b) else 5.0

func _worth(p: Vector2i, t: int) -> float:
	var v := 1.0 + (4.0 if g.tiles.has(p) else 0.0) + (3.0 if g.wanted.get(t, 0) > 0 else 0.0) + (0.5 if g.ice.has(p) else 0.0)
	for d: Vector2i in g.SIDES:
		var q := p + d
		var o := _at(q, q, q)
		v += 2.0 if o == g.SLIME else (3.0 if g.rules.goal == "chests" else 0.5) if o == g.STONE else 0.0
	if g.rules.goal == "chests":
		var q: Vector2i = p - g.pull
		while _at(q, q, q) not in [-9, g.STONE, g.SLIME] and not g.ice.has(q):
			if _at(q, q, q) == g.CHEST:
				v += 5.0
			q -= g.pull
	return v

func tick(f: int) -> void:
	if f % 4 != 0 or g.state != g.S.IDLE or f < 30:
		return
	if plan.is_empty():
		var best := 0.0
		for r in g.ROWS:
			for c in g.COLS:
				for d: Vector2i in g.SWAPS[g.rules.swap]:  # l'autre sens revient au même, sauf pour un coffre
					var a := Vector2i(c, r)
					if g.grid[r][c] == g.CHEST:
						for e: Vector2i in [d, -d]:
							if _push(a, e) > best:
								best = _push(a, e)
								plan = [a, e]
						continue
					if not g.can_move(a) or not g.can_move(a + d):
						continue
					var v := _value(a, a + d)
					if v > 0.0 and v >= best:  # à égalité, le plus bas : plus de chaînes
						best = v
						plan = [a, d]
		return
	if g.moves % 2 == 0:  # une fois sur deux à la souris
		var at: Vector2 = g.cell_pos(plan[0])
		if not mouse_down:
			move_mouse(at)
			button(true)
		else:
			move_mouse(at + Vector2(plan[1]).limit_length(1.0) * 40)
			button(false)
			plan = []
		return
	var to: Vector2i = plan[0] - g.cursor
	if g.selected:
		for k: Vector2i in g.SIDES:
			if g._reach(k) == plan[1]:
				tap({Vector2i.LEFT: "left", Vector2i.RIGHT: "right", Vector2i.UP: "up", Vector2i.DOWN: "down"}[k])
				plan = []
				return
		tap("accept")  # cette diagonale se prend par l'autre bout
		plan = [plan[0] + plan[1], -plan[1]]
	elif to.x:
		tap("right" if to.x > 0 else "left")
	elif to.y:
		tap("down" if to.y > 0 else "up")
	else:
		tap("accept")
