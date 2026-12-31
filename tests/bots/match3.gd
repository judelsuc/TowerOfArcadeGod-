extends BotBase
## Cherche l'échange qui aligne le plus de gemmes, y va au curseur.

var plan := []

func _value(a: Vector2i, b: Vector2i) -> int:
	var ta: int = g.grid[a.y][a.x]
	var tb: int = g.grid[b.y][b.x]
	if ta >= g.LINE_H or tb >= g.LINE_H:
		return 9
	return _line(a, b, tb) + _line(b, a, ta)

## Valeur des alignements si la gemme t arrive en p (la case q reçoit l'autre).
func _line(p: Vector2i, q: Vector2i, t: int) -> int:
	var total := 0
	for axis in [Vector2i.RIGHT, Vector2i.DOWN]:
		var n := 1
		for s in [-1, 1]:
			var c: Vector2i = p + axis * s
			while c.x >= 0 and c.y >= 0 and c.x < g.COLS and c.y < g.ROWS and c != q and g.grid[c.y][c.x] == t:
				n += 1
				c += axis * s
		if n >= 3:
			total += n * (2 if n > 3 else 1)
	return total

func tick(f: int) -> void:
	if f % 4 != 0 or g.state != g.S.IDLE or f < 30:
		return
	if plan.is_empty():
		var best := 0
		for r in g.ROWS:
			for c in g.COLS:
				for d in [Vector2i.RIGHT, Vector2i.DOWN]:
					var a := Vector2i(c, r)
					var b: Vector2i = a + d
					if b.x < g.COLS and b.y < g.ROWS and _value(a, b) > 0 and _value(a, b) >= best:  # à égalité, le plus bas : plus de chaînes
						best = _value(a, b)
						plan = [a, "right" if d.x else "down"]
		return
	if g.moves % 2 == 0:  # une fois sur deux à la souris
		var at: Vector2 = Vector2(g.OX, g.OY) + (Vector2(plan[0]) + Vector2(0.5, 0.5)) * g.CELL
		if not mouse_down:
			move_mouse(at)
			button(true)
		else:
			move_mouse(at + (Vector2(40, 0) if plan[1] == "right" else Vector2(0, 40)))
			button(false)
			plan = []
		return
	var to: Vector2i = plan[0] - g.cursor
	if g.selected:
		tap(plan[1])
		plan = []
	elif to.x:
		tap("right" if to.x > 0 else "left")
	elif to.y:
		tap("down" if to.y > 0 else "up")
	else:
		tap("accept")
