extends BotBase
## Suit la ligne de visée pour une centaine d'angles et garde le meilleur point de chute.

var want := INF
var next_f := 20

func _value(a: float) -> float:
	var p: Vector2 = g.SHOOTER
	var v := Vector2(sin(a), -cos(a)) * 10.0
	for i in 120:
		var s: Dictionary = g.step_ball(p, v, 1.0)
		p = s.pos
		v = s.vel
		if s.hit:
			break
	var at: Vector2i = g.landing(p)
	if at.x < 0:
		return -INF
	var grid: Array = g.grid.duplicate(true)
	grid[at.y][at.x] = g.current
	var group: Array = g.group_at(grid, at)
	if group.size() < 3:
		return group.size() * 2.0 - at.y
	for c in group:
		grid[c.y][c.x] = g.EMPTY
	return 10.0 + group.size() + 2.0 * g.loose(grid).size()

func tick(f: int) -> void:
	if g.flying or f < next_f:
		return
	if want == INF:
		var best := -INF
		for i in 131:
			var a := -1.3 + i * 0.02
			var v := _value(a)
			if v > best:
				best = v
				want = a
		return
	if g.shots % 2 == 0:
		var at: Vector2 = g.SHOOTER + Vector2(sin(want), -cos(want)) * 200
		if not mouse_down:
			move_mouse(at)
			button(true)
			return
		button(false)
	elif absf(g.angle - want) > 0.012:
		axis_x(want - g.angle)
		return
	else:
		axis_x(0)
		tap("accept")
	want = INF
	next_f = f + 10
